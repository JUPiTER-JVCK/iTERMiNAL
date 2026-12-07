import Foundation

/// A symbol name as a compiler wrote it into a binary, read back into the name the programmer wrote:
/// `_ZNK5outer6Widget4drawEv` is `outer::Widget::draw() const`.
struct Demangled: Equatable {
    enum Scheme: Equatable {
        /// The Itanium C++ ABI's mangling, which GCC and Clang use on every platform but Windows.
        case itanium
        /// Rust's first mangling: Itanium's, with a hash for the last part.
        case rustLegacy
        /// Rust's own mangling, "v0", which rustc uses by default now.
        case rustV0

        var title: String {
            switch self {
            case .itanium: return "C++ (Itanium ABI)"
            case .rustLegacy: return "Rust (legacy)"
            case .rustV0: return "Rust (v0)"
            }
        }
    }

    let scheme: Scheme
    let text: String
}

/// Reads mangled C++ and Rust symbols, as `c++filt` does, and gives the same text for the symbols both read.
///
/// What it does not read (an expression in a template argument, `decltype`, a vector type) it says it cannot,
/// rather than guess. A symbol is read with limits on depth, steps and output, as one can be made to expand
/// without end.
enum Demangler {
    /// The longest output made for one symbol.
    static let outputLimit = 64 * 1024

    /// The symbol read back, or nil when it is not a mangled name this can read. `verbose` keeps what `c++filt`
    /// shows and a person rarely needs: Rust's crate hashes, and the hash at the end of a legacy Rust name.
    static func demangle(_ symbol: String, verbose: Bool = true) -> Demangled? {
        var name = symbol.trimmingCharacters(in: .whitespacesAndNewlines)
        // macOS puts an underscore before every C symbol, so a mangled name there starts with two.
        if name.hasPrefix("__Z") || name.hasPrefix("__R") { name.removeFirst() }
        let bytes = Array(name.utf8)
        guard bytes.count > 2, bytes.count < 16 * 1024, bytes[0] == 0x5F else { return nil }
        if bytes[1] == 0x52 {
            var reader = RustV0Demangler(bytes, verbose: verbose)
            return reader.run().map { Demangled(scheme: .rustV0, text: $0) }
        }
        guard bytes[1] == 0x5A else { return nil }
        if let legacy = rustLegacy(bytes, verbose: verbose) { return Demangled(scheme: .rustLegacy, text: legacy) }
        var reader = ItaniumDemangler(bytes, verbose: verbose)
        return reader.run().map { Demangled(scheme: .itanium, text: $0) }
    }

    /// Every mangled name in `text` replaced by what it stands for, as `c++filt` does to a crash log or the
    /// output of `nm`. A name is a run of letters, digits, `_`, `$` and `.` that starts with `_Z`, `__Z`, `_R` or `__R`.
    static func demangleAll(in text: String, verbose: Bool = true) -> (text: String, count: Int) {
        var out = ""
        var count = 0
        var token = ""
        func flush() {
            if token.count > 2, token.hasPrefix("_Z") || token.hasPrefix("__Z") || token.hasPrefix("_R") || token.hasPrefix("__R"),
               let demangled = demangle(token, verbose: verbose) {
                out += demangled.text
                count += 1
            } else {
                out += token
            }
            token = ""
        }
        for character in text {
            if character.isASCII, character.isLetter || character.isNumber || character == "_" || character == "$" || character == "." {
                token.append(character)
            } else {
                flush()
                out.append(character)
            }
        }
        flush()
        return (out, count)
    }

    // MARK: Rust, legacy

    /// `_ZN` names, each part a length and the text, the last `h` and sixteen hex digits, as rustc wrote before v0.
    static func rustLegacy(_ bytes: [UInt8], verbose: Bool) -> String? {
        guard bytes.count > 4, bytes[0] == 0x5F, bytes[1] == 0x5A, bytes[2] == 0x4E else { return nil }
        var parts: [String] = []
        var at = 3
        while at < bytes.count, bytes[at] != 0x45 {
            var length = 0
            let start = at
            while at < bytes.count, (0x30...0x39).contains(bytes[at]) {
                length = length * 10 + Int(bytes[at] - 0x30)
                guard length < 4096 else { return nil }
                at += 1
            }
            guard at > start, length > 0, at + length <= bytes.count else { return nil }
            parts.append(String(decoding: bytes[at..<(at + length)], as: UTF8.self))
            at += length
        }
        // The name must end there, or with a suffix LLVM adds.
        guard at < bytes.count, bytes[at] == 0x45, parts.count >= 2 else { return nil }
        let rest = bytes[(at + 1)...]
        guard rest.isEmpty || rest.first == 0x2E else { return nil }
        guard let hash = parts.last, hash.count == 17, hash.first == "h", hash.dropFirst().allSatisfy({ $0.isHexDigit }) else { return nil }
        var shown: [String] = []
        for part in parts.dropLast() {
            guard let decoded = rustLegacyPart(part) else { return nil }
            shown.append(decoded)
        }
        if verbose { shown.append(hash) }
        return shown.joined(separator: "::")
    }

    /// One part of a legacy name, its escapes undone: `$LT$` is `<`, `$u20$` a space, `..` is `::`.
    static func rustLegacyPart(_ part: String) -> String? {
        var text = Substring(part)
        if text.hasPrefix("_$") { text = text.dropFirst() }
        var out = ""
        var index = text.startIndex
        while index < text.endIndex {
            let character = text[index]
            if character == "$" {
                guard let close = text[text.index(after: index)...].firstIndex(of: "$") else { return nil }
                let code = String(text[text.index(after: index)..<close])
                switch code {
                case "SP": out += "@"
                case "BP": out += "*"
                case "RF": out += "&"
                case "LT": out += "<"
                case "GT": out += ">"
                case "LP": out += "("
                case "RP": out += ")"
                case "C": out += ","
                default:
                    guard code.hasPrefix("u"), let value = UInt32(code.dropFirst(), radix: 16), let scalar = Unicode.Scalar(value) else { return nil }
                    out.unicodeScalars.append(scalar)
                }
                index = text.index(after: close)
            } else if character == ".", text[index...].hasPrefix("..") {
                out += "::"
                index = text.index(index, offsetBy: 2)
            } else {
                // Anything that is not an identifier's character means this is not a Rust name after all.
                guard character.isASCII, character.isLetter || character.isNumber || character == "_" || character == "." else { return nil }
                out.append(character)
                index = text.index(after: index)
            }
        }
        return out
    }
}

// MARK: - Itanium C++

