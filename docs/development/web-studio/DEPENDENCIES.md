# Web Studio — dependency and compatibility register

**Status:** initial static audit; rev 2 source check on 14 Dec 2026 found no app-source drift between `4c5d393` and `main@087e037` (only `ui-qa/` changed), so D01–D32 links remain valid; D33–D40 added. Agent to verify at HEAD during Phase 0.  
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

## 2. Stable storage, contracts and keys

| Category | Preserve |
|---|---|
| Pane identities | `PaneKind.http`, `PaneContent.http`, `SidePanel.http`, `RailItem.http`, `SettingsSection.http`, snapshot `.http(url:historyID:)`, fixed `sidePanelHistoryID`, live UUIDs |
| Action IDs | `panel.http`, `split.http`, `http.send`, `http.sendField`, `http.save`, `http.history`, `explorer.run`, `explorer.complete`, `explorer.cancel`, `explorer.recall`; inventory all other existing IDs |
| Local API | `kind: "http"`, `http.sent`, current payload/schema, event scope/redaction, pane enumeration/split/lookup, API access policy |
| Modes | `.request`, `.explore`, `.lookup`; response `.body`, `.extract`, `.connection` (add `.headers` only) |
| Library | `httpSidebarContent`: history/collections/cache; `httpHistoryPlacement`: auto/shown/hidden; `httpLibraryWidth` (default 260); `httpCacheSendCookies` (Browser Visits cookie opt-in, default false) |
| Collections / response UI | `httpCollectionFolders`, `httpCollectionEnvironment`, `httpSecretVariables`, `httpResponseWrap` |
| HTTP settings | `httpRequestTimeout`, `httpFollowRedirects`, `httpMaxResponseBytes`, `httpRecordDiscoveredLinks`, `httpDownloadFolder`, `httpMaxDownloadMB`, `httpImagePreviews`, `httpCrawlPages`, `httpCrawlDepth`, `httpCrawlDelay` |
| IP / alerts | `ipLookupProviderTag`, `ipLookupMMDBPath`, `ipLookupASNMMDBPath`, `networkHealthNotifications`, existing Keychain account IDs and provider configuration |
| Files | Existing `.http` syntax, collection and environment JSON files including `http-client.env.json`, private env behavior, history/draft stores and archive schema |
| Screenshot IDs | `http-client`, `site-explorer`, `settings-http`, `settings-http-downloads`, plus all other referenced IDs identified at HEAD |

Check raw values and all persistence consumers before changing any enum. Archive coverage is a subset of settings; do not infer full coverage from this list. Avoid schema changes; if unavoidable, propose migration and rollback tests before implementation.

## 3. Phase 0 discovery queue (not yet verified)

- [ ] Current HEAD diff vs audit; new HTTP-related changes and branch conflicts.
- [ ] Full `rg` search including indirect references, title-based search, string-based selectors and any hardcoded routes in tests.
- [ ] Actual Files entry points for `openHTTPFile` (file browser, menu, Finder integration, app intents if present).
- [ ] Any automation, sync, scripting or other local API clients that consume HTTP events/kinds/preferences.
- [ ] Actual build/test commands and supported runtime dimensions/architectures at HEAD.
- [ ] Existing snapshot encoding, archive inclusion/exclusion and orphan cleanup behavior with synthetic data.
- [ ] Existing palette alias mechanism, shortcut dispatch and focus ownership for each host.
- [ ] Crawl/AI sheet lifetime, cancellation and model observation semantics across reparenting.
- [ ] All existing downloadable/exportable result actions after relocation.

Add discovered edges rather than treating this as exhaustive. For each: ID, exact source path/symbol/line, caller and callee, ownership/scope, side effect, serialized/security contract, impacted phase, test ID and verification status. Record negative findings only after searching. Update the register after every phase.
