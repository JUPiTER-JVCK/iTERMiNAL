import Foundation

/// A Finder `.DS_Store` file taken apart. It is a "buddy allocator": a header, then blocks of powers of two,
/// one of which says where the others are and names the "DSDB" block, which is the root of a B-tree of records.
/// Each record is a file name, a four-letter code saying what it is about (where its icon is, how its window is
/// shown, its Spotlight comment), a type, and a value.
enum DSStoreParser: FormatParser {
    static let identity = FormatIdentity(id: "dsstore", name: "a Finder .DS_Store file", detail: "folder view settings", hasParser: true)
    static let maxBlockSize: Int64 = 1 << 20

    static func matches(head: [UInt8], length: Int64) -> Bool {
        head.count >= 36 && Array(head[0..<8]) == [0, 0, 0, 1, 0x42, 0x75, 0x64, 0x31]
    }

    static func codeName(_ code: String) -> String? {
        let names: [String: String] = [
            "Iloc": "icon position", "bwsp": "window settings", "lsvp": "list view settings", "lsvP": "list view settings", "icvp": "icon view settings",
            "vSrn": "format version", "fwi0": "window frame and view", "fwsw": "sidebar width", "fwvh": "window height", "dilc": "desktop icon position",
            "dscl": "opens in list view", "cmmt": "Spotlight comment", "extn": "file name extension", "icgo": "icon view options", "icsp": "icon view scroll",
            "icvo": "icon view options", "icvt": "icon label size", "info": "Get Info window", "logS": "logical size", "lg1S": "logical size",
            "phyS": "physical size", "ph1S": "physical size", "lssp": "list view scroll", "lsvo": "list view options", "lsvt": "list view text size",
            "modD": "modified", "moDD": "modified", "pict": "background picture", "vstl": "view style", "ptbL": "put-back folder (Trash)",
            "ptbN": "put-back name (Trash)", "BKGD": "background", "GRP0": "group by", "ICVO": "icon view options", "LSVO": "list view options",
            "vmod": "view mode", "clip": "text clipping",
        ]
        return names[code]
    }

    struct Block {
        let offset: Int64
        let size: Int64
    }