/// A C++ name taken apart, to be printed. A pointer to a function is printed around its pointee
/// (`void (*)(int)`), so each node prints a left part and a right part, as LLVM's demangler does.
indirect enum ItaniumNode {
    case name(String)
    case nested(ItaniumNode, ItaniumNode)
    case template(ItaniumNode, [ItaniumNode])
    /// A type with const, volatile or restrict, in the order C++ writes them.
    case qualified(ItaniumNode, String)
    case pointer(ItaniumNode)
    case lvalue(ItaniumNode)
    case rvalue(ItaniumNode)
    /// A function type: its return type, parameters, and qualifiers (" const", " &&", " noexcept").
    case function(ItaniumNode, [ItaniumNode], String)
    case array(ItaniumNode, String)
    case memberPointer(ItaniumNode, ItaniumNode)
    /// A template's argument pack.
    case pack([ItaniumNode])
    /// `Ts...`: the pattern once for each of a pack's arguments.
    case expansion(ItaniumNode)
    case vendor(ItaniumNode, String)
    case special(String, ItaniumNode)
    /// A function: its name, return type when the mangling gives one, parameters, and qualifiers.
    case encoding(ItaniumNode, ItaniumNode?, [ItaniumNode], String)
    case abiTag(ItaniumNode, String)
    case local(ItaniumNode, ItaniumNode)
    case lambda([ItaniumNode], Int)
    case clone(ItaniumNode, String)

    var isFunction: Bool {
        switch self {
        case .function: return true
        case .qualified(let child, _): return child.isFunction
        default: return false
        }
    }

    var isArray: Bool {
        switch self {
        case .array: return true
        case .qualified(let child, _): return child.isArray
        default: return false
        }
    }
}

/// Prints `ItaniumNode`s as GNU `c++filt` does, giving up if the text grows past the limit: a few bytes of
/// substitutions can stand for a name of any length.
struct ItaniumPrinter {
    var out = ""
    var steps = 0
    /// How deep the printing has gone: substitutions can nest a type far deeper than the reading did.
    var depth = 0
    var failed = false

    mutating func emit(_ text: String) {
        out += text
        if out.utf8.count > Demangler.outputLimit { failed = true }
    }

    mutating func print(_ node: ItaniumNode) {
        left(node)
        right(node)
    }

    mutating func string(_ node: ItaniumNode) -> String {
        var inner = ItaniumPrinter()
        inner.steps = steps
        inner.depth = depth
        inner.print(node)
        steps = inner.steps
        if inner.failed { failed = true }
        return inner.out
    }

    mutating func left(_ node: ItaniumNode) {
        steps += 1
        depth += 1
        defer { depth -= 1 }
        if steps > 300_000 || depth > 256 { failed = true }
        guard !failed else { return }
        switch node {
        case .name(let text): emit(text)
        case .nested(let prefix, let name):
            print(prefix)
            emit("::")
            print(name)
        case .template(let name, let arguments):
            let shown = string(name)
            emit(shown)
            // `operator<` followed by its arguments: c++filt keeps the two apart.
            if shown.hasSuffix("<") { emit(" ") }
            emit(templateArguments(arguments))
        case .qualified(let child, let qualifiers):
            left(child)
            emit(" " + qualifiers)
        case .pointer(let child), .lvalue(let child), .rvalue(let child):
            left(child)
            if child.isArray { emit(" ") }
            if child.isArray || child.isFunction { emit("(") }
            if case .pointer = node { emit("*") } else if case .lvalue = node { emit("&") } else { emit("&&") }
        case .function(let result, _, _):
            left(result)
            emit(" ")
        case .array(let element, _):
            left(element)
        case .memberPointer(let owner, let member):
            left(member)
            emit(member.isArray || member.isFunction ? "(" : " ")
            print(owner)
            emit("::*")
        case .pack(let items):
            emit(items.map { string($0) }.filter { !$0.isEmpty }.joined(separator: ", "))
        case .expansion(let pattern):
            emit(expanded(pattern).joined(separator: ", "))
        case .vendor(let child, let qualifier):
            left(child)
            emit(" " + qualifier)
        case .special(let prefix, let child):
            emit(prefix)
            print(child)
        case .encoding(let name, let result, let parameters, let qualifiers):
            if let result {
                left(result)
                if !result.isFunction && !result.isArray { emit(" ") }
            }
            print(name)
            emit("(" + parameterList(parameters) + ")")
            if let result { right(result) }
            emit(qualifiers)
        case .abiTag(let name, let tag):
            print(name)
            emit("[abi:" + tag + "]")
        case .local(let function, let entity):
            print(function)
            emit("::")
            print(entity)
        case .lambda(let parameters, let number):
            emit("{lambda(" + parameterList(parameters) + ")#\(number)}")
        case .clone(let name, let suffix):
            print(name)
            emit(" [clone " + suffix + "]")
        }
    }

    mutating func right(_ node: ItaniumNode) {
        depth += 1
        defer { depth -= 1 }
        if depth > 256 { failed = true }
        guard !failed else { return }
        switch node {
        case .qualified(let child, _), .vendor(let child, _): right(child)
        case .pointer(let child), .lvalue(let child), .rvalue(let child):
            if child.isArray || child.isFunction { emit(")") }
            right(child)
        case .function(let result, let parameters, let qualifiers):
            emit("(" + parameterList(parameters) + ")")
            right(result)
            emit(qualifiers)
        case .array(let element, let dimension):
            if out.last != "]" { emit(" ") }
            emit("[" + dimension + "]")
            right(element)
        case .memberPointer(_, let member):
            if member.isArray || member.isFunction { emit(")") }
            right(member)
        default: break
        }
    }

    mutating func templateArguments(_ arguments: [ItaniumNode]) -> String {
        let shown = arguments.map { string($0) }.filter { !$0.isEmpty }.joined(separator: ", ")
        // GNU puts a space between two closing brackets, as C++ before 2011 had to be written.
        return "<" + shown + (shown.hasSuffix(">") ? " >" : ">")
    }

    mutating func parameterList(_ parameters: [ItaniumNode]) -> String {
        if parameters.count == 1, case .name("void") = parameters[0] { return "" }
        var shown: [String] = []
        for parameter in parameters {
            if case .expansion(let pattern) = parameter {
                shown += expanded(pattern)
            } else if case .pack(let items) = parameter {
                shown += items.map { string($0) }
            } else {
                shown.append(string(parameter))
            }
        }
        return shown.filter { !$0.isEmpty }.joined(separator: ", ")
    }

    /// The pattern of `Ts...` once for each argument of the pack in it; the pattern with `...` if it has none.
    mutating func expanded(_ pattern: ItaniumNode) -> [String] {
        guard let items = ItaniumPrinter.firstPack(in: pattern, depth: 0) else { return [string(pattern) + "..."] }
        return items.map { string(ItaniumPrinter.replacingPack(in: pattern, with: $0, depth: 0)) }
    }

