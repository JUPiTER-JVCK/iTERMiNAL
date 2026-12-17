import SwiftUI

/// Site Explorer's Site Map (O3): the paths the Console has found, as a tree.
///
/// A projection of `SiteExplorerModel`'s `SitePathTree` — the same data `ls`,
/// `cd` and `tree` walk — and nothing more. It is not a listing of the server's
/// files, and it says so. Showing it, moving about it and opening a folder in it
/// read what is already known and send nothing; the four actions are the only
/// things here that go anywhere, and each is a person's choice of one row.
///
/// The Console's directory and the map's selection stay together one way:
/// `cd` in the Console moves the map's selection to that folder. Selecting a
/// folder here never changes the Console; **Show in Console** does, on purpose.
struct SiteMapView: View {
    @ObservedObject var explorer: SiteExplorerModel
    /// Shows the Console page. Called after Show in Console has set its directory.
    var showConsole: () -> Void

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.appThemeID) private var appThemeID
    @EnvironmentObject private var settings: AppSettings
    @FocusState private var listFocused: Bool

    @State private var expanded: Set<String> = []
    @State private var selected: String?
    @State private var listing = SiteMapListing(rows: [], truncated: false)
    @State private var shownOrigin: SiteOrigin?
    @State private var counts: (sitemap: Int, robots: Int, discovered: Int) = (0, 0, 0)
    @State private var status: String?

    var body: some View {
        let theme = Theme.current(for: colorScheme, themeID: appThemeID)
        VStack(spacing: 0) {
            if let origin = explorer.origin, let tree = explorer.pathTree {
                header(origin: origin, tree: tree, theme: theme)
                FadedDivider()
                if listing.rows.isEmpty {
                    emptyMap(origin: origin, theme: theme)
                } else {
                    rowsList(tree: tree, theme: theme)
                }
                FadedDivider()
                actionBar(tree: tree, theme: theme)
            } else {
                noSite(theme: theme)
            }
            FadedDivider()
            SiteExplorerShell.noteRow(
                "A map of the paths this site has published or linked: its robots.txt, its sitemaps, and pages you fetched. It is not a listing of the server's files, and a Crawl is not added to it.",
                systemImage: "info.circle", theme: theme
            )
        }
        .background(theme.background)
        // Reading what the Console already knows: no request starts from here.
        .onAppear {
            followConsole()
            refresh()
        }
        .onChange(of: explorer.mapRevision) { _, _ in refresh() }
        .onChange(of: explorer.origin) { _, _ in refresh() }
        .onChange(of: explorer.cwd) { _, _ in
            followConsole()
            refresh()
        }
    }

    // MARK: State

    /// The map in the Console's directory: its folders opened, its folder selected.
    private func followConsole() {
        let cwd = explorer.cwd
        expanded.formUnion(SiteMap.expansionToReveal(cwd))
        selected = SiteMap.selection(forConsole: cwd)
    }

    /// The rows again, from what the Console knows now. A different site starts
    /// the map over; the same one keeps what was open and what was selected.
    private func refresh() {
        if explorer.origin != shownOrigin {
            shownOrigin = explorer.origin
            expanded = SiteMap.expansionToReveal(explorer.cwd)
            selected = SiteMap.selection(forConsole: explorer.cwd)
            status = nil
        }
        guard let tree = explorer.pathTree else {
            listing = SiteMapListing(rows: [], truncated: false)
            return
        }
        listing = SiteMap.rows(tree: tree, expanded: expanded)
        counts = tree.counts()
        if let selected {
            let path = selected.split(separator: "/", omittingEmptySubsequences: true).map(String.init)
            // Gone from the map, or hidden by a closed folder: the folder that shows.
            self.selected = tree.contains(path) ? SiteMap.visibleSelection(selected, in: listing.rows.map(\.id)) : nil
        }
    }

    private var selectedRow: SiteMapRow? {
        guard let selected else { return nil }
        return listing.rows.first { $0.id == selected }
    }

    private func select(_ id: String?) {
        selected = id
        status = nil
    }

    private func toggle(_ row: SiteMapRow) {
        guard row.isExpandable else { return }
        if expanded.contains(row.id) { expanded.remove(row.id) } else { expanded.insert(row.id) }
        refresh()
    }

    // MARK: Parts

    private func header(origin: SiteOrigin, tree: SitePathTree, theme: Theme) -> some View {
        return VStack(alignment: .leading, spacing: 2) {
            Text(origin.root)
                .font(.system(size: 12, weight: .semibold, design: .monospaced))
                .foregroundStyle(theme.textPrimary)
                .lineLimit(1)
                .truncationMode(.middle)
            Text("\(tree.declaredCount) paths known — \(counts.sitemap) from sitemaps, \(counts.robots) from robots.txt, \(counts.discovered) from links")
                .font(.system(size: 11))
                .foregroundStyle(theme.textSecondary)
                .lineLimit(2)
        }
        .padding(.horizontal, PanelMetrics.inset)
        .padding(.vertical, 6)
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    private func rowsList(tree: SitePathTree, theme: Theme) -> some View {
        ScrollViewReader { reader in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 1) {
                    ForEach(listing.rows) { row in
                        rowView(row, tree: tree, theme: theme)
                            .id(row.id)
                    }
                    if listing.truncated {
                        SiteExplorerShell.noteRow(
                            "Showing the first \(listing.rows.count) rows. Close some folders to see the rest.",
                            systemImage: "ellipsis.circle", theme: theme
                        )
                    }
                }
                .padding(.vertical, 6)
            }
            .focusable()
            .focused($listFocused)
            .focusEffectDisabled()
            .accessibilityLabel("Site map")
            .onKeyPress(keys: [.upArrow, .downArrow, .leftArrow, .rightArrow, .home, .end]) { press in
                // ⌘, ⌥, ⇧ and ⌃ with an arrow belong to whoever else wants them.
                guard press.modifiers.intersection([.command, .option, .shift, .control]).isEmpty else { return .ignored }
                let key: SiteMapKey
                switch press.key {
                case .upArrow: key = .up
                case .downArrow: key = .down
                case .leftArrow: key = .left
                case .rightArrow: key = .right
                case .home: key = .home
                default: key = .end
                }
                var state = SiteMapState(selected: selected, expanded: expanded)
                state = SiteMap.apply(key, rows: listing.rows, state: state)
                if state.expanded != expanded {
                    expanded = state.expanded
                    refresh()
                }
                if state.selected != selected { select(state.selected) }
                if let selected { reader.scrollTo(selected) }
                return .handled
            }
            .onKeyPress(keys: [.return]) { press in
                // ⌘Return is Send (A53); only a plain Return loads the row.
                guard !press.modifiers.contains(.command), let row = selectedRow else { return .ignored }
                loadAsRequest(row, tree: tree)
                return .handled
            }
        }
    }

    private func rowView(_ row: SiteMapRow, tree: SitePathTree, theme: Theme) -> some View {
        let isSelected = row.id == selected
        return HStack(spacing: 4) {
            Color.clear.frame(width: CGFloat(row.depth) * 14, height: 1)
            Button { toggle(row) } label: {
                Image(systemName: row.isExpanded ? "chevron.down" : "chevron.right")
                    .font(.system(size: 9, weight: .semibold))
                    .frame(width: 14, height: 14)
                    .opacity(row.isExpandable ? 1 : 0)
            }
            .buttonStyle(.plain)
            .disabled(!row.isExpandable)
            .accessibilityHidden(true)
            Image(systemName: row.entry.isDirectory ? "folder" : "doc")
                .font(.system(size: 11))
                .foregroundStyle(theme.textSecondary)
                .frame(width: 14)
            Text(row.entry.name)
                .font(.system(size: 12, design: .monospaced))
                .foregroundStyle(row.entry.provenance.isEmpty ? theme.textSecondary : theme.textPrimary)
                .lineLimit(1)
                .truncationMode(.middle)
            Spacer(minLength: 8)
            if row.entry.queryVariants > 0 {
                Text("\(row.entry.queryVariants) query")
                    .font(.system(size: 10))
                    .foregroundStyle(theme.textSecondary)
            }
            Text(row.entry.provenance.flags)
                .font(.system(size: 10, design: .monospaced))
                .foregroundStyle(theme.textSecondary)
        }
        .padding(.horizontal, PanelMetrics.inset)
        .frame(minHeight: 22)
        .background(
            RoundedRectangle(cornerRadius: 5)
                .fill(isSelected ? theme.surface : Color.clear)
                .padding(.horizontal, 4)
        )
        .contentShape(Rectangle())
        .onTapGesture {
            select(row.id)
            listFocused = true
        }
        .contextMenu { rowMenu(row, tree: tree) }
        .help("\(SiteMap.provenanceText(row.entry.provenance)). S sitemap · A allowed · D disallowed · L linked")
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(SiteMap.accessibilityLabel(row))
        .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
        .accessibilityAction { select(row.id) }
        .accessibilityAction(named: row.isExpanded ? "Collapse" : "Expand") { toggle(row) }
        .accessibilityAction(named: "Load as Request") { loadAsRequest(row, tree: tree) }
        .accessibilityAction(named: "Open in Browser") { openInBrowser(row, tree: tree) }
        .accessibilityAction(named: "Copy URL") { copyURL(row, tree: tree) }
        .accessibilityAction(named: "Show in Console") { showInConsole(row) }
    }

    @ViewBuilder
    private func rowMenu(_ row: SiteMapRow, tree: SitePathTree) -> some View {
        Button("Load as Request") { loadAsRequest(row, tree: tree) }
        Button("Open in Browser") { openInBrowser(row, tree: tree) }
        Button("Copy URL") { copyURL(row, tree: tree) }
        Button("Show in Console") { showInConsole(row) }
    }

    private func actionBar(tree: SitePathTree, theme: Theme) -> some View {
        let row = selectedRow
        return VStack(alignment: .leading, spacing: 4) {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: PanelMetrics.compact) {
                    actionButton("Load as Request", row: row) { loadAsRequest($0, tree: tree) }
                        .help("Puts the selected address in the request builder. Nothing is sent.")
                    actionButton("Open in Browser", row: row) { openInBrowser($0, tree: tree) }
                        .help("Opens the selected address in the browser panel.")
                    actionButton("Copy URL", row: row) { copyURL($0, tree: tree) }
                    actionButton("Show in Console", row: row) { showInConsole($0) }
                        .help("Makes this folder the Console's current directory. Nothing is run.")
                    Spacer(minLength: 0)
                }
                HStack(spacing: PanelMetrics.iconGap) {
                    iconButton("Load as Request", "square.and.arrow.down", row: row) { loadAsRequest($0, tree: tree) }
                    iconButton("Open in Browser", "safari", row: row) { openInBrowser($0, tree: tree) }
                    iconButton("Copy URL", "doc.on.doc", row: row) { copyURL($0, tree: tree) }
                    iconButton("Show in Console", "terminal", row: row) { showInConsole($0) }
                    Spacer(minLength: 0)
                }
            }
            Text(status ?? (row.map { SiteMap.url(for: $0, in: tree) } ?? "Select a row to act on it."))
                .font(.system(size: 11, design: status == nil && row != nil ? .monospaced : .default))
                .foregroundStyle(theme.textSecondary)
                .lineLimit(2)
                .truncationMode(.middle)
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityLabel(status ?? "Address: \(row.map { SiteMap.url(for: $0, in: tree) } ?? "none selected")")
        }
        .padding(PanelMetrics.compact)
    }

    private func actionButton(_ title: String, row: SiteMapRow?, _ action: @escaping (SiteMapRow) -> Void) -> some View {
        Button(title) { if let row { action(row) } }
            .buttonStyle(PanelActionStyle(height: PanelMetrics.iconTarget, horizontalPadding: 8, fontSize: 11))
            .fixedSize()
            .disabled(row == nil)
    }

    private func iconButton(_ title: String, _ symbol: String, row: SiteMapRow?, _ action: @escaping (SiteMapRow) -> Void) -> some View {
        Button { if let row { action(row) } } label: { Image(systemName: symbol) }
            .buttonStyle(PanelIconStyle(isActive: false))
            .disabled(row == nil)
            .help(title)
            .accessibilityLabel(title)
    }

    private func noSite(theme: Theme) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("No site mapped yet")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(theme.textPrimary)
            Text("The Site Map shows the paths the Console has found. In Console, type an address (example.com) or use Map beside the address in Requests; it reads the site's robots.txt, its sitemaps and the page you named, and the map appears here. Nothing is requested until you do.")
                .font(.system(size: 12))
                .foregroundStyle(theme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .padding(PanelMetrics.inset)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private func emptyMap(origin: SiteOrigin, theme: Theme) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(explorer.isWorking ? "Reading what \(origin.display) publishes…" : "No paths known for \(origin.display)")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(theme.textPrimary)
            if !explorer.isWorking {
                Text("The site publishes no robots.txt paths or sitemap, and the page had no links on this host. In Console, `get <path>` fetches one address and adds the links in it.")
                    .font(.system(size: 12))
                    .foregroundStyle(theme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .padding(PanelMetrics.inset)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    // MARK: Actions

    /// Each is one row, chosen by a person. None of them sends a request: the
    /// first two put an address where a person decides what happens next.
    private func loadAsRequest(_ row: SiteMapRow, tree: SitePathTree) {
        let url = SiteMap.url(for: row, in: tree)
        select(row.id)
        switch explorer.loadIntoBuilder?(url) {
        case .some(true):
            status = "Loaded \(url) into the request builder. Nothing was sent."
        case .some(false):
            status = "The request builder holds unsent changes — asked there before replacing it with \(url). Nothing was sent."
        case .none:
            status = "Couldn't load \(url): the request builder isn't available."
        }
    }

    private func openInBrowser(_ row: SiteMapRow, tree: SitePathTree) {
        let url = SiteMap.url(for: row, in: tree)
        select(row.id)
        explorer.openInBrowser?(url)
        status = "Opened \(url) in the browser panel."
    }

    private func copyURL(_ row: SiteMapRow, tree: SitePathTree) {
        let url = SiteMap.url(for: row, in: tree)
        select(row.id)
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(url, forType: .string)
        status = "Copied \(url)"
    }

    private func showInConsole(_ row: SiteMapRow) {
        if explorer.showInConsole(SiteMap.consoleDirectory(for: row)) {
            showConsole()
        } else {
            status = "That folder is no longer on the map."
            refresh()
        }
    }
}
