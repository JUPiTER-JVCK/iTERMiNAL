import SwiftUI
import AppKit

struct PaletteAction: Identifiable {
    let id: String
    let title: String
    let subtitle: String
    let systemImage: String
    private let defaultShortcut: String?
    var shortcut: String? {
        if ShortcutCatalog.editableMenuIDs.contains(id) { return ShortcutCatalog.hint(for: id) }
        return defaultShortcut
    }
    let searchAliases: [String]
    let perform: () -> Void

    init(
        id: String,
        title: String,
        subtitle: String = "",
        systemImage: String,
        shortcut: String? = nil,
        searchAliases: [String] = [],
        perform: @escaping () -> Void
    ) {
        self.id = id
        self.title = title
        self.subtitle = subtitle
        self.systemImage = systemImage
        self.defaultShortcut = shortcut
        self.searchAliases = searchAliases
        self.perform = perform
    }
}

/// Rows are actionable. Search progress, empty states and limits are plain text.
enum PaletteFileScope {
    case scanning, noTerminal, remote, restricted
    case ready(FileScan)

    var scan: FileScan? {
        if case .ready(let scan) = self { return scan }
        return nil
    }

    func emptyMessage(query: String, rankedFor: String?) -> String {
        let (text, filesOnly) = FileSearch.parse(query)
        let noCommands = filesOnly ? "" : "No matching commands. "
        switch self {
        case .noTerminal:
            return noCommands + "Select a local terminal to search its files."
        case .remote:
            return noCommands + "File search is available in local terminals only."
        case .restricted:
            return noCommands + "Open a project folder in the terminal to search its files."
        case .scanning, .ready:
            guard text.count >= FileSearch.minQueryLength else {
                return noCommands + "Type at least \(FileSearch.minQueryLength) characters to find a file."
            }
            guard scan != nil, rankedFor == text else { return "Searching files…" }
            return filesOnly ? "No matching files. Try a shorter name." : "No matching commands or files. Try a shorter search."
        }
    }
}

