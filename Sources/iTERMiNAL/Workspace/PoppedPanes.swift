import SwiftUI
import AppKit

// A pane in a window of its own.
//
// A terminal's view is a live AppKit view owned by its session and a web view is
// owned by its model, so neither can be drawn in two windows at once. A pop-out
// therefore moves the pane rather than copying it — and does so without touching
// the layout tree. The pane stays exactly where it was in its tab, so saving,
// the Tasks list, the sidebar and focus all carry on as before; the main window
// draws a placeholder in its place while the other window has it, and closing
// that window just stops drawing the placeholder. That is what puts the pane back
// where it came from.

/// What names a pop-out window: the id of the pane it holds.
///
/// Its own type, not a bare `UUID`: the Remote Desktop windows are a
/// `WindowGroup` keyed by `UUID` too, and `openWindow(value:)` could not tell the
/// two apart.
struct PoppedPaneID: Codable, Hashable {
    var id: UUID
}

extension Notification.Name {
    /// Asks the main window to open a pop-out window. `userInfo["id"]` is the
    /// pane's id — only a view has `openWindow`, so the request goes through one,
    /// as Remote Desktop's does.
    static let popOutPane = Notification.Name("iTERMiNAL.PopOutPane")
}

/// The panes that are in windows of their own right now.
///
/// Not saved: a window does not survive a quit, so a pane is back in its tab the
/// next time the app opens.
final class PoppedPanes: ObservableObject {
    static let shared = PoppedPanes()

    @Published private(set) var ids: Set<UUID> = []

    func contains(_ id: UUID) -> Bool { ids.contains(id) }

    /// Moves a pane into a window of its own. Only a pane that holds content
    /// can go: a split is the arrangement of the panes inside it.
    func popOut(_ node: PaneNode) {
        guard node.isLeaf, !ids.contains(node.id) else { return }
        if case .http(let model) = node.content { model.hostChanged() }
        ids.insert(node.id)
        NotificationCenter.default.post(name: .popOutPane, object: nil, userInfo: ["id": node.id])
    }

    /// Puts a pane back in its tab. The window notices it no longer holds
    /// anything and closes; one already closing arrives here from its own close.
    func bringBack(_ id: UUID) {
        guard ids.contains(id) else { return }
        if case .http(let model)? = WorkspaceStore.shared.paneNode(withID: id)?.content { model.hostChanged() }
        ids.remove(id)
        WorkspaceStore.shared.reveal(paneNodeID: id)
    }
}

// MARK: - Finding a pane

extension PaneNode {
    /// This node, or the one beneath it with `id`.
    func find(_ id: UUID) -> PaneNode? {
        if self.id == id { return self }
        if case .split(_, let children) = content {
            for child in children {
                if let found = child.find(id) { return found }
            }
        }
        return nil
    }
}

extension WorkspaceStore {
    func paneNode(withID id: UUID) -> PaneNode? {
        for workspace in workspaces {
            for tab in workspace.tabs {
                if let node = tab.root.find(id) { return node }
            }
        }
        return nil
    }

    /// Shows the tab a pane belongs to, with the pane focused, so a pane that
    /// has just come back is where the person is looking.
    func reveal(paneNodeID id: UUID) {
        for workspace in workspaces {
            for tab in workspace.tabs {
                guard let node = tab.root.find(id) else { continue }
                showTerminalSurface()
                // Focus first: selecting the tab keeps a focus that is already
                // inside it.
                if let session = node.firstTerminal() { focusedSessionID = session.id }
                selectedTabID = tab.id
                return
            }
        }
    }

    /// The focused pane, or a tab's only pane, in a window of its own.
    func popOutFocusedPane() {
        guard let tab = selectedTab else { return }
        if let focusedSessionID, let leaf = tab.root.leaf(containingSessionID: focusedSessionID) {
            PoppedPanes.shared.popOut(leaf)
        } else if tab.root.isLeaf {
            PoppedPanes.shared.popOut(tab.root)
        }
    }
}

// MARK: - The buttons

private struct HostPaneNodeKey: EnvironmentKey {
    static let defaultValue: PaneNode? = nil
}

extension EnvironmentValues {
    /// The pane a view is the content of, when it is in a tab's layout. Nil in a
    /// side panel and in the pop-out window itself, so the button hides there.
    var hostPaneNode: PaneNode? {
        get { self[HostPaneNodeKey.self] }
        set { self[HostPaneNodeKey.self] = newValue }
    }
}

/// The button in a pane's toolbar that moves it to a window of its own. Draws
/// nothing outside a tab's layout, so a pane's toolbar can carry it everywhere.
struct PopOutButton: View {
    @Environment(\.hostPaneNode) private var node

    var body: some View {
        if let node {
            Button {
                PoppedPanes.shared.popOut(node)
            } label: {
                Image(systemName: "arrow.up.right.square")
                    .frame(width: PanelMetrics.denseTarget, height: PanelMetrics.denseTarget)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help("Open in its own window")
            .accessibilityLabel("Open in its own window")
        }
    }
}

/// A terminal has no toolbar, so its button sits in the pane's top corner: a
/// faint arrow until the pointer is on it, then a bordered tile that follows the
/// curve it sits in.
struct TerminalPopOutCorner: View {
    let node: PaneNode
    @ObservedObject var session: TerminalSession
    /// The tab's only pane, which has no card of its own.
    let isSolo: Bool
    @State private var hovering = false
    @EnvironmentObject private var store: WorkspaceStore
    @EnvironmentObject private var settings: AppSettings
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.appThemeID) private var appThemeID

