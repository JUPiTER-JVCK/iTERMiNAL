# iTERMiNAL — working rules for Claude Code

Native macOS app (Swift/SwiftUI + AppKit, XcodeGen). Active work: the upgrade plan in docs/development/upgrade/PLAN.md. Read its House rules and your one task card. Status is in docs/development/upgrade/PROGRESS.md. Decisions and handoffs are in docs/development/upgrade/HANDOFF.md. Taking over from another agent? Follow Prompt 7 in the plan.

## Never
- Never run `xcodebuild … test` on this tree: tests run inside the app and touch the
  owner's real preferences, history and Keychain. Use `ui-qa/mirror.sh "$PWD" /tmp/ws-<phase>`
  and test in the mirror. `xcodebuild … build` here is fine.
- Never merge, push, tag or release to main: only the owner does that. Start each task from `upgrade/all-tasks`, on a branch named `upgrade/<task-id>-<short-name>`, and open a draft PR into `upgrade/all-tasks`, never main. The only exception to never merging: an agent may merge a task's PR into `upgrade/all-tasks` once every check on it has passed. Never start the Build workflow by hand: it publishes a release.
- Never change raw IDs/keys listed in docs/development/web-studio/DEPENDENCIES.md §2, enum rawValues used for
  persistence, `.http`/env file formats or the archive schema.
- Never start a request, lookup, crawl, AI call, SSH test or tunnel from navigation,
  onAppear, restore or resize. Exception: a status check of an integration whose switch is on, to this Mac only (a local command, a Unix socket or a loopback address), while its panel or settings page is on screen or the app is in front.
- Never run `UIQATests`, or `ui-qa/capture.sh` (which runs them), without warning the owner
  first and getting a go-ahead: they take over the real mouse and keyboard. For unit tests
  in the mirror, pass `-skip-testing:UIQATests`.
- Never commit `Resources/Info.plist`: `xcodegen generate` writes it and `.gitignore` does
  not cover it. Stage files by name, never `git add -A` or `git add .`.
- Never claim a build/test passed unless it ran in this session; quote the command.

## Always
- One upgrade task at a time. Stop for the owner at the end of each phase in the upgrade plan.
- Build: `xcodegen generate && xcodebuild -project iTERMiNAL.xcodeproj -scheme iTERMiNAL
  -configuration Debug -destination 'platform=macOS' ONLY_ACTIVE_ARCH=YES CODE_SIGNING_ALLOWED=NO build`
  That builds for this Mac's processor only, which is faster while you work. CI must pass for both Intel and Apple silicon before a merge.
- Pure checks: compile scripts/input-logic-check with the list in scripts/input-logic-check/sources.txt; add new Foundation-only files there.
- UI gate (warn the owner first, see above): `ui-qa/capture.sh` + `ui-qa/check_frames.py` → 0 clipped/overlapping/unnamed.
- For Web Studio changes only: update PROGRESS, VALIDATION, DEPENDENCIES and DECISIONS in docs/development/web-studio/, and end with the web-studio-reviewer subagent.
- Upgrade tasks: update your task's block in docs/development/upgrade/PROGRESS.md in the same PR. Commit and push after every step, and before you stop. Write the owner's decisions in docs/development/upgrade/HANDOFF.md. End every report with the next task and whether it needs the owner's Mac. Never leave anything the next agent needs only in a chat.
- Repo conventions and traps: .claude/skills/steward/SKILL.md.

## Hook
`.claude/hooks/block-real-tree-tests.py` (PreToolUse, set in `.claude/settings.json`) refuses
`xcodebuild … test` outside /tmp. It reads the command text only, so a script that runs the
tests gets past it; the rule above still applies.
