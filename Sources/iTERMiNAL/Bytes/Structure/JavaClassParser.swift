import Foundation

/// A Java class file taken apart: its version, the constant pool (every name, string and number the class uses),
/// the class's own flags and names, its interfaces, fields and methods, and their attributes, with each method's
/// bytecode as a field of its own. Names are shown resolved: a method is "main ([Ljava/lang/String;)V", not "#7 #8".
enum JavaClassParser: FormatParser {
    static let identity = FormatIdentity(id: "class", name: "a Java class file", detail: "JVM bytecode", hasParser: true)
    /// The most of a class file read. The largest real ones are a few megabytes.
    static let readLimit = 64 * 1024 * 1024

    static func matches(head: [UInt8], length: Int64) -> Bool {
        guard head.count >= 10, head[0] == 0xCA, head[1] == 0xFE, head[2] == 0xBA, head[3] == 0xBE else { return false }
        let major = Int(head[6]) << 8 | Int(head[7])
        return major >= 45 && major < 200
    }

    static func javaVersion(_ major: UInt64) -> String {
        switch major {
        case 45: return "Java 1.0 or 1.1"
        case 46...48: return "Java 1.\(major - 44)"
        case 49...: return "Java \(major - 44)"
        default: return "before Java 1.0"
        }
    }

    enum FlagContext { case type, field, method, nested }

    static func flags(_ raw: UInt64, _ context: FlagContext) -> String {
        var names: [(UInt64, String)] = [(0x0001, "public"), (0x0002, "private"), (0x0004, "protected"), (0x0008, "static"), (0x0010, "final")]
        switch context {
        case .type:
            names = [(0x0001, "public"), (0x0010, "final"), (0x0020, "super"), (0x0200, "interface"), (0x0400, "abstract"), (0x1000, "synthetic"),
                     (0x2000, "annotation"), (0x4000, "enum"), (0x8000, "module")]
        case .field:
            names += [(0x0040, "volatile"), (0x0080, "transient"), (0x1000, "synthetic"), (0x4000, "enum")]
        case .method:
            names += [(0x0020, "synchronized"), (0x0040, "bridge"), (0x0080, "varargs"), (0x0100, "native"), (0x0400, "abstract"), (0x0800, "strict"),
                      (0x1000, "synthetic")]
        case .nested:
            names += [(0x0200, "interface"), (0x0400, "abstract"), (0x1000, "synthetic"), (0x2000, "annotation"), (0x4000, "enum")]
        }
        let set = names.filter { raw & $0.0 != 0 }.map { $0.1 }
        return FieldText.hexNumber(raw, size: 2) + (set.isEmpty ? "" : " · " + set.joined(separator: ", "))
    }

    static func tagName(_ tag: UInt8) -> String {
        switch tag {
        case 1: return "Utf8"
        case 3: return "Integer"
        case 4: return "Float"
        case 5: return "Long"
        case 6: return "Double"
        case 7: return "Class"
        case 8: return "String"
        case 9: return "Fieldref"
        case 10: return "Methodref"
        case 11: return "InterfaceMethodref"
        case 12: return "NameAndType"
        case 15: return "MethodHandle"
        case 16: return "MethodType"
        case 17: return "Dynamic"
        case 18: return "InvokeDynamic"
        case 19: return "Module"
        case 20: return "Package"
        default: return "tag \(tag)"
        }
    }

    /// The bytes after the tag, for each tag but Utf8.
    static func entrySize(_ tag: UInt8) -> Int64? {
        switch tag {
        case 7, 8, 16, 19, 20: return 2
        case 15: return 3
        case 3, 4, 9, 10, 11, 12, 17, 18: return 4
        case 5, 6: return 8
        default: return nil
        }
    }

    /// The constant pool, read: each entry's tag, where it is, and its raw numbers, so that names can be put together.
    struct Pool {
        var tags: [UInt8] = []
        var offsets: [Int64] = []
        var lengths: [Int64] = []
        var utf8: [Int: String] = [:]
        var refs: [Int: (UInt64, UInt64)] = [:]
        var numbers: [Int: String] = [:]

