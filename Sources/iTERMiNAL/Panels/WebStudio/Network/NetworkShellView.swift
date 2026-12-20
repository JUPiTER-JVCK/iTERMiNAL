import SwiftUI

/// Web Studio's Network section: one grouped list of tools beside the chosen one.
///
/// Network observation starts here, when the section first appears, as it did
/// before the tools had their own pages (D39): the Activity Log then has what
/// happened since, whichever page was open. Nothing else starts by appearing —
/// lookups, snapshot reads, SSH tests and Proxmox reads each wait for their button.
struct NetworkShellView: View {
    @ObservedObject var pane: HTTPClientModel

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.appThemeID) private var appThemeID
    @Environment(\.openSettings) private var openSettings
    /// The saved host chosen on the SSH and Proxmox pages, kept while Network is open.
    @State private var sshHost: UUID?
    @State private var proxmoxHost: UUID?

    var body: some View {
        let theme = Theme.current(for: colorScheme, themeID: appThemeID)
        GeometryReader { proxy in
            let menu = PanelFit.networkMenu(width: Double(proxy.size.width))
            // The page keeps one place in the tree whichever way the list is shown,
            // so crossing the breakpoint never rebuilds it (a search, a running SSH
            // test and scroll positions stay).
            HStack(spacing: 0) {
                if !menu {
                    VStack(alignment: .leading, spacing: 0) {
                        NetworkNavigator(selection: $pane.networkDestination)
                        FadedDivider()
                        alertsLink(compact: false)
                            .padding(PanelMetrics.compact)
                    }
                    .frame(width: NetworkNavigatorLayout.columnWidth)
                    .background(theme.sidebar)
                    Divider()
                }
                VStack(alignment: .leading, spacing: 0) {
                    if menu {
                        HStack(spacing: PanelMetrics.compact) {
                            NetworkNavigatorMenu(selection: $pane.networkDestination,
                                                 compact: proxy.size.width < 360)
                            Spacer(minLength: 0)
                            alertsLink(compact: true)
                        }
                        .padding(.horizontal, PanelMetrics.inset)
                        .padding(.vertical, PanelMetrics.compact)
                        FadedDivider()
                    }
                    detail
                }
            }
            .frame(width: proxy.size.width, height: proxy.size.height, alignment: .topLeading)
        }
        .background(theme.background)
        .background(RefreshAnnouncer(model: pane.networkInspector))
        .onAppear { pane.networkInspector.start() }
    }

    /// The one way to the Network Alerts preference, which lives in Settings (A25).
    private func alertsLink(compact: Bool) -> some View {
        Button(compact ? "Alerts…" : "Network Alerts…") {
            SettingsNavigator.request(.connections, anchor: .networkAlerts)
            openSettings()
        }
        .buttonStyle(PanelActionStyle(height: PanelMetrics.iconTarget, horizontalPadding: 8))
        .fixedSize()
        .accessibilityLabel("Network Alerts…")
        .help("Opens Settings › Connections at Network Alerts")
    }

    @ViewBuilder
    private var detail: some View {
        Group {
            switch pane.networkDestination {
            case .overview:
                OverviewDetail(pane: pane)
            case .hostLookup:
                IPLookupView(model: pane.lookup, inspectAddress: pane.openInIPCalculator)
            case .ipCalculator:
                IPCalculatorDetail(model: pane.networkInspector.address)
            case .portReference:
                PortReferenceDetail()
            case .interfaces, .routingTable, .neighbors, .sockets:
                LocalSnapshotDetail(model: pane.networkInspector,
                                    destination: pane.networkDestination,
                                    neighborTable: $pane.neighborTable)
            case .activityLog:
                ActivityLogDetail(model: pane.networkInspector)
            case .assets:
                AssetsDetail()
            case .ssh:
                SSHDetail(selection: $sshHost)
            case .tunnels:
                TunnelsDetail()
            case .proxmox:
                ProxmoxDetail(selection: $proxmoxHost)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
}

/// Says when a snapshot read finishes. It watches the inspector model itself: the
/// pane does not pass that model's changes on, so the shell alone would not see them.
private struct RefreshAnnouncer: View {
    @ObservedObject var model: NetworkInspectorModel

    var body: some View {
        Color.clear
            .accessibilityHidden(true)
            .onChange(of: model.refreshing) { old, new in
                for finished in old.subtracting(new) {
                    let problem = model.snapshots[finished]?.problem
                    AccessibilityNotification.Announcement(
                        problem.map { "\(finished.title): \($0)" } ?? "\(finished.title) refreshed").post()
                }
            }
    }
}
