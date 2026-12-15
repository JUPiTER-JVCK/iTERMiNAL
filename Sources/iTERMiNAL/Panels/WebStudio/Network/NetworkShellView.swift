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
            Group {
                if NetworkNavigatorLayout.usesMenu(width: proxy.size.width) {
                    VStack(alignment: .leading, spacing: 0) {
                        HStack(spacing: PanelMetrics.compact) {
                            NetworkNavigatorMenu(selection: $pane.networkDestination)
                            Spacer(minLength: 0)
                            alertsLink
                        }
                        .padding(.horizontal, PanelMetrics.inset)
                        .padding(.vertical, PanelMetrics.compact)
                        FadedDivider()
                        detail
                    }
                } else {
                    HStack(spacing: 0) {
                        VStack(alignment: .leading, spacing: 0) {
                            NetworkNavigator(selection: $pane.networkDestination)
                            FadedDivider()
                            alertsLink
                                .padding(PanelMetrics.compact)
                        }
                        .frame(width: NetworkNavigatorLayout.columnWidth)
                        Divider()
                        detail
                    }
                }
            }
            .frame(width: proxy.size.width, height: proxy.size.height, alignment: .topLeading)
        }
        .background(theme.background)
        .onAppear { pane.networkInspector.start() }
        .onChange(of: pane.networkInspector.refreshing) { old, new in
            for finished in old.subtracting(new) {
                let problem = pane.networkInspector.snapshots[finished]?.problem
                AccessibilityNotification.Announcement(
                    problem.map { "\(finished.title): \($0)" } ?? "\(finished.title) refreshed").post()
            }
        }
    }

    /// The one way to the Network Alerts preference, which lives in Settings (A25).
    private var alertsLink: some View {
        Button("Network Alerts…") {
            SettingsNavigator.request(.connections)
            openSettings()
        }
        .controlSize(.small)
        .help("Network Alerts are set in Settings › Connections")
    }

    @ViewBuilder
    private var detail: some View {
        Group {
            switch pane.networkDestination {
            case .hostLookup:
                HostLookupDetail(lookup: pane.lookup,
                                 lastResponse: pane.lastResponse,
                                 showLastConnection: pane.showLastConnection,
                                 inspectAddress: pane.openInIPCalculator)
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
