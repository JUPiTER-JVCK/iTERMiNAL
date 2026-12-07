import Foundation

/// A binary property list ("bplist00") taken apart: the header, every object (numbers, strings, dates, data,
/// arrays and dictionaries, which hold the numbers of other objects), the offset table that says where each
/// object is, and the 32-byte trailer at the end that says where the table is and which object is the top one.
enum BinaryPlistParser: FormatParser {
    static let identity = FormatIdentity(id: "bplist", name: "a binary property list", detail: "Apple bplist00", hasParser: true)
    static let readLimit = 64 * 1024 * 1024

    static func matches(head: [UInt8], length: Int64) -> Bool {
        length >= 40 && head.count >= 8 && Array(head[0..<6]) == Array("bplist".utf8)
    }

    /// One object, as read from its marker byte on.
    struct Object {
        var number: Int
        var offset: Int64
        var length: Int64
        var kind: String
        /// For a scalar, its value; for an array or dictionary, its size.
        var value: String
        var refs: [Int] = []
        /// For a dictionary, how many of `refs` are keys.
        var keyCount = 0
        var markerLength: Int64 = 1
        var countLength: Int64 = 0
    }

    static func parse(_ source: ByteSource, context: ParseContext) -> ParseOutcome {
        var outcome = ParseOutcome()
        let total = source.count
        let window = ByteWindow(base: 0, bytes: source.read(0..<min(total, Int64(readLimit))))
        let version = String(decoding: window.slice(6, 2) ?? [], as: UTF8.self)
        var roots = [FieldNode(id: "bplist/header", name: "Header", offset: 0, length: 8, kind: .magic, value: "bplist" + version)]
        let trailerAt = total - 32
        let trailer = ByteWindow(source: source, at: trailerAt, count: 32)
        var t = FieldList(idPrefix: "bplist/trailer", window: trailer, endianness: .big)
        t.bytes("Unused", at: trailerAt, length: 5, kind: .padding)
        t.uint("Sort version", at: trailerAt + 5, size: 1)
        let offsetSize = Int(t.uint("Offset size", at: trailerAt + 6, size: 1, value: { FieldText.bytes(Int64($0)) }, note: { _ in "Of each entry in the offset table." }) ?? 0)
        let refSize = Int(t.uint("Reference size", at: trailerAt + 7, size: 1, value: { FieldText.bytes(Int64($0)) },
                                 note: { _ in "Of each object number in an array or dictionary." }) ?? 0)
        let objectCount = t.uint("Objects", at: trailerAt + 8, size: 8) ?? 0
        let top = t.uint("Top object", at: trailerAt + 16, size: 8, note: { _ in "The object the list is: usually a dictionary." }) ?? 0
        let tableAt = Int64(clamping: t.uint("Offset table", at: trailerAt + 24, size: 8, value: { FieldText.hexNumber($0, size: 8) }) ?? 0)
        let trailerNode = FieldNode(id: "bplist/trailer", name: "Trailer", offset: trailerAt, length: 32, value: "\(objectCount) objects", children: .list(t.nodes))

        guard version == "00", (1...8).contains(offsetSize), (1...8).contains(refSize), objectCount > 0, top < objectCount,
              tableAt >= 8, tableAt <= trailerAt, UInt64(trailerAt - tableAt) / UInt64(offsetSize) >= objectCount else {
            if 8 < trailerAt {
                roots.append(FieldNode(id: "bplist/body", name: "Body", offset: 8, length: trailerAt - 8, kind: .bytes, value: FieldText.bytes(trailerAt - 8)))
            }
            roots.append(trailerNode)
            outcome.roots = roots
            outcome.problems.append(version == "00" ? "The trailer does not describe an offset table that fits in the file." : "Version \(version) is not one this reads; only bplist00 is.")
            outcome.summary = "Binary property list, unreadable"
            return outcome
        }

        let shown = Int(min(objectCount, UInt64(context.maxRecords)))
        if objectCount > UInt64(shown) { outcome.listingLimit = "Only the first \(shown) objects are listed." }
        var offsets: [Int64] = []
        offsets.reserveCapacity(shown)
        for index in 0..<shown {
            offsets.append(Int64(clamping: window.uint(tableAt + Int64(index * offsetSize), size: offsetSize, .big) ?? UInt64.max))
        }

        // Each object, read where the table says it is.
        var objects: [Object] = []
        for (number, offset) in offsets.enumerated() {
            if number % 4096 == 0, context.isCancelled() { break }
            guard offset >= 8, offset < tableAt, let object = readObject(window, at: offset, number: number, refSize: refSize, end: tableAt) else {
                outcome.problems.append("Object \(number) is at \(offset), where there is no object.")
                continue
            }
            objects.append(object)
        }
        var byNumber: [Int: Object] = [:]
        for object in objects { byNumber[object.number] = object }
        func label(_ number: Int, depth: Int = 0) -> String {
            guard let object = byNumber[number] else { return "#\(number)" }
            switch object.kind {
            case "string", "UTF-16 string": return "\"\(object.value)\""
            case "array", "set", "dictionary": return depth > 0 ? "#\(number)" : "\(object.kind) #\(number)"
            default: return object.value
            }
        }

        var nodes: [FieldNode] = []
        var reached: Int64 = 8
        for object in objects.sorted(by: { $0.offset < $1.offset }) {
            if object.offset < reached {
                outcome.problems.append("Object \(object.number) overlaps the one before it.")
                continue
            }
            let id = "bplist/objects/\(object.number)"
            var children = [FieldNode(id: id + "/marker", name: "Marker", offset: object.offset, length: object.markerLength, kind: .integer,
                                      value: FieldText.hexNumber(UInt64(window.u8(object.offset) ?? 0), size: 1) + " · " + object.kind)]
            if object.countLength > 0 {
                children.append(FieldNode(id: id + "/count", name: "Count", offset: object.offset + 1, length: object.countLength, kind: .integer,
                                          note: "Fifteen or more: the count is a number object of its own."))
            }
            let body = object.offset + object.markerLength + object.countLength
            var value = object.value
            if !object.refs.isEmpty {
                let keys = object.refs.prefix(object.keyCount).map { label($0, depth: 1) }
                let values = object.refs.dropFirst(object.keyCount).map { label($0, depth: 1) }
                if object.kind == "dictionary" {
                    for (i, key) in keys.enumerated() where i < 2000 {
                        children.append(FieldNode(id: id + "/key\(i + 1)", name: "Key \(i + 1)", offset: body + Int64(i * refSize), length: Int64(refSize), kind: .integer,
                                                  value: "#\(object.refs[i]) · \(key)"))
                    }
                    for (i, entry) in values.enumerated() where i < 2000 {
                        children.append(FieldNode(id: id + "/value\(i + 1)", name: "Value \(i + 1)", offset: body + Int64((object.keyCount + i) * refSize),
                                                  length: Int64(refSize), kind: .integer, value: "#\(object.refs[object.keyCount + i]) · \(keys.count > i ? keys[i] + " = " : "")\(entry)"))
                    }
                    let shownKeys = keys.prefix(8).joined(separator: ", ")
                    value = "\(keys.count) \(keys.count == 1 ? "entry" : "entries")" + (keys.isEmpty ? "" : ": " + shownKeys + (keys.count > 8 ? ", …" : ""))
                } else {
                    for (i, entry) in values.enumerated() where i < 2000 {
                        children.append(FieldNode(id: id + "/item\(i + 1)", name: "Item \(i + 1)", offset: body + Int64(i * refSize), length: Int64(refSize), kind: .integer,
                                                  value: "#\(object.refs[i]) · \(entry)"))
                    }
                }
            } else if object.offset + object.length > body {
                children.append(FieldNode(id: id + "/value", name: "Value", offset: body, length: object.offset + object.length - body,
                                          kind: object.kind.contains("string") ? .text : object.kind == "date" ? .time : object.kind == "data" ? .bytes : .integer,
                                          value: String(object.value.prefix(200))))
            }
            nodes.append(FieldNode(id: id, name: "#\(object.number) \(object.kind)" + (UInt64(object.number) == top ? " (top)" : ""), offset: object.offset,
                                   length: object.length, value: String(value.prefix(200)), children: .list(children)))
            reached = object.offset + object.length
        }
        let objectsEnd = max(8, nodes.last?.end ?? 8)
        roots.append(FieldNode(id: "bplist/objects", name: "Objects", offset: 8, length: objectsEnd - 8, value: "\(nodes.count)", children: .list(nodes)))
        if objectsEnd < tableAt {
            roots.append(FieldNode(id: "bplist/unused", name: "Unused", offset: objectsEnd, length: tableAt - objectsEnd, kind: .bytes, value: FieldText.bytes(tableAt - objectsEnd),
                                   note: "No object in the table is here."))
        }
        let tableLength = Int64(offsets.count * offsetSize)
        let offsetsSnapshot = offsets
        roots.append(FieldNode(id: "bplist/table", name: "Offset table", offset: tableAt, length: tableLength, value: "\(offsets.count) offsets",
                               note: "Where each object is, by its number.",
                               children: .deferred(DeferredChildren {
                                   offsetsSnapshot.enumerated().map { i, offset in
                                       FieldNode(id: "bplist/table/\(i)", name: "#\(i)", offset: tableAt + Int64(i * offsetSize), length: Int64(offsetSize),
                                                 kind: .integer, value: FieldText.hexNumber(UInt64(clamping: offset), size: offsetSize))
                                   }
                               })))
        if tableAt + tableLength < trailerAt {
            roots.append(FieldNode(id: "bplist/gap", name: "Unused", offset: tableAt + tableLength, length: trailerAt - tableAt - tableLength, kind: .bytes,
                                   value: FieldText.bytes(trailerAt - tableAt - tableLength)))
        }
        roots.append(trailerNode)
        outcome.roots = roots
        let topObject = byNumber[Int(top)]
        outcome.summary = "Binary property list, \(objectCount) objects" + (topObject.map { ", the top one \(a($0.kind))" + ($0.keyCount > 0 ? " of \($0.keyCount) entries" : "") } ?? "")
        return outcome
    }