/// ⌘K palette: type to filter every app action, Enter to run the highlighted
/// one. Matching is a case-insensitive subsequence test, so "sb" finds
/// "Split with Browser".
struct CommandPaletteView: View {
    @EnvironmentObject private var store: WorkspaceStore
    @EnvironmentObject private var settings: AppSettings
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.appThemeID) private var appThemeID
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openSettings) private var openSettings

    @State private var query = ""
    /// The keyboard's row, by identity: what Return runs. The pointer only
    /// tints the row under it.
    @State private var selectedID: String?
    @State private var selectedAt = 0
    @State private var hoveredID: String?
    /// Bumped by an arrow key, the one thing that should scroll the list.
    @State private var scrolls = 0
    @FocusState private var searchFocused: Bool
    @State private var fileScope = PaletteFileScope.scanning
    @State private var fileHits: [FileHit] = []
    /// A result is visible only for the exact query it was ranked for.
    @State private var fileHitsText: String?
    @State private var rankTask: Task<Void, Never>?

    var body: some View {
        let theme = Theme.current(for: colorScheme, themeID: appThemeID)
        // Read once: the rows and the headings between them have to agree on
        // one list.
        let rows = matches
        let selected = selection(in: rows)
        let message = rows.isEmpty ? fileScope.emptyMessage(query: query, rankedFor: fileHitsText) : nil
        VStack(spacing: 0) {
            // The glass is set in the rows' own icon column, with the rows'
            // own gap after it, so what is typed starts where the titles
            // below it do and the glass and the icons share a centre line.
            // The 16 either side is the list's 6 and a row's 10.
            HStack(spacing: PaletteMetrics.iconGap) {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 13))
                    .foregroundStyle(theme.textSecondary)
                    .frame(width: PaletteMetrics.iconColumn)
                TextField("Run a command, or / to find a file…", text: $query)
                    .textFieldStyle(.plain)
                    .font(.system(size: 15))
                    .focused($searchFocused)
                    .onSubmit(runSelected)
                    // Taken at the field, which has the keyboard: a move command
                    // only reaches the palette when the field passes it on.
                    .onKeyPress(keys: [.upArrow, .downArrow], phases: [.down, .repeat]) { press in
                        move(by: press.key == .downArrow ? 1 : -1)
                        return .handled
                    }
                    .onChange(of: query) { _, _ in
                        selectedID = nil
                        selectedAt = 0
                        updateFileHits()
                    }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 14)

            FadedDivider()

            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(spacing: 2) {
                        Color.clear.frame(height: 0).id(Self.top)
                        if let message {
                            VStack(spacing: 10) {
                                Image(systemName: "magnifyingglass")
                                    .font(.system(size: 22))
                                    .accessibilityHidden(true)
                                Text(message)
                                    .font(.system(size: 13))
                                    .multilineTextAlignment(.center)
                                    .frame(maxWidth: 340)
                            }
                            .foregroundStyle(theme.textSecondary)
                            .frame(maxWidth: .infinity, minHeight: 200)
                        }
                        ForEach(Array(rows.enumerated()), id: \.element.id) { index, action in
                            if let heading = sectionHeading(at: index, in: rows) {
                                PaletteSectionHeading(title: heading, theme: theme)
                            }
                            PaletteRow(
                                action: action,
                                isSelected: index == selected,
                                isHovered: hoveredID == action.id,
                                theme: theme,
                                accent: settings.accentColor
                            )
                                .id(action.id)
                                .contentShape(Rectangle())
                                .onTapGesture { run(action) }
                                .onHover { hovering in
                                    if hovering { hoveredID = action.id }
                                    else if hoveredID == action.id { hoveredID = nil }
                                }
                                .accessibilityElement(children: .combine)
                                .accessibilityAddTraits(index == selected ? [.isButton, .isSelected] : .isButton)
                                .accessibilityAction { run(action) }
                        }
                        if fileScope.scan?.truncated == true, currentFileText.count >= FileSearch.minQueryLength {
                            Label {
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(FileSearch.truncationTitle).fontWeight(.medium)
                                    Text(FileSearch.truncationSubtitle)
                                }
                            } icon: {
                                Image(systemName: "info.circle")
                            }
                            .font(.system(size: 12))
                            .foregroundStyle(theme.textSecondary)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(10)
                            .accessibilityElement(children: .combine)
                        }
                    }
                    .padding(6)
                }
                .onChange(of: scrolls) { _, _ in
                    if let selectedID { proxy.scrollTo(selectedID, anchor: .center) }
                }
                .onChange(of: query) { _, _ in
                    proxy.scrollTo(Self.top, anchor: .top)
                }
            }
            .frame(height: 320)
        }
        .frame(width: 560)
        // What is behind the sheet, blurred, under a wash of the theme's
        // floating colour: mostly the theme, so text keeps its ground, with
        // enough of the window showing through to say this is over it. With
        // Reduce Transparency on, the system draws the material solid.
        .background {
            ZStack {
                VisualEffectView(material: .menu, blendingMode: .behindWindow)
                theme.floatingSurface.opacity(0.82)
            }
            .ignoresSafeArea()
        }
        .onMoveCommand { direction in
            switch direction {
            case .down: move(by: 1)
            case .up: move(by: -1)
            default: break
            }
        }
        .onExitCommand { dismiss() }
        .onAppear { searchFocused = true }
        .task { await startFileScan() }
        .task(id: message) {
            guard let message else { return }
            // Avoid speaking a transient ranking state on each keystroke.
            try? await Task.sleep(for: .milliseconds(350))
            if !Task.isCancelled { AccessibilityNotification.Announcement(message).post() }
        }
        .onDisappear { rankTask?.cancel() }
    }

    /// Above the first heading, which a scroll to the first row would hide.
    private static let top = "palette.top"

    /// Names Web Studio's actions were found by before the rename, so that
    /// typing an old name still finds them. Shared by `panel.http` and
    /// `split.http`; matching is `matches(query:in:)`, a fuzzy subsequence.
    /// Only names of what is already here. "Endpoint" and "IP / CIDR" joined when
    /// Network's pages moved (Phase 3); "Explore" and "Cache" join in Phases 4 and 7.
    nonisolated static let webStudioAliases: [String] = ["HTTP Client", "REST Client", "Network Inspector", "Endpoint", "IP / CIDR"]

    /// Web Studio's two actions, built here rather than inline so a test can
    /// search them exactly as the palette does. Building one runs nothing.
    static func splitWebStudio(_ store: WorkspaceStore) -> PaletteAction {
        PaletteAction(id: "split.http", title: "Split with \(RailItem.http.title)", subtitle: "Send requests alongside", systemImage: "arrow.up.arrow.down", searchAliases: webStudioAliases) {
            store.splitFocusedPane(.horizontal, kind: .http)
        }
    }

    static func toggleWebStudio(_ store: WorkspaceStore) -> PaletteAction {
        PaletteAction(id: "panel.http", title: "Toggle \(RailItem.http.title) Panel", systemImage: "sidebar.right", shortcut: "⌥⌘R", searchAliases: webStudioAliases) {
            store.togglePanel(.http)
        }
    }

    /// Whether what is typed finds an action: by its title and subtitle, or by
    /// one of the names it used to go by.
    static func finds(_ action: PaletteAction, query: String) -> Bool {
        matches(query: query, in: action.title + " " + action.subtitle)
            || action.searchAliases.contains { matches(query: query, in: $0) }
    }

    private var matches: [PaletteAction] {
        let actions = allActions()
        let trimmed = query.trimmingCharacters(in: .whitespaces)
        // Nothing typed: the whole list, gathered under headings.
        guard !trimmed.isEmpty else { return PaletteGroup.grouped(actions) }
        // A leading "/" asks for files alone; otherwise the files follow the
        // actions, which have the first say.
        let found = FileSearch.parse(trimmed).filesOnly
            ? []
            : actions.filter { Self.finds($0, query: trimmed) }
        return found + fileActions()
    }

    /// The heading above a row: the name of its group, on the first row of
    /// each, while the whole list is showing. Results for something typed are
    /// one ranked list and have none.
    private func sectionHeading(at index: Int, in rows: [PaletteAction]) -> String? {
        guard query.trimmingCharacters(in: .whitespaces).isEmpty,
              rows.indices.contains(index) else { return nil }
        let group = PaletteGroup(actionID: rows[index].id)
        if index > 0, PaletteGroup(actionID: rows[index - 1].id) == group { return nil }
        return group.title
    }

    // MARK: Files

    /// Lists the focused terminal's folder, off the main thread. A remote tab
    /// is not searched: the folder its session reports is this Mac's, not the
    /// host's.
    private func startFileScan() async {
        guard let session = store.focusedSession else { fileScope = .noTerminal; return }
        guard !session.isRemote else { fileScope = .remote; return }
        session.refreshDirectoryFromProcess()
        let root = session.currentDirectory
        guard FileSearch.isSearchable(root: root, home: NSHomeDirectory()) else {
            fileScope = .restricted
            return
        }
        let scan = await Task.detached(priority: .userInitiated) { FileSearch.scan(root: root) }.value
        guard !Task.isCancelled else { return }
        fileScope = .ready(scan)
        updateFileHits()
    }

    /// Ranks the files for the query as it stands, after a short pause for the
    /// keystrokes still arriving, and off the main thread.
    private func updateFileHits() {
        rankTask?.cancel()
        let text = currentFileText
        guard let files = fileScope.scan?.files, text.count >= FileSearch.minQueryLength else {
            fileHits = []
            fileHitsText = nil
            return
        }
        rankTask = Task {
            try? await Task.sleep(nanoseconds: 80_000_000)
            guard !Task.isCancelled else { return }
            let hits = await Task.detached(priority: .userInitiated) {
                FileSearch.rank(query: text, in: files)
            }.value
            guard !Task.isCancelled else { return }
            fileHits = hits
            fileHitsText = text
        }
    }

    /// What is being looked for among the files, as typed now.
    private var currentFileText: String {
        FileSearch.parse(query).text
    }

    private func fileActions() -> [PaletteAction] {
        guard let scan = fileScope.scan, fileHitsText == currentFileText else { return [] }
        return fileHits.map { hit in
            PaletteAction(
                id: "file.\(hit.path)",
                title: hit.name,
                subtitle: hit.folder.isEmpty ? "Edit in terminal" : "Edit in terminal · \(hit.folder)",
                systemImage: "doc.text"
            ) {
                openFile(scan.root + "/" + hit.path)
            }
        }
    }

    /// The File pane's "Edit in Terminal": the editor chosen in Settings, in a
    /// new tab beside the file. Only said aloud when it cannot be done.
    private func openFile(_ path: String) {
        guard let problem = store.editFile(at: path) else { return }
        let alert = NSAlert()
        alert.messageText = "Couldn't open the file"
        alert.informativeText = problem
        alert.addButton(withTitle: "OK")
        alert.runModal()
    }

    private func selection(in rows: [PaletteAction]) -> Int? {
        ListSelection.resolve(ids: rows.map(\.id), selected: selectedID, last: selectedAt)
    }

    private func move(by step: Int) {
        let rows = matches
        guard let from = selection(in: rows) else { return }
        let to = ListSelection.move(ids: rows.map(\.id), from: from, by: step)
        selectedID = rows[to].id
        selectedAt = to
        scrolls += 1
        AccessibilityNotification.Announcement("\(rows[to].title), \(to + 1) of \(rows.count)").post()
    }

    private func runSelected() {
        let rows = matches
        guard let at = selection(in: rows) else { return }
        run(rows[at])
    }

    private func run(_ action: PaletteAction) {
        // A file row ranked for what was typed a keystroke ago is not what was
        // asked for; the right ones arrive within a moment.
        if action.id.hasPrefix("file."), fileHitsText != currentFileText { return }
        dismiss()
        // Let the sheet close before the action mutates the window behind it.
        DispatchQueue.main.async { action.perform() }
    }

    /// Case-insensitive subsequence match: every query character appears in
    /// order somewhere in the candidate.
    static func matches(query: String, in candidate: String) -> Bool {
        var remaining = Substring(candidate.lowercased())
        for character in query.lowercased() where character != " " {
            guard let index = remaining.firstIndex(of: character) else { return false }
            remaining = remaining[remaining.index(after: index)...]
        }
        return true
    }

    /// The rest of what the menus can do, so that the palette finds every one of
    /// them — a check in scripts/input-logic-check compares the two, and the keys
    /// printed here with the shortcut list.
    private func moreMenuActions() -> [PaletteAction] {
        var actions: [PaletteAction] = []
        if let session = store.focusedSession, !session.kind.isTool {
            actions.append(PaletteAction(id: "terminal.history", title: "Terminal Session History…", systemImage: "clock") {
                TerminalHistoryWindow.show(session)
            })
        }
        actions.append(PaletteAction(id: "tab.close", title: "Close Tab", systemImage: "xmark", shortcut: "⌃⌘W") {
            store.closeSelectedTab()
        })
        actions.append(PaletteAction(id: "panel.notes", title: "Toggle Notes Panel", systemImage: "sidebar.right", shortcut: "⌥⌘N") {
            store.togglePanel(.notes)
        })
        actions.append(PaletteAction(id: "tool.superfile", title: "Toggle superfile", subtitle: "A terminal file manager", systemImage: "sidebar.right", shortcut: "⌥⌘S") {
            store.togglePanel(.superfile)
        })
        actions.append(PaletteAction(id: "tool.btop", title: "Toggle btop", subtitle: "A resource monitor", systemImage: "sidebar.right", shortcut: "⌥⌘P") {
            store.togglePanel(.btop)
        })
        actions.append(PaletteAction(id: "tool.superfile.full", title: "superfile in Full View", subtitle: "Across the whole content area", systemImage: "arrow.up.left.and.arrow.down.right", shortcut: "⌥⇧⌘S") {
            store.openPanelExpanded(.superfile)
        })
        actions.append(PaletteAction(id: "tool.btop.full", title: "btop in Full View", subtitle: "Across the whole content area", systemImage: "arrow.up.left.and.arrow.down.right", shortcut: "⌥⇧⌘P") {
            store.openPanelExpanded(.btop)
        })

        actions.append(PaletteAction(
            id: "composer.collapse",
            title: settings.composerCollapsed ? "Expand Composer" : "Minimise Composer",
            subtitle: settings.composerCollapsed ? "Bring the command box back" : "Shrink the command box to a pill",
            systemImage: "rectangle.compress.vertical",
            shortcut: "⇧⌘M"
        ) {
            withAnimation(Motion.panel) { settings.composerCollapsed.toggle() }
        })
        actions.append(PaletteAction(
            id: "composer.explain", title: "Explain Last Output",
            subtitle: "Ask the assistant about what the composer's terminal printed",
            systemImage: "questionmark.bubble", shortcut: "⌥⌘E"
        ) {
            store.requestComposerHelp(.explain)
        })
        actions.append(PaletteAction(
            id: "composer.fix", title: "Suggest a Fix", subtitle: "For an error; it is shown, never run",
            systemImage: "wrench.and.screwdriver", shortcut: "⌥⌘X"
        ) {
            store.requestComposerHelp(.fix)
        })

        // The same range the Appearance slider and the Terminal menu use.
        actions.append(PaletteAction(id: "font.bigger", title: "Bigger Text", subtitle: "Terminal text, a point larger", systemImage: "plus.magnifyingglass", shortcut: "⌘+") {
            settings.terminalFontSize = min(24, settings.terminalFontSize + 1)
        })
        actions.append(PaletteAction(id: "font.smaller", title: "Smaller Text", subtitle: "Terminal text, a point smaller", systemImage: "minus.magnifyingglass", shortcut: "⌘-") {
            settings.terminalFontSize = max(9, settings.terminalFontSize - 1)
        })
        actions.append(PaletteAction(id: "font.reset", title: "Actual Size", subtitle: "Terminal text at 13 pt", systemImage: "1.magnifyingglass", shortcut: "⌘0") {
            settings.terminalFontSize = 13
        })

        actions.append(PaletteAction(id: "settings.open", title: "Settings…", subtitle: "Preferences", systemImage: "gearshape", shortcut: "⌘,") {
            openSettings()
        })
        return actions
    }

    private func allActions() -> [PaletteAction] {
        var actions: [PaletteAction] = [
            PaletteAction(id: "tab.new", title: "New Terminal Tab", subtitle: "Open a shell", systemImage: "plus.square", shortcut: "⌘T") {
                store.openTab()
            },
            PaletteAction(id: "workspace.new", title: "New Space", subtitle: "Group of tabs", systemImage: "folder.badge.plus", shortcut: "⇧⌘N", searchAliases: ["New Workspace"]) {
                store.newWorkspace()
            },
            PaletteAction(id: "split.right", title: "Split Right", subtitle: "Terminal beside this one", systemImage: "rectangle.split.2x1", shortcut: "⌘D") {
                store.splitFocusedPane(.horizontal, kind: .terminal)
            },
            PaletteAction(id: "split.down", title: "Split Down", subtitle: "Terminal below this one", systemImage: "rectangle.split.1x2", shortcut: "⇧⌘D") {
                store.splitFocusedPane(.vertical, kind: .terminal)
            },
            PaletteAction(id: "split.browser", title: "Split with Browser", subtitle: "Preview a web app", systemImage: "globe", shortcut: "⇧⌘B") {
                store.splitFocusedPane(.horizontal, kind: .browser)
            },
            PaletteAction(id: "split.files", title: "Split with Files", subtitle: "Browse alongside", systemImage: "folder") {
                store.splitFocusedPane(.horizontal, kind: .files)
            },
            Self.splitWebStudio(store),
            PaletteAction(id: "pane.popout", title: "Open Pane in New Window", subtitle: "Move it out of the tab; closing the window puts it back", systemImage: "arrow.up.right.square") {
                store.popOutFocusedPane()
            },
            PaletteAction(id: "pane.close", title: "Close Pane", systemImage: "xmark.square", shortcut: "⇧⌘W") {
                store.closeFocusedPane()
            },
            PaletteAction(id: "panel.browser", title: "Toggle Browser Panel", systemImage: "sidebar.right", shortcut: "⌥⌘B") {
                store.togglePanel(.browser)
            },
            PaletteAction(id: "panel.files", title: "Toggle Files Panel", systemImage: "sidebar.right", shortcut: "⌥⌘F") {
                store.togglePanel(.files)
            },
            Self.toggleWebStudio(store),
            PaletteAction(id: "panel.bytes", title: "Toggle #HEX Panel", subtitle: "Every byte of any file, in hex or bits", systemImage: "sidebar.right", shortcut: "⌥⌘Y") {
                store.togglePanel(.bytes)
            },
            PaletteAction(id: "panel.byteTools", title: "Toggle Bytes Panel", subtitle: "Convert between bases, encodings and formats; hashes, floats, URLs, ASN.1", systemImage: "sidebar.right", shortcut: "⌥⌘K") {
                store.togglePanel(.byteTools)
            },
            PaletteAction(id: "panel.environment", title: "Toggle Environment Panel", subtitle: "The focused terminal's PATH, which program a name runs, and its environment", systemImage: "sidebar.right") {
                store.togglePanel(.environment)
            },
            PaletteAction(id: "panel.data", title: "Toggle Data Panel", subtitle: "JSON, YAML and TOML as a tree, with a JSONPath query and conversion", systemImage: "sidebar.right") {
                store.togglePanel(.data)
            },
            PaletteAction(id: "panel.containers", title: "Toggle Containers Panel", subtitle: "Docker, Podman or nerdctl containers by Compose project: start, stop, logs, a shell", systemImage: "sidebar.right") {
                store.togglePanel(.containers)
            },
            PaletteAction(id: "dock.toggle", title: "Toggle Terminal Dock", systemImage: "rectangle.bottomthird.inset.filled", shortcut: "⌘J") {
                store.toggleBottomDock()
            },
            PaletteAction(id: "panels.resetLayout", title: "Reset Panel Layout", subtitle: "Put the open panels in one column, sharing the height", systemImage: "square.grid.2x2") {
                store.resetDockLayout()
            },
            PaletteAction(id: "sidebar.toggle", title: "Toggle Sidebar", subtitle: "Show or hide the spaces panel", systemImage: "sidebar.left", shortcut: "⌃⌘S") {
                withAnimation(Motion.panel) { settings.railPanelOpen.toggle() }
            },
            PaletteAction(id: "sidebar.pin", title: settings.railPanelPinned ? "Unpin Sidebar" : "Pin Sidebar", subtitle: settings.railPanelPinned ? "Float the panel over the content" : "Keep the panel beside the content", systemImage: settings.railPanelPinned ? "pin.slash" : "pin") {
                withAnimation(Motion.panel) { settings.railPanelPinned.toggle() }
            },
            PaletteAction(id: "composer.focus", title: "Focus Composer", subtitle: "Run a command in its own shell", systemImage: "text.cursor", shortcut: "⇧⌘R") {
                store.focusComposer()
            },
            PaletteAction(id: "tasks.open", title: "Task Manager", subtitle: "Every shell this app is running", systemImage: "list.bullet.rectangle", shortcut: "⌥⌘T") {
                store.togglePanel(.tasks)
            },
            PaletteAction(id: "shortcuts.open", title: "Keyboard Shortcuts", subtitle: "Every shortcut in the app", systemImage: "keyboard", shortcut: "⌘/") {
                // The palette is still closing as this runs.
                store.showShortcuts(afterPresentation: true)
            },
            PaletteAction(id: "quickReference.keys", title: "Keys for the Program in Front", subtitle: "The quick reference's full list, for the focused terminal", systemImage: "keyboard", shortcut: "⌥⌘/") {
                store.showQuickReferenceKeys(afterPresentation: true)
            },
            PaletteAction(id: "quickReference.toggle", title: settings.showQuickReference ? "Hide Quick Reference" : "Show Quick Reference", subtitle: "The line of keys above the status bar", systemImage: "keyboard") {
                settings.showQuickReference.toggle()
            },
        ]

        actions.append(contentsOf: moreMenuActions())

        // One for each profile, to open a tab with it whatever the default is.
        for profile in settings.profiles {
            actions.append(PaletteAction(
                id: "profile.tab.\(profile.id.uuidString)",
                title: "New Tab with Profile: \(profile.displayName)",
                subtitle: profile.summary,
                systemImage: "person.crop.square"
            ) {
                store.openTab(profile: profile)
            })
        }

        for connection in settings.sshConnections {
            actions.append(PaletteAction(
                id: "connect.\(connection.id.uuidString)",
                title: "Connect to \(connection.name)",
                subtitle: connection.subtitle,
                systemImage: "network"
            ) {
                store.newTab(kind: .remote(connection.id))
            })
        }

        actions.append(PaletteAction(
            id: "composer.history",
            title: "Composer History",
            subtitle: "Look back at past composer sessions",
            systemImage: "clock.arrow.circlepath"
        ) {
            store.openComposerHistory(afterPresentation: true)
        })
        actions.append(PaletteAction(
            id: "skills.open",
            title: "Skills",
            subtitle: "Saved commands and snippets",
            systemImage: "book"
        ) {
            store.openPanel(.skills)
        })
        actions.append(PaletteAction(
            id: "commandcenter.open",
            title: RailItem.commandCenter.title,
            subtitle: "Flags and examples for common commands",
            systemImage: RailItem.commandCenter.icon,
            searchAliases: ["Command Center"]
        ) {
            store.openPanel(.commandCenter)
        })
        // A skill's text goes into the composer's input and no further: Return
        // is still what sends it.
        for skill in settings.skills {
            guard let text = skill.inputText else { continue }
            actions.append(PaletteAction(
                id: "skill.use.\(skill.id.uuidString)",
                title: "Skill: \(skill.displayName)",
                subtitle: skill.summary,
                systemImage: "book"
            ) {
                store.insertIntoComposer(text)
            })
        }

        for theme in AppThemes.all {
            actions.append(PaletteAction(
                id: "apptheme.\(theme.id)",
                title: "App Theme: \(theme.name)",
                subtitle: theme.summary,
                systemImage: "paintbrush"
            ) {
                settings.appThemeID = theme.id
            })
        }

        for theme in TerminalTheme.available {
            actions.append(PaletteAction(
                id: "theme.\(theme.id)",
                title: "Terminal Theme: \(theme.name)",
                subtitle: "Change colors",
                systemImage: "paintpalette"
            ) {
                settings.terminalThemeID = theme.id
            })
        }

        actions.append(PaletteAction(
            id: "theme.auto",
            title: "Terminal Theme: Match App Theme",
            subtitle: "Follow the app theme, light or dark",
            systemImage: "circle.lefthalf.filled"
        ) {
            settings.terminalThemeID = "auto"
        })

        actions.append(PaletteAction(
            id: "gpu.toggle",
            title: settings.useGPURendering ? "Disable GPU Rendering" : "Enable GPU Rendering",
            subtitle: "Experimental Metal renderer",
            systemImage: "bolt"
        ) {
            settings.useGPURendering.toggle()
        })

        actions.append(PaletteAction(
            id: "log.analyze",
            title: "Analyze a Log File…",
            subtitle: "Ask the assistant about the end of a log; it shows what it will send first",
            systemImage: "doc.text.magnifyingglass"
        ) {
            store.chooseLogToAnalyze()
        })

        actions.append(PaletteAction(
            id: "state.export",
            title: "Export Spaces…",
            subtitle: "Portable snapshot",
            systemImage: "square.and.arrow.up"
        ) {
            WorkspaceArchiveIO.promptExport(store: store, settings: settings)
        })

        actions.append(PaletteAction(
            id: "state.import",
            title: "Import Spaces…",
            subtitle: "Replace current layout",
            systemImage: "square.and.arrow.down"
        ) {
            WorkspaceArchiveIO.promptImport(store: store, settings: settings)
        })

        // Jump to a workspace itself, by its first tab: a workspace with no tab
        // has nowhere to go.
        for workspace in store.workspaces {
            guard let first = workspace.tabs.first else { continue }
            let count = workspace.tabs.count
            actions.append(PaletteAction(
                id: "workspace.goto.\(workspace.id.uuidString)",
                title: "Go to Space: \(workspace.name)",
                subtitle: count == 1 ? "1 tab" : "\(count) tabs",
                systemImage: "folder",
                searchAliases: ["Go to Workspace: \(workspace.name)"]
            ) {
                store.selectedTabID = first.id
            })
        }

        // Jump straight to any open tab.
        for workspace in store.workspaces {
            for tab in workspace.tabs {
                actions.append(PaletteAction(
                    id: "goto.\(tab.id.uuidString)",
                    title: "Go to \(tab.displayName)",
                    subtitle: workspace.name,
                    systemImage: "arrow.right.circle"
                ) {
                    store.selectedTabID = tab.id
                })
            }
        }

        return actions
    }
}

