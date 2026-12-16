import SwiftUI
import AppKit

/// Shown before a crawl asks anything of anyone: which site, how far, how
/// fast, and what the crawl will and will not do. Nothing is requested until
/// the person presses Start, and then only from the page this sheet was opened
/// on (`proposal.seed`), whatever the pane has received since. Presented by the
/// pane, so moving between Requests and Site Explorer does not close it.
struct CrawlConfirmSheet: View {
    @ObservedObject var crawl: CrawlCoordinator
    let proposal: CrawlProposal
    /// Starts the crawl with these limits; the pane then shows Site Explorer › Crawl.
    let start: (CrawlLimits) -> Void

    @EnvironmentObject private var settings: AppSettings
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.appThemeID) private var appThemeID
    @State private var pages: Int
    @State private var depth: Int
    @State private var delay: Double
    @State private var sectionOnly = false

    init(crawl: CrawlCoordinator, proposal: CrawlProposal, start: @escaping (CrawlLimits) -> Void) {
        self.crawl = crawl
        self.proposal = proposal
        self.start = start
        // A saved value that is not one the pickers offer is shown as the
        // nearest one that is, so the pickers never show nothing.
        func nearest<T: BinaryFloatingPoint>(_ choices: [T], to value: T) -> T {
            choices.min { abs($0 - value) < abs($1 - value) } ?? value
        }
        _pages = State(initialValue: CrawlLimits.pageChoices.min { abs($0 - proposal.limits.maxPages) < abs($1 - proposal.limits.maxPages) } ?? 25)
        _depth = State(initialValue: CrawlLimits.depthChoices.min { abs($0 - proposal.limits.maxDepth) < abs($1 - proposal.limits.maxDepth) } ?? 2)
        _delay = State(initialValue: nearest(CrawlLimits.delayChoices, to: proposal.limits.delay))
    }

    private var limits: CrawlLimits {
        CrawlLimits(maxPages: pages, maxDepth: depth, delay: delay, stayUnder: sectionOnly ? proposal.directory : nil)
    }

    var body: some View {
        let theme = Theme.current(for: colorScheme, themeID: appThemeID)
        VStack(alignment: .leading, spacing: 12) {
            Text("Crawl \(proposal.host)")
                .font(.headline)

            if let refusal = proposal.refusal {
                Text(refusal)
                    .font(.system(size: 12))
                    .foregroundStyle(theme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                VStack(alignment: .leading, spacing: 8) {
                    fact("From", proposal.startURL, monospaced: true, theme: theme)
                    fact("Stays on", "\(proposal.host) only. A link to another site, or to another subdomain such as www., is listed and not followed.", theme: theme)
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        label("Pages", theme: theme)
                        Picker("Pages", selection: $pages) {
                            ForEach(CrawlLimits.pageChoices, id: \.self) { Text("up to \($0)").tag($0) }
                        }
                        .labelsHidden()
                        .fixedSize()
                        Text("counting this one")
                            .font(.system(size: 11))
                            .foregroundStyle(theme.textSecondary)
                    }
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        label("Depth", theme: theme)
                        Picker("Depth", selection: $depth) {
                            ForEach(CrawlLimits.depthChoices, id: \.self) { value in
                                Text(value == 1 ? "1 — the pages this one links to" : "\(value) links from here").tag(value)
                            }
                        }
                        .labelsHidden()
                        .fixedSize()
                    }
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        label("Wait", theme: theme)
                        Picker("Wait", selection: $delay) {
                            ForEach(CrawlLimits.delayChoices, id: \.self) { value in
                                Text(Self.delayLabel(value)).tag(value)
                            }
                        }
                        .labelsHidden()
                        .fixedSize()
                        Text("between requests")
                            .font(.system(size: 11))
                            .foregroundStyle(theme.textSecondary)
                    }
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        label("Scope", theme: theme)
                        Toggle("Only pages under \(proposal.directory)", isOn: $sectionOnly)
                            .disabled(proposal.directory == "/")
                    }
                }

                if let replacing = proposal.replacing {
                    Text("Starting replaces the crawl of \(replacing.site) (\(replacing.pages) page\(replacing.pages == 1 ? "" : "s")). Its results are cleared.")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(theme.textPrimary)
                        .fixedSize(horizontal: false, vertical: true)
                }

                Text("\(proposal.candidates) link\(proposal.candidates == 1 ? "" : "s") on this page lead to pages on this site. At most \(pages) pages at one request every \(Self.delayLabel(delay)) is about \(Self.duration(Double(pages - 1) * delay)), plus the time the site takes to answer.")
                    .font(.system(size: 11))
                    .foregroundStyle(theme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)

                VStack(alignment: .leading, spacing: 4) {
                    bullet("The site's robots.txt is read first. Pages it asks crawlers to leave alone are listed and not fetched, and a Crawl-delay longer than the wait above is waited out.", theme: theme)
                    bullet("One page at a time. Only web pages: anything the server says is a picture, a file or a download is not taken, and no page is read past 2 MB.", theme: theme)
                    bullet("Only addresses the pages themselves link to. Nothing is guessed, and a link to another site is listed, not followed.", theme: theme)
                    bullet("Each request stands alone: no cookies, no login, nothing carried from one to the next. It says who is asking — iTERMiNAL, with this app's address.", theme: theme)
                }
            }

            HStack {
                Spacer()
                Button("Cancel") { crawl.cancel(proposal.id) }
                    .keyboardShortcut(.cancelAction)
                if proposal.refusal == nil {
                    Button(proposal.replacing == nil ? "Start Crawl" : "Replace and Start") { start(limits) }
                        .buttonStyle(.borderedProminent)
                        .keyboardShortcut(.defaultAction)
                }
            }
        }
        .padding(16)
        .frame(width: 500)
        .background(theme.background)
        .tint(settings.accentColor)
        // However it went away — Cancel, Esc, the pane closing — this question
        // is over. After Start it is already gone, so this does nothing.
        .onDisappear { crawl.cancel(proposal.id) }
    }

    private func label(_ text: String, theme: Theme) -> some View {
        Text(text)
            .font(.system(size: 11, weight: .medium))
            .foregroundStyle(theme.textSecondary)
            .frame(width: 56, alignment: .trailing)
    }

    private func fact(_ name: String, _ value: String, monospaced: Bool = false, theme: Theme) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            label(name, theme: theme)
            Text(value)
                .font(.system(size: monospaced ? 11 : 12, design: monospaced ? .monospaced : .default))
                .textSelection(.enabled)
                .lineLimit(2)
                .truncationMode(.middle)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func bullet(_ text: String, theme: Theme) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            Text("•").foregroundStyle(theme.textSecondary)
            Text(text)
                .fixedSize(horizontal: false, vertical: true)
        }
        .font(.system(size: 11))
        .foregroundStyle(theme.textSecondary)
    }

    static func delayLabel(_ seconds: Double) -> String {
        seconds < 1 ? "\(Int(seconds * 1_000)) ms" : "\(Int(seconds)) s"
    }

    private static func duration(_ seconds: Double) -> String {
        seconds < 90 ? "\(Int(seconds.rounded(.up))) seconds" : "\(Int((seconds / 60).rounded(.up))) minutes"
    }
}

