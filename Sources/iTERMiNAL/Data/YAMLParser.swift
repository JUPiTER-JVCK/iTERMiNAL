import Foundation

/// YAML 1.2 — the parts configuration files use — read into a `DataNode` tree:
/// block mappings and sequences (the compact `- key: value` form included),
/// flow `[…]` and `{…}` across lines, plain, quoted, literal (`|`) and folded
/// (`>`) scalars with their chomping and indentation indicators, comments,
/// several documents, anchors and aliases, merge keys, and tags, which are shown
/// and not interpreted beyond the core schema's.
///
/// Plain scalars are typed by the core schema: `null` and `~`, `true` and
/// `false`, integers and floats; `yes`, `on` and the rest are strings, as YAML
/// 1.2 has them. Aliases are kept by reference (`DataNode.Value.alias`) and
/// expanded only on demand, under `DataParsing.maxExpandedNodes`.
///
/// What it does not read — complex keys (`? `), a tab used to indent — is an
/// error with its line, never misread.
enum YAMLParser {
    static func parse(_ text: String) -> Result<DataDocument, DataError> {
        var parser = Parser(text)
        do {
            let root = try parser.stream()
            return .success(DataDocument(format: .yaml, root: root, anchors: parser.anchors, notes: parser.notes))
        } catch let error as DataError {
            return .failure(error)
        } catch {
            return .failure(DataError(message: "\(error)"))
        }
    }

    /// What a plain scalar is, by YAML 1.2's core schema — for writing YAML that
    /// reads back the same.
    static func resolve(_ text: String) -> DataNode.Value {
        Parser.resolvePlain(text)
    }

    private struct Line {
        /// Counting from 1.
        let number: Int
        /// Spaces before the content.
        let indent: Int
        /// The content after the indent, with a trailing comment taken off.
        let text: String
        /// The line as it is, after its indent.
        let raw: String
        /// Byte offset of the line's start, and of the content.
        let start: Int
        let contentStart: Int
        let end: Int

        var isBlank: Bool { text.isEmpty }
    }

    private struct Parser {
        var lines: [Line] = []
        var index = 0
        var anchors: [String: DataNode] = [:]
        var notes: [String] = []
        let total: Int

        init(_ text: String) {
            var offset = 0
            var number = 1
            var all: [Line] = []
            let bytes = Array(text.utf8)
            total = bytes.count
            var start = 0
            while start <= bytes.count {
                var end = start
                while end < bytes.count, bytes[end] != 0x0A { end += 1 }
                var lineBytes = Array(bytes[start..<end])
                if lineBytes.last == 0x0D { lineBytes.removeLast() }
                var indent = 0
                while indent < lineBytes.count, lineBytes[indent] == 0x20 { indent += 1 }
                let rawText = String(decoding: lineBytes[indent...], as: UTF8.self)
                all.append(Line(
                    number: number, indent: indent, text: Self.stripComment(rawText), raw: rawText,
                    start: start, contentStart: start + indent, end: end
                ))
                number += 1
                start = end + 1
                offset = start
            }
            _ = offset
            lines = all
        }

        /// The line without a comment: `#` after a space or at the start, outside quotes.
        static func stripComment(_ text: String) -> String {
            var inSingle = false, inDouble = false
            var previous: Character = " "
            var result = ""
            var escaped = false
            for c in text {
                if inDouble {
                    if escaped { escaped = false } else if c == "\\" { escaped = true } else if c == "\"" { inDouble = false }
                } else if inSingle {
                    if c == "'" { inSingle = false }
                } else if c == "#" && (previous == " " || previous == "\t" || result.isEmpty) {
                    break
                } else if c == "\"" {
                    inDouble = true
                } else if c == "'" {
                    inSingle = true
                }
                result.append(c)
                previous = c
            }
            while result.last == " " || result.last == "\t" { result.removeLast() }
            return result
        }

        func fail(_ message: String, line: Int? = nil) -> DataError {
            DataError(message: message, line: line ?? (index < lines.count ? lines[index].number : lines.last?.number))
        }

        mutating func skipBlank() {
            while index < lines.count, lines[index].isBlank { index += 1 }
        }

