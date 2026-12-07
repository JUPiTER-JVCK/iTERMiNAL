import Foundation

/// A Windows program or library (PE: .exe, .dll, .sys, .efi) taken apart: the DOS header and stub, the PE
/// signature, the COFF header, the optional header with its data directories, the section table, each section's
/// data, the DLLs and functions it imports, an Authenticode signature, and any overlay appended after the image.
enum PEParser: FormatParser {
    static let identity = FormatIdentity(id: "pe", name: "a Windows program (PE)", detail: "Portable Executable", hasParser: true)
    static let maxSections = 96
    static let maxImports = 2000

    static func matches(head: [UInt8], length: Int64) -> Bool {
        guard head.count >= 64, head[0] == 0x4D, head[1] == 0x5A else { return false }
        let lfanew = Int(head[60]) | Int(head[61]) << 8 | Int(head[62]) << 16 | Int(head[63]) << 24
        if lfanew >= 64, lfanew + 4 <= head.count {
            return Array(head[lfanew..<(lfanew + 4)]) == [0x50, 0x45, 0, 0]
        }
        return lfanew >= head.count && Int64(lfanew) + 24 <= length
    }

    static func machineName(_ raw: UInt64) -> String {
        let names: [UInt64: String] = [0x14C: "Intel 386", 0x8664: "x86-64", 0xAA64: "ARM64", 0x1C0: "ARM", 0x1C4: "ARM Thumb-2", 0x200: "Itanium",
                                       0xEBC: "EFI byte code", 0x5032: "RISC-V 32", 0x5064: "RISC-V 64", 0x6232: "LoongArch 32", 0x6264: "LoongArch 64",
                                       0xA641: "ARM64EC", 0xA64E: "ARM64X", 0: "any"]
        return FieldText.hexNumber(raw, size: 2) + (names[raw].map { " · \($0)" } ?? "")
    }

    static func subsystemName(_ raw: UInt64) -> String {
        let names: [UInt64: String] = [1: "native (a driver)", 2: "Windows GUI", 3: "Windows console", 5: "OS/2 console", 7: "POSIX console",
                                       9: "Windows CE", 10: "EFI application", 11: "EFI boot service driver", 12: "EFI runtime driver", 13: "EFI ROM",
                                       14: "Xbox", 16: "Windows boot application"]
        return "\(raw)" + (names[raw].map { " · \($0)" } ?? "")
    }

    static func flagNames(_ raw: UInt64, _ names: [(UInt64, String)], size: Int) -> String {
        let set = names.filter { raw & $0.0 != 0 }.map { $0.1 }
        return FieldText.hexNumber(raw, size: size) + (set.isEmpty ? "" : " · " + set.joined(separator: ", "))
    }

    static let characteristics: [(UInt64, String)] = [(0x1, "relocations stripped"), (0x2, "executable"), (0x20, "large address aware"),
                                                      (0x100, "32-bit"), (0x200, "debug info stripped"), (0x1000, "system file"), (0x2000, "DLL")]
    static let dllCharacteristics: [(UInt64, String)] = [(0x20, "high-entropy ASLR"), (0x40, "ASLR"), (0x80, "integrity checked"), (0x100, "DEP"),
                                                         (0x200, "no isolation"), (0x400, "no SEH"), (0x800, "do not bind"), (0x1000, "app container"),
                                                         (0x2000, "WDM driver"), (0x4000, "Control Flow Guard"), (0x8000, "terminal server aware")]
    static let sectionFlags: [(UInt64, String)] = [(0x20, "code"), (0x40, "initialised data"), (0x80, "uninitialised data"), (0x2000000, "discardable"),
                                                   (0x10000000, "shared"), (0x20000000, "execute"), (0x40000000, "read"), (0x80000000, "write")]
    static let directoryNames = ["Export table", "Import table", "Resource table", "Exception table", "Certificate table", "Base relocations",
                                 "Debug", "Architecture", "Global pointer", "TLS table", "Load config", "Bound import", "Import address table",
                                 "Delay import", "CLR runtime header (.NET)", "Reserved"]

    struct Section {
        let name: String
        let virtualSize: UInt64
        let virtualAddress: UInt64
        let rawSize: UInt64
        let rawPointer: UInt64
        let flags: UInt64
        let headerOffset: Int64
    }

