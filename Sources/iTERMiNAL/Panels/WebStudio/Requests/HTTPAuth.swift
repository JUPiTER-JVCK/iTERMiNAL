import Foundation

/// The Authorization editor's whole state: which scheme, and the **names** of
/// the secret variables it reads. It never holds a credential.
///
/// A value lives in the Keychain under a collection's secret variable, together
/// with the hosts it may be sent to (`HTTPCollections`). This type points at such
/// a variable by name, and `prepare` turns that name into a header by way of the
/// same `HTTPTemplate.resolve` every request already goes through, so the
/// host restriction, the "masked" copy that history keeps and the refusal when a
/// value is missing are the existing ones.
///
/// The generated header is never a row in the builder: it is added to a copy of
/// the request when one is prepared, and removing authorization is setting the
/// scheme to `.none`. Rows the person wrote are neither read for removal nor
/// changed (a header of the same name is a conflict, and the request is refused).
///
/// Foundation only, so all of it is checked off a Mac.
struct HTTPAuth: Codable, Equatable {
    enum Kind: String, Codable, CaseIterable, Identifiable {
        case none, basic, bearer, apiKey

        var id: String { rawValue }

        var title: String {
            switch self {
            case .none: return "No Auth"
            case .basic: return "Basic"
            case .bearer: return "Bearer Token"
            case .apiKey: return "API Key (header)"
            }
        }
    }

    var kind: Kind
    /// Basic: the variable holding the user name. Names only, in every field.
    var username: String
    /// Basic: the password's variable. Bearer: the token's. API key: the key's.
    var secret: String
    /// API key: the header it is sent in.
    var headerName: String

    static let defaultKeyHeader = "X-API-Key"

    init(kind: Kind = .none, username: String = "", secret: String = "", headerName: String = HTTPAuth.defaultKeyHeader) {
        self.kind = kind
        self.username = username
        self.secret = secret
        self.headerName = headerName
    }

    private enum CodingKeys: String, CodingKey { case kind, username, secret, headerName }

