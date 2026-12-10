import Foundation

// A small jq for the workbench preview: it reads JSON in the order it was written,
// runs the filters people use most, and prints the way jq does. Anything else
// stops the preview with "not simulated yet" instead of a guess.

fileprivate indirect enum JV {
    case null
    case bool(Bool)
    case number(Double)
    case string(String)
    case array([JV])
    case object([(String, JV)])
}

fileprivate struct JQError: Error {
    var message: String
    var unsupported = false
}

fileprivate indirect enum JF {
    case identity
    case field(String)
    case index(Int)
    case iterate
    case pipe(JF, JF)
    case comma(JF, JF)
    case literal(JV)
    case compare(JF, String, JF)
    case object([(String, JF)])
    case array(JF)
    case call(String, [JF])
}

fileprivate func jvType(_ v: JV) -> String {
    switch v {
    case .null: return "null"
    case .bool: return "boolean"
    case .number: return "number"
    case .string: return "string"
    case .array: return "array"
    case .object: return "object"
    }
}

fileprivate func jvTruthy(_ v: JV) -> Bool {
    switch v {
    case .null: return false
    case .bool(let b): return b
    default: return true
    }
}

fileprivate func jvRank(_ v: JV) -> Int {
    switch v {
    case .null: return 0
    case .bool(let b): return b ? 2 : 1
    case .number: return 3
    case .string: return 4
    case .array: return 5
    case .object: return 6
    }
}

/// -1, 0 or 1, in jq's order: null, false, true, numbers, strings, arrays, objects.
fileprivate func jvCompare(_ a: JV, _ b: JV) -> Int {
    let ra = jvRank(a), rb = jvRank(b)
    if ra != rb { return ra < rb ? -1 : 1 }
    switch (a, b) {
    case (.number(let x), .number(let y)): return x < y ? -1 : (x > y ? 1 : 0)
    case (.string(let x), .string(let y)): return x < y ? -1 : (x > y ? 1 : 0)
    case (.array(let x), .array(let y)):
        for (l, r) in zip(x, y) {
            let c = jvCompare(l, r)
            if c != 0 { return c }
        }
        return x.count < y.count ? -1 : (x.count > y.count ? 1 : 0)
    case (.object(let x), .object(let y)):
        let kx = x.map { $0.0 }.sorted(), ky = y.map { $0.0 }.sorted()
        if kx != ky { return kx.lexicographicallyPrecedes(ky) ? -1 : 1 }
        for k in kx {
            let l = x.first { $0.0 == k }?.1 ?? .null
            let r = y.first { $0.0 == k }?.1 ?? .null
            let c = jvCompare(l, r)
            if c != 0 { return c }
        }
        return 0
    default: return 0
    }
}

// MARK: Reading JSON

/// A string body after its opening quote has been read from `s[i]`.
fileprivate func readQuoted(_ s: [Character], _ i: inout Int) -> String? {
    guard i < s.count, s[i] == "\"" else { return nil }
    i += 1
    var out = ""
    while i < s.count {
        let c = s[i]
        i += 1
        if c == "\"" { return out }
        guard c == "\\" else { out.append(c); continue }
        guard i < s.count else { return nil }
        let e = s[i]
        i += 1
        switch e {
        case "n": out += "\n"
        case "t": out += "\t"
        case "r": out += "\r"
        case "b": out += "\u{8}"
        case "f": out += "\u{c}"
        case "/", "\\", "\"": out.append(e)
        case "u":
            guard i + 4 <= s.count, let code = UInt32(String(s[i..<i + 4]), radix: 16), let scalar = Unicode.Scalar(code) else { return nil }
            out.unicodeScalars.append(scalar)
            i += 4
        default: return nil
        }
    }
    return nil
}

