import AppKit
import Foundation
import XCTest
@testable import iTERMiNAL

final class AssistantPolicyTests: XCTestCase {
    func testLocalOnlyUsesLiteralLoopbackAndCredentialsMatchExactEndpoint() throws {
        for address in ["http://127.0.0.1:11434/v1", "http://[::1]:11434/v1"] {
            let access = try AssistantAccess(baseURL: address, model: "", localOnly: true)
            XCTAssertTrue(access.route.endpoint.isLoopbackLiteral)
        }
        for address in ["http://localhost:11434/v1", "http://192.168.0.10/v1", "https://provider.example/v1"] {
            XCTAssertThrowsError(try AssistantAccess(baseURL: address, model: "fixture", localOnly: true))
        }
        let endpoint = try AssistantEndpoint("https://provider.example/v1")
        XCTAssertEqual(try AssistantEndpoint("https://provider.example:443/v1/chat/completions").credentialAccount,
                       endpoint.credentialAccount)
        for address in ["https://another.example/v1", "https://provider.example:8443/v1",
                        "https://provider.example/other", "http://provider.example/v1"] {
            XCTAssertNotEqual(try AssistantEndpoint(address).credentialAccount, endpoint.credentialAccount)
        }
    }

    func testTerminalComparisonKeepsAnEvictedSelectionUntilExplicitReplacement() {
        let left = UUID()
        let right = UUID()
        let newer = UUID()
        var comparison = TerminalComparisonSelection()
        comparison.selectInitial(left: [left], right: [left], sameSession: true)
        XCTAssertEqual(comparison.left, left)
        XCTAssertNil(comparison.right)

        comparison.selectInitial(left: [right, left], right: [right, left], sameSession: true)
        XCTAssertEqual(comparison.left, left)
        XCTAssertEqual(comparison.right, right)
        comparison.selectInitial(left: [newer], right: [newer], sameSession: true)
        XCTAssertEqual(comparison.left, left)
        XCTAssertEqual(comparison.right, right)
        comparison.right = newer
        comparison.selectInitial(left: [newer], right: [newer], sameSession: true)
        XCTAssertEqual(comparison.right, newer)
    }

    @MainActor
    func testImportedLocalPolicyRequiresApprovalBeforeCompletionOrDiscovery() async throws {
        for baseURL in ["http://127.0.0.1:11434/v1", "http://[::1]:11434/v1"] {
            let original = AssistantWorkspacePolicy(baseURL: baseURL, model: "fixture", localOnly: true)
            let archived = try JSONDecoder().decode(
                AssistantWorkspacePolicy.self, from: JSONEncoder().encode(original)
            )
            let imported = try XCTUnwrap(AssistantWorkspacePolicy.afterImport(
                archived: archived, existing: nil, legacyArchive: false
            ))
            let traffic = Traffic()
            var policy = imported
            let service = OpenAICompatibleAssistant(
                review: { $0 }, session: { _ in traffic.session() }, access: { try policy.access() }
            )
            do {
                _ = try await service.complete(system: "Instructions", user: "Question", temperature: nil)
                XCTFail("An imported Local-only policy must wait for endpoint approval.")
            } catch AssistantError.workspaceApprovalRequired {}
            do {
                _ = try await service.listModels(at: AssistantEndpoint(baseURL))
                XCTFail("Model discovery must also wait for endpoint approval.")
            } catch AssistantError.workspaceApprovalRequired {}
            XCTAssertTrue(traffic.requests.isEmpty)

            policy.requiresEndpointApproval = nil
            let models = try await service.listModels(at: AssistantEndpoint(baseURL))
            XCTAssertEqual(models, ["fixture"])
        }
    }

    func testLegacyArchiveCannotInheritSilentlyAndImportKeepsExistingLocalRestriction() throws {
        let legacy = try XCTUnwrap(AssistantWorkspacePolicy.afterImport(
            archived: nil, existing: nil, legacyArchive: true
        ))
        XCTAssertThrowsError(try legacy.access())
        XCTAssertNil(AssistantWorkspacePolicy.afterImport(archived: nil, existing: nil, legacyArchive: false))

        let local = AssistantWorkspacePolicy(baseURL: "http://127.0.0.1/v1", model: "fixture", localOnly: true)
        let remote = AssistantWorkspacePolicy(baseURL: "https://provider.example/v1", model: "fixture", localOnly: false)
        let protected = try XCTUnwrap(AssistantWorkspacePolicy.afterImport(
            archived: remote, existing: local, legacyArchive: false
        ))
        XCTAssertTrue(protected.localOnly)
        XCTAssertEqual(protected.baseURL, local.baseURL)
        XCTAssertThrowsError(try protected.access())
    }

