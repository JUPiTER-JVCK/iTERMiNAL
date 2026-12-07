import Foundation

/// A Postman export read into what this client keeps: a collection (format
/// v2.0 or v2.1) becomes the text of one `.http` file, and an environment
/// becomes values for `http-client.env.json`.
///
/// It only reads text and returns text. Nothing here sends a request or writes
/// a file; the HTTP pane shows what will be written, and where, before it is.
///
/// What Postman does that this client does not is named, never dropped in
/// silence: scripts (this app runs none), multipart and file bodies, sign-in
/// schemes other than Bearer, Basic and API key, and Postman's random-data
/// variables. Each becomes a line in `notes`.
///
/// **Credentials are not written into the file.** A `.http` file lives in a
/// project folder and is often committed, so a bearer token, a Basic password
/// or an API key that the collection held as plain text is replaced by a
/// `{{variable}}` with a note saying which value to set, as a secret, in an
/// environment. A collection variable whose value looks like a credential is
/// left out for the same reason. One written as a `{{variable}}` in Postman is
/// kept as it is.
///
/// Every request is written, then read back with `HTTPFile`, and kept only if
/// it reads back as the same request: a body line that the `.http` format would
/// take for a separator or a response handler cannot corrupt the file.
///
/// Foundation only, so every rule here is checked off a Mac.
enum PostmanImport {
    /// Collections are exported whole; past this it is not one worth reading.
    static let maxBytes = 20_000_000

    enum Kind: Equatable {
        case collection
        case environment
    }

    struct Problem: Error, Equatable {
        let message: String
    }

    /// Whether `data` is a Postman collection or environment (or globals) export.
    static func kind(of data: Data) -> Kind? {
        guard data.count <= maxBytes, let root = try? JSONValue.parse(data), case .object = root else { return nil }
        if case .array? = root["item"], case .object? = root["info"] { return .collection }
        if case .array? = root["values"] {
            if case .string(let scope)? = root["_postman_variable_scope"], scope == "environment" || scope == "globals" { return .environment }
            if case .string? = root["name"] { return .environment }
        }
        return nil
    }

    // MARK: Collections

    struct Collection: Equatable {
        /// As Postman named it.
        var name: String
        /// The `.http` file to write.
        var text: String
        var requestCount: Int
        /// What was not carried over, or changed, worded for a person.
        var notes: [String]
    }

    /// The names `HTTPTemplate` fills in itself. Postman spells the same ones
    /// the same way; its other `{{$random…}}` names are not filled in here.
    static let builtInVariables: Set<String> = ["$uuid", "$guid", "$random.uuid", "$timestamp", "$isoTimestamp", "$randomInt"]

    static func collection(from data: Data) -> Result<Collection, Problem> {
        guard data.count <= maxBytes else {
            return .failure(Problem(message: "This file is over \(maxBytes / 1_000_000) MB, larger than a collection export is."))
        }
        let root: JSONValue
        do {
            root = try JSONValue.parse(data)
        } catch {
            return .failure(Problem(message: "This isn't valid JSON: \(error.localizedDescription)"))
        }
        if case .array? = root["requests"], case .array? = root["order"] {
            return .failure(Problem(message: "This is Postman's old v1 format. Export the collection again as Collection v2.1."))
        }
        guard case .array(let items)? = root["item"] else {
            return .failure(Problem(message: "This isn't a Postman collection: it has no list of requests."))
        }
        let name = text(root["info"]?["name"]).flatMap { $0.isEmpty ? nil : oneLine($0) } ?? "Postman collection"

        var writer = Writer()
        var lines = ["# Imported from the Postman collection “\(name)”."]
        if case .array(let variables)? = root["variable"] {
            var written = false
            for variable in variables {
                guard let key = text(variable["key"]), !key.isEmpty, variable["disabled"] != .bool(true) else { continue }
                let value = text(variable["value"]) ?? ""
                guard isFileVariableName(key), !value.contains(where: \.isNewline) else {
                    writer.leftOutVariables.append(key)
                    continue
                }
                if !isTemplateOnly(value), looksSecret(name: key, value: value) {
                    writer.secretVariables.append(key)
                    continue
                }
                if !written { lines.append(""); written = true }
                lines.append("@\(key) = \(value)")
            }
        }
        writer.countScripts(in: root)
        writer.walk(items, folder: [], auth: root["auth"], into: &lines)

        guard writer.requestCount > 0 else {
            if writer.skipped.isEmpty {
                return .failure(Problem(message: "There are no requests in this collection."))
            }
            return .failure(Problem(message: "None of its requests could be written as a .http file: " + writer.skipped.prefix(3).joined(separator: "; ") + "."))
        }
        let fileText = lines.joined(separator: "\n") + "\n"
        guard fileText.utf8.count <= HTTPFile.maxBytes else {
            return .failure(Problem(message: "As a .http file this would be \(fileText.utf8.count / 1_000_000) MB, and collections are read up to \(HTTPFile.maxBytes / 1_000_000) MB. Export one folder of it at a time."))
        }
        return .success(Collection(name: name, text: fileText, requestCount: writer.requestCount, notes: writer.notes(text: fileText)))
    }

