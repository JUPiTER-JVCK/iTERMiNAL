# iTERMiNAL Web Studio — implementation specification

**Status:** proposed; implementation not started by this document  
**Audience:** coding agent, Swift/SwiftUI engineer, reviewer and QA engineer  
**Repository:** `JUPiTER-JVCK/iTERMiNAL`  
**Audit baseline:** [`4c5d3930f6f967fd8e60820105deab0145f4c12c`](https://github.com/JUPiTER-JVCK/iTERMiNAL/commit/4c5d3930f6f967fd8e60820105deab0145f4c12c) (December 14, 2026); prior design review at `85cbaeafcc389644552c4a076fad876611ed961b`.  
**Scope:** native macOS HTTP Client information architecture, adaptive presentation, cross-feature routing and compatibility; optional feature expansion after stabilization.

> **Rev 2 amendments (14 Dec 2026) — binding.** See [CLAUDE_CODE_PLAN.md](CLAUDE_CODE_PLAN.md) §1.4 for the full list and evidence. In short:
> 1. The baseline is `main@087e037`, which has no app-source drift from `4c5d393`. If P1 merges `fix/http-unsent-work`, the baseline is that merge.
> 2. Every route that replaces the builder goes through the pane's replace-confirmation (D33, A19, V47).
> 3. Local XCTest runs only in the `ui-qa/mirror.sh` copy under `/tmp`. Never run `xcodebuild test` on the real tree (A20).
> 4. `ui-qa` captures plus `check_frames.py` are the visual and interaction gate (V48).
> 5. Phase 10 is renamed **O1–O4** and runs after Phase 11 (A22).
> 6. Labels change through `title`, not `rawValue` (A23).
> 7. Keep `NetworkInspectorModel.start()` on the Network shell (D39).
> 8. Keep the published screenshot filenames (A21).
>
> Read this entire specification before implementation. Read [DEPENDENCIES.md](DEPENDENCIES.md), [VALIDATION.md](VALIDATION.md), [DECISIONS.md](DECISIONS.md) and [PROGRESS.md](PROGRESS.md). The earlier audit was a targeted static review, not a compiled call graph, runtime test or proof of defects. Reconcile every assumption with the checked-out HEAD and record differences. The proposed names, routes and file boundaries are design decisions, not existing APIs. Do not rewrite working systems merely to match these examples.

## 1. Mission and success criteria

Convert the existing HTTP Client into **Web Studio**, a native, terminal-first web and network investigation workspace. Keep its three primary destinations while replacing nested horizontal navigation with clear task-oriented destinations, contextual actions and adaptive navigators. Preserve every established workflow, including the recent adaptive request stack and library drawer. The result must feel like iTERMiNAL rather than a generic web application embedded in it.

The hierarchy should make it immediately clear where to compose a request, investigate a response, explore a website, diagnose a host, inspect the local machine and manage remote infrastructure. No task should require guessing which of multiple identically named history/connection sections contains the desired information. The user should be able to switch tasks without losing work, focus, history, running tasks or remote connections.

### 1.1 Non-goals and boundaries

- Do not replace the existing HTTP executor, parsers, crawler algorithm, SSH/tunnel managers, Proxmox clients, local API, persistence layer or terminal engine as part of a presentation refactor.
- Do not globally substitute `HTTP Client`, `http`, or `.http` with `Web Studio` identifiers. HTTP remains the protocol and internal identity.
- Do not invent extra top-level destinations, a new theme, a packet-capture engine, server filesystem browser, automatic discovery/scanning or new external service integrations.
- Do not add a new package dependency without an approved, documented need. Prefer existing SwiftUI/AppKit components and pure Swift helpers.
- Do not start requests, downloads, lookups, AI transmissions, SSH tests, tunnel connections or crawls merely by routing, appearing, resizing, restoring or opening the application. Preserve explicitly enabled existing image-preview behavior and existing network observation/service semantics; distinguish passive observation from external network I/O.
- Do not add Params, Auth, a graphical site map or a Network Overview to the core release. These are optional follow-on work in Phase 10. No placeholders for unfinished functionality in production UI.
- Do not change unrelated settings, Command Studio, other panels, global styling, default security policies, archive coverage or credential persistence. No personal hosts, tokens, cookies or live credentials in tests, screenshots, logs or commits.
- Honor current repo instructions, deployment target, native Swift/SwiftUI conventions, existing build scripts and x86_64/arm64 configuration. Verify build configuration rather than inventing targets or schemes.

### 1.2 Implementation process

Start on a dedicated branch such as `refactor/web-studio` (unless project instructions specify another). Do not commit to main, merge, push, release or change CI signing/security policy without authorization. Preserve unrelated work in the working tree. Each phase must be independently reviewable and reversible; prefer small commits/PRs. Run appropriate regression tests before and after each phase, not only at the end. Update the tracking files with exact evidence. If a phase requires macOS/Xcode and the environment cannot run it, record `NOT VERIFIED` or `BLOCKED`, not `PASS`. Stop for owner review at the end of each phase by default. Never use passing static checks as a substitute for a running SwiftUI build.

## 2. Target information architecture

### 2.1 Canonical hierarchy

```text
Web Studio (existing HTTP panel identity)
├── Requests
│   ├── Library [collapsible navigator / drawer]
│   │   ├── Collections
│   │   ├── Request History
│   │   └── Browser Visits
│   ├── Request [method, URL, Send/Cancel; saved request/environment context]
│   │   ├── Headers
│   │   └── Body [when method allows]
│   ├── Response [status, duration, size; context actions]
│   │   ├── Body
│   │   ├── Headers
│   │   ├── Extraction
│   │   │   ├── Overview
│   │   │   ├── Content: Readable Text, Headings, Tables, Metadata,
│   │   │   │            Structured Data, Forms, Records (dynamic)
│   │   │   ├── Resources: Links, Images, Media, Files,
│   │   │   │              Scripts & Styles, Addresses
│   │   │   └── Analysis: Query, AI Extraction / AI Results
│   │   └── Connection [hops, timings, TLS, certificates, security headers]
│   └── Context actions: Save, Compare Responses, Import/Copy Code,
│                        Environments, Explore Site, Inspect Data, Save Response
├── Site Explorer
│   ├── Console [existing terminal-style interaction]
│   └── Crawl [seed, configuration/confirmation, progress, results, Stop/Clear]
│       └── Results: Pages, Links, Images, Media, Files (existing applicable lists)
└── Network
    ├── Diagnostics
    │   ├── Host Lookup
    │   ├── IP Calculator
    │   └── Port Reference
    ├── Local Network
    │   ├── Interfaces
    │   ├── Routing Table
    │   ├── Neighbors [ARP (IPv4), NDP (IPv6)]
    │   ├── Sockets
    │   └── Activity Log
    └── Infrastructure
        ├── Assets
        ├── SSH
        ├── Tunnels
        └── Proxmox

Settings (existing app Settings)
└── Network Alerts [canonical preference; shortcut from Network]
```

After Phase 10 only, if approved: add Parameters and Authorization to the request editor; Site Map to Site Explorer; optionally Overview to Network. Until then, retain direct URL/header editing and the terminal site explorer. Crawl configuration, progress and results are states of one task, not three permanent tabs. Content/resources/analysis are groups, not extra pages. On compact layouts the same destinations are available via a menu or drawer.

### 2.2 Naming specification

Display labels below are canonical; underlying IDs and types stay stable. Use title case for navigational labels and existing system conventions for help text and sentence-style actions. Qualify ambiguous labels with visible context or accessibility names, rather than repeating the same word everywhere.

| Existing surface | Target display | Treatment |
|---|---|---|
| HTTP Client | Web Studio | Rail, menus, palette, pop-out, settings, docs |
| Request (primary tab) | Requests | Same `.request` mode |
| Explore | Site Explorer | Same `.explore` mode |
| Network Inspector | Network | Same `.lookup` mode |
| Endpoint | Host Lookup | Separate host lookup from HTTP response connection |
| Show last HTTP connection | View Last HTTP Connection | Contextual route to canonical Response → Connection |
| This Mac | Local Network | Group title, not another tab |
| Snapshot | No extra level | Direct destinations; retain source/status text |
| Interfaces | Interfaces | Preserve existing data |
| Routes | Routing Table | Preserve existing data |
| IPv4 neighbors | ARP (IPv4) | Neighbors representation |
| IPv6 neighbors | NDP (IPv6) | Neighbors representation |
| Connections by process | Sockets | Describe scope in subtitle; not a packet capture |
| IP / CIDR | IP Calculator | Preserve actual IP tools; use full accessible label |
| History (network) | Activity Log | Pane-scoped observations, not request history |
| Known Assets | Assets | Configured/observed relationships distinguished |
| Port Reference | Port Reference | Relocate to Diagnostics; not port scanning |
| SSH Diagnostics | SSH | Existing explicit diagnostic action |
| Forwards | Tunnels | Preserve session rules, on-demand and saved tunnels |
| Proxmox | Proxmox | Existing configured host inventory |
| Health | Network Alerts | Settings; not a comprehensive health score |
| History/Collections/Cache control | Library | One navigator |
| History (requests) | Request History | Keep storage scope |
| Cache / Browser visits | Browser Visits | Preserve legacy `cache` stored value |
| History Placement | Library Placement | Keep defaults key and values |
| Headers / Body in builder | Headers / Body | Under visible Request title; a11y Request Headers/Body |
| Body in response | Body | Under visible Response title |
| Headers disclosure in response | Headers | Dedicated response destination, count optional |
| Extract | Extraction | Keep `.extract` case |
| Text | Readable Text | Distinguish raw Body from extracted text |
| Meta | Metadata | Same data |
| Video & audio | Media | Same data |
| Scripts & styles | Scripts & Styles | Same data |
| Structured data | Structured Data | Same data |
| Query | Query | Preserve existing languages/output semantics |
| Take | Output | Clarify what is extracted |
| Ask… | AI Extraction… | Explicit proposal/consent action |
| Answer | AI Results | Preserve answer and answer rows |
| Crawl | Site Crawl / Crawl | Site Explorer destination; use Crawl Site for action |
| Crawled pages | Discovered Pages | Distinguish observed pages vs. configured candidates |
| Previews | Image Previews | Preserve opt-in and safety policy |
| Open in Data | Inspect Data | Retain Data panel destination; tooltip names it |
| Save… (response) | Save Response… | Save original response, not displayed truncation |
| Paste cURL | Import cURL | Existing import action |
| Copy as Code | Copy as Code | Keep explicit clipboard behavior; prior proposal “Generate Code” only if actual UX includes preview/generation step |
| Map This Site / Map site | Explore Site | Explicit existing map operation; not merely navigation |
| Open Address in IP / CIDR | Open in IP Calculator | Populate input without remote lookup |
| Clear Cache List | Clear Browser Visits | Explain browser cookies/pages are not cleared |
| Clear History (network) | Clear Activity Log | Only pane observation log |
| Clear History (request) | Clear Request History | Preserve pinned behavior |
| Compare Responses… | Compare Responses… | Same sheet/action |

Retain old terms as palette/search/help aliases where feasible (`HTTP Client`, `REST Client`, `Network Inspector`, `Endpoint`, `IP / CIDR`, `Explore`, `Cache`). Do not create duplicate visible actions. The palette already supports aliases (`PaletteAction.searchAliases`, verified rev 2, D37); use it rather than adding search code.

### 2.3 Navigation and visual rules

| UI surface | Purpose | Rule |
|---|---|---|
| Primary tab bar | Requests, Site Explorer, Network | Exactly three top-level destinations; compact selector if space demands |
| Navigator | Independent destinations | Grouped vertical lists, one selected destination at a time |
| Segmented control / `PanelChoice` | Representations of the same object | Body vs Headers, ARP vs NDP; compact if labels overflow |
| Inspector | Contextual detail | Optional temporary panel, not duplicate primary content |
| Disclosure | Supporting detail | Collapsible secondary details; never hide required actions |
| Chips | Filters, counts, tags | Do not use an overflowing chip strip as global navigation |
| Toolbar | Primary actions | Send/Cancel visible and stable; expose destination-specific actions only |
| Overflow menu | Secondary actions | Group actions; no hidden exclusive primary workflow |
| Settings | Persistent preferences | Route to one canonical control and preserve key |
| Status line | Actual observed state | Distinguish recorded data, unknown/stale/partial, running and disabled |

Use existing `Theme`, `PanelMetrics`, `PanelChoice`, `PanelChoiceOption`, `FadedDivider`, `PanelFit`, `Motion`, `PopOutButton` and appropriate tab/navigation styles. Match spacing, typography, color contrast, selection and focus conventions already in the app. Prefer monospaced text for URLs, addresses, headers, code, timing and console output, and system type for labels. Do not hardcode light/dark colors or imply security/health from color alone. Use tooltips and accessible labels on icons. Preserve reduced-motion behavior and keyboard interactions. Do not create nested navigation bars merely to make every category visible.

### 2.4 Layout wireframes (illustrative, not pixel specs)

Expanded Requests:

```text
┌─ Web Studio ──────────────────────────── [pop out] ─┐
│ Requests       Site Explorer       Network          │
├──────────────┬─────────────────────────────────────┤
│ Library      │ [Saved request · Environment]        │
│ Collections  │ GET [URL................] Send  […]  │
│ Request      ├─────────────────────────────────────┤
│   History    │ Request        Headers / Body        │
│ Browser      │ editable fields                      │
│   Visits     ├── resize ───────────────────────────┤
│              │ Response     200 · 124 ms · 2.4 KB   │
│ selected     │ Body | Headers | Extraction | Conn.  │
│ list/search  │ response content                     │
└──────────────┴─────────────────────────────────────┘
```

Expanded Network:

```text
┌─ Requests ── Site Explorer ── Network ──────────────┐
│ Diagnostics        │ Host Lookup                    │
│   Host Lookup      │ [hostname or IP........] Look Up│
│   IP Calculator    │ provider / source / privacy    │
│   Port Reference   │ address, DNS, certificate      │
│ Local Network      │ sections with observed data    │
│   Interfaces       │ and timestamps                 │
│   Routing Table    │                                │
│   Neighbors        │                                │
│   Sockets          │                                │
│   Activity Log     │                                │
│ Infrastructure     │                                │
│   Assets / SSH     │                                │
│   Tunnels / Proxmox│                                │
│ Network Alerts…    │                                │
└────────────────────┴────────────────────────────────┘
```

Compact presentation: keep one primary selector, a contextual destination selector, the selected editor/view and essential actions. Use the existing library drawer rather than permanently showing multiple sidebars. When height is limited, use the existing request/response switcher and unseen-result indicator. Never sacrifice URL editing or Send/Cancel for decorative controls. Test actual dimensions, minimum sizes and focus. Avoid multiple simultaneous drawers by default; focus returns to the initiating control when a drawer is dismissed.

## 3. Architecture and compatibility contract

### 3.1 Existing ownership (verified in audit)

`HTTPClientModel` is the stable pane identity and owns the request data, history/drafts, `SiteExplorerModel`, `IPLookupModel`, `NetworkInspectorModel`, `PageExtractionModel` and recent `HTTPLibraryState`. `PageExtractionModel` owns `SiteCrawler` and page assistant, and resets its crawler in `attach(_:)` based on a new response's host. `WorkspaceStore` resolves the assistant workspace by extraction object identity, and prunes history/drafts by live HTTP pane IDs. The shared side panel uses a fixed UUID; split panes restore IDs from `PaneSnapshot.http`. These relationships make reinitialization a data-loss and privacy risk.

Use a presentation-only `WebStudioNavigation` (or equivalent) with pane lifetime, one source of truth for each selection. Keep existing `HTTPPaneMode` (`request`, `explore`, `lookup`) and `HTTPResponseTab` (`body`, `extract`, `connection` plus new `headers` when implemented) as compatibility surfaces. Do not maintain unsynchronized parallel copies. If moving a property to a submodel, preserve published updates to all current observers and adapt bindings, not just getters. Preserve existing non-`@MainActor` model access where required by snapshots and API; isolate UI mutation appropriately without a global actor retrofit. Audit Combine subscriptions and captures; avoid retain cycles and duplicate subscriptions.

Conceptual target (not mandatory class names):

```text
WorkspaceStore / PaneNode / dock / pop-out
                     │ (same HTTPClientModel identity)
HTTPClientModel ─────┼── request executor, draft, history, collection, response
                     ├── pane-scoped navigation state
                     ├── HTTPLibraryState
                     ├── SiteExplorerModel
                     ├── NetworkInspectorModel + IPLookupModel
                     ├── PageExtractionModel + assistant (same identity)
                     └── crawl coordinator (one existing crawler, Phase 7)
```

Views render these models; shared infrastructure services remain owned by their existing managers. Changing SwiftUI view identity does not recreate a data model or change a service's ownership. Navigation is distinct from an explicit action that sends or operates on data.

### 3.2 Immutable compatibility boundaries

Preserve `PaneKind.http`, `PaneContent.http(HTTPClientModel)`, `SidePanel.http`, `RailItem.http`, `SettingsSection.http`, serialized kind `"http"`, `PaneSnapshot.http(url:historyID:)`, `HTTPClientModel.sidePanelHistoryID`, UUID history/draft scopes, `panel.http`, `split.http`, `http.send`, `http.save`, `http.sendField`, `http.history`, `explorer.run`, `explorer.complete`, `explorer.cancel`, `http.sent`, API payload shape and scope. Inventory additional IDs in Phase 0. Preserve `.http` files, environment filenames/schema, history/draft redaction, preference values and existing archive schema. Do not persist response bodies, tokens, cookies, crawl state, active tasks or secrets to implement navigation restoration. For new persisted UI preferences only, use safe optional values, unknown-value fallbacks and documented defaults; prefer ephemeral pane state unless persistence is required.

### 3.3 Routing contract

| Initiator | Destination | Data and side effect contract |
|---|---|---|
| Toggle/split/pop-out Web Studio | Existing intended pane | Reuse identity; no send |
| Browser network entry | Shared panel → Requests | Load spec; do not replay automatically |
| Browser visit explicit Fetch | Owning Requests → response | Preserve one fetch per confirmed action and opt-in cookies |
| Files / `.http` open | Shared panel → Requests → Library | Reveal collection, load first valid request if present; no send |
| History Load | Requests | Load saved/redacted fields; no send |
| Collection Load | Requests | Preserve file, index, named request, environment; no send |
| cURL import | Requests | Existing import/parser; no send |
| Console Load into Builder | Requests | Preserve intended URL and existing clearing policy; no send |
| Explorer command execution | Console | Explicit current command semantics, history/events |
| Extraction Load as Request | Requests | Existing load behavior; no send |
| Extraction Fetch (GET) | Requests → response | Explicit existing one-send behavior |
| Response connection summary | Requests → Response → Connection | Current response; no refetch |
| Network View Last HTTP Connection | Same pane → Requests → Connection | Use existing response; absent state is honest |
| Host/connection address action | Network → IP Calculator | Prepopulate address; no remote query |
| Explore Site (action) | Site Explorer → Console | Preserve explicit map operation; separate passive open route |
| Crawl Site (action) | Site Explorer → Crawl | Capture source, show proposal; no requests until confirmation |
| Inspect Data | Data panel | Same body/type/title/size eligibility |
| Open in #HEX | Existing bytes viewer | Preserve binary/certificate handoff |
| Network Alerts | Settings | Correct section, same preference/service |
| Errors/limits settings link | Settings | Same timeout/size preferences, no implicit retry |

For cross-pane routes, explicitly distinguish shared side panel from initiating split/pop-out pane. Never use a global “currently visible HTTP client” as a substitute for an owning pane. Any pending reveal/focus request must be consumed exactly once in the correct pane, including when previously hidden. Empty/invalid `.http` file routing is an edge case to investigate, not an established defect.

## 4. Phase 0 — Baseline and dependency mapping (mandatory)

**Goal:** verified starting point, no functional changes. **Depends on:** nothing.

0.1 Read repository instructions and recent changes; record current SHA, branch, working tree, target OS/architectures, tools and test availability. Compare audit SHA against HEAD (if available locally) and inspect new or changed HTTP-related code. The prior review found `HTTPClientLayout.swift` added after the first design audit; do not regress it.

0.2 Run repo-wide reference searches. Use `rg` or equivalent; inspect each hit and indirect callers, not merely search results. Store file, line/symbol, caller/callee, side effect, ownership, compatibility and test evidence in DEPENDENCIES. Search tests, scripts, docs, project.yml, build and screenshot workflows, menu/rail/dock/split/pop-out, settings/archive/sync, API events, app intents, automations, file open handlers and extension points.

```sh
rg -n 'HTTPClientModel|HTTPClientPaneView|HTTPPaneMode|HTTPResponseTab|HTTPRequestStack|HTTPLibraryDrawer|HTTPLibraryState|PanelFit' .
rg -n 'NetworkInspectorView|NetworkInfrastructureView|ConnectionTabView|LocalNetworkSnapshot|NetworkHealth|NetworkWatch' .
rg -n 'PageExtractionModel|SiteExplorerModel|SiteCrawler|CrawlView|ExtractSection|noteExplorer' .
rg -n 'panel\.http|split\.http|http\.sent|http\.send|SidePanel\.http|RailItem\.http|PaneSnapshot|allHTTPClients|httpClient\(withIdentifier' .
rg -n 'httpSidebarContent|httpHistoryPlacement|httpLibraryWidth|sidePanelHistoryID|pruneOrphanedHTTPHistory|networkHealthNotifications' .
rg -n 'loadNetworkEntry|loadBrowserVisit|loadIntoBuilder|loadRequest|openHTTPFile|libraryRevealPending|assistantWorkspace|openInData|openInBytes' .
rg -n 'HTTP Client|Network Inspector|IP / CIDR|Browser [Vv]isits|http-client|site-explorer|settings-http' .
```

0.3 Classify identifiers: display-only, compile-time symbol, serialized ID, storage/preference key, API contract, focus/route, runtime ownership, security behavior, screenshot filename, docs or tests. Record explicit preserve/change decisions. Search any new symbols discovered. Check whether HTTP-related consumers exist in automation rules, scripting, iCloud sync or app intents; no such consumer should be assumed present merely because the directory exists.

0.4 Inspect existing fixtures and validation pipeline; run the repository's current CI-equivalent checks with exact commands and outcomes. Capture known failures without “fixing” unrelated behavior. Use synthetic fixture data, no actual credentials. Capture baseline screenshots for full, narrow, short and pop-out views when macOS is available.

0.5 Create a legacy compatibility fixture: old workspace snapshot(s), multiple distinct pane/history IDs, fixed side-panel ID, draft/history, legacy library keys, shortcut override, harmless sample collection/env, archive and local API request/event fixtures. Avoid copying real user data. Verify baseline restoration and test pruning only against isolated temporary directories/settings.

**Deliverables:** updated DEPENDENCIES, VALIDATION, DECISIONS and PROGRESS; baseline screenshots/log links or explicit blockers. **Gate:** each critical contract has a source and planned test; known failures and environment blockers recorded. No refactor code until baseline reviewed. If baseline tests unavailable, seek owner approval for source-only phases; no release on unverified behavior.

## 5. Phase 1 — Presentation naming and compatibility

**Goal:** new terminology, stable internal identity. **Depends on:** Phase 0 gate.

1.1 Use `RailItem.http.title` as the central application-wide title provider where appropriate. Add a small presentation namespace only if needed for other labels. Keep raw enum values/IDs independent of titles. Update `RailModel.swift`, `CommandPalette.swift`, `ShortcutCatalog.swift`, `iTERMiNALApp.swift`, `PoppedPanes.swift`, `SettingsSection.swift`, `HTTPClientSettingsView.swift`, `HTTPClientPane.swift`, Browser handoff label, relevant help/accessibility/menu strings and current docs. Check dock, pop-out, workspace/panel selection, shortcuts and settings for derived title providers to avoid duplication.

1.2 Implement primary labels Requests, Site Explorer, Network and rename existing Browser Visits/Library copy where it reflects existing behavior. For labels whose feature is not yet relocated, delay the change or use accurate interim wording. Do not claim an unavailable destination. Use old search terminology as aliases where supported; ensure shortcut lookup still uses original action IDs.

1.3 Do not change API kind/event names, history or draft scope IDs, preference keys, `.http` files, screenshot asset IDs or settings section raw identity. Do not reset defaults. Keep old settings/help search discoverability. Replace only display strings that actually identify the workspace, not protocol names.

1.4 Update relevant test expectations to the new labels while retaining compatibility assertions. Test menu and palette action, rail pin/order, keyboard override, split, dock, pop-out, settings route and legacy workspace restore.

**Gate:** all intended display surfaces agree, legacy labels still searchable where implemented, no raw-ID or persistence changes, no unintended sends, compile and relevant regression checks pass or are explicitly blocked. **Rollback:** revert presentation commits without touching persisted state.

## 6. Phase 2 — Pane-scoped navigation and routing

**Goal:** typed routing independent of view construction. **Depends on:** Phase 1.

2.1 Inventory existing `@Published` and `@State` selection properties and their lifetime. Define pane-scoped selections for primary mode, network destination, request editor destination, response tab, extraction selection (prefer existing extraction model), explorer subdestination and pending library/focus reveals. Preserve current library state model. Keep layout preferences separate from domain data.

2.2 Suggested type shapes (adapt to Swift conventions; introduce only supported cases):

```swift
enum NetworkDestination: String, CaseIterable {
    case hostLookup, ipCalculator, portReference
    case interfaces, routingTable, neighbors, sockets, activityLog
    case assets, ssh, tunnels, proxmox
}
enum SiteExplorerDestination: String, CaseIterable { case console, crawl }
enum RequestEditorDestination: String, CaseIterable { case headers, body }
enum WebStudioDestination: Equatable {
    case requests
    case response(HTTPResponseTab)
    case network(NetworkDestination)
    case siteExplorer(SiteExplorerDestination)
}
```

Add destinations only when backed by real functionality. Preserve `HTTPPaneMode` and `HTTPResponseTab` as the published source of truth during transition, or supply tested compatibility accessors/bindings. An exhaustive enum switch must compile and handle any new case. Consider a small pure route transition model testable without SwiftUI. No second unsynchronized selection model; no `@StateObject` recreation of existing domain objects in views.

2.3 Introduce pane-owned navigation helpers such as `showRequests`, `showResponse`, `showNetwork`, `showIPCalculator(address:)`, `showSiteExplorer`, `revealLibrary`. They should only change selection, populate explicitly requested local fields or enqueue focus/reveal requests. Preserve explicit actions (`send`, `mapSite`, `loadBrowserVisit`, extraction Fetch) as separate calls. No `onAppear`/selection-triggered external operations.

2.4 Adapt all known routes from §3.3 incrementally, using the current model callbacks rather than global replacements. Preserve cross-pane target and load/send semantics. Test routes from each starting primary mode; test two distinct panes and the shared side panel, including a popped-out pane. For file opening, explicitly route Requests even if there is no valid first request; reveal the library once and show an appropriate empty/error state. Avoid editing/discarding unrelated drafts unexpectedly; preserve baseline load behavior and document any intentional improvement.

2.5 Preserve focus semantics: URL focus when arriving at Requests when appropriate, not when a Library reveal should receive focus; console focus and quick reference strip only while console owns focus; drawer dismissal returns focus; hidden request shortcuts inactive. Review lifecycle and Combine forwarding, main-thread mutation, route reentrancy and view changes. Pending routes cannot be lost when view hasn't mounted.

**Gate:** every supported route has a single destination, correct pane identity, predictable focus and request counts; switching does not reinitialize domain models. Preserve layout state where baseline supports it. **Rollback:** keep legacy mode bindings and routes until all new callers pass tests; revert cohesive route commits.

## 7. Phase 3 — Network workspace flattening

**Goal:** one grouped network navigator, independent tools, no redundant connection view. **Depends on:** Phase 2.

3.1 Refactor `NetworkInspectorView.swift` into a shell, navigator and detail views (file splitting optional). Eliminate its current `Section` picker and nested Infrastructure picker as navigation layers, after all destinations are accessible. Use grouped selection and compact menu/drawer; a selected row shows current state and accessibility label. Preserve previous destination while switching primary tabs if state is pane-owned.

3.2 Host Lookup: reuse `IPLookupView` and `IPLookupModel`, including resolver/DNS results and baselines, certificates, provider choices, caches, privacy notices, local vs remote providers and error states. Do not make a lookup on navigation. Replace Endpoint's toggle that presents `ConnectionTabView` with an explicit `View Last HTTP Connection` route to Requests → Response → Connection. Use same pane's `lastResponse`; show disabled action or clear absent state if no response. Connection information remains available through canonical response view. Preserve address handoff into IP Calculator from both host lookup and response connection (where available), with input populated and no new remote query.

3.3 IP Calculator and Port Reference: reuse `IPAddressToolView`, the existing `ByteToolsModel`, `BTStyle` and address set operation. Verify available CIDR/address features before renaming; preserve input and calculations. Port Reference reuses existing catalog and search; retain warning that common port assignments are not verified listening services. No scan feature.

3.4 Local Network: reuse `LocalNetworkSnapshot` and model readings. Map Interfaces, Routing Table, ARP/NDP and Sockets to explicit selections; maintain timestamps, source commands, status, stale/partial/permission-denied/unavailable states and explicit Refresh. ARP/NDP are representations within Neighbors. Sockets subtitle explains per-process visibility limits. Do not start refresh on switching, add periodic polling or change existing read-only commands. Test stale results, no entries, permissions, and overlapping refresh protection.

3.5 Activity Log: preserve `NetworkInspectorModel` recording toggle, pane-scoped 100-entry in-memory cap, gap markers, timestamp/order, clear scope and HTTP success/failure observations. Do not accidentally subscribe more than once to `NetworkWatch.observedPath`, stop observations when navigating away, or convert log into packet capture. Maintain original observation start semantics; any intentional lifecycle change requires review. Use existing start guard and test reappearance/recording transitions.

3.6 Infrastructure: extract detail content of `NetworkInfrastructureView` rather than instantiate nested wrappers for each row. Retain `WorkspaceStore.shared`, `TunnelManager.shared`, `SavedTunnelRunner.shared`, `ProxmoxInventory.shared`, `NetworkHealth.shared` and existing owners. Preserve search, selected host and resource state where appropriate; move view-local selection to pane-owned presentation state only as needed. Do not persist live handles or duplicate managers.

- Assets: preserve configured versus observed relationships and missing-host/stale/partial disclosures.
- SSH: select saved host, retain explicit test action and connection-settings link. No test on navigation; preserve existing authentication/trust behavior.
- Tunnels: distinguish session rules, on-demand and saved background tunnels. Preserve existing Start/Stop/Close behavior and truthfulness of listener status. Switching pages, closing a drawer or popping out must not disconnect an existing shared tunnel. Respect existing actual session teardown policy.
- Proxmox: preserve configured host selection, explicit resource refresh, partial/stale/unknown status and connection-settings link. No automatic refresh on navigation.

3.7 Network Alerts: move only existing preference controls to a canonical Settings destination consistent with settings taxonomy (agent should inspect current Settings before choosing exact subpage). Preserve `networkHealthNotifications`, `NetworkHealth.setEnabled`, notification permission and service lifecycle. Add an explicit link from Network. Do not expose a second independently managed toggle. Preserve existing connections settings links using `SettingsNavigator`.

**Gate:** all original tools reachable; no nested independent tool tabs, duplicate connection view or duplicate subscriptions. Existing lookup, local snapshot, port catalog, inventory, health and SSH lifecycle tests pass; route/settings and no-side-effect tests added. Visual verification in compact/expanded hosts. **Rollback:** revert navigator extraction as a unit; preserve shared service ownership.

## 8. Phase 4 — Requests and Library

**Goal:** clearer editor/library separation without losing recent adaptive layout. **Depends on:** Phase 2; sequentially after Phase 3 by default.

4.1 Retain `HTTPRequestStack`, `HTTPLibraryDrawer`, `HTTPLibraryState`, `PanelFit` and existing drawer focus/resize logic. Inspect the current `HTTPClientPane.swift` compact toolbar, `HTTPClientLayout.swift`, builder and library controls. Do not restore old fixed HSplit/VSplit layout or add arbitrary width breakpoints.

4.2 Present one Library navigator with Collections, Request History, Browser Visits. Reuse `HTTPCollectionsListView`, `HTTPHistoryListView`, `HTTPCacheListView` and their existing search, selection, loading, context menus and row behavior. Prefer grouped selectable headings with one active list; if collapsible sections are used, avoid multiple independently scrolling large lists inside another scroll view. Preserve existing stored `httpSidebarContent` values `history`, `collections`, `cache`; `httpHistoryPlacement` values `auto`, `shown`, `hidden`; `httpLibraryWidth` (baseline default 260, current tested limits in PanelFit). Do not rename persisted keys just for label changes. Unknown values must fall back safely. Preserve shared-vs-pane preference semantics unless owner approves a migration.

4.3 Preserve HTTPLibraryState history/visit/request selection and search queries. Verify collection expansion state and move to appropriate presentation state if needed for navigation continuity. Preserve selected-row vs Load/double-click/Return distinction; collection/history load never sends. Browser visits are a visit log, not a response cache. Preserve explicit cookie inclusion and refetch behavior, and distinguish clearing list from clearing browser data.

4.4 Request editor: add clear Request label; keep method, URL, Send/Cancel, saved file/dirty state and environment visible in a logical order. Use Headers/Body representations only if it improves space and preserves editable content. Body availability must follow existing method rules; custom methods remain available. Preserve enabled/disabled headers, suggestions, content-type synchronization, JSON formatting/validation, placeholder behavior, body text and body-file references. If editor sections change intrinsic height, maintain `naturalHeight`/`PanelFit.stack` calculations. Do not add Params/Auth editors yet.

4.5 Secondary actions: keep Save, Save to Collection, Compare Responses, Import cURL, Copy as cURL, resolved-variable copy, Copy as Code, Environments and Explore Site accessible. Preserve current explicit disclosure/sensitive-value safeguards and semantics. Do not change clipboard action into an ambiguous generation action without implementing a corresponding preview. Compact toolbar must preserve Send/Cancel and URL editing, and actions must not be focusable from hidden views.

4.6 Collection workflows: retain `.http` parsing, named requests, chaining, import Postman collection/environment, folder permissions/security scopes if used, file read/write behavior, enabled-header persistence limitation, host-scoped Keychain secrets, environments and save/delete confirmation behavior. Test `WorkspaceStore.openHTTPFile(at:)`: existing and new collection, valid/empty/invalid file, narrow drawer, panel initially hidden and every primary mode; confirm appropriate route, collection and no send. Preserve opening file from all actual entry points discovered in Phase 0.

**Gate:** all previous actions and saved data available; library preferences compatible; request/response adaptive stack intact; local fixture verifies load versus send and explicit browser cookies; tests include draft, history, templates, imports, keyboard, compact focus. **Rollback:** no file format or key changes; revert view commits without migration.

## 9. Phase 5 — Response workspace

**Goal:** explicit Body, Headers, Extraction and Connection views. **Depends on:** Phase 4.

5.1 Add `.headers` to `HTTPResponseTab` and update every exhaustive switch, `CaseIterable` consumer, screenshot driver and layout min-height calculation (especially `HTTPRequestStack.responseNeeds` or equivalent in current source). Preserve raw values of existing cases. Separate response status line (code, duration, size, protocol/connection summary if recorded) from destination control. Keep media type and redirect target visible when useful, with existing redaction/policy. At narrow width use existing adaptive `PanelChoice`; never truncate essential status to fit fixed-size tabs.

5.2 Create dedicated response Headers view using existing header sequence; preserve duplicates (including multiple Set-Cookie), ordering as provided, original value representation and text selection. Add case-insensitive name/value search and copy with existing policy; do not log raw values, add new persistence or expose hidden/redacted information. Header count and no-results/empty states are distinct. Remove old duplicate disclosure only when canonical view is accessible. Do not convert header list to dictionary. Verify rendering of long values, duplicate names, Unicode and empty values; no assumptions about wire order beyond existing model.

5.3 Body: preserve formatter, loading/error/empty states, cancellation, text Find (⌘F when focused), wrap, truncated render notice, original response saving, binary/no-preview/image decode policy and #HEX handoff. Keep current Data format/size detection; eligible JSON/YAML/TOML including JSON Lines route to Data using same body and format. Never present truncated display as full body; no automatic decoding or image fetch when previously gated.

5.4 Connection: keep `ConnectionTabView` as canonical detail for the selected response. Organize recorded protocol, TLS, address, redirect hops, timing waterfall, certificate chain/trust and security headers into understandable sections; do not fabricate timings or trust, convert unknown into zero, or imply security notes are a grade. Preserve TLS chain/PEM/DER/PKCS #12 export, fingerprint copy and #HEX handoff. Ensure network-to-connection and connection-to-IP routes return to same pane. Provide helpful absent state for incomplete measurements.

5.5 Actions: Save Response, Inspect Data, Compare Responses and other eligible response actions must be accessible independent of which response representation is selected (where data exists). Preserve comparison snapshot semantics, no re-send, existing error help to Settings. Separate actions from tabs and keep the main response status stable when switching. Ensure sending/cancel/error transitions do not present stale data as a new response; follow current model semantics and document any approved change.

**Gate:** compilation of all enum switches; duplicate header and redirect/timing tests; body/format/binary/export tests; cross-panel Data/#HEX checks; one response per explicit send; no unexpected network/decoding. **Rollback:** retain old `.body`/`.extract`/`.connection` values; revert new header view and switch changes together.

## 10. Phase 6 — Extraction navigation

**Goal:** content-aware grouped navigation and stable AI/data integration. **Depends on:** Phase 5.

6.1 Use existing `ExtractSection`, `PageExtractionModel.chips(for:)` or equivalent available-category logic to drive grouped entries and counts. Preserve associated `.records(Int)` identity, multiple record sets, `.addresses`, `.ask`/`.askAnswer`, `.crawl`/`.crawledPages` until moved. Display only applicable categories for current response type (HTML, JSON, XML, CSV, text, binary as supported); an unavailable selection must fall back to Overview or a valid existing choice. Distinguish zero matches from unsupported. Use existing selected section/model; do not duplicate extracted data or regenerate parsing on navigation.

6.2 Replace horizontal chip-strip navigation with grouped navigator on sufficient width; compact selector/drawer otherwise. Avoid a permanent second sidebar in an already narrow response area. Group Content/Resources/Analysis per §2.1; dynamic counts and stable selection. Maintain overview shortcuts and all result tables, links, images, media, files, metadata, structured data, forms, text modes and addresses as supported. Preserve filter, selection, table index, query state, download/export and context menus. Clear or retain selection in accordance with response change behavior, not merely view reconstruction.

6.3 Preserve CSS, JSONPath, XPath and other currently supported query modes, query output/Take semantics, error/empty messages, filtering, row selection, copy and export. Preserve explicit download proposal, progress/stop controls, file-size and origin restrictions, image preview choice/policy and appropriate loading state. Keep `Open in Browser`, `Load as Request` and explicit `Fetch (GET)` routing; no implicit request when selection changes.

6.4 AI Extraction: keep the exact existing `PageExtractionModel` identity owned by HTTPClientModel; `WorkspaceStore.assistantWorkspace(for:)` resolves ownership through that identity. Preserve page/response snapshot, proposal content, user consent, provider selection and workspace-scoped routing; never send on tab open. If response changes between proposal and confirmation, verify original source remains accurately represented or invalidate proposal with an explicit message; do not silently send a different page. Preserve assistant result/error/cancel behavior and existing redaction policies. Test two workspaces with different fake provider configurations, shared panel vs split pane, navigation away/back, and no transmission without confirmation.

6.5 Keep existing crawl UI operational until Phase 7 route and ownership are ready. Extract reusable presentation as needed, but don't create a second crawler or hide existing crawl progress. Temporary labels must match actual location. Check all sheet presentation bindings and their ownership; moving a view must not silently dismiss active confirmation/progress or trigger a second operation. Decide explicit lifetime for sheets that are intentionally scoped to a destination and document it.

**Gate:** every supported extraction result reachable, dynamic record identity retained, all existing query/export/download workflows intact, correct workspace provider, no extra external requests or silent AI transmission. **Rollback:** restore old chip navigator using same model if needed.

## 11. Phase 7 — Site Explorer and crawl lifecycle

**Goal:** consolidate site-wide investigation without coupling active crawls to the current response view. **Depends on:** Phase 6. **Risk:** highest lifecycle change; separate PR/review recommended.

7.1 Preserve `SiteExplorerModel`, `SiteExplorerView`, command grammar and transcript, quick-reference integration and existing published-path mapping semantics. Add Console and Crawl destinations to the same Site Explorer shell; no Site Map until Phase 10. Maintain the terminal prompt, typed `open`, `get`, `ls`, `cd`, `tree`, `help` and all other actual supported commands, command history, tab completion, Escape, progress/cancel and `QuickReferenceModel.noteExplorer(...)`. Preserve delayed focus handling only while Console is active and prevent delayed tasks from stealing focus after departure. Continue routing explorer history/event recording and `loadIntoBuilder` to owning HTTP client. Do not imply URL paths are server filesystem directories.

7.2 Inspect `PageExtractionModel.attach(_:)`, `proposeCrawl(settings:)`, `confirmCrawl(limits:settings:)`, `SiteCrawler.start`, `stop`, `reset(keepingSite:)`, generation-based publishing, `CrawlView`, `CrawlConfirmSheet` and result actions. Today the crawler lives inside extraction and `attach` calls reset for a response host; confirmation reads mutable current response/page. A presentation move alone does not solve lifecycle and seed consistency. Retain one crawler instance while transitioning; use an adapter or move ownership once, with explicit injection of the same crawler, never two parallel crawlers. Keep result actions, downloads/exports, sheet/progress and observation forwarding connected even when Extraction isn't visible.

7.3 Capture an immutable in-memory seed when proposing a crawl: response identity (use current stable identity or explicit ID, not an assumed unique timestamp), final URL, extracted page/link set, observed status, byte count, duration and source pane identity. Validate proposal eligibility using current limits and existing policy; capture sufficient information to start exactly the proposed crawl, not mutable current response. Confirmation must either use the captured seed or explicitly invalidate stale proposal; recommended capture original seed for a consistent confirmation. Never persist seed/response to disk. Use actual existing page extraction type, not a guessed type name. Existing limit clamping/default persistence must remain unchanged. Move selection on confirmation to the canonical Site Explorer → Crawl destination.

7.4 Decouple crawl lifecycle from response attachment. Adopt the following deliberate policy change (owner sign-off required at phase review): running and completed crawl data remain bound to their seed, not silently reset by a subsequent response, even if a different host is fetched. Display original origin/seed on Crawl; never imply results are about the current HTTP response. When a different site is opened in Console, continue showing the original crawl with explicit source and allow switching via explicit action. Maintain one active crawl per HTTP pane. Disable or explicitly resolve a new proposal while running; no silent cancellation. After completion, replacing existing results requires a clear New Crawl action/confirmation. Keep Clear explicit; no background restart after relaunch.

7.5 Lifecycle table:

| Event | Required outcome |
|---|---|
| Switch primary destination or collapse/popup panel | Same crawler, no extra requests or cancellation |
| New HTTP response while proposal is open | Original seed used or proposal explicitly invalidated; never silently retarget |
| New HTTP response during active crawl | Existing run continues under original scope |
| Same/different host response after crawl | Existing results retained until explicit new run/clear |
| Change Console site | Does not relabel or automatically replace crawl |
| Confirm crawl | Exactly one start, using the approved seed and clamped limits |
| Stop | Cancel promptly; prevent stale task generation from publishing into replacement run |
| Clear | Explicit clear with documented active-run policy; no orphan task |
| Close owning pane | Follow verified ownership policy; cancel and release truly disposed pane-owned crawl; hiding/moving is not closing |
| Quit/relaunch | No automatic restart; no new response-body persistence |

7.6 Preserve crawler restrictions: current same-site/origin/directory policy, robots.txt, redirects, HTTPS/loopback restrictions, request limits, depth, delays, cancellation and export/download checks. Do not broaden allowed URLs or alter user-agent/credential/cookie behavior. Use existing fixture server and controlled URL counts to prove no new network operations on navigation. Test same and different host response attachment, repeated confirmation, stop/restart generations and view changes. Confirm result row Fetch, Load, Browser, copy, download/export still target correct owner after relocation.

7.7 Presentation: show origin and scope, state (not started, awaiting confirmation, reading robots, running, stopped, finished, error), progress, Stop, New Crawl, Clear and result categories. Keep configuration as an explicit proposal/confirmation sheet or contextual form; it is not a separate permanent tab. Avoid multiple sources of truth for progress. Allow opening a crawl from Extraction via Crawl Site; navigate to Site Explorer and preserve confirmation content even if previous view unmounts. An empty Crawl view should explain how to seed from a fetched eligible response; do not fetch merely because the user opened it. If adding a direct seed workflow later, separately validate explicit fetch and proposal semantics.

**Gate:** one crawler per pane, consistent seed, no unintended traffic, explicit lifecycle behavior documented and tested, original console commands/quick references preserved, no lost result actions/sheets, macOS view smoke test. **Rollback:** revert cohesive ownership/routing/policy changes together; retain old extraction location until new route passes tests. Do not leave dual active crawler owners.

## 12. Phase 8 — Adaptive layout and dynamic interaction

**Goal:** support the existing host sizes and iTERMiNAL's space-efficient design. **Depends on:** Phases 3–7.

8.1 Use the real hosts: `PaneTreeView.swift` split-pane leaf, `DockRegionView.swift` docked side panel, `PoppedPanes.swift` pop-out and existing panel reparenting paths. Preserve `HTTPClientPaneView(model:)` integration entry point and same model when docking/undocking. Test two panes plus shared panel. Use existing `HTTPClientLayout.swift`, `PanelFit`, library drawer and `PanelChoice` instead of independent geometry rules. Baseline pure checks use 600/601 pt split boundary and library minimum 240, maximum 320, response minimum 360; verify HEAD before adopting these numbers. Preserve manual resize clamping, default reset and placement values.

8.2 Define responsive policy in pure/testable layout helpers: narrow width → compact primary selection and contextual menu/drawer; sufficient width → visible navigator/detail; short height → existing request/response switcher/summary; tall → adjustable stack. Use measured available width/height rather than fixed window assumptions. Preserve focused drawer behavior, unseen response indication and natural request height. Avoid horizontal clipping of long URL, saved request names, method names, headings or action labels; use safe truncation with accessible full values, and overflow for secondary actions.

8.3 Standard and Focus presentations: hide supporting navigator(s) without clearing state. Request Only / Response Only may reuse current short-height switching if appropriate. Side-by-side Request/Response and contextual inspector are proposed enhancements; implement only if existing layout supports a clean, tested extension and owner approves; otherwise document deferral to optional follow-up, not incomplete core functionality. Do not add a second connection view or duplicate model for the inspector. Provide a straightforward return to Standard. Respect reduced motion, keyboard focus, VoiceOver, text contrast and light/dark themes.

8.4 Verify the layout in realistic content conditions: empty response, error, request pending, huge headers/URLs, bodyless methods, body editor with JSON, dirty collection and environment, extraction with many categories, active crawl, local snapshot, running tunnel. Test minimum/maximum supported host dimensions and resize across breakpoints; examples 280, 360, 600/601, 900, 1200, 1400 pt (only supported sizes; record actual bounds) and short/tall heights. Check drawer close via Escape and outside click where implemented, focus restoration and no surprise send. No view-state transition should cancel domain tasks or reset input.

**Gate:** existing `checkPanelFit` coverage and new layout boundaries pass; visual evidence for each host/size and theme, no inaccessible primary action or focus regressions, no model recreation. **Rollback:** revert new presentation modes separately; keep baseline layout logic and keys intact.

## 13. Phase 9 — Cross-application integration and security gate

**Goal:** validate every dependency before release. **Depends on:** Phases 0–8. Refer to DEPENDENCIES and VALIDATION for executable scenarios.

9.1 Browser: verify `NetworkEntryActions.sendToHTTPClient` loads captured spec in `panelHTTPClient` then opens `.http` (no replay), from all modes and hidden panel. Preserve capture limitations, browser visit log, explicit cookie inclusion, one refetch, cancellation and response/event behavior. Browser's own Network view remains independent and must not be renamed to Web Studio Network. Existing browser cookie/page state not cleared by clearing Browser Visits.

9.2 Workspace persistence: retain `PaneSnapshot.http(url:historyID:)`, live pane IDs and side-panel fixed UUID. Verify old snapshot/backup restores, dock layout/order, rail pin/order, pop-out move/return and custom shortcuts. Verify `WorkspaceStore.pruneOrphanedHTTPHistory()` only prunes intended orphan scopes against temporary data; no new UUID merely on view/route change. Preserve current URL/draft restoration precedence and redaction. History is scoped per pane; never combine histories or alter pinned behavior. Avoid persisting new sensitive data.

9.3 Local API: verify `APIRouter` split kind `"http"`, describe/list pane kind and ID, `httpClient(withIdentifier:)`, `allHTTPClients`, `http.sent` subscriptions/payload/redacted URL and event ownership. Check actual event behavior for success/failure/explorer GET and avoid adding extra events for load/navigation. Keep local API access policy and transports unchanged. Inspect scripts/automations/app intents for any additional consumers discovered in Phase 0; test applicable contracts, do not claim unverified consumers exist.

9.4 Files/collections, Data and #HEX: verify `.http` open/load/save/delete/import and environment/chain behavior, file opening from real entry points, response Data format eligibility, original body save, binary/certificate #HEX handoff and export formats. Preserve other panel Save/Find and focus shortcuts. If changes touch shared Bytes helpers, run EvidenceTests, including preservation and read-only behavior; prefer no shared parser modifications.

9.5 Settings and archives: preserve `SettingsSection.http`, relevant `SettingsNavigator` routes, connections/settings error links and Network Alerts preference. Verify existing HTTP, crawl, download, image-preview and IP provider settings/default/reset behavior; verify `WorkspaceArchive` exports/restores its existing subset only, optional compatibility fields and exclusion of history/response/secrets as currently designed. Inspect sync/export paths for actual keys. No archive schema expansion without approval; use old archive fixtures to test compatibility.

9.6 Security checks: run synthetic credential redaction and draft reload, environment host restriction and Keychain storage tests, explicit browser cookie choice, provider private/local/reserved IP restrictions and local-only modes, image preview/decode consent, AI extraction provider/consent, crawl/download scope/limits, HTTPS policy, TLS trust/unknown status, SSH test explicit activation, remote manager ownership and no hidden shortcut requests. Preserve exact current behavior, including permitted loopback HTTP and existing explicit preview settings; never weaken it to simplify UX. Use fake providers, local HTTP/SSH fixtures and synthetic secrets. Review logs, screenshots, archives, preferences and new code for inadvertent sensitive data retention.

9.7 Keyboard and accessibility: check default and customized `panel.http` shortcut, `http.send`/`http.sendField`, `http.save`, `http.history`, explorer Return/Tab/Up/Down/Escape, response Find and app-level menu shortcuts. `⌘Return` in Network/Crawl/hidden Request must not send draft. `⌘S` must not intercept #HEX/Data/File saving or unrelated focused panes; keyboard focus should follow current owner. Check VoiceOver names/selected states, keyboard-only reachability, contrast, reduced motion and disabled/unknown semantics.

**Gate:** critical/high tests PASS, no unexpected requests or privacy/compatibility regressions, existing failures distinguished from new failures, all integration matrix rows accounted for. Any required test not run is a release blocker unless owner explicitly changes the requirement with documented justification (security/data-loss failures not waived). **Rollback:** revert failing phase or fix in a scoped commit; do not remove compatibility tests to pass CI.

## 14. Phase 10 — Optional feature expansion (after core release gate)

**Ordering:** although numbered 10 to preserve the original roadmap, execute only after Phase 11 core stabilization/release verification and explicit owner approval. Implement independently, rerun applicable Phase 9/11 gates after each feature. Never ship unfinished tabs.

10.1 Parameters editor: a bidirectional UI for URL query items, not a second source of truth. Preserve raw URL editing, duplicate keys, order, empty vs absent values, percent encoding, fragments, separators and environment placeholders; avoid lossy URLComponents round trips for unrepresentable values. Define disabled row behavior (ephemeral until approved storage), conflict policy on raw edits and error messages. No automatic sends or silent normalization; verify import/export, `.http` round trip, draft/secret redaction and prepared request equality using fixtures. Add Parameters tab only when functional.

10.2 Authorization editor: support No Auth, Basic, Bearer and API Key initially if approved. Generate existing header/query data through existing preparation and host-restricted secret infrastructure; never store plaintext credentials in a new preferences field, draft, archive or collection. Define explicit handling for manual Authorization/API key fields, duplicates, removing generated auth vs user-authored fields, redirect/host restrictions, resolved vs unresolved copy/export and redaction. Do not silently overwrite existing credentials. Test secrets in each representation and no additional leakage; introduce Auth tab only after security review.

10.3 Graphical Site Map: reuse existing `SitePathTree` and site model where feasible; map is a projection of discovered URL paths, not verified filesystem. Share current site/path with Console and handle root/site changes, path encoding, missing/unknown paths and unsupported schemes according to existing model. Tree navigation itself should not fetch unless an explicit operation currently does so. Provide explicit Load as Request, Open in Browser, Copy URL and Show in Console; preserve no-send routing. Use existing explorer/crawl provenance rather than assuming all observed links belong to published map. Test console→tree and tree→console synchronization and keyboard navigation; add Site Map destination only when complete.

10.4 Optional Network Overview: only consume already recorded state (local path, existing interfaces/inventory/tunnel status, latest observation, last response), distinguish unknown/stale and no recording, provide shortcuts to canonical destinations. No auto lookup, refresh, polling or scanning; avoid duplicating existing pages. Owner may decline this feature.

**Gate per feature:** owner-approved scope and design, migration/security review, explicit tests and real macOS verification; repeat integration/release gates before delivery. **Rollback:** separate PRs and reversible UI additions; no core dependency on optional features.

## 15. Phase 11 — Release validation, documentation and cleanup

**Goal:** auditable, working core release. **Depends on:** Phase 9; repeat after approved Phase 10 additions.

11.1 Extend existing `Tests/Networking` target with focused tests (suggested `WebStudioNavigationTests`, `WebStudioCompatibilityTests`, `WebStudioIntegrationTests`, `WebStudioLifecycleTests`, `WebStudioLayoutTests`; group by current conventions). Add pure layout/navigation cases to existing `scripts/input-logic-check/main.swift` where appropriate; update explicit Swift source list in `.github/workflows/build.yml` if adding files to this pure harness. Keep foundation-only constraint of pure checks. Do not assume source discovery in generated Xcode project or tests; inspect `project.yml` and existing scripts. Use current NetworkingTests, HTTPFixture, SSHFixture and EvidenceTests rather than duplicate fixtures. Expand local API check scripts for supported legacy contract tests.

11.2 On macOS, use repository documented build setup, XcodeGen, dependencies and scheme. Inspect `project.yml` and build workflow for exact invocation/signing. Starting example (not a command asserted run):

```sh
xcodegen generate
xcodebuild -project iTERMiNAL.xcodeproj -scheme iTERMiNAL \
  -configuration Debug -destination 'platform=macOS' \
  ONLY_ACTIVE_ARCH=NO CODE_SIGNING_ALLOWED=NO build
# Rev 2 (A20): NEVER `xcodebuild test` in the real tree — tests run inside the app
# and touch the owner's real preferences, history and Keychain. Test in the mirror:
ui-qa/mirror.sh "$PWD" /tmp/ws-phaseN
(cd /tmp/ws-phaseN && xcodebuild -project iTERMiNAL.xcodeproj -scheme iTERMiNAL \
  -configuration Debug -destination 'platform=macOS' -parallel-testing-enabled NO test)
ui-qa/capture.sh "$PWD" /tmp/ws-ui /tmp/ws-dd /tmp/ws-png   # UI captures + UIQATests
```

Use the actual scheme/test targets from HEAD. Run CI-equivalent pure checks, local API checks and screenshot workflow. Verify generated executable includes x86_64 and arm64 using appropriate build artifact inspection (`lipo -archs` on actual binary); a universal build is not proof of runtime testing on both architectures. Record separate build and runtime evidence for Intel and Apple Silicon. Missing hardware/runtime evidence remains explicit; owner defines release platform acceptance. Do not weaken signing, entitlements, deployment target, architecture or CI policy.

11.3 Update `App/ScreenshotScenes.swift`, `ScreenshotDriving.swift`, `.github/workflows/screenshots.yml`, fixture and publishing scripts as appropriate. Screenshot drivers directly use mode, extraction and response state; adapt to new routes (including crawl). Keep existing asset IDs `http-client`, `site-explorer`, `settings-http`, `settings-http-downloads` and other published filenames unless all references are intentionally migrated with compatibility. Capture Requests, Headers, Extraction, Connection, Library drawer, Host Lookup, IP Calculator, Interfaces, Tunnels/Infrastructure, Activity Log, Console and Crawl at representative compact and expanded sizes. Add deterministic fixture states; never include secrets or real network details. Verify actual screenshots rather than merely successful screenshot script execution.

11.4 Documentation: update README, feature descriptions, Settings help, shortcuts, command palette aliases and relevant docs/design files (`http-collections.md`, `tls-dns-inspector.md`, `data-explorer.md`, `quick-reference.md`, `right-panel-docking.md`, menu/shortcuts and release verification). Retain technical HTTP terminology and API identifiers. Document crawl lifecycle behavior change, canonical navigation, keyboard rules, settings path and compact modes. Document intentional deferrals and remaining known issues. Remove obsolete duplicate views only after all routes and tests pass; do not delete code with hidden consumers.

11.5 Final verification: complete all matrix rows and attach evidence in VALIDATION; check git diff for unrelated changes, raw ID/key modifications, unsafe side effects, generated artifacts/credentials, obsolete references and scope drift. Review decisions, migration and rollback. If needed, rollback coherent phase commits; test legacy fixture after rollback (no destructive format changes expected). Submit final report with SHA, build/test commands and outcomes, screenshots, outstanding blockers, approved exceptions and optional follow-up recommendations. Do not declare complete while required gates fail or remain unverified.

## 16. Release sequence and proposed file boundaries

Milestone A: Phases 0–3 (foundation and Network). Milestone B: Phases 4–8 (Requests, Response, Extraction, Explorer, adaptive). Milestone C: Phases 9 and 11 (stabilized core). Milestone D: optional Phase 10 after core gate, repeat validation. Each milestone requires relevant integration/build/security tests; intermediate phases may be reviewed without being publicly released. Owner decides when to merge/release.

Suggested organization, only when useful; no mandatory file moves:

```text
Sources/iTERMiNAL/Panels/
  HTTPClientPane.swift           # stable hosting integration
  HTTPClientLayout.swift         # existing adaptive layout
  WebStudio/
    WebStudioLabels.swift        # if needed; reuse RailItem title
    WebStudioNavigation.swift    # typed pane-scoped routes
    Shared/                      # reusable navigator/presentation only
    Requests/                    # request and library views
    Response/                    # headers, response, extraction navigator
    Explorer/                    # explorer shell, crawl view/coordinator
    Network/                     # network shell, navigator, snapshots, activity
```

Keep processing, persistence and services in current HTTP/Remote/Workspace layers, not SwiftUI view files. Preserve XcodeGen build inclusion. Avoid mechanical large rename/move commits that obscure behavioral changes; extract incrementally and keep stable entry points.

## 17. Definition of done and phase report

Core completion requires: all destinations and existing features accessible; no nested independent horizontal tab stacks; same pane identity/history/draft/collection and legacy key/API/shortcut compatibility; Browser, Files, Data, #HEX, AI, network/SSH/tunnel/Proxmox and Settings integrations validated; no unauthorized network activity or weakened consent/redaction; one crawler with documented lifecycle; tested adaptive layout and keyboard accessibility; relevant tests and macOS build/runtime evidence; updated docs and screenshot links; no unresolved critical or high regression. Optional scope does not block core release if explicitly deferred. See VALIDATION and PROGRESS for tracked gates.

After each phase, record phase/commit, summary, files changed, architecture/ownership, affected integration and compatibility contracts, security implications, test commands/results (passed/failed/not run), build and architecture evidence, screenshots, known issues/blockers, decisions/deviations, per-gate status and next phase. Stop for owner review. Use [PROGRESS.md](PROGRESS.md) template. Do not report a source inspection as a passed build or a proposed test as executed.

**Source audit limits:** the linked baseline was reviewed through GitHub source retrieval, not a running build, exhaustive repository search or compiler-assisted call graph. All route names, new types, visual layout and lifecycle proposals require agent verification at HEAD. No source files were modified by the audit. This spec intentionally resolves earlier ambiguity about Phase 10 order and recommends preserving Copy as Code wording for actual clipboard behavior; see DECISIONS.
