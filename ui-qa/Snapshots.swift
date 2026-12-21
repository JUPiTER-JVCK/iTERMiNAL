import AppKit
import SwiftUI
import XCTest
@testable import iTERMiNAL

/// QA only: hosts the real panes at exact sizes, draws them to PNG and writes
/// the frames of their accessible elements. `mirror.sh` copies this into a
/// scratch build; it is never part of the project.
@MainActor
final class Snapshots: XCTestCase {
    private var out: URL!
    private let store = WorkspaceStore.shared
    private let settings = AppSettings.shared
    private let site = "http://127.0.0.1:8799"

    override func setUpWithError() throws {
        let path = try XCTUnwrap(ProcessInfo.processInfo.environment["UIQA_OUT"], "set TEST_RUNNER_UIQA_OUT")
        out = URL(fileURLWithPath: path, isDirectory: true)
        try FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
        // What an assistive app sets: SwiftUI builds its tree only when asked.
        NSApp.accessibilitySetValue(true, forAttribute: NSAccessibility.Attribute(rawValue: "AXEnhancedUserInterface"))
        // Disposable profile: this build's preferences are its own.
        settings.showSystemMetrics = false
    }

    func testCapture() throws {
        for dark in [false, true] {
            http(dark: dark)
            auth(dark: dark)
            hosts(dark: dark)
            inspector(dark: dark)
            studio(dark: dark)
            panels(dark: dark)
            store.selectedTab?.customName = "Example shell with a long name"
            shell(dark: dark)
            detail(dark: dark)
        }
    }

    #if !UIQA_BASE
    /// Run this test alone in two separate processes in the disposable mirror.
    /// Set TEST_RUNNER_UIQA_RELAUNCH to "prepare", then "verify". The second
    /// run must inspect the restored responder before any click or focus request.
    func testMixedWorkspaceRelaunch() async throws {
        let phase = ProcessInfo.processInfo.environment["UIQA_RELAUNCH"]
        try XCTSkipUnless(Bundle.main.bundleIdentifier == "com.jupiterjvck.iterminal.uiqa"
                          && (phase == "prepare" || phase == "verify"), "Requires a two-launch QA run")
        let url = "http://127.0.0.1:9/unsent-restore"
        let title = "Restore keyboard target"
        if phase == "prepare" {
            let left = TerminalSession(initialDirectory: "/private/tmp")
            let right = TerminalSession(initialDirectory: "/private/tmp")
            let http = HTTPClientModel()
            http.urlText = url
            http.method = .post
            http.bodyText = "Unsent restore check"
            let group = PaneNode(content: .split(.vertical, [
                PaneNode(content: .terminal(left)), PaneNode(content: .http(http))
            ]))
            let other = PaneNode(content: .split(.vertical, [
                PaneNode(content: .terminal(right)),
                PaneNode(content: .files(FileBrowserModel(path: "/private/tmp")))
            ]))
            let tab = WorkspaceTab(customName: title, root: PaneNode(content: .split(.horizontal, [group, other])))
            store.workspaces = [Workspace(name: "QA", tabs: [tab])]
            store.selectedTabID = tab.id
            if store.rightRegionOpen { store.toggleRightRegion() }
            store.noteFocused(session: right)
            // The draft is debounced on the main queue and saved on a worker.
            let deadline = Date().addingTimeInterval(6)
            while HTTPDraftStore.load(scope: http.id)?.body != http.bodyText && Date() < deadline {
                try await Task.sleep(for: .milliseconds(100))
            }
            XCTAssertEqual(HTTPDraftStore.load(scope: http.id)?.body, http.bodyText)
            store.saveNow()
            XCTAssertEqual(store.focusedSessionID, right.id)
            XCTAssertNil(store.stateSaveIssue)
            return
        }
        let tab = try XCTUnwrap(store.selectedTab)
        XCTAssertEqual(tab.customName, title)
        let terminals = tab.root.allSessions()
        let http = try XCTUnwrap(tab.root.allHTTPClients().first)
        XCTAssertEqual(terminals.count, 2)
        let right = try XCTUnwrap(terminals.last)
        try await Task.sleep(for: .seconds(1.5))
        let window = try XCTUnwrap(right.engine.view.window)
        XCTAssertEqual(store.focusedSessionID, right.id)
        XCTAssertTrue(window.firstResponder === right.engine.view,
                      "Expected the marked terminal, got \(String(describing: window.firstResponder))")
        // A letter only. Never press Return in a restored workspace.
        let before = right.captureVisibleText()
        key(9, "v", in: window)
        try await Task.sleep(for: .milliseconds(500))
        XCTAssertNotEqual(before, right.captureVisibleText())
        XCTAssertEqual(http.urlText, url)
        XCTAssertEqual(http.bodyText, "Unsent restore check")
        XCTAssertNil(http.lastResponse)
        XCTAssertTrue(right.captureVisibleText().contains("v"))
    }

