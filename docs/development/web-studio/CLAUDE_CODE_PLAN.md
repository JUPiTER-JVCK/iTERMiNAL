# iTERMiNAL Web Studio — Claude Code execution plan (revision 2)

```text
 ██╗    ██╗███████╗██████╗     ███████╗████████╗██╗   ██╗██████╗ ██╗ ██████╗
 ██║    ██║██╔════╝██╔══██╗    ██╔════╝╚══██╔══╝██║   ██║██╔══██╗██║██╔═══██╗
 ██║ █╗ ██║█████╗  ██████╔╝    ███████╗   ██║   ██║   ██║██║  ██║██║██║   ██║
 ██║███╗██║██╔══╝  ██╔══██╗    ╚════██║   ██║   ██║   ██║██║  ██║██║██║   ██║
 ╚███╔███╔╝███████╗██████╔╝    ███████║   ██║   ╚██████╔╝██████╔╝██║╚██████╔╝
  ╚══╝╚══╝ ╚══════╝╚═════╝     ╚══════╝   ╚═╝    ╚═════╝ ╚═════╝ ╚═╝ ╚═════╝
              HTTP Client → Web Studio · Claude Code runbook · rev 2
```

**Status:** planning reviewed and verified against source on 14 Dec 2026. Implementation NOT STARTED. No build or test was run during this review (Linux workspace, no Xcode).
**Authority:** this file is the runbook for *how and in what order* Claude Code works. `IMPLEMENTATION_PLAN.md` stays the design spec. Where the two disagree, this file and the amendments in §1.4 win, and `DECISIONS.md` records why.

## Contents

1. Review result
   1.1 Repository state vs. recorded progress
   1.2 Errors and gaps in the original package
   1.3 What checked out correctly
   1.4 Amendments (binding)
2. Execution model: where each kind of work runs
3. Session roster: subagents, parallel sessions, cloud sessions
4. Phase runbook (P, 0–9, 11, then optional O1–O4)
5. Final checklist
   5.1 Steps in order
   5.2 Files to change
   5.3 Acceptance criteria per step
6. Open questions for the owner

---

## 1. Review result

### 1.1 Repository state vs. recorded progress