        // MARK: Documents

        mutating func stream() throws -> DataNode {
            var documents: [DataNode] = []
            var started = false
            while true {
                skipBlank()
                guard index < lines.count else { break }
                let line = lines[index]
                if line.indent == 0, line.text.hasPrefix("%") {
                    if !line.text.hasPrefix("%YAML") { notes.append("A \(line.text.split(separator: " ").first ?? "") directive, which is not read") }
                    index += 1
                    continue
                }
                if line.indent == 0, line.text == "..." { index += 1; started = false; continue }
                if line.indent == 0, line.text == "---" || line.text.hasPrefix("--- ") {
                    let rest = line.text == "---" ? "" : String(line.text.dropFirst(4))
                    index += 1
                    if documents.isEmpty && !started { started = true }
                    if !rest.isEmpty {
                        documents.append(try inlineValue(rest, line: line, offset: line.contentStart + 4, parentIndent: -1, depth: 0))
                    } else {
                        documents.append(try document())
                    }
                    continue
                }
                documents.append(try document())
            }
            if documents.isEmpty { return DataNode(.null, range: 0..<0) }
            if documents.count == 1 { return documents[0] }
            notes.append("\(documents.count) documents, shown as a list")
            return DataNode(.array(documents), range: 0..<total)
        }

        mutating func document() throws -> DataNode {
            skipBlank()
            guard index < lines.count, !isDocumentMarker(lines[index]) else {
                let at = index < lines.count ? lines[index].start : total
                return DataNode(.null, range: at..<at)
            }
            return try block(parentIndent: -1, depth: 0)
        }

        func isDocumentMarker(_ line: Line) -> Bool {
            line.indent == 0 && (line.text == "---" || line.text.hasPrefix("--- ") || line.text == "...")
        }

        // MARK: Blocks

        /// The node starting at the next non-blank line, which must be indented
        /// more than `parentIndent`.
        mutating func block(parentIndent: Int, depth: Int) throws -> DataNode {
            guard depth <= DataParsing.maxDepth else { throw fail("Nested more than \(DataParsing.maxDepth) deep") }
            skipBlank()
            guard index < lines.count, !isDocumentMarker(lines[index]) else {
                let at = index < lines.count ? lines[index].start : total
                return DataNode(.null, range: at..<at)
            }
            let line = lines[index]
            if line.raw.hasPrefix("\t") { throw fail("A tab used to indent, which YAML does not allow") }
            guard line.indent > parentIndent else {
                let at = line.start
                return DataNode(.null, range: at..<at)
            }
            if line.text == "-" || line.text.hasPrefix("- ") {
                return try sequence(indent: line.indent, depth: depth)
            }
            if line.text.hasPrefix("? ") || line.text == "?" {
                throw fail("A complex mapping key (? ), which is not read")
            }
            if mappingKey(in: line.text) != nil {
                return try mapping(indent: line.indent, depth: depth)
            }
            index += 1
            return try inlineValue(line.text, line: line, offset: line.contentStart, parentIndent: parentIndent, depth: depth)
        }

        mutating func sequence(indent: Int, depth: Int) throws -> DataNode {
            var items: [DataNode] = []
            let start = lines[index].start
            var end = start
            while true {
                skipBlank()
                guard index < lines.count, !isDocumentMarker(lines[index]) else { break }
                let line = lines[index]
                guard line.indent == indent, line.text == "-" || line.text.hasPrefix("- ") else {
                    if line.indent > indent { throw fail("Expected another - item at this indent") }
                    break
                }
                let rest = line.text == "-" ? "" : String(line.text.dropFirst(2))
                let restRaw = line.raw == "-" ? "" : String(line.raw.dropFirst(2))
                let spaces = restRaw.prefix { $0 == " " }.count
                let content = String(rest.drop { $0 == " " })
                if content.isEmpty {
                    index += 1
                    items.append(try block(parentIndent: indent, depth: depth + 1))
                } else {
                    // The item's content starts a node of its own, at its column:
                    // `- key: value` is a mapping indented to `key`.
                    let column = indent + 2 + spaces
                    lines[index] = Line(
                        number: line.number, indent: column, text: content, raw: String(restRaw.dropFirst(spaces)),
                        start: line.start, contentStart: line.contentStart + 2 + spaces, end: line.end
                    )
                    items.append(try block(parentIndent: indent, depth: depth + 1))
                }
                end = index > 0 ? lines[index - 1].end : end
            }
            return DataNode(.array(items), range: start..<max(end, start))
        }

