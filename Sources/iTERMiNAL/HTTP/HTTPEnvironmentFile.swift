import Foundation

/// A collection's environments: `http-client.env.json` in its folder, the file
/// JetBrains' HTTP Client reads, so one file serves both.
///
/// ```json
/// { "$shared": { "version": "v1" },
///   "dev":     { "baseUrl": "http://localhost:8080", "token": "" },
///   "prod":    { "baseUrl": "https://api.example.com", "token": "" } }
/// ```
///
/// `$shared` is under every environment. **Secret values are never written
/// here.** A secret keeps its name in the file with an empty value — so the file
/// stays valid for JetBrains and a teammate sees what to fill in — and its value
/// in the Keychain. Which names are secret is recorded by the app, beside the
/// collection, not in the file.
///
/// `http-client.private.env.json`, JetBrains' file for secrets in plain text, is
/// read when it is there, because it is the person's own; it is never written.
///
/// Kept as the JSON tree it was read as, so writing one value back changes that
/// value and leaves the order and everything else in the file as it was.
///
/// Foundation only, so it is checked off a Mac.
struct HTTPEnvironmentFile: Equatable {
    static let fileName = "http-client.env.json"
    static let privateFileName = "http-client.private.env.json"
    static let sharedName = "$shared"
    /// A collection's environment file is typed by hand.
    static let maxBytes = 1_000_000

    private(set) var root: JSONValue

    init() {
        root = .object([])
    }

    /// Nil for a file that is not a JSON object of objects.
    init?(data: Data) {
        guard data.count <= Self.maxBytes, let value = try? JSONValue.parse(data), case .object(let members) = value,
              members.allSatisfy({ if case .object = $0.value { return true } else { return false } }) else { return nil }
        root = value
    }

    /// The environments, in the file's order, `$shared` left out.
    var names: [String] {
        guard case .object(let members) = root else { return [] }
        return members.map(\.key).filter { $0 != Self.sharedName }
    }

    /// One environment's own values, as text: a number or a flag as written.
    func own(_ environment: String) -> [(name: String, value: String)] {
        guard case .object(let members)? = root[environment] else { return [] }
        return members.map { ($0.key, $0.value.cellText) }
    }

    /// What a request in `environment` sees: `$shared`, then the environment's own.
    func values(for environment: String) -> [String: String] {
        var out: [String: String] = [:]
        for (name, value) in own(Self.sharedName) { out[name] = value }
        for (name, value) in own(environment) { out[name] = value }
        return out
    }

    /// The file with `name` set to `value` in `environment`, adding either when it
    /// is new. Every other member stays where it was.
    func setting(_ name: String, to value: String, in environment: String) -> HTTPEnvironmentFile {
        var copy = self
        guard case .object(var members) = root else { return self }
        let index = members.firstIndex { $0.key == environment }
        var inner: [JSONValue.Member] = []
        if let index, case .object(let existing) = members[index].value { inner = existing }
        if let at = inner.firstIndex(where: { $0.key == name }) {
            inner[at] = JSONValue.Member(key: name, value: .string(value))
        } else {
            inner.append(JSONValue.Member(key: name, value: .string(value)))
        }
        if let index {
            members[index] = JSONValue.Member(key: environment, value: .object(inner))
        } else {
            members.append(JSONValue.Member(key: environment, value: .object(inner)))
        }
        copy.root = .object(members)
        return copy
    }

    /// The file without `name` in `environment`.
    func removing(_ name: String, from environment: String) -> HTTPEnvironmentFile {
        var copy = self
        guard case .object(var members) = root, let index = members.firstIndex(where: { $0.key == environment }),
              case .object(let inner) = members[index].value else { return self }
        members[index] = JSONValue.Member(key: environment, value: .object(inner.filter { $0.key != name }))
        copy.root = .object(members)
        return copy
    }

    /// An empty environment called `name`, at the end.
    func adding(environment name: String) -> HTTPEnvironmentFile {
        guard !name.isEmpty, root[name] == nil, case .object(var members) = root else { return self }
        var copy = self
        members.append(JSONValue.Member(key: name, value: .object([])))
        copy.root = .object(members)
        return copy
    }

    /// The text to write: two spaces, in the order read, ending with a line break.
    var text: String {
        root.pretty(indent: 2) + "\n"
    }

    /// Whether `name` is a name an environment or a variable may have: what can
    /// be written between `{{` and `}}` and read back as one.
    static func isUsableName(_ name: String) -> Bool {
        !name.isEmpty && name.count <= 64 && !name.hasPrefix("$")
            && name.allSatisfy { $0.isLetter || $0.isNumber || $0 == "_" || $0 == "-" }
    }

    /// The Keychain account a secret's value is kept under.
    static func keychainAccount(collection: UUID, environment: String, name: String) -> String {
        "http.env.\(collection.uuidString).\(environment).\(name)"
    }
}
