# O4 — Network Overview (design for owner approval)

## Context
Network has twelve pages in three groups (`NetworkDestination`, WebStudioNavigation.swift). O4 (IMPLEMENTATION_PLAN §14 item 10.4, VALIDATION V46) adds one **Overview** page that only *reads* state already recorded in memory and links to the canonical page for each item. It never starts, refreshes or probes anything and does not repeat the detail pages. Same shape as O3: one phase, branch `feature/web-studio-overview` (created from `origin/main` = `806dfd7`, done), stop for approval at the end. The case is added in the same commit as the finished view, never before.

## What the page shows (all already recorded; every item has a "Not recorded"/"Unknown" and a "Stale" state)
| Section | Source (read only) | Unknown / stale rule | Link to |
|---|---|---|---|
| This Mac's path | `pane.networkInspector.path` (`NetworkWatch.Observation`: status, interfaces, capabilities, `at`) | nil → "Unknown · waiting for macOS". Push-fed, so no stale state; shows observed-at | Interfaces |
| Local snapshots (5) | `networkInspector.snapshots[category]`, `Reading.status(at:pathObservedAt:)` | absent → "Not read yet" (no button to read here); `.stale/.partial/.denied/.unavailable` from existing status | Interfaces, Routing Table, Neighbors, Sockets |
| Last HTTP response in this pane | `pane.lastResponse` (status code, host of `finalURL`, `startedAt`), `pane.canShowLastConnection` | nil → "No HTTP response in this pane yet" | existing `pane.showLastConnection()` |
| Host Lookup | `pane.lookup.entries.count`, `.message` | empty → "No lookup run in this pane" | Host Lookup |
| Activity Log | `networkInspector.recording`, `history.count`, last entry | not recording → "Not recording; nothing observed" (distinct from "recording, 0 entries") | Activity Log |
| Tunnels | `TunnelManager.shared.tunnels` (open count), `SavedTunnelRunner.shared.states` × `AppSettings.savedTunnels` (running/starting/failed counts) | none → "No open or saved tunnels" | Tunnels |
| Proxmox | per `AppSettings.proxmoxHosts`: `ProxmoxInventory.shared.snapshot(for:)`, `.failure(for:)`, `Snapshot.isStale()` | no snapshot → "Not read" ; stale/failed wording matches `ProxmoxSnapshotStatus` | Proxmox, Assets |
| Alerts | `NetworkHealth.shared.enabled` | on/off | existing "Network Alerts…" (Settings) |

Not shown: guest lists, interface tables, socket rows (those pages own them). Last-response URL is shown as **host only** (query strings can hold secrets).

## Findings that shape the design
- The single `NWPathMonitor` subscription is `NetworkInspectorModel.start()` (NetworkInspectorView.swift:20), called by `NetworkShellView.onAppear`. Overview lives inside that shell and reads `networkInspector.path`; it adds **no** observer, `NotificationCenter` sink, timer or `start()` call.
- Existing pages already use `@ObservedObject` on the `shared` singletons (TunnelsDetail, ProxmoxDetail), so Overview does the same: SwiftUI re-renders on changes others make; the view starts nothing.
- Staleness clocks: use `TimelineView(.periodic)` like LocalSnapshotDetail does (a redraw, not a read).
- `NetworkDestination` is not persisted (comment in WebStudioNavigation.swift), so adding a case changes no raw value, `.http`/env format, archive or DEPENDENCIES §2 key. Restore cannot select it.
- Default page stays Host Lookup (test `testNetworkPagesRouteWithoutSideEffects` and the spec say Network opens there).

## Files
### New
1. `Sources/iTERMiNAL/Remote/NetworkOverviewSummary.swift` (Foundation-only, in the swiftc list): pure value logic, inputs are plain values, no singletons.
   - `OverviewFreshness { current, stale, unknown, notRecorded }` and `OverviewLine {title, detail, freshness, link: NetworkDestination?}`.
   - `NetworkOverviewSummary.tunnelLine(open:saved:)`, `proxmoxLine(hosts:)`, `lookupLine`, `logLine(recording:count:last:)`, `responseLine(status:host:at:)`: counts and wording in one testable place; `host(of:)` strips query/fragment/userinfo.
2. `Sources/iTERMiNAL/Panels/WebStudio/Network/OverviewDetail.swift`: SwiftUI page, `ScrollView` of grouped rows; each row: label, state text (not colour alone), and a `Button` "Open ▸ <page>" calling `pane.show(.network(page))` (navigation only). No `.task`/`onAppear` work. Footer: "Shows only what this pane and app have already recorded. Nothing here reads, looks up or connects."
3. `Tests/Networking/WebStudioOverviewTests.swift`.

### Changed
- `WebStudioNavigation.swift`: `case overview`; new `Group.summary` (title "Summary"), placed first so the list reads Summary › Overview, Diagnostics…; `group`/`title` ("Overview") switches. `allCases` order = list order (the pure check asserts it).
- `NetworkShellView.swift`: `case .overview: OverviewDetail(pane:)` in `detail`.
- `scripts/input-logic-check/main.swift`: update the "twelve pages" check to thirteen + group lists; add `checkNetworkOverview()`.
- `.github/workflows/build.yml`: add `NetworkOverviewSummary.swift` to "Check input logic".
- `Tests/Networking/WebStudioNavigationTests.swift`, `WebStudioIntegrationTests.swift`: only if they hard-code the count (they loop `allCases`, so likely no change).
- `ui-qa/Snapshots.swift`: scenes `network-overview` (empty/nothing recorded, and populated with a fake tunnel, a stale Proxmox snapshot and a response), light/dark, widths 360/640, plus Overview added to the no-side-effect loop at lines ~125–160. Fixture state is injected through the existing public setters (`ProxmoxInventory.record`, `networkInspector` test hooks) in the mirror only.

