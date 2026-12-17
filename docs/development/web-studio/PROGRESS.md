# Web Studio — progress tracker

**Status (2026-12-15):** Phase P approved 2026-12-14. Phase 0 APPROVED by the owner 2026-12-14 (CI green on draft PR #222). D55 fixed on `main` by #223 (`d858656`); `refactor/web-studio` rebased onto it. Phase 1 (display naming) APPROVED by the owner 2026-12-14 (CI green on `4fabae7`). Phase 2 (pane-scoped routing) APPROVED by the owner 2026-12-15. Phase 3 (network flattening) APPROVED by the owner 2026-12-15. Phase 4 (Requests and Library) APPROVED by the owner 2026-12-15. Phase 5 (Response and Headers) APPROVED by the owner 2026-12-15. Phase 6 (Extraction navigation) APPROVED by the owner 2026-12-15 (CI green on `34d9d0c`); its 4 short-pane frame problems are pre-existing (baseline `ef0bec3` shows the same 4) and deferred to Phase 8. Phase 7 (Site Explorer and crawl lifecycle) APPROVED by the owner 2026-12-15 (CI green on `fb87af4`); A10 final sign-off and A45–A48 approved. Phase 8 (Adaptive layout) APPROVED by the owner 2026-12-15 (CI green on `96ad0de`); A50, A51 approved. Next: Phase 9 (Integration and security gate), in a new session. The Step 1 baseline (build, unit tests, logic check) passed on `a796d60`; see the Phase P report below.

**Initial status:** planning complete and reviewed (rev 2); implementation NOT STARTED. Neither the original audit nor the rev 2 review modified repository source, executed a macOS build, or ran tests. Update this file only with actual evidence. See [CLAUDE_CODE_PLAN.md](CLAUDE_CODE_PLAN.md) (runbook), [IMPLEMENTATION_PLAN.md](IMPLEMENTATION_PLAN.md) (design spec), [DEPENDENCIES.md](DEPENDENCIES.md), [DECISIONS.md](DECISIONS.md) and [VALIDATION.md](VALIDATION.md).

## Phase sequence and approval gates

| Phase | Scope | Prerequisite | Status | Commit/PR | Gate evidence / approval |
|---|---|---|---|---|---|
| P | Pre-flight: resolve `fix/http-unsent-work`, branch, docs, CLAUDE.md, reviewer agent, owner answers Q1–Q6 | None | APPROVED 2026-12-14 | P1: #221 (`a796d60`); P2–P3: the commit that adds this file, on the `refactor/web-studio` draft PR | Phase P report below; Q1–Q6 answered 2026-12-14 |
| 0 | Baseline and dependency mapping | P | APPROVED 2026-12-14 | Phase 0 commits on `refactor/web-studio` after `7a99cb5` (rebased onto `d858656`: `094c3e2..1c2feaa`); draft PR #222 | Phase 0 report below; owner approved 2026-12-14, CI green on #222 ([run 49432927601](https://github.com/JUPiTER-JVCK/iTERMiNAL/actions/runs/49432927601), `614c52c`) |
| 1 | Display naming / compatibility | 0 | APPROVED 2026-12-14 | `4fabae7` on `refactor/web-studio` (after `b508b0e`); draft PR #222 | Phase 1 report below; owner approved 2026-12-14, CI green on `4fabae7` ([run 49455838014](https://github.com/JUPiTER-JVCK/iTERMiNAL/actions/runs/49455838014)) |
| 2 | Pane-scoped routing (+ replace-confirmation, A19) | 1 | APPROVED 2026-12-15 | Phase 2 commits on `refactor/web-studio` after `af8d31c` (`7800692`, `5b2c769`, `683e733`); draft PR #222 | Phase 2 report below; owner approved 2026-12-15 ("Phase 2 is approved … start Phase 3") |
| 3 | Network navigation and alerts | 2 | APPROVED 2026-12-15 | Phase 3 commits on `refactor/web-studio` after `683e733` (`76f1d9c`..`7308160`); draft PR #222 | Phase 3 report below; owner approved 2026-12-15 ("Phase 3 is approved … start Phase 4") |
| 4 | Requests and Library | 3 | APPROVED 2026-12-15 | Phase 4 commits on `refactor/web-studio` after `7308160` (`c9364c6`..`2425b29`); draft PR #222 | Phase 4 report below; owner approved 2026-12-15 ("Approve Phase 4"); CI on `2425b29` ([run 49485577578](https://github.com/JUPiTER-JVCK/iTERMiNAL/actions/runs/49485577578)) success |
| 5 | Response and Headers | 4 | APPROVED 2026-12-15 | Phase 5 commits on `refactor/web-studio` after `ed24456` (`a1e7718`..`b6b64c5`); draft PR #222 | Phase 5 report below; owner approved 2026-12-15 ("Approve Phase 5"); CI on `b6b64c5` ([run 49595013399](https://github.com/JUPiTER-JVCK/iTERMiNAL/actions/runs/49595013399)) success (read 2026-12-15 in the Phase 6 session: status completed, conclusion success, head `b6b64c5e6a7c`; it was still running at approval) |
| 6 | Extraction navigation | 5 | APPROVED 2026-12-15 | Phase 6 commits on `refactor/web-studio` after `ef0bec3` (`60af849`..`3c46e9b`, then the docs commit); draft PR #222 | Phase 6 report below; owner approved 2026-12-15 ("Phase 6 is approved"); CI on `34d9d0c` ([run 49610960547](https://github.com/JUPiTER-JVCK/iTERMiNAL/actions/runs/49610960547)) success; check_frames 4 problems, identical at `ef0bec3` (pre-existing, deferred to Phase 8) |
| 7 | Site Explorer and crawl lifecycle | 6 | APPROVED 2026-12-15 | Phase 7 commits on `refactor/web-studio` after `5a20204` (`4116d5c` code, `fb87af4` docs); draft PR #222 | Phase 7 report below; owner approved 2026-12-15 ("Phase 7 is approved"); CI on `fb87af4` ([run 49630895301](https://github.com/JUPiTER-JVCK/iTERMiNAL/actions/runs/49630895301)) success; A10 final sign-off and A45–A48 approved |
| 8 | Adaptive layout | 7 | APPROVED 2026-12-15 | `96ad0de` on `refactor/web-studio` after `5e28592`; draft PR #222 | Phase 8 report below; owner approved 2026-12-15 ("Phase 8 is approved"); CI on `96ad0de` ([run 49682758024](https://github.com/JUPiTER-JVCK/iTERMiNAL/actions/runs/49682758024)) success; check_frames 0 problems |
| 9 | Integration/security gate | 8 | APPROVED 2026-12-16 | `e13fbb2`..`40b5d6d`, approval `0053bd7` | Phase 9 report below; owner approved 2026-12-16 ("Approve Phase 9"); CI on `40b5d6d` run 49720439213 attempt 2 success; captures 634, 0 problems; M1–M4 carried to Phase 11 |
| 11 | Core release validation | 9 | APPROVED 2026-12-16 | `a6a960b`..`5bbe8fc` + docs commit, on `refactor/web-studio` after `0053bd7`; draft PR #222 | Phase 11 report below |
| O1–O4 | Optional: Params, Auth, Site Map, Network Overview (formerly Phase 10) | 11 + explicit approval | **All four MERGED to `main` 2026-12-16/17**: O1 #224, O4 #225, O3 #226, O2 #227 (merged by the owner's account). Each approved as recorded in its report. Open items: see "O1–O4 completion check" below | `main` at `688c1ca`; CI [run 49947856217](https://github.com/JUPiTER-JVCK/iTERMiNAL/actions/runs/49947856217) success |
| 9/11 repeat | Optional-feature validation | Each approved O-item | **PARTIAL**: arm64 CI passed on the merged tree; UI captures, `lipo` and a final review were not run on the combined `main` | `688c1ca` | "O1–O4 completion check" below |

A phase is complete only when its acceptance criteria (CLAUDE_CODE_PLAN.md §5.3) pass; otherwise mark BLOCKED or IN REVIEW with exact missing evidence. Stop for owner approval between phases. Do not mistake commit creation for approval or merge. Intermediate review does not authorize public release.

## Current work cursor

- Current phase: **Phase 11 — Release validation and docs APPROVED 2026-12-16** ("Approve Phase 11"; screenshots not regenerated and M2–M4 not run, both accepted open by the owner; merge not requested) (start SHA `0053bd7`). Done: executor cancel race fixed (A60, not reproduced), README and design docs renamed, local gate, captures 0 problems, CI run 1 green. M1 passed; M2–M4 not run (owner does not use them). Open: Screenshots regeneration (owner chose push only). CI green twice (49815116976, 49823461310). Never merge.
- Previous: **Phase 9 — Integration and security gate APPROVED** 2026-12-16 ("Approve Phase 9"; start SHA `e13fbb2`, last code commit `40b5d6d`, approval commit = the one that adds this line). Owner approved with manual checks M1–M4 not run: they stay open, accepted by the owner, for Phase 11. Next: Phase 10, in a new session. Opened with "Phase 8 is approved. Start Phase 9"; four read-only reviewers (R1–R4) on `origin/main...HEAD` in plan mode; owner decisions A53–A58; plan approved before code changed. Captures and CI done.
- Phase 8 — Adaptive layout APPROVED 2026-12-15 (start SHA `5e28592`, code commit `96ad0de`; approval commit = the one that adds this line). Next: Phase 9 — Integration and security gate, in a new session. Opened with "Phase 7 is approved. Start Phase 8"; plan shown in plan mode and approved before code changed; owner deferred spec 8.3 (A49) and chose the pop-out floor (A52). Single driver; `web-studio-reviewer` twice (full diff, then the delta).
- Phase 7 — Site Explorer and crawl lifecycle APPROVED 2026-12-15 (start SHA `5a20204`, the Phase 6 approval commit; approval commit = the one that adds this line). Next: Phase 8 — Adaptive layout, in a new session. Opened with "Phase 6 is approved. Start Phase 7"; plan shown in plan mode and approved before code changed. Single worker (runbook §4); one Explore scout on every crawler reference first. Owner tested the crawl in the mirror app before approving.
- Current phase: **Phase 6 — Extraction navigation APPROVED** 2026-12-15 (start SHA `ef0bec3`, the Phase 5 approval commit; approval commit = the one that adds this line). Next: Phase 7 in a new session. Opened with "Phase 5 is approved. Record it in PROGRESS.md, then start Phase 6"; the approval was already recorded in `ef0bec3`. One worktree implementer built `ExtractionNavigator.swift` (runbook §4); the driver did the model edits. Phase 7 (Site Explorer and crawl lifecycle) is next, in a new session. The three older agent worktrees from earlier phases were removed 2026-12-15 (each: no tracked changes, no commits outside this branch; only derived data and the generated `Info.plist` untracked).

- Current phase: **Phase 5 — Response and Headers APPROVED** 2026-12-15 ("Approve Phase 5"; report below). Next: Phase 6 — Extraction navigation, in a new session (start SHA = this approval commit). (start SHA `ed24456`, the Phase 4 approval commit). Owner opened it with "Phase 4 is approved. Record it in PROGRESS.md, then start Phase 5"; the approval was already recorded in `ed24456`. Single worker (runbook §4). Owner decisions in plan mode: rename the response actions to "Inspect Data" / "Save Response…" with README updated, and remove the Body tab's Headers disclosure (A38).
- Phase 4: **APPROVED** 2026-12-15 (start SHA `7308160`; report below). Phase 3 approved by the owner 2026-12-15 (start SHA `683e733`; report below). Phase 2 approved 2026-12-15; Phases 0 and 1 approved 2026-12-14.
- Rebase (2026-12-14): `refactor/web-studio` rebased onto `main@d858656` (#223, D55). `git range-diff` shows the four Phase P/0 commits unchanged (`7a99cb5→094c3e2`, `860738a→d64cbcb`, `3f88206→3379816`, `614c52c→1c2feaa`); no conflicts; `git diff origin/main...refactor/web-studio -- Sources` empty. Verified after the rebase: real-tree Debug build BUILD SUCCEEDED (`lipo -archs` → `x86_64 arm64`); mirror `/tmp/ws-rebase` unit tests `-skip-testing:UIQATests` → `** TEST SUCCEEDED **`, 50 run / 50 passed / 0 failed (EvidenceTests 22, NetworkingTests 28). Pushed with `--force-with-lease` (`614c52c...1c2feaa`); CI on `1c2feaa`: [run 49446138940](https://github.com/JUPiTER-JVCK/iTERMiNAL/actions/runs/49446138940) — success.
- Baseline: `refactor/web-studio` was created from `main` at `a796d604b68e9f358322f583abf0161100032518` (#221).
- Audited revision: `4c5d3930f6f967fd8e60820105deab0145f4c12c`.
- Rev 2 source check (14 Dec 2026, read-only clone, no build): `main` = `087e0377baad7fe404dd4c3aa59eb1782cf63e46`; diff vs audit touches only `ui-qa/REPORT.md`, `ui-qa/Snapshots.swift`. Unmerged `origin/fix/http-unsent-work` = `29ce68d05d798c179a7f5359326d8a00d1f2a125` (affects HTTP load routes). No `refactor/web-studio` branch and no `docs/development/` folder existed at that check. Since then `29ce68d` was merged as #221, and both now exist.
- Actual HEAD / branch for implementation: `refactor/web-studio`, Phase 0 start `7a99cb5083bf5951cc6df477a3eb7aa6c40d5e44` (docs-only on top of `main@a796d604`).
- Current blockers: none. `UIQATests` and captures ran in Phase 0 with owner approval. Owner decisions (Phase 0 review, 2026-12-14): A26 approved — D55 first as its own small PR to `main` (label + copy only, no flow change), D54 in Phase 6/7 via the captured seed. Baseline PNGs archived at `~/iTERMiNAL-evidence/phase0/`. Auto-fix on PR #222 left **off** by owner decision. Phase 0 approved by the owner 2026-12-14 (CI green on #222). D55 done: fixed on `main` by #223 (`d858656`); D54 stays in Phase 6/7.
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

Phase P approved by the owner on 2026-12-14.

## Phase 0 report — Baseline and dependency mapping (2026-12-14)

- Status: APPROVED by the owner 2026-12-14 (all §5.3 row 0 criteria met; CI green on #222)
- Branch `refactor/web-studio`; start SHA `7a99cb5083bf5951cc6df477a3eb7aa6c40d5e44`; end SHA: the Phase 0 commit(s) after it (`git log 7a99cb5..HEAD`). Draft PR per A24.
- Environment: macOS 26.7.3 (25G342), Xcode 26.5 (17F42), XcodeGen 2.49.0, Swift 6.3.2, Intel `x86_64` (`uname -m`).
- Prerequisites: Phase P approved by the owner in the Phase 0 session's opening chat message, 2026-12-14 ("Phase P is approved. Record it in PROGRESS.md, then start Phase 0."). UI capture: owner warned and answered "Run captures now" in the same session before `capture.sh` ran.

**Implementation summary.** No app source changed. Added synthetic compatibility fixtures and one test file. Verified the dependency register at HEAD with four read-only Explore scouts (S1–S4) plus driver spot checks, and recorded the baseline.

**Files changed**

| Path | Change | Purpose |
|---|---|---|
| `Tests/Networking/Fixtures/WebStudio/ws-legacy-state-v1.json` | added | Pre-`schemaVersion` state: two split HTTP panes (distinct `historyID`s), one pre-`historyID` pane, panels `http` |
| `…/ws-archive-v2.json` | added | Version-2 archive with the nine exported `http*` keys and a `panel.http` override |
| `…/ws-history-entry.json`, `…/ws-draft.json` | added | Redacted history entry; draft with a disabled credential header |
| `…/ws-legacy-preferences.json` | added | Library pref values incl. unknown values, width 260, side-panel UUID |
| `…/ws-sample.http`, `…/ws-http-client.env.json` | added | Harmless collection (127.0.0.1:8799) and environment |
| `…/ws-api-contract.json` | added | `describePanes` http shape, `pane.split` kind, `http.sent` payload |
| `Tests/Networking/WebStudioFixtureTests.swift` | added | 6 tests; history/draft roots redirected to a temp folder |
| `docs/development/web-studio/{PROGRESS,DEPENDENCIES,VALIDATION,DECISIONS}.md` | modified | Evidence |
| `docs/development/web-studio/evidence/phase0-ui-qa-shots.sha256` | added | SHA-256 of the 204 baseline PNGs |

Generated, not committed: `Resources/Info.plist` (xcodegen), `iTERMiNAL.xcodeproj`.

**Architecture and ownership.** Preserved; nothing changed. Confirmed at HEAD: pane `id` = history/draft scope; side panel fixed `6F0C5A0E-…`; cross-panel routes always target `panelHTTPClient` (D43); exactly one `SiteCrawler`/`PageAssistant`/`AssetDownloader` per `PageExtractionModel`; one `NetworkInspectorModel` per HTTP pane, each subscribing to the `NetworkWatch` singleton (D52).

**Dependency impact.** D01–D40: 26 verified (2 with added anchors or hosts), 14 corrected (see DEPENDENCIES §1a). D41–D65 added. Material corrections: D09 (`openHTTPFile` has one entry point, Files' "Open in HTTP Client"); D24 (Network Alerts toggle lives only in Infrastructure ▸ Health, no Settings UI); D33 (on `main`; six builder-replacing entry points bypass it → D41); D27 (confirm reads the current page, not the proposed one).

**Pre-existing defects found (recorded, not fixed; A26):**
- D55 — Ask sheet: "Review Request" sends to the AI provider immediately, while the sheet says "Nothing is sent until you press Ask" (AskViews.swift:40/:102; driver-verified).
- D54 — a new response while Crawl/Ask/Download sheets are open leaves stale consent; `confirmCrawl` seeds from the current page with the old proposal's directory (PageExtractionModel.swift:165-179/:462-474; driver-verified).
- D41/D42/D45 — six builder-replacing entry points (network entry, two cURL paste paths, console `req`, extraction Load/Fetch, Containers) skip the replace-confirmation; explorer/extraction Load keep old headers/body; `openHTTPFile` writes prefs before confirmation (Phase 2 scope, A19).
- D44 — side-panel `http.sent` never reaches Space-scoped API subscribers. D59 — certificate temp `.der` files never removed; export errors swallowed. D64 — history reload keeps masked credential headers enabled.

**E08 (rawValue consumers):** resolved, recorded in DECISIONS A23. Label enums are safe to rename via `title`; `SidePanel`, `RailItem`, `GeoProvider`, `AssetNaming.Kind` raw values are persisted/exported and must not change; `ExtractSection.title` feeds export filenames.

**Backward compatibility.** No raw ID/key changed (no `Sources/` diff). Fixtures prove the legacy state and v2 archive decode, restore the same pane IDs, and that pruning keeps live scopes plus the side-panel scope.

**Security/privacy.** All fixture data synthetic; loopback URLs only; pruning tested only in a temp folder; all tests ran in the `/tmp` mirror identity.

**Verification** (exact commands in VALIDATION §4):

| Check | Where | Result |
|---|---|---|
| Debug build, `ONLY_ACTIVE_ARCH=NO` | Real tree | BUILD SUCCEEDED; `lipo -archs` → `x86_64 arm64`; 18 pre-existing warnings |
| `input-logic-check` (CI run block, unchanged) | Real tree | 41746/41746 passed |
| Unit tests, `-skip-testing:UIQATests` | Mirror `/tmp/ws-base` | 50 run / 50 passed / 0 failed (baseline 44 + 6 new) |
| UIQATests via `ui-qa/capture.sh` | Mirror `/tmp/ws-base-ui` | 9/9 passed; 204 PNGs |
| `check_frames.py` | Capture folder | 202 captures, 3616 controls, 0 problems |
| CI arm64 | Draft PR #222 | Success on `614c52c`: [run 49432927601](https://github.com/JUPiTER-JVCK/iTERMiNAL/actions/runs/49432927601) |

**Reviewer.** `web-studio-reviewer` on `7a99cb5...860738a`: 0 critical, 0 high, 3 medium, 9 low. Fixed: M2 (history fixture now stores the enabled, masked header the app really writes; a test pins D64), L1 (D41 route list), L2 (D52 subscription scope), L3 (D22 anchor), L4 (made-up `panelIDs` key removed), L7 (D45 adds collection write and panel open), L8 (approval sources cited), L9 (run count). Recorded, not fixed: M1 (V04/V30 marked partial), M3 (PNG durability and missing pop-out capture → known gaps), L5 (risk), L6 (N/A row added). The reviewer confirmed D44, D54, D55, D64 in source and could not verify executed results.

**Owner review decisions (2026-12-14).** A26 approved with a split: D55 is fixed first as its own small PR to `main` (button label and sheet copy match the real behavior; no flow change); D54 stays in Phase 6/7 via the captured seed. Baseline screenshots copied to `~/iTERMiNAL-evidence/phase0/` and verified against the manifest (204/204). Auto-fix on draft PR #222 stays off (owner decision); CI results are read and recorded by the driver.

**Acceptance criteria (§5.3 row 0)**

| Criterion | Result |
|---|---|
| SHA, env and tool versions recorded | PASS |
| Baseline build, logic check, mirror tests and captures recorded with counts | PASS |
| D01–D40 verified or corrected with file:line | PASS (DEPENDENCIES §1a) |
| E08 resolved | PASS (A23) |
| Fixtures load under the mirror identity | PASS (`WebStudioFixtureTests` 6/6 in `/tmp/ws-base`). V04/V30 coverage is partial (fixture data and names only) |
| No source changes outside fixtures/tests | PASS (`git diff --stat 7a99cb5 -- Sources` empty) |
| Global: no raw ID/key diff; 0 frame defects; reviewer no unresolved high | PASS / PASS / see reviewer |

**Known issues / rollback.** Rollback = revert the Phase 0 commits (tests, fixtures, docs only). Baseline PNGs are archived at `~/iTERMiNAL-evidence/phase0/` (outside the repo), verified 204/204 against the manifest. No pop-out view is captured by `Snapshots.swift` (spec 0.4) — add in Phase 1 or 8. Risk (reviewer L5): `WebStudioFixtureTests` redirects the static store roots while the host app is live; a debounced draft save from a model outliving a test could land in the restored mirror root. No retain cycle found; mirror-only data.

**Next phase.** Phase 1 — Display naming. The D55 wording PR to `main` (A26) landed as #223 (`d858656`); this branch is rebased onto it.

**Owner approval.** Phase 0 approved by the owner 2026-12-14, with CI green on draft PR #222.

## Phase 1 report — Display naming (2026-12-14)

- Status: APPROVED by the owner 2026-12-14 (§5.3 row 1 criteria met or recorded as partial below; CI green on `4fabae7`)
- Branch `refactor/web-studio`; start SHA `b508b0e` (docs: Phase 0 approval); end SHA: the Phase 1 commit after it (`git log b508b0e..HEAD`). Draft PR #222.
- Environment: macOS 26.7.3 (25G342), Xcode 26.5 (17F42), XcodeGen 2.49.0, Intel `x86_64`.
- Prerequisites: Phase 0 approved by the owner 2026-12-14 (CI green on #222). Plan shown in plan mode and approved by the owner before code changed. Alias scope set by the owner in this session ("Use the spec's three … Don't add Endpoint, IP / CIDR, Explore or Cache yet"). UI capture: owner warned and answered "Run captures now" before `capture.sh` ran.

**Implementation summary.** The workspace is shown as **Web Studio** everywhere it names the workspace, from one provider, `RailItem.http.title` (DECISIONS A28). Modes read **Requests / Site Explorer / Network**; the library reads **Request History** (short "History") / Collections / **Browser Visits**. Old names stay findable as hidden search words in the palette, the Settings rail search and the Shortcuts list. No raw ID, key, rawValue, stored value, API kind or file format changed. Intentionally not changed: Endpoint, This Mac, Extract, Ask…, Crawl (Phases 3/6/7); "JetBrains' HTTP Client"; the generic "HTTP client" error in HTTPRequestExecutor.swift:27.

**Files changed**

| Path | Change | Purpose |
|---|---|---|
| `Chrome/RailModel.swift` | M | `.http` title → "Web Studio" (SidePanel and SettingsSection titles derive from it) |
| `Workspace/PoppedPanes.swift` | M | Pop-out title from `SidePanel.http.title` instead of a literal |
| `App/iTERMiNALApp.swift` | M | "Split with …" / "Toggle … Panel" from `RailItem.http.title` |
| `Chrome/CommandPalette.swift` | M | Derived titles; `webStudioAliases` (3); `splitWebStudio`/`toggleWebStudio` factories and `finds(_:query:)` extracted so tests search the shipped rows (same list positions) |
| `Chrome/ShortcutCatalog.swift` | M | Section "Web Studio", "Web Studio panel", detail copy; hidden `ShortcutSection.aliases` and `ShortcutEntry.also` (kept through override rebuilds). IDs and chords unchanged |
| `Settings/SettingsSection.swift`, `Settings/SettingsViews.swift` | M | Subtitle; hidden `searchKeywords` and `matches(_:)` used by the rail search |
| `Panels/HTTPClientPane.swift`, `Panels/HTTPCollectionsViews.swift` | M | Mode labels and help; library labels (stored values unchanged) |
| `Settings/HTTPClientSettingsView.swift`, `Settings/AISettingsView.swift`, `HTTP/IPIntel.swift`, `Panels/IPLookupView.swift`, `Panels/SiteExplorerModel.swift`, `Panels/RIRDelegationStore.swift` | M | Copy that points at the workspace or its Settings page |
| `Panels/FilePane.swift`, `Panels/ContainersPanel.swift`, `Panels/BrowserNetworkView.swift` | M | "Open in / Send to Web Studio" and its note |
| `/scripts/input-logic-check/main.swift` | M | Rail "···" order (V49); rail-title expansion so menu↔palette parity covers interpolated titles; Web Studio parity and Shortcuts-search assertions (+9 checks) |
| `/Tests/Networking/WebStudioNamingTests.swift` | A | 7 tests (titles/raw identity, legacy layout, shortcut IDs/chords, saved override, palette search by old and new names, Settings search, alias list) |
| `/README.md` | M | Capitalized UI names and four bold control names; lowercase prose and alt text deferred to Phase 11 |
| `docs/development/web-studio/{PROGRESS,VALIDATION,DECISIONS,DEPENDENCIES}.md` | M | Evidence; A28 |

Generated, not committed: `Resources/Info.plist`, `iTERMiNAL.xcodeproj`.

**Architecture and ownership.** Preserved. Display only; no model, store, subscription or routing change. Palette rows are built by static factories but still created inside `allActions()` at the same positions; `PaletteGroup` groups by ID prefix, so grouping and order are unchanged.

**Dependency impact.** D05 (title via RailItem; raw keys and pin/dock order preserved), D06 (IDs and overrides preserved; labels and aliases updated), D36 (rail-order assertion updated), D37 (existing `searchAliases` used; no new palette search code). New edge: `SettingsSection.searchKeywords` reads `CommandPaletteView.webStudioAliases` (`nonisolated static let`).

**Backward compatibility.** Raw-ID guard over `git diff b508b0e` (see VALIDATION): no changed literal for any DEPENDENCIES §2 ID, key, mode or library value; no `rawValue` or `case … =` line touched. Legacy layout fixture restores `.http` under the new title (test). Saved `panel.http` override still resolves (test, logic check). `split.http` has no editable shortcut → override criterion N/A for it. Visible change (E04): the rail "···" menu lists Web Studio last; pinned rail order and dock order are untouched.

**Security/privacy.** No request, lookup, crawl, AI or tunnel path changed; no `onAppear` side effect added. All tests ran in the `/tmp` mirror identity.

**Verification** (exact commands in VALIDATION §4):

| Check | Where | Result |
|---|---|---|
| Debug build, `ONLY_ACTIVE_ARCH=NO` | Real tree | BUILD SUCCEEDED; `lipo -archs` → `x86_64 arm64` (before and after reviewer fixes) |
| `input-logic-check` (CI run block, unchanged) | Real tree | 41746/41746 before fixes; **41755/41755** after (+9 new) |
| Unit tests, `-skip-testing:UIQATests` | Mirror `/tmp/ws-p1n` | 55/55 before fixes; **57 run / 57 passed / 0 failed** after (EvidenceTests 22, NetworkingTests 35 incl. WebStudioNamingTests 7) |
| UIQATests via `ui-qa/capture.sh` | Mirror `/tmp/ws-p1n-ui` | 9/9 passed, 211.5 s; 204 PNGs |
| `check_frames.py` | Capture folder | 202 captures, 3616 controls, **0 problems** |
| New labels in captures | Accessibility dumps | "Web Studio" 30, "Site Explorer" 64, "Requests" 64, "Request History" 8, "Browser Visits" 8; "HTTP Client" / "Network Inspector" 0 |
| CI arm64 | Draft PR #222 | Success on `4fabae7`: [run 49455838014](https://github.com/JUPiTER-JVCK/iTERMiNAL/actions/runs/49455838014) |

Capture ran before the reviewer fixes; those fixes changed hidden search words, check code, README and one Settings sentence (shorter), not any captured layout. Re-verified after them: build, logic check, unit tests above.

**Visual/a11y.** 202 captures, light and dark, 0 clipped/overlapping/unnamed. PNGs not committed (local scratch only). No pop-out capture exists yet (Phase 0 known gap) — the pop-out title change is covered by source and the derived title test, not a capture.

**Reviewer.** `web-studio-reviewer` on `b508b0e` + working tree: 0 critical, 0 high, 2 medium, 4 low. Fixed: M1 (logic check skipped interpolated titles → expansion + explicit parity check), M2 (old names lost in Settings and Shortcuts search → hidden keywords + tests/checks), L1 (Settings copy named old tabs), L2 (README bold control names), L4 (saved-override test; `split.http` N/A recorded). L3 (tracking docs) addressed by this report. Risks recorded: R1 compact library labels fall back to short names (0 frame defects), R2 mode bar width (0 frame defects), R3 aliases widen palette matches by design.

**Acceptance criteria (§5.3 row 1)**

| Criterion | Result |
|---|---|
| Web Studio in rail, menu, palette, pop-out, settings, shortcuts | PASS (tests + captures; pop-out by source/test, no capture) |
| Old names found via `searchAliases` | PASS (palette test; also Settings and Shortcuts search) |
| Rail menu assertion updated | PASS (V49) |
| V01 | PARTIAL — legacy layout decodes to `.http` under the new title; full `WorkspaceStore` restore with pins/dock not exercised beyond Phase 0 fixtures |
| V05 | PARTIAL — UIQATests `testTabsAndPanels`, `testResizeKeepsState` pass; no dedicated split/dock/pop-out-while-editing run (Phase 8 extends) |
| V06 | PASS |
| V49 | PASS |
| `panel.http`/`split.http` overrides still work | PASS / N/A (no editable shortcut) |
| Global: build, logic check, mirror XCTest, 0 frame defects, no raw-ID diff, reviewer no unresolved high | PASS |
| Zero unexpected fixture requests | PASS for unit tests (no request path); UIQATests use `fixture.py` as designed |

**Known issues / rollback.** Rollback = revert the Phase 1 commit; no persisted state changes. Open: README lowercase prose and screenshot alt text (Phase 11); pop-out capture (Phase 8); V01/V05 partial as above.

**Next phase.** Phase 2 — Pane-scoped routing.

**Owner approval.** Phase 1 approved by the owner 2026-12-14 ("Approve Phase 1"), with CI green on draft PR #222 at `4fabae7`.

## Phase 2 report — Pane-scoped routing and replace-confirmation (2026-12-14)

- Status: IN REVIEW (§5.3 row 2 criteria met or recorded as partial below; awaiting owner approval)
- Branch `refactor/web-studio`; start SHA `af8d31c` (Phase 1 approval record); end SHA: the Phase 2 commits after it (`git log af8d31c..HEAD`). Draft PR #222.
- Environment: macOS 26.7.3 (25G342), Xcode 26.5 (17F42), XcodeGen 2.49.0, Intel `x86_64`.
- Prerequisites: Phase 1 approved by the owner ("Phase 1 is approved, go"); CI green on `4fabae7`. Plan shown in plan mode; owner decisions recorded as A29–A32 before code changed. UI capture: owner warned and answered "Run captures now" before `capture.sh` ran.

**Implementation summary.** One pane-owned gate decides every replacement of the request builder. `BuilderReplacementGate` (Foundation-only, `Panels/WebStudio/WebStudioNavigation.swift`) holds at most one pending replacement with an id; `HTTPClientModel` keeps it as `replacementGate`, and all 11 routes (`BuilderReplacementSource`) go through `replaceBuilder` → `apply(_:from:)`. The six D41 entry points now ask first; every load starts from a cleared builder (D42); `.http` open writes nothing until a yes (D45). Navigation helpers `show(_:)` / `revealLibrary()` change selection only. Intentionally not changed: `HTTPPaneMode`/`HTTPResponseTab` stay the stored truth (moved, raw values identical); no Network or Site Explorer sub-destinations (A31); "Use https://" still edits in place (not a replacement).

**The rule (A19/A30, owner decision 2).** `request(source, payload, holdsUnsentWork:)` applies at once when the builder holds nothing unsent — an empty builder, or one still saying exactly what was last sent, loaded or saved — and otherwise stores the replacement and asks. Why it holds: (1) one gate per pane, so there is one pending replacement and one dialog; (2) a yes is taken by id and cleared (`confirm(id)`), so a second yes, a yes to a question a newer route replaced, or a yes after No does nothing — a confirmed Fetch therefore sends at most once; (3) every apply records the loaded request as the clean baseline (`kept`), so "unsent work" means work the person did, on every route; (4) the URL-field cURL paste puts the old address back before asking, so the question is about the builder as it was; (5) the dialog's dismissal cancels only its own question one main-queue turn later, so the answer does not depend on SwiftUI's order of button action vs. binding reset.

**Files changed**

| Path | Change | Purpose |
|---|---|---|
| `Panels/WebStudio/WebStudioNavigation.swift` | A | `HTTPPaneMode`, `HTTPResponseTab` (moved), `WebStudioDestination`, `BuilderReplacementSource`, `BuilderReplacementGate` |
| `Panels/HTTPClientPane.swift` | M | Gate, `BuilderLoad`, `apply`, `askTo…` routes, `show`/`revealLibrary`, `openFile`, cURL routes, dialog dismissal; old direct `loadNetworkEntry`/`loadURL` removed |
| `Panels/SiteExplorerModel.swift` | M | `loadIntoBuilder` returns whether it loaded; honest console note |
| `Panels/BrowserNetworkLog.swift`, `Panels/ContainersPanel.swift` | M | Call the gated routes on the shared panel |
| `Workspace/WorkspaceStore.swift` | M | `openHTTPFile` → `askToOpenFile`; no writes before a yes |
| `Panels/HTTPCollections.swift` | M | `firstRequest(in:)` (same size/UTF-8 limits as the library) |
| `/.github/workflows/build.yml` | M | Pure route file added to the "Check input logic" swiftc list |
| `/scripts/input-logic-check/main.swift` | M | `checkWebStudioNavigation` (+59 checks) |
| `/Tests/Networking/WebStudioNavigationTests.swift` | A | 10 tests: every route asks/replaces clean, request counts, No, newer question, pane identity, D43, D45, empty file, dialog order, console |
| `docs/development/web-studio/{PROGRESS,VALIDATION,DEPENDENCIES,DECISIONS}.md` | M | Evidence; A29–A33 |

Generated, not committed: `Resources/Info.plist`, `iTERMiNAL.xcodeproj`.

**Architecture and ownership.** Pending replacement now lives in one place per pane (`replacementGate`); `pendingReplacement` is a computed view of it. Dialog stays on the pane root view, so it survives mode switches and reparenting. No model is created or recreated by routing (test: `ObjectIdentifier` of explorer, extraction, network inspector, lookup and library unchanged across modes). Cross-panel routes still target `panelHTTPClient` (D43). No `onAppear` side effect added.

**Dependency impact.** D33, D41, D42, D45 resolved; D43 preserved; D13 anchor moved (DEPENDENCIES "Phase 2 updates"). New edges: `loadIntoBuilder` returns `Bool`; `openHTTPFile` → `HTTPCollections.firstRequest(in:)`.

**Backward compatibility.** No raw ID, key, rawValue or file format changed (guard in VALIDATION). `httpSidebarContent`/`httpHistoryPlacement` keep their keys and values; they are now written only after a yes. `askToLoad/askToOpen/askToFetch` and `pendingReplacement` keep their names for existing callers and tests.

**Security/privacy.** Owner decision 1: no header (incl. `Authorization`) or body of a previous request is carried into a replacement — tested on all 11 routes. Loads send nothing; each confirmed Fetch sends exactly once; a No sends nothing (loopback fixture counts). All test data synthetic, 127.0.0.1 only, history/draft roots redirected; tests ran in the `/tmp` mirror identity.

**Verification** (exact commands in VALIDATION §4):

| Check | Where | Result |
|---|---|---|
| Debug build, `ONLY_ACTIVE_ARCH=NO` | Real tree | BUILD SUCCEEDED; `lipo -archs` → `x86_64 arm64` (before and after reviewer fixes) |
| `input-logic-check` (CI run block, unchanged) | Real tree | 41811/41811; after fixes **41814/41814** |
| Unit tests, `-skip-testing:UIQATests` | Mirror `/tmp/ws-p2` | 65/65; after fixes **67 run / 67 passed / 0 failed** (EvidenceTests 22, NetworkingTests 45 incl. WebStudioNavigationTests 10) |
| UIQATests via `ui-qa/capture.sh` | Mirror `/tmp/ws-p2-ui` | 9/9 passed, 218.5 s; 204 PNGs |
| `check_frames.py` | Capture folder | 202 captures, 3616 controls, **0 problems** |
| CI arm64 | Draft PR #222 | Not run yet (push pending owner go-ahead) |

Capture ran before the reviewer fixes; those changed dialog dismissal timing, the opened file's URL, notes and console text — no layout.

**Reviewer.** `web-studio-reviewer` on `af8d31c` + working tree: 0 critical, 0 high, 2 medium, 6 low. Fixed: M1 (yes depended on SwiftUI ordering → `dismissReplacement(id)`, test both orders), M2 (file opened under a different URL than the library's → library URL used when listed, test), L1 (console claimed a load while asking), L2 (a Browser-visit yes while busy vanished → note), L3 (stale visit task overwrote the next note → cancelled on apply), L4 (tracking docs, this report), test leak (shared-panel test now restores and lets its draft land in scratch). Recorded, not fixed: L5 (a pending question outlives an unmounted pane and can reappear later; still needs an explicit yes), L6 (reentrancy in `noteAddressEdit` — checked, no loop); M2 residual: a file deeper than the library's two levels opens without file-level variables (A33).

**Acceptance criteria (§5.3 row 2)**

| Criterion | Result |
|---|---|
| One pending-action source of truth | PASS (`replacementGate`; `pendingReplacement` computed) |
| Every §3.3 builder-replacing route unit-tested for destination, pane identity, request count | PASS for the 11 replacing routes (incl. Browser visit and extraction Fetch: 1; loads and No: 0). §3.3 rows that do not replace the builder (Explorer commands, Explore/Crawl Site, connection summary, Inspect Data, #HEX, settings links, toggle/split/pop-out) are unchanged and belong to Phases 3–8 |
| Replace-confirmation per A19 | PASS (ask only with unsent work; tests both ways) |
| V02 | PARTIAL — distinct pane models stay isolated; split/pop-out/restart in the UI not run |
| V07 | PARTIAL — zero sends for every load and No; resize/restore during editing not run |
| V09 | PASS (valid, empty file; writes only after yes; library revealed once) — from a hidden/narrow panel not run |
| V13 | PARTIAL — entry lands in the shared panel with zero replays; from each primary mode only at model level |
| V47 | PASS (all routes, all starting modes at model level; dialog in a popped-out pane not run) |
| No `onAppear` side effects added | PASS |
| Global: build, logic check, mirror XCTest, 0 frame defects, no raw-ID diff, reviewer no unresolved high | PASS |

**Known issues / rollback.** Rollback = revert the Phase 2 commits; no persisted format changed. Open: L5 (stale pending question after the pane is hidden), deep `.http` file without its variables, V02/V07/V13 UI legs (Phase 8 extends UIQATests).

**Next phase.** Phase 3 — Network navigation and alerts, on owner approval of Phase 2. Owner decision needed: approve A33 (Proposed).

## Phase 3 report — Network flattening (2026-12-15)

- Status: APPROVED by the owner 2026-12-15 ("Phase 3 is approved (CI green on #222 / local gate passed)"; CI green on `7308160`, [run 49476788606](https://github.com/JUPiTER-JVCK/iTERMiNAL/actions/runs/49476788606)). A34 approved; A36 approved with the scroll case, implemented after approval in `8609531` (build passed; mirror unit tests passed, EvidenceTests 22/22 and NetworkingTests bundle 56/56 including the Phase 4 commits then on the branch; not pushed — see DECISIONS A36)
- Branch `refactor/web-studio`; start SHA `683e733`; commits `76f1d9c` (Phase 2 approval), `682593f` (contract, shell, stubs), `07fad3a`/`6d3b6e6`/`45e5e03` (workers 3A/3B/3C, merged in `44887cc`, `68065e2`), `8716307` (old pickers retired, Network Alerts, handoff), `ec7f374` (tests), `f6ec437` (reviewer fixes), then this docs commit. Draft PR #222.
- Environment: macOS 26.7.3, Xcode 26.5, XcodeGen 2.49.0, Intel `x86_64`.
- Prerequisites: Phase 2 approved by the owner 2026-12-15 ("Phase 2 is approved … start Phase 3"). Plan shown in plan mode and approved before code changed. Breakpoint chosen by the owner ("keep 520", A35). UI captures: owner warned each time and answered "Run captures now", "Run captures again", "Rerun that test".
- Parallel workers: three `isolation: worktree` subagents (Sonnet), one per folder, each replacing only its own stub files. Their worktrees were created from `main@d858656`, not from the branch; each reset its own clean branch to `682593f` before editing. Verified: each worker commit's parent is `682593f` and its diff touches only its own files.

**Implementation summary.** Network is one grouped navigator of 12 pages — Diagnostics (Host Lookup, IP Calculator, Port Reference), Local Network (Interfaces, Routing Table, Neighbors [ARP (IPv4) / NDP (IPv6)], Sockets, Activity Log), Infrastructure (Assets, SSH, Tunnels, Proxmox) — shown as a sidebar list, or as a "Group › Page" menu below 520 pt. `NetworkShellView` owns `model.start()` (D39), the snapshot-refresh announcement and the "Network Alerts…" link. The Endpoint toggle and its embedded `ConnectionTabView` are gone: **View Last HTTP Connection** routes to Requests › Response › Connection. The nested Infrastructure picker and its Health page are gone: **Network Alerts** is one switch in Settings › Connections on the same key. `NetworkInspectorModel` and all shared owners are unchanged.

**Files changed**

| Path | Change | Purpose |
|---|---|---|
| `Panels/WebStudio/WebStudioNavigation.swift` | M | `NetworkDestination` (+`Group`), `NeighborTable`, `.network(NetworkDestination? = nil)` |
| `Panels/WebStudio/Network/NetworkShellView.swift`, `NetworkNavigator.swift` | A | Shell (start, announcer, alerts link, one place for the page), list and menu navigator, breakpoint |
| `Panels/WebStudio/Network/Diagnostics/*` (3), `LocalNetwork/*` (2), `Infrastructure/*` (5) | A | Pages extracted from the old views |
| `Panels/NetworkInspectorView.swift` | M | View removed; model kept |
| `Panels/NetworkInfrastructureView.swift` | D | Pages moved; Health → Settings |
| `Panels/HTTPClientPane.swift` | M | `networkDestination`, `neighborTable`, `showLastConnection`, `canShowLastConnection`, `openInIPCalculator`; pane shows `NetworkShellView` |
| `Remote/LocalNetworkSnapshot.swift` | M | `title`, `init?(_:neighbors:)`; raw values unchanged |
| `Panels/ConnectionViews.swift`, `HTTPResponseView.swift`, `IPLookupView.swift` | M | Open in IP Calculator from Response › Connection; button relabelled |
| `Settings/SettingsDetailViewsConnections{,Extras}.swift`, `SettingsSection.swift` | M | `NetworkAlertsSection`; subtitle names network alerts |
| `Chrome/CommandPalette.swift` | M | Aliases "Endpoint", "IP / CIDR" |
| `/scripts/input-logic-check/main.swift` | M | 5 Network checks |
| `/Tests/Networking/WebStudioNavigationTests.swift`, `NetworkingTests.swift`, `WebStudioNamingTests.swift` | M | 6 new tests; infra test now hosts the new pages; alias list |
| `/ui-qa/Snapshots.swift` | M | Interfaces set directly (D50); `network-tunnels`, `network-neighbors` |
| tracking docs (4) | M | Evidence; A34–A36 |

`build.yml` unchanged (no new Foundation-only file). Generated, not committed: `Resources/Info.plist`, `iTERMiNAL.xcodeproj`; worker worktrees under `.claude/worktrees/` (untracked).

**Architecture and ownership.** Page selection is pane-owned (`HTTPClientModel`), never saved; leaving Network and coming back keeps the page. The page keeps one position in the view tree at any width, so a resize across 520 pt keeps a search, a running SSH test and scroll positions (reviewer M3). One `NetworkWatch` subscription per pane (guard unchanged). No `onAppear`/`task` in any page; only buttons read, look up, test, refresh or start/stop.

**Dependency impact.** D38 applied, D39 preserved, D50 changed (DEPENDENCIES "Phase 3 updates").

**Backward compatibility.** No §2 key, raw value or format changed (guard in VALIDATION). `networkHealthNotifications` read and written through `NetworkHealth` as before. Display changes: "Clear History" → "Clear Activity Log"; "HTTP pane" → "Web Studio pane"; Port Reference says it is not a scan.

**Security/privacy.** No new network access. Navigation, appearance and resize start nothing (tests at model level and hosted views at 360/640). Open in IP Calculator only fills an input. The SSH test, tunnels and Proxmox refresh act only from their existing buttons.

**Verification** (exact commands in VALIDATION §4):

| Check | Where | Result |
|---|---|---|
| Debug build, `ONLY_ACTIVE_ARCH=NO` | Real tree | BUILD SUCCEEDED at `682593f`, `ec7f374`, `f6ec437`; `lipo -archs` → `x86_64 arm64` |
| `input-logic-check` (CI run block, unchanged) | Real tree | **41819/41819** (+5) |
| Unit tests, `-skip-testing:UIQATests` | Mirror `/tmp/ws-p3b` | 72/72 before fixes; **73 run / 73 passed / 0 failed** after (EvidenceTests 22, NetworkingTests bundle 51 incl. WebStudioNavigationTests 16) |
| UIQATests via `ui-qa/capture.sh` | Mirror `/tmp/ws-p3-ui2` | 8/9 at `f6ec437`; the failure (`testKeyboardAndShortPane`, Command Center) passed alone on rerun, 1/1 |
| `check_frames.py` | Capture folder | 214 captures, 3660 controls, **0 problems** |
| CI arm64 | Draft PR #222 | Pending this push |

**Reviewer.** `web-studio-reviewer` on `683e733..ec7f374`: 1 high, 3 medium (+2 risks), 8 low. Fixed in `f6ec437`: H1 (UI-QA pressed a list row), M1 (refresh announcement never fired: the pane does not forward the inspector model's changes → `RefreshAnnouncer` observes it), M2 (View Last HTTP Connection could land on an error or Sending view), M3 (page rebuilt when crossing 520 pt), M4 (test posted a fake path status app-wide), L2 (Activity Log rules test), L4 (row label read the group twice), L6 (stale comment); M5 partly (subtitle; anchor → A36). Recorded, not fixed: L1 (hosted-view test has no window, so `onAppear` is not exercised), L3 (breakpoint not in `PanelFit`), L5 (IP Calculator container label — check_frames reports no unnamed control), L7 (model file name).

**Acceptance criteria (§5.3 row 3)**

| Criterion | Result |
|---|---|
| 12 destinations reachable from one grouped navigator | PASS (logic check, `testNetworkPagesRouteWithoutSideEffects`, captures) |
| No nested pickers; Endpoint toggle removed | PASS (only ARP/NDP inside Neighbors, a representation) |
| "View Last HTTP Connection" → Response › Connection | PASS at model level (no-op without a response); with a real response NOT RUN |
| One `NetworkWatch` subscription, `start()` on the shell | PASS (`testNetworkObservationSubscribesOnce`) |
| Network Alerts single control in Settings | PASS (`NetworkAlertsSection`, key round-trip); opens Connections top (A36) |
| V20 | N/A this phase (connection handoff only); rest Phase 5 |
| V22 | PASS (handoff fills input, no lookup; last connection absent) — present-case UI not run |
| V23 | Unchanged code; NOT RUN (Phase 9) |
| V24 | PASS (titles, explicit Refresh only, no read on navigation) — permission-denied/stale shown by existing model tests |
| V25 | PASS (cap, gaps, pause, clear, single subscription) |
| V26 | PARTIAL (hosting pages leaves tunnels unchanged; live shared tunnel across pop-out not run) |
| V27 | PARTIAL (no refresh on appear; fake inventory UI states not run) |
| V28 | PASS for key and single control; sleep/wake via existing model test |
| Global: build, logic check, mirror XCTest, 0 frame defects, no raw-ID diff, reviewer no unresolved high | PASS |

**Known issues / rollback.** Rollback = revert `682593f..f6ec437` as a unit; no persisted format changed and shared services were not touched. Open: A36 anchor, L1, L3, L7; V26/V27 UI legs.

**Next phase.** Phase 4 — Requests and Library, on owner approval of Phase 3. A34 and A36 approved 2026-12-15.

## Phase 4 report — Requests and Library (2026-12-15)

- Status: APPROVED by the owner 2026-12-15 ("Approve Phase 4"). Global gate passed locally (below); CI on `2425b29` ([run 49485577578](https://github.com/JUPiTER-JVCK/iTERMiNAL/actions/runs/49485577578)) completed after approval: **success** (Checks (macOS), Build (macOS), Command variants (Linux), btop x86_64/arm64; Publish release skipped). A37 approved with the phase.
- Branch `refactor/web-studio`; start SHA `7308160`; commits `c9364c6` (Phase 3 approval), `9eb3839` (typed library values), `ff6ec3c` (library order, labels, More menu, Request heading), `e979eef` (tests), `6e7d029` (reviewer fixes), then this docs commit. Interleaved owner commits `8609531` (A36 anchor) and `dfa2539` (A34/A36 docs) are Phase 3 follow-up and were in every Phase 4 run below. Draft PR #222.
- Environment: macOS 26.7.3, Xcode 26.5, XcodeGen 2.49.0, Intel `x86_64`.
- Prerequisites: Phase 3 approved by the owner 2026-12-15 ("Phase 3 is approved … start Phase 4"). Plan shown in plan mode and approved before code changed. UI captures: owner warned, answered "Yes, run captures".
- Parallel workers: none. The runbook lists Phase 4 as a single worker (every file is in the `HTTPClientPane.swift` family). The three Phase 3 worker worktrees under `.claude/worktrees/` are still present (untracked); not touched.

**Implementation summary.** The library lists **Collections, Request History, Browser Visits** (that order), read through `HTTPLibrarySection(stored:)`; an unknown stored value is shown as Request History and not rewritten (exact match only — owner chose "You write it", A37). Placement is read through `HTTPLibraryPlacement(stored:)` (unknown → Automatic) where the pane lays out. Toggle reads "Show Library"/"Hide Library"; "History Placement" → "Library Placement". The More menu keeps every action, grouped into Request, Copy, Compare and Explore, Library sections, at every width. The builder starts with a **Request** heading (method · enabled headers); its sections are named "Request Headers"/"Request Body" for VoiceOver. No Params/Auth, no tabs, no layout change.

**Files changed**

| Path | Change | Purpose |
|---|---|---|
| `Panels/WebStudio/Requests/HTTPLibraryPrefs.swift` | A | `HTTPLibrarySection`, `HTTPLibraryPlacement` — raw values are the stored strings |
| `Panels/HTTPCollectionsViews.swift` | M | `HTTPSidebarView` order and enum binding |
| `Panels/HTTPClientPane.swift` | M | Library labels, placement through the enum, grouped More menu |
| `Panels/HTTPRequestBuilderView.swift` | M | Request heading; section accessibility names |
| `/.github/workflows/build.yml` | M | New Foundation-only file in the "Check input logic" list |
| `/scripts/input-logic-check/main.swift` | M | `checkWebStudioLibrary()` (19 checks) |
| `/Tests/Networking/WebStudioLibraryTests.swift` | A | 4 tests: fallback, no writes when showing the library or the pane, cookie opt-in |
| tracking docs (4) | M | Evidence; A37 |

**Backward compatibility.** `httpSidebarContent` ("history"), `httpHistoryPlacement` ("auto"), `httpLibraryWidth` (260), `httpCacheSendCookies` (false): keys, defaults and stored values unchanged; the only diff lines that name them are comments (guard in VALIDATION). `openFile` still writes `"collections"`/`"shown"`.

**Security/privacy.** No new network access. Load ≠ send unchanged (Phase 2 per-route tests still pass). Browser Visits cookies stay opt-in; "Clear Visits" still only clears the list.

**Verification** (exact commands in VALIDATION §4):

| Check | Where | Result |
|---|---|---|
| Debug build, `ONLY_ACTIVE_ARCH=NO` | Real tree | BUILD SUCCEEDED at `e979eef` (`lipo -archs` → `x86_64 arm64`) and at `6e7d029` |
| `input-logic-check` (CI list, 249 files) | Real tree | **41838/41838** (+19) |
| Unit tests, `-skip-testing:UIQATests` | Mirror `/tmp/ws-p4` (`dfa2539`), `/tmp/ws-p4b` (`6e7d029`) | **78 run / 78 passed / 0 failed** both times (EvidenceTests 22, NetworkingTests bundle 56 incl. WebStudioLibraryTests 4, WebStudioNavigationTests 17) |
| UIQATests via `ui-qa/capture.sh` | Mirror `/tmp/ws-p4-ui` (`dfa2539`, before reviewer fixes) | 9/9 passed |
| `check_frames.py` | Capture folder | 214 captures, 3660 controls, **0 problems** |
| CI arm64 | Draft PR #222 | **success** on `2425b29`, [run 49485577578](https://github.com/JUPiTER-JVCK/iTERMiNAL/actions/runs/49485577578) |

**Reviewer.** `web-studio-reviewer` on `7308160..dfa2539`: 0 high, 1 medium, 4 low for Phase 4; 1 medium, 1 low for A36. Fixed in `6e7d029`: M1 (section accessibility names; coverage gaps now listed in VALIDATION), L1 (placement fallback now used by the pane), L3 (library tests host views in an offscreen window). Recorded, not fixed: L2 (a bogus `httpSidebarContent` stays until another section is chosen — by design, reading never writes), L4 (heading not seen at `builderMinimum` with a response; captures report no frame defect). A36 (owner's commit, not changed here): **A36-M1** — `.id` on a `Section` in a grouped `Form` applies to its rows, so the scroll may land below the "Network Alerts" title or not at all; **A36-L1** — an anchor can outlive a request that never shows Connections.

**Acceptance criteria (§5.3 row 4)**

| Criterion | Result |
|---|---|
| Library shows Collections, Request History, Browser Visits | PASS (logic check, captures) |
| Four library keys unchanged; unknown values fall back | PASS (key guard, `testStoredValuesReadBackAndUnknownOnesFallBack`, `testShowingTheLibraryWritesNothing`, `testThePaneAtAnyWidthWritesNothing`) |
| Secondary actions reachable in compact mode | PASS by source (More menu at every width) and captures 360–900 pt; menu contents not opened in a UI run |
| V04 | PASS except relaunch (NOT RUN) |
| V09 | PASS (Phase 2 per-route tests re-run) — hidden/narrow-panel UI legs NOT RUN |
| V10, V11 | Unchanged code paths; NOT RUN this phase (Phase 9) |
| V12 | PARTIAL (method/body rules unchanged; heading reflects method) |
| V14 | PARTIAL (opt-in default and no write; fixture refetch with cookies NOT RUN) |
| Global: build, logic check, mirror XCTest, 0 frame defects, no raw-ID diff, reviewer no unresolved high | PASS |

**Known issues / rollback.** Rollback = revert `9eb3839..6e7d029`; no persisted format changed. Open: L2, L4, A36-M1, A36-L1; V04 relaunch; captures not re-run after `6e7d029` (accessibility names and placement read only).

**Next phase.** Phase 5 — Response and Headers (approved to start; one phase per session).

## Phase 5 report — Response and Headers (2026-12-15)

- Status: APPROVED by the owner 2026-12-15 ("Approve Phase 5"). Global gate passed locally (below); CI on `b6b64c5` ([run 49595013399](https://github.com/JUPiTER-JVCK/iTERMiNAL/actions/runs/49595013399)) was still running at approval. **Result: success** (read 2026-12-15, `gh run view 49595013399`: completed, success). A38 and A39 approved during the phase.
- Branch `refactor/web-studio`; start SHA `ed24456`; commits `a1e7718` (start, A38), `a638a8d` (Headers tab), `56971d8` (actions, Body), `64affd8` (tests), `7373c72` (A39 note), `d85c79e` (reviewer fixes), then this docs commit. `ffa8107` (Phase 4 CI result, docs only) was committed from another session mid-phase. Draft PR #222.
- Environment: macOS 26.7.3, Xcode 26.5, XcodeGen 2.49.0, Intel `x86_64`.
- Prerequisites: Phase 4 approved ("Phase 4 is approved. Record it in PROGRESS.md, then start Phase 5"; already recorded in `ed24456`). Plan shown in plan mode and approved before code changed. Owner choices: "Rename, fix README", "Remove it" (A38); "Document and say so" (A39). Header matching: owner answered "You write it". UI captures: owner warned each time, answered "Run captures now", "Run captures again".
- Parallel workers: none. The runbook lists Phase 5 as a single worker (all files in the response-view family).

**Implementation summary.** `HTTPResponseTab` gains `headers`; the picker reads Body · Headers · Extract · Connection. Response › Headers (`ResponseHeadersView`) lists the headers exactly as the model holds them, with a case- and accent-insensitive search over the `Name: value` line, a count ("3 of 12 headers"), distinct empty and no-match states, per-line Copy and Copy All (clipboard on click only). It says how headers arrive: sorted by name, a repeated header joined by commas by macOS (A39, pre-existing in `HTTPRequestExecutor`). Actions beside the tabs, the same in every tab: **Inspect Data**, **Save Response…**, **Compare…** (the pane's existing Compare sheet; nothing sent). Body no longer carries a Headers disclosure; its detail line shows "n headers" as a link to the tab. `ConnectionTabView` unchanged (it already has sections, honest absent states and "not a grade" wording — reviewer agreed); its cookie note is scoped to its own notes. README, the Data panel hint and `docs/design/data-explorer.md` use the new labels and describe four tabs.

**Files changed**

| Path | Change | Purpose |
|---|---|---|
| `Panels/WebStudio/WebStudioNavigation.swift` | M | `HTTPResponseTab.headers` |
| `Panels/WebStudio/Response/ResponseHeadersView.swift` | A | Headers tab |
| `Panels/WebStudio/Response/ResponseHeaderFilter.swift` | A | Search, copy text, count (Foundation only) |
| `Panels/HTTPResponseView.swift` | M | Switch, picker, actions, Body, header-count link |
| `Panels/HTTPClientLayout.swift` | M | `responseNeeds` `.headers` = 270; `compareResponses` closure |
| `Panels/HTTPClientPane.swift` | M | Passes the Compare sheet opener to the stack |
| `Panels/ConnectionViews.swift`, `Panels/DataPanel.swift` | M | Note wording; Inspect Data hint |
| `/README.md`, `/docs/design/data-explorer.md` | M | Labels, four tabs, A39 note |
| `/.github/workflows/build.yml` | M | New Foundation-only file in "Check input logic" |
| `/scripts/input-logic-check/main.swift` | M | +4 checks |
| `/Tests/Networking/WebStudioResponseTests.swift` | A | 5 tests |
| `/Tests/Networking/HTTPFixture.swift`, `/ui-qa/fixture.py`, `/ui-qa/Snapshots.swift` | M | `/headers` route; `http-headers` captures; Headers resize sweep |
| tracking docs (4) | M | Evidence; A38, A39 |

**Backward compatibility.** Raw values `body`, `extract`, `connection` unchanged (logic check); `HTTPResponseTab` is never saved (D62). No key, default, file format or archive change; raw-ID guard clean.

**Security/privacy.** No new network, logging or persistence. Switching tabs sends nothing (fixture: one send → one request across all four tabs). The Headers tab shows `Set-Cookie` values, as the removed Body disclosure did; copying is click-only.

**Verification** (exact commands in VALIDATION §4):

| Check | Where | Result |
|---|---|---|
| Debug build, `ONLY_ACTIVE_ARCH=NO` | Real tree | BUILD SUCCEEDED at `a638a8d`, `64affd8`, `d85c79e` (`lipo -archs` → `x86_64 arm64`) |
| `input-logic-check` (CI list + new file) | Real tree | **41842/41842** (+4) |
| Unit tests, `-skip-testing:UIQATests` | Mirror `/tmp/ws-phase5` | First run found A39 (1 test failed); then **83/83** at `7373c72` and at `d85c79e` (EvidenceTests 22, NetworkingTests bundle 61 incl. WebStudioResponseTests 5) |
| UIQATests via `ui-qa/capture.sh` | Mirrors `/tmp/ws-p5-ui` (`7373c72`), `/tmp/ws-p5-ui2` (`d85c79e`) | 9/9 both times |
| `check_frames.py` | `/tmp/ws-p5-png2` | 230 captures, 4194 controls, **0 problems** |
| CI arm64 | Draft PR #222 | **success** on `b6b64c5` ([run 49595013399](https://github.com/JUPiTER-JVCK/iTERMiNAL/actions/runs/49595013399)); it was running at approval |

**Reviewer.** `web-studio-reviewer` on `ed24456..7373c72`: 0 critical, 0 high, 2 medium, 3 low, 6 risks. Fixed in `d85c79e`: M1 (stale "Open in Data"/two-tab text in DataPanel, README, data-explorer.md), M2 (`responseNeeds` 200 → 270), L1 (header count back on Body as a link), L2 (row Copy hit area; captures confirm), R1 (Connection cookie note scoped). L3 (evidence) done in this commit. Recorded, not fixed: R2 (one-row status line now needs more width; falls back to the menu row; 0 frame problems), R3 (new Compare… not pressed in a test), R4 (search resets when leaving the tab — no persistence by design), R5 (⌘F does not focus header search; spec asks ⌘F for Body only), R6 (README screenshots show old labels — Phase 11 re-shoot).

**Acceptance criteria (§5.3 row 5)**

| Criterion | Result |
|---|---|
| `.headers` added and all switches compile | PASS (build; logic check) |
| Duplicate and ordered headers preserved, with search and copy | PASS for what the model receives; PARTIAL for wire lines — URLSession joins repeats and the executor sorts (A39, shown in the UI and pinned by test) |
| Body/Data/#HEX/compare behave unchanged | PASS by source and existing tests (Body path unchanged except the removed disclosure; Inspect Data eligibility test; compare test unchanged); #HEX/compare UI legs NOT RUN |
| V17 | PASS (search, count, empty/no-match, long/empty values) except wire repeats (A39) |
| V18 | PARTIAL (one response per send across tabs; render/decode/save legs unchanged, NOT RUN) |
| V19 | PARTIAL (Data eligibility tested; #HEX NOT RUN) |
| V20 | NOT RUN (Connection unchanged) |
| V21 | PARTIAL (tab switching leaves the response and history unchanged; comparison covered by the existing test) |
| Global: build, logic check, mirror XCTest, 0 frame defects, raw-ID guard, reviewer no unresolved high | PASS |

**Known issues / rollback.** Rollback = revert `a638a8d..d85c79e`; no persisted format changed. Open: A39 (wire repeats), R2–R6, V18–V21 legs listed in VALIDATION.

**Next phase.** Phase 6 — Extraction navigation (approved to start; one phase per session).

## Phase 6 report — Extraction navigation (2026-12-15)

- Status: APPROVED by the owner 2026-12-15 ("Phase 6 is approved"). Implemented, reviewed and gated locally; CI on `34d9d0c` ([run 49610960547](https://github.com/JUPiTER-JVCK/iTERMiNAL/actions/runs/49610960547)) success. check_frames reports 4 problems, all pre-existing (baseline below) and deferred to Phase 8.
- Branch `refactor/web-studio`; start SHA `ef0bec3`; commits `60af849` (model), `1472274` (navigator, from worktree branch `worktree-agent-abcf3f12784ee533a` as `ee12cec`), `e9ec6d8` (wiring, labels), `81ccc92` (tests), `ffca531` (captures), `5d80bd8` (reviewer fixes), `3c46e9b` (counting-provider test; adds the `assistantService` seam on `PageExtractionModel` and a `service:` parameter on `PageAssistant.ask`, default unchanged), then this docs commit. Draft PR #222.
- Environment: macOS 26.7.3, Xcode 26.5, XcodeGen 2.49.0, Intel `x86_64`.
- Prerequisites: Phase 5 approved. Plan shown in plan mode and approved before code changed. UI captures: owner warned each time, answered "Run captures now" and "Run captures again".
- Parallel workers: one worktree implementer (Sonnet) for `ExtractionNavigator.swift` only, against a frozen interface; its commit was cherry-picked and built by the driver.

**Implementation summary.** The Extract tab's horizontal chip strip is replaced by a grouped navigator: Overview, then Content (Readable Text, Headings, Tables, Metadata, Structured Data, Forms, Records), Resources (Links, Images, Media, Files, Scripts & Styles, Addresses) and Analysis (Query, Crawl, AI Results). Beside the section when `PanelFit.extractionSidebar(width:height:)` (width ≥ 520 and height ≥ 340), one menu above it otherwise; one view tree for both so resizing re-creates nothing. `navGroups(for:)` regroups `chips(for:)`, so availability and counts have one source. `ensureValidSelection()` falls back to Overview (or the first offered section) when the selection is no longer offered. Display titles change only in `navigationTitle(for:fallback:)`; `ExtractSection.title`, ids and `.records(Int)` are unchanged. Labels: "Ask…" → "AI Extraction…", "Take" → "Output", "Previews" → "Image Previews" (README and settings text updated). `attach` now cancels a waiting AI Extraction request and a waiting download confirmation, says so in a notice (also announced to VoiceOver), so a yes can never send or fetch for a page that is not the one shown (D54, Ask and Download parts).

**Files changed**

| Path | Change | Purpose |
|---|---|---|
| `Panels/WebStudio/Response/ExtractionNavigator.swift` | A | Sidebar and menu |
| `Panels/PageExtractionModel.swift`, `Panels/PageAssistant.swift` | M | Groups, titles, fallback, stale-confirmation cancel, folder-panel guard; `assistantService` seam (tests only) |
| `Panels/PageExtractView.swift` | M | Wiring, breakpoint, notice row; chip row removed |
| `Input/PanelFit.swift` | M | `extractionSidebar` rule (Foundation only) |
| `Panels/ExtractQuery.swift`, `ExtractResults.swift`, `AskViews.swift`, `Settings/AISettingsView.swift`, `Settings/HTTPClientSettingsView.swift`, `/README.md` | M | Labels and text |
| `/scripts/input-logic-check/main.swift` | M | +2 checks |
| `/Tests/Networking/WebStudioExtractionTests.swift` | A | 11 tests |
| `/ui-qa/Snapshots.swift` | M | `http-extract-nav-*` captures |
| tracking docs (4) | M | Evidence; A40–A42 |

**Backward compatibility.** No key, default, rawValue, file format or archive change. Published screenshot filenames unchanged (the images themselves will show the new navigator when regenerated).

**Security/privacy.** Navigation, resize and `ensureValidSelection` start no request, AI call or crawl. No new transmission path; consent text unchanged apart from the sheet title. A pending Ask or download is dropped on a new response instead of surviving it.

**Verification** (commands in VALIDATION §4)

| Check | Where | Result |
|---|---|---|
| Debug build, `ONLY_ACTIVE_ARCH=NO` | Real tree | BUILD SUCCEEDED at `60af849`, `1472274`+wiring, `5d80bd8` |
| `input-logic-check` (CI list) | Real tree | **41844/41844** (+2) |
| Unit tests, `-skip-testing:UIQATests` | Mirror `/tmp/ws-phase6c` | **72/72** NetworkingTests bundle at `3c46e9b`. Earlier: `/tmp/ws-phase6b` 71/71 at `5d80bd8` (first run had 1 failing assertion, a lowercase message in my test; fixed), `/tmp/ws-phase6` 69/69 at `81ccc92` |
| UIQATests via `ui-qa/capture.sh` | Mirrors `/tmp/ws-p6-ui` (`ffca531`), `/tmp/ws-p6-ui2` (`5d80bd8`) | 9/9 both times |
| `check_frames.py` | `/tmp/ws-p6-out2/shots` (Phase 6, `5d80bd8`); `/tmp/ws-p6-base/shots` (baseline `ef0bec3`) | Both 254 captures, **4 problems, the same 4**: `Export` menu outside the pane in `http-extract-nav-page` 420×301 and 560×301, light and dark (y 292.5 in Phase 6, 293.5 at baseline) |
| CI arm64 | Draft PR #222 | **success** on `34d9d0c` ([run 49610960547](https://github.com/JUPiTER-JVCK/iTERMiNAL/actions/runs/49610960547)); the run on `10c52fb` was cancelled by the newer push |

**Frame problems: pre-existing.** The Export button of a list's footer is below a 301 pt pane. The owner asked for a baseline: `ui-qa/capture.sh /tmp/ws-base6-src /tmp/ws-p6-base-ui /tmp/ws-p6-base/ui-build /tmp/ws-p6-base/shots /tmp/ws-p6-base/capture.log` (owner warned, answered "Run baseline capture now"), where `/tmp/ws-base6-src` is `git archive ef0bec3` captured with this phase's `Snapshots.swift` (UIQATests 9/9). `check_frames.py` there reports the same four problems, 1 pt lower (293.5 vs 292.5), so Phase 6 did not cause them and made them marginally better. Recorded as pre-existing and deferred to Phase 8 (short-pane work), DECISIONS A43.

**Reviewer.** `web-studio-reviewer` on `ef0bec3..ffca531`: 0 critical, 0 high, 3 medium, 7 low. Fixed in `5d80bd8`: M1 (one view tree; focus no longer re-taken on resize), M3 (`PanelFit` rule + 2 checks, adds the short-pane menu, L6), L2 (folder panel cannot resurrect a cancelled proposal), L3 (both cancellations named, announced), L7 (Overview text, README and settings "Previews"). M2: added download cancel, in-flight download (D65), fallback tests and the counting-provider test (`3c46e9b`), removed a vacuous assertion. Not done: two-workspace and split-pane routing tests, navigation away/back (Phase 9 items). Recorded, not fixed: L1 (crawl sheet still stale across `attach`, Phase 7), L4 (long record caption widens the menu), L5 (empty group list; 6.1 "zero matches vs unsupported" only partly: zero-count lists are hidden), L7 remainder (duplicate `Sections` menu element, `arrived` marker lost on breakpoint flip). Risk: Images footer with the longer "Image Previews" label may clip at 360–560 pt; captures cover Links only.

**Acceptance criteria (§5.3 row 6)**

| Criterion | Result |
|---|---|
| Only applicable groups shown | PASS (`testHTMLGroupsOnlyApplicableCategories`; HTML, JSON captured) |
| `records(Int)` identity stable | PASS (`testRecordsKeepTheirIdentityAndLiveInContent`) |
| Queries and exports work | PARTIAL: code untouched except the "Output" label; no UI exercise |
| AI Extraction never transmits without consent, same model instance | PASS for the request count: `testAIExtractionSendsNothingUntilConfirmedAndExactlyOnceAfter` (0 on open, 0 on cancel, 0 after a new response and a late yes, 1 after confirm, still 1 after a double confirm); two-workspace routing not tested (Phase 9 item) |
| V16 | NOT RUN (routing untouched) |
| V29 | PARTIAL (HTML, JSON; CSV/binary/text, zero results, row export/download not exercised) |
| V31 | PARTIAL (request counting done; two workspaces, split pane, navigation away/back left to Phase 9) |
| Global: build, logic check, mirror XCTest | PASS |
| Global: 0 frame defects | 4 problems, identical at baseline `ef0bec3`: pre-existing, deferred to Phase 8 (A43); no new defect |
| Global: reviewer no unresolved high | PASS |

**Known issues / rollback.** Rollback = revert `60af849..5d80bd8`; no persisted format changed. Open: L1, L4, L5, and the Phase 9 items below. The 4 frame problems are pre-existing (Phase 8).

**Open items handed to Phase 9** (owner decision 2026-12-15; none blocks Phase 7):
1. V29 formats not exercised: CSV, text, binary, zero results, row export and downloads from the new navigator.
2. V31: two workspaces with different fake providers, shared panel vs split pane, navigation away and back.
3. The Images list footer (Filter, count, "Image Previews", All, Download, Export) at 360–560 pt with the longer label.
4. V16 Open in Browser / Load as Request / Fetch from each result (routing untouched in Phase 6).
5. Short-pane Export overflow in list footers at 301 pt (pre-existing; Phase 8 fixes, Phase 9 re-checks).

**Next phase.** Phase 7 — Site Explorer and crawl lifecycle (approved to start; one phase per session).

## Phase 7 report — Site Explorer and crawl lifecycle (2026-12-15)

- Status: APPROVED by the owner 2026-12-15 ("Phase 7 is approved"), after testing the crawl in the mirror app. A10 final sign-off approved ("crawl results stay bound to their start page until New Crawl… or Clear"); closing a pane stopping its crawl approved as an intentional behavior change (A47); A45–A48 approved. CI on `fb87af4` ([run 49630895301](https://github.com/JUPiTER-JVCK/iTERMiNAL/actions/runs/49630895301)): **success** — Checks (macOS), Build (macOS), Command variants (Linux), btop x86_64/arm64; Publish release skipped
- Branch `refactor/web-studio`; start SHA `5a20204`; code commit `4116d5c` (the two working commits `87d983e` code and `760b7a2` tests, plus the reviewer fixes, squashed before any push so every commit builds its tests — reviewer L4), then this docs commit. Draft PR #222 after push.
- Environment: macOS 26.7.3, Xcode 26.5, XcodeGen 2.49.0, Intel `x86_64`.
- Prerequisites: Phase 6 approved ("Phase 6 is approved. Start Phase 7"). Plan shown in plan mode and approved before code changed. One read-only Explore scout inventoried every crawler reference first. UI capture: owner warned, answered "Run captures now".
- Parallel workers: none (runbook: single worker).

**Implementation summary.** The pane's one crawl moves out of Extract. `CrawlCoordinator` (`HTTPClientModel.crawl`) owns the only `SiteCrawler` and the one crawl question (`CrawlConfirmationGate`, same pattern as `BuilderReplacementGate`). Opening the sheet captures an immutable `CrawlSeed` (response serial, pane id, final URL, extracted page, status, bytes, duration); a yes starts only from it, once. A new response (`receiveForAnalysis`, the pane's one response path) drops an open question with the same notice and VoiceOver announcement as A42, and no longer resets a crawl (A10): a running crawl continues under its seed; finished results stay until **New Crawl…** (asks, says what it replaces) or **Clear** (only when not running). Site Explorer has two pages, **Console** (`SiteExplorerView`, unchanged) and **Crawl** (what the crawl is of, state, Stop/New Crawl…/Clear, the lists); Start shows Site Explorer › Crawl. Crawl and download sheets moved to the pane root. Crawl rows download, preview, export, filter and select on their own and by the crawl's start page (A46, review M1). Releasing a pane stops its crawl (A47). Extract keeps **Crawl…** in its header; Analysis › Crawl is removed (A48). Console's delayed focus task no longer takes focus after it is cancelled (7.1). Intentionally not changed: `SiteCrawler`'s crawl rules, `HTTP/` policy files, settings keys, archive, the Ask sheet, published screenshot IDs.

**Files changed**

| Path | Change | Purpose |
|---|---|---|
| `Panels/WebStudio/Explorer/CrawlSeed.swift` | A | Seed, proposal (`make`), confirmation gate — Foundation only, in the logic check |
| `Panels/WebStudio/Explorer/CrawlCoordinator.swift` | A | One crawler and question per pane; drop on new response; stop on release (main thread) |
| `Panels/WebStudio/Explorer/SiteExplorerShell.swift` | A | Console/Crawl picker, Crawl page, `webStudioPaneSheets` |
| `Panels/WebStudio/WebStudioNavigation.swift` | M | `ExplorerDestination`, `.siteExplorer(_:)`, `explorerDestination` |
| `Panels/HTTPClientPane.swift` | M | `crawl`, `explorerDestination`, `responseSerial`, `receiveForAnalysis`, `proposeCrawl`, `confirmCrawl`, `crawlSeedAddress`; shell in explore mode; sheets at root; Map → Console |
| `Panels/PageExtractionModel.swift` | M | Crawler removed; `attach` no longer resets; `alsoCancelled`; explicit page for download/export; `attachedResponse` |
| `Panels/CrawlViews.swift`, `ExtractResults.swift`, `PageExtractView.swift`, `HTTPResponseView.swift`, `WebStudio/Response/ExtractionNavigator.swift`, `SiteExplorerView.swift`, `SiteCrawler.swift` (struct moved out only) | M | Rewired views; own list state; focus guard |
| `App/ScreenshotScenes.swift` | M | Same IDs (A21), driven through the pane |
| `/README.md` | M | Crawl captions, alt text, crawl section, Site Explorer pages |
| `/.github/workflows/build.yml`, `/scripts/input-logic-check/main.swift` | M | `CrawlSeed.swift` in the list; `checkWebStudioCrawlSeed` (+15) |
| `/Tests/Networking/WebStudioLifecycleTests.swift` | A | 11 tests |
| `/Tests/Networking/HTTPFixture.swift` | M | `/crawl/*` site, `/robots.txt`, `/crawl/hop` redirect |
| `/Tests/Networking/WebStudioExtractionTests.swift`, `WebStudioNavigationTests.swift` | M | `.crawl` gone; `.siteExplorer()`; crawl identities in the pane-identity test |
| `/ui-qa/Snapshots.swift` | M | `explorer-crawl-empty`, `explorer-crawl-results` |
| tracking docs (4) | M | Evidence; A10 status, A45–A48 |

Generated, not committed: `Resources/Info.plist`, `iTERMiNAL.xcodeproj`.

**Architecture and ownership.** One crawler per pane: `SiteCrawler()` is created only as `CrawlCoordinator`'s default argument, and the coordinator is a `let` on `HTTPClientModel` (popped-out and split panes hold the same model). The only `crawler.start` is in `CrawlCoordinator.confirm`, after `gate.confirm`. Row actions still go through the pane's extraction closures (Fetch/Load ask through the pane's replacement gate). Sheets live on `HTTPClientPaneView`, one per model. Explorer page selection is pane-owned and never saved. Nothing about a crawl is persisted beyond the three existing limit keys.

**Lifecycle table (spec 7.5)**

| Event | Outcome | Test |
|---|---|---|
| Switch destination / collapse | Same crawler, no requests, no cancel | `testMovingAroundThePaneKeepsTheCrawl` |
| New response while proposal open | Question dropped, notice; late yes starts nothing | `testNoCrawlRequestBeforeConfirmAndExactlyOneRunAfter` |
| New response during a crawl | Continues under its seed | `testResponsesNeitherRetargetNorResetACrawl` |
| Same/different host after a crawl | Results kept | same |
| Change Console site | Crawl untouched; Crawl page says the Console is elsewhere | `testTheConsoleOnAnotherSiteLeavesTheCrawl` |
| Confirm | One start, seed, clamped limits | `testConfirmStartsOnceWithClampedLimits`, counting test |
| Stop | Prompt; nothing more; new run clean | `testStopThenNewCrawlStartsCleanly` |
| Clear | Refused while running; no orphan task | `testClearIsExplicitAndLeavesNoTask` |
| Close owning pane | Model release stops the crawl; hide/dock/pop-out do not | `testReleasingThePaneStopsItsCrawl` |
| Quit/relaunch | Fresh pane idle; nothing saved but the 3 limit keys | `testAFreshPaneHasNoCrawlAndNothingIsSaved` |

**Dependency impact.** D54 resolved (A45); D27 resolved; D40 preserved (A21); new edges listed in DEPENDENCIES "Phase 7 updates".

**Backward compatibility.** No key, raw value, file format or archive change (raw-ID guard, VALIDATION). `httpCrawlPages/Depth/Delay` read and written exactly as before (clamped on Start). `HTTPPaneMode` raw values unchanged; `ExtractSection` is not persisted (`.crawl` removed, `.crawledPages` and its title kept for export names, D60).

**Security/privacy.** Nothing is requested before a yes (counting test: 0 after open, 1 s wait, cancel, and a stale yes after a new response; exactly one robots.txt after the yes; a second yes nothing). Crawl policy unchanged (guard diff). A46 narrows, never widens, what a crawl row may download: the local-network rule goes by the crawled site, not by a later loopback response. No `onAppear` request: the Crawl page only reads the response already in hand into a page (local parsing, as Extract does) so it can offer **Crawl from This Page…** (review M2). All test data synthetic, 127.0.0.1 and `example.invalid` only; tests ran in the `/tmp` mirror identity.

**Verification** (commands in VALIDATION §4)

| Check | Where | Result |
|---|---|---|
| Debug build, `ONLY_ACTIVE_ARCH=NO` | Real tree | BUILD SUCCEEDED before and after reviewer fixes; `lipo -archs` → `x86_64 arm64`; 18 warnings = baseline |
| `input-logic-check` (CI list + `CrawlSeed.swift`) | Real tree | **41859/41859** (+15) |
| Unit tests, `-skip-testing:UIQATests` | Mirror `/tmp/ws-phase7`, `/tmp/ws-phase7b` | 82/82, then **83/83** NetworkingTests bundle incl. WebStudioLifecycleTests 11/11; EvidenceTests 22/22 |
| UIQATests via `ui-qa/capture.sh` | Mirror `/tmp/ws-p7-ui` (before reviewer fixes) | 9/9 passed, 270.9 s |
| `check_frames.py` | `/tmp/ws-p7-out/shots` | 272 captures, 4934 controls, 4 problems — the pre-existing A43 Export overflow at 301 pt (same as Phase 6 and baseline `ef0bec3`); **0 in the 18 new crawl captures** |
| Crawl policy guard, raw-ID guard | Real tree | PASS |
| CI arm64 | Draft PR #222 | **success** on `fb87af4` ([run 49630895301](https://github.com/JUPiTER-JVCK/iTERMiNAL/actions/runs/49630895301)) |
| UIQATests + `check_frames.py` on the final code (owner warned, answered "Run captures now") | Mirror `/tmp/ws-p7-ui2`, `/tmp/ws-p7-out2/shots` (`fb87af4`) | 9/9 passed, 270.6 s; 272 captures, 4934 controls, 4 problems = the known A43 Export items only; 0 in the 18 crawl captures |
| Owner hands-on test | Mirror build `/tmp/ws-p7-try` (`com.jupiterjvck.iterminal.uiqa`) against `scripts/screenshots/fixture_server.py` on localhost:8765 | Site log: no request while the sheet was open (33 s); then `/robots.txt` first and once, one page at a time, no `/admin/` or `/internal/`, no address twice; the Console's `open` read robots.txt and the sitemap separately. Owner: "I tested the crawl in the app" |

**Reviewer.** `web-studio-reviewer` on `5a20204..760b7a2`: 0 critical, 0 high, 3 medium, 9 low. Fixed in `4116d5c`: M1 (Extract and crawl lists shared one filter and selection → the crawl's own, test added), M2 (Crawl page could not offer a crawl until Extract had read the page → it reads the response locally), M3 (`deinit` could stop the crawler off the main thread → stop on main), L1 (decision numbers in comments), L2 (crawl notice can be dismissed), L3 (README: the side panel keeps its crawl while hidden), L4 (commits squashed), L5 (Snapshots asserts a crawl started). Recorded, not fixed: L6 (Extract and the shell re-render on every crawled page — they observe the coordinator for `isActive`), L7 (an open crawl question is dropped if the pane's view itself goes away — safe direction; mode changes keep it), L8 (published `extract-crawl*` PNGs still show Extract until the Phase 11 re-shoot), L9 (no "Crawl is available" announcement; Start moves to the Crawl page instead). Risks: `crawl.crawler` is readable (only `confirm` starts it today); `previews.reset()` on a new response re-fetches opted-in crawl thumbnails; the release test uses a bare model, not a real tab close.

**Decisions.** A10 implemented and **signed off by the owner 2026-12-15**. Approved 2026-12-15: A45 (seed + drop on response), A46 (crawl rows by the seed page), A47 (release stops the crawl — an intentional behavior change), A48 (Extract crawl entry removed; sheets at pane root). The plan's A44–A47 became A45–A48 because A44 was taken in Phase 6.

**Acceptance criteria (§5.3 row 7)**

| Criterion | Result |
|---|---|
| One crawler per pane | PASS (source; identity tests) |
| Seed immutable; confirmed or invalidated | PASS (both; counting test, logic check) |
| Every lifecycle-table row has a passing test | PASS (table above) |
| Policy unchanged (robots, scope, limits) | PASS (guard diff; robots first and obeyed, redirect into the ruled-out folder not followed, in the counting test) |
| Screenshot IDs kept | PASS (A21; scene compiled, not run) |
| V15 | PARTIAL — Console unchanged; focus guard by source; keyboard not exercised in a UI run |
| V32 | PASS |
| V33 | PASS except a real tab/split close in the UI (model release tested) |
| A10 signed off | PASS (owner, 2026-12-15) |
| Global: build, logic check, mirror XCTest, reviewer no unresolved high | PASS |
| Global: 0 frame defects | 4 pre-existing (A43, Phase 8); 0 new |

**Known issues / rollback.** Rollback = revert `4116d5c`; no persisted format changed, and nothing of a crawl was ever saved. Open: L6, L7, L8, L9 and the not-run items in VALIDATION.

**Next phase.** Phase 8 — Adaptive layout (approved to start; one phase per session). Its first item stays the A43 short-pane Export overflow.

**Owner approval.** Phase 7 approved by the owner 2026-12-15 ("Phase 7 is approved"), with CI green on `fb87af4`.

## Phase 9 report — Integration and security gate (2026-12-15)

**Start SHA** `e13fbb2`. **Commits** `9d3b629` (A53), `33c43e2` (A54), `e6baf46` (A55–A58), `171e783` (reviewer low fixes, pop-out floor), `97c3a34` (integration tests), then the review-fix commit (docs, `Snapshots`, M1/M2/L1–L3 fixes). Single driver.

**Reviewers (read-only, full diff `origin/main...HEAD`, run in plan mode).** R1 compatibility: no stored key, rawValue, file format, archive field, API payload or shortcut ID changed; F1 pop-out floor only a SwiftUI frame (fixed), F2 Settings anchor on a Section (fixed), F3 macOS App Shortcuts bound to old menu titles (documented, A28), F4 A33 wording (fixed), F5 misplaced doc comment (fixed), F6 = D44 (fixed). R2 side effects: no route, navigation, appear, restore or resize starts work; risks closed by A58 and the Fetch refusal; R2 #1, #5, #6 recorded. R3 security: F1 reserved/IPv4-in-IPv6 addresses to a provider (fixed, A54), F2 AI seam settable (fixed), F7 stale text (fixed), F6 windowless Network test (replaced by a hosted one); F3, F4 recorded; F5 kept (A59). R4 keyboard/accessibility: F1 ⌘Return window-wide (fixed, A53, shown failing on the old code first), F2, F3, F4, F5, F7, F8 fixed; F6, F9, F10 recorded.

**Fixed (owner decisions).** A53 ⌘Return scoped to its pane. A54 reserved and mapped addresses never go to a provider. A55 (D44) side-panel `http.sent` to the selected Space. A56 (D59) certificate failures alert, one temp file. A57 (D64) history reload switches masked rows off. A58 a host move cancels open questions and says so.

**Open items from earlier phases.** P6 #1 V29, #2 V31, #4 V16: tests in `WebStudioIntegrationTests`. P6 #3, #5: re-check in the capture run. P8 #1 V34: `WebStudioKeyboardTests` + M1. P8 #2: labels added; VoiceOver M2 (a label-walk test returned no tree with the screen locked and was dropped). P8 #3: M3 / audit. P8 #4: `testExtractScrollsAsAWholeOnlyWhenShort` checks the list keeps its scroll bar; M4. P8 #5 (8.4): A58 + slow / error / huge-header tests. P8 #6, #7: the Extract short-height test; the redirect-mark short layout is in captures. P8 #8: R1 F1, `testAPopOutWindowGrowsToItsMinimum`. P8 #9: kept (A59). P8 #10: `testResizeKeepsState` now holds an open crawl question through the sweep (runs with captures). P2 L5 / P7 L7: A58.

**Phase review** (`web-studio-reviewer`, VALIDATION §4): 0 Critical/High; M1 (`http.sent` read the Space on completion) fixed and tested; M2 (⌘Return in the library lists) and L1–L3, L7 fixed; L5/L6 leftovers listed there.

**Gate (VALIDATION §4).** Build + `lipo` PASS (`x86_64 arm64`); logic 41897/41897 after review fixes (41885 before); API lists 19/19; mirror unit EvidenceTests 22/22, NetworkingTests 105/108 — the 3 failures are the wheel-event tests, positive control included, run while the screen was locked; raw-ID and policy guards PASS. CI on `40b5d6d`: run 49720439213 attempt 1 had one timeout in `testCrawlRowsGoByTheCrawlsPage` (code untouched by Phase 9), attempt 2 all green, NetworkingTests 108/108 incl. the wheel tests. Captures on `a168fd9` (owner go-ahead): UIQATests 9/9, `check_frames.py` 634 captures, 0 problems. **Not run:** manual M1–M4.

**Recorded, not fixed.** R2 #1 shared preview loader may re-fetch opted-in crawl thumbnails after a new response; R2 #5 SSH test result lost on page switch; R2 #6 pop-out during an open environment editor loses its unsaved edits (pre-existing); R3 F3 icon-only Image Previews below 480 pt (labelled); R3 F4 Set-Cookie copy has no concealed marker (click-only, A38); R4 F6, F9, F10.

**Approval.** Approved by the owner 2026-12-16 ("Approve Phase 9"). M1–M4 (Full Keyboard Access, VoiceOver, Increase Contrast, scroll bars "Always") not run; accepted as open, to be done before release (Phase 11). Also open for Phase 11: the crawl stop-right-after-start timeout seen once in CI. Open for Phase 11: the crawl stop-right-after-start timeout seen once in CI.

## O3 report — Graphical Site Map (2026-12-16, branch `feature/web-studio-sitemap`, from `main@806dfd7`)

Design: [O3_SITE_MAP_PLAN.md](O3_SITE_MAP_PLAN.md), approved in plan mode before code changed. Owner decision: selecting a folder in the map does not move the Console's directory (A70).

| Item | Status | Evidence |
|---|---|---|
| `.siteMap` page after Console and Crawl | DONE | `ExplorerDestination.siteMap`, `SiteMapView`, `SiteExplorerShell` |
| Load as Request / Open in Browser / Copy URL / Show in Console | DONE | `SiteMapView`; Load through `loadIntoBuilder` → `.consoleLoad` gate; `testLoadAsRequest*` |
| Navigation fetches nothing | DONE (model seam) | `testNavigatingTheMapRequestsNothing`, `testRestoreStartsOnTheConsoleAndRequestsNothing`: fetcher count unchanged |
| Console ↔ map in sync | DONE | `testConsoleCdIsWhatTheMapFollows`, `testShowInConsole…`, `testANewSiteReplacesTheMap` |
| Keyboard, encoding, caps | DONE | `checkSiteMap()` in `scripts/input-logic-check` |
| Reviewer | DONE | `web-studio-reviewer` on `806dfd7...86f2133`: no critical/high. M1 hidden selection, L1 `cd /`, L2 nil closure, L3 modifiers, L4 default VoiceOver action, L5 counts per render fixed in the review-fix commit. Open: R1 narrow layout and VoiceOver unverified; test of the hosted view proves the model seam, not that `onAppear` fired |
| `ui-qa/capture.sh` + `check_frames.py` | RAN, with a gap | Owner gave the go-ahead. `ui-qa/capture.sh "$PWD" /tmp/ws-o3-ui /tmp/ws-o3-dd /tmp/ws-o3-png`: Executed 9 tests, 0 failures, TEST SUCCEEDED. `check_frames.py /tmp/ws-o3-png`: 634 captures, 13254 controls, 0 problems, but with no Site Map scene. **Then** scenes `explorer-map-empty`, `explorer-map-root`, `explorer-map-deep` (360–900 wide, 301 and 680 high, light and dark; synthetic site via the Console's fetcher) were added to `ui-qa/Snapshots.swift` and the capture re-run: 9 tests, 0 failures; `check_frames.py`: **664 captures, 13682 controls, 0 problems**. Two captures read by eye (360×680 light, 420×301 dark): tree, icon-only action bar, address line and footer all show, nothing clipped |
| Manual check (V45 with real site, Network Activity Log) | **NOT RUN** | Owner |
| Push / PR | AUTHORIZED 2026-12-16 (owner: "Push", answering "Push and open draft PR / Not yet") | Push `feature/web-studio-sitemap` and open a draft PR only; never merge |

Commands run in this session (output read back):

```sh
# Pure checks: the exact swiftc list of build.yml "Check input logic" (extracted with awk)
bash check.sh                 -> 41946/41946 checks passed        (after the review fixes; 41944/41944 before)
# Real tree, build only
xcodegen generate && xcodebuild -project iTERMiNAL.xcodeproj -scheme iTERMiNAL -configuration Debug \
  -destination 'platform=macOS' ONLY_ACTIVE_ARCH=NO CODE_SIGNING_ALLOWED=NO build   -> BUILD SUCCEEDED
# Mirror
ui-qa/mirror.sh "$PWD" /tmp/ws-o3
cd /tmp/ws-o3 && xcodebuild -project iTERMiNAL.xcodeproj -scheme iTERMiNAL -configuration Debug \
  -destination 'platform=macOS' ONLY_ACTIVE_ARCH=NO CODE_SIGNING_ALLOWED=NO -skip-testing:UIQATests test
                              -> Executed 120 tests, with 0 failures; TEST SUCCEEDED (9 are WebStudioSiteMapTests)
```

Not proven: VoiceOver, that the hosted-view test's `onAppear`/`onChange` ran (the count asserts nothing was requested either way), IMPLEMENTATION_PLAN §7.1 still says "no Site Map until Phase 10" (left as history).

## O4 report — Network Overview (2026-12-16, branch `feature/web-studio-overview`, from `main@806dfd7`)

Design: [O4_NETWORK_OVERVIEW_PLAN.md](O4_NETWORK_OVERVIEW_PLAN.md), approved in plan mode before code changed.

| Item | Status | Evidence |
|---|---|---|
| Overview page, first group "Summary" | DONE | `NetworkDestination.overview`, `Group.summary`, `OverviewDetail`, `NetworkShellView` |
| Reads recorded state only; every line has unknown / not recorded / stale / attention wording | DONE | `NetworkOverviewSummary`, `checkNetworkOverview()` |
| Single NetworkWatch subscription kept | DONE | no observer added; `testOverviewAddsNoSecondPathSubscription` |
| 0 requests / lookups / reads / tunnels from navigation, onAppear, resize, links | DONE (model seams) | `testOverviewStartsNothingAndKeepsTheModels`, and the existing "every Network page in a window" tests now include Overview |
| Pane/model identity, per-pane | DONE | `testOverviewIsPerPane`, identity check in the first test |
| Reviewer | DONE | `web-studio-reviewer` on `806dfd7..8f1021d`: no critical/high. Fixed: Proxmox refresh failure hidden behind an old snapshot (now "failed"); duplicate "Open …" button names (now "Open Interfaces for This Mac's network path"); recorded time is spoken; Proxmox staleness uses the page clock; the bidi check is no longer vacuous. Recorded, not changed: 4xx/5xx response still "Recorded" (it was received); the 30 s redraw (A66); the empty and path+recording scenes only, no tunnel/Proxmox fixture scene; tests prove model seams, not that `onAppear` fired; Proxmox/SSH loaders are not counted by the test |
| Keyboard arrows in the sidebar, VoiceOver | **NOT VERIFIED** | not driven in tests; manual pass (owner) |
| `ui-qa/capture.sh` + `check_frames.py` | RAN (owner go-ahead), then a fix after it | `ui-qa/capture.sh "$PWD" /tmp/ws-o4-ui /tmp/ws-o4-dd /tmp/ws-o4-png`: Executed 9 tests, 0 failures, TEST SUCCEEDED. `check_frames.py /tmp/ws-o4-png`: 646 captures, 13292 controls, 0 problems (24 Overview captures). Reading the 360 pt frame showed the long button names ("Open Interfaces for This Ma…") cut off on screen; the drawn name is now short and only VoiceOver gets the long one (build SUCCEEDED). **Re-captured after the fix** (`/tmp/ws-o4-png2`, owner go-ahead): 646 captures, 13292 controls, 0 problems; the 360 pt frame no longer cuts the button names |
| Manual V46 (Activity Log, offline, active tunnel) | **NOT RUN** | Owner |
| Push / PR | Authorized 2026-12-16 ("Push + draft PR") | draft PR against `main`; never merged |

Commands run in this session (output read back):

```sh
# Pure checks: exact swiftc list of build.yml "Check input logic" (extracted by script) + the new file
swiftc -o ilc <252 files>; ilc      -> 41942/41942 checks passed
# Real tree, build only
xcodegen generate && xcodebuild -project iTERMiNAL.xcodeproj -scheme iTERMiNAL -configuration Debug \
  -destination 'platform=macOS' ONLY_ACTIVE_ARCH=NO CODE_SIGNING_ALLOWED=NO build   -> BUILD SUCCEEDED
# Mirror (never the real tree)
ui-qa/mirror.sh "$PWD" /tmp/ws-o4
cd /tmp/ws-o4 && xcodebuild ... -skip-testing:UIQATests -only-testing:NetworkingTests/WebStudioOverviewTests \
  -only-testing:NetworkingTests/WebStudioNavigationTests test   -> Executed 21 tests, 0 failures (4 are WebStudioOverviewTests)
# Before the review fixes: WebStudioNavigation + Integration + Lifecycle tests -> Executed 42 tests, 0 failures
```

Not run: the full Networking suite after the review fixes (only Overview + Navigation), UIQATests. `Resources/Info.plist` is untracked and not staged.

## Phase 11 report — Release validation and docs (2026-12-16)

- Status: **APPROVED by the owner 2026-12-16** ("Approve Phase 11"), with screenshots not regenerated and M2–M4 not run accepted as open. M1 passed, M2–M4 not run (owner does not use them); screenshots not regenerated (see below). Never merged.
- Branch `refactor/web-studio`; start SHA `0053bd7`; commits `a6a960b` (executor fix + tests), `5c455ed` (README, design docs), `de951fa` (MANUAL_CHECKS.md), `5bbe8fc` (reviewer fixes), then this docs commit. Draft PR #222.
- Environment: macOS 26.7.3, Xcode 26.5, XcodeGen 2.49.0, Intel `x86_64` (local); `macos-26` arm64 (CI).
- Prerequisites: Phase 9 approved 2026-12-16 ("Phase 9 is approved. Start Phase 11"). Plan shown in plan mode and approved before code changed. Owner answers: keep the executor fix (A60); "Run captures now"; "Push only".

**The CI crawl timeout.** `testCrawlRowsGoByTheCrawlsPage` timed out once (run 49720439213 attempt 1, "Timed out waiting for the crawl to end", 30 s); attempt 2 and the next runs passed. Cause: a **real race**, not test timing, found by reading the executor: `SizeLimitingRedirectRunner.run` set its continuation and resumed the data task inside the body of `withTaskCancellationHandler`, while `onCancel` cancelled the task from another thread, with nothing deciding which came first. A Stop right after Start could leave `/robots.txt` with no one to resume it, so the crawl stayed "reading". **I could not reproduce it** (Intel, unfixed code: 400 racing cancels, 40 pre-cancelled requests, 30 Start/Stop rounds all ended), so the new tests pin the behaviour but were not shown to fail before the fix; the reviewer agreed the analysis is sound. Fix: one lock decides; an early cancel never starts the transfer and resumes once with `.cancelled` (A60). The lifecycle test's timeout message now names the crawl phase.

**Docs and labels.** README: workspace named Web Studio in prose, alt text, shortcuts table and checklist; Network section rewritten for the twelve-page navigator, Host Lookup, Activity Log, Network Alerts under Settings › Connections; new "Pages and sizes" paragraph (modes, 280 pt split, 360×340 dock, 360×384 pop-out, per-pane ⌘Return, closing a pane stops its crawl); library names. `docs/design`: containers-panel, http-collections, macos-release-verification, right-panel-docking, tls-dns-inspector (renamed plus a "Web Studio" note each). Settings help: "Host Lookup" label, two comments. Hidden old-name aliases kept (Phase 1). Not changed on purpose: JetBrains' "HTTP Client", technical HTTP wording, the generic executor error message, API identifiers.

**Verification** (commands and counts in VALIDATION "Phase 11 evidence")

| Check | Intel (local) | Apple Silicon (CI) |
|---|---|---|
| Debug build, `ONLY_ACTIVE_ARCH=NO` | BUILD SUCCEEDED; `lipo -archs` → `x86_64 arm64` | Build (macOS) success, run 49815116976 |
| `input-logic-check` | 41897/41897 | Checks (macOS) success, run 49815116976 |
| XCTest, `-skip-testing:UIQATests` | NetworkingTests 111/111, EvidenceTests 22/22 (mirror `/tmp/ws-p11`) | run 49815116976 success (XCTest in Build (macOS)) |
| Captures: UIQATests + `check_frames.py` | 9/9; 634 captures, 13124 controls, **0 problems** | not run on CI |
| Second CI run | — | success, run 49823461310 on `6ea44e4` |

**Reviewer.** `web-studio-reviewer` on `0053bd7..de951fa`: 0 critical, 0 high, 1 medium, 6 low. Fixed in `5bbe8fc`: M1 (racing test also fails on a stray `failed:` — now only a hang fails), L (new test's message was evaluated early → autoclosure), L ("Open Folder…" → "Add Folder…"), L (Settings text "Network → Endpoint" → "Host Lookup"). Checked and kept: 280 pt split minimum (A51), IPv4-in-IPv6 never sent (A54). Recorded: the new tests were not shown to fail on the old code (no mutation proof; reproduction impossible locally); a hang would leave a detached task in the test process.

**Acceptance criteria (§5.3 row 11)**

| Criterion | Result |
|---|---|
| Universal binary (`lipo` x86_64 + arm64) | PASS (local build artifact) |
| Intel runtime (mirror) and arm64 (CI) recorded separately | PASS (table above) |
| Screenshots regenerated, published IDs and README links valid | **NOT DONE**: owner chose "Push only". README links: 34/34 resolve (unchanged); pictures still show Phase 8-era UI in places |
| Docs updated | PASS |
| Final diff has no unrelated scope | PASS (reviewer; raw-ID guard clean) |
| Owner manual checks M1–M4 | M1 PASS (owner: keyboard works); M2 VoiceOver, M3 Increase Contrast, M4 scroll bars "Always" **NOT RUN** (owner does not use them) — accepted open items, not passes |
| CI green across two runs | PASS: runs 49815116976 (`de951fa`) and 49823461310 (`6ea44e4`) both success, arm64 |
| Owner approves the merge | Not requested; Claude never merges |

**Known issues / rollback.** Rollback = revert `a6a960b` (executor), docs commits are independent; no persisted format changed. Open: the unreproduced race (A60), screenshots, M2–M4 (not run), Phase 9 recorded-not-fixed items (R2 #1, #5, #6; R3 F3, F4; R4 F6, F9, F10). O1–O4 remain out of scope.

## Phase 8 report — Adaptive layout (2026-12-15)

- Status: APPROVED by the owner 2026-12-15 ("Phase 8 is approved"); CI on `96ad0de` ([run 49682758024](https://github.com/JUPiTER-JVCK/iTERMiNAL/actions/runs/49682758024)) success; A50 and A51 approved
- Branch `refactor/web-studio`; start SHA `5e28592`; code-and-docs commit `96ad0de`, then the approval commit. Draft PR #222.
- Environment: macOS 26.7.3, Xcode 26.5, XcodeGen 2.49.0, Intel `x86_64`.
- Prerequisites: Phase 7 approved ("Phase 7 is approved. Start Phase 8"). Plan shown in plan mode and approved before code changed. Owner choices: "Defer 8.3" (A49), "Raise its minimum" (A52). UI runs: owner warned before each and answered "Run captures now", "Run captures again" (×2), "Run the diagnosis", "Run both now", "Run captures now".
- Parallel workers: none (runbook: driver plus ui-qa).

**Implementation summary.** Web Studio now fits every host it runs in, and the four A43 frame problems are gone. Every responsive rule is a pure `PanelFit` function with a logic check on each side of its boundary:
- **Short Extract tab:** below 170 pt the section menu joins the header row (`extractionMenuRow`); below 110 pt the tab scrolls as a whole, inside one always-present `ScrollView` that sets no scroll environment (`extractionScrolls`).
- **Short response:** below 230 pt the content-type / header-count / connection line is left out (`responseDetailLine`); a redirect mark beside the status keeps "Redirected from …" (review H1).
- **Short list:** below 120 pt its note is left out (`resultNote`); a visible info or caution icon carries it (review M1).
- **Narrow footer:** below 360 pt (480 with Image Previews) Image Previews, Download and Export are icons named for VoiceOver and in help, and All/None moves into the Download menu (`resultFooter`).
- **Network:** the 520 pt rule moved to `PanelFit.networkMenu` (A35 value unchanged; reviewer L3 from Phase 3 closed).
- **Pop-out floor (A52):** a Web Studio pop-out window, pane or side panel, is never smaller than Web Studio docked: 360×340 content plus the 44 pt bar (window 360×384). Other pop-outs keep 320×200.

Intentionally not changed: spec 8.3 presentations (A49, deferred); dock and split minimums; every key, default and rawValue.

**Files changed**

| Path | Change | Purpose |
|---|---|---|
| `Input/PanelFit.swift` | M | Six rules and their constants |
| `Panels/PageExtractView.swift` | M | Scroll wrapper, menu in header (built once), first frame counts as tall |
| `Panels/ExtractResults.swift` | M | Note rule and icon, compact footer, footer fixed height |
| `Panels/HTTPResponseView.swift` | M | Detail-line rule, redirect mark |
| `Panels/WebStudio/Network/NetworkNavigator.swift`, `NetworkShellView.swift` | M | Network rule moved to `PanelFit` |
| `Workspace/PopOutFrame.swift`, `PoppedPanes.swift`, `PoppedPanels.swift`, `WorkspaceStore.swift` | M | `contentMinimum`, `SidePanel.popOutMinimum` (A52) |
| `/scripts/input-logic-check/main.swift` | M | +7 boundary checks |
| `/Tests/Networking/WebStudioLayoutTests.swift` | A | 5 tests: pop-out floor, wheel-event method (2 controls), nested `.scrollDisabled` control, Extract list scrolls |
| `/Tests/Networking/WebStudioNavigationTests.swift` | M | Uses `PanelFit.networkMenu` |
| `/ui-qa/Snapshots.swift` | M | `hosts(dark:)` scenes; Images footer and height sweep; `testResizeKeepsState` over three hosts; Files test waits for its listing; capture windows closed |
| `/ui-qa/fixture.py` | M | `/images`, `/hits` |
| tracking docs (4) | M | Evidence; A35, A43, A49–A52 |

Generated, not committed: `Resources/Info.plist`, `iTERMiNAL.xcodeproj`.

**Host bounds (verified at HEAD, A51)**

| Host | Code | Supported | Captured |
|---|---|---|---|
| Split leaf | `PaneTreeView.swift` `.http` | from 280 wide (split minimum 160) | 280–1400 × 301/680 |
| Docked panel | `DockRegionView` → `SidePanelContent` | 360×340 (`dockMinimum`) to 1200 wide | 360–1200 × 340/680 |
| Pop-out | `PoppedPanes`/`PoppedPanels` → `PopOutFrame` | 360×384 after A52 (was 320×200) | 360–1400 × 384/680 |

**Architecture and ownership.** Preserved: `HTTPClientPaneView(model:)` is the only entry point in all three hosts; the same model moves between them (identity asserted in each host). Rules read measured sizes only; no geometry outside `PanelFit`. No `onAppear`/`task` added.

**Dependency impact.** DEPENDENCIES "Phase 8 updates": new `PopOutFrame(contentMinimum:)` / `SidePanel.popOutMinimum` edge; `NetworkNavigatorLayout.usesMenu` removed (no caller left); D60 preserved.

**Backward compatibility.** No key, default, rawValue, archive or file format changed (raw-ID guard, VALIDATION). Visible behaviour change: a Web Studio pop-out window cannot be made smaller than 360×384 (A52, owner decision).

**Security/privacy.** No new network path. Resizing across every breakpoint in every host sends nothing, starts no lookup, crawl or snapshot read, and writes no preference (`testResizeKeepsState`, fixture `/hits` counter). `/images` pictures are never fetched (previews off).

**Verification** (commands in VALIDATION §4)

| Check | Where | Result |
|---|---|---|
| Debug build, `ONLY_ACTIVE_ARCH=NO` | Real tree | BUILD SUCCEEDED (final: `build5.log`) |
| `input-logic-check` (CI block, unchanged list) | Real tree | **41866/41866** (+7) |
| Unit tests, `-skip-testing:UIQATests` | Mirror `/tmp/ws-phase8g` | **88/88** NetworkingTests bundle (`WebStudioLayoutTests` 5/5), EvidenceTests 22/22 |
| UIQATests via `ui-qa/capture.sh` | Mirror `/tmp/ws-p8-ui5` | **9/9** |
| `check_frames.py` | `/tmp/ws-p8-out/shots5` | **634 captures, 13124 controls, 0 problems** (A43 resolved) |
| Raw-ID guard | Real tree | PASS |
| CI arm64 | Draft PR #222 | **success** on `96ad0de` ([run 49682758024](https://github.com/JUPiTER-JVCK/iTERMiNAL/actions/runs/49682758024)) |

Five capture runs: 38 → 18 → 0 problems, then 190 when the review added the pop-out's old 200 pt floor (→ A52), then 0. The Files UI test failed in runs 1–3 and was diagnosed with the owner's go-ahead: the listing arrived 0.21 s when run alone, 4.08 s after the capture test, so it was a backlog, not a stall. The test now waits for the listing.

**Breakpoints re-checked (plan item 3).** Network 520 (A35) and Extraction 520/340 (A40) captured at 519/520 in all three hosts: 0 problems, not retuned.

**Reviewer.** `web-studio-reviewer` on `5e28592` + working tree, then on the delta.
- **First pass:** 1 critical, 1 high, 3 medium, 4 low.
  - **C1** (outer `.scrollDisabled` would stop Extract's lists): **not reproduced** on macOS 26.7.3. The same wheel test moved the list with the faulty modifiers restored, and a minimal nested case shows an outer `.scrollDisabled` does not stop an inner scroll view. The reviewer agreed. The fix is kept as defensive; the indicator half was not tested.
  - **Fixed:** H1 (redirect mark), M1 (note icon), M2 (lookup/crawl/snapshot and readable-count asserts), M3 (pop-out floor capture → A52), L1 (menu built once), L2 (first frame), L4 (docs).
  - **Recorded, not fixed:** L3 (compact Download menu shows its count only in help and VoiceOver).
- **Delta pass:** 0 critical, 0 high, 1 medium (evidence), several low.
  - **Fixed:** test doc comment, `tall.count == 1`, nested control kept as a test.
  - **Recorded, not fixed:**
    - no capture shown to land the Extract tab under 110/170 pt or the response under 230 pt (those paths are covered by `checkPanelFit` only);
    - redirect mark not captured short;
    - a pop-out restored below the new minimum from an older build may not grow (`.windowResizability(.contentMinSize)` suggested; not added);
    - no crawl-seed assert beyond idle and no proposal.

**Acceptance criteria (§5.3 row 8)**

| Criterion | Result |
|---|---|
| All 3 hosts × listed sizes × both themes captured, 0 frame defects | PASS at each host's supported sizes (unsupported pairs recorded, not drawn, A51) |
| No model recreation on resize (`testResizeKeepsState` extended) | PASS |
| V34 | PARTIAL — `testKeyboardAndShortPane` passes; keyboard and drawers inside the dock and pop-out hosts NOT RUN |
| V35 | PASS (boundaries, host minimums, long labels, compact library/extraction/network) |
| V36 | PARTIAL — light and dark captured; contrast, reduced motion and VoiceOver by hand NOT RUN; icon-only controls have accessibility names |
| Gate: existing `checkPanelFit` and new boundaries pass | PASS |
| Global: build, logic check, mirror XCTest, raw-ID guard, reviewer no unresolved high | PASS |

**Known issues / rollback.** Rollback = revert the Phase 8 commit; no persisted state. A52 can be reverted alone (remove `contentMinimum`). Open: the items above, the 8.4 realistic-content legs in the hosts, and L3.

**Open items handed to Phase 9** (owner decision 2026-12-15):
- **R4 (keyboard and accessibility)**
  1. V34: keyboard and drawers (Tab, Escape, return to the opener) inside the docked and pop-out hosts.
  2. VoiceOver by hand over the new icon-only footer controls, the note icon and the redirect mark.
  3. Increased contrast and reduced motion.
  4. Scroll bars inside Extract with "Show scroll bars: Always" (the untested indicator half of review C1).
- **R2 / integration**
  5. Spec 8.4 realistic content in the three hosts: an error, a pending request, huge headers or URLs, a dirty collection or environment, a running crawl, a running tunnel.
  6. Captures shown to land the Extract tab below 110 and 170 pt and the response below 230 pt; Phase 8's height sweep is of the whole pane.
  7. The redirect mark at a short height (only `http-redirect` at 680 pt is captured).
  8. A Web Studio pop-out restored from an older build below 360×384 growing to the new minimum (consider `.windowResizability(.contentMinSize)` on both pop-out scenes).
  9. Review L3: the compact Download menu shows its selected count only in help and VoiceOver.
  10. A crawl-seed assertion in `testResizeKeepsState` beyond "crawler idle, no proposal".

Phase 6's open items 3 (Images footer at 360–560 pt) and 5 (short-pane Export overflow) are closed by the Phase 8 captures (`http-images-footer`, `http-extract-nav-page` at 301 pt: 0 problems); Phase 9 only re-checks them.

**Next phase.** Phase 9 — Integration and security gate (approved to start; one phase per session).

**Owner approval.** Phase 8 approved by the owner 2026-12-15 ("Phase 8 is approved"), with CI green on `96ad0de`; A50 and A51 approved.

## O2 report — Authorization editor (2026-12-16, branch `feature/web-studio-auth`, from `main@806dfd7`)

Design and security review: [O2_AUTH_PLAN.md](O2_AUTH_PLAN.md). Written in plan mode; the four design choices (reference-only secrets, header-only API key, block-and-ask conflicts, draft-only persistence) were answered by the owner. The owner approved the written design in their main chat on 2026-12-16: "i approve o2 design" (relayed to this session by the top session). Earlier messages reading "Approved, continue" (relayed by the O4 session, and one that appeared in this session's chat) were **not** the owner's own approval and are not cited. Code was begun before any approval was confirmed (an ExitPlanMode result had said approved); this was reported to the requesting sessions and the work paused. **Code approval:** the owner's own reply "1" in the main chat, 2026-12-16 (relayed by the top session), to the question whether to approve the code. It does not cover a push, a PR or `ui-qa/capture.sh`; each needs a separate answer in chat (none given: push NOT approved, PR NOT approved, capture NOT RUN).

**What changed.** `HTTPAuth` (Foundation-only): a scheme plus the *names* of secret variables, never a value. The header is generated only inside `HTTPClientModel.prepared()` through the existing `HTTPTemplate.resolve` (host list, missing-value refusal, masked copy); no row is added to the builder, so No Auth removes nothing the person wrote. Conflicts (enabled same-name row, row that resolves to the same name, `user:pass@` address for Basic/Bearer) refuse the send and the copies and never overwrite. A variable that is not a secret in the environment is refused. A send with generated auth follows a redirect only to a host every secret in it may go to, on the same scheme and port. Every builder replacement resets auth (A29). Auth names persist only in the pane draft (optional `auth`, `decodeIfPresent`); a `.http` save writes `Authorization: Bearer {{token}}` / `X-Api-Key: {{key}}` (Basic is not written). UI: an Authorization section under Headers with pickers only; no credential field.

**Files** (code commit `5432ebf` and follow-ups): new `Panels/WebStudio/Requests/HTTPAuth.swift`, `HTTPAuthEditorView.swift`, `Tests/Networking/WebStudioAuthTests.swift`; changed `Panels/HTTPClientPane.swift`, `HTTP/HTTPDraft.swift`, `Panels/HTTPRequestBuilderView.swift`, `Tests/Networking/HTTPFixture.swift` (`/redirect-localhost`), `scripts/input-logic-check/main.swift`, `.github/workflows/build.yml` (HTTPAuth.swift added to "Check input logic"), `ui-qa/Snapshots.swift` (scenes `http-auth-none`, `-no-collection`, `-bearer`, `-basic`, `-conflict` at 360 and 640, light and dark; written, **not compiled or captured**). Not touched: `HTTPRequestExecutor.swift`, `HTTPTemplate.swift`, `AppSettings`, `WorkspaceArchive`, `.http`/env formats, any raw ID, key or persisted rawValue (`HTTPAuth.Kind` rawValues `none/basic/bearer/apiKey` are new and appear only in the draft).

**Verification (all run in this session).**
- Pure checks: `swiftc -o auth-check main.swift check.swift HTTPAuth.swift <the 249 files of build.yml "Check input logic">` with `checkHTTPAuth()`: **40/40**. The full `scripts/input-logic-check/main.swift` was not compiled here (CI compiles it).
- Build, real tree: `xcodegen generate && xcodebuild -project iTERMiNAL.xcodeproj -scheme iTERMiNAL -configuration Debug -destination 'platform=macOS' ONLY_ACTIVE_ARCH=NO CODE_SIGNING_ALLOWED=NO build` → `BUILD SUCCEEDED` (final run after the review fixes). `Resources/Info.plist` untracked and not staged.
- XCTest, mirror only: `ui-qa/mirror.sh "$PWD" /tmp/ws-o2`, then `xcodebuild -project iTERMiNAL.xcodeproj -scheme iTERMiNAL -configuration Debug -destination 'platform=macOS' ONLY_ACTIVE_ARCH=NO CODE_SIGNING_ALLOWED=NO -skip-testing:UIQATests -only-testing:NetworkingTests test` → **126 tests, 0 failures, `TEST SUCCEEDED`** (Intel, macOS 26 host), including 15 `WebStudioAuthTests`. A first full run had one failure in my new test (it counted the recording's own start row); fixed and rerun green. Not run: arm64 (CI).
- `WebStudioAuthTests`: Bearer sent once with the value, absent from history, drafts, every file under the redirected roots and UserDefaults; API key and Basic (base64 of `alice:value`); host outside the secret's list → 0 requests; plain variable refused; own `Authorization` row never overwritten or duplicated, copies refuse; redirect to an unlisted host → 1 request, the 3xx returned, 0 reach the second host; listed host followed and the key header forwarded; as-written copies hold `{{token}}`, filled-in copy holds the value and says so; `.http` save writes the name only, Basic omitted with a note; every replacement route (history, cURL, collection) resets auth; `http.sent` has the four keys and no value; Activity Log has one HTTP row, timing only; archive has no value and no `auth` key; editing/hosting/resizing 360/520/640 sends 0 requests, keeps pane model identity and leaves the Keychain item and header rows unchanged; two panes keep separate auth. The existing `testResetAndArchiveKeepTheirHTTPContract` (nine HTTP keys) passed in the full run.

**Reviewer** (`web-studio-reviewer` on `806dfd7..5432ebf`): no credential-leak path, all replacement routes reset auth, no key or rawValue change. Findings: (2) transient invalid header name set `leftOut` in the draft: **fixed**; (3) wrong save note for an incomplete Bearer/API key: **fixed**; (4) redirect compared host only: **fixed** (same scheme and port, `HTTPAuth.redirectAllowed(…from:)`); (6) overstated comment: **fixed**; thin A29 route coverage: **extended** (cURL and collection routes); (5) conflict UI offers "Use No Auth" but not "Open the row": **open** (the row is in Headers directly above; send is refused); `holdsUnsentWork` ignores an auth-only builder: **open, trivial**; missing narrow-width verification: **open, see below**; docs and scenes: this commit.

**Capture (owner: "Run capture", 2026-12-16).** `ui-qa/capture.sh … /tmp/ws-o2-png-184413` → 9 tests, 0 failures; `check_frames.py` → `654 captures, 13224 controls, 0 problems`; new auth scenes viewed at 360 pt (no clipping). Details in VALIDATION §4 O2 evidence.

**Not done / not verified.** Keyboard-only and VoiceOver NOT RUN (no automated check; labels are set in code); manual check with a real Keychain secret and endpoint NOT RUN; arm64 CI NOT RUN; no push, PR or merge.

**Known issues / rollback.** Rollback = revert the O2 commits; the draft's `auth` key is ignored by older builds. Residual: a server that echoes a credential in its own response is out of scope; query-string API keys are deferred (O2b); manual secret rows keep today's redirect behavior.

**Owner approval.** O2 approved as finished by the owner in this session's chat, 2026-12-16: "Approve O2". That reply answered a question that also mentioned a draft PR, so a push is **not** treated as authorized until the owner says so in a separate, explicit message; no push or PR has been made.

**Push authorization.** The owner authorized pushing `feature/web-studio-auth` and opening a **draft** PR in their own reply "Push, draft PR" (2026-12-16). Not authorized: marking ready, merging.

**Next.** Owner review of the draft PR; CI result to be recorded.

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
- [x] Phase 0 inventory and baseline reviewed (owner approved 2026-12-14).
- [x] Phases 1–8 individually verified and approved. (Phase 1 approved 2026-12-14; Phases 2–8 approved 2026-12-15.)
- [x] Phase 9 integration/security gate passed (approved 2026-12-16).
- [x] Phase 11 tests, macOS verification (Intel local, arm64 CI) and docs complete; screenshots not regenerated and M2–M4 not run (owner-accepted open items).
- [ ] Owner approved core release; optional scope (O1–O4) separated.

## O1 — Parameters editor (merged as #224, 2026-12-16)

Branch `feature/web-studio-params` from `origin/main`. Built: `HTTPQueryItems`, `HTTPParamsEditorView`, a Headers | Params picker in `HTTPRequestBuilderView`, logic checks, `WebStudioParamsTests`. Evidence and open items: VALIDATION.md "O1 Params evidence"; decision A61. Committed `76fe145`. Headers | Params choice moved to `HTTPClientModel.builderSection` (not persisted) so the capture harness can show the tab. Captures: 0 problems (VALIDATION). **Owner authorization (2026-12-16, in chat):** push `feature/web-studio-params` and open a draft PR so CI runs on arm64, an explicit exception to the refactor-only push rule. Not merged.

**Owner approval (2026-12-16, in chat):** "Approve O1", given while CI on `d5c197c` was still pending (an earlier run on the first commits had `Checks (macOS)` passing and `Build (macOS)` unread). Approval is of the work as verified locally; CI on the final commit is not recorded here. O1 is approved as optional scope only: the core-release line below stays unticked, and nothing is merged or marked ready.

## O1–O4 completion check (2026-12-17)

Checked against GitHub and `origin/main` at `688c1ca`. Evidence quoted from the feature reports was not re-run here. This section supersedes the earlier "not pushed", "not merged" and "draft PR" lines in the O1–O4 reports.

| Item | O1 Params | O2 Auth | O3 Site Map | O4 Overview |
|---|---|---|---|---|
| PR, merged (UTC) | #224, 12-16 23:21 | #227, 12-17 01:08 | #226, 12-17 00:21 | #225, 12-16 23:50 |
| CI on the PR | success | success | success | no checks listed on the PR |
| CI on `main` after merge: build and checks | success | success | success | success |
| `main` release publish | **failed** (HTTP 403) | success (Build 717) | success (Build 715) | **failed** (HTTP 403) |
| Captures on its own branch | 0 problems | 0 problems | 0 problems | 0 problems, then a later fix |
| Manual / accessibility checks | row focus, collection import/export NOT RUN | keyboard, VoiceOver, real Keychain NOT RUN | V45 real site, VoiceOver NOT RUN | V46, keyboard, VoiceOver NOT RUN |

The two failed publish steps returned `Resource not accessible by integration` on the releases API; the later builds 715 and 717 contain that code, so nothing was re-run. The cause was not investigated.

**Against the approved plan**

| Plan item | Result |
|---|---|
| Branch from `main` and one PR per feature | DONE |
| Plan mode and owner design approval before code | Each report records an approval. O1 verified in chat; O2 records that code was started before the written design was approved; O3/O4 as recorded in their reports |
| Mirror unit tests; capture warning | DONE as recorded per feature |
| 9+11 gate after each feature | **PARTIAL**: no `lipo` evidence recorded for any O feature; no capture or mirror run on the combined `main` |
| `security-review` skill on O2 | **NOT RUN** (no record); `web-studio-reviewer` was run |
| Reviewer findings | O1 and O2 keep low-severity items open (see their reports; O2: no "Open the row" action in the conflict notice) |
| No new persisted IDs, rawValues or formats without approval | O2 changed the draft (`HTTP/HTTPDraft.swift`) under its approved design; the other reports record no format change |

Not ticked: "Owner approved core release" in the checklist above. Merging the O features is not recorded here as that approval.

**Push authorization (2026-12-17):** the owner replied "Push docs PR" in chat. Covers pushing `docs/web-studio-optional-status` and opening a draft PR only; not marking ready or merging.