fileprivate struct JVReader {
    let s: [Character]
    var i = 0

    init(_ text: String) { s = Array(text) }

    mutating func skip() { while i < s.count, s[i].isWhitespace { i += 1 } }

    var atEnd: Bool { mutating get { skip(); return i >= s.count } }

    mutating func literal(_ word: String) -> Bool {
        let w = Array(word)
        guard i + w.count <= s.count, Array(s[i..<i + w.count]) == w else { return false }
        i += w.count
        return true
    }

    mutating func value() -> JV? {
        skip()
        guard i < s.count else { return nil }
        switch s[i] {
        case "{":
            i += 1
            var pairs: [(String, JV)] = []
            skip()
            if i < s.count, s[i] == "}" { i += 1; return .object(pairs) }
            while true {
                skip()
                guard let key = readQuoted(s, &i) else { return nil }
                skip()
                guard i < s.count, s[i] == ":" else { return nil }
                i += 1
                guard let v = value() else { return nil }
                pairs.append((key, v))
                skip()
                guard i < s.count else { return nil }
                if s[i] == "," { i += 1; continue }
                if s[i] == "}" { i += 1; return .object(pairs) }
                return nil
            }
        case "[":
            i += 1
            var items: [JV] = []
            skip()
            if i < s.count, s[i] == "]" { i += 1; return .array(items) }
            while true {
                guard let v = value() else { return nil }
                items.append(v)
                skip()
                guard i < s.count else { return nil }
                if s[i] == "," { i += 1; continue }
                if s[i] == "]" { i += 1; return .array(items) }
                return nil
            }
        case "\"":
            return readQuoted(s, &i).map { JV.string($0) }
        case "t": return literal("true") ? .bool(true) : nil
        case "f": return literal("false") ? .bool(false) : nil
        case "n": return literal("null") ? .null : nil
        default:
            let start = i
            while i < s.count, "+-0123456789.eE".contains(s[i]) { i += 1 }
            guard i > start, let d = Double(String(s[start..<i])) else { return nil }
            return .number(d)
        }
    }

    /// Every value in the text, as jq reads a stream; nil if any of it is not JSON.
    static func all(_ text: String) -> [JV]? {
        var r = JVReader(text)
        var out: [JV] = []
        while !r.atEnd {
            guard let v = r.value() else { return nil }
            out.append(v)
        }
        return out
    }
}

// MARK: Printing JSON

fileprivate func jvQuote(_ s: String) -> String {
    var out = "\""
    for u in s.unicodeScalars {
        switch u {
        case "\"": out += "\\\""
        case "\\": out += "\\\\"
        case "\n": out += "\\n"
        case "\t": out += "\\t"
        case "\r": out += "\\r"
        default:
            if u.value < 0x20 { out += String(format: "\\u%04x", u.value) } else { out.unicodeScalars.append(u) }
        }
    }
    return out + "\""
}

fileprivate func jvNumber(_ d: Double) -> String {
    if d == d.rounded(), abs(d) < 1e15 { return String(Int(d)) }
    return String(d)
}

fileprivate func jvSortedKeys(_ v: JV) -> JV {
    switch v {
    case .array(let a): return .array(a.map(jvSortedKeys))
    case .object(let p): return .object(p.sorted { $0.0 < $1.0 }.map { ($0.0, jvSortedKeys($0.1)) })
    default: return v
    }
}

fileprivate func jvText(_ v: JV, compact: Bool, indent: Int = 0) -> String {
    switch v {
    case .null: return "null"
    case .bool(let b): return b ? "true" : "false"
    case .number(let d): return jvNumber(d)
    case .string(let s): return jvQuote(s)
    case .array(let a):
        if a.isEmpty { return "[]" }
        if compact { return "[" + a.map { jvText($0, compact: true) }.joined(separator: ",") + "]" }
        let pad = String(repeating: " ", count: indent + 2)
        return "[\n" + a.map { pad + jvText($0, compact: false, indent: indent + 2) }.joined(separator: ",\n")
            + "\n" + String(repeating: " ", count: indent) + "]"
    case .object(let p):
        if p.isEmpty { return "{}" }
        if compact { return "{" + p.map { jvQuote($0.0) + ":" + jvText($0.1, compact: true) }.joined(separator: ",") + "}" }
        let pad = String(repeating: " ", count: indent + 2)
        return "{\n" + p.map { pad + jvQuote($0.0) + ": " + jvText($0.1, compact: false, indent: indent + 2) }.joined(separator: ",\n")
            + "\n" + String(repeating: " ", count: indent) + "}"
    }
}

