import SwiftUI
import AppKit
import Combine
import UniformTypeIdentifiers

/// Which list the extract view is showing.
enum ExtractSection: Hashable, Identifiable {
    case overview, text, links, images, media, files, headings, tables, meta, structured, resources, forms
    /// One of the tables a data response (JSON, CSV, a feed) was laid out as.
    case records(Int)
    /// The addresses found in a response that is not a page.
    case addresses
    case query
    /// The pages a crawl came to, listed as the grid they are. Shown in Site
    /// Explorer › Crawl (Phase 7); its title names exported crawl lists.
    case crawledPages
    /// The assistant's answer about the page, with the table inside.
    case ask
    /// The rows of that answer, listed as the grid they are.
    case askAnswer

    var id: String {
        switch self {
        case .records(let index): return "records-\(index)"
        default: return "\(self)"
        }
    }

    var title: String {
        switch self {
        case .overview: return "Overview"
        case .text: return "Text"
        case .links: return "Links"
        case .images: return "Images"
        case .media: return "Video & audio"
        case .files: return "Files"
        case .headings: return "Headings"
        case .tables: return "Tables"
        case .meta: return "Meta"
        case .structured: return "Structured data"
        case .resources: return "Scripts & styles"
        case .forms: return "Forms"
        case .records: return "Records"
        case .addresses: return "Addresses"
        case .query: return "Query"
        case .crawledPages: return "Crawled pages"
        case .ask, .askAnswer: return "Answer"
        }
    }

    /// Whether its rows are best shown as a list of addresses rather than a grid.
    var isAddressList: Bool {
        switch self {
        case .links, .images, .media, .files, .resources, .addresses: return true
        default: return false
        }
    }
}

/// A batch waiting for a yes.
struct PendingDownload: Identifiable {
    let id = UUID()
    var plan: DownloadPlan
    var baseFolder: URL
    var title: String
    /// The folder the files will actually go in.
    var destination: URL
    /// The page that named the files: the response for Extract's lists, the
    /// crawl's start page for a crawl's (A46). Referer, folder and the rule for
    /// what may be fetched all go by it.
    var pageURL: String
}

/// What the Extract tab knows: the response read into lists, which list is
/// showing, what is selected, the query box, and downloads.
///
/// Like `HTTPClientModel`, deliberately not `@MainActor`: it is held by a model
/// that nonisolated code reads. Everything that changes what a view shows is
/// done on the main thread.
final class PageExtractionModel: ObservableObject {
    enum Phase {
        case idle
        case working
        case ready(ResponseExtraction)
    }

    enum TextMode: String, CaseIterable, Identifiable {
        case reading = "Text"
        case markdown = "Markdown"
        var id: String { rawValue }
    }

    enum OutputChoice: String, CaseIterable, Identifiable {
        case text = "Text"
        case html = "HTML"
        case attribute = "Attribute"
        var id: String { rawValue }
    }

    @Published private(set) var phase: Phase = .idle
    @Published var section: ExtractSection = .overview
    @Published var filter = ""
    /// Ids of the selected rows of the list on screen.
    @Published var selection: Set<Int> = []
    @Published var tableIndex = 0
    @Published var textMode: TextMode = .reading

    // The query box.
    @Published var queryLanguage: QueryLanguage = .css
    @Published var queryText = ""
    @Published var queryOutput: OutputChoice = .text
    @Published var queryAttribute = "href"
    @Published var queryIgnoreCase = true
    @Published private(set) var queryResult: QueryOutcome?
    @Published private(set) var queryError: String?
    @Published private(set) var isQuerying = false

    // Downloads.
    @Published var pendingDownload: PendingDownload?
    @Published var showingDownloadProgress = false
    let downloader = AssetDownloader()

    /// Small pictures for the Images list, when the person has turned them on.
    let previews = ImagePreviewLoader()

    // Asking the assistant about the page.
    let assistant = PageAssistant()
    @Published var askProposal: AskProposal?
    /// Where the assistant for a workspace comes from: the same provider the
    /// sheet names. Fixed when the model is made (review R3 F2), so nothing can
    /// point a model that exists at another service; tests pass one whose
    /// traffic they can count.
    let assistantService: @MainActor (UUID?) -> OpenAICompatibleAssistant
    /// Why a confirmation sheet went away on its own; cleared by the next section pick or proposal.
    @Published private(set) var cancelledNotice: String?
    private var assistantWatch: AnyCancellable?

