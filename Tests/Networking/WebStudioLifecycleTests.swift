import Foundation
import XCTest
@testable import iTERMiNAL

/// Phase 7: one crawl per pane, bound to the page its sheet was opened on (A10),
/// with nothing requested before a yes (D54). Every row of the spec's lifecycle
/// table (§11, 7.5) has a test here; V32 and V33.
///
/// The crawl runs against the loopback fixture's small site (`/crawl/*`, whose
/// robots.txt rules out `/crawl/private`), and every request it makes is counted
/// by path. History and draft stores point at a temporary folder; the three crawl
/// limit settings are put back after each test. All data is synthetic.
final class WebStudioLifecycleTests: XCTestCase {
    private var scratch: URL!
    private var savedHistoryRoot: URL!
    private var savedDraftRoot: URL!
    private var savedLimits: (Int, Int, Double)!

    private var settings: AppSettings { AppSettings.shared }

    override func setUpWithError() throws {
        scratch = FileManager.default.temporaryDirectory.appendingPathComponent("webstudio-crawl-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: scratch, withIntermediateDirectories: false)
        savedHistoryRoot = HTTPHistoryStore.rootDirectory
        savedDraftRoot = HTTPDraftStore.rootDirectory
        HTTPHistoryStore.rootDirectory = scratch.appendingPathComponent("HTTPHistory", isDirectory: true)
        HTTPDraftStore.rootDirectory = scratch.appendingPathComponent("HTTPDrafts", isDirectory: true)
        savedLimits = (settings.httpCrawlPages, settings.httpCrawlDepth, settings.httpCrawlDelay)
        // The quickest the crawler allows, so a run takes a few seconds.
        settings.httpCrawlPages = 25
        settings.httpCrawlDepth = 2
        settings.httpCrawlDelay = 0.5
    }

    override func tearDownWithError() throws {
        settings.httpCrawlPages = savedLimits.0
        settings.httpCrawlDepth = savedLimits.1
        settings.httpCrawlDelay = savedLimits.2
        HTTPHistoryStore.rootDirectory = savedHistoryRoot
        HTTPDraftStore.rootDirectory = savedDraftRoot
        try? FileManager.default.removeItem(at: scratch)
    }

    // MARK: Helpers

    private static let quick = CrawlLimits(maxPages: 25, maxDepth: 2, delay: 0.5)

    @MainActor
    private func waitUntil(_ description: @autoclosure () -> String, timeout: TimeInterval = 10, _ condition: () -> Bool) async throws {
        let deadline = Date().addingTimeInterval(timeout)
        while !condition() && Date() < deadline { try await Task.sleep(nanoseconds: 30_000_000) }
        // The description is read now, so it can say what state the wait ended in.
        if !condition() { XCTFail("Timed out waiting for \(description())") }
    }

    private func pause(_ seconds: Double) async throws {
        try await Task.sleep(nanoseconds: UInt64(seconds * 1_000_000_000))
    }

    /// Sends a GET from the pane, as Send does, and reads the page as Extract does
    /// when it is looked at.
    @MainActor
    private func fetch(_ model: HTTPClientModel, _ url: String) async throws {
        let before = model.responseSerial
        model.method = .get
        model.urlText = url
        model.send(settings: settings)
        try await waitUntil("a response from \(url)") { !model.isBusy && model.responseSerial > before }
        model.extraction.ensureExtracted()
        try await waitUntil("\(url) read") { model.extraction.extraction?.page != nil }
    }

    @MainActor
    private func startCrawl(_ model: HTTPClientModel, limits: CrawlLimits = quick) throws -> CrawlProposal {
        XCTAssertTrue(model.proposeCrawl(settings: settings), "a crawl could be asked for")
        let proposal = try XCTUnwrap(model.crawl.proposal)
        XCTAssertTrue(model.confirmCrawl(proposal.id, limits: limits, settings: settings), "the yes started it")
        return proposal
    }

    @MainActor
    private func waitForCrawlToEnd(_ model: HTTPClientModel) async throws {
        let crawler = model.crawl.crawler
        try await waitUntil("the crawl to end (phase: \(crawler.phase))", timeout: 30) { !crawler.isActive && !crawler.isIdle }
    }

    private static func otherHostResponse() -> HTTPResponseSummary {
        HTTPResponseSummary(
            statusCode: 200, headers: [HTTPHeaderField(name: "Content-Type", value: "text/html")],
            body: Data("<html><body><a href=\"/z\">z</a></body></html>".utf8),
            finalURL: "https://example.invalid/elsewhere", startedAt: Date(), duration: 0.01
        )
    }

    // MARK: Nothing before a yes (owner requirement, D54)

    /// Opening the sheet, waiting, cancelling, and a yes that comes after a new
    /// response all request nothing. One fresh yes starts one crawl: robots.txt
    /// first and once, the ruled-out folder never, the seed page not again, no
    /// page twice; a second yes starts nothing more.
    @MainActor
    func testNoCrawlRequestBeforeConfirmAndExactlyOneRunAfter() async throws {
        let server = try HTTPFixture()
        defer { server.stop() }
        let base = "http://127.0.0.1:\(try await server.port())"
        let model = HTTPClientModel(id: UUID())
        defer { model.clearHistory() }

        try await fetch(model, base + "/crawl/start")
        XCTAssertEqual(server.requests, ["/crawl/start"])

        // Open, wait, cancel.
        XCTAssertTrue(model.proposeCrawl(settings: settings))
        let first = try XCTUnwrap(model.crawl.proposal)
        XCTAssertEqual(first.seed.pageURL, base + "/crawl/start")
        XCTAssertEqual(first.seed.responseSerial, model.responseSerial)
        XCTAssertEqual(first.seed.paneID, model.id)
        XCTAssertEqual(first.candidates, 10, "eight pages, the redirect and the ruled-out page; not the other site")
        try await pause(1.0)
        XCTAssertEqual(server.requests, ["/crawl/start"], "an open sheet requests nothing")
        model.crawl.cancel(first.id)
        XCTAssertNil(model.crawl.proposal)
        XCTAssertFalse(model.confirmCrawl(first.id, limits: Self.quick, settings: settings), "a cancelled question starts nothing")

        // Open, then a new response: the question goes, and a late yes starts nothing.
        XCTAssertTrue(model.proposeCrawl(settings: settings))
        let second = try XCTUnwrap(model.crawl.proposal)
        try await fetch(model, base + "/crawl/p2")
        XCTAssertNil(model.crawl.proposal, "the question about /crawl/start went with the new response")
        XCTAssertNotNil(model.crawl.notice)
        XCTAssertTrue(model.extraction.cancelledNotice?.contains("the crawl was not started") ?? false,
                      "the pane says so: \(model.extraction.cancelledNotice ?? "nil")")
        XCTAssertFalse(model.confirmCrawl(second.id, limits: Self.quick, settings: settings), "a late yes starts nothing")
        try await pause(1.0)
        XCTAssertEqual(server.requests, ["/crawl/start", "/crawl/p2"], "no crawl request before a yes")
        XCTAssertTrue(model.crawl.crawler.isIdle)

        // A fresh question about the page on show, confirmed twice.
        try await fetch(model, base + "/crawl/start")
        let before = server.requests.count
        let third = try startCrawl(model)
        XCTAssertFalse(model.confirmCrawl(third.id, limits: Self.quick, settings: settings), "a second yes starts nothing")
        XCTAssertEqual(model.mode, .explore, "Start shows the crawl in Site Explorer")
        XCTAssertEqual(model.explorerDestination, .crawl)
        XCTAssertEqual(model.crawl.seed, third.seed)
        try await waitForCrawlToEnd(model)

        let crawled = Array(server.requests.dropFirst(before))
        XCTAssertEqual(crawled.first, "/robots.txt", "robots.txt before any page: \(crawled)")
        XCTAssertEqual(crawled.filter { $0 == "/robots.txt" }.count, 1, "one run: \(crawled)")
        XCTAssertFalse(crawled.contains { $0.hasPrefix("/crawl/private") }, "robots.txt is obeyed, redirect included: \(crawled)")
        XCTAssertFalse(crawled.contains("/crawl/start"), "the page in hand is not fetched again")
        XCTAssertEqual(Set(crawled).count, crawled.count, "no address twice: \(crawled)")
        XCTAssertTrue(crawled.contains("/crawl/deep"), "two links deep is followed")
        XCTAssertEqual(model.crawl.crawler.results.pages.first?.url, base + "/crawl/start", "the seed is the crawl's first page")
    }

    // MARK: The seed (V32)

    /// A response during a run leaves it running, under its own seed; responses
    /// from the same or another site afterwards leave its results.
    @MainActor
    func testResponsesNeitherRetargetNorResetACrawl() async throws {
        let server = try HTTPFixture()
        defer { server.stop() }
        let base = "http://127.0.0.1:\(try await server.port())"
        let model = HTTPClientModel(id: UUID())
        defer { model.clearHistory() }
        try await fetch(model, base + "/crawl/start")
        let proposal = try startCrawl(model)
        XCTAssertEqual(proposal.startURL, proposal.seed.pageURL)
        XCTAssertEqual(proposal.directory, "/crawl/")

        try await waitUntil("the crawl to be running") { model.crawl.crawler.phase == .running }
        // While it runs: a response from the same site, and one from another.
        try await fetch(model, base + "/crawl/p5")
        model.receiveForAnalysis(Self.otherHostResponse())
        XCTAssertTrue(model.crawl.isActive, "a new response does not stop a crawl")
        XCTAssertEqual(model.crawl.crawler.site, "127.0.0.1", "or retarget it")
        XCTAssertEqual(model.crawl.seed?.pageURL, base + "/crawl/start")
        try await waitForCrawlToEnd(model)
        guard case .finished = model.crawl.crawler.phase else {
            return XCTFail("the crawl ran to its end: \(model.crawl.crawler.phase)")
        }
        let pages = model.crawl.crawler.results.pages.map(\.url)

        // After it: the same site, then another. Nothing is cleared or replaced.
        try await fetch(model, base + "/crawl/p3")
        XCTAssertEqual(model.crawl.crawler.results.pages.map(\.url), pages)
        model.receiveForAnalysis(Self.otherHostResponse())
        XCTAssertEqual(model.crawl.crawler.results.pages.map(\.url), pages, "results stay until New Crawl or Clear")
        XCTAssertEqual(model.crawl.seed?.pageURL, base + "/crawl/start")
        XCTAssertFalse(model.crawl.crawler.isIdle)
    }

    /// Showing any place in the pane — and coming back — keeps the same crawler,
    /// does not stop a run, and requests nothing.
    @MainActor
    func testMovingAroundThePaneKeepsTheCrawl() async throws {
        let server = try HTTPFixture()
        defer { server.stop() }
        let base = "http://127.0.0.1:\(try await server.port())"
        let model = HTTPClientModel(id: UUID())
        defer { model.clearHistory() }
        try await fetch(model, base + "/crawl/start")
        let ids = [ObjectIdentifier(model.crawl), ObjectIdentifier(model.crawl.crawler)]
        let destinations: [WebStudioDestination] = [
            .requests, .response(.extract), .response(.body), .network(), .network(.ipCalculator),
            .siteExplorer(.console), .siteExplorer(.crawl), .siteExplorer(),
        ]

        // Nothing started: moving around requests nothing.
        for destination in destinations { model.show(destination) }
        XCTAssertEqual(server.requests, ["/crawl/start"])

        _ = try startCrawl(model)
        try await waitUntil("the crawl to be running") { model.crawl.crawler.phase == .running }
        for destination in destinations {
            model.show(destination)
            XCTAssertTrue(model.crawl.isActive, "showing \(destination) does not stop the crawl")
        }
        try await waitForCrawlToEnd(model)
        let done = server.requests
        let phase = model.crawl.crawler.phase
        for destination in destinations { model.show(destination) }
        try await pause(0.6)
        XCTAssertEqual(server.requests, done, "nothing requested by moving around")
        XCTAssertEqual(model.crawl.crawler.phase, phase)
        XCTAssertEqual([ObjectIdentifier(model.crawl), ObjectIdentifier(model.crawl.crawler)], ids, "one crawler, kept")
        XCTAssertEqual(model.explorerDestination, .crawl, "Site Explorer with no page named keeps the last one")
    }

    /// The Console opening another site neither relabels nor replaces the crawl.
    @MainActor
    func testTheConsoleOnAnotherSiteLeavesTheCrawl() async throws {
        let server = try HTTPFixture()
        defer { server.stop() }
        let base = "http://127.0.0.1:\(try await server.port())"
        let model = HTTPClientModel(id: UUID())
        defer { model.clearHistory() }
        try await fetch(model, base + "/crawl/start")
        _ = try startCrawl(model)
        try await waitForCrawlToEnd(model)
        let pages = model.crawl.crawler.results.pages.map(\.url)
        let seen = server.requests

        // The Console's own requests go through its seam: no network at all.
        var asked: [String] = []
        model.explorer.fetcher = { spec, _ in
            asked.append(spec.url)
            return HTTPResponseSummary(
                statusCode: spec.url.hasSuffix("robots.txt") || spec.url.contains("sitemap") ? 404 : 200,
                headers: [HTTPHeaderField(name: "Content-Type", value: "text/html")],
                body: Data("<html><body><a href=\"/x\">x</a></body></html>".utf8),
                finalURL: spec.url, startedAt: Date(), duration: 0.01
            )
        }
        model.show(.siteExplorer(.console))
        model.explorer.mapSite("https://elsewhere.example/", settings: settings)
        try await waitUntil("the Console to open the other site") { !model.explorer.isWorking && model.explorer.origin != nil }
        XCTAssertEqual(model.explorer.origin?.host, "elsewhere.example")
        XCTAssertFalse(asked.isEmpty)
        XCTAssertEqual(server.requests, seen, "the Console's site is not the crawl's")
        XCTAssertEqual(model.crawl.crawler.site, "127.0.0.1")
        XCTAssertEqual(model.crawl.crawler.results.pages.map(\.url), pages)
        XCTAssertEqual(model.crawl.seed?.pageURL, base + "/crawl/start")
    }

    // MARK: Start, Stop, New Crawl, Clear (V33)

    /// The yes starts within the limits the crawler allows, and saves them
    /// clamped, as before.
    @MainActor
    func testConfirmStartsOnceWithClampedLimits() async throws {
        let server = try HTTPFixture()
        defer { server.stop() }
        let base = "http://127.0.0.1:\(try await server.port())"
        let model = HTTPClientModel(id: UUID())
        defer { model.clearHistory() }
        try await fetch(model, base + "/crawl/start")
        _ = try startCrawl(model, limits: CrawlLimits(maxPages: 9_999, maxDepth: 99, delay: 0.01))
        let clamped = CrawlLimits(maxPages: 9_999, maxDepth: 99, delay: 0.01).clamped()
        XCTAssertEqual(model.crawl.crawler.limits, clamped)
        XCTAssertEqual(settings.httpCrawlPages, clamped.maxPages)
        XCTAssertEqual(settings.httpCrawlDepth, clamped.maxDepth)
        XCTAssertEqual(settings.httpCrawlDelay, clamped.delay)
        XCTAssertFalse(model.proposeCrawl(settings: settings), "no new question while a crawl runs")
        XCTAssertNil(model.crawl.proposal)
        model.crawl.stop()
        try await waitForCrawlToEnd(model)
    }

    /// Stop ends a run promptly and keeps what it found; New Crawl… asks first,
    /// says what it replaces, and starts afresh with nothing of the stopped run in it.
    @MainActor
    func testStopThenNewCrawlStartsCleanly() async throws {
        let server = try HTTPFixture()
        defer { server.stop() }
        let base = "http://127.0.0.1:\(try await server.port())"
        let model = HTTPClientModel(id: UUID())
        defer { model.clearHistory() }
        try await fetch(model, base + "/crawl/start")
        _ = try startCrawl(model)
        try await waitUntil("a page crawled") { model.crawl.crawler.results.fetchedCount >= 2 }
        model.crawl.stop()
        try await waitUntil("the stop", timeout: 3) { !model.crawl.isActive }
        guard case .stopped = model.crawl.crawler.phase else {
            return XCTFail("stopped: \(model.crawl.crawler.phase)")
        }
        let stoppedPages = model.crawl.crawler.results.pages.count
        let afterStop = server.requests.count
        try await pause(1.2)
        XCTAssertEqual(server.requests.count, afterStop, "nothing more after Stop")
        XCTAssertEqual(model.crawl.crawler.results.pages.count, stoppedPages, "what it found stays")

        // New Crawl… from the same page: asks, names what it replaces.
        XCTAssertTrue(model.proposeCrawl(settings: settings))
        let again = try XCTUnwrap(model.crawl.proposal)
        XCTAssertEqual(again.replacing, CrawlReplacement(site: "127.0.0.1", pages: stoppedPages))
        try await pause(0.6)
        XCTAssertEqual(server.requests.count, afterStop, "asking requests nothing")
        XCTAssertTrue(model.confirmCrawl(again.id, limits: Self.quick, settings: settings))
        XCTAssertEqual(model.crawl.crawler.results.pages.count, 1, "the new run starts from its seed alone")
        try await waitForCrawlToEnd(model)
        let urls = model.crawl.crawler.results.pages.map(\.url)
        XCTAssertEqual(Set(urls).count, urls.count, "nothing of the stopped run published into this one")
    }

    /// Clear is refused while a crawl runs (Stop first), and afterwards leaves
    /// nothing behind and nothing fetching.
    @MainActor
    func testClearIsExplicitAndLeavesNoTask() async throws {
        let server = try HTTPFixture()
        defer { server.stop() }
        let base = "http://127.0.0.1:\(try await server.port())"
        let model = HTTPClientModel(id: UUID())
        defer { model.clearHistory() }
        try await fetch(model, base + "/crawl/start")
        _ = try startCrawl(model)
        XCTAssertFalse(model.crawl.clear(), "a running crawl is stopped first, not cleared")
        XCTAssertTrue(model.crawl.isActive)
        model.crawl.stop()
        try await waitForCrawlToEnd(model)
        XCTAssertTrue(model.crawl.clear())
        XCTAssertTrue(model.crawl.crawler.isIdle)
        XCTAssertNil(model.crawl.seed)
        let after = server.requests.count
        try await pause(1.2)
        XCTAssertEqual(server.requests.count, after, "no orphan task")
    }

    // MARK: Closing and relaunching (V33)

    /// A pane that is closed — its model released — takes its crawl with it.
    @MainActor
    func testReleasingThePaneStopsItsCrawl() async throws {
        let server = try HTTPFixture()
        defer { server.stop() }
        let base = "http://127.0.0.1:\(try await server.port())"
        var model: HTTPClientModel? = HTTPClientModel(id: UUID())
        weak var released = model
        try await fetch(model!, base + "/crawl/start")
        _ = try startCrawl(model!)
        let crawler = model!.crawl.crawler
        try await waitUntil("a page crawled") { crawler.results.fetchedCount >= 2 }
        model!.clearHistory()
        model = nil
        XCTAssertNil(released, "nothing else holds a closed pane")
        try await waitUntil("the crawl to stop", timeout: 3) { !crawler.isActive }
        let after = server.requests.count
        try await pause(1.5)
        XCTAssertEqual(server.requests.count, after, "a closed pane fetches nothing more")
        XCTAssertLessThan(crawler.results.fetchedCount, 10, "it did not run to its end")
    }

    /// A pane made fresh — as on relaunch — has no crawl, no question and no seed,
    /// and nothing about a crawl is saved but the three limits it always kept.
    @MainActor
    func testAFreshPaneHasNoCrawlAndNothingIsSaved() throws {
        let model = HTTPClientModel(id: UUID())
        defer { model.clearHistory() }
        XCTAssertTrue(model.crawl.crawler.isIdle)
        XCTAssertNil(model.crawl.proposal)
        XCTAssertNil(model.crawl.seed)
        XCTAssertEqual(model.explorerDestination, .console)
        let saved = UserDefaults.standard.dictionaryRepresentation().keys.filter { $0.lowercased().contains("crawl") }
        XCTAssertTrue(Set(saved).isSubset(of: ["httpCrawlPages", "httpCrawlDepth", "httpCrawlDelay"]), "\(saved)")
    }

    // MARK: Result actions keep their page (A46)

    /// A crawl's rows download, preview and export by the crawl's start page,
    /// whatever response the pane holds now.
    @MainActor
    func testCrawlRowsGoByTheCrawlsPage() async throws {
        let server = try HTTPFixture()
        defer { server.stop() }
        let base = "http://127.0.0.1:\(try await server.port())"
        let model = HTTPClientModel(id: UUID())
        defer { model.clearHistory() }
        try await fetch(model, base + "/crawl/start")
        _ = try startCrawl(model)
        model.crawl.stop()
        try await waitForCrawlToEnd(model)
        model.receiveForAnalysis(Self.otherHostResponse())
        let seedPage = try XCTUnwrap(model.crawl.seed?.pageURL)
        XCTAssertEqual(model.extraction.pageURL, "https://example.invalid/elsewhere")

        let file = base + "/crawl/files/report.pdf"
        // Why it matters: from the other site's page, this Mac's own address is refused.
        XCTAssertNotNil(DownloadPolicy.refusal(for: file, from: model.extraction.pageURL))
        XCTAssertNil(DownloadPolicy.refusal(for: file, from: seedPage))

        model.extraction.prepareDownload(urls: [file], title: "Files", settings: settings, pageURL: seedPage)
        let pending = try XCTUnwrap(model.extraction.pendingDownload)
        XCTAssertEqual(pending.pageURL, seedPage)
        XCTAssertEqual(pending.destination.lastPathComponent, "127.0.0.1", "the crawled site's folder")
        XCTAssertEqual(model.extraction.exportName(section: .crawledPages, ext: "csv", pageURL: seedPage), "127.0.0.1-crawled-pages.csv")
        model.extraction.pendingDownload = nil
        XCTAssertEqual(server.requests.filter { $0.contains("report.pdf") }, [], "asking to download fetches nothing")
    }

    // MARK: The crawl's lists are its own (review M1)

    /// Picking or filtering rows in Extract never picks or filters a crawl's, and
    /// a new response clears Extract's and leaves the crawl's.
    @MainActor
    func testCrawlListsKeepTheirOwnFilterAndSelection() {
        let model = HTTPClientModel(id: UUID())
        defer { model.clearHistory() }
        model.extraction.selection = [0, 1, 2]
        model.extraction.filter = "pdf"
        XCTAssertTrue(model.crawl.selection.isEmpty)
        XCTAssertEqual(model.crawl.filter, "")
        model.crawl.selection = [4]
        model.crawl.filter = "docs"
        model.receiveForAnalysis(Self.otherHostResponse())
        XCTAssertEqual(model.extraction.selection, [])
        XCTAssertEqual(model.extraction.filter, "")
        XCTAssertEqual(model.crawl.selection, [4], "a new response leaves the crawl's picked rows")
        XCTAssertEqual(model.crawl.filter, "docs")
        XCTAssertTrue(model.crawl.clear())
        XCTAssertTrue(model.crawl.selection.isEmpty && model.crawl.filter.isEmpty, "Clear forgets them")
    }
}
