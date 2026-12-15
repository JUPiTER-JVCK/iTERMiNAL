# Web Studio — validation matrix and release evidence

**Status:** Phase 0 baseline recorded 2026-12-14 (§4). Matrix rows below are still NOT RUN unless the evidence log says otherwise. This file specifies tests; results live in §4. Run against checked-out HEAD; record baseline and post-phase evidence. Use synthetic credentials and isolated temporary storage, local fixtures, fake provider services and deterministic network data. Do not run tests against users' actual infrastructure or services. See [DEPENDENCIES.md](DEPENDENCIES.md) for D-identifiers.

## 1. Test matrix

For each row implement/extend automated coverage where feasible, plus manual visual/OS validation where automation cannot establish behavior. Use PASS, FAIL, NOT RUN, BLOCKED or N/A (with reason). Required security/data-loss checks cannot be waived merely to ship. All rows begin NOT RUN.

| ID | Scenario and setup | Expected result | Gate |
|---|---|---|---|
| V01 | Load synthetic old snapshot, old dock/pin/order and old settings section IDs after rename. | Legacy `.http` decodes; Web Studio display; layout/pins unchanged. | 1,9 |
| V02 | Two split HTTP panes plus shared panel; distinct UUIDs and history/draft markers; switch modes, dock/pop-out, restart. | IDs stable, histories isolated, drafts recovered per baseline; fixed panel ID retained. | 2,8,9 |
| V03 | Prune orphaned temporary history/draft stores with two live scopes, fixed side panel and one true orphan. | Only intended orphan removed; no real user storage accessed. | 0,9 |
| V04 | Legacy `httpSidebarContent` values, placement and width defaults; unknown value; relaunch. | Existing preferences honored, safe fallback, no unexpected reset. | 4,9 |
| V05 | Toggle/split/dock/undock/pop-out/bring back while editing a request. | Correct host and same model; no loss or send. | 1,8 |
| V06 | Menu/rail/palette display, old search aliases, customized shortcut override. | New labels, same action IDs; old alias works if implemented; no duplicate visible commands. | 1,9 |
| V07 | Local HTTP fixture; enter URL, edit headers, switch view, resize, restore. | Zero HTTP requests until explicit Send; then exactly one request (controlled nonredirect URL). | 2,4,5,8 |
| V08 | Delayed fixture; explicit Send, Cancel, restart, failure and response completion while another mode visible. | Existing cancellation and state semantics; no duplicate/stale completion or surprise send. | 4,5 |
| V09 | Open valid/empty/invalid `.http` file from each actual entry point, all primary modes, panel hidden/narrow. | Requests selected, collection revealed once, valid first request loaded only, clear absent/error state; zero sends. | 2,4 |
| V10 | Named collection load/save/save-as/delete; custom methods, body file, chain responses, Postman imports, disabled headers, env placeholders, cURL and code export. | Same file/spec semantics and confirmations, no implicit requests; no lossy format changes. | 4,9 |
| V11 | Synthetic token/cookie/credential-bearing URL, environment host match/mismatch, draft/history/archives and copy resolved values. | Existing redaction, Keychain, host restrictions and disclosure; no new plaintext persistence/leakage. | 4,9 |
| V12 | GET/bodyless, POST, custom method, long URL, disabled header and JSON body; save/reopen/send. | Same request prep and body policy; method and content-type controls work. | 4 |
| V13 | Browser captured entry → Web Studio from Requests, Network, Explorer and hidden panel. | Shared panel loads same spec, correct route; zero replays until explicit Send. | 2,9 |
| V14 | Browser Visit with cookies off/on; fixture counts and header capture; clear visit list. | Only explicit refetch; cookie opt-in honored; browser pages/cookies unchanged by clearing list. | 4,9 |
| V15 | Console commands, path map, history, Load into Builder, Tab/Up/Down/Escape, switch away during delayed focus. | Existing semantics/history/events, no hidden keyboard context, no send from load. | 7,9 |
| V16 | Extract row Open in Browser, Load, explicit Fetch from each relevant result including crawl. | Correct owner and exact explicit side effect; no automatic replay from Load. | 6,7 |
| V17 | Response with repeated headers, long values, empty values, no headers and search no-match. | Duplicate sequence retained, correct count, search/copy and empty states. | 5 |
| V18 | JSON/text, large truncated render, binary and image with decode disabled/enabled; save original; Find/wrap. | No silent truncation of saved body or new decoding; same format/render policy. | 5 |
| V19 | Eligible JSON/YAML/TOML/JSONL → Data; oversized/unsupported data, binary → #HEX. | Correct original content/type and eligibility; no hidden save/fetch. | 5,9 |
| V20 | Redirects, incomplete timing, TLS trust, cert fingerprints/PEM/DER/PKCS12, security headers, IP handoff. | Recorded metrics/trust accurate, unknown not fabricated, correct exports and owner route. | 3,5 |
| V21 | Compare two existing response snapshots, change tabs/response, duplicate headers and timing. | Snapshots independent, existing comparison semantics, zero refetch. | 5 |
| V22 | Host lookup, DNS baseline and IP Calculator with known fake result; last connection absent/present. | Correct address input and canonical route; no automatic lookup, no loss of response. | 3 |
| V23 | Private/local/reserved IP and configured remote/local provider using fake services; cache/clear. | Existing restrictions; forbidden addresses never sent, provider/source clear. | 3,9 |
| V24 | Interfaces/routes/ARP/NDP/sockets, stale/partial/denied/unavailable snapshots; repeated navigation. | Correct read-only source/status and explicit Refresh; no unexpected polling or refresh. | 3 |
| V25 | Record on/off, network observation, HTTP success/failure, >100 observations, clear and switch destinations. | Correct gaps/cap/order/scope, no duplicate subscription, recording policy unchanged. | 3 |
| V26 | Assets with missing/stale data, selected SSH host, explicit SSH test, on-demand and saved tunnels. | Correct status, explicit test/start, navigation doesn't stop running shared tunnel; settings link works. | 3,9 |
| V27 | Fake Proxmox inventory: no host, partial/stale/denied, explicit refresh. | Existing source/status and selected host preserved; no refresh on view appearance. | 3 |
| V28 | Move Network Alerts toggle to Settings; legacy preference on/off, sleep/wake/deduplication fixture. | Same preference and NetworkHealth lifecycle; one canonical control and correct link. | 3,9 |
| V29 | HTML/JSON/XML/CSV and supported binary/text extraction; multiple record sets, zero results, query, filter, row export/download/previews. | Available sections only; stable selection and associated values; limits/consent unchanged. | 6 |
| V30 | Local API split kind, describe/list IDs, subscribe to `http.sent`, controlled send/failure/explorer and load/navigation. | Same kind/payload/event behavior, redacted URL, correct pane scope; no navigation events. | 1,2,9 |
| V31 | Two workspaces/fake providers and shared panel; AI proposal, navigation, response change, confirm/cancel. | Same extraction identity, correct workspace/provider/source; no transmission without consent. | 6,9 |
| V32 | Crawl proposal from A; new response B before confirmation; same/different host while active/completed, switch to Network. | Confirmed immutable seed or explicit invalidation; one active crawler; original scope and results retained per approved policy. | 7 |
| V33 | Crawl robots/redirect/limits/delay/cancel, repeated confirm, Stop/Clear/New Crawl, close pane vs hide, relaunch. | Existing restrictions, no duplicate/orphan task or stale publish; no restart; result actions still work. | 7 |
| V34 | Keyboard-only, panel shortcut overrides, Return/Cmd-Return, Cmd-S, Cmd-F, Tab/Esc, multiple hosts and drawers. | Hidden Request doesn't send or steal Save; correct focus, console release, return to drawer opener. | 2,8,9 |
| V35 | Width/height boundaries and min/max supported dimensions, long labels, compact/expanded library/extraction/network. | Existing PanelFit behavior, no clipping/inaccessible essential controls, stable data/resize state. | 4,5,8 |
| V36 | Light/dark themes, increased text/contrast settings where supported, reduced motion, VoiceOver. | Selected/disabled/status states accessible; contrast and motion appropriate; no color-only security claims. | 8,11 |
| V37 | Existing HTTP/IP/crawl/download/preview settings, default reset, timeout/size error links and connection settings route. | Existing defaults/keys preserved, correct navigation, no automatic retry. | 1,3,5,9 |
| V38 | Old archive import/export, settings subset, multiple pane histories and synthetic credentials. | Legacy schema compatible; excluded history/body/secrets not newly exported; archive coverage unchanged. | 9 |
| V39 | Screenshot scenes, old image IDs/links, deterministic fixture states at compact/expanded sizes. | Scenes run, images show intended state, docs links valid; no real secrets. | 11 |
| V40 | XcodeGen, app build, existing Networking/Evidence tests, pure input-logic-check, local API checks and CI. | Required suites pass; baseline failures separately documented; exact commands/logs recorded. | All,11 |
| V41 | Inspect produced binary architectures; run relevant macOS smoke tests on Intel and Apple Silicon as available/required. | x86_64 and arm64 build support; runtime results recorded separately; no claim without evidence. | 11 |
| V42 | Review final diff, dependencies, migrations, docs, rollback and old fixture restoration after rollback. | No unrelated scope, accidental raw ID/key changes, credential leakage or destructive migration. | 11 |
| V43 | Optional Params: duplicates, absent vs empty, percent encoding, fragment, variables, raw edit, import/export. | Equivalent prepared request and stable URL; no unintended normalization or send. | O1 if approved |
| V44 | Optional Auth: all approved schemes, conflict with user-authored headers, redirects/hosts, draft/archive/copy/redaction. | No silent override or secret persistence; existing host restrictions; no send on editor change. | O2 if approved |
| V45 | Optional Site Map: console/tree synchronization, unknown paths, root/origin change, Load vs explicit action. | Same discovered path data, no server-filesystem claim, no implicit network operation. | O3 if approved |
| V46 | Optional Network Overview: no observations, stale data, active tunnel, offline state. | Only existing observations, explicit links, no new polling/scanning. | O4 if approved |
| V47 | Builder holds unsent edits; load from History, Collection, Browser Visit, `.http` file open, Browser network entry, Import cURL, console Load into Builder, extraction Load — from every primary mode and with the panel hidden. | Each route asks per A19 before replacing; Cancel leaves URL, note and `collectionID` unchanged; confirm loads exactly once; zero sends except confirmed "Replace and Fetch" (exactly one). Dialog appears in the owning pane, never a different one. | P,2,4,9 |
| V48 | `ui-qa/capture.sh` on the branch mirror at the Phase 8 size grid, light/dark, all three hosts. | `check_frames.py`: 0 clipped, overlapping or unnamed controls; `testResizeKeepsState`, `testKeyboardAndShortPane`, `testRequestIntent` pass; PNGs stored with SHA and size. | 3–8,11 |
| V49 | `input-logic-check` rail menu / `PanelOrder` checks after rename; legacy pinned rail and dock order. | Assertion updated to the new alphabetical order; pins and dock order unchanged; old palette names still match via `searchAliases`. | 1 |

