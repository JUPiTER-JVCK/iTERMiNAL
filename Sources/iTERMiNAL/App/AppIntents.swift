import AppIntents
import AppKit
import SwiftUI

// Actions for the Shortcuts app, Spotlight and Siri: open the app, a tab, a
// saved host, a workspace; start or stop a saved tunnel; list what is running.
//
// None of them runs a command or sends a key to a terminal. Shortcuts can be
// shared from a link, so an action that ran a command could arrive inside a
// shortcut and run without anyone reading it. "New Tab with Text" puts text at
// a new tab's prompt and leaves Return to the person, as Skills and the
// assistant do. A command can still be run from a shortcut with Run Shell
// Script, or with `iterminalctl terminal.send`, which needs the scripting API
// on and its token.

/// The main window's `openWindow`, kept from when the window first appeared, so
/// that an action — which runs outside any view — can open the window again
/// after it was closed.
enum WindowOpener {
    static var openWindow: OpenWindowAction?

    /// The main window, open and in front, with the Dock icon back if the menu
    /// bar item had taken it away.
    @MainActor
    static func showMain() {
        MenuBarPresence.mainWindowAppeared()
        if let open = openWindow { open(id: "main") }
        NSApp.activate()
    }
}

extension WindowOpener {
    /// The folder a Shortcuts file parameter stands for: itself when it is a
    /// folder on this Mac, the folder holding it when it is a file, and nil when
    /// it is neither — the tab then opens where new tabs do.
    static func folder(of file: IntentFile?) -> String? {
        guard let url = file?.fileURL, url.isFileURL else { return nil }
        var isFolder: ObjCBool = false
        guard FileManager.default.fileExists(atPath: url.path, isDirectory: &isFolder) else { return nil }
        return isFolder.boolValue ? url.path : url.deletingLastPathComponent().path
    }
}

/// Sits in the main window and hands its `openWindow` to `WindowOpener`.
struct WindowOpenerCapture: View {
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        Color.clear
            .frame(width: 0, height: 0)
            .onAppear { WindowOpener.openWindow = openWindow }
    }
}

// MARK: - Entities

/// A saved SSH host: its name and where it goes, and nothing else — no key
/// paths, options or commands.
struct HostEntity: AppEntity {
    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Saved Host"
    static let defaultQuery = HostQuery()

    let id: UUID
    let name: String
    let destination: String

    var displayRepresentation: DisplayRepresentation {
        DisplayRepresentation(title: "\(name)", subtitle: "\(destination)")
    }

    init(_ connection: SSHConnection) {
        id = connection.id
        name = connection.name.isEmpty ? connection.destination : connection.name
        destination = connection.destination
    }
}

struct HostQuery: EntityQuery {
    @MainActor
    func entities(for identifiers: [UUID]) async throws -> [HostEntity] {
        AppSettings.shared.sshConnections.filter { identifiers.contains($0.id) }.map(HostEntity.init)
    }

    @MainActor
    func suggestedEntities() async throws -> [HostEntity] {
        AppSettings.shared.sshConnections.map(HostEntity.init)
    }
}

struct WorkspaceEntity: AppEntity {
    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Workspace"
    static let defaultQuery = WorkspaceQuery()

    let id: UUID
    let name: String

    var displayRepresentation: DisplayRepresentation {
        DisplayRepresentation(title: "\(name)")
    }
}

struct WorkspaceQuery: EntityQuery {
    @MainActor
    func entities(for identifiers: [UUID]) async throws -> [WorkspaceEntity] {
        WorkspaceStore.shared.workspaces.filter { identifiers.contains($0.id) }.map { WorkspaceEntity(id: $0.id, name: $0.name) }
    }

    @MainActor
    func suggestedEntities() async throws -> [WorkspaceEntity] {
        WorkspaceStore.shared.workspaces.map { WorkspaceEntity(id: $0.id, name: $0.name) }
    }
}

/// A tunnel saved in Settings → Connections.
struct SavedTunnelEntity: AppEntity {
    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Saved Tunnel"
    static let defaultQuery = SavedTunnelQuery()

    let id: UUID
    let name: String

    var displayRepresentation: DisplayRepresentation {
        DisplayRepresentation(title: "\(name)")
    }
}

struct SavedTunnelQuery: EntityQuery {
    @MainActor
    func entities(for identifiers: [UUID]) async throws -> [SavedTunnelEntity] {
        AppSettings.shared.savedTunnels.filter { identifiers.contains($0.id) }
            .map { SavedTunnelEntity(id: $0.id, name: $0.name.isEmpty ? "Tunnel" : $0.name) }
    }

    @MainActor
    func suggestedEntities() async throws -> [SavedTunnelEntity] {
        AppSettings.shared.savedTunnels.map { SavedTunnelEntity(id: $0.id, name: $0.name.isEmpty ? "Tunnel" : $0.name) }
    }
}

// MARK: - Actions

struct OpenITerminalIntent: AppIntent {
    static let title: LocalizedStringResource = "Open iTERMiNAL"
    static let description = IntentDescription("Opens iTERMiNAL's window and brings it to the front.")
    static let openAppWhenRun = true

    @MainActor
    func perform() async throws -> some IntentResult {
        WindowOpener.showMain()
        return .result()
    }
}

struct NewTabIntent: AppIntent {
    static let title: LocalizedStringResource = "New Tab"
    static let description = IntentDescription("Opens a terminal tab on this Mac, in a folder if you give one. Nothing is run.")
    static let openAppWhenRun = true

