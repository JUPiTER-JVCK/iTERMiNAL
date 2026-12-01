import Foundation

/// Filling in a request's `{{variables}}`, and knowing afterwards which parts of
/// what was sent came from secrets.
///
/// A name is looked up in this order:
/// 1. **A request chain** — `{{login.response.body.$.token}}` or
///    `{{login.response.headers.X-Token}}`: the latest response of a named
///    request in the same file, held in memory only.
/// 2. **The chosen environment** (`http-client.env.json`, secrets from the
///    Keychain).
/// 3. **The file's own variables** (`@name = value`), which may use others.
/// 4. **Built-ins:** `{{$uuid}}` (or `$guid`), `{{$timestamp}}`,
///    `{{$isoTimestamp}}`, `{{$randomInt}}` / `{{$randomInt min max}}`.
///
/// `{{$processEnv …}}` and `{{$dotenv …}}` are refused: a file from a repository
/// would otherwise read this Mac's environment and send it anywhere.
///
/// A name with no value is a problem, never sent as literal braces. And a secret
/// is sent only to its own hosts: a request that would carry one anywhere else is
/// refused before it goes, since a changed address in a pulled `.http` file must
/// not be enough to take a token somewhere new.
///
/// Foundation only, so all of it is checked off a Mac.
enum HTTPTemplate {
    /// A value from the environment.
    struct Value: Equatable {
        var text: String
        /// Set for a secret: the hosts it may be sent to.
        var secretHosts: [String]?

        init(_ text: String, secretHosts: [String]? = nil) {
            self.text = text
            self.secretHosts = secretHosts
        }
    }

    /// The latest response of a named request, for chaining.
    struct StoredResponse: Equatable {
        var host: String
        var headers: [HTTPHeaderField]
        var body: Data
    }

    struct Context {
        var environment: [String: Value] = [:]
        var fileVariables: [String: String] = [:]
        var responses: [String: StoredResponse] = [:]
        var now = Date()
        var uuid: () -> String = { UUID().uuidString.lowercased() }
        var randomInt: (Range<Int>) -> Int = { Int.random(in: $0) }
    }

    /// A run of resolved text: as written, or from a variable — and if that
    /// variable is a secret, which one and where it may go.
    struct Segment: Equatable {
        var text: String
        var secret: Secret?
    }

    struct Secret: Equatable, Hashable {
        /// The variable, as written between the braces.
        var name: String
        var hosts: [String]
    }

    enum Problem: Equatable, CustomStringConvertible {
        case unresolved(String)
        case refused(String, reason: String)
        case loop(String)
        case chain(String, reason: String)
        case secretHost(name: String, host: String?, allowed: [String])

        var description: String {
            switch self {
            case .unresolved(let name):
                return "{{\(name)}} has no value here."
            case .refused(let name, let reason):
                return "{{\(name)}} is not filled in: \(reason)"
            case .loop(let name):
                return "{{\(name)}} uses itself."
            case .chain(let name, let reason):
                return "{{\(name)}}: \(reason)"
            case .secretHost(let name, let host, let allowed):
                let to = allowed.isEmpty ? "no host yet — add one in the environment" : allowed.joined(separator: ", ")
                return "{{\(name)}} is a secret sent only to \(to), and this request goes to \(host ?? "an address with no host")."
            }
        }
    }

    struct Resolved: Equatable {
        var segments: [Segment]

        /// What is sent.
        var text: String { segments.map(\.text).joined() }

        /// What may be kept: every run that came from a secret written back as
        /// its `{{name}}`, so history and drafts hold the template, not the value.
        var masked: String {
            segments.map { segment in segment.secret.map { "{{\($0.name)}}" } ?? segment.text }.joined()
        }

        var secrets: Set<Secret> { Set(segments.compactMap(\.secret)) }
    }

    /// How deep file variables may refer to one another.
    static let maxDepth = 8

    // MARK: Text

    /// The names between braces in `text`, in order, trimmed.
    static func names(in text: String) -> [String] {
        pieces(of: text).compactMap { if case .name(let n) = $0 { return n } else { return nil } }
    }

    private enum Piece { case literal(String), name(String) }

    private static func pieces(of text: String) -> [Piece] {
        var out: [Piece] = []
        var rest = Substring(text)
        while let open = rest.range(of: "{{") {
            guard let close = rest[open.upperBound...].range(of: "}}") else { break }
            if open.lowerBound > rest.startIndex { out.append(.literal(String(rest[..<open.lowerBound]))) }
            out.append(.name(rest[open.upperBound..<close.lowerBound].trimmingCharacters(in: .whitespaces)))
            rest = rest[close.upperBound...]
        }
        if !rest.isEmpty { out.append(.literal(String(rest))) }
        return out
    }

