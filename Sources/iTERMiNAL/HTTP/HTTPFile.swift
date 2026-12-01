import Foundation

/// A `.http` file: the request format JetBrains' HTTP Client and VS Code's REST
/// Client share, read so that a collection works in either, and written back so
/// that saving one request changes only that request's lines.
///
/// ```http
/// @baseUrl = https://api.example.com
///
/// ### List users
/// # @name listUsers
/// GET {{baseUrl}}/users?page=1
/// Accept: application/json
///
/// ### Create user
/// POST {{baseUrl}}/users
/// Content-Type: application/json
///
/// {"name": "Ada"}
/// ```
///
/// What is read: `###` separators (text after them names the request), `# @name`,
/// `@name = value` file variables, `#` and `//` comments, a request line
/// (`METHOD URL [HTTP/x]`, or a URL alone for GET) with continuation lines that
/// start with spaces and `?` or `&`, header lines, a blank line, and a body — or
/// `< ./file` for a body kept in a file. What is not understood — a JetBrains
/// response handler (`> {% … %}`), a response file (`<> …`) — is kept exactly as
/// it was and reported, and never run.
///
/// Foundation only, so every rule here is checked off a Mac.
struct HTTPFile: Equatable {
    /// One request in the file.
    struct Request: Equatable {
        /// From `# @name`, else the text after `###`, else nil.
        var name: String?
        var method: String
        /// With continuation lines joined, spaces around them removed.
        var url: String
        var httpVersion: String?
        var headers: [Header]
        /// The body as written, without the blank lines that end it. Nil when
        /// there is none.
        var body: String?
        /// The path after `<` when the body is a file to read, as written.
        var bodyFile: String?
        /// Things in the request this app keeps but does not do, worded for a
        /// person: "a response handler script, which is not run".
        var notes: [String] = []

        /// Lines of the file the request takes up, `###` line included.
        var block: Range<Int>
        /// The request line through the last line of the body: the lines a save
        /// replaces. Comments above it and handlers below it are left as they are.
        var core: Range<Int>
        /// The header lines, comments among them included. A save that leaves
        /// the headers as they were keeps these lines exactly; so it is with the
        /// request line (the lines before these) and the body (the lines after).
        var headerLines: Range<Int>
        /// The line holding `# @name`, when there is one.
        var nameLine: Int?
        /// The `###` line, when there is one.
        var separatorLine: Int?

        struct Header: Equatable {
            var name: String
            var value: String
        }

        /// Its name, or "GET /users".
        var displayName: String {
            if let name, !name.isEmpty { return name }
            let path = URLComponents(string: url)?.path ?? url
            return "\(method) \(path.isEmpty ? url : path)"
        }
    }

    struct Variable: Equatable {
        var name: String
        var value: String
        var line: Int
    }

    /// The file's lines, without their line breaks.
    private(set) var lines: [String]
    /// `\r\n` when the file used it, so a save keeps a Windows file a Windows file.
    let lineBreak: String
    /// Whether the text ended with a line break.
    let endsWithLineBreak: Bool
    private(set) var variables: [Variable] = []
    private(set) var requests: [Request] = []

    /// The most a `.http` file may be for the app to read it. A collection is
    /// typed by hand; past this it is something else.
    static let maxBytes = 2_000_000

    init(text: String) {
        lineBreak = text.contains("\r\n") ? "\r\n" : "\n"
        endsWithLineBreak = text.hasSuffix("\n")
        var lines = text.replacingOccurrences(of: "\r\n", with: "\n").components(separatedBy: "\n")
        if endsWithLineBreak { lines.removeLast() }
        if text.isEmpty { lines = [] }
        self.lines = lines
        parse()
    }

    /// The text, exactly as read if nothing was changed.
    var text: String {
        guard !lines.isEmpty else { return "" }
        return lines.joined(separator: lineBreak) + (endsWithLineBreak ? lineBreak : "")
    }

    // MARK: Reading

    private static func isSeparator(_ line: String) -> Bool {
        line.hasPrefix("###")
    }

    private static func isComment(_ line: String) -> Bool {
        let trimmed = line.trimmingCharacters(in: .whitespaces)
        return trimmed.hasPrefix("#") || trimmed.hasPrefix("//")
    }

