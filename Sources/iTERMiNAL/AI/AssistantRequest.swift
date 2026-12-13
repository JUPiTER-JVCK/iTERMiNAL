import Foundation

/// A canonical HTTP destination shared by chat, model discovery and the review UI.
struct AssistantEndpoint: Equatable {
    let baseURL: URL
    let chatURL: URL
    let modelsURL: URL
    let isLoopback: Bool
    let isLoopbackLiteral: Bool
    var credentialAccount: String { "assistant.endpoint." + baseURL.absoluteString }

    init(_ address: String) throws {
        let trimmed = address.trimmingCharacters(in: .whitespacesAndNewlines)
        guard var components = URLComponents(string: trimmed),
              let scheme = components.scheme?.lowercased(), scheme == "http" || scheme == "https",
              let host = components.host?.lowercased(), !host.isEmpty,
              components.user == nil, components.password == nil,
              components.query == nil, components.fragment == nil,
              components.port.map({ (1...65535).contains($0) }) ?? true else {
            throw AssistantError.invalidURL
        }
        components.scheme = scheme
        components.host = host
        if (scheme == "https" && components.port == 443) || (scheme == "http" && components.port == 80) {
            components.port = nil
        }
        var path = components.percentEncodedPath
        while path.hasSuffix("/") { path.removeLast() }
        let suffix = "/chat/completions"
        let hasChatSuffix = path.lowercased().hasSuffix(suffix)
        let basePath = hasChatSuffix ? String(path.dropLast(suffix.count)) : path
        components.percentEncodedPath = basePath
        guard let baseURL = components.url else { throw AssistantError.invalidURL }
        components.percentEncodedPath = hasChatSuffix ? path : basePath + suffix
        guard let chatURL = components.url else { throw AssistantError.invalidURL }
        components.percentEncodedPath = basePath + "/models"
        guard let modelsURL = components.url else { throw AssistantError.invalidURL }

        let hostname = host.trimmingCharacters(in: CharacterSet(charactersIn: "[]"))
        self.baseURL = baseURL
        self.chatURL = chatURL
        self.modelsURL = modelsURL
        isLoopback = AssistantDestination.isLoopback(host: hostname)
        isLoopbackLiteral = hostname == "127.0.0.1" || hostname == "::1"
    }
}

/// An absent policy inherits the app settings. An explicit policy owns its
/// address and model, including when it cannot be used.
struct AssistantWorkspacePolicy: Codable, Hashable {
    var baseURL: String
    var model: String
    var localOnly: Bool
    // Optional so settings written before archive support still decode.
    var requiresEndpointApproval: Bool? = nil

    static func afterImport(archived: Self?, existing: Self?, legacyArchive: Bool) -> Self? {
        if var policy = existing, policy.localOnly, archived?.localOnly != true {
            // Do not weaken an existing local restriction through an import.
            policy.requiresEndpointApproval = true
            return policy
        }
        if var policy = archived {
            if policy.localOnly { policy.requiresEndpointApproval = true }
            return policy
        }
        if legacyArchive {
            return Self(baseURL: "", model: "", localOnly: true, requiresEndpointApproval: true)
        }
        return nil
    }

    func access() throws -> AssistantAccess {
        guard requiresEndpointApproval != true else { throw AssistantError.workspaceApprovalRequired }
        return try AssistantAccess(baseURL: baseURL, model: model, localOnly: localOnly)
    }
}

struct AssistantAccess: Equatable {
    let route: AssistantRoute
    let localOnly: Bool

    init(baseURL: String, model: String, localOnly: Bool = false) throws {
        let route = try AssistantRoute(baseURL: baseURL, model: model)
        guard !localOnly || route.endpoint.isLoopbackLiteral else {
            throw AssistantError.localEndpointRequired
        }
        self.route = route
        self.localOnly = localOnly
    }
}

struct AssistantRoute: Equatable {
    let endpoint: AssistantEndpoint
    let model: String

