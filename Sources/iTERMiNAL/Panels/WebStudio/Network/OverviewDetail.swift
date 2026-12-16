import SwiftUI

/// Network → Overview: what the app has already recorded about the network, with a
/// way to each page that shows it in full (O4).
///
/// It only reads. It holds the same shared models the other pages hold and adds no
/// observer, timer, request, lookup, probe, SSH test or tunnel of its own: opening it,
/// restoring a pane to it or resizing it changes what is drawn and nothing else. The
/// only buttons go to another page. One thing recurs: a redraw twice a minute (below) so "stale" is said when it becomes true; it reads nothing (A66).
struct OverviewDetail: View {
    @ObservedObject var pane: HTTPClientModel
    @ObservedObject private var inspector: NetworkInspectorModel
    @ObservedObject private var lookup: IPLookupModel
    @ObservedObject private var tunnels = TunnelManager.shared
    @ObservedObject private var saved = SavedTunnelRunner.shared
    @ObservedObject private var inventory = ProxmoxInventory.shared
    @ObservedObject private var health = NetworkHealth.shared
    @EnvironmentObject private var settings: AppSettings

    init(pane: HTTPClientModel) {
        self.pane = pane
        _inspector = ObservedObject(wrappedValue: pane.networkInspector)
        _lookup = ObservedObject(wrappedValue: pane.lookup)
    }

    var body: some View {
        // A redraw twice a minute, so "stale" is said when it becomes true. It reads
        // nothing: it only changes the date the lines are judged against.
        TimelineView(.periodic(from: .now, by: 30)) { clock in
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    section("This Mac", lines: thisMac(now: clock.date))
                    section("This pane", lines: thisPane())
                    section("Infrastructure", lines: infrastructure(now: clock.date))
                    Text("Shows only what this pane and this app have already recorded. Nothing on this page reads, looks up or connects; each page it opens does that only from its own buttons.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .padding(PanelMetrics.inset)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }

    // MARK: Sections

    private func section(_ title: String, lines: [Row]) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(title)
                .font(.headline)
                .accessibilityAddTraits(.isHeader)
                .padding(.horizontal, PanelMetrics.inset)
                .padding(.top, PanelMetrics.inset)
                .padding(.bottom, PanelMetrics.compact)
            ForEach(lines) { row in
                RowView(row: row)
                FadedDivider()
            }
        }
    }

    /// One line plus the one thing the page can do for it: go somewhere.
    struct Row: Identifiable {
        let line: OverviewLine
        /// `title` is what is drawn; `spoken` names the row too, so repeated buttons differ for VoiceOver.
        let action: (title: String, spoken: String, run: () -> Void)?
        var id: String { line.id }
    }

    private func go(_ line: OverviewLine) -> Row {
        Row(line: line, action: line.link.map { page in
            ("Open \(page.title)", page.title == line.title ? "Open \(page.title)" : "Open \(page.title) for \(line.title)",
             { pane.show(.network(page)) })
        })
    }

    private func thisMac(now: Date) -> [Row] {
        let path = inspector.path
        var rows = [go(NetworkOverviewSummary.pathLine(status: path?.status, interfaces: path?.interfaces ?? [],
                                                      capabilities: path?.capabilities ?? "", at: path?.at))]
        for category in LocalNetworkSnapshot.allCases {
            let reading = inspector.snapshots[category]
            let state: OverviewSnapshotState
            switch reading?.status(at: now, pathObservedAt: path?.at) {
            case nil: state = .notRead
            case .current: state = .current
            case .stale: state = .stale
            case .partial: state = .partial
            case .denied: state = .denied
            case .unavailable: state = .unavailable
            }
            rows.append(go(NetworkOverviewSummary.snapshotLine(
                id: "snapshot-\(category.rawValue)", title: category.title, state: state,
                at: reading?.at, link: Self.page(for: category))))
        }
        return rows
    }

    private func thisPane() -> [Row] {
        let response = pane.lastResponse
        var rows = [Row(line: NetworkOverviewSummary.responseLine(statusCode: response?.statusCode,
                                                                 address: response?.finalURL,
                                                                 at: response?.startedAt),
                        action: pane.canShowLastConnection ? ("View Connection", "View the last HTTP connection", { pane.showLastConnection() }) : nil)]
        rows.append(go(NetworkOverviewSummary.lookupLine(entryCount: lookup.entries.count, message: lookup.message)))
        rows.append(go(NetworkOverviewSummary.logLine(recording: inspector.recording,
                                                     count: inspector.history.count,
                                                     lastAt: inspector.history.last?.at)))
        return rows
    }

    private func infrastructure(now: Date) -> [Row] {
        let states = settings.savedTunnels.map { saved.state(of: $0.id) }
        let tunnelLine = NetworkOverviewSummary.tunnelLine(
            open: tunnels.tunnels.count, saved: states.count,
            starting: states.filter { $0 == .starting }.count,
            running: states.filter { $0 == .running }.count,
            failed: states.filter { if case .failed = $0 { return true } else { return false } }.count)
        let hosts = settings.proxmoxHosts.map { host -> OverviewProxmoxHost in
            // A refused or failed read is shown as such even when an older snapshot exists.
            if inventory.failure(for: host) != nil { return OverviewProxmoxHost(name: host.name, state: .failed) }
            guard let snapshot = inventory.snapshot(for: host) else {
                return OverviewProxmoxHost(name: host.name, state: .notRead)
            }
            return OverviewProxmoxHost(name: host.name, state: snapshot.isStale(now: now) ? .stale : .current)
        }
        return [go(tunnelLine),
                go(NetworkOverviewSummary.proxmoxLine(hosts: hosts)),
                go(NetworkOverviewSummary.alertsLine(enabled: health.enabled))]
    }

    /// The page that shows one local snapshot in full.
    static func page(for category: LocalNetworkSnapshot) -> NetworkDestination {
        switch category {
        case .interfaces: return .interfaces
        case .routes: return .routingTable
        case .ipv4Neighbors, .ipv6Neighbors: return .neighbors
        case .connections: return .sockets
        }
    }

    // MARK: One row

    private struct RowView: View {
        let row: Row

        var body: some View {
            HStack(alignment: .firstTextBaseline, spacing: PanelMetrics.inset) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(row.line.title).font(.callout.bold())
                    Label(row.line.freshness.label, systemImage: Self.symbol(row.line.freshness))
                        .font(.caption)
                        .foregroundStyle(row.line.freshness == .attention ? Color.ink(.caution) : .secondary)
                    Text(row.line.detail).font(.callout)
                    if let at = row.line.observedAt {
                        Text(at.formatted(date: .abbreviated, time: .standard))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                .textSelection(.enabled)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(row.line.spoken)
                Spacer(minLength: 0)
                if let action = row.action {
                    Button(action.title, action: action.run)
                        .controlSize(.small)
                        .fixedSize()
                        .accessibilityLabel(action.spoken)
                }
            }
            .padding(.horizontal, PanelMetrics.inset)
            .padding(.vertical, PanelMetrics.compact)
        }

        private static func symbol(_ freshness: OverviewFreshness) -> String {
            switch freshness {
            case .current: return "checkmark.circle"
            case .stale: return "clock.badge.exclamationmark"
            case .attention: return "exclamationmark.triangle"
            case .unknown: return "questionmark.circle"
            case .notRecorded: return "circle.dashed"
            }
        }
    }
}