## Reused (paths)
`NetworkInspectorModel.path/snapshots/history/recording` (Panels/NetworkInspectorView.swift); `LocalNetworkSnapshot.Reading.status(at:pathObservedAt:)` (Remote/LocalNetworkSnapshot.swift); `TunnelManager.shared.tunnels`, `SavedTunnelRunner.state(of:)`/`State.label`/`isActive`; `ProxmoxInventory.snapshot/failure/Snapshot.isStale`; `ProxmoxSnapshotStatus`, `InfrastructureText` (Infrastructure/InfrastructureSupport.swift); `HTTPClientModel.show(_:)`, `showLastConnection()`, `canShowLastConnection` (HTTPClientPane.swift:664–684); `NetworkInspectorModel.pathDetail`; `SettingsNavigator.request(.connections, anchor: .networkAlerts)`; `Theme`, `PanelMetrics`, `FadedDivider`.

## Verification (commands run this session, quoted in PROGRESS)
1. **Build (real tree):** `xcodegen generate && xcodebuild -project iTERMiNAL.xcodeproj -scheme iTERMiNAL -configuration Debug -destination 'platform=macOS' ONLY_ACTIVE_ARCH=NO CODE_SIGNING_ALLOWED=NO build`; then `git status` to confirm `Resources/Info.plist` is not staged. Stage files by name.
2. **Pure checks:** compile `scripts/input-logic-check` with the exact swiftc list from build.yml + the new file. Cases: every state of each line (unknown, not recorded, current, stale, failed, partial), `host(of:)` on userinfo/query/IPv6/garbage, singular/plural counts, group/page order, page count 13 and titles unique.
3. **Unit tests in the mirror only:** `ui-qa/mirror.sh "$PWD" /tmp/ws-o4`, then `xcodebuild … -skip-testing:UIQATests test` there. `WebStudioOverviewTests`:
   - **Counts are 0** (counting fetcher on `model.explorer`, `lookup.entries`/`isWorking`, `networkInspector.refreshing`/`snapshots` empty, `TunnelManager.tunnels` and `SavedTunnelRunner.states` unchanged, `ProxmoxInventory` refreshing empty, injected Proxmox/SSH loaders counted): after `show(.network(.overview))` (navigation); hosting `OverviewDetail`/the shell in an `NSHostingView` in an offscreen window (onAppear); resizing the host across 360/520/640 (resize); a new `HTTPClientModel` (restore: default is `.hostLookup`, Overview not reachable by restore); clicking each link action (navigation only).
   - **Subscription:** `NetworkWatch` observer count unchanged by hosting Overview (one `observedPath` sink per pane: assert via posting a notification and counting `history` appends with recording on — one entry, not two).
   - **Pane/model identity:** `ObjectIdentifier` of `networkInspector`, `lookup`, `explorer`, `library` equal before/after showing Overview and after resize (pattern at Snapshots.swift:125–147); two panes: Overview in A shows A's response/log, B untouched, `b.networkDestination` unchanged.
   - Tunnel/Proxmox singletons mutated from outside re-render the summary (test the pure lines, not the view).
4. **Keyboard / accessibility:** the page is a `ScrollView` of `Button`s: Tab reaches every link in reading order, Space/Return activates, nothing is hover-only; each row combined into one VoiceOver element with a label such as "Tunnels, 1 open, 2 saved, 1 failed" plus a named "Open Tunnels" button; state is conveyed by text and an SF Symbol with a label, not colour. Headings carry `.isHeader`. `ui-qa/check_frames.py` unnamed-element count must be 0 (see 6). Test: the list/menu keeps one selection per pane; arrow keys in the sidebar move selection to Overview.
5. **Reviewer:** `web-studio-reviewer` on `git diff 806dfd7..HEAD`; fix or record.
6. **UI gate:** warn the owner first and get a go-ahead before `ui-qa/capture.sh` + `ui-qa/check_frames.py` (takes over mouse/keyboard); target 0 clipped/overlapping/unnamed. If declined, record "NOT RUN".
7. **Manual (owner):** open Network with the Network Activity Log recording and confirm no new row/traffic from opening Overview (V46: no observations, stale data, active tunnel, offline).
8. **Docs with exact evidence:** PROGRESS (O4 row, report, cursor), VALIDATION (V46 result), DEPENDENCIES (Overview ↔ `networkInspector`, `TunnelManager`, `SavedTunnelRunner`, `ProxmoxInventory`, `NetworkHealth`; no new keys), DECISIONS (Summary group first; default page unchanged; host-only URL; no refresh buttons on Overview; no second NetworkWatch subscription). Copy this plan to `docs/development/web-studio/O4_NETWORK_OVERVIEW_PLAN.md` in the docs commit.

## Not doing
No refresh/lookup/probe/SSH/tunnel/Proxmox action buttons on the page; no polling or timers beyond `TimelineView` redraw; no new persisted key, enum rawValue, `.http`/env/archive change; no change to which page Network opens on; no push (needs PROGRESS-recorded owner authorization), no merge.

## Open items for the owner
- Group name/placement: "Summary › Overview" as the first group (recommended) vs. inside Diagnostics.
- Last response shown as host only (recommended) vs. full final URL.
- Whether to include Alerts on/off (needs `NetworkHealth.shared`, read only).
