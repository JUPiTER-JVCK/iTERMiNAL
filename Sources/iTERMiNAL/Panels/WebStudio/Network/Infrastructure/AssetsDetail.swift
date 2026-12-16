import SwiftUI

struct AssetsDetail: View {
    @EnvironmentObject private var settings: AppSettings
    @ObservedObject private var tunnels = TunnelManager.shared
    @ObservedObject private var inventory = ProxmoxInventory.shared

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                content
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(12)
        }
    }

    private var content: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Configured relationships").font(.headline)
            if settings.sshConnections.isEmpty && settings.savedTunnels.isEmpty {
                Text("No saved SSH hosts or forwards.").foregroundStyle(.secondary)
            }
            ForEach(settings.sshConnections) { connection in
                VStack(alignment: .leading, spacing: 4) {
                    Text("\(InfrastructureText.name(connection)) · \(connection.host):\(connection.port)").font(.subheadline.bold())
                    ForEach(connection.forwards) { rule in Text("Session rule · \(rule.summary)") }
                    ForEach(settings.savedTunnels.filter { $0.connectionID == connection.id }) { tunnel in
                        Text("Saved tunnel · \(tunnel.summary)")
                    }
                }
            }
            ForEach(settings.savedTunnels.filter { tunnel in
                !settings.sshConnections.contains { $0.id == tunnel.connectionID }
            }) { tunnel in
                Text("\(tunnel.name) · Missing saved SSH host")
            }
            Divider()
            Text("Observed relationships").font(.headline)
            ForEach(tunnels.tunnels) { tunnel in
                Text(tunnel.summary)
                if InfrastructureText.hostLabel(tunnel.connectionID, in: settings) == "Missing saved SSH host" {
                    Text("Missing saved SSH host").foregroundStyle(.secondary)
                }
            }
            ForEach(settings.proxmoxHosts) { host in
                if let snapshot = inventory.snapshot(for: host) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(host.name).font(.subheadline.bold())
                        ProxmoxSnapshotStatus(snapshot: snapshot, host: host)
                        ForEach(snapshot.resources.nodes) { node in
                            Text("Node \(node.node)").font(.subheadline.bold())
                            ForEach(snapshot.resources.guests.filter { $0.node == node.node }) { guest in
                                Text(guestRelationship(guest))
                            }
                        }
                    }
                } else {
                    Text("\(host.name) · Proxmox snapshot unavailable").foregroundStyle(.secondary)
                }
            }
            if tunnels.tunnels.isEmpty && settings.proxmoxHosts.isEmpty {
                Text("No tunnel or guest relationships observed.").foregroundStyle(.secondary)
            }
        }
        .font(.callout)
        .textSelection(.enabled)
    }

    private func guestRelationship(_ guest: ProxmoxGuest) -> String {
        let matches = settings.sshConnections.filter { connection in
            guest.addresses.contains { $0.caseInsensitiveCompare(connection.host) == .orderedSame }
        }.map(InfrastructureText.name)
        let match = matches.isEmpty ? "" : " · Address matches saved host \(matches.joined(separator: ", "))"
        return "\(guest.kind.label) \(guest.displayName) · \(guest.status)\(match)"
    }
}