    @MainActor
    func testApprovedPayloadAndUnauthenticatedDiscoveryUseDirectSession() async throws {
        let endpoint = "http://127.0.0.1:11434/v1"
        let access = try AssistantAccess(baseURL: endpoint, model: "fixture", localOnly: true)
        let traffic = Traffic()
        var approvedBody = Data()
        var usage: AssistantCompletion.Usage?
        let service = OpenAICompatibleAssistant(
            review: { request in
                XCTAssertTrue(traffic.requests.isEmpty)
                let approved = try request.excludingMessages(at: [], replacing: [1: "token=redacted-value"])
                approvedBody = approved.body
                return approved
            },
            key: { candidate in
                candidate == access.route.endpoint ? "endpoint-fixture" : ""
            },
            session: { direct in
                XCTAssertTrue(direct)
                return traffic.session()
            },
            recordUsage: { usage = $0 },
            access: { access }
        )

        let reply = try await service.complete(system: "Instructions", user: "Private field", temperature: nil)
        XCTAssertEqual(reply, "mock reply")
        XCTAssertEqual(usage, .init(inputTokens: 9, outputTokens: 3))
        let models = try await service.listModels(at: access.route.endpoint)
        XCTAssertEqual(models, ["fixture"])
        let requests = traffic.requests
        XCTAssertEqual(requests.count, 2)
        let post = try XCTUnwrap(requests.first)
        XCTAssertEqual(post.url, access.route.endpoint.chatURL)
        XCTAssertEqual(post.httpMethod, "POST")
        XCTAssertEqual(post.value(forHTTPHeaderField: "Authorization"), "Bearer endpoint-fixture")
        XCTAssertEqual(try Traffic.body(of: post), approvedBody)
        XCTAssertFalse(String(decoding: approvedBody, as: UTF8.self).contains("Private field"))
        XCTAssertFalse(String(decoding: approvedBody, as: UTF8.self).contains("redacted-value"))
        let discovery = try XCTUnwrap(requests.last)
        XCTAssertEqual(discovery.url, access.route.endpoint.modelsURL)
        XCTAssertEqual(discovery.httpMethod, "GET")
        XCTAssertNil(discovery.value(forHTTPHeaderField: "Authorization"))
    }

    @MainActor
    func testPolicyChangeCancellationAndUnavailableWorkspaceSendNothing() async throws {
        let local = try AssistantAccess(baseURL: "http://127.0.0.1:11434/v1", model: "fixture", localOnly: true)
        let hosted = try AssistantAccess(baseURL: "https://provider.example/v1", model: "fixture")
        let traffic = Traffic()
        var current: AssistantAccess? = local
        let service = OpenAICompatibleAssistant(
            review: { request in
                current = hosted
                return request
            },
            key: { _ in "" },
            session: { _ in traffic.session() },
            access: {
                guard let current else { throw AssistantError.workspaceUnavailable }
                return current
            }
        )
        do {
            _ = try await service.complete(system: "Instructions", user: "Question", temperature: nil)
            XCTFail("A change during review must invalidate the request.")
        } catch AssistantError.routeChanged {}
        do {
            _ = try await service.listModels(at: local.route.endpoint)
            XCTFail("Discovery must reject an endpoint outside the workspace policy.")
        } catch AssistantError.localEndpointRequired {}
        current = nil
        do {
            _ = try await service.complete(system: "Instructions", user: "Question", temperature: nil)
            XCTFail("A request must have an available workspace.")
        } catch AssistantError.workspaceUnavailable {}
        let cancelled = OpenAICompatibleAssistant(
            review: { _ in throw AssistantError.reviewDeclined },
            session: { _ in traffic.session() },
            access: { local }
        )
        do {
            _ = try await cancelled.complete(system: "Instructions", user: "Question", temperature: nil)
            XCTFail("A cancelled review must end the request.")
        } catch AssistantError.reviewDeclined {}
        XCTAssertTrue(traffic.requests.isEmpty)
    }