    static func firstPack(in node: ItaniumNode, depth: Int) -> [ItaniumNode]? {
        guard depth < 64 else { return nil }
        switch node {
        case .pack(let items): return items
        case .qualified(let child, _), .pointer(let child), .lvalue(let child), .rvalue(let child), .array(let child, _), .vendor(let child, _):
            return firstPack(in: child, depth: depth + 1)
        case .template(let name, let arguments):
            return firstPack(in: name, depth: depth + 1) ?? arguments.lazy.compactMap { firstPack(in: $0, depth: depth + 1) }.first
        case .function(let result, let parameters, _):
            return firstPack(in: result, depth: depth + 1) ?? parameters.lazy.compactMap { firstPack(in: $0, depth: depth + 1) }.first
        default: return nil
        }
    }

    static func replacingPack(in node: ItaniumNode, with item: ItaniumNode, depth: Int) -> ItaniumNode {
        guard depth < 64 else { return node }
        let next = depth + 1
        switch node {
        case .pack: return item
        case .qualified(let child, let q): return .qualified(replacingPack(in: child, with: item, depth: next), q)
        case .pointer(let child): return .pointer(replacingPack(in: child, with: item, depth: next))
        case .lvalue(let child): return .lvalue(replacingPack(in: child, with: item, depth: next))
        case .rvalue(let child): return .rvalue(replacingPack(in: child, with: item, depth: next))
        case .array(let child, let d): return .array(replacingPack(in: child, with: item, depth: next), d)
        case .vendor(let child, let q): return .vendor(replacingPack(in: child, with: item, depth: next), q)
        case .template(let name, let arguments):
            return .template(replacingPack(in: name, with: item, depth: next), arguments.map { replacingPack(in: $0, with: item, depth: next) })
        case .function(let result, let parameters, let q):
            return .function(replacingPack(in: result, with: item, depth: next), parameters.map { replacingPack(in: $0, with: item, depth: next) }, q)
        default: return node
        }
    }
}

/// Reads the Itanium C++ ABI's mangling: <https://itanium-cxx-abi.github.io/cxx-abi/abi.html#mangling>.
struct ItaniumDemangler {
    struct Failure: Error {}

    let s: [UInt8]
    let verbose: Bool
    var p = 0
    var substitutions: [ItaniumNode] = []
    /// The template arguments `T_`, `T0_`… stand for: those of the function's own name.
    var templateArguments: [ItaniumNode] = []
    var depth = 0
    // What the last name read was, for the function it names: whether it ends in template arguments (and so its
    // return type is mangled), whether it is a constructor, destructor or conversion (which have none), and
    // the qualifiers of a member function.
    var nameIsTemplate = false
    /// Set while the name about to be read is a function's own: only its template arguments are the ones `T_` means.
    var captureNext = false
    var nameIsSpecial = false
    var nameQualifiers = ""

    init(_ bytes: [UInt8], verbose: Bool) {
        s = bytes
        self.verbose = verbose
    }

    mutating func run() -> String? {
        do {
            guard eat("_Z") else { return nil }
            var node = try encoding()
            // Clones GCC makes of a function: `.isra.0`, `.cold`, `.constprop.1`.
            while p < s.count {
                guard s[p] == 0x2E, let suffix = cloneSuffix() else { return nil }
                node = .clone(node, suffix)
            }
            var printer = ItaniumPrinter()
            printer.print(node)
            return printer.failed ? nil : printer.out
        } catch {
            return nil
        }
    }

    // MARK: Reading

    var look: UInt8 { p < s.count ? s[p] : 0 }
    func look(_ ahead: Int) -> UInt8 { p + ahead < s.count ? s[p + ahead] : 0 }

    mutating func eat(_ text: String) -> Bool {
        let bytes = Array(text.utf8)
        guard p + bytes.count <= s.count, Array(s[p..<(p + bytes.count)]) == bytes else { return false }
        p += bytes.count
        return true
    }

    mutating func expect(_ byte: UInt8) throws {
        guard look == byte else { throw Failure() }
        p += 1
    }

    mutating func enter() throws {
        depth += 1
        if depth > 192 { throw Failure() }
    }

    func isDigit(_ byte: UInt8) -> Bool { (0x30...0x39).contains(byte) }

    mutating func number() throws -> Int {
        let negative = look == 0x6E
        if negative { p += 1 }
        guard isDigit(look) else { throw Failure() }
        var value = 0
        while isDigit(look) {
            value = value * 10 + Int(look - 0x30)
            guard value < 1 << 30 else { throw Failure() }
            p += 1
        }
        return negative ? -value : value
    }

    /// The clone suffixes after a name: ".isra.0" and ".cold", each shown as GCC's tools show them.
    mutating func cloneSuffix() -> String? {
        guard look == 0x2E else { return nil }
        let start = p
        p += 1
        let lettersStart = p
        while p < s.count, (0x61...0x7A).contains(s[p]) || s[p] == 0x5F { p += 1 }
        if p == lettersStart, !isDigit(look) { p = start; return nil }
        while look == 0x2E, isDigit(look(1)) {
            p += 1
            while isDigit(look) { p += 1 }
        }
        return String(decoding: s[start..<p], as: UTF8.self)
    }

    // MARK: Grammar

    mutating func encoding() throws -> ItaniumNode {
        try enter()
        defer { depth -= 1 }
        if look == 0x54 || (look == 0x47 && (look(1) == 0x56 || look(1) == 0x52 || look(1) == 0x54)) { return try specialName() }
        captureNext = true
        let name = try self.name()
        let isTemplate = nameIsTemplate
        let isSpecial = nameIsSpecial
        let qualifiers = nameQualifiers
        if p >= s.count || look == 0x45 || look == 0x2E { return name }
        var result: ItaniumNode?
        if isTemplate && !isSpecial { result = try type() }
        var parameters: [ItaniumNode] = []
        while p < s.count, look != 0x45, look != 0x2E {
            parameters.append(try type())
        }
        guard !parameters.isEmpty else { throw Failure() }
        return .encoding(name, result, parameters, qualifiers)
    }

