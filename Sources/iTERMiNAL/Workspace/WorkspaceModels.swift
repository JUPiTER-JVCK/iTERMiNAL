import Foundation

enum SplitDirection: String, Codable {
    /// Side-by-side panes (rendered by PaneSplitView).
    case horizontal
    /// Stacked panes (rendered by PaneSplitView).
    case vertical
}

enum PaneKind {
    case terminal, browser, files, http
}

/// The content of one node in a tab's layout tree: either a leaf pane or a
/// split holding child nodes.
enum PaneContent {
    case terminal(TerminalSession)
    case browser(BrowserModel)
    case files(FileBrowserModel)
    case http(HTTPClientModel)
    case split(SplitDirection, [PaneNode])
}

final class PaneNode: ObservableObject, Identifiable {
    let id: UUID
    @Published var content: PaneContent

    init(id: UUID = UUID(), content: PaneContent) {
        self.id = id
        self.content = content
    }
}

final class WorkspaceTab: ObservableObject, Identifiable {
    let id: UUID
    @Published var customName: String?
    @Published var root: PaneNode
    /// Pinned tabs also appear in the sidebar's Pinned section.
    @Published var isPinned: Bool

    init(id: UUID = UUID(), customName: String? = nil, isPinned: Bool = false, root: PaneNode) {
        self.id = id
        self.customName = customName
        self.isPinned = isPinned
        self.root = root
    }

    var primarySession: TerminalSession? {
        root.firstTerminal()
    }

    var displayName: String {
        if let customName, !customName.isEmpty { return customName }
        return primarySession?.displayTitle ?? "Terminal"
    }
}

final class Workspace: ObservableObject, Identifiable {
    let id: UUID
    @Published var name: String
    @Published var tabs: [WorkspaceTab]
    @Published var accentID: String?

    init(id: UUID = UUID(), name: String, tabs: [WorkspaceTab] = [], accentID: String? = nil) {
        self.id = id
        self.name = name
        self.tabs = tabs
        self.accentID = accentID
    }
}

// MARK: - Tree traversal

extension PaneNode {
    func firstTerminal() -> TerminalSession? {
        switch content {
        case .terminal(let session):
            return session
        case .split(_, let children):
            for child in children {
                if let session = child.firstTerminal() { return session }
            }
            return nil
        case .browser, .files, .http:
            return nil
        }
    }

    func allSessions() -> [TerminalSession] {
        switch content {
        case .terminal(let session):
            return [session]
        case .split(_, let children):
            return children.flatMap { $0.allSessions() }
        case .browser, .files, .http:
            return []
        }
    }

    func allBrowsers() -> [BrowserModel] {
        switch content {
        case .browser(let browser):
            return [browser]
        case .split(_, let children):
            return children.flatMap { $0.allBrowsers() }
        case .terminal, .files, .http:
            return []
        }
    }

    func allHTTPClients() -> [HTTPClientModel] {
        switch content {
        case .http(let client):
            return [client]
        case .split(_, let children):
            return children.flatMap { $0.allHTTPClients() }
        case .terminal, .browser, .files:
            return []
        }
    }

    /// True when this node holds content directly rather than a split. A tab
    /// whose root is a leaf has exactly one pane, so it needs no focus ring.
    var isLeaf: Bool {
        if case .split = content { return false }
        return true
    }

    /// The leaf node whose terminal session has the given id.
    func leaf(containingSessionID sessionID: UUID) -> PaneNode? {
        switch content {
        case .terminal(let session):
            return session.id == sessionID ? self : nil
        case .split(_, let children):
            for child in children {
                if let node = child.leaf(containingSessionID: sessionID) { return node }
            }
            return nil
        case .browser, .files, .http:
            return nil
        }
    }

    /// The split node that directly contains `target` as a child.
    func parent(of target: PaneNode) -> PaneNode? {
        guard case .split(_, let children) = content else { return nil }
        if children.contains(where: { $0 === target }) { return self }
        for child in children {
            if let found = child.parent(of: target) { return found }
        }
        return nil
    }
}

