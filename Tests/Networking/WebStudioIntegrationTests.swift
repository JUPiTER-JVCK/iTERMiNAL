import AppKit
import SwiftUI
import XCTest
@testable import iTERMiNAL

/// Phase 9: cross-panel, API, archive and security checks that close the
/// integration gate's open items (PROGRESS Phase 6 and Phase 8 hand-offs,
/// DECISIONS A55–A58). Loopback fixture, synthetic secrets only; history and
/// drafts in a temporary folder. Runs only in the `ui-qa/mirror.sh` copy.
final class WebStudioIntegrationTests: XCTestCase {
    private var scratch: URL!
    private var savedHistoryRoot: URL!
    private var savedDraftRoot: URL!

    private var settings: AppSettings { AppSettings.shared }

    override func setUpWithError() throws {
        scratch = FileManager.default.temporaryDirectory.appendingPathComponent("webstudio-integration-\(UUID().uuidString)")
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

    @MainActor
    private func waitUntil(_ description: String, timeout: TimeInterval = 10, _ condition: () -> Bool) async throws {
        let deadline = Date().addingTimeInterval(timeout)
        while !condition() && Date() < deadline { try await Task.sleep(nanoseconds: 30_000_000) }
        if !condition() { XCTFail("Timed out waiting for \(description)") }
    }

    private func pause(_ seconds: Double) async throws {
        try await Task.sleep(nanoseconds: UInt64(seconds * 1_000_000_000))
    }

    // MARK: A55 / D44, V30 — the http.sent event

    /// One redacted event per send. A split pane's event carries no Space (the
    /// API finds it by pane); the shared panel's carries the Space selected when
    /// it sent, so a client scoped to that Space receives it and one scoped to
    /// another Space does not. Loading and navigating publish nothing.
    @MainActor
    func testHTTPSentIsRedactedOncePerSendAndScopedToItsSpace() async throws {
        let server = try HTTPFixture()
        defer { server.stop() }
        let base = "127.0.0.1:\(try await server.port())"
        let current = try XCTUnwrap(WorkspaceStore.shared.currentWorkspace, "the mirror app has no workspace")

        var events: [APIEvent] = []
        let subscriber = UUID()
        EventBus.shared.subscribe(id: subscriber, to: ["http.sent"]) { events.append($0) }
        defer { EventBus.shared.unsubscribe(id: subscriber) }
        try await pause(0.1)

        // The shared panel's scope (a second model on the same fixed ID; its
        // history goes to the temporary folder).
        let panel = HTTPClientModel(id: HTTPClientModel.sidePanelHistoryID)
        defer { panel.clearHistory() }
        panel.method = .get
        panel.urlText = "http://user:synthetic-pw@\(base)/text?token=synthetic-token"
        panel.send(settings: settings)
        try await waitUntil("the panel's event") { events.count == 1 }
        let sent = try XCTUnwrap(events.first)
        XCTAssertEqual(sent.data["pane"] as? String, HTTPClientModel.sidePanelHistoryID.uuidString)
        XCTAssertEqual(sent.data["status"] as? Int, 200)
        let url = try XCTUnwrap(sent.data["url"] as? String)
        XCTAssertFalse(url.contains("synthetic-pw") || url.contains("synthetic-token"), "unredacted URL in the event: \(url)")
        XCTAssertEqual(sent.workspaceID, current.id)
        XCTAssertTrue(APIRouter.shared.permits(sent, in: current.id), "the selected Space's client must receive it")
        XCTAssertFalse(APIRouter.shared.permits(sent, in: UUID()), "another Space's client must not receive it")
        XCTAssertTrue(APIRouter.shared.permits(sent, in: nil), "an unscoped client receives every event")
        for other in WorkspaceStore.shared.workspaces where other.id != current.id {
            XCTAssertFalse(APIRouter.shared.permits(sent, in: other.id), "Space \(other.id) received the panel's event")
        }

        // A split pane: no Space attached, the payload is the same shape.
        let split = HTTPClientModel(id: UUID())
        defer { split.clearHistory() }
        split.method = .get
        split.urlText = "http://\(base)/text"
        split.send(settings: settings)
        try await waitUntil("the split pane's event") { events.count == 2 }
        XCTAssertNil(events[1].workspaceID)
        XCTAssertEqual(Set(events[1].data.keys), ["pane", "method", "url", "status"])

        // Navigation and loads publish nothing.
        for destination in [WebStudioDestination.network(), .siteExplorer(.console), .response(.headers), .requests] {
            split.show(destination)
        }
        split.askToLoadURL("http://\(base)/other")
        try await pause(0.5)
        XCTAssertEqual(events.count, 2, "navigation or a load published http.sent")
        XCTAssertEqual(server.requests, ["/text?token=synthetic-token", "/text"])

        // Review M1: the Space is the one selected when the panel *sent*. Switch
        // Space while a slow answer is on its way; the event keeps the first.
        let store = WorkspaceStore.shared
        let elsewhere = WorkspaceTab(root: PaneNode(content: .http(HTTPClientModel(id: UUID()))))
        let other = Workspace(name: "ws-switch-test", tabs: [elsewhere])
        let selected = store.selectedTabID
        store.workspaces.append(other)
        defer {
            store.selectedTabID = selected
            store.workspaces.removeAll { $0 === other }
        }
        panel.urlText = "http://\(base)/slow"
        panel.send(settings: settings)
        try await pause(0.2)
        store.selectedTabID = elsewhere.id
        XCTAssertTrue(store.currentWorkspace === other, "the test could not switch Space")
        try await waitUntil("the slow event", timeout: 10) { events.count == 3 }
        XCTAssertEqual(events[2].workspaceID, current.id, "the event went to the Space selected when it came back")
        XCTAssertFalse(APIRouter.shared.permits(events[2], in: other.id))
    }

    // MARK: A56 / D59 — certificate files

    /// An export into a folder that cannot be written says so; the #HEX copy is
    /// one private file at a time.
    func testCertificateExportFailuresSurfaceAndHexKeepsOneFile() throws {
        let locked = scratch.appendingPathComponent("locked", isDirectory: true)
        try FileManager.default.createDirectory(at: locked, withIntermediateDirectories: false)
        try FileManager.default.setAttributes([.posixPermissions: 0o500], ofItemAtPath: locked.path)
        defer { try? FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: locked.path) }
        XCTAssertNotNil(CertificateFiles.write(Data("synthetic".utf8), to: locked.appendingPathComponent("a.pem")),
                        "a failed export must report a problem")
        XCTAssertNil(CertificateFiles.write(Data("synthetic".utf8), to: scratch.appendingPathComponent("a.pem")))

        let folder = scratch.appendingPathComponent("hex", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: false)
        let first = try CertificateFiles.bytesFile(for: Data([0x30, 0x03, 0x02, 0x01, 0x01]), in: folder)
        let second = try CertificateFiles.bytesFile(for: Data([0x30, 0x03, 0x02, 0x01, 0x02]), in: folder)
        XCTAssertFalse(FileManager.default.fileExists(atPath: first.path), "the previous #HEX copy was left behind")
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: folder.path), [second.lastPathComponent])
        let mode = try FileManager.default.attributesOfItem(atPath: second.path)[.posixPermissions] as? Int
        XCTAssertEqual(mode, 0o600)
        try? FileManager.default.removeItem(at: second)
    }

    // MARK: A58 — moving a pane to another host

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

    /// Every question waiting for a yes is dropped, with one notice, when the
    /// pane moves into or out of a window of its own; nothing is requested, and
    /// what was already running carries on. Closes Phase 2 L5 and Phase 7 L7
    /// for host moves.
    @MainActor
    func testMovingToAnotherHostDropsEveryOpenQuestionAndNothingRunning() async throws {
        let server = try HTTPFixture()
        defer { server.stop() }
        let base = "http://127.0.0.1:\(try await server.port())"
        let model = HTTPClientModel(id: UUID())
        defer { model.clearHistory() }
        try await fetch(model, base + "/crawl/start")
        let page = try XCTUnwrap(model.extraction.extraction?.page)

        XCTAssertTrue(model.proposeCrawl(settings: settings))
        model.extraction.askProposal = AskProposal(page: page, known: [], question: "q", workspaceID: nil)
        let plan = DownloadPlan.make(urls: [base + "/crawl/p1"], pageURL: base + "/crawl/start", taken: [])
        model.extraction.pendingDownload = PendingDownload(plan: plan, baseFolder: scratch, title: "Links",
                                                           destination: scratch, pageURL: base + "/crawl/start")
        model.method = .post
        model.bodyText = "unsent edit"
        XCTAssertTrue(model.holdsUnsentWork)
        model.askToLoadURL(base + "/other")
        XCTAssertNotNil(model.pendingReplacement, "the load asks first")
        let sent = server.requests

        model.hostChanged()

        XCTAssertNil(model.crawl.proposal)
        XCTAssertNil(model.extraction.askProposal)
        XCTAssertNil(model.extraction.pendingDownload)
        XCTAssertNil(model.pendingReplacement)
        XCTAssertEqual(model.bodyText, "unsent edit", "the builder was not replaced")
        let notice = try XCTUnwrap(model.extraction.cancelledNotice)
        XCTAssertTrue(notice.hasPrefix("Web Studio moved to another window")
                      && notice.contains("crawl") && notice.contains("AI Extraction") && notice.contains("download"), notice)
        XCTAssertTrue(model.crawl.notice?.contains("moved") == true)
        XCTAssertTrue(model.builderNote?.contains("not replaced") == true)
        try await pause(0.5)
        XCTAssertEqual(server.requests, sent, "dropping the questions requested something")

        // A crawl that runs carries on across a move.
        XCTAssertTrue(model.proposeCrawl(settings: settings))
        let proposal = try XCTUnwrap(model.crawl.proposal)
        let limits = CrawlLimits(maxPages: 4, maxDepth: 1, delay: 0.3)
        XCTAssertTrue(model.confirmCrawl(proposal.id, limits: limits, settings: settings))
        let seed = model.crawl.seed?.id
        let crawler = model.crawl.crawler
        model.hostChanged()
        XCTAssertTrue(crawler === model.crawl.crawler)
        XCTAssertEqual(model.crawl.seed?.id, seed)
        try await waitUntil("the crawl to end", timeout: 30) { !crawler.isActive && !crawler.isIdle }
        XCTAssertGreaterThan(crawler.results.pages.count, 1, "the crawl was stopped by the move")

        // A send in flight carries on and completes once.
        let before = model.responseSerial
        model.method = .get
        model.urlText = base + "/text"
        model.send(settings: settings)
        model.hostChanged()
        try await waitUntil("the send") { !model.isBusy && model.responseSerial > before }
        XCTAssertEqual(model.responseSerial, before + 1)
        XCTAssertEqual(server.requests.filter { $0 == "/text" }.count, 1)
    }

    // MARK: V29 — formats, exports and downloads from Extract

    @MainActor
    private func sendAndRead(_ model: HTTPClientModel, _ url: String) async throws {
        let before = model.responseSerial
        model.method = .get
        model.urlText = url
        model.send(settings: settings)
        try await waitUntil("a response from \(url)") { !model.isBusy && model.responseSerial > before }
        model.extraction.ensureExtracted()
        try await waitUntil("\(url) read") {
            if case .working = model.extraction.phase { return false }
            return true
        }
    }

    /// CSV becomes records; plain text, binary and an empty page each offer only
    /// what they have, and a selection is always one that is offered.
    @MainActor
    func testExtractOffersOnlyWhatEachFormatHas() async throws {
        let server = try HTTPFixture()
        defer { server.stop() }
        let base = "http://127.0.0.1:\(try await server.port())"
        let model = HTTPClientModel(id: UUID())
        defer { model.clearHistory() }

        try await sendAndRead(model, base + "/csv")
        let csv = try XCTUnwrap(model.extraction.extraction, "CSV was not read")
        let records = model.extraction.chips(for: csv).filter { if case .records = $0.section { return true }; return false }
        XCTAssertEqual(records.first?.count, 3, "three CSV rows")
        XCTAssertFalse(model.extraction.navGroups(for: csv).isEmpty)
        model.extraction.select(.links)   // not offered for CSV
        model.extraction.ensureValidSelection()
        XCTAssertTrue(model.extraction.chips(for: csv).map(\.section).contains(model.extraction.section))
        // Export: the records render and are named after the host, not the label.
        let table = try XCTUnwrap(model.extraction.table(for: .records(0), in: csv))
        let rendered = ResultExport.render(table.rows, columns: table.columns, as: .csv)
        XCTAssertTrue(rendered.contains("alpha") && rendered.contains("gamma"), rendered)
        let name = model.extraction.exportName(section: .records(0), ext: "csv")
        XCTAssertTrue(name.hasPrefix("127.0.0.1-") && name.hasSuffix(".csv"), name)

        for path in ["/text", "/binary"] {
            try await sendAndRead(model, base + path)
            if let result = model.extraction.extraction {
                let offered = model.extraction.chips(for: result).map(\.section)
                XCTAssertFalse(offered.contains(.links) || offered.contains(.images), "\(path) offers page lists")
                model.extraction.ensureValidSelection()
                XCTAssertTrue(offered.isEmpty || offered.contains(model.extraction.section), "\(path): \(model.extraction.section)")
            }
        }

        try await sendAndRead(model, base + "/empty")
        let empty = try XCTUnwrap(model.extraction.extraction)
        XCTAssertNotNil(empty.page)
        let sections = model.extraction.chips(for: empty).map(\.section)
        XCTAssertEqual(sections.filter { $0 != .query }, [.overview, .text], "an empty page offers no empty lists")
        XCTAssertEqual(model.extraction.navGroups(for: empty).map(\.group), [.content] + (sections.contains(.query) ? [.analysis] : []))
        XCTAssertEqual(server.requests.count, 4, "reading and selecting requested nothing")
    }

    /// Download: proposing requests nothing; a yes fetches each file exactly once.
    @MainActor
    func testDownloadsRequestNothingUntilConfirmedThenEachFileOnce() async throws {
        let server = try HTTPFixture()
        defer { server.stop() }
        let base = "http://127.0.0.1:\(try await server.port())"
        let model = HTTPClientModel(id: UUID())
        defer { model.clearHistory() }
        try await fetch(model, base + "/crawl/start")
        let before = server.requests

        model.extraction.prepareDownload(urls: [base + "/crawl/p1", base + "/crawl/p2"], title: "Links", settings: settings)
        var pending = try XCTUnwrap(model.extraction.pendingDownload)
        let folder = scratch.appendingPathComponent("downloads", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: false)
        pending.baseFolder = folder
        pending.destination = folder
        model.extraction.pendingDownload = pending
        try await pause(0.5)
        XCTAssertEqual(server.requests, before, "proposing a download requested something")

        model.extraction.confirmDownload(settings: settings)
        try await waitUntil("the download", timeout: 15) { !model.extraction.downloader.isRunning && server.requests.count >= before.count + 2 }
        try await pause(0.3)
        XCTAssertEqual(Array(server.requests.dropFirst(before.count)).sorted(), ["/crawl/p1", "/crawl/p2"])
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: folder.path).count, 2)
        model.extraction.confirmDownload(settings: settings)   // nothing pending: nothing more
        try await pause(0.3)
        XCTAssertEqual(server.requests.count, before.count + 2)
    }

    // MARK: V16 — row actions from Extract and from a crawl

    /// Open in Browser opens and requests nothing; Load replaces and sends
    /// nothing; Fetch sends exactly once, from a clean and from a just-sent
    /// builder, for Extract's rows and a crawl's rows alike. A crawl's seed is
    /// not moved by the response its row fetched (A10).
    @MainActor
    func testRowActionsLoadFetchAndOpenFromExtractAndCrawlRows() async throws {
        let server = try HTTPFixture()
        defer { server.stop() }
        let base = "http://127.0.0.1:\(try await server.port())"
        let model = HTTPClientModel(id: UUID())
        defer { model.clearHistory() }
        var opened: [String] = []
        model.extraction.openInBrowser = { opened.append($0) }
        try await fetch(model, base + "/crawl/start")

        func count(_ path: String) -> Int { server.requests.filter { $0 == path }.count }

        // Extract's rows.
        model.extraction.open(base + "/crawl/p1")
        XCTAssertEqual(opened, [base + "/crawl/p1"])
        model.extraction.request(base + "/crawl/p2", send: false)
        XCTAssertEqual(model.urlText, base + "/crawl/p2")
        model.extraction.request(base + "/crawl/p3", send: true)
        try await waitUntil("the Fetch") { !model.isBusy && count("/crawl/p3") == 1 }
        try await pause(0.3)
        XCTAssertEqual(count("/crawl/p1"), 0, "Open in Browser requested the page itself")
        XCTAssertEqual(count("/crawl/p2"), 0, "Load sent")
        XCTAssertEqual(count("/crawl/p3"), 1, "Fetch sent other than once")

        // A crawl's rows go through the same model.
        try await fetch(model, base + "/crawl/start")
        XCTAssertTrue(model.proposeCrawl(settings: settings))
        let proposal = try XCTUnwrap(model.crawl.proposal)
        XCTAssertTrue(model.confirmCrawl(proposal.id, limits: CrawlLimits(maxPages: 4, maxDepth: 1, delay: 0.3), settings: settings))
        let crawler = model.crawl.crawler
        try await waitUntil("the crawl", timeout: 30) { !crawler.isActive && !crawler.isIdle }
        let seed = model.crawl.seed
        let crawled = try XCTUnwrap(crawler.results.pages.map(\.url).first { !$0.hasSuffix("/crawl/start") },
                                    "no crawled page to act on: \(crawler.results.pages.map(\.url))")
        let path = String(crawled[crawled.range(of: "/crawl/")!.lowerBound...])
        let atStart = count(path)
        model.extraction.request(crawled, send: false)
        try await pause(0.3)
        XCTAssertEqual(count(path), atStart, "Load from a crawl row sent")
        model.extraction.request(crawled, send: true)
        try await waitUntil("the crawl row's Fetch") { !model.isBusy && count(path) == atStart + 1 }
        try await pause(0.3)
        XCTAssertEqual(count(path), atStart + 1)
        XCTAssertEqual(model.crawl.seed?.id, seed?.id, "the Fetch's response moved the crawl's seed")
        XCTAssertEqual(model.crawl.seed?.pageURL, seed?.pageURL)
    }

    // MARK: V08 — a send that completes elsewhere

    /// A slow response that arrives while another destination is shown, and
    /// after the pane moved host, lands once and moves nobody.
    @MainActor
    func testASlowResponseLandsOnceWhileElsewhere() async throws {
        let server = try HTTPFixture()
        defer { server.stop() }
        let base = "http://127.0.0.1:\(try await server.port())"
        let model = HTTPClientModel(id: UUID())
        defer { model.clearHistory() }
        let before = model.responseSerial
        model.method = .get
        model.urlText = base + "/slow"
        model.send(settings: settings)
        XCTAssertTrue(model.isSending)
        model.show(.network(.interfaces))
        model.hostChanged()
        model.show(.siteExplorer(.console))
        try await waitUntil("the slow response", timeout: 10) { !model.isBusy }
        XCTAssertEqual(model.responseSerial, before + 1)
        XCTAssertEqual(model.lastResponse?.statusCode, 200)
        XCTAssertEqual(model.mode, .explore, "a response arriving moved the pane")
        XCTAssertEqual(model.explorerDestination, .console)
        XCTAssertEqual(model.networkDestination, .interfaces)
        XCTAssertEqual(server.requests, ["/slow"])
        model.send(settings: settings)
        model.cancelInFlightRequest()
        try await pause(2.0)
        XCTAssertEqual(model.responseSerial, before + 1, "a cancelled send still delivered a response")
    }

    /// An error response and huge headers are shown as they are, with nothing
    /// more requested.
    @MainActor
    func testErrorsAndHugeHeadersAreShownWithoutMoreRequests() async throws {
        let server = try HTTPFixture()
        defer { server.stop() }
        let base = "http://127.0.0.1:\(try await server.port())"
        let model = HTTPClientModel(id: UUID())
        defer { model.clearHistory() }
        try await sendAndRead(model, base + "/error")
        XCTAssertEqual(model.lastResponse?.statusCode, 500)
        try await sendAndRead(model, base + "/big-headers")
        XCTAssertEqual(model.lastResponse?.headers.filter { $0.name.hasPrefix("X-Big-") }.count, 60)
        model.responseTab = .headers
        XCTAssertEqual(server.requests, ["/error", "/big-headers"])
    }

    // MARK: V11 — secrets across a draft reload and a history reload

    /// Synthetic secrets never reach the draft or history files; a reloaded
    /// draft and a reloaded history entry both come back with the credential
    /// row switched off and a note, so neither can send the mask.
    @MainActor
    func testSecretsNeitherPersistNorReloadEnabled() async throws {
        let server = try HTTPFixture()
        defer { server.stop() }
        let base = "http://127.0.0.1:\(try await server.port())"
        let id = UUID()
        let first = HTTPClientModel(id: id)
        defer { first.clearHistory() }
        first.method = .post
        first.urlText = base + "/text?token=synthetic-url-secret"
        first.headerFields = [HTTPHeaderField(name: "Authorization", value: "Bearer synthetic-header-secret")]
        first.bodyText = "password=synthetic-body-secret"
        try await pause(1.6)   // the draft's one-second debounce
        first.send(settings: settings)
        try await waitUntil("the send") { !first.isBusy && first.lastResponse != nil }
        try await pause(0.3)

        // Nothing of the secrets on disk.
        var written = ""
        if let walker = FileManager.default.enumerator(at: scratch, includingPropertiesForKeys: nil) {
            while let file = walker.nextObject() as? URL {
                guard !file.hasDirectoryPath else { continue }
                written += String(decoding: (try? Data(contentsOf: file)) ?? Data(), as: UTF8.self)
            }
        }
        XCTAssertFalse(written.isEmpty, "nothing was written: the test cannot see the stores")
        for secret in ["synthetic-header-secret", "synthetic-url-secret", "synthetic-body-secret"] {
            XCTAssertFalse(written.contains(secret), "\(secret) was written to disk")
        }

        // A reloaded draft: the credential row is off, with a note.
        let reopened = HTTPClientModel(id: id)
        let draftRow = try XCTUnwrap(reopened.headerFields.first { $0.name == "Authorization" })
        XCTAssertFalse(draftRow.isEnabled)
        XCTAssertNotNil(reopened.builderNote)

        // A reloaded history entry: masked on disk, switched off in the builder (A57).
        let entry = try XCTUnwrap(reopened.history.first)
        XCTAssertTrue(entry.headers.first { $0.name == "Authorization" }?.value.contains(HTTPRedaction.mask) == true)
        reopened.loadFromHistory(entry)
        XCTAssertEqual(reopened.headerFields.first { $0.name == "Authorization" }?.isEnabled, false)
        XCTAssertTrue(reopened.builderNote?.contains(HTTPRedaction.mask) == true)
        XCTAssertEqual(server.requests.count, 1, "reloading sent something")
    }

    // MARK: V13 — a Browser network entry into a shared panel holding work

    /// The shared panel asks before replacing unsent work, from every mode, and
    /// a no leaves it as it was; nothing is sent either way.
    @MainActor
    func testANetworkEntryAsksTheSharedPanelFromEveryMode() async throws {
        let panel = WorkspaceStore.shared.panelHTTPClient
        try XCTSkipIf(panel.pendingReplacement != nil || panel.isBusy, "the mirror's shared panel is busy")
        let before = (panel.method, panel.urlText, panel.headerFields, panel.bodyText, panel.mode, panel.builderNote)
        defer {
            (panel.method, panel.urlText, panel.headerFields, panel.bodyText, panel.mode, panel.builderNote) = before
        }
        for mode in [HTTPPaneMode.request, .explore, .lookup] {
            panel.mode = mode
            panel.method = .post
            panel.urlText = "http://127.0.0.1:9/unsent"
            panel.bodyText = "unsent \(mode)"
            XCTAssertTrue(panel.holdsUnsentWork)
            NetworkEntryActions.sendToHTTPClient(NetworkEntry(source: .fetch, method: "GET", url: "http://127.0.0.1:9/captured"))
            XCTAssertNotNil(panel.pendingReplacement, "no question from \(mode)")
            XCTAssertEqual(panel.urlText, "http://127.0.0.1:9/unsent", "replaced without asking from \(mode)")
            panel.pendingReplacement = nil   // No
            XCTAssertEqual(panel.bodyText, "unsent \(mode)")
            XCTAssertFalse(panel.isSending)
        }
        try await pause(1.4)   // the draft's debounce lands in the temporary folder
    }

    // MARK: V03 — pruning through the store

    /// The store's own prune keeps every live pane's scope and the side panel's,
    /// and removes an orphan's (stores redirected to the temporary folder).
    @MainActor
    func testTheStorePrunesOnlyOrphanScopes() throws {
        let store = WorkspaceStore.shared
        let pane = HTTPClientModel(id: UUID())
        let space = Workspace(name: "ws-prune-test", tabs: [WorkspaceTab(root: PaneNode(content: .http(pane)))])
        store.workspaces.append(space)
        defer { store.workspaces.removeAll { $0 === space } }
        let entry = HTTPHistoryEntry(id: UUID(), sentAt: Date(), method: "GET", url: "http://127.0.0.1:9/x",
                                     headers: [], body: nil, statusCode: 200, errorDescription: nil)
        let orphan = UUID()
        for scope in [pane.id, HTTPClientModel.sidePanelHistoryID, orphan] {
            HTTPHistoryStore.append(entry, scope: scope)
            HTTPDraftStore.save(HTTPDraft(url: "http://127.0.0.1:9/x"), scope: scope)
        }
        store.pruneOrphanedHTTPHistory()
        XCTAssertEqual(HTTPHistoryStore.loadAll(scope: pane.id).count, 1, "a live pane's history was pruned")
        XCTAssertEqual(HTTPHistoryStore.loadAll(scope: HTTPClientModel.sidePanelHistoryID).count, 1)
        XCTAssertNotNil(HTTPDraftStore.load(scope: pane.id))
        XCTAssertTrue(HTTPHistoryStore.loadAll(scope: orphan).isEmpty, "the orphan's history was kept")
        XCTAssertNil(HTTPDraftStore.load(scope: orphan))
    }

    // MARK: V31 — AI Extraction in two Spaces

    /// Each pane's AI Extraction goes to its own Space's provider, the shared
    /// panel's to the selected Space; moving around the pane keeps a proposal and
    /// sends nothing; a yes sends once, to the provider the sheet named.
    @MainActor
    func testAIExtractionGoesToItsOwnSpacesProvider() async throws {
        let server = try HTTPFixture()
        defer { server.stop() }
        let base = "http://127.0.0.1:\(try await server.port())"
        var asked: [UUID?] = []
        let service: @MainActor (UUID?) -> OpenAICompatibleAssistant = { id in
            asked.append(id)
            return CountingAssistant.service()
        }
        CountingAssistant.reset()
        let a = HTTPClientModel(id: UUID(), assistantService: service)
        let b = HTTPClientModel(id: UUID(), assistantService: service)
        defer { a.clearHistory(); b.clearHistory() }
        let store = WorkspaceStore.shared
        let spaceA = Workspace(name: "ws-ai-A", tabs: [WorkspaceTab(root: PaneNode(content: .http(a)))])
        let spaceB = Workspace(name: "ws-ai-B", tabs: [WorkspaceTab(root: PaneNode(content: .http(b)))])
        store.workspaces.append(contentsOf: [spaceA, spaceB])
        defer { store.workspaces.removeAll { $0 === spaceA || $0 === spaceB } }

        XCTAssertTrue(store.assistantWorkspace(for: a.extraction) === spaceA)
        XCTAssertTrue(store.assistantWorkspace(for: b.extraction) === spaceB)
        XCTAssertTrue(store.assistantWorkspace(for: store.panelHTTPClient.extraction) === store.currentWorkspace,
                      "the shared panel belongs to the selected Space")

        try await fetch(a, base + "/crawl/start")
        try await fetch(b, base + "/crawl/start")
        a.extraction.proposeAsk(question: "List the links")
        b.extraction.proposeAsk(question: "List the links")
        XCTAssertEqual(a.extraction.askProposal?.workspaceID, spaceA.id)
        XCTAssertEqual(b.extraction.askProposal?.workspaceID, spaceB.id)

        for destination in [WebStudioDestination.network(), .siteExplorer(.crawl), .requests, .response(.extract)] {
            a.show(destination)
        }
        XCTAssertNotNil(a.extraction.askProposal, "moving around the pane dropped the question")
        XCTAssertEqual(CountingAssistant.requests, 0, "moving around the pane sent something")

        a.extraction.confirmAsk(question: "List the links")
        for _ in 0..<100 where a.extraction.assistant.phase == .asking { try await pause(0.05) }
        XCTAssertEqual(CountingAssistant.requests, 1)
        XCTAssertEqual(asked, [spaceA.id], "A's question went to another Space's provider")
        b.extraction.askProposal = nil   // B said no
        try await pause(0.3)
        XCTAssertEqual(CountingAssistant.requests, 1, "a no sent something")
    }

    /// Counts AI requests over a stub session; nothing leaves the machine.
    private final class CountingAssistant {
        private static let lock = NSLock()
        private static var count = 0
        static var requests: Int { lock.withLock { count } }
        static func reset() { lock.withLock { count = 0 } }

        private final class Stub: URLProtocol {
            override class func canInit(with request: URLRequest) -> Bool { true }
            override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
            override func startLoading() {
                CountingAssistant.lock.withLock { CountingAssistant.count += 1 }
                let json = #"{"choices":[{"message":{"content":"[]"}}],"usage":{"prompt_tokens":1,"completion_tokens":1}}"#
                let response = HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: "HTTP/1.1", headerFields: nil)!
                client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
                client?.urlProtocol(self, didLoad: Data(json.utf8))
                client?.urlProtocolDidFinishLoading(self)
            }
            override func stopLoading() {}
        }

        @MainActor static func service() -> OpenAICompatibleAssistant {
            OpenAICompatibleAssistant(review: { $0 }, session: { _ in
                let configuration = URLSessionConfiguration.ephemeral
                configuration.protocolClasses = [Stub.self]
                return URLSession(configuration: configuration)
            }, access: { try AssistantAccess(baseURL: "http://127.0.0.1:11434/v1", model: "fixture", localOnly: true) })
        }
    }

    // MARK: V37, V38 — settings defaults and the archive's HTTP subset

    /// Reset Preferences puts back every HTTP default and leaves Network Alerts
    /// alone (D51); the archive carries exactly the nine HTTP settings it always
    /// has, and no history, draft, response or secret.
    @MainActor
    func testResetAndArchiveKeepTheirHTTPContract() throws {
        let health = NetworkHealth.shared.enabled
        // Put back what Reset changes, so later tests keep the mirror's settings.
        let kept = PreferencesArchive(settings: settings)
        defer { kept.apply(to: settings) }
        settings.httpRequestTimeout = 77
        settings.httpCrawlPages = 7
        settings.httpImagePreviews = true
        settings.resetToDefaults()
        XCTAssertEqual(settings.httpRequestTimeout, 30)
        XCTAssertEqual(settings.httpFollowRedirects, true)
        XCTAssertEqual(settings.httpMaxResponseBytes, 10_000_000)
        XCTAssertEqual(settings.httpMaxDownloadMB, 250)
        XCTAssertEqual(settings.httpImagePreviews, false)
        XCTAssertEqual(settings.httpCrawlPages, 25)
        XCTAssertEqual(settings.httpCrawlDepth, 2)
        XCTAssertEqual(settings.httpCrawlDelay, 1)
        XCTAssertEqual(NetworkHealth.shared.enabled, health, "Reset Preferences changed Network Alerts")

        let data = try JSONEncoder().encode(PreferencesArchive(settings: settings))
        let object = try XCTUnwrap(try JSONSerialization.jsonObject(with: data) as? [String: Any])
        let http = Set(object.keys.filter { $0.lowercased().hasPrefix("http") })
        XCTAssertEqual(http, ["httpRequestTimeout", "httpFollowRedirects", "httpMaxResponseBytes",
                              "httpRecordDiscoveredLinks", "httpMaxDownloadMB", "httpImagePreviews",
                              "httpCrawlPages", "httpCrawlDepth", "httpCrawlDelay"])
        let text = String(decoding: data, as: UTF8.self).lowercased()
        for word in ["history", "draft", "response", "secret", "httpcollection", "httpsidebar", "cookies"] {
            XCTAssertFalse(text.contains("\"\(word)"), "the archive gained a \(word) key")
        }
    }

    // MARK: V24–V27 — Network pages in a real window

    /// With the shell in a window (so its pages appear for real), visiting every
    /// page at both layouts reads, refreshes, tests and starts nothing.
    @MainActor
    func testNetworkPagesInAWindowStartNothing() async throws {
        let model = HTTPClientModel(id: UUID())
        defer { model.clearHistory() }
        let tunnels = TunnelManager.shared.tunnels
        let saved = SavedTunnelRunner.shared.states
        let host = NSHostingView(rootView: NetworkShellView(pane: model)
            .environmentObject(settings)
            .environmentObject(WorkspaceStore.shared)
            .frame(maxWidth: .infinity, maxHeight: .infinity))
        host.sizingOptions = []
        let window = NSWindow(contentRect: NSRect(x: -4000, y: -4000, width: 640, height: 480),
                              styleMask: [.borderless], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.alphaValue = 0
        window.ignoresMouseEvents = true
        window.contentView = host
        window.orderFrontRegardless()
        defer { window.orderOut(nil); window.contentView = nil; window.close() }
        for width in [360.0, 640.0] {
            window.setContentSize(NSSize(width: width, height: 480))
            for page in NetworkDestination.allCases {
                model.show(.network(page))
                try await pause(0.15)
            }
        }
        XCTAssertTrue(model.networkInspector.refreshing.isEmpty, "a page refreshed on its own")
        XCTAssertTrue(model.networkInspector.snapshots.isEmpty, "a page read a snapshot on its own")
        XCTAssertTrue(model.lookup.entries.isEmpty && !model.lookup.isWorking, "a lookup ran on its own")
        XCTAssertEqual(TunnelManager.shared.tunnels, tunnels)
        XCTAssertEqual(SavedTunnelRunner.shared.states, saved, "a saved tunnel changed")
    }
}
