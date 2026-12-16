import Foundation
import XCTest
@testable import iTERMiNAL

/// Phase 0 compatibility fixtures for the Web Studio refactor (spec §4, 0.5).
/// Every fixture under Fixtures/WebStudio is synthetic. History and draft
/// stores are pointed at a temporary folder for each test, so nothing here reads
/// or prunes the app's own saved data, in the mirror or anywhere else.
final class WebStudioFixtureTests: XCTestCase {
    private var scratch: URL!
    private var savedHistoryRoot: URL!
    private var savedDraftRoot: URL!

    private static let paneA = UUID(uuidString: "0B5E0000-0000-4000-8000-0000000000A1")!
    private static let paneB = UUID(uuidString: "0B5E0000-0000-4000-8000-0000000000B2")!
    /// The history store's own decoder is file-private; it uses ISO-8601 dates too.
    private static let historyDecoder: JSONDecoder = {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return decoder
    }()

    override func setUpWithError() throws {
        scratch = FileManager.default.temporaryDirectory.appendingPathComponent("webstudio-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: scratch, withIntermediateDirectories: false)
        savedHistoryRoot = HTTPHistoryStore.rootDirectory
        savedDraftRoot = HTTPDraftStore.rootDirectory
        HTTPHistoryStore.rootDirectory = scratch.appendingPathComponent("HTTPHistory", isDirectory: true)
        HTTPDraftStore.rootDirectory = scratch.appendingPathComponent("HTTPDrafts", isDirectory: true)
    }

    override func tearDownWithError() throws {
        HTTPHistoryStore.rootDirectory = savedHistoryRoot
        HTTPDraftStore.rootDirectory = savedDraftRoot
        try FileManager.default.removeItem(at: scratch)
    }

    private func fixture(_ name: String, _ ext: String) throws -> Data {
        let url = try XCTUnwrap(Bundle(for: Self.self).url(forResource: name, withExtension: ext),
                                "missing fixture \(name).\(ext)")
        return try Data(contentsOf: url)
    }

    // V01, V02: a layout saved before `schemaVersion`, with two split HTTP panes
    // and one pane saved before `historyID` existed.
    func testLegacyStateRestoresHTTPPaneIdentity() throws {
        let state = try JSONDecoder().decode(AppStateSnapshot.self, from: fixture("ws-legacy-state-v1", "json"))
        XCTAssertNoThrow(try state.validateVersion())
        XCTAssertEqual(state.panels?.openPanels, ["http", "browser"])
        XCTAssertEqual(state.panels?.frontPanel, "http")
        XCTAssertEqual(SidePanel(rawValue: "http"), .http)

        let tabs = try XCTUnwrap(state.workspaces.first?.tabs)
        let split = PaneNode.restore(tabs[0].root)
        let clients = split.allHTTPClients()
        XCTAssertEqual(clients.map(\.id), [Self.paneA, Self.paneB])
        XCTAssertEqual(clients.map(\.urlText), ["http://127.0.0.1:8799/a", "http://127.0.0.1:8799/b"])

        // Saving again writes the same scope keys back.
        guard case .split(_, let children) = split.snapshot() else { return XCTFail("expected a split") }
        let ids: [UUID?] = children.map {
            if case .http(_, let id) = $0 { return id } else { return nil }
        }
        XCTAssertEqual(ids, [Self.paneA, Self.paneB])

        // A pane from before `historyID` decodes and gets a fresh scope.
        let legacy = PaneNode.restore(tabs[1].root).allHTTPClients()
        XCTAssertEqual(legacy.count, 1)
        XCTAssertEqual(legacy.first?.urlText, "http://127.0.0.1:8799/legacy")
        XCTAssertFalse([Self.paneA, Self.paneB, HTTPClientModel.sidePanelHistoryID].contains(legacy[0].id))
    }

    // V03: pruning keeps live scopes and the fixed side-panel scope, removes the orphan.
    func testPruningKeepsLiveScopesAndSidePanel() throws {
        let entry = try Self.historyDecoder.decode(HTTPHistoryEntry.self, from: fixture("ws-history-entry", "json"))
        let draft = try JSONDecoder().decode(HTTPDraft.self, from: fixture("ws-draft", "json"))
        let orphan = UUID()
        let scopes = [Self.paneA, Self.paneB, HTTPClientModel.sidePanelHistoryID, orphan]
        for scope in scopes {
            HTTPHistoryStore.append(entry, scope: scope)
            HTTPDraftStore.save(draft, scope: scope)
        }

        HTTPHistoryStore.pruneAll(keeping: [Self.paneA, Self.paneB, HTTPClientModel.sidePanelHistoryID])
        HTTPDraftStore.pruneAll(keeping: [Self.paneA, Self.paneB, HTTPClientModel.sidePanelHistoryID])

        for scope in scopes.dropLast() {
            XCTAssertEqual(HTTPHistoryStore.loadAll(scope: scope).count, 1, "history for \(scope)")
            XCTAssertNotNil(HTTPDraftStore.load(scope: scope), "draft for \(scope)")
        }
        XCTAssertTrue(HTTPHistoryStore.loadAll(scope: orphan).isEmpty)
        XCTAssertNil(HTTPDraftStore.load(scope: orphan))
    }

    // V11: stored history is redacted; the draft fixture decodes with its masked header off.
    func testHistoryAndDraftFixturesDecode() throws {
        let entry = try Self.historyDecoder.decode(HTTPHistoryEntry.self, from: fixture("ws-history-entry", "json"))
        XCTAssertFalse(entry.isPinned)
        XCTAssertEqual(HTTPHistoryStore.redacted(entry), entry, "fixture is already redacted")
        // D64: the stored entry is unchanged — history masks a credential header's
        // value and leaves the row enabled on disk. Since Phase 9 (A57) the builder
        // switches a masked row off when the entry is loaded, as a draft's is.
        XCTAssertEqual(entry.headers.first { $0.name == "Authorization" }?.isEnabled, true)
        XCTAssertEqual(HTTPHistoryStore.redacted(entry).headers.first { $0.name == "Authorization" }?.value, "[redacted]")
        let model = HTTPClientModel(id: UUID())
        model.loadFromHistory(entry)
        XCTAssertEqual(model.headerFields.first { $0.name == "Authorization" }?.isEnabled, false,
                       "a masked header loaded from history must be switched off (A57)")
        XCTAssertNotNil(model.builderNote)

        let draft = try JSONDecoder().decode(HTTPDraft.self, from: fixture("ws-draft", "json"))
        XCTAssertTrue(draft.leftOut)
        XCTAssertEqual(draft.headers.first { $0.name == "Authorization" }?.isEnabled, false)
    }

    // V38, V06: a version-2 archive with the nine exported HTTP keys and a panel.http override.
    func testArchiveFixtureDecodes() throws {
        let archive = try ArchiveCodec.decode(fixture("ws-archive-v2", "json"))
        XCTAssertEqual(archive.version, 2)
        let prefs = archive.preferences
        XCTAssertEqual(prefs.httpRequestTimeout, 30)
        XCTAssertEqual(prefs.httpMaxDownloadMB, 100)
        XCTAssertEqual(prefs.httpCrawlPages, 50)
        XCTAssertEqual(prefs.shortcutOverrides?["panel.http"], "14:j")
        XCTAssertNotNil(ShortcutChord(overrideValue: "14:j"))
        XCTAssertEqual(ShortcutCatalog.validatedOverrides(["panel.http": "14:j"])["panel.http"], "14:j")
        XCTAssertEqual(PaneNode.restore(archive.state.workspaces[0].tabs[0].root).allHTTPClients().map(\.id),
                       [Self.paneA, Self.paneB])
    }

    // V10 (and fixture data for V04): legacy library values and a harmless collection with its
    // environment. The V04 fallback itself lives in view code and is tested in Phase 4.
    func testLibraryAndCollectionFixtures() throws {
        let prefs = try XCTUnwrap(JSONSerialization.jsonObject(with: fixture("ws-legacy-preferences", "json")) as? [String: Any])
        XCTAssertEqual(prefs["httpSidebarContent"] as? [String], ["history", "collections", "cache", "unknown-future-value"])
        XCTAssertEqual(prefs["httpHistoryPlacement"] as? [String], ["auto", "shown", "hidden", "unknown-future-value"])
        XCTAssertEqual(prefs["httpLibraryWidth"] as? Double, 260)
        XCTAssertEqual(prefs["sidePanelHistoryID"] as? String, HTTPClientModel.sidePanelHistoryID.uuidString)

        let file = HTTPFile(text: String(decoding: try fixture("ws-sample", "http"), as: UTF8.self))
        XCTAssertEqual(file.requests.map(\.method), ["GET", "POST"])
        XCTAssertEqual(file.requests.map(\.displayName), ["Fixture get", "Fixture post"])

        let env = try XCTUnwrap(HTTPEnvironmentFile(data: fixture("ws-http-client.env", "json")))
        XCTAssertEqual(env.names, ["local"])
        XCTAssertEqual(env.values(for: "local")["baseUrl"], "http://127.0.0.1:8799")
    }

    // V30 (partial): the event and kind names the local API publishes. The payload built by
    // `recordHistory` and APIRouter's pane description are compared in Phase 1/2/9.
    func testAPIContractFixtureMatchesEventNames() throws {
        let api = try XCTUnwrap(JSONSerialization.jsonObject(with: fixture("ws-api-contract", "json")) as? [String: Any])
        let event = try XCTUnwrap(api["event"] as? [String: Any])
        XCTAssertTrue(EventBus.allEvents.contains(try XCTUnwrap(event["name"] as? String)))
        let data = try XCTUnwrap(event["data"] as? [String: Any])
        XCTAssertEqual(Set(data.keys), ["pane", "method", "url", "status"])
        XCTAssertEqual((api["describePane"] as? [String: Any])?["kind"] as? String, "http")
    }
}