    mutating func specialName() throws -> ItaniumNode {
        if eat("TV") { return .special("vtable for ", try type()) }
        if eat("TT") { return .special("VTT for ", try type()) }
        if eat("TI") { return .special("typeinfo for ", try type()) }
        if eat("TS") { return .special("typeinfo name for ", try type()) }
        if eat("TH") { return .special("TLS init function for ", try name()) }
        if eat("TW") { return .special("TLS wrapper function for ", try name()) }
        if eat("Th") {
            try callOffset(virtual: false)
            return .special("non-virtual thunk to ", try encoding())
        }
        if eat("Tv") {
            try callOffset(virtual: true)
            return .special("virtual thunk to ", try encoding())
        }
        if eat("Tc") {
            try anyCallOffset()
            try anyCallOffset()
            return .special("covariant return thunk to ", try encoding())
        }
        if eat("TC") {
            let derived = try type()
            _ = try number()
            try expect(0x5F)
            let base = try type()
            var printer = ItaniumPrinter()
            let text = "construction vtable for " + printer.string(base) + "-in-"
            return .special(text, derived)
        }
        if eat("GV") { return .special("guard variable for ", try name()) }
        if eat("GR") {
            let entity = try name()
            var index = 0
            if look != 0x5F { index = try sequenceID() + 1 }
            try expect(0x5F)
            return .special("reference temporary #\(index) for ", entity)
        }
        if eat("GTt") { return .special("transaction clone for ", try encoding()) }
        throw Failure()
    }

    mutating func anyCallOffset() throws {
        if eat("h") { try callOffset(virtual: false) } else if eat("v") { try callOffset(virtual: true) } else { throw Failure() }
    }

    mutating func callOffset(virtual: Bool) throws {
        _ = try number()
        try expect(0x5F)
        if virtual {
            _ = try number()
            try expect(0x5F)
        }
    }

    mutating func sequenceID() throws -> Int {
        var value = 0
        var read = false
        while true {
            let c = look
            if isDigit(c) { value = value * 36 + Int(c - 0x30) } else if (0x41...0x5A).contains(c) { value = value * 36 + Int(c - 0x41) + 10 } else { break }
            guard value < 1 << 24 else { throw Failure() }
            read = true
            p += 1
        }
        guard read else { throw Failure() }
        return value
    }

    mutating func name() throws -> ItaniumNode {
        try enter()
        defer { depth -= 1 }
        let capture = captureNext
        captureNext = false
        nameIsTemplate = false
        nameIsSpecial = false
        nameQualifiers = ""
        switch look {
        case 0x4E: return try nestedName(capture: capture)
        case 0x5A: return try localName()
        default: break
        }
        var node: ItaniumNode
        if eat("St") {
            node = .nested(.name("std"), try unqualifiedName(scope: nil))
        } else if look == 0x53 {
            node = try substitution()
            guard look == 0x49 else { throw Failure() }
            let arguments = try templateArgs()
            if capture { templateArguments = arguments }
            nameIsTemplate = true
            return .template(node, arguments)
        } else {
            node = try unqualifiedName(scope: nil)
        }
        if look == 0x49 {
            substitutions.append(node)
            let arguments = try templateArgs()
            if capture { templateArguments = arguments }
            nameIsTemplate = true
            node = .template(node, arguments)
        }
        return node
    }

    mutating func nestedName(capture: Bool) throws -> ItaniumNode {
        try expect(0x4E)
        let qualifiers = cvQualifiers()
        var reference = ""
        if eat("R") { reference = " &" } else if eat("O") { reference = " &&" }
        var soFar: ItaniumNode?
        var pushed = 0
        var lastIsTemplate = false
        var lastIsSpecial = false
        if eat("St") { soFar = .name("std") }
        while !eat("E") {
            guard p < s.count else { throw Failure() }
            if look == 0x53, look(1) != 0x74 {
                guard soFar == nil else { throw Failure() }
                soFar = try substitution()
                continue
            }
            if look == 0x49 {
                guard let base = soFar else { throw Failure() }
                let arguments = try templateArgs()
                if capture { templateArguments = arguments }
                soFar = .template(base, arguments)
                substitutions.append(soFar!)
                pushed += 1
                lastIsTemplate = true
                continue
            }
            if look == 0x54 {
                let parameter = try templateParam()
                soFar = soFar.map { .nested($0, parameter) } ?? parameter
                substitutions.append(soFar!)
                pushed += 1
                lastIsTemplate = false
                continue
            }
            if look == 0x44, look(1) == 0x74 || look(1) == 0x54 { throw Failure() }
            if look == 0x4D, soFar != nil {
                p += 1
                continue
            }
            let (component, special) = try unqualifiedNameWithKind(scope: soFar)
            soFar = soFar.map { .nested($0, component) } ?? component
            substitutions.append(soFar!)
            pushed += 1
            lastIsTemplate = false
            lastIsSpecial = special
        }
        guard let result = soFar, pushed > 0 else { throw Failure() }
        substitutions.removeLast()
        nameIsTemplate = lastIsTemplate
        nameIsSpecial = lastIsSpecial
        nameQualifiers = (qualifiers.isEmpty ? "" : " " + qualifiers) + reference
        return result
    }

    mutating func localName() throws -> ItaniumNode {
        try expect(0x5A)
        let function = try encoding()
        try expect(0x45)
        if eat("s") {
            try discriminator()
            nameIsTemplate = false
            nameIsSpecial = false
            nameQualifiers = ""
            return .local(function, .name("string literal"))
        }
        if eat("d") {
            if look != 0x5F { _ = try number() }
            try expect(0x5F)
            let entity = try name()
            return .local(function, entity)
        }
        let entity = try name()
        try discriminator()
        return .local(function, entity)
    }

    mutating func discriminator() throws {
        guard look == 0x5F else { return }
        p += 1
        if look == 0x5F {
            p += 1
            _ = try number()
            try expect(0x5F)
        } else {
            guard isDigit(look) else { throw Failure() }
            p += 1
        }
    }

    func cvQualifiersPreview() -> Bool { look == 0x72 || look == 0x56 || look == 0x4B }

    /// "const volatile restrict", as many as are there, from `r`, `V` and `K` in that order.
    mutating func cvQualifiers() -> String {
        var restrict = false, volatile = false, const = false
        if look == 0x72 { restrict = true; p += 1 }
        if look == 0x56 { volatile = true; p += 1 }
        if look == 0x4B { const = true; p += 1 }
        return [const ? "const" : nil, volatile ? "volatile" : nil, restrict ? "restrict" : nil].compactMap { $0 }.joined(separator: " ")
    }

    mutating func unqualifiedName(scope: ItaniumNode?) throws -> ItaniumNode {
        try unqualifiedNameWithKind(scope: scope).0
    }

