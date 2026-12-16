import AppKit
import SwiftUI
import XCTest
@testable import iTERMiNAL

/// O3, the Site Map (V45): a view of the paths the Console found. Every test that
/// could make a request counts them at the Console's one seam (`fetcher`), so
/// "navigation sends nothing" is a number, not a reading of the code.
///
/// History and draft stores point at a temporary folder. All data is synthetic.
final class WebStudioSiteMapTests: XCTestCase {
    private var scratch: URL!
    private var savedHistoryRoot: URL!
    private var savedDraftRoot: URL!

    private var settings: AppSettings { AppSettings.shared }

    override func setUpWithError() throws {
        scratch = FileManager.default.temporaryDirectory.appendingPathComponent("webstudio-sitemap-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: scratch, withIntermediateDirectories: false)
        savedHistoryRoot = HTTPHistoryStore.rootDirectory
        savedDraftRoot = HTTPDraftStore.rootDirectory
        HTTPHistoryStore.rootDirectory = scratch.appendingPathComponent("HTTPHistory", isDirectory: true)
        HTTPDraftStore.rootDirectory = scratch.appendingPathComponent("HTTPDrafts", isDirectory: true)
    }

    override func tearDownWithError() throws {
        HTTPHistoryStore.rootDirectory = savedHistoryRoot
        HTTPDraftStore.rootDirectory = savedDraftRoot
        try? FileManager.default.removeItem(at: scratch)
    }

    // MARK: Helpers

    /// Counts what the Console asks for, and answers from a small synthetic site.
    private final class Site: @unchecked Sendable {
        private let lock = NSLock()
        private var asked: [String] = []
        var sitemapPaths: [String]

        init(sitemapPaths: [String] = ["/blog/2024/post-1", "/blog/about", "/docs/guide", "/my%20docs/a%20b.txt", "/zeta"]) {
            self.sitemapPaths = sitemapPaths
        }

        var requests: [String] { lock.lock(); defer { lock.unlock() }; return asked }

        func fetch(_ spec: HTTPRequestSpec) -> HTTPResponseSummary {
            lock.lock(); asked.append(spec.url); lock.unlock()
            let text: String
            let type: String
            var status = 200
            if spec.url.hasSuffix("/robots.txt") {
                text = "User-agent: *\nDisallow: /admin/\nSitemap: https://example.test/sitemap.xml\n"
                type = "text/plain"
            } else if spec.url.hasSuffix("/sitemap.xml") {
                let urls = sitemapPaths.map { "<url><loc>https://example.test\($0)</loc></url>" }.joined()
                text = "<?xml version=\"1.0\"?><urlset xmlns=\"http://www.sitemaps.org/schemas/sitemap/0.9\">\(urls)</urlset>"
                type = "application/xml"
            } else {
                text = "<html><body><a href=\"/linked\">x</a></body></html>"
                type = "text/html"
                status = 200
            }
            return HTTPResponseSummary(
                statusCode: status,
                headers: [HTTPHeaderField(name: "Content-Type", value: type)],
                body: Data(text.utf8), finalURL: spec.url, startedAt: Date(), duration: 0.01
            )
        }
    }

    @MainActor
    private func mapped(_ site: Site) async throws -> HTTPClientModel {
        let model = HTTPClientModel(id: UUID())
        model.explorer.fetcher = { spec, _ in site.fetch(spec) }
        model.explorer.mapSite("https://example.test/", settings: settings)
        try await waitUntil("the Console to finish mapping") { !model.explorer.isWorking && model.explorer.pathTree != nil }
        return model
    }

    @MainActor
    private func waitUntil(_ what: String, timeout: TimeInterval = 10, _ condition: @MainActor () -> Bool) async throws {
        let deadline = Date().addingTimeInterval(timeout)
        while !condition() {
            if Date() > deadline { XCTFail("timed out waiting for \(what)"); throw CancellationError() }
            try await Task.sleep(nanoseconds: 20_000_000)
        }
    }

    private func settle(_ seconds: TimeInterval = 0.3) {
        RunLoop.current.run(until: Date().addingTimeInterval(seconds))
    }

    // MARK: Nothing is requested

    /// V45: showing the page, hosting its view, opening every folder with the
    /// keyboard reducer, selecting rows and resizing the window all request nothing.
    @MainActor
    func testNavigatingTheMapRequestsNothing() async throws {
        let site = Site()
        let model = try await mapped(site)
        let before = site.requests.count
        XCTAssertGreaterThan(before, 0, "mapping the site is the one thing that asked")
        let revision = model.explorer.mapRevision

        // Navigation.
        for destination in [WebStudioDestination.siteExplorer(.siteMap), .requests, .siteExplorer(.console),
                            .siteExplorer(.crawl), .siteExplorer(.siteMap), .siteExplorer()] {
            model.show(destination)
        }
        XCTAssertEqual(model.explorerDestination, .siteMap, "Site Explorer with no page named keeps the last one")

        // onAppear and resize, in a real hosted view.
        let host = NSHostingView(rootView: SiteMapView(explorer: model.explorer, showConsole: {})
            .environmentObject(AppSettings.shared))
        host.sizingOptions = []
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 700, height: 500),
                              styleMask: [.borderless], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.alphaValue = 0
        window.ignoresMouseEvents = true
        window.contentView = host
        window.orderFrontRegardless()
        settle()
        for width in [260, 420, 900, 330] {
            window.setContentSize(NSSize(width: CGFloat(width), height: 420))
            settle(0.15)
        }
        window.orderOut(nil)
        window.contentView = nil
        window.close()

        // Expanding every folder and walking the keyboard through all of it.
        guard let tree = model.explorer.pathTree else { return XCTFail("no map") }
        var state = SiteMapState(selected: nil)
        var steps = 0
        while steps < 200 {
            let rows = SiteMap.rows(tree: tree, expanded: state.expanded).rows
            let next = SiteMap.apply(.right, rows: rows, state: SiteMap.apply(.down, rows: rows, state: state))
            if next == state { break }
            state = next
            steps += 1
        }
        XCTAssertFalse(state.expanded.isEmpty, "the walk opened folders")

        XCTAssertEqual(site.requests.count, before, "navigation, onAppear, expanding, keys and resizing request nothing: \(site.requests.dropFirst(before))")
        XCTAssertEqual(model.explorer.mapRevision, revision, "and change nothing on the map")
        XCTAssertFalse(model.isSending)
    }

