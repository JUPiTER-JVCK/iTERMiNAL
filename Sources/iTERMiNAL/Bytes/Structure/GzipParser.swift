import Foundation

/// gzip (RFC 1952) taken apart: each member's header, with the optional name, comment and extra field its
/// flags say are there, the deflate data, and the trailer's CRC-32 and size, both checked against the data
/// decompressed. A file can be several members one after another, as `cat a.gz b.gz` makes.
enum GzipParser: FormatParser {
    static let identity = FormatIdentity(id: "gzip", name: "gzip-compressed data", detail: "RFC 1952", hasParser: true)
    /// The most output each member is decompressed to, to check it.
    static let checkLimit: Int64 = 1 << 30
    static let maxMembers = 1000

    static func matches(head: [UInt8], length: Int64) -> Bool {
        head.count >= 18 && head[0] == 0x1F && head[1] == 0x8B && head[2] == 8 && head[3] & 0xE0 == 0
    }

    static func osName(_ raw: UInt64) -> String {
        let names = ["FAT (MS-DOS, Windows)", "Amiga", "VMS", "Unix", "VM/CMS", "Atari TOS", "HPFS (OS/2)", "Macintosh", "Z-System",
                     "CP/M", "TOPS-20", "NTFS", "QDOS", "Acorn RISCOS"]
        if raw == 255 { return "255 · unknown" }
        return raw < UInt64(names.count) ? "\(raw) · \(names[Int(raw)])" : "\(raw)"
    }

