# iTERMiNAL upgrade plan

```text
 _ _____ ___ ___ __  __ _ _  _   _   _
(_)_   _| __| _ \  \/  (_) \| | /_\ | |
| | | | | _||   / |\/| | | .` |/ _ \| |__
|_| |_| |___|_|_\_|  |_|_|_|\_/_/ \_\____|   UPGRADE PLAN · 1 January 2027
```

**Goal:** deliver the six requests first, then a set of small, separate upgrades to the look, the speed and the app connections, and then your additions: a Network panel, a path view, a canvas and a task manager. All of it without changing what the app looks like by default.

**Approach:** every task is one branch and one draft pull request that a single agent can finish in a session. New behaviour that changes the look or the layout is a setting, and its default is today's look. Logic goes in Foundation-only files that CI can check, so cloud agents can do most of the work.

**Written against:** `main` at `108f351` (21 December 2026). Nothing in this plan has been built or run. Where a task predicts a speed-up, it says "expected" until the task measures it.

## Contents

1. [How to use this plan](#how-to-use-this-plan), with the prompts to paste
2. [One branch for everything](#one-branch-for-everything)
3. [Switching agents](#switching-agents)
4. [Choices that are yours](#choices-that-are-yours)
5. [House rules for every task](#house-rules-for-every-task)
6. [Standard checks](#standard-checks)
7. [Part Z: Before the first change](#part-z-before-the-first-change)
8. [Part A: Your six requests](#part-a-your-six-requests)
9. [Part B: Look and feel](#part-b-look-and-feel)
10. [Part C: Performance](#part-c-performance)
11. [Part D: App plugins](#part-d-app-plugins)
12. [Part E: New ideas](#part-e-new-ideas)
13. [Part F: iView](#part-f-iview)
14. [Part G: Network panel](#part-g-network-panel)
15. [Part H: Path view](#part-h-path-view)
16. [Part J: Saved commands](#part-j-saved-commands)
17. [Part K: Canvas](#part-k-canvas)
18. [Part M: Tasks as a manager](#part-m-tasks-as-a-manager)
19. [Part N: Data use, and the L1 to L7 map](#part-n-data-use-and-the-l1-to-l7-map)
20. [Order of work, and where you try it](#order-of-work-and-where-you-try-it)
21. [Final review](#final-review)
22. [Left out on purpose](#left-out-on-purpose)
23. [What to look at and measure on your Mac](#what-to-look-at-and-measure-on-your-mac)
24. [Sources](#sources)

## How to use this plan

This plan works with any coding agent: Claude Code, Antigravity or another. Agents review the plan, then build and merge one task at a time into one shared branch. You try the app after each phase, and do one final review before `main`.

**The work has eleven phases.** Each one ends with a stop, where you try the app. You can switch to a different agent after any task, and the end of a phase is the best moment. The plan, the status and your decisions all live in the repository, so the next agent does not need the old one's chat. Prompt 7 starts the new one.

**Phases and parts are different things.** Phases 1 to 11 say when something is done. Parts Z, A to H, J, K, M and N only sort the task cards by subject, and the letter in a task's ID is its part. Phase 2, for example, builds tasks from Part A, and Phase 5 builds Part B.

**Cloud or Mac.** Every card says where its task runs, and "Where each phase runs" lists it for each phase. Most of the building can be done in the cloud, on Linux or on a remote Mac. Six tasks and every stop need your Mac. An agent names the next task and where it runs whenever it finishes one.

**First, give the agent the plan.** Attach the Markdown file to the prompt. Task Z1 saves it in the repository as `docs/development/upgrade/PLAN.md`, and later agents read it there. From then on, the copy in the repository is the one that counts.

**Prompt 1: review the plan.** Run this once before any building, and again if a lot of code has changed since. It works in the cloud or on the Mac.

```text
Repository: https://github.com/JUPiTER-JVCK/iTERMiNAL
Read docs/development/upgrade/PLAN.md (or the attached plan), CLAUDE.md and
.claude/skills/steward/SKILL.md in full. Read them even if your tool does not
load them by itself.

Review the plan against the current code. Use the branch upgrade/all-tasks if it
exists, otherwise the latest main. Do not change any source file.
For every task check that:
  1. each file, type, function and setting it names exists, unless marked NEW
  2. the reason it gives is still true, and nobody has already done it
  3. it fits one session, and keeps to the House rules
  4. its checks would really catch a mistake

Report one table: task, OK / FIX / ASK, and one line of evidence with file:line.
List corrections as exact replacement text for the plan. Ask me anything only I
can answer, in one list. Then stop and wait for me.
```

**Prompt Z1: start the work.** Use it once, after the review. It replaces any earlier Z1 prompt.

```text
Repository: https://github.com/JUPiTER-JVCK/iTERMiNAL
I approve task Z1 (choice 1 in the attached plan). Do Z1 only.
1. Create the branch upgrade/all-tasks from the latest main and push it.
2. Do Z1 on the branch upgrade/z1-agent-rules, started from upgrade/all-tasks.
   In CLAUDE.md, say that every task branch starts from upgrade/all-tasks and
   its draft pull request targets upgrade/all-tasks, never main.
3. Agents may merge a task's pull request into upgrade/all-tasks once every check
   on it has passed. Write that in CLAUDE.md as the only exception to "never
   merge". Never merge, push, tag or release to main: only I do that.
4. Open the draft pull request into upgrade/all-tasks. When its checks pass,
   merge it. Then open the running draft pull request from upgrade/all-tasks to
   main, and leave it a draft.
5. End by telling me the next task, and whether it runs in the cloud or needs my
   Mac.
```

**Prompt 2: build one task.** Use it once per task, in the order under "Order of work, and where you try it".

```text
Repository: https://github.com/JUPiTER-JVCK/iTERMiNAL
Do task <ID> from docs/development/upgrade/PLAN.md and nothing else.
First run `uname -sm` and, on any Mac, `sysctl -n kern.hv_vmm_present`. You are
on my Mac only if they print "Darwin x86_64" and 0. Any other Mac is a remote
Mac, and Linux is the cloud. If the card says "Mac only" and you are not on my
Mac, stop before doing anything and tell me to start you there.
Read CLAUDE.md, .claude/skills/steward/SKILL.md, the plan's House rules, Standard
checks, "One branch for everything" and "Switching agents", and the task card.
Check that no open pull request or branch already has this task. If one does,
stop and tell me. Then check the card against the code. If it is wrong, already
done, or will not fit this session, stop and tell me.
Start from the latest upgrade/all-tasks, on a branch named
upgrade/<id>-<short-name>. Make your first commit the task's block in
PROGRESS.md, set to "in progress". Push it and open a draft pull request into
upgrade/all-tasks, never into main. Start its title with the task ID.
Commit and push after every step you finish, and before you stop for any reason.
When the work is done, complete the block in PROGRESS.md, with the checks you ran
and what I should try on my Mac. When every check on that last push has passed,
squash-merge it. If a check fails and you cannot fix it within this task, leave
it open, write down where you stopped, and tell me.
End your report with the next task and where it runs: in the cloud, or on my Mac.
Never touch main. Only I do that.
```

**Prompt 3: take the measurements.** This one must run on your Mac. In Claude Code, start it from a terminal in the repository folder, not from a cloud session or a remote Mac.

```text
You must be running on my own Mac, which is Intel. First run `uname -sm` and
`sysctl -n kern.hv_vmm_present`. If they do not print "Darwin x86_64" and 0,
stop and tell me.
Do tasks Z2 and A15 from docs/development/upgrade/PLAN.md, each on its own
branch from upgrade/all-tasks. Measure only, and change no app code. Ask me to
open, hide or close panels when a step needs it, and wait for my "ready" before
each measurement. Update PROGRESS.md and push as you go, as "Switching agents"
says. End with the next task and where it runs.
```

**Prompt 4: take one task out.** Use it when you try a phase and don't want something in it.

```text
Repository: https://github.com/JUPiTER-JVCK/iTERMiNAL
Take task <ID> out of upgrade/all-tasks. My reason: <reason>
First tell me which merged tasks depend on it, and wait for my answer if there
are any.
On a branch named upgrade/revert-<id>, started from upgrade/all-tasks, run
git revert --no-commit on that task's one squashed commit. Then run
git checkout HEAD -- docs/development/upgrade, so the undo does not wipe the
status and the decisions. Change no other code.
In the same pull request, set the task to "taken out" in PROGRESS.md with my
reason, and add the decision to HANDOFF.md.
Open a draft pull request into upgrade/all-tasks and merge it when every check
has passed.
```

**Prompt 5: prepare the final review.** Use it once, when you have tried the last phase you want.

```text
Repository: https://github.com/JUPiTER-JVCK/iTERMiNAL
Prepare the final review of upgrade/all-tasks, as described under "Final review"
in docs/development/upgrade/PLAN.md. Do not add features.
If main has moved, bring it in first, as "One branch for everything" says.
Check PROGRESS.md and HANDOFF.md against the merged pull requests, and correct them.
Then fill in the description of the draft pull request from upgrade/all-tasks to
main. Do not merge it. Tell me what passed, what failed, and what only I can
check on my Mac.
```

**Prompt 6: close a phase.** Use it when the last task of a phase is merged. It tells you what to try, and leaves the notes the next agent needs. Run it on your Mac if you can, because there it can also build the app for you and measure it.

```text
Repository: https://github.com/JUPiTER-JVCK/iTERMiNAL
Close phase <N> of docs/development/upgrade/PLAN.md. Build nothing new.
1. Compare PROGRESS.md with the pull requests on GitHub. Every task in the phase
   must read merged, taken out, skipped or left open. Correct what is wrong.
2. On a branch named upgrade/phase-<N>-handoff, started from upgrade/all-tasks,
   write the phase's section in HANDOFF.md, as "Switching agents" in the plan
   describes. Open a draft pull request into upgrade/all-tasks.
3. Tell me what to try on my Mac and which decisions are mine. If you are on my
   own Mac, build the app for me to try and run the COST check. If you are
   anywhere else, say that this still has to be done on my Mac. Wait for me.
4. Write down what I tried and what I decided, in my words, with the date. Update
   the tasks it changes. If I want a fix or a task taken out, leave this open
   until that is merged.
5. Merge it when every check has passed. Then stop, and tell me the next phase,
   its first task, and which of its tasks need my Mac. I start the next phase.
```

**Prompt 7: hand over to a new agent.** Use it whenever you switch, in the middle of a task too. Stop the old agent first, so two never work on the same branch.

```text
Repository: https://github.com/JUPiTER-JVCK/iTERMiNAL
You are taking over from another agent. You have not seen its chat, and you do
not need it. Work on upgrade/all-tasks. If that branch does not exist, the work
has not started: tell me and stop.
1. If you are on my Mac, first run git status, git stash list and
   git worktree list in the repository folder. Do not discard anything you find.
   If it belongs to an unfinished task, commit it on that task's branch and push.
   If you cannot tell whose it is, ask me.
2. Fetch, then read CLAUDE.md, .claude/skills/steward/SKILL.md, and in
   docs/development/upgrade: HANDOFF.md, PROGRESS.md and the plan up to and
   including Standard checks, plus "Order of work, and where you try it".
3. Find the real state. List the pull requests into upgrade/all-tasks, open and
   merged, and the upgrade/ branches with no merged pull request. Look at the
   checks on the running pull request. Compare all that with PROGRESS.md. Where
   they differ, GitHub and the code are right.
4. Find out where you are, as "Where an agent can run" in the plan says: Linux, a
   remote Mac, or my own Mac. Report in one short table: where you are running,
   what is done, what is unfinished and where it stopped, what comes next and where
   that runs, and what did not match.
5. Then carry on with one task. An unfinished task comes first: continue on its
   own branch and pull request, check what is already there against its card, and
   never force-push. If nothing is unfinished, do the next task as Prompt 2 in the
   plan says. Correct PROGRESS.md in that same pull request.
If the next task is "Mac only" and you are not on my own Mac, stop and tell me to
start you there. Do not pick another task without asking.
Also wait for me if work could be lost, if the next step is a decision of
mine, or if a phase is finished and I have not said to start the next one. An open
handoff pull request means that.
```

**These tasks only work on your Mac:** Z2 and A15 in Phase 1, C5 and C7 in Phase 4, B9 in Phase 5, and N1 in Phase 11. Start the agent in the repository folder on the Mac for them, not in a cloud session or on a remote Mac. Tasks marked ☁️→💻 can be written in the cloud and merged when their checks pass. You look at them on the Mac at the end of their phase.

**Where an agent can run.** There are three places. In this plan, "the Mac", "your Mac" and "my Mac" always mean your own Intel Mac.

| Place | How an agent can tell | What it is good for |
| --- | --- | --- |
| Linux in the cloud | `uname -s` prints "Linux" | The plan review, Z1, and writing any task that is not Mac only. It cannot build the app, so CI does that after each push. |
| A remote Mac, if your agent's service offers one | `uname -s` prints "Darwin", and either `uname -m` prints "arm64" or `sysctl -n kern.hv_vmm_present` prints 1 | The same tasks, and the better pick for those marked ☁️→💻. It can run PURE, BUILD, TESTS and LOOK before it pushes. |
| Your own Mac | `uname -sm` prints "Darwin x86_64", and `sysctl -n kern.hv_vmm_present` prints 0 | Everything. It is the only place for COST, for Mac only tasks and for the stop after each phase. |

- **No numbers from a remote Mac.** It has a different processor and is usually a virtual machine, so its figures say nothing about yours. None of them go into `BASELINE.md`.
- **Setting one up.** It needs macOS 26 with Xcode 26 or newer, as in CI. It also needs XcodeGen, in the version that `scripts/tools.env` names. If its Xcode and CI disagree, CI decides.
- **If an agent cannot tell which Mac it is on,** it asks before it measures anything.
- **What is missing there.** A fresh checkout has no btop and no superfile. Anything about those two panels goes on the "Try on the Mac" line.
- **Save often there too.** A remote machine can stop or be reset. Only what was pushed is safe.

**Tags on each card**

| Tag | Meaning |
| --- | --- |
| ☁️ Cloud | A Linux agent can write it. CI compiles and checks it on the pull request. |
| 💻 Mac only | Needs your Mac and Xcode, because it must be seen or measured. A cloud session or a remote Mac cannot do it. |
| ☁️→💻 | Write it in the cloud or on any Mac. You look at it on the Mac at the end of its phase. |
| S / M / L | One sitting / about half a day / a full day at most. An L task that runs over stops and gets split. |
| 🟩 🟨 🟥 | Low, medium or high risk of breaking something. No task here is 🟥. |

**Where each request went**

| Your request | Tasks |
| --- | --- |
| 1 and 4. Label system and app monitor stats | A1, A2 |
| 2. Right side rail, and a toggle that slightly hides the rail | A5 to A8 |
| 3. Buttons in the Spaces sidebar too large | A3, A4 |
| 5. Log and document viewer, now iView: any file, including captures | F1 to F14, then E3 and E4 |
| 6. Cost of top and superfile, with switches | A15 to A17 |
| Better look, sizing, symmetry, depth | B1 to B4, B8, B9 |
| More theme settings, glow, shadow, highlight, accents | B5 to B8, B10 to B12 |
| GPU, threading, multicore | C1 to C7 |
| Docker switch and other app plugins | D1 to D9 |
| New ideas | E1 to E5 |
| Your additions B. Network as its own panel, local map, data use by tool | G1, G2, G4 to G6, N1 to N4 |
| Your additions C. Host Lookup in the top row, path view, L1 to L7 map | G3, H1 to H4, N5 to N7 |
| Your additions D. Saved commands apart from Skills | J1, J2 |
| Your additions E. Tasks as a manager, several sessions, clear on close | M1 to M8 |
| Your additions F. Canvas | K1 to K6 |

## One branch for everything

All the work collects on `upgrade/all-tasks`. Agents merge into it. Nothing reaches `main` until you have done the final review.

```text
main               ●─────────────────────────────────────────●  one merge, by you
                    \                                       /
upgrade/all-tasks    ●────●────●──▣──●────●──▣──●────●──▣──●   ▣ you try the app
                      \  / \  /       \  /
upgrade/<id>-<name>    ●    ●          ●     one branch and one draft pull request per task
```

- **Each task:** branch from the latest `upgrade/all-tasks`, and open the draft pull request into `upgrade/all-tasks`. GitHub offers `main` as the target by default, so check it before opening.
- **Merging a task:** an agent may merge it into `upgrade/all-tasks` only after every check on it has passed. If other tasks were merged in the meantime, bring the task branch up to date first and let the checks run again. Mark it ready, then use a squash merge with the pull request's title, such as "A5: right rail", so each task is one commit that is easy to find and to take out.
- **Trying a phase:** after each phase an agent closes it with Prompt 6, and you try the app on the Mac. Agents start the next phase when you say so.
- **The running pull request:** after Z1 is merged, keep one draft pull request open from `upgrade/all-tasks` to `main`. CI runs on pull requests, on `main` and on tags, so this is what tests the combined work after every merge. If it fails, fix that before merging anything else. No agent ever marks it ready or merges it.
- **When `main` moves:** on a branch named `upgrade/sync-main`, merge the latest `main` in, and open a pull request into `upgrade/all-tasks`. Merge that one with a merge commit, not a squash. Never rebase or force-push `upgrade/all-tasks`. Do this whenever the running pull request shows a conflict, because GitHub does not run its checks until the conflict is gone.
- **Releases:** never start the "Build" workflow by hand, because that publishes a release. Any push to `main` publishes a build too, so the final merge also publishes one. The "Screenshots" workflow publishes nothing.

## Switching agents

An agent can run out of time, or you can choose another one. Nothing should be lost when that happens, so these four files in `docs/development/upgrade/` hold everything the next agent needs. Nothing that matters stays only in a chat or in one agent's own memory.

| File | What it holds | When it changes |
| --- | --- | --- |
| `PLAN.md` | This plan. After Z1, this copy counts. | When you agree that a card is wrong, the task corrects its own card. |
| `PROGRESS.md` | One block for each task, with its status | In the task's own pull request |
| `HANDOFF.md` | Your decisions, and a section for each finished phase | When you decide something, and at the end of a phase |
| `BASELINE.md` | The measurements | In Z2, A15, C5 and N1, and at the end of a phase |

**PROGRESS.md: one block for each task**

```text
### A5 · <the task's name>
- Status: not started
- Where it runs: cloud | cloud, then a look on the Mac | Mac only
- Branch and pull request:
- Steps done, and the next one:
- Checks run, with results:
- Try on the Mac:
- Notes for the next agent:
```

The status is one of: not started, in progress, merged, left open, taken out, skipped. Blocks are used instead of one table, because two tasks that change neighbouring table rows always conflict, and separate blocks do not.

- **The status travels with the code.** A task changes only its own block, in its own pull request. Its last commit sets "merged", which becomes true when the pull request is merged. So `upgrade/all-tasks` never has code whose status is missing. Only a handoff or a takeover corrects other blocks.
- **An open pull request wins over the text.** A task in progress shows on its own branch and as an open draft pull request, while `upgrade/all-tasks` still says "not started". A merged task's old branch may still exist, and is not unfinished work.
- **Say where it runs.** The block copies the card's tag in words. An agent that finds itself in the wrong place for its task stops and says so before doing anything.
- **Name what comes next.** Every report and every handoff note ends with the next task and where it runs, such as: "Next is C5. It needs your Mac, with Xcode."
- **Save often.** The first push is the task's block, before any code. After that, commit and push after every step, and before stopping. Half-finished commits are fine on a task branch, because the squash merge folds them into one.
- **Stopping early.** Write the next step and what went wrong in the block, push, and leave the draft pull request open. Another agent continues on that same branch.
- **Taken out or skipped.** The block stays, with the reason, the date and the pull request that removed it. If a skipped task's pull request is still open, close it.
- **A conflict in these files** is solved by keeping both sides, never by choosing one.

**HANDOFF.md: decisions, and one section for each phase**

```text
## Decisions
- 1 January 2027 · Z1: agents may update CLAUDE.md and push a branch per task.
- 1 January 2027 · All work goes on upgrade/all-tasks. Agents merge there once
  every check has passed. Only Gotti merges into main, after a final review.
- 1 January 2027 · Apple silicon stays supported. Measuring is done on Intel.
- 1 January 2027 · iView replaces the log viewer. The Data panel stays as it is.
- 1 January 2027 · No ODBC. iView opens SQLite files and CSV exports instead.
- 1 January 2027 · Additions B to F join the plan as phases 8 to 11.
- 1 January 2027 · The Skills panel goes. Saved commands stay, in Command Studio.
- 1 January 2027 · Agents may use a remote Mac. Measuring stays on Gotti's own Mac.

