import AppKit
import Combine
import Foundation
import Network
import SwiftUI
import XCTest
@testable import iTERMiNAL

final class NetworkingTests: XCTestCase {
    private var scratch: URL!
    private static let packet = hex("4500003c123440004006e8ac0a0000015db8d822c93a0050000003e800000000a002faf03fc00000020405b40402080a000000010000000001030307")

    override func setUpWithError() throws {
        scratch = FileManager.default.temporaryDirectory.appendingPathComponent("step11-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: scratch, withIntermediateDirectories: false)
    }

    override func tearDownWithError() throws {
        try FileManager.default.removeItem(at: scratch)
    }

    @MainActor
    func testImportedCapturesAreReadOnlyAndSelectTCPFieldRanges() async throws {
        let classic = Self.hex("d4c3b2a1020004000000000000000000ffff000065000000d2029649050000003c0000003c000000") + Self.packet
        let nextGen = Self.hex("0a0d0d0a1c0000004d3c2b1a01000000ffffffffffffffff1c000000010000001400000065000000ffff000014000000060000005c0000000000000000000000000000003c0000003c000000") +
            Self.packet + Self.hex("5c000000")
        let model = BytesViewerModel()
        defer { model.close() }

        for (name, bytes, expectedOffset) in [("capture.txt", classic, 62), ("capture.pcapng", nextGen, 98)] {
            let url = scratch.appendingPathComponent(name)
            try bytes.write(to: url)
            XCTAssertTrue(FileManager.default.isWritableFile(atPath: url.path))
            model.open(url: url)
            XCTAssertFalse(model.isWritable)
            try await waitUntil("parsed \(name)") {
                if case .ready = model.structure { return true }
                return false
            }
            guard case .ready(let parsed) = model.structure else { return XCTFail("Structure unavailable") }
            let field = try XCTUnwrap(FieldNode.chain(containing: Int64(expectedOffset), in: parsed.outcome.roots).last)
            XCTAssertEqual(field.name, "Destination port")
            model.selectNode(field)
            XCTAssertEqual(model.selection?.lowerBound, Int64(expectedOffset))
            XCTAssertEqual(model.selection?.count, 2)
            model.fillSelection(with: 0xff)
            model.deleteForward()
            model.undo()
            model.save()
            XCTAssertNil(model.saveNow())
            XCTAssertEqual(try Data(contentsOf: url), bytes)
            model.revert()
            XCTAssertFalse(model.isWritable)

            let source = try FileByteSource.opening(path: url.path).get()
            let overlay = ByteEditBuffer(source: source)
            XCTAssertThrowsError(try ByteFileSaver.save(overlay, over: source, keepsBackup: false)) {
                guard case ByteFileSaver.Failure.captureReadOnly = $0 else { return XCTFail("Expected capture refusal: \($0)") }
            }
        }
    }

    @MainActor
    func testMalformedCapturesRemainProtectedAndOrdinaryFilesSave() async throws {
        let classic = Self.hex("d4c3b2a1020004000000000000000000ffff000065000000d2029649050000003c0000003c000000") +
            Self.packet.prefix(6)
        let invalidBlock = Self.hex("0a0d0d0a050000004d3c2b1a01000000ffffffffffffffff1c000000")
        let model = BytesViewerModel()
        defer { model.close() }
        for (index, bytes) in [Data(classic), invalidBlock].enumerated() {
            let url = scratch.appendingPathComponent("malformed-\(index).txt")
            try bytes.write(to: url)
            model.open(url: url)
            XCTAssertFalse(model.isWritable)
            try await waitUntil("malformed capture parsed") {
                if case .ready = model.structure { return true }
                return false
            }
            guard case .ready(let parsed) = model.structure else { return XCTFail() }
            XCTAssertFalse(parsed.outcome.problems.isEmpty)
            XCTAssertEqual(try Data(contentsOf: url), bytes)
        }

        let url = scratch.appendingPathComponent("ordinary.pcapng")
        try Data([0x11, 0x22, 0x33, 0x44]).write(to: url)
        model.open(url: url)
        XCTAssertTrue(model.isWritable)
        model.select(ByteSelection(at: 0))
        model.fillSelection(with: 0x55)
        XCTAssertNil(model.saveNow())
        XCTAssertEqual(try Data(contentsOf: url), Data([0x55, 0x22, 0x33, 0x44]))
    }

    @MainActor
    func testLoopbackRedirectsCompareWithoutSendingAndAlignTiming() async throws {
        let server = try HTTPFixture()
        defer { server.stop() }
        let port = try await server.port()
        let settings = AppSettings.shared
        let oldRedirects = settings.httpFollowRedirects
        settings.httpFollowRedirects = true
        defer { settings.httpFollowRedirects = oldRedirects }
        let model = HTTPClientModel()
        model.urlText = "http://127.0.0.1:\(port)/redirect"
        model.send(settings: settings)
        try await waitUntil("followed redirect") { !model.isSending }
        let first = try XCTUnwrap(model.lastResponse, model.lastError?.localizedDescription ?? "")
        XCTAssertEqual(first.statusCode, 200)
        XCTAssertEqual(first.connection?.hops.map(\.status), [302, 200])
        let connection = try XCTUnwrap(first.connection)
        let leftEnd = try XCTUnwrap(connection.hops[0].timing.intervals[.download]?.end)
        let rightStart = try XCTUnwrap(connection.hops[1].timing.intervals[.request]?.start)
        XCTAssertGreaterThanOrEqual(rightStart, leftEnd)
        XCTAssertGreaterThanOrEqual(connection.waterfallDuration, rightStart)
        model.setComparisonResponse(.left, useLast: true)

        model.urlText = "http://127.0.0.1:\(port)/binary"
        model.send(settings: settings)
        try await waitUntil("received binary response") { !model.isSending }
        model.setComparisonResponse(.right, useLast: true)
        XCTAssertEqual(model.responseComparison.left?.bodyText, "hello")
        XCTAssertEqual(model.responseComparison.right?.bodyTruncated, true)
        XCTAssertNil(model.responseComparison.right?.bodyText)
        XCTAssertTrue(model.responseComparison.headers.contains { $0.id == "x-repeat" && !$0.left.isEmpty })
        XCTAssertEqual(server.requests, ["/redirect", "/text", "/binary"])

        let view = NSHostingView(rootView: HTTPResponseComparisonView(model: model))
        view.layoutSubtreeIfNeeded()
        model.setComparisonResponse(.left, useLast: false)
        model.setComparisonResponse(.left, useLast: true)
        try await Task.sleep(nanoseconds: 250_000_000)
        XCTAssertEqual(server.requests, ["/redirect", "/text", "/binary"])
    }

    /// History, collections and Browser visits all ask before replacing a request
    /// that was never sent, and replace anything else at once.
    @MainActor
    func testLoadingAsksBeforeReplacingUnsentWork() throws {
        let model = HTTPClientModel(id: UUID())
        defer { model.clearHistory() }
        let entry = HTTPHistoryEntry(
            id: UUID(), sentAt: Date(), method: "GET", url: "http://127.0.0.1/history",
            headers: [], body: nil, statusCode: 200, errorDescription: nil, pinned: false)
        let saved = try XCTUnwrap(HTTPFile(text: "### Saved\nGET http://127.0.0.1/saved\n").requests.first)
        let file = scratch.appendingPathComponent("saved.http")
        let collection = UUID()
        let visit = BrowserVisit(id: UUID(), visitedAt: Date(), url: "http://127.0.0.1/visit",
                                 title: "Visit", statusCode: 200, userAgent: nil)

        model.builderNote = "About the request before"
        model.askToLoad(entry)
        XCTAssertNil(model.pendingReplacement, "an empty builder has nothing to lose")
        XCTAssertEqual(model.urlText, entry.url)
        XCTAssertNil(model.builderNote, "a note about another request is cleared")

        let asks: [(name: String, ask: () -> Void)] = [
            ("history", { model.askToLoad(entry) }),
            ("collection", { model.askToOpen(saved, index: 0, file: file, collection: collection) }),
            ("visit", { model.askToFetch(visit, settings: .shared, sendCookies: false) }),
        ]
        for (name, ask) in asks {
            model.urlText = "http://127.0.0.1/unsent"
            model.builderNote = "About the unsent request"
            ask()
            XCTAssertNotNil(model.pendingReplacement, "\(name): did not ask")
            XCTAssertEqual(model.urlText, "http://127.0.0.1/unsent", "\(name): replaced without asking")
            XCTAssertEqual(model.builderNote, "About the unsent request", name)
            XCTAssertNil(model.collectionID, "\(name): changed the draft's collection")
            XCTAssertFalse(model.isBusy, "\(name): sent without asking")
            model.pendingReplacement = nil
        }

        model.askToOpen(saved, index: 0, file: file, collection: collection)
        try XCTUnwrap(model.pendingReplacement).perform()
        model.pendingReplacement = nil
        XCTAssertEqual(model.urlText, saved.url, "a yes loads it")
        XCTAssertEqual(model.collectionID, collection)

        model.urlText += "-edited"
        model.askToLoad(entry)
        XCTAssertNotNil(model.pendingReplacement, "edits to a saved request are work too")
        try XCTUnwrap(model.pendingReplacement).perform()
        XCTAssertEqual(model.urlText, entry.url)
    }

    /// Item 06: only an explicit fetch of a Browser visit reaches the network.
    func testBrowserVisitFetchesOnceAndOnlyWhenAsked() async throws {
        let server = try HTTPFixture()
        defer { server.stop() }
        let port = try await server.port()
        let settings = AppSettings.shared
        let model = HTTPClientModel()
        defer { model.clearHistory() }
        let visit = BrowserVisit(id: UUID(), visitedAt: Date(), url: "http://127.0.0.1:\(port)/visit",
                                 title: "Visit", statusCode: 200, userAgent: "synthetic-agent")
        XCTAssertFalse(model.holdsUnsentWork, "an untouched builder can be replaced")

        model.loadFromHistory(HTTPHistoryEntry(
            id: UUID(), sentAt: Date(), method: "GET", url: "http://127.0.0.1:\(port)/draft",
            headers: [], body: nil, statusCode: 200, errorDescription: nil, pinned: false))
        XCTAssertFalse(model.holdsUnsentWork, "a loaded request is still on file")
        model.urlText += "-edited"
        XCTAssertTrue(model.holdsUnsentWork)
        XCTAssertEqual(server.requests, [], "loading a draft sends nothing")

        model.loadBrowserVisit(visit, settings: settings, sendCookies: false)
        model.loadBrowserVisit(visit, settings: settings, sendCookies: false)
        XCTAssertTrue(model.isBusy, "busy from the moment it is asked for")
        try await waitUntil("visit fetched") { !model.isBusy }
        XCTAssertEqual(server.requests, ["/visit"], "a repeat while busy sends nothing")
        XCTAssertFalse(try XCTUnwrap(server.heads.last).contains("Cookie:"))
        XCTAssertFalse(model.holdsUnsentWork)

        model.cookieHeader = { _ in "session=synthetic" }
        model.loadBrowserVisit(visit, settings: settings, sendCookies: true)
        try await waitUntil("visit fetched with a cookie") { !model.isBusy }
        XCTAssertEqual(server.requests.count, 2)
        XCTAssertTrue(try XCTUnwrap(server.heads.last).contains("Cookie: session=synthetic"))

        model.cookieHeader = { _ in
            try? await Task.sleep(nanoseconds: 300_000_000)
            return "session=synthetic"
        }
        model.loadBrowserVisit(visit, settings: settings, sendCookies: true)
        model.cancelInFlightRequest()
        XCTAssertFalse(model.isBusy)
        try await Task.sleep(nanoseconds: 700_000_000)
        XCTAssertEqual(server.requests.count, 2, "cancelled during the cookie lookup sends nothing")
    }

    func testHeaderDuplicatesAndIncompleteTiming() throws {
        let date = Date()
        var comparison = HTTPResponseComparison()
        let headers = [HTTPHeaderField(name: "Set-Cookie", value: "x=1"), HTTPHeaderField(name: "set-cookie", value: "y=2")]
        comparison.set(HTTPResponseSummary(statusCode: 200, headers: headers, body: Data(),
                                           finalURL: "", startedAt: date, duration: 0), at: .left)
        XCTAssertEqual(comparison.headers.first?.left, ["x=1", "y=2"])
        XCTAssertEqual(comparison.headers.first?.right, [])
        XCTAssertTrue(comparison.bodySummary.contains("Choose both"))

        let times = ConnectionDetails.Timing.from(origin: date, dnsStart: nil, dnsEnd: nil,
            connectStart: nil, connectEnd: nil, secureStart: nil, secureEnd: nil,
            requestStart: date.addingTimeInterval(3), requestEnd: nil, responseStart: date.addingTimeInterval(4),
            responseEnd: date.addingTimeInterval(6))
        XCTAssertNil(times.dns)
        XCTAssertNil(times.waiting)
        XCTAssertEqual(times.intervals[.download]?.start, 4)
        XCTAssertEqual(times.download, 2)
        let hop = ConnectionDetails.Hop(url: "", reusedConnection: true, timing: times)
        XCTAssertTrue(hop.reusedConnection)
    }

    @MainActor
    func testOfflineInventoryPartialDeniedAndStaleness() async throws {
        let host = ProxmoxHost(name: "Fixture", host: "invalid.example")
        let changed = ProxmoxHost(id: host.id, name: host.name, host: "other.invalid")
        let inventory = ProxmoxInventory()
        XCTAssertNil(inventory.snapshot(for: host))
        let fixture = try await ProxmoxResources.load(nodes: { [ProxmoxNode(node: "pve", status: "online")] }) { node, kind in
            if kind == .lxc { throw ProxmoxError.http(status: 403, body: "") }
            return [ProxmoxGuest(vmid: 100, name: "fixture", status: "running", node: node, kind: kind,
                                 addresses: ["192.0.2.11"])]
        }
        XCTAssertEqual(fixture.missingLists, ["pve Container (denied)"])
        XCTAssertEqual(fixture.guests.first?.addresses, ["192.0.2.11"])
        inventory.record(fixture, for: host, at: Date(timeIntervalSince1970: 0))
        XCTAssertNil(inventory.snapshot(for: changed))
        XCTAssertTrue(try XCTUnwrap(inventory.snapshot(for: host)).isStale())
        await inventory.refresh(host, load: { throw ProxmoxError.http(status: 401, body: "") })
        if case .denied = inventory.failure(for: host) {} else { XCTFail("Expected denied") }
        XCTAssertEqual(inventory.snapshot(for: host)?.resources.guests.count, 1)
        await inventory.refresh(host, load: { throw ProxmoxError.malformedResponse }, refusedTrust: { true })
        if case .trust = inventory.failure(for: host) {} else { XCTFail("Expected certificate refusal") }
    }

    func testLocalSnapshotStatusReportsStalenessAndDenial() {
        let at = Date(timeIntervalSince1970: 1_000)
        let reading = LocalNetworkSnapshot.Reading(at: at, output: "fixture", problem: nil)
        XCTAssertEqual(reading.status(at: at), .current)
        XCTAssertEqual(reading.status(at: at.addingTimeInterval(299)), .current)
        XCTAssertEqual(reading.status(at: at.addingTimeInterval(300)), .stale)
        XCTAssertEqual(reading.status(at: at, pathObservedAt: at.addingTimeInterval(1)), .stale)
        let partial = LocalNetworkSnapshot.Reading(at: at, output: "fixture", problem: "Output limit")
        XCTAssertEqual(partial.status(at: at), .partial)
        let denied = LocalNetworkSnapshot.Reading(at: at, output: "", problem: "Operation not permitted")
        XCTAssertEqual(denied.status(at: at.addingTimeInterval(400)), .denied)
        let unavailable = LocalNetworkSnapshot.Reading(at: at, output: "", problem: "The system tool timed out.")
        XCTAssertEqual(unavailable.status(at: at), .unavailable)
    }

    @MainActor
    func testPortReferenceAndOfflineInspector() throws {
        XCTAssertEqual(PortCatalog.reference(matching: "7000").first?.service.name, "AirPlay / Cassandra")
        XCTAssertTrue(PortCatalog.reference(matching: "PostgreSQL").contains { $0.port == 5432 })
        XCTAssertTrue(PortCatalog.reference(matching: "not-in-reference").isEmpty)
        let before = TunnelManager.shared.tunnels
        for page in [AnyView(AssetsDetail()), AnyView(SSHDetail(selection: .constant(nil))),
                     AnyView(TunnelsDetail()), AnyView(ProxmoxDetail(selection: .constant(nil))), AnyView(PortReferenceDetail())] {
            let view = NSHostingView(rootView: page.environmentObject(AppSettings.shared))
            view.layoutSubtreeIfNeeded()
        }
        XCTAssertEqual(TunnelManager.shared.tunnels, before)
    }

    @MainActor
    func testHealthOptInDeduplicationAndWakeCoalescing() async throws {
        let suite = "step11.health.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        var permissions = 0
        var announcements: [NetworkHealthTransitions.Signal] = []
        let health = NetworkHealth(defaults: defaults, wakeDelay: 0.05, authorize: { permissions += 1 },
                                   notify: { announcements.append($0) })
        let id = UUID()
        health.onDemand(id, host: "127.0.0.1", port: 80, healthy: false)
        XCTAssertTrue(announcements.isEmpty)
        health.setEnabled(true)
        XCTAssertEqual(permissions, 1)
        let workspace = NSWorkspace.shared.notificationCenter
        workspace.post(name: NSWorkspace.willSleepNotification, object: nil)
        health.onDemand(id, host: "127.0.0.1", port: 80, healthy: false)
        health.onDemand(id, host: "127.0.0.1", port: 80, healthy: true)
        XCTAssertTrue(announcements.isEmpty)
        workspace.post(name: NSWorkspace.didWakeNotification, object: nil)
        try await Task.sleep(nanoseconds: 250_000_000)
        XCTAssertTrue(announcements.isEmpty)

        for state in [false, false, true, false, true] {
            health.onDemand(id, host: "127.0.0.1", port: 80, healthy: state)
        }
        XCTAssertEqual(announcements.map(\.isHealthy), [false, true])
        health.setEnabled(false)
        health.reconnectWaiting(UUID())
        XCTAssertEqual(announcements.count, 2)
    }

    @MainActor
    func testLoopbackSSHConflictSavedOwnershipAndSharedSessionCleanup() async throws {
        let ssh = try SSHFixture(in: scratch)
        defer { ssh.stop() }
        try await waitUntil("isolated local SSH server") { TunnelPlan.isAccepting(port: ssh.host.port) }
        let http = try HTTPFixture()
        defer { http.stop() }
        let httpPort = Int(try await http.port())
        let settings = AppSettings.shared
        let originalConnections = settings.sshConnections
        settings.sshConnections.append(ssh.host)
        defer { settings.sshConnections = originalConnections }
        let runner = SavedTunnelRunner(sshExecutable: { ssh.command.path })
        defer { runner.stopAll() }

        let conflict = SavedTunnel(connectionID: ssh.host.id, forward: PortForward(bindPort: httpPort))
        runner.start(conflict, settings: settings)
        if case .failed(let reason) = runner.state(of: conflict.id) {
            XCTAssertTrue(reason.contains("already in use"), reason)
        } else {
            XCTFail("Expected explicit port conflict")
        }

        let local = try XCTUnwrap(TunnelPlan.freeLocalPort())
        let saved = SavedTunnel(connectionID: ssh.host.id, forward: PortForward(bindPort: local,
            targetHost: "127.0.0.1", targetPort: httpPort))
        runner.start(saved, settings: settings)
        try await waitUntil("saved SSH tunnel") { runner.state(of: saved.id) == .running }
        let savedURL = try XCTUnwrap(URL(string: "http://127.0.0.1:\(local)/text"))
        let (data, _) = try await URLSession.shared.data(from: savedURL)
        XCTAssertEqual(String(decoding: data, as: UTF8.self), "hello")
        runner.stopAll()
        XCTAssertEqual(runner.state(of: saved.id), .stopped)
        try await waitUntil("saved tunnel listener closed") { !TunnelPlan.isAccepting(port: local) }

        let pendingPort = try XCTUnwrap(TunnelPlan.freeLocalPort())
        let pending = SavedTunnel(connectionID: ssh.host.id,
            forward: PortForward(bindPort: pendingPort, targetHost: "127.0.0.1", targetPort: httpPort))
        runner.start(pending, settings: settings)
        XCTAssertEqual(runner.state(of: pending.id), .starting)
        runner.stopAll()
        try await Task.sleep(nanoseconds: 300_000_000)
        XCTAssertEqual(runner.state(of: pending.id), .stopped)
        XCTAssertFalse(TunnelPlan.isAccepting(port: pendingPort))

        guard case .master(let socket) = SSHControlSocket.prepare(for: ssh.host, base: NSTemporaryDirectory()) else {
            return XCTFail("The fixture could not create an isolated SSH control socket")
        }
        let master = try ssh.startMaster(socket: socket)
        defer {
            if master.isRunning { master.terminate(); master.waitUntilExit() }
            SSHControlSocket.removeStale(socket)
        }
        try await waitUntil("shared SSH sign-in") { SSHControlSocket.isLive(socket) }

        let diagnostic = await withCheckedContinuation { continuation in
            let provider = SFTPFileSystemProvider(connection: ssh.host)
            provider.list(scratch.path, showHidden: false) { result in
                continuation.resume(returning: (result, provider.usesSharedSignIn))
            }
        }
        XCTAssertTrue(diagnostic.1)
        XCTAssertTrue(try diagnostic.0.get().items.contains { $0.name == "client.pub" })

        let manager = TunnelManager.shared
        let opened = await withCheckedContinuation { continuation in
            manager.open(through: ssh.host, targetHost: "127.0.0.1", targetPort: httpPort) {
                continuation.resume(returning: $0)
            }
        }
        let tunnel = try opened.get()
        defer { manager.close(tunnel.id) }
        XCTAssertTrue(tunnel.viaSharedSignIn)
        XCTAssertTrue(TunnelPlan.isAccepting(port: tunnel.localPort))
        master.terminate()
        master.waitUntilExit()
        manager.reapClosedSharedTunnels()
        XCTAssertFalse(manager.tunnels.contains { $0.id == tunnel.id })
        try await waitUntil("shared tunnel listener closed") { !TunnelPlan.isAccepting(port: tunnel.localPort) }
    }

    @MainActor
    private func waitUntil(_ description: String, timeout: TimeInterval = 8,
                           _ condition: () -> Bool) async throws {
        let deadline = Date().addingTimeInterval(timeout)
        while !condition() && Date() < deadline { try await Task.sleep(nanoseconds: 30_000_000) }
        if !condition() { XCTFail("Timed out waiting for \(description)") }
    }

    private static func hex(_ text: String) -> Data {
        var at = text.startIndex
        var data = Data()
        while at < text.endIndex {
            let end = text.index(at, offsetBy: 2)
            data.append(UInt8(text[at..<end], radix: 16)!)
            at = end
        }
        return data
    }
}
