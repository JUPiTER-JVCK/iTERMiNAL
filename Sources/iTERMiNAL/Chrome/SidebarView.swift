import SwiftUI
import AppKit

/// The workspaces panel, opened from the left rail: a titled header with
/// search and a pin button, a New terminal row, three collapsible sections
/// (Pinned, Projects, Recents), and a status row at the bottom. Docked beside
/// the content when pinned, floating over it until dismissed when not.
struct SidebarView: View {
    @EnvironmentObject private var store: WorkspaceStore
    @EnvironmentObject private var settings: AppSettings
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.appThemeID) private var appThemeID
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var query = ""
    @State private var searchVisible = false
    @FocusState private var searchFocused: Bool
    @State private var hasSearchResults = false
    /// Spaces whose folder the person has closed. Tracked as the exception so
    /// every space, including one created later, starts open.
    @State private var collapsedWorkspaces: Set<UUID> = []
    /// Workspaces whose "Show more" has been used, listing every tab rather
    /// than the first few.
    @State private var showAllWorkspaces: Set<UUID> = []
    @State private var renamingTab: WorkspaceTab?
    @State private var renamingWorkspace: Workspace?
    @State private var renameText = ""
    /// The terminal being dragged to another space, if one is. Held in `@State`
    /// — which keeps it alive without watching it — so that moving the pointer
    /// redraws the ghost and its mark and not the whole list.
    @State private var drag = SidebarDragModel()

    /// How many tabs a project shows before "Show more".
    private let collapsedTabLimit = 5

    var body: some View {
        let theme = Theme.current(for: colorScheme, themeID: appThemeID)
        VStack(alignment: .leading, spacing: 0) {
            header(theme: theme)

            if searchVisible {
                searchField(theme: theme)
            }

            ScrollView {
                VStack(alignment: .leading, spacing: 1) {
                    SidebarActionRow(icon: "square.and.pencil", title: "New Terminal Tab",
                                     shortcutHint: ShortcutCatalog.hint(for: "tab.new")) {
                        store.newTab()
                        dismissIfFloating()
                    }

                    pinnedSection(theme: theme)
                    if query.isEmpty {
                        projectsSection(theme: theme)
                    } else {
                        matchingSpaces
                    }
                    // Each appears once there is something to list: the
                    // composer's shell after it has run a command, the AI after
                    // a message has been sent.
                    SidebarComposerSection(query: query, onDone: dismissIfFloating)
                    SidebarAISection(query: query, onDone: dismissIfFloating)
                    notesSection(theme: theme)
                    recentsSection(theme: theme)
                    if !query.isEmpty && !hasSearchResults {
                        Text("No matches. Try a shorter search.")
                            .font(.system(size: 12))
                            .foregroundStyle(theme.textSecondary)
                            .padding(PanelMetrics.inset)
                    }
                }
                .onPreferenceChange(SidebarMatchKey.self) { hasSearchResults = $0 }
                // Rows report where they are, and the drag where the pointer
                // is, in this one space — see `SidebarDragModel`.
                .coordinateSpace(name: SidebarDrag.space)
                .onPreferenceChange(SidebarSlotFramesKey.self) { drag.frames = $0 }
                .overlay(alignment: .topLeading) { SidebarDragOverlay(model: drag) }
                .padding(.top, 4)
                .padding(.bottom, 8)
            }

            Spacer(minLength: 0)
            SidebarStatusRow()
        }
        // The same surface as the bars it sits beside: flat, translucent or
        // tinted, whatever Appearance → Workspace frame says.
        .background { FrameSurface() }
        .alert("Rename Tab", isPresented: isRenamingTab, presenting: renamingTab) { tab in
            TextField("Name", text: $renameText)
            Button("Rename") {
                let name = renameText.trimmingCharacters(in: .whitespacesAndNewlines)
                tab.customName = name.isEmpty ? nil : name
                store.scheduleSave()
            }
            Button("Cancel", role: .cancel) {}
        }
        .alert("Rename Space", isPresented: isRenamingWorkspace, presenting: renamingWorkspace) { workspace in
            TextField("Name", text: $renameText)
            Button("Rename") {
                workspace.name = renameText.trimmingCharacters(in: .whitespacesAndNewlines)
                store.scheduleSave()
            }
            .disabled(renameText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            Button("Cancel", role: .cancel) {}
        }
        // Only in the build the Screenshots workflow makes: the folders start
        // shut, and the capture cannot click them open.
        #if SCREENSHOTS
        .onReceive(NotificationCenter.default.publisher(for: .screenshotsExpandSidebar)) { _ in
            collapsedWorkspaces = []
        }
        #endif
    }

    // MARK: Header

    private func header(theme: Theme) -> some View {
        HStack(spacing: 4) {
            Text("Spaces")
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(theme.textPrimary)
                .lineLimit(1)

            Spacer()

            SidebarHeaderButton(
                icon: "magnifyingglass",
                help: searchVisible ? "Close search" : "Search",
                label: searchVisible ? "Close search" : "Search sidebar"
            ) {
                if searchVisible { closeSearch() }
                else { withAnimation(Motion.disclosure) { searchVisible = true } }
            }

            // Pinned: docked beside the content and stays. Unpinned: floats
            // over it, and goes away when you pick something or click off.
            SidebarHeaderButton(
                icon: settings.railPanelPinned ? "pin.fill" : "pin",
                help: settings.railPanelPinned ? "Unpin — float over the content" : "Pin — keep beside the content",
                label: settings.railPanelPinned ? "Unpin spaces panel" : "Pin spaces panel",
                isActive: settings.railPanelPinned,
                bounce: settings.railPanelPinned
            ) {
                withAnimation(Motion.panel) { settings.railPanelPinned.toggle() }
            }
        }
        .foregroundStyle(theme.textSecondary)
        // The title on the panel's content edge; the heading icon, not its
        // tile, sits 17 pt from the far side, as the section buttons do.
        .padding(.leading, WindowChrome.sidebarContentInset)
        .padding(.trailing, WindowChrome.sidebarContentInset
                 - (settings.interfaceDensity.headerTarget - settings.interfaceDensity.headerGlyph) / 2)
        .frame(height: 44)
    }

    /// A floating panel has done its job once you've gone somewhere; a
    /// pinned one stays put.
    private func dismissIfFloating() {
        guard !settings.railPanelPinned else { return }
        withAnimation(Motion.panel) { settings.railPanelOpen = false }
    }

    private func closeSearch() {
        searchFocused = false
        withAnimation(Motion.disclosure) {
            query = ""
            searchVisible = false
        }
        // SwiftUI releases the field editor as the search row disappears.
        // Wait for that release, keeping any new responder the user chose.
        guard let session = store.focusedSession, let window = session.engine.view.window,
              window.isKeyWindow else { return }
        DispatchQueue.main.async { [weak window] in
            guard let window, window.isKeyWindow, !searchVisible,
                  store.focusedSession === session, session.engine.view.window === window,
                  window.firstResponder == nil || window.firstResponder === window else { return }
            session.engine.takeFocus()
        }
    }

    private func searchField(theme: Theme) -> some View {
        HStack(spacing: 6) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 11))
                .foregroundStyle(theme.textSecondary)
            TextField("Search", text: $query)
                .textFieldStyle(.plain)
                .font(.system(size: 12))
                .focused($searchFocused)
                .onAppear {
                    // The field joins the key-view loop after the disclosure begins.
                    DispatchQueue.main.async { if searchVisible { searchFocused = true } }
                }
                .onExitCommand { closeSearch() }
                .frame(minHeight: 22)
            if !query.isEmpty {
                SidebarHeaderButton(
                    icon: "xmark.circle.fill",
                    help: "Clear search",
                    label: "Clear search",
                    showsHelp: false
                ) {
                    query = ""
                    searchFocused = true
                }
            }
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 2)
        .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(theme.surface.opacity(0.6)))
        .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(theme.surfaceBorder))
        // 8 + 9: the glass sits on the content edge, like the rows below it.
        .padding(.horizontal, 8)
        .padding(.bottom, 4)
        .transition(Motion.bannerTransition(reduceMotion: reduceMotion))
    }

    // MARK: Sections

    @ViewBuilder
    private func pinnedSection(theme: Theme) -> some View {
        let tabs = matching(store.pinnedTabs)
        if !tabs.isEmpty {
            SidebarSectionHeader(
                title: "Pinned", searching: !query.isEmpty,
                isExpanded: $settings.pinnedExpanded,
                showsDot: false
            )
            if settings.pinnedExpanded || !query.isEmpty {
                ForEach(tabs) { tab in
                    tabRow(tab, indented: false)
                }
            }
        }
    }

    @ViewBuilder
    private func projectsSection(theme: Theme) -> some View {
        SidebarSectionHeader(
            title: "Spaces",
            isExpanded: $settings.projectsExpanded,
            showsDot: store.workspaces.contains { workspace in
                workspace.tabs.contains { tab in
                    // Attention counts wherever it happened: in the tab you
                    // are looking at (another pane of a split can ring), and
                    // in any pane, not just the tab's primary one. Gating it
                    // on "some other tab" and on primarySession meant a
                    // collapsed Projects header showed nothing at all for a
                    // split pane that was asking for you.
                    if tab.root.allSessions().contains(where: \.needsAttention) {
                        return true
                    }
                    return tab.id != store.selectedTabID
                        && (tab.primarySession?.isRunning ?? false)
                }
            }
        ) {
            SidebarHeaderButton(icon: "folder.badge.plus", help: "New Space") {
                store.newWorkspace()
            }
        }

        if settings.projectsExpanded {
            ForEach(store.workspaces) { workspace in
                workspaceGroup(workspace, theme: theme)
            }
        }
    }

    /// Search has no disclosure controls. Matching spaces and tabs appear
    /// regardless of the saved section, folder and “Show more” preferences.
    private var matchingSpaces: some View {
        ForEach(store.workspaces) { space in
            let tabs = space.name.localizedCaseInsensitiveContains(query) ? space.tabs : matching(space.tabs)
            if !tabs.isEmpty {
                SidebarSearchHeading(title: space.name)
                ForEach(tabs) { tab in
                    tabRow(tab, indented: true)
                    paneRows(for: tab, in: space)
                }
            }
        }
    }

    /// Which of a workspace's tabs to list.
    ///
    /// Three states, not two. A closed folder shows nothing — that is what
    /// closing it is for; it used to still list six. An open one shows the
    /// first few, and "Show more" opens the rest. Search is handled separately.
    ///
    /// Kept out of the ViewBuilder below on purpose: a builder reads plain
    /// statements as view content, so branching to pick a value has to happen
    /// in an ordinary function.
    private func visibleTabs(
        _ tabs: [WorkspaceTab],
        in workspace: Workspace,
        isExpanded: Bool
    ) -> [WorkspaceTab] {
        guard isExpanded else { return [] }
        if showAllWorkspaces.contains(workspace.id) { return tabs }
        return Array(tabs.prefix(collapsedTabLimit))
    }

    @ViewBuilder
    private func workspaceGroup(_ workspace: Workspace, theme: Theme) -> some View {
        let tabs = workspace.tabs
        let isExpanded = !collapsedWorkspaces.contains(workspace.id)
        let visible = visibleTabs(tabs, in: workspace, isExpanded: isExpanded)

        WorkspaceFolderRow(
            workspace: workspace,
            isExpanded: isExpanded,
            onToggle: {
                withAnimation(Motion.disclosure) {
                    if collapsedWorkspaces.contains(workspace.id) {
                        _ = collapsedWorkspaces.remove(workspace.id)
                    } else {
                        _ = collapsedWorkspaces.insert(workspace.id)
                        // Closing resets "Show more", so reopening starts
                        // short again rather than dumping the full list.
                        _ = showAllWorkspaces.remove(workspace.id)
                    }
                }
            },
            onNewTab: { store.newTab(in: workspace) },
            onRename: {
                renameText = workspace.name
                renamingWorkspace = workspace
            },
            onDelete: { store.deleteWorkspace(workspace) },
            onAccent: { store.setAccent($0, for: workspace) }
        )
        // A terminal dropped on a space's own row goes last in it.
        .reportsDropSlot(SidebarDropSlot(space: workspace.id, before: nil, mark: .outline))

        ForEach(visible) { tab in
            tabRow(tab, indented: true)
            paneRows(for: tab, in: workspace)
        }

        if isExpanded, tabs.count > visible.count {
            Button {
                withAnimation(Motion.disclosure) {
                    _ = showAllWorkspaces.insert(workspace.id)
                }
            } label: {
                Text("Show \(tabs.count - visible.count) more")
                    .font(.system(size: 11))
                    .foregroundStyle(theme.textSecondary)
                    .padding(.leading, 30)
                    .padding(.vertical, 3)
            }
            .buttonStyle(.plain)
        }
    }

    /// The terminals of a split other than the first, which the tab's own row
    /// stands for. Each is listed under the same space as the pane it was split
    /// from.
    ///
    /// Read here, in the parent, rather than inside a row: the layout tree is
    /// nested objects the row would not be told about, and the store announces
    /// every split and close (see `WorkspaceStore.splitFocusedPane`).
    @ViewBuilder
    private func paneRows(for tab: WorkspaceTab, in workspace: Workspace) -> some View {
        let extra: [TerminalSession] = Array(tab.root.allSessions().dropFirst())
        let lastID: UUID? = extra.last?.id
        let focusedID: UUID? = store.focusedSessionID
        let tabIsOpen: Bool = store.selectedTabID == tab.id
        ForEach(extra) { session in
            paneRow(
                session,
                in: tab,
                workspace: workspace,
                isSelected: tabIsOpen && focusedID == session.id,
                isLast: lastID == session.id
            )
        }
    }

    // Kept apart from `paneRows`: folding this initializer, its closure and the
    // comparisons into that view builder was more than the compiler would
    // type-check in reasonable time.
    private func paneRow(
        _ session: TerminalSession,
        in tab: WorkspaceTab,
        workspace: Workspace,
        isSelected: Bool,
        isLast: Bool
    ) -> some View {
        SidebarPaneRow(
            session: session,
            drag: drag,
            tab: tab,
            workspace: workspace,
            isSelected: isSelected,
            isLast: isLast,
            onSelect: { selectPane(session, in: tab) }
        )
    }

    private func selectPane(_ session: TerminalSession, in tab: WorkspaceTab) {
        store.showPane(session, in: tab)
        dismissIfFloating()
    }

    /// Notes that have something in them (saved) or are showing as a tab
    /// (open).
    private func notesSection(theme: Theme) -> some View {
        SidebarNotesSection(
            notes: store.panelNotes,
            query: query,
            isExpanded: $settings.notesExpanded
        ) { id in
            store.panelNotes.open(id)
            store.openPanel(.notes)
            dismissIfFloating()
        }
    }

    @ViewBuilder
    private func recentsSection(theme: Theme) -> some View {
        let recents = store.recentSessions.filter {
            query.isEmpty || $0.title.localizedCaseInsensitiveContains(query)
        }
        if !recents.isEmpty {
            SidebarSectionHeader(
                title: "Recents", searching: !query.isEmpty,
                isExpanded: $settings.recentsExpanded,
                showsDot: false
            ) {
                SidebarHeaderButton(icon: "xmark.circle", help: "Clear recents") {
                    store.clearRecents()
                }
            }

            if settings.recentsExpanded || !query.isEmpty {
                ForEach(recents) { recent in
                    SidebarRecentRow(recent: recent) {
                        store.reopen(recent)
                        dismissIfFloating()
                    }
                }
            }
        }
    }

    private func tabRow(_ tab: WorkspaceTab, indented: Bool) -> some View {
        // A pinned tab is listed twice, under Pinned and in its space. While the
        // Pinned row is on screen it carries the selection, so one tab is not
        // lit in two places. Nor is a split lit twice: when focus is in one of
        // the terminals listed below, that row is the lit one.
        let isOpen: Bool = store.selectedTabID == tab.id
        let pinnedRowCarriesIt = indented && tab.isPinned && (query.isEmpty
            ? settings.pinnedExpanded : tab.displayName.localizedCaseInsensitiveContains(query))
        let isSelected: Bool = isOpen && !focusIsInLaterPane(of: tab) && !pinnedRowCarriesIt
        return SidebarTabRow(
            tab: tab,
            drag: drag,
            indented: indented,
            isSelected: isSelected,
            onSelect: {
                store.showTerminalSurface()
                store.selectedTabID = tab.id
                dismissIfFloating()
            },
            onRename: {
                renameText = tab.displayName
                renamingTab = tab
            }
        )
    }

    /// Focus is in one of the terminals listed below the tab's own row, which
    /// is lit instead — so a split is not lit in two places.
    private func focusIsInLaterPane(of tab: WorkspaceTab) -> Bool {
        guard let focused = store.focusedSessionID else { return false }
        return tab.root.allSessions().dropFirst().contains { $0.id == focused }
    }

    private func matching(_ tabs: [WorkspaceTab]) -> [WorkspaceTab] {
        guard !query.isEmpty else { return tabs }
        return tabs.filter { $0.displayName.localizedCaseInsensitiveContains(query) }
    }

    private var isRenamingTab: Binding<Bool> {
        Binding(get: { renamingTab != nil }, set: { if !$0 { renamingTab = nil } })
    }

    private var isRenamingWorkspace: Binding<Bool> {
        Binding(get: { renamingWorkspace != nil }, set: { if !$0 { renamingWorkspace = nil } })
    }
}