// MARK: Reading a filter

fileprivate struct JFReader {
    let s: [Character]
    var i = 0

    init(_ text: String) { s = Array(text) }

    mutating func skip() { while i < s.count, s[i].isWhitespace { i += 1 } }

    var atEnd: Bool { mutating get { skip(); return i >= s.count } }

    mutating func eat(_ token: String) -> Bool {
        skip()
        let t = Array(token)
        guard i + t.count <= s.count, Array(s[i..<i + t.count]) == t else { return false }
        i += t.count
        return true
    }

    mutating func ident() -> String? {
        let start = i
        while i < s.count, s[i].isLetter || s[i].isNumber || s[i] == "_" { i += 1 }
        return i > start ? String(s[start..<i]) : nil
    }

    mutating func pipe() -> JF? {
        guard var lhs = comma() else { return nil }
        while eat("|") {
            guard let rhs = comma() else { return nil }
            lhs = .pipe(lhs, rhs)
        }
        return lhs
    }

    mutating func comma() -> JF? {
        guard var lhs = compare() else { return nil }
        while eat(",") {
            guard let rhs = compare() else { return nil }
            lhs = .comma(lhs, rhs)
        }
        return lhs
    }

    mutating func compare() -> JF? {
        guard let lhs = term() else { return nil }
        for op in ["==", "!=", "<=", ">=", "<", ">"] {
            if eat(op) {
                guard let rhs = term() else { return nil }
                return .compare(lhs, op, rhs)
            }
        }
        return lhs
    }

    /// `[]`, `[3]` or `["key"]`, with `s[i]` on the bracket.
    mutating func bracket() -> JF? {
        guard i < s.count, s[i] == "[" else { return nil }
        i += 1
        skip()
        guard i < s.count else { return nil }
        if s[i] == "]" { i += 1; return .iterate }
        if s[i] == "\"" {
            guard let key = readQuoted(s, &i), eat("]") else { return nil }
            return .field(key)
        }
        let start = i
        if s[i] == "-" { i += 1 }
        while i < s.count, s[i].isNumber { i += 1 }
        guard let n = Int(String(s[start..<i])), eat("]") else { return nil }
        return .index(n)
    }

    mutating func term() -> JF? {
        skip()
        guard i < s.count else { return nil }
        let c = s[i]
        var base: JF
        if c == "." {
            i += 1
            if i < s.count, s[i] == "." { return nil }
            base = .identity
            if i < s.count, s[i].isLetter || s[i] == "_" {
                guard let n = ident() else { return nil }
                base = .field(n)
            } else if i < s.count, s[i] == "\"" {
                guard let n = readQuoted(s, &i) else { return nil }
                base = .field(n)
            } else if i < s.count, s[i] == "[" {
                guard let b = bracket() else { return nil }
                base = b
            }
        } else if c == "\"" {
            guard let str = readQuoted(s, &i) else { return nil }
            return .literal(.string(str))
        } else if c.isNumber || c == "-" {
            let start = i
            i += 1
            while i < s.count, s[i].isNumber || s[i] == "." { i += 1 }
            guard let d = Double(String(s[start..<i])) else { return nil }
            return .literal(.number(d))
        } else if c == "(" {
            i += 1
            guard let e = pipe(), eat(")") else { return nil }
            base = e
        } else if c == "[" {
            i += 1
            if eat("]") { return .literal(.array([])) }
            guard let e = pipe(), eat("]") else { return nil }
            base = .array(e)
        } else if c == "{" {
            i += 1
            var entries: [(String, JF)] = []
            if !eat("}") {
                while true {
                    skip()
                    guard i < s.count else { return nil }
                    var key: String
                    if s[i] == "\"" {
                        guard let k = readQuoted(s, &i) else { return nil }
                        key = k
                    } else {
                        guard let k = ident() else { return nil }
                        key = k
                    }
                    if eat(":") {
                        guard let v = compare() else { return nil }
                        entries.append((key, v))
                    } else {
                        entries.append((key, .field(key)))
                    }
                    if eat(",") { continue }
                    if eat("}") { break }
                    return nil
                }
            }
            base = .object(entries)
        } else if c.isLetter || c == "_" {
            guard let name = ident() else { return nil }
            switch name {
            case "true": return .literal(.bool(true))
            case "false": return .literal(.bool(false))
            case "null": return .literal(.null)
            default: break
            }
            var args: [JF] = []
            if i < s.count, s[i] == "(" {
                i += 1
                while true {
                    guard let a = pipe() else { return nil }
                    args.append(a)
                    if eat(";") { continue }
                    if eat(")") { break }
                    return nil
                }
            }
            base = .call(name, args)
        } else {
            return nil
        }
        while i < s.count {
            if s[i] == ".", i + 1 < s.count, s[i + 1].isLetter || s[i + 1] == "_" {
                i += 1
                guard let n = ident() else { return nil }
                base = .pipe(base, .field(n))
            } else if s[i] == ".", i + 1 < s.count, s[i + 1] == "[" {
                i += 1
            } else if s[i] == "[" {
                guard let b = bracket() else { return nil }
                base = .pipe(base, b)
            } else {
                break
            }
        }
        return base
    }
}