/// What a crawl is doing and has found: what it is of, where it is, the lists,
/// and Stop, New Crawl… and Clear. Lives in Site Explorer › Crawl (Phase 7).
///
/// Row actions go through the pane's extraction model, as they always did, so
/// Fetch, Load, Open and Download still reach this pane's builder and browser;
/// what they fetch and where it lands go by the crawl's start page (A46).
struct CrawlView: View {
    @ObservedObject var crawl: CrawlCoordinator
    @ObservedObject var crawler: SiteCrawler
    @ObservedObject var extraction: PageExtractionModel
    /// Where a new crawl would start: the pane's current response, when it is a
    /// web page that has been read. Nil leaves New Crawl… disabled.
    let newCrawlFrom: String?
    let newCrawl: () -> Void
    let theme: Theme

    @EnvironmentObject private var settings: AppSettings

    var body: some View {
        VStack(spacing: 0) {
            status
            FadedDivider()
            listRow
            ExtractResults(
                extraction: extraction, table: crawler.table(for: crawler.list), section: crawler.list.section, theme: theme,
                noteOverride: note(for: crawler.list), pageURLOverride: crawl.seed?.pageURL,
                listFilter: $crawl.filter, listSelection: $crawl.selection
            )
            .id(crawler.list)
        }
    }