    static func parse(_ source: ByteSource, context: ParseContext) -> ParseOutcome {
        var outcome = ParseOutcome()
        let total = source.count
        var at: Int64 = 0
        var members = 0
        var unpacked: Int64 = 0
        var firstName: String?
        while at < total, members < maxMembers {
            if context.isCancelled() { break }
            let window = ByteWindow(source: source, at: at, count: 64 * 1024 + 4096)
            guard window.u8(at) == 0x1F, window.u8(at + 1) == 0x8B else {
                if members == 0 { outcome.problems.append("This is not gzip: it does not begin with 1F 8B.") }
                let rest = total - at
                let zeros = source.read(at..<min(total, at + 4096)).allSatisfy { $0 == 0 }
                outcome.roots.append(FieldNode(id: "gzip/after", name: zeros ? "Padding" : "Data after the last member", offset: at, length: rest,
                                               kind: zeros ? .padding : .bytes, value: FieldText.bytes(rest),
                                               note: zeros ? "Zeros after the end, as tape archives leave." : "Bytes after the last member that are not another member. gunzip warns of trailing garbage."))
                break
            }
            members += 1
            let id = members == 1 ? "gzip/member" : "gzip/member\(members)"
            var list = FieldList(idPrefix: id, window: window, endianness: .little)
            var flags: UInt64 = 0
            list.bytes("Signature", at: at, length: 2, kind: .magic, value: "1F 8B")
            list.uint("Compression method", at: at + 2, size: 1, value: { $0 == 8 ? "8 · deflate" : "\($0) · unknown" })
            flags = list.uint("Flags", at: at + 3, size: 1, kind: .flags, value: { raw in
                let names = [(1, "text"), (2, "header CRC"), (4, "extra field"), (8, "name"), (16, "comment")]
                let set = names.filter { raw & UInt64($0.0) != 0 }.map { $0.1 }
                return set.isEmpty ? "none" : set.joined(separator: ", ")
            }) ?? 0
            list.uint("Modified", at: at + 4, size: 4, kind: .time, value: { $0 == 0 ? "0 · not given" : ZIPParser.unixTime($0) })
            list.uint("Extra flags", at: at + 8, size: 1, value: { $0 == 2 ? "2 · slowest, best compression" : $0 == 4 ? "4 · fastest" : "\($0)" })
            list.uint("Operating system", at: at + 9, size: 1, value: { osName($0) })
            var position = at + 10
            if flags & 4 != 0, let length = window.u16(position, .little) {
                list.group("Extra field", at: position, length: 2 + Int64(length)) { f in
                    f.uint("Length", at: position, size: 2)
                    f.bytes("Data", at: position + 2, length: Int64(length))
                }
                position += 2 + Int64(length)
            }
            var name = ""
            for (flag, field) in [(UInt64(8), "File name"), (16, "Comment")] where flags & flag != 0 {
                let start = position
                var end = start
                while end < window.end, window.u8(end) != 0 { end += 1 }
                if end >= window.end {
                    list.problem("The \(field.lowercased()) has no zero byte to end it.", at: start, length: window.end - start)
                    position = total
                    break
                }
                let text = window.slice(start, Int(end - start)).map { String(decoding: $0, as: UTF8.self) } ?? ""
                if flag == 8 { name = text }
                list.add(FieldNode(id: list.claimID(field), name: field, offset: start, length: end + 1 - start, kind: .text,
                                   value: text.isEmpty ? "(empty)" : String(text.prefix(200)), note: "Ends with a zero byte."))
                position = end + 1
            }
            if flags & 2 != 0 {
                list.uint("Header CRC", at: position, size: 2, kind: .checksum, note: { _ in "The low 16 bits of the CRC-32 of the header up to here." })
                position += 2
            }
            if firstName == nil, !name.isEmpty { firstName = name }
            var nodes = list.nodes
            var memberEnd = total
            if position < total, !list.truncated {
                // Decompress, to find where the deflate data ends and to check the trailer.
                var crc = CRC32()
                var produced: Int64 = 0
                let inflated = Inflate.inflate(source, range: position..<total, limit: checkLimit, isCancelled: context.isCancelled) { piece in
                    crc.update(Array(piece))
                    produced += Int64(piece.count)
                }
                switch inflated {
                case .success(let summary):
                    let dataEnd = position + summary.consumed
                    nodes.append(FieldNode(id: id + "/data", name: "Compressed data", offset: position, length: summary.consumed, kind: .bytes,
                                           value: "\(FieldText.bytes(summary.consumed)) → \(FieldText.bytes(produced))",
                                           note: "Deflate, in \(summary.blocks) \(summary.blocks == 1 ? "block" : "blocks"): \(ratio(summary.consumed, produced))."))
                    unpacked += produced
                    let trailer = ByteWindow(source: source, at: dataEnd, count: 8)
                    if let stored = trailer.u32(dataEnd, .little), let size = trailer.u32(dataEnd + 4, .little) {
                        let crcOK = stored == crc.value
                        let sizeOK = size == UInt32(truncatingIfNeeded: produced)
                        nodes.append(FieldNode(id: id + "/trailer", name: "Trailer", offset: dataEnd, length: 8, kind: .container,
                                               value: crcOK && sizeOK ? "checks out" : "does not match",
                                               children: .list([
                                                FieldNode(id: id + "/trailer/crc", name: "CRC-32", offset: dataEnd, length: 4, kind: crcOK ? .checksum : .problem,
                                                          value: FieldText.hexNumber(UInt64(stored), size: 4),
                                                          note: crcOK ? "Matches the decompressed data." : "The decompressed data's is \(FieldText.hexNumber(UInt64(crc.value), size: 4))."),
                                                FieldNode(id: id + "/trailer/size", name: "Size", offset: dataEnd + 4, length: 4, kind: sizeOK ? .integer : .problem,
                                                          value: FieldText.bytes(Int64(size)),
                                                          note: sizeOK ? "The decompressed size, modulo 4 GiB." : "The data decompresses to \(FieldText.bytes(produced))."),
                                               ])))
                        if !crcOK { outcome.problems.append("Member \(members): the CRC-32 in the trailer does not match the data.") }
                        if !sizeOK { outcome.problems.append("Member \(members): the size in the trailer does not match the data.") }
                        memberEnd = dataEnd + 8
                    } else {
                        nodes.append(FieldNode(id: id + "/trailer", name: "Trailer", offset: dataEnd, length: total - dataEnd, kind: .problem, value: "cut off",
                                               note: "The file ends before the eight bytes of CRC-32 and size."))
                        outcome.problems.append("The file ends before the trailer of member \(members).")
                    }
                case .failure(let failure):
                    nodes.append(FieldNode(id: id + "/data", name: "Compressed data", offset: position, length: total - position, kind: .problem,
                                           value: FieldText.bytes(total - position), note: "It cannot be decompressed: \(Inflate.message(failure))."))
                    outcome.problems.append("Member \(members) cannot be decompressed: \(Inflate.message(failure)).")
                }
            } else {
                memberEnd = min(total, max(position, at + 10))
                outcome.problems.append("The file ends inside the header of member \(members).")
            }
            memberEnd = min(max(memberEnd, at + 1), total)
            outcome.roots.append(FieldNode(id: id, name: members == 1 ? "Member" : "Member \(members)", offset: at, length: memberEnd - at,
                                           value: name.isEmpty ? FieldText.bytes(memberEnd - at) : name, children: .list(nodes.filter { $0.offset >= at && $0.end <= memberEnd })))
            at = memberEnd
        }
        if members == maxMembers, at < total {
            outcome.listingLimit = "Only the first \(maxMembers) members are listed."
        }
        outcome.summary = "gzip" + (firstName.map { ", \($0)" } ?? "") + (members > 1 ? ", \(members) members" : "") + (unpacked > 0 ? ", \(FieldText.bytes(unpacked)) decompressed" : "")
        return outcome
    }

