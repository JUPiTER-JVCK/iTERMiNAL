import SwiftUI
import AppKit

/// One list from a response — links, images, a table — with a filter, a way to
/// pick rows, and what can be done with them: copy, save, open, fetch, download.
struct ExtractResults: View {
    @ObservedObject var extraction: PageExtractionModel
    let table: ResultTable
    let section: ExtractSection
    let theme: Theme
    /// What to say above the list in place of what the section would say: a
    /// crawl's lists are of many pages, not of the one in hand.
    var noteOverride: String?
    /// The page these rows were found from, when it is not the response the
    /// extraction holds: a crawl's start page (A46). Downloads, previews and
    /// export names go by it, so a later response never changes what they may
    /// fetch or where they land.
    var pageURLOverride: String?
    /// The list's own filter and selection, when it is not one of Extract's: a
    /// crawl's lists keep theirs on the crawl, so picking rows in one never
    /// picks rows in the other, and a new response does not clear them.
    var listFilter: Binding<String>?
    var listSelection: Binding<Set<Int>>?

    private var sourcePage: String { pageURLOverride ?? extraction.pageURL }
    private var filter: Binding<String> { listFilter ?? $extraction.filter }
    private var selection: Binding<Set<Int>> { listSelection ?? $extraction.selection }

    @EnvironmentObject private var settings: AppSettings
    /// This list's room, read only to choose what its note and footer show.
    @State private var size = CGSize.zero

    private var showsNote: Bool { PanelFit.resultNote(height: Double(size.height)) }
    private var compactFooter: Bool {
        PanelFit.resultFooter(width: Double(size.width), previewsToggle: section == .images) == .compact
    }

