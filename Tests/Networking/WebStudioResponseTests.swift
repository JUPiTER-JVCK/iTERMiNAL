import AppKit
import Foundation
import SwiftUI
import XCTest
@testable import iTERMiNAL

/// Phase 5: the response workspace. Headers keep every line as it came (V17), the
/// tabs only change what is shown (V18, V21) and Data eligibility is unchanged (V19).
/// Every request goes to a local `HTTPFixture`; nothing leaves the machine.
final class WebStudioResponseTests: XCTestCase {
    private func field(_ name: String, _ value: String) -> HTTPHeaderField {
        HTTPHeaderField(name: name, value: value)
    }

    // MARK: Search and copy (V17)

    func testFilterKeepsOrderAndRepeats() {
        let headers = [field("Set-Cookie", "a=1"), field("Content-Type", "text/html"),
                       field("Set-Cookie", "b=2"), field("X-Empty", "")]
        XCTAssertEqual(ResponseHeaderFilter.filter(headers, query: ""), headers, "no search shows every line")
        XCTAssertEqual(ResponseHeaderFilter.filter(headers, query: "   "), headers, "a blank search shows every line")
        XCTAssertEqual(ResponseHeaderFilter.filter(headers, query: "set-cookie").map(\.value), ["a=1", "b=2"],
                       "both repeats, in order")
        XCTAssertEqual(ResponseHeaderFilter.filter(headers, query: "B=2").map(\.name), ["Set-Cookie"], "values match, any case")
        XCTAssertEqual(ResponseHeaderFilter.filter(headers, query: "content-type: text").map(\.name), ["Content-Type"],
                       "a search can read like the line")
        XCTAssertEqual(ResponseHeaderFilter.filter(headers, query: "x-empty").map(\.value), [""], "an empty value is found by name")
        XCTAssertEqual(ResponseHeaderFilter.filter(headers, query: "nothing-like-this"), [], "a miss shows nothing")
    }

    func testFilterReadsUnicodeAndAccents() {
        let headers = [field("X-Name", "Café Ünïcode ✓"), field("X-Other", "plain")]
        XCTAssertEqual(ResponseHeaderFilter.filter(headers, query: "cafe").map(\.name), ["X-Name"])
        XCTAssertEqual(ResponseHeaderFilter.filter(headers, query: "ÜNÏ").map(\.name), ["X-Name"])
        XCTAssertEqual(ResponseHeaderFilter.filter(headers, query: "✓").map(\.name), ["X-Name"])
    }

    func testCopyTextAndCount() {
        let headers = [field("Set-Cookie", "a=1"), field("Set-Cookie", "b=2"), field("X-Empty", "")]
        XCTAssertEqual(ResponseHeaderFilter.text(headers), "Set-Cookie: a=1\nSet-Cookie: b=2\nX-Empty: ")
        XCTAssertEqual(ResponseHeaderFilter.countLabel(shown: 3, total: 3), "3 headers")
        XCTAssertEqual(ResponseHeaderFilter.countLabel(shown: 1, total: 3), "1 of 3 headers")
        XCTAssertEqual(ResponseHeaderFilter.countLabel(shown: 1, total: 1), "1 header")
        XCTAssertEqual(ResponseHeaderFilter.countLabel(shown: 0, total: 0), "0 headers")
    }

    // MARK: A real response (V17, V18, V21)

    /// One send, one request; the headers arrive in order with both Set-Cookie
    /// lines; every tab shows the same response and none of them sends again.
    @MainActor
    func testHeadersArriveAsSentAndTabsNeverResend() async throws {
        let server = try HTTPFixture()
        defer { server.stop() }
        let port = try await server.port()
        let model = HTTPClientModel(id: UUID())
        defer { model.clearHistory() }
        model.urlText = "http://127.0.0.1:\(port)/headers"
        model.send(settings: AppSettings.shared)
        try await waitUntil("the response") { !model.isSending }
        let response = try XCTUnwrap(model.lastResponse, model.lastError?.localizedDescription ?? "")

        // What the transport gives (A39): URLSession joins a repeated header into
        // one value, in the order sent, and the executor sorts by name. Pinned so
        // a change to either is seen, and so the view's note stays true.
        let names = response.headers.map { $0.name.lowercased() }
        XCTAssertEqual(names, names.sorted(), "sorted by name")
        let cookies = response.headers.filter { $0.name.lowercased() == "set-cookie" }.map(\.value)
        XCTAssertEqual(cookies, ["a=1; Path=/, b=2; Path=/"], "both values kept, joined, in the order sent")
        XCTAssertEqual(response.headers.first { $0.name.lowercased() == "x-long" }?.value.count, 2_000)
        XCTAssertEqual(response.headers.first { $0.name.lowercased() == "x-empty" }?.value, "")
        XCTAssertEqual(ResponseHeaderFilter.filter(response.headers, query: "b=2").map { $0.name.lowercased() }, ["set-cookie"],
                       "the second value is still found")

        let view = NSHostingView(rootView: HTTPResponseView(model: model, compareResponses: {})
            .environmentObject(AppSettings.shared)
            .frame(width: 640, height: 400))
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 640, height: 400),
                              styleMask: [.borderless], backing: .buffered, defer: false)
        window.contentView = view
        defer { window.contentView = nil }
        let historyCount = model.history.count
        for tab in HTTPResponseTab.allCases + [.body] {
            model.show(.response(tab))
            view.layoutSubtreeIfNeeded()
            try await Task.sleep(nanoseconds: 60_000_000)
            XCTAssertEqual(model.responseTab, tab)
            XCTAssertEqual(model.lastResponse, response, "\(tab) keeps the same response")
        }
        XCTAssertEqual(model.history.count, historyCount, "switching tabs adds no history")
        XCTAssertEqual(server.requests, ["/headers"], "exactly one request for one send")
    }

    // MARK: Data eligibility (V19)

    func testInspectDataEligibilityIsUnchanged() {
        func response(_ type: String?, _ body: Data = Data("{}".utf8)) -> HTTPResponseSummary {
            HTTPResponseSummary(statusCode: 200, headers: type.map { [field("Content-Type", $0)] } ?? [],
                                body: body, finalURL: "http://127.0.0.1/x", startedAt: Date(), duration: 0)
        }
        XCTAssertEqual(HTTPResponseView.dataFormat(of: response("application/json")), .json)
        XCTAssertEqual(HTTPResponseView.dataFormat(of: response("application/x-ndjson")), .jsonLines)
        XCTAssertEqual(HTTPResponseView.dataFormat(of: response("application/yaml")), .yaml)
        XCTAssertEqual(HTTPResponseView.dataFormat(of: response("application/toml")), .toml)
        XCTAssertNil(HTTPResponseView.dataFormat(of: response("text/html")))
        XCTAssertNil(HTTPResponseView.dataFormat(of: response(nil)))
        XCTAssertNil(HTTPResponseView.dataFormat(of: response("application/json", Data())), "an empty body")
        XCTAssertNil(HTTPResponseView.dataFormat(of: response("application/json", Data(count: DataParsing.maxBytes + 1))),
                     "a body over the Data panel's limit")
    }

    @MainActor
    private func waitUntil(_ description: String, timeout: TimeInterval = 8, _ condition: () -> Bool) async throws {
        let deadline = Date().addingTimeInterval(timeout)
        while !condition() && Date() < deadline { try await Task.sleep(nanoseconds: 30_000_000) }
        if !condition() { XCTFail("Timed out waiting for \(description)") }
    }
}