    /// A name with no `::` in it, and whether it is a constructor, destructor or conversion operator.
    mutating func unqualifiedNameWithKind(scope: ItaniumNode?) throws -> (ItaniumNode, Bool) {
        var node: ItaniumNode
        var special = false
        if isDigit(look) {
            node = try sourceName()
        } else if look == 0x4C, isDigit(look(1)) {
            // A name local to its file: `static` at namespace scope.
            p += 1
            node = try sourceName()
            try discriminator()
        } else if look == 0x43 || (look == 0x44 && [0x30, 0x31, 0x32, 0x34, 0x35].contains(look(1))) {
            guard let scope else { throw Failure() }
            let base = ItaniumDemangler.baseName(scope)
            if eat("D") {
                p += 1
                node = .name("~" + base)
            } else {
                p += 1
                if eat("I") {
                    guard [0x31, 0x32].contains(look) else { throw Failure() }
                    p += 1
                    _ = try type()
                } else {
                    guard [0x31, 0x32, 0x33, 0x34, 0x35].contains(look) else { throw Failure() }
                    p += 1
                }
                node = .name(base)
            }
            special = true
        } else if look == 0x55 {
            node = try unnamedType()
        } else if (0x61...0x7A).contains(look) {
            let (operatorNode, isConversion) = try operatorName()
            node = operatorNode
            special = isConversion
        } else {
            throw Failure()
        }
        while look == 0x42 {
            p += 1
            let tag = try sourceText()
            node = .abiTag(node, tag)
        }
        return (node, special)
    }

    static func baseName(_ node: ItaniumNode) -> String {
        switch node {
        case .name(let text):
            // std::string and its kin, as a substitution names them.
            if let last = text.components(separatedBy: "::").last {
                switch text {
                case "std::string": return "basic_string"
                case "std::istream": return "basic_istream"
                case "std::ostream": return "basic_ostream"
                case "std::iostream": return "basic_iostream"
                default: return last
                }
            }
            return text
        case .nested(_, let last): return baseName(last)
        case .template(let name, _): return baseName(name)
        case .abiTag(let name, _): return baseName(name)
        default: return ""
        }
    }

    mutating func sourceText() throws -> String {
        let length = try number()
        guard length > 0, p + length <= s.count else { throw Failure() }
        let text = String(decoding: s[p..<(p + length)], as: UTF8.self)
        p += length
        return text
    }

    mutating func sourceName() throws -> ItaniumNode {
        let text = try sourceText()
        if text.hasPrefix("_GLOBAL_") && text.count > 9, ["N"].contains(String(text.dropFirst(9).prefix(1))) {
            return .name("(anonymous namespace)")
        }
        return .name(text)
    }

    mutating func unnamedType() throws -> ItaniumNode {
        if eat("Ut") {
            var index = 1
            if look != 0x5F { index = try number() + 2 }
            try expect(0x5F)
            return .name("{unnamed type#\(index)}")
        }
        if eat("Ul") {
            var parameters: [ItaniumNode] = []
            while look != 0x45 {
                guard p < s.count else { throw Failure() }
                parameters.append(try type())
            }
            try expect(0x45)
            var index = 1
            if look != 0x5F { index = try number() + 2 }
            try expect(0x5F)
            return .lambda(parameters, index)
        }
        throw Failure()
    }

    static let operators: [String: String] = [
        "nw": "new", "na": "new[]", "dl": "delete", "da": "delete[]", "ps": "+", "ng": "-", "ad": "&", "de": "*", "co": "~",
        "pl": "+", "mi": "-", "ml": "*", "dv": "/", "rm": "%", "an": "&", "or": "|", "eo": "^", "aS": "=", "pL": "+=", "mI": "-=",
        "mL": "*=", "dV": "/=", "rM": "%=", "aN": "&=", "oR": "|=", "eO": "^=", "ls": "<<", "rs": ">>", "lS": "<<=", "rS": ">>=",
        "eq": "==", "ne": "!=", "lt": "<", "gt": ">", "le": "<=", "ge": ">=", "ss": "<=>", "nt": "!", "aa": "&&", "oo": "||",
        "pp": "++", "mm": "--", "cm": ",", "pm": "->*", "pt": "->", "cl": "()", "ix": "[]", "qu": "?", "aw": "co_await",
    ]

    mutating func operatorName() throws -> (ItaniumNode, Bool) {
        guard p + 1 < s.count else { throw Failure() }
        let code = String(decoding: s[p..<(p + 2)], as: UTF8.self)
        if code == "cv" {
            p += 2
            let target = try type()
            var printer = ItaniumPrinter()
            return (.name("operator " + printer.string(target)), true)
        }
        if code == "li" {
            p += 2
            return (.name("operator\"\" " + (try sourceText())), false)
        }
        guard let symbol = ItaniumDemangler.operators[code] else { throw Failure() }
        p += 2
        let isWord = symbol.first?.isLetter == true
        return (.name("operator" + (isWord ? " " : "") + symbol), false)
    }

    mutating func substitution() throws -> ItaniumNode {
        try expect(0x53)
        switch look {
        case 0x5F:
            p += 1
            guard let first = substitutions.first else { throw Failure() }
            return first
        case 0x61: p += 1; return .nested(.name("std"), .name("allocator"))
        case 0x62: p += 1; return .nested(.name("std"), .name("basic_string"))
        case 0x73, 0x69, 0x6F, 0x64:
            let code = look
            p += 1
            // `c++filt` writes these out in full; so does anyone naming the constructor, which is basic_string's.
            let full = verbose || look == 0x43 || look == 0x44
            let traits: ItaniumNode = .template(.nested(.name("std"), .name("char_traits")), [.name("char")])
            switch code {
            case 0x73:
                guard full else { return .name("std::string") }
                let allocator: ItaniumNode = .template(.nested(.name("std"), .name("allocator")), [.name("char")])
                return .template(.nested(.name("std"), .name("basic_string")), [.name("char"), traits, allocator])
            case 0x69:
                return full ? .template(.nested(.name("std"), .name("basic_istream")), [.name("char"), traits]) : .name("std::istream")
            case 0x6F:
                return full ? .template(.nested(.name("std"), .name("basic_ostream")), [.name("char"), traits]) : .name("std::ostream")
            default:
                return full ? .template(.nested(.name("std"), .name("basic_iostream")), [.name("char"), traits]) : .name("std::iostream")
            }
        default:
            let index = try sequenceID() + 1
            try expect(0x5F)
            guard index < substitutions.count else { throw Failure() }
            return substitutions[index]
        }
    }

    mutating func templateParam() throws -> ItaniumNode {
        try expect(0x54)
        var index = 0
        if look != 0x5F { index = try number() + 1 }
        try expect(0x5F)
        guard index >= 0, index < templateArguments.count else { throw Failure() }
        return templateArguments[index]
    }

