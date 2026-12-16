import Foundation
import XCTest
@testable import iTERMiNAL

/// Phase 6: extraction navigation. Grouping reads the same availability and counts
/// as before (V29), a stale selection falls back, and a confirmation sheet never
/// outlives the response it was about (V31, D54). Nothing here touches the network:
/// responses are built in memory.
final class WebStudioExtractionTests: XCTestCase {
    private func response(_ type: String, _ body: String, url: String = "http://127.0.0.1/x") -> HTTPResponseSummary {
        HTTPResponseSummary(statusCode: 200, headers: [HTTPHeaderField(name: "Content-Type", value: type)],
                            body: Data(body.utf8), finalURL: url, startedAt: Date(), duration: 0)
    }

    private func ready(_ response: HTTPResponseSummary,
                       service: (@MainActor (UUID?) -> OpenAICompatibleAssistant)? = nil) async throws -> PageExtractionModel {
        let model = service.map { PageExtractionModel(assistantService: $0) } ?? PageExtractionModel()
        model.attach(response)
        model.ensureExtracted()
        for _ in 0..<100 {
            if model.extraction != nil { return model }
            try await Task.sleep(nanoseconds: 50_000_000)
        }
        XCTFail("extraction did not finish")
        return model
    }

    private static let page = """
    <html><head><title>T</title></head><body><h1>Head</h1><p>Some words here.</p>
    <a href="/a">A</a><img src="/i.png" alt="i"><form action="/f"><input name="q"></form></body></html>
    """

    // MARK: Grouping (V29)

    func testHTMLGroupsOnlyApplicableCategories() async throws {
        let model = try await ready(response("text/html", Self.page))
        let result = try XCTUnwrap(model.extraction)
        let groups = model.navGroups(for: result)
        let titles = Dictionary(uniqueKeysWithValues: groups.map { ($0.group, $0.entries.map(\.title)) })
        XCTAssertTrue(titles[.content]?.contains("Readable Text") ?? false)
        XCTAssertTrue(titles[.content]?.contains("Headings") ?? false)
        XCTAssertTrue(titles[.resources]?.contains("Links") ?? false)
        XCTAssertTrue(titles[.resources]?.contains("Images") ?? false)
        XCTAssertFalse(titles[.resources]?.contains("Media") ?? false, "no media on this page, so none is offered")
        XCTAssertTrue(titles[.analysis]?.contains("Query") ?? false)
        XCTAssertNil(titles[.analysis]?.first { $0 == "AI Results" || $0 == "Crawl" }, "nothing asked or crawled yet")
        // The grouping is the chip list, regrouped: same sections, same counts.
        let flat = groups.flatMap(\.entries).map { "\($0.section.id):\($0.count ?? -1)" }.sorted()
        let chips = model.chips(for: result).filter { $0.section != .overview }.map { "\($0.section.id):\($0.count ?? -1)" }.sorted()
        XCTAssertEqual(flat, chips)
    }

