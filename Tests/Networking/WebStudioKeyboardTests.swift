import AppKit
import SwiftUI
import XCTest
@testable import iTERMiNAL

/// Phase 9 (A53, V34): ⌘Return sends a Web Studio draft only when focus is
/// inside that pane. Before A53 it was a window-wide key equivalent, so a
/// terminal or another pane focused in the same window could send it.
///
/// Every host (split leaf, dock, pop-out) shows the same `HTTPClientPaneView(model:)`
/// (Phase 8, `testResizeKeepsState`), so the pane is hosted directly here, beside
/// an ordinary text field standing in for another pane of the same window.
///
/// Key presses follow AppKit's own order for a command key: the window's key
/// equivalents first, then the first responder. The window is transparent, deaf
/// to the real mouse and never activates the app: nothing takes over the real
/// mouse or keyboard. Loopback fixture; history and drafts in a temporary folder.
final class WebStudioKeyboardTests: XCTestCase {
    private var scratch: URL!
    private var savedHistoryRoot: URL!
    private var savedDraftRoot: URL!

    private final class KeyWindow: NSWindow {
        override var canBecomeKey: Bool { true }
    }

    override func setUpWithError() throws {
        scratch = FileManager.default.temporaryDirectory.appendingPathComponent("webstudio-keys-\(UUID().uuidString)")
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

    private func settle(_ seconds: Double) {
        RunLoop.main.run(until: Date().addingTimeInterval(seconds))
    }

    /// Waits without holding the main actor, so the send's own tasks can run.
    private func pause(_ seconds: Double) async throws {
        try await Task.sleep(nanoseconds: UInt64(seconds * 1_000_000_000))
    }


    /// ⌘Return as AppKit delivers it: key equivalents, then the first responder.
    private func commandReturn(in window: NSWindow) throws {
        let event = try XCTUnwrap(NSEvent.keyEvent(
            with: .keyDown, location: .zero, modifierFlags: .command, timestamp: ProcessInfo.processInfo.systemUptime,
            windowNumber: window.windowNumber, context: nil, characters: "\r",
            charactersIgnoringModifiers: "\r", isARepeat: false, keyCode: 36))
        if !window.performKeyEquivalent(with: event) { window.sendEvent(event) }
    }

    private struct Scene {
        let window: NSWindow
        let host: NSView
        func field(placeholder: String) -> NSTextField? {
            Self.fields(host).first { $0.placeholderString == placeholder }
        }
        func field(value: String) -> NSTextField? {
            Self.fields(host).first { $0.stringValue == value }
        }
        static func fields(_ view: NSView) -> [NSTextField] {
            ((view as? NSTextField).map { [$0] } ?? []) + view.subviews.flatMap(fields)
        }
    }

    @MainActor
    private func scene(_ model: HTTPClientModel, width: CGFloat = 900, height: CGFloat = 600) -> Scene {
        let root = HStack(spacing: 0) {
            TextField("another pane", text: .constant(""))
                .frame(width: 160)
            HTTPClientPaneView(model: model)
                .environmentObject(AppSettings.shared)
                .environmentObject(WorkspaceStore.shared)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        let host = NSHostingView(rootView: root)
        host.sizingOptions = []
        let window = KeyWindow(contentRect: NSRect(x: 0, y: 0, width: width, height: height),
                               styleMask: [.borderless], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.alphaValue = 0
        window.ignoresMouseEvents = true
        window.contentView = host
        window.orderFrontRegardless()
        window.makeKey()
        settle(0.8)
        return Scene(window: window, host: host)
    }

    private func close(_ scene: Scene) {
        scene.window.orderOut(nil)
        scene.window.contentView = nil
        scene.window.close()
    }

    @MainActor
    private func pane(_ base: String) -> HTTPClientModel {
        let model = HTTPClientModel(id: UUID())
        model.method = .get
        model.urlText = base + "/text"
        return model
    }

    /// Focus in another pane of the same window: ⌘Return sends nothing.
    @MainActor
    func testCommandReturnInAnotherPaneSendsNothing() async throws {
        let server = try HTTPFixture()
        defer { server.stop() }
        let base = "http://127.0.0.1:\(try await server.port())"
        let model = pane(base)
        defer { model.clearHistory() }
        let scene = scene(model)
        defer { close(scene) }

        let other = try XCTUnwrap(scene.field(placeholder: "another pane"))
        XCTAssertTrue(scene.window.makeFirstResponder(other))
        try await pause(0.3)
        try commandReturn(in: scene.window)
        try await pause(1.0)
        XCTAssertFalse(model.isSending)
        XCTAssertNil(model.lastResponse)
        XCTAssertEqual(server.requests, [], "⌘Return in another pane sent the Web Studio draft")
    }

    /// Control: focus in the pane's address field, ⌘Return sends exactly once.
    @MainActor
    func testCommandReturnInThePaneSendsOnce() async throws {
        let server = try HTTPFixture()
        defer { server.stop() }
        let base = "http://127.0.0.1:\(try await server.port())"
        let model = pane(base)
        defer { model.clearHistory() }
        let scene = scene(model)
        defer { close(scene) }

        let address = try XCTUnwrap(scene.field(value: base + "/text"), "no address field")
        XCTAssertTrue(scene.window.makeFirstResponder(address))
        try await pause(0.3)
        try commandReturn(in: scene.window)
        let deadline = Date().addingTimeInterval(10)
        while server.requests.isEmpty && Date() < deadline { try await pause(0.05) }
        try await pause(0.5)
        XCTAssertEqual(server.requests, ["/text"], "⌘Return with focus in the pane must send exactly once")
    }

    @MainActor
    func testBodyUndoAndRedoAfterResizeUpdateTheDraft() async throws {
        let model = pane("http://127.0.0.1:9")
        model.method = .post
        let original = String(repeating: "a line of unsent text\n", count: 40)
        model.bodyText = original
        defer { model.clearHistory() }
        // The companion field occupies 160 pt beside the request pane.
        let scene = scene(model, width: 580, height: 760)
        defer { close(scene) }

        func findBody(in view: NSView) -> NSTextView? {
            if let editor = view as? NSTextView, editor.isEditable, editor.string == original {
                return editor
            }
            return view.subviews.lazy.compactMap(findBody).first
        }
        let body = try XCTUnwrap(findBody(in: scene.host))
        XCTAssertTrue(scene.window.makeFirstResponder(body))
        let undo = try XCTUnwrap(body.undoManager)
        body.setSelectedRange(NSRange(location: 100, length: 0))
        body.insertText("Z", replacementRange: NSRange(location: NSNotFound, length: 0))
        body.breakUndoCoalescing()
        try await pause(0.25)
        let edited = body.string
        XCTAssertNotEqual(edited, original)
        for width in [960, 520, 580] {
            scene.window.setContentSize(NSSize(width: width, height: 760))
            try await pause(0.3)
            XCTAssertTrue(scene.window.firstResponder === body)
            XCTAssertEqual(body.selectedRange().location, 101)
            XCTAssertEqual(model.bodyText, edited)
        }
        XCTAssertTrue(undo.canUndo)
        undo.undo()
        try await pause(0.25)
        XCTAssertEqual(body.string, original)
        XCTAssertEqual(model.bodyText, original)
        XCTAssertTrue(undo.canRedo)
        undo.redo()
        try await pause(0.25)
        XCTAssertEqual(body.string, edited)
        XCTAssertEqual(model.bodyText, edited)
        XCTAssertNil(model.lastResponse)
    }

    @MainActor
    func testDeferredShortcutNeverSendsAReplacementDraft() async throws {
        let server = try HTTPFixture()
        defer { server.stop() }
        let model = pane("http://127.0.0.1:\(try await server.port())")
        defer { model.clearHistory() }
        model.sendFromKeyboard(settings: AppSettings.shared)
        model.urlText += "/replaced"
        try await pause(0.5)
        XCTAssertTrue(server.requests.isEmpty)
        XCTAssertNil(model.lastResponse)
    }

    /// Focus in the request body editor (a text view, which could keep the key
    /// to itself): ⌘Return still sends, once.
    @MainActor
    func testCommandReturnInTheBodyEditorSendsOnce() async throws {
        let server = try HTTPFixture()
        defer { server.stop() }
        let base = "http://127.0.0.1:\(try await server.port())"
        let model = pane(base)
        model.method = .post
        model.bodyText = "{\"a\": 1}"
        defer { model.clearHistory() }
        let scene = scene(model)
        defer { close(scene) }

        func textViews(_ view: NSView) -> [NSTextView] {
            ((view as? NSTextView).map { [$0] } ?? []) + view.subviews.flatMap(textViews)
        }
        let body = try XCTUnwrap(textViews(scene.host).first { $0.isEditable && $0.string.contains("\"a\"") },
                                 "no body editor")
        XCTAssertTrue(scene.window.makeFirstResponder(body))
        try await pause(0.3)
        try commandReturn(in: scene.window)
        let deadline = Date().addingTimeInterval(10)
        while server.requests.isEmpty && Date() < deadline { try await pause(0.05) }
        try await pause(0.5)
        XCTAssertEqual(server.requests, ["/text"], "⌘Return in the body editor must send exactly once")
        XCTAssertFalse(body.string.contains("\n\n"), "⌘Return also typed into the body")
    }

    /// Network and Site Explorer (crawl, console): nothing sends, even with
    /// focus inside the pane. A regression guard, not a proof of A53: it also
    /// passed on the old code, whose hidden button sent only in request mode.
    /// The library drawer and lists are covered by manual check M1.
    @MainActor
    func testCommandReturnOutsideRequestsSendsNothing() async throws {
        let server = try HTTPFixture()
        defer { server.stop() }
        let base = "http://127.0.0.1:\(try await server.port())"
        let model = pane(base)
        defer { model.clearHistory() }
        let scene = scene(model)
        defer { close(scene) }

        for destination in [WebStudioDestination.network(), .siteExplorer(.crawl), .siteExplorer(.console)] {
            model.show(destination)
            try await pause(0.5)
            // Focus whatever text field the page offers, else the pane's own view.
            let inside = Scene.fields(scene.host).first { $0.placeholderString != "another pane" && $0.isEditable }
            if let inside { scene.window.makeFirstResponder(inside) }
            try await pause(0.2)
            try commandReturn(in: scene.window)
            try await pause(0.6)
            XCTAssertEqual(server.requests, [], "⌘Return sent from \(destination)")
        }
    }
}
