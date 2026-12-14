# iTERMiNAL — working rules for Claude Code

Native macOS app (Swift/SwiftUI + AppKit, XcodeGen). Active refactor: Web Studio —
read docs/development/web-studio/PROGRESS.md (cursor) then CLAUDE_CODE_PLAN.md.

## Never
- Never run `xcodebuild … test` on this tree: tests run inside the app and touch the
  owner's real preferences, history and Keychain. Use `ui-qa/mirror.sh "$PWD" /tmp/ws-<phase>`
  and test in the mirror. `xcodebuild … build` here is fine.
- Never merge, release, tag, or push to main. Push only `refactor/web-studio` and only
  if PROGRESS.md records owner authorization (draft PR).
- Never change raw IDs/keys listed in DEPENDENCIES.md §2, enum rawValues used for
  persistence, `.http`/env file formats or the archive schema.
- Never start a request, lookup, crawl, AI call, SSH test or tunnel from navigation,
  onAppear, restore or resize.
- Never run `UIQATests`, or `ui-qa/capture.sh` (which runs them), without warning the owner
  first and getting a go-ahead: they take over the real mouse and keyboard. For unit tests
  in the mirror, pass `-skip-testing:UIQATests`.
- Never commit `Resources/Info.plist`: `xcodegen generate` writes it and `.gitignore` does
  not cover it. Stage files by name, never `git add -A` or `git add .`.
- Never claim a build/test passed unless it ran in this session; quote the command.

## Always
- One phase per session; stop for owner approval at the end of each phase.
- Build: `xcodegen generate && xcodebuild -project iTERMiNAL.xcodeproj -scheme iTERMiNAL
  -configuration Debug -destination 'platform=macOS' ONLY_ACTIVE_ARCH=NO CODE_SIGNING_ALLOWED=NO build`
- Pure checks: compile scripts/input-logic-check with the exact swiftc file list in
  .github/workflows/build.yml ("Check input logic"); add new Foundation-only files there.
- UI gate (warn the owner first, see above): `ui-qa/capture.sh` + `ui-qa/check_frames.py` → 0 clipped/overlapping/unnamed.
- Update PROGRESS / VALIDATION / DEPENDENCIES / DECISIONS with exact evidence.
- End each phase with the web-studio-reviewer subagent on the phase diff.
- Repo conventions and traps: .claude/skills/steward/SKILL.md.

## Hook
`.claude/hooks/block-real-tree-tests.py` (PreToolUse, set in `.claude/settings.json`) refuses
`xcodebuild … test` outside /tmp. It reads the command text only, so a script that runs the
tests gets past it; the rule above still applies.
