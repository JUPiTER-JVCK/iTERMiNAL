import AppKit
import Foundation
import SwiftUI
import XCTest
@testable import iTERMiNAL

/// Phase 4: the Requests library keeps every stored preference it has always used
/// (V04). Showing the library, any section of it, or the pane at any width reads
/// those values and never rewrites them; an unknown value is shown as a safe one.
///
/// Load-versus-send for history and collections is covered per route by
/// `WebStudioNavigationTests` (Phase 2). The four keys are put back after each test.
final class WebStudioLibraryTests: XCTestCase {
    private static let keys = ["httpSidebarContent", "httpHistoryPlacement", "httpLibraryWidth", "httpCacheSendCookies"]
    private var kept: [String: Any] = [:]

    override func setUp() {
        kept = [:]
        for key in Self.keys { if let value = UserDefaults.standard.object(forKey: key) { kept[key] = value } }
    }

    override func tearDown() {
        for key in Self.keys {
            if let value = kept[key] { UserDefaults.standard.set(value, forKey: key) }
            else { UserDefaults.standard.removeObject(forKey: key) }
        }
    }

    private func stored() -> [String: String] {
        var values: [String: String] = [:]
        for key in Self.keys { values[key] = UserDefaults.standard.object(forKey: key).map { "\($0)" } ?? "<none>" }
        return values
    }

    @MainActor
    private func host<V: View>(_ view: V, width: CGFloat, height: CGFloat = 520) {
        let hosting = NSHostingView(rootView: view
            .environmentObject(AppSettings.shared)
            .environmentObject(WorkspaceStore.shared))
        // In a window, off screen, so onAppear and ViewThatFits run as they do in use.
        let window = NSWindow(contentRect: NSRect(x: -4000, y: -4000, width: width, height: height),
                              styleMask: [.borderless], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        hosting.sizingOptions = []
        window.contentView = hosting
        window.orderFrontRegardless()
        hosting.layoutSubtreeIfNeeded()
        RunLoop.main.run(until: Date().addingTimeInterval(0.3))
        window.orderOut(nil)
        window.contentView = nil
    }

    func testStoredValuesReadBackAndUnknownOnesFallBack() {
        XCTAssertEqual(HTTPLibrarySection(stored: "collections"), .collections)
        XCTAssertEqual(HTTPLibrarySection(stored: "history"), .history)
        XCTAssertEqual(HTTPLibrarySection(stored: "cache"), .cache)
        XCTAssertEqual(HTTPLibrarySection(stored: nil), .history, "the baseline default")
        XCTAssertEqual(HTTPLibrarySection(stored: "Collections"), .history, "stored values are exact")
        XCTAssertEqual(HTTPLibraryPlacement(stored: "hidden"), .hidden)
        XCTAssertEqual(HTTPLibraryPlacement(stored: "sideways"), .auto, "what the pane lays out with (PanelFit.library)")
        XCTAssertEqual(HTTPLibrarySection.allCases.map(\.title), ["Collections", "Request History", "Browser Visits"])
    }

    /// Every section, and a value no version wrote, is shown without being rewritten.
    @MainActor
    func testShowingTheLibraryWritesNothing() {
        let model = HTTPClientModel(id: UUID())
        defer { model.clearHistory() }
        for value in ["collections", "history", "cache", "from-a-later-version"] {
            UserDefaults.standard.set(value, forKey: "httpSidebarContent")
            let before = stored()
            host(HTTPSidebarView(model: model), width: 260)
            XCTAssertEqual(stored(), before, "showing \(value) changed a stored preference")
        }
    }

    /// The pane at a drawer width, at the boundary, and wide, under every placement
    /// (and an unknown one), with a library width past its limits: nothing is written.
    @MainActor
    func testThePaneAtAnyWidthWritesNothing() {
        let model = HTTPClientModel(id: UUID())
        defer { model.clearHistory() }
        UserDefaults.standard.set(9_999.0, forKey: "httpLibraryWidth")
        for placement in ["auto", "shown", "hidden", "bogus"] {
            UserDefaults.standard.set(placement, forKey: "httpHistoryPlacement")
            for width in [360.0, 600.0, 601.0, 900.0] {
                let before = stored()
                host(HTTPClientPaneView(model: model), width: width)
                XCTAssertEqual(stored(), before, "\(placement) at \(width)")
            }
        }
        XCTAssertEqual(UserDefaults.standard.double(forKey: "httpLibraryWidth"), 9_999,
                       "a width past the limit is clamped where it is used, not rewritten")
    }

    /// Browser Visits sends no cookies unless asked, and showing it does not set the key.
    @MainActor
    func testBrowserVisitCookiesStayOptIn() {
        UserDefaults.standard.removeObject(forKey: "httpCacheSendCookies")
        let model = HTTPClientModel(id: UUID())
        defer { model.clearHistory() }
        host(HTTPCacheListView(model: model), width: 300)
        XCTAssertNil(UserDefaults.standard.object(forKey: "httpCacheSendCookies"))
        XCTAssertFalse(UserDefaults.standard.bool(forKey: "httpCacheSendCookies"))
    }
}
