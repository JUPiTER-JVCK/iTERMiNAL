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
