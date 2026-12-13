import CFNetwork
import Foundation

/// OpenAI chat-completions client that also talks to compatible servers
/// (Groq, local proxies, Ollama at `/v1`, etc.). No tool calling in v1.
@MainActor
final class OpenAICompatibleAssistant: AssistantService {
    private let access: () throws -> AssistantAccess
    private let review: (AssistantRequest) async throws -> AssistantRequest
    private let key: (AssistantEndpoint) -> String
    private let session: (Bool) -> URLSession
    private let scope: (AssistantAccess) -> String?
    private let recordUsage: (AssistantCompletion.Usage?) -> Void

    init(
        review: @escaping (AssistantRequest) async throws -> AssistantRequest = {
            try await AssistantRequestReview.shared.review($0)
        },
        key: @escaping (AssistantEndpoint) -> String = {
            KeychainStore.get($0.credentialAccount, allowInteraction: false) ?? ""
        },
        session: @escaping (Bool) -> URLSession = { direct in
            URLSession(configuration: OpenAICompatibleAssistant.configuration(direct: direct))
        },
        scope: @escaping (AssistantAccess) -> String? = { _ in nil },
        recordUsage: @escaping (AssistantCompletion.Usage?) -> Void = { _ in },
        access: @escaping () throws -> AssistantAccess
    ) {
        self.review = review
        self.key = key
        self.session = session
        self.scope = scope
        self.recordUsage = recordUsage
        self.access = access
    }

    var isConfigured: Bool { configurationIssue == nil }

    var configurationIssue: (any Error)? {
        do {
            let route = try access().route
            guard !route.model.isEmpty else { return AssistantError.notConfigured }
            let endpoint = route.endpoint
            if !endpoint.isLoopback && key(endpoint).trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                return AssistantError.credentialRequired(endpoint.baseURL.absoluteString)
            }
            return nil
        } catch {
            return error
        }
    }

    func endpoint() throws -> AssistantEndpoint { try access().route.endpoint }

    nonisolated static func configuration(direct: Bool) -> URLSessionConfiguration {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.httpShouldSetCookies = false
        configuration.httpCookieStorage = nil
        configuration.urlCredentialStorage = nil
        if direct {
            // An explicit override avoids inheriting system HTTP, SOCKS or
            // automatic proxy configuration for a loopback request.
            configuration.connectionProxyDictionary = [
                kCFNetworkProxiesHTTPEnable as String: 0,
                kCFNetworkProxiesHTTPSEnable as String: 0,
                kCFNetworkProxiesSOCKSEnable as String: 0,
                kCFNetworkProxiesProxyAutoConfigEnable as String: 0,
                kCFNetworkProxiesProxyAutoDiscoveryEnable as String: 0,
            ]
        }
        return configuration
    }

    func complete(prompt: String, context: AssistantContext) async throws -> String {
        try await complete(system: Self.systemPrompt, user: Self.userContent(prompt: prompt, context: context), temperature: nil)
    }

    func complete(system: String, user: String, temperature: Double?) async throws -> String {
        try await complete(messages: [
            .init(role: "system", content: system),
            .init(role: "user", content: user),
        ], temperature: temperature)
    }

    func chat(system: String, messages: [AssistantMessage]) async throws -> String {
        try await complete(
            messages: [.init(role: "system", content: system)]
                + messages.map { .init(role: $0.role, content: $0.content) },
            temperature: nil
        )
    }

    private func complete(messages: [AssistantRequest.Message], temperature: Double?) async throws -> String {
        let approvedAccess = try access()
        if let issue = configurationIssue { throw issue }
        let draft = try AssistantRequest(
            route: approvedAccess.route, messages: messages, temperature: temperature, reviewScope: scope(approvedAccess)
        )
        let approved = try await review(draft)
        guard approved.route == approvedAccess.route else { throw AssistantError.routeChanged }
        guard approved.body.count <= AssistantRequest.maximumBytes else { throw AssistantError.requestTooLarge }
        try validate(approvedAccess)
        let endpoint = approvedAccess.route.endpoint
        let credential = key(endpoint).trimmingCharacters(in: .whitespacesAndNewlines)
        guard endpoint.isLoopback || !credential.isEmpty else {
            throw AssistantError.credentialRequired(endpoint.baseURL.absoluteString)
        }
        let data = try await dispatch(approved.urlRequest(apiKey: credential), under: approvedAccess)
        let completion = try AssistantCompletion(data: data)
        recordUsage(completion.usage)
        return completion.text
    }

    func listModels(at expected: AssistantEndpoint) async throws -> [String] {
        let approvedAccess = try access()
        let endpoint = approvedAccess.route.endpoint
        guard endpoint == expected, endpoint.isLoopback else { throw AssistantError.localEndpointRequired }
        var request = URLRequest(url: endpoint.modelsURL)
        request.timeoutInterval = 5
        request.cachePolicy = .reloadIgnoringLocalCacheData
        let data = try await dispatch(request, under: approvedAccess)
        try validate(approvedAccess)
        return LocalModels.parse(data)
    }

    private func validate(_ approved: AssistantAccess) throws {
        try Task.checkCancellation()
        guard try access() == approved else { throw AssistantError.routeChanged }
    }

    private func dispatch(_ request: URLRequest, under approved: AssistantAccess) async throws -> Data {
        try validate(approved)
        let client = session(approved.route.endpoint.isLoopback)
        defer { client.finishTasksAndInvalidate() }
        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await client.data(for: request, delegate: AssistantNoRedirects())
        } catch {
            try Task.checkCancellation()
            throw AssistantError.transport(error.localizedDescription)
        }

        guard let http = response as? HTTPURLResponse else {
            throw AssistantError.transport("Unexpected response type.")
        }
        guard (200..<300).contains(http.statusCode) else {
            let snippet = String(data: data, encoding: .utf8)
                .map { String(SecretRedactor.redact($0).prefix(400)) }
            throw AssistantError.httpStatus(http.statusCode, snippet)
        }
        return data
    }

    // MARK: - Prompt

    static let systemPrompt = """
        You are helping inside a macOS terminal app (iTERMiNAL). Prefer concise, \
        actionable answers. When you suggest shell commands, mark them clearly \
        (for example with a fenced code block) and never claim they were executed — \
        the user chooses what enters a terminal.
        """

    static func userContent(prompt: String, context: AssistantContext) -> String {
        var parts: [String] = []
        if let cwd = context.workingDirectory, !cwd.isEmpty {
            parts.append("Working directory: \(cwd)")
        }
        if let branch = context.gitBranch, !branch.isEmpty {
            parts.append("Git branch: \(branch)")
        }
        if let workspace = context.workspaceName, !workspace.isEmpty {
            parts.append("Workspace: \(workspace)")
        }
        if let command = context.lastCommand, !command.isEmpty {
            parts.append("Command that was run:\n```\n\(command)\n```")
        }
        if let output = context.recentOutput, !output.isEmpty {
            parts.append("Recent terminal output:\n```\n\(output)\n```")
        }
        if let selection = context.selection, !selection.isEmpty {
            parts.append("Selection:\n```\n\(selection)\n```")
        }
        parts.append("Request:\n\(prompt)")
        return parts.joined(separator: "\n\n")
    }
}
