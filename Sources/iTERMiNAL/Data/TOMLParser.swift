import Foundation

/// TOML 1.0, read into a `DataNode` tree in the order it was written: tables,
/// inline tables, arrays of tables and dotted keys; every string form; integers
/// in every base; floats with `inf` and `nan`; the four kinds of date and time.
/// Redefining a key or a table is an error with its line, as the spec requires.
enum TOMLParser {
    static func parse(_ text: String) -> Result<DataDocument, DataError> {
        var parser = Parser(Array(text.utf8))
        do {
            let root = try parser.document()
            return .success(DataDocument(format: .toml, root: root))
        } catch let error as DataError {
            return .failure(error)
        } catch {
            return .failure(DataError(message: "\(error)"))
        }
    }

    /// Whether `text` is a TOML integer or float, for writing TOML that reads back.
    static func isNumber(_ text: String) -> Bool {
        Parser.isNumber(text)
    }

    /// A table while the document is read. A class, so a path into the tree can
    /// be followed and added to in place.
    private final class Table {
        enum Origin { case implicit, header, dotted, inline }
        var origin: Origin
        var keys: [String] = []
        var entries: [String: Entry] = [:]
        var range: Range<Int>

        init(_ origin: Origin, range: Range<Int>) {
            self.origin = origin
            self.range = range
        }

        func node() -> DataNode {
            DataNode(.object(keys.compactMap { key in
                entries[key].map { DataNode.Member(key: key, value: $0.node()) }
            }), range: range)
        }
    }

    private enum Entry {
        case value(DataNode)
        case table(Table)
        case tables([Table], Range<Int>)

        func node() -> DataNode {
            switch self {
            case .value(let node): return node
            case .table(let table): return table.node()
            case .tables(let tables, let range): return DataNode(.array(tables.map { $0.node() }), range: range)
            }
        }
    }

    private struct Parser {
        let bytes: [UInt8]
        var index = 0

        init(_ bytes: [UInt8]) {
            self.bytes = bytes
            if bytes.starts(with: [0xEF, 0xBB, 0xBF]) { index = 3 }
        }

        func fail(_ message: String, at offset: Int? = nil) -> DataError {
            DataError(message: message, line: DataParsing.line(of: offset ?? index, in: bytes))
        }

        var current: UInt8? { index < bytes.count ? bytes[index] : nil }

        func peek(_ offset: Int) -> UInt8? {
            index + offset < bytes.count ? bytes[index + offset] : nil
        }

        mutating func skipBlanks() {
            while let byte = current, byte == 0x20 || byte == 0x09 { index += 1 }
        }

        /// A comment to the end of the line, if there is one. Control characters
        /// other than tab are not allowed in it.
        mutating func skipComment() throws {
            guard current == UInt8(ascii: "#") else { return }
            while let byte = current, byte != 0x0A {
                if byte == 0x0D, peek(1) == 0x0A { break }
                if byte < 0x20 && byte != 0x09 || byte == 0x7F { throw fail("A control character in a comment") }
                index += 1
            }
        }

        /// Blanks and a comment, then the end of the line (or of the text).
        mutating func endOfLine() throws {
            skipBlanks()
            try skipComment()
            if current == 0x0D, peek(1) == 0x0A { index += 2; return }
            if current == 0x0A { index += 1; return }
            if current == nil { return }
            throw fail("Something after a value, on the same line")
        }

        /// Blank lines, comments and whitespace, across lines.
        mutating func skipSpaceAndComments() throws {
            while let byte = current {
                if byte == 0x20 || byte == 0x09 || byte == 0x0A { index += 1 }
                else if byte == 0x0D, peek(1) == 0x0A { index += 2 }
                else if byte == UInt8(ascii: "#") { try skipComment() }
                else { break }
            }
        }

        // MARK: The document

        mutating func document() throws -> DataNode {
            let root = Table(.header, range: 0..<bytes.count)
            var current = root
            while true {
                try skipSpaceAndComments()
                guard let byte = self.current else { break }
                let start = index
                if byte == UInt8(ascii: "["), peek(1) == UInt8(ascii: "[") {
                    index += 2
                    let path = try key()
                    guard self.current == UInt8(ascii: "]"), peek(1) == UInt8(ascii: "]") else { throw fail("Expected ]] after a table name") }
                    index += 2
                    try endOfLine()
                    current = try appendTable(path, to: root, range: start..<index)
                } else if byte == UInt8(ascii: "[") {
                    index += 1
                    let path = try key()
                    guard self.current == UInt8(ascii: "]") else { throw fail("Expected ] after a table name") }
                    index += 1
                    try endOfLine()
                    current = try defineTable(path, in: root, range: start..<index)
                } else {
                    try keyValue(into: current)
                    try endOfLine()
                }
            }
            return root.node()
        }

