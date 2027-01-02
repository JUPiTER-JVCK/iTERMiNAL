# Upgrade handoff

## Phase 1: Numbers, names and buttons · closed 2 January 2027
- Commit on upgrade/all-tasks: `703d027`
- Done: Z2, A15, A1, A2, A3, A4
- Taken out, skipped or left open, and why: none
- What Gotti tried, and the result: waiting for Gotti to try the Release copy in the mirror
- Known problems: COST and opening the copy stopped because the Mac screen was locked. Release build of the mirror succeeded: `xcodebuild -project iTERMiNAL.xcodeproj -scheme iTERMiNAL -configuration Release -destination 'platform=macOS' ONLY_ACTIVE_ARCH=YES CODE_SIGNING_ALLOWED=NO -derivedDataPath /tmp/ws-phase1-dd build` → BUILD SUCCEEDED. Copy is `~/Pictures/iTERMiNAL-phase1/iTERMiNAL-phase1-Release.app`, bundle `com.jupiterjvck.iterminal.uiqa`.
- Only on the Mac, not in git: Z2 pictures in `~/Pictures/iTERMiNAL-Z2-baseline/`; A15 raw runs in `~/Pictures/iTERMiNAL-A15/`; phase 1 Release copy and COST helpers in `~/Pictures/iTERMiNAL-phase1/`
- Next task, and where it runs: unlock the Mac, then finish COST and open the copy for Gotti. Phase 2 starts only when Gotti says so. First task is A5, in the cloud. A16 is approved for phase 2 and runs in the cloud, then a look on the Mac.

## Decisions
- 1 January 2027 · Z1: agents may update CLAUDE.md and push a branch per task.
- 1 January 2027 · All work goes on upgrade/all-tasks. Agents merge there once every check has passed. Only Gotti merges into main, after a final review.
- 1 January 2027 · Apple silicon stays supported. Measuring is done on Intel.
- 1 January 2027 · iView replaces the log viewer. The Data panel stays as it is.
- 1 January 2027 · No ODBC. iView opens SQLite files and CSV exports instead.
- 1 January 2027 · Additions B to F join the plan as phases 8 to 11.
- 1 January 2027 · The Skills panel goes. Saved commands stay, in Command Studio.
- 1 January 2027 · Agents may use a remote Mac. Measuring stays on Gotti's own Mac.
- 1 January 2027 · Before A15: run git fetch and start the A15 branch from origin/upgrade/all-tasks, not from a local copy. Do not merge main into a task branch: main now holds the undo of #237, which removes the plan files.
- 1 January 2027 · My decision on A16: yes, do it, in phase 2.