    @MainActor
    func testTerminalExcerptOnlySendsSelectedLinesAndRejectsEviction() async throws {
        let sessionID = UUID()
        var block = try XCTUnwrap(ShellIntegration.CommandBlock(
            signedLine: "fixture command", finish: .init(exitCode: 0, seconds: nil), at: Date()
        ))
        block.output = "private prefix\nselected line\nprivate suffix"
        let excerpt = try XCTUnwrap(TerminalAIBlockExcerpt(sessionID: sessionID, block: block, firstLine: 2, lastLine: 2))
        let access = try AssistantAccess(baseURL: "http://127.0.0.1:11434/v1", model: "fixture", localOnly: true)
        let traffic = Traffic()
        var retained: ShellIntegration.CommandBlock? = block
        var removeDuringReview = false
        let service = OpenAICompatibleAssistant(
            review: { draft in
                if removeDuringReview { retained = nil }
                return draft
            },
            session: { _ in traffic.session() },
            access: {
                guard excerpt.matches(sessionID: sessionID, block: retained) else { throw AssistantError.staleTerminalBlock }
                return access
            }
        )
        _ = try await service.complete(system: "Explain", user: excerpt.text, temperature: nil)
        let body = try Traffic.body(of: XCTUnwrap(traffic.requests.first))
        let json = String(decoding: body, as: UTF8.self)
        XCTAssertTrue(json.contains("selected line"))
        XCTAssertFalse(json.contains("private"))
        removeDuringReview = true
        do {
            _ = try await service.complete(system: "Explain", user: excerpt.text, temperature: nil)
            XCTFail("Eviction during review must invalidate the request.")
        } catch AssistantError.staleTerminalBlock {}
        XCTAssertEqual(traffic.requests.count, 1)
    }

    func testCommandComparisonTracksWarningChangesAndDraftRevision() {
        let original = AssistantCommandDraft(text: "printf ok > output.txt")
        let proposal = AssistantCommandComparison(original: original, proposed: "printf ok")
        XCTAssertFalse(proposal.removedWarnings.isEmpty)
        XCTAssertTrue(proposal.addedWarnings.isEmpty)
        XCTAssertEqual(proposal.original, original)
        XCTAssertNotEqual(proposal.original, AssistantCommandDraft(text: original.text))
        XCTAssertEqual(proposal.before.change, " > output.txt")
        XCTAssertTrue(proposal.after.change.isEmpty)
    }

    func testTerminalReferencesResolveOnlyAgainstApprovedFacts() throws {
        let route = try AssistantRoute(baseURL: "http://127.0.0.1/v1", model: "fixture")
        let output = TerminalAIExplanationSource(id: "source-1", title: "Retained output", text: "selected")
        let exit = TerminalAIExplanationSource(id: "source-2", title: "Exit status", text: "1")
        let request = try AssistantRequest(route: route, messages: [
            .init(role: "system", content: exit.wireText),
            .init(role: "user", content: output.wireText),
        ], temperature: nil)
        XCTAssertEqual(TerminalAIExplanationSource.approved([output, exit], in: request).map(\.id), ["source-1"])
        let refs = TerminalAIExplanationSource.references(in: "[source-1] [source-91] [source-1]")
        XCTAssertEqual(refs, ["source-1", "source-91"])
    }