        /// `[a.b.c]`: the table at the end of the path, made or found.
        mutating func defineTable(_ path: [String], in root: Table, range: Range<Int>) throws -> Table {
            let parent = try walk(Array(path.dropLast()), from: root, at: range.lowerBound, creating: .implicit, allowDotted: true)
            let name = path.last!
            switch parent.entries[name] {
            case nil:
                let table = Table(.header, range: range)
                parent.keys.append(name)
                parent.entries[name] = .table(table)
                return table
            case .table(let table)?:
                guard table.origin == .implicit else {
                    throw fail("The table [\(path.joined(separator: "."))] is defined twice", at: range.lowerBound)
                }
                table.origin = .header
                table.range = range
                return table
            case .value?, .tables?:
                throw fail("[\(path.joined(separator: "."))] is already a value, not a table", at: range.lowerBound)
            }
        }

        /// `[[a.b]]`: a new table at the end of the array the path names.
        mutating func appendTable(_ path: [String], to root: Table, range: Range<Int>) throws -> Table {
            let parent = try walk(Array(path.dropLast()), from: root, at: range.lowerBound, creating: .implicit, allowDotted: true)
            let name = path.last!
            let table = Table(.header, range: range)
            switch parent.entries[name] {
            case nil:
                parent.keys.append(name)
                parent.entries[name] = .tables([table], range)
            case .tables(let tables, let first)?:
                parent.entries[name] = .tables(tables + [table], first.lowerBound..<range.upperBound)
            default:
                throw fail("[[\(path.joined(separator: "."))]] names something that is not an array of tables", at: range.lowerBound)
            }
            return table
        }

        /// Follows `path` from `table`, making tables of kind `creating` where none
        /// are; through an array of tables, into its last.
        func walk(_ path: [String], from table: Table, at offset: Int, creating: Table.Origin, allowDotted: Bool) throws -> Table {
            var table = table
            for (depth, name) in path.enumerated() {
                switch table.entries[name] {
                case nil:
                    let made = Table(creating, range: offset..<offset)
                    table.keys.append(name)
                    table.entries[name] = .table(made)
                    table = made
                case .table(let existing)?:
                    if existing.origin == .inline {
                        throw fail("\(path.prefix(depth + 1).joined(separator: ".")) is an inline table, which cannot be added to", at: offset)
                    }
                    if creating == .dotted, existing.origin == .header {
                        throw fail("\(path.prefix(depth + 1).joined(separator: ".")) is a [table] already, so a dotted key cannot add to it", at: offset)
                    }
                    if !allowDotted, existing.origin == .dotted {
                        throw fail("\(path.prefix(depth + 1).joined(separator: ".")) was made by a dotted key", at: offset)
                    }
                    table = existing
                case .tables(let tables, _)?:
                    guard creating != .dotted, let last = tables.last else {
                        throw fail("\(path.prefix(depth + 1).joined(separator: ".")) is an array of tables", at: offset)
                    }
                    table = last
                case .value?:
                    throw fail("\(path.prefix(depth + 1).joined(separator: ".")) is a value, not a table", at: offset)
                }
            }
            return table
        }

        /// `a.b = value`, put into `table`.
        mutating func keyValue(into table: Table, depth: Int = 0) throws {
            let start = index
            let path = try key()
            guard current == UInt8(ascii: "=") else { throw fail("Expected = after a key") }
            index += 1
            skipBlanks()
            let value = try self.value(depth: depth)
            let parent = try walk(Array(path.dropLast()), from: table, at: start, creating: .dotted, allowDotted: true)
            let name = path.last!
            guard parent.entries[name] == nil else {
                throw fail("\(path.joined(separator: ".")) is defined twice", at: start)
            }
            parent.keys.append(name)
            if case .object = value.value, let inline = lastInline {
                parent.entries[name] = .table(inline)
                lastInline = nil
            } else {
                parent.entries[name] = .value(value)
            }
        }

        /// The table an inline `{…}` just read was built in, so it stays closed
        /// to later additions.
        var lastInline: Table?

        // MARK: Keys

