import AppKit
import SwiftUI
import XCTest
@testable import iTERMiNAL

/// Phase 8: the Extract tab sits in a scroll view of its own so a very short
/// pane can still reach its footer (A50), and the lists inside must still scroll.
/// A wheel event over the Links list must move it. Two controls show the method
/// works (it moves a plain scroll view and not a disabled one).
///
/// This guards "Extract's lists scroll"; it is not a test of review C1, which it
/// also passes with the reviewer's modifiers restored. The nested control below
/// is what showed C1 does not happen on macOS 26.7.3: an outer
/// `.scrollDisabled(true)` does not stop an inner scroll view.
///
/// The view is hosted in a transparent window that ignores the real mouse, at the
/// screen's origin so a synthetic wheel event's point lands where it is aimed;
/// `sendEvent` then routes it as AppKit routes a real one. Nothing takes over the
/// real mouse or keyboard.
/// Loopback fixture, synthetic pages, history and drafts in a temporary folder.
final class WebStudioLayoutTests: XCTestCase {
    private var scratch: URL!
    private var savedHistoryRoot: URL!
    private var savedDraftRoot: URL!

    private var settings: AppSettings { AppSettings.shared }

    override func setUpWithError() throws {
        scratch = FileManager.default.temporaryDirectory.appendingPathComponent("webstudio-layout-\(UUID().uuidString)")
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

    private func settle(_ seconds: Double) {
        RunLoop.main.run(until: Date().addingTimeInterval(seconds))
    }

    private func scrollViews(in view: NSView) -> [NSScrollView] {
        ((view as? NSScrollView).map { [$0] } ?? []) + view.subviews.flatMap(scrollViews)
    }

    /// A few wheel notches down over `point` (window coordinates), stamped with
    /// the window under the pointer and delivered through `sendEvent`, the way
    /// AppKit routes a real wheel event to the view under it.
    @MainActor
    private func wheel(at point: NSPoint, in window: NSWindow, host: NSView) throws {
        let screen = window.convertPoint(toScreen: point)
        let primary = NSScreen.screens.first?.frame.height ?? 0
        let event = try XCTUnwrap(CGEvent(scrollWheelEvent2Source: nil, units: .pixel, wheelCount: 1,
                                          wheel1: -60, wheel2: 0, wheel3: 0))
        event.location = CGPoint(x: screen.x, y: primary - screen.y)
        for field in [CGEventField.mouseEventWindowUnderMousePointer,
                      CGEventField.mouseEventWindowUnderMousePointerThatCanHandleThisEvent] {
            event.setIntegerValueField(field, value: Int64(window.windowNumber))
        }
        let ns = try XCTUnwrap(NSEvent(cgEvent: event))
        window.sendEvent(ns)
    }

    /// A52: a Web Studio pop-out is never smaller than Web Studio docked; every
    /// other panel keeps the shared pop-out minimum.
    func testWebStudioPopsOutNoSmallerThanItDocks() {
        let dock = SidePanel.http.dockMinimum
        XCTAssertEqual(SidePanel.http.popOutMinimum, CGSize(width: dock.width, height: dock.height))
        XCTAssertEqual(SidePanel.http.popOutMinimum, CGSize(width: 360, height: 340))
        for panel in SidePanel.allCases where panel != .http {
            XCTAssertNil(panel.popOutMinimum, "\(panel) changed its pop-out minimum")
        }
    }

    /// Review R1 F1: the window itself keeps the pop-out minimum. A window handed
    /// a smaller remembered size grows to it; a larger one is left alone; another
    /// panel's 320×200 floor is unchanged.
    @MainActor
    func testAPopOutWindowGrowsToItsMinimum() {
        let webStudio = CGSize(width: SidePanel.http.dockMinimum.width,
                               height: SidePanel.http.dockMinimum.height + WindowChrome.topBarHeight)
        XCTAssertEqual(webStudio, CGSize(width: 360, height: 384))
        func window(_ width: CGFloat, _ height: CGFloat) -> NSWindow {
            let window = NSWindow(contentRect: NSRect(x: -4000, y: -4000, width: width, height: height),
                                  styleMask: [.titled, .resizable], backing: .buffered, defer: true)
            window.isReleasedWhenClosed = false
            return window
        }
        let small = window(320, 200)
        PopOutWindowMinimum.enforce(webStudio, on: small)
        let grown = small.contentRect(forFrameRect: small.frame).size
        XCTAssertGreaterThanOrEqual(grown.width, 360)
        XCTAssertGreaterThanOrEqual(grown.height, 384)
        XCTAssertEqual(small.contentMinSize, NSSize(width: 360, height: 384))

        let large = window(800, 600)
        PopOutWindowMinimum.enforce(webStudio, on: large)
        XCTAssertEqual(large.contentRect(forFrameRect: large.frame).size, NSSize(width: 800, height: 600))

        let other = window(320, 200)
        PopOutWindowMinimum.enforce(CGSize(width: 320, height: 200), on: other)
        XCTAssertEqual(other.contentRect(forFrameRect: other.frame).size, NSSize(width: 320, height: 200))
        for each in [small, large, other] { each.close() }
    }

    /// Control: the same wheel event moves a plain SwiftUI scroll view, so a
    /// failure below is about Extract, not about how the event is sent.
    @MainActor
    func testTheWheelEventMovesAPlainScrollView() throws {
        let host = NSHostingView(rootView: ScrollView {
            VStack(alignment: .leading) { ForEach(0..<50, id: \.self) { Text("Line \($0)") } }
                .frame(maxWidth: .infinity, alignment: .leading)
        })
        host.sizingOptions = []
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 200, height: 120),
                              styleMask: [.borderless], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        // At the screen's origin, so an event's screen point is its window point;
        // transparent and deaf to the real mouse, so nothing shows or is taken over.
        window.alphaValue = 0
        window.ignoresMouseEvents = true
        window.contentView = host
        window.orderFrontRegardless()
        defer { window.orderOut(nil); window.contentView = nil; window.close() }
        settle(0.5)
        let list = try XCTUnwrap(scrollViews(in: host).first { $0.frame.height > 40 })
        let before = list.contentView.bounds.origin.y
        try wheel(at: list.convert(NSPoint(x: list.bounds.midX, y: list.bounds.midY), to: nil), in: window, host: host)
        settle(0.8)
        XCTAssertNotEqual(list.contentView.bounds.origin.y, before, "the wheel event moved nothing: the method is broken")
    }