## Phase <N>: <name> · closed <date>
- Commit on upgrade/all-tasks:
- Done:
- Taken out, skipped or left open, and why:
- What Gotti tried, and the result:
- Known problems:
- Only on the Mac, not in git: <such as pictures, and their folder>
- Next task, and where it runs: <cloud, or my Mac with Xcode or iTERMiNAL>
```

A decision goes into the file before an agent acts on it, in Gotti's words and with the date. It goes in the pull request that is already open for that work, or in a small one of its own. The newest phase comes first.

## Choices that are yours

Choices 1, 10 to 13, 15 and 18 are settled. For the others, agents use the default unless you say otherwise.

| # | Choice | Default in this plan |
| --- | --- | --- |
| 1 | `CLAUDE.md` still names Web Studio as the active work and allows pushing only `refactor/web-studio`. May agents update it as in Z1? | Yes. Gotti approved this on 1 January 2027. Until Z1 is merged into upgrade/all-tasks, no other task pushes. |
| 2 | "Giving them a toggle" in request 2: which rails can tuck away? | Both the left and the right rail, each with its own switch. |
| 3 | What starts on the right rail? | Containers, btop, superfile, Environment and Data, minus any you already pinned on the left. |
| 4 | Sidebar heading button at Large density | 24 pt tile with a 14 pt icon. Today it is 28 pt with 17 pt. |
| 5 | Should btop stop after 10 seconds out of sight? | Yes, with a switch to keep it running. It restarts when shown, and loses its current filter and sort. |
| 6 | "top" in request 6 | Read as the btop panel. The app never runs Apple's `top`. A15 measures all three. |
| 7 | GPU drawing on by default? | No. It stays off until C5 has numbers from your Intel Mac. |
| 8 | Should new settings travel in backups (`.iterminal` files)? | No. `CLAUDE.md` forbids changing the archive format. |
| 9 | New keyboard shortcuts for the new features | None. They go in the command palette, and you can ask for keys later. |
| 10 | Who merges finished tasks into upgrade/all-tasks? | The agents, once every check has passed. Gotti decided this on 1 January 2027. Only Gotti merges into main. |
| 11 | Does Apple silicon stay supported? | Yes. Leaving it out would not save work, because CI builds both types side by side and the release is made from both. Settled on 1 January 2027. Your Intel Mac is the one that gets measured. |
| 12 | Should iView take the place of the log viewer? | Yes. Gotti approved this on 1 January 2027. The Data panel stays as it is. |
| 13 | Should iView connect to databases through ODBC? | No. It needs drivers and logins. iView opens SQLite files and CSV exports instead. Settled on 1 January 2027. |
| 14 | Where does the path view live? | In the Network panel, with a "Show Path" button in Web Studio's Host Lookup. Your note put it in Web Studio, but Network is becoming a panel of its own. |
| 15 | May the Skills panel go? | Yes. Gotti asked for this on 1 January 2027. Saved commands stay in Command Studio, and work as they do today. |
| 16 | Does closing a panel clear it? | Not at first. It is a setting, and cleared things can be brought back. You decide the default when you try Phase 10. |
| 17 | Does Command Studio open with an empty line? | Yes, with the example shown in grey. Today the example is filled in after every launch. |
| 18 | May agents work on a remote Mac? | Yes, for building, testing and looking. Gotti approved this on 1 January 2027. Measuring and Mac only tasks stay on your own Mac. |

## House rules for every task

**From you**

- Keep the current styles and theming. A new setting's default must look exactly like today. The only intended default changes are A1, A3, A4, A16, B2 and B3, and from your additions G2, G3, J2, M3 and M8.
- Nothing that breaks the app, slows it down or takes several days.
- If unsure, ask.

**From the repository (`CLAUDE.md` and `.claude/skills/steward/SKILL.md`)**

Read both files yourself. Some agents do not load them. The repository also has a guard that blocks tests on the real tree, but it only works inside Claude Code. **With any other agent, nothing but this rule protects your real data.**

- Never run `xcodebuild … test` on the real tree. It touches your real preferences, history and Keychain. Use the mirror in Standard checks.
- Never run `UIQATests` or `ui-qa/capture.sh` without your go-ahead. They take over the mouse and keyboard.
- Never merge, tag, release or push to `main`. Only Gotti does that.
- The one exception to "never merge": a task's own pull request into `upgrade/all-tasks`, after every check on it has passed.
- Where the steward file says `main`, such as for conflicts, use `upgrade/all-tasks` for these tasks.
- Never rename a stored key, an enum raw value, a command ID or the archive format. Adding a new one is fine.
- Never commit `Resources/Info.plist`. Stage files by name.
- Never say a build or test passed unless it ran in that session.

**For this plan**

- macOS 14 stays the minimum. Both Intel and Apple silicon must build and behave. No new package dependency.
- No change may alter a terminal's column or row count by itself. The program inside gets a resize signal each time, and full-screen tools redraw. When a setting does change the width, hold the sizes with `SeamDrag.begin()` and `SeamDrag.end()` so there is one resize.
- Movement goes through `Motion`, which already respects Reduce Motion.
- Colours come from `Theme`, `PanelInk` or `Color.ink(_:)`. No new hex values in views.
- No timer runs for something that is not on screen.
- Update your task's block in `docs/development/upgrade/PROGRESS.md` in the same pull request. Commit and push after every step.
- Before starting, check where you are running, and that your card allows it. End every report with the next task and where it runs.
- Write every decision Gotti makes in `docs/development/upgrade/HANDOFF.md` before acting on it.

**How to add a setting (used by many cards)**

1. In `Settings/AppSettings.swift`, add `@Published var name: Type { didSet { defaults.set(name, forKey: "name") } }` in the right `MARK` group.
2. Read it in `init` with a fallback to the default. Add the default to `resetToDefaults`.
3. Add the control to the named page under `Settings/`, with one line of help text in the style of its neighbours.
4. Leave `Backup/WorkspaceArchive.swift` alone (choice 8).

All source paths below start at `Sources/iTERMiNAL/` unless they start with another top folder. **NEW** marks a file or name that does not exist yet.

## Standard checks

**PURE: the logic checks.** Every pull request runs them in the CI job "Checks (macOS)". On any Mac:

```bash
files=()
while IFS= read -r f; do case "$f" in ''|'#'*) ;; *) files+=("$f");; esac; done \
  < scripts/input-logic-check/sources.txt
swiftc -o /tmp/input-logic "${files[@]}" && /tmp/input-logic
```

A new Foundation-only file must be added to `scripts/input-logic-check/sources.txt`. Its checks go in `scripts/input-logic-check/main.swift` as a `checkSomething()` function that is called right after it. First watch the new check fail, then make it pass.

**BUILD: both processor types before a merge.** CI builds both on the pull request, and that must pass before the merge. On any Mac, build only for its own processor while you work, because that is faster:

```bash
xcodegen generate && xcodebuild -project iTERMiNAL.xcodeproj -scheme iTERMiNAL \
  -configuration Debug -destination 'platform=macOS' ONLY_ACTIVE_ARCH=YES \
  CODE_SIGNING_ALLOWED=NO build
```

A build like this never replaces the CI check. Release builds for measuring, or for trying the app on your Mac, may also be for its own processor only.

**TESTS: in the mirror only.** The mirror is a copy with its own preferences and data.

```bash
ui-qa/mirror.sh "$PWD" /tmp/iterm-<task>
cd /tmp/iterm-<task>
xcodebuild -project iTERMiNAL.xcodeproj -scheme iTERMiNAL -destination 'platform=macOS' \
  CODE_SIGNING_ALLOWED=NO -skip-testing:UIQATests test
```

**LOOK: see it.** On any Mac, build and open the mirror copy, never the real one. On Linux, run the `Screenshots` workflow on the branch and open its pictures. Look in one dark theme, one light theme, all three densities, and a 900 × 560 window. Write whatever the agent could not see on the "Try on the Mac" line of the task in PROGRESS.md. That does not hold up the merge, because Gotti checks it at the end of the phase.

**COST: measure it.** Run `scripts/measure-cpu.sh` from Z2 on the same Mac with the same window. For one task, compare upgrade/all-tasks without it and with it. For a phase and for the final review, compare with the Z2 baseline. An agent in the cloud or on a remote Mac leaves this for the end of the phase.

## Part Z: Before the first change

### Z1. Point the agent rules at this work

☁️ Cloud · S · 🟩 · Performance: none · **Approved by Gotti on 1 January 2027 (choice 1)**

**Why.** The Web Studio work is merged, but `CLAUDE.md` still sends every agent there.

**Files.** Modify `CLAUDE.md`. Add `AGENTS.md` (**NEW**) and, in `docs/development/upgrade/`, `PLAN.md` (**NEW**, this document), `PROGRESS.md` (**NEW**) and `HANDOFF.md` (**NEW**).

- [ ] Create `upgrade/all-tasks` from the latest `main`, with no changes, and push it. Then start the branch `upgrade/z1-agent-rules` from it.
- [ ] Replace the opening pointer with: "Active work: the upgrade plan in docs/development/upgrade/PLAN.md. Read its House rules and your one task card. Status is in docs/development/upgrade/PROGRESS.md. Decisions and handoffs are in docs/development/upgrade/HANDOFF.md. Taking over from another agent? Follow Prompt 7 in the plan."
- [ ] Replace the push rule with: "Never merge, push, tag or release to main: only the owner does that. Start each task from `upgrade/all-tasks`, on a branch named `upgrade/<task-id>-<short-name>`, and open a draft PR into `upgrade/all-tasks`, never main. The only exception to never merging: an agent may merge a task's PR into `upgrade/all-tasks` once every check on it has passed. Never start the Build workflow by hand: it publishes a release."
- [ ] Add to the rule on starting requests: "Exception: a status check of an integration whose switch is on, to this Mac only (a local command, a Unix socket or a loopback address), while its panel or settings page is on screen or the app is in front."
- [ ] Replace "the exact swiftc file list in build.yml" with "the list in scripts/input-logic-check/sources.txt", which is where the list now lives.
- [ ] Add `AGENTS.md` (**NEW**) at the top of the repository, with one line: "Read CLAUDE.md and .claude/skills/steward/SKILL.md before doing anything. They apply to every coding agent." Many agents look for that file name.
- [ ] Create `PROGRESS.md` with one block for every task in this plan, in the order of work, and `HANDOFF.md` with the decisions so far. Use the two forms under "Switching agents". Set Z1's own block to "merged" in the last commit.
- [ ] Add under "Always": "Upgrade tasks: update your task's block in docs/development/upgrade/PROGRESS.md in the same PR. Commit and push after every step, and before you stop. Write the owner's decisions in docs/development/upgrade/HANDOFF.md. End every report with the next task and whether it needs the owner's Mac. Never leave anything the next agent needs only in a chat."
- [ ] Replace "One phase per session; stop for owner approval at the end of each phase" with: "One upgrade task at a time. Stop for the owner at the end of each phase in the upgrade plan."
- [ ] Replace "Update PROGRESS / VALIDATION / DEPENDENCIES / DECISIONS with exact evidence" with: "For Web Studio changes only: update PROGRESS, VALIDATION, DEPENDENCIES and DECISIONS in docs/development/web-studio/, and end with the web-studio-reviewer subagent." Remove the separate line about that subagent.
- [ ] In the build command, change `ONLY_ACTIVE_ARCH=NO` to `ONLY_ACTIVE_ARCH=YES`, and add after it: "That builds for this Mac's processor only, which is faster while you work. CI must pass for both Intel and Apple silicon before a merge."
- [ ] In the rule on raw IDs and keys, write the full path, docs/development/web-studio/DEPENDENCIES.md §2. That rule still covers every task.
- [ ] When every check has passed, merge it into `upgrade/all-tasks`. Then open the running draft pull request from `upgrade/all-tasks` to `main`.

**Leave alone.** What every other "Never" line says, the hook, and everything in `docs/development/web-studio/`.

**Done when.** The diff touches only those five files, PROGRESS.md has a block for all 93 tasks, it is merged into upgrade/all-tasks, and the running draft pull request is open.

### Z2. Record a baseline

💻 Mac only · M · 🟩 · Performance: none

**Why.** Your rule is "no slower". That needs numbers from before. Your Mac is Intel, which is the harder case for drawing and has fewer fast cores, so it is the right place to measure.

**Files.** Add `scripts/measure-cpu.sh` (**NEW**) and `docs/development/upgrade/BASELINE.md` (**NEW**).

The script takes a number of seconds and process names. It reads each process's total processor time twice and prints the average over that period. The `%cpu` column of `ps` is a fading average on macOS, so it is not used. The script needs no password.

```bash
#!/usr/bin/env bash
# usage: scripts/measure-cpu.sh 60 iTERMiNAL btop spf top
# 100% is one core busy the whole time.
set -euo pipefail
secs="${1:?seconds}"; shift
cpu() { ps -o time= -p "$1" 2>/dev/null |
  awk '{n=split($1,t,":"); s=0; for(i=1;i<=n;i++) s=s*60+t[i]; print s}'; }
pids=(); names=(); start=()
for name in "$@"; do
  for pid in $(pgrep -x "$name" || true); do
    pids+=("$pid"); names+=("$name"); start+=("$(cpu "$pid")")
  done
done
[ "${#pids[@]}" -gt 0 ] || { echo "none of those are running" >&2; exit 1; }
sleep "$secs"
for i in "${!pids[@]}"; do
  end="$(cpu "${pids[$i]}")"
  rss="$(ps -o rss= -p "${pids[$i]}" 2>/dev/null || true)"
  [ -n "$end" ] || { echo "${names[$i]} ended"; continue; }
  awk -v n="${names[$i]}" -v a="${start[$i]}" -v b="$end" -v s="$secs" -v m="$rss" \
    -v p="${pids[$i]}" \
    'BEGIN{printf "%-10s pid %-6s %6.2f%% of one core  %6.0f MB\n", n, p, (b-a)/s*100, m/1024}'
done
```

- [ ] Write down the Mac model, processor, graphics, memory and macOS version: `sysctl -n hw.model machdep.cpu.brand_string hw.physicalcpu hw.memsize; sw_vers; system_profiler SPDisplaysDataType`.
- [ ] For the first numbers, measure the iTERMiNAL you normally use, and write down its version. It already contains btop and superfile, and a fresh checkout does not. For before and after comparisons, use two **Release** builds in the mirror.
- [ ] Also measure a Release build of the commit that `upgrade/all-tasks` started from, and write down that commit. Every phase and the final review compare with this one. If `main` is brought in later, measure that `main` too.
- [ ] Keep the window in front at 1440 × 900, on mains power. Let it settle for a minute, then measure 60 seconds three times and keep the middle value. If two copies are running, the script prints both with their process IDs.
- [ ] Measure: idle with one shell; idle with the window minimised; typing in the composer; `yes | head -n 2000000`; scrolling a long file in `less`; 20 open tabs idle.
- [ ] Record the same with GPU rendering on (Settings → Terminal → Performance).
- [ ] Take before pictures of the sidebar at all three densities, the status bar, the rail and the Settings pages, in one dark and one light theme. Keep them in a folder on your Mac that is not under /tmp.

**Done when.** `BASELINE.md` holds the table, the commands, the pictures' names and their folder.

## Part A: Your six requests

```text
      TODAY                                        AFTER PART A
┌──┬─────────┬──────────────────┐        ┌──┬─────────┬───────────────┬──┐
│⌂ │ Spaces  │                  │        │⌂ │ Spaces  │               │▣ │ right rail (A6)
│▤ │ Project▮│   terminal       │        │▤ │ Project▪│   terminal    │▤ │ smaller button (A3)
│• │         │                  │        │• │         │               │◔ │
│• ├─────────┼──────────────────┤        │• ├─────────┼───────────────┤• │
│▁ │CPU  RAM │ CPU RAM GPU NET  │        │▁ │APP C R  │ MAC C R G N   │⋯ │ named groups (A1)
└──┴─────────┴──────────────────┘        └──┴─────────┴───────────────┴──┘
```

### A1. Name the two sets of figures

☁️→💻 · S · 🟩 · Performance: none · Requests 1 and 4

**Why.** The sidebar footer and the status strip both say "CPU" and "RAM". One is the app and the other is the whole Mac. Only a tooltip tells them apart.

```text
before   ● CPU 4%  RAM 412 MB   │            CPU 18%  RAM 61%  GPU 7%  NET 12 KB/s
after    ● APP  CPU 4%  RAM 412 MB   │   MAC  CPU 18%  RAM 61%  GPU 7%  NET 12 KB/s
```

**Files.** Modify `Chrome/SidebarView.swift` (`SidebarStatusRow`, `MetricReadout`) and `App/MainWindowView.swift` (`SystemMetricsReadout`).

**Produces.** `struct MetricGroupLabel: View { let title: String; let theme: Theme }` (**NEW**, beside `MetricReadout`).

- [ ] Draw the group name at 9 pt semibold in `theme.textSecondary`, with a 1 × 10 pt `theme.surfaceBorder` line after it. No accent colour, so the numbers stay the brightest thing.
- [ ] Use "APP" in the sidebar and "MAC" in the strip. In the sidebar's middle-width layout show "APP 4% · 412 MB".
- [ ] Update tooltips to open with "iTERMiNAL is using" and "This Mac is using". Keep `system.detailText`.
- [ ] Set accessibility labels: "iTERMiNAL CPU 4 percent", "This Mac CPU 18 percent".

**Leave alone.** Both samplers, the strip's height (`WindowChrome.bottomStripHeight`, 28) and the order in which `StatusStrip` gives things up.

**Check.** BUILD, then LOOK: at 900 × 560 with the sidebar open, no text is cut and a failed command still shows before the figures.

### A2. Give the app's figures a switch, and keep them when the sidebar is closed

☁️→💻 · S · 🟩 · Performance: none, and less when switched off · After A1

**Why.** "System monitor" has a switch but the app's own figures do not. They also vanish when the Spaces panel closes.

**Files.** Modify `Settings/AppSettings.swift`, `Settings/SettingsDetailViews.swift` (section "Status"), `Chrome/SidebarView.swift` and `App/MainWindowView.swift` (`DetailView`, `DetailBottomStrip`).

**Produces.** `AppSettings.showAppMetrics: Bool`, key `showAppMetrics`, default `true`.

- [ ] Add the setting above "System monitor" and call it "App monitor". Rename nothing else.
- [ ] Show the APP group in `SidebarStatusRow` when it is on.
- [ ] Show the APP group in `DetailBottomStrip`, before the MAC group, only when `railPanelOpen` is false or the panel floats (`railPanelPinned` is false).
- [ ] Add `(showAppMetrics && (!railPanelOpen || !railPanelPinned))` to the test in `DetailView` that removes the strip when everything on it is off. The strip must not stay when App monitor is the only item on and the sidebar already shows APP.
- [ ] `ProcessMetrics` counts its viewers. Call `start()` and `stop()` once from the strip, as the system figures do, and stop the call in `MainWindowView.onAppear` when the switch is off.

- [ ] When the switch is off, leave the "iTERMiNAL itself" line out of the MAC tooltip, because nothing updates it.

**Leave alone.** `ProcessMetrics` itself.

**Check.** BUILD. LOOK: open and close the sidebar, and the figures move between the two places without a flash. With both switches off, COST shows no increase.

### A3. Bring the Spaces sidebar buttons back into proportion

☁️→💻 · S · 🟩 · Performance: none · Request 3, choice 4

**Why.** In your screenshot the button is 28 pt with a 17 pt icon beside a 12 pt title. That is exactly `InterfaceDensity.large`. Commit `fc3648a` enlarged the icons because they were "small enough to hide behind the pointer", but the title stayed at 12 pt. Apple's sidebar guidance scales row height, text and icon together.

```text
                 Compact            Regular            Large
today     tile/icon/title 22/13/12   24/15/12          28/17/12
plan                      22/12/12   22/13/12          24/14/13
icon ÷ title              1.08→1.00  1.25→1.08         1.42→1.08
```

**Files.** Modify `Chrome/FrameStyle.swift` (`InterfaceDensity`), `Chrome/SidebarView.swift` (`SidebarHeaderButton`, `RowIconButton`, `SidebarSectionHeader`) and `scripts/input-logic-check/main.swift` (`checkVisualDesignMetrics`).

**Produces.** `InterfaceDensity.headerTarget: CGFloat` = 22 / 22 / 24, `headerTitle: CGFloat` = 12 / 12 / 13, and `headerGlyph` changed to 12 / 13 / 14.

- [ ] Write the checks first: for every density, `headerTarget >= 22`, `headerTarget <= actionTarget`, `headerGlyph / headerTitle` between 1.0 and 1.15, and `headerGlyph >= 12` so the old complaint stays fixed.
- [ ] Give `RowIconButton` an optional `target: CGFloat?`, which `SidebarHeaderButton` sets to `headerTarget`. Row buttons keep `actionTarget`.
- [ ] Draw the section title at `headerTitle`.
- [ ] Line the icon up with the rows: trailing padding is `WindowChrome.sidebarContentInset − (headerTarget − headerGlyph) / 2`, so the icon, not its tile, sits 17 pt from the edge.

**Leave alone.** `actionRowHeight`, `workspaceRowHeight`, `actionTarget`, `rowGlyph`, and the 40 pt rail icons.

**Check.** PURE, BUILD. LOOK at all three densities. The hover face must still show around the pointer.

### A4. Use one button style across the sidebar

☁️→💻 · S · 🟩 · Performance: none · After A3

**Why.** Search and pin in the Spaces header are fixed at 12 pt in a 22 pt frame. They ignore density and show no hover face, unlike the buttons below them.

**Files.** Modify `Chrome/SidebarView.swift` (`header(theme:)`, `searchField(theme:)`, `SidebarStatusRow`).

- [ ] Draw search, pin and clear-search with `SidebarHeaderButton`. Add an `isActive` flag for the filled pin, and keep its `symbolBounce`.
- [ ] Draw the footer's "?" button with the same hover face.
- [ ] Space the header buttons 4 pt apart and use the trailing formula from A3.
- [ ] Keep every label, tooltip and shortcut word for word.

**Check.** BUILD. LOOK: header, section and footer buttons share one size, one hover face and one right edge.

### A5. Right rail, part 1: the rules

☁️ Cloud · S · 🟩 · Performance: none · Request 2

**Files.** Modify `Chrome/RailModel.swift` and `scripts/input-logic-check/main.swift`. Point `WindowChrome.railWidth` in `Chrome/WindowChrome.swift` at the new constant.

**Produces.**

```swift
enum RailSide: String { case left, right }
enum RailPresence: String, CaseIterable { case off, shown, tucked }

enum RailLayout {
    static let width: CGFloat = 56
    static let tuckedWidth: CGFloat = 14
    static func reserved(_ presence: RailPresence) -> CGFloat                 // 0, 56, 14
    static func cardTrailing(right: RailPresence, frameGap: CGFloat) -> CGFloat // gap when off, else 0
}
// in RailItem
static let defaultRight: [RailItem] = [.containers, .btop, .superfile, .environment, .data]
// in RailPins
static func placing(_ item: RailItem, on side: RailSide, left: [RailItem], right: [RailItem])
    -> (left: [RailItem], right: [RailItem])