    mutating func templateArgs() throws -> [ItaniumNode] {
        try enter()
        defer { depth -= 1 }
        try expect(0x49)
        var arguments: [ItaniumNode] = []
        while !eat("E") {
            guard p < s.count, arguments.count < 4096 else { throw Failure() }
            arguments.append(try templateArg())
        }
        return arguments
    }

    mutating func templateArg() throws -> ItaniumNode {
        switch look {
        case 0x4C: return try literal()
        case 0x4A:
            p += 1
            var items: [ItaniumNode] = []
            while !eat("E") {
                guard p < s.count else { throw Failure() }
                items.append(try templateArg())
            }
            return .pack(items)
        case 0x58: throw Failure()
        default: return try type()
        }
    }

    static let literalSuffixes: [UInt8: String] = [0x69: "", 0x6A: "u", 0x6C: "l", 0x6D: "ul", 0x78: "ll", 0x79: "ull"]

    mutating func literal() throws -> ItaniumNode {
        try expect(0x4C)
        if eat("Z") {
            let entity = try encoding()
            try expect(0x45)
            return entity
        }
        if eat("_Z") {
            let entity = try encoding()
            try expect(0x45)
            return entity
        }
        let code = look
        let builtin = ItaniumDemangler.builtins[code]
        var typeNode: ItaniumNode
        if let builtin, code != 0x75 {
            p += 1
            typeNode = .name(builtin)
        } else {
            typeNode = try type()
        }
        let start = p
        while look != 0x45 {
            guard p < s.count else { throw Failure() }
            p += 1
        }
        var value = String(decoding: s[start..<p], as: UTF8.self)
        p += 1
        if value.hasPrefix("n") { value = "-" + value.dropFirst() }
        guard !value.isEmpty, value.dropFirst(value.hasPrefix("-") ? 1 : 0).allSatisfy({ $0.isNumber }) else { throw Failure() }
        if builtin != nil, let suffix = ItaniumDemangler.literalSuffixes[code] { return .name(value + suffix) }
        if code == 0x62 {
            switch value {
            case "0": return .name("false")
            case "1": return .name("true")
            default: break
            }
        }
        var printer = ItaniumPrinter()
        return .name("(" + printer.string(typeNode) + ")" + value)
    }

    static let builtins: [UInt8: String] = [
        0x76: "void", 0x77: "wchar_t", 0x62: "bool", 0x63: "char", 0x61: "signed char", 0x68: "unsigned char", 0x73: "short",
        0x74: "unsigned short", 0x69: "int", 0x6A: "unsigned int", 0x6C: "long", 0x6D: "unsigned long", 0x78: "long long",
        0x79: "unsigned long long", 0x6E: "__int128", 0x6F: "unsigned __int128", 0x66: "float", 0x64: "double", 0x65: "long double",
        0x67: "__float128", 0x7A: "...",
    ]

    static let dBuiltins: [UInt8: String] = [
        0x64: "decimal64", 0x65: "decimal128", 0x66: "decimal32", 0x68: "half", 0x69: "char32_t", 0x73: "char16_t", 0x75: "char8_t",
        0x61: "auto", 0x63: "decltype(auto)", 0x6E: "decltype(nullptr)",
    ]

    mutating func type() throws -> ItaniumNode {
        try enter()
        defer { depth -= 1 }
        let c = look
        if let builtin = ItaniumDemangler.builtins[c] {
            p += 1
            return .name(builtin)
        }
        var result: ItaniumNode
        switch c {
        case 0x72, 0x56, 0x4B:
            let qualifiers = cvQualifiers()
            let child = try type()
            if case .function(let r, let parameters, let q) = child {
                result = .function(r, parameters, " " + qualifiers + q)
            } else {
                result = .qualified(child, qualifiers)
            }
        case 0x75:
            p += 1
            result = .name(try sourceText())
        case 0x44:
            let next = look(1)
            if let builtin = ItaniumDemangler.dBuiltins[next] {
                p += 2
                return .name(builtin)
            }
            switch next {
            case 0x46:
                p += 2
                let bits = try number()
                if eat("b") {
                    guard bits == 16 else { throw Failure() }
                    return .name("std::bfloat16_t")
                }
                if eat("x") { return .name("_Float\(bits)x") }
                try expect(0x5F)
                return .name("_Float\(bits)")
            case 0x70:
                p += 2
                result = .expansion(try type())
            case 0x6F:
                p += 2
                guard look == 0x46 else { throw Failure() }
                let function = try type()
                guard case .function(let r, let parameters, let q) = function else { throw Failure() }
                result = .function(r, parameters, q + " noexcept")
            default:
                throw Failure()
            }
        case 0x46:
            p += 1
            _ = eat("Y")
            let returned = try type()
            var parameters: [ItaniumNode] = []
            var reference = ""
            while look != 0x45 {
                guard p < s.count else { throw Failure() }
                if look == 0x52, look(1) == 0x45 { p += 1; reference = " &"; continue }
                if look == 0x4F, look(1) == 0x45 { p += 1; reference = " &&"; continue }
                parameters.append(try type())
            }
            p += 1
            result = .function(returned, parameters, reference)
        case 0x41:
            p += 1
            var dimension = ""
            if isDigit(look) {
                dimension = String(try number())
            } else if look != 0x5F {
                throw Failure()
            }
            try expect(0x5F)
            result = .array(try type(), dimension)
        case 0x4D:
            p += 1
            let owner = try type()
            let member = try type()
            result = .memberPointer(owner, member)
        case 0x50:
            p += 1
            result = .pointer(try type())
        case 0x52:
            p += 1
            result = .lvalue(try type())
        case 0x4F:
            p += 1
            result = .rvalue(try type())
        case 0x43:
            p += 1
            result = .vendor(try type(), "_Complex")
        case 0x47:
            p += 1
            result = .vendor(try type(), "_Imaginary")
        case 0x54:
            if look(1) == 0x73 || look(1) == 0x75 || look(1) == 0x65 {
                p += 2
                result = try name()
                break
            }
            result = try templateParam()
            if look == 0x49 {
                substitutions.append(result)
                result = .template(result, try templateArgs())
            }
        case 0x53:
            if look(1) == 0x74 {
                result = try name()
                break
            }
            let substituted = try substitution()
            guard look == 0x49 else { return substituted }
            result = .template(substituted, try templateArgs())
        case 0x4E, 0x5A:
            result = try name()
        case 0x55:
            p += 1
            let qualifier = try sourceText()
            if look == 0x49 { _ = try templateArgs() }
            result = .vendor(try type(), qualifier)
        default:
            guard isDigit(c) else { throw Failure() }
            result = try name()
        }
        substitutions.append(result)
        return result
    }
}

// MARK: - Rust v0