| Item | Package says | Verified at source | Verdict |
|---|---|---|---|
| Audit baseline | `4c5d393` | Exists on `main` (PR #219, 14 Dec 15:15) | ✅ |
| Current `main` HEAD | "agent to record" | `087e037` (PR #220). Diff vs. baseline touches **only** `ui-qa/REPORT.md` and `ui-qa/Snapshots.swift` | ✅ No app source drift. All D-row line links remain valid |
| Phase status | All NOT STARTED | No `docs/development/` folder, no `refactor/web-studio` branch, no Web Studio symbols in source | ✅ Consistent |
| Validation evidence | V01–V46 NOT RUN | None recorded. Separately, `ui-qa/REPORT.md` holds real evidence for the earlier 33-item UI plan (43/43 XCTest, 41,746 logic checks, 202 captures; Intel, macOS 26.7.3, Xcode 26.5) | ✅ Consistent. Reuse that harness (see E03) |
| Decisions | A01–A17 Proposed | No approvals recorded anywhere | ✅ Consistent. All still need sign-off |
| Open branches | not mentioned | `fix/http-unsent-work` (`29ce68d`, unmerged) changes HTTP load semantics | ⚠️ **Not in the plan.** See E01 |

### 1.2 Errors and gaps in the original package

Severity: 🔴 must fix before Phase 0 · 🟠 fix before the phase it affects · 🟡 accuracy or efficiency.

| ID | Sev | Finding | Evidence | Fix |
|---|---|---|---|---|
| E01 | 🔴 | Unmerged branch `fix/http-unsent-work` adds `HTTPClientModel.pendingReplacement`, `askToLoad/askToOpen/askToFetch`, a pane-level confirmation dialog, and changes `WorkspaceStore.openHTTPFile` so `collectionID` is only set after confirmation. The routing contract (§3.3), D09/D11/D14 and V09/V10/V14 all assume loads replace the builder silently. | `git diff main...origin/fix/http-unsent-work` (7 files, +109/−23) | Step P1: decide merge-first. Add D33, V47, A18, A19 |
| E02 | 🔴 | Running `xcodebuild … test` on the real tree on your Mac reads and writes **your own** preferences, history, notes and Keychain, because the unit tests run inside the app. Plan §15 (11.2) gives exactly that command as the local example. | Header comment of `ui-qa/mirror.sh` | All local test runs go through `ui-qa/mirror.sh` into `/tmp` (disposable bundle ID, Keychain service and data folder). Add A20 |
| E03 | 🟠 | The `ui-qa/` harness is missing from the plan: a test-only host that draws real SwiftUI panels at chosen sizes, checks frames for clipped, overlapping or unnamed controls, and drives real clicks and keys with a 127.0.0.1 request-counting fixture (`testRequestIntent`, `testResizeKeepsState`, `testKeyboardAndShortPane`). It covers most of V07, V34, V35 and the visual matrix. | `ui-qa/capture.sh`, `Snapshots.swift`, `check_frames.py`, `fixture.py` | Make it the visual and interaction gate for Phases 3–8 and 11. Add D34, V48 |
| E04 | 🟠 | Phase 1 rename breaks a pure check: `scripts/input-logic-check/main.swift` asserts the alphabetical rail "···" menu as `[… "Files", "HTTP Client", "Notes", …]`. "Web Studio" sorts last, so the menu order users see changes too. | `main.swift` ~L9132, `RailItem.pinnableByTitle` | Update the assertion in Phase 1 and note the visible order change. V49 |
| E05 | 🟠 | Plan treats palette aliases as possibly missing ("if the current palette lacks an alias facility…"). It already exists: `PaletteAction.searchAliases`, matched in `CommandPalette` (L183–184), already used for "Command Center". | `Chrome/CommandPalette.swift` | Use `searchAliases`. No new facility |
| E06 | 🟠 | Stable-key inventory is incomplete. Missing: `httpCacheSendCookies` (browser-visit cookie opt-in), `httpResponseWrap`, `httpSecretVariables`, `httpCollectionFolders`, `httpCollectionEnvironment`. Missing action IDs: `explorer.recall`. | `rg '"http[A-Z]'`, `ShortcutCatalog.swift:542` | Added to DEPENDENCIES §2 |
| E07 | 🟠 | Published screenshot IDs list has 4 entries. At HEAD, `scripts/screenshots/publish.py` and `README.md` also publish `extract-crawl`, `extract-crawl-confirm`, `extract-crawl-links`, `extract-ask`, `extract-ask-confirm`, `extract-images`, `extract-query`, `extract-download-confirm`. Phase 7 moves crawl out of Extraction, so the `extract-crawl*` IDs then name the wrong place. | `publish.py` L50–58, README L108–162 | Keep the IDs (filenames are not UI) and update alt text. Add A21 |
| E08 | 🟠 | Several "display names" are Swift **raw values**: `LocalNetworkSnapshot` (`"Routes"`, `"IPv4 neighbors"`, `"Connections by process"`), `NetworkInspectorView.Section` (`"Endpoint"`, `"This Mac"`, `"IP / CIDR"`), `NetworkInfrastructureView.Section` (`"Known Assets"`, `"Forwards"`, `"Health"`), `SiteCrawler` category (`"Video & audio"`). The view sections are private `@State` (not persisted) and can be replaced. `LocalNetworkSnapshot` and the crawler enum may reach tests or exports. | Source files named | Phase 0: grep `rawValue` consumers. Default: add a `title` and keep raw values |
| E09 | 🟠 | The network observation log starts from `.onAppear { model.start() }` on the whole Network view (`NetworkInspectorView.swift:134`). If flattening moves that call into the Activity Log detail, observations would only start once Activity Log is opened, which silently changes behaviour. | Source | Phase 3: keep `start()` on the Network shell. V25 extended |
| E10 | 🟡 | Phase numbering: optional Phase 10 runs after Phase 11 and is listed out of order in PROGRESS. Agents mis-sequence numbered phases. | PROGRESS table | Renamed **O1–O4** (Params, Auth, Site Map, Overview). Spec §14 is unchanged in content |
| E11 | 🟡 | The plan is tool-agnostic (Codex or Claude Code) and gives no execution topology. A static audit cannot build. Cloud sessions are Linux and **cannot** build or test a macOS SwiftUI app. | Repo `.claude/skills/steward/SKILL.md`: "Never claim a Swift change compiles" | §2–§3 of this file |
| E12 | 🟡 | The repo already ships Claude Code assets the plan ignores: `.claude/skills/steward` (validation gate, repo traps), agents `ci-triage`, `pr-review-triage`, `release-verify`. | `.claude/` | Use them in Phases 9 and 11 |
| E13 | 🟡 | "Apple Silicon runtime" has no concrete source. Your Mac is Intel. The CI XCTest job runs on `macos-26` GitHub runners (Apple Silicon images). | `build.yml` L434, `ui-qa/REPORT.md` | Intel runtime = local mirror run. arm64 runtime = CI XCTest on a pushed draft PR (needs owner OK to push) |
| E14 | 🟡 | No `CLAUDE.md` in the repo, so every fresh session re-derives the rules (mirror-only tests, no push or merge, phase gates). | `ls -a` | Step P3 adds a short `CLAUDE.md` (docs-only) |
| E15 | 🟡 | `SettingsSection.http.title` already derives from `RailItem.http.title`, so the Settings sidebar renames itself. Its **subtitle** hardcodes "Network Inspector" and "HTTP client panel" and must be edited by hand. | `SettingsSection.swift:21,43` | Phase 1 file list |
| E16 | 🟡 | Remaining builder-replacing routes do not ask even after E01: `loadNetworkEntry` (Browser → HTTP), `pasteCurl`, explorer `loadIntoBuilder`, extraction `loadRequest`. With Web Studio's routing helpers this inconsistency becomes easy to fix in one place. | branch `HTTPClientPane.swift` | Decision A19 (owner) |

Negative findings (searched, none found): no HTTP consumers in `App/AppIntents.swift` or `Automations/`. `WorkspaceArchive` covers exactly the 9 `http*` settings the plan lists. No library or UI-state keys are in the archive.

### 1.3 What checked out correctly

All 70+ symbols and file paths named in the spec exist at HEAD (`IPAddressToolView` and `PopOutButton` are types inside other files). Enum cases are confirmed: `HTTPPaneMode {request, explore, lookup}`, `HTTPResponseTab {body, extract, connection}`, `ExtractSection` incl. `records(Int)`, `addresses`, `query`, `crawl`, `crawledPages`, `ask`, `askAnswer`. Other confirmed details:

- `PanelFit` constants (240/320/360, split at 601) and the `httpLibraryWidth` default of 260.
- The 100-entry in-memory observation cap.
- `PageExtractionModel.attach` resets both the crawler (`reset(keepingSite:)`) and the assistant.
- The `PoppedPanes.swift:259` hardcoded title.
- The `HTTPClientPane.swift:916` mode labels.
- `panel.http`, `split.http`, `http.*` and `explorer.*` IDs.
- The `http.sent` event.
- Test targets `EvidenceTests` and `NetworkingTests`.
- The explicit `swiftc` source list in `build.yml`.

The design itself (IA, compatibility boundaries, crawl seed and lifecycle, no-side-effect routing) is sound and needs no structural change.

### 1.4 Amendments (binding on all phases)

1. **Baseline** is `main@087e037`, or `main` after P1 merges `fix/http-unsent-work`. Record the actual SHA in Phase 0.
2. **Routing contract (§3.3):** every route that replaces builder contents goes through the pane's replace-confirmation (`pendingReplacement`). "No send" still holds. A confirmed Browser-visit "Replace and Fetch" sends exactly once.
3. **Local tests run only in the `ui-qa/mirror.sh` copy under `/tmp`.** `xcodebuild build` on the real tree is allowed. `xcodebuild test` on the real tree is not.
4. **Visual and interaction gate:** `ui-qa/capture.sh` plus `Snapshots.swift` tests, extended per phase. `check_frames.py` must report 0 clipped, overlapping or unnamed controls.
5. **Optional work** is O1 Params, O2 Auth, O3 Site Map, O4 Network Overview. It starts only after Phase 11 passes and you approve.
6. **Display enums:** change labels through `title`, not `rawValue`, unless Phase 0 proves the raw value has no consumer.
7. **Network shell** keeps `NetworkInspectorModel.start()` on its own `onAppear`.

---

## 2. Execution model: where each kind of work runs

```text
 ┌──────────────────────────── YOUR MAC (Intel, Xcode 26.5) ─────────────────────────────┐
 │  Claude Code — LOCAL session  (main driver, Opus)            branch: refactor/web-studio │
 │   • edits Swift • xcodegen • xcodebuild build (real tree OK)                          │
 │   • swiftc input-logic-check • ui-qa/mirror.sh → /tmp mirror → XCTest + UIQATests      │
 │   • subagents: Explore (inventory), web-studio-reviewer, test writer                   │
 │   • git worktrees for parallel *file-disjoint* work only                               │
 │   • Remote Control → monitor/approve from phone                                        │
 └──────────────┬──────────────────────────────────────────────────────▲─────────────────┘
                │ push branch + draft PR (owner-authorized, never merge) │ --teleport
                ▼                                                        │
 ┌──────── GitHub Actions ────────┐        ┌──────── CLOUD sessions (Linux VM) ────────┐
 │ build.yml: input logic,        │        │  claude --cloud "…"  (source-only work)    │
 │ universal build, lipo, XCTest  │        │   • Phase 0 inventory sweep                 │
 │ on macos-26 (Apple Silicon)    │        │   • doc / tracking-file updates             │
 │ → arm64 runtime evidence       │        │   • read-only review of a pushed diff       │
 │ ci-triage agent on red runs    │        │   ✗ cannot compile or run Swift/SwiftUI     │
 └────────────────────────────────┘        └────────────────────────────────────────────┘
```

| Work type | Runs in | Why |
|---|---|---|
| Swift edits, build, XCTest, ui-qa captures | Local Mac session | Only place with Xcode. Tests only in the `/tmp` mirror |
| Repo-wide inventory, D-row evidence | Local Explore subagents (default) or one cloud session | Read-only and parallel. Keeps the main context small |
| Tracking docs, README and docs updates | Same session as the phase, or a cloud session in Phase 11 | Text only |
| arm64 runtime evidence | GitHub CI on a draft PR | No Apple Silicon hardware available |
| Independent phase review | `web-studio-reviewer` subagent (fresh context) | The work isn't grading itself |
| Long unattended runs | Not recommended for Phases 2 and 7 | High-risk lifecycle phases need your gate |

**Parallelism rule:** phases are strictly sequential with an owner gate between each. Parallelism happens *inside* a phase, and only across disjoint files. Two parallel workers never edit `HTTPClientPane.swift`, `PageExtractionModel.swift` or `NetworkInspectorView.swift` at the same time.

## 3. Session roster

| Role | How | Model | Used in |
|---|---|---|---|
| **Driver** | Local `claude` in repo, plan mode for each phase start | Opus | All |
| **Inventory scouts** ×4 | Built-in `Explore` subagents, one per cluster (§4 Phase 0) | Sonnet or Haiku | 0, start of 3 and 7 |
| **Phase implementers** | Subagents with `isolation: worktree`, one per file-disjoint slice | Sonnet | 3, 6 (navigator only), 11 docs |
| **web-studio-reviewer** | New `.claude/agents/web-studio-reviewer.md`, read-only tools, the reviewer prompt from AGENT_START | Opus | End of every phase |
| **Security pass** | `web-studio-reviewer` with the §9.6 checklist, or `agent-protocols:security-auditor` if installed | Opus | 9 |
| **steward / ci-triage / pr-review-triage** | Existing repo skill and agents | — | Any red CI or review on the draft PR |
| **Cloud worker** | `claude --cloud "<task>"`; pull back with `claude --teleport` | Opus | 0 (optional), 11 docs |

Session hygiene: one phase per session. `/clear` between phases. The driver reads `CLAUDE.md`, then `PROGRESS.md` (cursor), then this file's step. A full re-read of the 70 KB spec isn't needed: read only the phase section plus §2–3 of the spec.

---

## 4. Phase runbook

Each phase follows the same loop:

```text
plan mode → read phase section → (parallel scouts if listed) → implement in small commits
→ build → input-logic-check → mirror XCTest → ui-qa capture (3+) → reviewer subagent
→ update PROGRESS/VALIDATION/DEPENDENCIES/DECISIONS → phase report → STOP for owner
```

### Phase P — Pre-flight (owner + driver, ~1 session)

- **P1** Decide `fix/http-unsent-work` (recommended: review and merge to `main` first, as its own PR). Then create `refactor/web-studio` from updated `main`.
- **P2** Copy this revised `docs/development/web-studio/` into the repo and commit docs only.
- **P3** Add `CLAUDE.md` and `.claude/agents/web-studio-reviewer.md` (templates in AGENT_START.md §Setup). Optionally add a hook that blocks `xcodebuild … test` when the cwd isn't under `/tmp`.
- **P4** Owner answers §6 Q1–Q6. Record them in DECISIONS.

### Phase 0 — Baseline and dependency mapping (spec §4 plus the items below)

Parallel inventory, four `Explore` scouts, each returning D-row-formatted findings only:

| Scout | Cluster |
|---|---|
| S1 | Workspace, persistence, API: `WorkspaceModels`, `WorkspaceStore`, `PaneTreeView`, `DockRegionView`, `PoppedPanes`, `APIRouter`, `EventBus`, `WorkspaceArchive`, `scripts/local-api-check` |
| S2 | Request and library: `HTTPClientPane`, `HTTPClientLayout`, `PanelFit`, `HTTPCollections*`, `HTTPHistory*`, `HTTPCacheListView`, `BrowserNetwork*`, `BrowserVisitLog`, `HTTP/*` |
| S3 | Response, extraction, crawl, explorer: `HTTPResponseView`, `ConnectionViews`, `PageExtract*`, `Extract*`, `SiteCrawler`, `CrawlViews`, `SiteExplorer*`, `AskViews`, `PageAssistant`, `QuickReferenceStrip` |
| S4 | Network, settings, chrome, tests, docs: `NetworkInspectorView`, `NetworkInfrastructureView`, `IPLookupView`, `ByteToolsModel`, `Remote/*`, `Settings/*`, `RailModel`, `CommandPalette`, `ShortcutCatalog`, `Tests/*`, `ui-qa/*`, `scripts/screenshots`, `docs/design/*`, README |

Then the driver, sequentially:

- **0.a** Record SHA, branch, `sw_vers`, `xcodebuild -version`, `uname -m`.
- **0.b** `xcodegen generate && xcodebuild -scheme iTERMiNAL -destination 'platform=macOS' ONLY_ACTIVE_ARCH=NO CODE_SIGNING_ALLOWED=NO build`.
- **0.c** Build and run `input-logic-check` with the exact `swiftc` list from `build.yml`.
- **0.d** `ui-qa/mirror.sh "$PWD" /tmp/ws-base` → mirror XCTest (`NetworkingTests`, `EvidenceTests`) → `ui-qa/capture.sh` baseline PNGs.
- **0.e** Resolve E08 (`rawValue` consumers).
- **0.f** Build compatibility fixtures (spec 0.5) in `Tests/Networking/Fixtures/WebStudio/`.

### Phase 1 — Display naming

Single worker (touches shared chrome files).

Files: `Chrome/RailModel.swift` (`.http` title), `Workspace/PoppedPanes.swift:259` (use `SidePanel.http`/`RailItem.http.title`), `App/iTERMiNALApp.swift` (menu items L342, L395), `Chrome/CommandPalette.swift` (titles plus `searchAliases: ["HTTP Client","REST Client","Network Inspector"]`), `Chrome/ShortcutCatalog.swift` (group and entry titles, IDs unchanged), `Settings/SettingsSection.swift` (subtitle), `Settings/HTTPClientSettingsView.swift`, `Panels/HTTPClientPane.swift:916` (Requests / Site Explorer / Network), `scripts/input-logic-check/main.swift` (rail menu order), `ui-qa/Snapshots.swift` (label lookups, if any).

Leave labels for not-yet-moved features (Endpoint, This Mac…) until Phase 3.

### Phase 2 — Pane-scoped routing

Single worker (high-risk core). Create `Panels/WebStudio/WebStudioNavigation.swift` (pure, Foundation-only where possible → add to the `build.yml` swiftc list plus `input-logic-check` cases). Move `pendingReplacement` into the route model as a pane-owned pending action consumed once. Implement A19 if approved. Route helpers on `HTTPClientModel`. Adapt the `WorkspaceStore.openHTTPFile`, `loadNetworkEntry`, `loadIntoBuilder` and `loadRequest` callers.

### Phase 3 — Network flattening

The driver first extracts the shell and navigator (`Panels/WebStudio/Network/NetworkShellView.swift`, `NetworkNavigator.swift`), keeping `model.start()` on the shell. Then three worktree implementers in parallel, each creating new files only:

- **3A** `Diagnostics/` (Host Lookup wrapper with the View Last HTTP Connection route, IP Calculator, Port Reference)
- **3B** `LocalNetwork/` (Interfaces, Routing Table, Neighbors with ARP/NDP, Sockets, Activity Log)
- **3C** `Infrastructure/` (Assets, SSH, Tunnels, Proxmox detail extracted from `NetworkInfrastructureView`)

The driver merges them, moves Network Alerts into Settings (per Q2), and deletes the old pickers.

### Phase 4 — Requests and Library

Single worker. `HTTPClientPane.swift`, `HTTPCollectionsViews.swift`, `HTTPHistoryListView.swift`, `HTTPCacheListView.swift`, `HTTPRequestBuilderView.swift`, `HTTPClientLayout.swift`. Keys unchanged.

### Phase 5 — Response workspace

Single worker. Add `.headers` to `HTTPResponseTab`. New `Panels/WebStudio/Response/ResponseHeadersView.swift`. Update `HTTPResponseView.swift`, `HTTPClientLayout.swift` (`responseNeeds`), `ScreenshotDriving.swift`, and every `switch`.

### Phase 6 — Extraction navigation

The driver owns the model edits. One worktree implementer builds `Panels/WebStudio/Response/ExtractionNavigator.swift` against a frozen interface. `PageExtractView.swift`, `PageExtractionModel.swift` (grouping/titles only), `ExtractQuery.swift` ("Take" → "Output"), `AskViews.swift` ("Ask…" → "AI Extraction…").

### Phase 7 — Site Explorer and crawl lifecycle

Single worker, separate PR recommended. Run an `Explore` scout first on every crawler reference. New `Panels/WebStudio/Explorer/SiteExplorerShell.swift`, `CrawlCoordinator.swift` (one crawler, injected; immutable `CrawlSeed`), with changes to `PageExtractionModel.attach`, `CrawlViews.swift`, `SiteExplorerView.swift`, `HTTPClientPane.swift`, and screenshot scenes (A21).

### Phase 8 — Adaptive layout

Driver plus ui-qa. Pure layout helpers in `PanelFit.swift` (Foundation-only), `HTTPClientLayout.swift`. Extend `Snapshots.swift` with Web Studio scenes at 280/360/600/601/900/1200/1400 × short/tall, light/dark.

### Phase 9 — Integration and security gate

Parallel read-only reviewers on the full branch diff:

- R1 compatibility (D01–D11, D29–D30, keys)
- R2 side effects and request counts (V07–V16, V32–V33)
- R3 security and privacy (§9.6)
- R4 keyboard and a11y (V34, V36)

The driver fixes confirmed findings and reruns the gate. Push the draft PR (if authorized) to get CI arm64 XCTest. Use `ci-triage` on red runs.

### Phase 11 — Release validation and docs

Local: full mirror test run, `capture.sh`, screenshot workflow, `lipo -archs`. In parallel, a cloud or worktree docs worker updates README, the `docs/design/*` files, and tracking docs. The owner approves the merge (Claude never merges).

### O1–O4 — Optional (only after Phase 11 plus approval)

One PR each, rerunning Phases 9 and 11 for each feature.

---

## 5. Final checklist

### 5.1 Steps in order

```text
P1 → P2 → P3 → P4 → 0 → [gate] → 1 → [gate] → 2 → [gate] → 3 → [gate] → 4 → [gate]
→ 5 → [gate] → 6 → [gate] → 7 → [gate] → 8 → [gate] → 9 → [gate] → 11 → [owner merge]
→ (optional) O1 → O2 → O3 → O4, each followed by 9+11 re-run
```

| # | Step | Depends on | Parallel inside? |
|---|---|---|---|
| 1 | P1 Resolve `fix/http-unsent-work`; branch `refactor/web-studio` | — | No |
| 2 | P2 Commit revised docs | 1 | No |
| 3 | P3 `CLAUDE.md`, reviewer agent, optional test-guard hook | 2 | No |
| 4 | P4 Owner answers Q1–Q6 | 2 | — |
| 5 | Phase 0 Baseline and inventory | 3, 4 | Yes: 4 Explore scouts |
| 6 | Phase 1 Display naming | 5 + gate | No |
| 7 | Phase 2 Routing | 6 + gate | No |
| 8 | Phase 3 Network | 7 + gate | Yes: 3 worktrees after shell |
| 9 | Phase 4 Requests and Library | 8 + gate | No |
| 10 | Phase 5 Response and Headers | 9 + gate | No |
| 11 | Phase 6 Extraction | 10 + gate | Yes: 1 navigator worktree |
| 12 | Phase 7 Site Explorer and crawl | 11 + gate | No (scout first) |
| 13 | Phase 8 Adaptive layout | 12 + gate | No |
| 14 | Phase 9 Integration and security | 13 + gate | Yes: 4 reviewers |
| 15 | Phase 11 Release validation and docs | 14 + gate | Yes: docs worker |
| 16 | O1–O4 | 15 + approval | One at a time |

### 5.2 Files to change

Legend: **A** add · **M** modify · **D** delete (only after all routes pass). Paths are under `Sources/iTERMiNAL/` unless they start with `/`.

| Phase | File | Op | Purpose |
|---|---|---|---|
| P | `/docs/development/web-studio/*` (8 files) | A | Planning package rev 2 |
| P | `/CLAUDE.md` | A | Session rules: mirror-only tests, phase gates, no push or merge |
| P | `/.claude/agents/web-studio-reviewer.md` | A | Read-only phase reviewer |
| P | `/.claude/settings.json` (hook, optional) | M/A | Block real-tree `xcodebuild test` |
| 0 | `/Tests/Networking/Fixtures/WebStudio/*` | A | Legacy snapshot, prefs, `.http`, env, archive, API fixtures |
| 0 | `/Tests/Networking/WebStudioCompatibilityTests.swift` | A | Baseline compatibility assertions |
| 0 | tracking docs (4) | M | Evidence |
| 1 | `Chrome/RailModel.swift` | M | `.http` title → Web Studio |
| 1 | `Workspace/PoppedPanes.swift` | M | Derived title |
| 1 | `App/iTERMiNALApp.swift` | M | Menu titles |
| 1 | `Chrome/CommandPalette.swift` | M | Titles plus `searchAliases` |
| 1 | `Chrome/ShortcutCatalog.swift` | M | Display titles only |
| 1 | `Settings/SettingsSection.swift`, `Settings/HTTPClientSettingsView.swift` | M | Subtitle and help copy |
| 1 | `Panels/HTTPClientPane.swift` | M | Mode labels, Browser Visits/Library copy |
| 1 | `/scripts/input-logic-check/main.swift` | M | Rail menu order assertion |
| 1 | `/ui-qa/Snapshots.swift` | M | Label lookups |
| 2 | `Panels/WebStudio/WebStudioNavigation.swift` | A | Typed pane routes plus pending action |
| 2 | `Panels/HTTPClientPane.swift` | M | Route helpers, `pendingReplacement` integration |
| 2 | `Workspace/WorkspaceStore.swift` | M | `openHTTPFile`, Browser entry routing |
| 2 | `Panels/BrowserNetworkLog.swift` | M | Route via helper |
| 2 | `/.github/workflows/build.yml` | M | Add pure route file to the swiftc list |
| 2 | `/Tests/Networking/WebStudioNavigationTests.swift` | A | Route, pane identity, request-count tests |
| 3 | `Panels/WebStudio/Network/{NetworkShellView,NetworkNavigator}.swift` | A | Shell and navigator |
| 3 | `Panels/WebStudio/Network/Diagnostics/*.swift` | A | Host Lookup, IP Calculator, Port Reference |
| 3 | `Panels/WebStudio/Network/LocalNetwork/*.swift` | A | Interfaces … Activity Log |
| 3 | `Panels/WebStudio/Network/Infrastructure/*.swift` | A | Assets, SSH, Tunnels, Proxmox |
| 3 | `Panels/NetworkInspectorView.swift` | M→D(part) | Remove Section picker; model stays |
| 3 | `Panels/NetworkInfrastructureView.swift` | M→D(part) | Remove nested picker and Health |
| 3 | `Remote/LocalNetworkSnapshot.swift` | M | Add `title` (raw values kept) |
| 3 | `Settings/SettingsDetailViewsConnections*.swift` (per Q2) | M | Network Alerts control |
| 3 | `Settings/SettingsNavigator.swift` | M | Route to Network Alerts |
| 4 | `Panels/HTTPCollectionsViews.swift`, `HTTPHistoryListView.swift`, `HTTPCacheListView.swift` | M | Library navigator labels and structure |
| 4 | `Panels/HTTPRequestBuilderView.swift` | M | Request title, Headers/Body |
| 4 | `Panels/HTTPClientLayout.swift`, `Panels/HTTPClientPane.swift` | M | Library and toolbar |
| 5 | `Panels/HTTPClientPane.swift` | M | `HTTPResponseTab.headers` |
| 5 | `Panels/WebStudio/Response/ResponseHeadersView.swift` | A | Headers view |
| 5 | `Panels/HTTPResponseView.swift`, `ResponseTextView.swift`, `ConnectionViews.swift` | M | Status line, actions, Connection sections |
| 5 | `Panels/HTTPClientLayout.swift` | M | `responseNeeds` for `.headers` |
| 5 | `App/ScreenshotDriving.swift` | M | Exhaustive switch |
| 6 | `Panels/WebStudio/Response/ExtractionNavigator.swift` | A | Grouped navigator |
| 6 | `Panels/PageExtractView.swift`, `PageExtractionModel.swift` | M | Groups and titles; identity unchanged |
| 6 | `Panels/ExtractQuery.swift`, `ExtractResults.swift`, `AskViews.swift` | M | Output, Image Previews, AI Extraction labels |
| 7 | `Panels/WebStudio/Explorer/{SiteExplorerShell,CrawlCoordinator,CrawlSeed}.swift` | A | Shell, one crawler, immutable seed |
| 7 | `Panels/PageExtractionModel.swift` | M | `attach` no longer resets crawler (A10) |
| 7 | `Panels/CrawlViews.swift`, `SiteCrawler.swift` (no policy change), `SiteExplorerView.swift` | M | Relocation and states |
| 7 | `App/ScreenshotScenes.swift`, `App/ScreenshotDriving.swift` | M | Crawl scenes moved; IDs kept |
| 7 | `/Tests/Networking/WebStudioLifecycleTests.swift` | A | Seed and lifecycle table |
| 8 | `Input/PanelFit.swift`, `Panels/HTTPClientLayout.swift` | M | Responsive helpers |
| 8 | `/ui-qa/Snapshots.swift` | M | Web Studio scenes at all sizes |
| 8 | `/Tests/Networking/WebStudioLayoutTests.swift` (or input-logic cases) | A | Boundary tests |
| 9 | `/Tests/Networking/WebStudioIntegrationTests.swift` | A | Cross-panel, API, archive |
| 9 | `/scripts/local-api-check/*` | M | Legacy contract cases |
| 11 | `/README.md`, `/docs/design/{http-collections,tls-dns-inspector,data-explorer,quick-reference,right-panel-docking,menu-bar-and-shortcuts,macos-release-verification}.md` | M | Docs |
| 11 | `/scripts/screenshots/*`, `/.github/workflows/screenshots.yml` | M | Scenes; IDs unchanged |
| 11 | `/docs/images/*.png` | M | Regenerated captures |

### 5.3 Acceptance criteria per step

Global for every phase: the build succeeds (`ONLY_ACTIVE_ARCH=NO`); `input-logic-check` passes (0 failures beyond the recorded baseline); mirror XCTest passes; `ui-qa` `check_frames.py` reports 0 clipped, overlapping or unnamed controls; zero unexpected fixture requests; no raw ID or key diff (`git diff` grep of §2 keys is empty); the reviewer subagent reports no unresolved high findings; tracking docs are updated with exact commands; the phase report is posted, and the work stops.

| Step | Acceptance criteria (in addition to global) |
|---|---|
| P1 | `fix/http-unsent-work` merged or explicitly deferred in DECISIONS (A18). `testLoadingAsksBeforeReplacingUnsentWork` passes on the base. Branch created from the recorded SHA |
| P2–P3 | Docs-only commit. `CLAUDE.md` ≤ 60 lines. The reviewer agent loads. The hook (if added) blocks `xcodebuild test` outside `/tmp` |
| P4 | Q1–Q6 answered and recorded as Approved/Rejected |
| 0 | SHA, env and tool versions recorded. Baseline build, logic check, mirror tests and captures recorded with counts. D01–D40 verified or corrected with file:line. E08 resolved. Fixtures load under the mirror identity. No source changes outside fixtures/tests |
| 1 | Web Studio appears in rail, menu, palette, pop-out, settings and shortcuts. Old names are found via `searchAliases`. The rail menu assertion is updated. V01, V05, V06 and V49 pass. `panel.http`/`split.http` overrides still work |
| 2 | One pending-action source of truth. Every §3.3 route is unit-tested for destination, pane identity and request count (0 for loads, 1 for confirmed Fetch). Replace-confirmation behaves per A19. V02, V07, V09, V13, V47 pass. No `onAppear` side effects added |
| 3 | 12 network destinations are reachable from one grouped navigator; no nested pickers; Endpoint toggle removed; "View Last HTTP Connection" routes to Response → Connection. One `NetworkWatch` subscription and `start()` on the shell. Network Alerts has a single control in Settings. V20, V22–V28 pass |
| 4 | Library shows Collections, Request History and Browser Visits. `httpSidebarContent`/`httpHistoryPlacement`/`httpLibraryWidth`/`httpCacheSendCookies` are unchanged, and unknown values fall back. All secondary actions remain reachable in compact mode. V04, V09–V12, V14 pass |
| 5 | `.headers` is added and all switches compile. Duplicate and ordered headers are preserved, with search and copy. Body/Data/#HEX/compare behave unchanged. V17–V21 pass |
| 6 | Only applicable groups are shown; `records(Int)` identity is stable; queries and exports work. AI Extraction never transmits without consent and uses the same `PageExtractionModel` instance. V16, V29, V31 pass |
| 7 | One crawler per pane. The seed is immutable and confirmed or invalidated. Every lifecycle-table row has a passing test. Policy is unchanged (robots, scope, limits). Screenshot IDs are kept. V15, V32, V33 pass. A10 signed off |
| 8 | All 3 hosts × listed sizes × both themes are captured with 0 frame defects. No model recreation on resize (`testResizeKeepsState` extended). V34–V36 pass |
| 9 | R1–R4 findings resolved or accepted by the owner. All V01–V42 and V47–V49 are accounted for. CI XCTest is green on `macos-26` (arm64) if pushing is authorized. No security or data-loss waiver |
| 11 | Universal binary (`lipo -archs` shows x86_64 and arm64). Intel runtime from the mirror and arm64 from CI are recorded separately. Screenshots regenerated, with published IDs and README links valid. Docs updated. Final diff contains no unrelated scope. The owner approves the merge |
| O1–O4 | Per spec §14 gates. V43–V46. Each is shipped separately |

---

## 6. Open questions for the owner

| # | Question | Recommendation |
|---|---|---|
| Q1 | Merge `fix/http-unsent-work` before Web Studio starts? | **Yes.** Review it as its own PR first. Otherwise Phase 2 must rebase over a behaviour change |
| Q2 | Where should Network Alerts live in Settings: **Connections** (tunnels, machines on your network) or **Web Studio** (the HTTP section)? | **Connections.** It's about the machine's connectivity, not HTTP |
| Q3 | Should *every* route that replaces the builder ask first (Browser network entry, Import cURL, console Load into Builder, extraction Load)? (A19) | **Yes**, one rule everywhere, implemented once in the Phase 2 route model |
| Q4 | May Claude Code push `refactor/web-studio` and open a **draft** PR so CI provides arm64 XCTest evidence? (Never merge.) | **Yes.** Without it there is no Apple Silicon evidence |
| Q5 | Keep published screenshot filenames `extract-crawl*` after crawl moves to Site Explorer? (A21) | **Keep** the filenames and update alt text and captions |
| Q6 | Approve the crawl lifecycle change (A10: a new response no longer resets a running or finished crawl) now, or at the Phase 7 gate? | Approve the direction now so Phase 7 can be planned. Do the final sign-off at the gate |
