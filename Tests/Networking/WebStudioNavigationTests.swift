import AppKit
import Foundation
import SwiftUI
import XCTest
@testable import iTERMiNAL

/// Phase 2: every route that fills the request builder goes through the pane's one
/// replacement gate (D33, D41, A19). For each route: where it lands, which pane it
/// lands in, and how many requests reach the loopback fixture — none for a load,
/// exactly one for a confirmed Fetch, none for a no.
///
/// History and draft stores point at a temporary folder for each test. All data is
/// synthetic and every address is 127.0.0.1.
final class WebStudioNavigationTests: XCTestCase {
    private var scratch: URL!
    private var savedHistoryRoot: URL!
    private var savedDraftRoot: URL!

    override func setUpWithError() throws {
        scratch = FileManager.default.temporaryDirectory.appendingPathComponent("webstudio-nav-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: scratch, withIntermediateDirectories: false)
        savedHistoryRoot = HTTPHistoryStore.rootDirectory
        savedDraftRoot = HTTPDraftStore.rootDirectory
        HTTPHistoryStore.rootDirectory = scratch.appendingPathComponent("HTTPHistory", isDirectory: true)
        HTTPDraftStore.rootDirectory = scratch.appendingPathComponent("HTTPDrafts", isDirectory: true)
    }

    override func tearDownWithError() throws {
        HTTPHistoryStore.rootDirectory = savedHistoryRoot
        HTTPDraftStore.rootDirectory = savedDraftRoot
        try FileManager.default.removeItem(at: scratch)
    }

    // MARK: Helpers

    private static let secret = "Bearer synthetic-secret"

    /// A builder holding unsent work that must never leak into the next request.
    @MainActor
    private func makeDirty(_ model: HTTPClientModel, port: UInt16) {
        model.method = .post
        model.urlText = "http://127.0.0.1:\(port)/dirty"
        model.headerFields = [HTTPHeaderField(name: "Authorization", value: Self.secret)]
        model.bodyText = "stale-body"
        XCTAssertTrue(model.holdsUnsentWork)
    }

    @MainActor
    private func waitUntil(_ description: String, timeout: TimeInterval = 8, _ condition: () -> Bool) async throws {
        let deadline = Date().addingTimeInterval(timeout)
        while !condition() && Date() < deadline { try await Task.sleep(nanoseconds: 30_000_000) }
        if !condition() { XCTFail("Timed out waiting for \(description)") }
    }

    /// One way into the builder for each route, with what it should leave there.
    private struct Route {
        let source: BuilderReplacementSource
        let url: String
        /// The only headers the route's own request has.
        let headers: [String]
        let body: String
        let trigger: (HTTPClientModel) -> Void
    }

    private func routes(port: UInt16, file: URL) throws -> [Route] {
        let base = "http://127.0.0.1:\(port)"
        let entry = HTTPHistoryEntry(
            id: UUID(), sentAt: Date(), method: "GET", url: "\(base)/history",
            headers: [HTTPHeaderField(name: "X-From", value: "history")], body: nil,
            statusCode: 200, errorDescription: nil, pinned: false)
        let saved = try XCTUnwrap(HTTPFile(text: "### Saved\nGET \(base)/saved\nX-From: collection\n").requests.first)
        let fromFile = try XCTUnwrap(HTTPCollections.firstRequest(in: file))
        let visit = BrowserVisit(id: UUID(), visitedAt: Date(), url: "\(base)/visit",
                                 title: "Visit", statusCode: 200, userAgent: "synthetic-agent")
        let network = NetworkEntry(source: .fetch, method: "PUT", url: "\(base)/entry",
                                   requestHeaders: [HTTPHeaderField(name: "X-From", value: "network")],
                                   requestBody: "entry-body")
        let curl = "curl -H 'X-From: curl' \(base)/curl"
        return [
            Route(source: .history, url: "\(base)/history", headers: ["X-From"], body: "") { $0.askToLoad(entry) },
            Route(source: .collection, url: "\(base)/saved", headers: ["X-From"], body: "") {
                $0.askToOpen(saved, index: 0, file: file, collection: UUID())
            },
            Route(source: .httpFile, url: fromFile.url, headers: ["X-From"], body: "") {
                $0.askToOpenFile(file, first: fromFile)
            },
            Route(source: .browserVisit, url: "\(base)/visit", headers: ["User-Agent"], body: "") {
                $0.askToFetch(visit, settings: .shared, sendCookies: false)
            },
            Route(source: .networkEntry, url: "\(base)/entry", headers: ["X-From"], body: "entry-body") {
                $0.askToLoadNetworkEntry(network)
            },
            Route(source: .curlPaste, url: "\(base)/curl", headers: ["X-From"], body: "") { model in
                let old = model.urlText
                model.urlText = curl
                model.noteAddressEdit(from: old, to: curl)
            },
            Route(source: .curlImport, url: "\(base)/curl", headers: ["X-From"], body: "") { $0.loadCurl(curl) },
            Route(source: .consoleLoad, url: "\(base)/console", headers: [], body: "") {
                _ = $0.explorer.loadIntoBuilder?("\(base)/console")
            },
            Route(source: .extractionLoad, url: "\(base)/link", headers: [], body: "") {
                $0.extraction.request("\(base)/link", send: false)
            },
            Route(source: .extractionFetch, url: "\(base)/fetch", headers: [], body: "") {
                $0.extraction.request("\(base)/fetch", send: true)
            },
            Route(source: .containerURL, url: "\(base)/container", headers: [], body: "") {
                $0.askToLoadURL("\(base)/container")
            },
        ]
    }

    /// A `.http` file in its own folder, and a cleanup that takes its collection
    /// off the list and puts the library's two settings back.
    private func httpFile(_ text: String, port: UInt16) throws -> (URL, () -> Void) {
        let folder = scratch.appendingPathComponent("collection-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: false)
        let file = folder.appendingPathComponent("routes.http")
        try text.write(to: file, atomically: true, encoding: .utf8)
        let defaults = UserDefaults.standard
        let kept = (defaults.object(forKey: "httpSidebarContent"), defaults.object(forKey: "httpHistoryPlacement"))
        return (file, {
            if let id = HTTPCollections.shared.collection(containing: file)?.id { HTTPCollections.shared.remove(id) }
            for (key, value) in [("httpSidebarContent", kept.0), ("httpHistoryPlacement", kept.1)] {
                if let value { defaults.set(value, forKey: key) } else { defaults.removeObject(forKey: key) }
            }
        })
    }

    // MARK: Routes

    /// Owner decisions 1 and 2 (D41, D42): with unsent work every route asks and
    /// changes nothing; a yes replaces the whole builder — no stale Authorization
    /// header or body survives — and leaves it reading as not unsent. Loads send
    /// nothing; each Fetch sends once, even after a second yes.
    @MainActor
    func testEveryRouteAsksThenReplacesFromACleanBuilder() async throws {
        let server = try HTTPFixture()
        defer { server.stop() }
        let port = try await server.port()
        let (file, cleanup) = try httpFile("### File\nGET http://127.0.0.1:\(port)/file\nX-From: file\n", port: port)
        defer { cleanup() }
        let all = try routes(port: port, file: file)
        XCTAssertEqual(Set(all.map(\.source)), Set(BuilderReplacementSource.allCases), "every source is covered")

        var expectedSent: [String] = []
        for route in all {
            let name = route.source.rawValue
            let model = HTTPClientModel(id: UUID())
            defer { model.clearHistory() }
            makeDirty(model, port: port)

            route.trigger(model)
            let pending = try XCTUnwrap(model.pendingReplacement, "\(name): did not ask")
            XCTAssertEqual(pending.confirm, route.source.confirmTitle, name)
            XCTAssertEqual(model.urlText, "http://127.0.0.1:\(port)/dirty", "\(name): replaced without asking")
            XCTAssertEqual(model.headerFields.map(\.value), [Self.secret], "\(name): changed headers without asking")
            XCTAssertEqual(model.bodyText, "stale-body", name)
            XCTAssertFalse(model.isBusy, "\(name): sent without asking")

            pending.perform()
            pending.perform()   // a second yes finds nothing
            XCTAssertNil(model.pendingReplacement, name)
            if route.source.sendsAfterReplacing {
                expectedSent.append(URL(string: route.url)!.path)
                try await waitUntil("\(name) sent") { !model.isBusy && model.lastResponse != nil }
            }
            XCTAssertEqual(model.urlText, route.url, name)
            XCTAssertEqual(model.mode, .request, "\(name): lands in Requests")
            let names = model.headerFields.map(\.name).filter { !$0.isEmpty }
            XCTAssertEqual(names, route.headers, "\(name): only the route's own headers")
            XCTAssertFalse(model.headerFields.contains { $0.value == Self.secret }, "\(name): Authorization carried over")
            XCTAssertEqual(model.bodyText, route.body, "\(name): a stale body carried over")
            XCTAssertFalse(model.holdsUnsentWork, "\(name): a fresh load reads as unsent work")
            XCTAssertEqual(server.requests, expectedSent, "\(name): requests sent")
        }
        XCTAssertEqual(server.requests, ["/visit", "/fetch"], "exactly one request per confirmed Fetch")
    }

    /// A clean builder is replaced at once, without a question (A19, as #221).
    @MainActor
    func testACleanBuilderIsReplacedWithoutAsking() async throws {
        let server = try HTTPFixture()
        defer { server.stop() }
        let port = try await server.port()
        let (file, cleanup) = try httpFile("### File\nGET http://127.0.0.1:\(port)/file\n", port: port)
        defer { cleanup() }
        for route in try routes(port: port, file: file) where !route.source.sendsAfterReplacing {
            let model = HTTPClientModel(id: UUID())
            defer { model.clearHistory() }
            XCTAssertFalse(model.holdsUnsentWork)
            route.trigger(model)
            XCTAssertNil(model.pendingReplacement, "\(route.source): asked about an empty builder")
            XCTAssertEqual(model.urlText, route.url, "\(route.source)")
        }
        XCTAssertEqual(server.requests, [], "a load sends nothing")
    }

    /// A no changes nothing and sends nothing — including the Fetch routes, and a
    /// pasted cURL command, whose address goes back to what it was before the paste.
    @MainActor
    func testANoChangesNothingAndSendsNothing() async throws {
        let server = try HTTPFixture()
        defer { server.stop() }
        let port = try await server.port()
        let (file, cleanup) = try httpFile("### File\nGET http://127.0.0.1:\(port)/file\n", port: port)
        defer { cleanup() }
        for route in try routes(port: port, file: file) {
            let model = HTTPClientModel(id: UUID())
            defer { model.clearHistory() }
            makeDirty(model, port: port)
            route.trigger(model)
            let pending = try XCTUnwrap(model.pendingReplacement, "\(route.source)")
            model.pendingReplacement = nil
            pending.perform()   // a yes to a question that was answered no
            XCTAssertEqual(model.urlText, "http://127.0.0.1:\(port)/dirty", "\(route.source)")
            XCTAssertEqual(model.headerFields.map(\.value), [Self.secret], "\(route.source)")
            XCTAssertEqual(model.bodyText, "stale-body", "\(route.source)")
            XCTAssertTrue(model.holdsUnsentWork, "\(route.source)")
        }
        try await Task.sleep(nanoseconds: 200_000_000)
        XCTAssertEqual(server.requests, [], "a no sends nothing")
    }

    /// A newer route replaces an older question: the older yes then does nothing.
    @MainActor
    func testANewerQuestionReplacesAnOlderOne() throws {
        let model = HTTPClientModel(id: UUID())
        defer { model.clearHistory() }
        makeDirty(model, port: 9)
        model.askToLoadURL("http://127.0.0.1:9/first")
        let first = try XCTUnwrap(model.pendingReplacement)
        model.loadCurl("curl http://127.0.0.1:9/second")
        first.perform()
        XCTAssertEqual(model.urlText, "http://127.0.0.1:9/dirty", "an older yes applies nothing")
        try XCTUnwrap(model.pendingReplacement).perform()
        XCTAssertEqual(model.urlText, "http://127.0.0.1:9/second")
    }

    // MARK: Panes

    /// A route lands only in the pane it was given, from any starting mode, and
    /// moving between modes never rebuilds the pane's own models. (A popped-out or
    /// split pane holds this same object, so this is the identity it keeps.)
    @MainActor
    func testRoutesStayInTheirPaneAndKeepItsModels() throws {
        let a = HTTPClientModel(id: UUID())
        let b = HTTPClientModel(id: UUID())
        defer { a.clearHistory(); b.clearHistory() }
        XCTAssertNotEqual(a.id, b.id)
        let models = [ObjectIdentifier(a.explorer), ObjectIdentifier(a.extraction),
                      ObjectIdentifier(a.networkInspector), ObjectIdentifier(a.lookup), ObjectIdentifier(a.library),
                      ObjectIdentifier(a.crawl), ObjectIdentifier(a.crawl.crawler)]

        for start in HTTPPaneMode.allCases {
            a.show(WebStudioDestination(mode: start))
            XCTAssertEqual(a.mode, start)
            a.askToLoadURL("http://127.0.0.1:9/\(start.rawValue)")
            XCTAssertEqual(a.mode, .request, "from \(start): lands in Requests")
            XCTAssertEqual(a.urlText, "http://127.0.0.1:9/\(start.rawValue)")
            XCTAssertEqual(a.explorer.loadIntoBuilder?("http://127.0.0.1:9/console-\(start.rawValue)"), true,
                           "a clean builder is loaded at once")
            XCTAssertEqual(a.urlText, "http://127.0.0.1:9/console-\(start.rawValue)")
        }
        XCTAssertEqual(b.urlText, "", "the other pane is untouched")
        XCTAssertNil(b.pendingReplacement)
        XCTAssertEqual([ObjectIdentifier(a.explorer), ObjectIdentifier(a.extraction),
                        ObjectIdentifier(a.networkInspector), ObjectIdentifier(a.lookup), ObjectIdentifier(a.library),
                        ObjectIdentifier(a.crawl), ObjectIdentifier(a.crawl.crawler)],
                       models, "switching never rebuilds the pane's models")

        a.show(.response(.connection))
        XCTAssertEqual(a.mode, .request)
        XCTAssertEqual(a.responseTab, .connection)
        a.show(.requests)
        XCTAssertEqual(a.responseTab, .connection, "Requests leaves the response tab as it is")
        a.show(.network())
        XCTAssertEqual(a.mode, .lookup)
        a.show(.siteExplorer())
        XCTAssertEqual(a.mode, .explore)
        XCTAssertNil(a.lastResponse, "showing a place sends nothing")
    }

    /// D43: a Browser network entry goes to the shared side panel, never a split pane.
    /// (Uses the mirror app's one shared panel; its builder and note are put back,
    /// and the draft its change schedules is let land in this test's folder.)
    @MainActor
    func testBrowserNetworkEntryGoesToTheSharedPanel() async throws {
        let panel = WorkspaceStore.shared.panelHTTPClient
        let split = HTTPClientModel(id: UUID())
        defer { split.clearHistory() }
        try XCTSkipIf(panel.openedIsEdited || panel.pendingReplacement != nil,
                      "the mirror's shared panel is in the middle of something")
        let before = (panel.method, panel.urlText, panel.headerFields, panel.bodyText, panel.mode,
                      panel.responseTab, panel.builderNote)
        panel.urlText = ""
        panel.headerFields = [HTTPHeaderField(name: "", value: "")]
        panel.bodyText = ""
        try XCTSkipIf(panel.holdsUnsentWork, "the mirror's shared panel has a request open")

        NetworkEntryActions.sendToHTTPClient(
            NetworkEntry(source: .fetch, method: "GET", url: "http://127.0.0.1:9/shared"))
        XCTAssertEqual(panel.id, HTTPClientModel.sidePanelHistoryID)
        XCTAssertEqual(panel.urlText, "http://127.0.0.1:9/shared")
        XCTAssertEqual(split.urlText, "", "a split pane is never the target")

        (panel.method, panel.urlText, panel.headerFields, panel.bodyText, panel.mode,
         panel.responseTab, panel.builderNote) = before
        try await Task.sleep(nanoseconds: 1_400_000_000)   // the draft's one-second debounce
    }

    // MARK: The dialog

    /// M1: SwiftUI may reset the dialog's binding before or after it runs the
    /// chosen button. Either way a yes replaces once, and a dismissal on its own is a no.
    @MainActor
    func testTheDialogsYesHoldsInEitherOrder() async throws {
        let model = HTTPClientModel(id: UUID())
        defer { model.clearHistory() }

        makeDirty(model, port: 9)
        model.askToLoadURL("http://127.0.0.1:9/binding-first")
        var pending = try XCTUnwrap(model.pendingReplacement)
        model.dismissReplacement(pending.id)
        pending.perform()
        try await Task.sleep(nanoseconds: 50_000_000)
        XCTAssertEqual(model.urlText, "http://127.0.0.1:9/binding-first", "binding reset first, then the yes")

        makeDirty(model, port: 9)
        model.askToLoadURL("http://127.0.0.1:9/action-first")
        pending = try XCTUnwrap(model.pendingReplacement)
        pending.perform()
        model.dismissReplacement(pending.id)
        try await Task.sleep(nanoseconds: 50_000_000)
        XCTAssertEqual(model.urlText, "http://127.0.0.1:9/action-first", "the yes, then the binding reset")

        makeDirty(model, port: 9)
        model.askToLoadURL("http://127.0.0.1:9/dismissed")
        pending = try XCTUnwrap(model.pendingReplacement)
        model.dismissReplacement(pending.id)
        try await Task.sleep(nanoseconds: 50_000_000)
        XCTAssertNil(model.pendingReplacement, "a dismissal alone is a no")
        XCTAssertEqual(model.urlText, "http://127.0.0.1:9/dirty")

        model.askToLoadURL("http://127.0.0.1:9/older")
        let older = try XCTUnwrap(model.pendingReplacement)
        model.loadCurl("curl http://127.0.0.1:9/newer")
        model.dismissReplacement(older.id)
        try await Task.sleep(nanoseconds: 50_000_000)
        XCTAssertNotNil(model.pendingReplacement, "dismissing an older question leaves the newer one")
    }

    /// L1: the console tells the truth about whether it loaded or is waiting.
    @MainActor
    func testConsoleSaysWhetherItLoadedOrAsked() throws {
        let model = HTTPClientModel(id: UUID())
        defer { model.clearHistory() }
        XCTAssertEqual(model.explorer.loadIntoBuilder?("http://127.0.0.1:9/a"), true)
        makeDirty(model, port: 9)
        XCTAssertEqual(model.explorer.loadIntoBuilder?("http://127.0.0.1:9/b"), false)
        XCTAssertNotNil(model.pendingReplacement)
    }

    // MARK: Opening a .http file (D45)

    /// Nothing is written — no collection, no library setting, no reveal — until
    /// the question is answered yes; a no leaves no trace.
    @MainActor
    func testOpeningAFileWritesNothingUntilYes() throws {
        let (file, cleanup) = try httpFile("### File\nGET http://127.0.0.1:9/file\n", port: 9)
        defer { cleanup() }
        let defaults = UserDefaults.standard
        defaults.set("history", forKey: "httpSidebarContent")
        defaults.set("auto", forKey: "httpHistoryPlacement")
        let model = HTTPClientModel(id: UUID())
        defer { model.clearHistory() }
        makeDirty(model, port: 9)

        func untouched(_ step: String) {
            HTTPCollections.shared.reload()
            XCTAssertNil(HTTPCollections.shared.collection(containing: file), "\(step): collection added")
            XCTAssertEqual(defaults.string(forKey: "httpSidebarContent"), "history", step)
            XCTAssertEqual(defaults.string(forKey: "httpHistoryPlacement"), "auto", step)
            XCTAssertFalse(model.libraryRevealPending, step)
            XCTAssertNil(model.collectionID, step)
        }

        model.askToOpenFile(file, first: HTTPCollections.firstRequest(in: file))
        XCTAssertNotNil(model.pendingReplacement)
        untouched("while asking")
        model.pendingReplacement = nil
        untouched("after no")

        // As Files hands it over: standardized, which can differ from the library's URL.
        let fromFiles = URL(fileURLWithPath: file.path).standardizedFileURL
        model.askToOpenFile(fromFiles, first: HTTPCollections.firstRequest(in: fromFiles))
        try XCTUnwrap(model.pendingReplacement).perform()
        let collection = try XCTUnwrap(HTTPCollections.shared.collection(containing: file), "a yes adds it")
        XCTAssertEqual(model.collectionID, collection.id)
        XCTAssertEqual(model.urlText, "http://127.0.0.1:9/file")
        XCTAssertEqual(model.opened?.file, collection.files.first?.url,
                       "the file is opened as the library lists it, so its variables are found")
        XCTAssertEqual(defaults.string(forKey: "httpSidebarContent"), "collections")
        XCTAssertEqual(defaults.string(forKey: "httpHistoryPlacement"), "shown")
        XCTAssertTrue(model.libraryRevealPending, "the library is brought into view once")
        XCTAssertEqual(model.mode, .request)
    }

    /// A file with no request in it replaces nothing, so nothing is asked: the pane
    /// shows Requests, the library and a note, and the builder is left as it was.
    @MainActor
    func testAFileWithNoRequestIsShownHonestly() throws {
        let (file, cleanup) = try httpFile("# only a comment\n", port: 9)
        defer { cleanup() }
        let model = HTTPClientModel(id: UUID())
        defer { model.clearHistory() }
        makeDirty(model, port: 9)
        model.show(.siteExplorer())

        XCTAssertNil(HTTPCollections.firstRequest(in: file))
        model.askToOpenFile(file, first: nil)
        XCTAssertNil(model.pendingReplacement, "nothing is replaced, so nothing is asked")
        XCTAssertEqual(model.urlText, "http://127.0.0.1:9/dirty", "the builder is left as it was")
        XCTAssertEqual(model.mode, .request)
        XCTAssertTrue(model.libraryRevealPending)
        XCTAssertNotNil(model.collectionID)
        XCTAssertTrue(model.builderNote?.contains("routes.http") == true)
    }

    // MARK: Phase 3 — Network

    /// Every Network page is reached by one route, in its own pane, and showing a
    /// page reads, looks up and sends nothing (V22, V24).
    @MainActor
    func testNetworkPagesRouteWithoutSideEffects() {
        let a = HTTPClientModel(id: UUID())
        let b = HTTPClientModel(id: UUID())
        defer { a.clearHistory(); b.clearHistory() }
        XCTAssertEqual(a.networkDestination, .hostLookup, "Network opens on Host Lookup")
        for page in NetworkDestination.allCases {
            a.show(.network(page))
            XCTAssertEqual(a.mode, .lookup)
            XCTAssertEqual(a.networkDestination, page)
        }
        a.show(.network(.tunnels))
        a.show(.requests)
        a.show(.network())
        XCTAssertEqual(a.networkDestination, .tunnels, "coming back keeps the last page")
        XCTAssertEqual(WebStudioDestination(mode: .lookup), .network(), "the stored mode reads as Network")
        XCTAssertEqual(b.networkDestination, .hostLookup, "the other pane is untouched")
        XCTAssertTrue(a.networkInspector.snapshots.isEmpty && a.networkInspector.refreshing.isEmpty,
                      "no snapshot is read by navigating")
        XCTAssertFalse(a.lookup.isWorking)
        XCTAssertTrue(a.lookup.entries.isEmpty, "no lookup is made by navigating")
        XCTAssertNil(a.lastResponse, "nothing is sent")
    }

    @MainActor
    func testIPCalculatorToolsStayInTheirPane() {
        let a = HTTPClientModel(id: UUID())
        let b = HTTPClientModel(id: UUID())
        defer { a.clearHistory(); b.clearHistory() }
        let tools = a.networkInspector.address
        a.openInIPCalculator("192.0.2.1/24")
        XCTAssertTrue(tools.send([192, 0, 2, 1], to: .hexdump))
        XCTAssertEqual(tools.selected, .hexdump)
        XCTAssertEqual(tools.value(.hexdump, "input"), "C0 00 02 01")
        XCTAssertFalse(tools.send([192, 0, 2, 1], to: .asciiTable))
        XCTAssertEqual(tools.selected, .hexdump)
        tools.goHome()
        XCTAssertNil(tools.selected)
        XCTAssertEqual(tools.value(.ipAddress, "input"), "192.0.2.1/24")

        a.openInIPCalculator("2001:db8::1")
        let bytes: [UInt8] = [0x20, 0x01, 0x0d, 0xb8] + Array(repeating: 0, count: 11) + [1]
        XCTAssertTrue(tools.send(bytes, to: .hexdump))
        XCTAssertEqual(tools.value(.hexdump, "input"), "20 01 0D B8 00 00 00 00 00 00 00 00 00 00 00 01")
        XCTAssertTrue(tools.send(bytes, to: .base64))
        XCTAssertEqual(tools.selected, .base64)
        XCTAssertNil(b.networkInspector.address.selected)
        a.openInIPCalculator("192.0.2.2")
        XCTAssertNil(tools.selected, "incoming addresses must reveal the calculator")
        XCTAssertEqual(tools.value(.ipAddress, "input"), "192.0.2.2")
        XCTAssertNil(a.lastResponse)
        XCTAssertTrue(a.lookup.entries.isEmpty)
    }

    func testDisabledControlsAcrossEveryTheme() {
        for theme in AppThemes.all {
            for dark in [false, true] {
                let palette = theme.palette(dark: dark)
                XCTAssertGreaterThanOrEqual(ColorMath.contrast(palette.textSecondary, palette.surface), 4.5, theme.id)
                for ground in palette.grounds {
                    let icon = ColorMath.mix(ground, palette.textSecondary, PanelInk.disabledOpacity)
                    XCTAssertGreaterThanOrEqual(ColorMath.contrast(icon, ground), PanelInk.markContrast, theme.id)
                }
            }
        }
    }

    func testRemoteSearchExplainsLocalScope() {
        XCTAssertNil(PaletteFileScope.remote.scan)
        XCTAssertEqual(PaletteFileScope.remote.emptyMessage(query: "/notes", rankedFor: nil),
                       "File search is available in local terminals only.")
    }

    func testFloatingComposerOnlyReservesCoveredToolEdges() {
        let pane = CGRect(x: 10, y: 200, width: 360, height: 400)
        func inset(_ x: CGFloat, _ y: CGFloat, height: CGFloat = 90) -> CGFloat {
            ComposerCoverage.bottomInset(pane: pane, composer: CGRect(x: x, y: y, width: 300, height: height))
        }
        XCTAssertEqual(inset(100, 498), 108)
        XCTAssertEqual(inset(400, 498), 0)
        XCTAssertEqual(inset(100, 355), 0)
        XCTAssertEqual(inset(100, 600), 0)
        XCTAssertEqual(inset(100, 220, height: 380), 240)
        XCTAssertEqual(ComposerCoverage.bottomInset(pane: pane, composer: .zero), 0)
    }

    func testValidityLabelUsesSingularOnEitherSideOfExpiry() {
        XCTAssertEqual(CertificateChainView.validityLabel(days: -2), "expired 2 days ago")
        XCTAssertEqual(CertificateChainView.validityLabel(days: -1), "expired 1 day ago")
        XCTAssertEqual(CertificateChainView.validityLabel(days: 0), "0 days left")
        XCTAssertEqual(CertificateChainView.validityLabel(days: 1), "1 day left")
        XCTAssertEqual(CertificateChainView.validityLabel(days: 2), "2 days left")
    }

    func testSpaceShortcutRetainsWorkspaceSearch() throws {
        for term in ["New Space", "New workspace"] {
            let entries = ShortcutCatalog.groups(matching: term).flatMap(\.entries)
            let entry = try XCTUnwrap(entries.first { $0.id == "workspace.new" })
            XCTAssertEqual(entry.title, "New Space")
        }
    }

    @MainActor
    func testLaunchTerminalFallsBackForMissingOrStaleSelection() {
        let first = TerminalSession()
        let second = TerminalSession()
        let root = PaneNode(content: .split(.horizontal, [
            PaneNode(content: .terminal(first)), PaneNode(content: .terminal(second))
        ]))
        let tab = WorkspaceTab(customName: "Restore", root: root)
        XCTAssertEqual(WorkspaceStore.launchTerminal(in: tab, saved: nil), first.id)
        for index in [-1, 1, 2] {
            let saved: [String: Any] = ["tab": tab.id.uuidString, "index": index]
            XCTAssertEqual(WorkspaceStore.launchTerminal(in: tab, saved: saved), index == 1 ? second.id : first.id)
        }
        let unrelated: [String: Any] = ["tab": UUID().uuidString, "index": 1]
        XCTAssertEqual(WorkspaceStore.launchTerminal(in: tab, saved: unrelated), first.id)
    }

    func testIndividualCertificateNames() {
        XCTAssertEqual(CertificateExport.fileStem(name: "*.example.com", individual: true), "example.com-certificate")
        XCTAssertEqual(CertificateExport.fileStem(name: "*.example.com", individual: false), "wildcard.example.com")
        XCTAssertEqual(CertificateExport.fileStem(name: "api.example.com", individual: true), "api.example.com")
        XCTAssertEqual(CertificateExport.fileStem(name: "Test Root CA", individual: true), "Test Root CA")
        XCTAssertEqual(CertificateExport.fileStem(name: nil, individual: true), "certificate")
        XCTAssertEqual(CertificateExport.fileStem(name: "*.", individual: true), "certificate")
        XCTAssertEqual(CertificateExport.fileStem(name: "*.a/b:c", individual: true), "a-b-c-certificate")
        let long = CertificateExport.fileStem(name: "*." + String(repeating: "x", count: 100), individual: true)
        XCTAssertEqual(long.count, 80)
        XCTAssertTrue(long.hasSuffix("-certificate"))
    }

    @MainActor
    func testOverviewReusesLastConnectionWithoutSending() async throws {
        let server = try HTTPFixture()
        defer { server.stop() }
        let port = try await server.port()
        let model = HTTPClientModel(id: UUID())
        defer { model.clearHistory() }
        model.urlText = "http://127.0.0.1:\(port)/connection"
        model.send(settings: .shared)
        try await waitUntil("response available") { model.canShowLastConnection }
        model.show(.network(.overview))
        model.showLastConnection()
        XCTAssertEqual(model.mode, .request)
        XCTAssertEqual(model.responseTab, .connection)
        XCTAssertFalse(model.isBusy)
        XCTAssertEqual(server.requests, ["/connection"])
    }

    /// Overview’s View Connection goes to Response → Connection, and only when there
    /// is a response; Open in IP Calculator fills the input and looks nothing up.
    @MainActor
    func testLastConnectionAndIPCalculatorHandoff() {
        let a = HTTPClientModel(id: UUID())
        defer { a.clearHistory() }
        a.show(.network(.hostLookup))
        a.showLastConnection()
        XCTAssertEqual(a.mode, .lookup, "without a response it stays on Host Lookup")
        XCTAssertEqual(a.responseTab, .body)

        a.openInIPCalculator("192.0.2.10")
        XCTAssertEqual(a.mode, .lookup)
        XCTAssertEqual(a.networkDestination, .ipCalculator)
        XCTAssertEqual(a.networkInspector.address.value(.ipAddress, "input"), "192.0.2.10")
        XCTAssertTrue(a.lookup.entries.isEmpty && !a.lookup.isWorking, "nothing is looked up")
        XCTAssertNil(a.lastResponse)
    }

    /// The Network section may appear many times; it listens to macOS once (D39, V25).
    @MainActor
    func testNetworkObservationSubscribesOnce() {
        let model = NetworkInspectorModel()
        model.start()
        model.start()
        model.setRecording(true)
        let before = model.history.count
        // The post goes to the whole app, so it repeats what macOS last said rather
        // than inventing a change other listeners (Network Alerts) would act on.
        let current = NetworkWatch.shared.observation
        let path = NetworkWatch.Observation(at: Date(), status: current?.status ?? "Available",
                                            interfaces: current?.interfaces ?? [], capabilities: current?.capabilities ?? "")
        NotificationCenter.default.post(name: NetworkWatch.observedPath, object: path)
        XCTAssertEqual(model.history.count, before + 1, "one observation is recorded once")
        model.setRecording(false)
    }

    /// The Activity Log keeps its rules: gaps are marked, nothing is kept while
    /// paused, at most 100 entries, and Clear empties only this log (V25).
    @MainActor
    func testActivityLogRules() {
        let model = NetworkInspectorModel()
        model.recordHTTPFailure()
        XCTAssertTrue(model.history.isEmpty, "nothing is kept before recording")
        model.setRecording(true)
        XCTAssertEqual(model.history.last?.source, "Recording", "starting marks a gap")
        for _ in 0..<120 { model.recordHTTPFailure() }
        XCTAssertEqual(model.history.count, 100, "the log keeps the latest 100")
        XCTAssertEqual(model.history.last?.detail, "Request failed · timing unknown")
        model.setRecording(false)
        XCTAssertTrue(model.history.last?.detail.hasPrefix("Paused") == true, "pausing marks a gap")
        let paused = model.history.count
        model.recordHTTPFailure()
        XCTAssertEqual(model.history.count, paused, "nothing is kept while paused")
        model.clearHistory()
        XCTAssertTrue(model.history.isEmpty)
        XCTAssertFalse(model.recording, "clearing leaves recording as it was")
    }

    /// Hosting the Network shell on every page starts no lookup, read or tunnel.
    @MainActor
    func testNetworkShellPagesHaveNoSideEffects() {
        let a = HTTPClientModel(id: UUID())
        defer { a.clearHistory() }
        let tunnels = TunnelManager.shared.tunnels
        for width in [360.0, 640.0] {
            for page in NetworkDestination.allCases {
                a.show(.network(page))
                let view = NSHostingView(rootView: NetworkShellView(pane: a).environmentObject(AppSettings.shared))
                view.frame = NSRect(x: 0, y: 0, width: width, height: 480)
                view.layoutSubtreeIfNeeded()
            }
        }
        XCTAssertEqual(TunnelManager.shared.tunnels, tunnels)
        XCTAssertTrue(a.networkInspector.refreshing.isEmpty && a.networkInspector.snapshots.isEmpty)
        XCTAssertTrue(a.lookup.entries.isEmpty && !a.lookup.isWorking)
        XCTAssertFalse(PanelFit.networkMenu(width: 520))
        XCTAssertTrue(PanelFit.networkMenu(width: 519))
    }

    /// Network Alerts keeps its legacy key; Settings is its one switch (A25, V28).
    @MainActor
    func testNetworkAlertsKeepTheirPreference() throws {
        let suite = "ws.alerts.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        defaults.set(true, forKey: "networkHealthNotifications")
        let on = NetworkHealth(defaults: defaults, authorize: {}, notify: { _ in })
        XCTAssertTrue(on.enabled, "an existing on is read from the same key")
        on.setEnabled(false)
        XCTAssertEqual(defaults.object(forKey: "networkHealthNotifications") as? Bool, false)
        let view = NSHostingView(rootView: NetworkAlertsSection().environmentObject(AppSettings.shared))
        view.layoutSubtreeIfNeeded()
    }

    /// The Network Alerts link opens Connections at its section: the anchor is
    /// taken once, and a later request without one clears it (A36).
    @MainActor
    func testNetworkAlertsLinkCarriesItsAnchorOnce() {
        defer { _ = SettingsNavigator.take(); _ = SettingsNavigator.takeAnchor() }
        SettingsNavigator.request(.connections, anchor: .networkAlerts)
        XCTAssertEqual(SettingsNavigator.take(), .connections)
        XCTAssertEqual(SettingsNavigator.takeAnchor(), .networkAlerts)
        XCTAssertNil(SettingsNavigator.takeAnchor(), "taken once")
        SettingsNavigator.request(.connections, anchor: .networkAlerts)
        SettingsNavigator.request(.connections)
        XCTAssertNil(SettingsNavigator.takeAnchor(), "a newer request without an anchor replaces it")
    }
}