## 2. Existing harnesses to inspect and extend

- `Tests/Networking/NetworkingTests.swift`: existing loopback redirect/comparison, browser visit fetch, duplicate headers/timing, inventory, local snapshots, port reference, network health and SSH lifecycle tests.
- `Tests/Networking/HTTPFixture.swift`, `SSHFixture.swift`, `AssistantPolicyTests.swift`: reuse appropriate fixtures and policy tests.
- `Tests/Evidence/`: data preservation/read-only regression for shared Bytes changes.
- `scripts/input-logic-check/main.swift`: existing HTTP request tools/history/cURL/editor catalog/draft and `checkPanelFit` checks. Preserve pure Swift/Foundation suitability and update explicit source list in build workflow if necessary.
- `scripts/local-api-check/`: inspect actual commands/schema coverage; extend HTTP compatibility cases as needed.
- `ui-qa/` (rev 2): `mirror.sh` copies the tree to `/tmp` under a disposable bundle ID, Keychain service and data folder; `capture.sh` builds it and runs `UIQATests` (`Snapshots.swift`) against `fixture.py` on 127.0.0.1:8799; `check_frames.py` flags clipped, overlapping or unnamed controls. **Run all local XCTest through the mirror** — the app's tests execute inside the app, and a real-tree `xcodebuild test` would touch the owner's own preferences, history and Keychain. CI (`macos-26`) runs XCTest on a fresh runner and provides the Apple Silicon runtime evidence; the owner's Mac (Intel) provides Intel runtime evidence.
- `project.yml`, `.github/workflows/build.yml`, `.github/workflows/screenshots.yml`: use actual XcodeGen, scheme, dependency and signing setup. Build and test on configured macOS. Do not infer a test ran simply from a green unrelated job.