static func seedingRight(left: [RailItem]) -> [RailItem]
```

- [ ] Check: placing an item on one side takes it off the other and adds it last. Placing it where it already is changes nothing. Home and Spaces never move.
- [ ] Check: `seedingRight` drops anything already on the left and keeps the order.
- [ ] Check: `decode(encode(x)) == x` still holds for both lists.

**Leave alone.** `RailItem` raw values, `defaultPinned`, `addingPanelButtons`.

**Check.** PURE, BUILD.

### A6. Right rail, part 2: draw it, with a setting

☁️→💻 · L · 🟨 · Performance: none when off, one more column of icons when on · After A5

**Files.** Modify `Chrome/WindowFrame.swift` (`SidebarRail`, `RailButton`, `RailIconLabel`, `RailMoreMenu`, `TopBar`), `App/MainWindowView.swift` (`MainWindowView`, `contentCard`), `Settings/AppSettings.swift` and `Settings/SettingsDetailViews.swift`.

**Produces.** `SidebarRail(side: RailSide)`. Settings `rightRailPresence` (default `.off`), `leftRailPresence` (default `.shown`, never `.off`) and `rightRailPinnedItems: [String]`.

- [ ] Give `SidebarRail` a `side`. Home, Spaces and the dock button stay on the left. The right rail holds its pinned items and a "···" button at the bottom, level with the left one.
- [ ] Mirror the open mark: on the right rail `RailIconLabel` draws its 2 pt capsule on the trailing edge. Menus open towards the window (`arrowEdge: .leading`).
- [ ] Use `RailLayout.cardTrailing` for the card's trailing padding in `contentCard`.
- [ ] With the right rail on, set the top bar's trailing padding to 14, so its last 28 pt button is centred over the 56 pt rail. Confirm the button's width first.
- [ ] Add a section "Rails" to Settings → Appearance: "Right rail" (Off, Shown). When it is first turned on with nothing stored, fill it with `seedingRight`.
- [ ] Wrap the change in `SeamDrag.begin()` and `SeamDrag.end()` as `holdTerminalSizes()` does.

**Leave alone.** What a rail click does (`RailNavigation.open`), and the left rail's look.

**Check.** BUILD. LOOK with the setting off: pictures match Z2 exactly. With it on: run `stty size` in a shell, and it changes once. Look at 900 × 560 with the sidebar and a panel open.

### A7. Right rail, part 3: choose what sits where

☁️→💻 · M · 🟩 · Performance: none · After A6

**Files.** Modify `Chrome/WindowFrame.swift` (`RailMoreMenu`, `RailMoreRow`, `railButton`), `Settings/AppSettings.swift` and `Settings/PanelsSettingsViews.swift`.

- [ ] Add `AppSettings.placeRailItem(_:on:)`, built on `RailPins.placing`. `toggleRailPin(_:)` keeps its meaning for the left rail.
- [ ] Add a right-click menu to each pinned icon: "Move to Right Rail" or "Move to Left Rail", "Remove from Rail", "Move Up", "Move Down".
- [ ] In each rail's "···" menu the pin belongs to that rail. An item on the other rail shows "on the left" or "on the right".
- [ ] While the right rail is off, hide the "Move to Right Rail" choice.
- [ ] Make "Pin Command Studio to the rail" in settings read both lists.

**Check.** PURE for the order rules, BUILD, LOOK. Quit and reopen: both rails come back in order.

### A8. Tuck a rail behind the terminal

☁️→💻 · L · 🟨 · Performance: none at rest · After A6, choice 2

**Why.** This is the "slightly hides the rail behind the terminal window" part. VS Code and JetBrains let you hide their bars. Zen Browser users asked for a hover reveal, and also complained when it popped out by accident, so the delay matters.

```text
shown                   tucked                    tucked, pointer at the edge
┌──────────────┬────┐   ┌───────────────────┬─┐   ┌───────────────┬────┬─┐
│   terminal   │ ▣  │   │     terminal      │▏│   │   terminal    │ ▣  │ │
│              │ ▤  │   │   (card on top,   │▏│   │ (same size,   │ ▤  │ │
│              │ ◔  │   │    soft shadow)   │ │   │  not resized) │ ◔  │ │
└──────────────┴────┘   └───────────────────┴─┘   └───────────────┴────┴─┘
     56 pt                     14 pt                  rail floats over the card