        mutating func mapping(indent: Int, depth: Int) throws -> DataNode {
            var members: [DataNode.Member] = []
            let start = lines[index].start
            var end = start
            while true {
                skipBlank()
                guard index < lines.count, !isDocumentMarker(lines[index]) else { break }
                let line = lines[index]
                if line.raw.hasPrefix("\t") { throw fail("A tab used to indent, which YAML does not allow") }
                guard line.indent == indent else {
                    if line.indent > indent { throw fail("This line is indented more than the keys around it") }
                    break
                }
                if line.text.hasPrefix("? ") || line.text == "?" { throw fail("A complex mapping key (? ), which is not read") }
                if line.text == "-" || line.text.hasPrefix("- ") { break }
                guard let (key, valueText, valueOffset) = mappingKey(in: line.text) else {
                    throw fail("Expected key: value")
                }
                if members.contains(where: { $0.key == key }) { throw fail("The key \(key) is there twice") }
                index += 1
                let value: DataNode
                if valueText.isEmpty || isPropertiesOnly(valueText) {
                    // The value is the block below: more indented, or a sequence
                    // at the same indent, which YAML allows for a mapping's value.
                    skipBlank()
                    let next = index < lines.count ? lines[index] : nil
                    var node: DataNode
                    if let next, next.indent == indent, next.text == "-" || next.text.hasPrefix("- ") {
                        node = try sequence(indent: indent, depth: depth + 1)
                    } else if let next, next.indent > indent, !isDocumentMarker(next) {
                        node = try block(parentIndent: indent, depth: depth + 1)
                    } else {
                        let at = line.contentStart + valueOffset
                        node = DataNode(.null, range: at..<at)
                    }
                    if !valueText.isEmpty { node = try applyProperties(valueText, to: node, line: line) }
                    value = node
                } else {
                    value = try inlineValue(valueText, line: line, offset: line.contentStart + valueOffset, parentIndent: indent, depth: depth + 1)
                }
                members.append(DataNode.Member(key: key, value: value))
                end = index > 0 ? lines[index - 1].end : end
            }
            return DataNode(.object(members), range: start..<max(end, start))
        }

        /// `key: value` → the key, the value text, and where the value starts in
        /// the line. Nil when the line is not a mapping entry.
        func mappingKey(in text: String) -> (String, String, Int)? {
            let chars = Array(text)
            guard let first = chars.first else { return nil }
            var keyEnd: Int
            var key: String
            if first == "\"" || first == "'" {
                var i = 1
                var out = ""
                while i < chars.count {
                    if first == "'" && chars[i] == "'" {
                        if i + 1 < chars.count && chars[i + 1] == "'" { out.append("'"); i += 2; continue }
                        break
                    }
                    if first == "\"" && chars[i] == "\\" && i + 1 < chars.count {
                        out.append(Self.unescape(chars[i + 1]) ?? chars[i + 1])
                        i += 2
                        continue
                    }
                    if first == "\"" && chars[i] == "\"" { break }
                    out.append(chars[i])
                    i += 1
                }
                guard i < chars.count else { return nil }
                var j = i + 1
                while j < chars.count && chars[j] == " " { j += 1 }
                guard j < chars.count, chars[j] == ":", j + 1 == chars.count || chars[j + 1] == " " else { return nil }
                key = out
                keyEnd = j
            } else {
                guard !"[{&*!|>%@`".contains(first) || (first == "&" && false) else { return nil }
                var i = 0
                var found: Int?
                while i < chars.count {
                    if chars[i] == ":" && (i + 1 == chars.count || chars[i + 1] == " ") { found = i; break }
                    i += 1
                }
                guard let colon = found else { return nil }
                key = String(chars[..<colon]).trimmingCharacters(in: .whitespaces)
                guard !key.isEmpty else { return nil }
                keyEnd = colon
            }
            var valueStart = keyEnd + 1
            while valueStart < chars.count && chars[valueStart] == " " { valueStart += 1 }
            let value = String(chars[valueStart...])
            let offset = String(chars[..<valueStart]).utf8.count
            return (key, value, offset)
        }

