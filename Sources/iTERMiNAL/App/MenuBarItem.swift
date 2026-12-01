import AppKit
import Combine
import SwiftUI

/// What the menu bar item's icon says: how many terminals want attention, and
/// how many tunnels are running. Kept up to date by what already publishes —
/// a terminal's mark, the tunnel runners — so nothing polls while the panel is
/// closed.
final class MenuBarStatus: ObservableObject {
    static let shared = MenuBarStatus()

    @Published private(set) var attentionCount = 0
    @Published private(set) var tunnelCount = 0

    private var subscriptions: Set<AnyCancellable> = []

    private init() {
        NotificationCenter.default.publisher(for: TerminalSession.attentionDidChange)
            .merge(with: NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification))
            .debounce(for: .milliseconds(200), scheduler: DispatchQueue.main)
            .sink { [weak self] _ in self?.recount() }
            .store(in: &subscriptions)
        SavedTunnelRunner.shared.$states
            .combineLatest(TunnelManager.shared.$tunnels)
            .receive(on: DispatchQueue.main)
            .sink { [weak self] states, tunnels in
                self?.tunnelCount = states.values.filter { $0 == .running }.count + tunnels.count
            }
            .store(in: &subscriptions)
        recount()
    }

    func recount() {
        attentionCount = WorkspaceStore.shared.allTasks().filter { $0.session.needsAttention }.count
    }

    var accessibilityLabel: String {
        var parts = ["iTERMiNAL"]
        if attentionCount > 0 { parts.append("\(attentionCount) need\(attentionCount == 1 ? "s" : "") attention") }
        if tunnelCount > 0 { parts.append("\(tunnelCount) tunnel\(tunnelCount == 1 ? "" : "s") running") }
        return parts.joined(separator: " — ")
    }
}

/// The icon: a terminal, filled while something wants attention. Two states
/// only, so it reads at menu bar size; the count is in its accessibility label
/// and in the panel.
struct MenuBarLabel: View {
    @ObservedObject var status = MenuBarStatus.shared

    var body: some View {
        Image(systemName: status.attentionCount > 0 ? "terminal.fill" : "terminal")
            .accessibilityLabel(status.accessibilityLabel)
    }
}

/// Whether the app shows in the Dock. With the menu bar item and "Keep running
/// with no window" both on, closing the main window takes the Dock icon away
/// too; opening the window brings it back.
enum MenuBarPresence {
    static func mainWindowAppeared() {
        if NSApp.activationPolicy() != .regular {
            NSApp.setActivationPolicy(.regular)
        }
    }

    static func mainWindowClosed() {
        let settings = AppSettings.shared
        guard settings.showMenuBarItem, settings.menuBarKeepsRunning else { return }
        NSApp.setActivationPolicy(.accessory)
    }
}

/// Builds the panel only while it is open. SwiftUI may keep a window-style
/// menu bar extra's content alive while it is closed, and the panel watches the
/// store, so it would otherwise be worked out again at every change to it.
struct MenuBarPanelHost: View {
    @State private var isOpen = false

    var body: some View {
        // A ZStack, not a Group: a Group's modifiers apply to each child, so
        // swapping the placeholder for the panel would itself call
        // onDisappear and swap it back.
        ZStack {
            if isOpen {
                MenuBarPanel()
            } else {
                Color.clear.frame(width: 340, height: 120)
            }
        }
        .onAppear { isOpen = true }
        .onDisappear { isOpen = false }
    }
}

/// The panel the menu bar item opens: what needs attention, what is running,
/// tunnels, saved hosts, and a few ways in. Each row acts through the store's
/// own methods — the ones the sidebar, the Task manager and Settings use — so
/// the panel cannot do anything those cannot.
struct MenuBarPanel: View {
    @EnvironmentObject private var settings: AppSettings
    @EnvironmentObject private var store: WorkspaceStore
    @ObservedObject private var runner = SavedTunnelRunner.shared
    @ObservedObject private var tunnels = TunnelManager.shared
    @ObservedObject private var status = MenuBarStatus.shared
    @Environment(\.openWindow) private var openWindow
    @Environment(\.openSettings) private var openSettings
    @State private var hostFilter = ""

    var body: some View {
        // Uptime ticks only while the panel is open.
        TimelineView(.periodic(from: .now, by: 1)) { context in
            let tasks = store.allTasks()
            VStack(alignment: .leading, spacing: 10) {
                attention(tasks.filter { $0.session.needsAttention })
                running(tasks, now: context.date)
                tunnelSection
                connect
                Divider()
                footer
            }
            .padding(12)
            .frame(width: 340)
        }
        .onAppear { status.recount() }
    }

    // MARK: Sections