// MARK: - Section header

/// Child sections already observe and filter their own data. A heading
/// tells the parent that at least one of those sections has a result.
private struct SidebarMatchKey: PreferenceKey {
    static let defaultValue = false
    static func reduce(value: inout Bool, nextValue: () -> Bool) {
        value = value || nextValue()
    }
}

private struct SidebarSearchHeading: View {
    let title: String
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.appThemeID) private var appThemeID

    var body: some View {
        Text(title)
            .font(.system(size: 12, weight: .semibold))
            .foregroundStyle(Theme.current(for: colorScheme, themeID: appThemeID).textSecondary)
            .lineLimit(1)
            .padding(.horizontal, WindowChrome.sidebarContentInset)
            .padding(.top, 14)
            .padding(.bottom, 4)
            .accessibilityAddTraits(.isHeader)
            .preference(key: SidebarMatchKey.self, value: true)
    }
}

/// Collapsible section header with a disclosure chevron, an optional unread
/// dot, and room for one trailing action.
struct SidebarSectionHeader<Accessory: View>: View {
    let title: String
    @Binding var isExpanded: Bool
    let showsDot: Bool
    let accessory: Accessory
    let searching: Bool

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.appThemeID) private var appThemeID
    @EnvironmentObject private var settings: AppSettings
    @State private var hovering = false

    init(
        title: String,
        searching: Bool = false,
        isExpanded: Binding<Bool>,
        showsDot: Bool = false,
        @ViewBuilder accessory: () -> Accessory
    ) {
        self.title = title
        self.searching = searching
        self._isExpanded = isExpanded
        self.showsDot = showsDot
        self.accessory = accessory()
    }

    var body: some View {
        if searching {
            SidebarSearchHeading(title: title)
        } else {
            disclosure
        }
    }

    private var disclosure: some View {
        let theme = Theme.current(for: colorScheme, themeID: appThemeID)
        return HStack(spacing: 4) {
            Button {
                withAnimation(Motion.disclosure) { isExpanded.toggle() }
            } label: {
                HStack(spacing: 4) {
                    Text(title)
                        .font(.system(size: settings.interfaceDensity.headerTitle, weight: .medium))
                    Image(systemName: "chevron.right")
                        .font(.system(size: 8, weight: .semibold))
                        .rotationEffect(.degrees(isExpanded ? 90 : 0))
                    if showsDot && !isExpanded {
                        Circle()
                            .fill(Color(hex: 0x3B82F6))
                            .frame(width: 5, height: 5)
                    }
                    Spacer(minLength: 0)
                }
                .frame(minHeight: max(PanelMetrics.iconTarget, settings.interfaceDensity.actionTarget))
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            if hovering {
                accessory
                    .transition(.opacity)
            }
        }
        .animation(Motion.hover, value: hovering)
        .foregroundStyle(theme.textSecondary)
        .padding(.leading, WindowChrome.sidebarContentInset)
        // The icon, not its tile, sits 17 pt from the edge, in line with the rows.
        .padding(.trailing, WindowChrome.sidebarContentInset
                 - (settings.interfaceDensity.headerTarget - settings.interfaceDensity.headerGlyph) / 2)
        .padding(.top, 13)
        .padding(.bottom, 2)
        .onHover { hovering = $0 }
    }
}