/// What an action is about, read from the first part of its id. Only for
/// laying the unfiltered list out under headings: nothing else depends on it,
/// and an id this does not recognise falls under the last group.
enum PaletteGroup: Int {
    case terminal, panels, goTo, appearance, app

    var title: String {
        switch self {
        case .terminal: return "Terminal"
        case .panels: return "Panels and tools"
        case .goTo: return "Go to"
        case .appearance: return "Appearance"
        case .app: return "App"
        }
    }

    /// Longer prefixes first where one begins with another.
    private static let prefixes: [(String, PaletteGroup)] = [
        ("workspace.goto.", .goTo), ("goto.", .goTo), ("connect.", .goTo),
        ("tab.", .terminal), ("workspace.", .terminal), ("split.", .terminal), ("pane.", .terminal),
        ("profile.", .terminal), ("font.", .terminal), ("gpu.", .terminal), ("log.", .terminal),
        ("panel.", .panels), ("panels.", .panels), ("tool.", .panels), ("dock.", .panels),
        ("sidebar.", .panels), ("composer.", .panels), ("tasks.", .panels), ("skills.", .panels),
        ("skill.", .panels), ("commandcenter.", .panels),
        ("apptheme.", .appearance), ("theme.", .appearance),
    ]

    init(actionID id: String) {
        self = Self.prefixes.first { id.hasPrefix($0.0) }?.1 ?? .app
    }