    static func parse(_ source: ByteSource, context: ParseContext) -> ParseOutcome {
        var outcome = ParseOutcome()
        let total = source.count
        let headWindow = ByteWindow(source: source, at: 0, count: 36)
        var h = FieldList(idPrefix: "dsstore/header", window: headWindow, endianness: .big)
        h.uint("Alignment", at: 0, size: 4, note: { _ in "Always 1. Every offset in the file is counted from after these four bytes." })
        h.text("Magic", at: 4, length: 4)
        let rootOffset = Int64(h.uint("Root block offset", at: 8, size: 4, value: { FieldText.hexNumber($0, size: 4) }) ?? 0)
        let rootSize = Int64(h.uint("Root block size", at: 12, size: 4, value: { FieldText.bytes(Int64($0)) }) ?? 0)
        let copy = Int64(h.uint("Root block offset again", at: 16, size: 4, value: { FieldText.hexNumber($0, size: 4) }) ?? 0)
        h.bytes("Unknown", at: 20, length: 16)
        if copy != rootOffset { outcome.problems.append("The two copies of the root block's offset differ.") }
        var roots = [FieldNode(id: "dsstore/header", name: "Header", offset: 0, length: min(36, total), value: "Bud1", children: .list(h.nodes))]

        // The root block: the table of blocks, the table of contents, and the free lists.
        let rootAt = rootOffset + 4
        guard rootAt >= 36, rootAt < total, rootSize >= 8 else {
            outcome.roots = roots
            outcome.problems.append("The root block is not in the file.")
            outcome.summary = ".DS_Store, unreadable"
            return outcome
        }
        let rootWindow = ByteWindow(source: source, at: rootAt, count: Int(min(rootSize, maxBlockSize)))
        var r = FieldList(idPrefix: "dsstore/root", window: rootWindow, endianness: .big)
        let blockCount = Int(min(r.uint("Blocks", at: rootAt, size: 4) ?? 0, 65_536))
        r.uint("Unknown", at: rootAt + 4, size: 4)
        var addresses: [UInt32] = []
        let slots = (blockCount + 255) / 256 * 256
        if slots > 0, rootAt + 8 < rootWindow.end {
            // Only what the block holds: a count bigger than the block is the file lying.
            let held = min(blockCount, Int((rootWindow.end - rootAt - 8) / 4))
            if held < blockCount { outcome.problems.append("The root block says there are \(blockCount) blocks and has room for \(held).") }
            for i in 0..<held { addresses.append(rootWindow.u32(rootAt + 8 + Int64(i * 4), .big) ?? 0) }
            let tableAt = rootAt + 8
            let shownAddresses = addresses
            r.add(FieldNode(id: "dsstore/root/addresses", name: "Block addresses", offset: tableAt, length: min(Int64(slots * 4), rootWindow.end - tableAt),
                            value: "\(blockCount) blocks", note: "Each the block's offset with the power of two of its size in the low five bits; room is kept for 256 at a time.",
                            children: .deferred(DeferredChildren {
                                shownAddresses.enumerated().map { i, address in
                                    FieldNode(id: "dsstore/root/addresses/\(i)", name: "Block \(i)", offset: tableAt + Int64(i * 4), length: 4, kind: .integer,
                                              value: address == 0 ? "free" : "\(FieldText.bytes(Int64(1) << Int64(address & 0x1F))) at \(FieldText.hexNumber(UInt64(address & ~0x1F), size: 4))")
                                }
                            })))
        }
        var p = rootAt + 8 + Int64(slots * 4)
        var toc: [(name: String, block: UInt32)] = []
        if let tocCount = r.uint("Directory entries", at: p, size: 4) {
            p += 4
            for _ in 0..<min(Int(tocCount), 256) {
                guard let length = rootWindow.u8(p), let nameBytes = rootWindow.slice(p + 1, Int(length)), let block = rootWindow.u32(p + 1 + Int64(length), .big) else {
                    r.problem("The directory is cut off.", at: p)
                    break
                }
                let name = String(decoding: nameBytes, as: UTF8.self)
                toc.append((name, block))
                r.add(FieldNode(id: r.claimID("Entry " + name), name: "Directory entry", offset: p, length: 5 + Int64(length), kind: .text,
                                value: "\(name) → block \(block)", note: "A name for a block: DSDB is the root of the records."))
                p += 5 + Int64(length)
            }
        }
        let freeStart = p
        var freeOK = true
        for _ in 0..<32 {
            guard let count = rootWindow.u32(p, .big), rootWindow.has(p + 4, Int(count) * 4) else { freeOK = false; break }
            p += 4 + Int64(count) * 4
        }
        if freeOK, p > freeStart {
            r.add(FieldNode(id: "dsstore/root/free", name: "Free lists", offset: freeStart, length: p - freeStart, kind: .bytes, value: FieldText.bytes(p - freeStart),
                            note: "For each of the 32 sizes, the blocks of that size not in use."))
        }
        roots.append(FieldNode(id: "dsstore/root", name: "Root block", offset: rootAt, length: min(rootSize, total - rootAt),
                               value: "\(blockCount) blocks", children: .list(r.nodes)))

        // The records: from the DSDB block down the B-tree.
        func block(_ number: UInt32) -> Block? {
            guard Int(number) < addresses.count else { return nil }
            let address = addresses[Int(number)]
            guard address != 0 else { return nil }
            let offset = Int64(address & ~0x1F) + 4
            let size = Int64(1) << Int64(address & 0x1F)
            guard offset >= 36, offset < total else { return nil }
            return Block(offset: offset, size: min(size, total - offset))
        }
        var placed: [Int: FieldNode] = [:]
        var records = 0
        var visited = Set<UInt32>()
        var fileNames = Set<String>()
        func node(_ number: UInt32, depth: Int) {
            guard depth < 16, !visited.contains(number), records < context.maxRecords, let b = block(number) else { return }
            visited.insert(number)
            let window = ByteWindow(source: source, at: b.offset, count: Int(min(b.size, maxBlockSize)))
            let id = "dsstore/block\(number)"
            var f = FieldList(idPrefix: id, window: window, endianness: .big)
            let next = UInt32(f.uint("Rightmost child", at: b.offset, size: 4, value: { $0 == 0 ? "0 · a leaf" : "block \($0)" }) ?? 0)
            let count = Int(f.uint("Records", at: b.offset + 4, size: 4) ?? 0)
            var at = b.offset + 8
            var children: [UInt32] = []
            for i in 0..<count {
                if records >= context.maxRecords { break }
                if next != 0 {
                    guard let child = window.u32(at, .big) else { f.problem("The block ends before its records do.", at: at); break }
                    f.add(FieldNode(id: id + "/child\(i)", name: "Child", offset: at, length: 4, kind: .integer, value: "block \(child)"))
                    children.append(child)
                    at += 4
                }
                guard let record = readRecord(window, at: at, id: id + "/record\(i + 1)") else {
                    f.problem("Record \(i + 1) cannot be read.", at: at, length: window.end - at)
                    outcome.problems.append("A record in block \(number) cannot be read.")
                    break
                }
                f.add(record.node)
                fileNames.insert(record.fileName)
                records += 1
                at = record.node.end
            }
            if next != 0 { children.append(next) }
            placed[Int(number)] = FieldNode(id: id, name: "Block \(number) · \(next == 0 ? "leaf" : "node")", offset: b.offset, length: b.size,
                                            value: "\(count) \(count == 1 ? "record" : "records")", children: .list(f.nodes))
            for child in children { node(child, depth: depth + 1) }
        }
        var levels: UInt64 = 0
        if let dsdb = toc.first(where: { $0.name == "DSDB" }), let b = block(dsdb.block) {
            let window = ByteWindow(source: source, at: b.offset, count: 20)
            var f = FieldList(idPrefix: "dsstore/block\(dsdb.block)", window: window, endianness: .big)
            let rootNode = UInt32(f.uint("Root node", at: b.offset, size: 4, value: { "block \($0)" }) ?? 0)
            levels = f.uint("Levels", at: b.offset + 4, size: 4) ?? 0
            f.uint("Records", at: b.offset + 8, size: 4)
            f.uint("Nodes", at: b.offset + 12, size: 4)
            f.uint("Page size", at: b.offset + 16, size: 4, value: { FieldText.bytes(Int64($0)) })
            visited.insert(dsdb.block)
            placed[Int(dsdb.block)] = FieldNode(id: "dsstore/block\(dsdb.block)", name: "Block \(dsdb.block) · DSDB", offset: b.offset, length: b.size,
                                                value: "the B-tree's root", children: .list(f.nodes))
            node(rootNode, depth: 0)
        } else {
            outcome.problems.append("There is no DSDB block, so there are no records to read.")
        }
        // Blocks in use that the tree does not reach.
        for number in 0..<addresses.count where placed[number] == nil && addresses[number] != 0 {
            guard let b = block(UInt32(number)), b.offset != rootAt else { continue }
            placed[number] = FieldNode(id: "dsstore/block\(number)", name: "Block \(number)", offset: b.offset, length: b.size, kind: .bytes,
                                       value: FieldText.bytes(b.size), note: "Allocated, and not reached from the DSDB block.")
        }
        var pieces = Array(placed.values) + [roots.removeLast()]
        pieces.sort { $0.offset < $1.offset }
        var reached: Int64 = 36
        for piece in pieces {
            if piece.offset < reached {
                outcome.problems.append("\(piece.name) overlaps what comes before it.")
                continue
            }
            if piece.offset > reached {
                roots.append(FieldNode(id: "dsstore/free\(reached)", name: "Free space", offset: reached, length: piece.offset - reached, kind: .padding,
                                       value: FieldText.bytes(piece.offset - reached)))
            }
            roots.append(piece)
            reached = piece.end
        }
        if reached < total {
            roots.append(FieldNode(id: "dsstore/free\(reached)", name: "Free space", offset: reached, length: total - reached, kind: .padding, value: FieldText.bytes(total - reached)))
        }
        outcome.roots = roots
        let named = fileNames.filter { $0 != "." }.count
        outcome.summary = ".DS_Store, \(records) \(records == 1 ? "record" : "records") about \(named) \(named == 1 ? "item" : "items")"
            + (fileNames.contains(".") ? " and the folder" : "") + (levels > 1 ? ", \(levels) levels" : "")
        return outcome
    }