extension SidebarSectionHeader where Accessory == EmptyView {
    init(title: String, searching: Bool = false, isExpanded: Binding<Bool>, showsDot: Bool = false) {
        self.init(title: title, searching: searching, isExpanded: isExpanded, showsDot: showsDot) { EmptyView() }
    }
}

// MARK: - Rows

/// The visual body every top-level sidebar row shares.
///
/// Connect renders inside a `Menu` rather than a `Button`, so it used to be a
/// separate copy of this layout — and drifted out of alignment with its
/// neighbours the moment the metrics were retuned. One view, no drift.
struct SidebarRowContent: View {
    let icon: String
    let title: String
    var shortcutHint: String? = nil
    var badge: Int? = nil
    var isActive = false
    var isHovering = false

    @EnvironmentObject private var settings: AppSettings
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.appThemeID) private var appThemeID

    var body: some View {
        let theme = Theme.current(for: colorScheme, themeID: appThemeID)
        HStack(spacing: 9) {
            Image(systemName: icon)
                .font(.system(size: 14))
                .frame(width: 18)
            Text(title)
                .font(.system(size: 13))
            Spacer()
            if let badge, badge > 0 {
                Text("\(badge)")
                    .font(.system(size: 10, weight: .medium))
                    .padding(.horizontal, 5)
                    .padding(.vertical, 1)
                    .background(Capsule().fill(theme.surfaceHover))
            } else if let shortcutHint {
                Text(shortcutHint)
                    .font(.system(size: 11))
                    .foregroundStyle(theme.textSecondary)
            }
        }
        .foregroundStyle(theme.textPrimary)
        .padding(.horizontal, 9)
        // Fixed height rather than padding arithmetic: the reference app
        // sits on a 34pt rhythm and text metrics vary by label.
        .frame(height: settings.interfaceDensity.actionRowHeight)
        .background(
            // The resting fill is the same colour at no opacity rather than
            // `Color.clear`: fading from transparent black can pass through a
            // grey on the way to a light tint.
            RoundedRectangle(cornerRadius: ChromeCorner.field, style: .continuous)
                .fill(isActive ? theme.surface : theme.surface.opacity(isHovering ? 0.6 : 0))
        )
        .animation(Motion.hover, value: isHovering)
        .animation(Motion.hover, value: isActive)
        .contentShape(Rectangle())
    }
}

