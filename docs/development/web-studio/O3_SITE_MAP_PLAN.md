# O3 — Graphical Site Map (design for owner approval)

## Context
Web Studio's Site Explorer has Console and Crawl pages. O3 (IMPLEMENTATION_PLAN §10.3, VALIDATION V45) adds a third page, **Site Map**: a tree view of the paths the Console's `SiteExplorerModel` has discovered (robots.txt, sitemaps, links from pages the user fetched). It is a projection of `SitePathTree`, not a verified filesystem, and the page says so. Navigating or expanding it fetches nothing.

Branch (created after approval, plan mode forbids it now): `git fetch origin && git checkout -b feature/web-studio-sitemap origin/main`. `main` is `806dfd7`, the same as this worktree. One phase, one session, stop for owner approval at the end.

Owner decision (asked 2026-12-16): selecting a folder in the map does **not** move the Console's directory. Console→map is automatic; map→Console is the explicit Show in Console action.

## Findings that shape the design
- `SiteExplorerModel.tree` is `private var tree: SitePathTree?` and not published; nothing outside the model can read it. `SitePathTree` is a value type (copy-on-write), so a snapshot is cheap.
- The tree grows from exactly three places: `discover` (robots, sitemaps, entry page), `readSitemaps` (loops of `tree?.insert`), and `addPageAndLinks` (via `recordDiscovered` when the user fetches a page in Requests, or a Console `get`). **Crawl does not touch the tree** (`CrawlCoordinator` has no reference to it), so the map shows only Console-published/discovered paths. The page states this in its footer, as the plan requires ("do not assume all observed links belong to the published map").
- `open()` and `move(to:)` replace the tree and reset `cwd`; `cwd` is `@Published private(set)`.
- Load as Request already exists as `explorer.loadIntoBuilder` → `HTTPClientModel.askToLoadAddress(_, from: .consoleLoad)` → `replaceBuilder` → `BuilderReplacementGate` (HTTPClientPane.swift:568, 188). Open in Browser exists as `extraction.openInBrowser` → `WorkspaceStore.shared.openLinkFromTerminal` (HTTPClientPane.swift:192).
- `explorerDestination` is `@Published` on the pane and not persisted, so restore cannot select or start anything.

## Files

### New
1. `Sources/iTERMiNAL/HTTP/SiteMapRows.swift` (Foundation-only, so checkable). Pure logic:
   - `SiteMapRow` {`id` = raw segments joined with `/` (raw segments cannot contain `/`), `segments`, `depth`, `entry: SiteEntry`, `isExpandable`, `isExpanded`}.
   - `SiteMap.rows(tree:expanded:maxRows:)`: flattens only expanded directories using `SitePathTree.entries(at:)`; unexpanded subtrees are never walked. Cap (default 5,000 visible rows) ends with a count, not silent truncation.
   - `SiteMap.url(for row:, in tree:)`: `tree.url(for: segments, asDirectory: entry.isDirectory)` (no query; query variants are shown as a count).
   - `SiteMap.consoleDirectory(for row:)`: the row's path if it is a directory, else its parent.
   - `SiteMap.key(_:rows:selected:expanded:)`: keyboard reducer (↑ ↓ Home End, → expand or go to first child, ← collapse or go to parent, `*` expand siblings not needed). Reuses `ListSelection.resolve` and `ListSelection.move` (Input/ListSelection.swift) so a selection survives the tree changing under it.
   - `SiteMap.expansionToReveal(_ cwd:)`: ancestors to expand so Console's directory is visible.