    /// What is collected while the items are walked, and the notes made from it.
    private struct Writer {
        var requestCount = 0
        var scripts = 0
        var disabledHeaders = 0
        var formBodies = 0
        var fileBodies = 0
        var unsupportedAuth: [String: Int] = [:]
        /// `{{name}}` written in place of a credential: what to set it to, and
        /// whether the collection held the credential itself, as plain text.
        var placeholders: [String: (what: String, hadLiteral: Bool)] = [:]
        var leftOutVariables: [String] = []
        var secretVariables: [String] = []
        /// "“Name”: why", for requests not written.
        var skipped: [String] = []

        mutating func countScripts(in node: JSONValue) {
            guard case .array(let events)? = node["event"] else { return }
            for event in events {
                let exec = event["script"]?["exec"]
                let source: String
                switch exec {
                case .array(let parts)?: source = parts.compactMap { PostmanImport.text($0) }.joined()
                case .string(let text)?: source = text
                default: source = ""
                }
                if !source.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { scripts += 1 }
            }
        }

        mutating func walk(_ items: [JSONValue], folder: [String], auth inherited: JSONValue?, into lines: inout [String]) {
            for item in items {
                countScripts(in: item)
                let name = PostmanImport.text(item["name"]).map(PostmanImport.oneLine) ?? ""
                let auth = (item["auth"].flatMap { $0 == .null ? nil : $0 }).map { own -> JSONValue? in
                    PostmanImport.text(own["type"]) == "inherit" ? inherited : own
                } ?? inherited
                if case .array(let children)? = item["item"] {
                    walk(children, folder: folder + [name.isEmpty ? "Folder" : name], auth: auth, into: &lines)
                } else if let request = item["request"] {
                    let title = (folder + [name.isEmpty ? "Request" : name]).joined(separator: " / ")
                    write(request, title: title, auth: auth, into: &lines)
                }
            }
        }

        mutating func write(_ request: JSONValue, title: String, auth inheritedAuth: JSONValue?, into lines: inout [String]) {
            // A request may be written as its address alone.
            var method = "GET"
            var url = PostmanImport.text(request) ?? ""
            var headers: [HTTPFile.Request.Header] = []
            var body: String?
            var auth = inheritedAuth
            if case .object = request {
                method = (PostmanImport.text(request["method"]) ?? "GET").uppercased()
                url = PostmanImport.url(request["url"])
                headers = readHeaders(request["header"])
                body = readBody(request["body"], headers: &headers)
                if let own = request["auth"], own != .null {
                    auth = PostmanImport.text(own["type"]) == "inherit" ? inheritedAuth : own
                }
            }
            url = url.trimmingCharacters(in: .whitespaces)
            guard !url.isEmpty else {
                skipped.append("“\(title)”: it has no address")
                return
            }
            guard HTTPMethod.isValid(method), method.allSatisfy(\.isLetter) else {
                skipped.append("“\(title)”: its method, \(method), can't be written in a .http file")
                return
            }
            applyAuth(auth, headers: &headers, url: &url)

            var block = ["### \(title)", "\(method) \(url)"]
            block += headers.map { "\($0.name): \($0.value)" }
            if let body, !body.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                block.append("")
                block += PostmanImport.normalizedBody(body).components(separatedBy: "\n")
            }