    /// V45: a pane that is made again (as on restore) is on the Console, with no
    /// map and nothing requested: the page is never saved.
    @MainActor
    func testRestoreStartsOnTheConsoleAndRequestsNothing() {
        let site = Site()
        let model = HTTPClientModel(id: UUID())
        model.explorer.fetcher = { spec, _ in site.fetch(spec) }
        XCTAssertEqual(model.explorerDestination, .console)
        XCTAssertNil(model.explorer.pathTree)
        XCTAssertEqual(model.explorer.mapRevision, 0)
        XCTAssertTrue(site.requests.isEmpty)
        XCTAssertEqual(ExplorerDestination.allCases, [.console, .crawl, .siteMap])
    }

    // MARK: Console and map agree

    @MainActor
    func testShowInConsoleSetsTheDirectoryAndSendsNothing() async throws {
        let site = Site()
        let model = try await mapped(site)
        let before = site.requests.count
        let lines = model.explorer.lines.count

        XCTAssertTrue(model.explorer.showInConsole(["blog"]))
        XCTAssertEqual(model.explorer.cwd, ["blog"])
        XCTAssertEqual(model.explorer.prompt, "example.test:/blog $")
        XCTAssertEqual(model.explorer.lines.count, lines + 1, "one note, so the move is visible in the transcript")
        XCTAssertFalse(model.explorer.showInConsole(["blog", "about"]), "a file is not a directory")
        XCTAssertFalse(model.explorer.showInConsole(["nowhere"]), "nor is a path that is not on the map")
        XCTAssertEqual(model.explorer.cwd, ["blog"], "a refusal changes nothing")
        XCTAssertTrue(model.explorer.showInConsole([]), "the root is a place")
        XCTAssertEqual(model.explorer.cwd, [])
        XCTAssertEqual(site.requests.count, before)
    }

    /// Console → map: `cd` moves what the map would select and reveal.
    @MainActor
    func testConsoleCdIsWhatTheMapFollows() async throws {
        let model = try await mapped(Site())
        model.explorer.input = "cd blog"
        model.explorer.submit(settings: settings)
        XCTAssertEqual(model.explorer.cwd, ["blog"])
        XCTAssertEqual(SiteMap.selection(forConsole: model.explorer.cwd), "blog")
        model.explorer.input = "cd \"/my docs\""
        model.explorer.submit(settings: settings)
        XCTAssertEqual(model.explorer.cwd, ["my%20docs"], "a typed name is the raw segment on the map")
        XCTAssertEqual(SiteMap.selection(forConsole: model.explorer.cwd), "my%20docs")
    }

