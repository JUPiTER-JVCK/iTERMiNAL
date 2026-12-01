# Design: the Automations panel

Status: **implemented**. Kept as the design record; see *What shipped
differently* at the end.

## Goal

Fill the Automations panel, which today is a placeholder, with rules of the form
**when** something happens, **only if** some conditions hold, **do** something:

- *When a command in any tab fails after running a minute or more, tell me.*
- *When `Build succeeded` appears in the dock's first terminal, mark the tab.*
- *When an SSH tab to `prod-db` ends with a non-zero status, send a system banner.*
- *Every weekday at 9:00, open a tab in `~/work` and put `git pull` in its input.*

All of this on this Mac, held to the rule Skills already follow: the app puts text
where you can see it, and you decide whether it runs.

## What exists today

- **The placeholder.** `SidePanel.automations` and `RailItem.automations` exist,
  with a default dock size (300×220). `DockRegionView` draws a `SectionPageView`
  that says "Scheduled commands and triggers are coming soon." The README says
  the same under Skills.
- **What happens in a terminal is already observed, in several places:**
  - `TerminalSession.noteShellMark` receives the zsh integration's OSC 633 marks
    (`ShellIntegration.Mark`). `CommandTracker` turns them into a `Finished`
    with an exit code and duration, kept in `lastCommandResult`.
    `announceIfLong` already acts on it, gated by `notifyLongCommands` and
    `longCommandSeconds`. zsh only, and opt-in.
  - `noteShellCommandLine` keeps the first line of the command as typed, signed
    with the shell's nonce so printed text can't pose as a command.
  - `CommandOutcomeWatcher` debounces `session.activity` and, with
    `OutputDiff.newLines`, reads only the lines that appeared since a baseline,
    capped at 64 KB of scrollback.
  - Bells and OSC 9/777 arrive as `TerminalAttention` and go through
    `noteAttention`, which honours `AttentionSettings.mode` and, for system
    banners, `AttentionNotifier` (one banner per pane, replaced rather than
    piled up).
  - `session.exited` is published with the decoded exit status (`ExitStatus`).
- **Skills** (`Input/Skill.swift`) are stored in `AppSettings.skills` and kept
  on this Mac. They only ever fill the composer's input, they refuse control
  characters, and `CommandRisk` warnings apply to whatever they insert.
- **`EventBus`** fans events out to API subscribers. It has no
  command-finished event, and publishing does nothing at all when no one is
  subscribed. `scripts/api-lists-check.py` requires `allEvents` and the README's
  event table to match every `APIEvent("…")` in the code.
- **`ScriptedCommandLog`** is a precedent for an in-memory, masked log of what
  ran unattended, shown in Settings → Security.

## Approach

### 1. The model: `AutomationRule`, Foundation only

```swift
struct AutomationRule: Codable, Identifiable, Equatable {
    var id: UUID
    var name: String
    var enabled: Bool
    var trigger: Trigger
    var conditions: Conditions
    var action: Action
    var cooldown: TimeInterval      // default 60 s
}
```

**Triggers in v1:**

| Trigger | Fed by | Needs |
| --- | --- | --- |
| `commandFinished` | `noteShellMark` → `Finished` | zsh shell integration |
| `outputMatches(pattern)` | debounced `activity`, `OutputDiff` | nothing |
| `sessionEnded` | the code behind `session.exited` | nothing |
| `attention` | `noteAttention` (bell, OSC 9/777) | nothing |
| `schedule(Schedule)` | a timer in the engine | the app running |

**Conditions**, all optional and all required to hold:
- the exit status is or isn't 0
- the command ran at least *N* seconds
- the command line matches a glob (`make *`, `npm test`)
- the session is local, or remote (any host, or one saved host)
- the tab is not the focused one, or the app is in the background

**Actions in v1:**
- **Notify:** an in-app mark, or a system banner as well. This goes through the
  same path as attention, so `AttentionSettings.mode` stays the master switch.
- **Mark the tab:** set `needsAttention`, plus a short label from the rule.
- **Offer a skill:** put a skill's text in the composer's input, aimed at the
  session that fired, and **never send it**. A banner says which rule did it.
- **Open a tab:** open a new local tab, optionally in a folder, with a skill's
  text in its input. Only for `schedule`.