    init(assistantService: @escaping @MainActor (UUID?) -> OpenAICompatibleAssistant = {
        AssistantServiceProvider.service(for: $0)
    }) {
        self.assistantService = assistantService
        // The crawl is not here: it is the pane's (`CrawlCoordinator`, Phase 7).
        assistantWatch = assistant.objectWillChange.sink { [weak self] _ in self?.objectWillChange.send() }
    }

    /// Set by the model that owns this one: open an address in the app's own
    /// browser panel, and put one in the request builder (and send it).
    var openInBrowser: ((String) -> Void)?
    var loadRequest: ((String, Bool) -> Void)?

    private var response: HTTPResponseSummary?
    private var document: QueryDocument?
    private var generation = 0

    var isIdle: Bool {
        if case .idle = phase { return true }
        return false
    }

    var extraction: ResponseExtraction? {
        if case .ready(let value) = phase { return value }
        return nil
    }

    var pageURL: String { response?.finalURL ?? "" }

    /// The response these lists are of, for a crawl's seed: the page read here
    /// and the response it came from always go together.
    var attachedResponse: HTTPResponseSummary? { response }

    // MARK: Reading a response

    /// A new response is in hand. The reading is done when someone looks.
    /// `alsoCancelled` names questions the pane dropped for the same reason (the
    /// crawl's), so one notice and one announcement say everything that went.
    func attach(_ response: HTTPResponseSummary, alsoCancelled: [String] = []) {
        self.response = response
        document = nil
        generation += 1
        phase = .idle
        previews.reset()
        // A crawl is not reset here: it is of its own seed, not of whatever
        // response came last (A10). Its open question is dropped by the pane.
        // An answer is about the page it was asked of.
        assistant.reset()
        // A request or download waiting for a yes was about the previous
        // response: a yes must never send or fetch for a page that is not the one
        // that was shown (D54; the crawl's part is `CrawlCoordinator.responseArrived`).
        if !cancelWaiting(because: "The response changed", alsoCancelled: alsoCancelled) {
            cancelledNotice = nil
        }
        selection = []
        filter = ""
        tableIndex = 0
        queryResult = nil
        queryError = nil
    }

    /// Drops a waiting AI Extraction request and download confirmation (and
    /// whatever else the caller dropped, `alsoCancelled`) for `reason`, saying
    /// so once, also to VoiceOver. Returns whether anything was dropped; when
    /// nothing was, the notice already shown is left alone.
    @discardableResult
    func cancelWaiting(because reason: String, alsoCancelled: [String] = []) -> Bool {
        var cancelled: [String] = alsoCancelled
        if askProposal != nil { cancelled.append("the AI Extraction request was cancelled and nothing was sent") }
        if pendingDownload != nil { cancelled.append("the download was cancelled and nothing was fetched") }
        askProposal = nil
        pendingDownload = nil
        guard !cancelled.isEmpty else { return false }
        let text = reason + ", so " + cancelled.joined(separator: "; ") + "."
        cancelledNotice = text
        AccessibilityNotification.Announcement(text).post()
        return true
    }

    func ensureExtracted() {
        guard case .idle = phase, let response else { return }
        phase = .working
        generation += 1
        let mine = generation
        let contentType = response.headers.first { $0.name.lowercased() == "content-type" }?.value
        Task.detached(priority: .userInitiated) { [weak self] in
            let kind = HTTPResponseFormatter.classify(contentTypeHeader: contentType, sampleBytes: response.body.prefix(256))
            let document = QueryDocument(body: response.body, contentType: contentType, url: response.finalURL)
            let result = ResponseExtractor.extract(body: response.body, contentType: contentType, url: response.finalURL, kind: kind)
            // A `let` for the hop to the main thread: a weak capture is a `var`,
            // and a closure that runs concurrently may not read one.
            guard let model = self else { return }
            await MainActor.run {
                guard model.generation == mine else { return }
                model.document = document
                model.phase = .ready(result)
                model.section = Self.firstSection(for: result)
                model.ensureValidSelection()
                if let language = result.languages.first { model.queryLanguage = language }
            }
        }
    }

    private static func firstSection(for result: ResponseExtraction) -> ExtractSection {
        if result.page != nil { return .overview }
        if !result.tables.isEmpty { return .records(0) }
        if !result.links.isEmpty { return .addresses }
        return result.languages.isEmpty ? .overview : .query
    }