## 3. Visual verification matrix

Capture evidence for each core destination in compact and expanded presentations, plus relevant short-height states. Test host min/max dimensions, resize across current `PanelFit` boundaries, split/dock/pop-out and keyboard focus. Candidate widths: 280, 360, 600/601, 900, 1200, 1400 points when supported; log real bounds, not guessed breakpoints. Use long URL/header/file labels, bodyless and JSON body requests, pending and failed requests, large responses, many dynamic extraction sections, active/stopped crawl, local permission/stale states and active/stopped tunnels. Test light/dark and reduced motion. Check content stays readable, primary action reachable, drawer closes and restores focus, no horizontal navigation overload, and selection/context remains coherent. Store screenshot links or relative paths with SHA and host dimensions; do not store screenshots containing user data.

## 4. Evidence log (append per run)

| Date / SHA | Phase | Test IDs / exact command | Environment / host / architecture | Result | Evidence link / error / follow-up |
|---|---|---|---|---|---|
| 2026-12-14 / `7a99cb5` (app = `a796d60`) | 0 | V40 build: `xcodegen generate && xcodebuild -project iTERMiNAL.xcodeproj -scheme iTERMiNAL -configuration Debug -destination 'platform=macOS' -derivedDataPath $OUT/real-build -skipPackagePluginValidation -skipMacroValidation ONLY_ACTIVE_ARCH=NO CODE_SIGNING_ALLOWED=NO build` | Real tree; macOS 26.7.3 (25G342), Xcode 26.5 (17F42), XcodeGen 2.49.0, Swift 6.3.2, Intel `x86_64` | BUILD PASS | `** BUILD SUCCEEDED **`; `lipo -archs` → `x86_64 arm64`; 18 warnings (16 SecKeychain/kSecUseAuthenticationUI deprecations, 2 Sendable captures), none new |
| 2026-12-14 / `7a99cb5` | 0 | V40 logic: "Check input logic" run block extracted unchanged from `.github/workflows/build.yml` (245 `Sources/` files + 2 harness files), run with `RUNNER_TEMP=$OUT` | Real tree, Intel | PASS | `41746/41746 checks passed` (same count as Phase P baseline) |
| 2026-12-14 / `7a99cb5` + Phase 0 fixtures | 0 | V40 unit, V01–V04, V06, V10, V11, V30, V38 (fixture subset): `ui-qa/mirror.sh "$PWD" /tmp/ws-base`, then in `/tmp/ws-base`: `xcodebuild -project iTERMiNAL.xcodeproj -scheme iTERMiNAL -configuration Debug -destination platform=macOS -derivedDataPath $OUT/mirror-build -clonedSourcePackagesDirPath $OUT/real-build/SourcePackages -resultBundlePath $OUT/ws0-unit-4.xcresult -parallel-testing-enabled NO -skipPackagePluginValidation -skipMacroValidation -skip-testing:UIQATests test` | Mirror (`com.jupiterjvck.iterminal.uiqa`), Intel | RUNTIME PASS | `** TEST SUCCEEDED **`: 50 run, 50 passed, 0 failed. EvidenceTests bundle 22 (DataPreservation 4, EvidenceSummary 4, Evidence 14); NetworkingTests bundle 28 (AssistantPolicy 11, Networking 11, WebStudioFixture 6 — new). Two earlier runs in this session failed on the new test only (fileprivate decoder; fixture used a guessed mask format instead of `[redacted]`), fixed in the test/fixture; no baseline test failed in any run |
| 2026-12-14 / `7a99cb5` + fixtures | 0 | V48 baseline (owner warned and approved 2026-12-14): `ui-qa/capture.sh "$PWD" /tmp/ws-base-ui $OUT/ui-build $OUT/shots $OUT/capture.log`, then `python3 -I ui-qa/check_frames.py $OUT/shots` | Mirror, Intel, light + dark, 58 distinct pixel sizes (112×1240 … 2224×1300) | RUNTIME PASS | UIQATests 9/9 passed (`testCapture`, `testFilesListHoldsStill`, `testKeyboardAndShortPane`, `testPaletteRunsTheMarkedRow`, `testRequestIntent`, `testResizeKeepsState`, `testTabsAndPanels`, `testThemes`, `testUnsentWork`), 212.9 s. `check_frames.py`: 202 captures, 3616 controls, **0 problems** (71 sub-20-pt controls listed, informational). 204 PNGs (24 MB) not committed; SHA-256 manifest in [evidence/phase0-ui-qa-shots.sha256](evidence/phase0-ui-qa-shots.sha256), filenames carry pane-WxH-theme |
| 2026-12-14 | 0 | V41 arm64 runtime, CI on draft PR | — | NOT RUN | Pending push of this phase to `refactor/web-studio` (A24); CI link to be recorded |

For each manual test record setup, inputs, steps, expected and actual, screenshots and outcome. For request-count tests use local fixture counters, not assumptions about view code. For security tests inspect test output/storage with synthetic secrets; record sanitized outcomes only. For failures record whether reproduced on baseline, fix commit and rerun. For unexecuted tests record blocker and owner decision. Distinguish `BUILD PASS` from `RUNTIME PASS` and universal binary from testing on both hardware architectures.

## 5. Release gate

- [ ] All required V01–V42 and V47–V49 accounted for; critical/high and security/data-loss checks pass.
- [ ] Phase reports and baseline/current SHA are present; no hidden failures or unverified claims.
- [ ] macOS app builds; required test suites and CI checks pass; architecture/runtime evidence recorded.
- [ ] All current features reachable, adaptive layouts/accessibility visually verified; no hidden sends.
- [ ] Compatibility fixture, API event contract, history/draft/pruning and archives verified.
- [ ] No regression in credential, provider, browser cookie, AI consent, crawl or remote service behavior.
- [ ] Documentation and screenshot links checked; optional features explicitly deferred or independently verified.
- [ ] Owner approval recorded before merge/release. Security/data-loss failures are not waived to ship.
