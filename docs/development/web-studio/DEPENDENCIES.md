# Web Studio — dependency and compatibility register

**Status:** Phase 0 verified at HEAD on 2026-12-14 (branch `refactor/web-studio`, `7a99cb5`; app code identical to `main@a796d60`, `git diff a796d60 HEAD -- Sources Tests` empty before Phase 0). D01–D40 verified or corrected in §1a with current file:line; D41–D65 added. Original audit text below is kept for history; where it disagrees with §1a, §1a wins.  
**Phase 1 (2026-12-14):** D05, D06, D36, D37 applied — display via `RailItem.http.title` ("Web Studio"); IDs, raw keys, pins and dock order unchanged; rail-order assertion updated; legacy names via existing `searchAliases` plus hidden Settings/Shortcuts search words (DECISIONS A28). D50 (`press: "This Mac"`) untouched until Phase 3.  
**Baseline:** [`4c5d393`](https://github.com/JUPiTER-JVCK/iTERMiNAL/commit/4c5d3930f6f967fd8e60820105deab0145f4c12c). Paths relative to `Sources/iTERMiNAL/` unless stated otherwise. A risk is not a confirmed defect. The line/symbol references below are starting points, not a complete call graph. See [IMPLEMENTATION_PLAN.md](IMPLEMENTATION_PLAN.md) and [VALIDATION.md](VALIDATION.md).

## 1. Confirmed relationships and required checks

| ID | Baseline source / symbol | Dependency and regression risk | Required mitigation | Phase / validation |
|---|---|---|---|---|
| D01 | [Workspace/WorkspaceModels.swift](https://github.com/JUPiTER-JVCK/iTERMiNAL/blob/4c5d3930f6f967fd8e60820105deab0145f4c12c/Sources/iTERMiNAL/Workspace/WorkspaceModels.swift#L258-L313) | `.http(url:historyID:)` snapshot restores HTTPClientModel with history ID. Rename or recreate → loss of restoration. | Preserve enum, coding shape, ID, URL/draft precedence. | 0,1,9 / V01–03 |
| D02 | [Workspace/WorkspaceStore.swift](https://github.com/JUPiTER-JVCK/iTERMiNAL/blob/4c5d3930f6f967fd8e60820105deab0145f4c12c/Sources/iTERMiNAL/Workspace/WorkspaceStore.swift#L1114-L1119) | Pruning uses live pane IDs and side-panel fixed UUID to remove orphaned history/drafts. | Reuse model; test isolated stores. | 0,2,9 / V02–04 |
| D03 | `WorkspaceStore.panelHTTPClient`, `allHTTPClients`, `httpClient(withIdentifier:)` | Shared panel vs independent split panes and API addressing. | Correct target and identity; never allocate on navigation. | 2,8,9 / V02,V05,V30 |
| D04 | `Workspace/PaneTreeView.swift`, `DockRegionView.swift`, `PoppedPanes.swift` | Same HTTP pane view used in split/dock/pop-out. Pop-out title hardcoded. | Preserve host integration, reuse model; rename display title only. | 1,8 / V05,V35 |
| D05 | `Chrome/RailModel.swift`, `WorkspaceStore.SidePanel`, panel/dock order, rail pins | `.http` identity drives title/icon/shortcut/dock sizing. | Display via RailItem; preserve raw keys/order. | 1,9 / V01,V05,V06 |
| D06 | `Chrome/CommandPalette.swift`, `App/iTERMiNALApp.swift`, `Chrome/ShortcutCatalog.swift`, `ShortcutOverrides.swift` | `panel.http`, `split.http`, send/save/history/console shortcuts; menu and palette labels. | Preserve IDs and custom overrides, update labels/aliases. | 1,2,9 / V06,V34 |
| D07 | [Panels/HTTPClientLayout.swift](https://github.com/JUPiTER-JVCK/iTERMiNAL/blob/4c5d3930f6f967fd8e60820105deab0145f4c12c/Sources/iTERMiNAL/Panels/HTTPClientLayout.swift), `Input/PanelFit.swift` | Existing adaptive stack, summary, drawer, library state, response height switch. | Extend existing layout; cover new `.headers`; no fixed old split. | 4,5,8 / V35,V36 |
| D08 | `HTTPClientPane.swift`, `HTTPCollectionsViews.swift` | `httpSidebarContent`, `httpHistoryPlacement`, `httpLibraryWidth`; library reveal/focus. | Preserve key values and default/fallback behavior. | 2,4 / V04,V09,V35 |
| D09 | [WorkspaceStore.openHTTPFile(at:)](https://github.com/JUPiTER-JVCK/iTERMiNAL/blob/4c5d3930f6f967fd8e60820105deab0145f4c12c/Sources/iTERMiNAL/Workspace/WorkspaceStore.swift#L1487-L1504) | Sets collection/placement defaults, opens panel, sets `libraryRevealPending`, loads first valid request. Empty file routing edge case. | Route Requests before reveal; preserve collections and no-send. | 2,4,9 / V09 |
| D10 | `HTTPCollections.swift`, `HTTPCollectionsViews.swift`, `HTTPPostmanImportViews.swift`, `HTTP/HTTPFile.swift`, `HTTPTemplate.swift`, `HTTPEnvironmentFile.swift`, `PostmanImport.swift` | Collection file editing, env variables, chaining, body file references, Keychain/host restrictions. | Reuse model/parser; preserve format and secret restrictions. | 4,9 / V10,V11 |
| D11 | `HTTPHistoryStore.swift`, `HTTP/HTTPDraft.swift`, `HTTPRedaction.swift`, `HTTPClientPane.swift` | History/draft storage scoped by UUID; redaction and disabled credential headers on reload. | Preserve storage and redaction; no new persistence. | 0,4,9 / V02–04,V11 |
| D12 | `HTTPRequestBuilderView.swift`, `HTTPClientPane.swift`, `HTTPRequestExecutor.swift`, `HTTP/HTTPRequestTools.swift`, `HTTPMessage.swift`, `CurlImport.swift`, `HTTPCodeExport.swift` | Method, enabled headers, JSON/body, template prep, cancellation, import/copy behavior. | Preserve request spec and execution; test local fixtures. | 4,5 / V07,V08,V10,V12 |
| D13 | [Panels/BrowserNetworkLog.swift](https://github.com/JUPiTER-JVCK/iTERMiNAL/blob/4c5d3930f6f967fd8e60820105deab0145f4c12c/Sources/iTERMiNAL/Panels/BrowserNetworkLog.swift#L73-L77), `BrowserNetworkView.swift` | `NetworkEntryActions.sendToHTTPClient` loads shared panel entry, then opens `.http`. | Route Requests; no automatic replay. | 1,2,9 / V13 |
| D14 | `BrowserPane.swift`, `BrowserVisitLog.swift`, `HTTPCacheListView.swift`, `HTTPClientPane.loadBrowserVisit` | Browser visit list and explicit cookie selection/fetch. | Preserve separate browser state, explicit one-fetch, list clearing scope. | 4,9 / V14 |
| D15 | [HTTPClientPane.swift callbacks](https://github.com/JUPiTER-JVCK/iTERMiNAL/blob/4c5d3930f6f967fd8e60820105deab0145f4c12c/Sources/iTERMiNAL/Panels/HTTPClientPane.swift#L175-L205) | Explorer recordRequest/loadIntoBuilder; extraction openInBrowser/loadRequest callbacks. | Keep owning pane, existing event/history and load vs send semantics. | 2,6,7 / V15,V16,V30 |
| D16 | `HTTPClientPane.mapSite(settings:)`, `SiteExplorerModel.swift`, `SiteExplorerView.swift`, `Chrome/QuickReferenceStrip.swift` | Explicit site map operation; console focus and command context. | Passive route separate from map operation; preserve command behavior, release context on departure. | 2,7 / V15,V34 |
| D17 | `HTTPResponseView.swift`, `HTTPResponseFormatter.swift`, `ResponseTextView.swift`, `HTTPClientLayout.swift` | Body rendering, headers disclosure, truncation, binary and image policy; response tab switch/height. | New header representation, no data loss or extra decoding, all enum switches updated. | 5 / V17,V18 |
| D18 | `HTTPResponseView.swift`, `WorkspaceStore.openInData`, `WorkspaceStore+Bytes.swift`, `ConnectionViews.swift` | Data panel and #HEX response/certificate handoffs. | Preserve actual body/type limits and export actions; no auto-save or decode. | 5,9 / V19,V20 |
| D19 | `HTTPResponseComparisonView.swift`, `HTTP/HTTPResponseComparison.swift`, `HTTPClientModel.responseComparison` | Compare stored responses, duplicate header semantics. | Preserve snapshots/no re-send and timing alignment. | 5 / V21 |
| D20 | `NetworkInspectorView.swift`, `ConnectionViews.swift`, `IPLookupView.swift`, `ByteToolsModel.swift` | Endpoint toggle duplicates connection; address handoff populates IP tool. | Canonical response connection, same owner; populate only. | 3,5 / V20,V22 |
| D21 | `IPLookupView.swift`, `HTTP/IPIntel.swift`, `GeoLookup.swift`, `MMDBReader.swift`, `RIRDelegations.swift`, `RIRDelegationStore.swift` | Host/DNS/cert, provider settings, local databases, private IP restrictions. | Reuse provider policies, baseline and cache; explicit operations. | 3,9 / V22,V23 |
| D22 | `NetworkInspectorModel`, `Remote/NetworkWatch.swift`, `LocalNetworkSnapshot.swift` | Local snapshots and observations; HTTP success/failure; in-memory 100 entries, recording gaps. | No duplicate subscriptions or polling; preserve timestamps, stale/partial and scope. | 3 / V24,V25 |
| D23 | `NetworkInfrastructureView.swift`, `Remote/TunnelManager.swift`, `SavedTunnelRunner.swift`, `ProxmoxResources.swift`, `ProxmoxClient.swift` | Shared tunnel, SSH and Proxmox state. | Keep service ownership and explicit actions; preserve configured/observed distinctions. | 3,9 / V26,V27 |
| D24 | `NetworkInfrastructureView.swift`, `Remote/NetworkHealth.swift`, `SettingsNavigator.swift` | Health is notification preference; `networkHealthNotifications`. | Move canonical preference, preserve setEnabled/lifecycle. | 3,9 / V28 |
| D25 | `PageExtractView.swift`, `PageExtractionModel.swift`, `ExtractQuery.swift`, `ExtractResults.swift`, `AssetDownloader.swift`, `DownloadSheets.swift`, `ImagePreviews.swift` | Dynamic sections, rows, filtering, queries, downloads, export, consent/sheets. | Reuse current model and context; grouped navigator driven by available categories. | 6 / V16,V29 |
| D26 | [WorkspaceStore.assistantWorkspace(for:)](https://github.com/JUPiTER-JVCK/iTERMiNAL/blob/4c5d3930f6f967fd8e60820105deab0145f4c12c/Sources/iTERMiNAL/Workspace/WorkspaceStore.swift#L618-L623), `PageExtractionModel`, `PageAssistant.swift`, `AskViews.swift` | Workspace resolution uses exact extraction identity. | Same extraction instance; bind consent to source/provider. | 6,9 / V31 |
| D27 | [PageExtractionModel.attach](https://github.com/JUPiTER-JVCK/iTERMiNAL/blob/4c5d3930f6f967fd8e60820105deab0145f4c12c/Sources/iTERMiNAL/Panels/PageExtractionModel.swift#L163-L179), [propose/confirm](https://github.com/JUPiTER-JVCK/iTERMiNAL/blob/4c5d3930f6f967fd8e60820105deab0145f4c12c/Sources/iTERMiNAL/Panels/PageExtractionModel.swift#L442-L476), `SiteCrawler.swift`, `CrawlViews.swift` | Crawler owned by extraction; new response can reset; proposal reads current response at confirmation. | One crawler, immutable seed, explicit lifecycle change, stable origin. | 7 / V32,V33 |
| D28 | `Settings/SettingsSection.swift`, `HTTPClientSettingsView.swift`, `AppSettings.swift`, `SettingsNavigator.swift` | HTTP preference keys and error/connection settings links. | Preserve keys/default/reset and route identity. | 1,3,5,9 / V28,V37 |
| D29 | `Backup/WorkspaceArchive.swift` | Existing subset of HTTP settings exported/restored; optional fields. | Preserve existing coverage/schema, no new secrets or response bodies. | 9 / V38 |
| D30 | [API/APIRouter.swift](https://github.com/JUPiTER-JVCK/iTERMiNAL/blob/4c5d3930f6f967fd8e60820105deab0145f4c12c/Sources/iTERMiNAL/API/APIRouter.swift), `EventBus.swift`, `HTTPClientPane.recordHistory` | Kind `http`, event `http.sent`, pane ID routing, API describe/split/subscription. | Preserve payload, event timing/count, redaction, access policy. | 1,2,9 / V30 |
| D31 | `App/ScreenshotScenes.swift`, `ScreenshotDriving.swift`, `.github/workflows/screenshots.yml`, `scripts/screenshots/` | Scenes manipulate existing mode and extraction state; published image IDs. | Adapt routes, retain published filenames, deterministic scenes. | 5,7,11 / V39 |
| D32 | `project.yml`, `.github/workflows/build.yml`, `Tests/Networking`, `Tests/Evidence`, `scripts/input-logic-check/main.swift`, `scripts/local-api-check/` | XcodeGen targets and explicit pure Swift harness list. | Preserve build/architecture; update tests and source inclusion. | All,11 / V40–42 |

### Rev 2 additions (verified against `main@087e037` and `origin/fix/http-unsent-work@29ce68d`, 14 Dec 2026)

| ID | Source / symbol | Dependency and regression risk | Required mitigation | Phase / validation |
|---|---|---|---|---|
| D33 | Branch `fix/http-unsent-work`: `HTTPClientModel.pendingReplacement`, `replaceBuilder`, `askToLoad/askToOpen/askToFetch`; dialog on `HTTPClientPaneView`; `WorkspaceStore.openHTTPFile` sets `collectionID` only after confirmation | Changes load semantics of History, Collections, Browser Visits and file open. Not on `main`. Dialog is attached to the pane root view, so it must survive mode switches and reparenting. | Resolve before Phase 0 (A18). Phase 2 owns it as a pane-scoped pending action consumed once. | P,2,4,9 / V09,V10,V14,V47 |
| D34 | `ui-qa/` (`mirror.sh`, `capture.sh`, `Snapshots.swift`, `check_frames.py`, `fixture.py`) | Test-only host: disposable identity, real SwiftUI panels at chosen sizes, frame checks, real click/key tests with request-counting fixture. Not in CI. | Use as visual/interaction gate (A20). Extend `Snapshots.swift` per phase. | 0,3–8,11 / V07,V34,V35,V48 |
| D35 | `ui-qa/mirror.sh` header | Unit tests run inside the app; `xcodebuild test` on the real tree touches the owner's real preferences, history, notes and Keychain. | All local tests via the `/tmp` mirror only. | All / V40 |
| D36 | `scripts/input-logic-check/main.swift` ~L9112–9132, `RailItem.pinnableByTitle` | Asserts alphabetical rail menu containing `"HTTP Client"`; rename moves the item and fails the check. | Update the assertion in Phase 1; note user-visible order change. | 1 / V49 |
| D37 | `Chrome/CommandPalette.swift` `PaletteAction.searchAliases` (L14, L183–184) | Alias facility already exists. | Use it for legacy names; no new search code. | 1 / V06 |
| D38 | `Remote/LocalNetworkSnapshot.swift`, `NetworkInspectorView.Section`, `NetworkInfrastructureView.Section`, `SiteCrawler` category enum | Display strings are `rawValue`s. View sections are private `@State` (not persisted); snapshot and crawler enums may reach tests/exports. | Phase 0 greps `rawValue` consumers; default to a `title` property and unchanged raw values. | 0,3,7 / V24,V29 |
| D39 | `NetworkInspectorView.swift:134` `.onAppear { model.start() }` | Observation recording starts when the Network view first appears. Moving it into the Activity Log detail delays observation. | Keep `start()` on the Network shell. | 3 / V25 |
| D40 | `scripts/screenshots/publish.py` L50–58, `README.md` L108–162 | Published IDs include `extract-crawl`, `extract-crawl-confirm`, `extract-crawl-links`, `extract-ask`, `extract-ask-confirm`, `extract-images`, `extract-query`, `extract-download-confirm`. Crawl moves out of Extraction in Phase 7. | Keep filenames, update scenes and alt text (A21). | 7,11 / V39 |

Negative findings (searched at `087e037`): no HTTP kinds/events consumed in `App/AppIntents.swift` or `Automations/`; `WorkspaceArchive` exports exactly the nine `http*` request/crawl/download settings listed in §2 and no library, UI-state, cookie-opt-in or collection keys.

## 1a. Phase 0 verification at HEAD (2026-12-14)

Source: four read-only `Explore` scouts (S1 workspace/API, S2 request/library, S3 response/extraction/crawl, S4 network/settings/tests) plus driver spot checks (AskViews.swift:40/:102 and PageExtractionModel.swift:165-179/:462-474 read directly). Paths are relative to `Sources/iTERMiNAL/`. Line numbers are at `a796d60`.

### Verification of D01–D40

| ID | Status | Current anchor and correction |
|---|---|---|
| D01 | Verified | Workspace/WorkspaceModels.swift:250-268 (`PaneSnapshot`, `.http` :266), `snapshot()` :282-283, `restore` :310-313. Snapshot URL is applied after `init(id:)`, so it wins over the draft URL (`restoreDraft` fills only an empty URL, HTTPClientPane.swift:211-218) |
| D02 | Verified | WorkspaceStore.swift:1114-1120; guard `canPruneSavedData` :1103-1106; only caller `init` :563. Prune runs at launch only — not after `applySnapshot`, not on pane close |
| D03 | Corrected | `panelHTTPClient` :358. Store-level `allHTTPClients()` :702-704 and `httpClient(withIdentifier:)` :706-708 have **no callers**. API addressing uses tree-level `PaneNode.allHTTPClients()` (WorkspaceModels.swift:111-120) in `APIRouter.permits` :132-150, which excludes the side panel (see D44) |
| D04 | Verified + host added | PaneTreeView.swift:53-55; DockRegionView.swift:435-452; PoppedPanels.swift:155 (popped side panel); PoppedPanes.swift:258-261 with hardcoded `PopOutFrame(title: "HTTP Client", …)` :259 |
| D05 | Verified | RailModel.swift:12, `.http` title :31, `pinnableByTitle` :93, `RailPins` :115/:120; SidePanel WorkspaceStore.swift:5, title :38, hint :80, `DockSize(360,340)` :118. Rail pins persisted as `railPinnedItems` (AppSettings.swift:367, :679-689) |
| D06 | Corrected | Palette `split.http` CommandPalette.swift:409 (no ShortcutCatalog entry, no menu chord), `panel.http` :424; menu iTERMiNALApp.swift:342, :395-399; ShortcutCatalog.swift:264, :486 (⌥⌘R), :534-545. There is **no console shortcut ID**; send/save/history IDs exist only in the catalog's view-scoped http section |
| D07 | Verified, anchors added | HTTPClientLayout.swift:8-185 (`HTTPRequestStack`; `responseNeeds` switch :31-39), :189-234 drawer, :238-254 `HTTPLibraryState`; PanelFit.swift:10-65; HTTPClientPane.swift:864-899 |
| D08 | Corrected | Plain strings, not enums. `httpSidebarContent` HTTPCollectionsViews.swift:9 (default `"history"`, unknown → History :20-26); `httpHistoryPlacement` HTTPClientPane.swift:794 (default `"auto"`; every value but `"hidden"` counts as beside, PanelFit:30); `httpLibraryWidth` :806 (260, clamped :912-913); `httpCacheSendCookies` HTTPCacheListView.swift:18 (false) |
| D09 | Corrected | WorkspaceStore.swift:1487-1505. **Only entry point:** FilePane.swift:777-779 "Open in HTTP Client" for `http`/`rest` files. No menu, Finder/open-URL, App Intent or document type (`application(_:open:)` iTERMiNALApp.swift:159 opens folders only) |
| D10 | Verified | HTTPCollections.swift:47 default collection ID, :57-58 limits/extensions, :60-80 pref JSON keys; HTTPEnvironmentFile.swift:26-27; Keychain account `http.env.<collectionUUID>.<env>.<name>` :119-121 |
| D11 | Corrected | HTTPHistoryStore.swift:42-160; HTTPDraft.swift:58-89. History redaction masks values but **keeps `isEnabled`**; only drafts disable credential headers (D64) Phase 9: the reload side is now symmetric (A57). |
| D12 | Verified | HTTPClientPane.swift:246-307, :314-352, :380-402, :577-582, :1290-1294; HTTPRequestExecutor.swift:75, :200-207 |
| D13 | Verified | BrowserNetworkLog.swift:73-77 → `panelHTTPClient.loadNetworkEntry` (HTTPClientPane.swift:685-699). Bypasses replace-confirmation (D41) |
| D14 | Verified | HTTPClientPane.swift:652-682 `loadBrowserVisit`, :452-457 `askToFetch`; BrowserVisitLog.swift:27-143; HTTPCacheListView.swift:58-60, :80 |
| D15 | Corrected | HTTPClientPane.swift:177-205 (not 175-205). `loadIntoBuilder`/`loadRequest` keep old header/body rows (D42) |
| D16 | Verified | HTTPClientPane.swift:566-569; SiteExplorerModel.swift:114-125; SiteExplorerView.swift:61-89; QuickReferenceStrip.swift:269-279. Network only on explicit Map/Return |
| D17 | Verified | HTTPResponseView.swift:392-476 (headers `DisclosureGroup` :411-433), :489-590 binary; switch on `responseTab` :136-155; `maxRenderedCharacters` HTTPClientPane.swift:134 |
| D18 | Corrected | HTTPResponseView.swift:312-336, :559; HTTPClientPane.swift:727-740; ConnectionViews.swift:279, :342-349. Certificate temp files are never removed (D59) Phase 9: removed on the next open (A56). |
| D19 | Corrected | HTTPResponseComparison.swift:5-85; HTTPClientPane.swift:77-86. Snapshot stores status, `at`, size, preview, headers — no phase timing; "timing alignment" is `startedAt` only |
| D20 | Verified | NetworkInspectorView.swift:147 toggle, :155, :160 `ConnectionTabView` (also HTTPResponseView.swift:152), :174-175; IPLookupView.swift:470 |
| D21 | Verified | IPLookupView.swift:142, :191/:240/:266 ("Settings → HTTP Client" text); IPIntel.swift:10; keys `ipLookupProviderTag`, `ipLookupMMDBPath`, `ipLookupASNMMDBPath`, `ipinfoToken` |
| D22 | Verified | NetworkInspectorView.swift:4-82 (cap 100 :82, recording off by default :13); NetworkWatch.swift:12-45 (singleton, `started` guard :45). One `NetworkInspectorModel` per HTTP pane (D52) |
| D23 | Verified | NetworkInfrastructureView.swift:15-19, :61 |
| D24 | Corrected | `networkHealthNotifications` NetworkHealth.swift:83/:105/:150-156; toggle only at NetworkInfrastructureView.swift:270-273 (Infrastructure ▸ Health). `SettingsNavigator` plays no part; no Settings page has the toggle (D51) |
| D25 | Verified | PageExtractionModel.swift:7-60, :220-245, :301-436; PageExtractView.swift:45-56. `ExtractSection.title` feeds export filenames (D60) |
| D26 | Verified | WorkspaceStore.swift:618-625 (identity `===`); PageExtractionModel.swift:480-506 |
| D27 | Corrected | `attach` PageExtractionModel.swift:165-179; propose/confirm :442-474. `confirmCrawl` reads the current page/response and ignores `proposal.startURL`, but applies `proposal.directory`; `attach` leaves `crawlProposal` set; a same-host `attach` keeps an active crawl (D54) |
| D28 | Verified | SettingsSection.swift:5/:21/:43; HTTPClientSettingsView.swift:93/:148; SettingsNavigator.swift:14; HTTPResponseView.swift:109/:114; keys AppSettings.swift:474-502 |
| D29 | Verified | WorkspaceArchive.swift:69-81, :133-141, :230-238 (import allow-lists for download MB and crawl choices). Layout `historyID` and panel raw `"http"` are exported via `state` |
| D30 | Verified | APIRouter.swift:120-125, :132-150, :347-371, :664-669; EventBus.swift:30-42; `recordHistory` HTTPClientPane.swift:768-776. Payload `pane`, `method`, `url` (redacted), optional `status`/`error`. No `http.*` commands. See D44 |
| D31 | Verified | ScreenshotScenes.swift:116-117, :141-144, mode/tab sets :334-686, :2025, :2041-2045; screenshots.yml:115 |
| D32 | Verified | project.yml:205-216; build.yml harness list (245 sources at this SHA) and `xcodebuild test` step |
| D33 | Corrected | Merged on `main` as #221 (`a796d60`). HTTPClientPane.swift:419-458; dialog :850-858. Callers: `askToLoad` HTTPHistoryListView.swift:40/:107/:115/:132; `askToOpen` HTTPCollectionsViews.swift:161/:293/:300/:302, WorkspaceStore.swift:1502; `askToFetch` HTTPCacheListView.swift:59. Routes that bypass it: D41 |
| D34 | Verified | ui-qa/Snapshots.swift:28-29, :55-92, :466-478; mirror.sh:38 |
| D35 | Verified | ui-qa/mirror.sh header (bundle, Keychain service and data folder renamed; fails loudly otherwise) |
| D36 | Verified | input-logic-check main.swift:9130-9133 asserts via `RailItem.pinnableByTitle`; :9112/:9114 are literal test data |
| D37 | Corrected | CommandPalette.swift:14 decl, :184 match (not 183), existing use :518 |
| D38 | Corrected | Enums are `LocalNetworkSnapshot` (:5), `Reading.Status` (:39), `NetworkInspectorView.Section` (:87), `NetworkInfrastructureView.Section` (:4), `CrawlList` (SiteCrawler.swift:5). None persisted; see E08 in DECISIONS A23 |
| D39 | Verified | NetworkInspectorView.swift:134 |
| D40 | Corrected | publish.py:49-58 (includes `http-client` :49 and `site-explorer` :50); README.md:108-162 |

### New edges D41–D65

| ID | file:line (symbol) | caller → callee | side effect | contract | phase | V-ID |
|---|---|---|---|---|---|---|
| D41 | HTTPClientPane.swift: (1) `loadNetworkEntry` :685 (BrowserNetworkLog.swift:75); (2) `loadCurl` :632 via address-field paste (:625, :1130-1132); (3) `loadCurl` via "Paste cURL" (:714, :1222); (4) `explorer.loadIntoBuilder` :182 (console `req`); (5) `extraction.loadRequest` :194 (Load as Request / Fetch); (6) `loadURL` :702 (ContainersPanel.swift:398-402) | Six entry points, five functions → builder. Not a replacement: "Use https://" (HTTPResponseView.swift:101-104) edits `urlText` in place | Replace builder **without** `replaceBuilder`; only `loadURL` resets `kept`, so after the others the builder reads as unsent work | A19 scope: all must route through the Phase 2 pending action | 2 | V47 |
| D42 | HTTPClientPane.swift:182-188, :194-201 | Explorer `req`, extraction Load/Fetch | Sets method GET, URL and mode only; previous header and body rows stay (partial replacement). `send: true` sends | Load = no send; Fetch = one send | 2,6 | V16, V47 |
| D43 | WorkspaceStore.swift:358 `panelHTTPClient` | `sendToHTTPClient`, `openHTTPFile`, Containers `loadURL`, ScreenshotScenes (6) | Cross-panel routes always target the side panel, never a split pane | Phase 2 must keep this explicit (shared panel vs initiating pane) | 2 | V09, V13 |
| D44 | APIRouter.swift:132-150 `permits` | `http.sent` from the side panel (pane = `sidePanelHistoryID`) | Never delivered to Space-scoped subscribers: `permits` searches tab trees only and no `workspaceID` is attached **Resolved Phase 9 (A55):** the side panel's event carries the Space selected at send time; `testHTTPSentIsRedactedOncePerSendAndScopedToItsSpace`. | Pre-existing API behavior; preserve unless the owner decides otherwise | 9 | V30 |
| D45 | WorkspaceStore.swift:1491-1498 | `openHTTPFile` | Before the replace confirmation it persists a new collection (`collections.add(folder:)` :1493), writes `httpSidebarContent="collections"` and `httpHistoryPlacement="shown"`, opens the panel and sets `libraryRevealPending`; only `collectionID` waits (:1504) | Pref writes on Cancel | 2,4 | V09, V47 |
| D46 | WorkspaceStore.swift:1221-1270 `splitFocusedPane` | Menu iTERMiNALApp.swift:343, palette `split.http`, API `pane.split` | New `HTTPClientModel()` with a fresh UUID = new history/draft scope; `scheduleSave`; publishes `pane.split` | Split identity | 1,2,8 | V02, V05, V30 |
| D47 | `SidePanel.http` / `RailItem.http` raw `"http"` | Panel snapshot `openPanels`/`frontPanel` (WorkspaceStore.swift:2212-2230), `railPinnedItems`, dock layout, `PoppedPanelID`, WindowFrame.swift:198 | Persisted in state file and archive | Renaming the raw value drops saved panels/pins | 1,9 | V01, V05, V38 |
| D48 | README.md:1566 event table; scripts/api-lists-check.py:14-15, :385 | CI lint vs `EventBus.allEvents` | — | `http.sent` must stay in README table | 9 | V30 |
| D49 | input-logic-check main.swift:5377-5437 (menu `Button` titles must equal palette titles); :5357-5370 vs README.md:2178 (chords) | Harness | — | "Split with HTTP Client" (App:342 ↔ Palette:409) and "Toggle HTTP Client Panel" (App:395 ↔ Palette:424) rename together | 1 | V06, V49 |
| D50 | ui-qa/Snapshots.swift:471 `press: "This Mac"` | UIQATests → NetworkInspectorView section label | — | Label rename breaks the click target | 3 | V48 |
| D51 | NetworkHealth.swift:83; NetworkInfrastructureView.swift:270-273; iTERMiNALApp.swift:145 | Health toggle → `setEnabled` | Not cleared by Reset Preferences (AppSettings.swift:984-1043); not in archive | Single key, no Settings UI today | 3,9 | V28 |
| D52 | HTTPClientPane.swift:62 `let networkInspector = NetworkInspectorModel()`; subscription in `start()` NetworkInspectorView.swift:20-28, called from `.onAppear` :134 | Each HTTP pane whose Network view has appeared → `NetworkWatch.shared` | One NotificationCenter subscription and one observation history per pane **whose Network view has appeared** (not per opened pane) | "One subscription" (Phase 3 gate) is per pane today | 3 | V24, V25 |
| D53 | PoppedPanes.swift:259; ShortcutCatalog.swift:168 `ShortcutSection.http` "HTTP client and site explorer"; display-string sites (S4 list: Sources 20+, README 8 + 2, docs/design 2) | — | — | Hardcoded labels that will not follow `RailItem.title` | 1 | V05, V34 |
| D54 | PageExtractionModel.swift:165-179 (`attach`), :442-506 | New response while Crawl/Ask/Download sheet is open → confirm | **Stale consent (pre-existing):** crawl seeds from the new page with the old directory; idle extraction leaves the crawl sheet up; Ask sends the old page text; download uses the old plan with the new referer/folder | Consent must bind to source response generation | 6,7 | V31, V32, V29 |
| D55 | AskViews.swift:40 vs :102 | "Review Request" → `confirmAsk` → `PageAssistant.ask` | **Sends to the AI provider immediately** although the sheet says "Nothing is sent until you press Ask" (pre-existing, driver-verified) | AI consent wording | 6,9 | V31 |
| D56 | ExtractResults.swift:149-150 → ImagePreviews.swift:37-52, :87-94 | Image row appears | Network fetch on appear, opt-in (`httpImagePreviews`), capped, reset on new response | Only sanctioned on-appear network path | 6 | V29 |
| D57 | SiteExplorerModel.swift:581-590 ← HTTPClientPane.swift:277 | Send completion | Explorer map grows (local link scan, `httpRecordDiscoveredLinks`) | — | 7 | V15 |
| D58 | QuickReferenceStrip.swift:264, :269-279 ← SiteExplorerView.swift:89 | onDisappear | Clears prompt, keeps weak `explorer` reference | Console context not fully released | 2 | V15 |
| D59 | ConnectionViews.swift:308-349 | Certificate #HEX / export | `iTERMiNAL-certificate-<UUID>.der` temp files never removed; export write errors swallowed (`try?`) **Resolved Phase 9 (A56):** failures alert; one temp file at a time (per app run); `testCertificateExportFailuresSurfaceAndHexKeepsOneFile`. | Pre-existing | 5,9 | V19, V20 |
| D60 | PageExtractionModel.swift:301-305 `exportName`; HTTP/AssetNaming.swift:134 `Kind` (PageExtractor.swift:214, ResponseExtractor.swift:168; input-logic-check :4385) | Export | `ExtractSection.title` is part of the suggested filename; `AssetNaming.Kind` rawValue is written into exported cells | Filename/data contracts | 6 | V29 |
| D61 | HTTPCollections.swift:60-80 | `HTTPCollections.shared` | JSON in UserDefaults: `httpCollectionFolders`, `httpCollectionEnvironment`, `httpSecretVariables` | Shapes must stay | 4,9 | V04, V10 |
| D62 | HTTPClientLayout.swift:34-38; HTTPResponseView.swift:144-153, :238-240 | `HTTPResponseTab` exhaustive sites | — | Adding `.headers` touches exactly these (no rawValue consumers) | 5 | V17, V35 |
| D63 | WorkspaceStore.swift:2336-2360; WorkspaceArchive.swift:341-343 | Archive import → `applySnapshot` | No prune on import; replaced scopes are pruned at the next launch | — | 9 | V03, V38 |
| D64 | HTTPHistoryStore.swift:89-101 vs HTTPDraft.swift:71-89 | Reload from history | Masked credential header stays enabled (draft disables it) **Resolved Phase 9 (A57):** a history reload switches masked rows off with a note; disk unchanged. | Pre-existing redaction asymmetry | 4,9 | V11 |
| D65 | PageExtractionModel.swift:119, :165-179 | `attach` | Downloads in flight continue across responses | — | 6 | V29 |

Negative findings (searched at `a796d60`): no `HTTPPaneMode`/`HTTPResponseTab` `rawValue`, `init(rawValue:)` or `allCases` use; no HTTP kind/event consumer in `App/AppIntents.swift`, `Automations/` or `scripts/local-api-check` (which has no HTTP checks); no `onAppear`/`.task`/`onChange` starts a crawl, explorer fetch or AI call (only D56 image previews, opt-in); exactly one `SiteCrawler`, `PageAssistant`, `AssetDownloader`, `ImagePreviewLoader` (all owned by `PageExtractionModel`); no "Network Alerts" string exists; no extraction/crawl/explorer state is persisted; no test references Extraction, SiteExplorer, Crawl, IPLookup or NetworkInspectorView.

### Phase 2 updates (2026-12-14, from `af8d31c`)

| ID | Status after Phase 2 | Where now |
|---|---|---|
| D33 | Replaced by one gate. `pendingReplacement` is a computed view of `HTTPClientModel.replacementGate` (`BuilderReplacementGate<BuilderLoad>`, Panels/WebStudio/WebStudioNavigation.swift); a yes is taken once by id. Dialog still on the pane root view; its dismissal cancels only its own question, a main-queue turn later (A33(5)). `askToLoad/askToOpen/askToFetch` keep their names and callers | HTTPClientPane.swift `replaceBuilder` → `apply(_:from:)` |
| D41 | Resolved. All six entry points go through the gate: `askToLoadNetworkEntry` (BrowserNetworkLog.swift `sendToHTTPClient`), `noteAddressEdit` (address restored first) and `loadCurl`/`pasteCurl`, console `req` (`loadIntoBuilder` now returns whether it loaded), extraction `loadRequest` (Load / Fetch), Containers `askToLoadURL`. Every load records its clean baseline (`kept`) | `BuilderReplacementSource` (11 cases) |
| D42 | Resolved (A29). Every replacement writes method, URL, all header rows and body from the route's own request | `apply(_:from:)` |
| D43 | Preserved. Network entry, `.http` open and Containers still target `WorkspaceStore.panelHTTPClient` | `testBrowserNetworkEntryGoesToTheSharedPanel` |
| D45 | Resolved. `openHTTPFile` → `panelHTTPClient.askToOpenFile`; the collection add, `httpSidebarContent`/`httpHistoryPlacement` writes, `collectionID` and the library reveal happen only on a yes, or at once when the file has no request (nothing replaced). Request read by `HTTPCollections.firstRequest(in:)` | HTTPClientPane.swift `openFile` |
| D13 | Anchor moved: BrowserNetworkLog.swift `sendToHTTPClient` → `panelHTTPClient.askToLoadNetworkEntry` | — |

New edges: `SiteExplorerModel.loadIntoBuilder` is now `((String) -> Bool)?`; `WorkspaceStore.openHTTPFile` → `HTTPCollections.firstRequest(in:)`; `HTTPPaneMode`/`HTTPResponseTab` declared in WebStudioNavigation.swift (raw values unchanged, asserted by the logic check).

### Phase 3 updates (2026-12-15, from `683e733`)

| ID | Status after Phase 3 | Where now |
|---|---|---|
| D38 | Applied. `LocalNetworkSnapshot.title` (Interfaces, Routing Table, ARP (IPv4), NDP (IPv6), Sockets) is what is shown; raw values unchanged. `NetworkInspectorView.Section` and `NetworkInfrastructureView.Section` removed with their views | Remote/LocalNetworkSnapshot.swift; Panels/WebStudio/Network/* |
| D39 | Preserved. `start()` is called only by `NetworkShellView.onAppear`; the `pathUpdates == nil` guard is unchanged | NetworkShellView.swift; `testNetworkObservationSubscribesOnce` |
| D50 | Changed. UI-QA no longer presses "This Mac": it sets `networkDestination = .interfaces` (list rows are not `AXButton`s). Shot name `inspector-thismac` kept | ui-qa/Snapshots.swift `inspector(dark:)` |

New edges: `HTTPClientModel.networkDestination`/`neighborTable` (pane-owned, not saved); `showLastConnection()` → `.response(.connection)` gated by `canShowLastConnection`; `openInIPCalculator(_:)` → `networkInspector.address`; `ConnectionTabView.inspectAddress` (from `HTTPResponseView`); `NetworkAlertsSection` (Settings › Connections) → `NetworkHealth.shared.setEnabled`; Network's "Network Alerts…" → `SettingsNavigator.request(.connections)`. `NetworkInspectorModel` stays in `Panels/NetworkInspectorView.swift` (file holds no view now).

### Phase 4 updates (2026-12-15, from `7308160`)

Library keys unchanged (§2): `httpSidebarContent`, `httpHistoryPlacement`, `httpLibraryWidth`, `httpCacheSendCookies`. New pure file `Panels/WebStudio/Requests/HTTPLibraryPrefs.swift` (Foundation only, in the CI logic list): `HTTPLibrarySection` (raw `collections`/`history`/`cache`) is read by `HTTPSidebarView`; `HTTPLibraryPlacement` (raw `auto`/`shown`/`hidden`) is read by `HTTPClientPaneView` before `PanelFit.library`. Writers unchanged: `PanelChoice` (on a change only), the placement pickers, `toggleLibrary`, `openFile`.

### Phase 5 updates (2026-12-15, from `ed24456`)

| ID | Status after Phase 5 | Where now |
|---|---|---|
| D17 | Changed (A38). The Body tab's headers `DisclosureGroup` is removed; headers are their own tab, `ResponseHeadersView` (Panels/WebStudio/Response/). Formatter, Find/⌘F, Wrap, Copy, truncation notice and `BinaryResponseView` unchanged. The header count is shown in `detailLine` as a link to Headers | HTTPResponseView.swift `bodyTab`, `detailLine` |
| D18 | Preserved. "Inspect Data" (was "Open in Data") keeps `dataFormat(of:)` eligibility and `WorkspaceStore.openInData`; #HEX handoff and certificate exports untouched | HTTPResponseView.swift `actions`/`actionsMenu`; `testInspectDataEligibilityIsUnchanged` |
| D19 | Preserved. A response-header "Compare…" opens the same `comparingResponses` sheet as the More menu; no send | HTTPClientPane.swift (`HTTPRequestStack(model:) { comparingResponses = true }`) |
| D62 | Applied. `HTTPResponseTab` is `body, headers, extract, connection`; the only exhaustive sites were `responseNeeds` (HTTPClientLayout.swift, `.headers` → 270) and `HTTPResponseView` (switch, picker). `ScreenshotDriving.swift` has no switch on it (runbook expected one). Old raw values asserted by the logic check | WebStudioNavigation.swift |
| D25 | Preserved (Phase 6). Dynamic sections, rows, filtering, queries, downloads, export and sheets unchanged; only the navigation around them was replaced. `ExtractSection` ids/titles/`.records(Int)` untouched | `testRecordsKeepTheirIdentityAndLiveInContent`, `testDisplayTitlesDoNotChangeExportNames` |
| D27 | Partly resolved (Phase 6). `attach` now drops a waiting Ask request and a waiting download confirmation; `crawlProposal` still stays set and `confirmCrawl` still seeds from the new page (Phase 7) | PageExtractionModel.swift `attach`, `chooseDownloadFolder`; `testANewResponseCancels…` |
| D54 | Partly resolved (A42): Ask and Download. Crawl part resolved in Phase 7 (A45) | as above |
| D56 | Unchanged: image previews still fetch only after the opt-in toggle; the toggle is now labelled "Image Previews" | ExtractResults.swift |
| D60 | Preserved: `ExtractSection.title` unchanged; navigator names are separate | `testDisplayTitlesDoNotChangeExportNames` |
| D65 | Preserved: `attach` leaves the downloader and progress sheet alone | `testANewResponseCancelsAWaitingDownloadAndKeepsOneNotice` |
| (new) | Found in Phase 5 (A39). Response headers come from `HTTPURLResponse.allHeaderFields` (HTTPRequestExecutor.swift:124; also BrowserNetworkLog.swift:52): a repeated header is already one comma-joined value, and the executor sorts by name. Shown as-is with a note; pinned by `testHeadersArriveAsSentAndTabsNeverResend` | — |

New edges: `HTTPResponseView.compareResponses` and `HTTPRequestStack.compareResponses` closures (pane → stack → response view); `ResponseHeadersView(headers:theme:)`; `ResponseHeaderFilter` (Foundation-only, in the "Check input logic" list) used by the view and the count link. No new key, persistence, logging or network path.

### Phase 7 updates (2026-12-15, from `5a20204`)

| D-ID | Status after Phase 7 | Evidence |
|---|---|---|
| D54 | **Resolved** (A45). Crawl part: the seed is captured when the sheet opens (`HTTPClientModel.proposeCrawl` → `CrawlSeed`), a yes starts only from it, and `receiveForAnalysis` drops an open crawl question with one notice and announcement shared with A42's | `testNoCrawlRequestBeforeConfirmAndExactlyOneRunAfter`; logic check `checkWebStudioCrawlSeed` |
| D27 | **Resolved**: `crawlProposal` and `confirmCrawl` are gone from `PageExtractionModel`; `attach` no longer resets the crawler (A10) | PageExtractionModel.swift `attach` |
| (crawler ownership) | Changed: the pane's only `SiteCrawler` is created by `CrawlCoordinator` (`HTTPClientModel.crawl`), not by `PageExtractionModel`. Row actions still go through the pane's extraction model closures (`openInBrowser`, `loadRequest` → `askToLoadAddress`), so Fetch/Load/Open reach the owning pane | `testRoutesStayInTheirPaneAndKeepItsModels` (crawl + crawler identities added), `testMovingAroundThePaneKeepsTheCrawl` |
| (new edge) | `ExtractResults.pageURLOverride`/`listFilter`/`listSelection`; `PendingDownload.pageURL`; `prepareDownload`/`saveRows`/`exportName(pageURL:)` (A46, review M1) | `testCrawlRowsGoByTheCrawlsPage`, `testCrawlListsKeepTheirOwnFilterAndSelection` |
| (new edge) | `WebStudioDestination.siteExplorer(ExplorerDestination?)`, `HTTPClientModel.explorerDestination` (never saved); "Map This Site" → `.siteExplorer(.console)` | logic check; `testMovingAroundThePaneKeepsTheCrawl` |
| (sheets) | Crawl confirm, download confirm and download progress sheets moved from `PageExtractView` to the pane root (`webStudioPaneSheets`, A48); Ask stays in `PageExtractView` | SiteExplorerShell.swift |
| (lifetime) | `CrawlCoordinator.deinit` stops the crawl (A47), on the main thread | `testReleasingThePaneStopsItsCrawl` |
| D40 | Preserved (A21): scene `extract-crawl` captures `extract-crawl-confirm`, `extract-crawl`, `extract-crawl-links` with the same IDs; it now drives `model.proposeCrawl`/`confirmCrawl` and captures Site Explorer › Crawl. `scripts/screenshots/publish.py` unchanged | ScreenshotScenes.swift `siteCrawl()` |
| Policy | Unchanged: no diff under `Sources/iTERMiNAL/HTTP/`; `SiteCrawler.swift` diff is only `CrawlProposal` moving to `CrawlSeed.swift` (`CrawlProposal.make` repeats the old checks); `HTTPRequestExecutor`, `AssetDownloader`, `AppSettings` crawl keys and `WorkspaceArchive` untouched | `git diff 5a20204 -- Sources/iTERMiNAL/HTTP Sources/iTERMiNAL/Panels/SiteCrawler.swift` |

### Phase 8 updates (2026-12-15, from `5e28592`)

| D-ID | Status after Phase 8 | Evidence |
|---|---|---|
| (layout rules) | All new responsive rules are Foundation-only `PanelFit` functions with logic checks on both sides: `extractionMenuRow`, `extractionScrolls`, `responseDetailLine`, `resultNote`, `resultFooter`, `networkMenu` (A35 moved from `NetworkNavigatorLayout.usesMenu`, value unchanged) | `checkPanelFit`; `build.yml` list unchanged (PanelFit.swift already in it) |
| (host entry point) | Preserved: `HTTPClientPaneView(model:)` is still the only entry in `PaneTreeView`, `DockRegionView`/`SidePanelContent` and `PoppedPanes`; same model through dock/undock/pop-out | `testResizeKeepsState` (identity across all three hosts) |
| (new edge) | `PopOutFrame(contentMinimum:)` and `SidePanel.popOutMinimum` (non-nil only for `.http`), used by `PoppedPanes` (pane) and `PoppedPanels` (side panel): Web Studio pop-out window ≥ 360×384 (A52). Other pop-outs unchanged | `testWebStudioPopsOutNoSmallerThanItDocks` |
| (removed) | `NetworkNavigatorLayout.usesMenu` (callers: `NetworkShellView`, one test) — `columnWidth` kept | grep: no remaining caller |
| D60 | Preserved: `ExtractSection.title` untouched; the compact footer changes labels only | source |
| Keys | No preference key, default, rawValue, archive or file format changed; `httpImagePreviews` only read | raw-ID guard (VALIDATION) |
| (test harness) | `ui-qa/fixture.py` gains `/images` (12 inert `<img>`, never fetched: previews off) and `/hits` (request count, not itself counted) | Snapshots `hosts(dark:)`, `testResizeKeepsState` |

## 2. Stable storage, contracts and keys

| Category | Preserve |
|---|---|
| Pane identities | `PaneKind.http`, `PaneContent.http`, `SidePanel.http`, `RailItem.http`, `SettingsSection.http`, snapshot `.http(url:historyID:)`, fixed `sidePanelHistoryID`, live UUIDs |
| Action IDs | `panel.http`, `split.http`, `http.send`, `http.sendField`, `http.save`, `http.history`, `explorer.run`, `explorer.complete`, `explorer.cancel`, `explorer.recall` (complete list at HEAD; no network/inspector/lookup/extract/crawl IDs exist). Overrides stored under `appShortcutOverrides` |
| Local API | `kind: "http"`, `http.sent`, current payload/schema, event scope/redaction, pane enumeration/split/lookup, API access policy |
| Modes | `.request`, `.explore`, `.lookup`; response `.body`, `.extract`, `.connection` (add `.headers` only) |
| Library | `httpSidebarContent`: history/collections/cache; `httpHistoryPlacement`: auto/shown/hidden; `httpLibraryWidth` (default 260); `httpCacheSendCookies` (Browser Visits cookie opt-in, default false) |
| Collections / response UI | `httpCollectionFolders`, `httpCollectionEnvironment`, `httpSecretVariables`, `httpResponseWrap` |
| HTTP settings | `httpRequestTimeout`, `httpFollowRedirects`, `httpMaxResponseBytes`, `httpRecordDiscoveredLinks`, `httpDownloadFolder`, `httpMaxDownloadMB`, `httpImagePreviews`, `httpCrawlPages`, `httpCrawlDepth`, `httpCrawlDelay` |
| IP / alerts | `ipLookupProviderTag`, `ipLookupMMDBPath`, `ipLookupASNMMDBPath`, `networkHealthNotifications`, existing Keychain account IDs and provider configuration |
| Files | Existing `.http` syntax, collection and environment JSON files including `http-client.env.json`, private env behavior, history/draft stores and archive schema |
| Persisted raw values (Phase 0) | `SidePanel`/`RailItem` `"http"` (state, `railPinnedItems`, dock layout, pop-outs); `GeoProvider` (`ipLookupProviderTag`); `AssetNaming.Kind` (exported cells); `ExtractSection.title` (suggested export filename) |
| Other keys (Phase 0) | `showQuickReference`, `ipinfoToken`, Keychain account `http.env.<collectionUUID>.<env>.<name>`; temp files `iTERMiNAL-response-*.bin`, `iTERMiNAL-certificate-*.der` |
| Screenshot IDs | `http-client`, `site-explorer`, `settings-http`, `settings-http-downloads`, plus all other referenced IDs identified at HEAD |

Check raw values and all persistence consumers before changing any enum. Archive coverage is a subset of settings; do not infer full coverage from this list. Avoid schema changes; if unavoidable, propose migration and rollback tests before implementation.

### O2 updates (2026-12-16, from `806dfd7`)

| Edge | Detail |
|---|---|
| New | `HTTPClientModel.auth` (pane-owned, `@Published`) → `prepared()` → `HTTPAuth.prepare` → `HTTPTemplate.resolve` (D10: secrets and host lists unchanged) → `HTTPCollections.context` (Keychain read only inside a Send or a filled-in copy). `HTTPAuthEditorView` reads `HTTPCollections.secrets`/`secretHosts` names and hosts only |
| New | `send` passes `followRedirectTo` (existing executor parameter) when auth is generated: hosts ∩ of the request's secrets, same scheme and port. Executor, `HTTPTemplate`, `AppSettings`, archive untouched |
| New | `HTTPDraft.auth` (optional, `decodeIfPresent`; names only; older builds ignore it). `HTTPAuth.Kind` rawValues `none`, `basic`, `bearer`, `apiKey` exist only in that draft. `.http` save may write `Authorization: Bearer {{token}}` or `<Header>: {{key}}` as an ordinary row; Basic is never written |
| Reset | Every builder replacement resets `auth` (`apply(.request)`, `open`, `loadFromHistory`, `loadBrowserVisit`) per A29 |
| §2 keys | No new UserDefaults key, Keychain account or file format. Existing `httpSecretVariables` and `http.env.<collection>.<env>.<name>` accounts are read, never created by the editor |

## 3. Phase 0 discovery queue (worked in Phase 0; results in §1a)

- [x] Current HEAD diff vs audit; new HTTP-related changes and branch conflicts.
- [x] Full `rg` search including indirect references, title-based search, string-based selectors and any hardcoded routes in tests.
- [x] Actual Files entry points for `openHTTPFile` (file browser, menu, Finder integration, app intents if present).
- [x] Any automation, sync, scripting or other local API clients that consume HTTP events/kinds/preferences.
- [x] Actual build/test commands and supported runtime dimensions/architectures at HEAD.
- [x] Existing snapshot encoding, archive inclusion/exclusion and orphan cleanup behavior with synthetic data.
- [x] Existing palette alias mechanism, shortcut dispatch and focus ownership for each host.
- [x] Crawl/AI sheet lifetime, cancellation and model observation semantics across reparenting.
- [x] All existing downloadable/exportable result actions after relocation.

Add discovered edges rather than treating this as exhaustive. For each: ID, exact source path/symbol/line, caller and callee, ownership/scope, side effect, serialized/security contract, impacted phase, test ID and verification status. Record negative findings only after searching. Update the register after every phase.

## Phase 11 updates

- `HTTPRequestExecutor.execute` → `SizeLimitingRedirectRunner.run` (`Panels/HTTPRequestExecutor.swift`): cancellation now decided under `gate` (`cancelRequested`, `transferStarted`). Callers unchanged: Send, Fetch, the crawler's robots.txt and page requests, lookups. A cancel before start ends as `HTTPClientError.cancelled` without a transfer (A60).
- No key, rawValue, file format, archive field or API payload changed (raw-ID guard over `git diff 0053bd7..HEAD`: clean). Text-only: README, five `docs/design` files, two comments and one Settings help string in `Sources/`.

## O4 updates

- New edge: `OverviewDetail` (Panels/WebStudio/Network) → `pane.networkInspector` (`path`, `snapshots`, `history`, `recording`), `pane.lookup`, `pane.lastResponse`/`canShowLastConnection`/`showLastConnection()`, `TunnelManager.shared`, `SavedTunnelRunner.shared`, `ProxmoxInventory.shared`, `NetworkHealth.shared.enabled`, `AppSettings.savedTunnels`/`proxmoxHosts`. All read-only; its buttons call `HTTPClientModel.show(_:)` only.
- `NetworkDestination` gained `.overview` and `Group.summary`; neither has a raw value or is saved. No key, rawValue, `.http`/env format, archive field or §2 ID changed.
- `NetworkOverviewSummary.swift` is Foundation-only and in the "Check input logic" list in `.github/workflows/build.yml`.
- No second `NetworkWatch` subscription: the one remains `NetworkInspectorModel.start()`.

## O3 updates (2026-12-16, from `806dfd7`)

- New edge: `SiteExplorerModel.pathTree` / `mapRevision` / `showInConsole(_:)` / `openInBrowser` ↔ `SiteMapView` (Panels/WebStudio/Explorer). `mapRevision` is bumped at each batch (open, robots, one sitemap, one fetched page, www move), never per path. Anything new that inserts into `SiteExplorerModel.tree` must call `mapChanged()`.
- Load as Request reuses `BuilderReplacementSource.consoleLoad` (A69); no new source, so the exhaustive source tests are unchanged.
- `ExplorerDestination` gained `.siteMap`; it has no raw value and is not saved (D-register: not a stored key).
- Crawl does not feed `SitePathTree`; the map shows only Console-found paths (A75).
- `SiteMapRows.swift` is Foundation-only and in the "Check input logic" list in `.github/workflows/build.yml`.
- No key, rawValue, `.http`/env format, archive field or API payload changed.
