import Foundation

// The Data panel's documents: JSON (and JSON Lines), YAML and TOML, read into
// one ordered tree that remembers where in the source each part came from.
// Foundation only, so every parser and limit here is checked off a Mac.
// See docs/design/data-explorer.md.

/// One value in a document, and the bytes of the source it came from.
struct DataNode: Equatable {
    indirect enum Value: Equatable {
        case object([Member])
        case array([DataNode])
        case string(String)
        /// The digits as written: `1.0` stays `1.0`, a 20-digit id stays whole.
        case number(String)
        case bool(Bool)
        case null
        /// A TOML date, time or date-time, as written.
        case dateTime(String)
        /// A YAML alias, kept by reference rather than copied (`*name`).
        case alias(String)
    }

    struct Member: Equatable {
        let key: String
        let value: DataNode
    }

    var value: Value
    /// Byte offsets into the source text's UTF-8.
    var range: Range<Int>
    /// A YAML tag, shown and not interpreted: `!Ref`, `!!binary`.
    var tag: String?
    /// The YAML anchor it was given (`&name`).
    var anchor: String?

    init(_ value: Value, range: Range<Int>, tag: String? = nil, anchor: String? = nil) {
        self.value = value
        self.range = range
        self.tag = tag
        self.anchor = anchor
    }

    /// `{12}`, `[340]`, or the value on one line.
    var summary: String {
        switch value {
        case .object(let members): return "{\(members.count)}"
        case .array(let items): return "[\(items.count)]"
        case .string(let text):
            let line = text.replacingOccurrences(of: "\n", with: "⏎")
            return "\"" + (line.count > 120 ? String(line.prefix(119)) + "…" : line) + "\""
        case .number(let text): return text
        case .bool(let flag): return flag ? "true" : "false"
        case .null: return "null"
        case .dateTime(let text): return text
        case .alias(let name): return "*\(name)"
        }
    }

    var typeName: String {
        switch value {
        case .object: return "object"
        case .array: return "array"
        case .string: return "string"
        case .number: return "number"
        case .bool: return "bool"
        case .null: return "null"
        case .dateTime: return "date"
        case .alias: return "alias"
        }
    }

    var children: [(key: String, node: DataNode)] {
        switch value {
        case .object(let members): return members.map { ($0.key, $0.value) }
        case .array(let items): return items.enumerated().map { ("[\($0.offset)]", $0.element) }
        default: return []
        }
    }
}

enum DataFormat: String, CaseIterable, Equatable {
    case json, jsonLines, yaml, toml

    var title: String {
        switch self {
        case .json: return "JSON"
        case .jsonLines: return "JSON Lines"
        case .yaml: return "YAML"
        case .toml: return "TOML"
        }
    }

    /// From a file's extension.
    static func forExtension(_ ext: String) -> DataFormat? {
        switch ext.lowercased() {
        case "json", "geojson", "jsonc": return .json
        case "jsonl", "ndjson": return .jsonLines
        case "yaml", "yml": return .yaml
        case "toml": return .toml
        default: return nil
        }
    }

    static let fileExtensions: Set<String> = ["json", "geojson", "jsonl", "ndjson", "yaml", "yml", "toml"]
}

struct DataError: Error, Equatable {
    let message: String
    /// Counting from 1; nil when the problem is not at one place.
    var line: Int?

    var description: String { line.map { "Line \($0): \(message)" } ?? message }
}

/// A document read from text.
struct DataDocument: Equatable {
    let format: DataFormat
    let root: DataNode
    /// YAML anchors, by name, for expanding aliases on demand.
    var anchors: [String: DataNode] = [:]
    /// What was in the source and not read: "complex mapping keys", say.
    var notes: [String] = []
}

enum DataParsing {
    /// As deep as `JSONValue` goes, for every format: a deep document cannot run
    /// a parser out of stack.
    static let maxDepth = JSONValue.maxDepth
    /// Larger than this is refused, with a pointer to `jq` and the Bytes panel.
    static let maxBytes = 50_000_000
    /// The most nodes an expansion makes (aliases followed, to convert, query or
    /// copy): a "billion laughs" document stops here.
    static let maxExpandedNodes = 1_000_000