    // Not limited to folders with `supportedContentTypes`, which needs macOS 15:
    // a file given here opens a tab in the folder it is in, as one dropped on
    // the Dock icon does.
    @Parameter(title: "Folder")
    var folder: IntentFile?

    @MainActor
    func perform() async throws -> some IntentResult {
        WindowOpener.showMain()
        _ = WorkspaceStore.shared.newTab(directory: WindowOpener.folder(of: folder))
        return .result()
    }
}

struct NewTabWithTextIntent: AppIntent {
    static let title: LocalizedStringResource = "New Tab with Text"
    static let description = IntentDescription(
        "Opens a terminal tab with the text at its prompt. It is not run: you read it, and press Return yourself. Line breaks become spaces."
    )
    static let openAppWhenRun = true

    @Parameter(title: "Text")
    var text: String

    // Not limited to folders with `supportedContentTypes`, which needs macOS 15:
    // a file given here opens a tab in the folder it is in, as one dropped on
    // the Dock icon does.
    @Parameter(title: "Folder")
    var folder: IntentFile?

    @MainActor
    func perform() async throws -> some IntentResult {
        WindowOpener.showMain()
        WorkspaceStore.shared.newTab(typing: text, directory: WindowOpener.folder(of: folder))
        return .result()
    }
}

struct ConnectToHostIntent: AppIntent {
    static let title: LocalizedStringResource = "Connect to Host"
    static let description = IntentDescription("Opens a tab to one of your saved SSH hosts, as Quick connect does.")
    static let openAppWhenRun = true

    @Parameter(title: "Host")
    var host: HostEntity

    @MainActor
    func perform() async throws -> some IntentResult {
        guard AppSettings.shared.sshConnections.contains(where: { $0.id == host.id }) else {
            throw ITerminalIntentError.notFound("That host is no longer saved.")
        }
        WindowOpener.showMain()
        _ = WorkspaceStore.shared.newTab(kind: .remote(host.id))
        return .result()
    }
}

struct OpenWorkspaceIntent: AppIntent {
    static let title: LocalizedStringResource = "Open Workspace"
    static let description = IntentDescription("Brings a workspace to the front.")
    static let openAppWhenRun = true

    @Parameter(title: "Workspace")
    var workspace: WorkspaceEntity

    @MainActor
    func perform() async throws -> some IntentResult {
        let store = WorkspaceStore.shared
        guard let found = store.workspaces.first(where: { $0.id == workspace.id }) else {
            throw ITerminalIntentError.notFound("That workspace is not there any more.")
        }
        WindowOpener.showMain()
        if let tab = found.tabs.first { store.selectedTabID = tab.id }
        return .result()
    }
}

struct StartSavedTunnelIntent: AppIntent {
    static let title: LocalizedStringResource = "Start Saved Tunnel"
    static let description = IntentDescription("Starts a tunnel saved in Settings → Connections, signing in with a key or the agent.")

    @Parameter(title: "Tunnel")
    var tunnel: SavedTunnelEntity

    @MainActor
    func perform() async throws -> some IntentResult {
        let settings = AppSettings.shared
        guard let saved = settings.savedTunnels.first(where: { $0.id == tunnel.id }) else {
            throw ITerminalIntentError.notFound("That tunnel is no longer saved.")
        }
        SavedTunnelRunner.shared.start(saved, settings: settings)
        return .result()
    }
}

struct StopSavedTunnelIntent: AppIntent {
    static let title: LocalizedStringResource = "Stop Saved Tunnel"
    static let description = IntentDescription("Stops a tunnel saved in Settings → Connections.")

    @Parameter(title: "Tunnel")
    var tunnel: SavedTunnelEntity

    @MainActor
    func perform() async throws -> some IntentResult {
        SavedTunnelRunner.shared.stop(tunnel.id)
        return .result()
    }
}

struct GetRunningTasksIntent: AppIntent {
    static let title: LocalizedStringResource = "Get Running Tasks"
    static let description = IntentDescription(
        "Lists the shells iTERMiNAL is running: each one's title, where it is, and for how long — as the Task manager shows them."
    )

    @MainActor
    func perform() async throws -> some IntentResult & ReturnsValue<[String]> {
        let now = Date()
        let lines = WorkspaceStore.shared.allTasks()
            .filter { $0.session.isRunning }
            .map { task -> String in
                var line = "\(task.session.displayTitle) — \(task.origin.label)"
                if let started = task.session.startedAt {
                    line += " — " + ShellIntegration.durationText(now.timeIntervalSince(started))
                }
                return line
            }
        return .result(value: lines)
    }
}

enum ITerminalIntentError: Error, CustomLocalizedStringResourceConvertible {
    case notFound(String)

    var localizedStringResource: LocalizedStringResource {
        switch self {
        case .notFound(let message): return "\(message)"
        }
    }
}

/// The actions offered without setting anything up, in Shortcuts and Spotlight.
struct ITerminalShortcuts: AppShortcutsProvider {
    @AppShortcutsBuilder
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: OpenITerminalIntent(),
            phrases: ["Open \(.applicationName)"],
            shortTitle: "Open",
            systemImageName: "terminal"
        )
        AppShortcut(
            intent: NewTabIntent(),
            phrases: ["New \(.applicationName) tab", "Open a tab in \(.applicationName)"],
            shortTitle: "New Tab",
            systemImageName: "plus.rectangle"
        )
        AppShortcut(
            intent: ConnectToHostIntent(),
            phrases: ["Connect with \(.applicationName)", "Connect to \(\.$host) with \(.applicationName)"],
            shortTitle: "Connect to Host",
            systemImageName: "network"
        )
    }
}