    /// One record: a file name in UTF-16, a code, a type, and a value of that type.
    static func readRecord(_ window: ByteWindow, at start: Int64, id: String) -> (node: FieldNode, fileName: String)? {
        guard let nameLength = window.u32(start, .big), nameLength < 4096, let nameBytes = window.slice(start + 4, Int(nameLength) * 2) else { return nil }
        var units: [UInt16] = []
        var i = nameBytes.startIndex
        while i + 1 < nameBytes.endIndex { units.append(UInt16(nameBytes[i]) << 8 | UInt16(nameBytes[i + 1])); i += 2 }
        let fileName = String(decoding: units, as: UTF16.self)
        var at = start + 4 + Int64(nameLength) * 2
        guard let codeBytes = window.slice(at, 4), let typeBytes = window.slice(at + 4, 4) else { return nil }
        let code = String(decoding: codeBytes, as: UTF8.self)
        let type = String(decoding: typeBytes, as: UTF8.self)
        var children = [
            FieldNode(id: id + "/namelength", name: "Name length", offset: start, length: 4, kind: .integer, value: nameLength == 1 ? "1 character" : "\(nameLength) characters"),
            FieldNode(id: id + "/name", name: "File name", offset: start + 4, length: Int64(nameLength) * 2, kind: .text,
                      value: fileName == "." ? ". (the folder itself)" : fileName),
            FieldNode(id: id + "/code", name: "Code", offset: at, length: 4, kind: .text, value: code + (codeName(code).map { " · \($0)" } ?? "")),
            FieldNode(id: id + "/type", name: "Type", offset: at + 4, length: 4, kind: .text, value: type),
        ]
        at += 8
        var value: String
        var length: Int64
        var kind = FieldNode.Kind.integer
        var export: FieldExport?
        switch type {
        case "bool":
            guard let raw = window.u8(at) else { return nil }
            value = raw == 0 ? "false" : "true"
            length = 1
        case "long", "shor":
            guard let raw = window.u32(at, .big) else { return nil }
            value = "\(raw)"
            length = 4
        case "type":
            guard let raw = window.slice(at, 4) else { return nil }
            value = String(decoding: raw, as: UTF8.self)
            kind = .text
            length = 4
        case "comp", "dutc":
            guard let raw = window.u64(at, .big) else { return nil }
            if type == "dutc" {
                // 1/65536 seconds since 1904.
                let seconds = Double(raw) / 65536 - 2_082_844_800
                value = ISO8601DateFormatter().string(from: Date(timeIntervalSince1970: seconds))
                kind = .time
            } else {
                value = "\(raw)"
            }
            length = 8
        case "blob", "book":
            guard let size = window.u32(at, .big), let data = window.slice(at + 4, Int(size)) else { return nil }
            length = 4 + Int64(size)
            kind = .bytes
            if (code == "Iloc" || code == "dilc"), data.count >= 8 {
                let s = data.startIndex
                let x = UInt32(data[s]) << 24 | UInt32(data[s + 1]) << 16 | UInt32(data[s + 2]) << 8 | UInt32(data[s + 3])
                let y = UInt32(data[s + 4]) << 24 | UInt32(data[s + 5]) << 16 | UInt32(data[s + 6]) << 8 | UInt32(data[s + 7])
                value = "x \(Int32(bitPattern: x)), y \(Int32(bitPattern: y))"
            } else if code == "fwi0", data.count >= 12 {
                let s = data.startIndex
                func u16(_ k: Int) -> Int { Int(data[s + k]) << 8 | Int(data[s + k + 1]) }
                value = "top \(u16(0)), left \(u16(2)), bottom \(u16(4)), right \(u16(6)), view \(String(decoding: data[(s + 8)..<(s + 12)], as: UTF8.self))"
            } else if data.starts(with: Array("bplist00".utf8)) {
                value = "a binary property list, \(FieldText.bytes(Int64(size)))"
                export = FieldExport(suggestedName: "\(code).plist", what: "Property List", content: .range((at + 4)..<(at + 4 + Int64(size))))
            } else {
                value = FieldText.bytes(Int64(size)) + (size > 0 ? ": " + FieldText.hex(data, limit: 12) : "")
            }
        case "ustr":
            guard let count = window.u32(at, .big), count < 1 << 20, let data = window.slice(at + 4, Int(count) * 2) else { return nil }
            var units: [UInt16] = []
            var j = data.startIndex
            while j + 1 < data.endIndex { units.append(UInt16(data[j]) << 8 | UInt16(data[j + 1])); j += 2 }
            value = String(decoding: units, as: UTF16.self)
            kind = .text
            length = 4 + Int64(count) * 2
        default:
            return nil
        }
        children.append(FieldNode(id: id + "/value", name: "Value", offset: at, length: length, kind: kind, value: String(value.prefix(200)), export: export))
        let node = FieldNode(id: id, name: (fileName == "." ? "(folder)" : fileName) + " · " + code, offset: start, length: at + length - start,
                             value: (codeName(code).map { "\($0): " } ?? "") + String(value.prefix(160)), children: .list(children))
        return (node, fileName)
    }
}