    /// Control: the same event does not move a scroll view with scrolling
    /// disabled, so the test above can tell a disabled list from a live one.
    @MainActor
    func testTheWheelEventRespectsScrollDisabled() throws {
        let host = NSHostingView(rootView: ScrollView {
            VStack(alignment: .leading) { ForEach(0..<50, id: \.self) { Text("Line \($0)") } }
                .frame(maxWidth: .infinity, alignment: .leading)
        }.scrollDisabled(true))
        host.sizingOptions = []
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 200, height: 120),
                              styleMask: [.borderless], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.alphaValue = 0
        window.ignoresMouseEvents = true
        window.contentView = host
        window.orderFrontRegardless()
        defer { window.orderOut(nil); window.contentView = nil; window.close() }
        settle(0.5)
        let list = try XCTUnwrap(scrollViews(in: host).first { $0.frame.height > 40 })
        try wheel(at: list.convert(NSPoint(x: list.bounds.midX, y: list.bounds.midY), to: nil), in: window, host: host)
        settle(0.8)
        XCTAssertEqual(list.contentView.bounds.origin.y, 0, "a disabled scroll view moved: the method cannot see disabling")
    }

    /// Review C1's premise, alone: an outer scroll view with scrolling disabled
    /// around an inner one. On macOS 26.7.3 the inner one still scrolls. If a
    /// later macOS changes that, this fails, and C1 becomes real again for any
    /// view that disables an outer scroll view around a list.
    @MainActor
    func testAnOuterScrollDisabledLeavesAnInnerScrollViewScrolling() throws {
        let host = NSHostingView(rootView: ScrollView {
            ScrollView {
                VStack(alignment: .leading) { ForEach(0..<50, id: \.self) { Text("Line \($0)") } }
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .frame(height: 100)
        }.scrollDisabled(true))
        host.sizingOptions = []
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 200, height: 120),
                              styleMask: [.borderless], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.alphaValue = 0
        window.ignoresMouseEvents = true
        window.contentView = host
        window.orderFrontRegardless()
        defer { window.orderOut(nil); window.contentView = nil; window.close() }
        settle(0.5)
        let inner = try XCTUnwrap(scrollViews(in: host).first {
            $0.frame.height > 40 && ($0.documentView?.frame.height ?? 0) > $0.contentView.bounds.height + 10
        })
        try wheel(at: inner.convert(NSPoint(x: inner.bounds.midX, y: inner.bounds.midY), to: nil), in: window, host: host)
        settle(0.8)
        XCTAssertNotEqual(inner.contentView.bounds.origin.y, 0,
                          "an outer .scrollDisabled now stops inner scroll views: review C1 applies")
    }

    @MainActor
    func testExtractListsScrollAtAnOrdinaryHeight() async throws {
        let server = try HTTPFixture()
        defer { server.stop() }
        let base = "http://127.0.0.1:\(try await server.port())"
        let model = HTTPClientModel(id: UUID())
        defer { model.clearHistory() }
        model.method = .get
        model.urlText = base + "/crawl/start"
        model.send(settings: settings)
        try await waitUntil("a response") { !model.isBusy && model.lastResponse != nil }
        model.responseTab = .extract
        model.extraction.ensureExtracted()
        try await waitUntil("the page read") { model.extraction.extraction?.page != nil }
        model.extraction.select(.links)

        let host = NSHostingView(rootView: HTTPClientPaneView(model: model)
            .environmentObject(settings)
            .environmentObject(WorkspaceStore.shared)
            .frame(maxWidth: .infinity, maxHeight: .infinity))
        host.sizingOptions = []
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 420, height: 460),
                              styleMask: [.borderless], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        // At the screen's origin, so an event's screen point is its window point;
        // transparent and deaf to the real mouse, so nothing shows or is taken over.
        window.alphaValue = 0
        window.ignoresMouseEvents = true
        window.contentView = host
        window.orderFrontRegardless()
        defer { window.orderOut(nil); window.contentView = nil; window.close() }
        settle(1)

        // Every visible scroll view whose content is taller than it shows: the Links
        // list is the only one in this pane (the library is a drawer at 420 pt).
        // A collapsed builder (0 pt tall) is also "taller than it shows": only
        // scroll views on screen count.
        let tall = scrollViews(in: host).filter {
            $0.frame.height > 40 && ($0.documentView?.frame.height ?? 0) > $0.contentView.bounds.height + 10
        }
        let report = scrollViews(in: host).map {
            "\(type(of: $0)) frame \($0.frame.integral) doc \(Int($0.documentView?.frame.height ?? -1)) shows \(Int($0.contentView.bounds.height)) at \(Int($0.contentView.bounds.origin.y))"
        }.joined(separator: "\n")
        // Exactly one, so a scroll view added to the pane later cannot make this
        // pass for the wrong list.
        XCTAssertEqual(tall.count, 1, "expected only the Links list to be scrollable:\n\(report)")
        let list = try XCTUnwrap(tall.first, "no scroll view taller than it shows:\n\(report)")
        let before = list.contentView.bounds.origin.y
        let centre = list.convert(NSPoint(x: list.bounds.midX, y: list.bounds.midY), to: nil)
        try wheel(at: centre, in: window, host: host)
        settle(0.8)
        let after = list.contentView.bounds.origin.y
        XCTAssertNotEqual(after, before, "a wheel event over Extract's Links list did not scroll it (review C1)\n\(report)")
    }

    // MARK: Phase 9 — short panes, names and scroll bars (Phase 8 open items 2, 4, 6, 7)

    @MainActor
    private func hostPane(_ model: HTTPClientModel, width: CGFloat, height: CGFloat) -> (NSWindow, NSView) {
        let host = NSHostingView(rootView: HTTPClientPaneView(model: model)
            .environmentObject(settings)
            .environmentObject(WorkspaceStore.shared)
            .frame(maxWidth: .infinity, maxHeight: .infinity))
        host.sizingOptions = []
        let window = NSWindow(contentRect: NSRect(x: -4000, y: -4000, width: width, height: height),
                              styleMask: [.borderless], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.alphaValue = 0
        window.ignoresMouseEvents = true
        window.contentView = host
        window.orderFrontRegardless()
        settle(1)
        return (window, host)
    }

    private func close(_ window: NSWindow) {
        window.orderOut(nil)
        window.contentView = nil
        window.close()
    }

    /// Item 6: below 110 pt for Extract the tab scrolls as a whole; at an
    /// ordinary height only the list scrolls, and the list keeps its scroll bar
    /// (the indicator half of review C1, item 4).
    @MainActor
    func testExtractScrollsAsAWholeOnlyWhenShort() async throws {
        let server = try HTTPFixture()
        defer { server.stop() }
        let base = "http://127.0.0.1:\(try await server.port())"
        let model = HTTPClientModel(id: UUID())
        defer { model.clearHistory() }
        model.method = .get
        model.urlText = base + "/crawl/start"
        model.send(settings: settings)
        try await waitUntil("a response") { !model.isBusy && model.lastResponse != nil }
        model.responseTab = .extract
        model.extraction.ensureExtracted()
        try await waitUntil("the page read") { model.extraction.extraction?.page != nil }
        model.extraction.select(.links)

        func overflowing(_ host: NSView) -> [NSScrollView] {
            scrollViews(in: host).filter {
                $0.frame.height > 20 && ($0.documentView?.frame.height ?? 0) > $0.contentView.bounds.height + 10
            }
        }
        let (tall, tallHost) = hostPane(model, width: 420, height: 460)
        let tallLists = overflowing(tallHost)
        XCTAssertEqual(tallLists.count, 1, "only the Links list scrolls at an ordinary height")
        XCTAssertTrue(tallLists.first?.hasVerticalScroller == true, "the list's scroll bar was taken away")
        close(tall)

        // 420 × 220: the Extract tab is under 110 pt, so it scrolls as a whole.
        let (short, shortHost) = hostPane(model, width: 420, height: 220)
        let shortScroll = overflowing(shortHost)
        let report = scrollViews(in: shortHost).map { "\($0.frame.integral) doc \(Int($0.documentView?.frame.height ?? -1))" }
        close(short)
        XCTAssertGreaterThanOrEqual(shortScroll.count, 1, "nothing scrolls in a 220 pt pane: \(report)")
    }
}
