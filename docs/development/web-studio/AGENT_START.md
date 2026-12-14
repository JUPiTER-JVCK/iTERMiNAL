# Web Studio — Claude Code handoff (rev 2)

Use after copying `docs/development/web-studio/` into the iTERMiNAL repository on branch `refactor/web-studio`. The runbook is [CLAUDE_CODE_PLAN.md](CLAUDE_CODE_PLAN.md); the design spec is [IMPLEMENTATION_PLAN.md](IMPLEMENTATION_PLAN.md).

## Setup (Phase P3) — files to add in the docs-only commit

### `CLAUDE.md` (repo root)

```markdown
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
- Never claim a build/test passed unless it ran in this session; quote the command.

## Always
- One phase per session; stop for owner approval at the end of each phase.
- Build: `xcodegen generate && xcodebuild -project iTERMiNAL.xcodeproj -scheme iTERMiNAL
  -configuration Debug -destination 'platform=macOS' ONLY_ACTIVE_ARCH=NO CODE_SIGNING_ALLOWED=NO build`
- Pure checks: compile scripts/input-logic-check with the exact swiftc file list in
  .github/workflows/build.yml ("Check input logic"); add new Foundation-only files there.
- UI gate: `ui-qa/capture.sh` + `ui-qa/check_frames.py` → 0 clipped/overlapping/unnamed.
- Update PROGRESS / VALIDATION / DEPENDENCIES / DECISIONS with exact evidence.
- End each phase with the web-studio-reviewer subagent on the phase diff.
- Repo conventions and traps: .claude/skills/steward/SKILL.md.
```

### `.claude/agents/web-studio-reviewer.md`

```markdown
---
name: web-studio-reviewer
description: Read-only reviewer for a completed Web Studio phase. Use at the end of every phase, before the phase report, on the diff since the phase's start SHA.
tools: Read, Grep, Glob, Bash
---
You review; you never edit, commit or push. Review the phase diff
(`git diff <start-sha>...HEAD`) against docs/development/web-studio/IMPLEMENTATION_PLAN.md,
CLAUDE_CODE_PLAN.md §1.4 amendments and §5.3 acceptance criteria.

Focus: pane/model identity; persisted IDs/keys and rawValues (DEPENDENCIES §2);
routing and explicit network actions (zero sends on navigation, replace-confirmation per A19);
focus/shortcut ownership; crawl/AI lifetime and consent; shared remote services
(TunnelManager, SavedTunnelRunner, ProxmoxInventory, NetworkHealth, NetworkWatch
single subscription); adaptive layout via PanelFit; test/CI coverage and whether
claimed evidence actually ran (mirror only).

Output: findings by severity (critical/high/medium/low) with file:line,
reproduction, mitigation and affected V-ID. Separate confirmed defects from risks.
List acceptance criteria you could not verify from source alone.
```

### Optional hook (`.claude/settings.json`)

Ask Claude Code to add a `PreToolUse` hook on `Bash` that rejects any command containing `xcodebuild` and ` test` unless the working directory is under `/tmp/`. Have it check the current hooks documentation before writing the hook.

## Session prompts

### Phase P / first session (local, in the repo on your Mac)

```text
Read CLAUDE.md, then docs/development/web-studio/PROGRESS.md and CLAUDE_CODE_PLAN.md
§1 and §4 "Phase P". Do Phase P2–P3 only (docs-only commit on refactor/web-studio).
Verify the current HEAD against the SHAs recorded in PROGRESS.md and report any drift.
Do not touch Swift sources. Stop with a short report.
```

### Phase 0 (local, plan mode)

```text
Read CLAUDE.md, PROGRESS.md, CLAUDE_CODE_PLAN.md §1.4, §4 "Phase 0", §5.3 row 0, and
IMPLEMENTATION_PLAN.md §3–§4. Launch four Explore subagents in parallel (clusters S1–S4
in CLAUDE_CODE_PLAN.md §4); each returns D-row-formatted findings only (ID, file:line,
caller/callee, side effect, contract, phase, V-ID). Meanwhile run steps 0.a–0.f yourself.
Build in the real tree; run XCTest and ui-qa only in the /tmp mirror. Update
DEPENDENCIES, VALIDATION, DECISIONS and PROGRESS with exact commands and counts. Run
web-studio-reviewer on the result. Stop with the Phase 0 report.
```

### Resume (every later phase)

```text
Continue the Web Studio refactor. Read CLAUDE.md and docs/development/web-studio/PROGRESS.md.
Confirm the previous phase is approved in PROGRESS.md; if not, stop and say so.
Enter plan mode. Read only: CLAUDE_CODE_PLAN.md §1.4 + §4 (this phase) + §5.2/§5.3 rows
for this phase, and the matching section of IMPLEMENTATION_PLAN.md. Use the parallel
workers listed for this phase (git worktrees, file-disjoint only). Small commits.
Run the global gate (build, input-logic-check, mirror XCTest, ui-qa captures, reviewer).
Update the tracking docs with exact evidence and stop with the phase report.
```

### Cloud (source-only) task, from your terminal

```sh
# Only for work that needs no Xcode: inventory, docs, read-only review of a pushed branch.
claude --cloud "In JUPiTER-JVCK/iTERMiNAL on branch refactor/web-studio: <task>. Source-only; do not claim builds. Commit docs only."
claude --teleport            # pull the session back locally when done
```

### Reviewer (optional, by hand)

```text
Use the web-studio-reviewer subagent on git diff <start-sha>...HEAD for Phase <n>.
```