// MARK: Running a filter

fileprivate func jqEval(_ f: JF, _ v: JV) throws -> [JV] {
    switch f {
    case .identity:
        return [v]
    case .field(let k):
        switch v {
        case .object(let p): return [p.first { $0.0 == k }?.1 ?? .null]
        case .null: return [.null]
        default: throw JQError(message: "Cannot index \(jvType(v)) with \"\(k)\"")
        }
    case .index(let n):
        switch v {
        case .array(let a):
            let j = n < 0 ? a.count + n : n
            return [a.indices.contains(j) ? a[j] : .null]
        case .null: return [.null]
        default: throw JQError(message: "Cannot index \(jvType(v)) with number")
        }
    case .iterate:
        switch v {
        case .array(let a): return a
        case .object(let p): return p.map { $0.1 }
        default: throw JQError(message: "Cannot iterate over \(jvType(v))")
        }
    case .pipe(let a, let b):
        return try jqEval(a, v).flatMap { try jqEval(b, $0) }
    case .comma(let a, let b):
        return try jqEval(a, v) + jqEval(b, v)
    case .literal(let x):
        return [x]
    case .compare(let a, let op, let b):
        var out: [JV] = []
        for r in try jqEval(b, v) {
            for l in try jqEval(a, v) {
                let c = jvCompare(l, r)
                let result: Bool
                switch op {
                case "==": result = c == 0
                case "!=": result = c != 0
                case "<": result = c < 0
                case "<=": result = c <= 0
                case ">": result = c > 0
                default: result = c >= 0
                }
                out.append(.bool(result))
            }
        }
        return out
    case .array(let e):
        return [.array(try jqEval(e, v))]
    case .object(let entries):
        var pairs: [(String, JV)] = []
        for (k, e) in entries {
            if let first = try jqEval(e, v).first { pairs.append((k, first)) }
        }
        return [.object(pairs)]
    case .call(let name, let args):
        return try jqCall(name, args, v)
    }
}

