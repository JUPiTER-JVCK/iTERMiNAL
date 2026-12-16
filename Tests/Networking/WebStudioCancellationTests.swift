import Foundation
import XCTest
@testable import iTERMiNAL

/// Phase 11: a request that is cancelled before it has started must end, not hang.
///
/// CI once saw a crawl whose Stop, pressed right after Start, never took effect
/// (`testCrawlRowsGoByTheCrawlsPage` timed out waiting for it). The crawl's first
/// request is `/robots.txt`; a Stop at that moment cancels a Task that has not yet
/// reached `HTTPRequestExecutor`'s transfer. These tests pin both layers: the
/// executor on a Task that is already cancelled, and the crawl on Start → Stop in a row.
///
/// Loopback fixture only; history and draft stores point at a temporary folder; the
/// three crawl limits are put back. All data is synthetic.
final class WebStudioCancellationTests: XCTestCase {
    private var scratch: URL!
    private var savedHistoryRoot: URL!
    private var savedDraftRoot: URL!
    private var savedLimits: (Int, Int, Double)!

    private var settings: AppSettings { AppSettings.shared }

    override func setUpWithError() throws {
        scratch = FileManager.default.temporaryDirectory.appendingPathComponent("webstudio-cancel-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: scratch, withIntermediateDirectories: false)
        savedHistoryRoot = HTTPHistoryStore.rootDirectory
        savedDraftRoot = HTTPDraftStore.rootDirectory
        HTTPHistoryStore.rootDirectory = scratch.appendingPathComponent("HTTPHistory", isDirectory: true)
        HTTPDraftStore.rootDirectory = scratch.appendingPathComponent("HTTPDrafts", isDirectory: true)
        savedLimits = (settings.httpCrawlPages, settings.httpCrawlDepth, settings.httpCrawlDelay)
    }

    override func tearDownWithError() throws {
        settings.httpCrawlPages = savedLimits.0
        settings.httpCrawlDepth = savedLimits.1
        settings.httpCrawlDelay = savedLimits.2
        HTTPHistoryStore.rootDirectory = savedHistoryRoot
        HTTPDraftStore.rootDirectory = savedDraftRoot
        try? FileManager.default.removeItem(at: scratch)
    }

    @MainActor
    private func waitUntil(_ description: @autoclosure () -> String, timeout: TimeInterval, _ condition: () -> Bool) async throws -> Bool {
        let deadline = Date().addingTimeInterval(timeout)
        while !condition() && Date() < deadline { try await Task.sleep(nanoseconds: 20_000_000) }
        let ok = condition()
        if !ok { XCTFail("Timed out waiting for \(description())") }
        return ok
    }

    /// A Task that is already cancelled when it asks for a page gets "cancelled"
    /// back promptly — whatever order the cancel handler and the transfer start in.
    @MainActor
    func testARequestCancelledBeforeItStartsEndsAsCancelled() async throws {
        let server = try HTTPFixture()
        defer { server.stop() }
        let base = "http://127.0.0.1:\(try await server.port())"
        let spec = HTTPRequestSpec(method: .get, url: base + "/robots.txt", headers: [], body: nil)
        let appSettings = settings

        for round in 1...40 {
            var outcome: String?
            let task = Task.detached { () -> Void in
                // Only goes on once the cancel has landed, so the request is made
                // by a Task that is cancelled from its first instruction.
                while !Task.isCancelled { await Task.yield() }
                let text: String
                do {
                    _ = try await HTTPRequestExecutor().execute(spec, settings: appSettings, sameOriginRedirectsOnly: true)
                    text = "completed"
                } catch HTTPClientError.cancelled {
                    text = "cancelled"
                } catch {
                    text = "failed: \(error)"
                }
                await MainActor.run { outcome = text }
            }
            task.cancel()
            guard try await waitUntil("round \(round): the cancelled request to end", timeout: 3, { outcome != nil }) else { return }
            XCTAssertNotEqual(outcome, "completed", "round \(round)")
            XCTAssertTrue(outcome == "cancelled" || outcome?.hasPrefix("failed") == true, "round \(round): \(outcome ?? "nil")")
        }
    }

    /// The cancel lands while the request is being set up — at a different moment
    /// each round, from before it starts to well into the transfer. Whenever it
    /// lands, the request ends (as cancelled, or already done), never hangs.
    @MainActor
    func testACancelRacingTheStartAlwaysEnds() async throws {
        let server = try HTTPFixture()
        defer { server.stop() }
        let base = "http://127.0.0.1:\(try await server.port())"
        let spec = HTTPRequestSpec(method: .get, url: base + "/robots.txt", headers: [], body: nil)
        let appSettings = settings

        for round in 0..<400 {
            var outcome: String?
            let task = Task.detached { () -> Void in
                let text: String
                do {
                    _ = try await HTTPRequestExecutor().execute(spec, settings: appSettings, sameOriginRedirectsOnly: true)
                    text = "completed"
                } catch HTTPClientError.cancelled {
                    text = "cancelled"
                } catch {
                    text = "failed: \(error)"
                }
                await MainActor.run { outcome = text }
            }
            // 0 to 1.9 ms in 100 µs steps, so the cancel meets every stage of the start.
            try await Task.sleep(nanoseconds: UInt64(round % 20) * 100_000)
            task.cancel()
            guard try await waitUntil("round \(round): the request to end", timeout: 3, { outcome != nil }) else { return }
            // Whatever it ended as, it ended; only a hang is a failure here.
            XCTAssertNotNil(outcome, "round \(round)")
        }
    }

    /// Stop right after Start — before robots.txt has come back — ends the crawl
    /// every time, and leaves it ready to be cleared and started again.
    @MainActor
    func testStopRightAfterStartAlwaysEnds() async throws {
        settings.httpCrawlPages = 25
        settings.httpCrawlDepth = 2
        settings.httpCrawlDelay = 0.5
        let limits = CrawlLimits(maxPages: 25, maxDepth: 2, delay: 0.5)
        let server = try HTTPFixture()
        defer { server.stop() }
        let base = "http://127.0.0.1:\(try await server.port())"
        let model = HTTPClientModel(id: UUID())
        defer { model.clearHistory() }

        let before = model.responseSerial
        model.method = .get
        model.urlText = base + "/crawl/start"
        model.send(settings: settings)
        guard try await waitUntil("the start page", timeout: 10, { !model.isBusy && model.responseSerial > before }) else { return }
        model.extraction.ensureExtracted()
        guard try await waitUntil("the page read", timeout: 10, { model.extraction.extraction?.page != nil }) else { return }

        for round in 1...30 {
            XCTAssertTrue(model.proposeCrawl(settings: settings), "round \(round): asked")
            let proposal = try XCTUnwrap(model.crawl.proposal)
            XCTAssertTrue(model.confirmCrawl(proposal.id, limits: limits, settings: settings), "round \(round): started")
            model.crawl.stop()
            let crawler = model.crawl.crawler
            guard try await waitUntil(
                "round \(round): the crawl to end (phase \(crawler.phase))", timeout: 5, { !crawler.isActive }
            ) else { return }
            XCTAssertFalse(crawler.isIdle, "round \(round): a stopped crawl keeps its results on show")
            XCTAssertTrue(model.crawl.clear(), "round \(round): cleared")
        }
    }
}