    init(baseURL: String, model: String) throws {
        endpoint = try AssistantEndpoint(baseURL)
        self.model = model.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

/// The provider receives these same serialized bytes after the user reviews them.
struct AssistantRequest {
    static let maximumBytes = 256 * 1024

    struct Message: Codable, Equatable {
        let role: String
        let content: String
    }

    private struct Body: Encodable {
        let model: String
        let messages: [Message]
        let temperature: Double?
    }

    let route: AssistantRoute
    let messages: [Message]
    let temperature: Double?
    let body: Data
    let reviewScope: String?

    init(route: AssistantRoute, messages: [Message], temperature: Double?, reviewScope: String? = nil) throws {
        let sanitized = messages.map { Message(role: $0.role, content: Self.sanitizedContent($0.content)) }
        let resolvedTemperature = AssistantDestination.temperature(temperature, forBaseURL: route.endpoint.baseURL.absoluteString)
        try self.init(route: route, sanitized: sanitized, temperature: resolvedTemperature, reviewScope: reviewScope)
    }

    private init(route: AssistantRoute, sanitized: [Message], temperature: Double?, reviewScope: String?) throws {
        self.route = route
        self.reviewScope = reviewScope
        messages = sanitized
        self.temperature = temperature
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        body = try encoder.encode(Body(model: route.model, messages: messages, temperature: temperature))
    }

    func excludingMessages(at excluded: Set<Int>, replacing edited: [Int: String] = [:]) throws -> AssistantRequest {
        let kept = messages.enumerated().compactMap { index, message -> Message? in
            guard !excluded.contains(index) else { return nil }
            guard let replacement = edited[index] else { return message }
            return Message(role: message.role, content: Self.sanitizedContent(replacement))
        }
        return try AssistantRequest(route: route, sanitized: kept, temperature: temperature, reviewScope: reviewScope)
    }

    static func sanitizedContent(_ content: String) -> String {
        SecretRedactor.redact(ContextSanitizer.stripANSI(content))
    }

    var estimatedInputTokens: Int {
        messages.reduce(0) { $0 + ($1.content.utf8.count + 3) / 4 + 4 }
    }

    func urlRequest(apiKey: String) -> URLRequest {
        var request = URLRequest(url: route.endpoint.chatURL)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        if !apiKey.isEmpty {
            request.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
        }
        request.httpBody = body
        return request
    }
}

struct AssistantCompletion {
    struct Usage: Decodable, Equatable {
        let inputTokens: Int?
        let outputTokens: Int?

        enum CodingKeys: String, CodingKey {
            case inputTokens = "prompt_tokens"
            case outputTokens = "completion_tokens"
        }
    }

    private struct Response: Decodable {
        struct Choice: Decodable {
            struct Message: Decodable { let content: String? }
            let message: Message
        }
        let choices: [Choice]
        let usage: Usage?

        private enum CodingKeys: String, CodingKey { case choices, usage }

        init(from decoder: Decoder) throws {
            let values = try decoder.container(keyedBy: CodingKeys.self)
            choices = try values.decode([Choice].self, forKey: .choices)
            // Some compatible providers return a different usage shape. An
            // otherwise valid reply is still usable without token counters.
            usage = try? values.decode(Usage.self, forKey: .usage)
        }
    }

    let text: String
    let usage: Usage?

    init(data: Data) throws {
        let response = try JSONDecoder().decode(Response.self, from: data)
        let text = response.choices.first?.message.content?
            .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        guard !text.isEmpty else { throw AssistantError.emptyResponse }
        self.text = text
        usage = response.usage
    }
}

/// Prevents a reviewed or credentialed AI request from being replayed at a redirect.
final class AssistantNoRedirects: NSObject, URLSessionTaskDelegate {
    func urlSession(
        _ session: URLSession,
        task: URLSessionTask,
        willPerformHTTPRedirection response: HTTPURLResponse,
        newRequest request: URLRequest,
        completionHandler: @escaping (URLRequest?) -> Void
    ) {
        completionHandler(nil)
    }
}
