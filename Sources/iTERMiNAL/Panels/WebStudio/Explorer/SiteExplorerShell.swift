import SwiftUI

/// Site Explorer (Phase 7): the Console — the command line it always was — the
/// pane's one Crawl, and the Site Map (O3), one page at a time, chosen above them.
///
/// Showing any of them starts nothing. The Console's commands, history, completion
/// and quick reference are `SiteExplorerView`'s, unchanged. The Crawl page shows
/// what the crawl is of and does; it is never "about this response".
struct SiteExplorerShell: View {
    @ObservedObject var pane: HTTPClientModel
    @ObservedObject private var crawl: CrawlCoordinator
    @ObservedObject private var extraction: PageExtractionModel
    @ObservedObject private var explorer: SiteExplorerModel

    @EnvironmentObject private var settings: AppSettings
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.appThemeID) private var appThemeID

    init(pane: HTTPClientModel) {
        self.pane = pane
        crawl = pane.crawl
        extraction = pane.extraction
        explorer = pane.explorer
    }

    var body: some View {
        let theme = Theme.current(for: colorScheme, themeID: appThemeID)
        VStack(spacing: 0) {
            HStack(spacing: PanelMetrics.compact) {
                Picker("Site Explorer page", selection: Binding(
                    get: { pane.explorerDestination },
                    set: { pane.show(.siteExplorer($0)) }
                )) {
                    ForEach(ExplorerDestination.allCases, id: \.self) { page in
                        Text(page.title).tag(page)
                    }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .fixedSize()
                .accessibilityLabel("Site Explorer page")
                if crawl.isActive, pane.explorerDestination != .crawl {
                    // A crawl goes on while the Console is shown; say so.
                    ProgressView().controlSize(.small)
                        .accessibilityLabel("A crawl is running")
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, PanelMetrics.inset)
            .padding(.vertical, 6)
            FadedDivider()
            switch pane.explorerDestination {
            case .console:
                SiteExplorerView(explorer: explorer)
            case .crawl:
                crawlPage(theme: theme)
            case .siteMap:
                SiteMapView(explorer: explorer, showConsole: { pane.show(.siteExplorer(.console)) })
            }
        }
        .background(theme.background)
    }

    // MARK: Crawl

    @ViewBuilder
    private func crawlPage(theme: Theme) -> some View {
        VStack(spacing: 0) {
            if let notice = crawl.notice {
                HStack(spacing: 0) {
                    Self.noteRow(notice, systemImage: "info.circle", theme: theme)
                    Button { crawl.dismissNotice() } label: { Image(systemName: "xmark") }
                        .buttonStyle(PanelIconStyle(isActive: false))
                        .help("Dismiss")
                        .accessibilityLabel("Dismiss notice")
                        .padding(.trailing, PanelMetrics.inset)
                }
            }
            if let seed = crawl.seed, let console = explorer.origin, console.host != seed.host.lowercased() {
                Self.noteRow(
                    "The Console is on \(console.host). This crawl is of \(seed.host); it changes only with New Crawl… or Clear.",
                    systemImage: "arrow.triangle.branch", theme: theme
                )
            }
            if crawl.hasCrawl {
                CrawlView(
                    crawl: crawl, crawler: crawl.crawler, extraction: extraction,
                    newCrawlFrom: pane.crawlSeedAddress,
                    newCrawl: { pane.proposeCrawl(settings: settings) },
                    theme: theme
                )
            } else {
                emptyCrawl(theme: theme)
            }
        }
        // To offer a crawl from the page on show, its response must have been read
        // into a page. That is the same local reading Extract does when it is shown:
        // it parses what is in hand and requests nothing (review M2).
        .onAppear { extraction.ensureExtracted() }
        .onChange(of: extraction.isIdle) { _, idle in
            if idle { extraction.ensureExtracted() }
        }
    }

    /// Nothing crawled yet. Says how to begin; fetches nothing because it was opened.
    private func emptyCrawl(theme: Theme) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(crawl.proposal == nil ? "No crawl yet" : "Waiting for you to confirm the crawl of \(crawl.proposal?.host ?? "")")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(theme.textPrimary)
            Text("A crawl follows a web page's own links to the rest of its site, one page at a time, after a sheet shows how far and how fast it will go. Fetch a web page in Requests, then choose Crawl… in its Extract tab, or Crawl from This Page… here.")
                .font(.system(size: 12))
                .foregroundStyle(theme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
            if let address = pane.crawlSeedAddress, crawl.proposal == nil {
                Button("Crawl from This Page…") { pane.proposeCrawl(settings: settings) }
                    .buttonStyle(PanelActionStyle(height: PanelMetrics.iconTarget, horizontalPadding: 8, fontSize: 11))
                    .fixedSize()
                    .help("Crawl from \(address), after showing you what it will do")
                Text(address)
                    .font(.system(size: 11, design: .monospaced))
                    .foregroundStyle(theme.textSecondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
            Spacer(minLength: 0)
        }
        .padding(PanelMetrics.inset)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    static func noteRow(_ text: String, systemImage: String, theme: Theme) -> some View {
        Label(text, systemImage: systemImage)
            .font(.system(size: 11))
            .foregroundStyle(theme.textSecondary)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, PanelMetrics.inset)
            .padding(.vertical, 4)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// The confirmation sheets of a pane's crawl and downloads, on the pane itself
/// (Phase 7): a question asked from Extract or Site Explorer › Crawl survives
/// moving between them, and a Download… from a crawl's list is asked even
/// though Extract is not on screen.
struct WebStudioPaneSheets: ViewModifier {
    @ObservedObject var pane: HTTPClientModel
    @ObservedObject var crawl: CrawlCoordinator
    @ObservedObject var extraction: PageExtractionModel

    @EnvironmentObject private var settings: AppSettings

    func body(content: Content) -> some View {
        content
            .sheet(item: Binding(get: { crawl.proposal }, set: { _ in })) { proposal in
                CrawlConfirmSheet(crawl: crawl, proposal: proposal) { limits in
                    pane.confirmCrawl(proposal.id, limits: limits, settings: settings)
                }
            }
            .sheet(item: $extraction.pendingDownload) { pending in
                DownloadConfirmSheet(extraction: extraction, pending: pending)
            }
            .sheet(isPresented: $extraction.showingDownloadProgress) {
                DownloadProgressSheet(downloader: extraction.downloader, extraction: extraction)
            }
    }
}

extension View {
    func webStudioPaneSheets(_ pane: HTTPClientModel) -> some View {
        modifier(WebStudioPaneSheets(pane: pane, crawl: pane.crawl, extraction: pane.extraction))
    }
}