struct SidebarActionRow: View {
    let icon: String
    let title: String
    var shortcutHint: String? = nil
    var badge: Int? = nil
    var isActive = false
    let action: () -> Void

    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            SidebarRowContent(
                icon: icon,
                title: title,
                shortcutHint: shortcutHint,
                badge: badge,
                isActive: isActive,
                isHovering: hovering
            )
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .padding(.horizontal, 8)
    }
}

/// The Notes section: every note with something in it, and any that is open
/// as a tab. Its own view so it follows the notes as they are typed.
private struct SidebarNotesSection: View {
    @ObservedObject var notes: NotesModel
    let query: String
    @Binding var isExpanded: Bool
    let onOpen: (UUID) -> Void

    var body: some View {
        let entries = notes.notes
            .filter { !$0.isEmpty || notes.isOpen($0.id) }
            .filter { query.isEmpty || $0.text.localizedCaseInsensitiveContains(query) }
            .sorted { $0.updatedAt > $1.updatedAt }
        if !entries.isEmpty {
            SidebarSectionHeader(title: "Notes", searching: !query.isEmpty, isExpanded: $isExpanded, showsDot: false) {
                SidebarHeaderButton(icon: "plus", help: "New note") {
                    onOpen(notes.newNote())
                }
            }
            if isExpanded || !query.isEmpty {
                ForEach(entries) { note in
                    SidebarNoteRow(
                        note: note,
                        isOpen: notes.isOpen(note.id),
                        onOpen: { onOpen(note.id) },
                        onDelete: { notes.delete(note.id) }
                    )
                }
            }
        }
    }
}

