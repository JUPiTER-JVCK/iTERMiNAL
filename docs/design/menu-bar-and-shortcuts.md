# Design: a menu bar item, and actions for the Shortcuts app

Status: **implemented**, apart from the spike in §3, which needs a Mac. Kept as
the design record; see *What shipped differently* at the end.

## Goal

Two ways to reach the app without going to its window:

1. **A menu bar item.** It shows what is running (tasks, background tunnels),
   what wants attention, and the saved hosts. Each is one click away: jump
   to it, stop it, or connect.
2. **Shortcuts actions** (App Intents) to open a workspace, open a tab at a
   folder, connect to a saved host, or start a saved tunnel — from Shortcuts,
   Spotlight, a keyboard shortcut or a Focus filter.

Both are front doors to things the app already does. Neither adds a new way for
a command to run.

## What exists today

- **Scenes** (`App/iTERMiNALApp.swift`): a single `Window("iTERMiNAL", id:
  "main")`, plus `WindowGroup`s for remote desktops, popped-out panes and
  popped-out panels, and `Settings`. The main window is one scene because
  terminal views are live AppKit views that can't appear in two windows.
- **`AppDelegate`** starts `DockIcon`, the local API, saved tunnels marked
  "start when iTERMiNAL opens" (`SavedTunnelRunner.startAutomatic`), and the
  Services entry (`FinderIntegration.register`). `application(_:open:)` opens
  folders sent from Finder, the Dock or `open -a`.
- **What the item would list is already modelled:**
  - `WorkspaceStore.allTasks()` returns every running shell, the same list the
    Task manager panel shows.
  - `TunnelManager.shared.tunnels` holds forwards opened for the app's own use;
    `SavedTunnelRunner` holds the tunnels saved in Settings → Connections, with
    `State` (`stopped`, `starting`, `running`, `failed`).
  - `AppSettings.sshConnections` holds the saved hosts.
  - `TerminalSession.needsAttention` is set by bells, OSC 9/777 and finished
    long commands.
- **Opening things:** `WorkspaceStore.newTab(directory:running:)`,
  `newTab(typing:)`, `openTab(profile:)` and
  `FinderIntegration.openTabAtFolder`.
- **Scripting:** `iterminalctl` and the Unix-socket API (`LocalAPIServer`),
  off until enabled in Settings → Security, with a token from the Keychain.
- **Signing:** builds are ad-hoc signed (`CODE_SIGN_IDENTITY: "-"`). Developer
  ID signing and notarisation are on the roadmap. The deployment target is
  macOS 14, so SwiftUI `MenuBarExtra` and App Intents are both available.
- The app has no URL scheme.

## Approach

### 1. The menu bar item

A SwiftUI `MenuBarExtra` scene with `.menuBarExtraStyle(.window)`: a small
panel, not a plain menu, so rows can carry buttons and state. Shown only when
**Settings → General → Show in menu bar** is on (off by default), using the
`isInserted:` binding so turning it off removes the scene.

**Sections, in order. A section with nothing in it is left out.**

1. **Needs attention.** Sessions with `needsAttention`, each with its title, its
   tab, and the attention's text when there is some. Click to go there; the
   pane taking focus clears the mark (`clearAttention()`), as it does today.
2. **Running.** `allTasks()` grouped by workspace: command, place (tab, dock,
   composer) and uptime. Each has **Go to** and **Stop**. Stop calls
   `store.stopTask`, as the Task manager's own button does, so the two never
   behave differently.
3. **Tunnels.** Saved tunnels with their `State` and a start/stop switch,
   followed by the app's own `TunnelManager` forwards (summary line, Close).
   A failed tunnel shows its reason, which `State.failed` already carries.
4. **Connect.** The saved hosts (filterable once there are more than 8). Click
   opens a tab to that host, as the sidebar's Connect menu does.
5. **Footer.** New Tab, New Tab at Folder…, Open iTERMiNAL, Settings…

**The icon** is a template image (a terminal glyph). It gets a small dot when
something needs attention, and a second state while any tunnel is running —
two states at most, so it stays readable at menu bar size. Its accessibility
label spells the state out ("iTERMiNAL — 2 need attention, 1 tunnel running").

**Bringing the window back.** Actions that need the main window call
`openWindow(id: "main")` first. A `Window` scene whose window was closed is
reopened by it, and then activated with `NSApp.activate()`. Every action goes
through `WorkspaceStore` methods that already exist; the item has no logic of
its own beyond how the rows are grouped.

**Cost.** The panel's uptime ticks only while it is open: the 1 s clock is
tied to the content's lifetime, unlike the Task manager's static one. The
icon's state comes from `@Published` values that already exist, so nothing
polls while the panel is closed.

**Leave the app in the menu bar.** With the item on, a second switch, **Keep
running with no window**, sets `NSApp.setActivationPolicy(.accessory)` once the
main window is closed, so the Dock icon goes away while tunnels and shells keep
running. It goes back to `.regular` when the window opens. This is off by
default, because a process with no Dock icon is easy to forget.

### 2. Shortcuts actions (App Intents)

All in one file, `App/AppIntents.swift`, with an `AppShortcutsProvider` so the
common ones appear in Spotlight and Shortcuts without setup.