```

**Files.** Add `Chrome/RailReveal.swift` (**NEW**, Foundation only). Modify `Chrome/WindowFrame.swift`, `App/MainWindowView.swift`, `Settings/SettingsDetailViews.swift` and `Chrome/CommandPalette.swift`.

**Produces.**

```swift
struct RailReveal: Equatable {
    static let openDelay: TimeInterval = 0.12
    static let hideDelay: TimeInterval = 0.6
    private(set) var isOpen = false
    mutating func pointer(inside: Bool, at time: TimeInterval)
    mutating func focus(inside: Bool)          // keyboard focus or an open menu holds it open
    mutating func tick(at time: TimeInterval)
}
```

- [ ] Check: a pointer that crosses in under 0.12 s opens nothing. Leaving and returning within 0.6 s keeps it open. Focus or an open "···" menu keeps it open.
- [ ] Tucked, the layout reserves 14 pt. The full 56 pt rail sits under the card, and the card casts the `Elevation.pane` shadow on it. Icons fade out, and only the open marks show in the sliver.
- [ ] Revealed, the rail floats over the card with the floating sidebar's shadow. **The card's width must not change.**
- [ ] Clicking the sliver pins the rail back to Shown.
- [ ] Settings → Appearance → Rails: Left (Shown, Tucked) and Right (Off, Shown, Tucked). Add palette actions "Tuck Left Rail" and "Tuck Right Rail".
- [ ] With Reduce Motion on, fade instead of sliding. With VoiceOver on, keep the rail shown.
- [ ] Keep the window's own resize edge working. The outer 4 pt of the sliver stays free.

**Check.** PURE, BUILD. Run `stty size` before, during and after a reveal: the same numbers each time. COST at rest matches the baseline.

**A9 to A14 are not used.** They were the first version of the log viewer. iView in [Part F](#part-f-iview) replaces them, and the other numbers stay the same.

### A15. Measure top, btop and superfile

💻 Mac only · S · 🟩 · Performance: none · Request 6, after Z2

**Files.** Modify `docs/development/upgrade/BASELINE.md` only.

**What the code already shows**

| Program | Starts | While hidden | Expected cost |
| --- | --- | --- | --- |
| btop (the panel) | When its panel opens | **Keeps running** | Every 2 seconds it reads every process and redraws. The real cost of the three |
| superfile (the panel) | When its panel opens | Keeps running, and keeps your place | Near nothing at rest. No refresh timer was found in its source |
| Apple's `top` | Never, unless you type it | Not applicable | Only while you run it |
| MAC figures in the status bar | When switched on | Off means no sampling | One small sample every 2 seconds |

**Hidden and closed are different.** Pressing ⌥⌘P or ⌥⌘S again, or the panel's own close button, closes the panel, and that ends the program (`dockLayout` changes, then `stopToolSession`). Hiding means putting the whole panel area away with the `‹` / `›` button at the top right (`closeRightRegion`), or filling the area with another panel. The program keeps running then. Use the `‹` / `›` button for every "hidden" row below.

- [ ] Before each "hidden" row, run `pgrep -lx btop` or `pgrep -lx spf` to confirm that the program is still there.
- [ ] Run `scripts/measure-cpu.sh 60 iTERMiNAL btop spf top` in each state below. Repeat three times and keep the middle value.

| State | iTERMiNAL | btop | spf | top |
| --- | --- | --- | --- | --- |
| No panel open | | n/a | n/a | n/a |
| btop showing | | | n/a | n/a |
| btop, area hidden with ‹ › | | | n/a | n/a |
| superfile showing, untouched | | n/a | | n/a |
| superfile, area hidden with ‹ › | | n/a | | n/a |
| `top -s 2` in a normal tab | | n/a | n/a | |
| btop showing, GPU rendering on | | | n/a | n/a |

- [ ] Add the table and one sentence of conclusion to `BASELINE.md`.

**Done when.** The table is full and says whether A16 is worth keeping. Then stop: Gotti reads the numbers and decides on A16 at the end of phase 1.

### A16. Stop btop when nobody can see it

☁️→💻 · M · 🟨 · Performance: expected to save all of hidden btop's cost · After Gotti's yes on the A15 numbers, choice 5

**Files.** Add `Terminal/HiddenToolPolicy.swift` (**NEW**, Foundation only). Modify `Workspace/WorkspaceStore.swift`, `Settings/AppSettings.swift`, `Settings/SettingsDetailViews.swift` (`GeneralSettingsView`) and `README.md` (the `tool.started` / `tool.stopped` row).

**Produces.** `HiddenToolPolicy.grace = 10` seconds, and `static func stops(isMonitor: Bool, onScreen: Bool, poppedOut: Bool, keepRunning: Bool, hiddenFor: TimeInterval) -> Bool`. Setting `keepBtopRunning`, default `false`.

- [ ] Check every combination. Only a monitor that is off screen, not popped out, not kept, and hidden for 10 seconds or more is stopped.
- [ ] On screen means `rightRegionOpen` is true and `effectiveDockLayout` contains the panel. Popped out means `PoppedPanels.shared.contains(.btop)`.
- [ ] Start one delayed work item when btop goes off screen. Cancel it when btop returns. Call the existing `stopToolSession(.btop)`.
- [ ] Do not add restart code. `ToolPanelView.onAppear` already calls `ensureToolSession`.
- [ ] Add a section "Tools that come with the app" to Settings → General with "Keep btop running while hidden".

**Leave alone.** superfile, which would lose its folder and selection. Do not pause btop with a stop signal: a paused process also ignores the signal that should end it.

**Check.** PURE, BUILD. Hide the region for 15 seconds and `pgrep -x btop` finds nothing. Show it, and btop is back. Pop it out, hide the region, and it keeps running.

### A17. On and off switches for btop and superfile

☁️→💻 · M · 🟩 · Performance: none while panels are closed · After A16, or once Gotti skips A16

**Why.** A switch saves nothing while a panel is closed, because closed already means stopped. It is still useful: it clears the tool from every menu and stops a saved layout from starting it at launch.

**Files.** Modify `Settings/AppSettings.swift`, `Settings/SettingsDetailViews.swift`, `Chrome/RailModel.swift`, `Chrome/WindowFrame.swift`, `Chrome/PanelsMenu.swift`, `Chrome/CommandPalette.swift`, `App/MainWindowView.swift` (`PanelPicker`, `LandingView`), `App/iTERMiNALApp.swift` and `Workspace/WorkspaceStore.swift`.

**Produces.** `btopEnabled` and `superfileEnabled`, both default `true`. `RailPins.visible(_ items: [RailItem], hidden: Set<RailItem>) -> [RailItem]`.

- [ ] Check that `visible` keeps order and that stored pins are not changed, so turning a tool back on restores its place.
- [ ] Turning a tool off calls `closePanel`, which stops it, and hides it from both rails, both "···" menus, the panels menu, the picker, Home, the palette and the menu bar's commands.
- [ ] `openPanel` and `ensureToolSession` refuse a tool that is off. A saved layout with it opens without it.
- [ ] Put both switches in "Tools that come with the app", with the line: "Off removes it from every menu. A closed panel uses no processor time either way."

**Check.** PURE, BUILD. Switch btop off with its panel open: the panel closes and `pgrep -x btop` is empty. Relaunch, and it stays off.

## Part B: Look and feel

What the audit of `App`, `Chrome`, `Workspace`, `Settings` and `Panels` found:

| Measure | Today | Target |
| --- | --- | --- |
| Corner sizes typed by hand | 14 different values. Most used: 8, 7, 5, 6, 10 | 5, 7 and 10 from `ChromeCorner`, plus named exceptions |
| Text sizes typed by hand in `App`, `Chrome`, `Workspace` | 20 different values | Five named sizes, plus named exceptions |
| Status colours that ignore the theme | About 60 lines | None in the window's own interface |
| Accent used for | Badges, focus rings, main buttons, tints | The same, plus separate choices per area |

### B1. Name the sizes, and stop new odd ones

☁️ Cloud · M · 🟩 · Performance: none

**Files.** Modify `Chrome/FrameStyle.swift`. Add `scripts/ui-tokens-check.py` and `scripts/ui-tokens-baseline.json` (both **NEW**). Modify `.github/workflows/build.yml` (one step in the `checks` job).

**Produces.** `enum ChromeType { static let caption = 10, label = 11, body = 12, title = 13, heading = 15 }` as `CGFloat`.

- [ ] The script counts typed-in `cornerRadius:` and `.system(size:` numbers per file and compares them with the baseline file. More than before fails, fewer passes.
- [ ] Replace only exact matches, so no pixel moves: corners 5, 7 and 10, and the five text sizes, in `Chrome/` and `App/MainWindowView.swift`.
- [ ] Update the baseline in the same pull request.

**Leave alone.** Corners 6, 8, 12 and 14, which B9 judges by eye, and everything under `Bytes/` and `ByteTools/`.

**Check.** The script passes, and fails on a test line you then remove. BUILD. LOOK: pictures match Z2.

### B2. Status colours follow the theme: window and panels

☁️→💻 · S · 🟩 · Performance: none

**Why.** Plain green, orange and red are not adjusted for contrast. `Color.ink(_:)` already gives a version that reads on all ten themes.

**Files.** Modify `Chrome/SidebarView.swift`, `Chrome/RemotePortsView.swift`, `Chrome/ErrorAssistViews.swift`, `Chrome/ComposerBar.swift`, `Chrome/ComposerChat.swift`, `App/MenuBarItem.swift`, `App/MainWindowView.swift` (the running dot, `0x3FB68B`), `CommandCenter/CommandCenterView.swift`, `Panels/ContainersPanel.swift`, `Panels/EnvironmentPanel.swift`, `Automations/AutomationsView.swift` and `AI/AssistantRequestReview.swift`.

- [ ] Running, connected and passed become `.ink(.good)`. Warnings become `.ink(.caution)`. Failures become `.ink(.danger)`.
- [ ] Keep the shape or word beside each colour, so meaning never rests on colour alone.

**Leave alone.** The blue busy dots (B6), the coloured Home icons, the before and after colours in `AssistantCommandComparisonSheet`, and data colours in `StructureTreeView` and the Bytes tools.

**Check.** BUILD. LOOK in three light themes, where the change shows most.

### B3. Status colours follow the theme: Settings

☁️ Cloud · S · 🟩 · Performance: none · After B2

**Files.** The `.orange`, `.red` and `.green` styles in `Settings/`: `ConnectionTestView`, `SettingsDetailViewsTerminalExtras`, `AISettingsView`, `SettingsDetailViewsConnections`, `SettingsDetailViewsConnectionsExtras`, `SettingsDetailViewsBackup`, `RemoteServicesSettingsView`, `HTTPClientSettingsView`, `BackgroundTunnelsSection`, `SSHKeysSection`, `ProfilesSection` and `ProxmoxSettingsView`.

- [ ] Apply the same mapping as B2. Leave `FrameStyle` names and the selection colour's default alone.
- [ ] `grep -rnE "\.(orange|red|green)\b" Settings` lists only colour names and colour-component code.

**Check.** BUILD, LOOK at Connections and AI.

### B4. Split the Appearance page and add a live preview

☁️→💻 · M · 🟩 · Performance: none

**Why.** Appearance is one long form of eight sections, and this plan adds four more. A person changing an icon effect should see an icon.

**Files.** Modify `Settings/SettingsDetailViews.swift` (`AppearanceSettingsView`, `FramePreview`). Add `Settings/AppearancePages.swift` (**NEW**).

- [ ] Put a `PillSegmentedPicker` at the top: **Theme** (theme, accent, font), **Layout** (density, rails, workspace frame, window), **Effects** (speed, and later glow and depth), **Status** (everything in the Status section today).
- [ ] Keep a preview at the top of every page: `FramePreview`, extended with two rail icons, one button, one selected row and the two figure groups. It uses the real components.
- [ ] Move controls without changing their keys, labels or help text. Settings search must still find the page by the same words.

**Check.** BUILD, LOOK. Change one setting on each page, relaunch, and it holds.

### B5. Accent colours for more areas, part 1: the model and the page

☁️→💻 · M · 🟩 · Performance: none · After B4 and C1

**Files.** Add `Chrome/AccentRoles.swift` (**NEW**, Foundation only). Modify `Settings/AppSettings.swift` and `Settings/AppearancePages.swift`.

**Produces.**

```swift
enum AccentRole: String, CaseIterable { case selection, activity, badge, railMark, panelTab, link, graph }
struct AccentRoles: Equatable {
    init(stored: [String: String])                       // role → "#RRGGBB"; bad values dropped
    func hex(_ role: AccentRole, accent: UInt32) -> UInt32?   // nil means "as today"
}
```

Setting `accentRoleColors: [String: String]`, default empty. Environment value `\.accentRoles`.

- [ ] Check: an empty list returns nil for every role. Bad text and unknown roles are dropped. A colour too close to the theme's ground is moved with `PanelInk.strengthened` until it can be seen.
- [ ] Settings: each area gets a row with "As now", "Accent" and a colour well, plus one "Reset all".
- [ ] Say in the row what "As now" is. For example, the activity dot is blue today.

**Check.** PURE, BUILD.

### B6. Accent colours, part 2: use them

☁️→💻 · M · 🟩 · Performance: none · After B5, and F6 for the links

**Files.** Modify `Chrome/SidebarView.swift` (selected row, the three `0x3B82F6` dots), `Chrome/WindowFrame.swift` (badge, open mark), `Chrome/PanelTab.swift`, `IView/IViewTable.swift` (links, once F6 exists) and `Chrome/StatusBarReadout.swift`.

- [ ] Each place asks `\.accentRoles` for its role and keeps today's colour when the answer is nil.
- [ ] Ink on top of a filled colour always comes from `PanelInk.ink(on:)`.
- [ ] The Space's own accent still wins where it is used today.

**Check.** BUILD. LOOK with nothing set: pictures match. Then set all seven to yellow in a light theme, and text stays readable.

### B7. Icon effects: glow, shadow and highlight

☁️→💻 · M · 🟩 · Performance: only the icon under the pointer · After B4 and C1

```text
glow     off ▢   soft ░▢░   bright ▒▢▒      on hover only, in the accent colour
shadow   0 ────●──── 100%                    under a raised icon
highlight  0 ──────● 100%                    the lit top edge that exists today
```

**Files.** Add `Chrome/IconEffects.swift` (**NEW**, Foundation only). Modify `Chrome/WindowFrame.swift` (`RailIconLabel`), `Chrome/PanelActionStyle.swift` (`PanelIconStyle`), `Chrome/SidebarView.swift` (`RowIconButton`), `Settings/AppSettings.swift` and `Settings/AppearancePages.swift`.

**Produces.** `enum IconGlow: String, CaseIterable { case off, soft, bright }` and `struct IconEffects: Equatable { var glow = .off; var shadow = 0.0; var highlight = 1.0; static let standard = IconEffects() }`, passed down as `\.iconEffects`.

- [ ] Check that values outside 0 to 1 are clamped and that `standard` is today's look.
- [ ] Draw the glow as one `.shadow` on the icon while it is hovered. It fades with `Motion.hover` and never pulses.
- [ ] Draw no glow when Increase Contrast is on.

**Leave alone.** `HDRGlowView`. It is a Metal layer made for one cursor, not for dozens of icons.

**Check.** PURE, BUILD. LOOK with defaults: pictures match. COST while sweeping the pointer along the rail for 30 seconds: within 1% of a core of the baseline.

### B8. A depth slider

☁️→💻 · S · 🟩 · Performance: none at default, less at zero · After B4

**Files.** Modify `Chrome/Theme.swift` (`ElevatedSurface`), `App/MainWindowView.swift` (the floating sidebar's shadow), the other direct users of `theme.elevatedShadow` and `theme.contactShadow`, `Settings/AppSettings.swift` and `Settings/AppearancePages.swift`.

**Produces.** `depthStrength: Double`, default `1`, range `0...1.5`, passed down as `\.depthStrength`.

- [ ] Multiply shadow opacity only. Sizes stay as `Elevation` sets them. At 0, draw no shadow at all and keep the hairline edge.
- [ ] Put the range in `VisualRange` beside `animationSpeed`, with its clamp.

**Check.** BUILD. LOOK at 0, 1 and 1.5 in one light and one dark theme.

### B9. Walk every screen for size, symmetry and alignment

💻 Mac only · M · 🟩 · Performance: none · After A4, B1 and B2 · **Asks before using the mouse and keyboard**

**Files.** Add `docs/development/upgrade/LOOK-AUDIT.md` (**NEW**). Code changes only as listed below.

- [ ] With your go-ahead, run `ui-qa/capture.sh`, then `ui-qa/check_frames.py`, which must report 0 problems.
- [ ] For each panel, write down header height, icon size, left and right inset and corner. In code today, panel headers are 38, tab strips 32, menu rows 30 to 34 and the Spaces header 44.
- [ ] Judge corners 6, 8, 12 and 14. A shape inside another should have the outer corner minus the gap between them.
- [ ] Fix differences of 1 or 2 points in the same pull request, at most ten files. List anything larger with a before picture, a suggestion and its size.

**Done when.** The audit covers all 16 panels, the rails, the composer, menus and Settings, and the larger items are waiting for your pick.

### B10. Saved looks

☁️→💻 · M · 🟩 · Performance: none · After B6, B7 and B8

**Files.** Add `Chrome/SavedLook.swift` (**NEW**, Foundation only). Modify `Settings/AppSettings.swift`, `Settings/AppearancePages.swift` and `Chrome/CommandPalette.swift`.

- [ ] A look is a name plus theme, accent, accent areas, frame tint, icon effects, depth and density. It is stored as JSON under the key `savedLooks`, at most 30.
- [ ] Ship three: **Standard** (today), **Quiet** (no glow, depth 0.5) and **Neon** (bright glow, depth 1.2, dark). Each uses existing themes and accents.
- [ ] Applying a look changes only those settings and offers one step of undo.
- [ ] Check that a look from a newer version with unknown fields still loads, and that a missing theme falls back to the default.

**Check.** PURE, BUILD, LOOK.

### B11. Your own app theme, part 1: the model

☁️ Cloud · M · 🟩 · Performance: none

**Files.** Modify `Chrome/AppThemes.swift` and `scripts/input-logic-check/main.swift`.

**Produces.** `struct CustomAppTheme: Codable, Equatable` with a light and a dark set of the existing `AppThemePalette` colours, `func problems() -> [ThemeProblem]`, and `AppThemes.theme(id:)` that also finds `custom.<id>`.

- [ ] Check that `problems()` reports any text under the limits the built-in themes meet: 7.0 to 1 for main text and 4.5 to 1 for secondary text, on every ground.
- [ ] Add `func nudged() -> CustomAppTheme`, which moves text colours just enough to pass.
- [ ] An unknown ID still falls back to the default theme.

**Check.** PURE, BUILD.

### B12. Your own app theme, part 2: the editor

☁️→💻 · M · 🟩 · Performance: none · After B4 and B11

**Files.** Add `Settings/AppThemeEditor.swift` (**NEW**). Modify `Settings/SettingsDetailViews.swift` (`AppThemePicker`) and `Settings/AppSettings.swift`.

- [ ] Start from a copy of any theme. Show the preview from B4, a colour well per role and a live contrast figure.
- [ ] Offer "Fix contrast", which calls `nudged()`. Warn about a theme that fails, but let the person save it.
- [ ] Allow at most 20 themes. Deleting the one in use returns to the default.

**Check.** BUILD, LOOK, relaunch.

## Part C: Performance

Both processor types matter. Your Mac is Intel, so local agents build and measure there, and CI covers Apple silicon. No task may assume unified memory or efficiency cores.

```text
where the work happens today                         what changes
main thread   ███ keys, layout, drawing              stays
              ██  reading shell output (SwiftTerm)   C7 explores moving it
              █   saving the workspace               C4 moves it
              ▌   the app's own figures              C3 moves it
              ▌   host name lookup every second      C2 removes it
other cores   █   system figures, git, containers    already off the main thread
GPU           ░   terminal drawing (off by default)  C5 measures it
```

### C1. Stop every button redrawing on every setting

☁️→💻 · M · 🟩 · Expected: far fewer redraws while settings change or sliders move

**Why.** `PanelActionStyle`, `PanelIconStyle`, `RailPressStyle`, the choice control and one composer view each observe all of `AppSettings`, which has more than 120 values. They only need the accent colour.

**Files.** Modify `Chrome/Theme.swift`, `App/iTERMiNALApp.swift`, `Chrome/PanelActionStyle.swift`, `Chrome/PanelChoice.swift`, `Chrome/WindowFrame.swift`, `Chrome/ComposerBar.swift` and `Chrome/QuickReferenceStrip.swift`.

**Produces.** `EnvironmentValues.accentHex: UInt32?` (**NEW**), default nil.

- [ ] Set it wherever `iTERMiNALApp.swift` sets `\.appThemeID` today (six places), and where `QuickReferenceStrip` passes `appThemeID` on.
- [ ] In the styles, remove `@ObservedObject … AppSettings.shared` and read the environment. If it is nil, read `AppSettings.shared.resolvedAccentHex` once, so a view outside the main windows still has a colour.
- [ ] Count redraws with `Self._printChanges()` before and after while dragging the animation speed slider. Remove the call before the commit, and put both counts in the pull request.

**Check.** BUILD. LOOK: change the accent, and buttons, focus rings and the rail follow at once, in Settings and in popped-out windows too.

### C2. Make the status line cheap

☁️→💻 · S · 🟩 · Expected: less idle work each second

**Why.** Every second the line looks up this Mac's name with `Host.current()` and lays out up to six versions of itself, even when nothing changed.

**Files.** Modify `Chrome/StatusBarReadout.swift`.

- [ ] Read the computer's name once, and again after wake (`NSWorkspace.didWakeNotification`).
- [ ] Make `StatusFacts` `Equatable`. Make `StatusStrip` equatable on its facts and on whether figures are shown, and use `.equatable()`.
- [ ] Keep the one-second check of who owns the running program. It is how "Foreground root" appears quickly.

**Check.** BUILD. Run `sudo -s` in a tab: the root warning still shows within a second. COST idle: no higher than the baseline.

### C3. Quieter timers

☁️→💻 · S · 🟩 · Expected: fewer wake-ups, and none while the window is covered

**Files.** Modify `Chrome/ProcessMetrics.swift` and `Chrome/SystemMetrics.swift`.

- [ ] Sample `ProcessMetrics` on a serial utility queue, as `SystemMetrics` does, and publish on the main thread only when the shown text would change.
- [ ] Set a `tolerance` of 0.5 s on both 2-second timers, so macOS can group wake-ups.
- [ ] Pause both while no app window is visible (`NSApplication.didChangeOcclusionStateNotification`), and take a fresh sample on return.

**Leave alone.** How the figures are worked out.

**Check.** BUILD. COST with the window minimised drops or stays equal. Figures are right within one sample after returning.

### C4. Save the workspace off the main thread

☁️→💻 · M · 🟨 · Expected: no pause while typing with many tabs

**Why.** `saveNow()` turns the whole layout into JSON and writes it on the main thread, a second after any change.

**Files.** Add `Workspace/OrderedFileWriter.swift` (**NEW**, Foundation only). Modify `Workspace/WorkspaceStore.swift`.

**Produces.**

```swift
final class OrderedFileWriter {
    init(url: URL, label: String)
    func write(_ make: @escaping () throws -> Data, done: @escaping (Error?) -> Void)
    func writeNow(_ data: Data) throws     // waits for earlier writes, then writes
    func drain()
}
```

- [ ] Check in a temporary folder: ten quick writes leave the last one. `writeNow` after `write` always wins. A failed write reports its error and keeps the old file.
- [ ] `scheduleSave()` takes the snapshot on the main thread, then encodes and writes on the queue. `rememberTerminal()` and `stateSaveIssue` stay on the main thread.
- [ ] `saveNow()` stays synchronous, for quitting and for `LocalStateStore`. It uses `writeNow`.
- [ ] Call `drain()` before the import code that backs up and replaces the same file.
- [ ] Keep the two guards, `usesTemporaryLayout` and `protectsUnreadableState`, at the moment of the snapshot.

**Leave alone.** The file's name, format and atomic write.

**Check.** PURE, BUILD, TESTS (`Tests/Evidence/DataPreservationTests.swift`). In the mirror, change the layout and quit within a second. The change survives.

### C5. Decide on GPU drawing with numbers

💻 Mac only · M · 🟨 · Performance: this task finds out · After Z2, choice 7

**Why.** The switch exists and is marked experimental. SwiftTerm's own guide suggests a different buffer mode for full-screen programs like btop, and the app does not set it.

**Files.** Modify `Terminal/TerminalEngine.swift`, `Terminal/SwiftTermEngine.swift`, `Terminal/TerminalSession.swift` and `docs/development/upgrade/BASELINE.md`.

**Produces.** `TerminalEngine.drawsWholeFrames: Bool { get set }`. `SwiftTermEngine` maps it to `metalBufferingMode` = `.perFrameAggregated` or `.perRowPersistent`. Sessions whose `kind.isTool` is true set it.

- [ ] Measure the Z2 cases with GPU on and off. Measure btop with both buffer modes. Record which graphics chip was in use, because a dual-graphics Intel Mac can switch chips and use more power.
- [ ] Look for blank frames after sleep, after moving between displays, after minimising and with 20 tabs. Check `imgcat`, ligatures, transparency and the cursor. The HDR cursor glow stands down under Metal today.
- [ ] Keep the buffer mode change only if it helps.
- [ ] Write one recommendation: leave off, suggest it in the help text, or default on for some Macs.

**Done when.** The numbers and the recommendation are in `BASELINE.md`. The default has not changed. Gotti decides on it at the end of phase 4.

### C6. Count running shells once

☁️ Cloud · S · 🟩 · Expected: small, and grows with open tabs

**Why.** The left rail walks every space, tab and split each time it draws, to show one number. With two rails that would double.

**Files.** Modify `Workspace/WorkspaceStore.swift` and `Chrome/WindowFrame.swift`.

- [ ] Add `@Published private(set) var runningTaskCount: Int`. Update it when a session starts, ends, is added or is removed. Publish only when the number changes.
- [ ] The rail reads that. Nothing else changes in how tasks are listed.
- [ ] In debug builds, assert that it equals a full count each time the Tasks panel opens.

**Check.** BUILD. Open, split, close and kill shells, and the badge matches the Tasks list.

### C7. Test the multicore terminal engine, without adopting it

💻 Mac only · L, one session and then stop · 🟩, because it never merges · Performance: this task finds out

**Why.** This is the largest threading gain on offer. Today SwiftTerm 1.20 reads shell output on the main thread. SwiftTerm 2.0 reads it on a separate thread and is in pre-release (1.99.8, 31 December 2026).

**Files.** A throwaway branch. The only thing kept is `docs/development/upgrade/SWIFTTERM-2.md` (**NEW**).

- [ ] On a branch named `spike/swiftterm-2`, pushed so another agent could continue, pin 1.99.8 and try to build for both processor types. It needs Swift tools 6.2.
- [ ] List what breaks. Version 2 no longer hands out the terminal through `getTerminal()`. The app calls that 17 times in 5 files: `InstrumentedTerminalView`, `SwiftTermEngine`, `HDRCursor`, `ScreenshotDriving` and `ScreenshotScenes`.
- [ ] If it runs, repeat the Z2 output tests and type during `yes | head -n 2000000`.
- [ ] Write the answer: the gain on this Mac, a list of small migration tasks, and whether to wait for the final 2.0.

**Done when.** That note is the only file that goes into upgrade/all-tasks.

**Warning for every agent.** Do not move to SwiftTerm 1.21.0. It has security fixes for image handling, but it was built from an older branch and lacks 1.20.0's recovery from stalled GPU frames and its alternate-screen scrolling. Ask before changing the pin.

## Part D: App plugins

The app already has a good Containers panel for Docker, Podman and nerdctl, plus Proxmox, local AI models and listening ports. What is missing is one place to switch connections on, see what is running, and add more.

```text
Settings → Integrations                          Services panel
┌───────────────────────────────────────┐        ┌─────────────────────────────┐
│ Docker      running, 4 containers [●] │        │ ▣ Docker      4 running   → │
│ Ollama      running, 1 model      [●] │  ───▶  │ ◆ Ollama      llama · 5 GB  │
│ Homebrew    2 services started    [○] │        │ ⚙ Homebrew    redis ● pg ●  │
│ Tailscale   not installed         [○] │        │ ◇ My API      up · 142 ms   │
└───────────────────────────────────────┘        └─────────────────────────────┘
```

**Rules for this part.** Only this Mac is contacted. Nothing is contacted while its switch is off. A first version shows state, and it changes something only through a button the person presses. No plugin runs code inside the app.

### D1. The registry

☁️ Cloud · S · 🟩 · Performance: none · After Z1

**Files.** Add `Integrations/Integration.swift` (**NEW**, Foundation only). Modify `Settings/AppSettings.swift`.

**Produces.**

```swift
enum IntegrationID: String, CaseIterable { case docker, ollama, homebrew, tailscale }
enum IntegrationState: Equatable {
    case off, checking, notInstalled, notRunning, running(String), problem(String)
}
enum IntegrationPolicy {
    static let interval: TimeInterval = 30
    static func shouldCheck(enabled: Bool, appInFront: Bool, onScreen: Bool,
                            sinceLast: TimeInterval) -> Bool
    static func isLocal(_ url: URL) -> Bool      // localhost, 127.0.0.1, ::1 only, no login in it
}
```

Setting `enabledIntegrations: [String]`, default `["docker"]`, because Containers already works without a switch.

- [ ] Check the policy table and the local-address test, including `localhost.example.com`, `127.0.0.1@host` and `0.0.0.0`, which all fail.

**Check.** PURE, BUILD.

### D2. The Integrations page

☁️→💻 · M · 🟩 · Performance: none when closed · After D1

**Files.** Modify `Settings/SettingsSection.swift` (new case `integrations` in the System group) and `Settings/SettingsViews.swift`. Add `Settings/IntegrationsSettingsView.swift` and `Integrations/IntegrationMonitor.swift` (both **NEW**).

- [ ] Show one row per app: icon, name, state in words, a switch, and "Open" when there is a panel. Use `Color.ink(.good)` for running, always with the word.
- [ ] `IntegrationMonitor` is the only place that starts checks. It follows `IntegrationPolicy`, runs off the main thread, and never overlaps with itself.
- [ ] Say under each switch exactly what is read, for example "Asks the docker command on this Mac for its status."

**Check.** BUILD, LOOK. With every switch off, COST matches the baseline and no child process starts.

### D3. The Docker switch

☁️→💻 · M · 🟨 · Performance: one small check every 30 s while the app is in front · After D2 and A17

**Files.** Add `Integrations/DockerStatus.swift` (**NEW**). Modify `Panels/ContainersPanel.swift`, `Chrome/WindowFrame.swift` and `Chrome/RailModel.swift`.

- [ ] Find the engine's address once with `docker context inspect --format '{{.Endpoints.docker.Host}}'`, run through `ProcessRunner.run`. For a `unix://` address, test whether the socket accepts a connection. That answers "is Docker running" without starting the command each time.
- [ ] If the address is `ssh://` or `tcp://`, show "uses a remote engine" and do not check it in the background.
- [ ] When Docker starts or stops, show a small good or neutral dot on the Containers icon, and the change on the settings page. Do not open anything by itself.
- [ ] With the switch off, hide Containers from rails and menus, using `RailPins.visible` from A17, and stop its event watching.
- [ ] Never start Docker for the person. Keep the panel's existing advice.

**Check.** BUILD. Quit and start Docker or OrbStack, and the dot follows within 30 seconds. With the switch off, `pgrep -fl "docker events"` is empty.

### D4. Processor and memory for one container

☁️→💻 · S · 🟩 · Performance: one command, only for an open row

**Files.** Modify `Remote/ContainerListing.swift` and `Panels/ContainersPanel.swift`.

**Produces.** `ContainerListing.statsArguments(id:) -> [String]?` = `["stats", "--no-stream", "--format", "{{json .}}", id]`, and `struct ContainerStats: Equatable { let cpu, memory, network, disk: String }` read from `CPUPerc`, `MemUsage`, `NetIO` and `BlockIO`.

- [ ] Check against saved sample output, with missing fields. Podman's field names may differ from Docker's, so take a real sample of each.
- [ ] Opening a row asks once, then every 5 seconds while it stays open and on screen. One request at a time.

**Leave alone.** The list itself never asks for statistics. `docs/design/containers-panel.md` explains why.

**Check.** PURE, BUILD.

### D5. The Services panel

☁️→💻 · M · 🟩 · Performance: none when closed · After D2 and F5

**Files.** Add `Panels/ServicesPanel.swift` (**NEW**). Make the same additions as F5 for `SidePanel.services` (raw value `"services"`, title "Services", icon `powerplug`), and raise the panel count to 17.

- [ ] Show one card per integration that is switched on, from `IntegrationMonitor`. Cards use `.elevated`, so they follow the theme and the depth setting.
- [ ] The Docker card opens Containers. Others show their own lines. The empty state links to Settings → Integrations.

**Check.** PURE, BUILD, LOOK.

### D6. Ollama card

☁️ Cloud · S · 🟩 · Performance: one local request every 30 s while shown · After D5

**Files.** Add `Integrations/OllamaStatus.swift` (**NEW**, Foundation only).

- [ ] Ask `http://localhost:11434/api/version` and `/api/ps`. Show each loaded model's name, its memory and when it unloads. Check the reader against saved samples and against bad data.
- [ ] Refuse any address that `IntegrationPolicy.isLocal` rejects. Follow no redirects. Read at most 1 MB and wait at most 2 seconds.
- [ ] View only. Reuse the address from Settings → AI when that one is local.

**Check.** PURE, BUILD.

### D7. Homebrew services card

☁️→💻 · S · 🟨 · Performance: one command when opened or refreshed · After D5

**Files.** Add `Integrations/BrewServices.swift` (**NEW**, Foundation only).

- [ ] Run `brew services list --json` when the card appears and on refresh. Homebrew is slow, so there is no timer. Look for `brew` in `/usr/local/bin` (Intel) and `/opt/homebrew/bin` (Apple silicon).
- [ ] Show name and status. Start, stop and restart are buttons. Check service names with a strict pattern before they reach the command, and never use `sudo`.

**Check.** PURE with samples, BUILD.

### D8. Tailscale card

☁️→💻 · S · 🟩 · Performance: one command every 30 s while shown · After D5

**Files.** Add `Integrations/TailscaleStatus.swift` (**NEW**, Foundation only).

- [ ] Run `tailscale status --json`. Look for the command on the path, then inside `/Applications/Tailscale.app`. Show this Mac's state and which machines are online.
- [ ] Tailscale says this format can change, so every field is optional and a surprise shows "could not read" instead of failing.
- [ ] "Open Terminal" on a machine uses the existing saved-host flow. View only otherwise.

**Check.** PURE with samples, BUILD.

### D9. Your own service cards

☁️→💻 · M · 🟨 · Performance: limited per card · After D5

**Why.** This turns "apps that advertise an API" into something you can add without an agent.

**Files.** Add `Integrations/CustomCard.swift` (**NEW**, Foundation only). Modify `Panels/ServicesPanel.swift` and `Settings/IntegrationsSettingsView.swift`.

```json
{ "name": "My API", "url": "http://127.0.0.1:8080/health", "every": 30,
  "fields": [ { "label": "Status", "path": "$.status" },
              { "label": "Queue",  "path": "$.queue.size" } ] }
```

- [ ] Read `.json` files from `~/Library/Application Support/iTERMiNAL/Integrations/`. Allow at most 20 cards, 8 fields each, and an interval of at least 10 seconds.
- [ ] Use the existing `JSONPath.parse` and `evaluate`. Send a plain GET to this Mac only, with no headers, no redirects, 1 MB and 2 seconds.
- [ ] A new file starts switched off. Show its address, and let the person turn it on.
- [ ] Settings gets "Open Folder" and "Add Example".

**Check.** PURE: bad JSON, a remote address, a bad path and an interval of 0 are all refused with a reason. BUILD.

## Part E: New ideas

### E1. Click the figures for a short history

☁️→💻 · M · 🟩 · Performance: draws only while open · After A1

Clicking the MAC or APP group opens a small panel with the last two minutes of each figure. iTerm2 shows such graphs in its status bar all the time, which costs drawing. This draws only on request.

**Files.** Add `Chrome/MetricHistory.swift` (**NEW**, Foundation only). Modify `App/MainWindowView.swift` and `Chrome/SidebarView.swift`.

- [ ] Make the history a ring of 60 samples, fed by the samples already taken. Check wrap-around and gaps after a pause.
- [ ] Draw with one `Canvas` in an `AnchoredPopover`. Use the `graph` accent area from B5 if set.
- [ ] Offer "Open btop" when btop is on.

**Check.** PURE, BUILD. COST closed matches the baseline.

### E2. Focus mode

☁️→💻 · S · 🟩 · Performance: none · After A8

One palette action, "Focus on Terminal", tucks both rails, closes the sidebar, and hides the panel area and the composer. Running it again puts everything back as it was.

**Files.** Add `Workspace/FocusSnapshot.swift` (**NEW**, Foundation only). Modify `Workspace/WorkspaceStore.swift` and `Chrome/CommandPalette.swift`.

- [ ] `FocusSnapshot` holds the earlier state. Check that leaving after a change made by hand does not overwrite that change.
- [ ] Hold terminal sizes so there is one resize. Do not save the focused state, so a relaunch is normal.

**Check.** PURE, BUILD. `stty size` changes once each way.

### E3. Tell me when a log says something

☁️→💻 · M · 🟩 · Performance: one filter per new batch, only for chosen logs · After F7

**Files.** Add `IView/LogAlert.swift` (**NEW**, Foundation only). Modify `IView/IViewPanel.swift` and `IView/IViewModel.swift`.

- [ ] In iView, "Alert on match" takes the same filter as the table, for a log that is being followed. It uses the existing pane attention settings for how loud to be.
- [ ] At most one alert every 30 seconds per log, with a count of what was skipped.
- [ ] A log with an alert keeps being followed while hidden, and the tab says so. Allow at most three.

**Check.** PURE for the limit and the count, BUILD.

### E4. This Mac's own log

☁️→💻 · M · 🟨 · Performance: limited, and only while shown · After F14

**Files.** Add `IView/SystemLogQuery.swift` (**NEW**, Foundation only). Modify `IView/IViewPanel.swift` and `IView/IViewModel.swift`.

- [ ] Add a source "System Log" to iView that runs `/usr/bin/log stream --style compact --level default` with a required filter: an app name or a subsystem. Without a filter it is too much to read.
- [ ] Build the filter from checked fields, never from raw text. Apply the same start, stop and batching rules as F14.

**Check.** PURE for the filter builder, including quotes. BUILD. Closing the tab leaves no `log stream` process.

### E5. Arrange the status bar

☁️→💻 · M · 🟩 · Performance: none · After A2 and C2

**Files.** Add `Chrome/StatusLayout.swift` (**NEW**, Foundation only). Modify `Chrome/StatusBarReadout.swift`, `App/MainWindowView.swift`, `Settings/AppSettings.swift` and the Status page in Settings.

- [ ] Let the person choose and order what the strip shows: directory, branch, last command, APP, MAC, ports, composer button. iTerm2 does this with priorities.
- [ ] `StatusLayout` holds an order and a priority for each item, and decides what goes first when space is short. Warnings can never be removed.
- [ ] The default order is today's.

**Check.** PURE, BUILD. LOOK with defaults: pictures match.

## Part F: iView

iView is one panel where you can drop any file, from this Mac or from anywhere else, and read it. It looks at the file and picks the view. This part is your request 5, and it replaces the first version of the log viewer (A9 to A14).

```text
┌ iView ─ firewall.cef ✕ │ office.pcapng ✕ │ app.json ✕ ───────────────── ＋ ┐
│ View: Table ▾    ⌕ dst:10.0.0.5 level>=warning          412 of 88,120 rows │
├──────────┬───────────┬──────────────────┬──────────────┬──────────────────┤
│ Time     │ Severity  │ Source           │ Destination  │ Event            │
│ 12:04:11 │ High      │ 192.168.1.20:514 │ 10.0.0.5:443 │ Port scan        │ ▌ red
│ 12:04:12 │ Medium    │ 192.168.1.31:88  │ 10.0.0.5:22  │ Login failed     │ ▌ amber
├──────────┴───────────┴──────────────────┴──────────────┴──────────────────┤
│ ▾ All fields of this row    vendor  Acme    signature  4012    act  block │
└───────────────────────────────────────────────────────────────────────────┘
```

| View | Formats in this round |
| --- | --- |
| **Table with fields** | pcap, pcapng, syslog, CEF, CSV, TSV, JSON Lines, `key=value` logs, web server logs, Zeek logs, SQLite, and any other log as time, level and message |
| **Folding tree** | JSON, XML, YAML, TOML |
| **Reader** | txt, Markdown, PDF, HTML |
| **None of these** | One card that says what the file is, with "Show in #HEX" and "Quick Look" |

**Three panels, three jobs**

| Panel | Its job | Hands over |
| --- | --- | --- |
| **iView** | Look at any file, search it and filter it. It never changes a file. | A tree to Data, to query or convert it. Any file to #HEX, and a packet at its exact byte. |
| **Data** | Query and convert JSON, YAML and TOML. It stays as it is. | A file to iView |
| **#HEX** | Show and edit the bytes, and take a format apart field by field. It stays as it is. | A file to iView |

**Rules for this part.** Every file here may come from a stranger.

- Open read only, and only regular files: never a pipe, a socket or a device. `FileByteSource.opening` and `BytesFilePolicy` already do this.
- Nothing in a file runs, and nothing it names is loaded from the network.
- Every length read from a file is checked against what is there. Every loop has a limit and can be cancelled. Reading and searching stay off the main thread.
- When a limit cuts something off, the panel says so in words. It never looks complete when it is not.
- Only the paths of the last ten files are stored, on this Mac. File contents are never stored and never in a backup.
- New code goes in `IView/` (**NEW** folder). Logic is Foundation only, so CI checks it.

**How a big file stays fast.** iView does not load the file. It notes where each row starts (8 bytes a row), and reads only the rows on screen. A search or a sort passes over the file once in the background, and shows results as they come.

| Limit | Value |
| --- | --- |
| Rows listed from one file | 2,000,000. A longer log keeps the newest ones. |
| Packets listed from one capture | 1,000,000 |
| Rows that can be sorted at once | 500,000. Above that it asks for a filter first. |
| One row on screen | 16 KB, then "…". Copy gives the whole row. |
| Tree | 50 MB, the limit Data has (`DataParsing.maxBytes`) |
| Reader | Text 2 MB, HTML 5 MB, PDF 200 MB. Markdown 5 MB, of which `MarkdownHTML` draws the first 1,000,000 characters. |
| Unpacked `.gz` | 500 MB |

### F1. Rows from a file, and following it as it grows

☁️ Cloud · M · 🟩 · Performance: bounded by design · Request 5, after Z1

**Why.** The app can preview a file and send a log to the AI. It cannot follow a log as it grows, filter it, or show a large one. Every table in iView stands on this task.

**Files.** Add `IView/RowSource.swift`, `IView/FileLines.swift` and `IView/StreamLines.swift` (all **NEW**, Foundation only).

**Produces.**

```swift
enum LogLevel: Int, CaseIterable, Comparable { case none, trace, debug, info, warning, error, fault }
struct IViewColumn: Equatable {
    enum Kind: Equatable { case text, number, time, level, address }
    let id: String; let title: String; let kind: Kind; let width: Int      // width in characters
}
struct IViewRow: Equatable { let number: Int; let level: LogLevel; let cells: [String] }

protocol RowSource: AnyObject {                     // what the table in F6 shows
    var columns: [IViewColumn] { get }
    var firstRow: Int { get }                       // number of the oldest row still listed
    var rowCount: Int { get }
    func row(_ number: Int) -> IViewRow
    func details(_ number: Int) -> [(name: String, value: String)]
}
protocol LineSource: AnyObject {                    // plain lines, before they have fields
    var firstLine: Int { get }
    var lineCount: Int { get }
    func line(_ number: Int) -> String
}
enum LineChange: Equatable { case unchanged, appended(Range<Int>), restarted, gone }

final class FileLines: LineSource {                 // a file: keeps offsets, not text
    static let maxLines = 2_000_000
    static func opening(path: String) -> Result<FileLines, BytesFilePolicy.Refusal>
    func update(isCancelled: () -> Bool) -> LineChange
}
final class StreamLines: LineSource {               // a program's output: keeps text
    init(maxLines: Int = 50_000)
    func append(_ bytes: [UInt8]) -> LineChange
}
```

- [ ] Read through `FileByteSource` opened with `caching: false` for the pass, and a second one with the cache for the rows on screen. Its size is fixed when it opens, so when `staleness()` says `.grew`, open the file again and index only the new part. Open with `allowEmpty: true`, so an empty log can be followed. `.shrank`, `.modified` and `.replaced` start over.
- [ ] Check with a temporary file: append, truncate, replace (rotation), delete, a half-written last line, a split UTF-8 character, a NUL byte, CRLF, a 10 MB jump, an empty file that grows later.
- [ ] Check that line 2,000,001 drops the oldest and the numbers keep rising. Give the limit as a parameter, so the check can use 1,000.
- [ ] Check that a pipe is refused, and that cancelling stops within one 1 MB read.

**Check.** PURE, BUILD.

### F2. Fields, part 1: the format list, syslog and CEF

☁️ Cloud · M · 🟩 · Performance: one row at a time, only when needed · After F1

**Files.** Add `IView/Formats/RecordFormat.swift`, `IView/Formats/PlainLog.swift`, `IView/Formats/SyslogFormat.swift`, `IView/Formats/CEFFormat.swift` and `IView/LineTable.swift` (all **NEW**, Foundation only).

**Produces.**

```swift
protocol RecordFormat {
    static var id: String { get }
    static var name: String { get }
    /// 0 to 100: how sure it is, from the first 200 lines and the file's name.
    static func confidence(sample: [String], fileName: String?) -> Int
    init(sample: [String])
    var columns: [IViewColumn] { get }
    /// nil when this line has another shape. The table then shows it whole, under the row above.
    func cells(of line: String) -> (level: LogLevel, cells: [String])?
    func details(of line: String) -> [(name: String, value: String)]
}
enum RecordFormats {
    static let all: [RecordFormat.Type]             // one line here adds a format
    static func best(sample: [String], fileName: String?) -> RecordFormat
}
final class LineTable: RowSource { init(lines: LineSource, format: RecordFormat) }
```

- [ ] **Adding a format later** is one file, one line in `RecordFormats.all`, and one sample in the checks. Write that in the header comment of `RecordFormat.swift`.
- [ ] `PlainLog` always answers, with the lowest confidence: time, level, message. Check levels in `ERROR`, `[warn]` and `level=error`. A stack-trace line takes the level above it.
- [ ] Syslog, the old form: `<34>Oct 11 22:14:15 host app[123]: message`, with or without the number in front. It has no year, so show the time as written, and sort from December to January as one step forward.
- [ ] Syslog, the new form (RFC 5424): `<165>1 2003-10-11T22:14:15.003Z host app procid msgid [data] message`. A single `-` means no value. Level is the number modulo 8: 0 to 2 fault, 3 error, 4 warning, 5 and 6 info, 7 debug.
- [ ] CEF: `CEF:0|vendor|product|version|id|name|severity|key=value …`, alone or after a syslog start. Undo `\|`, `\\`, `\=`, `\n` and `\r`. Values can hold spaces, so a value ends where the next space and `key=` begin. Severity 0 to 3 and Low is info, 4 to 6 and Medium is warning, 7 to 8 and High is error, 9 to 10 and Very-High is fault.
- [ ] CEF columns: time, severity, source, destination, name, product. Every other key is in the row's details.

**Check.** PURE with real-looking samples of each form, a cut-off line, 10,000 `|` in one line, and a log that changes format halfway. BUILD.

### F3. Fields, part 2: CSV, JSON Lines, key=value, web and Zeek logs

☁️ Cloud · M · 🟩 · Performance: as F2 · After F2

**Files.** Add `IView/Formats/DelimitedTable.swift`, `IView/Formats/JSONLinesFormat.swift`, `IView/Formats/KeyValueFormat.swift`, `IView/Formats/AccessLogFormat.swift` and `IView/Formats/ZeekFormat.swift` (all **NEW**, Foundation only).

- [ ] CSV and TSV: `final class DelimitedTable: RowSource`. A quoted field can hold a line break, so rows are not lines. Use `TableParser.rows(_:delimiter:from:end:keepsFields:body:)`, which already reads in pieces. Do not use `CSVParser.table` here, because it stops at 5,000 rows.
- [ ] JSON Lines, such as Suricata's `eve.json` or Docker's JSON logs: read each line with `JSONReader`. Columns are the time, the level and the message when they exist, then the most common keys of the first 200 lines, 12 at most. Nested keys read `alert.signature`.
- [ ] `key=value` logs, with quoted values.
- [ ] Web server logs, in the common and the combined form. Status 500 and up is an error, 400 to 499 a warning.
- [ ] Zeek's tab-separated logs: the names come from `#fields`, the kinds from `#types`, `-` is no value and `(empty)` is empty. `ts` is seconds since 1970. Zeek's JSON form is JSON Lines and needs nothing extra.

**Check.** PURE: one sample of each, a CSV with a line break inside quotes, rows of different lengths, and a file of 100,000 rows that lists them all. BUILD.

### F4. Packets as rows

☁️ Cloud · L · 🟨 · Performance: reads each packet's first 128 bytes, once · After F1

**Why.** #HEX can already take a capture apart, as a tree. Reading traffic needs rows and columns.

**Files.** Add `IView/PacketTable.swift` (**NEW**, Foundation only). Modify `Bytes/Structure/PacketDissector.swift` and `Bytes/Structure/PcapNGParser.swift`.

**Produces.**

```swift
struct PacketFacts: Equatable {
    var source: String?; var destination: String?
    var sourcePort: Int?; var destinationPort: Int?
    var proto: String; var info: String              // "TCP", "[SYN]"
}
extension PacketDissector { static func facts(linkType: UInt32, window: ByteWindow) -> PacketFacts }

final class PacketTable: RowSource {
    static let maxPackets = 1_000_000
    static func opening(path: String, isCancelled: () -> Bool) -> Result<PacketTable, BytesFilePolicy.Refusal>
    func location(of number: Int) -> Range<Int64>    // for "Show in #HEX"
    func layers(of number: Int) -> [FieldNode]       // the packet taken apart
    let problems: [String]
}
```

- [ ] `facts` reads the values that the private `Facts` class already collects with `recording: false`. Do not change `dissect` or any summary text.
- [ ] `PacketTable` walks the file once and keeps each packet's place, length, time and link type. It decodes a row only when it is shown, searched or sorted.
- [ ] Reuse `PcapParser.variant`. In `PcapNGParser`, let `optionBytes`, `resolutionOf` and `timestamp` lose `private`. Nothing else there changes.
- [ ] Columns: number, time, source, destination, protocol, length, info. Ports show as `10.0.0.5:443`, and IPv6 as `[fe80::1]:443`.
- [ ] Check that packet count, time and summary match what `PcapParser` and `PcapNGParser` give for the captures already in the checks. A cut-off capture lists what is there and says where it ended.

**Leave alone.** What #HEX shows. Its existing checks must pass unchanged.

**Out of scope.** Joining packets into streams, decrypting, reading what is inside TCP or UDP, capturing live traffic, and following a capture that is still being written. For those, "Open in Default App" hands the file to a tool such as Wireshark if you have one.

**Check.** PURE, BUILD. Also time 200,000 made-up packets in the check, and write the result in the pull request.

### F5. The iView panel: drop a file, and it picks the view

☁️→💻 · M · 🟩 · Performance: none until opened · After F3

**Files.** Add `IView/FileKind.swift` (**NEW**, Foundation only), `IView/IViewModel.swift` and `IView/IViewPanel.swift` (both **NEW**). Modify `Chrome/RailModel.swift` (`RailItem`), `Workspace/WorkspaceStore.swift` (`SidePanel`), `Workspace/DockRegionView.swift` (`SidePanelContent`), `Chrome/CommandPalette.swift`, `scripts/input-logic-check/main.swift` (`checkRailPanelButtons`) and `README.md` (15 panels becomes 16, in two places).

**Produces.** `RailItem.iview` and `SidePanel.iview` (raw value `"iview"`, title "iView", icon `doc.text.magnifyingglass`). `enum FileKind { case packets, records, tree(DataFormat), xml, markdown, text, html, pdf, database, compressed, other(FormatIdentity?) }` with `static func of(head: [UInt8], length: Int64, fileName: String) -> FileKind`. `WorkspaceStore.openInIView(path: String)`.

- [ ] Add the case everywhere the compiler asks. Keep it out of `defaultPinned`.
- [ ] Decide from the first 64 KB: `FormatDetector.identify` first, then the name, then `RecordFormats.best`. JSON Lines goes to the table, and other JSON to the tree. Text that looks like no log goes to the reader, or to the table as plain lines when it is over 2 MB.
- [ ] A "View" menu lists the views that can show this file, in case the choice is wrong.
- [ ] Tabs for open files in the style of `Chrome/PanelTab.swift`, 10 at most. Drop one or several files anywhere on the panel, as `DataPanelView` does it. A tab's menu has "Show in Finder", "Open in Default App", "Show in #HEX" and "Quick Look". The empty state has "Open File…" and the last ten files, under the key `iviewRecentPaths`.
- [ ] After a restart the panel opens empty. Nothing is read until you pick a file.
- [ ] Until F6 to F11 exist, a view shows the file's name, size and kind.

**Leave alone.** All existing raw values. An older build drops the unknown panel by design. Dropping a file on Data or #HEX still opens it there.

**Check.** PURE for `FileKind`: one sample of every format in the table above, a PNG named `.log`, and an empty file. BUILD, LOOK.

### F6. The table, and live following

☁️→💻 · L · 🟨 · Performance: no work when hidden · After F5

**Files.** Add `IView/IViewTable.swift` (**NEW**). Modify `IView/IViewPanel.swift` and `IView/IViewModel.swift`.

- [ ] Draw rows with an `NSTableView` in an `NSViewRepresentable`, with one fixed row height that follows the density setting. Do not use one SwiftUI view per row.
- [ ] Load rows off the main thread, 200 at a time, and keep the last 2,000. A row that is not there yet draws empty for a moment.
- [ ] Colour by the column's kind: levels with `Color.ink(.danger)` and `Color.ink(.caution)`, addresses with `.ink(.flag)`, numbers with `.ink(.redirect)`. Everything else is theme text. Add error and warning marks beside the scroll bar, as lnav does.
- [ ] Columns can be resized, moved and hidden. A right-click on the header lists them all.
- [ ] Below the table, show every field of the selected row, with a copy button for each.
- [ ] Watch the file with `DispatchSource.makeFileSystemObjectSource` on a utility queue. Batch updates to at most five a second. A "live" dot shows that it is followed.
- [ ] Follow the end until the person scrolls up. Then show "Jump to latest".
- [ ] Stop watching when the tab or the panel is off screen, and catch up once when it returns.

**Check.** BUILD, LOOK. In the mirror, run `while :; do echo "$(date) INFO tick"; sleep 0.01; done >> /tmp/t.log` and measure COST with the panel shown and hidden. Hidden must match the baseline. Scroll a 500 MB log, and memory stays within about 100 MB of before.

### F7. Filter, sort, copy and export

☁️→💻 · M · 🟨 · Performance: one background pass per search · After F6

**Files.** Add `IView/RowFilter.swift` and `IView/RowView.swift` (both **NEW**, Foundation only). Modify `IView/IViewTable.swift` and `IView/IViewPanel.swift`.

**Produces.** `struct RowFilter { init(_ text: String, columns: [IViewColumn]); func matches(_ row: IViewRow) -> Bool; let problem: String? }`. `final class RowView` holds the row numbers that match, in the chosen order.

- [ ] Plain words must all appear. `name:value` looks in one column, `name=value` must be equal, `level>=warning` and `length>1000` compare, `-word` leaves out, and `/…/` is a regular expression.
- [ ] A bad regular expression or an unknown column name filters as plain text, says so, and never crashes.
- [ ] Filter in the background and show matches as they come, with "412 of 88,120 rows" and a stop button. New lines of a live log go through the same filter.
- [ ] Sort by a click on a column: numbers as numbers, times as times, addresses by value. A sorted table stops following, and says so.
- [ ] A right-click on a cell offers "Only this value" and "Without this value".
- [ ] Copy the chosen rows as text. Export what the filter shows as CSV or JSON with `ResultExport`, which already guards against spreadsheet formulas, through a save dialog, 100,000 rows at most.
- [ ] For logs, keep "Analyze Log…", which calls the existing `store.analyzeLog(at:)`.

**Check.** PURE for the filter and the sort, including IPv4 and IPv6 order. BUILD. On the Mac, filter a 500 MB log while typing in a terminal, and typing stays smooth.

### F8. Captures in the table

☁️→💻 · M · 🟩 · Performance: one packet at a time · After F4 and F7

**Files.** Modify `IView/IViewPanel.swift`, `IView/IViewModel.swift`, `IView/IViewTable.swift` and `Workspace/WorkspaceStore+Bytes.swift`.

**Produces.** `WorkspaceStore.openInBytes(path: String, selecting: Range<Int64>)`.

- [ ] Show `PacketTable` in the same table, with the same filter: `src:10.0.0.5 dst:443 proto:tcp`. `src` and `dst` look in both the address and the port.
- [ ] Below it, show the chosen packet's layers from `layers(of:)`, as lines from `StructureOutline.rows`. They fold like the tree in #HEX.
- [ ] "Show in #HEX" opens the capture there with this packet's bytes selected, through `BytesViewerModel.select(_:)`.
- [ ] "Only this conversation" filters to the same two addresses and ports, in both directions.
- [ ] Say in one line above the table what was listed and what was not, including a capture that is cut off.

**Check.** BUILD, LOOK with the test captures. On the Mac, open a capture of about 100 MB, scroll, filter and jump to #HEX.

### F9. The folding tree: JSON, XML, YAML and TOML

☁️→💻 · M · 🟨 · Performance: none when closed · After F5

**Files.** Add `Panels/DataTreeView.swift` and `IView/XMLDocumentTree.swift` (both **NEW**, the second Foundation only). Modify `Panels/DataPanel.swift`, `HTTP/XMLTree.swift`, `IView/IViewPanel.swift` and `IView/IViewModel.swift`.

**Produces.** `struct DataTreeView: View`, drawn by both panels. `enum XMLDocumentTree { static func parse(_ data: Data) -> Result<DataNode, DataError> }`.

- [ ] Move the tree out of `DataPanelView` (`tree`, `treeRow`, `setAll`, `color(for:)`) into `DataTreeView` without changing how it looks. Data must look and behave exactly as today.
- [ ] Parse with `DataParsing.parse`, off the main thread, with its 50 MB and depth limits.
- [ ] XML becomes a `DataNode`: attributes are `@name`, text is `#text`, and repeated children are `item[1]`, `item[2]`. The numbers matter, because `DataOutline` makes a row's identity from its path, and two rows with one identity break the list.
- [ ] `XMLTree` turns names into lower case for its selectors. Add a parameter `keepsCase: Bool = false`, and use `true` here. Its limits and the refusal of external entities stay.
- [ ] Search keeps rows whose name or value has the text, with the rows above them. Copy the path or the value.
- [ ] "Open in Data" hands a JSON, YAML or TOML file to `store.openDataFile(at:)` for queries and converting.

**Check.** PURE: XML with attributes, repeated children, mixed case, a namespace, an external entity and a nesting bomb. BUILD. LOOK: pictures of Data before and after match.

### F10. The reader: text, Markdown, PDF and HTML

☁️→💻 · L · 🟨 · Performance: none when closed · After F5

**Files.** Add `IView/ReaderView.swift` and `IView/SafeWebView.swift` (both **NEW**). Modify `Panels/MarkdownPreview.swift` (`MarkdownWebView` stops being `private`), `IView/IViewPanel.swift` and `IView/IViewModel.swift`.

- [ ] Text: `FilePreviewTextView`, with its line numbers and a wrap button.
- [ ] Markdown: `MarkdownHTML.page` and `MarkdownWebView`, with their limits.
- [ ] PDF: `PDFView` from Apple's PDFKit, with search and page thumbnails. It is part of macOS, so it is not a new package. Links go through the delegate and open only `http`, `https` and `mailto`, in the default browser. A locked PDF shows one line and "Quick Look". If `PDFParser` reports findings, such as JavaScript inside, show them in one line with "Show in #HEX".
- [ ] HTML: a web view with scripts off, a store that keeps nothing, and the navigation rules of `MarkdownWebView`. Add a `WKContentRuleList` that blocks every address, and do not load the page until the list is in place. If the list cannot be made, show the source instead. Pictures and styles from the internet stay out, and one line says so.
- [ ] HTML also gets a "Source" switch that shows the text.
- [ ] When the file changes on disk, reload and keep the scroll position.

**Check.** BUILD. LOOK with `README.md` in a light and a dark theme. On the Mac, open an HTML file with a remote picture, a script, a frame and an automatic redirect while a local server listens (`python3 -m http.server`). The server must log no request.

### F11. SQLite files

☁️→💻 · L · 🟨 · Performance: 500 rows at a time · After F7

**Why.** You asked about ODBC. It is a live connection to a database server, with drivers and logins. A database file is different: macOS can read SQLite by itself.

**Files.** Add `IView/SQLitePlan.swift` (**NEW**, Foundation only) and `IView/SQLiteTable.swift` (**NEW**). Modify `IView/IViewPanel.swift` and `IView/IViewModel.swift`.

- [ ] Use Apple's own `SQLite3` library. It is part of macOS, so it is not a new package.
- [ ] Open with `sqlite3_open_v2` and a `file:` address with `mode=ro&immutable=1`, so no file is written or created beside the database. Encode the path: `?`, `#`, `%` and spaces.
- [ ] `immutable=1` ignores changes that are still waiting in a `-wal` file. If one exists and is not empty, say "Recent changes are not shown, because another app has not finished saving them." A test for this plan showed a new database with no tables at all in that state.
- [ ] A database can hold harmful views. Run `PRAGMA trusted_schema=OFF`, and set an authorizer that allows only reading. Stop a query after 5 seconds with a progress handler.
- [ ] List tables and views with their row counts. Show one in the iView table, 500 rows at a time. Sorting and filtering become a query with bound values. `SQLitePlan` builds it, and quotes every name.
- [ ] Show a BLOB as its size, and NULL as an empty cell in secondary colour.
- [ ] No box for typing SQL in this version.

**Check.** PURE for `SQLitePlan`: names with quotes, spaces and brackets, and every filter form. BUILD. On the Mac, the file's checksum is the same before and after, and no `-shm` or `-wal` file appears.

### F12. Compressed logs and captures

☁️ Cloud · M · 🟩 · Performance: in the background, once per file · After F5

**Files.** Add `IView/Unpacker.swift` (**NEW**, Foundation only). Modify `IView/IViewModel.swift` and `IView/IViewPanel.swift`.

**Produces.** `enum Unpacker { static let maxBytes: Int64 = 500_000_000; static func gunzip(_ source: ByteSource, to url: URL, isCancelled: () -> Bool) -> Result<Int64, Inflate.Failure> }`.

- [ ] Old logs are often `.gz`, and so are captures. Unpack with `Inflate.inflate`, piece by piece, into a private temporary file. Then look at that file as if it had been dropped. The tab keeps the original name.
- [ ] Read several gzip members in one file, as `GzipParser` does, and check each CRC.
- [ ] Delete the temporary file when the tab closes. Delete leftovers when the app starts.
- [ ] Stop at the limit and keep what there is, with a line that says so. Other kinds, such as `.zip`, `.xz` and `.zst`, get the card with "Show in #HEX".

**Check.** PURE: one member, two members, a cut-off file, a wrong CRC, and a small file that would grow past the limit. BUILD.

### F13. Ways in, and handing over

☁️ Cloud · S · 🟩 · Performance: none · After F8, F9, F10, F11 and F12

**Files.** Modify `Panels/FilePane.swift`, `Chrome/CommandPalette.swift`, `Terminal/TerminalSession.swift`, `Panels/DataPanel.swift`, `Panels/BytesViewerPane.swift` and `README.md`.

- [ ] In the Files menu, add "Open in iView" above "Analyze Log…", for files on this Mac only.
- [ ] In the palette, add "Open in iView…", with "log", "tail", "pcap", "csv" and "sqlite" as search terms.
- [ ] In the terminal's right-click menu, offer it for a selected path that exists on this Mac, beside the #HEX entry.
- [ ] In Data and #HEX, add "Open in iView" for a file that is saved on this Mac.
- [ ] In the README, describe the three panels in the words of the table above.

**Leave alone.** "Open in Data", "Open in #HEX", "Preview Markdown" and "Quick Look" keep working as they do.

**Check.** BUILD. A remote file must not show the item. Hand one file around all three panels and back.

### F14. Container logs in iView

☁️→💻 · M · 🟨 · Performance: one child process while shown · After F7

**Files.** Modify `Remote/ContainerListing.swift`, `Panels/ContainersPanel.swift` and `IView/IViewModel.swift`.

**Produces.** `ContainerListing.logsArguments(id: String) -> [String]?` returning `["logs", "-f", "--tail", "500", id]`, or nil for a bad ID. `enum IViewSource: Equatable { case file(path: String), process(binary: String, arguments: [String], title: String) }`.

- [ ] Check the arguments and that a bad ID gives nil.
- [ ] Add "Logs in iView" to a container's menu. Keep the existing button that opens a terminal tab.
- [ ] Feed the output to `StreamLines` and the same table, so levels, fields and filters work.
- [ ] Start the process off the main thread. End it when the tab closes or the panel has been hidden for 10 seconds. Show "ended" when the container stops.

**Check.** PURE, BUILD. On the Mac, close the tab and confirm with `pgrep -fl "logs -f"` that nothing is left.

## Part G: Network panel

Parts G, H, J, K, M and N come from your additions of 1 January 2027. The letters I and L are left out, because I1 and L1 are hard to read, and "L1 to L7" is the name of a map here.

```text
Your note                                         Tasks here
B  Network as its own panel, local map, data use  G1, G2, G4 to G6, N1 to N4
C  Host Lookup in the top row, path view, L1-L7   G3, H1 to H4, N5 to N7
D  Saved commands apart from Skills               J1, J2
E  Tasks as a manager                             M1 to M8
F  Canvas                                         K1 to K6
```

```text
┌ Network ───────────────────────────────────────────────────────────────┐
│ SUMMARY         │              ( Internet )                            │
│  Overview       │                   │                                  │
│ DIAGNOSTICS     │             [ Router .1 ]                            │
│  Path           │        ┌──────────┼───────────┐                      │
│  IP Calculator  │   ● This Mac   ○ nas .20   ○ printer .31             │
│ LOCAL NETWORK   │                                                      │
│  Map            │  12 devices seen · 3 quiet      [ Find Devices ]     │
└────────────────────────────────────────────────────────────────────────┘
```

**Rules for Parts G, H and N**

- Opening a page, moving a window or restoring a layout never contacts anything. A lookup, a scan or a trace starts from a button. This is `CLAUDE.md`'s rule, and the existing tests for it stay.
- Names and addresses never go into a shell. They are passed as separate arguments, and only after they were checked.
- What a limit or a missing permission hides is said in words.

### G1. Take Network's state out of the Web Studio pane

☁️ Cloud · M · 🟩 · Performance: none · After Z1

**Why.** `NetworkShellView` and `OverviewDetail` read everything from `HTTPClientModel`. They need a model of their own before they can move.

**Files.** Add `Panels/WebStudio/Network/NetworkPanelModel.swift` (**NEW**). Modify `Panels/HTTPClientPane.swift`, `Panels/WebStudio/Network/NetworkShellView.swift`, `Panels/WebStudio/Network/OverviewDetail.swift`, and the tests under `Tests/Networking/` and `ui-qa/Snapshots.swift` that use these names.

**Produces.**

```swift
final class NetworkPanelModel: ObservableObject {
    @Published var destination: NetworkDestination = .hostLookup   // .overview after G2
    @Published var neighborTable: NeighborTable = .arp
    let inspector = NetworkInspectorModel()
    func openInIPCalculator(_ address: String)      // looks nothing up
}
```

- [ ] `HTTPClientModel` holds one `NetworkPanelModel` for now, and its own `networkDestination`, `neighborTable` and `networkInspector` go. `lookup` stays with the pane, because Host Lookup stays in Web Studio (G3).
- [ ] Keep Host Lookup as the first page, so nothing changes on screen in this task.
- [ ] Every test that proves a page starts nothing by itself stays, with the new names.

**Check.** PURE, BUILD, TESTS. LOOK: pictures of all Network pages before and after match.

### G2. Network as its own panel

☁️→💻 · L · 🟨 · Performance: none until opened · After G1

**Files.** Modify `Chrome/RailModel.swift` (`RailItem`), `Workspace/WorkspaceStore.swift` (`SidePanel`, a new `panelNetwork`), `Workspace/DockRegionView.swift` (`SidePanelContent`), `Panels/HTTPClientPane.swift` (`modeBar`), `Panels/WebStudio/WebStudioNavigation.swift`, `Panels/ConnectionViews.swift`, `Chrome/CommandPalette.swift`, `Settings/HTTPClientSettingsView.swift`, `HTTP/IPIntel.swift` (two sentences), `scripts/input-logic-check/main.swift` (`checkRailPanelButtons`) and `README.md`.

**Produces.** `RailItem.network` and `SidePanel.network` (raw value `"network"`, title "Network", icon `point.3.connected.trianglepath.dotted`, `dockMinimum` 360 × 340). `WorkspaceStore.openNetwork(_ page: NetworkDestination?, address: String?)`.

- [ ] Add the case everywhere the compiler asks. Keep it out of `defaultPinned`. Do not reuse the raw value `skills`: a saved button or layout would then open the wrong panel.
- [ ] The panel's one `NetworkPanelModel` lives in the store, like the other panels' models, so closing and opening the panel keeps what it read.
- [ ] `NetworkDestination.hostLookup` goes, and the Network panel opens on Overview. Web Studio's third button shows `IPLookupView` alone. It keeps its old title until G3.
- [ ] The button in `ConnectionTabView` that puts an address in the IP Calculator now opens the panel. Responses from every Web Studio pane go to the panel's Activity Log, and only while its recording is on.
- [ ] In Overview, the section "This pane" becomes "Web Studio" and reads the side panel's pane.
- [ ] The palette finds every Network page by name.
- [ ] In the README, count the panels from the code. Do not add one to the number that is there.

**Leave alone.** All existing raw values. `HTTPPaneMode.lookup` keeps its name, and G3 gives it its new meaning.

**Check.** PURE, BUILD, TESTS, LOOK. Open the app on a layout saved by the earlier build, with Web Studio on its Network page: it opens without a loss.

### G3. Host Lookup beside Requests and Site Explorer

☁️→💻 · S · 🟩 · Performance: none · After G2

**Files.** Modify `Panels/HTTPClientPane.swift` (`modeBar`), `Panels/WebStudio/WebStudioNavigation.swift`, `Panels/IPLookupView.swift`, `Settings/HTTPClientSettingsView.swift` and the tests that name it.

- [ ] The row reads "Requests", "Site Explorer", "Host Lookup". `HTTPPaneMode.lookup` is the third one, so no stored name changes.
- [ ] `WebStudioDestination.network` becomes `.hostLookup`.
- [ ] Overview's line about lookups opens Web Studio's Host Lookup.
- [ ] Check `PanelFit` with the longer title, and the named menu that replaces the row when it does not fit.

**Check.** PURE, BUILD, TESTS. LOOK at 360 pt and at the smallest split pane.

### G4. Local map, part 1: who is on the network

☁️ Cloud · M · 🟩 · Performance: none by itself · After G2

**Why.** The app already reads the neighbour tables, the routes, the interfaces and Bonjour names. They are four lists of text. A map needs one list of devices.

**Files.** Add `Remote/NetworkDevices.swift` (**NEW**, Foundation only).

**Produces.**

```swift
struct NetworkDevice: Equatable, Identifiable {
    enum Kind: Equatable { case thisMac, router, device }
    enum Source: Hashable { case neighborTable, bonjour, route, interface }
    let id: String                  // hardware address when known, else interface and address
    var kind: Kind
    var addresses: [String]; var hardwareAddress: String?
    var interface: String; var name: String?
    var hasPrivateHardwareAddress: Bool
    var sources: Set<Source>; var isComplete: Bool
}
enum NetworkDevices {
    static func neighbors(arp: String) -> [NetworkDevice]
    static func neighbors(ndp: String) -> [NetworkDevice]
    static func defaultRouters(routes: String) -> [(address: String, interface: String)]
    static func merged(_ parts: [[NetworkDevice]], routers: [(address: String, interface: String)],
                       names: [String: String]) -> [NetworkDevice]
}
```

- [ ] Check with real-looking output of `arp -an`, `ndp -an` and `netstat -rn`: incomplete entries, a scoped address such as `fe80::1%en0`, two interfaces with the same address, a hardware address written without leading zeros, and broadcast and multicast entries, which are left out.
- [ ] One device with an IPv4 and two IPv6 addresses is one row, joined by its hardware address and interface.
- [ ] A hardware address whose second-lowest bit in the first byte is set is a private, changing one. Say so, and do not use it to recognise the device later.
- [ ] Maker names are left out, because they need a large list that goes out of date.

**Check.** PURE, BUILD.

### G5. Local map, part 2: find quiet devices

☁️→💻 · M · 🟨 · Performance: one short burst, only from the button · After G4

**Why.** The neighbour table only holds devices this Mac has talked to lately.

**Files.** Add `Remote/SubnetPlan.swift` (**NEW**, Foundation only) and `Remote/DeviceFinder.swift` (**NEW**). Modify `Panels/WebStudio/Network/NetworkPanelModel.swift`.

**Produces.** `enum SubnetPlan { static let maxHosts = 254; static func targets(address: String, prefix: Int, interface: String) -> Result<[String], Refusal> }`. `final class DeviceFinder { func run(_ targets: [String], isCancelled: @escaping () -> Bool, completion: @escaping () -> Void) }`.

- [ ] Only private IPv4 networks of this Mac's own Wi-Fi or cable. Refuse a public range, a tunnel such as `utun`, and a network with more than 254 hosts, each with a reason in words. For a larger network, offer the 254 addresses around this Mac.
- [ ] Send one empty UDP packet to port 9 of each address, 32 at a time, over two seconds. macOS then asks the network for the hardware address. Nothing connects and no port is scanned. Then read the neighbour tables again.
- [ ] Call `LocalNetworkPermission.ask()` first. If sending is refused, show the button that opens its settings.
- [ ] The first time, say in one sentence what the button does, and that it belongs on your own network.

**Check.** PURE for `SubnetPlan`: /24, /30, /16, a public range, this Mac's own address, and the network and broadcast addresses. BUILD. On the Mac: a phone that was quiet appears.

### G6. Local map, part 3: draw it

☁️→💻 · L · 🟨 · Performance: draws only on a change · After G4

**Files.** Add `Panels/Graph/GraphLayout.swift` (**NEW**, Foundation only), `Panels/Graph/NodeGraphView.swift` (**NEW**) and `Panels/WebStudio/Network/LocalNetwork/LocalMapDetail.swift` (**NEW**). Modify `NetworkDestination` and `Settings/AppSettings.swift`.

**Produces.** `struct NodeGraphView: View`, with zoom, pan, fit and selection, and the layout below. H3 and N7 use the same two.

```swift
struct GraphNode: Equatable, Identifiable { let id: String; let size: CGSize; let column: Int }
struct GraphEdge: Equatable { let from: String; let to: String; let label: String? }
enum GraphLayout {
    static func star(center: GraphNode, around: [GraphNode]) -> [String: CGPoint]
    static func layered(_ nodes: [GraphNode], edges: [GraphEdge]) -> [String: CGPoint]
}
```

- [ ] A page "Map" under Local Network: internet, router, this Mac, and the other devices in a ring. Lines are theme text colours, and the selected one uses the accent.
- [ ] One `Canvas` draws the lines. Nodes are real buttons, so the keyboard and VoiceOver reach them. Above 60 devices, show a list grouped by interface beside the map.
- [ ] The chosen device shows its addresses, where the information came from and when, with "Copy", "Look Up" and "Name…". Names are stored under the key `networkDeviceNames`, by hardware address, on this Mac only.
- [ ] One line says what the map is: devices this Mac has seen. It does not show which switch or access point they use. Only the router or access point knows that.

**Check.** PURE for the layout: no two nodes overlap for 1, 2, 12 and 60. BUILD, LOOK in a light and a dark theme.

## Part H: Path view

Shows the route from this Mac to a host, hop by hop, with time and loss. It is modelled on Datadog's Network Path pictures in your note.

```text
┌ Path ─ example.com ─────────────── UDP ▾   every 10 s ▾   [ Stop ] ┐
│                                                                    │
│ [This Mac]─<1 ms→[Router]─9 ms→[Provider · 3]─4 ms→[example.com]   │
│                                                     ● 0% lost 21 ms│
│                                                                    │
│ 14:05 ▇▇▇▇▇▇▇▇▇▁▇▇▇▇▇▇▇▇▇▇▇▇▇▇▇▇▇▇▇▇  14:19        88 of 89 reached│
└────────────────────────────────────────────────────────────────────┘
```

### H1. Run a trace and read it

☁️ Cloud · M · 🟩 · Performance: one child process per run · After G2

**Files.** Add `Remote/PathTrace.swift` (**NEW**, Foundation only) and `Remote/PathTraceRunner.swift` (**NEW**).

**Produces.**

```swift
enum PathMethod: String, CaseIterable { case udp, icmp, tcp443 }
struct PathHop: Equatable { let ttl: Int; let address: String?; let milliseconds: Double?; let mark: String? }
struct PathRun: Equatable { let at: Date; let hops: [PathHop]; let reached: Bool }
enum PathTrace {
    static func arguments(to address: HostLookup.Address, method: PathMethod) -> (tool: String, arguments: [String])
    static func parse(_ output: String, destination: String, at: Date) -> PathRun
}
```

- [ ] Use Apple's `/usr/sbin/traceroute`, and `traceroute6` for IPv6, with `-n -q 1 -w 1 -m 30`. ICMP adds `-I`, and TCP adds `-P tcp -p 443`. For IPv6 offer only what `man traceroute6` lists.
- [ ] Resolve the name first with the resolver Host Lookup uses, and pass only the numeric address. A name can then never be read as an option.
- [ ] Check the parser with a normal run, a `*`, `!H`, `!N` and `!X`, the same address twice, a route that never arrives, and output cut in the middle.
- [ ] Run through `ProcessRunner.run` with a 40 second limit, off the main thread. Cancel ends the process.
- [ ] The tool is expected to work without a password, because Apple installs it with the right to do so. This was not tried for this plan. Put `ls -l /usr/sbin/traceroute` and one run of each method on the "Try on the Mac" line. Offer only the methods that work.

**Check.** PURE, BUILD.

### H2. Repeat it, and keep the numbers

☁️ Cloud · M · 🟩 · Performance: one run at a time, ends by itself · After H1

**Files.** Add `Remote/PathHistory.swift` (**NEW**, Foundation only). Modify `Panels/WebStudio/Network/NetworkPanelModel.swift`.

- [ ] Repeat every 5, 10, 30 or 60 seconds after the last run has ended. Stop after 30 minutes, when the panel closes, or when the Mac sleeps. Keep the last 360 runs in memory. Nothing is stored.
- [ ] For each hop: how often it answered, the last, best and middle time, and how often each address was seen there. That is the "traversed count" in your note.
- [ ] For the destination: how often it was reached, and its time. Only this counts as packet loss.
- [ ] A router in the middle that stays silent while later hops answer is shown as "answers rarely", not as loss. Many routers limit these replies.
- [ ] The time between two hops is the difference of their middle values. When that is below zero, show "<1 ms".

**Check.** PURE: changing routes, a silent router, a destination that stops answering, and the 361st run.

### H3. Draw the path

☁️→💻 · L · 🟨 · Performance: redraws once per run · After G6 and H2

**Files.** Add `Panels/WebStudio/Network/Diagnostics/PathDetail.swift` (**NEW**). Modify `NetworkDestination` (a page "Path" under Diagnostics).

- [ ] Draw the hops left to right with `GraphLayout.layered` and `NodeGraphView`, as in your pictures: a card for each hop, and the added time on the line between two.
- [ ] Line colours: `Color.ink(.good)`, `.caution` and `.danger`, with two limits the person can change, 20 and 100 ms at first. Write the number as well, so colour is never the only sign.
- [ ] A hop with several addresses is a stack that opens. Neighbouring hops of one network fold into one card with a count.
- [ ] Under the path, one bar for each run: reached or not, with its time. Choosing a bar shows that run.
- [ ] Opening the page with an address filled in does not start a trace. Only "Trace" does.

**Check.** BUILD, LOOK with made-up runs of 3, 12 and 30 hops, at 360 pt and wide.

### H4. Hop details, and two paths side by side

☁️→💻 · M · 🟩 · Performance: none at rest · After H3 and G3

**Files.** Modify `Panels/WebStudio/Network/Diagnostics/PathDetail.swift`, `Remote/PathHistory.swift` and `Panels/IPLookupView.swift`.

- [ ] A chosen hop shows its number, addresses, times, how often it answered, and the kind of address from `HostLookup.Kind`.
- [ ] "Look Up Networks" adds each public hop's network name and number, with the service chosen in Settings for Host Lookup. Say first when that service sends the addresses off this Mac (`GeoProvider.leavesTheMac`). It never runs by itself.
- [ ] "Add Destination" follows a second host. Shared hops are drawn once and split where the routes part, as in your third picture.
- [ ] Host Lookup gets "Show Path" on each address. It opens the page with the address filled in.
- [ ] Copy the run as text, and export it as JSON or CSV with `ResultExport`.

**Check.** PURE for joining two routes: none, some and all hops shared. BUILD, LOOK.

## Part J: Saved commands

One list holds the saved commands: `AppSettings.skills`. The Skills panel, Command Studio → Saved, the composer's menu, the palette and Automations all read it. So the panel can go, and the list stays where it is.

### J1. Saved stands on its own in Command Studio

☁️→💻 · S · 🟩 · Performance: none · After Z1

**Files.** Add `CommandCenter/SavedCommandsView.swift` (**NEW**). Modify `CommandCenter/CommandCenterView.swift` and `App/SkillsView.swift`.

- [ ] Move what `SkillsView` shows inside Command Studio, with its editor, into `SavedCommandsView`. It looks and works exactly as it does now: Use, Edit, delete, "Save Draft as Skill" and "Reference for …".
- [ ] `SkillsView` no longer has a `studio` part. From here on, a change to one cannot break the other.
- [ ] The choice at the top reads "Commands" and "Favorites".
- [ ] `store` opens it with a new `openSavedCommands()`, which sets `WorkbenchModel.section` to `.saved`.

**Check.** BUILD, LOOK. Save, use, edit and delete one in Command Studio, and see it change in the composer's menu.

### J2. Retire the Skills panel

☁️→💻 · S · 🟩 · Performance: none · After J1, choice 15

**Files.** Delete `App/SkillsView.swift`. Modify `Chrome/RailModel.swift`, `Workspace/WorkspaceStore.swift`, `Workspace/DockRegionView.swift`, `Chrome/CommandPalette.swift`, `Automations/AutomationsView.swift`, `scripts/input-logic-check/main.swift` and `README.md`.

- [ ] Remove the case from `RailItem` and `SidePanel`. Leave a comment that the raw value `skills` is taken and is never used again.
- [ ] Check that a saved button and a saved layout with `skills` in them load, and only that item is gone. `RailPins.decode` and `DockLayout.reconciled` already drop unknown names.
- [ ] The palette's "Skills" stays, under its ID `skills.open`, and opens Command Studio → Saved.
- [ ] In Automations, "Save one on the Skills page first" becomes "Save one in Command Studio → Saved first", with a button that goes there.

**Leave alone.** The stored key `skills`, the type `Skill`, the two Automations actions and the local API. Every saved command stays.

**Check.** PURE, BUILD, TESTS. In the mirror: save two commands and an automation that uses one, pin Skills to the rail, then open the new build. Both commands and the automation still work.

## Part K: Canvas

A board for plans: shapes, arrows that stay attached, notes and images. It is drawn by the app itself, so it follows your theme and needs no new package.

```text
┌ Canvas ─ Lab plan ✕ │ Launch ✕ │ ＋ ───────────────── ↶ ↷   100% ▾ ┐
│                                                     │ POSITION      │
│   ┌──────────┐        ┌──────────┐                  │ X 120  Y 81   │
│   │ Firewall │ ─────▶ │  Switch  │                  │ W 170  H 70   │
│   └──────────┘        └────┬─────┘                  │ ALIGN ⫷ ⫸ ⊤ ⊥ │
│                            ▼                        │ FILL   ○      │
│                       ( Web VM )   note: ask Sam    │ LINE   ●      │
│        [ ▸  ✋  ▭  ◯  ↗  ✎  ⌫  T  🖼 ]              │               │
└─────────────────────────────────────────────────────┴───────────────┘
```

**Not in this round.** Sharing, working on one board with others, and live links to tasks or mail, which Macro's own canvas has.

### K1. The document and its rules

☁️ Cloud · M · 🟩 · Performance: none · After Z1

**Files.** Add `Canvas/CanvasDocument.swift`, `Canvas/CanvasGeometry.swift` and `Canvas/CanvasHistory.swift` (all **NEW**, Foundation only).

**Produces.**

```swift
struct CanvasItem: Codable, Equatable, Identifiable {
    enum Shape: Codable, Equatable {
        case rectangle, ellipse, text, pencil(points: [CanvasPoint]), image(file: String)
        case arrow(from: CanvasEnd, to: CanvasEnd)
    }
    let id: UUID; var shape: Shape; var frame: CanvasRect
    var text: String; var style: CanvasStyle; var group: UUID?
}
enum CanvasEnd: Codable, Equatable { case free(CanvasPoint), attached(item: UUID) }
struct CanvasDocument: Codable, Equatable { var version = 1; var name: String; var items: [CanvasItem] }
struct CanvasHistory { mutating func apply(_ change: CanvasChange, to document: inout CanvasDocument)
                       mutating func undo(_ document: inout CanvasDocument) -> Bool
                       mutating func redo(_ document: inout CanvasDocument) -> Bool }
```

- [ ] Limits: 5,000 items, 20,000 points in one pencil line, 100 undo steps. A file from a newer version opens read only and is never written over.
- [ ] Check: hit testing for each shape, where an arrow meets a rectangle and an ellipse, moving a shape moves its arrows, deleting a shape leaves the arrow's end where it was, and undo returns exactly the earlier document.
- [ ] Colours are stored by role, such as text, accent or one of the eight theme colours, so a board follows a theme change.

**Check.** PURE, BUILD.

### K2. The panel, its boards and saving

☁️→💻 · M · 🟩 · Performance: saves off the main thread · After K1

**Files.** Add `Canvas/CanvasStore.swift` and `Canvas/CanvasPanel.swift` (both **NEW**). Modify `Chrome/RailModel.swift`, `Workspace/WorkspaceStore.swift`, `Workspace/DockRegionView.swift`, `Chrome/CommandPalette.swift`, `App/iTERMiNALApp.swift`, `scripts/input-logic-check/main.swift` and `README.md`.

**Produces.** `RailItem.canvas` and `SidePanel.canvas` (raw value `"canvas"`, title "Canvas", icon `square.on.circle`, `dockMinimum` 380 × 320).

- [ ] Each board is a folder under `~/Library/Application Support/iTERMiNAL/Canvases/`, with `canvas.json` and its images. Only your account can read it, as with HTTP drafts.
- [ ] Save half a second after the last change, as Notes does, with an atomic write. Save at once on quit, beside `flushNotes()`.
- [ ] Boards are tabs in the style of `PanelTab`. Closing a tab keeps the board. Deleting one asks first and moves it to the Trash.
- [ ] A board that cannot be read shows its path and "Show in Finder". It is never replaced by an empty one.

**Check.** BUILD, TESTS for save, reopen and a damaged file. LOOK at the empty panel.

### K3. Draw, choose, move and zoom

☁️→💻 · L · 🟨 · Performance: redraws only what changed · After K2

**Files.** Add `Canvas/CanvasView.swift` and `Canvas/CanvasToolbar.swift` (both **NEW**).

- [ ] Draw with one `NSView` in an `NSViewRepresentable`. Draw only the items in the visible part, and set only the changed rectangle as needing display.
- [ ] Tools: select, hand, rectangle, ellipse, arrow, pencil, eraser, text, image. One letter each, only while the board has the keyboard, so no app shortcut changes.
- [ ] Select with a click, Shift, or a rectangle. Move, resize from eight handles, nudge with the arrow keys, and delete.
- [ ] Zoom from 10% to 800% with a pinch, and with ⌘ and the scroll wheel. Two fingers move the board. "Fit" shows everything.
- [ ] Undo and redo through the window's `UndoManager`, one step for one drag.

**Check.** BUILD, LOOK. On the Mac, move around a made-up board of 2,000 items and stay above 50 frames a second, or write down the number reached. With the panel closed, COST matches the baseline.

### K4. Arrows that stay attached, and text

☁️→💻 · L · 🟨 · Performance: none at rest · After K3

**Files.** Modify `Canvas/CanvasView.swift` and `Canvas/CanvasGeometry.swift`. Add `Canvas/CanvasTextEditor.swift` (**NEW**).

- [ ] Dragging an arrow near a shape highlights it and attaches there. The arrow then follows when the shape moves.
- [ ] Straight and stepped lines, with an arrowhead on either end, both or none.
- [ ] Double-click a shape to write in it. Text wraps inside, and the shape grows only if asked. Esc ends, and an empty text item disappears.
- [ ] Each item has a label for VoiceOver: its kind, its text, and what it connects to.

**Check.** PURE for stepped lines around a shape. BUILD, LOOK. Typing Japanese or an accent with a dead key works.

### K5. Images, groups, alignment and the side column

☁️→💻 · L · 🟩 · Performance: images are made smaller for the screen · After K4

**Files.** Add `Canvas/CanvasInspector.swift` and `Canvas/CanvasArrange.swift` (both **NEW**, the second Foundation only). Modify `Canvas/CanvasStore.swift` and `Canvas/CanvasView.swift`.

- [ ] Paste, drop or choose an image. Copy it into the board's folder, 20 MB at most. Read it at screen size with ImageIO, never at full size. A web address that is dropped is not loaded.
- [ ] Group and ungroup, bring to front and send to back, align six ways, and space evenly.
- [ ] The side column shows position, size, rotation for shapes, line, fill, corner and opacity. It folds away in a narrow panel.
- [ ] Lines that appear while dragging help to line things up with a neighbour.

**Check.** PURE for `CanvasArrange`, BUILD, LOOK.

### K6. Export, copy and ways in

☁️→💻 · M · 🟩 · Performance: none at rest · After K5

**Files.** Add `Canvas/CanvasExport.swift` (**NEW**). Modify `Canvas/CanvasPanel.swift`, `Chrome/CommandPalette.swift` and `README.md`.

- [ ] Export the board or the selection as PNG at one, two or three times the size, and as PDF, with or without the background. Keep a PNG under 16,000 pixels on a side.
- [ ] "Export Board…" and "Import Board…" use one `.canvas.json` file with its images inside. An import is checked like a file from a stranger: the limits of K1, and no path from the file is used.
- [ ] Copy puts a picture on the clipboard, and the items themselves for another board.
- [ ] Palette: "New Canvas" and "Open Canvas: <name>".

**Check.** PURE for a damaged or hostile import file. BUILD. Open the PNG and the PDF in Preview.

## Part M: Tasks as a manager

Tasks lists shells today. It becomes the one place that shows everything you have open or changed: what it is, where it is, what it costs, and how to get to it, stop it or clear it.

```text
┌ Tasks ──────────────────────────────────────────── filter ▸          ┐
│ RUNNING                                                              │
│ ● npm run dev        Space 1      12%   340 MB   2h 05m   Go to Stop │
│ ● btop               btop panel    3%    18 MB     14m    Go to Stop │
│ OPEN WORK                                                            │
│ ◆ GET api.local/v1   Web Studio   not sent       2 min    Go to ⌫ 📌 │
│ ◆ office.pcapng      #HEX         3 edits        just now Go to ⌫ 📌 │
│ RECENTLY CLEARED                                                     │
│ ◇ draft: find . -na… Command Studio              1 min    Bring back │
└──────────────────────────────────────────────────────────────────────┘
```

**What this part can and cannot do**

- Processor and memory are exact for things that run as their own process: shells, what they started, btop, superfile and tunnels. Panels share one process, and macOS cannot split it. They show a state instead, such as "loading" or "3 edits".
- Nothing is thrown away by surprise. Today closing a panel keeps its contents, and that stays the default until you change it (choice 16).

### M1. One list of everything that is open

☁️ Cloud · M · 🟩 · Performance: none · After Z1

**Files.** Add `Workspace/OpenWork.swift` (**NEW**, Foundation only). Modify the models named below.

**Produces.**

```swift
enum WorkState: Equatable { case blank, kept, changed(String) }      // "3 edits", "not sent"
struct OpenWork: Identifiable, Equatable {
    let id: String; let panel: String; let title: String
    let state: WorkState; let changedAt: Date?; let isBusy: Bool
    let canClear: Bool; let canPin: Bool
}
protocol WorkHolding: AnyObject { var openWork: [OpenWork] { get }; func clearWork(_ id: String) -> Bool }
```

- [ ] Give `WorkHolding` to `HTTPClientModel`, `BytesViewerModel`, `ByteToolsModel`, `DataPanelModel`, `BrowserTabsModel`, `WorkbenchModel` and `NotesModel`. Use what they already know: `holdsUnsentWork`, `isDirty`, `tabs`, `ByteTool.defaults` and `WorkbenchModel.sample`.
- [ ] "Blank" means as a new one would be. "Kept" means saved elsewhere and not changed since: a note, a pinned tab, a saved request. Only "changed" and busy ones are listed, as you asked.
- [ ] A title never holds a secret. A web address goes through `HTTPRedaction.redactedURL`, and a command line through `SecretRedactor.redact`.

**Check.** PURE for the rules, with a small fake model. BUILD, TESTS: a new model of each kind is blank.

### M2. What each process costs

☁️→💻 · M · 🟨 · Performance: one reading every 2 seconds, only while Tasks shows · After C6

**Files.** Add `Terminal/ProcessTree.swift` (**NEW**, the joining part Foundation only) and `Terminal/ProcessCost.swift` (**NEW**).

**Produces.** `enum ProcessTree { static func members(of root: Int32, parents: [Int32: Int32]) -> Set<Int32> }`. `final class ProcessCostSampler: ObservableObject { func start(); func stop(); func cost(of sessionID: UUID) -> (cpu: Double, memory: UInt64)? }`.

- [ ] Read the process table once with `sysctl(KERN_PROC_ALL)`, off the main thread, and the time and memory of our own ones with `proc_pid_rusage`. Start from each session's `engine.shellPID`.
- [ ] Add up a shell and everything under it. The percentage has the same meaning as in `ProcessMetrics`: 100% is one core.
- [ ] Say what is missing: programs inside tmux belong to tmux's own server, and a remote command costs the other machine, not this one.

**Check.** PURE: a tree with a loop, a process that ended, and a number that was used again. BUILD. COST: with Tasks closed it matches the baseline, and with Tasks open it adds less than 1% of one core.

### M3. The new Tasks panel

☁️→💻 · L · 🟨 · Performance: none when closed · After M1 and M2

**Files.** Add `Panels/TasksPanel.swift` (**NEW**). Modify `App/MainWindowView.swift` (`TaskManagerView`, `TaskRow` and `TaskFilterField` move out), `Workspace/WorkspaceStore.swift` and `Workspace/DockRegionView.swift`.

- [ ] Move the code in one commit without a change, then build on it. `allTasks()`, `reveal(_:)` and `stopTask(_:)` keep what they do, because the shortcut action "Get Running Tasks" uses the first.
- [ ] Two sections, "Running" and "Open work", with the columns above. A narrow panel hides the cost first, then the time.
- [ ] Tunnels from `SavedTunnelRunner` and `TunnelManager` are listed under Running, with their own Stop.
- [ ] "Go to" opens the panel and the right tab in it. "Stop" ends a process. "Clear" makes one thing blank. "Close" puts its panel away. Each is a button with a name for VoiceOver.
- [ ] Clear asks first only when there are unsaved edits to a real file.

**Check.** PURE, BUILD, TESTS, LOOK with no rows, 3 rows and 60 rows.

### M4. Several #HEX files at once

☁️→💻 · L · 🟨 · Performance: hidden tabs do no work · After M1

**Files.** Add `Workspace/PanelSessions.swift` (**NEW**). Modify `Workspace/WorkspaceStore.swift`, `Workspace/WorkspaceStore+Bytes.swift`, `Panels/BytesViewerPane.swift` and `App/iTERMiNALApp.swift`.

**Produces.** `final class PanelSessions<Model: ObservableObject & Identifiable>: ObservableObject { let maxTabs: Int; var tabs: [Model]; var selected: Model; func add() -> Model?; func close(_ id: Model.ID) }`.

- [ ] `panelBytes` becomes the selected tab of `panelBytesTabs`, so code that uses it keeps working. Eight tabs at most. With one tab, no tab strip shows and the panel looks as it does today.
- [ ] A file opened from somewhere else goes to a new tab. A file that is already open comes to the front.
- [ ] Split the panel side by side to compare two files. Each side has its own selection.
- [ ] `applicationShouldTerminate` asks about every tab with edits, one after another. Cancel on any of them stops the quit.
- [ ] Settings that are kept, such as `bytes.mode`, follow the tab in front only.

**Check.** PURE for the tab rules, BUILD, TESTS: edit two files, quit, and both questions come.

### M5. Several Web Studio and Bytes sessions

☁️→💻 · L · 🟨 · Performance: as M4 · After M4 and G3

**Files.** Modify `Workspace/WorkspaceStore.swift`, `Workspace/PoppedPanels.swift`, `Panels/HTTPClientPane.swift`, `Panels/ByteToolsPane.swift` and `Workspace/WorkspaceModels.swift`.

- [ ] Web Studio tabs in the side panel, each with its own Requests, Site Explorer and Host Lookup. Web Studio can already be opened several times as split panes, and that stays.
- [ ] The first tab keeps `sidePanelHistoryID`, so its history and its draft stay. The other tabs get IDs that are stored in `PanelStateSnapshot` as a new optional field. `pruneOrphanedHTTPHistory()` must know them, or it deletes their history.
- [ ] `askToOpenFile`, `askToLoadURL` and `askToLoadNetworkEntry` go to the tab in front, and still ask before replacing anything.
- [ ] `hostChanged()` runs for every tab when the panel moves to another window.
- [ ] Bytes gets tabs the same way. Nothing typed there is stored, because people paste keys into it.

**Check.** PURE, BUILD, TESTS: two explorers walk two sites without mixing, an older state file still opens, and the history of both tabs survives a relaunch.

### M6. Clear on close, with a way back

☁️→💻 · L · 🟨 · Performance: frees memory when on · After M3, choice 16

**Why.** You asked that closed panels go back to blank. That can also lose work, so it is a setting, and the last things cleared can come back.

**Files.** Add `Workspace/ClearedWork.swift` (**NEW**). Modify `Workspace/WorkspaceStore.swift` (`closePanel`), `Settings/AppSettings.swift`, `Settings/PanelsSettingsViews.swift` and `Panels/TasksPanel.swift`.

- [ ] Settings → Panels: "When I close a panel", with "Keep its contents" (the default, as today) and "Clear it, unless pinned or saved".
- [ ] Clear only when a person closes the panel. Hiding the panel area, moving a panel to its own window, quitting and restoring do not clear.
- [ ] Keep the last ten cleared things in memory, and list them under "Recently cleared" with "Bring Back". They are gone after a quit. For Bytes, keep nothing.
- [ ] Unsaved edits in #HEX always ask first. A request that is being sent, or a crawl, is stopped and named.
- [ ] Clearing Browser tabs ends their pages, which is where the real saving in memory and processor use is.
- [ ] "Clear All Open Work…" in Tasks and in the palette says how many things it clears. Pinned, saved and running things stay.

**Check.** PURE for what may be cleared, BUILD, TESTS: for every panel, close, bring back, and the contents are the same.

### M7. Pin work so it survives a quit

☁️→💻 · L · 🟨 · Performance: none at rest · After M3 and M5

**Why.** Today a pinned Browser tab is gone after a quit, and so are Data tabs and the open #HEX file.

**Files.** Add `Workspace/PinnedWork.swift` (**NEW**, the stored form Foundation only). Modify `Workspace/WorkspaceStore.swift`, `Panels/BrowserPane.swift`, `Panels/DataPanel.swift` and `Panels/TasksPanel.swift`.

- [ ] Store pins in one file in Application Support that only your account can read. Forty at most. It is never part of an exported backup.
- [ ] Store the least that brings it back: a Browser tab's address, a #HEX or Data file's path, a Command Studio draft's text. Data needs to remember a tab's file for this.
- [ ] An address, a command or a text in which `HTTPRedaction` or `SecretRedactor` finds a secret is not stored. Say so, and keep it until the quit only.
- [ ] After a launch, pins come back as quiet rows. A Browser page loads and a file is read only when you open it. If a file has moved, the row says so.
- [ ] A pinned thing leaves the list after a relaunch until you change it, as you asked. "Show Pinned" lists them all.

**Check.** PURE: a file from a newer version, a missing file, a secret in an address. BUILD, TESTS.

### M8. Start fresh, and the rest of the panels

☁️→💻 · M · 🟩 · Performance: none · After M6 and M7

**Files.** Modify `Settings/AppSettings.swift`, `Settings/PanelsSettingsViews.swift`, `Workspace/WorkspaceStore.swift`, `CommandCenter/CommandCenterWorkbench.swift` and `README.md`.

- [ ] Add "Start with empty panels" to Settings → Panels, off by default. With it on, a launch opens the panels you had, and only pinned and saved things in them. It is separate from the existing setting that reopens your Spaces and terminals, which stays as it is.
- [ ] With it on, the unsent Web Studio request is not put back unless it is pinned. Its draft file stays for one more launch, so "Bring Back" can find it.
- [ ] Command Studio opens with an empty line instead of the example `ls -lth | head -3`, and shows the example as grey text (choice 17).
- [ ] Walk through every panel, iView and Canvas included, and check it against the M1 rules. Write a table of what each one keeps after a close and after a quit, in the README.

**Check.** BUILD, TESTS, LOOK at Command Studio. Use each panel, quit, reopen, and compare with the table.

## Part N: Data use, and the L1 to L7 map

Two things that depend on what macOS reveals. They come last, so a surprise here holds up nothing else.

**What is exact and what is not**

| What | How good the number is |
| --- | --- |
| Terminals, btop, tunnels, and programs they start | Measured by macOS for each process. A command that ends between two readings can be missed. |
| Web Studio requests | Measured by macOS for each request |
| Browser tabs | An estimate. All pages share one WebKit process for the network, and macOS offers no public way to tell whose traffic it carries. |
| Work on another machine over SSH | Only the SSH traffic itself |

### N1. Read macOS's own counters

💻 Mac only · M · 🟨 · Performance: to be measured here first · After M2

**Why.** macOS has no public programming interface for traffic per process. Its own tool `nettop` prints it, and two open-source apps read it without a password. Nothing of this was tried for this plan, so this task starts by finding out.

**Files.** Add `Remote/TrafficReading.swift` (**NEW**, Foundation only), `Remote/TrafficSampler.swift` (**NEW**) and a section in `docs/development/upgrade/BASELINE.md`.

**Produces.**

```swift
struct TrafficReading: Equatable {
    struct Count: Equatable { var received: UInt64; var sent: UInt64 }
    let at: Date; let byProcess: [Int32: Count]
}
enum TrafficReader {
    static let arguments: [String]
    static func parse(_ csv: String, at: Date) -> TrafficReading?
}
```

- [ ] First run `/usr/bin/nettop -P -L 1 -x -n -t external -J bytes_in,bytes_out` as a normal user. Write down the output's first lines with names changed, how long it takes, and its processor use. Write down which columns `nettop -L 1 -n -m tcp` offers for each connection, for N6.
- [ ] If it asks for a password, shows only part of the processes, or costs more than 1% of one core at one reading every 5 seconds, stop here and tell Gotti. N2 to N4 then wait for a decision.
- [ ] Parse from the end of each row, because a process name can hold a comma or a dot. The number after the last dot is the process ID. The counters are totals, so use the difference of two readings. A smaller total means a new process, and starts at zero.
- [ ] One reading every 5 seconds, and only while something shows it.

**Check.** PURE with the real output from step one, a cut-off one and a process ID that was used again. BUILD.

### N2. Give traffic to the terminal or tool it belongs to

☁️ Cloud · M · 🟨 · Performance: part of the same reading · After N1

**Files.** Add `Remote/TrafficLedger.swift` (**NEW**, Foundation only).

- [ ] Join process IDs to sessions with `ProcessTree` from M2: terminal tabs, dock tabs, the composer's shell, btop, superfile, and tunnels by their own process.
- [ ] Each owner has an ID, a name and a kind, so the list can say "Space 1 · zsh · curl". A process that left its terminal stays with the owner it was last seen under.
- [ ] Keep totals for this session, and for each of the last 60 minutes. When a tab closes, its total stays in the list, marked as closed.
- [ ] Show what cannot be placed as "Other apps on this Mac", in one line. Never guess an owner.

**Check.** PURE: a program started and ended between two readings, a tab that closes, and two tabs running the same program.

### N3. Web Studio and the Browser

☁️→💻 · M · 🟨 · Performance: one number per request · After N2

**Files.** Modify `Panels/HTTPRequestExecutor.swift`, `HTTP/NetworkCapture.swift`, `Panels/BrowserNetworkLog.swift` and `Remote/TrafficLedger.swift`.

- [ ] Web Studio: add up the header and body bytes that `URLSessionTaskTransactionMetrics` gives for each hop, in `didFinishCollecting`. Count Requests, Site Explorer and crawls apart.
- [ ] Browser: add the `transferSize` that pages report for what they load, by tab. Many sites hide it for files from other addresses. Mark every Browser number with "about", and count how many loads had no number.
- [ ] Nothing about a page is stored. Only the sums are kept, and they end with the tab.
- [ ] Do not use private WebKit calls.

**Check.** PURE for the messages, including one that claims a huge or negative size. BUILD, TESTS with the local test server: a 1 MB answer counts as about 1 MB.

### N4. The Data Use page

☁️→💻 · M · 🟩 · Performance: nothing when hidden, unless switched on · After N3

**Files.** Add `Panels/WebStudio/Network/LocalNetwork/DataUseDetail.swift` (**NEW**). Modify `NetworkDestination`, `Settings/AppSettings.swift` and `Panels/TasksPanel.swift`.

- [ ] A page "Data Use" under Local Network: owner, kind, sent, received, now, and a small line for the last hour. Sort by any column. "Go to" opens the owner.
- [ ] Group by panel, terminal, tool and Browser tab. Show the Mac's total from `SystemMetrics` beside the sum, so the difference is in plain sight.
- [ ] It counts while the page is open. "Keep counting in the background" is off by default, and says what it costs, with the number from N1.
- [ ] Tasks shows sent and received for a row when counting is on.
- [ ] "Reset" and "Export…" with `ResultExport`.

**Check.** PURE, BUILD, LOOK. On the Mac, `curl` a 100 MB file in a tab: the row shows about 100 MB. COST with the page closed matches the baseline.

### N5. Layers, part 1: what a connection runs on

☁️ Cloud · L · 🟨 · Performance: one reading, from a button · After N2 and G6

**Why.** Datadog's L1 to L7 map joins data from its own programs on every machine. This one joins what this Mac can see, for one app or one connection at a time.

**Files.** Add `Remote/LayerMap.swift` (**NEW**, Foundation only). Modify `Remote/LocalNetworkSnapshot.swift`, only to hand out the unformatted `lsof` text.

**Produces.**

```swift
struct LayerMap: Equatable {
    enum Kind: CaseIterable { case app, container, host, connection, route, interface, hop, destination }
    struct Layer: Equatable {
        let kind: Kind; let title: String; let details: [String]
        let source: String; let at: Date; let missing: String?     // why it is empty
    }
    let layers: [Layer]
}
```

- [ ] The layers, from the top: the app or terminal tab, the container if there is one, this Mac, the connection with its ports, the address and route, and the interface with its state.
- [ ] Join a container through its published ports, with what `ContainerListing` already reads. Say "guessed from port 8080" when that is the only link.
- [ ] A layer that is not known is shown empty with the reason. It is never made up.

**Check.** PURE: a plain app, one in a container, a connection through an SSH tunnel, a VPN, IPv6, and a program of another account that `lsof` cannot see.

### N6. Layers, part 2: how healthy is it

☁️→💻 · M · 🟨 · Performance: one reading, from a button · After N5 and H2

**Files.** Modify `Remote/TrafficReading.swift` and `Remote/LayerMap.swift`.

- [ ] For each connection, show its state, round-trip time, and data that was sent again or arrived out of order, from the columns N1 wrote down. If N1 found a column missing, leave its line out.
- [ ] Count failed connections from Web Studio's own errors, and sockets waiting to connect.
- [ ] For an HTTPS destination, add the protocol, TLS version and certificate end date, if Web Studio has talked to that host in this session. Nothing new is asked.
- [ ] "Trace" adds the hops from H2.

**Check.** PURE with the output from N1. BUILD.

### N7. Layers, part 3: the map

☁️→💻 · L · 🟨 · Performance: none at rest · After N6 and H4

**Files.** Add `Panels/WebStudio/Network/Diagnostics/LayersDetail.swift` (**NEW**). Modify `NetworkDestination`, `Panels/TasksPanel.swift` and `README.md`.

- [ ] A page "Layers" under Diagnostics. Choose a running app, a terminal tab or a connection, then "Inspect".
- [ ] Draw the layers as a column on the left, the path in the middle and the destination on the right, with `NodeGraphView`. Choosing any part shows its details and where they came from.
- [ ] "Compare" puts two destinations side by side.
- [ ] Tasks gets "Inspect Network" on a running row.
- [ ] One line says the limit: other machines show only as addresses, because their inside is not visible from here.

**Check.** BUILD, LOOK with a made-up map of each kind from N5. On the Mac, inspect a browser page, an SSH tab and a container.

## Order of work, and where you try it

```text
START    review the plan ─▶ Z1
PHASE 1  numbers, names and buttons   💻 Z2 → 💻 A15   |   A1 → A2 → A3 → A4
  ▣ you try it, and decide on A16
PHASE 2  rails and tools              A5 → A6 → A7 → A8   |   A16 → A17
  ▣ you try it
PHASE 3  iView                        F1 → F2 → F3 → F4 → F5 → F6 → F7 → F8 → F9 → F10 → F11 → F12 → F13 → F14
  ▣ you try it
PHASE 4  speed                        C1 → C2 → C3 → C4 → C6   |   💻 C5   |   💻 C7
  ▣ you try it, and decide on the GPU default
PHASE 5  look                         B1 → B2 → B3 → B4 → B7 → B8 → B5 → B6 → B10   |   B11 → B12   |   💻 B9 last
  ▣ you try it
PHASE 6  plugins                      D1 → D2 → D3 → D4   |   D5 → D6 → D7 → D8 → D9
  ▣ you try it
PHASE 7  new ideas                    E1 → E5   |   E2   |   E3 → E4
  ▣ you try it
PHASE 8  network and saved commands   G1 → G2 → G3 → G4 → G5 → G6   |   H1 → H2 → H3 → H4   |   J1 → J2
  ▣ you try it
PHASE 9  canvas                       K1 → K2 → K3 → K4 → K5 → K6
  ▣ you try it
PHASE 10 tasks as a manager           M1 → M2 → M3 → M4 → M5 → M6 → M7 → M8
  ▣ you try it, and decide on clear on close
PHASE 11 data use and layers          💻 N1 → N2 → N3 → N4 → N5 → N6 → N7
  ▣ you try it
END      final review ─▶ main
```

The `|` marks work that can run side by side, as long as each card's "After" line is met. One rule keeps that safe: **one open pull request at a time per shared file.** The files that collide are `Settings/AppSettings.swift`, `Settings/SettingsDetailViews.swift`, `Chrome/WindowFrame.swift`, `Chrome/SidebarView.swift`, `App/MainWindowView.swift`, `Workspace/WorkspaceStore.swift`, `Chrome/RailModel.swift`, `Chrome/CommandPalette.swift`, `Panels/HTTPClientPane.swift`, `IView/IViewPanel.swift`, `IView/IViewModel.swift`, `scripts/input-logic-check/sources.txt` and `scripts/input-logic-check/main.swift`. Merge the older one first, then bring the other up to date.

Each ▣ happens on your Mac. 💻 marks a task that only runs there, and everything else can be written in the cloud. Each ▣ is also a handoff: Prompt 6 writes the notes for the next agent there. Phase 3 is the longest, with 14 tasks. iView is already useful after F7, so you can ask for an early try there. Phases 8 to 11 are your additions. Phase 9 stands on its own, so you can move it forward. Phase 10 needs Phases 4 and 8, and Phase 11 needs Phases 8 and 10. You can skip a phase, or stop after any of them and go to the final review.

**Where each phase runs**

| Phase | Best place to build it | Tasks that need your Mac, and what they need there |
| --- | --- | --- |
| 1. Numbers, names and buttons | Start on the Mac with Z2 and A15. A1 to A4 in the cloud. | Z2: iTERMiNAL open, and Xcode for the Release build. A15: iTERMiNAL open, with btop and superfile. |
| 2. Rails and tools | Cloud | None |
| 3. iView | Cloud | None to build. At the stop, have a few real files ready: a capture, a network log, a CSV and a PDF. |
| 4. Speed | Cloud for C1 to C4 and C6. Mac for C5 and C7. | C5 and C7: Xcode, and the test copy of the app open |
| 5. Look | Cloud. Finish on the Mac with B9. | B9: Xcode, and your mouse and keyboard free while it runs |
| 6. Plugins | Cloud | None |
| 7. New ideas | Cloud | None |
| 8. Network and saved commands | Cloud | None to build. At the stop, be on your own network, with a phone or a printer on it. |
| 9. Canvas | Cloud | None |
| 10. Tasks as a manager | Cloud | None |
| 11. Data use and layers | Start on the Mac with N1. The rest in the cloud. | N1: a terminal on the Mac, and about half an hour of readings |

Where the table says Cloud, both Linux and a remote Mac will do. Every phase can also be built on the Mac from start to finish. In that case the agent can look at each change itself. The stop at the end always needs your own Mac, whoever built the phase. The plan review, Z1 and the final review's paperwork run in either place.

**What to try at each stop**

Use a Release build of `upgrade/all-tasks` in the mirror, so your real settings and data stay untouched. An agent on your Mac can build it and run the COST check for you. The "Try on the Mac" lines in PROGRESS.md list anything else.

| After phase | Look at | Decide |
| --- | --- | --- |
| 1 | APP and MAC labels at full and smallest window size. The sidebar buttons at Compact, Regular and Large, with the pointer on them. The figures move when the sidebar closes. | From the A15 numbers: is A16 worth doing? |
| 2 | Right rail on and off. Tuck each rail, then move the pointer to the edge: it opens without resizing the terminal. Hide the panels for 15 seconds and btop stops, then comes back. Both switches. | Which icons start on the right rail |
| 3 | Drop in your own files: a capture, a syslog or CEF log, a CSV, JSON, XML, a PDF, an HTML page and a .gz log. Each opens in the right view. Filter and sort a large one while you type in a terminal. Follow a growing log, scroll up and jump back. Show a packet in #HEX, and a JSON file in Data. Open a container's log. | Which formats to add next, if any |
| 4 | Type during heavy output. Change the accent and watch every window follow. Quit right after moving a tab, and it is still there. | From the C5 numbers: GPU drawing on or off by default? From C7: wait for SwiftTerm 2.0? |
| 5 | Everything at default looks like the Z2 pictures, apart from the intended changes. Then try glow, depth, accent areas, a saved look and your own theme, in light and dark. | The larger fixes that B9 lists |
| 6 | Turn each integration on and off. Quit and start Docker. Add one card of your own. | |
| 7 | History graphs, Focus mode, a log alert, and the status bar order. | |
| 8 | Open Network as its own panel. Look up a host from Web Studio's top row, then "Show Path". Let a path run for five minutes. Press "Find Devices", and name two of them. Use a saved command from Command Studio, the composer and an automation. | Whether the map needs anything else |
| 9 | Draw a plan of your lab with shapes, arrows, notes and a picture. Move a shape, and its arrows follow. Quit, reopen, and export it. | |
| 10 | Open two #HEX files and two Web Studio tabs, and change them. Find them in Tasks, go to each, clear one and bring it back. Pin a Browser tab and a file, quit, and reopen. Turn on "Clear it, unless pinned or saved" and use it for a day. | Should closing a panel clear it by default? |
| 11 | Download a file in a terminal and in Web Studio, and compare the numbers with the size. Inspect an SSH tab, a container and a web page. | Whether counting in the background is worth its cost |

**If something is wrong,** tell an agent what you saw. It fixes it as a small follow-up, on a branch like any task, and adds it to that task's block in PROGRESS.md. **If you don't want it,** use Prompt 4 to take that one task out. Either way, what you said goes into HANDOFF.md.

## Final review

This is the one gate before `main`. Start it after the last phase you want. Anything left over can wait for a later round.

**The agent prepares** (Prompt 5)

- [ ] `upgrade/all-tasks` contains the latest `main`, and the running pull request has no conflict and passes every check.
- [ ] Its description has one row per task: what changed, its pull request, and how it was checked. Skipped and taken-out tasks are listed with the reason.
- [ ] PROGRESS.md and HANDOFF.md match the merged pull requests, and no unfinished task is left without a note.
- [ ] The description also has before and after pictures, the COST numbers beside the Z2 baseline, and a list of every new setting with its default.

**You check, on your Mac,** with the same kind of build as at the phase stops.

- [ ] With every new setting at its default, the app looks like the Z2 pictures. Only A1, A3, A4, B2, B3, G2, G3, J2, M3 and M8 should look different.
- [ ] Your six requests work together: the named figures, the right rail and the tuck, the sidebar buttons, iView, and the btop and superfile switches.
- [ ] Your additions work together: the Network panel, the path view, Canvas, Tasks, and your saved commands in Command Studio.
- [ ] Idle, typing, heavy output and btop cost no more than the Z2 baseline.
- [ ] Nothing is lost. First build `main` in the mirror, make a few Spaces, tabs and notes, and quit. Then build `upgrade/all-tasks` over it, and everything is still there.
- [ ] Your daily things still work: ssh, splits, pop-outs, Files, Web Studio, and sleep and wake.

**Then you merge.** Mark the running pull request as ready and merge it into `main` with a merge commit, so each task stays a separate commit. This publishes a build.

## Left out on purpose

| Idea | Why not now |
| --- | --- |
| Switching to the Ghostty engine | The repository's own design note describes a large change. It would take several days at least. |
| Moving to SwiftTerm 2.0 | Still a pre-release. C7 tests it first. |
| Moving to SwiftTerm 1.21.0 | It would lose fixes that 1.20.0 has. |
| Rewriting all state with Apple's newer `@Observable` | 71 files watch `AppSettings`. C1 and C6 remove the worst of it in small steps. |
| Plugins that run code inside the app | A bad plugin could crash every terminal or read everything in it. D9 covers most needs safely. |
| Animated or pulsing glows | They draw all the time, and work against "no slower". |
| HDR glow on icons | It needs a Metal layer for each icon. |
| ODBC in iView | It is a live connection with drivers and logins, not a file. F11 reads SQLite files. |
| Packet streams, decryption and live capture in iView | Each is a large tool of its own. iView lists packets and shows their layers, and Wireshark does the rest. |
| Files on other machines in iView | Download the file first. Reading it in place would mean a connection for every scroll. |
| Datadog's full L1 to L7 map | It needs Datadog's own programs on every machine, and its cloud service. N5 to N7 show what this Mac can see. |
| Which switch or access point a device uses | Only your router or access points know that. Their own interface could feed a service card later. |
| Exact traffic for each Browser tab | macOS offers no public way to tell. N3 gives an estimate. |
| Processor use for each panel | Panels share one process. Terminals and tools have their own, so they get numbers. |
| Shared boards, and live links on a canvas | Both need a server or other apps' data. |

## What to look at and measure on your Mac

These are the things the code cannot tell. A Claude Code session on that Mac can run the commands. Screenshots cover the rest.

**Numbers** (commands are in Z2 and A15)

1. btop: processor use while showing, and with the panel area put away by the `‹` / `›` button. Pressing ⌥⌘P again closes it, which ends btop and measures nothing.
2. superfile: the same two states, left untouched.
3. iTERMiNAL itself: idle, minimised, and with btop showing.
4. The same with GPU rendering on, plus whether the Mac switched graphics chips.

**Screens** (one dark and one light theme)

1. The Spaces sidebar at Compact, Regular and Large, with the pointer on a heading button.
2. The whole window at its smallest size with the sidebar and one panel open.
3. The bottom strip, full width and narrow.
4. The rail with one panel open and one in front.
5. The Files, Containers, btop and superfile panels side by side, to compare header heights.

**Settings to note down**

1. Appearance: theme, density, accent, frame corner, gap and translucency.
2. Terminal → Performance: whether GPU rendering is on.
3. Which items are pinned to the rail.

## Sources

Opened and read for this plan:

- Rails and bars: [JetBrains New UI](https://www.jetbrains.com/help/idea/new-ui.html), [VS Code custom layout](https://code.visualstudio.com/docs/configure/custom-layout.md), [Zen Browser discussion on hover reveal](https://github.com/zen-browser/desktop/discussions/10334)
- Sidebar proportions: [Apple Human Interface Guidelines, Sidebars](https://developer.apple.com/design/human-interface-guidelines/sidebars)
- Status figures: [iTerm2 status bar](https://iterm2.com/documentation-status-bar.html), [Stats for macOS](https://github.com/exelban/stats)
- Log viewing: [lnav user interface](https://docs.lnav.org/en/stable/ui.html)
- File formats in iView: [syslog, RFC 5424](https://rfc-editor.org/rfc/rfc5424.html), [older syslog, RFC 3164](https://rfc-editor.org/rfc/rfc3164.html), [CEF](https://www.microfocus.com/documentation/arcsight/arcsight-smartconnectors-8.3/cef-implementation-standard/Content/CEF/Chapter%201%20What%20is%20CEF.htm), [Zeek logs](https://docs.zeek.org/en/v8.0.9/_sources/log-formats.rst.txt), [SQLite file addresses](https://sqlite.org/uri.html), [Apple on content rule lists](https://developer.apple.com/documentation/webkit/wkcontentruleliststore.md)
- Plugins: [OrbStack menu bar](https://docs.orbstack.dev/menu-bar), [docker container stats](https://docs.docker.com/reference/cli/docker/container/stats/), [Ollama running models](https://docs.ollama.com/api/ps), [Tailscale command line](https://tailscale.com/docs/reference/tailscale-cli), [Homebrew services](https://docs.brew.sh/rubydoc/Homebrew/Cmd/Services/ListSubcommand.html)
- Network, path and data use: [Datadog Network Path](https://docs.datadoghq.com/network_monitoring/network_path/), [Datadog L1 to L7 Map](https://docs.datadoghq.com/network_monitoring/l1_to_l7_map/), [Datadog DNS monitoring](https://docs.datadoghq.com/network_monitoring/dns/), [nettop manual](https://keith.github.io/xcode-man-pages/nettop.1.html), [ByteTrace](https://raw.githubusercontent.com/nanvon/byte-trace/main/README_EN.md) and [syswatch](https://docs.rs/crate/syswatch/0.7.2/source/src/collect/proc_bandwidth.rs), which both read nettop, [Apple forum on WebKit's network process](https://developer.apple.com/forums/thread/739414)
- Canvas: [Macro Canvas](https://macro.com/canvas)
- Engine and state: [SwiftTerm](https://github.com/migueldeicaza/SwiftTerm) source at 1.20.0, 1.21.0 and 1.99.8, [Apple on moving to Observable](https://developer.apple.com/documentation/swiftui/migrating-from-the-observable-object-protocol-to-the-observable-macro), and the source of [btop](https://github.com/aristocratos/btop) and [superfile](https://github.com/yorukot/superfile)

Figma's community pages could not be opened, and a Behance search found nothing specific to terminals, so neither shaped this plan. Two Figma files to look at yourself: [Terminal app UI](https://www.figma.com/community/file/1202179118608325521/terminal-app-ui) and [TUI Design System](https://www.figma.com/community/file/1605441651613376418/tui-design-system-terminal-user-interface-components-v0-1).