    static func ratio(_ packed: Int64, _ unpacked: Int64) -> String {
        guard unpacked > 0 else { return "nothing" }
        return String(format: "%.1f%% of the size", Double(packed) / Double(unpacked) * 100)
    }
}

/// A tar archive: a 512-byte header for each entry, its data padded to 512, and two blocks of zeros at the end.
/// The header's numbers are octal text; GNU writes sizes past 8 GB in base 256. PAX and GNU long-name entries
/// hold the name of the entry after them.
enum TarParser: FormatParser {
    static let identity = FormatIdentity(id: "tar", name: "a tar archive", detail: "POSIX ustar header", hasParser: true)

    static func matches(head: [UInt8], length: Int64) -> Bool {
        guard head.count >= 512 else { return false }
        let magic = Array(head[257..<262])
        guard magic == Array("ustar".utf8) else { return false }
        return checksumMatches(Array(head[0..<512]))
    }

    /// The header's checksum: the sum of its bytes with the checksum field taken as spaces.
    static func checksumMatches(_ header: [UInt8]) -> Bool {
        guard header.count >= 512, let stored = octal(header[148..<156]) else { return false }
        var sum: UInt64 = 0
        for (index, byte) in header.prefix(512).enumerated() { sum += (148..<156).contains(index) ? 32 : UInt64(byte) }
        return sum == stored
    }

    /// An octal number written as text and ended by a space or a zero, or GNU's base 256 (the top bit of the first byte set).
    static func octal(_ bytes: ArraySlice<UInt8>) -> UInt64? {
        guard let first = bytes.first else { return nil }
        if first & 0x80 != 0 {
            var value: UInt64 = UInt64(first & 0x7F)
            for byte in bytes.dropFirst() {
                guard value >> 56 == 0 else { return nil }
                value = value << 8 | UInt64(byte)
            }
            return value
        }
        var value: UInt64 = 0
        var seen = false
        for byte in bytes {
            switch byte {
            case 0x30...0x37:
                guard value >> 60 == 0 else { return nil }
                value = value * 8 + UInt64(byte - 0x30)
                seen = true
            case 0x20 where !seen: continue
            case 0x00, 0x20: return seen ? value : 0
            default: return nil
            }
        }
        return seen ? value : 0
    }

    static func typeName(_ flag: UInt8) -> String {
        switch flag {
        case 0x30, 0: return "file"
        case 0x31: return "hard link"
        case 0x32: return "symbolic link"
        case 0x33: return "character device"
        case 0x34: return "block device"
        case 0x35: return "directory"
        case 0x36: return "FIFO"
        case 0x37: return "contiguous file"
        case 0x78: return "PAX header for the next entry"
        case 0x67: return "PAX header for the archive"
        case 0x4C: return "GNU long name for the next entry"
        case 0x4B: return "GNU long link name for the next entry"
        default: return "type \(Character(UnicodeScalar(flag)))"
        }
    }

    static func cString(_ bytes: ArraySlice<UInt8>) -> String {
        String(decoding: bytes.prefix { $0 != 0 }, as: UTF8.self)
    }

