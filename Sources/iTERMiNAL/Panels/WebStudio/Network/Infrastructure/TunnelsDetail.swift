import SwiftUI

struct TunnelsDetail: View {
    @EnvironmentObject private var settings: AppSettings
    @ObservedObject private var store = WorkspaceStore.shared
    @ObservedObject private var tunnels = TunnelManager.shared
    @ObservedObject private var saved = SavedTunnelRunner.shared

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                content
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(12)
        }
    }

    private var terminalSessions: [TerminalSession] {
        (store.workspaces.flatMap(\.tabs).flatMap { $0.root.allSessions() } + store.dockSessions)
            .filter { $0.kind.connectionID != nil }
    }

    private var content: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("SSH session rules").font(.headline)
            ForEach(settings.sshConnections.filter { !$0.forwards.isEmpty }) { host in
                Text(InfrastructureText.name(host)).font(.subheadline.bold())
                ForEach(host.forwards) { rule in
                    Text(rule.summary)
                    if let problem = rule.problem { Text(problem).foregroundStyle(Color.ink(.caution)) }
                }
                if host.transport != .ssh {
                    Text("These rules apply to sessions using SSH transport.").foregroundStyle(.secondary)
                }
            }
            ForEach(terminalSessions) { session in
                TunnelSessionRulesStatus(session: session)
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
                        Text("\(InfrastructureText.hostLabel(tunnel.connectionID, in: settings)) · \(tunnel.summary)")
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
            ConnectionsSettingsButton()
        }
        .font(.callout)
        .textSelection(.enabled)
    }
}

private struct TunnelSessionRulesStatus: View {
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