        /// Only `&anchor` and `!tag`, with no value after them.
        func isPropertiesOnly(_ text: String) -> Bool {
            text.split(separator: " ").allSatisfy { $0.hasPrefix("&") || $0.hasPrefix("!") }
        }

        mutating func applyProperties(_ text: String, to node: DataNode, line: Line) throws -> DataNode {
            var node = node
            for word in text.split(separator: " ") {
                if word.hasPrefix("&") {
                    let name = String(word.dropFirst())
                    guard !name.isEmpty else { throw fail("An anchor with no name", line: line.number) }
                    node.anchor = name
                } else if word.hasPrefix("!") {
                    node.tag = String(word)
                }
            }
            if let anchor = node.anchor { anchors[anchor] = node }
            return node
        }

        // MARK: Values on a line

        /// A value that starts on `line` at `offset`: properties, then an alias, a
        /// flow collection, a block scalar, a quoted or a plain scalar.
        mutating func inlineValue(_ text: String, line: Line, offset: Int, parentIndent: Int, depth: Int) throws -> DataNode {
            guard depth <= DataParsing.maxDepth else { throw fail("Nested more than \(DataParsing.maxDepth) deep") }
            var rest = Substring(text)
            var anchor: String?
            var tag: String?
            var consumed = 0
            while let first = rest.first, first == "&" || first == "!" {
                let word = rest.prefix { $0 != " " }
                if first == "&" { anchor = String(word.dropFirst()) } else { tag = String(word) }
                let after = rest.dropFirst(word.count)
                let spaces = after.prefix { $0 == " " }.count
                consumed += word.utf8.count + spaces
                rest = after.dropFirst(spaces)
            }
            let valueOffset = offset + consumed
            var node: DataNode
            if rest.isEmpty {
                node = try block(parentIndent: parentIndent, depth: depth + 1)
            } else if rest.first == "*" {
                let name = String(rest.dropFirst()).trimmingCharacters(in: .whitespaces)
                guard !name.isEmpty, !name.contains(" ") else { throw fail("An alias with no name", line: line.number) }
                guard anchors[name] != nil else { throw fail("*\(name) names no anchor before it", line: line.number) }
                node = DataNode(.alias(name), range: valueOffset..<(valueOffset + rest.utf8.count))
            } else if rest.first == "[" || rest.first == "{" {
                node = try flow(String(rest), line: line, offset: valueOffset, parentIndent: parentIndent, depth: depth)
            } else if rest.first == "|" || rest.first == ">" {
                node = try blockScalar(String(rest), line: line, offset: valueOffset, parentIndent: parentIndent)
            } else if rest.first == "\"" || rest.first == "'" {
                node = try quoted(String(rest), line: line, offset: valueOffset, parentIndent: parentIndent)
            } else {
                node = plain(String(rest), line: line, offset: valueOffset, parentIndent: parentIndent, tag: tag)
            }
            if let tag {
                node.tag = tag
                node = Self.retype(node, tag: tag)
            }
            if let anchor {
                guard !anchor.isEmpty else { throw fail("An anchor with no name", line: line.number) }
                node.anchor = anchor
                anchors[anchor] = node
            }
            return node
        }

        /// The core schema's own tags change the type; any other is a label.
        static func retype(_ node: DataNode, tag: String) -> DataNode {
            var node = node
            let text: String?
            switch node.value {
            case .string(let t), .number(let t): text = t
            case .bool(let b): text = b ? "true" : "false"
            case .null: text = ""
            default: text = nil
            }
            guard let text else { return node }
            switch tag {
            case "!!str": node.value = .string(text)
            case "!!int", "!!float": if Double(text) != nil || resolvePlain(text) == .number(text) { node.value = .number(text) }
            case "!!bool": if case .bool = resolvePlain(text) { node.value = resolvePlain(text) }
            case "!!null": node.value = .null
            default: break
            }
            return node
        }