// MARK: - Persistence snapshots

struct AppStateSnapshot: Codable {
    static let currentVersion = 1
    /// State written before the version field is version 1.
    var schemaVersion: Int? = nil

    func validateVersion() throws {
        let version = schemaVersion ?? 1
        guard (1...Self.currentVersion).contains(version) else {
            throw ArchiveError.unsupportedVersion(version)
        }
    }

    var workspaces: [WorkspaceSnapshot]
    var selectedTabID: UUID?
    /// Optional so older state files still decode.
    var recents: [RecentSession]?
    /// Also optional, for the same reason.
    var panels: PanelStateSnapshot?
}

/// The surrounding layout — which panels were up and what the dock held.
///
/// Dock terminals are recorded by where they pointed rather than by process:
/// a shell cannot outlive a quit, so restoring means starting fresh ones in
/// the same places.
struct PanelStateSnapshot: Codable {
    var openPanels: [String]
    var frontPanel: String?
    var rightRegionOpen: Bool
    var bottomDockOpen: Bool
    /// Directories only, which is all a dock tab could be before it could be
    /// remote. Still written so a state file from this build restores in an
    /// older one, and still read when `dockTabs` is absent.
    var dockDirectories: [String]
    /// The authoritative dock list. Optional because state files written
    /// before dock tabs could be remote do not have it.
    var dockTabs: [DockTabSnapshot]?
    var rightPanelWidth: Double?
    var bottomDockHeight: Double?
    /// How the trailing region's panels are arranged. Optional, so a state file
    /// from before they could be tiled still decodes — the arrangement is then
    /// built from `openPanels` — and a file written by this build still reads
    /// in an older one, which ignores it and shows the panels as tabs.
    ///
    /// Read leniently (see `DockLayoutField`): a layout that will not decode is
    /// not allowed to take every workspace down with it.
    var dockLayout: DockLayoutField?
    /// The panel that was standing alone in the region, if one was. Absent means
    /// the panels were arranged side by side.
    var dockFill: String?
}

/// One dock tab, and what it reconnects to.
struct DockTabSnapshot: Codable {
    var directory: String
    /// The saved connection a remote dock tab reopens; nil for a local shell.
    /// A connection deleted in the meantime falls back to a local shell rather
    /// than leaving a tab that can never start.
    var connectionID: UUID?
}

/// A session the user closed, kept so it can be reopened from the sidebar.
struct RecentSession: Codable, Identifiable, Hashable {
    var id: UUID
    var title: String
    var directory: String
    var connection: String?
    var closedAt: Date
    /// Set on an entry whose title was made by a build that names a tab after
    /// a line only when its shell was reading it (`EnteredLine`). Absent from
    /// older entries, whose title may be a password typed at a sudo or ssh
    /// prompt: those are renamed when read (`EnteredLine.recentTitle`).
    var titleVetted: Bool?

    var isRemote: Bool { connection != nil }
}

struct WorkspaceSnapshot: Codable {
    var id: UUID
    var name: String
    var tabs: [TabSnapshot]
    /// Older layouts inherit the app accent.
    var accentID: String? = nil
}

struct TabSnapshot: Codable {
    var id: UUID
    var customName: String?
    var root: PaneSnapshot
    /// Optional so layouts saved before pinning existed still decode.
    var isPinned: Bool?
}

