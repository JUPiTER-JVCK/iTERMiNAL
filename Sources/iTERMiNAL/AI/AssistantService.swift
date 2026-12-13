import Foundation

struct AssistantContext {
    var workingDirectory: String?
    var recentOutput: String?
    var gitBranch: String?
    var workspaceName: String?
    /// The command the output belongs to, when the request is about one.
    /// Already masked by the caller.
    var lastCommand: String?
    /// Optional selection; left nil in v1 unless a selection API exists.
    var selection: String?
}

/// One turn of a conversation, for `AssistantService.chat`.
struct AssistantMessage: Equatable {
    /// "user" or "assistant".
    var role: String
    var content: String
}

/// Seam for the AI assistant. The composer routes "@ai …" input here;
/// a real implementation (cloud API or local model) replaces the null one
/// without touching the UI.
protocol AssistantService: AnyObject {
    @MainActor var isConfigured: Bool { get }
    func complete(prompt: String, context: AssistantContext) async throws -> String
    /// A request with its own system prompt and the whole of the user's message,
    /// for work that is not about the terminal — reading a web page into rows —
    /// where the terminal helper's instructions would only get in the way.
    /// `temperature` is left to the server's default when nil.
    func complete(system: String, user: String, temperature: Double?) async throws -> String
    /// A conversation: `messages` in order, ending with the person's latest.
    func chat(system: String, messages: [AssistantMessage]) async throws -> String
}

enum AssistantError: LocalizedError {
    case notConfigured
    case workspaceUnavailable
    case workspaceApprovalRequired
    case credentialRequired(String)
    case localEndpointRequired
    case staleTerminalBlock
    case routeChanged
    case reviewDeclined
    case reviewInProgress
    case invalidURL
    case requestTooLarge
    case httpStatus(Int, String?)
    case emptyResponse
    case transport(String)

    var errorDescription: String? {
        switch self {
        case .notConfigured:
            return "No AI assistant is configured yet."
        case .workspaceUnavailable:
            return "The workspace for this AI request is unavailable."
        case .workspaceApprovalRequired:
            return "Review the imported workspace’s AI policy in Settings → AI before using AI."
        case .credentialRequired(let address):
            return "No usable API key for \(address). In Settings → AI, save a key or choose Use Previously Saved Key if available."
        case .localEndpointRequired:
            return "Local-only AI requires an approved endpoint at 127.0.0.1 or [::1]."
        case .staleTerminalBlock:
            return "The selected terminal block or output is no longer available. Select it again."
        case .routeChanged:
            return "The workspace’s AI policy, endpoint, or model changed. Review the request again."
        case .reviewDeclined:
            return "The AI request was cancelled during review."
        case .reviewInProgress:
            return "Finish reviewing the open AI request before starting another."
        case .invalidURL:
            return "Enter a valid HTTP or HTTPS AI base URL without credentials, a query, or a fragment."
        case .requestTooLarge:
            return "Shorten the AI request before sending."
        case .httpStatus(let code, let body):
            if let body, !body.isEmpty {
                return "Assistant request failed (\(code)): \(body)"
            }
            return "Assistant request failed with HTTP \(code)."
        case .emptyResponse:
            return "The assistant returned an empty reply."
        case .transport(let message):
            return "Assistant request failed: \(message)"
        }
    }
}

final class NullAssistantService: AssistantService {
    static let shared = NullAssistantService()

    var isConfigured: Bool { false }

    func complete(prompt: String, context: AssistantContext) async throws -> String {
        throw AssistantError.notConfigured
    }

    func complete(system: String, user: String, temperature: Double?) async throws -> String {
        throw AssistantError.notConfigured
    }

    func chat(system: String, messages: [AssistantMessage]) async throws -> String {
        throw AssistantError.notConfigured
    }
}