            // Read back, and kept only if it is the same request.
            let check = HTTPFile(text: block.joined(separator: "\n") + "\n")
            let expectedBody = body.map(PostmanImport.normalizedBody).flatMap { $0.isEmpty ? nil : $0 }
            guard check.requests.count == 1, let read = check.requests.first,
                  read.name == title, read.method == method, read.url == url, read.headers == headers,
                  read.body == expectedBody, read.bodyFile == nil else {
                skipped.append("“\(title)”: its address or body has a line the .http format would read as something else")
                return
            }
            lines.append("")
            lines += block
            requestCount += 1
        }

        mutating func readHeaders(_ node: JSONValue?) -> [HTTPFile.Request.Header] {
            var out: [HTTPFile.Request.Header] = []
            func add(_ name: String, _ value: String) {
                let name = name.trimmingCharacters(in: .whitespaces)
                let value = value.trimmingCharacters(in: .whitespaces)
                guard !name.isEmpty, !name.contains(":"), !name.contains(where: \.isNewline), !value.contains(where: \.isNewline) else { return }
                out.append(HTTPFile.Request.Header(name: name, value: value))
            }
            switch node {
            case .array(let rows)?:
                for row in rows {
                    if row["disabled"] == .bool(true) { disabledHeaders += 1; continue }
                    add(PostmanImport.text(row["key"]) ?? "", PostmanImport.text(row["value"]) ?? "")
                }
            case .string(let text)?:
                // v2.1 allows the headers as one block of `Name: value` lines.
                for line in text.components(separatedBy: .newlines) {
                    guard let colon = line.firstIndex(of: ":") else { continue }
                    add(String(line[..<colon]), String(line[line.index(after: colon)...]))
                }
            default:
                break
            }
            return out
        }