    /// What this crawl is of, in a line: never "this response" — it is of the
    /// page it started from, whatever the pane has fetched since.
    static func sourceLine(_ seed: CrawlSeed) -> String {
        "Crawl of \(seed.host) · from \(seed.pageURL)"
    }

    // MARK: Where it is

    private var status: some View {
        VStack(alignment: .leading, spacing: 4) {
            if let seed = crawl.seed {
                Text(Self.sourceLine(seed))
                    .font(.system(size: 11))
                    .foregroundStyle(theme.textSecondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .textSelection(.enabled)
            }
            HStack(spacing: 8) {
                switch crawler.phase {
                case .idle:
                    EmptyView()
                case .readingRobots:
                    ProgressView().controlSize(.small)
                    Text("Reading robots.txt of \(crawler.site)…")
                case .running:
                    ProgressView().controlSize(.small)
                    Text("Crawling \(crawler.site): \(crawler.results.fetchedCount) of up to \(crawler.limits.maxPages) pages, \(crawler.waiting) waiting")
                case .finished(let text):
                    Image(systemName: "checkmark.circle.fill").foregroundStyle(Color.ink(.good))
                    Text(text)
                case .stopped(let text):
                    Image(systemName: "stop.circle").foregroundStyle(theme.textSecondary)
                    Text(text)
                case .failed(let text):
                    Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(Color.ink(.caution))
                    Text(text)
                }
                Spacer(minLength: 6)
                if crawler.isActive {
                    Button("Stop") { crawl.stop() }
                        .buttonStyle(.plain)
                        .font(.system(size: 11, weight: .medium))
                } else {
                    Button("New Crawl…") { newCrawl() }
                        .buttonStyle(.plain)
                        .font(.system(size: 11, weight: .medium))
                        .disabled(newCrawlFrom == nil)
                        .help(newCrawlFrom.map { "Crawl again, from \($0) — after showing you what it will do and that it replaces these results" }
                              ?? "Fetch a web page in Requests to crawl from it")
                    Button("Clear") { crawl.clear() }
                        .buttonStyle(.plain)
                        .font(.system(size: 11, weight: .medium))
                }
            }
            .font(.system(size: 12))
            .foregroundStyle(theme.textPrimary)

            if crawler.isActive, let current = crawler.current {
                Text(current)
                    .font(.system(size: 10, design: .monospaced))
                    .foregroundStyle(theme.textSecondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
            if !crawler.robotsNote.isEmpty {
                Text(crawler.robotsNote)
                    .font(.system(size: 10))
                    .foregroundStyle(theme.textSecondary)
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: The lists

    /// What a list of the crawl says about itself; nil for the ones whose usual
    /// note is right.
    private func note(for list: CrawlList) -> String? {
        switch list {
        case .pages, .media:
            return nil
        case .links:
            return "Every link on the crawled pages, each once, with the first page it was found on and how often it came up. The ones that point to files can be saved, and are in Files too."
        case .images:
            return "Every image on the crawled pages, each once, with the first page it was found on."
        case .files:
            return "The files the crawled pages link to, each once, with the first page it was found on."
        }
    }

    private var listRow: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 5) {
                ForEach(CrawlList.allCases) { list in
                    let selected = crawler.list == list
                    Button {
                        guard crawler.list != list else { return }
                        crawler.list = list
                        crawl.selection = []
                        crawl.filter = ""
                    } label: {
                        HStack(spacing: 4) {
                            Text(list.rawValue)
                            Text("\(crawler.count(for: list))")
                                .foregroundStyle(theme.textSecondary)
                                .monospacedDigit()
                        }
                        .font(.system(size: 11, weight: selected ? .semibold : .regular))
                        .foregroundStyle(theme.textPrimary)
                        .padding(.horizontal, 9)
                        .padding(.vertical, 4)
                        .background(Capsule().fill(selected ? settings.accentColor.opacity(0.24) : theme.surface))
                    }
                    .buttonStyle(.plain)
                    // Selection is shown by fill and weight; VoiceOver hears it.
                    .accessibilityLabel("\(list.rawValue), \(crawler.count(for: list))")
                    .accessibilityAddTraits(selected ? .isSelected : [])
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
        }
    }
}