fileprivate func jqCall(_ name: String, _ args: [JF], _ v: JV) throws -> [JV] {
    func array() throws -> [JV] {
        guard case .array(let a) = v else { throw JQError(message: "Cannot iterate over \(jvType(v))") }
        return a
    }
    switch (name, args.count) {
    case ("empty", 0):
        return []
    case ("length", 0):
        switch v {
        case .null: return [.number(0)]
        case .string(let s): return [.number(Double(s.count))]
        case .array(let a): return [.number(Double(a.count))]
        case .object(let p): return [.number(Double(p.count))]
        case .number(let d): return [.number(abs(d))]
        case .bool: throw JQError(message: "boolean (\(jvText(v, compact: true))) has no length")
        }
    case ("keys", 0):
        switch v {
        case .object(let p): return [.array(p.map { $0.0 }.sorted().map { JV.string($0) })]
        case .array(let a): return [.array(a.indices.map { JV.number(Double($0)) })]
        default: throw JQError(message: "\(jvType(v)) (\(jvText(v, compact: true))) has no keys")
        }
    case ("map", 1):
        return [.array(try array().flatMap { try jqEval(args[0], $0) })]
    case ("select", 1):
        return try jqEval(args[0], v).filter(jvTruthy).map { _ in v }
    case ("sort", 0):
        return [.array(try array().sorted { jvCompare($0, $1) < 0 })]
    case ("sort_by", 1):
        let keyed = try array().enumerated().map { (offset: $0.offset, key: try jqEval(args[0], $0.element).first ?? .null, value: $0.element) }
        let sorted = keyed.sorted { a, b in
            let c = jvCompare(a.key, b.key)
            return c != 0 ? c < 0 : a.offset < b.offset
        }
        return [.array(sorted.map { $0.value })]
    case ("unique", 0):
        var out: [JV] = []
        for x in try array().sorted(by: { jvCompare($0, $1) < 0 }) where out.last.map({ jvCompare($0, x) != 0 }) ?? true { out.append(x) }
        return [.array(out)]
    case ("reverse", 0):
        return [.array(Array(try array().reversed()))]
    case ("first", 0):
        return [try array().first ?? .null]
    case ("last", 0):
        return [try array().last ?? .null]
    case ("min", 0):
        return [try array().min { jvCompare($0, $1) < 0 } ?? .null]
    case ("max", 0):
        return [try array().max { jvCompare($0, $1) < 0 } ?? .null]
    case ("add", 0):
        let a = try array()
        guard let first = a.first else { return [.null] }
        switch first {
        case .number:
            var sum = 0.0
            for x in a { if case .number(let d) = x { sum += d } else { throw JQError(message: "number and \(jvType(x)) cannot be added") } }
            return [.number(sum)]
        case .string:
            var text = ""
            for x in a { if case .string(let t) = x { text += t } else { throw JQError(message: "string and \(jvType(x)) cannot be added") } }
            return [.string(text)]
        case .array:
            var items: [JV] = []
            for x in a { if case .array(let t) = x { items += t } else { throw JQError(message: "array and \(jvType(x)) cannot be added") } }
            return [.array(items)]
        default:
            throw JQError(message: "That kind of add is not simulated yet.", unsupported: true)
        }
    case ("not", 0):
        return [.bool(!jvTruthy(v))]
    case ("type", 0):
        return [.string(jvType(v))]
    case ("tostring", 0):
        if case .string = v { return [v] }
        return [.string(jvText(v, compact: true))]
    case ("ascii_downcase", 0):
        if case .string(let s) = v { return [.string(s.lowercased())] }
        throw JQError(message: "ascii_downcase input must be a string")
    case ("ascii_upcase", 0):
        if case .string(let s) = v { return [.string(s.uppercased())] }
        throw JQError(message: "ascii_upcase input must be a string")
    case ("has", 1):
        guard let key = try jqEval(args[0], v).first else { return [] }
        switch (v, key) {
        case (.object(let p), .string(let k)): return [.bool(p.contains { $0.0 == k })]
        case (.array(let a), .number(let n)): return [.bool(n >= 0 && Int(n) < a.count)]
        default: throw JQError(message: "Cannot check whether \(jvType(v)) has a \(jvType(key)) key")
        }
    case ("join", 1):
        guard let sep = try jqEval(args[0], v).first, case .string(let sp) = sep else { throw JQError(message: "join needs a string separator") }
        let parts = try array().map { x -> String in
            switch x {
            case .string(let t): return t
            case .null: return ""
            default: return jvText(x, compact: true)
            }
        }
        return [.string(parts.joined(separator: sp))]
    default:
        throw JQError(message: "\(name)/\(args.count) is not simulated yet.", unsupported: true)
    }
}