    func testRecordsKeepTheirIdentityAndLiveInContent() async throws {
        let model = try await ready(response("application/json", #"[{"a":1},{"a":2}]"#))
        let result = try XCTUnwrap(model.extraction)
        XCTAssertNil(result.page)
        let entries = model.navGroups(for: result).first { $0.group == .content }?.entries ?? []
        XCTAssertEqual(entries.first?.section, .records(0))
        XCTAssertEqual(entries.first?.section.id, "records-0", "the id the rest of the app keys on")
        XCTAssertEqual(entries.first?.count, 2)
        XCTAssertEqual(model.section, .records(0), "a data response opens on its first record set")
    }

    func testDisplayTitlesDoNotChangeExportNames() {
        XCTAssertEqual(ExtractSection.text.title, "Text")
        XCTAssertEqual(ExtractSection.meta.title, "Meta")
        XCTAssertEqual(ExtractSection.structured.title, "Structured data")
        XCTAssertEqual(ExtractSection.resources.title, "Scripts & styles")
        XCTAssertEqual(PageExtractionModel.navigationTitle(for: .text, fallback: "Text"), "Readable Text")
        XCTAssertEqual(PageExtractionModel.navigationTitle(for: .records(3), fallback: "Rows"), "Rows")
    }

    // MARK: Selection

    func testAnUnavailableSelectionFallsBack() async throws {
        let model = try await ready(response("text/html", Self.page))
        model.select(.crawledPages)
        XCTAssertEqual(model.section, .crawledPages)
        model.ensureValidSelection()
        XCTAssertEqual(model.section, .overview, "a crawl is never an Extract section (Phase 7), so Overview")
        model.select(.links)
        model.ensureValidSelection()
        XCTAssertEqual(model.section, .links, "a valid selection is left alone")
    }

    func testSelectingResetsTheListState() async throws {
        let model = try await ready(response("text/html", Self.page))
        model.select(.links)
        model.filter = "a"
        model.selection = [1]
        model.select(.images)
        XCTAssertEqual(model.filter, "")
        XCTAssertTrue(model.selection.isEmpty)
    }

    // MARK: AI Extraction and a changing response (V31, D54)

    func testANewResponseCancelsAWaitingAskAndSaysSo() async throws {
        let model = try await ready(response("text/html", Self.page))
        let page = try XCTUnwrap(model.extraction?.page)
        model.askProposal = AskProposal(page: page, known: [], question: "q", workspaceID: nil)
        model.attach(response("text/html", "<html><body>other</body></html>", url: "http://127.0.0.1/y"))
        XCTAssertNil(model.askProposal, "a yes can no longer send the old page")
        XCTAssertNotNil(model.cancelledNotice)
        XCTAssertTrue(model.cancelledNotice?.contains("nothing was sent") ?? false)
        model.select(.overview)
        XCTAssertNil(model.cancelledNotice, "the notice goes with the next pick")
    }

    func testANewResponseCancelsAWaitingDownloadAndKeepsOneNotice() async throws {
        let model = try await ready(response("text/html", Self.page))
        let page = try XCTUnwrap(model.extraction?.page)
        let folder = URL(fileURLWithPath: "/tmp/ws-never-written")
        let plan = DownloadPlan.make(urls: ["http://127.0.0.1/i.png"], pageURL: "http://127.0.0.1/x", taken: [])
        model.pendingDownload = PendingDownload(plan: plan, baseFolder: folder, title: "Images", destination: folder,
                                                pageURL: "http://127.0.0.1/x")
        model.askProposal = AskProposal(page: page, known: [], question: "q", workspaceID: nil)
        model.showingDownloadProgress = true   // a batch already running is not a proposal (D65)
        model.attach(response("text/html", Self.page, url: "http://127.0.0.1/y"))
        XCTAssertNil(model.pendingDownload)
        XCTAssertNil(model.askProposal)
        let notice = try XCTUnwrap(model.cancelledNotice)
        XCTAssertTrue(notice.contains("AI Extraction") && notice.contains("download"), "both are named: \(notice)")
        XCTAssertTrue(model.showingDownloadProgress, "a download in flight carries on across responses (D65)")
    }

    func testAnAnswerOrCrawlThatGoesAwayLeavesAValidSelection() async throws {
        let model = try await ready(response("text/html", Self.page))
        for gone in [ExtractSection.ask, .askAnswer, .crawledPages] {
            model.select(gone)
            model.ensureValidSelection()
            XCTAssertEqual(model.section, .overview, "\(gone) is not offered, so Overview")
        }
    }

    func testAttachWithNothingWaitingLeavesNoNotice() async throws {
        let model = try await ready(response("text/html", Self.page))
        model.attach(response("text/html", Self.page, url: "http://127.0.0.1/z"))
        XCTAssertNil(model.cancelledNotice)
        XCTAssertNil(model.askProposal)
    }

    func testExtractionIdentityResolvesToItsWorkspace() {
        // The owner of the extraction model is what assistantWorkspace(for:) matches on (D26):
        // a model that no pane owns resolves to no workspace and so cannot borrow another's provider.
        let stray = PageExtractionModel()
        XCTAssertNil(WorkspaceStore.shared.assistantWorkspace(for: stray))
    }

    // MARK: Counting every request AI Extraction makes (V16, V31)

    /// A provider whose requests are counted. It answers over a stub session, so
    /// nothing leaves the machine.
    private final class CountingProvider {
        private static let lock = NSLock()
        private static var count = 0
        static var requests: Int { lock.withLock { count } }
        static func reset() { lock.withLock { count = 0 } }

        private final class Stub: URLProtocol {
            override class func canInit(with request: URLRequest) -> Bool { true }
            override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
            override func startLoading() {
                CountingProvider.lock.withLock { CountingProvider.count += 1 }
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

    @MainActor
    func testAIExtractionSendsNothingUntilConfirmedAndExactlyOnceAfter() async throws {
        CountingProvider.reset()
        let model = try await ready(response("text/html", Self.page), service: { _ in CountingProvider.service() })
        let page = try XCTUnwrap(model.extraction?.page)

        model.proposeAsk(question: "List the links")
        XCTAssertNotNil(model.askProposal, "opening AI Extraction only shows the sheet")
        XCTAssertEqual(CountingProvider.requests, 0, "opening sends nothing")

        model.askProposal = nil   // Cancel
        XCTAssertEqual(CountingProvider.requests, 0, "cancelling sends nothing")

        model.askProposal = AskProposal(page: page, known: [], question: "List the links", workspaceID: nil)
        model.attach(response("text/html", "<html><body>other</body></html>", url: "http://127.0.0.1/y"))
        model.confirmAsk(question: "List the links")   // a stale yes
        XCTAssertEqual(CountingProvider.requests, 0, "a new response cancels the confirmation; a late yes sends nothing")
        XCTAssertEqual(model.assistant.phase, .idle)

        let fresh = try await ready(response("text/html", Self.page), service: { _ in CountingProvider.service() })
        fresh.askProposal = AskProposal(page: try XCTUnwrap(fresh.extraction?.page), known: [], question: "List the links", workspaceID: nil)
        fresh.confirmAsk(question: "List the links")
        fresh.confirmAsk(question: "List the links")   // a double click
        for _ in 0..<100 where fresh.assistant.phase == .asking { try await Task.sleep(nanoseconds: 50_000_000) }
        XCTAssertEqual(CountingProvider.requests, 1, "exactly one request after confirming, and still one after a second confirm")
        XCTAssertNil(fresh.askProposal)
    }
}