2. `Sources/iTERMiNAL/Panels/WebStudio/Explorer/SiteMapView.swift`: SwiftUI view (`LazyVStack` or `List` of flattened rows, `.focusable`, `.onKeyPress`, row context menu, a toolbar with the four actions). No `.task`; `onAppear` only reads state (reveal Console's directory). Footer note: "A map of the paths this site has published or linked, from robots.txt, sitemaps and pages you fetched. It is not a listing of the server's files, and a Crawl is not added to it." Empty state (no site mapped) points to Map or `open` in the Console; it is content for a real state, as `emptyCrawl` is, not a stub.
3. `Tests/Networking/WebStudioSiteMapTests.swift`: see Verification.
4. `docs` updates only after code (see end).

### Changed
- `Panels/WebStudio/WebStudioNavigation.swift`: add `case siteMap` after `.crawl`, `title` "Site Map". Not persisted, no rawValue. Update `WebStudioNavigationTests` that count `allCases`. Added in the same commit as the finished view, never before.
- `Panels/WebStudio/Explorer/SiteExplorerShell.swift`: `case .siteMap: SiteMapView(pane:explorer:theme:)` in the page switch; the picker picks it up from `allCases`.
- `Panels/SiteExplorerModel.swift`:
  - `@Published private(set) var mapRevision = 0` and `var pathTree: SitePathTree? { tree }`. Bump once at the end of each batch (after `discover`, per `readSitemaps` sitemap, after `addPageAndLinks`, on `open`/`move`), never per insert, because a sitemap can add tens of thousands.
  - `func showInConsole(_ directory: [String])`: sets `cwd` only if `tree.contains` and it is a directory; adds one transcript note; sends nothing.
  - `var openInBrowser: ((String) -> Void)?`.
- `Panels/HTTPClientPane.swift`: wire `explorer.openInBrowser` to `WorkspaceStore.shared.openLinkFromTerminal`, like `extraction.openInBrowser`. The pane's `show(.siteExplorer(.console))` is used for Show in Console.
- `.github/workflows/build.yml`: add `Sources/iTERMiNAL/HTTP/SiteMapRows.swift` after `SitePathTree.swift` in "Check input logic" (it uses `ListSelection.swift`, already listed).
- `scripts/input-logic-check/main.swift`: `checkSiteMap()`.

## Reused (paths)
`SitePathTree.entries(at:)`, `.isDirectory`, `.contains`, `.url(for:asDirectory:)`, `displayName`, `isPlainText` (HTTP/SitePathTree.swift); `SiteEntry`, `SiteProvenance.flags`; `ListSelection` (Input/ListSelection.swift); `explorer.loadIntoBuilder` and `BuilderReplacementGate` via `askToLoadAddress(.consoleLoad)` (reusing `.consoleLoad` avoids a new `BuilderReplacementSource` case; the confirm button reads "Replace", correct for Load only); `WorkspaceStore.openLinkFromTerminal`; `NSPasteboard` for Copy URL as elsewhere in the panels; `SiteExplorerShell.noteRow`.

## Behaviour
- **Actions** (button bar and context menu, acting on the selected row): Load as Request (gate decides replace-or-ask; builds a GET, nothing sent), Open in Browser (opens the in-app Browser panel; this is the same explicit user action as Extract's Open in Browser Panel, and the browser then loads that one page), Copy URL, Show in Console (selects the Console page with `cwd` set; no command run).
- **Sync**: `onChange(of: explorer.cwd)` selects and reveals the Console's directory; `onChange(of: explorer.mapRevision)` re-flattens, keeping the selection by id (`ListSelection.resolve`); a new origin (`explorer.origin` changed) clears selection and expansion. Folder selection never writes `cwd`.
- **Rows** show decoded name (`SiteEntry.name`), a folder/file glyph, provenance flags as text and VoiceOver ("in sitemap, linked"), and `N query variants` when `queryVariants > 0`. Implied directories (no provenance) are labelled "implied by a deeper path".
- Hostile names (control characters, bidi overrides) are already shown encoded by `SitePathTree.displayName`; rows use `entry.name` only, never decoded text.
- Controls are keyboard reachable with accessibility labels (CLAUDE.md UI gate: 0 unnamed).

## Verification
Commands run in this session, quoted in PROGRESS with output. Never `xcodebuild … test` on the real tree.
1. **Build (real tree, allowed):** `xcodegen generate && xcodebuild -project iTERMiNAL.xcodeproj -scheme iTERMiNAL -configuration Debug -destination 'platform=macOS' ONLY_ACTIVE_ARCH=NO CODE_SIGNING_ALLOWED=NO build`. Then `git status` to confirm `Resources/Info.plist` is not staged.
2. **Pure checks:** compile `scripts/input-logic-check` with the exact swiftc list from build.yml plus `SiteMapRows.swift`; run. Cases:
   - flattening: collapsed vs expanded, directories first, the row cap with its count, a 60-deep path;
   - keyboard reducer: ↑↓ at both ends, → on collapsed/expanded/leaf, ← on expanded/collapsed/root, Home/End, selection kept when a row disappears;
   - path-encoding: `my%20docs` shown "my docs" but its URL keeps `my%20docs`; `%2F` stays inside a segment; `bad%0Aname` and a bidi override stay encoded; Unicode; a literal `%25`; trailing-slash directory URL; `?q=` variants counted not listed; IPv6 and non-default-port origin roots; query never appended;
   - `consoleDirectory` for a file is its parent; for root is `[]`;
   - root/origin change clears selection.
3. **Unit tests in the mirror:** `ui-qa/mirror.sh "$PWD" /tmp/ws-o3`, then `xcodebuild … -skip-testing:UIQATests test` there. `WebStudioSiteMapTests`:
   - set `model.explorer.fetcher` to a counting closure (pattern: WebStudioLifecycleTests.swift:249) and assert **0 requests** after: showing `.siteExplorer(.siteMap)`, hosting `SiteMapView` in an `NSHostingView` (onAppear), expanding every folder, keyboard walk, selecting rows, resizing the host view across 3 widths (resize), and a new `HTTPClientModel` restore path (explorerDestination is not persisted; assert the default is `.console`);
   - Show in Console sets `cwd` and the page; Console `cd` is reflected as the map selection; folder selection leaves `cwd` unchanged (owner decision);
   - Load as Request goes through the gate: with unsent work it makes `replacementGate.pending` and loads nothing; with none it loads and sends nothing (counter 0); Copy URL puts the exact URL on the pasteboard;
   - `mapRevision` bumps once per sitemap batch, not per insert (feed 10,000 paths, assert revision delta ≤ small constant).
4. **Reviewer:** `web-studio-reviewer` subagent on `git diff 806dfd7..HEAD`; fix findings or record them.
5. **UI gate:** ask the owner first, then `ui-qa/capture.sh` + `ui-qa/check_frames.py` must report 0 clipped/overlapping/unnamed. Not run without a go-ahead. If declined, record "NOT RUN".
6. **Manual (M-check, owner):** map a real site; arrow through; confirm no traffic in the Network Activity Log on navigation (V45).
7. **Docs with exact evidence:** PROGRESS (O3 row, report, cursor), VALIDATION (V45 result), DEPENDENCIES (new relationship: `SiteExplorerModel.mapRevision`/`pathTree` ↔ `SiteMapView`; `.consoleLoad` reuse), DECISIONS (new rows: tree→Console is explicit; reuse `.consoleLoad`; crawl results are not in the map; revision per batch).

## Not doing
No fetching from the map; no probing for unknown paths; no new persisted keys or enum rawValues; no change to the archive, `.http`/env formats or DEPENDENCIES §2 IDs; no push, no merge (a push needs a PROGRESS.md-recorded authorization).

## Open items for the owner
- Open in Browser opens the in-app Browser panel (one explicit page load), same as Extract. Say if you want the system browser instead.
- The plan file lives outside the repo for now; I copy it to `docs/development/web-studio/` as part of the docs commit only if you want it in the repo.
