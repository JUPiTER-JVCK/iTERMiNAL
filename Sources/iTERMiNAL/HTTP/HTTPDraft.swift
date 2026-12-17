import Foundation

/// The request being built in a pane, kept so a relaunch does not lose it.
///
/// It is written beside the pane's history and held to the same rule: nothing
/// that looks like a credential reaches the disk. A header whose value
/// `HTTPRedaction` would mask comes back as a row with no value, switched off —
/// so the name is there to fill in, and nothing is sent in its place — and a body
/// has its secrets masked the way history does. A person is told when anything
/// was left out, because a draft that quietly differs from what was typed would
/// be sent as if it did not.
struct HTTPDraft: Codable, Equatable {
    var method: String
    /// Only an address that has nothing in it to hide; the pane's own saved
    /// layout carries the address otherwise.
    var url: String?
    var headers: [HTTPHeaderField]
    var body: String
    /// Something was not kept: a value that looked like a secret, or a body too
    /// big to keep. Shown to the person after a restore.
    var leftOut: Bool
    /// Which secret variables authorization reads: names, never values. Absent in
    /// a draft written before authorization existed, and when there is none.
    var auth: HTTPAuth?

    init(method: String = "GET", url: String? = nil, headers: [HTTPHeaderField] = [], body: String = "",
         leftOut: Bool = false, auth: HTTPAuth? = nil) {
        self.auth = auth
        self.method = method
        self.url = url
        self.headers = headers
        self.body = body
        self.leftOut = leftOut
    }

    private enum CodingKeys: String, CodingKey {
        case method, url, headers, body, leftOut, auth
    }

    /// By hand so a field added later does not make every saved draft unreadable.
    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        method = try container.decodeIfPresent(String.self, forKey: .method) ?? "GET"
        url = try container.decodeIfPresent(String.self, forKey: .url)
        headers = try container.decodeIfPresent([HTTPHeaderField].self, forKey: .headers) ?? []
        body = try container.decodeIfPresent(String.self, forKey: .body) ?? ""
        leftOut = try container.decodeIfPresent(Bool.self, forKey: .leftOut) ?? false
        auth = try? container.decodeIfPresent(HTTPAuth.self, forKey: .auth)
    }

    /// Nothing to keep: the builder as a new pane has it.
    var isBlank: Bool {
        method == "GET" && (url ?? "").isEmpty && body.isEmpty && !(auth?.isActive ?? false)
            && headers.allSatisfy { $0.name.isEmpty && $0.value.isEmpty }
    }
}

enum HTTPDraftStore {
    /// A body bigger than this is not kept. A draft is typed by hand, and a megabyte
    /// is far past anything typed; a pasted file is not what this is for.
    static let maxBodyBytes = 1_000_000

    /// A `var` for the checks, which point it at a folder of their own.
    static var rootDirectory: URL = {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        return base
            .appendingPathComponent("iTERMiNAL", isDirectory: true)
            .appendingPathComponent("HTTPDrafts", isDirectory: true)
    }()

    private static func file(for scope: UUID) -> URL {
        rootDirectory.appendingPathComponent(scope.uuidString + ".json")
    }

    /// What may be written for a request: the same, with whatever looks like a
    /// credential left out and `leftOut` set if anything was.
    static func prepared(method: HTTPMethod, url: String, headers: [HTTPHeaderField], body: String,
                         auth: HTTPAuth = HTTPAuth()) -> HTTPDraft {
        var leftOut = false
        // Names only, and only clean ones: a field that is not a variable name (a
        // pasted token, say) is cleared, as a credential-looking header is.
        let safeAuth = auth.sanitized()
        if safeAuth.changed { leftOut = true }
        let safeHeaders = headers.map { field -> HTTPHeaderField in
            guard !field.value.isEmpty,
                  HTTPRedaction.redactedHeaderValue(name: field.name, value: field.value) != field.value else { return field }
            leftOut = true
            return HTTPHeaderField(id: field.id, name: field.name, value: "", isEnabled: false)
        }

        var safeBody = SecretRedactor.redact(body)
        if safeBody != body { leftOut = true }
        if safeBody.utf8.count > maxBodyBytes {
            safeBody = ""
            leftOut = true
        }

        let safeURL = !url.isEmpty && HTTPRedaction.redactedURL(url) == url ? url : nil
        return HTTPDraft(method: method.rawValue, url: safeURL, headers: safeHeaders, body: safeBody, leftOut: leftOut,
                         auth: safeAuth.auth.isActive ? safeAuth.auth : nil)
    }

    /// Writes `draft` for `scope`, or removes the file when there is nothing in it.
    static func save(_ draft: HTTPDraft, scope: UUID) {
        let url = file(for: scope)
        guard !draft.isBlank else {
            try? FileManager.default.removeItem(at: url)
            return
        }
        guard let data = try? JSONEncoder().encode(draft) else { return }
        try? FileManager.default.createDirectory(at: rootDirectory, withIntermediateDirectories: true)
        try? data.write(to: url, options: [.atomic])
        try? FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: url.path)
    }

    static func load(scope: UUID) -> HTTPDraft? {
        guard let data = try? Data(contentsOf: file(for: scope)) else { return nil }
        return try? JSONDecoder().decode(HTTPDraft.self, from: data)
    }

    /// Removes the draft of every pane that isn't in `ids`, as history's own
    /// clean-up does: a closed pane's draft is unreachable, and keeping it would
    /// only be keeping a record on disk for no one.
    static func pruneAll(keeping ids: Set<UUID>) {
        let items = (try? FileManager.default.contentsOfDirectory(at: rootDirectory, includingPropertiesForKeys: nil)) ?? []
        for item in items {
            let name = item.deletingPathExtension().lastPathComponent
            guard let id = UUID(uuidString: name), ids.contains(id) else {
                try? FileManager.default.removeItem(at: item)
                continue
            }
        }
    }
}