There is no *Reconnect* action. `AutoReconnect` (Settings → Connections) already
starts a dropped `ssh` session again, under rules that keep it from looping or
locking an account out. A second way to reconnect would have to repeat those rules.

All matching logic — conditions, glob, cooldown, and when a schedule fires next —
lives in a Foundation-only `AutomationMatching.swift`. That file joins the
`Check input logic` list in `build.yml` and gets checks in
`scripts/input-logic-check/main.swift`.

### 2. Nothing runs unattended in v1

This is the decision the rest of the design depends on. Output is text that
anyone can control: a file you `cat`, a web page you `curl`, a server at the
other end of `ssh`. A rule that *typed and ran* a command when certain text
appeared would let whoever wrote that text run commands on this Mac. So:

- **No action sends a keystroke or a Return to a terminal.** The strongest
  action fills an input, and Return stays the only thing that runs anything —
  as with Skills, `@ai` replies and Explain / Fix it.
- **Output triggers can only notify or mark.** They cannot offer a skill or
  open a tab. Then printed text can, at worst, cost you a banner.
- **The command-line glob reads only the nonce-signed line** from
  `noteShellCommandLine`, never text read off the screen.
- The panel's subtitle changes from "Run commands on a schedule…" to "Get told,
  or have a command ready, when something happens", so the promise matches.

Running commands on a schedule with nobody watching is listed under *Out of
scope*, with what it would take.

### 3. The engine: `AutomationEngine`

A main-thread singleton that holds the enabled rules and the state each one
needs at run time: when it last fired, the next scheduled time, and output
watchers.

- **Hooks, not the event bus.** `TerminalSession` calls
  `AutomationEngine.shared.commandFinished(session:finished:line:)` from
  `noteShellMark`. It calls `sessionEnded` from the exit path and `attention`
  from `noteAttention`. Each call returns immediately when no enabled rule has
  that trigger. The bus would cost more: an internal subscriber would make
  `publish` run for every `session.activity`, which today is free.
- **Output watching is opt-in per session class.** An `outputMatches` rule names
  its scope: all local tabs, all remote tabs, the dock, or one saved host. A
  watcher is attached only to sessions in that scope, on the same debounce and
  64 KB cap as `CommandOutcomeWatcher`. It remembers the last tail it read, so
  each line is matched once.
- **Patterns are bounded.** A pattern is literal text by default. A regular
  expression is optional: it must compile, it is at most 200 characters, and it
  is matched one line at a time against lines cut to 4 KB. `SecretRedactor`'s
  history (a pattern that took minutes on a run of dots) is why the line cap
  exists.
- **Loops and floods.** Every rule has a cooldown (at least 10 s, default
  60 s). The engine also has a ceiling of 20 firings a minute across all rules;
  beyond it, rules are paused, with a banner saying so. A notification from an
  automation does not count as attention for `attention` triggers, so a rule
  can't trigger itself.
- **Schedules.** Daily at a time, on chosen weekdays, or every *N* minutes
  (at least 5). They are computed from the wall clock and re-armed on
  `NSWorkspace.didWakeNotification`. A run missed while the Mac slept or the
  app was closed is **not** caught up. The row shows "Missed at 9:00 (asleep)"
  instead, because a burst of stale runs on wake is worse than none.

### 4. Panel UI

The placeholder becomes a list, in the same style as `SkillsView`:

- Each row shows: an enable switch, the name, a one-line summary ("When a
  command fails after 1m+ in a background tab → notify"), and when it last fired.
- **New rule…** opens an editor in three sections — *When*, *Only if*, *Do* —
  each a short form. *Do → Offer a skill* picks from the Skills list. The
  skill's text is shown read-only, with its `CommandRisk` warnings, so you see
  what will land in the input.
- Starter rules are available but off by default. "Failed long command in a
  background tab → notify" overlaps `notifyLongCommands`. The rule is a
  generalisation of that setting; the setting stays, so nothing changes for
  someone who never opens this panel.
- An **Activity** list at the bottom shows the last 50 firings (rule, session,
  time, what was done), in memory only, like `ScriptedCommandLog`. Matched
  output is never stored; only the rule's own pattern is shown.
- A rule that needs shell integration (`commandFinished`, or a command-line
  condition) says so while the integration is off, with a button to Settings →
  Terminal.

### 5. Persistence and export

Rules are stored in `AppSettings`, beside `skills`, as JSON under one key,
decoded leniently (an unknown trigger or action becomes a disabled rule, not a
crash).

Like Skills, they **stay on this Mac** and are not in `PreferencesArchive` in v1.
A rule can name a saved host or a folder that may not exist on another Mac.
Carrying rules in snapshots, with references to missing hosts and skills shown as
broken, is a follow-up.

### 6. API and events

- New events: `automation.fired` (rule id, rule name, session id, action) and
  `session.command.finished` (session, exit code, seconds; never the command
  line). Both are added to `EventBus.allEvents` and to the README's event table,
  which `api-lists-check.py` enforces.
- New commands: `automation.list` and `automation.setEnabled`. Creating rules
  over the API is left out of v1: it would let any local script queue up text
  for a tab's input. That is little more than `terminal.send`, which already
  exists, but it should be decided deliberately.

## Implementation order

1. `AutomationRule` + `AutomationMatching` (Foundation only), with logic checks:
   conditions, glob, cooldown, flood ceiling, next schedule time across DST and
   wake.
2. `AutomationEngine` with `commandFinished`, `sessionEnded` and `attention`
   hooks, and the *Notify* and *Mark* actions.
3. Panel list and editor; persistence in `AppSettings`; the Activity log.
4. `outputMatches`, with scoped watchers and the pattern limits.
5. `schedule`, plus the *Offer a skill* and *Open a tab* actions.
6. Events and API commands; README (the panel, the API table, the event table);
   the panel's subtitle.

## Out of scope for v1

- **Running a command with nobody watching.** If it is ever built: only on a
  schedule, never from output; in a dedicated, visible tab; with the exact
  command and its `CommandRisk` warnings confirmed when the rule is saved, and
  confirmed again whenever the text changes; and every run in the Activity log.
  A launchd agent that runs while the app is closed is a further step again.
- Triggers on file changes (FSEvents), git state, HTTP responses or the network.
- Chaining rules (one rule's action firing another rule's trigger).
- Rules in snapshots (§5) and rules created over the API (§6).
- bash and fish for command triggers. They need integration scripts of their
  own, which is shell integration's work, not this panel's.

## What shipped differently

- **Offer a skill does not touch the composer when it fires.** Putting text in
  the composer at the moment a rule fired would take focus from whatever the
  person was doing and add to a line they might be typing. An offer is listed
  under Activity instead, and its terminal is marked. **Use** brings that
  terminal to the front and puts the skill's text in the composer's input,
  where Return is still theirs.
- **Open a tab takes a skill of one line.** `newTab(typing:)` turns line breaks
  into spaces, which would make two commands into one different command, so
  the editor refuses a skill of several lines for this action, and the engine
  opens nothing if the skill gains a second line later. `newTab(typing:)` takes
  a folder now, for the rule's *in folder*.
- **Rules about attention follow Pane attention.** With it off, they never
  fire, as the mark, the event and the banner never do; the panel says so. A
  scheduled rule's *Notify* shows a system banner only when Pane attention
  allows banners (`AttentionNotifier.notifyAutomation`), and is otherwise listed
  under Activity alone.
- **Starter rules are templates in the New Rule menu**, not rules installed
  switched off: choosing one opens the editor already filled in.
- **The editor offers only the actions a trigger allows** (output: notify or
  mark; a schedule: notify or open a tab; the rest: notify, mark or offer), and
  `AutomationRule.problems` refuses the others anyway, for a rule that reaches
  the list another way.
- **Output is read once a second at most per terminal, not on a debounce.** A
  debounce never fires for a build that never stops printing. Terminals running
  btop or superfile are never read, and terminals no output rule's *Where* can
  match are never read either.
- **The command pattern reads a field of its own** (`signedCommandLine`): the
  line the zsh hook sent, signed with the shell's code. `programLine`, which the
  quick reference uses, can also come from keystrokes.
- **`SectionPageView`**, the placeholder's view, had no other use and is gone.
- No Settings → Panels page for Automations: everything it would hold is on the
  panel itself.