    /// The radius of the corner the button is in: the pane card's in a split,
    /// the window's content card's for a lone pane, and none for a lone pane
    /// with the panels beside it, whose corner there is square.
    private var outerRadius: CGFloat {
        if !isSolo { return PaneCard.cornerRadius(frameRadius: settings.frameCornerRadius) }
        return store.rightRegionOpen ? 0 : CGFloat(settings.frameCornerRadius)
    }

    var body: some View {
        let theme = Theme.current(for: colorScheme, themeID: appThemeID)
        // Not while the session's banner is up: its Reconnect and Restart
        // buttons are in this corner and must not be covered.
        if session.statusNote == nil {
            Button {
                PoppedPanes.shared.popOut(node)
            } label: {
                CornerTileFace(outerRadius: outerRadius, lit: hovering,
                               ink: theme.textPrimary, fill: theme.surface, rim: theme.textSecondary)
            }
            .buttonStyle(.plain)
            .onHover { hovering = $0 }
            .animation(Motion.hover, value: hovering)
            .padding([.top, .trailing], CornerTileFace.inset)
            .help("Open in its own window")
            .accessibilityLabel("Open in its own window")
        }
    }
}

/// A square button's face for a top trailing corner. Its own top trailing corner
/// runs parallel to the one outside it.
struct CornerTileFace: View {
    static let side: CGFloat = 36
    /// The room between the tile and the edges it sits against.
    static let inset: CGFloat = 3
    private static let innerRadius: CGFloat = 9

    let outerRadius: CGFloat
    let lit: Bool
    let ink: Color
    let fill: Color
    let rim: Color

    var body: some View {
        let shape = UnevenRoundedRectangle(
            topLeadingRadius: Self.innerRadius,
            bottomLeadingRadius: Self.innerRadius,
            bottomTrailingRadius: Self.innerRadius,
            topTrailingRadius: max(outerRadius - Self.inset, Self.innerRadius),
            style: .continuous
        )
        Image(systemName: "arrow.up.right.square")
            .font(.system(size: 15, weight: .medium))
            .foregroundStyle(ink.opacity(lit ? 1 : 0.28))
            .frame(width: Self.side, height: Self.side)
            .background(shape.fill(fill.opacity(lit ? 0.92 : 0)))
            .overlay(shape.strokeBorder(rim.opacity(lit ? 0.45 : 0)))
            .contentShape(shape)
    }
}

/// What the main window shows where a pane has gone to a window of its own.
struct PoppedOutPlaceholder: View {
    let node: PaneNode
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.appThemeID) private var appThemeID

    var body: some View {
        let theme = Theme.current(for: colorScheme, themeID: appThemeID)
        VStack(spacing: 10) {
            Image(systemName: "macwindow.on.rectangle")
                .font(.system(size: 26, weight: .light))
                .foregroundStyle(theme.textSecondary)
            Text("Open in its own window")
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(theme.textPrimary)
            Button("Bring Back") {
                PoppedPanes.shared.bringBack(node.id)
            }
            .controlSize(.small)
            Text("Closing that window puts it back here.")
                .font(.system(size: 11))
                .foregroundStyle(theme.textSecondary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(theme.background)
    }
}

// MARK: - The window

/// The window a popped-out pane lives in.
struct PoppedPaneWindow: View {
    let value: PoppedPaneID?
    @EnvironmentObject private var store: WorkspaceStore
    @ObservedObject private var popped = PoppedPanes.shared
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        if let id = value?.id, popped.contains(id), let node = store.paneNode(withID: id) {
            PoppedPaneContent(node: node)
        } else {
            // The pane has been brought back or closed — or this is a window
            // restored from a last launch, which holds nothing.
            Color.clear
                .frame(width: 1, height: 1)
                .onAppear { dismiss() }
        }
    }
}

private struct PoppedPaneContent: View {
    @ObservedObject var node: PaneNode
    @EnvironmentObject private var store: WorkspaceStore
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        // Closing the window — the red button, ⌘W — and the bar's return button
        // both put the pane back; `PopOutFrame` calls this for either.
        let bringBack = { PoppedPanes.shared.bringBack(node.id) }
        Group {
            switch node.content {
            case .terminal(let session):
                PoppedTerminal(session: session, bringBack: bringBack)
            case .browser(let model):
                PopOutFrame(title: "Browser", icon: SidePanel.browser.icon, bringBack: bringBack) {
                    BrowserPaneView(model: model)
                }
            case .files(let model):
                PopOutFrame(title: "Files", icon: SidePanel.files.icon, bringBack: bringBack) {
                    FilePaneView(model: model)
                }
            case .http(let model):
                PopOutFrame(title: SidePanel.http.title, icon: SidePanel.http.icon, bringBack: bringBack,
                            contentMinimum: SidePanel.http.popOutMinimum) {
                    HTTPClientPaneView(model: model)
                }
            case .split:
                // The pane was split while it was out here, so it is a layout
                // again and belongs in the tab.
                Color.clear.onAppear { PoppedPanes.shared.bringBack(node.id) }
            }
        }
        // No pop-out button inside the pop-out window.
        .environment(\.hostPaneNode, nil)
        // A tab or pane closed while this window is open does not announce
        // itself to the store's observers, so look now and then.
        .onReceive(Timer.publish(every: 1, on: .main, in: .common).autoconnect()) { _ in
            if store.paneNode(withID: node.id) == nil {
                PoppedPanes.shared.bringBack(node.id)
                dismiss()
            }
        }
    }
}

/// The terminal, with the shell's own title on the window as it changes.
private struct PoppedTerminal: View {
    @ObservedObject var session: TerminalSession
    let bringBack: () -> Void

    var body: some View {
        PopOutFrame(title: session.displayTitle, icon: "terminal", bringBack: bringBack) {
            TerminalPaneView(session: session, isSolo: true)
        }
    }
}
