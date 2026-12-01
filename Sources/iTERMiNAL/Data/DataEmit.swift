import Foundation

/// Writing a tree out as JSON, YAML or TOML — for the Data panel's Format and
/// Convert — with what the conversion loses said, not hidden: TOML has no null
/// and needs a table at the top; comments never survive; dates become strings
/// in JSON. Takes an expanded tree (`DataDocument.expanded`), so aliases and
/// merge keys are already resolved.
enum DataEmit {
    struct Output: Equatable {
        let text: String
        /// What did not survive, in words.
        var losses: [String] = []
    }

    static func write(_ node: DataNode, as format: DataFormat, from source: DataFormat, indent: Int = 2) -> Output {
        var output: Output
        switch format {
        case .json:
            output = Output(text: node.jsonValue.pretty(indent: indent) + "\n")
        case .jsonLines:
            if case .array(let items) = node.value {
                output = Output(text: items.map { $0.jsonValue.compact }.joined(separator: "\n") + "\n")
            } else {
                output = Output(text: node.jsonValue.compact + "\n", losses: ["Not a list, so one line"])
            }
        case .yaml:
            output = Output(text: yaml(node))
        case .toml:
            output = toml(node)
        }
        if source != .json && source != .jsonLines && source != format {
            output.losses.append("Comments in the \(source.title) are not carried over")
        }
        if format == .json || format == .jsonLines, containsDate(node) {
            output.losses.append("Dates and times are strings in JSON")
        }
        return output
    }

    private static func containsDate(_ node: DataNode) -> Bool {
        if case .dateTime = node.value { return true }
        return node.children.contains { containsDate($0.node) }
    }

    // MARK: YAML

    static func yaml(_ node: DataNode) -> String {
        var out = ""
        switch node.value {
        case .object(let members) where !members.isEmpty:
            writeMapping(members, indent: 0, into: &out)
        case .array(let items) where !items.isEmpty:
            writeSequence(items, indent: 0, into: &out)
        default:
            out = yamlScalar(node, indent: 0) + "\n"
        }
        return out
    }

    private static func writeMapping(_ members: [DataNode.Member], indent: Int, into out: inout String) {
        let pad = String(repeating: " ", count: indent)
        for member in members {
            let key = yamlKey(member.key)
            switch member.value.value {
            case .object(let inner) where !inner.isEmpty:
                out += "\(pad)\(key):\n"
                writeMapping(inner, indent: indent + 2, into: &out)
            case .array(let items) where !items.isEmpty:
                out += "\(pad)\(key):\n"
                writeSequence(items, indent: indent, into: &out)
            default:
                out += "\(pad)\(key): \(yamlScalar(member.value, indent: indent + 2))\n"
            }
        }
    }

    private static func writeSequence(_ items: [DataNode], indent: Int, into out: inout String) {
        let pad = String(repeating: " ", count: indent)
        for item in items {
            switch item.value {
            case .object(let inner) where !inner.isEmpty:
                // `- key: value`, the rest under the first key.
                var block = ""
                writeMapping(inner, indent: indent + 2, into: &block)
                let trimmed = block.dropFirst(indent + 2)
                out += "\(pad)- \(trimmed)"
            case .array(let inner) where !inner.isEmpty:
                out += "\(pad)-\n"
                writeSequence(inner, indent: indent + 2, into: &out)
            default:
                out += "\(pad)- \(yamlScalar(item, indent: indent + 2))\n"
            }
        }
    }

    private static func yamlScalar(_ node: DataNode, indent: Int) -> String {
        switch node.value {
        case .object: return "{}"
        case .array: return "[]"
        case .null: return "null"
        case .bool(let b): return b ? "true" : "false"
        case .number(let text):
            // A number YAML would read back the same.
            if case .number = YAMLParser.resolve(text) { return text }
            return quoted(text)
        case .dateTime(let text): return quoted(text)
        case .alias: return "null"
        case .string(let text):
            if text.contains("\n") {
                // A literal block, chomped to match what the string ends with.
                let pad = String(repeating: " ", count: indent)
                let trailing = text.reversed().prefix { $0 == "\n" }.count
                let body = text.dropLast(trailing)
                let indicator = trailing == 0 ? "|-" : (trailing == 1 ? "|" : "|+")
                guard !body.isEmpty, body.first != " " else { return quoted(text) }
                let lines = body.split(separator: "\n", omittingEmptySubsequences: false).map { $0.isEmpty ? "" : pad + $0 }
                return indicator + "\n" + lines.joined(separator: "\n") + (trailing > 1 ? String(repeating: "\n", count: trailing - 1) : "")
            }
            return plainIsSafe(text) ? text : quoted(text)
        }
    }

    private static func yamlKey(_ key: String) -> String {
        plainIsSafe(key) && !key.contains(":") ? key : quoted(key)
    }

