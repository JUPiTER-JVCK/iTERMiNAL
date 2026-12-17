import AppKit
import SwiftUI
import XCTest
@testable import iTERMiNAL

/// O1: the Params editor. The URL text is the only copy of a request's query,
/// so these check what the rest of the app sees: the prepared URL, a `.http`
/// file, and that editing and showing the rows never sends anything. Loopback
/// fixture, synthetic data only. Runs only in the `ui-qa/mirror.sh` copy.
final class WebStudioParamsTests: XCTestCase {
    private let oddURLs = [
        "https://example.test/p?a=1&a=2&a=1",
        "https://example.test/p?a&b=&c=%zz&d=%41%2",
        "https://example.test/p?q=a+b;c=d&r=%20",
        "https://example.test/p?{{key}}={{value}}#frag?x=1",
        "https://example.test/p?&&a=1&",
        "https://[::1]:8080/p?a=caf%C3%A9",
    ]

    /// An edit that changes nothing must not change what would be sent.
    func testNoOpEditsLeavePreparedURLUnchanged() throws {
        for url in oddURLs {
            var items = HTTPQueryItems(parsing: url)
            for index in items.rows.indices {
                items.setName(HTTPQueryItems.display(items.rows[index].name), at: index)
                items.setValue(HTTPQueryItems.display(items.rows[index].value), at: index)
            }
            XCTAssertEqual(items.text, url, "a no-op edit changed \(url)")
            XCTAssertEqual(HTTPMessage.normalizedURL(from: items.text),
                           HTTPMessage.normalizedURL(from: url), "the prepared URL changed for \(url)")
        }
    }

    /// Editing one row prepares a URL that differs only in that row.
    func testEditingOneRowChangesOnlyThatRowInThePreparedURL() throws {
        var items = HTTPQueryItems(parsing: "https://example.test/p?a=1&b=2&a=3#f")
        items.setValue("x y&z", at: 1)
        XCTAssertEqual(items.text, "https://example.test/p?a=1&b=x%20y%26z&a=3#f")
        let prepared = try XCTUnwrap(HTTPMessage.normalizedURL(from: items.text))
        let query = URLComponents(url: prepared, resolvingAgainstBaseURL: false)?.queryItems
        XCTAssertEqual(query?.map(\.name), ["a", "b", "a"])
        XCTAssertEqual(query?.map { $0.value ?? "" }, ["1", "x y&z", "3"])
    }

    /// A `.http` file written with an edited URL reads back with the same URL.
    func testHTTPFileRoundTripKeepsTheURL() throws {
        for url in oddURLs where !url.contains("#") {
            let lines = HTTPFile.render(method: "GET", url: url, headers: [], body: nil)
            let file = HTTPFile(text: lines.joined(separator: "\n") + "\n")
            XCTAssertEqual(file.requests.first?.url, url, "the .http round trip changed \(url)")
        }
    }

    /// Showing the rows, and editing them through the model's URL, sends nothing.
    @MainActor
    func testShowingAndEditingParamsSendsNothing() async throws {
        let server = try HTTPFixture()
        defer { server.stop() }
        let base = "http://127.0.0.1:\(try await server.port())"
        let model = HTTPClientModel(id: UUID())
        defer { model.clearHistory() }
        model.urlText = base + "/params?a=1&b=2"

        let theme = Theme.current(for: .light, themeID: AppThemes.defaultID)
        let host = NSHostingView(rootView: HTTPParamsEditorView(model: model, theme: theme)
            .frame(width: 420, height: 300))
        host.sizingOptions = []
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 420, height: 300),
                              styleMask: [.borderless], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.alphaValue = 0
        window.ignoresMouseEvents = true
        window.contentView = host
        window.orderFrontRegardless()
        defer { window.orderOut(nil); window.contentView = nil; window.close() }

        // Edits made the way the rows make them, then a moment for any send to happen.
        var items = HTTPQueryItems(parsing: model.urlText)
        items.setValue("changed", at: 0)
        items.append(name: "c", value: "3")
        items.remove(at: 1)
        model.urlText = items.text
        RunLoop.main.run(until: Date().addingTimeInterval(0.6))

        XCTAssertEqual(model.urlText, base + "/params?a=changed&c=3")
        XCTAssertFalse(model.isSending)
        XCTAssertNil(model.lastResponse)
        XCTAssertTrue(server.requests.isEmpty, "the Params editor sent a request: \(server.requests)")
    }
}