        mutating func readBody(_ node: JSONValue?, headers: inout [HTTPFile.Request.Header]) -> String? {
            guard let node, node != .null, node["disabled"] != .bool(true) else { return nil }
            func contentType(_ value: String) {
                if !headers.contains(where: { $0.name.lowercased() == "content-type" }) {
                    headers.append(HTTPFile.Request.Header(name: "Content-Type", value: value))
                }
            }
            switch PostmanImport.text(node["mode"]) {
            case "raw":
                let raw = PostmanImport.text(node["raw"]) ?? ""
                // Postman sets the type from the language picked beside the body.
                let types = ["json": "application/json", "xml": "application/xml", "html": "text/html", "javascript": "application/javascript", "text": "text/plain"]
                if !raw.isEmpty, let language = PostmanImport.text(node["options"]?["raw"]?["language"]), let type = types[language] {
                    contentType(type)
                }
                return raw
            case "urlencoded":
                guard case .array(let rows)? = node["urlencoded"] else { return nil }
                let pairs = rows.filter { $0["disabled"] != .bool(true) }.compactMap { row -> String? in
                    guard let key = PostmanImport.text(row["key"]), !key.isEmpty else { return nil }
                    return PostmanImport.formEncoded(key) + "=" + PostmanImport.formEncoded(PostmanImport.text(row["value"]) ?? "")
                }
                guard !pairs.isEmpty else { return nil }
                contentType("application/x-www-form-urlencoded")
                return pairs.joined(separator: "&")
            case "graphql":
                let query = PostmanImport.text(node["graphql"]?["query"]) ?? ""
                var variables = (PostmanImport.text(node["graphql"]?["variables"]) ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                if variables.isEmpty { variables = "{}" }
                contentType("application/json")
                return "{\"query\": \(PostmanImport.jsonString(query)), \"variables\": \(variables)}"
            case "formdata":
                if case .array(let rows)? = node["formdata"], !rows.isEmpty { formBodies += 1 }
                return nil
            case "file":
                if node["file"] != nil { fileBodies += 1 }
                return nil
            default:
                return nil
            }
        }

        /// A sign-in Postman would add, as a header (or a query parameter). A
        /// literal credential becomes `{{placeholder}}`.
        mutating func applyAuth(_ auth: JSONValue?, headers: inout [HTTPFile.Request.Header], url: inout String) {
            guard let auth, let type = PostmanImport.text(auth["type"]) else { return }
            let values = PostmanImport.authValues(auth, type: type)
            let hasAuthorization = headers.contains { $0.name.lowercased() == "authorization" }
            func credential(_ value: String?, placeholder: String, what: String) -> String {
                if let value, !value.isEmpty, PostmanImport.isTemplateOnly(value) { return value }
                let literal = !(value ?? "").trimmingCharacters(in: .whitespaces).isEmpty
                placeholders[placeholder] = (what, literal || placeholders[placeholder]?.hadLiteral == true)
                return "{{\(placeholder)}}"
            }
            switch type {
            case "noauth", "inherit":
                return
            case "bearer":
                guard !hasAuthorization else { return }
                headers.append(HTTPFile.Request.Header(name: "Authorization", value: "Bearer " + credential(values["token"], placeholder: "token", what: "the bearer token")))
            case "basic":
                guard !hasAuthorization else { return }
                let literal = !(values["username"] ?? "").isEmpty || !(values["password"] ?? "").isEmpty
                placeholders["basicAuth"] = ("user:password in base64 (a {{variable}} can't be encoded here)", literal || placeholders["basicAuth"]?.hadLiteral == true)
                headers.append(HTTPFile.Request.Header(name: "Authorization", value: "Basic {{basicAuth}}"))
            case "apikey":
                let key = (values["key"] ?? "").trimmingCharacters(in: .whitespaces)
                guard !key.isEmpty, !key.contains(where: { $0.isNewline || $0 == ":" }) else { return }
                let value = credential(values["value"], placeholder: "apiKey", what: "the API key")
                if values["in"] == "query" {
                    url += (url.contains("?") ? "&" : "?") + PostmanImport.formEncoded(key) + "=" + value
                } else if !headers.contains(where: { $0.name.lowercased() == key.lowercased() }) {
                    headers.append(HTTPFile.Request.Header(name: key, value: value))
                }
            default:
                unsupportedAuth[type, default: 0] += 1
            }
        }

        func notes(text: String) -> [String] {
            var out: [String] = []
            if !skipped.isEmpty {
                let shown = skipped.prefix(5).joined(separator: "; ")
                out.append("\(PostmanImport.count(skipped.count, "request")) left out — \(shown)\(skipped.count > 5 ? "; …" : "").")
            }
            for (name, placeholder) in placeholders.sorted(by: { $0.key < $1.key }) {
                var note = "Sign-in uses {{\(name)}}: set \(name) to \(placeholder.what) in an environment, as a secret, before sending."
                if placeholder.hadLiteral { note += " The collection held it as plain text; that was not written to the file." }
                out.append(note)
            }
            if !secretVariables.isEmpty {
                out.append("Left out because the value looks like a credential: \(secretVariables.joined(separator: ", ")). Set \(secretVariables.count == 1 ? "it" : "them") in an environment, as a secret.")
            }
            if !leftOutVariables.isEmpty {
                out.append("Collection variables left out (a name or value a .http file can't hold): \(leftOutVariables.joined(separator: ", ")).")
            }
            if scripts > 0 {
                out.append("\(PostmanImport.count(scripts, "script")) (pre-request and tests) left out: this app runs no scripts.")
            }
            if disabledHeaders > 0 {
                out.append("\(PostmanImport.count(disabledHeaders, "header")) switched off in Postman left out: a .http file has no way to keep one off.")
            }
            if formBodies > 0 {
                out.append("\(PostmanImport.count(formBodies, "multipart form body", plural: "multipart form bodies")) left out: this client sends text bodies only. The requests are there without them.")
            }
            if fileBodies > 0 {
                out.append("\(PostmanImport.count(fileBodies, "body", plural: "bodies")) read from a file left out. The requests are there without them.")
            }
            for (type, count) in unsupportedAuth.sorted(by: { $0.key < $1.key }) {
                out.append("\(PostmanImport.count(count, "request")) \(count == 1 ? "uses" : "use") \(type) sign-in, which isn't carried over. Add the header it needs by hand.")
            }
            let unknown = PostmanImport.dynamicVariables(in: text).filter { !PostmanImport.builtInVariables.contains($0) }
            if !unknown.isEmpty {
                out.append("Postman's own random values aren't filled in here: \(unknown.prefix(5).joined(separator: ", "))\(unknown.count > 5 ? ", …" : ""). Requests that use them stop with the name missing.")
            }
            return out
        }
    }