/// Reads Rust's v0 mangling (RFC 2603) and prints it as `c++filt` and `rustc-demangle` do, following
/// backreferences in place. With `verbose` off, crate hashes and the types of constants are left out.
struct RustV0Demangler {
    struct Failure: Error {}

    let s: [UInt8]
    let verbose: Bool
    var p = 0
    var out = ""
    /// While reading a part that is not shown: the path that only tells two impl blocks apart.
    var skipping = false
    var depth = 0
    /// Every part read, followed backreferences included: a few bytes of backreferences can stand for a name of
    /// any length, and the parts not shown are not held back by the output limit.
    var steps = 0
    var boundLifetimes = 0
    /// Where the path starts: backreferences count from there.
    var start = 0

    init(_ bytes: [UInt8], verbose: Bool) {
        s = bytes
        self.verbose = verbose
    }

    mutating func run() -> String? {
        do {
            guard s.count > 2, s[0] == 0x5F, s[1] == 0x52 else { return nil }
            p = 2
            start = 2
            if (0x30...0x39).contains(look) {
                // An encoding version: only none or 0 is known.
                guard look == 0x30 else { return nil }
                p += 1
            }
            try path(inValue: true)
            // The crate the symbol was made in, when it is not the one that defined it: not shown.
            if p < s.count, (0x41...0x5A).contains(look) {
                let shown = skipping
                skipping = true
                try path(inValue: false)
                skipping = shown
            }
            // A suffix LLVM adds, ".llvm.1234", is not part of the name.
            if p < s.count {
                guard look == 0x2E else { return nil }
            }
            return out
        } catch {
            return nil
        }
    }

    var look: UInt8 { p < s.count ? s[p] : 0 }

    mutating func emit(_ text: String) throws {
        guard !skipping else { return }
        out += text
        if out.utf8.count > Demangler.outputLimit { throw Failure() }
    }

    mutating func eat(_ byte: UInt8) -> Bool {
        guard look == byte else { return false }
        p += 1
        return true
    }

    mutating func next() throws -> UInt8 {
        guard p < s.count else { throw Failure() }
        defer { p += 1 }
        return s[p]
    }

    mutating func enter() throws {
        depth += 1
        steps += 1
        if depth > 300 || steps > 1_000_000 { throw Failure() }
    }

    /// A base-62 number ended by `_`, plus one: `_` is 0, `0_` is 1 and `a_` is 11.
    mutating func base62() throws -> UInt64 {
        if eat(0x5F) { return 0 }
        var value: UInt64 = 0
        while !eat(0x5F) {
            let c = try next()
            let digit: UInt64
            switch c {
            case 0x30...0x39: digit = UInt64(c - 0x30)
            case 0x61...0x7A: digit = UInt64(c - 0x61) + 10
            case 0x41...0x5A: digit = UInt64(c - 0x41) + 36
            default: throw Failure()
            }
            let (times, overflow) = value.multipliedReportingOverflow(by: 62)
            guard !overflow else { throw Failure() }
            let (sum, overflow2) = times.addingReportingOverflow(digit)
            guard !overflow2 else { throw Failure() }
            value = sum
        }
        let (result, overflow) = value.addingReportingOverflow(1)
        guard !overflow else { throw Failure() }
        return result
    }

    mutating func disambiguator() throws -> UInt64 {
        guard eat(0x73) else { return 0 }
        let value = try base62()
        guard value < UInt64.max else { throw Failure() }
        return value + 1
    }

    mutating func decimal() throws -> Int {
        guard (0x30...0x39).contains(look) else { throw Failure() }
        if look == 0x30 { p += 1; return 0 }
        var value = 0
        while (0x30...0x39).contains(look) {
            value = value * 10 + Int(look - 0x30)
            guard value < 1 << 20 else { throw Failure() }
            p += 1
        }
        return value
    }

    /// An identifier: ASCII, or Punycode after `u`.
    mutating func identifier() throws -> String {
        let isPunycode = eat(0x75)
        let length = try decimal()
        _ = eat(0x5F)
        guard p + length <= s.count else { throw Failure() }
        let raw = String(decoding: s[p..<(p + length)], as: UTF8.self)
        p += length
        guard isPunycode else { return raw }
        // Rust writes Punycode with `_` where RFC 3492 has `-`.
        var encoded = raw
        if let split = encoded.lastIndex(of: "_") { encoded.replaceSubrange(split...split, with: "-") } else { encoded = "-" + encoded }
        guard let decoded = Punycode.decode(encoded) else { throw Failure() }
        return decoded
    }

    mutating func backref(_ body: (inout RustV0Demangler) throws -> Void) throws {
        // The `B` was read just before; a backreference points only to something before it.
        let tag = p - 1
        let target = try base62()
        guard target < UInt64(s.count), start + Int(target) < tag else { throw Failure() }
        let position = start + Int(target)
        let saved = p
        p = position
        try enter()
        try body(&self)
        depth -= 1
        p = saved
    }

    mutating func path(inValue: Bool) throws {
        try enter()
        defer { depth -= 1 }
        let tag = try next()
        switch tag {
        case 0x43:
            let hash = try disambiguator()
            let name = try identifier()
            try emit(name)
            if verbose { try emit("[" + String(hash, radix: 16) + "]") }
        case 0x4D:
            try implPath()
            try emit("<")
            try type()
            try emit(">")
        case 0x58:
            try implPath()
            try emit("<")
            try type()
            try emit(" as ")
            try path(inValue: false)
            try emit(">")
        case 0x59:
            try emit("<")
            try type()
            try emit(" as ")
            try path(inValue: false)
            try emit(">")
        case 0x4E:
            let namespace = try next()
            try path(inValue: inValue)
            let number = try disambiguator()
            let name = try identifier()
            if (0x41...0x5A).contains(namespace) {
                try emit("::{")
                switch namespace {
                case 0x43: try emit("closure")
                case 0x53: try emit("shim")
                default: try emit(String(UnicodeScalar(namespace)))
                }
                if !name.isEmpty { try emit(":" + name) }
                try emit("#\(number)}")
            } else if !name.isEmpty {
                try emit("::" + name)
            }
        case 0x49:
            try path(inValue: inValue)
            if inValue { try emit("::") }
            try emit("<")
            var index = 0
            while !eat(0x45) {
                if index > 0 { try emit(", ") }
                try genericArg()
                index += 1
            }
            try emit(">")
        case 0x42:
            try backref { try $0.path(inValue: inValue) }
        default:
            throw Failure()
        }
    }

    /// The path of an impl block: read, not shown.
    mutating func implPath() throws {
        _ = try disambiguator()
        let shown = skipping
        skipping = true
        try path(inValue: false)
        skipping = shown
    }

