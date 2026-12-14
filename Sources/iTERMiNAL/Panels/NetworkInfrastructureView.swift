import SwiftUI

struct NetworkInfrastructureView: View {
    private enum Section: String, CaseIterable {
        case assets = "Known Assets"
        case ports = "Port Reference"
        case ssh = "SSH Diagnostics"
        case forwards = "Forwards"
        case proxmox = "Proxmox"
        case health = "Health"
    }

    @EnvironmentObject private var settings: AppSettings
    @Environment(\.openSettings) private var openSettings
    @ObservedObject private var store = WorkspaceStore.shared
    @ObservedObject private var tunnels = TunnelManager.shared
    @ObservedObject private var saved = SavedTunnelRunner.shared
    @ObservedObject private var inventory = ProxmoxInventory.shared
    @ObservedObject private var health = NetworkHealth.shared
    @State private var section = Section.assets
    @State private var query = ""
    @State private var selectedSSH: UUID?
    @State private var selectedPVE: UUID?

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Picker("Infrastructure", selection: $section) {
                ForEach(Section.allCases, id: \.self) { Text($0.rawValue).tag($0) }
            }
            .padding(8)
            FadedDivider()
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    switch section {
                    case .assets: assets
                    case .ports: ports
                    case .ssh: ssh
                    case .forwards: forwards
                    case .proxmox: proxmox
                    case .health: healthSettings
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(12)
            }
        }
    }

    private func name(_ connection: SSHConnection) -> String {
        connection.name.isEmpty ? connection.host : connection.name
    }

    private func hostLabel(_ id: UUID?) -> String {
        guard let host = settings.sshConnections.first(where: { $0.id == id }) else {
            return "Missing saved SSH host"
        }
        return name(host)
    }

    private func connectionsSettings() {
        SettingsNavigator.request(.connections)
        openSettings()
    }

    private var assets: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Configured relationships").font(.headline)
            if settings.sshConnections.isEmpty && settings.savedTunnels.isEmpty {
                Text("No saved SSH hosts or forwards.").foregroundStyle(.secondary)
            }
            ForEach(settings.sshConnections) { connection in
                VStack(alignment: .leading, spacing: 4) {
                    Text("\(name(connection)) · \(connection.host):\(connection.port)").font(.subheadline.bold())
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
                if hostLabel(tunnel.connectionID) == "Missing saved SSH host" {
                    Text("Missing saved SSH host").foregroundStyle(.secondary)
                }
            }
            ForEach(settings.proxmoxHosts) { host in
                if let snapshot = inventory.snapshot(for: host) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(host.name).font(.subheadline.bold())
                        snapshotStatus(snapshot, host: host)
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
        }.map(name)
        let match = matches.isEmpty ? "" : " · Address matches saved host \(matches.joined(separator: ", "))"
        return "\(guest.kind.label) \(guest.displayName) · \(guest.status)\(match)"
    }

    private var ports: some View {
        VStack(alignment: .leading, spacing: 8) {
            TextField("Find a port or service", text: $query)
            Text("Common assignments are inferred from the port number. Several services can use the same port.")
                .font(.caption).foregroundStyle(.secondary)
            let entries = PortCatalog.reference(matching: query)
            if entries.isEmpty { Text("No catalog entries match.").foregroundStyle(.secondary) }
            ForEach(entries) { entry in
                VStack(alignment: .leading, spacing: 2) {
                    Text("\(entry.port) · \(entry.service.name)").font(.subheadline.bold())
                    Text(entry.service.summary).font(.callout)
                    Text(PortCatalog.range(of: entry.port)).font(.caption).foregroundStyle(.secondary)
                }
                Divider()
            }
        }
    }

    private var ssh: some View {
        VStack(alignment: .leading, spacing: 9) {
            Picker("Saved SSH host", selection: $selectedSSH) {
                Text("Choose a host").tag(nil as UUID?)
                ForEach(settings.sshConnections) { Text(name($0)).tag(Optional($0.id)) }
            }
            if let connection = settings.sshConnections.first(where: { $0.id == selectedSSH }) {
                ConnectionTestRow(connection: connection).id(connection)
            } else {
                Text("Select a saved host to run an explicit SSH file-access test.")
                    .font(.callout).foregroundStyle(.secondary)
            }
            Button("Connections Settings…", action: connectionsSettings)
        }
    }

    private var terminalSessions: [TerminalSession] {
        (store.workspaces.flatMap(\.tabs).flatMap { $0.root.allSessions() } + store.dockSessions)
            .filter { $0.kind.connectionID != nil }
    }

    private var forwards: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("SSH session rules").font(.headline)
            ForEach(settings.sshConnections.filter { !$0.forwards.isEmpty }) { host in
                Text(name(host)).font(.subheadline.bold())
                ForEach(host.forwards) { rule in
                    Text(rule.summary)
                    if let problem = rule.problem { Text(problem).foregroundStyle(Color.ink(.caution)) }
                }
                if host.transport != .ssh {
                    Text("These rules apply to sessions using SSH transport.").foregroundStyle(.secondary)
                }
            }
            ForEach(terminalSessions) { session in
                ForwardSessionStatus(session: session)
            }
            Text("Configured rules are passed to SSH at launch. Binding status is unavailable for these rules.")
                .foregroundStyle(.secondary)
            Divider()
            Text("On-demand tunnels").font(.headline)
            if tunnels.tunnels.isEmpty { Text("No open on-demand tunnels.").foregroundStyle(.secondary) }
            ForEach(tunnels.tunnels) { tunnel in
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(tunnel.summary)
                        Text(tunnel.viaSharedSignIn ? "Open · owned by shared SSH sign-in" : "Open · owned by iTERMiNAL")
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Button("Close") { tunnels.close(tunnel.id) }
                }
            }
            Divider()
            Text("Saved background tunnels").font(.headline)
            if settings.savedTunnels.isEmpty { Text("No saved background tunnels.").foregroundStyle(.secondary) }
            ForEach(settings.savedTunnels) { tunnel in
                let state = saved.state(of: tunnel.id)
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(tunnel.name).font(.subheadline.bold())
                        Text("\(hostLabel(tunnel.connectionID)) · \(tunnel.summary)")
                        Text(state.label).foregroundStyle(.secondary)
                        if state == .running, tunnel.forward.kind == .remote {
                            Text("SSH is running. Remote listener status is unavailable.").foregroundStyle(.secondary)
                        }
                    }
                    Spacer()
                    if state.isActive {
                        Button("Stop") { saved.stop(tunnel.id) }
                    } else {
                        Button("Start") { saved.start(tunnel, settings: settings) }
                            .disabled(!settings.sshConnections.contains { $0.id == tunnel.connectionID })
                    }
                }
            }
            Button("Connections Settings…", action: connectionsSettings)
        }
        .font(.callout)
    }

    private var proxmox: some View {
        VStack(alignment: .leading, spacing: 9) {
            Picker("Saved Proxmox host", selection: $selectedPVE) {
                Text("Choose a host").tag(nil as UUID?)
                ForEach(settings.proxmoxHosts) { Text($0.name).tag(Optional($0.id)) }
            }
            if let host = settings.proxmoxHosts.first(where: { $0.id == selectedPVE }) {
                Button("Refresh Resources") { Task { await inventory.refresh(host) } }
                    .disabled(inventory.isRefreshing(host))
                if inventory.isRefreshing(host) { ProgressView().controlSize(.small) }
                if let failure = inventory.failure(for: host) {
                    Text(failure.label).foregroundStyle(Color.ink(.caution))
                }
                if let snapshot = inventory.snapshot(for: host) {
                    snapshotStatus(snapshot, host: host)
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
            Button("Connections Settings…", action: connectionsSettings)
        }
        .font(.callout)
        .textSelection(.enabled)
    }

    private func snapshotStatus(_ snapshot: ProxmoxInventory.Snapshot, host: ProxmoxHost) -> some View {
        let stale = snapshot.isStale() || inventory.failure(for: host) != nil
        return Text("\(stale ? "Stale snapshot" : "Observed") · \(snapshot.at.formatted(date: .abbreviated, time: .standard))")
            .font(.caption)
            .foregroundStyle(stale ? Color.ink(.caution) : .secondary)
    }

    private var healthSettings: some View {
        VStack(alignment: .leading, spacing: 8) {
            Toggle("Network health notifications",
                   isOn: Binding(get: { health.enabled }, set: health.setEnabled))
            Text("Receive macOS banners for network loss and recovery, tunnel failures, and SSH reconnect attempts.")
                .font(.callout).foregroundStyle(.secondary)
        }
    }
}

private struct ForwardSessionStatus: View {
    @ObservedObject var session: TerminalSession

    var body: some View {
        let configured = session.connection?.forwards.filter(\.isValid) ?? []
        let launched = session.launchedForwards
        if !configured.isEmpty || !launched.isEmpty {
            VStack(alignment: .leading, spacing: 3) {
                Text(session.displayTitle).font(.subheadline.bold())
                if !session.isRunning {
                    Text("Session stopped · rules apply at next SSH launch")
                } else if session.connection?.transport != .ssh && launched.isEmpty {
                    Text("Session rules apply with SSH transport.")
                } else if configured != launched {
                    Text("Restart this SSH session to apply changes.")
                } else {
                    Text("Passed to the running SSH client · listener status unavailable")
                }
            }
            .foregroundStyle(.secondary)
        }
    }
}
