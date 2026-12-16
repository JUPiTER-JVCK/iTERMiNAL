import SwiftUI

/// Shared text helpers for the Infrastructure pages.
enum InfrastructureText {
    static func name(_ connection: SSHConnection) -> String {
        connection.name.isEmpty ? connection.host : connection.name
    }

    static func hostLabel(_ id: UUID?, in settings: AppSettings) -> String {
        guard let host = settings.sshConnections.first(where: { $0.id == id }) else {
            return "Missing saved SSH host"
        }
        return name(host)
    }
}

/// Observed/stale line for a Proxmox snapshot. Reads state only.
struct ProxmoxSnapshotStatus: View {
    let snapshot: ProxmoxInventory.Snapshot
    let host: ProxmoxHost
    @ObservedObject private var inventory = ProxmoxInventory.shared

    var body: some View {
        let stale = snapshot.isStale() || inventory.failure(for: host) != nil
        Text("\(stale ? "Stale snapshot" : "Observed") · \(snapshot.at.formatted(date: .abbreviated, time: .standard))")
            .font(.caption)
            .foregroundStyle(stale ? Color.ink(.caution) : .secondary)
    }
}

struct ConnectionsSettingsButton: View {
    @Environment(\.openSettings) private var openSettings

    var body: some View {
        Button("Connections Settings…") {
            SettingsNavigator.request(.connections)
            openSettings()
        }
    }
}
