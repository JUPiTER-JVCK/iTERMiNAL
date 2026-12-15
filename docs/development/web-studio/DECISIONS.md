# Web Studio — architecture and design decision log

**Status:** proposed decisions from design/dependency review, not evidence of implementation or owner approval. Verify at HEAD. Record alternatives, reason, affected tests and actual owner approval for each material decision. Preserve the original design intent without unnecessary rewrites.

| ID | Proposed decision | Rationale / alternatives | Scope / verification | Status |
|---|---|---|---|---|
| A01 | Web Studio display name; Requests, Site Explorer, Network primary destinations. | Reflect broader capabilities; alternative HTTP Client or Web Toolkit. | Phases 1–2; V01,V06 | Proposed |
| A02 | Preserve all raw HTTP pane, shortcut, API, preference and storage IDs. | Avoid destructive migrations; presentation rename only. | Phases 0–11; V01–04,V30,V38 | Required compatibility constraint |
| A03 | Reuse recent `HTTPClientLayout`, `PanelFit`, drawer and library state. | Existing responsive behavior was added after original review; no old fixed-layout rewrite. | Phases 4,8; V35 | Proposed |
| A04 | Typed pane-owned selection/routing, one source of truth. | View-local selection may reset; avoid duplicate mutable state or global current pane. | Phase 2; V02,V07,V34 | Proposed |
| A05 | Canonical HTTP connection view in Requests; Host Lookup independent. | Remove Endpoint toggle/duplicate view; retain contextual routes. | Phases 3,5; V20,V22 | Proposed |
| A06 | Flat grouped Network navigator; Network Alerts in Settings. | Independent tools are not representations; health is preference, not health score. | Phase 3; V24–28 | Approved via A25 (Settings → Connections), 2026-12-14 |
| A07 | Library contains three distinct lists; retain stored `cache`. | Browser visits are refetchable log, not response cache; avoid storage migration. | Phase 4; V04,V09,V14 | Proposed |
| A08 | Dedicated response Headers; keep duplicate sequence. | Headers are a representation of same response; preserve lossless data. | Phase 5; V17–21 | Proposed |
| A09 | Extraction grouped by applicable content; preserve existing model identity. | Dynamic counts, no endless chip strip; assistant workspace resolution depends on identity. | Phase 6; V29,V31 | Proposed |
| A10 | Move crawl presentation and lifecycle to Site Explorer; one crawler. | Existing response attachment resets crawler; a new response should not silently retarget or terminate active/completed crawl. Alternative: preserve current reset policy until owner approves. | Phase 7; V32–33 | Direction approved by owner 2026-12-14 (Q6); final sign-off required at Phase 7 gate |
| A11 | Immutable in-memory crawl seed; explicit source on results. | Confirmation must match the page originally proposed; no persistence. | Phase 7; V32–33 | Proposed |
| A12 | Preserve Copy as Code label for clipboard action. | Earlier design suggested Generate Code; latter is misleading unless preview/generation workflow added. | Phase 4; V10 | Proposed refinement |
| A13 | Core release validation before optional feature expansion. | Phase 10 is optional despite numbering; prevents combining new features with refactor. | Phases 9,11 then O1–O4 (A22); V40–46 | Proposed ordering |
| A14 | Standard/focus and existing compact stack first; advanced side-by-side/inspector conditional. | Avoid overloading narrow panes or duplicating connection inspector. | Phase 8; V35–36 | Proposed; additional modes require approval |
| A15 | No raw response/secret/task persistence for route restoration. | Navigation preferences are not domain data; preserve archive/privacy boundary. | Phases 2,9; V11,V38 | Required safety constraint |
| A16 | Keep existing screenshot IDs. | Preserve published README/docs links while scenes change. | Phase 11; V39 | Proposed |
| A17 | Use repository-native CI and real macOS verification. | Static audit cannot establish SwiftUI runtime behavior or architecture compatibility. | All; V40–41 | Required verification constraint |
| A18 | Merge `fix/http-unsent-work` (`29ce68d`) to `main` as its own PR before Phase 0; base `refactor/web-studio` on the result. | Alternative: rebase it into Web Studio Phase 2 (mixes a behavior fix into a refactor) or defer (Phase 2 routing then lands on top of a pending behavior change). | P1; D33; V47 | Approved by owner 2026-12-14 (Q1) |
| A19 | One rule for all builder-replacing routes: ask before replacing unsent work (History, Collections, Browser Visits, `.http` open, Browser network entry, Import cURL, console Load into Builder, extraction Load). Implemented once in the Phase 2 route model. | The branch covers only three list routes plus file open; the other four replace silently. Alternative: keep the branch's scope. | Phase 2; V47 | Approved by owner 2026-12-14 (Q3) |
| A20 | Local XCTest and UI checks only through `ui-qa/mirror.sh` in `/tmp`; `ui-qa` captures plus `check_frames.py` are the visual/interaction gate. | Real-tree `xcodebuild test` writes the owner's real preferences, history and Keychain. | All; D34–D35; V40, V48 | Required safety constraint |
| A21 | Keep published screenshot filenames (`extract-crawl*`, `extract-ask*`, etc.) after crawl moves to Site Explorer; update scenes, captions and alt text. | Renaming breaks README/external links for no user benefit. Alternative: add new IDs and keep old ones as duplicates. | Phases 7, 11; D40; V39 | Approved by owner 2026-12-14 (Q5) |
| A22 | Optional Phase 10 renamed O1 Params, O2 Auth, O3 Site Map, O4 Network Overview; runs only after Phase 11 and approval. | Numbered-out-of-order phases are easy for agents to mis-sequence. Content of spec §14 unchanged. | O1–O4; V43–46 | Proposed ordering clarification |
| A23 | Display-only renames go through `title` properties; enum `rawValue`s stay unless Phase 0 proves no consumer. Network observation `start()` stays on the Network shell. | Several labels are raw values (D38); moving `start()` changes recording behavior (D39). | Phases 1, 3, 7; V24–25 | Proposed. **E08 resolved in Phase 0 (2026-12-14):** label enums `LocalNetworkSnapshot`, `Reading.Status`, `NetworkInspectorView.Section`, `NetworkInfrastructureView.Section`, `CrawlList`, `SettingsSection(.Group)`, `TextMode`, `OutputChoice`, `QueryLanguage`, `HTTPResponseComparison.Side`, `ConnectionDetails.Phase`, `HTTPPaneMode`, `HTTPResponseTab` have no persisted/exported/API rawValue consumer → rename via `title` only (safe). **Not safe** to change rawValue: `SidePanel`, `RailItem` (state, pins, dock), `GeoProvider` (`ipLookupProviderTag`), `AssetNaming.Kind` (exported cells, logic check :4385). `ExtractSection.title` is part of the suggested export filename (D60); ui-qa presses the label "This Mac" (D50). Evidence: DEPENDENCIES §1a |
| A24 | Draft PR on `refactor/web-studio` for CI evidence (arm64 XCTest, universal build); never merge from an agent. | Only source of Apple Silicon runtime evidence (owner's Mac is Intel). | Phases 9, 11; V40–41 | Approved by owner 2026-12-14 (Q4): push branch + draft PR; never merge |
| A25 | Network Alerts canonical control in Settings → Connections (resolves A06 "exact Settings subpage TBD"). | Connections covers tunnels and "machines on your network"; alternative Settings → Web Studio (HTTP). | Phase 3; V28 | Approved by owner 2026-12-14 (Q2) |
| A26 | Pre-existing defects found in Phase 0 are recorded, not fixed, in Phase 0 (no source changes). Split approved by the owner: **D55** is fixed first as its own small PR to `main` — the Ask sheet's button label and sheet copy are changed to match what actually happens (pressing the button sends to the AI provider); **no flow change**. **D54** (stale crawl/Ask/download consent) stays in Phase 6/7, fixed via the captured, immutable crawl seed (A11). D41/D42/D45 replace-confirmation gaps → Phase 2 (A19 scope). D44, D59, D64 → owner decision at Phase 9. | Fixing behavior inside the baseline phase would invalidate the baseline. D55 is a wording mismatch on an AI-consent surface, small and separable, so it lands on `main` before the refactor (like A18). | D55 PR to `main`; Phases 2, 6, 7, 9; V31, V32, V47 | Approved by owner 2026-12-14 (Phase 0 review): D55 own PR (label + copy only), D54 in Phase 6/7 |
| A27 | Compatibility fixtures live in `Tests/Networking/Fixtures/WebStudio/` (synthetic, `ws-` prefix, bundled as `NetworkingTests` resources by XcodeGen) and are exercised by `Tests/Networking/WebStudioFixtureTests.swift`, which redirects `HTTPHistoryStore`/`HTTPDraftStore.rootDirectory` to a temp folder. | Keeps fixtures beside the existing networking tests; no new target. Alternative: a separate test target (more project.yml churn). | Phase 0; V01–V04, V06, V10, V11, V30, V38 | Proposed (Phase 0) |

## Decision entry template

- ID / title:
- Date / phase / HEAD:
- Problem and context:
- Options considered:
- Chosen approach and reason:
- Compatibility / security / user-visible consequences:
- Tests and rollback:
- Status: Proposed / Approved / Rejected / Superseded
- Owner approval / evidence:

If a decision changes the specification, update IMPLEMENTATION_PLAN.md and corresponding dependency/test rows, then cross-reference the decision. Do not silently override an owner decision. Record any additional decisions not explicitly provided by the user, including changes in phase scope or release order.