indirect enum PaneSnapshot: Codable {
    /// `profile` is the id of the profile the shell was opened with. Optional so
    /// layouts saved before profiles existed still decode.
    case terminal(directory: String?, connection: String?, profile: String?)
    case browser(url: String?)
    case files(path: String?, connection: String?)
    /// The builder's URL field, the same as `browser`'s — not an explored
    /// host (there is no site-explorer state yet to persist). `historyID`
    /// is `HTTPHistoryStore`'s scope key for this pane; carrying the same
    /// one forward on restore is what lets the pane's history survive a
    /// relaunch instead of starting over under a freshly generated ID.
    ///
    /// Optional on the way in, though `snapshot()` always writes one: a
    /// layout saved before this field existed has to decode, because
    /// `WorkspaceStore.restore()` throws away the whole saved state when any
    /// single pane in it won't.
    case http(url: String?, historyID: UUID?)
    case split(direction: SplitDirection, children: [PaneSnapshot])
}

extension PaneNode {
    func snapshot() -> PaneSnapshot {
        switch content {
        case .terminal(let session):
            return .terminal(
                directory: session.currentDirectory,
                connection: session.kind.connectionID?.uuidString,
                profile: session.profileID?.uuidString
            )
        case .browser(let browser):
            return .browser(url: browser.urlText)
        case .files(let files):
            return .files(path: files.directory, connection: files.connectionID)
        case .http(let client):
            return .http(url: client.urlText.isEmpty ? nil : client.urlText, historyID: client.id)
        case .split(let direction, let children):
            return .split(direction: direction, children: children.map { $0.snapshot() })
        }
    }

    static func restore(_ snapshot: PaneSnapshot) -> PaneNode {
        switch snapshot {
        case .terminal(let directory, let connection, let profile):
            // A remote pane restores as a remote pane and redials on launch.
            let kind: SessionKind = connection
                .flatMap { UUID(uuidString: $0) }
                .map { SessionKind.remote($0) } ?? .localShell
            // The shell comes back with the profile it had — but not its
            // startup command, which only opening a tab yourself runs.
            return PaneNode(content: .terminal(
                TerminalSession(
                    kind: kind,
                    initialDirectory: directory,
                    profileID: profile.flatMap { UUID(uuidString: $0) }
                )
            ))
        case .browser(let url):
            return PaneNode(content: .browser(BrowserModel(initialURL: url)))
        case .files(let path, let connection):
            return PaneNode(content: .files(FileBrowserModel(path: path, connectionID: connection)))
        case .http(let url, let historyID):
            let client = HTTPClientModel(id: historyID ?? UUID())
            if let url { client.urlText = url }
            return PaneNode(content: .http(client))
        case .split(let direction, let children):
            return PaneNode(content: .split(direction, children.map { PaneNode.restore($0) }))
        }
    }
}

extension WorkspaceTab {
    func snapshot() -> TabSnapshot {
        TabSnapshot(id: id, customName: customName, root: root.snapshot(), isPinned: isPinned)
    }

    convenience init(snapshot: TabSnapshot) {
        self.init(
            id: snapshot.id,
            customName: snapshot.customName,
            isPinned: snapshot.isPinned ?? false,
            root: PaneNode.restore(snapshot.root)
        )
    }
}

extension Workspace {
    func snapshot() -> WorkspaceSnapshot {
        WorkspaceSnapshot(id: id, name: name, tabs: tabs.map { $0.snapshot() }, accentID: accentID)
    }

    convenience init(snapshot: WorkspaceSnapshot) {
        self.init(
            id: snapshot.id,
            name: Self.renamedDefault(snapshot.name),
            tabs: snapshot.tabs.map { WorkspaceTab(snapshot: $0) },
            accentID: snapshot.accentID
        )
    }

    /// Saved layouts name the automatic ones "Workspace 1", "Workspace 2"…;
    /// they are now "Space 1", "Space 2"…. Only that exact pattern is
    /// rewritten, so a name the person typed is never touched.
    private static func renamedDefault(_ name: String) -> String {
        let prefix = "Workspace "
        guard name.hasPrefix(prefix) else { return name }
        let number = name.dropFirst(prefix.count)
        guard !number.isEmpty, number.allSatisfy({ $0.isASCII && $0.isNumber }) else { return name }
        return "Space \(number)"
    }
}