        /// A plain scalar, folded with the lines that continue it: lines indented
        /// more than the parent's, up to a blank line or one that starts something.
        mutating func plain(_ first: String, line: Line, offset: Int, parentIndent: Int, tag: String?) -> DataNode {
            var text = first
            var end = offset + first.utf8.count
            var blanks = 0
            while index < lines.count {
                let next = lines[index]
                if next.isBlank { blanks += 1; index += 1; continue }
                guard next.indent > parentIndent, !isDocumentMarker(next), mappingKey(in: next.text) == nil,
                      !(next.text == "-" || next.text.hasPrefix("- ")), next.raw.first != "#" else {
                    // The blank lines belong to what comes next.
                    index -= blanks
                    break
                }
                text += blanks > 0 ? String(repeating: "\n", count: blanks) : " "
                text += next.text
                blanks = 0
                end = next.contentStart + next.text.utf8.count
                index += 1
            }
            if index == lines.count { index -= blanks; index = max(index, 0) }
            let range = offset..<max(end, offset)
            if tag == "!!str" { return DataNode(.string(text), range: range) }
            return DataNode(Self.resolvePlain(text), range: range)
        }

        /// What a plain scalar is, by YAML 1.2's core schema.
        static func resolvePlain(_ text: String) -> DataNode.Value {
            switch text {
            case "", "~", "null", "Null", "NULL": return .null
            case "true", "True", "TRUE": return .bool(true)
            case "false", "False", "FALSE": return .bool(false)
            case ".inf", ".Inf", ".INF", "+.inf", "+.Inf", "+.INF", "-.inf", "-.Inf", "-.INF", ".nan", ".NaN", ".NAN":
                return .number(text)
            default: break
            }
            let chars = Array(text)
            func digits(_ s: ArraySlice<Character>, _ set: Set<Character>) -> Bool { !s.isEmpty && s.allSatisfy(set.contains) }
            let decimal = Set("0123456789")
            if text.hasPrefix("0o"), digits(chars[2...], Set("01234567")) { return .number(text) }
            if text.hasPrefix("0x"), digits(chars[2...], Set("0123456789abcdefABCDEF")) { return .number(text) }
            var body = chars[...]
            if body.first == "-" || body.first == "+" { body = body.dropFirst() }
            if digits(body, decimal) { return .number(text) }
            // [0-9]*(\.[0-9]*)?([eE][-+]?[0-9]+)? with a digit somewhere before e.
            var mantissa = body
            if let e = body.firstIndex(where: { $0 == "e" || $0 == "E" }) {
                mantissa = body[..<e]
                var exponent = body[(e + 1)...]
                if exponent.first == "-" || exponent.first == "+" { exponent = exponent.dropFirst() }
                guard digits(exponent, decimal) else { return .string(text) }
            }
            let parts = mantissa.split(separator: ".", omittingEmptySubsequences: false)
            if parts.count <= 2, parts.joined().contains(where: decimal.contains),
               parts.allSatisfy({ $0.allSatisfy(decimal.contains) }), mantissa.count > 0,
               parts.count == 2 || mantissa.count != body.count {
                return .number(text)
            }
            return .string(text)
        }

        /// `"…"` or `'…'`, on this line or carried over the next ones.
        mutating func quoted(_ first: String, line: Line, offset: Int, parentIndent: Int) throws -> DataNode {
            let quote = first.first!
            var source = String(first.dropFirst())
            var lineNumber = line.number
            var end = offset
            while true {
                if let close = Self.closingQuote(in: source, quote: quote) {
                    let inside = String(source[..<close])
                    let after = source[source.index(after: close)...].trimmingCharacters(in: .whitespaces)
                    guard after.isEmpty else { throw fail("Something after a quoted value", line: lineNumber) }
                    end = (index > 0 && lineNumber != line.number ? lines[index - 1].contentStart : offset) + 1
                    let text = quote == "'" ? inside.replacingOccurrences(of: "''", with: "'") : try Self.unescapeDouble(inside, line: lineNumber)
                    return DataNode(.string(text), range: offset..<max(end, offset + first.utf8.count))
                }
                // Carried over: a line break is a space, a blank line a newline.
                guard index < lines.count, !isDocumentMarker(lines[index]) else {
                    throw fail("A quoted value is not closed", line: line.number)
                }
                let next = lines[index]
                index += 1
                lineNumber = next.number
                if next.raw.trimmingCharacters(in: .whitespaces).isEmpty {
                    source = source.trimmingTrailingSpaces() + "\n"
                } else {
                    source = source.trimmingTrailingSpaces()
                    if !source.hasSuffix("\n") { source += " " }
                    source += next.raw.trimmingCharacters(in: .whitespaces)
                }
            }
        }

