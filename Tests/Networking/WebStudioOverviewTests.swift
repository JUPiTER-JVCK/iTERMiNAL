import AppKit
import SwiftUI
import XCTest
@testable import iTERMiNAL

/// O4: Network → Overview reads what is already recorded and starts nothing.
/// Runs only in the `ui-qa/mirror.sh` copy.
final class WebStudioOverviewTests: XCTestCase {
    private var settings: AppSettings { AppSettings.shared }

    private func pause(_ seconds: Double) async throws {
        try await Task.sleep(nanoseconds: UInt64(seconds * 1_000_000_000))
    }

    /// The pane's shell in an offscreen window, so every `onAppear` really runs.
    @MainActor
    private func host(_ model: HTTPClientModel) -> (NSWindow, NSHostingView<AnyView>) {
        let view = AnyView(NetworkShellView(pane: model)
            .environmentObject(settings)
            .environmentObject(WorkspaceStore.shared)
            .frame(maxWidth: .infinity, maxHeight: .infinity))
        let host = NSHostingView(rootView: view)
        host.sizingOptions = []
        let window = NSWindow(contentRect: NSRect(x: -4000, y: -4000, width: 640, height: 480),
                              styleMask: [.borderless], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.alphaValue = 0
        window.ignoresMouseEvents = true
        window.contentView = host
        window.orderFrontRegardless()
        return (window, host)
    }

    private func pathNote(_ status: String) -> Notification {
        Notification(name: NetworkWatch.observedPath, object: NetworkWatch.Observation(
            at: Date(), status: status, interfaces: ["en0"], capabilities: "IPv4"))
    }

    /// V46: opening it, drawing it, resizing it and using its links read, look up, send
    /// and start nothing; the pane keeps its models and its other pages.
    @MainActor
    func testOverviewStartsNothingAndKeepsTheModels() async throws {
        let model = HTTPClientModel(id: UUID())
        defer { model.clearHistory() }
        var asked = 0
        model.explorer.fetcher = { spec, _ in
            asked += 1
            throw URLError(.cannotConnectToHost)
        }
        let tunnels = TunnelManager.shared.tunnels
        let saved = SavedTunnelRunner.shared.states
        let ids = [ObjectIdentifier(model.networkInspector), ObjectIdentifier(model.lookup),
                   ObjectIdentifier(model.explorer), ObjectIdentifier(model.library),
                   ObjectIdentifier(model.extraction), ObjectIdentifier(model.crawl)]
        let historyBefore = model.history.count
        let other = HTTPClientModel(id: UUID())
        defer { other.clearHistory() }

        // Restore: a new pane starts on Host Lookup, so Overview is never selected by restoring.
        XCTAssertEqual(model.networkDestination, .hostLookup)
        XCTAssertEqual(other.networkDestination, .hostLookup)

        // Navigation, then a real window (onAppear), then resize across the breakpoints.
        model.show(.network(.overview))
        XCTAssertEqual(model.mode, .lookup)
        XCTAssertEqual(model.networkDestination, .overview)
        let (window, view) = host(model)
        defer { window.orderOut(nil); window.contentView = nil; window.close() }
        try await pause(0.2)
        for width in [360.0, 519.0, 520.0, 640.0, 900.0, 360.0] {
            window.setContentSize(NSSize(width: width, height: 480))
            view.layoutSubtreeIfNeeded()
            try await pause(0.1)
        }

        XCTAssertEqual(model.networkDestination, .overview, "resizing left the page")
        XCTAssertEqual(asked, 0, "the Console fetched")
        XCTAssertTrue(model.networkInspector.refreshing.isEmpty, "a snapshot refresh started")
        XCTAssertTrue(model.networkInspector.snapshots.isEmpty, "a snapshot was read")
        XCTAssertTrue(!model.lookup.isWorking && model.lookup.entries.isEmpty, "a lookup ran")
        XCTAssertFalse(model.isSending, "a request is sending")
        XCTAssertNil(model.lastResponse, "a response arrived")
        XCTAssertEqual(model.history.count, historyBefore, "a request was recorded")
        XCTAssertTrue(model.crawl.crawler.isIdle, "a crawl started")
        XCTAssertEqual(TunnelManager.shared.tunnels, tunnels, "a tunnel opened or closed")
        XCTAssertEqual(SavedTunnelRunner.shared.states, saved, "a saved tunnel changed")
        XCTAssertEqual(other.networkDestination, .hostLookup, "the other pane moved")

        // Its buttons only change the page.
        for page in [NetworkDestination.interfaces, .routingTable, .neighbors, .sockets, .hostLookup,
                     .activityLog, .tunnels, .proxmox] {
            model.show(.network(page))
            XCTAssertEqual(model.networkDestination, page)
            model.show(.network(.overview))
        }
        XCTAssertTrue(model.networkInspector.snapshots.isEmpty && model.networkInspector.refreshing.isEmpty,
                      "a link read a snapshot")
        XCTAssertEqual(asked, 0)
        XCTAssertEqual([ObjectIdentifier(model.networkInspector), ObjectIdentifier(model.lookup),
                        ObjectIdentifier(model.explorer), ObjectIdentifier(model.library),
                        ObjectIdentifier(model.extraction), ObjectIdentifier(model.crawl)], ids,
                       "a model was re-created")
    }

    /// The Overview adds no second subscription to the network path: with it showing,
    /// one report is one Activity Log entry.
    @MainActor
    func testOverviewAddsNoSecondPathSubscription() async throws {
        let model = HTTPClientModel(id: UUID())
        defer { model.clearHistory() }
        model.show(.network(.overview))
        let (window, _) = host(model)
        defer { window.orderOut(nil); window.contentView = nil; window.close() }
        try await pause(0.2)
        model.networkInspector.setRecording(true)
        let before = model.networkInspector.history.count
        NotificationCenter.default.post(pathNote("Unavailable"))
        try await pause(0.1)
        XCTAssertEqual(model.networkInspector.history.count - before, 1, "one report was recorded more than once")
        XCTAssertEqual(model.networkInspector.path?.status, "Unavailable", "the Overview's source is the inspector's own path")
        NotificationCenter.default.post(pathNote("Available"))
        try await pause(0.1)
        XCTAssertEqual(model.networkInspector.history.count - before, 2)
    }

    /// Each pane's Overview reads its own pane.
    @MainActor
    func testOverviewIsPerPane() async throws {
        let a = HTTPClientModel(id: UUID())
        let b = HTTPClientModel(id: UUID())
        defer { a.clearHistory(); b.clearHistory() }
        a.networkInspector.setRecording(true)
        a.show(.network(.overview))
        b.show(.network(.overview))
        XCTAssertTrue(a.networkInspector !== b.networkInspector, "two panes share an inspector")
        XCTAssertTrue(a.lookup !== b.lookup, "two panes share a lookup")
        XCTAssertTrue(a.networkInspector.recording && !b.networkInspector.recording, "recording leaked between panes")
        b.show(.requests)
        XCTAssertEqual(a.networkDestination, .overview, "another pane moved this one")
    }

    /// The list and the menu offer Overview first, in its own group.
    func testOverviewLeadsTheList() {
        XCTAssertEqual(NetworkDestination.Group.allCases.first, .summary)
        XCTAssertEqual(NetworkDestination.destinations(in: .summary), [.overview])
        XCTAssertEqual(NetworkDestination.overview.title, "Overview")
        XCTAssertEqual(NetworkDestination.allCases.first, .overview)
        XCTAssertEqual(HTTPClientModel(id: UUID()).networkDestination, .hostLookup, "Network still opens on Host Lookup")
        for category in LocalNetworkSnapshot.allCases {
            XCTAssertNotNil(NetworkDestination.allCases.firstIndex(of: OverviewDetail.page(for: category)))
        }
    }
}