        func string(_ index: UInt64) -> String? { utf8[Int(index)] }

        /// What an entry stands for, in words: a name, a string, a member "java/io/PrintStream.println (Ljava/lang/String;)V".
        func describe(_ index: UInt64, depth: Int = 0) -> String {
            let i = Int(index)
            guard i > 0, i < tags.count, depth < 4 else { return "#\(index)" }
            switch tags[i] {
            case 1: return utf8[i] ?? "#\(index)"
            case 3, 4, 5, 6: return numbers[i] ?? "#\(index)"
            case 7, 8, 16, 19, 20: return refs[i].map { describe($0.0, depth: depth + 1) } ?? "#\(index)"
            case 9, 10, 11: return refs[i].map { describe($0.0, depth: depth + 1) + "." + describe($0.1, depth: depth + 1) } ?? "#\(index)"
            case 12: return refs[i].map { describe($0.0, depth: depth + 1) + " " + describe($0.1, depth: depth + 1) } ?? "#\(index)"
            case 15: return refs[i].map { "kind \($0.0), " + describe($0.1, depth: depth + 1) } ?? "#\(index)"
            case 17, 18: return refs[i].map { "bootstrap \($0.0), " + describe($0.1, depth: depth + 1) } ?? "#\(index)"
            default: return "#\(index)"
            }
        }
    }

    /// Java's modified UTF-8: a zero is written C0 80, and characters past FFFF as two surrogates of three bytes each.
    static func modifiedUTF8(_ bytes: ArraySlice<UInt8>) -> String {
        var units: [UInt16] = []
        var i = bytes.startIndex
        while i < bytes.endIndex {
            let b = bytes[i]
            if b & 0x80 == 0 {
                units.append(UInt16(b)); i += 1
            } else if b & 0xE0 == 0xC0, i + 1 < bytes.endIndex {
                units.append(UInt16(b & 0x1F) << 6 | UInt16(bytes[i + 1] & 0x3F)); i += 2
            } else if b & 0xF0 == 0xE0, i + 2 < bytes.endIndex {
                units.append(UInt16(b & 0x0F) << 12 | UInt16(bytes[i + 1] & 0x3F) << 6 | UInt16(bytes[i + 2] & 0x3F)); i += 3
            } else {
                units.append(0xFFFD); i += 1
            }
        }
        return String(decoding: units, as: UTF16.self)
    }