        static func closingQuote(in text: String, quote: Character) -> String.Index? {
            var i = text.startIndex
            while i < text.endIndex {
                let c = text[i]
                if quote == "\"" && c == "\\" {
                    i = text.index(after: i)
                    if i < text.endIndex { i = text.index(after: i) }
                    continue
                }
                if c == quote {
                    let next = text.index(after: i)
                    if quote == "'", next < text.endIndex, text[next] == "'" { i = text.index(after: next); continue }
                    return i
                }
                i = text.index(after: i)
            }
            return nil
        }

        static func unescape(_ c: Character) -> Character? {
            switch c {
            case "n": return "\n"
            case "t": return "\t"
            case "r": return "\r"
            case "0": return "\0"
            case "\"": return "\""
            case "\\": return "\\"
            case "/": return "/"
            case " ": return " "
            case "e": return "\u{1B}"
            case "a": return "\u{07}"
            case "b": return "\u{08}"
            default: return nil
            }
        }

        static func unescapeDouble(_ text: String, line: Int) throws -> String {
            var out = ""
            var chars = text.makeIterator()
            while let c = chars.next() {
                guard c == "\\" else { out.append(c); continue }
                guard let e = chars.next() else { throw DataError(message: "A string ends in a backslash", line: line) }
                if let simple = unescape(e) { out.append(simple); continue }
                let count: Int
                switch e {
                case "x": count = 2
                case "u": count = 4
                case "U": count = 8
                default: throw DataError(message: "An unknown escape: \\\(e)", line: line)
                }
                var hex = ""
                for _ in 0..<count { if let h = chars.next() { hex.append(h) } }
                guard hex.count == count, let value = UInt32(hex, radix: 16), let scalar = Unicode.Scalar(value) else {
                    throw DataError(message: "\\\(e) needs \(count) hex digits of a character", line: line)
                }
                out.append(Character(scalar))
            }
            return out
        }

        /// `|` or `>`, with `+`/`-` and an indentation digit in either order, then
        /// the lines indented under it.
        mutating func blockScalar(_ header: String, line: Line, offset: Int, parentIndent: Int) throws -> DataNode {
            let literal = header.first == "|"
            var chomp: Character = " "
            var explicit: Int?
            for c in header.dropFirst() {
                if c == "+" || c == "-" { chomp = c } else if let d = c.wholeNumberValue, d > 0 { explicit = d } else if c == " " { break } else {
                    throw fail("Not a block scalar header: \(header)", line: line.number)
                }
            }
            var body: [Line] = []
            var contentIndent = explicit.map { max(parentIndent, 0) + $0 }
            while index < lines.count {
                let next = lines[index]
                let empty = next.raw.trimmingCharacters(in: .whitespaces).isEmpty
                if empty { body.append(next); index += 1; continue }
                if contentIndent == nil {
                    guard next.indent > parentIndent else { break }
                    contentIndent = next.indent
                }
                guard next.indent >= contentIndent!, !isDocumentMarker(next) else { break }
                body.append(next)
                index += 1
            }
            // Trailing blank lines belong to the scalar only for chomping.
            var trailing = 0
            while let last = body.last, last.raw.trimmingCharacters(in: .whitespaces).isEmpty {
                body.removeLast()
                trailing += 1
            }
            let indent = contentIndent ?? 0
            let rows: [String] = body.map { l in
                l.raw.trimmingCharacters(in: .whitespaces).isEmpty ? "" : String(repeating: " ", count: max(0, l.indent - indent)) + l.raw
            }
            var text: String
            if literal {
                text = rows.joined(separator: "\n")
            } else {
                text = ""
                var previousWasText = false
                for row in rows {
                    let moreIndented = row.hasPrefix(" ")
                    if row.isEmpty {
                        text += "\n"
                        previousWasText = false
                    } else if previousWasText && !moreIndented {
                        text += " " + row
                    } else {
                        if !text.isEmpty && !text.hasSuffix("\n") { text += "\n" }
                        text += row
                        previousWasText = !moreIndented
                    }
                }
            }
            if !rows.isEmpty {
                switch chomp {
                case "-": break
                case "+": text += "\n" + String(repeating: "\n", count: trailing)
                default: text += "\n"
                }
            }
            index -= 0
            let end = body.last?.end ?? (offset + header.utf8.count)
            return DataNode(.string(text), range: offset..<end)
        }