    // MARK: Sections

    struct Chip: Identifiable {
        let section: ExtractSection
        let title: String
        let count: Int?
        var id: String { section.id }
    }

    func chips(for result: ResponseExtraction) -> [Chip] {
        var chips: [Chip] = []
        if let page = result.page {
            chips.append(Chip(section: .overview, title: "Overview", count: nil))
            chips.append(Chip(section: .text, title: "Text", count: nil))
            let lists: [(ExtractSection, Int)] = [
                (.links, page.links.rows.count), (.images, page.images.rows.count), (.media, page.media.rows.count),
                (.files, page.files.rows.count), (.headings, page.headings.rows.count), (.tables, page.tables.count),
                (.structured, page.structured.rows.count), (.meta, page.meta.rows.count),
                (.resources, page.resources.rows.count), (.forms, page.forms.rows.count),
            ]
            for (section, count) in lists where count > 0 {
                chips.append(Chip(section: section, title: section.title, count: count))
            }
        } else {
            for (index, table) in result.tables.enumerated() {
                let name = table.caption ?? "Records"
                chips.append(Chip(section: .records(index), title: name, count: table.table.rows.count))
            }
            if !result.links.isEmpty { chips.append(Chip(section: .addresses, title: "Addresses", count: result.links.rows.count)) }
        }
        if !result.languages.isEmpty { chips.append(Chip(section: .query, title: "Query", count: nil)) }
        if !assistant.isIdle { chips.append(Chip(section: .ask, title: "Answer", count: assistant.table?.rows.count)) }
        return chips
    }

    /// The three groups of the navigator (spec §2.1). Overview is a shortcut above them.
    enum ExtractGroup: String, CaseIterable, Identifiable {
        case content = "Content"
        case resources = "Resources"
        case analysis = "Analysis"
        var id: String { rawValue }
    }

    static func group(of section: ExtractSection) -> ExtractGroup? {
        switch section {
        case .overview: return nil
        case .text, .headings, .tables, .meta, .structured, .forms, .records: return .content
        case .links, .images, .media, .files, .resources, .addresses: return .resources
        case .query, .crawledPages, .ask, .askAnswer: return .analysis
        }
    }

    /// Names for the navigator only. `ExtractSection.title` is unchanged: it is
    /// part of suggested export filenames (D60).
    static func navigationTitle(for section: ExtractSection, fallback: String) -> String {
        switch section {
        case .text: return "Readable Text"
        case .meta: return "Metadata"
        case .structured: return "Structured Data"
        case .resources: return "Scripts & Styles"
        case .media: return "Media"
        case .ask, .askAnswer: return "AI Results"
        default: return fallback
        }
    }

    /// The applicable entries of `chips(for:)`, grouped. Same availability and
    /// counts, no second source of truth; empty groups are left out.
    func navGroups(for result: ResponseExtraction) -> [(group: ExtractGroup, entries: [Chip])] {
        let all = chips(for: result).map {
            Chip(section: $0.section, title: Self.navigationTitle(for: $0.section, fallback: $0.title), count: $0.count)
        }
        return ExtractGroup.allCases.compactMap { group in
            let entries = all.filter { Self.group(of: $0.section) == group }
            return entries.isEmpty ? nil : (group, entries)
        }
    }

    /// If the selected section is not one this response offers (a new response, a
    /// cleared answer), go to the first valid one. Reads state only: no work starts.
    func ensureValidSelection() {
        guard let result = extraction else { return }
        let offered = chips(for: result).map(\.section)
        guard !offered.contains(section) else { return }
        select(offered.contains(.overview) ? .overview : (offered.first ?? Self.firstSection(for: result)))
    }

    /// The table behind a list section, if it has one.
    func table(for section: ExtractSection, in result: ResponseExtraction) -> ResultTable? {
        if let page = result.page {
            switch section {
            case .links: return page.links
            case .images: return page.images
            case .media: return page.media
            case .files: return page.files
            case .headings: return page.headings
            case .meta: return page.meta
            case .structured: return page.structured
            case .resources: return page.resources
            case .forms: return page.forms
            case .tables:
                guard !page.tables.isEmpty else { return nil }
                return page.tables[min(tableIndex, page.tables.count - 1)].table
            default: return nil
            }
        }
        switch section {
        case .records(let index): return result.tables.indices.contains(index) ? result.tables[index].table : nil
        case .addresses: return result.links
        default: return nil
        }
    }