    static func parse(_ source: ByteSource, context: ParseContext) -> ParseOutcome {
        var outcome = ParseOutcome()
        let total = source.count
        let window = ByteWindow(base: 0, bytes: source.read(0..<min(total, Int64(readLimit))))
        if total > Int64(readLimit) { outcome.problems.append("Only the first \(FieldText.bytes(Int64(readLimit))) are read.") }
        var f = FieldList(idPrefix: "class", window: window, endianness: .big)
        f.bytes("Signature", at: 0, length: 4, kind: .magic, value: "CA FE BA BE")
        f.uint("Minor version", at: 4, size: 2)
        let major = f.uint("Major version", at: 6, size: 2, value: { "\($0) · \(javaVersion($0))" }) ?? 0
        let poolCount = f.uint("Constant pool count", at: 8, size: 2, note: { _ in "One more than the entries, which are numbered from 1." }) ?? 0

        // The constant pool.
        var pool = Pool()
        pool.tags = [0]
        pool.offsets = [10]
        pool.lengths = [0]
        var at: Int64 = 10
        var poolBroken = false
        var index = 1
        while index < Int(poolCount) {
            guard let tag = window.u8(at) else { poolBroken = true; break }
            var size: Int64
            if tag == 1 {
                guard let length = window.u16(at + 1, .big), let text = window.slice(at + 3, Int(length)) else { poolBroken = true; break }
                pool.utf8[index] = modifiedUTF8(text)
                size = 2 + Int64(length)
            } else if let known = entrySize(tag) {
                size = known
                guard window.has(at + 1, Int(size)) else { poolBroken = true; break }
                switch tag {
                case 7, 8, 16, 19, 20: pool.refs[index] = (UInt64(window.u16(at + 1, .big) ?? 0), 0)
                case 15: pool.refs[index] = (UInt64(window.u8(at + 1) ?? 0), UInt64(window.u16(at + 2, .big) ?? 0))
                case 9, 10, 11, 12, 17, 18: pool.refs[index] = (UInt64(window.u16(at + 1, .big) ?? 0), UInt64(window.u16(at + 3, .big) ?? 0))
                case 3: pool.numbers[index] = "\(Int32(bitPattern: window.u32(at + 1, .big) ?? 0))"
                case 4: pool.numbers[index] = "\(Float(bitPattern: window.u32(at + 1, .big) ?? 0))f"
                case 5: pool.numbers[index] = "\(Int64(bitPattern: window.u64(at + 1, .big) ?? 0))L"
                default: pool.numbers[index] = "\(Double(bitPattern: window.u64(at + 1, .big) ?? 0))"
                }
            } else {
                outcome.problems.append("Constant pool entry \(index) has the unknown tag \(tag), so the rest of the file cannot be read.")
                poolBroken = true
                break
            }
            pool.tags.append(tag)
            pool.offsets.append(at)
            pool.lengths.append(1 + size)
            at += 1 + size
            index += 1
            // A long or a double takes two numbers in the pool.
            if tag == 5 || tag == 6 {
                pool.tags.append(0)
                pool.offsets.append(at)
                pool.lengths.append(0)
                index += 1
            }
        }
        let poolEnd = at
        let poolSnapshot = pool
        f.add(FieldNode(id: "class/pool", name: "Constant pool", offset: 10, length: poolEnd - 10, value: "\(pool.tags.count - 1) entries",
                        note: "Every name, type, string and number the class uses, which the rest of the file refers to by number.",
                        children: .deferred(DeferredChildren { poolNodes(poolSnapshot, window: window) })))
        if poolBroken {
            if outcome.problems.isEmpty { outcome.problems.append("The file ends inside the constant pool.") }
            f.add(FieldNode(id: "class/rest", name: "Not read", offset: poolEnd, length: total - poolEnd, kind: .problem, value: FieldText.bytes(total - poolEnd)))
            outcome.roots = f.nodes
            outcome.summary = "Java class file, \(javaVersion(major)), broken constant pool"
            return outcome
        }

        let accessFlags = f.uint("Access flags", at: at, size: 2, kind: .flags, value: { flags($0, .type) }) ?? 0
        let thisClass = f.uint("This class", at: at + 2, size: 2, value: { "#\($0) · \(pool.describe($0))" }) ?? 0
        f.uint("Super class", at: at + 4, size: 2, value: { $0 == 0 ? "0 · none (java/lang/Object)" : "#\($0) · \(pool.describe($0))" })
        at += 6
        let interfaceCount = f.uint("Interface count", at: at, size: 2) ?? 0
        at += 2
        if interfaceCount > 0 {
            let start = at
            f.group("Interfaces", at: start, length: Int64(interfaceCount) * 2) { g in
                for i in 0..<Int64(interfaceCount) {
                    g.uint("Interface", at: start + i * 2, size: 2, value: { "#\($0) · \(pool.describe($0))" })
                }
            }
            at += Int64(interfaceCount) * 2
        }

        for (title, single, memberKind) in [("Fields", "Field", FlagContext.field), ("Methods", "Method", FlagContext.method)] {
            guard !f.truncated, let count = f.uint("\(single) count", at: at, size: 2) else { break }
            at += 2
            let start = at
            var members: [FieldNode] = []
            let groupID = f.claimID(title)
            for i in 0..<Int(count) {
                guard let flagsRaw = window.u16(at, .big), let nameIndex = window.u16(at + 2, .big), let descriptor = window.u16(at + 4, .big),
                      let attributeCount = window.u16(at + 6, .big) else {
                    outcome.problems.append("The file ends inside the \(title.lowercased()).")
                    at = window.end
                    break
                }
                let id = groupID + "/\(i + 1)"
                let name = pool.describe(UInt64(nameIndex))
                let type = pool.describe(UInt64(descriptor))
                var children: [FieldNode] = [
                    FieldNode(id: id + "/flags", name: "Access flags", offset: at, length: 2, kind: .flags, value: flags(UInt64(flagsRaw), memberKind)),
                    FieldNode(id: id + "/name", name: "Name", offset: at + 2, length: 2, kind: .integer, value: "#\(nameIndex) · \(name)"),
                    FieldNode(id: id + "/descriptor", name: "Descriptor", offset: at + 4, length: 2, kind: .integer, value: "#\(descriptor) · \(type)"),
                    FieldNode(id: id + "/attributes", name: "Attribute count", offset: at + 6, length: 2, kind: .integer, value: "\(attributeCount)"),
                ]
                var p = at + 8
                let (attributes, end, ok) = attributeNodes(window, at: p, count: Int(attributeCount), pool: pool, id: id)
                children += attributes
                p = end
                members.append(FieldNode(id: id, name: name, offset: at, length: p - at, value: type, note: flags(UInt64(flagsRaw), memberKind),
                                         children: .list(children)))
                at = p
                if !ok {
                    outcome.problems.append("An attribute of \(name) runs past the end of the file.")
                    break
                }
                if members.count >= 65_535 || context.isCancelled() { break }
            }
            f.add(FieldNode(id: groupID, name: title, offset: start, length: at - start, value: "\(members.count)", children: .list(members)))
        }
        if !f.truncated, at < window.end, let count = window.u16(at, .big) {
            f.uint("Attribute count", at: at, size: 2)
            let (attributes, end, ok) = attributeNodes(window, at: at + 2, count: Int(count), pool: pool, id: "class/attributes")
            f.add(FieldNode(id: "class/attributes", name: "Attributes", offset: at + 2, length: end - at - 2, value: "\(attributes.count)", children: .list(attributes)))
            if !ok { outcome.problems.append("A class attribute runs past the end of the file.") }
            at = end
        }
        if at < total {
            f.add(FieldNode(id: "class/after", name: "Data after the class", offset: at, length: total - at, kind: .bytes, value: FieldText.bytes(total - at)))
            outcome.problems.append("There are \(FieldText.bytes(total - at)) after the end of the class.")
        }
        outcome.roots = f.nodes
        let kind = accessFlags & 0x8000 != 0 ? "module" : accessFlags & 0x2000 != 0 ? "annotation" : accessFlags & 0x200 != 0 ? "interface" : accessFlags & 0x4000 != 0 ? "enum" : "class"
        let fieldsAndMethods = outcome.roots.filter { $0.name == "Fields" || $0.name == "Methods" }.map { "\($0.value ?? "0") \($0.name.lowercased())" }
        outcome.summary = "Java \(kind) \(pool.describe(thisClass).replacingOccurrences(of: "/", with: ".")), \(javaVersion(major))"
            + (fieldsAndMethods.isEmpty ? "" : ", " + fieldsAndMethods.joined(separator: ", "))
        return outcome
    }