    /// A guess at the format from the text itself, for a paste.
    static func detect(_ text: String) -> DataFormat {
        let trimmed = text.drop { $0.isWhitespace }
        if trimmed.first == "{" || trimmed.first == "[" {
            let lines = text.split(whereSeparator: \.isNewline).filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty }
            if lines.count >= 2, lines.allSatisfy({ $0.trimmingCharacters(in: .whitespaces).first == "{" && $0.trimmingCharacters(in: .whitespaces).last == "}" }),
               case .failure = parse(text, as: .json) {
                return .jsonLines
            }
            // A TOML file can start with a [table] too.
            if trimmed.first == "[", case .failure = parse(text, as: .json), case .success = parse(text, as: .toml) { return .toml }
            return .json
        }
        // `key = value` lines are TOML; `key: value` lines are YAML.
        for line in text.split(whereSeparator: \.isNewline).prefix(50) {
            let l = line.trimmingCharacters(in: .whitespaces)
            if l.isEmpty || l.hasPrefix("#") { continue }
            if l.hasPrefix("---") || l.hasPrefix("- ") { return .yaml }
            let equals = l.firstIndex(of: "="), colon = l.firstIndex(of: ":")
            if let equals, colon == nil || equals < colon! { return .toml }
            return .yaml
        }
        return .yaml
    }

    static func parse(_ text: String, as format: DataFormat) -> Result<DataDocument, DataError> {
        guard text.utf8.count <= maxBytes else {
            return .failure(DataError(message: "Over 50 MB: too large for this panel. jq in a terminal, or the Bytes panel, can read it."))
        }
        switch format {
        case .json:
            var reader = JSONReader(Array(text.utf8))
            return reader.document().map { DataDocument(format: .json, root: $0) }
        case .jsonLines:
            return jsonLines(text)
        case .toml:
            return TOMLParser.parse(text)
        case .yaml:
            return YAMLParser.parse(text)
        }
    }

    private static func jsonLines(_ text: String) -> Result<DataDocument, DataError> {
        let bytes = Array(text.utf8)
        var items: [DataNode] = []
        var start = 0
        var line = 1
        while start <= bytes.count {
            var end = start
            while end < bytes.count, bytes[end] != 0x0A { end += 1 }
            let slice = Array(bytes[start..<end])
            if slice.contains(where: { $0 != 0x20 && $0 != 0x09 && $0 != 0x0D }) {
                var reader = JSONReader(slice, base: start)
                switch reader.document() {
                case .success(let node): items.append(node)
                case .failure(let error): return .failure(DataError(message: error.message, line: line))
                }
            }
            start = end + 1
            line += 1
        }
        return .success(DataDocument(format: .jsonLines, root: DataNode(.array(items), range: 0..<bytes.count)))
    }

    /// The format a piece of text is structured data in — an object or a list,
    /// not a lone word, which YAML would read any text as — or nil. For offering
    /// "Open in Data" on a selection. At most a megabyte is tried.
    static func structuredFormat(of text: String) -> DataFormat? {
        guard text.utf8.count <= 1_000_000, !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }
        let format = detect(text)
        guard case .success(let document) = parse(text, as: format) else { return nil }
        switch document.root.value {
        case .object(let members) where !members.isEmpty: return format
        case .array(let items) where !items.isEmpty: return format
        default: return nil
        }
    }

    /// The line (from 1) holding byte `offset` of `text`.
    static func line(of offset: Int, in bytes: [UInt8]) -> Int {
        var line = 1
        for byte in bytes.prefix(offset) where byte == 0x0A { line += 1 }
        return line
    }
}

/// JSON, read into `DataNode`s with the byte range of each value: the same
/// rules as `JSONValue`'s reader — numbers kept as written, a depth limit — and a
/// range for every value, which that reader has no need of.
struct JSONReader {
    private let bytes: [UInt8]
    private var index = 0
    /// Added to every offset, for a line of JSON Lines.
    private let base: Int

    init(_ bytes: [UInt8], base: Int = 0) {
        self.bytes = bytes
        self.base = base
        if bytes.starts(with: [0xEF, 0xBB, 0xBF]) { index = 3 }
    }

    mutating func document() -> Result<DataNode, DataError> {
        do {
            let node = try value(depth: 0)
            skipSpace()
            guard index == bytes.count else { throw fail("Something after the value") }
            return .success(node)
        } catch let error as DataError {
            return .failure(error)
        } catch {
            return .failure(DataError(message: "\(error)"))
        }
    }

