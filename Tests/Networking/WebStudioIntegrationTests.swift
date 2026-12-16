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
}