// MARK: The command

extension CommandSimulator {
    /// What `jq` reads when it is given a .json file or a placeholder pipe: four made-up people.
    private static let sampleJSON = """
    [
      {"id": 1, "name": "ana", "city": "lisbon", "amount": 120},
      {"id": 2, "name": "ben", "city": "oslo", "amount": 75},
      {"id": 3, "name": "cy", "city": "lisbon", "amount": 310},
      {"id": 4, "name": "dee", "city": "paris", "amount": 42}
    ]
    """

    /// `{{name}}` placeholders inside a longer word, such as a quoted jq filter.
    static func fillPlaceholders(_ st: CommandExplainer.Stage, _ arg: String) -> String {
        guard arg.contains("{{"), let re = regex("\\{\\{(.*?)\\}\\}") else { return arg }
        let ns = arg as NSString
        var out = ns
        for m in re.matches(in: arg, range: NSRange(location: 0, length: ns.length)).reversed() {
            let inner = ns.substring(with: m.range(at: 1))
            let word = ["key": "name", "value": "ana"][inner] ?? phText(st, inner)
            out = out.replacingCharacters(in: m.range, with: word) as NSString
        }
        return out as String
    }

    static func jqCmd(_ st: CommandExplainer.Stage, _ stdin: [String]?) -> StageResult {
        if let bad = usedOutside(st, ["-r", "-c", "-s", "-n", "-S"]) { return notYet(bad, st) }
        let args = argVals(st).map { fillPlaceholders(st, $0) }
        guard let filterText = args.first else {
            return StageResult(status: .waiting, stage: st, message: "jq needs a filter, such as . or '.[] | .name'.")
        }
        var reader = JFReader(filterText)
        guard let filter = reader.pipe(), reader.atEnd else {
            return unsupported("That jq filter is not simulated yet. The preview knows paths like .name and .[0], .[], |, select, map, length, keys, sort, sort_by, unique, add, first, last and ==, <, > tests.", st)
        }

        let files = Array(args.dropFirst())
        var source = "<stdin>"
        var text: String
        var usedSample = false
        if st.has("-n") {
            text = "null"
        } else if let file = files.first {
            if files.count > 1 { return unsupported("Several files at once are not simulated yet.", st) }
            if let n = node(at: file), !n.isDirectory, let content = n.content {
                text = content
            } else if node(at: file) == nil, file.lowercased().hasSuffix(".json") {
                text = sampleJSON
                usedSample = true
            } else {
                var e = ok(st, [])
                e.err = ["jq: error: Could not open \(file): No such file or directory"]
                return e
            }
            source = file
        } else if let stdin {
            if stdin.first == "line one" {
                text = sampleJSON
                usedSample = true
            } else {
                text = stdin.joined(separator: "\n")
            }
        } else {
            return StageResult(status: .waiting, stage: st, message: waitMessage("jq"))
        }

        guard var inputs = JVReader.all(text) else {
            var e = ok(st, [])
            e.err = ["jq: error (at \(source):0): Invalid JSON text"]
            return e
        }
        if st.has("-s") { inputs = [.array(inputs)] }

        let compact = st.has("-c"), raw = st.has("-r")
        var out: [String] = []
        var err: [String] = []
        for input in inputs {
            do {
                for v in try jqEval(filter, input) {
                    let shown = st.has("-S") ? jvSortedKeys(v) : v
                    if raw, case .string(let s) = shown { out += s.components(separatedBy: "\n") }
                    else { out += jvText(shown, compact: compact).components(separatedBy: "\n") }
                }
            } catch let e as JQError {
                if e.unsupported { return unsupported(e.message, st) }
                err.append("jq: error (at \(source):\(text.components(separatedBy: "\n").count)): \(e.message)")
                break
            } catch {
                return unsupported("That jq filter is not simulated yet.", st)
            }
        }
        var r = ok(st, out)
        r.err = err
        if usedSample { r.note = "No real JSON was given, so jq reads a made-up list of four people." }
        return r
    }
}