    /// `count` attributes from `start`: each a name, a length and that many bytes. A Code attribute is opened up.
    static func attributeNodes(_ window: ByteWindow, at start: Int64, count: Int, pool: Pool, id: String, depth: Int = 0) -> ([FieldNode], Int64, Bool) {
        var nodes: [FieldNode] = []
        var at = start
        for i in 0..<count {
            guard let nameIndex = window.u16(at, .big), let length32 = window.u32(at + 2, .big), window.has(at + 6, Int(length32)) else {
                return (nodes, at, false)
            }
            let length = Int64(length32)
            let name = pool.describe(UInt64(nameIndex))
            let nodeID = id + "/\(FieldList.slug(name))\(i + 1)"
            var children: [FieldNode] = [
                FieldNode(id: nodeID + "/name", name: "Name", offset: at, length: 2, kind: .integer, value: "#\(nameIndex) · \(name)"),
                FieldNode(id: nodeID + "/length", name: "Length", offset: at + 2, length: 4, kind: .integer, value: FieldText.bytes(length)),
            ]
            let body = at + 6
            var value: String? = FieldText.bytes(length)
            if name == "Code", length >= 12, depth == 0 {
                var f = FieldList(idPrefix: nodeID, window: window, endianness: .big)
                f.uint("Max stack", at: body, size: 2)
                f.uint("Max locals", at: body + 2, size: 2)
                let codeLength = Int64(f.uint("Code length", at: body + 4, size: 4) ?? 0)
                f.bytes("Bytecode", at: body + 8, length: codeLength, note: "The method's instructions, for the JVM to run.")
                var p = body + 8 + codeLength
                if let handlers = f.uint("Exception table length", at: p, size: 2) {
                    p += 2
                    if handlers > 0 {
                        let tableStart = p
                        f.group("Exception table", at: tableStart, length: Int64(handlers) * 8) { g in
                            for h in 0..<Int64(handlers) {
                                let e = tableStart + h * 8
                                g.group("Handler", at: e, length: 8) { x in
                                    x.uint("Start", at: e, size: 2)
                                    x.uint("End", at: e + 2, size: 2)
                                    x.uint("Handler", at: e + 4, size: 2)
                                    x.uint("Catches", at: e + 6, size: 2, value: { $0 == 0 ? "0 · anything (finally)" : "#\($0) · \(pool.describe($0))" })
                                }
                            }
                        }
                        p += Int64(handlers) * 8
                    }
                    if let inner = f.uint("Attribute count", at: p, size: 2), p + 2 <= body + length {
                        let (nested, _, _) = attributeNodes(window, at: p + 2, count: Int(inner), pool: pool, id: nodeID, depth: depth + 1)
                        for node in nested where node.end <= body + length { f.add(node) }
                    }
                }
                children += f.nodes.filter { $0.end <= body + length }
                value = "\(FieldText.bytes(codeLength)) of bytecode"
            } else if ["SourceFile", "Signature", "NestHost", "ModuleMainClass"].contains(name), length == 2, let index = window.u16(body, .big) {
                value = pool.describe(UInt64(index))
                children.append(FieldNode(id: nodeID + "/value", name: "Value", offset: body, length: 2, kind: .integer, value: "#\(index) · \(value ?? "")"))
            } else if name == "ConstantValue", length == 2, let index = window.u16(body, .big) {
                value = pool.describe(UInt64(index))
                children.append(FieldNode(id: nodeID + "/value", name: "Value", offset: body, length: 2, kind: .integer, value: "#\(index) · \(value ?? "")"))
            } else if length > 0 {
                children.append(FieldNode(id: nodeID + "/data", name: "Data", offset: body, length: length, kind: .bytes, value: FieldText.bytes(length)))
            }
            nodes.append(FieldNode(id: nodeID, name: name, offset: at, length: 6 + length, value: value, children: .list(children)))
            at = body + length
        }
        return (nodes, at, true)
    }

