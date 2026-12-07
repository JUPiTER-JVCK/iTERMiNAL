import Foundation

/// Addresses written out in a script or a stylesheet the person already
/// fetched: the API paths a front end calls (`"/api/v1/users"`), the files a
/// module imports, the pictures and fonts a stylesheet points at.
///
/// It reads text and returns addresses as text. Nothing is requested from
/// here, and nothing found is fetched or crawled: the Extract tab lists it, and
/// the site explorer adds what is on the site being explored, marked as found.
///
/// Read, never run. In a script, only string literals are looked at — quoted,
/// or a template literal up to its first `${` — and only those that are an
/// `http(s)` address, a path from the site's root (`/x…`), or a module path
/// (`./x`, `../x`). An address a script builds while it runs (`base + "/" +
/// id`) is missed, and a string that merely looks like a path is listed: what
/// is found is what the file says, not what the page will do. In a stylesheet,
/// `url(…)` and `@import`, relative to the stylesheet as CSS reads them.
///
/// Foundation only, so it is checked off a Mac.
enum ScriptLinks {
    enum Kind: Equatable {
        case javaScript
        case css
    }

    /// Only the first part of a file is read: a bundle's addresses are spread
    /// through it, but past this the cost is the point, not the coverage.
    static let maxScannedBytes = 4_000_000
    static let maxLinks = 5_000

    private static let javaScriptTypes: Set<String> = [
        "application/javascript", "text/javascript", "application/x-javascript",
        "application/ecmascript", "text/ecmascript", "text/jsx", "application/typescript",
    ]
    /// Types a server sends a file under when it does not say what the file is.
    private static let unsaidTypes: Set<String> = ["", "text/plain", "application/octet-stream"]

    /// What `mediaType` (lower case, without parameters) and the address's
    /// `path` say a response is: a script, a stylesheet, or neither.
    static func kind(mediaType: String, path: String) -> Kind? {
        let type = mediaType.lowercased()
        if javaScriptTypes.contains(type) { return .javaScript }
        if type == "text/css" { return .css }
        guard unsaidTypes.contains(type) else { return nil }
        let lower = path.lowercased()
        if lower.hasSuffix(".js") || lower.hasSuffix(".mjs") || lower.hasSuffix(".cjs") { return .javaScript }
        if lower.hasSuffix(".css") { return .css }
        return nil
    }

    /// Absolute `http(s)` addresses, once each, in order of appearance.
    static func addresses(in body: Data, kind: Kind, base: URL) -> [String] {
        let bytes = Array(body.prefix(maxScannedBytes))
        var collector = Collector(limit: maxLinks)
        switch kind {
        case .javaScript: scanScript(bytes, base: base, into: &collector)
        case .css: scanStylesheet(String(decoding: bytes, as: UTF8.self), base: base, into: &collector)
        }
        return collector.links
    }

    // MARK: Scripts

    private static let slash = UInt8(ascii: "/"), star = UInt8(ascii: "*"), backslash = UInt8(ascii: "\\")
    private static let newline = UInt8(ascii: "\n"), carriageReturn = UInt8(ascii: "\r")
    private static let backtick = UInt8(ascii: "`"), dollar = UInt8(ascii: "$"), openBrace = UInt8(ascii: "{")

    /// After one of these (or at the start), a `/` begins a regular expression;
    /// after anything else — a name, a number, `)` or `]` — it divides.
    private static let beforeRegex = Set("(,=:[!&|?{};+-*%<>~^".utf8)
    private static let space: Set<UInt8> = [0x20, 0x09, 0x0A, 0x0D]

    /// Walks the script, skipping comments and regular expressions, and hands
    /// each string literal on.
    private static func scanScript(_ bytes: [UInt8], base: URL, into collector: inout Collector) {
        var index = 0
        let count = bytes.count
        var previous: UInt8?
        while index < count, !collector.isFull {
            let byte = bytes[index]
            let before = previous
            if !space.contains(byte) { previous = byte }
            if byte == slash, index + 1 < count, bytes[index + 1] != slash, bytes[index + 1] != star,
               before.map(beforeRegex.contains) ?? true {
                // A regular expression: skip to its closing `/`, past escapes and
                // `[…]`, on the same line. Its quotes are not strings.
                index += 1
                var inClass = false
                while index < count, bytes[index] != newline {
                    let c = bytes[index]
                    if c == backslash { index += 2; continue }
                    if c == UInt8(ascii: "[") { inClass = true } else if c == UInt8(ascii: "]") { inClass = false } else if c == slash, !inClass { break }
                    index += 1
                }
                index += 1
            } else if byte == slash, index + 1 < count, bytes[index + 1] == slash {
                while index < count, bytes[index] != newline { index += 1 }
            } else if byte == slash, index + 1 < count, bytes[index + 1] == star {
                index += 2
                while index + 1 < count, !(bytes[index] == star && bytes[index + 1] == slash) { index += 1 }
                index += 2
            } else if byte == UInt8(ascii: "\"") || byte == UInt8(ascii: "'") {
                // A quoted string ends at its quote, or at the end of the line,
                // which a quoted string cannot cross.
                var literal: [UInt8] = []
                index += 1
                while index < count, bytes[index] != byte, bytes[index] != newline, bytes[index] != carriageReturn {
                    if bytes[index] == backslash, index + 1 < count {
                        literal.append(contentsOf: unescaped(bytes[index + 1]))
                        index += 2
                    } else {
                        literal.append(bytes[index])
                        index += 1
                    }
                }
                index += 1
                consider(literal, templatePrefix: false, base: base, into: &collector)
            } else if byte == backtick {
                // A template literal may span lines. Only the part before its
                // first `${` is a fixed address, and only when it ends in `/`.
                var literal: [UInt8] = []
                var templated = false
                index += 1
                while index < count, bytes[index] != backtick {
                    if bytes[index] == backslash, index + 1 < count {
                        if !templated { literal.append(contentsOf: unescaped(bytes[index + 1])) }
                        index += 2
                    } else if bytes[index] == dollar, index + 1 < count, bytes[index + 1] == openBrace {
                        templated = true
                        // Skip the expression, braces nested inside it included.
                        var depth = 0
                        index += 1
                        while index < count {
                            if bytes[index] == openBrace { depth += 1 } else if bytes[index] == UInt8(ascii: "}") {
                                depth -= 1
                                if depth == 0 { break }
                            }
                            index += 1
                        }
                        index += 1
                    } else {
                        if !templated { literal.append(bytes[index]) }
                        index += 1
                    }
                }
                index += 1
                consider(literal, templatePrefix: templated, base: base, into: &collector)
            } else {
                index += 1
            }
        }
    }