/// One note: its first line and the next, with a dot while it is open as a tab.
private struct SidebarNoteRow: View {
    let note: NoteDoc
    let isOpen: Bool
    let onOpen: () -> Void
    let onDelete: () -> Void

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.appThemeID) private var appThemeID
    @State private var hovering = false

    private var secondLine: String {
        let lines = note.text.split(whereSeparator: \.isNewline)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
        return lines.count > 1 ? lines[1] : (note.isEmpty ? "Empty note" : "")
    }

    var body: some View {
        let theme = Theme.current(for: colorScheme, themeID: appThemeID)
        Button(action: onOpen) {
            HStack(spacing: 8) {
                Image(systemName: "pencil")
                    .font(.system(size: 11))
                    .foregroundStyle(theme.textSecondary)
                    .frame(width: 16)
                VStack(alignment: .leading, spacing: 1) {
                    Text(note.title)
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(theme.textPrimary)
                        .lineLimit(1)
                    if !secondLine.isEmpty {
                        Text(secondLine)
                            .font(.system(size: 11))
                            .foregroundStyle(theme.textSecondary)
                            .lineLimit(1)
                    }
                }
                Spacer(minLength: 0)
                if isOpen {
                    Circle()
                        .fill(Color(hex: 0x3B82F6))
                        .frame(width: 5, height: 5)
                        .help("Open as a tab")
                }
            }
            .padding(.horizontal, 9)
            .frame(height: 38)
            .background(
                RoundedRectangle(cornerRadius: ChromeCorner.field, style: .continuous)
                    .fill(theme.surface.opacity(hovering ? 0.6 : 0))
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .padding(.horizontal, 8)
        .contextMenu {
            Button("Open", action: onOpen)
            Divider()
            Button("Delete Note", role: .destructive, action: onDelete)
        }
    }
}

/// Workspace folder row that expands to its tabs.
private struct WorkspaceFolderRow: View {
    @ObservedObject var workspace: Workspace
    let isExpanded: Bool
    let onToggle: () -> Void
    let onNewTab: () -> Void
    let onRename: () -> Void
    let onDelete: () -> Void
    let onAccent: (String?) -> Void

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.appThemeID) private var appThemeID
    @EnvironmentObject private var settings: AppSettings

    var body: some View {
        let theme = Theme.current(for: colorScheme, themeID: appThemeID)
        HStack(spacing: settings.interfaceDensity.rowSpacing) {
            Button(action: onToggle) {
                HStack(spacing: settings.interfaceDensity.rowSpacing) {
                    Image(systemName: isExpanded ? "folder" : "folder.fill")
                        .font(.system(size: 11))
                        .foregroundStyle(workspace.accentID.flatMap(Accents.named)?.color ?? IdentityPalette.color(for: workspace.id))
                    Text(workspace.name)
                        .font(.system(size: 12, weight: .medium))
                        .lineLimit(1)
                    Spacer(minLength: 0)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            Menu {
                Button("New Tab Here", action: onNewTab)
                Button("Rename Space…", action: onRename)
                Menu("Space Accent") {
                    Picker("Space Accent", selection: Binding(
                        get: { workspace.accentID.flatMap(Accents.named)?.id },
                        set: onAccent
                    )) {
                        Text("Inherit App Accent").tag(String?.none)
                        ForEach(Accents.all) { accent in
                            Text(accent.name).tag(Optional(accent.id))
                        }
                    }
                }
                Divider()
                Button("Delete Space", role: .destructive, action: onDelete)
            } label: {
                Image(systemName: "ellipsis")
                    .font(.system(size: 10))
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .fixedSize()
            .accessibilityLabel("Space actions")
        }
        .foregroundStyle(theme.textPrimary)
        .padding(.horizontal, WindowChrome.sidebarContentInset)
        .frame(height: settings.interfaceDensity.workspaceRowHeight)
    }
}

/// One tab: activity dot, title, relative timestamp.
private struct SidebarTabRow: View {
    @ObservedObject var tab: WorkspaceTab
    let drag: SidebarDragModel
    let indented: Bool
    let isSelected: Bool
    let onSelect: () -> Void
    let onRename: () -> Void

    @EnvironmentObject private var store: WorkspaceStore
    @EnvironmentObject private var settings: AppSettings
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.appThemeID) private var appThemeID
    @State private var hovering = false

    private enum Part: Hashable { case row, pin, close }
    /// The actions show while the pointer or the keyboard is on the row or on
    /// one of them, so tabbing into them does not take them away.
    @FocusState private var focus: Part?
    private var revealed: Bool { hovering || focus != nil }
    /// Two actions and the gap between them, kept whether or not they show, so
    /// a long name never runs under one.
    private var actionSlot: CGFloat { settings.interfaceDensity.actionTarget * 2 + 2 }

    var body: some View {
        let theme = Theme.current(for: colorScheme, themeID: appThemeID)
        // A real Button for the row — it keeps keyboard activation and the
        // VoiceOver button role — with the pin and close controls overlaid
        // as siblings rather than nested inside its label.
        let accent = (store.workspace(containingTab: tab.id)?.accentID).flatMap(Accents.named)?.color ?? settings.accentColor
        ZStack(alignment: .trailing) {
            Button(action: onSelect) {
                HStack(spacing: settings.interfaceDensity.rowSpacing) {
                    if let session = tab.primarySession {
                        SessionRowContent(
                            tab: tab,
                            session: session,
                            isSelected: isSelected,
                            isRevealed: revealed,
                            actionSlot: actionSlot
                        )
                    } else {
                        Text(tab.displayName)
                            .font(.system(size: 13))
                            .lineLimit(1)
                        Spacer(minLength: 0)
                        Color.clear.frame(width: actionSlot, height: 1)
                    }
                }
                .padding(.leading, indented ? 22 : 9)
                .padding(.trailing, 9)
                .frame(height: settings.interfaceDensity.workspaceRowHeight)
                .background(
                    // The open tab is washed in the accent rather than a grey:
                    // it is the one row that says where you are, and the one
                    // place the chosen accent shows in the list.
                    RoundedRectangle(cornerRadius: ChromeCorner.field, style: .continuous)
                        .fill(isSelected
                              ? accent.opacity(colorScheme == .dark ? 0.2 : 0.14)
                              : theme.surface.opacity(hovering ? 0.5 : 0))
                )
                .overlay(alignment: .leading) {
                    if isSelected {
                        Capsule()
                            .fill(theme.textPrimary.opacity(0.65))
                            .frame(width: 2, height: 12)
                            .padding(.leading, 2)
                            .allowsHitTesting(false)
                            .accessibilityHidden(true)
                    }
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .focused($focus, equals: .row)
            .accessibilityAddTraits(isSelected ? .isSelected : [])
            .accessibilityAction(named: Text("\(tab.isPinned ? "Unpin" : "Pin") \(tab.displayName)")) { store.togglePin(tab) }
            .accessibilityAction(named: Text("Close \(tab.displayName)")) { store.closeTab(tab) }

                HStack(spacing: 2) {
                    RowIconButton(
                        icon: tab.isPinned ? "pin.slash" : "pin",
                        help: "\(tab.isPinned ? "Unpin" : "Pin") \(tab.displayName)",
                        theme: theme
                    ) {
                        store.togglePin(tab)
                    }
                    .focused($focus, equals: .pin)
                    RowIconButton(icon: "xmark", help: isSelected ? ShortcutCatalog.tooltip("Close tab", shortcut: "tab.close") : "Close tab",
                                  label: "Close \(tab.displayName)", theme: theme) {
                        store.closeTab(tab)
                    }
                    .focused($focus, equals: .close)
                }
                .padding(.trailing, 7)
                .opacity(revealed ? 1 : 0)
                .allowsHitTesting(revealed)
        }
        .animation(Motion.hover, value: revealed)
        .animation(Motion.hover, value: isSelected)
        .foregroundStyle(theme.textPrimary)
        .onHover { hovering = $0 }
        .padding(.horizontal, 8)
        // Drag a terminal to reorder it, or onto a row in another space to move
        // it there; let go over a row and it lands just above it. The tab's own
        // id stands in for a tab with no terminal.
        // The top of the row means that; the rest of it, a split with this
        // tab's terminal.
        .reportsDropSlot(
            store.workspace(containingTab: tab.id).map {
                SidebarDropSlot(space: $0.id, before: tab.id, mark: .lineAbove)
            },
            join: tab.primarySession.map { SidebarJoin(session: $0.id, tab: tab.id) },
            edgeAtTop: true
        )
        .simultaneousGesture(
            DragGesture(minimumDistance: 6, coordinateSpace: .named(SidebarDrag.space))
                .onChanged {
                    drag.changed(
                        terminal: tab.primarySession?.id ?? tab.id,
                        from: tab.id,
                        title: tab.displayName,
                        at: $0.location
                    )
                }
                .onEnded { _ in drag.ended(store: store) }
        )
        .contextMenu {
            Button(tab.isPinned ? "Unpin" : "Pin") { store.togglePin(tab) }
            Button("Rename…", action: onRename)
            // Where the tab's shell is. A bundled tool draws its own screen and
            // a remote session's folder is on another machine, so neither is
            // offered a folder on this Mac.
            if let session = tab.primarySession, !session.kind.isTool {
                Divider()
                Button("Copy Working Directory") {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(session.currentDirectory, forType: .string)
                }
                if !session.isRemote {
                    Button("Reveal in Finder") {
                        NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: session.currentDirectory)])
                    }
                    Button("New Tab Here") { store.newTab(directory: session.currentDirectory) }
                }
            }
            Divider()
            Button("Close Tab") { store.closeTab(tab) }
        }
    }
}

private struct SessionRowContent: View {
    @ObservedObject var tab: WorkspaceTab
    @ObservedObject var session: TerminalSession
    let isSelected: Bool
    /// Whether the parent row is showing its pin and close buttons, and the
    /// room it keeps for them.
    var isRevealed = false
    var actionSlot: CGFloat = 0

    @EnvironmentObject private var store: WorkspaceStore
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.appThemeID) private var appThemeID

    var body: some View {
        let theme = Theme.current(for: colorScheme, themeID: appThemeID)
        HStack(spacing: 6) {
            SessionActivityMark(
                needsAttention: session.needsAttention,
                isActive: session.isRunning && store.selectedTabID != tab.id
            )

            Image(systemName: glyph)
                .font(.system(size: 10))
                .foregroundStyle(glyphColor(theme))
                .frame(width: 14)

            Text(tab.displayName)
                .font(.system(size: 13))
                .lineLimit(1)

            if tab.isPinned {
                Image(systemName: "pin.fill")
                    .font(.system(size: 8))
                    .foregroundStyle(theme.textSecondary)
            }

            Spacer(minLength: 6)

            // The status gives up this space to the pin and close buttons, which
            // the parent overlays as siblings — they cannot live here without
            // nesting a Button inside the row's own Button. It keeps its width
            // while unseen, so the title does not move when they show.
            ZStack(alignment: .trailing) {
                if let status = session.connectionPresentation, status != .unknown {
                    Text(status.rawValue)
                        .font(.system(size: 10))
                        .foregroundStyle(theme.textSecondary)
                        .lineLimit(1)
                } else if let note = session.statusNote {
                    Text(note)
                        .font(.system(size: 10))
                        .foregroundStyle(.secondary)
                } else if let failed = session.failedCommandNote {
                    Text(failed)
                        .font(.system(size: 10))
                        .foregroundStyle(Color.ink(.danger))
                        .monospacedDigit()
                } else if let idle = idleTime {
                    Text(idle)
                        .font(.system(size: 10))
                        .foregroundStyle(theme.textSecondary)
                        .monospacedDigit()
                }
            }
            .opacity(isRevealed ? 0 : 1)
            .frame(minWidth: actionSlot, alignment: .trailing)
        }
        .help(tooltip)
        .accessibilityValue(sessionStatusValue(session))
    }

    /// What the row's icon shows: the session's state when there is one worth
    /// showing, and otherwise where it runs.
    private var glyph: String {
        if let status = session.connectionPresentation { return status.symbol }
        if session.statusNote != nil { return "moon.zzz" }
        if session.failedCommandNote != nil { return "exclamationmark.triangle" }
        return session.isRemote ? "network" : "terminal"
    }

    private func glyphColor(_ theme: Theme) -> Color {
        if session.statusNote == nil, session.failedCommandNote != nil {
            return .ink(.danger)
        }
        return isSelected ? theme.textPrimary : theme.textSecondary
    }

    /// How long since anything happened here, once it is a minute or more. A
    /// column of "now" down every row says nothing.
    private var idleTime: String? {
        let text = RelativeTime.short(since: session.lastActivityAt)
        return text == "now" ? nil : text
    }

    private var tooltip: String {
        var parts = [session.abbreviatedDirectory]
        if let status = session.connectionPresentation { parts.append(status.rawValue) }
        if let branch = session.gitBranch { parts.append("⎇ " + branch) }
        return parts.joined(separator: "  ")
    }
}