        /// A dotted key: bare or quoted parts, spaces around the dots.
        mutating func key() throws -> [String] {
            var parts: [String] = []
            while true {
                skipBlanks()
                guard let byte = current else { throw fail("The text ends where a key should be") }
                if byte == UInt8(ascii: "\"") {
                    parts.append(try basicString())
                } else if byte == UInt8(ascii: "'") {
                    parts.append(try literalString())
                } else {
                    let start = index
                    while let b = current, Self.isBareKey(b) { index += 1 }
                    guard index > start else { throw fail("Expected a key") }
                    parts.append(String(decoding: bytes[start..<index], as: UTF8.self))
                }
                skipBlanks()
                if current == UInt8(ascii: ".") { index += 1; continue }
                return parts
            }
        }

        static func isBareKey(_ b: UInt8) -> Bool {
            (UInt8(ascii: "A")...UInt8(ascii: "Z")).contains(b) || (UInt8(ascii: "a")...UInt8(ascii: "z")).contains(b)
                || (UInt8(ascii: "0")...UInt8(ascii: "9")).contains(b) || b == UInt8(ascii: "_") || b == UInt8(ascii: "-")
        }

        // MARK: Values

        mutating func value(depth: Int) throws -> DataNode {
            guard depth <= DataParsing.maxDepth else { throw fail("Nested more than \(DataParsing.maxDepth) deep") }
            let start = index
            guard let byte = current else { throw fail("The text ends where a value should be") }
            switch byte {
            case UInt8(ascii: "\""):
                let text: String
                if peek(1) == UInt8(ascii: "\""), peek(2) == UInt8(ascii: "\"") { text = try multilineBasic() } else { text = try basicString() }
                return DataNode(.string(text), range: start..<index)
            case UInt8(ascii: "'"):
                let text: String
                if peek(1) == UInt8(ascii: "'"), peek(2) == UInt8(ascii: "'") { text = try multilineLiteral() } else { text = try literalString() }
                return DataNode(.string(text), range: start..<index)
            case UInt8(ascii: "["):
                index += 1
                var items: [DataNode] = []
                while true {
                    try skipSpaceAndComments()
                    if current == UInt8(ascii: "]") { index += 1; break }
                    items.append(try value(depth: depth + 1))
                    lastInline = nil
                    try skipSpaceAndComments()
                    if current == UInt8(ascii: ",") { index += 1; continue }
                    if current == UInt8(ascii: "]") { index += 1; break }
                    throw fail("Expected , or ] in an array")
                }
                return DataNode(.array(items), range: start..<index)
            case UInt8(ascii: "{"):
                index += 1
                let table = Table(.inline, range: start..<start)
                skipBlanks()
                if current == UInt8(ascii: "}") {
                    index += 1
                } else {
                    while true {
                        // Built as a header table so its own dotted keys can fill
                        // it; closed once it is done.
                        table.origin = .header
                        try keyValue(into: table, depth: depth + 1)
                        table.origin = .inline
                        skipBlanks()
                        if current == UInt8(ascii: ",") {
                            index += 1
                            skipBlanks()
                            if current == UInt8(ascii: "}") { throw fail("A comma before } in an inline table") }
                            continue
                        }
                        if current == UInt8(ascii: "}") { index += 1; break }
                        throw fail("Expected , or } in an inline table (it is on one line)")
                    }
                }
                table.origin = .inline
                table.range = start..<index
                lastInline = table
                return table.node()
            case UInt8(ascii: "t"):
                try word("true")
                return DataNode(.bool(true), range: start..<index)
            case UInt8(ascii: "f"):
                try word("false")
                return DataNode(.bool(false), range: start..<index)
            default:
                return try scalar(start: start)
            }
        }

        mutating func word(_ text: String) throws {
            let expected = Array(text.utf8)
            guard index + expected.count <= bytes.count, Array(bytes[index..<(index + expected.count)]) == expected else {
                throw fail("Not a value")
            }
            index += expected.count
        }