    // MARK: Environments

    struct Environment: Equatable {
        struct Variable: Equatable {
            var name: String
            var value: String
            var isSecret: Bool
        }

        /// As Postman named it.
        var name: String
        /// A name the environment file can hold: `Staging (EU)` is `Staging-EU`.
        var suggestedName: String
        var variables: [Variable]
        var notes: [String]

        /// Where its secrets most likely belong: the hosts of the addresses
        /// among its other values, in order.
        var hosts: [String] {
            var out: [String] = []
            for variable in variables where !variable.isSecret {
                let value = variable.value.trimmingCharacters(in: .whitespaces)
                guard value.lowercased().hasPrefix("http://") || value.lowercased().hasPrefix("https://"), !value.contains("{{"),
                      let host = URLComponents(string: value)?.host?.lowercased(), !host.isEmpty, !out.contains(host) else { continue }
                out.append(host)
            }
            return out
        }
    }

    static func environment(from data: Data) -> Result<Environment, Problem> {
        guard data.count <= maxBytes, let root = try? JSONValue.parse(data), case .array(let values)? = root["values"] else {
            return .failure(Problem(message: "This isn't a Postman environment export."))
        }
        let name = text(root["name"]).map(oneLine) ?? ""
        var variables: [Environment.Variable] = []
        var disabled = 0
        var unusable: [String] = []
        for row in values {
            guard let key = text(row["key"]), !key.isEmpty else { continue }
            if row["enabled"] == .bool(false) { disabled += 1; continue }
            guard HTTPEnvironmentFile.isUsableName(key) else {
                unusable.append(key)
                continue
            }
            let value = text(row["value"]) ?? ""
            let secret = text(row["type"]) == "secret" || (!isTemplateOnly(value) && looksSecret(name: key, value: value))
            if let index = variables.firstIndex(where: { $0.name == key }) {
                variables[index] = Environment.Variable(name: key, value: value, isSecret: secret)
            } else {
                variables.append(Environment.Variable(name: key, value: value, isSecret: secret))
            }
        }
        var notes: [String] = []
        if disabled > 0 { notes.append("\(count(disabled, "value")) switched off in Postman left out.") }
        if !unusable.isEmpty { notes.append("Left out, as names {{…}} can't hold: \(unusable.joined(separator: ", ")).") }
        let secrets = variables.filter(\.isSecret).map(\.name)
        if !secrets.isEmpty {
            notes.append("Kept as secrets, in the Keychain and not in the file: \(secrets.joined(separator: ", ")).")
        }
        return .success(Environment(name: name, suggestedName: usableEnvironmentName(name), variables: variables, notes: notes))
    }

    /// `name` as an environment name the file can hold, or `imported`.
    static func usableEnvironmentName(_ name: String) -> String {
        var out = ""
        for character in name {
            if character.isLetter || character.isNumber || character == "_" || character == "-" {
                out.append(character)
            } else if !out.isEmpty, out.last != "-" {
                out.append("-")
            }
        }
        while out.last == "-" { out.removeLast() }
        out = String(out.prefix(64))
        while out.last == "-" { out.removeLast() }
        return HTTPEnvironmentFile.isUsableName(out) ? out : "imported"
    }