    /// The actions with each group's together, groups in the order above.
    /// Within a group they keep the order they were listed in.
    static func grouped(_ actions: [PaletteAction]) -> [PaletteAction] {
        let keyed = actions.enumerated().map { (offset: $0.offset, group: PaletteGroup(actionID: $0.element.id).rawValue, action: $0.element) }
        return keyed
            .sorted { $0.group != $1.group ? $0.group < $1.group : $0.offset < $1.offset }
            .map { $0.action }
    }
}

private struct PaletteSectionHeading: View {
    let title: String
    let theme: Theme

    var body: some View {
        Text(title)
            .font(.system(size: 11, weight: .medium))
            .foregroundStyle(theme.textSecondary)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 10)
            .padding(.top, 8)
            .padding(.bottom, 2)
            .accessibilityAddTraits(.isHeader)
    }
}

/// A shortcut as keys: one cap for each, the way a keyboard shows them.
private struct PaletteKeyCaps: View {
    let keys: String
    let theme: Theme

    var body: some View {
        HStack(spacing: 3) {
            ForEach(Array(keys.enumerated()), id: \.offset) { _, key in
                Text(String(key))
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(theme.textSecondary)
                    .frame(minWidth: 18, minHeight: 18)
                    .background(
                        RoundedRectangle(cornerRadius: 5, style: .continuous)
                            .fill(theme.surface.opacity(0.9))
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 5, style: .continuous)
                            .strokeBorder(theme.surfaceBorder)
                    )
            }
        }
        // Read out as the menus print it, not key by key.
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(keys)
    }
}

