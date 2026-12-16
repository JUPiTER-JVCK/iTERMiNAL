import AppKit
import SwiftUI
import XCTest
@testable import iTERMiNAL

/// O2 (V44): the Authorization editor. Loopback fixture and a synthetic secret only; history and
/// drafts in a temporary folder; the Keychain is the mirror's own service. Runs only in the
/// `ui-qa/mirror.sh` copy.
final class WebStudioAuthTests: XCTestCase {
    private let secret = "S3CR3T-o2-\(UUID().uuidString.prefix(8))"
    private var scratch: URL!
    private var savedHistoryRoot: URL!
    private var savedDraftRoot: URL!
    private var collectionID: UUID!
    private var server: HTTPFixture!
    private var base = ""

    private var settings: AppSettings { AppSettings.shared }

    @MainActor
    override func setUp() async throws {
        scratch = FileManager.default.temporaryDirectory.appendingPathComponent("webstudio-auth-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: scratch, withIntermediateDirectories: false)
        savedHistoryRoot = HTTPHistoryStore.rootDirectory
        savedDraftRoot = HTTPDraftStore.rootDirectory
        HTTPHistoryStore.rootDirectory = scratch.appendingPathComponent("HTTPHistory", isDirectory: true)
        HTTPDraftStore.rootDirectory = scratch.appendingPathComponent("HTTPDrafts", isDirectory: true)
        server = try HTTPFixture()
        base = "http://127.0.0.1:\(try await server.port())"
        try makeCollection(hosts: ["127.0.0.1"])
    }

    @MainActor
    override func tearDown() async throws {
        server.stop()
        if let collection = HTTPCollections.shared.collection(collectionID) {
            for name in ["token", "pass", "key"] { try? HTTPCollections.shared.remove(name, environment: "dev", in: collection) }
        }
        HTTPCollections.shared.remove(collectionID)
        HTTPHistoryStore.rootDirectory = savedHistoryRoot
        HTTPDraftStore.rootDirectory = savedDraftRoot
        try? FileManager.default.removeItem(at: scratch)
    }

    /// A collection with one environment holding the secrets `token`, `pass` and `key` (the same
    /// synthetic value) and a plain `user`, each secret allowed only the given hosts.
    @MainActor
    private func makeCollection(hosts: [String]) throws {
        let folder = scratch.appendingPathComponent("collection", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        collectionID = HTTPCollections.shared.add(folder: folder)
        HTTPCollections.shared.choose(environment: "dev", for: collectionID)
        for name in ["token", "pass", "key"] {
            let collection = try XCTUnwrap(HTTPCollections.shared.collection(collectionID))
            try HTTPCollections.shared.set(name, value: secret, secret: hosts, environment: "dev", in: collection)
        }
        let collection = try XCTUnwrap(HTTPCollections.shared.collection(collectionID))
        try HTTPCollections.shared.set("user", value: "alice", secret: nil, environment: "dev", in: collection)
    }

    @MainActor
    private func model(auth: HTTPAuth, path: String = "/text") -> HTTPClientModel {
        let model = HTTPClientModel(id: UUID())
        model.collectionID = collectionID
        model.urlText = base + path
        model.auth = auth
        return model
    }

    @MainActor
    private func sendAndWait(_ model: HTTPClientModel) async throws {
        model.send(settings: settings)
        let deadline = Date().addingTimeInterval(10)
        while (model.isBusy || (model.lastResponse == nil && model.lastError == nil)) && Date() < deadline {
            try await Task.sleep(nanoseconds: 30_000_000)
        }
        try await Task.sleep(nanoseconds: 200_000_000)
    }

    private var everythingWritten: String {
        var written = ""
        if let walker = FileManager.default.enumerator(at: scratch, includingPropertiesForKeys: nil) {
            for case let file as URL in walker where !file.hasDirectoryPath {
                written += String(decoding: (try? Data(contentsOf: file)) ?? Data(), as: UTF8.self)
            }
        }
        return written
    }

    // MARK: Sending, and what is kept

    /// Bearer goes out once with the value; history, the draft and preferences hold the name or the mask.
    @MainActor
    func testBearerIsSentOnceAndNeverKept() async throws {
        let model = model(auth: HTTPAuth(kind: .bearer, secret: "token"))
        defer { model.clearHistory() }
        XCTAssertEqual(server.requests, [])
        try await sendAndWait(model)
        XCTAssertEqual(server.requests, ["/text"], "exactly one request")
        XCTAssertTrue(server.heads.first?.contains("Authorization: Bearer \(secret)") == true, "the value is sent")
        XCTAssertFalse(model.history.isEmpty)
        for entry in model.history {
            XCTAssertFalse("\(entry)".contains(secret), "history holds the value")
        }
        try await Task.sleep(nanoseconds: 1_600_000_000)   // the draft's debounce
        let written = everythingWritten
        XCTAssertFalse(written.isEmpty, "nothing was written: the test cannot see the stores")
        XCTAssertFalse(written.contains(secret), "a store holds the value")
        XCTAssertEqual(HTTPDraftStore.load(scope: model.id)?.auth, HTTPAuth(kind: .bearer, secret: "token"), "the draft holds names")
        XCTAssertFalse("\(UserDefaults.standard.dictionaryRepresentation())".contains(secret), "preferences hold the value")
        XCTAssertFalse(model.headerFields.contains { $0.name.lowercased() == "authorization" }, "a row was added to the builder")
    }

    @MainActor
    func testAPIKeyAndBasicAreSent() async throws {
        let keyed = model(auth: HTTPAuth(kind: .apiKey, secret: "key", headerName: "X-Api-Key"))
        defer { keyed.clearHistory() }
        try await sendAndWait(keyed)
        XCTAssertTrue(server.heads.last?.contains("X-Api-Key: \(secret)") == true)
        let basic = model(auth: HTTPAuth(kind: .basic, username: "user", secret: "pass"))
        defer { basic.clearHistory() }
        try await sendAndWait(basic)
        let expected = "Authorization: Basic " + Data("alice:\(secret)".utf8).base64EncodedString()
        XCTAssertTrue(server.heads.last?.contains(expected) == true, "Basic is base64 of user:password")
        for entry in basic.history + keyed.history { XCTAssertFalse("\(entry)".contains(secret)) }
    }

    /// A secret goes only to its hosts: the request is refused before anything is sent.
    @MainActor
    func testAHostOutsideTheSecretsHostsSendsNothing() async throws {
        HTTPCollections.shared.setHosts(["example.invalid"], for: "token", environment: "dev", in: collectionID)
        let model = model(auth: HTTPAuth(kind: .bearer, secret: "token"))
        model.send(settings: settings)
        try await Task.sleep(nanoseconds: 500_000_000)
        XCTAssertEqual(server.requests, [])
        XCTAssertTrue(model.builderNote?.contains("secret sent only to") == true, model.builderNote ?? "no note")
    }

    /// A plain variable has no host list, so it can't stand in for a secret.
    @MainActor
    func testAPlainVariableIsRefused() async throws {
        let model = model(auth: HTTPAuth(kind: .bearer, secret: "user"))
        model.send(settings: settings)
        try await Task.sleep(nanoseconds: 300_000_000)
        XCTAssertEqual(server.requests, [])
        XCTAssertTrue(model.builderNote?.contains("isn't a secret variable") == true, model.builderNote ?? "no note")
    }

    // MARK: Duplicates

    @MainActor
    func testAnAuthorizationRowOfTheirOwnIsNeverOverwrittenOrDuplicated() async throws {
        let model = model(auth: HTTPAuth(kind: .bearer, secret: "token"))
        let mine = HTTPHeaderField(name: "Authorization", value: "Bearer mine")
        model.headerFields = [mine]
        model.send(settings: settings)
        try await Task.sleep(nanoseconds: 300_000_000)
        XCTAssertEqual(server.requests, [], "sent with a conflict")
        XCTAssertEqual(model.headerFields, [mine], "their row was changed")
        XCTAssertTrue(model.builderNote?.hasPrefix("Not sent.") == true)
        XCTAssertNil(model.curlCommand(filledIn: false), "an as-written copy would hold both")
        XCTAssertNil(model.curlCommand(filledIn: true))
        XCTAssertEqual(model.auth, HTTPAuth(kind: .bearer, secret: "token"), "the scheme was changed")
    }

    // MARK: Redirects

    @MainActor
    func testARedirectToAnUnlistedHostIsNotFollowed() async throws {
        let model = model(auth: HTTPAuth(kind: .apiKey, secret: "key", headerName: "X-Api-Key"), path: "/redirect-localhost")
        defer { model.clearHistory() }
        try await sendAndWait(model)
        XCTAssertEqual(model.lastResponse?.statusCode, 302, "the 3xx is handed back")
        XCTAssertEqual(server.requests, ["/redirect-localhost"], "the redirect was followed to a host the secret may not go to")
    }

    @MainActor
    func testARedirectToAListedHostIsFollowed() async throws {
        HTTPCollections.shared.setHosts(["127.0.0.1", "localhost"], for: "key", environment: "dev", in: collectionID)
        let model = model(auth: HTTPAuth(kind: .apiKey, secret: "key", headerName: "X-Api-Key"), path: "/redirect-localhost")
        defer { model.clearHistory() }
        try await sendAndWait(model)
        XCTAssertEqual(server.requests, ["/redirect-localhost", "/text"])
        XCTAssertTrue(server.heads.last?.contains("X-Api-Key: \(secret)") == true, "a listed host gets the key")
    }

    // MARK: Events, the Activity Log and the archive

    /// An authorized send publishes one `http.sent` event of the usual four keys, records one
    /// Activity Log row of timing only, and the preferences archive gains nothing.
    @MainActor
    func testEventActivityLogAndArchiveHoldNoValue() async throws {
        var events: [APIEvent] = []
        let subscriber = UUID()
        EventBus.shared.subscribe(id: subscriber, to: ["http.sent"]) { events.append($0) }
        defer { EventBus.shared.unsubscribe(id: subscriber) }
        let model = model(auth: HTTPAuth(kind: .bearer, secret: "token"))
        defer { model.clearHistory() }
        model.networkInspector.setRecording(true)
        try await sendAndWait(model)
        XCTAssertEqual(events.count, 1)
        XCTAssertEqual(Set(events.first.map { Array($0.data.keys) } ?? []), ["pane", "method", "url", "status"])
        XCTAssertFalse("\(events.first?.data ?? [:])".contains(secret), "the event holds the value")
        XCTAssertEqual(model.networkInspector.history.filter { $0.source == "HTTP request" }.count, 1)
        for row in model.networkInspector.history {
            XCTAssertFalse("\(row)".contains(secret) || "\(row)".contains("/text"), "the Activity Log row holds the value or the address")
        }
        let archive = try JSONEncoder().encode(PreferencesArchive(settings: settings))
        let text = String(decoding: archive, as: UTF8.self)
        XCTAssertFalse(text.contains(secret), "the archive holds the value")
        XCTAssertFalse(text.lowercased().contains("\"auth"), "the archive gained an auth key")
    }

    // MARK: Copy and save

    @MainActor
    func testCopiesAsWrittenHoldNoValueAndFilledInDoes() throws {
        let model = model(auth: HTTPAuth(kind: .bearer, secret: "token"))
        let written = try XCTUnwrap(model.curlCommand(filledIn: false))
        XCTAssertTrue(written.contains("Authorization: Bearer {{token}}"))
        XCTAssertFalse(written.contains(secret))
        let code = try XCTUnwrap(model.codeSnippet(.python, filledIn: false))
        XCTAssertFalse(code.contains(secret))
        XCTAssertNil(model.builderNote?.contains("filled in"))
        let filled = try XCTUnwrap(model.curlCommand(filledIn: true))
        XCTAssertTrue(filled.contains(secret))
        XCTAssertTrue(model.builderNote?.contains("credentials filled in") == true, "the clipboard holding a secret is said")
    }

    @MainActor
    func testSavingWritesTheNameNotTheValueAndLeavesBasicOut() throws {
        let file = scratch.appendingPathComponent("collection/req.http")
        let bearer = model(auth: HTTPAuth(kind: .bearer, secret: "token"))
        bearer.save(as: "one", into: file)
        let text = try String(contentsOf: file)
        XCTAssertTrue(text.contains("Authorization: Bearer {{token}}"))
        XCTAssertFalse(text.contains(secret))
        let other = scratch.appendingPathComponent("collection/basic.http")
        let basic = model(auth: HTTPAuth(kind: .basic, username: "user", secret: "pass"))
        basic.save(as: "two", into: other)
        let basicText = try String(contentsOf: other)
        XCTAssertFalse(basicText.lowercased().contains("authorization"))
        XCTAssertFalse(basicText.contains(secret))
        XCTAssertTrue(basic.builderNote?.contains("Basic") == true)
    }

    // MARK: Replacement, drafts, navigation

    @MainActor
    func testReplacingTheBuilderStartsWithNoAuth() {
        let model = model(auth: HTTPAuth(kind: .bearer, secret: "token"))
        let entry = HTTPHistoryEntry(id: UUID(), sentAt: Date(), method: "GET", url: base + "/text",
                                     headers: [], body: nil, statusCode: 200, errorDescription: nil)
        model.loadFromHistory(entry)
        XCTAssertEqual(model.auth, HTTPAuth(), "an old request's authorization was carried to a new address")
    }

    /// Every route that fills the builder starts without the old authorization (A29).
    @MainActor
    func testEveryReplacementRouteStartsWithNoAuth() throws {
        let active = HTTPAuth(kind: .bearer, secret: "token")
        // An empty builder holds nothing unsent, so a route replaces it without asking.
        let cURL = HTTPClientModel(id: UUID())
        cURL.auth = active
        cURL.loadCurl("curl https://api.example/x")
        XCTAssertEqual(cURL.urlText, "https://api.example/x")
        XCTAssertEqual(cURL.auth, HTTPAuth(), "cURL kept the old authorization")

        let opened = HTTPClientModel(id: UUID())
        opened.auth = active
        let request = HTTPFile(text: "GET https://api.example/y\n").requests[0]
        opened.open(request, index: 0, file: scratch.appendingPathComponent("collection/x.http"), collection: collectionID)
        XCTAssertEqual(opened.auth, HTTPAuth(), "a collection request kept the old authorization")
    }

    @MainActor
    func testADraftKeepsNamesAndDropsAPastedToken() {
        let pasted = HTTPAuth(kind: .bearer, secret: "ghp_" + String(repeating: "a1", count: 18))
        let prepared = HTTPDraftStore.prepared(method: .get, url: "", headers: [], body: "", auth: pasted)
        XCTAssertTrue(prepared.leftOut)
        XCTAssertEqual(prepared.auth?.secret, "", "a pasted value was kept in the draft")
        let oddHeader = HTTPDraftStore.prepared(method: .get, url: "", headers: [], body: "",
                                                auth: HTTPAuth(kind: .apiKey, secret: "key", headerName: "Authorization"))
        XCTAssertFalse(oddHeader.leftOut, "a header name reset is not a secret being left out")
        let good = HTTPDraftStore.prepared(method: .get, url: "", headers: [], body: "", auth: HTTPAuth(kind: .bearer, secret: "token"))
        XCTAssertFalse(good.leftOut)
        XCTAssertEqual(good.auth?.secret, "token")
    }

    /// Choosing schemes, hosting the section, and resizing it send nothing, touch no row and leave
    /// the pane's models as they were.
    @MainActor
    func testEditingHostingAndResizingSendNothingAndKeepIdentity() async throws {
        let model = model(auth: HTTPAuth())
        let before = (ObjectIdentifier(model.networkInspector), ObjectIdentifier(model.explorer), model.headerFields)
        let host = NSHostingView(rootView: HTTPRequestBuilderView(model: model))
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 640, height: 480), styleMask: [.titled], backing: .buffered, defer: false)
        window.contentView = host
        for kind in HTTPAuth.Kind.allCases {
            model.auth.kind = kind
            for width in [360.0, 520, 640] {
                window.setContentSize(NSSize(width: width, height: 480))
                host.layoutSubtreeIfNeeded()
            }
        }
        try await Task.sleep(nanoseconds: 300_000_000)
        XCTAssertEqual(server.requests, [], "something was requested")
        XCTAssertEqual(before.0, ObjectIdentifier(model.networkInspector))
        XCTAssertEqual(before.1, ObjectIdentifier(model.explorer))
        XCTAssertEqual(before.2, model.headerFields, "a header row was changed")
        XCTAssertEqual(KeychainStore.get(HTTPEnvironmentFile.keychainAccount(collection: collectionID, environment: "dev", name: "token")), secret,
                       "the Keychain item changed")
        XCTAssertNil(model.lastResponse)
    }

    @MainActor
    func testTwoPanesKeepTheirOwnAuth() {
        let a = model(auth: HTTPAuth(kind: .bearer, secret: "token"))
        let b = HTTPClientModel(id: UUID())
        XCTAssertEqual(b.auth, HTTPAuth())
        XCTAssertNotEqual(a.auth, b.auth)
    }
}