/// A further terminal of a split, listed under its space just below the tab it
/// shares a window with. Drag it to another space to take it out of the split
/// and make it a tab there; the shell keeps running.
private struct SidebarPaneRow: View {
    @ObservedObject var session: TerminalSession
    let drag: SidebarDragModel
    let tab: WorkspaceTab
    let workspace: Workspace
    let isSelected: Bool
    /// The last pane listed for its tab, where a drop lands just below.
    let isLast: Bool
    let onSelect: () -> Void

    @EnvironmentObject private var store: WorkspaceStore
    @EnvironmentObject private var settings: AppSettings
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.appThemeID) private var appThemeID
    @State private var hovering = false

    private enum Part: Hashable { case row, close }
    @FocusState private var focus: Part?
    private var revealed: Bool { hovering || focus != nil }

    var body: some View {
        let theme = Theme.current(for: colorScheme, themeID: appThemeID)
        let accent = (workspace.accentID).flatMap(Accents.named)?.color ?? settings.accentColor
        ZStack(alignment: .trailing) {
            Button(action: onSelect) {
                HStack(spacing: settings.interfaceDensity.rowSpacing) {
                    SessionActivityMark(
                        needsAttention: session.needsAttention,
                        isActive: session.isRunning && store.selectedTabID != tab.id
                    )

                    Image(systemName: session.connectionPresentation?.symbol ?? "terminal")
                        .font(.system(size: 10))
                        .foregroundStyle(isSelected ? theme.textPrimary : theme.textSecondary)
                        .frame(width: 14)

                    Text(session.displayTitle)
                        .font(.system(size: 13))
                        .lineLimit(1)

                    Spacer(minLength: 6)
                    Color.clear.frame(width: settings.interfaceDensity.actionTarget, height: 1)
                }
                // Further in than a tab's row: it belongs to the tab above it.
                .padding(.leading, 34)
                .padding(.trailing, 9)
                .frame(height: settings.interfaceDensity.workspaceRowHeight)
                .background(
                    RoundedRectangle(cornerRadius: ChromeCorner.field, style: .continuous)
                        .fill(isSelected
                              ? accent.opacity(colorScheme == .dark ? 0.2 : 0.14)
                              : theme.surface.opacity(hovering ? 0.5 : 0))
                )
                .overlay(alignment: .leading) {
                    if isSelected {
                        Capsule()
                            .fill(theme.textPrimary.opacity(0.65))
                            .frame(width: 2, height: 12)
                            .padding(.leading, 2)
                            .allowsHitTesting(false)
                            .accessibilityHidden(true)
                    }
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .focused($focus, equals: .row)
            .accessibilityAddTraits(isSelected ? .isSelected : [])
            .accessibilityAction(named: Text("Close \(session.displayTitle)"), close)

            RowIconButton(icon: "xmark", help: isSelected ? ShortcutCatalog.tooltip("Close pane", shortcut: "pane.close") : "Close pane",
                          label: "Close \(session.displayTitle)", theme: theme, action: close)
                .focused($focus, equals: .close)
                .padding(.trailing, 7)
                .opacity(revealed ? 1 : 0)
                .allowsHitTesting(revealed)
        }
        .contextMenu {
            Button("Close Pane", action: close)
        }
        .animation(Motion.hover, value: revealed)
        .animation(Motion.hover, value: isSelected)
        .foregroundStyle(theme.textPrimary)
        .onHover { hovering = $0 }
        .padding(.horizontal, 8)
        // The bottom of the row means a place after this pane's tab — the pane
        // is part of that tab, so "before" this row has no place to be — and
        // the rest of it, a split with this pane.
        .reportsDropSlot(
            followingSlot,
            join: SidebarJoin(session: session.id, tab: tab.id),
            edgeAtTop: false
        )
        .simultaneousGesture(
            DragGesture(minimumDistance: 6, coordinateSpace: .named(SidebarDrag.space))
                .onChanged {
                    drag.changed(
                        terminal: session.id,
                        from: tab.id,
                        title: session.displayTitle,
                        at: $0.location
                    )
                }
                .onEnded { _ in drag.ended(store: store) }
        )
        .help([session.abbreviatedDirectory, session.connectionPresentation?.rawValue].compactMap { $0 }.joined(separator: " · "))
        .accessibilityValue(sessionStatusValue(session))
    }

    private func close() {
        store.stopTask(RunningTask(session: session, origin: .tab(tab, workspace)))
    }

    /// The slot just after this pane's tab, marked only on the last pane so the
    /// line sits where the drop will land.
    private var followingSlot: SidebarDropSlot {
        var following: UUID?
        if let index = workspace.tabs.firstIndex(where: { $0 === tab }), index + 1 < workspace.tabs.count {
            following = workspace.tabs[index + 1].id
        }
        return SidebarDropSlot(space: workspace.id, before: following, mark: isLast ? .lineBelow : .none)
    }

    /// Amber when this pane asked for you, blue when it is busy in a tab you are
    /// not looking at — the same two signals a tab's row gives.

}

private struct SessionActivityMark: View {
    let needsAttention: Bool
    let isActive: Bool

    var body: some View {
        ZStack {
            if needsAttention {
                Image(systemName: "exclamationmark.diamond.fill")
                    .font(.system(size: 9))
                    .foregroundStyle(.orange)
            } else if isActive {
                Circle()
                    .fill(Color(hex: 0x3B82F6))
                    .frame(width: 6, height: 6)
            }
        }
        .frame(width: 9)
        .accessibilityHidden(true)
    }
}

private func sessionStatusValue(_ session: TerminalSession) -> String {
    var values: [String] = []
    if session.needsAttention { values.append("Needs attention") }
    if let status = session.connectionPresentation { values.append(status.rawValue) }
    else if let note = session.statusNote { values.append(note) }
    else if session.isRunning { values.append("Running") }
    if let failed = session.failedCommandNote { values.append(failed) }
    return values.joined(separator: ", ")
}

/// A compact trailing action inside a sidebar row.
struct RowIconButton: View {
    let icon: String
    let help: String
    /// The spoken name, where the tip is not one.
    var label: String? = nil
    let theme: Theme
    /// The icon's size, where it is not a row's own.
    var glyph: CGFloat? = nil
    /// The tile's size, where it is not a row's own.
    var target: CGFloat? = nil
    /// Filled pin and other on-state buttons stay primary, like the heading pin.
    var isActive: Bool = false
    /// Bounce the glyph when this turns true. Nil leaves the icon still.
    var bounce: Bool? = nil
    /// Clear-search has a spoken name and no tooltip today.
    var showsHelp: Bool = true
    let action: () -> Void

    @EnvironmentObject private var settings: AppSettings
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            Image(systemName: ChromeSymbol.available(icon, fallback: "circle"))
                .font(.system(size: glyph ?? settings.interfaceDensity.rowGlyph,
                              weight: glyph == nil ? .semibold : .medium))
                .foregroundStyle(isActive || hovering ? theme.textPrimary : theme.textSecondary)
                .symbolBounce(on: bounce ?? false, reduceMotion: reduceMotion)
                .frame(width: target ?? settings.interfaceDensity.actionTarget,
                       height: target ?? settings.interfaceDensity.actionTarget)
                .background(
                    RoundedRectangle(cornerRadius: ChromeCorner.button, style: .continuous)
                        .fill(theme.surfaceHover.opacity(hovering ? 1 : 0))
                )
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .animation(Motion.hover, value: hovering)
        .onHover { hovering = $0 }
        .modifier(OptionalHelp(text: showsHelp ? help : nil))
        .accessibilityLabel(label ?? help)
    }
}