    static func parse(_ source: ByteSource, context: ParseContext) -> ParseOutcome {
        var outcome = ParseOutcome()
        let total = source.count
        var at: Int64 = 0
        var entries = 0
        var files = 0
        var pendingName: String?
        while at + 512 <= total {
            if context.isCancelled() { break }
            if entries >= context.maxRecords {
                outcome.listingLimit = "Only the first \(context.maxRecords) entries are listed."
                break
            }
            let header = source.read(at..<(at + 512))
            guard header.count == 512 else { break }
            if header.allSatisfy({ $0 == 0 }) {
                // The end: two blocks of zeros, and often more, to a record of 10 KB.
                let rest = total - at
                outcome.roots.append(FieldNode(id: "tar/end", name: "End of archive", offset: at, length: rest, kind: .padding,
                                               value: FieldText.bytes(rest), note: "Blocks of zeros: two end the archive, and tar pads it to a whole record (10 KB unless told otherwise)."))
                at = total
                break
            }
            entries += 1
            let window = ByteWindow(base: at, bytes: header)
            let ok = checksumMatches(header)
            let flag = header[156]
            let size = octal(header[124..<136]) ?? 0
            var name = cString(header[0..<100])
            let prefix = cString(header[345..<500])
            if !prefix.isEmpty, Array(header[257..<262]) == Array("ustar".utf8) { name = prefix + "/" + name }
            if let long = pendingName { name = long; pendingName = nil }
            let id = "tar/entry\(entries)"
            var list = FieldList(idPrefix: id + "/header", window: window, endianness: .big)
            func octalField(_ title: String, _ offset: Int64, _ length: Int, kind: FieldNode.Kind = .integer, value: ((UInt64) -> String)? = nil) {
                let raw = header[Int(offset)..<(Int(offset) + length)]
                let number = octal(raw)
                list.add(FieldNode(id: list.claimID(title), name: title, offset: at + offset, length: Int64(length), kind: number == nil ? .problem : kind,
                                   value: number.map { value?($0) ?? "\($0)" } ?? "not octal: " + FieldText.ascii(raw), note: "Octal, as text."))
            }
            func textField(_ title: String, _ offset: Int64, _ length: Int) {
                let text = cString(header[Int(offset)..<(Int(offset) + length)])
                list.add(FieldNode(id: list.claimID(title), name: title, offset: at + offset, length: Int64(length), kind: .text,
                                   value: text.isEmpty ? "(empty)" : String(text.prefix(200))))
            }
            textField("Name", 0, 100)
            octalField("Mode", 100, 8, value: { String($0, radix: 8) + " · " + permissions($0) })
            octalField("Owner ID", 108, 8)
            octalField("Group ID", 116, 8)
            octalField("Size", 124, 12, value: { FieldText.bytes(Int64(clamping: $0)) })
            octalField("Modified", 136, 12, kind: .time, value: { ZIPParser.unixTime($0) })
            list.add(FieldNode(id: list.claimID("Checksum"), name: "Checksum", offset: at + 148, length: 8, kind: ok ? .checksum : .problem,
                               value: cString(header[148..<156]).trimmingCharacters(in: .whitespaces),
                               note: ok ? "The sum of the header's bytes, with these eight taken as spaces: it matches." : "It does not match the sum of the header's bytes."))
            list.add(FieldNode(id: list.claimID("Type"), name: "Type", offset: at + 156, length: 1, kind: .integer, value: typeName(flag)))
            textField("Link name", 157, 100)
            textField("Magic", 257, 6)
            textField("Version", 263, 2)
            textField("Owner", 265, 32)
            textField("Group", 297, 32)
            octalField("Device major", 329, 8)
            octalField("Device minor", 337, 8)
            textField("Name prefix", 345, 155)
            list.bytes("Padding", at: at + 500, length: 12, kind: .padding)
            if !ok { outcome.problems.append("Entry \(entries) (\(name)): the header's checksum does not match.") }

            var children = [FieldNode(id: id + "/header", name: "Header", offset: at, length: 512, value: typeName(flag), children: .list(list.nodes))]
            let dataStart = at + 512
            let padded = (Int64(clamping: size) + 511) / 512 * 512
            let available = max(0, min(Int64(clamping: size), total - dataStart))
            // Some types have no data whatever their size field says.
            let hasData = ![0x31, 0x32, 0x33, 0x34, 0x35, 0x36].contains(flag)
            if hasData, size > 0 {
                if [0x78, 0x67, 0x4C, 0x4B].contains(flag) {
                    let text = source.read(dataStart..<(dataStart + min(available, 65536)))
                    if flag == 0x4C { pendingName = cString(ArraySlice(text)) }
                    if flag == 0x78, let path = paxValue(text, key: "path") { pendingName = path }
                }
                children.append(FieldNode(id: id + "/data", name: "Data", offset: dataStart, length: available, kind: available < Int64(clamping: size) ? .problem : .bytes,
                                          value: FieldText.bytes(available),
                                          note: available < Int64(clamping: size) ? "Cut off: the header says \(FieldText.bytes(Int64(clamping: size)))." : nil,
                                          export: flag == 0 || flag == 0x30 || flag == 0x37
                                            ? FieldExport(suggestedName: (name as NSString).lastPathComponent.isEmpty ? "entry-\(entries)" : (name as NSString).lastPathComponent,
                                                          what: "File", content: .range(dataStart..<(dataStart + available)))
                                            : nil))
                if padded > Int64(clamping: size), dataStart + padded <= total {
                    children.append(FieldNode(id: id + "/padding", name: "Padding", offset: dataStart + Int64(clamping: size), length: padded - Int64(clamping: size), kind: .padding,
                                              value: FieldText.bytes(padded - Int64(clamping: size)), note: "To the next 512-byte block."))
                }
            }
            let end = min(total, dataStart + (hasData ? padded : 0))
            if flag == 0 || flag == 0x30 || flag == 0x37 { files += 1 }
            outcome.roots.append(FieldNode(id: id, name: name.isEmpty ? "Entry \(entries)" : String(name.prefix(200)), offset: at, length: end - at,
                                           value: typeName(flag) + (hasData && size > 0 ? ", " + FieldText.bytes(Int64(clamping: size)) : ""), children: .list(children)))
            if hasData, dataStart + Int64(clamping: size) > total {
                outcome.problems.append("The archive ends inside \(name.isEmpty ? "entry \(entries)" : name).")
                at = total
                break
            }
            at = end
        }
        if at < total, outcome.listingLimit == nil {
            outcome.roots.append(FieldNode(id: "tar/after", name: "Data after the last block", offset: at, length: total - at, kind: .bytes, value: FieldText.bytes(total - at)))
        }
        if outcome.roots.last?.id != "tar/end", outcome.listingLimit == nil {
            outcome.problems.append("There are no blocks of zeros to end the archive.")
        }
        outcome.summary = "tar archive, \(files) \(files == 1 ? "file" : "files")" + (entries > files ? ", \(entries) entries" : "")
        return outcome
    }