    /// `# @name value` or `// @name value`, as (directive, value).
    private static func directive(_ line: String) -> (String, String)? {
        var trimmed = line.trimmingCharacters(in: .whitespaces)
        if trimmed.hasPrefix("#") { trimmed.removeFirst() } else if trimmed.hasPrefix("//") { trimmed.removeFirst(2) } else { return nil }
        trimmed = trimmed.trimmingCharacters(in: .whitespaces)
        guard trimmed.hasPrefix("@") else { return nil }
        let rest = trimmed.dropFirst()
        let word = rest.prefix { !$0.isWhitespace && $0 != "=" }
        guard !word.isEmpty else { return nil }
        var value = rest.dropFirst(word.count).trimmingCharacters(in: .whitespaces)
        if value.hasPrefix("=") { value = String(value.dropFirst()).trimmingCharacters(in: .whitespaces) }
        return (String(word), value)
    }

    /// `@name = value`, as (name, value).
    static func fileVariable(_ line: String) -> (String, String)? {
        let trimmed = line.trimmingCharacters(in: .whitespaces)
        guard trimmed.hasPrefix("@") else { return nil }
        let rest = trimmed.dropFirst()
        guard let equals = rest.firstIndex(of: "=") else { return nil }
        let name = rest[..<equals].trimmingCharacters(in: .whitespaces)
        guard !name.isEmpty, name.allSatisfy({ $0.isLetter || $0.isNumber || $0 == "_" || $0 == "-" || $0 == "." }) else { return nil }
        return (name, rest[rest.index(after: equals)...].trimmingCharacters(in: .whitespaces))
    }

    /// A method is letters only, as every method people send is. Anything else
    /// at the start of a request line is part of the URL.
    private static func requestLine(_ line: String) -> (method: String, url: String, version: String?)? {
        let words = line.split(separator: " ", omittingEmptySubsequences: true).map(String.init)
        guard let first = words.first else { return nil }
        var method = "GET"
        var rest = words[...]
        if first.allSatisfy({ $0.isLetter }), words.count >= 2 {
            method = first.uppercased()
            rest = words.dropFirst()
        }
        var version: String?
        if rest.count >= 2, let last = rest.last, last.hasPrefix("HTTP/") {
            version = last
            rest = rest.dropLast()
        }
        let url = rest.joined(separator: " ")
        guard !url.isEmpty else { return nil }
        return (method, url, version)
    }

    private mutating func parse() {
        // Blocks: the lines before the first `###`, then each `###` and what
        // follows it.
        var starts: [Int] = []
        for (index, line) in lines.enumerated() where Self.isSeparator(line) { starts.append(index) }
        var blocks: [Range<Int>] = []
        let firstStart = starts.first ?? lines.count
        if firstStart > 0 { blocks.append(0..<firstStart) }
        for (i, start) in starts.enumerated() {
            blocks.append(start..<(i + 1 < starts.count ? starts[i + 1] : lines.count))
        }

        for block in blocks {
            if let request = readRequest(in: block) { requests.append(request) }
        }
    }