        /// A number, or a date or time.
        mutating func scalar(start: Int) throws -> DataNode {
            func ends(_ b: UInt8) -> Bool {
                b == 0x20 || b == 0x09 || b == 0x0A || b == 0x0D || b == UInt8(ascii: ",") || b == UInt8(ascii: "]")
                    || b == UInt8(ascii: "}") || b == UInt8(ascii: "#")
            }
            while let b = current, !ends(b) { index += 1 }
            var token = String(decoding: bytes[start..<index], as: UTF8.self)
            // A date, a space, then a time: one value.
            if Self.isDate(token), current == 0x20, let a = peek(1), let b = peek(2), peek(3) == UInt8(ascii: ":"),
               (0x30...0x39).contains(a), (0x30...0x39).contains(b) {
                index += 1
                while let b = current, !ends(b) { index += 1 }
                token = String(decoding: bytes[start..<index], as: UTF8.self)
            }
            if Self.isDateTime(token) { return DataNode(.dateTime(token), range: start..<index) }
            if Self.isNumber(token) { return DataNode(.number(token), range: start..<index) }
            throw fail("Not a value: \(token.prefix(40))", at: start)
        }

        // MARK: Numbers, dates

        static func isNumber(_ t: String) -> Bool {
            if ["inf", "+inf", "-inf", "nan", "+nan", "-nan"].contains(t) { return true }
            for (prefix, digits) in [("0x", "0123456789abcdefABCDEF"), ("0o", "01234567"), ("0b", "01")] where t.hasPrefix(prefix) {
                return underscored(String(t.dropFirst(2)), allowed: Set(digits))
            }
            var body = Substring(t)
            if body.first == "+" || body.first == "-" { body = body.dropFirst() }
            let decimal = Set("0123456789")
            var mantissa = body
            var exponent: Substring?
            if let e = body.firstIndex(where: { $0 == "e" || $0 == "E" }) {
                mantissa = body[..<e]
                var rest = body[body.index(after: e)...]
                if rest.first == "+" || rest.first == "-" { rest = rest.dropFirst() }
                exponent = rest
            }
            let parts = mantissa.split(separator: ".", omittingEmptySubsequences: false)
            guard parts.count <= 2, let whole = parts.first, underscored(String(whole), allowed: decimal) else { return false }
            if whole.count > 1, whole.first == "0" { return false }
            if parts.count == 2, !underscored(String(parts[1]), allowed: decimal) { return false }
            if let exponent, !underscored(String(exponent), allowed: decimal) { return false }
            return true
        }

        /// Digits from `allowed`, with single underscores only between digits.
        static func underscored(_ text: String, allowed: Set<Character>) -> Bool {
            guard let first = text.first, let last = text.last, first != "_", last != "_", !text.contains("__") else { return false }
            return text.allSatisfy { $0 == "_" || allowed.contains($0) }
        }

        static func isDate(_ t: String) -> Bool {
            let c = Array(t)
            guard c.count == 10, c[4] == "-", c[7] == "-",
                  let month = Int(String(c[5...6])), let day = Int(String(c[8...9])), Int(String(c[0...3])) != nil else { return false }
            return (1...12).contains(month) && (1...31).contains(day)
        }

        static func isTime(_ t: Substring) -> Bool {
            let c = Array(t)
            guard c.count >= 8, c[2] == ":", c[5] == ":",
                  let h = Int(String(c[0...1])), let m = Int(String(c[3...4])), let s = Int(String(c[6...7])),
                  h < 24, m < 60, s <= 60 else { return false }
            if c.count == 8 { return true }
            return c[8] == "." && c.count > 9 && c[9...].allSatisfy(\.isNumber)
        }

        static func isDateTime(_ t: String) -> Bool {
            if isDate(t) { return true }
            if isTime(Substring(t)) { return true }
            guard t.count > 11 else { return false }
            let datePart = String(t.prefix(10))
            let separator = t[t.index(t.startIndex, offsetBy: 10)]
            guard isDate(datePart), separator == "T" || separator == "t" || separator == " " else { return false }
            var time = t.dropFirst(11)
            if time.hasSuffix("Z") || time.hasSuffix("z") {
                time = time.dropLast()
            } else if time.count > 6, let sign = time.dropLast(5).last, sign == "+" || sign == "-" {
                let offset = Array(time.suffix(5))
                guard offset[2] == ":", let oh = Int(String(offset[0...1])), let om = Int(String(offset[3...4])), oh < 24, om < 60 else { return false }
                time = time.dropLast(6)
            }
            return isTime(time)
        }

        // MARK: Strings

        mutating func basicString() throws -> String {
            index += 1
            var out: [UInt8] = []
            while true {
                guard let byte = current else { throw fail("A string is not closed") }
                if byte == 0x0A || byte == 0x0D { throw fail("A string in \" ends at the end of its line") }
                index += 1
                if byte == UInt8(ascii: "\"") { return String(decoding: out, as: UTF8.self) }
                if byte == UInt8(ascii: "\\") { try escape(into: &out); continue }
                if byte < 0x20 && byte != 0x09 || byte == 0x7F { throw fail("A control character in a string") }
                out.append(byte)
            }
        }