    var body: some View {
        let rows = table.filtered(by: filter.wrappedValue)
        VStack(spacing: 0) {
            // A short list keeps its rows and footer; the note moves to the count's help.
            if let note = noteLine, showsNote {
                Text(note)
                    .font(.system(size: 11))
                    .foregroundStyle(theme.textSecondary)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 4)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            if section == .images, settings.httpImagePreviews, showsNote {
                ImagePreviewNote(loader: extraction.previews, theme: theme)
            }
            if rows.isEmpty {
                Text(table.rows.isEmpty ? "Nothing here." : "Nothing matches the filter.")
                    .font(.system(size: 12))
                    .foregroundStyle(theme.textSecondary)
                    .padding(10)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Spacer(minLength: 0)
            } else if section.isAddressList {
                addressList(rows)
            } else {
                grid(rows)
            }
            FadedDivider()
            footer(rows)
                .fixedSize(horizontal: false, vertical: true)
                .layoutPriority(1)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .onGeometryChange(for: CGSize.self) { $0.size } action: { size = $0 }
        // Off means off: no more requests to the hosts of the pictures, including
        // the ones already waiting their turn.
        .onChange(of: settings.httpImagePreviews) { _, on in
            if !on { extraction.previews.reset() }
        }
    }

    private var noteLine: String? {
        var parts: [String] = []
        if table.truncated { parts.append("More was found than is listed.") }
        if let noteOverride {
            parts.append(noteOverride)
            return parts.joined(separator: " ")
        }
        switch section {
        case .media:
            if table.rows.contains(where: { !$0.canDownload }) {
                parts.append("Embedded players (YouTube, Vimeo…) are listed with their page; they can't be saved as files from here.")
            }
        case .links:
            parts.append("Every link on the page. The ones that point to files can be saved, and are in Files too.")
        case .crawledPages:
            parts.append("The pages the crawl came to, in the order it reached them. One that robots.txt asks to be left alone is listed and was not fetched.")
        case .askAnswer:
            parts.append("Written by the assistant from the page's text, and only text: check what matters against the page itself.")
        default:
            break
        }
        return parts.isEmpty ? nil : parts.joined(separator: " ")
    }

    // MARK: Address lists

    private struct RowSummary {
        var title: String
        var subtitle: String?
        var badges: [String]
    }

    /// A crawl's lists end in the page each address was found on; it is said in
    /// a badge, as a path.
    private func summary(for row: ResultTable.Row) -> RowSummary {
        var result = baseSummary(for: row)
        if table.columns.last == "Found on", let foundOn = row.cells.last, !foundOn.isEmpty {
            let path = URLComponents(string: foundOn).map { $0.percentEncodedPath.isEmpty ? "/" : $0.percentEncodedPath } ?? foundOn
            result.badges.append("on " + path)
        }
        return result
    }

    private func baseSummary(for row: ResultTable.Row) -> RowSummary {
        let cells = row.cells
        func cell(_ index: Int) -> String { index < cells.count ? cells[index] : "" }
        func fileName(_ url: String) -> String {
            let name = AssetNaming.lastPathComponent(of: url)
            return name.isEmpty ? url : name
        }
        switch section {
        case .links:
            let text = cell(0)
            return RowSummary(
                title: text.isEmpty ? cell(1) : text, subtitle: text.isEmpty ? nil : cell(1),
                badges: [cell(2), cell(3), cell(4) == "1" ? "" : "×\(cell(4))"]
            )
        case .images:
            return RowSummary(title: cell(1).isEmpty ? fileName(cell(0)) : cell(1), subtitle: cell(0), badges: [cell(2), cell(3)])
        case .media:
            return RowSummary(title: cell(3).isEmpty ? fileName(cell(0)) : cell(2), subtitle: cell(3).isEmpty ? cell(0) : cell(3), badges: [cell(1), cell(3).isEmpty ? cell(2) : ""])
        case .files:
            return RowSummary(title: cell(0), subtitle: cell(1), badges: [cell(2)])
        case .resources:
            return RowSummary(title: fileName(cell(0)), subtitle: cell(0), badges: [cell(1), cell(2)])
        default:
            return RowSummary(title: cell(0), subtitle: nil, badges: [cell(1)])
        }
    }

    private func addressList(_ rows: [ResultTable.Row]) -> some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 0) {
                ForEach(rows) { row in
                    addressRow(row)
                }
            }
        }
    }

    private func addressRow(_ row: ResultTable.Row) -> some View {
        let text = summary(for: row)
        let selectable = row.canDownload && row.url != nil
        let isSelected = selection.wrappedValue.contains(row.id)
        return HStack(alignment: .top, spacing: 8) {
            if selectable {
                Button {
                    toggle(row.id)
                } label: {
                    Image(systemName: isSelected ? "checkmark.square.fill" : "square")
                        .foregroundStyle(isSelected ? settings.accentColor : theme.textSecondary)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(isSelected ? "Deselect" : "Select")
            }
            if section == .images, settings.httpImagePreviews, row.canDownload, let address = row.url {
                ImagePreviewThumb(loader: extraction.previews, address: address, theme: theme)
                    .onAppear { extraction.previews.request(address, pageURL: sourcePage) }
            }
            VStack(alignment: .leading, spacing: 1) {
                Text(text.title)
                    .font(.system(size: 12))
                    .foregroundStyle(theme.textPrimary)
                    .lineLimit(1)
                    .truncationMode(.tail)
                if let subtitle = text.subtitle, !subtitle.isEmpty {
                    Text(subtitle)
                        .font(.system(size: 10, design: .monospaced))
                        .foregroundStyle(theme.textSecondary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                }
            }
            Spacer(minLength: 6)
            HStack(spacing: 4) {
                ForEach(text.badges.filter { !$0.isEmpty }, id: \.self) { badge in
                    Text(badge)
                        .font(.system(size: 10))
                        .foregroundStyle(theme.textSecondary)
                        .lineLimit(1)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 1)
                        .background(Capsule().fill(theme.surface))
                }
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
        .background(isSelected ? settings.accentColor.opacity(0.12) : Color.clear)
        .contentShape(Rectangle())
        .onTapGesture {
            if selectable { toggle(row.id) }
        }
        .contextMenu { rowMenu(row) }
    }

    private func toggle(_ id: Int) {
        if selection.wrappedValue.contains(id) { selection.wrappedValue.remove(id) } else { selection.wrappedValue.insert(id) }
    }

    // MARK: Grid

    private func widths(for rows: [ResultTable.Row]) -> [CGFloat] {
        table.columns.indices.map { column in
            let longest = rows.prefix(200).reduce(table.columns[column].count) { max($0, min($1.cells[column].count, 60)) }
            return CGFloat(min(max(longest, 5), 60)) * 7 + 18
        }
    }

    private func grid(_ rows: [ResultTable.Row]) -> some View {
        let widths = widths(for: rows)
        // A scroll view that goes both ways centers what is smaller than it, so
        // a short table floated in the middle of the pane. Held nearly as big as
        // the pane and pinned to its top left, it starts where a table does. A
        // little short of it, because a scroller takes room from the content and
        // a table exactly the pane's size would then have something to scroll.
        return GeometryReader { pane in
            ScrollView([.horizontal, .vertical]) {
                gridBody(rows, widths: widths)
                    .frame(
                        minWidth: max(0, pane.size.width - 20), minHeight: max(0, pane.size.height - 20),
                        alignment: .topLeading
                    )
            }
        }
    }

    private func gridBody(_ rows: [ResultTable.Row], widths: [CGFloat]) -> some View {
        LazyVStack(alignment: .leading, spacing: 0, pinnedViews: [.sectionHeaders]) {
            Section {
                ForEach(rows) { row in
                    HStack(alignment: .top, spacing: 0) {
                        ForEach(table.columns.indices, id: \.self) { column in
                            Text(row.cells[column])
                                .font(.system(size: 11, design: .monospaced))
                                .foregroundStyle(theme.textPrimary)
                                .lineLimit(3)
                                .textSelection(.enabled)
                                .frame(width: widths[column], alignment: .leading)
                                .padding(.vertical, 3)
                        }
                    }
                    .padding(.horizontal, 10)
                    .contentShape(Rectangle())
                    .contextMenu { rowMenu(row) }
                }
            } header: {
                HStack(spacing: 0) {
                    ForEach(table.columns.indices, id: \.self) { column in
                        Text(table.columns[column])
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(theme.textSecondary)
                            .frame(width: widths[column], alignment: .leading)
                            .padding(.vertical, 4)
                    }
                }
                .padding(.horizontal, 10)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(theme.background)
            }
        }
    }

    // MARK: Row menu

    @ViewBuilder
    private func rowMenu(_ row: ResultTable.Row) -> some View {
        if let url = row.url {
            Button("Copy Address") { extraction.copy(url) }
            if url.hasPrefix("http://") || url.hasPrefix("https://") {
                Button("Open in Browser Panel") { extraction.open(url) }
                Button("Load as Request") { extraction.request(url, send: false) }
                Button("Fetch (GET)") { extraction.request(url, send: true) }
            }
            if row.canDownload {
                Button("Download…") {
                    extraction.prepareDownload(urls: [url], title: section.title, settings: settings, pageURL: sourcePage)
                }
            }
            Divider()
        }
        Button("Copy Row") { extraction.copy(row.cells.joined(separator: "\t")) }
    }

    // MARK: Footer

    private func footer(_ rows: [ResultTable.Row]) -> some View {
        let selected = rows.filter { selection.wrappedValue.contains($0.id) }
        let downloadable = rows.filter { $0.canDownload && $0.url != nil }
        let chosen = selected.isEmpty ? rows : selected
        return HStack(spacing: 8) {
            HStack(spacing: 4) {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 10))
                    .foregroundStyle(theme.textSecondary)
                TextField("Filter", text: filter)
                    .textFieldStyle(.plain)
                    .font(.system(size: 11))
                if !filter.wrappedValue.isEmpty {
                    Button { filter.wrappedValue = "" } label: { Image(systemName: "xmark.circle.fill") }
                        .buttonStyle(.plain)
                        .foregroundStyle(theme.textSecondary)
                }
            }
            .padding(.horizontal, 7)
            .padding(.vertical, 3)
            .background(RoundedRectangle(cornerRadius: 7, style: .continuous).fill(theme.surface))
            .frame(minWidth: 60, maxWidth: 170)

            Text(rows.count == table.rows.count ? "\(rows.count)" : "\(rows.count) of \(table.rows.count)")
                .font(.system(size: 11))
                .foregroundStyle(theme.textSecondary)
                .monospacedDigit()
                .fixedSize()

            // A short list leaves its note out; this says there is one, and
            // what it is, so "more than is listed" or "written by the
            // assistant" is never hover-only (review M1).
            if !showsNote, let note = noteLine {
                Image(systemName: table.truncated || section == .askAnswer ? "exclamationmark.circle" : "info.circle")
                    .font(.system(size: 11))
                    .foregroundStyle(theme.textSecondary)
                    .help(note)
                    .accessibilityElement()
                    .accessibilityLabel(note)
            }

            if section == .images {
                Toggle(isOn: $settings.httpImagePreviews) {
                    Label("Image Previews", systemImage: "photo")
                        .font(.system(size: 11, weight: .medium))
                        .labelStyle(FooterLabelStyle(iconOnly: compactFooter))
                }
                .toggleStyle(.button)
                .controlSize(.small)
                .fixedSize()
                .accessibilityLabel("Image Previews")
                .help("Show a small picture beside each image. Each one is fetched from the site that hosts it, so this is off until you turn it on.")
            }

            Spacer(minLength: 0)

            if !downloadable.isEmpty {
                if !compactFooter {
                    Button(selected.count == downloadable.count ? "None" : "All") {
                        if selected.count == downloadable.count {
                            selection.wrappedValue = []
                        } else {
                            selection.wrappedValue = Set(downloadable.map(\.id))
                        }
                    }
                    .buttonStyle(.plain)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(theme.textPrimary)
                    .help("Select or clear every file that can be saved")
                    .fixedSize()
                }

                Menu {
                    if compactFooter {
                        // All / None live here when the footer is narrow.
                        Button(selected.count == downloadable.count ? "Select None" : "Select All") {
                            selection.wrappedValue = selected.count == downloadable.count ? [] : Set(downloadable.map(\.id))
                        }
                        Divider()
                    }
                    Button("Selected (\(picked(selected)))…") {
                        extraction.prepareDownload(
                            urls: ResultTable.downloadURLs(in: selected), title: section.title, settings: settings,
                            pageURL: sourcePage
                        )
                    }
                    .disabled(picked(selected) == 0)
                    Button("All shown (\(downloadable.count))…") {
                        extraction.prepareDownload(
                            urls: ResultTable.downloadURLs(in: downloadable), title: section.title, settings: settings,
                            pageURL: sourcePage
                        )
                    }
                } label: {
                    // What pressing it will take, once something is picked.
                    Label(picked(selected) > 0 ? "Download \(picked(selected))" : "Download", systemImage: "arrow.down.circle")
                        .font(.system(size: 11, weight: .medium))
                        .labelStyle(FooterLabelStyle(iconOnly: compactFooter))
                }
                .menuStyle(.borderlessButton)
                .fixedSize()
                .help(picked(selected) > 0 ? "Download \(picked(selected)) selected, or every file shown" : "Download the selected files, or every file shown")
                .accessibilityLabel(picked(selected) > 0 ? "Download \(picked(selected))" : "Download")
            }

            Menu {
                Section(selected.isEmpty ? "Copy \(rows.count) rows as" : "Copy \(selected.count) selected as") {
                    ForEach(ResultExport.Format.allCases) { format in
                        Button(format.label) { extraction.copyRows(chosen, columns: table.columns, as: format) }
                    }
                }
                Section("Save as…") {
                    ForEach(ResultExport.Format.allCases) { format in
                        Button(format.label) {
                            extraction.saveRows(chosen, columns: table.columns, as: format, section: section, pageURL: sourcePage)
                        }
                    }
                }
            } label: {
                Label("Export", systemImage: "square.and.arrow.up")
                    .font(.system(size: 11, weight: .medium))
                    .labelStyle(FooterLabelStyle(iconOnly: compactFooter))
            }
            .menuStyle(.borderlessButton)
            .fixedSize()
            .disabled(rows.isEmpty)
            .help("Copy or save these rows")
            .accessibilityLabel("Export")
        }
        .foregroundStyle(theme.textPrimary)
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
    }

    private func picked(_ selected: [ResultTable.Row]) -> Int {
        selected.filter { $0.canDownload && $0.url != nil }.count
    }
}

/// A footer control's words and icon, or the icon alone when the footer is
/// narrow (`PanelFit.resultFooter`). The title stays the accessibility name.
private struct FooterLabelStyle: LabelStyle {
    let iconOnly: Bool

    @ViewBuilder
    func makeBody(configuration: Configuration) -> some View {
        if iconOnly {
            configuration.icon
        } else {
            Label(configuration).labelStyle(.titleAndIcon)
        }
    }
}
