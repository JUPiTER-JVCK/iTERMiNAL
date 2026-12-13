import AppKit
import SwiftUI
import UniformTypeIdentifiers

/// The Data panel's documents: up to ten, in memory, for this session only.
/// Nothing is written anywhere but by Save As.
final class DataPanelModel: ObservableObject {
    struct Tab: Identifiable {
        let id = UUID()
        var title: String
        var source: String
        var format: DataFormat
        var document: DataDocument?
        var expandedRoot: DataNode?
        var problem: String?
        var expanded: Set<String> = ["$"]
        var shown: [String: Int] = [:]
        var selection: [String] = []
        /// What a conversion lost, said once at the top of the tab.
        var notes: [String] = []
    }

    static let maxTabs = 10

    @Published private(set) var tabs: [Tab] = []
    @Published var selectedID: UUID?
    @Published private(set) var isReading = false

    var selected: Tab? { tabs.first { $0.id == selectedID } }

    /// Reads `text` into a new tab, off the main thread, the format guessed when
    /// not given. The oldest tab goes when there are ten.
    func open(text: String, title: String, format: DataFormat? = nil, notes: [String] = []) {
        isReading = true
        DispatchQueue.global(qos: .userInitiated).async {
            let chosen = format ?? DataParsing.detect(text)
            var tab = Self.read(text, title: title, format: chosen)
            tab.notes.insert(contentsOf: notes, at: 0)
            DispatchQueue.main.async {
                self.isReading = false
                if self.tabs.count >= Self.maxTabs { self.tabs.removeFirst() }
                self.tabs.append(tab)
                self.selectedID = tab.id
            }
        }
    }

    func open(file url: URL) {
        guard let size = (try? url.resourceValues(forKeys: [.fileSizeKey]))?.fileSize, size <= DataParsing.maxBytes else {
            open(text: "", title: url.lastPathComponent)
            if let index = tabs.indices.last { tabs[index].problem = "Over 50 MB: too large for this panel. jq in a terminal, or the #HEX panel, can read it." }
            return
        }
        guard let data = try? Data(contentsOf: url), let text = String(data: data, encoding: .utf8) else { return }
        open(text: text, title: url.lastPathComponent, format: DataFormat.forExtension(url.pathExtension))
    }

    private static func read(_ text: String, title: String, format: DataFormat) -> Tab {
        var tab = Tab(title: title, source: text, format: format)
        switch DataParsing.parse(text, as: format) {
        case .success(let document):
            tab.document = document
            tab.notes = document.notes
            switch document.expanded() {
            case .success(let root): tab.expandedRoot = root
            case .failure: tab.notes.append("Its aliases expand to more than \(DataParsing.maxExpandedNodes) nodes, so they are left as references: no query, conversion or copy of the whole")
            }
        case .failure(let error):
            tab.problem = error.description
        }
        return tab
    }

    /// Reads the tab's text again as another format.
    func reread(_ id: UUID, as format: DataFormat) {
        guard let index = tabs.firstIndex(where: { $0.id == id }) else { return }
        let tab = tabs[index]
        let fresh = Self.read(tab.source, title: tab.title, format: format)
        tabs[index] = fresh
        selectedID = fresh.id
    }

    func close(_ id: UUID) {
        tabs.removeAll { $0.id == id }
        if selectedID == id { selectedID = tabs.last?.id }
    }

    func update(_ id: UUID, _ change: (inout Tab) -> Void) {
        guard let index = tabs.firstIndex(where: { $0.id == id }) else { return }
        change(&tabs[index])
    }

    /// The tab written as another format, in a new tab.
    func convert(_ id: UUID, to format: DataFormat) {
        guard let tab = tabs.first(where: { $0.id == id }), let root = tab.expandedRoot else { return }
        let output = DataEmit.write(root, as: format, from: tab.format)
        let base = (tab.title as NSString).deletingPathExtension
        // What the conversion lost goes with the new tab, said at its top.
        open(text: output.text, title: "\(base).\(format == .yaml ? "yaml" : format == .toml ? "toml" : "json")", format: format, notes: output.losses)
    }
}