    @ViewBuilder
    private func attention(_ tasks: [RunningTask]) -> some View {
        if !tasks.isEmpty {
            header("Needs attention")
            ForEach(tasks) { task in
                Button {
                    bringForward()
                    store.reveal(task)
                } label: {
                    HStack {
                        Image(systemName: "bell.badge")
                            .foregroundStyle(.orange)
                        Text(task.session.displayTitle).lineLimit(1)
                        Spacer()
                        Text(task.origin.label)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .font(.system(size: 12))
            }
        }
    }

    @ViewBuilder
    private func running(_ tasks: [RunningTask], now: Date) -> some View {
        let live = tasks.filter { $0.session.isRunning }
        if !live.isEmpty {
            header("Running")
            ForEach(live) { task in
                HStack(spacing: 8) {
                    VStack(alignment: .leading, spacing: 1) {
                        Text(task.session.displayTitle)
                            .font(.system(size: 12))
                            .lineLimit(1)
                        Text(task.origin.label)
                            .font(.system(size: 10))
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                    Spacer()
                    if let started = task.session.startedAt {
                        Text(ShellIntegration.durationText(now.timeIntervalSince(started)))
                            .font(.system(size: 10, design: .monospaced))
                            .foregroundStyle(.secondary)
                    }
                    Button("Go to") {
                        bringForward()
                        store.reveal(task)
                    }
                    Button("Stop") { store.stopTask(task) }
                }
                .controlSize(.small)
            }
        }
    }

    @ViewBuilder
    private var tunnelSection: some View {
        if !settings.savedTunnels.isEmpty || !tunnels.tunnels.isEmpty {
            header("Tunnels")
            ForEach(settings.savedTunnels) { tunnel in
                let state = runner.state(of: tunnel.id)
                HStack(spacing: 8) {
                    Circle()
                        .fill(state == .running ? Color.green : (state.isActive ? Color.yellow : Color.secondary.opacity(0.4)))
                        .frame(width: 7, height: 7)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(tunnel.name.isEmpty ? "Tunnel" : tunnel.name)
                            .font(.system(size: 12))
                            .lineLimit(1)
                        if case .failed(let reason) = state {
                            Text(reason)
                                .font(.system(size: 10))
                                .foregroundStyle(.red)
                                .lineLimit(2)
                        }
                    }
                    Spacer()
                    Toggle("", isOn: Binding(
                        get: { runner.state(of: tunnel.id).isActive },
                        set: { on in
                            if on { runner.start(tunnel, settings: settings) } else { runner.stop(tunnel.id) }
                        }
                    ))
                    .labelsHidden()
                    .toggleStyle(.switch)
                    .controlSize(.mini)
                }
            }
            ForEach(tunnels.tunnels) { tunnel in
                HStack {
                    Text(tunnel.summary)
                        .font(.system(size: 11))
                        .lineLimit(1)
                    Spacer()
                    Button("Close") { tunnels.close(tunnel.id) }
                        .controlSize(.small)
                }
            }
        }
    }

    @ViewBuilder
    private var connect: some View {
        if !settings.sshConnections.isEmpty {
            header("Connect")
            if settings.sshConnections.count > 8 {
                TextField("Filter hosts", text: $hostFilter)
                    .textFieldStyle(.roundedBorder)
                    .controlSize(.small)
            }
            let needle = hostFilter.trimmingCharacters(in: .whitespaces).lowercased()
            let hosts = settings.sshConnections.filter { connection in
                needle.isEmpty || "\(connection.name) \(connection.destination)".lowercased().contains(needle)
            }
            ForEach(hosts.prefix(12)) { connection in
                Button {
                    bringForward()
                    _ = store.newTab(kind: .remote(connection.id))
                } label: {
                    HStack {
                        Image(systemName: "network")
                        Text(connection.name.isEmpty ? connection.destination : connection.name)
                            .lineLimit(1)
                        Spacer()
                        if !connection.name.isEmpty {
                            Text(connection.destination)
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                        }
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .font(.system(size: 12))
            }
        }
    }

    private var footer: some View {
        VStack(alignment: .leading, spacing: 6) {
            footerButton("New Tab", icon: "plus") {
                bringForward()
                _ = store.newTab()
            }
            footerButton("New Tab at Folder…", icon: "folder") { newTabAtFolder() }
            footerButton("Open iTERMiNAL", icon: "macwindow") { bringForward() }
            footerButton("Settings…", icon: "gearshape") {
                NSApp.activate()
                openSettings()
            }
            footerButton("Quit iTERMiNAL", icon: "power") { NSApp.terminate(nil) }
        }
    }

    // MARK: Parts

    private func header(_ text: String) -> some View {
        Text(text.uppercased())
            .font(.system(size: 10, weight: .semibold))
            .foregroundStyle(.secondary)
            .padding(.top, 2)
    }

    private func footerButton(_ title: String, icon: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label(title, systemImage: icon)
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .font(.system(size: 12))
    }

    /// The main window, open and in front, with the Dock icon back if it was
    /// taken away. A closed `Window` scene is opened again by `openWindow`.
    private func bringForward() {
        MenuBarPresence.mainWindowAppeared()
        openWindow(id: "main")
        NSApp.activate()
    }

    private func newTabAtFolder() {
        bringForward()
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.allowsMultipleSelection = false
        panel.prompt = "Open Tab"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        FinderIntegration.shared.open(urls: [url])
    }
}