| Intent | Parameters | Does |
| --- | --- | --- |
| Open iTERMiNAL | — | Opens and activates the main window |
| New Tab | folder (optional), profile (optional) | `openTab(profile:)`, or a tab at the folder |
| New Tab with Text | text, folder (optional) | `newTab(typing:)`: puts text in the input, **does not run it** |
| Connect to Host | host (`AppEntity` over `sshConnections`) | Opens a tab to the host, as Quick connect does |
| Open Workspace | workspace (`AppEntity`) | Selects it |
| Start / Stop Saved Tunnel | tunnel (`AppEntity`) | Through `SavedTunnelRunner` |
| Get Running Tasks | — | Returns tasks as entities: command, place, seconds running |

**Entities.** `HostEntity`, `WorkspaceEntity` and `SavedTunnelEntity` each
carry the stable `UUID` the app already stores, and a display name. An
`EntityQuery` reads `AppSettings` and `WorkspaceStore` on the main actor. Host
entities expose the name and the user@host label only, never key paths or
options.

**No intent runs a command, and none sends a keystroke to a terminal.**
Shortcuts can be shared from a link, so an intent that ran a command could be
imported along with a shortcut and run without the person reading what it
does. *New Tab with Text* puts the text in the input, where Return decides —
the same rule Skills, `@ai` and Automations follow. Someone who wants to run a
command from a shortcut already has two ways that work: **Run Shell Script**,
and `iterminalctl terminal.send`, which needs the API turned on and its token.

**Opening the app.** Intents that change the window set
`openAppWhenRun = true`. *Get Running Tasks* and the tunnel intents don't need
the window, and run without bringing it forward.

### 3. The signing question, settled first

Whether Shortcuts lists the actions of an **ad-hoc-signed** app hasn't been
checked for this project. Shortcuts finds actions from metadata that Xcode
extracts at build time, then registers through Launch Services. Nothing known
requires a Developer ID for that, but nothing here has shown it working either.
So:

- **Step one is a spike:** one `OpenAppIntent`, built by CI as usual, installed
  from the release zip on a clean Mac. Then check that the action appears in
  Shortcuts and runs. The result goes in this document.
- If ad-hoc builds are not offered, the intents wait for the roadmap's
  Developer ID item, and the README says so. The menu bar item doesn't depend
  on this and goes ahead either way.
- The README describes only what the spike showed, following the
  repository's rule that claims must match what was checked.

### 4. Settings and README

- Settings → General gets **Menu bar**: *Show in menu bar*, and *Keep running
  with no window* (enabled only when the first is on).
- README: a feature paragraph for each part, the intents table, and a
  screenshot of the panel (the `screenshots` workflow drives the app through
  `ScreenshotScenes`, so the panel needs a scene there).

## Implementation order

1. Spike: one App Intent on an ad-hoc build, as described in §3.
2. `MenuBarExtra` with Running and Connect, plus the setting.
3. Needs attention, Tunnels, and the icon's two states.
4. Keep running with no window (activation policy).
5. App Intents and entities, if the spike passed; otherwise only a README note.
6. README, and a screenshot scene.

## Out of scope for v1

- An intent that runs a command, or sends input to an existing session (§2).
- A global hotkey for the item. That's the drop-down terminal idea, which is a
  separate design.
- Widgets (WidgetKit). They need an app extension target and an App Group,
  which in practice need a real signing identity.
- A URL scheme (`iterminal://`). Anything on the Mac, a web page included,
  could open such a URL, so it would need its own threat model before any
  action is put behind it.
- Focus filters beyond what entities give for free.

## What shipped differently

- **The spike (§3) has not been run.** It needs a Mac to install a release build
  on and look in Shortcuts, which the session that built this did not have. The
  actions were built anyway, since they cost nothing if Shortcuts does not list
  them, and the README says plainly that this is unchecked. Whoever runs the
  spike should record the result here and in the README.
- **The icon has one change of state, not two:** a terminal, filled while
  something wants attention. Running tunnels are counted in its accessibility
  label and shown in the panel; a third look at menu bar size was not readable.
- **Attention is counted from a notification**, posted by
  `TerminalSession.needsAttention`'s `didSet` (`attentionDidChange`), so the
  icon follows every terminal's mark without the item watching each session.
- **A Quit item** is in the panel's footer. With the Dock icon gone it is the
  plainest way out.
- **Keep running with no window only changes the activation policy.** Closing
  the main window already leaves the app running — it has other scenes — so the
  switch takes the Dock icon away and nothing else; the main window's root
  view appearing and disappearing is what sets it, rather than a guess at
  SwiftUI's window identifier.
- **Actions open the main window through `WindowOpener`**: the window's own
  `openWindow`, kept when it first appears, since an action runs outside any
  view.
- **Get Running Tasks returns lines of text** (title, place, uptime), not task
  entities: a task has no identity worth keeping between two runs of a shortcut.
- **New Tab takes a folder, not a profile.** A profile parameter can follow.
  The folder parameter accepts any file: limiting it to folders
  (`supportedContentTypes`) needs macOS 15, and the app supports 14, so a file
  opens a tab in the folder holding it, as a file dropped on the Dock icon does.