    /// Alternate mounted splits without sending keyboard events to the desktop.
    func testSplitKeyboardTarget() async throws {
        let left = TerminalSession(initialDirectory: "/private/tmp", shellOverride: "/bin/cat")
        let right = TerminalSession(initialDirectory: "/private/tmp", shellOverride: "/bin/cat")
        let root = PaneNode(content: .split(.horizontal, [
            PaneNode(content: .terminal(left)), PaneNode(content: .terminal(right))
        ]))
        let saved = (store.workspaces, store.selectedTabID, store.focusedSessionID)
        defer {
            left.terminate()
            right.terminate()
            (store.workspaces, store.selectedTabID, store.focusedSessionID) = saved
        }
        store.selectedTabID = nil
        store.workspaces = [Workspace(name: "Demo", tabs: [WorkspaceTab(customName: "Demo", root: root)])]
        store.focusedSessionID = left.id
        let content = HStack(spacing: 0) {
            SidebarView().frame(width: 260)
            PaneTreeView(node: root)
        }
        let host = NSHostingView(rootView: content.environmentObject(settings).environmentObject(store))
        host.sizingOptions = []
        let window = KeyWindow(contentRect: NSRect(x: -4000, y: -4000, width: 936, height: 320),
                               styleMask: [.borderless], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = host
        window.orderFrontRegardless()
        defer { window.orderOut(nil); window.contentView = nil; window.close() }
        try await Task.sleep(for: .milliseconds(700))
        XCTAssertTrue(window.makeFirstResponder(left.engine.view))
        // Exercise real PTY echo while alternating panes. A missed transfer
        // must fail before we send a key to an unintended responder.
        let clock = ProcessInfo.processInfo
        var samples = ["switch_ms,echo_ms"]
        var expected = [left.id: "", right.id: ""]
        for i in 0..<30 {
            let target = i.isMultiple(of: 2) ? right : left
            let other = target === left ? right : left
            let before = other.captureVisibleText()
            let start = clock.systemUptime
            store.focusedSessionID = target.id
            guard window.firstResponder === target.engine.view else {
                return XCTFail("Split transfer failed at step \(i)")
            }
            let focused = clock.systemUptime
            let letter = target === left ? "a" : "b"
            expected[target.id, default: ""] += letter
            let sequence = try XCTUnwrap(expected[target.id])
            for kind in [NSEvent.EventType.keyDown, .keyUp] {
                let event = try XCTUnwrap(NSEvent.keyEvent(
                    with: kind, location: .zero, modifierFlags: [], timestamp: clock.systemUptime,
                    windowNumber: window.windowNumber, context: nil, characters: letter,
                    charactersIgnoringModifiers: letter, isARepeat: false, keyCode: target === left ? 0 : 11))
                window.sendEvent(event)
            }
            while !target.captureVisibleText().contains(sequence) && clock.systemUptime - focused < 1 {
                try await Task.sleep(for: .milliseconds(5))
            }
            let echoed = clock.systemUptime
            XCTAssertTrue(target.captureVisibleText().contains(sequence))
            XCTAssertEqual(other.captureVisibleText(), before)
            samples.append("\((focused - start) * 1000),\((echoed - focused) * 1000)")
        }
        try samples.joined(separator: "\n").write(to: out.appendingPathComponent("split.csv"),
                                                   atomically: true, encoding: .utf8)
        store.focusedSessionID = right.id
        try await Task.sleep(for: .milliseconds(180))
        XCTAssertTrue(window.firstResponder === right.engine.view)
        press("Search sidebar", in: host)
        try await Task.sleep(for: .milliseconds(400))
        let input = try XCTUnwrap(window.firstResponder as? NSTextView)
        input.insertText("Demo", replacementRange: NSRange(location: NSNotFound, length: 0))
        try await Task.sleep(for: .milliseconds(400))
        XCTAssertTrue(window.firstResponder === input)
        let escape = try XCTUnwrap(NSEvent.keyEvent(
            with: .keyDown, location: .zero, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
            windowNumber: window.windowNumber, context: nil, characters: "\u{1b}",
            charactersIgnoringModifiers: "\u{1b}", isARepeat: false, keyCode: 53))
        window.sendEvent(escape)
        try await Task.sleep(for: .milliseconds(500))
        XCTAssertTrue(window.firstResponder === right.engine.view)
    }

    func testClearConfirmations() throws {
        try XCTSkipUnless(Bundle.main.bundleIdentifier == "com.jupiterjvck.iterminal.uiqa")
        let id = UUID()
        let log = BrowserVisitLog.shared
        log.clear()
        defer { HTTPHistoryStore.clear(scope: id); log.clear() }
        for pinned in [false,true] {
            HTTPHistoryStore.append(HTTPHistoryEntry(
                id: UUID(), sentAt: Date(), method: "GET", url: site + "/sample-\(pinned)", headers: [], body: nil,
                statusCode: 200, errorDescription: nil, pinned: pinned), scope: id)
        }
        let pane = HTTPClientModel(id: id)
        log.record(url: URL(string: site + "/example")!, title: "Example", statusCode: 200, userAgent: nil)
        func check<V: View>(_ view: V, action: String, count: () -> Int) throws {
            let host = NSHostingView(rootView: view.environmentObject(settings).environmentObject(store))
            let window = KeyWindow(contentRect: NSRect(x: -4000, y: -4000, width: 420, height: 440),
                                   styleMask: [.titled], backing: .buffered, defer: false)
            window.isReleasedWhenClosed = false
            window.contentView = host
            window.orderFrontRegardless()
            defer { window.orderOut(nil); window.contentView = nil; window.close() }
            settle(0.5)
            let original = count()
            for confirm in [false, true] {
                press(action + "…", in: host)
                settle(0.5)
                XCTAssertEqual(count(), original)
                let sheet = try XCTUnwrap(window.attachedSheet)
                let content = try XCTUnwrap(sheet.contentView)
                func buttons(_ v: NSView) -> [NSButton] {
                    ((v as? NSButton).map { [$0] } ?? []) + v.subviews.flatMap(buttons)
                }
                let wanted = confirm ? action : "Cancel"
                if let button = buttons(content).first(where: { $0.title == wanted }) {
                    button.performClick(nil)
                } else {
                    press(wanted, in: content)
                }
                settle(0.5)
                XCTAssertNil(window.attachedSheet)
                XCTAssertEqual(count(), confirm ? original - 1 : original)
            }
        }
        XCTAssertEqual(pane.history.count, 2)
        try check(HTTPHistoryListView(model: pane), action: "Clear History") { pane.history.count }
        XCTAssertEqual(pane.history.first?.isPinned, true)
        try check(HTTPCacheListView(model: pane), action: "Clear Visits") { log.visits.count }
        XCTAssertNil(pane.lastResponse)
    }

    /// A split can be dragged to 160 × 100. Its controls must be reachable
    /// there, and the outer scroll range must disappear when it grows again.
    func testMinimumSplitRestoresDraft() throws {
        let http = HTTPClientModel(id: UUID())
        http.method = .post
        http.urlText = "http://127.0.0.1:9/unsent"
        http.bodyText = "Keep this draft"
        defer { http.clearHistory() }
        let bench = WorkbenchModel(text: "ls -l")
        func resize<V: View>(_ view: V) throws {
            let host = NSHostingView(rootView: view.environmentObject(settings).environmentObject(store))
            host.sizingOptions = []
            let window = NSWindow(contentRect: NSRect(x: -4000, y: -4000, width: 540, height: 420),
                                  styleMask: [.borderless], backing: .buffered, defer: false)
            window.isReleasedWhenClosed = false
            window.contentView = host
            window.orderFrontRegardless()
            defer { window.orderOut(nil); window.contentView = nil; window.close() }
            func outer(_ view: NSView) -> NSScrollView? {
                if let scroll = view as? NSScrollView { return scroll }
                for child in view.subviews {
                    if let found = outer(child) { return found }
                }
                return nil
            }
            settle(0.4)
            window.setContentSize(NSSize(width: 160, height: 100))
            settle(0.5)
            let scroll = try XCTUnwrap(outer(host))
            let document = try XCTUnwrap(scroll.documentView)
            XCTAssertGreaterThan(document.frame.width, 160)
            XCTAssertGreaterThan(document.frame.height, 100)
            document.scrollToVisible(NSRect(x: document.frame.width - 8, y: document.frame.height - 8,
                                            width: 8, height: 8))
            settle(0.3)
            XCTAssertGreaterThan(scroll.contentView.bounds.minX, 0)
            XCTAssertGreaterThan(scroll.contentView.bounds.minY, 0)
            window.setContentSize(NSSize(width: 540, height: 420))
            settle(0.5)
            XCTAssertEqual(host.frame.size, NSSize(width: 540, height: 420))
            XCTAssertEqual(try XCTUnwrap(outer(host)).contentView.bounds.origin, .zero)
        }
        try resize(HTTPClientPaneView(model: http))
        try resize(CommandCenterView(workbench: bench))
        XCTAssertEqual(http.bodyText, "Keep this draft")
        XCTAssertEqual(http.urlText, "http://127.0.0.1:9/unsent")
        XCTAssertNil(http.lastResponse)
        XCTAssertEqual(bench.draft.text, "ls -l")
    }

    /// Switching the typing mode in a compact #HEX pane must not edit the buffer.
    func testCompactTypingModes() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".bin")
        let original = Data([0, 1, 2, 3])
        try original.write(to: url)
        defer { try? FileManager.default.removeItem(at: url) }
        let model = BytesViewerModel()
        model.open(url: url)
        settle(0.5)
        let pane = BytesViewerPaneView(model: model)
        pressing("Insert", in: pane, width: 320, height: 420)
        XCTAssertEqual(model.editMode, .insert)
        pressing("Overwrite", in: pane, width: 320, height: 420)
        XCTAssertEqual(model.editMode, .overwrite)
        XCTAssertFalse(model.isDirty)
        XCTAssertEqual(try Data(contentsOf: url), original)
    }

    func testBrowserReopensAfterClosingLastTab() throws {
        let tabs = BrowserTabsModel()
        let previous = tabs.newTab()
        tabs.closeTab(previous.id)
        XCTAssertNil(tabs.active)
        pressing("Open a new tab", in: BrowserPanelView(model: tabs), width: 320, height: 320)
        let next = try XCTUnwrap(tabs.active)
        XCTAssertNotEqual(next.id, previous.id)
        XCTAssertEqual(tabs.tabs.count, 1)
        XCTAssertFalse(next.hasNavigated)
        XCTAssertNil(next.webView.url)
    }

    func testSettingsSearchRecovery() throws {
        let host = NSHostingView(rootView: SettingsRootView(initialSection: .files)
            .environmentObject(settings).environmentObject(store))
        let window = KeyWindow(contentRect: NSRect(x: -4000, y: -4000, width: 940, height: 640),
                               styleMask: [.borderless], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = host
        window.orderFrontRegardless()
        defer { window.orderOut(nil); window.contentView = nil; window.close() }
        settle(0.45)
        func field(_ view: NSView) -> NSTextField? {
            (view as? NSTextField) ?? view.subviews.lazy.compactMap { field($0) }.first
        }
        func enter(_ query: String) throws {
            let input = try XCTUnwrap(field(host))
            window.makeFirstResponder(input)
            let editor = try XCTUnwrap(window.firstResponder as? NSTextView)
            editor.selectAll(nil)
            editor.insertText(query, replacementRange: NSRange(location: NSNotFound, length: 0))
            settle(0.2)
        }
        func labels() -> String {
            var lines: [String] = []
            walk(host, window: window, size: host.bounds.size, into: &lines, depth: 0)
            return lines.joined(separator: "\n")
        }
        try enter("no-match-763")
        XCTAssertTrue(labels().contains("No matching settings"))
        press("Clear settings search", in: host)
        settle(0.2)
        XCTAssertEqual(field(host)?.stringValue, "")
        XCTAssertTrue(labels().contains("Advanced"))
        try enter("browser")
        let editor = try XCTUnwrap(window.firstResponder as? NSTextView)
        editor.insertNewline(nil)
        settle(0.4)
        XCTAssertTrue(labels().contains(SettingsSection.browser.subtitle))
    }

    /// These windows host only local fixtures. Keep the fixture tab unselected
    /// so the app's main window does not mount a second copy of its terminal.
    func testPaletteAndSidebarSearch() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        try Data().write(to: folder.appendingPathComponent("notes.md"))

        let saved = (store.workspaces, store.selectedTabID, store.focusedSessionID, settings.projectsExpanded)
        defer { (store.workspaces, store.selectedTabID, store.focusedSessionID, settings.projectsExpanded) = saved }
        let session = TerminalSession(initialDirectory: folder.path)
        let tab = WorkspaceTab(customName: "server", root: PaneNode(content: .terminal(session)))
        let other = WorkspaceTab(customName: "logs", root: PaneNode(content: .terminal(TerminalSession())))
        store.selectedTabID = nil
        store.workspaces = [Workspace(name: "Demo", tabs: [tab]), Workspace(name: "Archive", tabs: [other])]
        store.focusedSessionID = session.id
        settings.projectsExpanded = false

        func inspect<V: View>(_ view: V, width: Int, height: Int, check: (NSWindow, NSView) throws -> Void) rethrows {
            let host = NSHostingView(rootView: view.environmentObject(settings).environmentObject(store))
            host.sizingOptions = []
            let window = KeyWindow(contentRect: NSRect(x: -4000, y: -4000, width: width, height: height),
                                   styleMask: [.borderless], backing: .buffered, defer: false)
            window.isReleasedWhenClosed = false
            window.contentView = host
            window.orderFrontRegardless()
            defer { window.orderOut(nil); window.contentView = nil; window.close() }
            settle(0.5)
            try check(window, host)
        }

        func textField(in view: NSView) -> NSTextField? {
            (view as? NSTextField) ?? view.subviews.lazy.compactMap { textField(in: $0) }.first
        }

        func results(_ query: String, in window: NSWindow, host: NSView) throws -> String {
            let field = try XCTUnwrap(textField(in: host))
            window.makeFirstResponder(field)
            let editor = try XCTUnwrap(window.firstResponder as? NSTextView)
            editor.selectAll(nil)
            editor.insertText(query, replacementRange: NSRange(location: NSNotFound, length: 0))
            settle(0.35)
            var lines: [String] = []
            walk(host, window: window, size: host.bounds.size, into: &lines, depth: 0)
            return lines.joined(separator: "\n")
        }

        try inspect(CommandPaletteView(), width: 560, height: 370) { window, host in
            XCTAssertTrue(try results("/", in: window, host: host).contains("Type at least"))
            XCTAssertTrue(try results("/notes", in: window, host: host).contains("notes.md"))
            // Submit immediately, before the 80 ms file ranking delay.
            // A stale hit would open notes.md in a new terminal tab.
            let tabs = store.workspaces.flatMap(\.tabs).map(\.id)
            let editor = try XCTUnwrap(window.firstResponder as? NSTextView)
            editor.selectAll(nil)
            editor.insertText("/nonexistent", replacementRange: NSRange(location: NSNotFound, length: 0))
            editor.insertNewline(nil)
            settle(0.35)
            XCTAssertEqual(store.workspaces.flatMap(\.tabs).map(\.id), tabs)
            let empty = try results("/nonexistent", in: window, host: host)
            XCTAssertTrue(empty.contains("No matching files"))
            XCTAssertFalse(empty.contains("notes.md"))
            XCTAssertTrue(try results("workspace", in: window, host: host).contains("New Space"))
        }
        try inspect(SidebarView(), width: 240, height: 490) { window, host in
            press("Search sidebar", in: host)
            settle(0.35)
            let filtered = try results("server", in: window, host: host)
            XCTAssertTrue(filtered.contains("server"))
            XCTAssertTrue(filtered.contains("Demo"))
            XCTAssertFalse(filtered.contains("Archive"))
            XCTAssertFalse(filtered.contains("No matches"))
            XCTAssertTrue(try results("no-such-tab", in: window, host: host).contains("No matches"))
            press("Clear search", in: host)
            settle(0.3)
            XCTAssertEqual(textField(in: host)?.stringValue, "")
            XCTAssertFalse(settings.projectsExpanded)
        }
    }

    /// Model-only checks miss a calculator that keeps showing itself after
    /// Send to… selected another tool. Exercise the destination's real Back control.
    func testIPCalculatorSendAndBack() {
        let pane = HTTPClientModel(id: UUID())
        defer { pane.clearHistory() }
        let tools = pane.networkInspector.address
        let view = NetworkShellView(pane: pane)
        for width in [360, 640] {
            pane.openInIPCalculator("192.0.2.1/24")
            XCTAssertTrue(tools.send([192, 0, 2, 1], to: .hexdump))
            shoot(view, "ip-hexdump", width, 560, dark: true)
            pressing("Back to IP Calculator", in: view, width: width, height: 560)
            XCTAssertNil(tools.selected)
            XCTAssertEqual(tools.value(.ipAddress, "input"), "192.0.2.1/24")
        }
        XCTAssertNil(pane.lastResponse)
        XCTAssertTrue(pane.lookup.entries.isEmpty)
    }
    #endif

    /// Every theme pair over the surfaces with the most small coloured text.
    func testThemes() throws {
        let chosen = settings.appThemeID
        defer { settings.appThemeID = chosen }
        for theme in AppThemes.all {
            settings.appThemeID = theme.id
            for dark in [false, true] {
                let draft = WorkbenchModel(text: "rm -rf build | grep -in 'a b' {{file}} > out.txt")
                draft.section = .validate
                shoot(CommandCenterView(workbench: draft), "theme-\(theme.id)", 480, 420, dark: dark)
            }
        }
    }

    /// Items 02, 05, 07 and 14: crossing every threshold, both ways, leaves the
    /// request, the chosen tab and the saved preferences as they were.
    func testResizeKeepsState() throws {
        UserDefaults.standard.set("auto", forKey: "httpHistoryPlacement")
        UserDefaults.standard.set(300.0, forKey: "cheatsheet.workbench.height")
        defer { UserDefaults.standard.removeObject(forKey: "cheatsheet.workbench.height") }
        let http = HTTPClientModel(id: UUID())
        send(http, "/guides")
        http.responseTab = .extract
        http.urlText = site + "/unsent-draft"
        let bench = WorkbenchModel(text: "ls -lth | head -3")
        // The docked panel's response, before the preferences are read (Phase 8).
        let panelWasOpen = store.openPanels.contains(.http)
        store.openPanel(.http)
        send(store.panelHTTPClient, "/guides")
        let saved = UserDefaults.standard.dictionaryRepresentation().filter {
            $0.key.hasPrefix("http") || $0.key.hasPrefix("cheatsheet")
        } as NSDictionary
        func sweep<V: View>(_ view: V, _ widths: [Int], _ heights: [Int]) {
            let host = NSHostingView(rootView: view.environmentObject(settings).environmentObject(store)
                .environment(\.appThemeID, settings.appThemeID).frame(maxWidth: .infinity, maxHeight: .infinity))
            host.sizingOptions = []
            let window = NSWindow(contentRect: NSRect(x: -4000, y: -4000, width: widths[0], height: heights[0]),
                                  styleMask: [.borderless], backing: .buffered, defer: false)
            window.isReleasedWhenClosed = false
            window.contentView = host
            window.orderFrontRegardless()
            settle(0.5)
            for width in widths + widths.reversed() {
                for height in heights {
                    window.setContentSize(NSSize(width: width, height: height))
                    settle(0.08)
                    XCTAssertEqual(host.frame.size, NSSize(width: width, height: height), "the pane refused its size")
                }
            }
            window.orderOut(nil)
            window.contentView = nil
            window.close()
        }
        sweep(HTTPClientPaneView(model: http), [900, 720, 640, 601, 600, 560, 559, 520, 420, 360], [680, 301])
        XCTAssertEqual(http.responseTab, .extract)
        http.responseTab = .headers
        sweep(HTTPClientPaneView(model: http), [900, 560, 420, 360], [680, 301])
        XCTAssertEqual(http.responseTab, .headers, "resizing keeps the Headers tab")
        http.responseTab = .extract
        sweep(CommandCenterView(workbench: bench), [1112, 1111, 880, 879, 720, 719, 560, 531, 530, 360], [650, 328])
        XCTAssertEqual(http.urlText, site + "/unsent-draft")
        XCTAssertEqual(http.responseTab, .extract)
        XCTAssertEqual(bench.draft.text, "ls -lth | head -3")

        // Phase 8: the same pane in each of its hosts, across every breakpoint
        // both ways, keeps its models, its state and sends nothing.
        func hits() -> Int {
            (try? String(contentsOf: URL(string: site + "/hits")!, encoding: .utf8)).flatMap { Int($0) } ?? -1
        }
        func keeps(_ model: HTTPClientModel, in host: some View, _ label: String) {
            model.show(.network(.hostLookup))
            model.lookup.query = "example.invalid"
            model.show(.siteExplorer(.crawl))
            model.show(.requests)
            model.responseTab = .extract
            model.extraction.ensureExtracted()
            let read = Date().addingTimeInterval(10)
            while model.extraction.extraction?.page == nil && Date() < read { settle(0.1) }
            model.extraction.select(.links)
            model.extraction.filter = "guide"
            // Phase 9 (P8 #10): an open crawl question and its seed survive the sweep.
            XCTAssertTrue(model.proposeCrawl(settings: AppSettings.shared), "\(label): no crawl question to keep")
            let proposal = model.crawl.proposal?.id
            let seed = (model.crawl.seed?.pageURL, model.crawl.proposal?.seed.pageURL)
            model.urlText = site + "/unsent-\(label)"
            let ids = [ObjectIdentifier(model.extraction), ObjectIdentifier(model.crawl), ObjectIdentifier(model.crawl.crawler),
                       ObjectIdentifier(model.networkInspector), ObjectIdentifier(model.library),
                       ObjectIdentifier(model.lookup), ObjectIdentifier(model.explorer)]
            let before = hits()
            XCTAssertGreaterThanOrEqual(before, 0, "\(label): the fixture's request count could not be read")
            // Each host's own range: the dock is 360–1200 wide and 340 tall at least,
            // a Web Studio pop-out window 360×384 at least (A52), a split leaf down to
            // 280×301.
            let widths = label == "dock" ? [1200, 900, 601, 600, 520, 519, 360]
                : label == "popout" ? [1400, 1200, 900, 601, 600, 520, 519, 360]
                : [1400, 1200, 900, 601, 600, 520, 519, 360, 280]
            sweep(host, widths, label == "dock" ? [680, 340] : label == "popout" ? [680, 384] : [680, 301])
            model.show(.network(.hostLookup))
            sweep(host, [521, 520, 519], [680])
            model.show(.requests)
            XCTAssertEqual([ObjectIdentifier(model.extraction), ObjectIdentifier(model.crawl), ObjectIdentifier(model.crawl.crawler),
                            ObjectIdentifier(model.networkInspector), ObjectIdentifier(model.library),
                            ObjectIdentifier(model.lookup), ObjectIdentifier(model.explorer)], ids, "\(label): a model was re-created")
            XCTAssertEqual(model.urlText, site + "/unsent-\(label)", "\(label): the draft changed")
            XCTAssertEqual(model.responseTab, .extract, "\(label): the response tab changed")
            XCTAssertEqual(model.extraction.section, .links, "\(label): the Extract section changed")
            XCTAssertEqual(model.extraction.filter, "guide", "\(label): the Extract filter changed")
            XCTAssertEqual(model.lookup.query, "example.invalid", "\(label): the lookup query changed")
            XCTAssertEqual(model.networkDestination, .hostLookup, "\(label): the Network page changed")
            XCTAssertEqual(model.explorerDestination, .crawl, "\(label): the Site Explorer page changed")
            XCTAssertEqual(hits(), before, "\(label): resizing sent a request")
            // What /hits cannot see: a lookup, a crawl or a snapshot read (review M2).
            XCTAssertTrue(!model.lookup.isWorking && model.lookup.entries.isEmpty, "\(label): resizing started a lookup")
            XCTAssertTrue(model.crawl.crawler.isIdle, "\(label): resizing started a crawl")
            XCTAssertEqual(model.crawl.proposal?.id, proposal, "\(label): resizing dropped or replaced the crawl question")
            // No crawl has run here, so the coordinator's seed is nil before and
            // after: this says only that resizing started none. The question's
            // own page is the one that must hold (review L4).
            XCTAssertEqual(model.crawl.seed?.pageURL, seed.0, "\(label): resizing set a crawl seed")
            XCTAssertEqual(model.crawl.proposal?.seed.pageURL, seed.1, "\(label): resizing changed the question's page")
            if let proposal { model.crawl.cancel(proposal) }
            XCTAssertTrue(model.networkInspector.refreshing.isEmpty, "\(label): resizing read a snapshot")
        }
        keeps(http, in: PaneTreeView(node: PaneNode(content: .http(http))), "split")
        keeps(http, in: PopOutFrame(title: SidePanel.http.title, icon: SidePanel.http.icon, bringBack: {},
                                    contentMinimum: SidePanel.http.popOutMinimum) {
            HTTPClientPaneView(model: http)
        }, "popout")
        keeps(store.panelHTTPClient, in: DockRegionView(), "dock")
        let now = UserDefaults.standard.dictionaryRepresentation().filter {
            $0.key.hasPrefix("http") || $0.key.hasPrefix("cheatsheet")
        } as NSDictionary
        XCTAssertEqual(now, saved, "resizing wrote a preference")
        if !panelWasOpen { store.closePanel(.http) }
    }

    /// Item 21 with real keys: Return runs the row the keyboard is on.
    func testPaletteRunsTheMarkedRow() throws {
        let window = KeyWindow(contentRect: NSRect(x: 40, y: 40, width: 560, height: 370),
                               styleMask: [.borderless], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        let host = NSHostingView(rootView: CommandPaletteView().environmentObject(settings).environmentObject(store))
        window.contentView = host
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
        settle(0.8)
        func text(_ view: NSView) -> NSTextField? {
            (view as? NSTextField) ?? view.subviews.lazy.compactMap(text).first
        }
        // The window became key after the view asked for focus, which a sheet's does not.
        window.makeFirstResponder(try XCTUnwrap(text(host), "no search field"))
        let field = try XCTUnwrap(window.firstResponder as? NSTextView, "the search field has no focus")
        field.insertText("split", replacementRange: NSRange(location: NSNotFound, length: 0))
        settle(0.6)
        let first = selectedRow(in: host)
        key(125, "\u{F701}", in: window)
        settle(0.4)
        let second = selectedRow(in: host)
        XCTAssertTrue(first?.contains("Split") == true, "first result: \(first ?? "none")")
        XCTAssertNotNil(second)
        XCTAssertNotEqual(first, second, "the arrow did not move the selection")
        // Return runs the marked row. "Larger Text" style rows change a number
        // and nothing else, so one of those is what is run.
        field.selectAll(nil)
        field.insertText("bigger text", replacementRange: NSRange(location: NSNotFound, length: 0))
        settle(0.6)
        XCTAssertTrue(selectedRow(in: host)?.contains("Bigger Text") == true, selectedRow(in: host) ?? "none")
        let size = settings.terminalFontSize
        key(36, "\r", in: window)
        settle(0.5)
        XCTAssertEqual(settings.terminalFontSize, size + 1, "Return did not run the marked row exactly once")
        settings.terminalFontSize = size
        window.orderOut(nil)
        window.contentView = nil
    }

    private func selectedRow(in host: NSView) -> String? {
        func find(_ any: Any, depth: Int) -> String? {
            guard depth < 60, let node = any as? NSObject else { return nil }
            let selected = (node as? NSAccessibilityElementProtocol & NSAccessibilityProtocol)?.isAccessibilitySelected()
                ?? (node.responds(to: NSSelectorFromString("isAccessibilitySelected"))
                    && node.value(forKey: "accessibilitySelected") as? Bool == true)
            if selected, let label = value(node, "accessibilityLabel") as? String { return label }
            return (value(node, "accessibilityChildren") as? [Any] ?? []).lazy.compactMap { find($0, depth: depth + 1) }.first
        }
        return find(host, depth: 0)
    }

    #if !UIQA_BASE
    /// Item 08: Tab reaches the choices, the ring shows there, and the arrows
    /// move the choice. Item 12: a failure on a short pane is brought forward.
    func testKeyboardAndShortPane() throws {
        // This build's own defaults: full keyboard navigation, for this process.
        UserDefaults.standard.set(2, forKey: "AppleKeyboardUIMode")
        defer { UserDefaults.standard.removeObject(forKey: "AppleKeyboardUIMode") }
        let bench = WorkbenchModel(text: "ls -l")
        bench.section = .explain
        let window = KeyWindow(contentRect: NSRect(x: 40, y: 40, width: 560, height: 320),
                               styleMask: [.borderless], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        let host = NSHostingView(rootView: CommandCenterView(workbench: bench)
            .environmentObject(settings).environmentObject(store)
            .background(Theme.current(for: .light, themeID: settings.appThemeID).background))
        window.contentView = host
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
        settle(0.8)
        var moved = false
        for _ in 0..<14 where !moved {
            key(48, "\t", in: window)
            let before = bench.section
            key(124, "\u{F703}", in: window)
            moved = bench.section != before
        }
        XCTAssertTrue(moved, "Tab and an arrow never changed the page")
        capture(host, "focus-studio-560x320-light")
        window.orderOut(nil)
        window.contentView = nil

        let http = HTTPClientModel(id: UUID())
        http.urlText = "http://127.0.0.1:1/nothing"
        let short = NSWindow(contentRect: NSRect(x: -4000, y: -4000, width: 420, height: 301),
                             styleMask: [.borderless], backing: .buffered, defer: false)
        short.isReleasedWhenClosed = false
        let pane = NSHostingView(rootView: HTTPClientPaneView(model: http)
            .environmentObject(settings).environmentObject(store)
            .background(Theme.current(for: .light, themeID: settings.appThemeID).background))
        pane.sizingOptions = []
        short.contentView = pane
        short.orderFrontRegardless()
        settle(0.5)
        http.send(settings: settings)
        let deadline = Date().addingTimeInterval(8)
        while http.lastError == nil && Date() < deadline { settle(0.1) }
        XCTAssertNotNil(http.lastError)
        settle(0.5)
        capture(pane, "http-failed-420x301-light")
        short.orderOut(nil)
        short.contentView = nil
    }

    /// Item 02: opening a file in a wide pane leaves no drawer waiting. Item
    /// 06: what a method hides and what is switched off count as unsent work.
    func testUnsentWork() throws {
        let http = HTTPClientModel(id: UUID())
        send(http, "/guides")
        XCTAssertFalse(http.holdsUnsentWork, "what was sent is not unsent")
        http.method = .post
        http.bodyText = "{}"
        http.method = .get
        XCTAssertTrue(http.holdsUnsentWork, "a body the method hides is still work")
        http.bodyText = ""
        XCTAssertFalse(http.holdsUnsentWork)
        http.headerFields = [HTTPHeaderField(name: "X-Off", value: "1", isEnabled: false)]
        XCTAssertTrue(http.holdsUnsentWork, "a row switched off is still work")
    }

    /// Item 25: choosing a file at the default width never moves the list.
    func testFilesListHoldsStill() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("uiqa-still")
        try? FileManager.default.removeItem(at: folder)
        try FileManager.default.createDirectory(at: folder.appendingPathComponent("Folder"), withIntermediateDirectories: true)
        try "text".write(to: folder.appendingPathComponent("file.txt"), atomically: true, encoding: .utf8)
        defer { try? FileManager.default.removeItem(at: folder) }
        let files = FileBrowserModel(path: folder.path)
        files.showTree = true
        files.showPreview = true
        let host = NSHostingView(rootView: FilePaneView(model: files).environmentObject(settings).environmentObject(store))
        host.sizingOptions = []
        let window = NSWindow(contentRect: NSRect(x: -4000, y: -4000, width: 420, height: 320),
                              styleMask: [.borderless], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = host
        window.orderFrontRegardless()
        // Wait for the listing rather than a fixed second: after the long capture
        // test it arrived 4.08 s after opening (0.21 s alone), work queued by the
        // earlier windows, not a stall (Phase 8 diagnosis).
        let opened = Date()
        while files.isLoading && Date().timeIntervalSince(opened) < 15 { settle(0.05) }
        settle(1)
        func top() -> CGFloat? {
            func table(_ view: NSView) -> NSTableView? { (view as? NSTableView) ?? view.subviews.lazy.compactMap(table).first }
            return table(host).map { $0.convert($0.bounds, to: nil).maxY }
        }
        let rest = try XCTUnwrap(top(), "no list (items \(files.items.count), loading \(files.isLoading), error \(files.errorMessage ?? "none"))")
        for name in ["file.txt", "Folder", "file.txt"] {
            files.selection = files.items.first { $0.name == name }?.path
            settle(0.5)
            XCTAssertEqual(top(), rest, "choosing \(name) moved the list")
        }
        window.orderOut(nil)
        window.contentView = nil
    }
    #endif

    private func key(_ code: UInt16, _ characters: String, in window: NSWindow) {
        for kind in [NSEvent.EventType.keyDown, .keyUp] {
            NSApp.postEvent(NSEvent.keyEvent(
                with: kind, location: .zero, modifierFlags: [124, 125].contains(code) ? [.function, .numericPad] : [],
                timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber, context: nil,
                characters: characters, charactersIgnoringModifiers: characters, isARepeat: false, keyCode: code)!,
                atStart: false)
        }
        pump(0.25)
    }

    private func capture(_ host: NSView, _ name: String) {
        guard let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(host.bounds.width) * 2,
                                         pixelsHigh: Int(host.bounds.height) * 2, bitsPerSample: 8, samplesPerPixel: 4,
                                         hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
                                         bytesPerRow: 0, bitsPerPixel: 0) else { return }
        rep.size = host.bounds.size
        host.cacheDisplay(in: host.bounds, to: rep)
        try? rep.representation(using: .png, properties: [:])?.write(to: out.appendingPathComponent("\(name).png"))
    }

    /// Item 06 with real events: clicking, arrowing, Return, double-click and
    /// filtering send nothing; Fetch again sends one GET.
    func testRequestIntent() throws {
        func hits() -> Int {
            Int((try? String(contentsOf: URL(string: site + "/count")!, encoding: .utf8)) ?? "") ?? -1
        }
        UserDefaults.standard.set(false, forKey: "httpCacheSendCookies")
        BrowserVisitLog.shared.clear()
        for name in ["beta", "alpha"] {
            BrowserVisitLog.shared.record(url: URL(string: site + "/intent-\(name)")!, title: "Visit \(name)",
                                          statusCode: 200, userAgent: nil)
        }
        let folder = try XCTUnwrap(HTTPCollections.shared.collections.first).folder
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try "### Saved one\nGET \(site)/intent-saved\n".write(
            to: folder.appendingPathComponent("intent.http"), atomically: true, encoding: .utf8)
        HTTPCollections.shared.reload()
        let id = UUID()
        HTTPHistoryStore.append(HTTPHistoryEntry(
            id: UUID(), sentAt: Date(), method: "GET", url: site + "/intent-history", headers: [], body: nil,
            statusCode: 200, errorDescription: nil, pinned: false), scope: id)
        defer {
            BrowserVisitLog.shared.clear()
            try? FileManager.default.removeItem(at: folder.appendingPathComponent("intent.http"))
            HTTPHistoryStore.clear(scope: id)
        }

        for (content, row) in [("cache", "Visit alpha"), ("history", "intent-history"), ("collections", "Saved one")] {
            UserDefaults.standard.set(content, forKey: "httpSidebarContent")
            let model = HTTPClientModel(id: id)
            model.urlText = ""
            let window = KeyWindow(contentRect: NSRect(x: 40, y: 40, width: 300, height: 420),
                                   styleMask: [.borderless], backing: .buffered, defer: false)
            window.isReleasedWhenClosed = false
            let host = NSHostingView(rootView: HTTPSidebarView(model: model)
                .environmentObject(settings).environmentObject(store))
            window.contentView = host
            try bringToFront(window)
            let at = try XCTUnwrap(centre(of: row, in: host, window: window), "\(content): no row \(row)")
            // The first click on a new window only gives it the keyboard.
            click(at, in: window, count: 1)
            click(at, in: window, count: 1)
            let before = hits()
            for key in [125, 126, 36] as [UInt16] where content == "cache" { type(key, in: window) }
            if content != "cache" { XCTAssertEqual(model.urlText, "", "\(content): selecting replaced the draft") }
            settle(0.5)
            XCTAssertEqual(hits(), before, "\(content): selecting, arrowing or Return sent a request")
            if content == "cache" {
                click(at, in: window, count: 1, then: 0.05)
                click(at, in: window, count: 2)
                settle(0.5)
                XCTAssertEqual(hits(), before, "cache: a double-click sent a request")
                click(at, in: window, count: 1)
                press("Fetch again", in: host)
                let deadline = Date().addingTimeInterval(8)
                while hits() == before && Date() < deadline { settle(0.2) }
                XCTAssertEqual(hits(), before + 1, "cache: Fetch again sends exactly one GET")
                XCTAssertTrue(model.urlText.hasSuffix("/intent-alpha"), "cache: \(model.urlText)")
            } else {
                type(36, in: window)
                XCTAssertTrue(model.urlText.contains("/intent-"), "\(content): Return did not load")
                // Let go first: an opened request with its address cleared is an unsaved edit.
                model.closeOpened()
                model.urlText = ""
                click(at, in: window, count: 1, then: 0.05)
                click(at, in: window, count: 2)
                XCTAssertTrue(model.urlText.contains("/intent-"), "\(content): double-click did not load")
                XCTAssertEqual(hits(), before, "\(content): loading a draft sent a request")
            }
            window.orderOut(nil)
            window.contentView = nil
        }
    }

    private final class KeyWindow: NSWindow {
        // A test host is not let become the active app, and views ask.
        override var canBecomeKey: Bool { true }
        override var isKeyWindow: Bool { true }
        override var isMainWindow: Bool { true }
    }

    /// Real clicks only land in the active app: behind another one, a row never
    /// gets a single click, and Return has nothing to load. macOS will not let a
    /// test host activate itself, so it is opened again, as the Dock would.
    private func bringToFront(_ window: NSWindow) throws {
        NSApp.setActivationPolicy(.regular)
        window.makeKeyAndOrderFront(nil)
        // The `open` command: asking from inside the process is ignored.
        _ = try Process.run(URL(fileURLWithPath: "/usr/bin/open"), arguments: [Bundle.main.bundlePath])
        let deadline = Date().addingTimeInterval(8)
        while !NSApp.isActive && Date() < deadline { pump(0.2) }
        try XCTSkipUnless(NSApp.isActive, "the test app could not be brought to the front; leave the Mac alone and run it again")
        settle(0.8)
    }

    private func centre(of label: String, in host: NSView, window: NSWindow) -> NSPoint? {
        func find(_ any: Any, depth: Int) -> NSRect? {
            guard depth < 60, let node = any as? NSObject else { return nil }
            let text = [value(node, "accessibilityLabel"), value(node, "accessibilityValue")]
                .compactMap { $0 as? String }.joined(separator: " ")
            let frame = screenFrame(node)
            if text.contains(label), frame.height > 0, frame.height < 80 { return frame }
            for child in value(node, "accessibilityChildren") as? [Any] ?? [] {
                if let found = find(child, depth: depth + 1) { return found }
            }
            return nil
        }
        // A List's rows are a table's, which the walk above does not reach.
        func table(_ view: NSView) -> NSTableView? {
            (view as? NSTableView) ?? view.subviews.lazy.compactMap(table).first
        }
        if let list = table(host) {
            guard list.numberOfRows > 0 else { return nil }
            let row = list.rect(ofRow: 0)
            return list.convert(NSPoint(x: row.midX, y: row.midY), to: nil)
        }
        return find(host, depth: 0).map { window.convertPoint(fromScreen: NSPoint(x: $0.midX, y: $0.midY)) }
    }

    private func click(_ point: NSPoint, in window: NSWindow, count: Int, then pause: Double = 0.7) {
        func event(_ type: NSEvent.EventType) -> NSEvent {
            NSEvent.mouseEvent(with: type, location: point, modifierFlags: [],
                               timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber,
                               context: nil, eventNumber: 0, clickCount: count, pressure: 1)!
        }
        // Through the app's own queue, which is what gesture recognisers watch.
        NSApp.postEvent(event(.leftMouseDown), atStart: false)
        NSApp.postEvent(event(.leftMouseUp), atStart: false)
        pump(pause)
    }

    private func pump(_ seconds: Double) {
        let end = Date().addingTimeInterval(seconds)
        repeat {
            if let next = NSApp.nextEvent(matching: .any, until: Date().addingTimeInterval(0.02),
                                          inMode: .default, dequeue: true) {
                NSApp.sendEvent(next)
            }
        } while Date() < end
    }

    private func type(_ code: UInt16, in window: NSWindow) {
        let characters = [125: "\u{F701}", 126: "\u{F700}", 36: "\r"][Int(code)] ?? ""
        for kind in [NSEvent.EventType.keyDown, .keyUp] {
            window.sendEvent(NSEvent.keyEvent(
                with: kind, location: .zero, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
                windowNumber: window.windowNumber, context: nil, characters: characters,
                charactersIgnoringModifiers: characters, isARepeat: false, keyCode: code)!)
        }
        settle(0.3)
    }

    // MARK: Scenes

    /// O2: the Authorization section of the request editor, in each state. Only variable
    /// names are shown; the one secret here is a synthetic value in the disposable Keychain.
    private func auth(dark: Bool) {
        let model = HTTPClientModel(id: UUID())
        model.urlText = "https://api.example/v1/items"
        let view = HTTPRequestBuilderView(model: model)
        for width in [360, 640] { shoot(view, "http-auth-none", width, 480, dark: dark) }
        model.auth = HTTPAuth(kind: .bearer, secret: "token")
        for width in [360, 640] { shoot(view, "http-auth-no-collection", width, 480, dark: dark) }

        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("ui-qa-auth-\(UUID().uuidString)")
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let id = HTTPCollections.shared.add(folder: folder)
        defer {
            if let collection = HTTPCollections.shared.collection(id) {
                try? HTTPCollections.shared.remove("token", environment: "dev", in: collection)
            }
            HTTPCollections.shared.remove(id)
            try? FileManager.default.removeItem(at: folder)
        }
        HTTPCollections.shared.choose(environment: "dev", for: id)
        if let collection = HTTPCollections.shared.collection(id) {
            try? HTTPCollections.shared.set("token", value: "ui-qa-synthetic-value", secret: ["api.example"], environment: "dev", in: collection)
        }
        model.collectionID = id
        for width in [360, 640] { shoot(view, "http-auth-bearer", width, 480, dark: dark) }
        model.auth = HTTPAuth(kind: .basic, username: "token", secret: "token")
        for width in [360, 640] { shoot(view, "http-auth-basic", width, 480, dark: dark) }
        model.auth = HTTPAuth(kind: .bearer, secret: "token")
        model.headerFields = [HTTPHeaderField(name: "Authorization", value: "Bearer typed-by-hand-1")]
        for width in [360, 640] { shoot(view, "http-auth-conflict", width, 480, dark: dark) }
    }

    private func http(dark: Bool) {
        UserDefaults.standard.set("auto", forKey: "httpHistoryPlacement")
        UserDefaults.standard.set("history", forKey: "httpSidebarContent")
        let id = UUID()
        seedHistory(id)
        let model = HTTPClientModel(id: id)
        for path in ["/api", "/files", "/guides"] { send(model, path) }
        model.responseTab = .extract
        let view = HTTPClientPaneView(model: model)
        for width in [360, 420, 480, 520, 559, 560, 600, 601, 640, 720, 900] {
            shoot(view, "http-extract", width, 680, dark: dark)
        }
        for height in [301, 340] {
            for width in [420, 560] { shoot(view, "http-extract", width, height, dark: dark) }
        }
        model.responseTab = .body
        send(model, "/redirect")
        for width in [360, 560] { shoot(view, "http-redirect", width, 680, dark: dark) }
        send(model, "/json")
        for width in [360, 420, 520] { shoot(view, "http-json", width, 680, dark: dark) }
        // Response > Headers (Phase 5): repeats, a long value, an empty one.
        send(model, "/headers")
        model.responseTab = .headers
        for width in [360, 420, 520, 560, 720, 900] { shoot(view, "http-headers", width, 680, dark: dark) }
        for width in [420, 560] { shoot(view, "http-headers", width, 301, dark: dark) }
        // Request > Params (O1): query rows beside the raw URL, with duplicates, an empty value,
        // a variable and a long value. Showing them sends nothing.
        model.responseTab = .body
        model.urlText = site + "/api?a=1&a=2&empty=&flag&{{key}}={{value}}&long=" + String(repeating: "abcdef", count: 14) + "#frag"
        model.builderSection = .params
        for width in [360, 420, 520, 720, 900] { shoot(view, "http-params", width, 680, dark: dark) }
        for width in [420, 560] { shoot(view, "http-params", width, 301, dark: dark) }
        model.urlText = site + "/api"
        for width in [360, 560] { shoot(view, "http-params-empty", width, 680, dark: dark) }
        model.builderSection = .headers
        // Response > Extraction (Phase 6): the grouped navigator beside a list and as a
        // menu, for a page and for data. Selection only; nothing is sent by it.
        send(model, "/guides")
        model.responseTab = .extract
        shoot(view, "http-extract-nav-warm", 560, 680, dark: dark)   // lets the reading finish first
        settle(0.5)
        model.extraction.select(.links)
        for width in [360, 420, 520, 560, 720, 900] { shoot(view, "http-extract-nav-page", width, 680, dark: dark) }
        for width in [420, 560] { shoot(view, "http-extract-nav-page", width, 301, dark: dark) }
        send(model, "/json")
        for width in [360, 560, 900] { shoot(view, "http-extract-nav-data", width, 680, dark: dark) }
        // Site Explorer › Crawl (Phase 7): with no crawl, then a finished crawl of the
        // fixture started by the pane's own question and yes. fixture.py serves the
        // same page at every path, so the crawl is robots.txt and two pages.
        model.show(.siteExplorer(.crawl))
        for width in [360, 560, 900] { shoot(view, "explorer-crawl-empty", width, 680, dark: dark) }
        send(model, "/guides")
        model.extraction.ensureExtracted()
        let read = Date().addingTimeInterval(10)
        while model.extraction.extraction?.page == nil && Date() < read { settle(0.1) }
        XCTAssertTrue(model.proposeCrawl(settings: settings), "the crawl sheet could be opened")
        if let proposal = model.crawl.proposal {
            XCTAssertTrue(model.confirmCrawl(proposal.id, limits: CrawlLimits(maxPages: 10, maxDepth: 1, delay: 0.5), settings: settings))
        }
        let crawled = Date().addingTimeInterval(20)
        while (model.crawl.isActive || model.crawl.crawler.isIdle) && Date() < crawled { settle(0.2) }
        XCTAssertFalse(model.crawl.isActive, "the fixture crawl finished")
        XCTAssertFalse(model.crawl.crawler.isIdle, "a crawl was started and is shown")
        for width in [360, 420, 560, 900] { shoot(view, "explorer-crawl-results", width, 680, dark: dark) }
        for width in [420, 560] { shoot(view, "explorer-crawl-results", width, 301, dark: dark) }
        model.crawl.clear()

        // Site Explorer › Site Map (O3): with no site mapped, then a synthetic site
        // answered by the Console's own seam (no network), shown at the root and
        // from a deep folder the Console is in, which the map opens to.
        model.show(.siteExplorer(.siteMap))
        for width in [360, 560, 900] { shoot(view, "explorer-map-empty", width, 680, dark: dark) }
        model.explorer.fetcher = { spec, _ in
            let paths = ["/blog/2024/a-rather-long-post-name-that-will-not-fit-in-a-narrow-pane-at-all", "/blog/2024/post-2",
                         "/blog/about", "/docs/guide/install/macos/apple-silicon/notes", "/my%20docs/a%20b.txt",
                         "/search?q=a", "/search?q=b", "/zeta"]
            let text: String
            var type = "text/html"
            if spec.url.hasSuffix("/robots.txt") {
                text = "User-agent: *\nDisallow: /admin/\nSitemap: https://map.example.test/sitemap.xml\n"
                type = "text/plain"
            } else if spec.url.hasSuffix("/sitemap.xml") {
                text = "<?xml version=\"1.0\"?><urlset xmlns=\"http://www.sitemaps.org/schemas/sitemap/0.9\">"
                    + paths.map { "<url><loc>https://map.example.test\($0)</loc></url>" }.joined() + "</urlset>"
                type = "application/xml"
            } else {
                text = "<html><body><a href=\"/linked\">x</a></body></html>"
            }
            return HTTPResponseSummary(statusCode: 200, headers: [HTTPHeaderField(name: "Content-Type", value: type)],
                                       body: Data(text.utf8), finalURL: spec.url, startedAt: Date(), duration: 0.01)
        }
        model.explorer.mapSite("https://map.example.test/", settings: settings)
        let mapped = Date().addingTimeInterval(15)
        while (model.explorer.isWorking || model.explorer.pathTree == nil) && Date() < mapped { settle(0.1) }
        XCTAssertNotNil(model.explorer.pathTree, "the synthetic site was mapped")
        for width in [360, 420, 560, 900] { shoot(view, "explorer-map-root", width, 680, dark: dark) }
        for width in [420, 560] { shoot(view, "explorer-map-root", width, 301, dark: dark) }
        XCTAssertTrue(model.explorer.showInConsole(["blog", "2024"]))
        model.show(.siteExplorer(.console))
        model.show(.siteExplorer(.siteMap))
        for width in [360, 420, 560, 900] { shoot(view, "explorer-map-deep", width, 680, dark: dark) }
        for width in [420, 560] { shoot(view, "explorer-map-deep", width, 301, dark: dark) }
        model.show(.requests)
        model.responseTab = .body
    }

    // MARK: Web Studio in its three hosts (Phase 8)

    /// The pane as the app hosts it: a split-pane leaf, the docked side panel and
    /// a pop-out window. Sizes a host cannot take are not drawn: the dock's
    /// floor for Web Studio is 360×340 (`SidePanel.dockMinimum`) and its widest
    /// is 1200 (the panel width range); a Web Studio pop-out window is at least
    /// that plus its 44 pt bar, 360×384 (`SidePanel.popOutMinimum`, A52).
    private enum Host: String, CaseIterable {
        case split, dock, popout

        var widths: [Int] {
            switch self {
            case .split: return [280, 360, 600, 601, 900, 1200, 1400]
            case .dock: return [360, 600, 601, 900, 1200]
            case .popout: return [360, 600, 601, 900, 1200, 1400]
            }
        }

        /// Short and tall: each host's own floor and 680 (review M3).
        var heights: [Int] {
            switch self {
            case .dock: return [340, 680]
            case .popout: return [384, 680]
            case .split: return [301, 680]
            }
        }
    }

    @ViewBuilder
    private func hosted(_ host: Host, _ model: HTTPClientModel, node: PaneNode) -> some View {
        switch host {
        case .split:
            PaneTreeView(node: node)
        case .dock:
            DockRegionView()
        case .popout:
            PopOutFrame(title: SidePanel.http.title, icon: SidePanel.http.icon, bringBack: {},
                        contentMinimum: SidePanel.http.popOutMinimum) {
                HTTPClientPaneView(model: model)
            }
        }
    }

    /// Sends, then waits for Extract to have read the page.
    private func sendAndRead(_ model: HTTPClientModel, _ path: String) {
        send(model, path)
        model.extraction.ensureExtracted()
        let read = Date().addingTimeInterval(10)
        while model.extraction.extraction?.page == nil && Date() < read { settle(0.1) }
    }

    private func hosts(dark: Bool) {
        UserDefaults.standard.set("auto", forKey: "httpHistoryPlacement")
        let previews = settings.httpImagePreviews
        defer { settings.httpImagePreviews = previews }
        settings.httpImagePreviews = false
        closeAllPanels()
        store.openPanel(.http)
        for host in Host.allCases {
            // The dock shows the shared side panel's model; the others a pane's own.
            let model = host == .dock ? store.panelHTTPClient : HTTPClientModel(id: UUID())
            let node = PaneNode(content: .http(model))
            let view = hosted(host, model, node: node)
            let name = "host-\(host.rawValue)"
            sendAndRead(model, "/images")
            for state in ["requests", "images", "network", "crawl"] {
                switch state {
                case "requests": model.show(.requests); model.responseTab = .body
                case "images": model.show(.requests); model.responseTab = .extract; model.extraction.select(.images)
                case "network": model.show(.network(.hostLookup))
                default: model.show(.siteExplorer(.crawl))
                }
                for width in host.widths {
                    for height in host.heights { shoot(view, "\(name)-\(state)", width, height, dark: dark) }
                }
            }
            // A35 and A40 at the real hosts: one point either side of 520.
            model.show(.network(.hostLookup))
            for width in [519, 520] { shoot(view, "\(name)-network-edge", width, 680, dark: dark) }
            model.show(.requests)
            model.responseTab = .extract
            for width in [519, 520] { shoot(view, "\(name)-images-edge", width, 680, dark: dark) }
            model.responseTab = .body
        }
        // Two Web Studio panes side by side, with the shared panel docked beside them.
        let left = HTTPClientModel(id: UUID()), right = HTTPClientModel(id: UUID())
        send(left, "/guides")
        sendAndRead(right, "/images")
        right.responseTab = .extract
        right.extraction.select(.images)
        let split = PaneNode(content: .split(.horizontal, [PaneNode(content: .http(left)), PaneNode(content: .http(right))]))
        let both = HStack(spacing: 0) {
            PaneTreeView(node: split)
            DockRegionView().frame(width: 420)
        }
        for width in [1200, 1400] { shoot(both, "host-two-panes", width, 680, dark: dark) }
        right.responseTab = .body
        // Phase 9 open item 3: the Images footer with "Image Previews".
        let images = HTTPClientModel(id: UUID())
        sendAndRead(images, "/images")
        images.responseTab = .extract
        images.extraction.select(.images)
        let pane = HTTPClientPaneView(model: images)
        for width in [360, 420, 480, 520, 560] {
            for height in [301, 680] { shoot(pane, "http-images-footer", width, height, dark: dark) }
        }
        // Through the Extract tab's own breakpoints (110 scroll, 170 menu row) and
        // the response's detail line (230), in steps small enough to cross each.
        for height in stride(from: 240, through: 480, by: 20) {
            shoot(pane, "http-images-height", 420, height, dark: dark)
        }
        closeAllPanels()
    }

    /// Rows that used to read alike: one path on two hosts, a long path, a
    /// pinned entry and a failure. Invented addresses, never sent.
    private func seedHistory(_ scope: UUID) {
        let rows: [(String, String, Int?, Bool)] = [
            ("GET", "http://docs.example.test/guides", 200, false),
            ("GET", "http://other.example.test/guides", 404, false),
            ("DELETE", "http://api.example.test/v2/projects/alpha/members/settings?token=secret-value", 500, true),
            ("POST", "http://api.example.test:8080/v2/sessions", nil, false),
        ]
        for (index, row) in rows.enumerated() {
            HTTPHistoryStore.append(HTTPHistoryEntry(
                id: UUID(), sentAt: Date().addingTimeInterval(-Double(3600 * (index + 1))), method: row.0,
                url: row.1, headers: [], body: nil, statusCode: row.2,
                errorDescription: row.2 == nil ? "Could not connect to the server." : nil,
                pinned: row.3), scope: scope)
        }
    }

    private func inspector(dark: Bool) {
        let model = HTTPClientModel(id: UUID())
        model.mode = .lookup
        let view = HTTPClientPaneView(model: model)
        for width in [360, 420, 560] {
            // Phase 3 (D50): "This Mac" is now the Local Network group. Its first page,
            // Interfaces, is a list row, not a button, so the pane is put there directly.
            model.networkDestination = .interfaces
            shoot(view, "inspector-thismac", width, 420, dark: dark)
            model.networkDestination = .hostLookup
            shoot(view, "inspector-endpoint", width, 350, dark: dark)
            shoot(view, "inspector-endpoint", width, 680, dark: dark)
            model.networkDestination = .tunnels
            shoot(view, "network-tunnels", width, 520, dark: dark)
            model.networkDestination = .neighbors
            shoot(view, "network-neighbors", width, 420, dark: dark)
            // O4: Network → Overview, with nothing recorded, then with a path report and a
            // recording log (posted as macOS would; nothing is read or sent).
            model.networkDestination = .overview
            shoot(view, "network-overview-empty", width, 640, dark: dark)
        }
        model.networkInspector.setRecording(true)
        NotificationCenter.default.post(name: NetworkWatch.observedPath, object: NetworkWatch.Observation(
            at: Date(), status: "Available", interfaces: ["en0", "utun3"], capabilities: "IPv4, IPv6, DNS"))
        for width in [360, 420, 560] { shoot(view, "network-overview-recorded", width, 640, dark: dark) }
        model.networkInspector.setRecording(false)
        model.networkInspector.clearHistory()
        model.networkDestination = .hostLookup
        settings.uiFontDesign = .monospaced
        for width in [360, 420, 560] { shoot(view, "inspector-mono", width, 350, dark: dark) }
        settings.uiFontDesign = .system
    }

    private func studio(dark: Bool) {
        let workbench = WorkbenchModel(text: "ls -lth | head -3")
        let view = CommandCenterView(workbench: workbench)
        for (width, height) in [(360, 650), (530, 480), (531, 480), (560, 328), (560, 480), (560, 650), (639, 650), (640, 650), (719, 650), (720, 650), (879, 650), (880, 650), (1111, 650), (1112, 650)] {
            shoot(view, "studio", width, height, dark: dark)
        }
        // One column: the program's page, reached from the list.
        shoot(view, "studio-reading", 360, 650, dark: dark, press: "afconvert")
        // A tall saved height must show as what fits and stay saved.
        UserDefaults.standard.set(620.0, forKey: "cheatsheet.workbench.height")
        for height in [480, 650] { shoot(view, "studio-saved620", 560, height, dark: dark) }
        XCTAssertEqual(UserDefaults.standard.double(forKey: "cheatsheet.workbench.height"), 620,
                       "a short layout wrote over the saved height")
        UserDefaults.standard.removeObject(forKey: "cheatsheet.workbench.height")
        for (name, text) in [("two-reads", "ls -lth | head -3"),
                             ("mixed", "rm -rf build | frobnicate --all"),
                             ("empty", "")] {
            let draft = WorkbenchModel(text: text)
            draft.section = .validate
            shoot(CommandCenterView(workbench: draft), "validate-\(name)", 560, 650, dark: dark)
        }
    }

    private func panels(dark: Bool) {
        for width in [360, 420] { shoot(ByteToolsPaneView(model: ByteToolsModel()), "bytes", width, 600, dark: dark) }
        for width in [340, 420, 640] {
            shoot(SkillsView(), "skills", width, 420, dark: dark)
            shoot(TaskManagerView(), "tasks", width, 320, dark: dark)
        }
        for (width, height) in [(420, 420), (300, 150)] {
            shoot(DataPanelView(model: DataPanelModel()), "data", width, height, dark: dark)
            shoot(BytesViewerPaneView(model: BytesViewerModel()), "hex", width, height, dark: dark)
        }
        shoot(SiteExplorerView(explorer: SiteExplorerModel()), "explore", 360, 420, dark: dark)
    }

    private func send(_ model: HTTPClientModel, _ path: String) {
        model.method = .get
        model.urlText = site + path
        model.send(settings: settings)
        let deadline = Date().addingTimeInterval(15)
        while model.isSending && Date() < deadline { settle(0.1) }
        XCTAssertNil(model.lastError, "fixture request failed: is ui-qa/fixture.py running?")
    }

    // MARK: The shell

    private static let strip: [SidePanel] = [.notes, .commandCenter, .http, .byteTools, .data]

    private func openStrip() {
        Self.strip.forEach { store.openPanel($0) }
        store.openPanelExpanded(.notes)
        store.toggleRightPanelExpanded()
    }

    private func closeAllPanels() {
        SidePanel.allCases.filter { store.openPanels.contains($0) }.forEach { store.closePanel($0) }
        store.closeRightRegion()
    }

    private func notesModel() -> NotesModel {
        let model = NotesModel()
        model.notes.forEach { model.delete($0.id) }
        for title in ["Release checklist for the narrow panel work",
                      "A second note with a long title of its own", "Short"] {
            model.setText(title, for: model.newNote())
        }
        return model
    }

    private func shell(dark: Bool) {
        openStrip()
        for width in [300, 420, 640] { shoot(DockRegionView(), "dock-strip", width, 420, dark: dark) }
        shoot(SidebarRail(), "rail", 56, 620, dark: dark)
        store.closeRightRegion()
        shoot(SidebarRail(), "rail-hidden", 56, 620, dark: dark)
        closeAllPanels()
        shoot(SidebarView(), "sidebar", 260, 560, dark: dark)
        shoot(NotesPaneView(model: notesModel()), "notes", 420, 320, dark: dark)
        shoot(CommandPaletteView(), "palette", 560, 370, dark: dark)

        let file = FileManager.default.temporaryDirectory.appendingPathComponent("uiqa-bytes.bin")
        try? Data((0..<4096).map { UInt8($0 % 251) }).write(to: file)
        let bytes = BytesViewerModel()
        bytes.open(url: file)
        settle(0.5)
        for width in [420, 640] { shoot(BytesViewerPaneView(model: bytes), "hexfile", width, 360, dark: dark) }
    }

    /// Files, the status strip and the composer's send button. Values are invented.
    private func detail(dark: Bool) {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("uiqa-files")
        try? FileManager.default.removeItem(at: folder)
        try? FileManager.default.createDirectory(at: folder.appendingPathComponent("Sources"), withIntermediateDirectories: true)
        for name in ["README.md", "package.json", "quarterly-report-final-v1.txt", "quarterly-report-final-v2.txt",
                     "プロジェクトの概要と今後の予定について.txt"] {
            try? Data("# Example\n\nA short file.\n".utf8).write(to: folder.appendingPathComponent(name))
        }
        let files = FileBrowserModel(path: folder.path)
        settle(0.6)
        for width in [340, 420] { shoot(FilePaneView(model: files), "files-list", width, 320, dark: dark) }
        files.selection = files.items.first { $0.name == "README.md" }?.path
        settle(0.6)
        for width in [360, 420, 421, 640] { shoot(FilePaneView(model: files), "files-selected", width, 320, dark: dark) }
        #if !UIQA_BASE
        shoot(FilePaneView(model: files), "files-preview", 360, 320, dark: dark, press: "Show Preview")
        #endif

        #if !UIQA_BASE
        let remote = StatusFacts(remote: true, identity: "deploy@build-runner-07.staging.example.internal", uid: nil,
                                 directory: "/srv/releases/current/application", branch: nil,
                                 exit: "Exit 127", duration: "1m 12s", failed: true)
        let root = StatusFacts(remote: false, identity: "someone@Example Mac", uid: 0, directory: "~/Projects/example",
                               branch: "feature/a-long-branch-name-for-the-narrow-strip", exit: "Exit 0", duration: "0.4s",
                               failed: false)
        let figures = AnyView(Text("CPU 12%   RAM 8 GB   NET 1 KB/s").font(.system(size: 11)))
        for width in [200, 360, 560, 1000] {
            shoot(StatusStrip(facts: remote, trailing: figures).padding(.horizontal, 14), "status-remote", width, 28, dark: dark)
            shoot(StatusStrip(facts: root, trailing: figures).padding(.horizontal, 14), "status-root", width, 28, dark: dark)
        }
        shoot(SendPress(), "composer-press", 360, 120, dark: dark)
        #endif
    }

    #if !UIQA_BASE

    /// Item 30: the send button at rest, then held at the old scale and the new.
    private struct SendPress: View {
        var body: some View {
            let accent = AppSettings.shared.resolvedAccentHex
            HStack(spacing: 40) {
                ForEach([(false, 1.0), (true, 0.92), (true, 0.97)], id: \.1) { pressed, scale in
                    PressScaleButtonStyle.PressedFace(pressed: pressed, scale: scale, accent: accent) {
                        Image(systemName: "arrow.up").font(.system(size: 12, weight: .bold))
                            .foregroundStyle(Color(hex: PanelInk.ink(on: accent)))
                            .frame(width: 26, height: 26)
                            .background(Circle().fill(AppSettings.shared.accentColor))
                    }
                    .border(Color.gray.opacity(0.5), width: 0.5)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    #endif

    #if !UIQA_BASE
    /// Items 16 and 17: a tab closes without being selected first, hiding the
    /// region keeps its panels, and closing one removes exactly that one.
    func testTabsAndPanels() throws {
        let notes = notesModel()
        let kept = try XCTUnwrap(notes.openIDs.last)
        notes.selectedID = kept
        let background = try XCTUnwrap(notes.openIDs.dropFirst().first)
        let open = notes.openIDs.count
        let title = try XCTUnwrap(notes.note(background)).title
        pressing("Close \(title)", in: NotesPaneView(model: notes), width: 640, height: 320)
        XCTAssertEqual(notes.openIDs.count, open - 1, "one tab closed")
        XCTAssertFalse(notes.openIDs.contains(background), "and it was the one asked for")
        XCTAssertEqual(notes.selectedID, kept, "the current tab stayed current")

        closeAllPanels()
        openStrip()
        let set = store.openPanels
        pressing("Hide panels", in: DockRegionView(), width: 640, height: 420)
        XCTAssertFalse(store.rightRegionOpen)
        XCTAssertEqual(store.openPanels, set, "hiding keeps the panels")
        store.toggleRightRegion()
        pressing("Close \(SidePanel.data.title)", in: DockRegionView(), width: 640, height: 420)
        XCTAssertEqual(store.openPanels, set.subtracting([.data]), "closing removes that one only")
        XCTAssertEqual(store.visiblePanel, .notes, "and leaves the one in front")
        closeAllPanels()
    }

    #endif

    private func pressing<V: View>(_ label: String, in view: V, width: Int, height: Int) {
        let size = NSSize(width: width, height: height)
        let host = NSHostingView(rootView: AnyView(view
            .environmentObject(settings)
            .environmentObject(store)
            .environment(\.appThemeID, settings.appThemeID)
            .frame(width: size.width, height: size.height)))
        let window = NSWindow(contentRect: NSRect(origin: NSPoint(x: -4000, y: -4000), size: size),
                              styleMask: [.borderless], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = host
        window.orderFrontRegardless()
        settle(0.8)
        press(label, in: host)
        settle(0.8)
        window.orderOut(nil)
        window.contentView = nil
    }

    // MARK: Drawing

    private func settle(_ seconds: Double) {
        RunLoop.main.run(until: Date().addingTimeInterval(seconds))
    }

    private func shoot<V: View>(_ view: V, _ surface: String, _ width: Int, _ height: Int,
                                dark: Bool, press: String? = nil, pressedAt: Int? = nil) {
        let size = NSSize(width: width, height: height)
        let root = view
            .environmentObject(settings)
            .environmentObject(store)
            .environment(\.appThemeID, settings.appThemeID)
            .fontDesign(settings.uiFontDesign.design)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Theme.current(for: dark ? .dark : .light, themeID: settings.appThemeID).background)
        let host = NSHostingView(rootView: AnyView(root))
        host.sizingOptions = []
        let window = NSWindow(contentRect: NSRect(origin: NSPoint(x: -4000, y: -4000), size: size),
                              styleMask: [.borderless], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
        window.backgroundColor = dark ? .black : .white
        window.contentView = host
        window.orderFrontRegardless()
        // A choice that is a menu at this width is made while it is still a
        // strip, then the panel is narrowed, which the selection has to survive.
        if let pressedAt { window.setContentSize(NSSize(width: pressedAt, height: height)) }
        settle(0.6)
        if let press { self.press(press, in: host); settle(0.6) }
        if pressedAt != nil {
            window.setContentSize(size)
            settle(0.6)
        }
        let name = "\(surface)-\(width)x\(height)-\(dark ? "dark" : "light")"
        if let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: width * 2, pixelsHigh: height * 2,
                                      bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                                      colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0) {
            rep.size = size
            host.cacheDisplay(in: host.bounds, to: rep)
            try? rep.representation(using: .png, properties: [:])?
                .write(to: out.appendingPathComponent("\(name).png"))
        }
        var lines: [String] = []
        walk(host, window: window, size: size, into: &lines, depth: 0)
        try? lines.joined(separator: "\n").write(to: out.appendingPathComponent("\(name).frames.txt"),
                                                 atomically: true, encoding: .utf8)
        window.orderOut(nil)
        window.contentView = nil
        // Closed, not only hidden, so hundreds of captures leave no windows
        // behind for later tests to wait on (Phase 8).
        window.close()
    }

    /// SwiftUI's accessibility nodes answer these without declaring the
    /// protocol, so they are asked rather than cast.
    private func value(_ object: NSObject, _ name: String) -> Any? {
        let selector = NSSelectorFromString(name)
        guard object.responds(to: selector) else { return nil }
        return object.perform(selector)?.takeUnretainedValue()
    }

    private func screenFrame(_ object: NSObject) -> NSRect {
        (object as? NSAccessibilityElementProtocol)?.accessibilityFrame()
            ?? (object.responds(to: NSSelectorFromString("accessibilityFrame"))
                ? (object.value(forKey: "accessibilityFrame") as? NSValue)?.rectValue : nil) ?? .zero
    }

    /// Frames in pane points from the top left. OUT marks an element that
    /// crosses the pane's edge (scroll content does this on purpose).
    private func walk(_ element: Any, window: NSWindow, size: NSSize, into lines: inout [String], depth: Int,
                      visible: NSRect? = nil) {
        guard depth < 60, let node = element as? NSObject else { return }
        let role = value(node, "accessibilityRole") as? String ?? "?"
        // The page zones of a native scroll bar are buttons of the system's.
        if role == NSAccessibility.Role.scrollBar.rawValue { return }
        var label = [value(node, "accessibilityLabel"), value(node, "accessibilityTitle"), value(node, "accessibilityValue")]
            .compactMap { $0 as? String }.first { !$0.isEmpty } ?? ""
        // A button nobody named is a finding of its own.
        if label.isEmpty, role == NSAccessibility.Role.button.rawValue { label = "(unnamed)" }
        let screen = screenFrame(node)
        if !label.isEmpty && screen.width > 0 {
            let x = screen.minX - window.frame.minX
            let y = window.frame.maxY - screen.maxY
            let out = x < -1 || y < -1 || x + screen.width > size.width + 1 || y + screen.height > size.height + 1
            lines.append(String(format: "%@\t%@\t%.1f,%.1f %.1fx%.1f\t%@", role,
                                String(label.prefix(60)).replacingOccurrences(of: "\n", with: " "),
                                x, y, screen.width, screen.height,
                                [out ? "OUT" : "", visible == nil ? "" : "SCROLL",
                                 visible.map { $0.insetBy(dx: -1, dy: -1).contains(screen) } ?? true ? "" : "CLIPPED"].filter { !$0.isEmpty }.joined(separator: ",")))
        }
        for child in value(node, "accessibilityChildren") as? [Any] ?? [] {
            walk(child, window: window, size: size, into: &lines, depth: depth + 1,
                 visible: role == NSAccessibility.Role.scrollArea.rawValue ? visible.map { $0.intersection(screen) } ?? screen : visible)
        }
    }

    private func press(_ label: String, in host: NSView) {
        // The system's segmented control, before the shared choice control.
        func segmented(_ view: NSView) -> Bool {
            if let control = view as? NSSegmentedControl {
                for index in 0..<control.segmentCount where control.label(forSegment: index) == label {
                    control.selectedSegment = index
                    control.sendAction(control.action, to: control.target)
                    return true
                }
            }
            return view.subviews.contains(where: segmented)
        }
        if segmented(host) { return }
        func element(_ any: Any, depth: Int) -> Bool {
            guard depth < 60, let node = any as? NSObject else { return false }
            if value(node, "accessibilityRole") as? String == NSAccessibility.Role.button.rawValue,
               value(node, "accessibilityLabel") as? String == label {
                let selector = NSSelectorFromString("accessibilityPerformPress")
                if node.responds(to: selector) { _ = node.perform(selector); return true }
            }
            return (value(node, "accessibilityChildren") as? [Any] ?? []).contains { element($0, depth: depth + 1) }
        }
        XCTAssertTrue(element(host, depth: 0), "nothing to press called \(label)")
    }
}