    private func fail(_ message: String) -> DataError {
        DataError(message: message, line: DataParsing.line(of: index, in: bytes))
    }

    private mutating func skipSpace() {
        while index < bytes.count, [0x20, 0x09, 0x0A, 0x0D].contains(bytes[index]) { index += 1 }
    }

    private mutating func value(depth: Int) throws -> DataNode {
        guard depth <= DataParsing.maxDepth else { throw fail("Nested more than \(DataParsing.maxDepth) deep") }
        skipSpace()
        guard index < bytes.count else { throw fail("The text ends where a value should be") }
        let start = index
        switch bytes[index] {
        case UInt8(ascii: "{"):
            index += 1
            var members: [DataNode.Member] = []
            skipSpace()
            if index < bytes.count, bytes[index] == UInt8(ascii: "}") {
                index += 1
                return DataNode(.object([]), range: (base + start)..<(base + index))
            }
            while true {
                skipSpace()
                guard index < bytes.count, bytes[index] == UInt8(ascii: "\"") else { throw fail("Expected a key in quotes") }
                let key = try string()
                skipSpace()
                guard index < bytes.count, bytes[index] == UInt8(ascii: ":") else { throw fail("Expected : after a key") }
                index += 1
                members.append(DataNode.Member(key: key, value: try value(depth: depth + 1)))
                skipSpace()
                guard index < bytes.count else { throw fail("The object is not closed") }
                if bytes[index] == UInt8(ascii: ",") { index += 1; continue }
                if bytes[index] == UInt8(ascii: "}") { index += 1; break }
                throw fail("Expected , or } in an object")
            }
            return DataNode(.object(members), range: (base + start)..<(base + index))
        case UInt8(ascii: "["):
            index += 1
            var items: [DataNode] = []
            skipSpace()
            if index < bytes.count, bytes[index] == UInt8(ascii: "]") {
                index += 1
                return DataNode(.array([]), range: (base + start)..<(base + index))
            }
            while true {
                items.append(try value(depth: depth + 1))
                skipSpace()
                guard index < bytes.count else { throw fail("The array is not closed") }
                if bytes[index] == UInt8(ascii: ",") { index += 1; continue }
                if bytes[index] == UInt8(ascii: "]") { index += 1; break }
                throw fail("Expected , or ] in an array")
            }
            return DataNode(.array(items), range: (base + start)..<(base + index))
        case UInt8(ascii: "\""):
            let text = try string()
            return DataNode(.string(text), range: (base + start)..<(base + index))
        case UInt8(ascii: "t"):
            try word("true")
            return DataNode(.bool(true), range: (base + start)..<(base + index))
        case UInt8(ascii: "f"):
            try word("false")
            return DataNode(.bool(false), range: (base + start)..<(base + index))
        case UInt8(ascii: "n"):
            try word("null")
            return DataNode(.null, range: (base + start)..<(base + index))
        default:
            return try number(start: start)
        }
    }

    private mutating func word(_ text: String) throws {
        let expected = Array(text.utf8)
        guard index + expected.count <= bytes.count, Array(bytes[index..<(index + expected.count)]) == expected else {
            throw fail("Expected \(text)")
        }
        index += expected.count
    }

    private mutating func number(start: Int) throws -> DataNode {
        if index < bytes.count, bytes[index] == UInt8(ascii: "-") { index += 1 }
        let digitsStart = index
        while index < bytes.count, (UInt8(ascii: "0")...UInt8(ascii: "9")).contains(bytes[index]) { index += 1 }
        guard index > digitsStart else { throw fail("Not a value") }
        if bytes[digitsStart] == UInt8(ascii: "0"), index - digitsStart > 1 { throw fail("A number does not start with 0") }
        if index < bytes.count, bytes[index] == UInt8(ascii: ".") {
            index += 1
            let fraction = index
            while index < bytes.count, (UInt8(ascii: "0")...UInt8(ascii: "9")).contains(bytes[index]) { index += 1 }
            guard index > fraction else { throw fail("A number's fraction has no digits") }
        }
        if index < bytes.count, bytes[index] == UInt8(ascii: "e") || bytes[index] == UInt8(ascii: "E") {
            index += 1
            if index < bytes.count, bytes[index] == UInt8(ascii: "+") || bytes[index] == UInt8(ascii: "-") { index += 1 }
            let exponent = index
            while index < bytes.count, (UInt8(ascii: "0")...UInt8(ascii: "9")).contains(bytes[index]) { index += 1 }
            guard index > exponent else { throw fail("A number's exponent has no digits") }
        }
        return DataNode(.number(String(decoding: bytes[start..<index], as: UTF8.self)), range: (base + start)..<(base + index))
    }

