import Foundation

// Small rules the HTTP client's views lean on, kept apart from them so they run
// in CI's logic check: what may be sent as a method, how a status reads, where a
// response really came from, and the one fix an error has.

// MARK: - Methods

extension HTTPMethod {
    /// The characters a method may be made of — RFC 9110's "token".
    private static let tokenCharacters: Set<Character> = {
        var set = Set("ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789")
        set.formUnion("!#$%&'*+-.^_`|~")
        return set
    }()

    /// Longer than any method in use, and short enough for a one-line field.
    static let maxLength = 32

    /// Whether `text` can go out as a method. A space or a newline in one would
    /// end the request line early.
    static func isValid(_ text: String) -> Bool {
        !text.isEmpty && text.count <= maxLength && text.allSatisfy(tokenCharacters.contains)
    }

    /// A method a person typed, trimmed and in capitals, or nil if it can't be sent.
    static func custom(from text: String) -> HTTPMethod? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        return isValid(trimmed) ? HTTPMethod(trimmed) : nil
    }
}

// MARK: - Rows

extension HTTPHeaderField {
    /// The rows that go out: switched on and with a name. The one place that says
    /// so, for sending, for copying as cURL and for what history records.
    static func sendable(_ fields: [HTTPHeaderField]) -> [HTTPHeaderField] {
        fields.filter { $0.isEnabled && !$0.name.isEmpty }
    }
}

// MARK: - Status

/// How a status code is grouped, for the colour and the words beside it. A 301 is
/// not a success and not a failure, and drawing it green said it was one.
enum HTTPStatusClass: Equatable {
    case informational, success, redirect, clientError, serverError, unknown

    init(code: Int) {
        switch code {
        case 100..<200: self = .informational
        case 200..<300: self = .success
        case 300..<400: self = .redirect
        case 400..<500: self = .clientError
        case 500..<600: self = .serverError
        default: self = .unknown
        }
    }

    /// For a tooltip and for VoiceOver.
    var summary: String {
        switch self {
        case .informational: return "Informational"
        case .success: return "Success"
        case .redirect: return "Redirect"
        case .clientError: return "Client error"
        case .serverError: return "Server error"
        case .unknown: return "Unrecognised status"
        }
    }
}

// MARK: - Addresses

enum HTTPAddress {
    /// `http://…` as `https://…` — the one fix there is for a plain-HTTP block.
    /// Nil for anything that does not start with `http://`: there is nothing to
    /// change, and an address with no scheme already goes out over https.
    static func upgradedToHTTPS(_ text: String) -> String? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        let scheme = "http://"
        guard trimmed.lowercased().hasPrefix(scheme) else { return nil }
        return "https://" + trimmed.dropFirst(scheme.count)
    }

    /// Where a response came from, when that is not where the request was aimed:
    /// a redirect was followed. Nil when it is the same place, however it is
    /// spelled — a bare host and the same host with a `/`, a different case in
    /// the host, or a port that is the scheme's own.
    static func redirectTarget(requested: String, final: String) -> String? {
        guard let asked = HTTPMessage.normalizedURL(from: requested), let reached = URL(string: final) else {
            return nil
        }
        return sameDestination(asked, reached) ? nil : final
    }

    private static func sameDestination(_ lhs: URL, _ rhs: URL) -> Bool {
        guard let a = URLComponents(url: lhs, resolvingAgainstBaseURL: false),
              let b = URLComponents(url: rhs, resolvingAgainstBaseURL: false) else { return lhs == rhs }
        func path(_ components: URLComponents) -> String { components.path.isEmpty ? "/" : components.path }
        func port(_ components: URLComponents) -> Int {
            components.port ?? (components.scheme?.lowercased() == "https" ? 443 : 80)
        }
        return a.scheme?.lowercased() == b.scheme?.lowercased()
            && a.host?.lowercased() == b.host?.lowercased()
            && port(a) == port(b)
            && path(a) == path(b)
            && a.query == b.query
    }

    /// `application/json` from `application/json; charset=utf-8`, in lower case;
    /// nil when there is none to show.
    static func mediaType(fromContentType header: String?) -> String? {
        guard let header else { return nil }
        let first = header.split(separator: ";", maxSplits: 1, omittingEmptySubsequences: false).first.map(String.init) ?? ""
        let type = first.trimmingCharacters(in: .whitespaces).lowercased()
        return type.isEmpty ? nil : type
    }
}