    func select(_ section: ExtractSection) {
        cancelledNotice = nil
        guard self.section != section else { return }
        self.section = section
        selection = []
        filter = ""
        tableIndex = 0
    }

    // MARK: Row actions

    func copy(_ text: String) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
    }

    func open(_ address: String) {
        openInBrowser?(address)
    }

    /// Puts an address in the request builder; `send` also sends it. The one
    /// way from a list of a page's links to the next page — a click each.
    func request(_ address: String, send: Bool) {
        loadRequest?(address, send)
    }

    // MARK: Taking lists out

    /// A suggested name for a file made from this list: `host-links.csv`. A
    /// crawl's list passes its start page, so it is named after the crawled site.
    func exportName(section: ExtractSection, ext: String, pageURL page: String? = nil) -> String {
        let host = URL(string: page ?? pageURL)?.host ?? "response"
        let stem = AssetNaming.sanitize("\(host)-\(section.title.lowercased().replacingOccurrences(of: " ", with: "-"))")
        return stem.isEmpty ? "export.\(ext)" : "\(stem).\(ext)"
    }

    func copyRows(_ rows: [ResultTable.Row], columns: [String], as format: ResultExport.Format) {
        copy(ResultExport.render(rows, columns: columns, as: format))
    }

    func saveRows(_ rows: [ResultTable.Row], columns: [String], as format: ResultExport.Format, section: ExtractSection,
                  pageURL page: String? = nil) {
        saveText(
            ResultExport.render(rows, columns: columns, as: format),
            suggestedName: exportName(section: section, ext: format.fileExtension, pageURL: page)
        )
    }

    /// Asks where, and writes `text` there.
    func saveText(_ text: String, suggestedName: String) {
        let panel = NSSavePanel()
        panel.nameFieldStringValue = suggestedName
        if let type = UTType(filenameExtension: (suggestedName as NSString).pathExtension) { panel.allowedContentTypes = [type] }
        panel.canCreateDirectories = true
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            try text.write(to: url, atomically: true, encoding: .utf8)
        } catch {
            Self.presentSaveFailure(error, file: url)
        }
    }

    /// Says so when a save did not happen. One that quietly does nothing looks
    /// like one that worked, and the list or page it was of is still on screen.
    private static func presentSaveFailure(_ error: Error, file: URL) {
        let alert = NSAlert()
        alert.messageText = "\u{201C}\(file.lastPathComponent)\u{201D} could not be saved"
        alert.informativeText = error.localizedDescription
        alert.alertStyle = .warning
        alert.runModal()
    }

    // MARK: Query

    var queryOutputValue: QueryOutput {
        switch queryOutput {
        case .text: return .text
        case .html: return .html
        case .attribute:
            let name = queryAttribute.trimmingCharacters(in: .whitespaces).lowercased()
            return .attribute(name.isEmpty ? "href" : name)
        }
    }

    func runQuery() {
        guard let document, !isQuerying else { return }
        let language = queryLanguage
        let text = queryText
        let output = queryOutputValue
        let ignoreCase = queryIgnoreCase
        isQuerying = true
        queryError = nil
        selection = []
        let mine = generation
        Task.detached(priority: .userInitiated) { [weak self] in
            let outcome: Result<QueryOutcome, Error> = Result {
                try QueryRunner.run(language, query: text, output: output, ignoreCase: ignoreCase, in: document)
            }
            guard let model = self else { return }
            await MainActor.run {
                guard model.generation == mine else { return }
                model.isQuerying = false
                switch outcome {
                case .success(let value):
                    model.queryResult = value
                    model.queryError = nil
                case .failure(let error):
                    model.queryResult = nil
                    model.queryError = error.localizedDescription
                }
            }
        }
    }

    // MARK: Downloads

    /// The folder files go in unless the person picks another: Downloads, in a
    /// folder of this app's own, so a batch is never mixed into their files.
    static func defaultDownloadFolder(preferred: String) -> URL {
        let trimmed = preferred.trimmingCharacters(in: .whitespaces)
        if !trimmed.isEmpty { return URL(fileURLWithPath: (trimmed as NSString).expandingTildeInPath, isDirectory: true) }
        let downloads = FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent("Downloads")
        return downloads.appendingPathComponent("iTERMiNAL", isDirectory: true)
    }

    /// A folder per site inside the chosen one, so two pages' `logo.png` never
    /// meet.
    static func destination(base: URL, pageURL: String) -> URL {
        let host = AssetNaming.sanitize(URL(string: pageURL)?.host ?? "")
        return base.appendingPathComponent(host.isEmpty ? "downloads" : host, isDirectory: true)
    }

    /// Plans a batch from addresses and asks first. Nothing is fetched until
    /// the person agrees to what the sheet shows: the files, the sites, the
    /// folder. `page` is the page that named them when it is not the response
    /// shown here: a crawl's start page (A46).
    func prepareDownload(urls: [String], title: String, settings: AppSettings, pageURL page: String? = nil) {
        let source = page ?? pageURL
        let base = Self.defaultDownloadFolder(preferred: settings.httpDownloadFolder)
        let destination = Self.destination(base: base, pageURL: source)
        let taken = Set((try? FileManager.default.contentsOfDirectory(atPath: destination.path)) ?? [])
        let plan = DownloadPlan.make(urls: urls, pageURL: source, taken: taken)
        pendingDownload = PendingDownload(plan: plan, baseFolder: base, title: title, destination: destination, pageURL: source)
    }

    func chooseDownloadFolder(settings: AppSettings) {
        guard var pending = pendingDownload else { return }
        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.canCreateDirectories = true
        panel.directoryURL = pending.baseFolder
        panel.prompt = "Choose"
        let before = pending.id
        guard panel.runModal() == .OK, let url = panel.url else { return }
        // A response that arrived while the panel was open cancelled this proposal;
        // it must not come back (D54).
        guard pendingDownload?.id == before else { return }
        settings.httpDownloadFolder = url.path
        pending.baseFolder = url
        pending.destination = Self.destination(base: url, pageURL: pending.pageURL)
        let taken = Set((try? FileManager.default.contentsOfDirectory(atPath: pending.destination.path)) ?? [])
        pending.plan = DownloadPlan.make(urls: pending.plan.items.map(\.url), pageURL: pending.pageURL, taken: taken)
        pendingDownload = pending
    }

    func confirmDownload(settings: AppSettings) {
        guard let pending = pendingDownload else { return }
        pendingDownload = nil
        downloader.start(
            items: pending.plan.items, pageURL: pending.pageURL, folder: pending.destination,
            maxBytes: Int64(settings.httpMaxDownloadMB) * 1_000_000, timeout: settings.httpRequestTimeout
        )
        showingDownloadProgress = true
    }

    // MARK: Asking the assistant

    /// Opens the sheet that says what would be sent and where. Nothing is sent
    /// until the person presses Ask there.
    @MainActor
    func proposeAsk(question: String? = nil) {
        guard let page = extraction?.page, assistant.phase != .asking else { return }
        // The addresses the page itself names: an answer's cells are addresses to
        // act on only if they are among these.
        var known = Set<String>()
        for table in [page.links, page.images, page.media, page.files, page.feeds, page.resources] {
            for row in table.rows { if let url = row.url { known.insert(url) } }
        }
        let workspaceID = WorkspaceStore.shared.assistantWorkspace(for: self)?.id
        askProposal = AskProposal(page: page, known: known, question: question ?? assistant.asked, workspaceID: workspaceID)
    }

    /// Sends what the sheet showed: built again here from the same page and the
    /// same settings, so it is the same text.
    @MainActor
    func confirmAsk(question: String) {
        guard let proposal = askProposal else { return }
        let service = assistantService(proposal.workspaceID)
        guard let request = AIExtractionRequest.make(
            question: question, page: proposal.page, baseURL: (try? service.endpoint().baseURL.absoluteString) ?? ""
        )
        else { return }
        askProposal = nil
        assistant.ask(request, known: proposal.known, workspaceID: proposal.workspaceID, service: service)
        select(.ask)
    }

    // MARK: Saving the response itself

    func saveBody(_ response: HTTPResponseSummary) {
        let contentType = response.headers.first { $0.name.lowercased() == "content-type" }?.value
        let disposition = response.headers.first { $0.name.lowercased() == "content-disposition" }?.value
        let panel = NSSavePanel()
        panel.nameFieldStringValue = AssetNaming.fileName(for: response.finalURL, contentType: contentType, contentDisposition: disposition)
        panel.canCreateDirectories = true
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            try response.body.write(to: url, options: .atomic)
        } catch {
            Self.presentSaveFailure(error, file: url)
        }
    }
}