    private mutating func string() throws -> String {
        index += 1
        var out: [UInt8] = []
        while true {
            guard index < bytes.count else { throw fail("A string is not closed") }
            let byte = bytes[index]
            index += 1
            if byte == UInt8(ascii: "\"") { break }
            if byte < 0x20 { throw fail("A control character inside a string") }
            guard byte == UInt8(ascii: "\\") else { out.append(byte); continue }
            guard index < bytes.count else { throw fail("A string ends in a backslash") }
            let escape = bytes[index]
            index += 1
            switch escape {
            case UInt8(ascii: "\""): out.append(0x22)
            case UInt8(ascii: "\\"): out.append(0x5C)
            case UInt8(ascii: "/"): out.append(0x2F)
            case UInt8(ascii: "b"): out.append(0x08)
            case UInt8(ascii: "f"): out.append(0x0C)
            case UInt8(ascii: "n"): out.append(0x0A)
            case UInt8(ascii: "r"): out.append(0x0D)
            case UInt8(ascii: "t"): out.append(0x09)
            case UInt8(ascii: "u"):
                var scalar = try hex4()
                if (0xD800...0xDBFF).contains(scalar) {
                    guard index + 1 < bytes.count, bytes[index] == UInt8(ascii: "\\"), bytes[index + 1] == UInt8(ascii: "u") else {
                        throw fail("Half of a surrogate pair")
                    }
                    index += 2
                    let low = try hex4()
                    guard (0xDC00...0xDFFF).contains(low) else { throw fail("Half of a surrogate pair") }
                    scalar = 0x10000 + ((scalar - 0xD800) << 10) + (low - 0xDC00)
                }
                guard let unicode = Unicode.Scalar(scalar) else { throw fail("Not a character: \\u\(String(scalar, radix: 16))") }
                out.append(contentsOf: Array(String(Character(unicode)).utf8))
            default:
                throw fail("An unknown escape: \\\(Character(Unicode.Scalar(escape)))")
            }
        }
        return String(decoding: out, as: UTF8.self)
    }

    private mutating func hex4() throws -> UInt32 {
        guard index + 4 <= bytes.count, let value = UInt32(String(decoding: bytes[index..<(index + 4)], as: UTF8.self), radix: 16) else {
            throw fail("\\u needs four hex digits")
        }
        index += 4
        return value
    }
}

// MARK: - Expanding, converting, querying

extension DataDocument {
    struct TooLarge: Error, Equatable {}

    /// The tree with every alias replaced by what it names, and YAML merge keys
    /// (`<<`) merged — at most `DataParsing.maxExpandedNodes` nodes, so a
    /// document built to blow up does not.
    func expanded(limit: Int = DataParsing.maxExpandedNodes) -> Result<DataNode, TooLarge> {
        var budget = limit
        var visiting: Set<String> = []
        func expand(_ node: DataNode) throws -> DataNode {
            budget -= 1
            if budget < 0 { throw TooLarge() }
            switch node.value {
            case .alias(let name):
                guard let target = anchors[name], !visiting.contains(name) else {
                    return DataNode(.null, range: node.range)
                }
                visiting.insert(name)
                defer { visiting.remove(name) }
                return try expand(target)
            case .array(let items):
                var copy = node
                copy.value = .array(try items.map(expand))
                return copy
            case .object(let members):
                var out: [DataNode.Member] = []
                var merged: [DataNode.Member] = []
                for member in members {
                    let value = try expand(member.value)
                    if member.key == "<<" {
                        // A merge: the mapping it names, or each of a list of them.
                        let sources: [DataNode]
                        if case .array(let list) = value.value { sources = list } else { sources = [value] }
                        for source in sources {
                            if case .object(let more) = source.value { merged.append(contentsOf: more) }
                        }
                    } else {
                        out.append(DataNode.Member(key: member.key, value: value))
                    }
                }
                // Keys of its own win over merged ones; the first merged wins over later.
                for member in merged where !out.contains(where: { $0.key == member.key }) {
                    out.append(member)
                }
                var copy = node
                copy.value = .object(out)
                return copy
            default:
                return node
            }
        }
        do { return .success(try expand(root)) } catch { return .failure(TooLarge()) }
    }
}