    /// Whether `text` reads back as the same string written plainly.
    static func plainIsSafe(_ text: String) -> Bool {
        guard !text.isEmpty, text.trimmingCharacters(in: .whitespaces) == text else { return false }
        guard case .string = YAMLParser.resolve(text) else { return false }
        if let first = text.first, "-?:,[]{}#&*!|>'\"%@`".contains(first) { return false }
        if text.contains(": ") || text.contains(" #") || text.hasSuffix(":") { return false }
        return !text.unicodeScalars.contains { $0.value < 0x20 || $0.value == 0x7F }
    }

    static func quoted(_ text: String) -> String {
        var out = "\""
        for scalar in text.unicodeScalars {
            switch scalar {
            case "\"": out += "\\\""
            case "\\": out += "\\\\"
            case "\n": out += "\\n"
            case "\t": out += "\\t"
            case "\r": out += "\\r"
            default:
                if scalar.value < 0x20 || scalar.value == 0x7F {
                    out += String(format: "\\u%04X", scalar.value)
                } else {
                    out.unicodeScalars.append(scalar)
                }
            }
        }
        return out + "\""
    }

    // MARK: TOML

    static func toml(_ node: DataNode) -> Output {
        var losses: [String] = []
        var nulls = 0
        guard case .object(let members) = node.value else {
            let wrapped = DataNode(.object([DataNode.Member(key: "value", value: node)]), range: node.range)
            var output = toml(wrapped)
            output.losses.insert("TOML needs a table at the top, so this is under value", at: 0)
            return output
        }
        var out = ""
        writeTable(members, path: [], into: &out, nulls: &nulls)
        if nulls > 0 { losses.append("TOML has no null: \(nulls) value\(nulls == 1 ? " was" : "s were") left out") }
        return Output(text: out, losses: losses)
    }

    private static func isTable(_ node: DataNode) -> Bool {
        if case .object = node.value { return true }
        return false
    }

    private static func isArrayOfTables(_ node: DataNode) -> Bool {
        guard case .array(let items) = node.value, !items.isEmpty else { return false }
        return items.allSatisfy(isTable)
    }

    private static func writeTable(_ members: [DataNode.Member], path: [String], into out: inout String, nulls: inout Int) {
        // Plain keys first, then tables, then arrays of tables: what follows a
        // [header] belongs to it.
        for member in members where !isTable(member.value) && !isArrayOfTables(member.value) {
            if case .null = member.value.value { nulls += 1; continue }
            out += "\(tomlKey(member.key)) = \(tomlInline(member.value, nulls: &nulls))\n"
        }
        for member in members where isTable(member.value) {
            guard case .object(let inner) = member.value.value else { continue }
            let full = path + [member.key]
            if !out.isEmpty { out += "\n" }
            out += "[\(full.map(tomlKey).joined(separator: "."))]\n"
            writeTable(inner, path: full, into: &out, nulls: &nulls)
        }
        for member in members where isArrayOfTables(member.value) {
            guard case .array(let items) = member.value.value else { continue }
            let full = path + [member.key]
            for item in items {
                guard case .object(let inner) = item.value else { continue }
                if !out.isEmpty { out += "\n" }
                out += "[[\(full.map(tomlKey).joined(separator: "."))]]\n"
                writeTable(inner, path: full, into: &out, nulls: &nulls)
            }
        }
    }

    private static func tomlInline(_ node: DataNode, nulls: inout Int) -> String {
        switch node.value {
        case .string(let text): return quoted(text)
        case .number(let text):
            return TOMLParser.isNumber(text) ? text : quoted(text)
        case .bool(let b): return b ? "true" : "false"
        case .dateTime(let text): return text
        case .null, .alias:
            nulls += 1
            return "\"\""
        case .array(let items):
            var parts: [String] = []
            for item in items {
                if case .null = item.value { nulls += 1; continue }
                parts.append(tomlInline(item, nulls: &nulls))
            }
            return "[" + parts.joined(separator: ", ") + "]"
        case .object(let members):
            var parts: [String] = []
            for member in members {
                if case .null = member.value.value { nulls += 1; continue }
                parts.append("\(tomlKey(member.key)) = \(tomlInline(member.value, nulls: &nulls))")
            }
            return "{ " + parts.joined(separator: ", ") + (parts.isEmpty ? "}" : " }")
        }
    }

    private static func tomlKey(_ key: String) -> String {
        let bare = !key.isEmpty && key.utf8.allSatisfy { b in
            (UInt8(ascii: "A")...UInt8(ascii: "Z")).contains(b) || (UInt8(ascii: "a")...UInt8(ascii: "z")).contains(b)
                || (UInt8(ascii: "0")...UInt8(ascii: "9")).contains(b) || b == UInt8(ascii: "_") || b == UInt8(ascii: "-")
        }
        return bare ? key : quoted(key)
    }
}