    /// Where in the file the image's address `rva` is, by the section that holds it.
    static func fileOffset(_ rva: UInt64, sections: [Section], headersSize: UInt64) -> Int64? {
        if rva < headersSize { return Int64(rva) }
        for section in sections {
            let span = max(section.virtualSize, section.rawSize)
            if rva >= section.virtualAddress, rva < section.virtualAddress + span {
                let delta = rva - section.virtualAddress
                guard delta < section.rawSize else { return nil }
                return Int64(section.rawPointer + delta)
            }
        }
        return nil
    }

    static func parse(_ source: ByteSource, context: ParseContext) -> ParseOutcome {
        var outcome = ParseOutcome()
        let total = source.count
        let head = ByteWindow(source: source, at: 0, count: 64)
        var dos = FieldList(idPrefix: "pe/dos", window: head, endianness: .little)
        dos.text("Signature", at: 0, length: 2)
        dos.uint("Bytes on last page", at: 2, size: 2)
        dos.uint("Pages", at: 4, size: 2)
        dos.uint("Relocations", at: 6, size: 2)
        dos.uint("Header paragraphs", at: 8, size: 2)
        dos.uint("Minimum extra paragraphs", at: 10, size: 2)
        dos.uint("Maximum extra paragraphs", at: 12, size: 2)
        dos.uint("Initial SS", at: 14, size: 2, kind: .address)
        dos.uint("Initial SP", at: 16, size: 2, kind: .address)
        dos.uint("Checksum", at: 18, size: 2, kind: .checksum)
        dos.uint("Initial IP", at: 20, size: 2, kind: .address)
        dos.uint("Initial CS", at: 22, size: 2, kind: .address)
        dos.uint("Relocation table", at: 24, size: 2)
        dos.uint("Overlay number", at: 26, size: 2)
        dos.bytes("Reserved", at: 28, length: 8, kind: .padding)
        dos.uint("OEM ID", at: 36, size: 2)
        dos.uint("OEM info", at: 38, size: 2)
        dos.bytes("Reserved", at: 40, length: 20, kind: .padding)
        let lfanew = Int64(dos.uint("PE header offset", at: 60, size: 4, value: { FieldText.hexNumber($0, size: 4) }, note: { _ in "e_lfanew: where the PE signature is." }) ?? 0)
        var roots = [FieldNode(id: "pe/dos", name: "DOS header", offset: 0, length: min(64, total), value: "MZ", children: .list(dos.nodes))]
        guard lfanew >= 64, lfanew + 24 <= total else {
            if total > 64 {
                roots.append(FieldNode(id: "pe/stub", name: "DOS program", offset: 64, length: total - 64, kind: .bytes, value: FieldText.bytes(total - 64)))
            }
            outcome.roots = roots
            outcome.problems.append("The PE header offset, \(lfanew), is not in the file: this is a DOS program, or a broken one.")
            outcome.summary = "DOS program"
            outcome.identity = FormatIdentity(id: "dos", name: "a DOS program", detail: "MZ executable", hasParser: true)
            return outcome
        }
        let stub = source.read(64..<lfanew)
        let hasRich = stub.count >= 4 && (0...(stub.count - 4)).contains { stub[$0] == 0x52 && stub[$0 + 1] == 0x69 && stub[$0 + 2] == 0x63 && stub[$0 + 3] == 0x68 }
        if lfanew > 64 {
            let message = stub.count >= 39 && String(decoding: stub, as: UTF8.self).contains("This program cannot be run in DOS mode")
            roots.append(FieldNode(id: "pe/stub", name: "DOS stub", offset: 64, length: lfanew - 64, kind: .bytes, value: FieldText.bytes(lfanew - 64),
                                   note: (message ? "A small DOS program that prints \"This program cannot be run in DOS mode.\"" : "What runs if the file is started in DOS.")
                                       + (hasRich ? " After it is a Rich header: the Microsoft tools that built the program, scrambled." : "")))
        }

        let headers = ByteWindow(source: source, at: lfanew, count: 24 + 65_536 + 40 * maxSections)
        var nt = FieldList(idPrefix: "pe/nt", window: headers, endianness: .little)
        let signature = nt.bytes("Signature", at: lfanew, length: 4, kind: .magic, value: "PE\\0\\0")
        guard let signature, signature.elementsEqual([0x50, 0x45, 0, 0]) else {
            outcome.roots = roots
            outcome.problems.append("There is no PE signature where the DOS header says.")
            outcome.summary = "DOS program"
            outcome.identity = FormatIdentity(id: "dos", name: "a DOS program", detail: "MZ executable", hasParser: true)
            return outcome
        }
        let coff = lfanew + 4
        var machine: UInt64 = 0
        var sectionCount: UInt64 = 0
        var optionalSize: UInt64 = 0
        var fileFlags: UInt64 = 0
        nt.group("COFF header", at: coff, length: 20) { g in
            machine = g.uint("Machine", at: coff, size: 2, value: { machineName($0) }) ?? 0
            sectionCount = g.uint("Sections", at: coff + 2, size: 2) ?? 0
            g.uint("Built", at: coff + 4, size: 4, kind: .time, value: { ZIPParser.unixTime($0) },
                   note: { _ in "Often not a time: reproducible builds put a hash here." })
            g.uint("Symbol table", at: coff + 8, size: 4, value: { FieldText.hexNumber($0, size: 4) })
            g.uint("Symbols", at: coff + 12, size: 4)
            optionalSize = g.uint("Optional header size", at: coff + 16, size: 2) ?? 0
            fileFlags = g.uint("Characteristics", at: coff + 18, size: 2, kind: .flags, value: { flagNames($0, characteristics, size: 2) }) ?? 0
        }
        let optional = coff + 20
        var plus = false
        var entryPoint: UInt64 = 0
        var subsystem: UInt64 = 0
        var dllFlags: UInt64 = 0
        var headersSize: UInt64 = 0
        var directories: [(rva: UInt64, size: UInt64)] = []
        if optionalSize >= 2 {
            // Read inside the size the COFF header gives it, so a field past that is said to be cut off and not taken from what follows.
            let held = Int(max(0, min(Int64(optionalSize), headers.end - optional)))
            let declared = ByteWindow(base: optional, bytes: Array(headers.slice(optional, held) ?? []))
            let optionalID = nt.claimID("Optional header")
            var g = FieldList(idPrefix: optionalID, window: declared, endianness: .little)
            do {
                let magic = g.uint("Magic", at: optional, size: 2, value: { $0 == 0x10B ? "0x10B · PE32" : $0 == 0x20B ? "0x20B · PE32+ (64-bit)" : FieldText.hexNumber($0, size: 2) }) ?? 0
                plus = magic == 0x20B
                let word = plus ? 8 : 4
                g.uint("Linker version", at: optional + 2, size: 2, value: { "\($0 & 0xFF).\($0 >> 8)" })
                g.uint("Size of code", at: optional + 4, size: 4, value: { FieldText.bytes(Int64($0)) })
                g.uint("Size of initialised data", at: optional + 8, size: 4, value: { FieldText.bytes(Int64($0)) })
                g.uint("Size of uninitialised data", at: optional + 12, size: 4, value: { FieldText.bytes(Int64($0)) })
                entryPoint = g.uint("Entry point", at: optional + 16, size: 4, kind: .address, value: { FieldText.hexNumber($0, size: 4) },
                                    note: { _ in "Where the program starts, as an address in the loaded image (an RVA)." }) ?? 0
                g.uint("Base of code", at: optional + 20, size: 4, kind: .address, value: { FieldText.hexNumber($0, size: 4) })
                var p = optional + 24
                if !plus {
                    g.uint("Base of data", at: p, size: 4, kind: .address, value: { FieldText.hexNumber($0, size: 4) })
                    p += 4
                }
                g.uint("Image base", at: p, size: word, kind: .address, value: { FieldText.hexNumber($0, size: word) }, note: { _ in "Where it would rather be loaded." })
                p += Int64(word)
                g.uint("Section alignment", at: p, size: 4, value: { FieldText.hexNumber($0, size: 4) })
                g.uint("File alignment", at: p + 4, size: 4, value: { FieldText.hexNumber($0, size: 4) })
                g.uint("OS version", at: p + 8, size: 4, value: { "\($0 & 0xFFFF).\($0 >> 16)" })
                g.uint("Image version", at: p + 12, size: 4, value: { "\($0 & 0xFFFF).\($0 >> 16)" })
                g.uint("Subsystem version", at: p + 16, size: 4, value: { "\($0 & 0xFFFF).\($0 >> 16)" })
                g.uint("Win32 version", at: p + 20, size: 4)
                g.uint("Size of image", at: p + 24, size: 4, value: { FieldText.bytes(Int64($0)) })
                headersSize = g.uint("Size of headers", at: p + 28, size: 4, value: { FieldText.bytes(Int64($0)) }) ?? 0
                g.uint("Checksum", at: p + 32, size: 4, kind: .checksum, value: { FieldText.hexNumber($0, size: 4) }, note: { _ in "Checked only for drivers and boot files." })
                subsystem = g.uint("Subsystem", at: p + 36, size: 2, value: { subsystemName($0) }) ?? 0
                dllFlags = g.uint("DLL characteristics", at: p + 38, size: 2, kind: .flags, value: { flagNames($0, dllCharacteristics, size: 2) }) ?? 0
                p += 40
                for name in ["Stack reserve", "Stack commit", "Heap reserve", "Heap commit"] {
                    g.uint(name, at: p, size: word, value: { FieldText.bytes(Int64(clamping: $0)) })
                    p += Int64(word)
                }
                g.uint("Loader flags", at: p, size: 4)
                let count = min(g.uint("Directory count", at: p + 4, size: 4) ?? 0, 16)
                p += 8
                let directoryStart = p
                let room = max(0, (optional + Int64(optionalSize) - directoryStart) / 8)
                let shown = min(Int64(count), room)
                if shown > 0 {
                    g.group("Data directories", at: directoryStart, length: shown * 8) { d in
                        for i in 0..<Int(shown) {
                            let at = directoryStart + Int64(i) * 8
                            let rva = headers.u32(at, .little).map { UInt64($0) } ?? 0
                            let size = headers.u32(at + 4, .little).map { UInt64($0) } ?? 0
                            directories.append((rva, size))
                            d.group(directoryNames[i], at: at, length: 8, value: size == 0 ? "none" : "\(FieldText.bytes(Int64(size))) at \(FieldText.hexNumber(rva, size: 4))") { e in
                                e.uint(i == 4 ? "File offset" : "Address", at: at, size: 4, kind: .address, value: { FieldText.hexNumber($0, size: 4) },
                                       note: { _ in i == 4 ? "The certificate table's is a place in the file, not an address in the image." : nil })
                                e.uint("Size", at: at + 4, size: 4, value: { FieldText.bytes(Int64($0)) })
                            }
                        }
                    }
                }
            }
            nt.add(FieldNode(id: optionalID, name: "Optional header", offset: optional, length: Int64(held), value: plus ? "PE32+" : "PE32", children: .list(g.nodes)))
        }

        // The section table.
        let tableStart = optional + Int64(optionalSize)
        var sections: [Section] = []
        let shownSections = Int(min(sectionCount, UInt64(maxSections)))
        if sectionCount > UInt64(maxSections) { outcome.problems.append("The header says there are \(sectionCount) sections; the first \(maxSections) are read.") }
        if shownSections > 0 {
            nt.group("Section table", at: tableStart, length: Int64(shownSections) * 40) { t in
                for i in 0..<shownSections {
                    let at = tableStart + Int64(i) * 40
                    guard let nameBytes = headers.slice(at, 8) else { t.problem("The section table is cut off.", at: at); break }
                    let name = String(decoding: nameBytes.prefix { $0 != 0 }, as: UTF8.self)
                    var fields: (UInt64, UInt64, UInt64, UInt64, UInt64) = (0, 0, 0, 0, 0)
                    t.group(name.isEmpty ? "Section \(i + 1)" : name, at: at, length: 40) { s in
                        s.text("Name", at: at, length: 8)
                        fields.0 = s.uint("Virtual size", at: at + 8, size: 4, value: { FieldText.bytes(Int64($0)) }) ?? 0
                        fields.1 = s.uint("Virtual address", at: at + 12, size: 4, kind: .address, value: { FieldText.hexNumber($0, size: 4) }) ?? 0
                        fields.2 = s.uint("Size in the file", at: at + 16, size: 4, value: { FieldText.bytes(Int64($0)) }) ?? 0
                        fields.3 = s.uint("Offset in the file", at: at + 20, size: 4, value: { FieldText.hexNumber($0, size: 4) }) ?? 0
                        s.uint("Relocations offset", at: at + 24, size: 4, value: { FieldText.hexNumber($0, size: 4) })
                        s.uint("Line numbers offset", at: at + 28, size: 4, value: { FieldText.hexNumber($0, size: 4) })
                        s.uint("Relocations", at: at + 32, size: 2)
                        s.uint("Line numbers", at: at + 34, size: 2)
                        fields.4 = s.uint("Characteristics", at: at + 36, size: 4, kind: .flags, value: { flagNames($0, sectionFlags, size: 4) }) ?? 0
                    }
                    if t.truncated { break }
                    sections.append(Section(name: name, virtualSize: fields.0, virtualAddress: fields.1, rawSize: fields.2, rawPointer: fields.3, flags: fields.4,
                                            headerOffset: at))
                }
            }
        }
        let ntEnd = nt.nodes.map(\.end).max() ?? coff
        roots.append(FieldNode(id: "pe/nt", name: "PE headers", offset: lfanew, length: ntEnd - lfanew, value: plus ? "PE32+" : "PE32", children: .list(nt.nodes)))

        // What is where: each section's data, the certificate table, and what follows the image.
        var imports: [(dll: String, functions: [String])] = []
        if directories.count > 1, directories[1].size > 0, let at = fileOffset(directories[1].rva, sections: sections, headersSize: headersSize) {
            imports = readImports(source, at: at, sections: sections, headersSize: headersSize, plus: plus)
        }
        var pieces: [FieldNode] = []
        var imageEnd = ntEnd
        for (index, section) in sections.enumerated() where section.rawSize > 0 {
            let start = Int64(section.rawPointer)
            guard start < total else {
                outcome.problems.append("Section \(section.name) says its data is at \(start), past the end of the file.")
                continue
            }
            let length = min(Int64(section.rawSize), total - start)
            var children: [FieldNode] = []
            if directories.count > 1, directories[1].size > 0, let at = fileOffset(directories[1].rva, sections: [section], headersSize: 0),
               at >= start, at < start + length {
                let span = min(Int64(imports.count + 1) * 20, start + length - at)
                let descriptors = imports.enumerated().map { i, entry in
                    FieldNode(id: "pe/section\(index + 1)/imports/\(i + 1)", name: entry.dll, offset: at + Int64(i) * 20, length: 20,
                              value: "\(entry.functions.count) \(entry.functions.count == 1 ? "function" : "functions")",
                              note: entry.functions.prefix(200).joined(separator: ", ") + (entry.functions.count > 200 ? "…" : ""))
                }.filter { $0.end <= at + span }
                children.append(FieldNode(id: "pe/section\(index + 1)/imports", name: "Import directory", offset: at, length: span,
                                          value: "\(imports.count) DLLs", note: "One 20-byte entry for each DLL the program uses, and an empty one to end them.",
                                          children: .list(descriptors)))
            }
            let flags = flagNames(section.flags, sectionFlags, size: 4).components(separatedBy: " · ").last ?? ""
            pieces.append(FieldNode(id: "pe/section\(index + 1)", name: section.name.isEmpty ? "Section \(index + 1)" : section.name, offset: start, length: length,
                                    value: FieldText.bytes(length), note: flags, children: .list(children),
                                    export: FieldExport(suggestedName: "section-\(section.name.trimmingCharacters(in: CharacterSet(charactersIn: ".")))-\(index + 1).bin",
                                                        what: "Section", content: .range(start..<(start + length)))))
            imageEnd = max(imageEnd, start + length)
            if section.flags & 0x20000000 != 0, section.flags & 0x80000000 != 0 {
                outcome.findings.append(StructureFinding(level: .notice, title: "A section can be written and run",
                                                         detail: "Section \(section.name) is both writable and executable, as packed and self-modifying programs need.",
                                                         nodeID: "pe/section\(index + 1)", offset: start, length: length))
            }
        }
        var certificate: Range<Int64>?
        if directories.count > 4, directories[4].size > 0 {
            let start = Int64(directories[4].rva)
            let end = min(total, start + Int64(directories[4].size))
            if start >= 0, start < end {
                certificate = start..<end
                pieces.append(FieldNode(id: "pe/certificate", name: "Certificate table", offset: start, length: end - start, kind: .bytes, value: FieldText.bytes(end - start),
                                        note: "The Authenticode signature: who signed the program, in PKCS #7.",
                                        export: FieldExport(suggestedName: "signature.p7b", what: "Signature", content: .range(start..<end))))
            }
        }
        // Drop what overlaps what is already placed: a broken or packed file can say anything.
        pieces.sort { $0.offset < $1.offset }
        var placed: [FieldNode] = []
        var reached = ntEnd
        for piece in pieces {
            if piece.offset < reached {
                outcome.problems.append("\(piece.name) overlaps what comes before it in the file.")
                continue
            }
            if piece.offset > reached {
                let gap = piece.offset - reached
                let zeros = source.read(reached..<min(piece.offset, reached + 65536)).allSatisfy { $0 == 0 }
                placed.append(FieldNode(id: "pe/gap\(reached)", name: zeros ? "Padding" : "Unused", offset: reached, length: gap, kind: zeros ? .padding : .bytes,
                                        value: FieldText.bytes(gap)))
            }
            placed.append(piece)
            reached = piece.end
        }
        let overlayStart = max(reached, imageEnd)
        if overlayStart < total {
            let length = total - overlayStart
            placed.append(FieldNode(id: "pe/overlay", name: "Overlay", offset: overlayStart, length: length, kind: .bytes, value: FieldText.bytes(length),
                                    note: "Bytes after the image that Windows does not load: an installer's payload, or data a program reads from its own file.",
                                    export: FieldExport(suggestedName: "overlay.bin", what: "Overlay", content: .range(overlayStart..<total))))
            outcome.findings.append(StructureFinding(level: .notice, title: "Data after the program",
                                                     detail: "\(FieldText.bytes(length)) follow the image. Installers and self-extracting archives keep their contents here.",
                                                     nodeID: "pe/overlay", offset: overlayStart, length: length))
        }
        roots += placed
        outcome.roots = roots

        if entryPoint != 0, !sections.isEmpty,
           !sections.contains(where: { entryPoint >= $0.virtualAddress && entryPoint < $0.virtualAddress + max($0.virtualSize, $0.rawSize) }) {
            outcome.problems.append("The entry point, \(FieldText.hexNumber(entryPoint, size: 4)), is in no section.")
        }
        let kind = fileFlags & 0x2000 != 0 ? "DLL" : subsystem == 1 ? "driver" : (10...12).contains(subsystem) ? "EFI program" : "program"
        let arch = machineName(machine).components(separatedBy: " · ").last ?? ""
        var summary = "Windows \(kind), \(arch), \(subsystemName(subsystem).components(separatedBy: " · ").last ?? ""), \(sections.count) sections"
        if !imports.isEmpty { summary += ", imports from \(imports.count) \(imports.count == 1 ? "DLL" : "DLLs")" }
        if directories.count > 14, directories[14].size > 0 { summary += ", .NET" }
        if certificate != nil { summary += ", signed" }
        if dllFlags & 0x40 == 0 { summary += ", no ASLR" }
        outcome.summary = summary
        return outcome
    }