    private mutating func readRequest(in block: Range<Int>) -> Request? {
        var index = block.lowerBound
        var separatorLine: Int?
        var name: String?
        var nameLine: Int?
        if Self.isSeparator(lines[index]) {
            separatorLine = index
            let text = lines[index].dropFirst(3).trimmingCharacters(in: .whitespaces)
            if !text.isEmpty { name = text }
            index += 1
        }

        // Before the request line: blank lines, comments, directives, variables,
        // and JetBrains' pre-request scripts (`< {% … %}`), which are kept and
        // never run.
        var requestIndex: Int?
        var notes: [String] = []
        while index < block.upperBound {
            let line = lines[index]
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            if trimmed.isEmpty {
                index += 1
            } else if trimmed.hasPrefix("< {%") || trimmed.hasPrefix("<{%") {
                notes.append("a script to run before it, which this app keeps but does not run")
                while index < block.upperBound, !lines[index].contains("%}") { index += 1 }
                index += 1
            } else if let (word, value) = Self.directive(line) {
                if word == "name", !value.isEmpty {
                    name = value
                    nameLine = index
                }
                index += 1
            } else if Self.isComment(line) {
                index += 1
            } else if let (variable, value) = Self.fileVariable(line) {
                variables.append(Variable(name: variable, value: value, line: index))
                index += 1
            } else {
                requestIndex = index
                break
            }
        }
        guard let start = requestIndex, let parsed = Self.requestLine(lines[start]) else { return nil }

        var url = parsed.url
        index = start + 1
        // Query continuation: indented lines starting with ? or &.
        while index < block.upperBound {
            let trimmed = lines[index].trimmingCharacters(in: .whitespaces)
            guard lines[index].first?.isWhitespace == true, trimmed.hasPrefix("?") || trimmed.hasPrefix("&") else { break }
            url += trimmed
            index += 1
        }

        let headersStart = index
        var headers: [Request.Header] = []
        while index < block.upperBound {
            let line = lines[index]
            if line.trimmingCharacters(in: .whitespaces).isEmpty { break }
            if Self.isComment(line) { index += 1; continue }
            guard let colon = line.firstIndex(of: ":") else { break }
            headers.append(Request.Header(
                name: line[..<colon].trimmingCharacters(in: .whitespaces),
                value: line[line.index(after: colon)...].trimmingCharacters(in: .whitespaces)
            ))
            index += 1
        }
        let headersEnd = index
        var coreEnd = index

        // The body, up to what ends it: a response handler (`>`), a response
        // file (`<>`), or the end of the block. Blank lines at its end are not
        // part of it. It follows a blank line; a body written without one is
        // read from the line the headers stopped at.
        if index < block.upperBound, lines[index].trimmingCharacters(in: .whitespaces).isEmpty { index += 1 }
        let bodyStart = index
        var bodyEnd = index
        while index < block.upperBound {
            let line = lines[index]
            if line.hasPrefix("> ") || line == ">" || line.hasPrefix(">>") {
                notes.append("a response handler or output file, which this app keeps but does not run")
                break
            }
            if line.hasPrefix("<> ") {
                notes.append("a saved response it is compared with, which this app does not read")
                break
            }
            index += 1
            if !line.trimmingCharacters(in: .whitespaces).isEmpty { bodyEnd = index }
        }
        var body: String?
        if bodyEnd > bodyStart {
            body = lines[bodyStart..<bodyEnd].joined(separator: "\n")
            coreEnd = bodyEnd
        }
        var bodyFile: String?
        if let text = body {
            let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
            if trimmed.hasPrefix("< "), !trimmed.contains("\n") {
                bodyFile = trimmed.dropFirst(2).trimmingCharacters(in: .whitespaces)
            }
        }
        if notes.isEmpty, lines[block].contains(where: { $0.contains("{%") }) {
            notes.append("a script, which this app keeps but does not run")
        }

        return Request(
            name: name,
            method: parsed.method,
            url: url,
            httpVersion: parsed.version,
            headers: headers,
            body: body,
            bodyFile: bodyFile,
            notes: notes,
            block: block,
            core: start..<coreEnd,
            headerLines: headersStart..<headersEnd,
            nameLine: nameLine,
            separatorLine: separatorLine
        )
    }

    // MARK: Writing