    // MARK: Reading values

    fileprivate static func text(_ node: JSONValue?) -> String? {
        switch node {
        case .string(let text)?: return text
        case .number(let digits)?: return digits
        case .bool(let flag)?: return flag ? "true" : "false"
        default: return nil
        }
    }

    fileprivate static func oneLine(_ text: String) -> String {
        text.components(separatedBy: .newlines).joined(separator: " ").trimmingCharacters(in: .whitespaces)
    }

    /// The address: `raw` as Postman shows it, else put together from its parts.
    /// A path variable (`/users/:id`) is filled in from the value set for it,
    /// or written as `{{id}}`.
    fileprivate static func url(_ node: JSONValue?) -> String {
        guard let node else { return "" }
        if let raw = text(node) { return raw }
        var address = text(node["raw"]) ?? ""
        if address.isEmpty {
            let host: String
            switch node["host"] {
            case .array(let parts)?: host = parts.compactMap { text($0) }.joined(separator: ".")
            default: host = text(node["host"]) ?? ""
            }
            let path: String
            switch node["path"] {
            case .array(let parts)?: path = parts.compactMap { text($0) }.joined(separator: "/")
            default: path = text(node["path"]) ?? ""
            }
            address = host
            if let scheme = text(node["protocol"]), !scheme.isEmpty, !host.isEmpty { address = "\(scheme)://\(host)" }
            if let port = text(node["port"]), !port.isEmpty { address += ":\(port)" }
            if !path.isEmpty { address += (path.hasPrefix("/") ? "" : "/") + path }
            if case .array(let query)? = node["query"] {
                let pairs = query.filter { $0["disabled"] != .bool(true) }.compactMap { row -> String? in
                    guard let key = text(row["key"]) else { return nil }
                    guard let value = text(row["value"]) else { return key }
                    return "\(key)=\(value)"
                }
                if !pairs.isEmpty { address += "?" + pairs.joined(separator: "&") }
            }
        }
        if case .array(let variables)? = node["variable"] {
            var values: [String: String] = [:]
            for variable in variables {
                guard let key = text(variable["key"]), !key.isEmpty else { continue }
                let value = text(variable["value"]) ?? ""
                values[key] = value.isEmpty ? "{{\(key)}}" : value
            }
            address = fillingPathVariables(address, values)
        }
        return address
    }

    /// `:name` segments of the path, before any `?`, replaced from `values`.
    static func fillingPathVariables(_ address: String, _ values: [String: String]) -> String {
        guard !values.isEmpty else { return address }
        let queryStart = address.firstIndex(of: "?") ?? address.endIndex
        var path = String(address[..<queryStart])
        let schemeEnd = path.range(of: "://").map { $0.upperBound } ?? path.startIndex
        let afterScheme = path[schemeEnd...]
        guard let slash = afterScheme.firstIndex(of: "/") else { return address }
        var segments = path[slash...].components(separatedBy: "/")
        for (index, segment) in segments.enumerated() where segment.hasPrefix(":") {
            if let value = values[String(segment.dropFirst())] { segments[index] = value }
        }
        path = String(path[..<slash]) + segments.joined(separator: "/")
        return path + address[queryStart...]
    }

    /// A sign-in's parameters, from v2.1's list of `{key, value}` or v2.0's object.
    fileprivate static func authValues(_ auth: JSONValue, type: String) -> [String: String] {
        var out: [String: String] = [:]
        switch auth[type] {
        case .array(let rows)?:
            for row in rows {
                if let key = text(row["key"]) { out[key] = text(row["value"]) ?? "" }
            }
        case .object(let members)?:
            for member in members { out[member.key] = text(member.value) ?? "" }
        default:
            break
        }
        return out
    }

    // MARK: Small rules