    /// `text` with its variables filled in, or every problem found.
    static func resolve(_ text: String, _ context: Context) -> Result<Resolved, ProblemList> {
        var problems: [Problem] = []
        let segments = resolve(text, context, depth: 0, using: [], problems: &problems)
        return problems.isEmpty ? .success(Resolved(segments: merge(segments))) : .failure(ProblemList(problems))
    }

    /// Problems, deduplicated, in the order found.
    struct ProblemList: Error, Equatable {
        var problems: [Problem]
        init(_ problems: [Problem]) {
            var seen: [Problem] = []
            for problem in problems where !seen.contains(problem) { seen.append(problem) }
            self.problems = seen
        }
    }

    private static func resolve(
        _ text: String,
        _ context: Context,
        depth: Int,
        using chain: [String],
        problems: inout [Problem]
    ) -> [Segment] {
        var out: [Segment] = []
        for piece in pieces(of: text) {
            switch piece {
            case .literal(let literal):
                out.append(Segment(text: literal))
            case .name(let name):
                out += value(of: name, context, depth: depth, using: chain, problems: &problems)
            }
        }
        return out
    }

    private static func value(
        of name: String,
        _ context: Context,
        depth: Int,
        using chain: [String],
        problems: inout [Problem]
    ) -> [Segment] {
        if name.hasPrefix("$") { return builtIn(name, context, problems: &problems) }
        if let chained = chainedValue(name, context, problems: &problems) { return chained }
        if let value = context.environment[name] {
            let secret = value.secretHosts.map { Secret(name: name, hosts: $0) }
            return [Segment(text: value.text, secret: secret)]
        }
        if let value = context.fileVariables[name] {
            if chain.contains(name) || depth >= maxDepth {
                problems.append(.loop(name))
                return []
            }
            return resolve(value, context, depth: depth + 1, using: chain + [name], problems: &problems)
        }
        problems.append(.unresolved(name))
        return []
    }

    private static func builtIn(_ name: String, _ context: Context, problems: inout [Problem]) -> [Segment] {
        let words = name.split(separator: " ", omittingEmptySubsequences: true).map(String.init)
        switch words.first ?? "" {
        case "$uuid", "$guid", "$random.uuid":
            return [Segment(text: context.uuid())]
        case "$timestamp":
            return [Segment(text: String(Int(context.now.timeIntervalSince1970)))]
        case "$isoTimestamp":
            let formatter = ISO8601DateFormatter()
            formatter.timeZone = TimeZone(identifier: "UTC")
            return [Segment(text: formatter.string(from: context.now))]
        case "$randomInt":
            // JetBrains' takes no arguments (0 to 1000); REST Client's takes a
            // minimum and a maximum that is not reached.
            if words.count == 1 { return [Segment(text: String(context.randomInt(0..<1001)))] }
            guard words.count == 3, let low = Int(words[1]), let high = Int(words[2]), low < high else {
                problems.append(.refused(name, reason: "$randomInt takes a minimum and a larger maximum."))
                return []
            }
            return [Segment(text: String(context.randomInt(low..<high)))]
        case "$processEnv", "$dotenv":
            problems.append(.refused(name, reason: "reading this Mac's environment or .env files is not allowed, so a file from somewhere else cannot send them."))
            return []
        default:
            problems.append(.unresolved(name))
            return []
        }
    }

    // MARK: Chains