    /// "rwxr-xr-x", with set-user-ID, set-group-ID and sticky shown where ls shows them.
    static func permissions(_ mode: UInt64) -> String {
        var out = ""
        let marks: [Character] = ["r", "w", "x"]
        for index in 0..<9 {
            out.append(mode & (UInt64(1) << UInt64(8 - index)) != 0 ? marks[index % 3] : "-")
        }
        var chars = Array(out)
        if mode & 0o4000 != 0 { chars[2] = chars[2] == "x" ? "s" : "S" }
        if mode & 0o2000 != 0 { chars[5] = chars[5] == "x" ? "s" : "S" }
        if mode & 0o1000 != 0 { chars[8] = chars[8] == "x" ? "t" : "T" }
        return String(chars)
    }

    /// A value from a PAX header's records: "30 path=some/long/name\n".
    static func paxValue(_ bytes: [UInt8], key: String) -> String? {
        var at = 0
        while at < bytes.count {
            guard let space = bytes[at...].firstIndex(of: 0x20), let length = Int(String(decoding: bytes[at..<space], as: UTF8.self)), length > 0,
                  at + length <= bytes.count else { return nil }
            let record = bytes[(space + 1)..<(at + length)]
            if let equals = record.firstIndex(of: 0x3D), String(decoding: record[record.startIndex..<equals], as: UTF8.self) == key {
                return String(decoding: record[(equals + 1)...].prefix { $0 != 0x0A }, as: UTF8.self)
            }
            at += length
        }
        return nil
    }
}
