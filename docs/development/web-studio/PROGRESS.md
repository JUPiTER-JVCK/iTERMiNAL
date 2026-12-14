# Web Studio — progress tracker

**Status (2026-12-14):** Phase P complete; Phase 0 not started, and no Swift source has been changed for Web Studio. The Step 1 baseline (build, unit tests, logic check) passed on `a796d60`; see the Phase P report below.

**Initial status:** planning complete and reviewed (rev 2); implementation NOT STARTED. Neither the original audit nor the rev 2 review modified repository source, executed a macOS build, or ran tests. Update this file only with actual evidence. See [CLAUDE_CODE_PLAN.md](CLAUDE_CODE_PLAN.md) (runbook), [IMPLEMENTATION_PLAN.md](IMPLEMENTATION_PLAN.md) (design spec), [DEPENDENCIES.md](DEPENDENCIES.md), [DECISIONS.md](DECISIONS.md) and [VALIDATION.md](VALIDATION.md).

## Phase sequence and approval gates

| Phase | Scope | Prerequisite | Status | Commit/PR | Gate evidence / approval |
|---|---|---|---|---|---|
| P | Pre-flight: resolve `fix/http-unsent-work`, branch, docs, CLAUDE.md, reviewer agent, owner answers Q1–Q6 | None | DONE 2026-12-14; awaiting owner go-ahead for Phase 0 | P1: #221 (`a796d60`); P2–P3: the commit that adds this file, on the `refactor/web-studio` draft PR | Phase P report below; Q1–Q6 answered 2026-12-14 |
| 0 | Baseline and dependency mapping | P | NOT STARTED | — | — |
| 1 | Display naming / compatibility | 0 | NOT STARTED | — | — |
| 2 | Pane-scoped routing (+ replace-confirmation, A19) | 1 | NOT STARTED | — | — |
| 3 | Network navigation and alerts | 2 | NOT STARTED | — | — |
| 4 | Requests and Library | 3 | NOT STARTED | — | — |
| 5 | Response and Headers | 4 | NOT STARTED | — | — |
| 6 | Extraction navigation | 5 | NOT STARTED | — | — |
| 7 | Site Explorer and crawl lifecycle | 6 | NOT STARTED | — | — |
| 8 | Adaptive layout | 7 | NOT STARTED | — | — |
| 9 | Integration/security gate | 8 | NOT STARTED | — | — |
| 11 | Core release validation | 9 | NOT STARTED | — | — |
| O1–O4 | Optional: Params, Auth, Site Map, Network Overview (formerly Phase 10) | 11 + explicit approval | DEFERRED | — | — |
| 9/11 repeat | Optional-feature validation | Each approved O-item | DEFERRED | — | — |

A phase is complete only when its acceptance criteria (CLAUDE_CODE_PLAN.md §5.3) pass; otherwise mark BLOCKED or IN REVIEW with exact missing evidence. Stop for owner approval between phases. Do not mistake commit creation for approval or merge. Intermediate review does not authorize public release.

## Current work cursor