    mutating func genericArg() throws {
        if eat(0x4C) {
            try lifetime(try base62())
        } else if eat(0x4B) {
            try constant()
        } else {
            try type()
        }
    }

    mutating func lifetime(_ index: UInt64) throws {
        try emit("'")
        if index == 0 {
            try emit("_")
            return
        }
        guard index <= UInt64(boundLifetimes) else { throw Failure() }
        let depth = boundLifetimes - Int(index)
        if depth < 26 {
            try emit(String(UnicodeScalar(UInt8(0x61 + depth))))
        } else {
            try emit("_\(depth)")
        }
    }

    mutating func binder() throws -> Int {
        guard eat(0x47) else { return 0 }
        let count = try base62() + 1
        guard count < 1000 else { throw Failure() }
        try emit("for<")
        for i in 0..<Int(count) {
            if i > 0 { try emit(", ") }
            boundLifetimes += 1
            try lifetime(1)
        }
        try emit("> ")
        return Int(count)
    }

    static let basicTypes: [UInt8: String] = [
        0x61: "i8", 0x62: "bool", 0x63: "char", 0x64: "f64", 0x65: "str", 0x66: "f32", 0x68: "u8", 0x69: "isize", 0x6A: "usize",
        0x6C: "i32", 0x6D: "u32", 0x6E: "i128", 0x6F: "u128", 0x73: "i16", 0x74: "u16", 0x75: "()", 0x76: "...", 0x78: "i64",
        0x79: "u64", 0x7A: "!", 0x70: "_",
    ]

    mutating func type() throws {
        try enter()
        defer { depth -= 1 }
        let tag = try next()
        if let basic = RustV0Demangler.basicTypes[tag] {
            try emit(basic)
            return
        }
        switch tag {
        case 0x52, 0x51:
            try emit("&")
            if eat(0x4C) {
                let index = try base62()
                if index != 0 {
                    try lifetime(index)
                    try emit(" ")
                }
            }
            if tag == 0x51 { try emit("mut ") }
            try type()
        case 0x50:
            try emit("*const ")
            try type()
        case 0x4F:
            try emit("*mut ")
            try type()
        case 0x41:
            try emit("[")
            try type()
            try emit("; ")
            try constant()
            try emit("]")
        case 0x53:
            try emit("[")
            try type()
            try emit("]")
        case 0x54:
            try emit("(")
            var count = 0
            while !eat(0x45) {
                if count > 0 { try emit(", ") }
                try type()
                count += 1
            }
            if count == 1 { try emit(",") }
            try emit(")")
        case 0x46:
            let bound = try binder()
            if eat(0x55) { try emit("unsafe ") }
            if eat(0x4B) {
                if eat(0x43) {
                    try emit("extern \"C\" ")
                } else {
                    let abi = try identifier()
                    try emit("extern \"" + abi.replacingOccurrences(of: "_", with: "-") + "\" ")
                }
            }
            try emit("fn(")
            var count = 0
            while !eat(0x45) {
                if count > 0 { try emit(", ") }
                try type()
                count += 1
            }
            try emit(")")
            if eat(0x75) {
                // Returns (): nothing is shown.
            } else {
                try emit(" -> ")
                try type()
            }
            boundLifetimes -= bound
        case 0x44:
            try emit("dyn ")
            let bound = try binder()
            var count = 0
            while !eat(0x45) {
                if count > 0 { try emit(" + ") }
                try dynTrait()
                count += 1
            }
            boundLifetimes -= bound
            guard eat(0x4C) else { throw Failure() }
            let index = try base62()
            if index != 0 {
                try emit(" + ")
                try lifetime(index)
            }
        case 0x42:
            try backref { try $0.type() }
        default:
            p -= 1
            try path(inValue: false)
        }
    }

    /// A trait in `dyn A + B`, with its associated types written inside its generic arguments: `Fn<(u8,), Output = u8>`.
    mutating func dynTrait() throws {
        var open = try pathMaybeOpen()
        while eat(0x70) {
            try emit(open ? ", " : "<")
            open = true
            let name = try identifier()
            try emit(name + " = ")
            try type()
        }
        if open { try emit(">") }
    }

    mutating func pathMaybeOpen() throws -> Bool {
        if look == 0x42 {
            p += 1
            var open = false
            try backref { open = try $0.pathMaybeOpen() }
            return open
        }
        if look == 0x49 {
            p += 1
            try path(inValue: false)
            try emit("<")
            var index = 0
            while !eat(0x45) {
                if index > 0 { try emit(", ") }
                try genericArg()
                index += 1
            }
            return true
        }
        try path(inValue: false)
        return false
    }

    mutating func constant() throws {
        try enter()
        defer { depth -= 1 }
        if eat(0x42) {
            try backref { try $0.constant() }
            return
        }
        if eat(0x70) {
            try emit("_")
            return
        }
        let tag = try next()
        guard let typeName = RustV0Demangler.basicTypes[tag] else { throw Failure() }
        let negative = eat(0x6E)
        var digits = ""
        while !eat(0x5F) {
            let c = try next()
            guard (0x30...0x39).contains(c) || (0x61...0x66).contains(c) else { throw Failure() }
            digits.append(Character(UnicodeScalar(c)))
        }
        switch tag {
        case 0x62:
            guard !negative, digits == "0" || digits == "1" else { throw Failure() }
            try emit(digits == "1" ? "true" : "false")
        case 0x63:
            guard !negative, let value = UInt32(digits, radix: 16), let scalar = Unicode.Scalar(value) else { throw Failure() }
            try emit("'" + RustV0Demangler.escaped(scalar) + "'")
        case 0x68, 0x74, 0x6D, 0x79, 0x6F, 0x6A, 0x61, 0x73, 0x6C, 0x78, 0x6E, 0x69:
            let trimmed = digits.drop { $0 == "0" }
            if trimmed.count <= 16, let value = UInt64(trimmed.isEmpty ? "0" : String(trimmed), radix: 16) {
                try emit((negative ? "-" : "") + String(value))
            } else {
                try emit((negative ? "-" : "") + "0x" + (trimmed.isEmpty ? "0" : String(trimmed)))
            }
            if verbose { try emit(": " + typeName) }
        default:
            throw Failure()
        }
    }

    static func escaped(_ scalar: Unicode.Scalar) -> String {
        switch scalar {
        case "\t": return "\\t"
        case "\r": return "\\r"
        case "\n": return "\\n"
        case "'": return "\\'"
        case "\\": return "\\\\"
        default:
            if scalar.value < 0x20 || scalar.value == 0x7F { return String(format: "\\u{%x}", scalar.value) }
            return String(Character(scalar))
        }
    }
}