/// The Data panel: structured text as a tree, with its source, a query box, the
/// path of what is selected, and conversion between formats.
struct DataPanelView: View {
    @ObservedObject var model: DataPanelModel
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.appThemeID) private var appThemeID
    @State private var showingSource = false
    @State private var query = ""
    @State private var dropTargeted = false

    var body: some View {
        let theme = Theme.current(for: colorScheme, themeID: appThemeID)
        VStack(spacing: 0) {
            if model.tabs.isEmpty {
                empty(theme)
            } else {
                tabStrip(theme)
                FadedDivider()
                if let tab = model.selected {
                    document(tab, theme: theme)
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(theme.background)
        .onDrop(of: [.fileURL], isTargeted: $dropTargeted) { providers in
            for provider in providers {
                _ = provider.loadObject(ofClass: URL.self) { url, _ in
                    if let url { DispatchQueue.main.async { model.open(file: url) } }
                }
            }
            return true
        }
    }

    // MARK: Empty

    private func empty(_ theme: Theme) -> some View {
        VStack(spacing: 10) {
            Image(systemName: "curlybraces")
                .font(.system(size: 26, weight: .light))
                .foregroundStyle(theme.textSecondary)
            Text("JSON, YAML or TOML")
                .font(.system(size: 14, weight: .medium))
                .foregroundStyle(theme.textPrimary)
            Text("Paste it, drop a file here, or open one. Or choose Open in Data on a response, a terminal selection or a file.")
                .font(.system(size: 12))
                .foregroundStyle(theme.textSecondary)
                .multilineTextAlignment(.center)
            HStack {
                Button("Paste") {
                    if let text = NSPasteboard.general.string(forType: .string) { model.open(text: text, title: "Pasted") }
                }
                Button("Open File…", action: chooseFile)
            }
            if model.isReading { ProgressView().controlSize(.small) }
        }
        .padding(24)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func chooseFile() {
        let panel = NSOpenPanel()
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        guard panel.runModal() == .OK, let url = panel.url else { return }
        model.open(file: url)
    }

    // MARK: Tabs

    private func tabStrip(_ theme: Theme) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 4) {
                ForEach(model.tabs) { tab in
                    HStack(spacing: 4) {
                        Text(tab.title)
                            .font(.system(size: 11, weight: tab.id == model.selectedID ? .semibold : .regular))
                            .lineLimit(1)
                        Button {
                            model.close(tab.id)
                        } label: {
                            Image(systemName: "xmark").font(.system(size: 8, weight: .semibold))
                        }
                        .buttonStyle(.plain)
                    }
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(RoundedRectangle(cornerRadius: 5).fill(tab.id == model.selectedID ? theme.surface : Color.clear))
                    .foregroundStyle(theme.textPrimary)
                    .onTapGesture { model.selectedID = tab.id }
                }
                Button {
                    if let text = NSPasteboard.general.string(forType: .string) { model.open(text: text, title: "Pasted") }
                } label: {
                    Image(systemName: "doc.on.clipboard")
                }
                .buttonStyle(.plain)
                .foregroundStyle(theme.textSecondary)
                .help("Paste as a new document")
                Button(action: chooseFile) { Image(systemName: "folder") }
                    .buttonStyle(.plain)
                    .foregroundStyle(theme.textSecondary)
                    .help("Open a file")
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 6)
        }
    }

    // MARK: A document

    @ViewBuilder
    private func document(_ tab: DataPanelModel.Tab, theme: Theme) -> some View {
        header(tab, theme: theme)
        FadedDivider()
        ForEach(tab.notes, id: \.self) { note in
            Label(note, systemImage: "info.circle")
                .font(.system(size: 11))
                .foregroundStyle(theme.textSecondary)
                .padding(.horizontal, 10)
                .padding(.top, 4)
        }
        if let problem = tab.problem {
            Text(problem)
                .font(.system(size: 12))
                .foregroundStyle(.red)
                .padding(10)
                .frame(maxWidth: .infinity, alignment: .leading)
            Spacer()
        } else if let document = tab.document {
            queryBar(tab, theme: theme)
            FadedDivider()
            if showingSource {
                DataSourceView(text: tab.source, highlight: selectedRange(tab, document)) { offset in
                    model.update(tab.id) { $0.selection = DataOutline.path(covering: offset, in: document.root) }
                }
            } else {
                tree(tab, document: document, theme: theme)
            }
            FadedDivider()
            pathLine(tab, document: document, theme: theme)
        }
    }

    private func selectedRange(_ tab: DataPanelModel.Tab, _ document: DataDocument) -> Range<Int>? {
        document.root.child(at: tab.selection)?.range
    }

    private func header(_ tab: DataPanelModel.Tab, theme: Theme) -> some View {
        HStack(spacing: 8) {
            Menu {
                ForEach(DataFormat.allCases, id: \.self) { format in
                    Button(format.title) { model.reread(tab.id, as: format) }
                }
            } label: {
                Text(tab.format.title).font(.system(size: 11, weight: .medium))
            }
            .menuStyle(.borderlessButton)
            .fixedSize()
            .help("Read it as another format")
            Text(ByteCountFormatter.string(fromByteCount: Int64(tab.source.utf8.count), countStyle: .file))
                .font(.system(size: 11))
                .foregroundStyle(theme.textSecondary)
            Spacer()
            Picker("", selection: $showingSource) {
                Text("Tree").tag(false)
                Text("Source").tag(true)
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .fixedSize()
            Menu {
                Section("Convert to, in a new tab") {
                    ForEach([DataFormat.json, .yaml, .toml], id: \.self) { format in
                        Button(format.title) { model.convert(tab.id, to: format) }
                            .disabled(tab.expandedRoot == nil)
                    }
                }
                Button("Copy as Compact JSON") {
                    if let root = tab.expandedRoot { copy(root.jsonValue.compact) }
                }
                .disabled(tab.expandedRoot == nil)
                Button("Save As…") { save(tab) }
            } label: {
                Image(systemName: "ellipsis.circle")
            }
            .menuStyle(.borderlessButton)
            .fixedSize()
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
    }

    private func save(_ tab: DataPanelModel.Tab) {
        let panel = NSSavePanel()
        panel.nameFieldStringValue = tab.title
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            try Data(tab.source.utf8).write(to: url, options: .atomic)
        } catch {
            let alert = NSAlert()
            alert.messageText = "Couldn’t save \(tab.title)"
            alert.informativeText = error.localizedDescription
            alert.alertStyle = .warning
            alert.runModal()
        }
    }

    private func copy(_ text: String) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
    }

    // MARK: Query

    @ViewBuilder
    private func queryBar(_ tab: DataPanelModel.Tab, theme: Theme) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 6) {
                Image(systemName: "magnifyingglass").font(.system(size: 11)).foregroundStyle(theme.textSecondary)
                TextField("JSONPath — $..name, $.items[?(@.enabled)]", text: $query)
                    .textFieldStyle(.plain)
                    .font(.system(size: 12, design: .monospaced))
            }
            if !query.trimmingCharacters(in: .whitespaces).isEmpty, let root = tab.expandedRoot {
                let outcome = Self.run(query, on: root)
                switch outcome {
                case .failure(let problem):
                    Text(problem.message).font(.system(size: 11)).foregroundStyle(.red)
                case .success(let matches):
                    HStack {
                        Text("\(matches.count) match\(matches.count == 1 ? "" : "es")")
                            .font(.system(size: 11))
                            .foregroundStyle(theme.textSecondary)
                        Spacer()
                        Button("Copy All") { copy(JSONValue.array(matches.map(\.value)).pretty()) }
                        Button("Open as Document") {
                            model.open(text: JSONValue.array(matches.map(\.value)).pretty(), title: "Query", format: .json)
                        }
                    }
                    .controlSize(.small)
                    ScrollView {
                        VStack(alignment: .leading, spacing: 2) {
                            ForEach(Array(matches.prefix(500).enumerated()), id: \.offset) { _, match in
                                HStack(alignment: .firstTextBaseline, spacing: 8) {
                                    Text(match.path)
                                        .font(.system(size: 11, design: .monospaced))
                                        .foregroundStyle(theme.textSecondary)
                                        .lineLimit(1)
                                    Text(match.value.cellText)
                                        .font(.system(size: 11, design: .monospaced))
                                        .foregroundStyle(theme.textPrimary)
                                        .lineLimit(1)
                                }
                            }
                        }
                    }
                    .frame(maxHeight: 140)
                }
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
    }

    static func run(_ query: String, on root: DataNode) -> Result<[JSONPath.Match], QueryProblem> {
        do {
            let path = try JSONPath.parse(query.trimmingCharacters(in: .whitespaces))
            return .success(path.evaluate(root.jsonValue))
        } catch {
            return .failure(QueryProblem(message: (error as? LocalizedError)?.errorDescription ?? "Not a JSONPath this panel reads."))
        }
    }

    struct QueryProblem: Error { let message: String }

    // MARK: Tree

    private func tree(_ tab: DataPanelModel.Tab, document: DataDocument, theme: Theme) -> some View {
        let rows = DataOutline.rows(document.root, expanded: tab.expanded, shown: tab.shown)
        return ScrollView {
            LazyVStack(alignment: .leading, spacing: 0) {
                ForEach(rows, id: \.id) { row in
                    treeRow(row, tab: tab, theme: theme)
                }
            }
            .padding(.vertical, 4)
        }
    }

    @ViewBuilder
    private func treeRow(_ row: DataOutline.Row, tab: DataPanelModel.Tab, theme: Theme) -> some View {
        let indent = CGFloat(row.depth) * 14 + 8
        switch row.content {
        case .more(let parent, let remaining):
            Button("Show \(min(remaining, DataOutline.pageSize)) more of \(remaining)") {
                model.update(tab.id) { $0.shown[parent] = ($0.shown[parent] ?? DataOutline.pageSize) + DataOutline.pageSize }
            }
            .buttonStyle(.plain)
            .font(.system(size: 11))
            .foregroundStyle(Color.accentColor)
            .padding(.leading, indent + 14)
            .padding(.vertical, 2)
        case .node(let key, let node):
            let hasChildren = !node.children.isEmpty
            let selected = row.path == tab.selection
            HStack(spacing: 4) {
                Image(systemName: row.isExpanded ? "chevron.down" : "chevron.right")
                    .font(.system(size: 9, weight: .semibold))
                    .opacity(hasChildren ? 1 : 0)
                    .frame(width: 10)
                Text(key)
                    .font(.system(size: 12, weight: .medium, design: .monospaced))
                    .foregroundStyle(theme.textPrimary)
                if let anchor = node.anchor {
                    Text("&\(anchor)").font(.system(size: 10, design: .monospaced)).foregroundStyle(.purple)
                }
                if let tag = node.tag {
                    Text(tag).font(.system(size: 10, design: .monospaced)).foregroundStyle(.purple)
                }
                Text(node.summary)
                    .font(.system(size: 12, design: .monospaced))
                    .foregroundStyle(hasChildren ? theme.textSecondary : Self.color(for: node))
                    .lineLimit(1)
                Spacer(minLength: 0)
            }
            .padding(.leading, indent)
            .padding(.vertical, 2)
            .background(selected ? theme.surfaceHover : Color.clear)
            .contentShape(Rectangle())
            .onTapGesture {
                model.update(tab.id) { tab in
                    tab.selection = row.path
                    if hasChildren {
                        if NSEvent.modifierFlags.contains(.option) {
                            // ⌥-click opens or closes everything under it.
                            Self.setAll(under: row.id, node: node, open: !row.isExpanded, in: &tab.expanded)
                        } else if row.isExpanded {
                            tab.expanded.remove(row.id)
                        } else {
                            tab.expanded.insert(row.id)
                        }
                    }
                }
            }
        }
    }

    /// Opens or closes `node` and every container under it, to a sane depth.
    static func setAll(under id: String, node: DataNode, open: Bool, in expanded: inout Set<String>, depth: Int = 0) {
        guard depth < 32 else { return }
        if open { expanded.insert(id) } else { expanded.remove(id) }
        for child in node.children.prefix(DataOutline.pageSize) where !child.node.children.isEmpty {
            setAll(under: id + "\u{1F}" + child.key, node: child.node, open: open, in: &expanded, depth: depth + 1)
        }
    }

    static func color(for node: DataNode) -> Color {
        switch node.value {
        case .string: return .green
        case .number: return .blue
        case .bool: return .orange
        case .null, .alias: return .secondary
        case .dateTime: return .teal
        case .object, .array: return .primary
        }
    }

    // MARK: Path

    private func pathLine(_ tab: DataPanelModel.Tab, document: DataDocument, theme: Theme) -> some View {
        let path = DataOutline.jsonPath(tab.selection)
        return HStack(spacing: 8) {
            Text(path)
                .font(.system(size: 11, design: .monospaced))
                .foregroundStyle(theme.textSecondary)
                .lineLimit(1)
                .truncationMode(.middle)
            Spacer()
            Button("Copy Path") { copy(path) }
            Button("Copy Value") {
                if let node = (tab.expandedRoot ?? document.root).child(at: tab.selection) {
                    copy(node.children.isEmpty ? node.jsonValue.cellText : node.jsonValue.pretty())
                }
            }
        }
        .controlSize(.small)
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
    }
}