extension DataNode {
    /// As a `JSONValue`, for queries and for writing JSON: a date as a string, an
    /// alias left unexpanded as null (expand the document first).
    var jsonValue: JSONValue {
        switch value {
        case .object(let members): return .object(members.map { JSONValue.Member(key: $0.key, value: $0.value.jsonValue) })
        case .array(let items): return .array(items.map(\.jsonValue))
        case .string(let text): return .string(text)
        case .number(let text):
            // TOML and YAML numbers that JSON cannot write as numbers.
            if Double(text) != nil, !text.contains("_"), !text.hasPrefix("0x"), !text.hasPrefix("0o"), !text.hasPrefix("0b"),
               !text.hasPrefix("+"), !text.lowercased().contains("inf"), !text.lowercased().contains("nan") {
                return .number(text)
            }
            return .string(text)
        case .bool(let flag): return .bool(flag)
        case .null: return .null
        case .dateTime(let text): return .string(text)
        case .alias: return .null
        }
    }

    /// The node at a JSONPath-style path as `DataOutline` writes them (`$.a[0].b`).
    func child(at path: [String]) -> DataNode? {
        var node = self
        for step in path {
            guard let next = node.children.first(where: { $0.key == step })?.node else { return nil }
            node = next
        }
        return node
    }
}

/// The tree as lines, for a view: only what is expanded is listed, and no level
/// lists more than a page of children until asked for more — a 100,000-item array
/// opens at once.
enum DataOutline {
    struct Row: Equatable {
        enum Content: Equatable {
            case node(key: String, node: DataNode)
            /// More children of `parent` than are listed; how many are not.
            case more(parent: String, remaining: Int)
        }
        /// The path of keys from the root, joined: unique, and stable across reads.
        let id: String
        let path: [String]
        let depth: Int
        let content: Content
        let isExpanded: Bool
    }

    static let pageSize = 200

    /// `expanded` holds row ids; `shown` how many children a parent lists, by id.
    static func rows(_ root: DataNode, expanded: Set<String>, shown: [String: Int] = [:], rootKey: String = "$") -> [Row] {
        var out: [Row] = []
        func visit(_ key: String, _ node: DataNode, path: [String], depth: Int) {
            let id = path.isEmpty ? rootKey : ([rootKey] + path).joined(separator: "\u{1F}")
            let isOpen = expanded.contains(id)
            out.append(Row(id: id, path: path, depth: depth, content: .node(key: key, node: node), isExpanded: isOpen))
            guard isOpen else { return }
            let children = node.children
            let limit = shown[id] ?? pageSize
            for child in children.prefix(limit) {
                visit(child.key, child.node, path: path + [child.key], depth: depth + 1)
            }
            if children.count > limit {
                out.append(Row(id: id + "\u{1F}…", path: path, depth: depth + 1, content: .more(parent: id, remaining: children.count - limit), isExpanded: false))
            }
        }
        visit(rootKey, root, path: [], depth: 0)
        return out
    }

    /// `$.items[3].name`, or `$["a key"]` for a key that is not a plain name.
    static func jsonPath(_ path: [String]) -> String {
        "$" + path.map { step in
            if step.hasPrefix("[") && step.hasSuffix("]") { return step }
            let plain = !step.isEmpty && step.allSatisfy { $0.isLetter || $0.isNumber || $0 == "_" } && !(step.first?.isNumber ?? true)
            return plain ? ".\(step)" : "[\"\(step.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "\"", with: "\\\""))\"]"
        }.joined()
    }

    /// The deepest row whose node covers byte `offset`: for a click in the source.
    static func path(covering offset: Int, in root: DataNode) -> [String] {
        var path: [String] = []
        var node = root
        while let next = node.children.first(where: { $0.node.range.contains(offset) }) {
            path.append(next.key)
            node = next.node
        }
        return path
    }
}