    /// The lines a request is written as: the request line, headers, and — when
    /// there is a body — a blank line and the body.
    static func render(method: String, url: String, httpVersion: String? = nil, headers: [Request.Header], body: String?) -> [String] {
        var out = [[method, url, httpVersion].compactMap { $0 }.joined(separator: " ")]
        for header in headers where !header.name.isEmpty {
            out.append("\(header.name): \(header.value)")
        }
        if let body, !body.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            out.append("")
            out.append(contentsOf: body.replacingOccurrences(of: "\r\n", with: "\n").components(separatedBy: "\n"))
            while out.last?.trimmingCharacters(in: .whitespaces).isEmpty == true { out.removeLast() }
        }
        return out
    }

    /// The file with request `index` replaced. Only its request line, headers
    /// and body change; a new name goes in its `# @name` line or its `###` line,
    /// whichever it had. Everything else in the file is kept byte for byte.
    func replacing(
        _ index: Int,
        name: String?,
        method: String,
        url: String,
        headers: [Request.Header],
        body: String?
    ) -> HTTPFile {
        guard requests.indices.contains(index) else { return self }
        let request = requests[index]
        var lines = self.lines
        // Each part that is unchanged keeps its own lines, so saving a request
        // as it was gives back the file as it was — comments among the headers,
        // a URL split over continuation lines, spacing and all.
        let newBody = body.map { $0.replacingOccurrences(of: "\r\n", with: "\n") }
            .flatMap { $0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? nil : $0 }
        var part: [String] = []
        if method == request.method, url == request.url {
            part += lines[request.core.lowerBound..<request.headerLines.lowerBound]
        } else {
            part.append([method, url, request.httpVersion].compactMap { $0 }.joined(separator: " "))
        }
        if headers == request.headers {
            part += lines[request.headerLines]
        } else {
            part += headers.filter { !$0.name.isEmpty }.map { "\($0.name): \($0.value)" }
        }
        if newBody?.trimmingCharacters(in: .newlines) == request.body {
            part += lines[request.headerLines.upperBound..<request.core.upperBound]
        } else if let newBody {
            part.append("")
            part += newBody.components(separatedBy: "\n")
            while part.last?.trimmingCharacters(in: .whitespaces).isEmpty == true { part.removeLast() }
        }
        // A request written with no body is followed by the blank line that was
        // after it before, as it was.
        lines.replaceSubrange(request.core, with: part)

        let newName = name?.trimmingCharacters(in: .whitespaces)
        if newName != request.name {
            if let line = request.nameLine, line < request.core.lowerBound {
                let indent = lines[line].prefix { $0.isWhitespace }
                let marker = lines[line].trimmingCharacters(in: .whitespaces).hasPrefix("//") ? "//" : "#"
                lines[line] = newName.map { "\(indent)\(marker) @name \($0)" } ?? ""
            } else if let line = request.separatorLine {
                lines[line] = newName.map { "### \($0)" } ?? "###"
            } else if let newName {
                lines.insert("### \(newName)", at: request.block.lowerBound)
            }
        }
        return HTTPFile(lines: lines, lineBreak: lineBreak, endsWithLineBreak: endsWithLineBreak || lines.isEmpty)
    }

    /// The file with a new request at its end, after a `###` line naming it.
    func appending(name: String?, method: String, url: String, headers: [Request.Header], body: String?) -> HTTPFile {
        var lines = self.lines
        while lines.last?.trimmingCharacters(in: .whitespaces).isEmpty == true { lines.removeLast() }
        if !lines.isEmpty { lines.append("") }
        let trimmed = name?.trimmingCharacters(in: .whitespaces) ?? ""
        lines.append(trimmed.isEmpty ? "###" : "### \(trimmed)")
        lines.append(contentsOf: Self.render(method: method, url: url, headers: headers, body: body))
        return HTTPFile(lines: lines, lineBreak: lineBreak, endsWithLineBreak: true)
    }

    /// The file without request `index`: its whole block goes.
    func removing(_ index: Int) -> HTTPFile {
        guard requests.indices.contains(index) else { return self }
        var lines = self.lines
        lines.removeSubrange(requests[index].block)
        return HTTPFile(lines: lines, lineBreak: lineBreak, endsWithLineBreak: endsWithLineBreak)
    }

    private init(lines: [String], lineBreak: String, endsWithLineBreak: Bool) {
        self.lineBreak = lineBreak
        self.endsWithLineBreak = endsWithLineBreak
        self.lines = lines
        parse()
    }

    // MARK: Body files

    /// Where `< path` points, if it may be read: a relative path that stays in
    /// `folder` once `..` and links are followed. A file from a repository must
    /// not be able to send `~/.ssh/id_ed25519` as a body.
    static func bodyFileURL(_ path: String, in folder: URL) -> URL? {
        guard !path.isEmpty, !path.hasPrefix("/"), !path.hasPrefix("~") else { return nil }
        let root = folder.standardizedFileURL.resolvingSymlinksInPath()
        let target = root.appendingPathComponent(path).standardizedFileURL.resolvingSymlinksInPath()
        let rootPath = root.path.hasSuffix("/") ? root.path : root.path + "/"
        guard target.path.hasPrefix(rootPath) else { return nil }
        return target
    }
}