        // MARK: Flow collections

        /// `[…]` or `{…}`, gathered across lines until its brackets close.
        mutating func flow(_ first: String, line: Line, offset: Int, parentIndent: Int, depth: Int) throws -> DataNode {
            var source = first
            var lastLine = line
            while !Self.balanced(source) {
                guard index < lines.count, !isDocumentMarker(lines[index]) else {
                    throw fail("A [ or { is not closed", line: line.number)
                }
                lastLine = lines[index]
                source += " " + lines[index].text
                index += 1
            }
            var reader = FlowReader(Array(source), line: line.number, offset: offset, depthLimit: DataParsing.maxDepth - depth)
            var node = try reader.value(depth: 0)
            reader.skipSpaces()
            guard reader.atEnd else { throw fail("Something after a [ ] or { } value", line: lastLine.number) }
            // Aliases inside must name anchors already seen.
            try checkAliases(node, line: line.number)
            node.range = offset..<max(lastLine.contentStart + lastLine.text.utf8.count, offset)
            return node
        }

        func checkAliases(_ node: DataNode, line: Int) throws {
            if case .alias(let name) = node.value, anchors[name] == nil {
                throw fail("*\(name) names no anchor before it", line: line)
            }
            for child in node.children { try checkAliases(child.node, line: line) }
        }

        static func balanced(_ text: String) -> Bool {
            var level = 0
            var inSingle = false, inDouble = false, escaped = false
            for c in text {
                if inDouble { if escaped { escaped = false } else if c == "\\" { escaped = true } else if c == "\"" { inDouble = false }; continue }
                if inSingle { if c == "'" { inSingle = false }; continue }
                switch c {
                case "\"": inDouble = true
                case "'": inSingle = true
                case "[", "{": level += 1
                case "]", "}": level -= 1
                default: break
                }
            }
            return level <= 0 && !inSingle && !inDouble
        }
    }

    /// A flow collection's text, read into nodes. Its nodes' ranges are the
    /// collection's own; the source view selects the whole of it.
    private struct FlowReader {
        let chars: [Character]
        var index = 0
        let line: Int
        let offset: Int
        let depthLimit: Int

        init(_ chars: [Character], line: Int, offset: Int, depthLimit: Int) {
            self.chars = chars
            self.line = line
            self.offset = offset
            self.depthLimit = depthLimit
        }

        var atEnd: Bool { index >= chars.count }

        func fail(_ message: String) -> DataError { DataError(message: message, line: line) }

        mutating func skipSpaces() {
            while index < chars.count, chars[index] == " " || chars[index] == "\t" { index += 1 }
        }

        var range: Range<Int> { offset..<offset }

