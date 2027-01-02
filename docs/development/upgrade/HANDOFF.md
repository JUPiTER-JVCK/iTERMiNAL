# Upgrade handoff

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