    static func poolNodes(_ pool: Pool, window: ByteWindow) -> [FieldNode] {
        var nodes: [FieldNode] = []
        for index in 1..<pool.tags.count {
            let tag = pool.tags[index]
            guard tag != 0 else { continue }
            let at = pool.offsets[index]
            let id = "class/pool/\(index)"
            var children = [FieldNode(id: id + "/tag", name: "Tag", offset: at, length: 1, kind: .integer, value: "\(tag) · \(tagName(tag))")]
            if tag == 1 {
                children.append(FieldNode(id: id + "/length", name: "Length", offset: at + 1, length: 2, kind: .integer, value: FieldText.bytes(pool.lengths[index] - 3)))
                if pool.lengths[index] > 3 {
                    children.append(FieldNode(id: id + "/text", name: "Text", offset: at + 3, length: pool.lengths[index] - 3, kind: .text, value: pool.utf8[index]))
                }
            } else {
                children.append(FieldNode(id: id + "/value", name: "Value", offset: at + 1, length: pool.lengths[index] - 1, kind: .integer,
                                          value: pool.describe(UInt64(index))))
            }
            let shown = pool.describe(UInt64(index))
            nodes.append(FieldNode(id: id, name: "#\(index) \(tagName(tag))", offset: at, length: pool.lengths[index],
                                   value: String(shown.prefix(200)), children: .list(children)))
        }
        return nodes
    }
}