        mutating func value(depth: Int) throws -> DataNode {
            guard depth <= depthLimit else { throw fail("Nested more than \(DataParsing.maxDepth) deep") }
            skipSpaces()
            guard index < chars.count else { throw fail("A [ ] or { } value ends early") }
            switch chars[index] {
            case "[":
                index += 1
                var items: [DataNode] = []
                while true {
                    skipSpaces()
                    if index < chars.count, chars[index] == "]" { index += 1; break }
                    items.append(try value(depth: depth + 1))
                    skipSpaces()
                    guard index < chars.count else { throw fail("A [ is not closed") }
                    if chars[index] == "," { index += 1; continue }
                    if chars[index] == "]" { index += 1; break }
                    throw fail("Expected , or ] in a [ ] list")
                }
                return DataNode(.array(items), range: range)
            case "{":
                index += 1
                var members: [DataNode.Member] = []
                while true {
                    skipSpaces()
                    if index < chars.count, chars[index] == "}" { index += 1; break }
                    let key = try scalarText(stopAt: [":", ",", "}"])
                    skipSpaces()
                    let value: DataNode
                    if index < chars.count, chars[index] == ":" {
                        index += 1
                        value = try self.value(depth: depth + 1)
                    } else {
                        value = DataNode(.null, range: range)
                    }
                    if members.contains(where: { $0.key == key.text }) { throw fail("The key \(key.text) is there twice") }
                    members.append(DataNode.Member(key: key.text, value: value))
                    skipSpaces()
                    guard index < chars.count else { throw fail("A { is not closed") }
                    if chars[index] == "," { index += 1; continue }
                    if chars[index] == "}" { index += 1; break }
                    throw fail("Expected , or } in a { } mapping")
                }
                return DataNode(.object(members), range: range)
            case "*":
                index += 1
                let start = index
                while index < chars.count, !",]} ".contains(chars[index]) { index += 1 }
                return DataNode(.alias(String(chars[start..<index])), range: range)
            default:
                let scalar = try scalarText(stopAt: [",", "]", "}"])
                if scalar.quoted { return DataNode(.string(scalar.text), range: range) }
                // `a: b` inside [ ] is a one-entry mapping.
                skipSpaces()
                if index < chars.count, chars[index] == ":" {
                    index += 1
                    let value = try self.value(depth: depth + 1)
                    return DataNode(.object([DataNode.Member(key: scalar.text, value: value)]), range: range)
                }
                return DataNode(Parser.resolvePlain(scalar.text), range: range)
            }
        }

        /// A quoted or plain scalar, up to one of `stopAt` outside quotes. A plain
        /// one stops at `:` only when a space or a stop character follows it.
        mutating func scalarText(stopAt: Set<Character>) throws -> (text: String, quoted: Bool) {
            skipSpaces()
            guard index < chars.count else { throw fail("A value is missing") }
            let first = chars[index]
            if first == "\"" || first == "'" {
                index += 1
                var out = ""
                while true {
                    guard index < chars.count else { throw fail("A quoted value is not closed") }
                    let c = chars[index]
                    if first == "'" && c == "'" {
                        if index + 1 < chars.count, chars[index + 1] == "'" { out.append("'"); index += 2; continue }
                        index += 1
                        break
                    }
                    if first == "\"" && c == "\"" { index += 1; break }
                    if first == "\"" && c == "\\" {
                        guard index + 1 < chars.count else { throw fail("A string ends in a backslash") }
                        let raw = "\\" + String(chars[index + 1])
                        var extra = 0
                        switch chars[index + 1] { case "x": extra = 2; case "u": extra = 4; case "U": extra = 8; default: extra = 0 }
                        let piece = raw + String(chars[(index + 2)..<min(index + 2 + extra, chars.count)])
                        out += try Parser.unescapeDouble(piece, line: line)
                        index += 2 + extra
                        continue
                    }
                    out.append(c)
                    index += 1
                }
                return (out, true)
            }
            var out = ""
            while index < chars.count {
                let c = chars[index]
                if stopAt.contains(c) && c != ":" { break }
                if c == ":" {
                    let next = index + 1 < chars.count ? chars[index + 1] : " "
                    if next == " " || stopAt.contains(next) || next == "," || next == "]" || next == "}" { break }
                }
                out.append(c)
                index += 1
            }
            return (out.trimmingCharacters(in: .whitespaces), false)
        }
    }
}

private extension String {
    func trimmingTrailingSpaces() -> String {
        var s = self
        while s.last == " " || s.last == "\t" { s.removeLast() }
        return s
    }
}