/// Apply a tooltip only when the control already had one.
private struct OptionalHelp: ViewModifier {
    let text: String?

    func body(content: Content) -> some View {
        if let text {
            content.help(text)
        } else {
            content
        }
    }
}

/// A section heading's one action. Big enough to be seen around the pointer.
struct SidebarHeaderButton: View {
    let icon: String
    let help: String
    var label: String? = nil
    var isActive: Bool = false
    var bounce: Bool? = nil
    var showsHelp: Bool = true
    let action: () -> Void

    @EnvironmentObject private var settings: AppSettings
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.appThemeID) private var appThemeID

    var body: some View {
        RowIconButton(icon: icon, help: help,
                      label: label,
                      theme: Theme.current(for: colorScheme, themeID: appThemeID),
                      glyph: settings.interfaceDensity.headerGlyph,
                      target: settings.interfaceDensity.headerTarget,
                      isActive: isActive,
                      bounce: bounce,
                      showsHelp: showsHelp,
                      action: action)
    }
}

/// A closed session, click to reopen.
private struct SidebarRecentRow: View {
    let recent: RecentSession
    let onReopen: () -> Void

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.appThemeID) private var appThemeID
    @State private var hovering = false

    var body: some View {
        let theme = Theme.current(for: colorScheme, themeID: appThemeID)
        Button(action: onReopen) {
            HStack(spacing: 6) {
                Image(systemName: recent.isRemote ? "network" : "arrow.uturn.left")
                    .font(.system(size: 10))
                    .foregroundStyle(theme.textSecondary)
                    .frame(width: 14)
                Text(recent.title)
                    .font(.system(size: 12))
                    .lineLimit(1)
                Spacer(minLength: 6)
                Text(RelativeTime.short(since: recent.closedAt))
                    .font(.system(size: 10))
                    .foregroundStyle(theme.textSecondary)
                    .monospacedDigit()
            }
            .padding(.leading, 22)
            .padding(.trailing, 8)
            .padding(.vertical, 4)
            .background(
                RoundedRectangle(cornerRadius: ChromeCorner.field, style: .continuous)
                    .fill(theme.surface.opacity(hovering ? 0.5 : 0))
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .animation(Motion.hover, value: hovering)
        .foregroundStyle(theme.textPrimary)
        .onHover { hovering = $0 }
        .padding(.horizontal, 8)
        .help("Reopen \(recent.directory)")
    }
}

/// Bottom-left status: what the app is doing right now, and a way into
/// Settings and the shortcut list.
///
/// These two numbers are the app's own. The machine's live in the detail
/// column's bottom strip — see `DetailBottomStrip`.
private struct SidebarStatusRow: View {
    @EnvironmentObject private var settings: AppSettings
    @EnvironmentObject private var store: WorkspaceStore
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.appThemeID) private var appThemeID
    @ObservedObject private var metrics = ProcessMetrics.shared

    var body: some View {
        let theme = Theme.current(for: colorScheme, themeID: appThemeID)
        let apiRunning = settings.localAPIEnabled && !settings.apiEmergencyStopped && LocalAPIServer.shared.isRunning
        let apiStatus = apiRunning ? "Local scripting API is listening" : "Local scripting API is off"
        VStack(spacing: 0) {
            FadedDivider()
            HStack(spacing: 8) {
                SettingsLink {
                    HStack(spacing: 8) {
                        Image(systemName: apiRunning ? "checkmark.circle.fill" : "minus.circle")
                            .font(.system(size: 9))
                            .foregroundStyle(apiRunning ? Color.green : theme.textSecondary)
                            .help(apiStatus)
                            .accessibilityLabel(apiStatus)

                        if settings.showAppMetrics {
                            ViewThatFits(in: .horizontal) {
                                HStack(spacing: 8) {
                                    MetricGroupLabel(title: "APP", theme: theme)
                                    MetricReadout(label: "CPU", value: metrics.cpuText, theme: theme)
                                    MetricReadout(label: "RAM", value: metrics.memoryText, theme: theme)
                                }
                                .fixedSize()
                                Text("APP \(metrics.cpuText) · \(metrics.memoryText)")
                                    .font(.system(size: 10, weight: .medium))
                                    .foregroundStyle(theme.textSecondary)
                                    .monospacedDigit()
                                    .fixedSize()
                                Image(systemName: "gauge")
                                    .font(.system(size: 10))
                                    .foregroundStyle(theme.textSecondary)
                            }
                            .accessibilityElement(children: .ignore)
                            .accessibilityLabel("iTERMiNAL CPU \(spokenMetricValue(metrics.cpuText)), RAM \(metrics.memoryText)")
                            .help("iTERMiNAL is using CPU \(metrics.cpuText) · RAM \(metrics.memoryText)")
                        }
                    }
                    .frame(minHeight: PanelMetrics.iconTarget)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help(ShortcutCatalog.tooltip("Open Settings", shortcut: "settings.open"))

                Spacer(minLength: 6)

                SidebarHeaderButton(
                    icon: "questionmark.circle",
                    help: ShortcutCatalog.tooltip("Keyboard shortcuts", shortcut: "shortcuts.open"),
                    label: "Keyboard shortcuts"
                ) {
                    store.showShortcuts()
                }
            }
            .padding(.leading, WindowChrome.sidebarContentInset)
            .padding(.trailing, WindowChrome.sidebarContentInset
                     - (settings.interfaceDensity.headerTarget - settings.interfaceDensity.headerGlyph) / 2)
            // The detail column's bottom strip is the same height, so the two
            // seams above them run across the card as one line.
            .frame(height: WindowChrome.bottomStripHeight)
        }
    }
}

/// Group name for one set of figures: APP in the sidebar, MAC in the strip.
/// 9 pt semibold in the secondary text colour, then a short border line, so
/// the numbers stay the brightest thing in the row.
struct MetricGroupLabel: View {
    let title: String
    let theme: Theme

    var body: some View {
        HStack(spacing: 6) {
            Text(title)
                .font(.system(size: 9, weight: .semibold))
                .foregroundStyle(theme.textSecondary)
            Rectangle()
                .fill(theme.surfaceBorder)
                .frame(width: 1, height: 10)
        }
        .accessibilityHidden(true)
    }
}

/// Spoken form of a metric value: "4%" becomes "4 percent".
func spokenMetricValue(_ text: String) -> String {
    if text.hasSuffix("%") {
        return String(text.dropLast()) + " percent"
    }
    return text
}

/// One footer statistic: a muted label and a monospaced-digit value, so the
/// row doesn't jitter as the numbers change width.
///
/// Shared with the detail column's bottom strip, so not file-private.
struct MetricReadout: View {
    let label: String
    let value: String
    let theme: Theme

    var body: some View {
        HStack(spacing: 4) {
            Text(label)
                .font(.system(size: 10, weight: .medium))
                .foregroundStyle(theme.textSecondary)
            Text(value)
                .font(.system(size: 11, weight: .medium))
                .monospacedDigit()
                .foregroundStyle(theme.textPrimary)
        }
    }
}