    /// Whether `value` is nothing but `{{…}}` references: `{{token}}`, `{{a}}{{b}}`.
    static func isTemplateOnly(_ value: String) -> Bool {
        let trimmed = value.trimmingCharacters(in: .whitespaces)
        guard trimmed.contains("{{") else { return false }
        var rest = Substring(trimmed)
        while let open = rest.range(of: "{{") {
            guard rest[..<open.lowerBound].trimmingCharacters(in: .whitespaces).isEmpty,
                  let close = rest[open.upperBound...].range(of: "}}") else { return false }
            rest = rest[close.upperBound...]
        }
        return rest.trimmingCharacters(in: .whitespaces).isEmpty
    }

    private static let secretNameWords = ["password", "passwd", "secret", "token", "apikey", "api_key", "api-key", "auth", "cookie", "session", "credential", "private"]

    /// Whether a value, by its name or its shape, is most likely a credential.
    static func looksSecret(name: String, value: String) -> Bool {
        guard !value.isEmpty else { return false }
        let lower = name.lowercased()
        if secretNameWords.contains(where: lower.contains) { return true }
        let line = "\(name)=\(value)"
        return SecretRedactor.redact(line) != line || SecretRedactor.redact(value) != value
    }

    /// A name `HTTPFile` reads back as an `@name = value` line.
    static func isFileVariableName(_ name: String) -> Bool {
        !name.isEmpty && name.allSatisfy { $0.isLetter || $0.isNumber || $0 == "_" || $0 == "-" || $0 == "." }
    }

    /// The body as `HTTPFile` reads it back: Unix line breaks, no blank lines at its end.
    static func normalizedBody(_ body: String) -> String {
        var lines = body.replacingOccurrences(of: "\r\n", with: "\n").components(separatedBy: "\n")
        while lines.last?.trimmingCharacters(in: .whitespaces).isEmpty == true { lines.removeLast() }
        return lines.joined(separator: "\n")
    }

    private static let formSafe: CharacterSet = {
        var set = CharacterSet.alphanumerics
        set.insert(charactersIn: "-._~")
        return set
    }()

    /// Percent-encoded for a form body, with `{{name}}` left whole so it is
    /// still filled in when the request is sent.
    static func formEncoded(_ text: String) -> String {
        var out = ""
        var rest = Substring(text)
        while let open = rest.range(of: "{{"), let close = rest[open.upperBound...].range(of: "}}") {
            out += rest[..<open.lowerBound].addingPercentEncoding(withAllowedCharacters: formSafe) ?? ""
            out += rest[open.lowerBound..<close.upperBound]
            rest = rest[close.upperBound...]
        }
        return out + (rest.addingPercentEncoding(withAllowedCharacters: formSafe) ?? "")
    }

    /// `text` as a JSON string literal.
    static func jsonString(_ text: String) -> String {
        var out = "\""
        for scalar in text.unicodeScalars {
            switch scalar {
            case "\"": out += "\\\""
            case "\\": out += "\\\\"
            case "\n": out += "\\n"
            case "\r": out += "\\r"
            case "\t": out += "\\t"
            default:
                if scalar.value < 0x20 {
                    out += String(format: "\\u%04x", scalar.value)
                } else {
                    out.unicodeScalars.append(scalar)
                }
            }
        }
        return out + "\""
    }

    /// The `{{$…}}` names used in `text`, once each, in order.
    static func dynamicVariables(in text: String) -> [String] {
        var out: [String] = []
        var rest = Substring(text)
        while let open = rest.range(of: "{{$"), let close = rest[open.upperBound...].range(of: "}}") {
            let inside = rest[rest.index(before: open.upperBound)..<close.lowerBound]
            let name = String(inside.split(separator: " ").first ?? inside)
            if !out.contains(name) { out.append(name) }
            rest = rest[close.upperBound...]
        }
        return out
    }

    fileprivate static func count(_ number: Int, _ singular: String, plural: String? = nil) -> String {
        "\(number) \(number == 1 ? singular : (plural ?? singular + "s"))"
    }
}