    static func a(_ kind: String) -> String {
        ["array", "integer", "UTF-16 string", "UID"].contains(kind) ? (kind == "UTF-16 string" ? "a UTF-16 string" : "an \(kind)") : "a \(kind)"
    }

    /// The object whose marker is at `offset`.
    static func readObject(_ window: ByteWindow, at offset: Int64, number: Int, refSize: Int, end: Int64) -> Object? {
        guard let marker = window.u8(offset) else { return nil }
        let high = marker >> 4
        let low = Int(marker & 0x0F)
        var object = Object(number: number, offset: offset, length: 1, kind: "?", value: "")
        // A count of 15 means the count follows as an integer object.
        func count() -> Int? {
            guard low == 0x0F else { return low }
            guard let intMarker = window.u8(offset + 1), intMarker >> 4 == 1 else { return nil }
            let size = 1 << Int(intMarker & 0x0F)
            guard size <= 8, let value = window.uint(offset + 2, size: size, .big), value < UInt64(Int32.max) else { return nil }
            object.countLength = 1 + Int64(size)
            return Int(value)
        }
        switch high {
        case 0x0:
            switch marker {
            case 0x00: object.kind = "null"; object.value = "null"
            case 0x08: object.kind = "boolean"; object.value = "false"
            case 0x09: object.kind = "boolean"; object.value = "true"
            case 0x0F: object.kind = "fill"; object.value = "fill"
            default: return nil
            }
        case 0x1:
            let size = 1 << low
            guard size <= 16, let raw = window.uint(offset + 1 + Int64(max(0, size - 8)), size: min(size, 8), .big) else { return nil }
            object.kind = "integer"
            object.value = size >= 8 ? "\(Int64(bitPattern: raw))" : "\(raw)"
            object.length = 1 + Int64(size)
        case 0x2:
            let size = 1 << low
            guard size == 4 || size == 8, let raw = window.uint(offset + 1, size: size, .big) else { return nil }
            object.kind = "real"
            object.value = size == 4 ? "\(Float(bitPattern: UInt32(raw)))" : "\(Double(bitPattern: raw))"
            object.length = 1 + Int64(size)
        case 0x3:
            guard marker == 0x33, let raw = window.u64(offset + 1, .big) else { return nil }
            let seconds = Double(bitPattern: raw)
            object.kind = "date"
            let date = Date(timeIntervalSinceReferenceDate: seconds)
            object.value = seconds.isFinite ? ISO8601DateFormatter().string(from: date) : "\(seconds)"
            object.length = 9
        case 0x4, 0x5, 0x6:
            guard let n = count() else { return nil }
            let bytes = Int64(high == 0x6 ? n * 2 : n)
            let start = offset + 1 + object.countLength
            guard start + bytes <= end, let content = window.slice(start, Int(bytes)) else { return nil }
            switch high {
            case 0x4:
                object.kind = "data"
                object.value = FieldText.bytes(bytes) + (bytes > 0 ? ": " + FieldText.hex(content, limit: 12) : "")
            case 0x5:
                object.kind = "string"
                object.value = String(decoding: content, as: UTF8.self)
            default:
                object.kind = "UTF-16 string"
                var units: [UInt16] = []
                var i = content.startIndex
                while i + 1 < content.endIndex { units.append(UInt16(content[i]) << 8 | UInt16(content[i + 1])); i += 2 }
                object.value = String(decoding: units, as: UTF16.self)
            }
            object.length = 1 + object.countLength + bytes
        case 0x8:
            let size = low + 1
            guard let raw = window.uint(offset + 1, size: size, .big) else { return nil }
            object.kind = "UID"
            object.value = "UID \(raw)"
            object.length = 1 + Int64(size)
        case 0xA, 0xC, 0xD:
            guard let n = count() else { return nil }
            let refs = high == 0xD ? n * 2 : n
            let start = offset + 1 + object.countLength
            guard start + Int64(refs * refSize) <= end else { return nil }
            for i in 0..<refs {
                guard let raw = window.uint(start + Int64(i * refSize), size: refSize, .big) else { return nil }
                object.refs.append(Int(clamping: raw))
            }
            object.kind = high == 0xA ? "array" : high == 0xC ? "set" : "dictionary"
            object.keyCount = high == 0xD ? n : 0
            object.value = "\(n) \(n == 1 ? "item" : "items")"
            object.length = 1 + object.countLength + Int64(refs * refSize)
        default:
            return nil
        }
        return object
    }
}