    @MainActor
    func testEvidenceSummarySendsOnlyApprovedSourcesAndCancelsEmptyReview() async throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: false)
        defer { try? FileManager.default.removeItem(at: directory) }

        func excerpt(named name: String, text: String) throws -> EvidenceSummarySource {
            let input = directory.appendingPathComponent(name)
            let package = directory.appendingPathComponent(name + ".iterminal-evidence")
            let bytes = Data(text.utf8)
            try bytes.write(to: input)
            let record = try EvidencePackage.capture(from: input, to: package, actor: "Fixture").record
            let locator = try EvidenceExcerptLocator(record: record, range: 0..<Int64(bytes.count))
            return try EvidenceSummarySource(package: package, locator: locator)
        }

        let kept = try excerpt(named: "kept-local-name", text: "selected callback")
        let removed = try excerpt(named: "removed-local-name", text: "omitted content")
        let plan = EvidenceSummaryPlan(sources: [kept, removed], focus: "Find the event")
        let access = try AssistantAccess(baseURL: "http://127.0.0.1/v1", model: "fixture", localOnly: true)
        let traffic = Traffic()
        var excludeAll = false
        let service = OpenAICompatibleAssistant(
            review: { draft in
                let approved = try draft.excludingMessages(at: excludeAll ? [1, 2] : [2])
                _ = try EvidenceSummarySource.approved(plan.sources, in: approved)
                return approved
            },
            session: { _ in traffic.session() },
            access: { access }
        )
        _ = try await service.chat(system: EvidenceSummaryPlan.system, messages: plan.messages)
        let body = try Traffic.body(of: XCTUnwrap(traffic.requests.first))
        let wire = String(decoding: body, as: UTF8.self)
        XCTAssertTrue(wire.contains(kept.id))
        XCTAssertTrue(wire.contains("selected callback"))
        XCTAssertTrue(wire.contains("Find the event"))
        for omitted in [kept.name, kept.locator.sha256, kept.locator.recordID.uuidString,
                        removed.id, "omitted content", directory.path] {
            XCTAssertFalse(wire.contains(omitted))
        }
        excludeAll = true
        do {
            _ = try await service.chat(system: EvidenceSummaryPlan.system, messages: plan.messages)
            XCTFail("No excerpts were approved.")
        } catch EvidenceSummaryFailure.noApprovedSources {}
        XCTAssertEqual(traffic.requests.count, 1)
    }

    @MainActor
    func testSuggestionEditorInsertionCanBeUndoneAndDoesNotSubmit() throws {
        let frame = NSRect(x: 0, y: 0, width: 300, height: 40)
        let window = NSWindow(contentRect: frame, styleMask: [.titled], backing: .buffered, defer: false)
        let editor = CommandTextView(frame: frame)
        window.contentView = editor
        editor.allowsUndo = true
        editor.string = "printf original"
        let undo = try XCTUnwrap(editor.undoManager)
        undo.groupsByEvent = false
        undo.removeAllActions()
        var submissions = 0
        editor.onReturn = { submissions += 1 }
        undo.beginUndoGrouping()
        editor.apply(.init(range: nil, text: "printf proposed"))
        undo.endUndoGrouping()
        XCTAssertEqual(editor.string, "printf proposed")
        XCTAssertTrue(undo.canUndo)
        undo.undo()
        XCTAssertEqual(editor.string, "printf original")
        XCTAssertEqual(submissions, 0)
    }

    private final class Traffic {
        // URLProtocol instantiates its mock on the request's thread.
        private let lock = NSLock()
        private var captured: [URLRequest] = []
        var requests: [URLRequest] { lock.withLock { captured } }

        func session() -> URLSession {
            Stub.traffic = self
            let configuration = URLSessionConfiguration.ephemeral
            configuration.protocolClasses = [Stub.self]
            return URLSession(configuration: configuration)
        }

        private final class Stub: URLProtocol {
            static var traffic: Traffic?
            override class func canInit(with request: URLRequest) -> Bool { true }
            override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

            override func startLoading() {
                if let traffic = Self.traffic {
                    traffic.lock.withLock { traffic.captured.append(request) }
                }
                let json = request.httpMethod == "GET"
                    ? #"{"data":[{"id":"fixture"}]}"#
                    : #"{"choices":[{"message":{"content":"mock reply"}}],"usage":{"prompt_tokens":9,"completion_tokens":3}}"#
                let response = HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: "HTTP/1.1", headerFields: nil)!
                client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
                client?.urlProtocol(self, didLoad: Data(json.utf8))
                client?.urlProtocolDidFinishLoading(self)
            }

            override func stopLoading() {}
        }

        static func body(of request: URLRequest) throws -> Data {
            if let data = request.httpBody { return data }
            let stream = try XCTUnwrap(request.httpBodyStream)
            stream.open()
            defer { stream.close() }
            var bytes = [UInt8](repeating: 0, count: 1_024)
            var body = Data()
            while true {
                let count = stream.read(&bytes, maxLength: bytes.count)
                if count == 0 { return body }
                if count < 0 { throw stream.streamError ?? URLError(.cannotDecodeContentData) }
                body.append(contentsOf: bytes.prefix(count))
            }
        }
    }
}