    /// `name.response.body.<path>` or `name.response.headers.<Header>`, when
    /// `name` is a request this file has a response for. Nil when the name is not
    /// a chain at all, so it is looked up as a variable.
    private static func chainedValue(_ name: String, _ context: Context, problems: inout [Problem]) -> [Segment]? {
        let parts = name.split(separator: ".", maxSplits: 3, omittingEmptySubsequences: false).map(String.init)
        guard parts.count == 4, parts[1] == "response", parts[2] == "body" || parts[2] == "headers" else { return nil }
        guard let response = context.responses[parts[0]] else {
            problems.append(.chain(name, reason: "send “\(parts[0])” first: its response is what this reads."))
            return []
        }
        let selector = parts[3]
        if parts[2] == "headers" {
            guard let header = response.headers.first(where: { $0.name.caseInsensitiveCompare(selector) == .orderedSame }) else {
                problems.append(.chain(name, reason: "“\(parts[0])” had no \(selector) header."))
                return []
            }
            return [chainSegment(name, header.value, response: response, credential: HTTPRedaction.redactedHeaderValue(name: header.name, value: header.value) != header.value)]
        }
        if selector == "*" {
            let text = String(decoding: response.body, as: UTF8.self)
            return [chainSegment(name, text, response: response, credential: SecretRedactor.redact(text) != text)]
        }
        guard selector.hasPrefix("$") else {
            problems.append(.chain(name, reason: "a body is read with a JSONPath starting with $, or * for all of it."))
            return []
        }
        guard let root = try? JSONValue.parseDocument(response.body) else {
            problems.append(.chain(name, reason: "“\(parts[0])” did not answer with JSON."))
            return []
        }
        guard let path = try? JSONPath.parse(selector) else {
            problems.append(.chain(name, reason: "that is not a JSONPath this app reads."))
            return []
        }
        guard let match = path.evaluate(root, limit: 1).first else {
            problems.append(.chain(name, reason: "nothing in “\(parts[0])”'s response is at \(selector)."))
            return []
        }
        let text = match.value.cellText
        return [chainSegment(name, text, response: response, credential: SecretRedactor.redact(text) != text)]
    }

    /// A value read from a response. One that looks like a credential is treated
    /// as a secret that may go back only to the host it came from.
    private static func chainSegment(_ name: String, _ text: String, response: StoredResponse, credential: Bool) -> Segment {
        Segment(text: text, secret: credential ? Secret(name: name, hosts: [response.host]) : nil)
    }

    private static func merge(_ segments: [Segment]) -> [Segment] {
        var out: [Segment] = []
        for segment in segments where !segment.text.isEmpty {
            if let last = out.last, last.secret == nil, segment.secret == nil {
                out[out.count - 1].text += segment.text
            } else {
                out.append(segment)
            }
        }
        return out
    }

    // MARK: Requests

    /// A request with its variables filled in: what to send, and what may be kept.
    struct ResolvedRequest: Equatable {
        /// What goes out.
        var spec: HTTPRequestSpec
        /// The same request with each secret written back as `{{name}}`: for
        /// history, drafts and the "as written" copy.
        var masked: HTTPRequestSpec
        var secrets: Set<Secret>
    }

    /// Fills in the address, every header and the body, and refuses the request
    /// when anything has no value or a secret would go to a host not its own.
    static func resolve(_ spec: HTTPRequestSpec, _ context: Context) -> Result<ResolvedRequest, ProblemList> {
        var problems: [Problem] = []
        func fill(_ text: String) -> Resolved {
            var found: [Problem] = []
            let segments = resolve(text, context, depth: 0, using: [], problems: &found)
            problems += found
            return Resolved(segments: merge(segments))
        }
        let url = fill(spec.url)
        var headers: [HTTPHeaderField] = []
        var maskedHeaders: [HTTPHeaderField] = []
        var secrets = url.secrets
        for field in spec.headers {
            let name = fill(field.name)
            let value = fill(field.value)
            secrets.formUnion(name.secrets)
            secrets.formUnion(value.secrets)
            headers.append(HTTPHeaderField(id: field.id, name: name.text, value: value.text, isEnabled: field.isEnabled))
            maskedHeaders.append(HTTPHeaderField(id: field.id, name: name.masked, value: value.masked, isEnabled: field.isEnabled))
        }
        let body = spec.body.map(fill)
        if let body { secrets.formUnion(body.secrets) }

        if problems.isEmpty, !secrets.isEmpty {
            let host = URLComponents(string: url.text)?.host?.lowercased()
            for secret in secrets.sorted(by: { $0.name < $1.name }) {
                let allowed = secret.hosts.map { $0.lowercased() }
                if host == nil || !allowed.contains(host!) {
                    problems.append(.secretHost(name: secret.name, host: host, allowed: secret.hosts))
                }
            }
        }
        guard problems.isEmpty else { return .failure(ProblemList(problems)) }
        return .success(ResolvedRequest(
            spec: HTTPRequestSpec(method: spec.method, url: url.text, headers: headers, body: body?.text),
            masked: HTTPRequestSpec(method: spec.method, url: url.masked, headers: maskedHeaders, body: body?.masked),
            secrets: secrets
        ))
    }

    /// Whether the text has any `{{…}}` in it, so a request without variables is
    /// sent exactly as before.
    static func hasVariables(_ spec: HTTPRequestSpec) -> Bool {
        ([spec.url, spec.body ?? ""] + spec.headers.flatMap { [$0.name, $0.value] })
            .contains { !names(in: $0).isEmpty }
    }
}