        mutating func multilineBasic() throws -> String {
            index += 3
            if current == 0x0D, peek(1) == 0x0A { index += 2 } else if current == 0x0A { index += 1 }
            var out: [UInt8] = []
            while true {
                guard let byte = current else { throw fail("A \"\"\" string is not closed") }
                if byte == UInt8(ascii: "\""), peek(1) == UInt8(ascii: "\""), peek(2) == UInt8(ascii: "\"") {
                    var quotes = 3
                    while peek(quotes) == UInt8(ascii: "\""), quotes < 5 { quotes += 1 }
                    out.append(contentsOf: Array(repeating: UInt8(ascii: "\""), count: quotes - 3))
                    index += quotes
                    return String(decoding: out, as: UTF8.self)
                }
                index += 1
                if byte == UInt8(ascii: "\\") {
                    // A backslash at the end of a line takes the line break and
                    // the whitespace after it away.
                    var look = index
                    while look < bytes.count, bytes[look] == 0x20 || bytes[look] == 0x09 { look += 1 }
                    if look < bytes.count, bytes[look] == 0x0A || (bytes[look] == 0x0D && look + 1 < bytes.count && bytes[look + 1] == 0x0A) {
                        index = look
                        while let b = current, b == 0x20 || b == 0x09 || b == 0x0A || b == 0x0D { index += 1 }
                        continue
                    }
                    try escape(into: &out)
                    continue
                }
                if byte < 0x20 && byte != 0x09 && byte != 0x0A && byte != 0x0D || byte == 0x7F {
                    throw fail("A control character in a string")
                }
                out.append(byte)
            }
        }

        mutating func escape(into out: inout [UInt8]) throws {
            guard let e = current else { throw fail("A string ends in a backslash") }
            index += 1
            switch e {
            case UInt8(ascii: "b"): out.append(0x08)
            case UInt8(ascii: "t"): out.append(0x09)
            case UInt8(ascii: "n"): out.append(0x0A)
            case UInt8(ascii: "f"): out.append(0x0C)
            case UInt8(ascii: "r"): out.append(0x0D)
            case UInt8(ascii: "\""): out.append(0x22)
            case UInt8(ascii: "\\"): out.append(0x5C)
            case UInt8(ascii: "u"), UInt8(ascii: "U"):
                let count = e == UInt8(ascii: "u") ? 4 : 8
                guard index + count <= bytes.count,
                      let value = UInt32(String(decoding: bytes[index..<(index + count)], as: UTF8.self), radix: 16),
                      let scalar = Unicode.Scalar(value) else { throw fail("\\\(Character(Unicode.Scalar(e))) needs \(count) hex digits of a character") }
                index += count
                out.append(contentsOf: Array(String(Character(scalar)).utf8))
            default:
                throw fail("An unknown escape: \\\(Character(Unicode.Scalar(e)))")
            }
        }

        mutating func literalString() throws -> String {
            index += 1
            let start = index
            while let byte = current, byte != UInt8(ascii: "'") {
                if byte == 0x0A || byte == 0x0D { throw fail("A string in ' ends at the end of its line") }
                if byte < 0x20 && byte != 0x09 || byte == 0x7F { throw fail("A control character in a string") }
                index += 1
            }
            guard current == UInt8(ascii: "'") else { throw fail("A string is not closed") }
            let text = String(decoding: bytes[start..<index], as: UTF8.self)
            index += 1
            return text
        }

        mutating func multilineLiteral() throws -> String {
            index += 3
            if current == 0x0D, peek(1) == 0x0A { index += 2 } else if current == 0x0A { index += 1 }
            let start = index
            while true {
                guard let byte = current else { throw fail("A ''' string is not closed") }
                if byte == UInt8(ascii: "'"), peek(1) == UInt8(ascii: "'"), peek(2) == UInt8(ascii: "'") {
                    var quotes = 3
                    while peek(quotes) == UInt8(ascii: "'"), quotes < 5 { quotes += 1 }
                    let text = String(decoding: bytes[start..<(index + quotes - 3)], as: UTF8.self)
                    index += quotes
                    return text
                }
                if byte < 0x20 && byte != 0x09 && byte != 0x0A && byte != 0x0D || byte == 0x7F {
                    throw fail("A control character in a string")
                }
                index += 1
            }
        }
    }
}