    /// New site: the tree is replaced, the revision moves, and nothing from the old
    /// one survives in the rows.
    @MainActor
    func testANewSiteReplacesTheMap() async throws {
        let site = Site()
        let model = try await mapped(site)
        let tree = try XCTUnwrap(model.explorer.pathTree)
        let old = SiteMap.rows(tree: tree, expanded: []).rows.map(\.id)
        XCTAssertTrue(old.contains("blog"))
        let revision = model.explorer.mapRevision
        model.explorer.mapSite("https://other.test/", settings: settings)
        try await waitUntil("the other site") { !model.explorer.isWorking && model.explorer.origin?.host == "other.test" }
        XCTAssertGreaterThan(model.explorer.mapRevision, revision)
        XCTAssertEqual(model.explorer.pathTree?.origin.host, "other.test")
        XCTAssertEqual(model.explorer.cwd, [])
    }

    /// The map changes in batches: one sitemap of 10,000 paths is one step, not
    /// 10,000.
    @MainActor
    func testRevisionMovesPerBatchNotPerPath() async throws {
        let site = Site(sitemapPaths: (0..<10_000).map { "/p/\($0)" })
        let model = HTTPClientModel(id: UUID())
        model.explorer.fetcher = { spec, _ in site.fetch(spec) }
        model.explorer.mapSite("https://example.test/", settings: settings)
        try await waitUntil("the big sitemap", timeout: 30) { !model.explorer.isWorking && model.explorer.pathTree != nil }
        XCTAssertGreaterThan(model.explorer.pathTree?.declaredCount ?? 0, 9_000)
        XCTAssertLessThan(model.explorer.mapRevision, 12, "revision \(model.explorer.mapRevision) for 10,000 paths")
    }

    // MARK: Load as Request goes through the gate

    @MainActor
    func testLoadAsRequestReplacesAnEmptyBuilderAndSendsNothing() async throws {
        let site = Site()
        let model = try await mapped(site)
        let before = site.requests.count
        let tree = try XCTUnwrap(model.explorer.pathTree)
        let row = try XCTUnwrap(SiteMap.rows(tree: tree, expanded: ["my%20docs"]).rows.first { $0.id == "my%20docs/a%20b.txt" })
        let url = SiteMap.url(for: row, in: tree)

        XCTAssertEqual(model.explorer.loadIntoBuilder?(url), true)
        XCTAssertEqual(model.urlText, "https://example.test/my%20docs/a%20b.txt")
        XCTAssertEqual(model.method, .get)
        XCTAssertEqual(model.mode, .request, "the pane moves to Requests to show what was loaded")
        XCTAssertNil(model.replacementGate.pending)
        XCTAssertFalse(model.isSending)
        XCTAssertNil(model.lastResponse)
        XCTAssertEqual(site.requests.count, before, "loaded, not sent")
    }

    @MainActor
    func testLoadAsRequestAsksBeforeReplacingUnsentWork() async throws {
        let site = Site()
        let model = try await mapped(site)
        let before = site.requests.count
        model.urlText = "https://typed.example/unsent"
        XCTAssertTrue(model.holdsUnsentWork)

        XCTAssertEqual(model.explorer.loadIntoBuilder?("https://example.test/blog/"), false, "it asks")
        XCTAssertEqual(model.urlText, "https://typed.example/unsent", "nothing replaced yet")
        let pending = try XCTUnwrap(model.replacementGate.pending)
        XCTAssertEqual(pending.source, .consoleLoad)
        XCTAssertEqual(site.requests.count, before)

        model.pendingReplacement = nil
        XCTAssertNil(model.replacementGate.pending)
        XCTAssertEqual(model.urlText, "https://typed.example/unsent", "No keeps the builder")

        // And a yes loads it, once, still sending nothing.
        XCTAssertEqual(model.explorer.loadIntoBuilder?("https://example.test/blog/"), false)
        let again = try XCTUnwrap(model.replacementGate.pending)
        model.confirmReplacement(again.id)
        XCTAssertEqual(model.urlText, "https://example.test/blog/")
        model.confirmReplacement(again.id)
        XCTAssertEqual(model.urlText, "https://example.test/blog/", "a second yes does nothing")
        XCTAssertFalse(model.isSending)
        XCTAssertEqual(site.requests.count, before, "a yes to Load only loads")
    }

    // MARK: Open in Browser

    @MainActor
    func testOpenInBrowserIsTheModelsOwnClosure() async throws {
        let model = try await mapped(Site())
        XCTAssertNotNil(model.explorer.openInBrowser, "the pane wires it; the page only calls it for a chosen row")
    }
}