/// The document's text, read-only, with the selected node's bytes selected and
/// scrolled to; a click in it reports where, so the tree can follow.
struct DataSourceView: NSViewRepresentable {
    let text: String
    let highlight: Range<Int>?
    let onClick: (Int) -> Void

    /// Past this the text is not shown: a text view of 50 MB is no use to anyone.
    static let maxShown = 5_000_000

    func makeCoordinator() -> Coordinator { Coordinator(onClick: onClick) }

    func makeNSView(context: Context) -> NSScrollView {
        let scroll = NSTextView.scrollableTextView()
        guard let view = scroll.documentView as? NSTextView else { return scroll }
        view.isEditable = false
        view.isSelectable = true
        view.font = .monospacedSystemFont(ofSize: 12, weight: .regular)
        view.textContainerInset = NSSize(width: 8, height: 8)
        view.delegate = context.coordinator
        return scroll
    }

    func updateNSView(_ scroll: NSScrollView, context: Context) {
        guard let view = scroll.documentView as? NSTextView else { return }
        context.coordinator.onClick = onClick
        let shown = text.utf8.count <= Self.maxShown ? text : "Over 5 MB: the text is not shown here. The tree has all of it."
        if view.string != shown {
            context.coordinator.updating = true
            view.string = shown
            context.coordinator.updating = false
        }
        guard text.utf8.count <= Self.maxShown, let highlight,
              let lower = text.utf8.index(text.utf8.startIndex, offsetBy: highlight.lowerBound, limitedBy: text.utf8.endIndex),
              let upper = text.utf8.index(text.utf8.startIndex, offsetBy: highlight.upperBound, limitedBy: text.utf8.endIndex) else { return }
        let range = NSRange(lower..<upper, in: text)
        if view.selectedRange() != range {
            context.coordinator.updating = true
            view.setSelectedRange(range)
            view.scrollRangeToVisible(range)
            context.coordinator.updating = false
        }
    }

    final class Coordinator: NSObject, NSTextViewDelegate {
        var onClick: (Int) -> Void
        var updating = false

        init(onClick: @escaping (Int) -> Void) { self.onClick = onClick }

        func textViewDidChangeSelection(_ notification: Notification) {
            guard !updating, let view = notification.object as? NSTextView else { return }
            let location = view.selectedRange().location
            let string = view.string
            guard let index = Range(NSRange(location: location, length: 0), in: string)?.lowerBound else { return }
            onClick(string.utf8.distance(from: string.utf8.startIndex, to: index))
        }
    }
}
