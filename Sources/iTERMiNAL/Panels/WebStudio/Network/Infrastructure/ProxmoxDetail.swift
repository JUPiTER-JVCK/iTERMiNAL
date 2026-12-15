import SwiftUI

struct ProxmoxDetail: View {
    @Binding var selection: UUID?
    @EnvironmentObject private var settings: AppSettings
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
        VStack(alignment: .leading, spacing: 9) {
            Picker("Saved Proxmox host", selection: $selection) {
                Text("Choose a host").tag(nil as UUID?)
                ForEach(settings.proxmoxHosts) { Text($0.name).tag(Optional($0.id)) }
            }
            if let host = settings.proxmoxHosts.first(where: { $0.id == selection }) {
                Button("Refresh Resources") { Task { await inventory.refresh(host) } }
                    .disabled(inventory.isRefreshing(host))
                if inventory.isRefreshing(host) { ProgressView().controlSize(.small) }
                if let failure = inventory.failure(for: host) {
                    Text(failure.label).foregroundStyle(Color.ink(.caution))
                }
                if let snapshot = inventory.snapshot(for: host) {
                    ProxmoxSnapshotStatus(snapshot: snapshot, host: host)
                    if !snapshot.resources.missingLists.isEmpty {
                        Text("Partial inventory · \(snapshot.resources.missingLists.joined(separator: ", "))")
                            .foregroundStyle(Color.ink(.caution))
                    }
                    ForEach(snapshot.resources.nodes) { node in
                        Text("\(node.node) · \(node.status ?? "Status unavailable")").font(.subheadline.bold())
                        ForEach(snapshot.resources.guests.filter { $0.node == node.node }) { guest in
                            Text("\(guest.kind.label) \(guest.vmid) · \(guest.displayName) · \(guest.status)")
                            if !guest.addresses.isEmpty {
                                Text(guest.addresses.joined(separator: ", ")).foregroundStyle(.secondary)
                            }
                        }
                    }
                    if snapshot.resources.nodes.isEmpty { Text("No nodes returned by the API.") }
                } else if !inventory.isRefreshing(host) && inventory.failure(for: host) == nil {
                    Text("Refresh to read this host’s resource summary.").foregroundStyle(.secondary)
                }
            }
            ConnectionsSettingsButton()
        }
        .font(.callout)
        .textSelection(.enabled)
    }
}