/// What the search field and the rows under it share, so that they cannot drift
/// apart: the field's glass and each row's icon sit in one column, and the same
/// gap follows both.
private enum PaletteMetrics {
    static let iconColumn: CGFloat = 20
    static let iconGap: CGFloat = 10
}

private struct PaletteRow: View {
    let action: PaletteAction
    let isSelected: Bool
    var isHovered = false
    let theme: Theme
    let accent: Color

    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        HStack(spacing: PaletteMetrics.iconGap) {
            Image(systemName: action.systemImage)
                .font(.system(size: 13))
                .frame(width: PaletteMetrics.iconColumn)
                .foregroundStyle(isSelected ? theme.textPrimary : theme.textSecondary)
            VStack(alignment: .leading, spacing: 1) {
                Text(action.title)
                    .font(.system(size: 13))
                    .foregroundStyle(theme.textPrimary)
                if !action.subtitle.isEmpty {
                    Text(action.subtitle)
                        .font(.system(size: 11))
                        .foregroundStyle(theme.textSecondary)
                }
            }
            Spacer()
            if let shortcut = action.shortcut {
                // The system face, as menus draw them: the monospaced one
                // shrank ⇧ ⌥ ⌘ to specks beside the letter they modify.
                PaletteKeyCaps(keys: shortcut, theme: theme)
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 7)
        .background(
            // Two strengths that cannot be confused: the chosen row is washed
            // and marked as the sidebar's is; a pointed row is only tinted.
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(isSelected ? accent.opacity(colorScheme == .dark ? 0.24 : 0.16)
                      : theme.surfaceHover.opacity(isHovered ? 0.6 : 0))
        )
        .overlay(alignment: .leading) {
            if isSelected {
                Capsule().fill(theme.textPrimary).frame(width: 2, height: 16).padding(.leading, 2)
            }
        }
        .animation(Motion.hover, value: isSelected)
    }
}
