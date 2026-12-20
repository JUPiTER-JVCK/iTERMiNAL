import SwiftUI
import AppKit

/// The Extract tab: a response read into lists you can filter, copy, save and
/// download from — links, images, video and audio, files, headings, tables,
/// metadata, readable text — and a box for asking it your own questions.
///
/// Everything shown was in the one response already fetched. Nothing here
/// requests anything on its own: the only requests are the ones a person starts
/// — Fetch on a row, or Download after seeing what and from where.
struct PageExtractView: View {
    @ObservedObject var extraction: PageExtractionModel
    /// The pane's crawl: Crawl… here opens its sheet, and the crawl is shown in
    /// Site Explorer › Crawl (Phase 7).
    @ObservedObject var crawl: CrawlCoordinator
    let response: HTTPResponseSummary
    /// Opens the crawl sheet for the page on show, captured as its seed.
    let proposeCrawl: () -> Void

    @EnvironmentObject private var settings: AppSettings
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.appThemeID) private var appThemeID
    /// The size of this tab, read only to choose between the side list and the menu.
    @State private var size = CGSize.zero

    var body: some View {
        let theme = Theme.current(for: colorScheme, themeID: appThemeID)
        // One scroll view at every height, so crossing the minimum re-creates
        // nothing. Its content is exactly its own height until the tab is
        // shorter than the least it is drawn at (Phase 8); only then is there
        // anything to scroll, and the footer is a scroll away. Nothing here
        // sets scrolling or indicators: those reach every list inside
        // (review C1), and the lists must scroll as before.
        ScrollView(.vertical) {
            tabContent(theme: theme)
                .frame(maxWidth: .infinity)
                .frame(height: PanelFit.extractionScrolls(height: Double(size.height))
                       ? CGFloat(PanelFit.extractionMinimumHeight) : size.height, alignment: .topLeading)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .onGeometryChange(for: CGSize.self) { $0.size } action: { size = $0 }
        .onAppear { extraction.ensureExtracted() }
        // A new response while this tab is open — a link fetched from a row.
        .onChange(of: extraction.isIdle) { _, idle in
            if idle { extraction.ensureExtracted() }
        }
        // Download and crawl questions are on the pane (`webStudioPaneSheets`),
        // so they survive leaving this tab.
        .sheet(item: $extraction.askProposal) { proposal in
            AskAssistantSheet(extraction: extraction, proposal: proposal)
        }
    }

    @ViewBuilder
    private func tabContent(theme: Theme) -> some View {
        VStack(spacing: 0) {
            switch extraction.phase {
            case .idle, .working:
                if let notice = extraction.cancelledNotice { noticeRow(notice, theme: theme) }
                HStack(spacing: 6) {
                    ProgressView().controlSize(.small)
                    Text("Reading the response…")
                        .font(.system(size: 12))
                        .foregroundStyle(theme.textSecondary)
                }
                .padding(10)
                .frame(maxWidth: .infinity, alignment: .leading)
            case .ready(let result):
                // A short tab gives the section menu no row of its own: it joins
                // the header's (Phase 8, A43), so the list keeps rows and its footer.
                // Not measured yet (the first frame) counts as tall (review L2).
                let menuInHeader = size != .zero
                    && !PanelFit.extractionSidebar(width: size.width, height: size.height)
                    && !PanelFit.extractionMenuRow(height: size.height)
                header(result, menuInHeader: menuInHeader, theme: theme)
                if let notice = extraction.cancelledNotice { noticeRow(notice, theme: theme) }
                navigation(result, menuInHeader: menuInHeader, theme: theme)
            }
        }
    }

    // MARK: Header and navigation

    /// The kind, its size and the two sheet-opening actions (item 03). The size
    /// goes first, then the pair moves down together, then stacks; no label is
    /// ever cut. With `menuInHeader` the section menu leads the row, and the
    /// kind and size give way to it first.
    private func header(_ result: ResponseExtraction, menuInHeader: Bool, theme: Theme) -> some View {
        // The section menu is built once, ahead of the choices, so a short tab
        // has one menu, not one in each candidate layout (review L1).
        HStack(alignment: .top, spacing: PanelMetrics.compact) {
            if menuInHeader { sectionMenu(result, theme: theme) }
            ViewThatFits(in: .horizontal) {
                HStack(spacing: PanelMetrics.compact) {
                    kind(result, theme: theme)
                    size(result, theme: theme)
                    Spacer(minLength: 0)
                    pageActions(result, stacked: false)
                }
                HStack(spacing: PanelMetrics.compact) {
                    if !menuInHeader { kind(result, theme: theme) }
                    Spacer(minLength: 0)
                    pageActions(result, stacked: false)
                }
                VStack(alignment: .leading, spacing: PanelMetrics.iconGap) {
                    HStack(spacing: PanelMetrics.compact) {
                        kind(result, theme: theme)
                        size(result, theme: theme)
                    }
                    pageActions(result, stacked: false)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                VStack(alignment: .leading, spacing: PanelMetrics.iconGap) {
                    if !menuInHeader { kind(result, theme: theme) }
                    pageActions(result, stacked: true)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .padding(.horizontal, PanelMetrics.inset)
        .padding(.top, PanelMetrics.compact)
        .padding(.bottom, 2)
    }

    private func kind(_ result: ResponseExtraction, theme: Theme) -> some View {
        Text(result.kindLabel)
            .font(.system(size: 12, weight: .semibold))
            .foregroundStyle(theme.textPrimary)
            .lineLimit(1)
            .fixedSize()
    }

    private func size(_ result: ResponseExtraction, theme: Theme) -> some View {
        Text(ByteCountFormatter.string(fromByteCount: Int64(result.byteCount), countStyle: .file))
            .font(.system(size: 11, design: .monospaced))
            .foregroundStyle(theme.textSecondary)
            .lineLimit(1)
            .fixedSize()
    }

    // A crawl is a thing to ask for, in its own words, not a side effect of
    // looking at a list: each of these opens a sheet that says what it will do.
    @ViewBuilder
    private func pageActions(_ result: ResponseExtraction, stacked: Bool) -> some View {
        if result.page != nil {
            let layout = stacked ? AnyLayout(VStackLayout(alignment: .leading, spacing: PanelMetrics.iconGap))
                : AnyLayout(HStackLayout(spacing: PanelMetrics.compact))
            layout {
                Button {
                    extraction.proposeAsk()
                } label: {
                    Label("AI Extraction…", systemImage: "sparkles")
                }
                .disabled(extraction.assistant.phase == .asking)
                .help("AI Extraction: ask the AI assistant to pull something out of this page's text, after showing you what would be sent and where")
                Button {
                    proposeCrawl()
                } label: {
                    Label("Crawl…", systemImage: "arrow.triangle.branch")
                }
                .disabled(crawl.isActive)
                .help(crawl.isActive
                      ? "A crawl is running: see Site Explorer › Crawl. Stop it there to start another."
                      : "Follow this page's links to the other pages of the site, a few at a time, after showing you what it will do. The crawl is shown in Site Explorer › Crawl.")
            }
            .buttonStyle(PanelActionStyle(height: PanelMetrics.iconTarget, horizontalPadding: 8, fontSize: 11))
            .fixedSize()
        }
    }

    /// Grouped sections: a list beside the section when there is room, one menu
    /// above it when there is not. Either way the same model and the same
    /// `select(_:)`: nothing is read again or requested by moving between them.
    @ViewBuilder
    private func navigation(_ result: ResponseExtraction, menuInHeader: Bool, theme: Theme) -> some View {
        let groups = extraction.navGroups(for: result)
        let hasOverview = extraction.chips(for: result).contains { $0.section == .overview }
        let sidebar = PanelFit.extractionSidebar(width: size.width, height: size.height)
        // One tree for both layouts: the section keeps its place when the pane is
        // resized across the breakpoint, so nothing in it is re-created (and
        // nothing that runs on appear runs again).
        VStack(spacing: 0) {
            if !sidebar && !menuInHeader {
                HStack {
                    sectionMenu(result, theme: theme)
                    Spacer(minLength: 0)
                }
                .padding(.horizontal, PanelMetrics.inset)
                .padding(.vertical, 4)
                FadedDivider()
            } else if menuInHeader {
                FadedDivider()
            }
            HStack(spacing: 0) {
                if sidebar {
                    ExtractionNavigator(extraction: extraction, groups: groups, hasOverview: hasOverview, theme: theme, layout: .sidebar)
                    Divider()
                }
                sectionBody(result, theme: theme)
            }
        }
        // An answer or a crawl that was cleared leaves nothing to show: pick a valid section.
        .onChange(of: groups.flatMap { $0.entries.map(\.id) }) { _, _ in extraction.ensureValidSelection() }
    }

    private func sectionMenu(_ result: ResponseExtraction, theme: Theme) -> some View {
        ExtractionNavigator(extraction: extraction, groups: extraction.navGroups(for: result),
                            hasOverview: extraction.chips(for: result).contains { $0.section == .overview },
                            theme: theme, layout: .menu)
    }

    private func noticeRow(_ text: String, theme: Theme) -> some View {
        Label(text, systemImage: "info.circle")
            .font(.system(size: 11))
            .foregroundStyle(theme.textSecondary)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, PanelMetrics.inset)
            .padding(.vertical, 4)
            .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: Body of a section

    @ViewBuilder
    private func sectionBody(_ result: ResponseExtraction, theme: Theme) -> some View {
        switch extraction.section {
        case .overview:
            ExtractOverview(extraction: extraction, result: result, theme: theme)
        case .text:
            ExtractText(extraction: extraction, result: result, theme: theme)
        case .query:
            ExtractQuery(extraction: extraction, theme: theme)
        case .ask:
            AskResultView(extraction: extraction, assistant: extraction.assistant, theme: theme)
        case .tables:
            if let page = result.page, !page.tables.isEmpty {
                VStack(spacing: 0) {
                    if page.tables.count > 1 {
                        HStack {
                            Picker("Table", selection: $extraction.tableIndex) {
                                ForEach(Array(page.tables.enumerated()), id: \.offset) { index, table in
                                    Text("\(index + 1). \(table.caption ?? "\(table.table.columns.count) columns") — \(table.table.rows.count) rows").tag(index)
                                }
                            }
                            .labelsHidden()
                            .fixedSize()
                            Spacer()
                        }
                        .padding(.horizontal, PanelMetrics.inset)
                        .padding(.vertical, 4)
                    }
                    if let table = extraction.table(for: .tables, in: result) {
                        ExtractResults(extraction: extraction, table: table, section: .tables, theme: theme)
                            .id(extraction.tableIndex)
                    }
                }
            }
        case .structured:
            VStack(spacing: 0) {
                if let table = extraction.table(for: .structured, in: result) {
                    ExtractResults(extraction: extraction, table: table, section: .structured, theme: theme)
                }
                if let page = result.page, !page.structuredJSON.isEmpty {
                    FadedDivider()
                    DisclosureGroup("JSON-LD (\(page.structuredJSON.count))") {
                        ScrollView {
                            VStack(alignment: .leading, spacing: 8) {
                                ForEach(Array(page.structuredJSON.enumerated()), id: \.offset) { _, json in
                                    Text(json)
                                        .font(.system(size: 11, design: .monospaced))
                                        .foregroundStyle(theme.textPrimary)
                                        .textSelection(.enabled)
                                        .frame(maxWidth: .infinity, alignment: .leading)
                                }
                            }
                            .padding(8)
                        }
                        .frame(maxHeight: 220)
                    }
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(theme.textSecondary)
                    .padding(.horizontal, PanelMetrics.inset)
                    .padding(.vertical, 6)
                }
            }
        default:
            if let table = extraction.table(for: extraction.section, in: result) {
                ExtractResults(extraction: extraction, table: table, section: extraction.section, theme: theme)
                    .id(extraction.section.id)
            } else {
                Text("Nothing here.")
                    .font(.system(size: 12))
                    .foregroundStyle(theme.textSecondary)
                    .padding(10)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }
}

// MARK: Overview

/// What the page says about itself, and a way into each list.
private struct ExtractOverview: View {
    @ObservedObject var extraction: PageExtractionModel
    let result: ResponseExtraction
    let theme: Theme

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 10) {
                if let note = result.note {
                    Label(note, systemImage: "info.circle")
                        .font(.system(size: 12))
                        .foregroundStyle(theme.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                if let page = result.page {
                    if let title = page.title { fact("Title", title) }
                    if let summary = page.summary { fact("Description", summary) }
                    if let site = page.siteName { fact("Site", site) }
                    if let author = page.author { fact("Author", author) }
                    if let published = page.published { fact("Published", published) }
                    if let language = page.language { fact("Language", language) }
                    if let charset = page.charset { fact("Encoding", charset) }
                    if let canonical = page.canonicalURL { fact("Canonical", canonical, address: true) }
                    if let image = page.previewImage { fact("Preview image", image, address: true) }
                    ForEach(page.feeds.rows) { row in
                        fact("Feed", row.cells[0].isEmpty ? row.cells[1] : "\(row.cells[0]) — \(row.cells[1])", address: false, url: row.cells[1])
                    }
                    ForEach(footnotes(for: page), id: \.self) { line in
                        Text(line)
                            .font(.system(size: 11))
                            .foregroundStyle(theme.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                } else {
                    Text("Pick a list from the section list, or ask a question in Query.")
                        .font(.system(size: 12))
                        .foregroundStyle(theme.textSecondary)
                }
            }
            .padding(10)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func footnotes(for page: ExtractedPage) -> [String] {
        var lines: [String] = []
        if page.anchorCount > 0 { lines.append("\(page.anchorCount) links to places further down this page are not listed.") }
        if page.inlineDataCount > 0 { lines.append("\(page.inlineDataCount) images written into the markup (data: addresses) are not listed.") }
        lines.append("Read from the response above — nothing was requested. Scripts that draw the page are not run, so what they add is not here.")
        return lines
    }

    private func fact(_ name: String, _ value: String, address: Bool = false, url: String? = nil) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(name)
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(theme.textSecondary)
                .frame(width: 84, alignment: .trailing)
            Text(value)
                .font(.system(size: 12, design: address ? .monospaced : .default))
                .foregroundStyle(theme.textPrimary)
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)
                .fixedSize(horizontal: false, vertical: true)
            if address || url != nil {
                Button { extraction.copy(url ?? value) } label: { Image(systemName: "doc.on.doc") }
                    .buttonStyle(.plain)
                    .foregroundStyle(theme.textSecondary)
                    .help("Copy the address")
            }
        }
    }
}

// MARK: Text

/// The reading part of the page, plain or as Markdown.
private struct ExtractText: View {
    @ObservedObject var extraction: PageExtractionModel
    let result: ResponseExtraction
    let theme: Theme
    @State private var copied = false

    var body: some View {
        let page = result.page
        let text = extraction.textMode == .reading ? (page?.text ?? "") : (page?.markdown ?? "")
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                PanelChoice(title: "Format", options: PageExtractionModel.TextMode.allCases.map {
                    PanelChoiceOption(value: $0, label: $0.rawValue)
                }, selection: $extraction.textMode)
                Spacer(minLength: 0)
                if !text.isEmpty {
                    ViewThatFits(in: .horizontal) {
                        HStack(spacing: PanelMetrics.compact) {
                            if let source = page?.textSource {
                                Text("from <\(source)>").font(.system(size: 11, design: .monospaced))
                            }
                            Text("\(text.count) characters")
                        }
                        .fixedSize()
                        Text("\(text.count) characters").fixedSize()
                        Color.clear.frame(width: 0, height: 0)
                    }
                    .font(.system(size: 11))
                    .foregroundStyle(theme.textSecondary)
                    Button(copied ? "Copied" : "Copy") {
                        extraction.copy(text)
                        copied = true
                        DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) { copied = false }
                    }
                    .buttonStyle(PanelActionStyle(height: PanelMetrics.iconTarget, horizontalPadding: 6, fontSize: 11))
                    .fixedSize()
                    Button("Save…") {
                        let ext = extraction.textMode == .reading ? "txt" : "md"
                        extraction.saveText(text, suggestedName: extraction.exportName(section: .text, ext: ext))
                    }
                    .buttonStyle(PanelActionStyle(height: PanelMetrics.iconTarget, horizontalPadding: 6, fontSize: 11))
                    .fixedSize()
                }
            }
            .padding(.horizontal, PanelMetrics.inset)
            .padding(.vertical, 6)
            FadedDivider()
            if text.isEmpty {
                Text("No reading in this page. If it is drawn by scripts, the words are not in what the server sent — and this reads only that.")
                    .font(.system(size: 12))
                    .foregroundStyle(theme.textSecondary)
                    .padding(10)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Spacer(minLength: 0)
            } else {
                ScrollView {
                    Text(text)
                        .font(.system(size: 12, design: extraction.textMode == .markdown ? .monospaced : .default))
                        .foregroundStyle(theme.textPrimary)
                        .lineSpacing(2)
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(10)
                }
            }
        }
    }
}