    /// The bytes an escape stands for, as far as an address needs: `\/` is `/`.
    private static func unescaped(_ byte: UInt8) -> [UInt8] {
        switch byte {
        case UInt8(ascii: "n"), UInt8(ascii: "r"), UInt8(ascii: "t"): return [UInt8(ascii: " ")]
        default: return [byte]
        }
    }

    private static func consider(_ literal: [UInt8], templatePrefix: Bool, base: URL, into collector: inout Collector) {
        guard literal.count >= 2, literal.count <= 2_048 else { return }
        let text = String(decoding: literal, as: UTF8.self).trimmingCharacters(in: .whitespaces)
        if templatePrefix {
            // `/api/users/${id}` gives `/api/users/`; anything else is not fixed.
            guard text.hasSuffix("/"), isCandidate(text) else { return }
        } else {
            guard isCandidate(text) else { return }
        }
        collector.add(ResponseLinkScanner.resolve(text, against: base))
    }

    /// Whether a string from a script is written as an address.
    static func isCandidate(_ text: String) -> Bool {
        let lower = text.lowercased()
        if lower.hasPrefix("http://") || lower.hasPrefix("https://") {
            return text.count > 8 && isAddressText(text)
        }
        if text.hasPrefix("./") || text.hasPrefix("../") {
            return text.count > 2 && isAddressText(text)
        }
        guard text.hasPrefix("/"), !text.hasPrefix("//"), text.count >= 2 else { return false }
        // `/x…`: the character after the slash starts a path segment. That
        // leaves out `/>`, `/*`, `/,/` and other punctuation that is code.
        let second = text[text.index(after: text.startIndex)]
        guard second.isLetter || second.isNumber || second == "_" || second == "." || second == "~" || second == "@" else { return false }
        // A path, not a sentence or a pattern: at least one letter or digit, no
        // spaces, and none of the characters a regular expression is made of.
        return text.contains(where: { $0.isLetter || $0.isNumber }) && isAddressText(text)
            && !text.contains(where: { "()[]|^$+*\\".contains($0) })
    }

    private static let forbidden = CharacterSet(charactersIn: "<>{}\"'`\\ ").union(.whitespacesAndNewlines).union(.controlCharacters)

    private static func isAddressText(_ text: String) -> Bool {
        text.rangeOfCharacter(from: forbidden) == nil
    }

    // MARK: Stylesheets

    private static let cssComment = try! NSRegularExpression(pattern: #"/\*.*?\*/"#, options: [.dotMatchesLineSeparators])
    private static let cssReference = try! NSRegularExpression(
        pattern: #"url\(\s*(?:"([^"]*)"|'([^']*)'|([^)\s"']*))\s*\)|@import\s+(?:"([^"]*)"|'([^']*)')"#,
        options: [.caseInsensitive]
    )

    private static func scanStylesheet(_ source: String, base: URL, into collector: inout Collector) {
        let text = cssComment.stringByReplacingMatches(in: source, range: NSRange(location: 0, length: (source as NSString).length), withTemplate: " ")
        let ns = text as NSString
        for match in cssReference.matches(in: text, range: NSRange(location: 0, length: ns.length)) {
            if collector.isFull { break }
            for group in 1...5 where match.range(at: group).location != NSNotFound {
                let value = ns.substring(with: match.range(at: group)).trimmingCharacters(in: .whitespaces)
                if !value.lowercased().hasPrefix("data:") { collector.add(ResponseLinkScanner.resolve(value, against: base)) }
                break
            }
        }
    }

    // MARK: Shared

    private struct Collector {
        let limit: Int
        private(set) var links: [String] = []
        private var seen = Set<String>()
        var isFull: Bool { links.count >= limit }

        init(limit: Int) { self.limit = limit }

        mutating func add(_ link: String?) {
            guard let link, !isFull, seen.insert(link).inserted else { return }
            links.append(link)
        }
    }
}