- Next phase: **Phase 0**, after the owner's go-ahead. Phase P is done.
- Baseline: `refactor/web-studio` was created from `main` at `a796d604b68e9f358322f583abf0161100032518` (#221).
- Audited revision: `4c5d3930f6f967fd8e60820105deab0145f4c12c`.
- Rev 2 source check (14 Dec 2026, read-only clone, no build): `main` = `087e0377baad7fe404dd4c3aa59eb1782cf63e46`; diff vs audit touches only `ui-qa/REPORT.md`, `ui-qa/Snapshots.swift`. Unmerged `origin/fix/http-unsent-work` = `29ce68d05d798c179a7f5359326d8a00d1f2a125` (affects HTTP load routes). No `refactor/web-studio` branch and no `docs/development/` folder existed at that check. Since then `29ce68d` was merged as #221, and both now exist.
- Actual HEAD / branch for implementation: agent to record in Phase 0.
- Current blockers: none. Not yet run: `UIQATests` and the `ui-qa` captures, deferred to Phase 0 (warn the owner first: they take over the mouse and keyboard).
- Owner answers (2026-12-14): Q1 merge `fix/http-unsent-work` to main first as its own PR; Q2 Network Alerts → Settings › Connections; Q3 every builder-replacing route asks first; Q4 push `refactor/web-studio` + draft PR for CI is AUTHORIZED (never merge, never push main); Q5 keep published screenshot filenames; Q6 crawl lifecycle direction approved, final sign-off at Phase 7 gate. Recorded in DECISIONS A06, A10, A18, A19, A21, A24, A25.
- Pending owner decisions: remaining Proposed rows in DECISIONS.md (A01–A05, A07–A09, A11–A17, A20, A22, A23) are reviewed at the phase that uses them.

## Phase P report — Pre-flight (2026-12-14)

| Item | Status | Evidence |
|---|---|---|
| P1 | DONE | `fix/http-unsent-work` (`29ce68d05d798c179a7f5359326d8a00d1f2a125`) merged to `main` as #221, `a796d604b68e9f358322f583abf0161100032518` |
| P2 | DONE | These documents, copied from the rev 2 plan. Only this file was changed afterwards |
| P3 | DONE | `CLAUDE.md`, `.claude/agents/web-studio-reviewer.md`, and the optional hook (`.claude/settings.json`, `.claude/hooks/block-real-tree-tests.py`) |
| P4 | DONE | Q1–Q6 recorded in DECISIONS |

P2 and P3 are one commit, which cannot contain its own SHA. To print it:
`git log --diff-filter=A --format=%H -- docs/development/web-studio/PROGRESS.md`

### Step 1 baseline on `a796d60`

Environment: macOS 26.7.3 (25G342), Xcode 26.5 (17F42), XcodeGen 2.49.0, Intel (`x86_64`). Run 2026-12-14 in the P1 session, before this branch was created. The counts below were read back from that run's logs and result bundle.

| Check | Where | Result |
|---|---|---|
| Debug build | Real tree | BUILD SUCCEEDED, universal (`x86_64 arm64`) |
| Unit tests | Mirror, `/tmp/ws-p1` | 44 run, 44 passed, 0 failed, 0 skipped (`EvidenceTests` 22, `NetworkingTests` 22), including `testLoadingAsksBeforeReplacingUnsentWork` |
| `input-logic-check` | Real tree | 41746/41746 checks passed (247 Swift files) |
| CI on `main` at `a796d60` | GitHub Actions | Success: [run 49411076144](https://github.com/JUPiTER-JVCK/iTERMiNAL/actions/runs/49411076144) |
| `UIQATests`, `ui-qa` captures | — | NOT RUN; deferred to Phase 0 |

Commands (`$OUT` is a scratch folder outside the repository):

```sh
# Real tree
xcodegen generate
xcodebuild -project iTERMiNAL.xcodeproj -scheme iTERMiNAL -configuration Debug \
  -destination platform=macOS -derivedDataPath $OUT/real-build \
  -skipPackagePluginValidation -skipMacroValidation \
  ONLY_ACTIVE_ARCH=NO CODE_SIGNING_ALLOWED=NO build
ui-qa/mirror.sh "$PWD" /tmp/ws-p1

# Mirror only
cd /tmp/ws-p1 && xcodebuild -project iTERMiNAL.xcodeproj -scheme iTERMiNAL -configuration Debug \
  -destination platform=macOS -derivedDataPath $OUT/mirror-build \
  -clonedSourcePackagesDirPath $OUT/real-build/SourcePackages -resultBundlePath $OUT/p1.xcresult \
  -parallel-testing-enabled NO -skipPackagePluginValidation -skipMacroValidation \
  -skip-testing:UIQATests test
```

`input-logic-check`: the "Check input logic" step of `.github/workflows/build.yml` (`swiftc -o "$RUNNER_TEMP/input-logic-check" …`, then the binary), extracted and run unchanged with `RUNNER_TEMP=$OUT`.

Next: Phase 0, on the owner's go-ahead.

## Phase completion report template (copy per phase)

### Phase [number] — [name]

- Status: NOT STARTED / IN PROGRESS / IN REVIEW / PASS / BLOCKED / FAIL
- Branch, start SHA, end SHA, PR (if authorized):
- Date / environment / macOS and Xcode versions / architecture:
- Prerequisite gates and approval evidence:

**Implementation summary:** what changed, why, and what intentionally did not change.

**Files changed:** table with path, added/modified/moved/deleted, purpose; note generated files separately.

**Architecture and ownership:** navigation sources of truth, model lifetimes, sheet ownership, subscriptions, service ownership; explain whether changed or preserved.

**Dependency impact:** D-IDs reviewed, new edges, external panel/API/settings/keyboard routes and their mitigation.

**Backward compatibility:** raw IDs/keys, snapshot/history/draft scope, file formats, archive coverage, event contract and rollback behavior.

**Security/privacy:** credential/cookie/AI/provider/crawl/remote behavior; explicit side effects; synthetic test data; any behavior change and approval.

**Verification:** V-IDs and exact executed commands, pass/fail counts, evidence/logs, new/updated tests, not-run tests and blockers; update VALIDATION.md. Record baseline failures separately. Never mark tests passed without execution. State that XCTest ran in the `ui-qa/mirror.sh` copy.

**Build/runtime:** macOS compile status; architecture evidence; Intel (local mirror) and Apple Silicon (CI) runtime results separately; CI job links or not run.

**Visual/a11y:** `ui-qa` capture paths with host dimensions/theme and `check_frames.py` result; keyboard and VoiceOver evidence or blockers.

**Reviewer:** `web-studio-reviewer` findings by severity and their disposition.

**Decisions and deviations:** decision IDs, alternatives, reasoning, owner approval status; update DECISIONS.md.

**Acceptance criteria:** individually mark each phase gate PASS / FAIL / NOT RUN / BLOCKED and link evidence.

**Known issues / rollback:** open defects, residual risks, rollback plan and whether tested.

**Next phase:** exact recommended next phase, unmet prerequisites, question for owner if required. Stop after this report.

## Core release checklist

- [x] Phase P complete (2026-12-14).
- [ ] Phase 0 inventory and baseline reviewed.
- [ ] Phases 1–8 individually verified and approved.
- [ ] Phase 9 integration/security gate passed.
- [ ] Phase 11 required tests, macOS verification (Intel local, arm64 CI), docs and screenshots complete.
- [ ] Owner approved core release; optional scope (O1–O4) separated.