    /// The DLLs the import directory names, and the functions taken from each, by name or by number.
    static func readImports(_ source: ByteSource, at start: Int64, sections: [Section], headersSize: UInt64, plus: Bool) -> [(dll: String, functions: [String])] {
        var result: [(String, [String])] = []
        let table = ByteWindow(source: source, at: start, count: 20 * (maxImports + 1))
        func cString(_ rva: UInt64, limit: Int = 256) -> String? {
            guard let at = fileOffset(rva, sections: sections, headersSize: headersSize) else { return nil }
            let bytes = source.read(at..<(at + Int64(limit)))
            return String(decoding: bytes.prefix { $0 != 0 }, as: UTF8.self)
        }
        let thunkSize: Int64 = plus ? 8 : 4
        let ordinalBit: UInt64 = plus ? 1 << 63 : 1 << 31
        for index in 0..<maxImports {
            let at = start + Int64(index) * 20
            guard let lookup = table.u32(at, .little), let nameRVA = table.u32(at + 12, .little), let firstThunk = table.u32(at + 16, .little) else { break }
            if lookup == 0, nameRVA == 0, firstThunk == 0 { break }
            let dll = cString(UInt64(nameRVA)) ?? "?"
            var functions: [String] = []
            let thunks = lookup != 0 ? UInt64(lookup) : UInt64(firstThunk)
            if let thunkAt = fileOffset(thunks, sections: sections, headersSize: headersSize) {
                let window = ByteWindow(source: source, at: thunkAt, count: Int(thunkSize) * 4096)
                var p = thunkAt
                while functions.count < 4096, let value = window.uint(p, size: Int(thunkSize), .little), value != 0 {
                    if value & ordinalBit != 0 {
                        functions.append("#\(value & 0xFFFF)")
                    } else {
                        functions.append(cString((value & 0x7FFFFFFF) + 2) ?? "?")
                    }
                    p += thunkSize
                }
            }
            result.append((dll, functions))
        }
        return result
    }
}