    /// By hand so a field added later does not make a saved draft unreadable.
    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        kind = (try? container.decodeIfPresent(Kind.self, forKey: .kind)) ?? .none
        username = try container.decodeIfPresent(String.self, forKey: .username) ?? ""
        secret = try container.decodeIfPresent(String.self, forKey: .secret) ?? ""
        headerName = try container.decodeIfPresent(String.self, forKey: .headerName) ?? Self.defaultKeyHeader
    }

    var isActive: Bool { kind != .none }

    // MARK: Names

    /// A variable *name*: letters, digits, `_` and `-`, starting with a letter or
    /// `_`, at most 64 long, and no dot (`{{request.response…}}` is a chain
    /// reference, not an environment name). A pasted token has the same alphabet;
    /// only a shape `SecretRedactor` knows is refused on that ground, so the
    /// real protection is that the editor offers a picker and never a text field.
    static func isVariableName(_ text: String) -> Bool {
        guard !text.isEmpty, text.utf8.count <= 64, let first = text.unicodeScalars.first,
              first == "_" || (first.isASCII && CharacterSet.letters.contains(first)) else { return false }
        let allowed = CharacterSet(charactersIn: "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789_-")
        guard text.unicodeScalars.allSatisfy({ allowed.contains($0) }) else { return false }
        return SecretRedactor.redact(text) == text
    }

    /// An HTTP field name (an RFC 9110 token), and not one this editor must not set.
    static func isHeaderName(_ text: String) -> Bool {
        let trimmed = text.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty, trimmed.utf8.count <= 64 else { return false }
        let token = CharacterSet(charactersIn: "!#$%&'*+-.^_`|~0123456789abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ")
        guard trimmed.unicodeScalars.allSatisfy({ token.contains($0) }) else { return false }
        return !["host", "content-length", "cookie", "set-cookie", "proxy-authorization", "authorization"]
            .contains(trimmed.lowercased())
    }

    /// The same value with every field that is not a clean name cleared, and
    /// whether anything was. Used for anything read back from disk.
    /// `changed` is true only when a variable name was cleared (something that might
    /// have been a credential); an unusable header name is reset quietly.
    func sanitized() -> (auth: HTTPAuth, changed: Bool) {
        var copy = self
        if !username.isEmpty, !Self.isVariableName(username) { copy.username = "" }
        if !secret.isEmpty, !Self.isVariableName(secret) { copy.secret = "" }
        let changed = copy != self
        if !Self.isHeaderName(headerName) { copy.headerName = Self.defaultKeyHeader }
        return (copy, changed)
    }

    /// What is missing before a request can carry this, or nil when it is whole.
    var incompleteReason: String? {
        switch kind {
        case .none: return nil
        case .basic:
            if !Self.isVariableName(username) { return "Choose the variable that holds the user name." }
            if !Self.isVariableName(secret) { return "Choose the secret variable that holds the password." }
        case .bearer:
            if !Self.isVariableName(secret) { return "Choose the secret variable that holds the token." }
        case .apiKey:
            if !Self.isHeaderName(headerName) { return "Give the header a valid name other than Authorization or Cookie." }
            if !Self.isVariableName(secret) { return "Choose the secret variable that holds the key." }
        }
        return nil
    }

    /// The header this scheme generates.
    var generatedHeaderName: String? {
        switch kind {
        case .none: return nil
        case .basic, .bearer: return "Authorization"
        case .apiKey: return headerName.trimmingCharacters(in: .whitespaces)
        }
    }

    /// The generated header as written, with `{{name}}` where the value goes.
    /// Safe to copy, save or show: it holds no value.
    var templateRow: (name: String, value: String)? {
        guard let name = generatedHeaderName, incompleteReason == nil else { return nil }
        switch kind {
        case .none: return nil
        case .basic: return (name, "Basic {{\(username)}}:{{\(secret)}}")
        case .bearer: return (name, "Bearer {{\(secret)}}")
        case .apiKey: return (name, "{{\(secret)}}")
        }
    }

    /// A row for a `.http` file. Basic has none: that file has no way to write
    /// the base64 of two variables, so Basic is generated only when sending.
    var fileRow: (name: String, value: String)? {
        kind == .basic ? nil : templateRow
    }

    /// One line for the screen and for VoiceOver. Never a value.
    var summary: String {
        switch kind {
        case .none: return "No authorization is added to this request."
        case .basic: return "Basic: user {{\(username)}}, password {{\(secret)}}"
        case .bearer: return "Bearer token {{\(secret)}} in Authorization"
        case .apiKey: return "Key {{\(secret)}} in the \(headerName) header"
        }
    }

    // MARK: Conflicts

    /// A user-authored part of the request that already does what this scheme
    /// would do.
    enum Conflict: Equatable, CustomStringConvertible {
        case header(String)
        case addressCredentials

        var description: String {
            switch self {
            case .header(let name): return "an enabled \(name) header row"
            case .addressCredentials: return "a user name and password in the address"
            }
        }
    }

    /// Enabled rows of the same name (compared without case; a switched-off row is
    /// not sent, so it is not one), and for Basic or Bearer a `user:password@` in
    /// the address, which the system would send as Basic.
    func conflicts(headers: [HTTPHeaderField], url: String) -> [Conflict] {
        guard let name = generatedHeaderName else { return [] }
        var found: [Conflict] = headers
            .filter { $0.isEnabled && $0.name.trimmingCharacters(in: .whitespaces).lowercased() == name.lowercased() }
            .map { .header($0.name.trimmingCharacters(in: .whitespaces)) }
        if kind == .basic || kind == .bearer, Self.addressCarriesCredentials(url) { found.append(.addressCredentials) }
        return found
    }

    static func addressCarriesCredentials(_ url: String) -> Bool {
        guard let parsed = HTTPMessage.normalizedURL(from: url) else { return false }
        return parsed.user != nil || parsed.password != nil
    }

    // MARK: Preparing a request

    struct Failure: Error, Equatable {
        var message: String
    }

    struct Prepared: Equatable {
        /// What goes out, and the copy that may be kept (secrets as `{{name}}`).
        var resolved: HTTPTemplate.ResolvedRequest
        /// Hosts every secret in this request may go to. A redirect to any other
        /// host is not followed.
        var redirectHosts: Set<String>
    }

    /// The request with this authorization added: filled in, host-checked and
    /// masked by `HTTPTemplate.resolve`, or refused with the reason.
    func prepare(_ raw: HTTPRequestSpec, context: HTTPTemplate.Context) -> Result<Prepared, Failure> {
        guard isActive else { return .failure(Failure(message: "No authorization is set.")) }
        if let reason = incompleteReason { return .failure(Failure(message: reason)) }
        if let conflict = conflicts(headers: raw.headers, url: raw.url).first {
            return .failure(Failure(message: Self.conflictMessage(conflict, kind: kind)))
        }
        guard let name = generatedHeaderName else { return .failure(Failure(message: "No authorization is set.")) }

        let rowID = UUID()
        let userID = UUID()
        let passwordID = UUID()
        var augmented = raw
        switch kind {
        case .none: return .failure(Failure(message: "No authorization is set."))
        case .basic:
            // Two throwaway rows, so the user name and the password are each filled in
            // (and the password host-checked) on their own, then joined below.
            augmented.headers.append(HTTPHeaderField(id: userID, name: "X-Auth-User", value: "{{\(username)}}"))
            augmented.headers.append(HTTPHeaderField(id: passwordID, name: "X-Auth-Password", value: "{{\(secret)}}"))
        case .bearer:
            augmented.headers.append(HTTPHeaderField(id: rowID, name: name, value: "Bearer {{\(secret)}}"))
        case .apiKey:
            augmented.headers.append(HTTPHeaderField(id: rowID, name: name, value: "{{\(secret)}}"))
        }

        var resolved: HTTPTemplate.ResolvedRequest
        switch HTTPTemplate.resolve(augmented, context) {
        case .failure(let list):
            return .failure(Failure(message: list.problems.map(\.description).joined(separator: " ")))
        case .success(let value):
            resolved = value
        }

        // The variable must be a secret *here*. A plain variable has no host
        // list, so naming one would send its value anywhere.
        guard resolved.secrets.contains(where: { $0.name == secret }) else {
            return .failure(Failure(message: "{{\(secret)}} isn't a secret variable in this environment, so it can't be used for authorization. Make it a secret and give it its hosts."))
        }

        if kind == .basic {
            guard let user = resolved.spec.headers.first(where: { $0.id == userID })?.value,
                  let password = resolved.spec.headers.first(where: { $0.id == passwordID })?.value,
                  let maskedUser = resolved.masked.headers.first(where: { $0.id == userID })?.value,
                  let maskedPassword = resolved.masked.headers.first(where: { $0.id == passwordID })?.value else {
                return .failure(Failure(message: "Basic authorization couldn't be built."))
            }
            // RFC 7617: a user name has no colon, or the password would be read as part of it.
            guard !user.isEmpty, !user.contains(":") else {
                return .failure(Failure(message: "{{\(username)}} must be a user name with no colon in it."))
            }
            let drop: (HTTPHeaderField) -> Bool = { $0.id == userID || $0.id == passwordID }
            resolved.spec.headers.removeAll(where: drop)
            resolved.masked.headers.removeAll(where: drop)
            resolved.spec.headers.append(HTTPHeaderField(
                id: rowID, name: name, value: "Basic " + Data((user + ":" + password).utf8).base64EncodedString()))
            resolved.masked.headers.append(HTTPHeaderField(
                id: rowID, name: name, value: "Basic \(maskedUser):\(maskedPassword)"))
        }

        // Again after filling in: a row named `{{h}}` can come out as the same header.
        let lowered = name.lowercased()
        if resolved.spec.headers.contains(where: {
            $0.id != rowID && $0.isEnabled && $0.name.trimmingCharacters(in: .whitespaces).lowercased() == lowered
        }) {
            return .failure(Failure(message: Self.conflictMessage(.header(name), kind: kind)))
        }
        if kind == .basic || kind == .bearer, Self.addressCarriesCredentials(resolved.spec.url) {
            return .failure(Failure(message: Self.conflictMessage(.addressCredentials, kind: kind)))
        }

        var hosts: Set<String>?
        for secret in resolved.secrets {
            let own = Set(secret.hosts.map { $0.lowercased() })
            hosts = hosts.map { $0.intersection(own) } ?? own
        }
        return .success(Prepared(resolved: resolved, redirectHosts: hosts ?? []))
    }

    /// The request with the generated header written as `{{names}}`, for "as
    /// written" copies. Refused when the request already has such a header.
    func asWritten(_ raw: HTTPRequestSpec) -> Result<HTTPRequestSpec, Failure> {
        guard isActive else { return .success(raw) }
        if let reason = incompleteReason { return .failure(Failure(message: reason)) }
        if let conflict = conflicts(headers: raw.headers, url: raw.url).first {
            return .failure(Failure(message: Self.conflictMessage(conflict, kind: kind)))
        }
        guard let row = templateRow else { return .success(raw) }
        var copy = raw
        copy.headers.append(HTTPHeaderField(name: row.name, value: row.value))
        return .success(copy)
    }

    static func conflictMessage(_ conflict: Conflict, kind: Kind) -> String {
        "Not sent. This request already has \(conflict), and \(kind.title) authorization would add a second one. "
            + "Remove it, or choose No Auth."
    }

    // MARK: Redirects

    /// Whether a redirect may be followed by a request that carries `hosts`'
    /// secrets: only to a host every one of them may go to, and, when the request's
    /// own address is known, on the same scheme and port (another port of a host is
    /// another service, and a custom key header would be forwarded to it).
    static func redirectAllowed(to target: URL, hosts: Set<String>, from origin: URL? = nil) -> Bool {
        guard let host = target.host?.lowercased(), hosts.contains(host) else { return false }
        guard let origin else { return true }
        func port(_ url: URL) -> Int { url.port ?? (url.scheme?.lowercased() == "https" ? 443 : 80) }
        return target.scheme?.lowercased() == origin.scheme?.lowercased() && port(target) == port(origin)
    }
}
