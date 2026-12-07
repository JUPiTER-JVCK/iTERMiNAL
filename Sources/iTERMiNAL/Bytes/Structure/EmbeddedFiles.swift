import Foundation

/// A file found inside another: where it starts, how long it is, and what it is.
struct EmbeddedFile: Equatable {
    /// The format, by `FormatDetector`'s ids: "png", "zip".
    let id: String
    /// "a PNG image".
    let name: String
    let offset: Int64
    let length: Int64
    /// What its own headers say: "320 × 200", "4 entries", "PDF 1.7".
    let detail: String
    /// The find it lies inside, as an index into the list, when it is inside one.
    var parent: Int?

    var end: Int64 { offset + length }
}

/// What a look through a file found.
struct EmbeddedScan: Equatable {
    var files: [EmbeddedFile] = []
    /// Bytes looked through: all of them, unless the look was stopped.
    var scanned: Int64 = 0
    /// Why the look stopped before the end, in words.
    var stoppedEarly: String?
    /// When the file is itself one of the formats and ends before the file does: what follows its end.
    var afterEnd: Range<Int64>?
}

/// Finds files inside a file — an image in a document, an archive appended to a picture, a program inside an
/// installer — the way hachoir-subfile and binwalk do: by looking at every offset for the bytes a format begins
/// with, and then reading that format's own headers to check it really is one and to work out where it ends.
///
/// Only formats whose end can be worked out from their own bytes are looked for, so every find has a length and
/// can be saved as the file it is; a signature alone (two bytes, "MZ") would be found all over any large file.
/// Nothing is trusted: every length is checked against the file, every walk has a limit, and a find that does not
/// add up is left out rather than guessed at. The file is read a megabyte at a time, so any size can be looked
/// through, and the look can be stopped.
///
/// Foundation only, and checked in CI against files made by Pillow, zipfile, gzip, sqlite3, wave and gcc.
enum EmbeddedFileScanner {
    static let pieceSize = 1 << 20
    /// The most finds listed.
    static let maxFinds = 10_000
    /// The most one find may read to work out where it ends, past its headers: a JPEG's image data, a PDF's objects.
    static let measureBudget: Int64 = 1 << 30
    /// The most a gzip stream is decompressed to find its end.
    static let gzipLimit: Int64 = 1 << 30

    /// What every measuring in one look shares: whether to stop, how much more may be read to measure, and what
    /// is already known not to be there. A file that mentions %PDF- ten thousand times with no %%EOF after them
    /// costs one search to its end, not ten thousand.
    final class Measuring {
        let isCancelled: () -> Bool
        /// Bytes measuring may still read, past headers, in this whole look.
        private(set) var remaining: Int64
        /// No %%EOF is at or after this offset.
        var noPDFEndFrom: Int64?

        init(fileLength: Int64, isCancelled: @escaping () -> Bool) {
            self.isCancelled = isCancelled
            remaining = max(1 << 30, fileLength * 2)
        }

        /// The budget each scanner handed out began with, to count what it read.
        private var given: [ObjectIdentifier: Int64] = [:]

        /// A scanner that may read as much as one find may, and no more than is left.
        func scanner(_ source: ByteSource, limit: Int64 = measureBudget) -> SourceScanner {
            let budget = min(limit, remaining)
            let scanner = SourceScanner(source: source, budget: budget, isCancelled: isCancelled)
            given[ObjectIdentifier(scanner)] = budget
            return scanner
        }

        func spend(_ bytes: Int64) { remaining = max(0, remaining - max(0, bytes)) }

        /// Counts what `scanner` read.
        func spent(_ scanner: SourceScanner) {
            guard let budget = given.removeValue(forKey: ObjectIdentifier(scanner)) else { return }
            spend(budget - scanner.budget)
        }

        var isSpent: Bool { remaining <= 0 }
    }

    /// One format: the bytes it begins with, and how to tell how long one is.
    struct Carver {
        let id: String
        let name: String
        /// What it begins with…
        let magic: [UInt8]
        /// …this far into the file: "ftyp" is four bytes in.
        let magicOffset: Int
        /// A find of this format inside another of the same is a part of it, not a file: a ZIP's entries each
        /// begin with the bytes a ZIP does.
        let partsLookLikeWholes: Bool
        /// Its length and what its headers say, or nil when it is not one after all.
        let measure: (_ source: ByteSource, _ start: Int64, _ measuring: Measuring) -> (length: Int64, detail: String)?
    }

    /// Looks through `source`. `progress` is told how far along it is, from 0 to 1.
    static func scan(_ source: ByteSource, isCancelled: @escaping () -> Bool = { false }, progress: (Double) -> Void = { _ in }) -> EmbeddedScan {
        var result = EmbeddedScan()
        let total = source.count
        var base: Int64 = 0
        let overlap = 16
        // The ends of finds of each format that cannot hold another of the same format.
        var openWholes: [String: Int64] = [:]
        let measuring = Measuring(fileLength: total, isCancelled: isCancelled)
        var unmeasured = false
        scanning: while base < total {
            if isCancelled() {
                result.stoppedEarly = "Stopped at \(FieldText.hexNumber(UInt64(base), size: 1)), before the end of the file."
                break
            }
            let piece = source.read(base..<min(total, base + Int64(pieceSize + overlap)))
            if piece.isEmpty {
                result.stoppedEarly = "The file could not be read past \(FieldText.hexNumber(UInt64(base), size: 1))."
                break
            }
            let positions = min(pieceSize, piece.count)
            for index in 0..<positions {
                let carvers = table[Int(piece[index])]
                if carvers.isEmpty { continue }
                for carver in carvers {
                    let start = base + Int64(index) - Int64(carver.magicOffset)
                    guard start >= 0, index + carver.magic.count <= piece.count else { continue }
                    var same = true
                    for (offset, byte) in carver.magic.enumerated().dropFirst() where piece[index + offset] != byte {
                        same = false
                        break
                    }
                    guard same else { continue }
                    if carver.partsLookLikeWholes, let end = openWholes[carver.id], start < end { continue }
                    if measuring.isSpent {
                        unmeasured = true
                        continue
                    }
                    guard let measured = carver.measure(source, start, measuring), measured.length > 0, start + measured.length <= total else { continue }
                    result.files.append(EmbeddedFile(id: carver.id, name: carver.name, offset: start, length: measured.length, detail: measured.detail))
                    if carver.partsLookLikeWholes { openWholes[carver.id] = max(openWholes[carver.id] ?? 0, start + measured.length) }
                    if result.files.count >= maxFinds {
                        result.stoppedEarly = "The first \(maxFinds) finds are listed; the look stopped there."
                        result.scanned = start
                        break scanning
                    }
                }
            }
            base += Int64(positions)
            result.scanned = base
            progress(total > 0 ? Double(base) / Double(total) : 1)
        }
        if result.stoppedEarly == nil {
            result.scanned = total
            if unmeasured { result.stoppedEarly = "So much was read to measure what was found that the rest was looked for but not measured: some files may be missing from the list." }
        }
        // Finds are made in the order their signatures were met; "ftyp" four bytes in can come after a find that starts later.
        result.files.sort { $0.offset != $1.offset ? $0.offset < $1.offset : $0.length > $1.length }
        // Each find's parent: the smallest find before it that holds all of it.
        var stack: [Int] = []
        for index in result.files.indices {
            let file = result.files[index]
            while let top = stack.last, !(result.files[top].offset <= file.offset && file.end <= result.files[top].end) { stack.removeLast() }
            result.files[index].parent = stack.last
            stack.append(index)
        }
        if let whole = result.files.first, whole.offset == 0, whole.length < total {
            result.afterEnd = whole.length..<total
        }
        return result
    }

    // MARK: The formats

    static let carvers: [Carver] = [
        Carver(id: "png", name: "a PNG image", magic: [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A], magicOffset: 0, partsLookLikeWholes: false, measure: png),
        Carver(id: "jpeg", name: "a JPEG image", magic: [0xFF, 0xD8, 0xFF], magicOffset: 0, partsLookLikeWholes: false, measure: jpeg),
        Carver(id: "gif", name: "a GIF image", magic: Array("GIF8".utf8), magicOffset: 0, partsLookLikeWholes: false, measure: gif),
        Carver(id: "bmp", name: "a BMP image", magic: Array("BM".utf8), magicOffset: 0, partsLookLikeWholes: false, measure: bmp),
        Carver(id: "zip", name: "a ZIP archive", magic: [0x50, 0x4B, 0x03, 0x04], magicOffset: 0, partsLookLikeWholes: true, measure: zip),
        Carver(id: "pdf", name: "a PDF document", magic: Array("%PDF-".utf8), magicOffset: 0, partsLookLikeWholes: true, measure: pdf),
        Carver(id: "gzip", name: "gzip-compressed data", magic: [0x1F, 0x8B, 0x08], magicOffset: 0, partsLookLikeWholes: false, measure: gzip),
        Carver(id: "riff", name: "a RIFF file", magic: Array("RIFF".utf8), magicOffset: 0, partsLookLikeWholes: false, measure: riff),
        Carver(id: "sqlite", name: "an SQLite database", magic: Array("SQLite format 3\0".utf8), magicOffset: 0, partsLookLikeWholes: false, measure: sqlite),
        Carver(id: "7z", name: "a 7-Zip archive", magic: [0x37, 0x7A, 0xBC, 0xAF, 0x27, 0x1C], magicOffset: 0, partsLookLikeWholes: false, measure: sevenZip),
        Carver(id: "elf", name: "an ELF program or library", magic: [0x7F, 0x45, 0x4C, 0x46], magicOffset: 0, partsLookLikeWholes: false, measure: elf),
        Carver(id: "macho", name: "a Mach-O program or library", magic: [0xFE, 0xED, 0xFA, 0xCE], magicOffset: 0, partsLookLikeWholes: false, measure: machO),
        Carver(id: "macho", name: "a Mach-O program or library", magic: [0xFE, 0xED, 0xFA, 0xCF], magicOffset: 0, partsLookLikeWholes: false, measure: machO),
        Carver(id: "macho", name: "a Mach-O program or library", magic: [0xCE, 0xFA, 0xED, 0xFE], magicOffset: 0, partsLookLikeWholes: false, measure: machO),
        Carver(id: "macho", name: "a Mach-O program or library", magic: [0xCF, 0xFA, 0xED, 0xFE], magicOffset: 0, partsLookLikeWholes: false, measure: machO),
        Carver(id: "macho", name: "a universal Mach-O binary", magic: [0xCA, 0xFE, 0xBA, 0xBE], magicOffset: 0, partsLookLikeWholes: false, measure: fatMachO),
        Carver(id: "pe", name: "a Windows program (PE)", magic: Array("MZ".utf8), magicOffset: 0, partsLookLikeWholes: false, measure: pe),
        Carver(id: "mp4", name: "an MP4, QuickTime or HEIF file", magic: Array("ftyp".utf8), magicOffset: 4, partsLookLikeWholes: false, measure: isoMedia),
        Carver(id: "pem", name: "a PEM block", magic: Array("-----BEGIN ".utf8), magicOffset: 0, partsLookLikeWholes: false, measure: pem),
    ]

    /// The carvers to try at a byte, by the byte: most bytes begin none.
    static let table: [[Carver]] = {
        var table = [[Carver]](repeating: [], count: 256)
        for carver in carvers { table[Int(carver.magic[0])].append(carver) }
        return table
    }()

    private static func window(_ source: ByteSource, _ at: Int64, _ count: Int) -> ByteWindow {
        ByteWindow(source: source, at: at, count: count)
    }

    private static func printable(_ bytes: ArraySlice<UInt8>) -> Bool {
        bytes.allSatisfy { $0 >= 0x20 && $0 < 0x7F }
    }

    /// PNG: chunks, each a length, a type, data and a CRC, from IHDR to IEND.
    static func png(_ source: ByteSource, _ start: Int64, _ measuring: Measuring) -> (length: Int64, detail: String)? {
        let total = source.count
        var at = start + 8
        var size = ""
        var chunks = 0
        while chunks < 1_000_000 {
            let head = window(source, at, 8)
            guard let length = head.u32(at, .big), let type = head.slice(at + 4, 4), length < 0x8000_0000,
                  type.allSatisfy({ ($0 >= 0x41 && $0 <= 0x5A) || ($0 >= 0x61 && $0 <= 0x7A) }) else { return nil }
            let end = at + 12 + Int64(length)
            guard end <= total else { return nil }
            if chunks == 0 {
                guard Array(type) == Array("IHDR".utf8), length == 13 else { return nil }
                let ihdr = window(source, at + 8, 8)
                if let width = ihdr.u32(at + 8, .big), let height = ihdr.u32(at + 12, .big) { size = "\(width) × \(height)" }
            }
            chunks += 1
            at = end
            if Array(type) == Array("IEND".utf8) { return (at - start, size) }
            if chunks % 4096 == 0, measuring.isCancelled() { return nil }
        }
        return nil
    }

    /// JPEG: segments with lengths, then the image data, which is read through to the marker that ends it.
    static func jpeg(_ source: ByteSource, _ start: Int64, _ measuring: Measuring) -> (length: Int64, detail: String)? {
        let scanner = measuring.scanner(source)
        defer { measuring.spent(scanner) }
        var at = start + 2
        var size = ""
        var sawFrame = false
        var segments = 0
        while segments < 100_000 {
            segments += 1
            guard scanner.byte(at: at) == 0xFF, var marker = scanner.byte(at: at + 1) else { return nil }
            while marker == 0xFF {
                at += 1
                guard let next = scanner.byte(at: at + 1) else { return nil }
                marker = next
            }
            switch marker {
            case 0xD9:
                return sawFrame ? (at + 2 - start, size) : nil
            case 0xD0...0xD7, 0x01:
                at += 2
                continue
            case 0x00, 0xD8:
                return nil
            default:
                break
            }
            guard let high = scanner.byte(at: at + 2), let low = scanner.byte(at: at + 3) else { return nil }
            let length = Int64(high) << 8 | Int64(low)
            guard length >= 2 else { return nil }
            if [0xC0, 0xC1, 0xC2, 0xC3, 0xC5, 0xC6, 0xC7, 0xC9, 0xCA, 0xCB, 0xCD, 0xCE, 0xCF].contains(marker), length >= 8 {
                sawFrame = true
                let frame = scanner.bytes(at: at + 5, count: 4)
                if frame.count == 4 { size = "\(Int(frame[2]) << 8 | Int(frame[3])) × \(Int(frame[0]) << 8 | Int(frame[1]))" }
            }
            at += 2 + length
            if marker == 0xDA {
                // The image data: anything but a marker, where FF is followed by 00 (an FF that is data) or a restart.
                while true {
                    guard let found = scanner.find([0xFF], from: at, end: source.count) else { return nil }
                    guard let next = scanner.byte(at: found + 1) else { return nil }
                    if next == 0x00 || (next >= 0xD0 && next <= 0xD7) || next == 0xFF {
                        at = found + (next == 0xFF ? 1 : 2)
                        continue
                    }
                    at = found
                    break
                }
            }
        }
        return nil
    }

    /// GIF: a header, colour tables, then blocks to the trailer, 0x3B.
    static func gif(_ source: ByteSource, _ start: Int64, _ measuring: Measuring) -> (length: Int64, detail: String)? {
        let head = window(source, start, 13)
        guard let version = head.slice(start + 3, 3), Array(version) == Array("87a".utf8) || Array(version) == Array("89a".utf8),
              let width = head.u16(start + 6, .little), let height = head.u16(start + 8, .little), let flags = head.u8(start + 10) else { return nil }
        let scanner = measuring.scanner(source)
        defer { measuring.spent(scanner) }
        var at = start + 13
        if flags & 0x80 != 0 { at += 3 << (Int64(flags & 7) + 1) }
        var frames = 0
        func subBlocks() -> Bool {
            var count = 0
            while count < 10_000_000 {
                guard let size = scanner.byte(at: at) else { return false }
                at += 1 + Int64(size)
                if size == 0 { return true }
                count += 1
            }
            return false
        }
        var blocks = 0
        while blocks < 1_000_000 {
            blocks += 1
            guard let kind = scanner.byte(at: at) else { return nil }
            switch kind {
            case 0x3B:
                return (at + 1 - start, "\(width) × \(height)" + (frames > 1 ? ", \(frames) frames" : ""))
            case 0x21:
                guard scanner.byte(at: at + 1) != nil else { return nil }
                at += 2
                guard subBlocks() else { return nil }
            case 0x2C:
                guard let local = scanner.byte(at: at + 9) else { return nil }
                at += 10
                if local & 0x80 != 0 { at += 3 << (Int64(local & 7) + 1) }
                guard let codeSize = scanner.byte(at: at), codeSize >= 1, codeSize <= 12 else { return nil }
                at += 1
                guard subBlocks() else { return nil }
                frames += 1
            default:
                return nil
            }
        }
        return nil
    }

    /// BMP: its size is in its header, checked against the header's other fields.
    static func bmp(_ source: ByteSource, _ start: Int64, _ measuring: Measuring) -> (length: Int64, detail: String)? {
        let head = window(source, start, 26)
        guard let size = head.u32(start + 2, .little), head.u32(start + 6, .little) == 0, let pixels = head.u32(start + 10, .little),
              let header = head.u32(start + 14, .little), BMPParser.headerSizes.contains(header), size >= 14 + header, pixels >= 14 + header, pixels <= size else { return nil }
        var detail = ""
        if header == 12 {
            if let width = head.u16(start + 18, .little), let height = head.u16(start + 20, .little) { detail = "\(width) × \(height)" }
        } else if let width = head.u32(start + 18, .little), let height = head.u32(start + 22, .little) {
            detail = "\(Int32(bitPattern: width)) × \(abs(Int64(Int32(bitPattern: height))))"
        }
        return (Int64(size), detail)
    }

    /// ZIP: its entries, each a local header and data, then the central directory and the end record.
    static func zip(_ source: ByteSource, _ start: Int64, _ measuring: Measuring) -> (length: Int64, detail: String)? {
        let total = source.count
        let scanner = measuring.scanner(source)
        defer { measuring.spent(scanner) }
        var at = start
        var entries = 0
        let local: [UInt8] = [0x50, 0x4B, 0x03, 0x04]
        let central: [UInt8] = [0x50, 0x4B, 0x01, 0x02]
        let endRecord: [UInt8] = [0x50, 0x4B, 0x05, 0x06]
        while entries < 1_000_000, scanner.matches(local, at: at) {
            let head = window(source, at, 30)
            guard let flags = head.u16(at + 6, .little), let method = head.u16(at + 8, .little), let packed = head.u32(at + 18, .little),
                  let nameLength = head.u16(at + 26, .little), let extraLength = head.u16(at + 28, .little),
                  let version = head.u16(at + 4, .little), version < 100, [0, 1, 6, 8, 9, 12, 14, 93, 95, 98, 99].contains(method) else { return nil }
            let dataStart = at + 30 + Int64(nameLength) + Int64(extraLength)
            if flags & 0x08 != 0, packed == 0 {
                // The size is after the data, in a descriptor: the data ends where the next record begins.
                var search = dataStart
                var next: Int64?
                while let found = scanner.find([0x50, 0x4B], from: search, end: total) {
                    if scanner.matches(local, at: found) || scanner.matches(central, at: found) { next = found; break }
                    search = found + 1
                }
                guard let next else { return nil }
                at = next
            } else {
                at = dataStart + Int64(packed)
                if flags & 0x08 != 0 {
                    at += scanner.matches([0x50, 0x4B, 0x07, 0x08], at: at) ? 16 : 12
                }
            }
            guard at <= total else { return nil }
            entries += 1
        }
        guard entries > 0 else { return nil }
        while scanner.matches(central, at: at) {
            let head = window(source, at, 46)
            guard let name = head.u16(at + 28, .little), let extra = head.u16(at + 30, .little), let comment = head.u16(at + 32, .little) else { return nil }
            at += 46 + Int64(name) + Int64(extra) + Int64(comment)
        }
        // A Zip64 end record and its locator come before the end record.
        if scanner.matches([0x50, 0x4B, 0x06, 0x06], at: at), let size = window(source, at + 4, 8).u64(at + 4, .little), size < 1 << 20 {
            at += 12 + Int64(size)
        }
        if scanner.matches([0x50, 0x4B, 0x06, 0x07], at: at) { at += 20 }
        guard scanner.matches(endRecord, at: at), let comment = window(source, at + 20, 2).u16(at + 20, .little) else { return nil }
        let end = at + 22 + Int64(comment)
        guard end <= total else { return nil }
        return (end - start, "\(entries) \(entries == 1 ? "entry" : "entries")")
    }

    /// PDF: from %PDF- to the %%EOF of its last revision: the last one that more of the PDF does not follow.
    static func pdf(_ source: ByteSource, _ start: Int64, _ measuring: Measuring) -> (length: Int64, detail: String)? {
        let head = source.read(start..<min(source.count, start + 16))
        guard head.count >= 8, head[5] == 0x31 || head[5] == 0x32, head[6] == 0x2E, PDFParser.isDigit(head[7]) else { return nil }
        let version = String(decoding: head[5..<8], as: UTF8.self)
        let scanner = measuring.scanner(source)
        defer { measuring.spent(scanner) }
        let marker = Array("%%EOF".utf8)
        var search = start + 8
        if let none = measuring.noPDFEndFrom, search >= none { return nil }
        var end: Int64?
        var revisions = 0
        while revisions < 10_000 {
            guard let found = scanner.find(marker, from: search, end: source.count) else {
                if !scanner.isExhausted { measuring.noPDFEndFrom = min(measuring.noPDFEndFrom ?? search, search) }
                break
            }
            revisions += 1
            var after = found + 5
            if scanner.byte(at: after) == 13 { after += 1 }
            if scanner.byte(at: after) == 10 { after += 1 }
            end = after
            // Another revision follows when the next thing is an object, a table, or a comment.
            var next = after
            while let byte = scanner.byte(at: next), PDFParser.isWhite(byte) { next += 1 }
            guard let byte = scanner.byte(at: next), PDFParser.isDigit(byte) || scanner.matches(Array("xref".utf8), at: next) || byte == 0x25,
                  !scanner.matches(Array("%PDF-".utf8), at: next) else { break }
            search = next
        }
        guard let end else { return nil }
        return (end - start, "PDF \(version)" + (revisions > 1 ? ", \(revisions) revisions" : ""))
    }

    /// gzip: a header, deflate, and a trailer whose size must match what the deflate makes.
    static func gzip(_ source: ByteSource, _ start: Int64, _ measuring: Measuring) -> (length: Int64, detail: String)? {
        let total = source.count
        let head = window(source, start, 10)
        guard let flags = head.u8(start + 3), flags & 0xE0 == 0, let os = head.u8(start + 9), os <= 13 || os == 255 else { return nil }
        let scanner = measuring.scanner(source, limit: 1 << 20)
        defer { measuring.spent(scanner) }
        var at = start + 10
        var name = ""
        if flags & 0x04 != 0 {
            guard let length = window(source, at, 2).u16(at, .little) else { return nil }
            at += 2 + Int64(length)
        }
        for flag in [UInt8(0x08), 0x10] where flags & flag != 0 {
            guard let zero = scanner.first(from: at, end: min(total, at + 65536), where: { $0 == 0 }) else { return nil }
            if flag == 0x08 { name = String(decoding: scanner.bytes(at: at, count: Int(min(zero - at, 100))), as: UTF8.self) }
            at = zero + 1
        }
        if flags & 0x02 != 0 { at += 2 }
        guard at < total else { return nil }
        var produced: Int64 = 0
        let inflated = Inflate.inflate(source, range: at..<total, limit: min(gzipLimit, measuring.remaining), isCancelled: measuring.isCancelled) { produced += Int64($0.count) }
        measuring.spend(produced)
        guard case .success(let summary) = inflated else { return nil }
        let trailer = at + summary.consumed
        guard let size = window(source, trailer + 4, 4).u32(trailer + 4, .little), UInt32(truncatingIfNeeded: produced) == size else { return nil }
        return (trailer + 8 - start, (name.isEmpty ? "" : "\(name), ") + "\(FieldText.bytes(produced)) when decompressed")
    }

    /// RIFF: WAV, AVI, WebP and the rest give their size in their first eight bytes.
    static func riff(_ source: ByteSource, _ start: Int64, _ measuring: Measuring) -> (length: Int64, detail: String)? {
        let head = window(source, start, 12)
        guard let size = head.u32(start + 4, .little), size >= 4, let form = head.slice(start + 8, 4), printable(form) else { return nil }
        let kind = String(decoding: form, as: UTF8.self)
        let words = ["WAVE": "WAV audio", "AVI ": "AVI video", "WEBP": "WebP image", "RMID": "MIDI in RIFF", "ACON": "animated cursor"][kind] ?? "form \(kind.trimmingCharacters(in: .whitespaces))"
        return (8 + Int64(size), words)
    }

    /// SQLite: its pages are all one size, and its header says how many there are.
    static func sqlite(_ source: ByteSource, _ start: Int64, _ measuring: Measuring) -> (length: Int64, detail: String)? {
        let head = window(source, start, 100)
        guard let rawPage = head.u16(start + 16, .big), let pages = head.u32(start + 28, .big), let changes = head.u32(start + 24, .big),
              head.u32(start + 92, .big) == changes, pages > 0 else { return nil }
        let pageSize = rawPage == 1 ? 65536 : Int64(rawPage)
        guard pageSize >= 512, pageSize & (pageSize - 1) == 0 else { return nil }
        return (pageSize * Int64(pages), "\(pages) \(pages == 1 ? "page" : "pages") of \(FieldText.bytes(pageSize))")
    }

    /// 7-Zip: a header with a CRC says where the archive's own header is, which is its end.
    static func sevenZip(_ source: ByteSource, _ start: Int64, _ measuring: Measuring) -> (length: Int64, detail: String)? {
        let head = window(source, start, 32)
        guard let major = head.u8(start + 6), major == 0, let crc = head.u32(start + 8, .little), let rest = head.slice(start + 12, 20),
              CRC32.checksum(Array(rest)) == crc, let offset = head.u64(start + 12, .little), let size = head.u64(start + 20, .little),
              offset < 1 << 50, size < 1 << 40 else { return nil }
        return (32 + Int64(offset) + Int64(size), "version 0.\(head.u8(start + 7) ?? 0)")
    }

    /// ELF: the furthest any header, segment or section reaches.
    static func elf(_ source: ByteSource, _ start: Int64, _ measuring: Measuring) -> (length: Int64, detail: String)? {
        let ident = window(source, start, 64)
        guard let elfClass = ident.u8(start + 4), elfClass == 1 || elfClass == 2, let data = ident.u8(start + 5), data == 1 || data == 2,
              ident.u8(start + 6) == 1 else { return nil }
        let order: Endianness = data == 1 ? .little : .big
        let wide = elfClass == 2
        func word(_ w: ByteWindow, _ at: Int64) -> Int64? { wide ? w.u64(at, order).map { Int64(bitPattern: $0) } : w.u32(at, order).map { Int64($0) } }
        let offsets: (ph: Int64, sh: Int64, ehsize: Int64) = wide ? (32, 40, 52) : (28, 32, 40)
        guard let phoff = word(ident, start + offsets.ph), let shoff = word(ident, start + offsets.sh),
              let ehsize = ident.u16(start + offsets.ehsize, order), ehsize == (wide ? 64 : 52),
              let phentsize = ident.u16(start + offsets.ehsize + 2, order), let phnum = ident.u16(start + offsets.ehsize + 4, order),
              let shentsize = ident.u16(start + offsets.ehsize + 6, order), let shnum = ident.u16(start + offsets.ehsize + 8, order),
              phoff >= 0, shoff >= 0, phnum == 0 || phentsize >= (wide ? 56 : 32), shnum == 0 || shentsize >= (wide ? 64 : 40) else { return nil }
        let machine = ident.u16(start + 18, order).map { ELFParser.machines[UInt64($0)] ?? "machine \($0)" } ?? ""
        var end = Int64(ehsize)
        if phnum > 0 {
            end = max(end, phoff + Int64(phnum) * Int64(phentsize))
            let table = window(source, start + phoff, Int(phnum) * Int(phentsize))
            for index in 0..<Int64(phnum) {
                let entry = start + phoff + index * Int64(phentsize)
                let offset = wide ? table.u64(entry + 8, order).map { Int64(bitPattern: $0) } : table.u32(entry + 4, order).map { Int64($0) }
                let size = wide ? table.u64(entry + 32, order).map { Int64(bitPattern: $0) } : table.u32(entry + 16, order).map { Int64($0) }
                guard let offset, let size, offset >= 0, size >= 0, offset < 1 << 48, size < 1 << 48 else { return nil }
                end = max(end, offset + size)
            }
        }
        if shnum > 0 {
            end = max(end, shoff + Int64(shnum) * Int64(shentsize))
            let table = window(source, start + shoff, Int(shnum) * Int(shentsize))
            for index in 0..<Int64(shnum) {
                let entry = start + shoff + index * Int64(shentsize)
                guard let type = table.u32(entry + 4, order) else { return nil }
                if type == 8 || type == 0 { continue }
                let offset = wide ? table.u64(entry + 24, order).map { Int64(bitPattern: $0) } : table.u32(entry + 16, order).map { Int64($0) }
                let size = wide ? table.u64(entry + 32, order).map { Int64(bitPattern: $0) } : table.u32(entry + 20, order).map { Int64($0) }
                guard let offset, let size, offset >= 0, size >= 0, offset < 1 << 48, size < 1 << 48 else { return nil }
                end = max(end, offset + size)
            }
        }
        return (end, "\(wide ? "64" : "32")-bit" + (machine.isEmpty ? "" : ", \(machine)"))
    }

    /// Mach-O: the furthest its segments, and the data its load commands point at, reach.
    static func machO(_ source: ByteSource, _ start: Int64, _ measuring: Measuring) -> (length: Int64, detail: String)? {
        let head = window(source, start, 32)
        guard let magic = head.u32(start, .big) else { return nil }
        let order: Endianness = magic == 0xFEED_FACE || magic == 0xFEED_FACF ? .big : .little
        let wide = magic == 0xFEED_FACF || magic == 0xCFFA_EDFE
        let headerSize: Int64 = wide ? 32 : 28
        guard let cpu = head.u32(start + 4, order), let fileType = head.u32(start + 12, order), fileType >= 1, fileType <= 12,
              let count = head.u32(start + 16, order), let size = head.u32(start + 20, order), count > 0, count < 10_000, size < 16 << 20 else { return nil }
        let commands = window(source, start + headerSize, Int(size))
        guard commands.bytes.count == Int(size) else { return nil }
        var end = headerSize + Int64(size)
        var at = start + headerSize
        for _ in 0..<count {
            guard let command = commands.u32(at, order), let length = commands.u32(at + 4, order), length >= 8, at + Int64(length) <= start + headerSize + Int64(size) else { return nil }
            switch command {
            case 0x1:
                if let offset = commands.u32(at + 32, order), let filesize = commands.u32(at + 36, order) { end = max(end, Int64(offset) + Int64(filesize)) }
            case 0x19:
                if let offset = commands.u64(at + 40, order), let filesize = commands.u64(at + 48, order), offset < 1 << 48, filesize < 1 << 48 {
                    end = max(end, Int64(offset) + Int64(filesize))
                }
            case 0x2:
                if let symbols = commands.u32(at + 8, order), let number = commands.u32(at + 12, order), let strings = commands.u32(at + 16, order), let stringSize = commands.u32(at + 20, order) {
                    end = max(end, Int64(symbols) + Int64(number) * (wide ? 16 : 12), Int64(strings) + Int64(stringSize))
                }
            case 0x1D, 0x1E, 0x26, 0x29, 0x2B, 0x2E, 0x33, 0x34:
                if let offset = commands.u32(at + 8, order), let dataSize = commands.u32(at + 12, order) { end = max(end, Int64(offset) + Int64(dataSize)) }
            default:
                break
            }
            at += Int64(length)
        }
        let kinds: [UInt32: String] = [1: "object file", 2: "program", 6: "library", 8: "bundle", 7: "dynamic linker", 9: "stub library", 10: "debug symbols", 11: "kernel extension"]
        let cpus: [UInt32: String] = [7: "Intel 32-bit", 0x0100_0007: "x86-64", 12: "ARM", 0x0100_000C: "arm64", 0x0200_000C: "arm64_32", 18: "PowerPC"]
        return (end, [kinds[fileType], cpus[cpu]].compactMap { $0 }.joined(separator: ", "))
    }

    /// A universal binary: a table of architectures, each a Mach-O at an offset; it ends where the last one does.
    static func fatMachO(_ source: ByteSource, _ start: Int64, _ measuring: Measuring) -> (length: Int64, detail: String)? {
        let head = window(source, start, 8)
        guard let count = head.u32(start + 4, .big), count >= 1, count <= 20 else { return nil }
        let table = window(source, start + 8, Int(count) * 20)
        var end: Int64 = 8 + Int64(count) * 20
        for index in 0..<Int64(count) {
            let entry = start + 8 + index * 20
            guard let offset = table.u32(entry + 8, .big), let size = table.u32(entry + 12, .big), let align = table.u32(entry + 16, .big), align <= 16,
                  Int64(offset) >= end, size > 0 else { return nil }
            let slice = window(source, start + Int64(offset), 4).u32(start + Int64(offset), .big)
            guard slice.map({ [0xFEED_FACE, 0xFEED_FACF, 0xCEFA_EDFE, 0xCFFA_EDFE].contains($0) }) == true else { return nil }
            end = max(end, Int64(offset) + Int64(size))
        }
        return (end, "\(count) \(count == 1 ? "architecture" : "architectures")")
    }

    /// PE: the furthest its headers, sections and signature reach.
    static func pe(_ source: ByteSource, _ start: Int64, _ measuring: Measuring) -> (length: Int64, detail: String)? {
        let dos = window(source, start, 64)
        guard let lfanew = dos.u32(start + 0x3C, .little), lfanew >= 64, lfanew <= 4096 else { return nil }
        let pe = start + Int64(lfanew)
        let coff = window(source, pe, 24 + 240)
        guard coff.u32(pe, .little) == 0x0000_4550, let machine = coff.u16(pe + 4, .little), let sections = coff.u16(pe + 6, .little), sections >= 1, sections <= 96,
              let optionalSize = coff.u16(pe + 20, .little), let characteristics = coff.u16(pe + 22, .little), let magic = coff.u16(pe + 24, .little),
              magic == 0x10B || magic == 0x20B else { return nil }
        let wide = magic == 0x20B
        let optional = pe + 24
        guard let headersSize = coff.u32(optional + 60, .little) else { return nil }
        var end = Int64(headersSize)
        // The certificate table, data directory 4, gives a file offset, not an address.
        let directories = optional + (wide ? 112 : 96)
        if let count = coff.u32(directories - 4, .little), count > 4, Int64(optionalSize) >= directories - optional + 40,
           let offset = coff.u32(directories + 32, .little), let size = coff.u32(directories + 36, .little), offset > 0 {
            end = max(end, Int64(offset) + Int64(size))
        }
        let tableStart = optional + Int64(optionalSize)
        let table = window(source, tableStart, Int(sections) * 40)
        for index in 0..<Int64(sections) {
            let entry = tableStart + index * 40
            guard let rawSize = table.u32(entry + 16, .little), let rawPointer = table.u32(entry + 20, .little) else { return nil }
            if rawSize > 0 { end = max(end, Int64(rawPointer) + Int64(rawSize)) }
        }
        let machines: [UInt16: String] = [0x14C: "x86", 0x8664: "x86-64", 0xAA64: "ARM64", 0x1C0: "ARM", 0x1C4: "ARM Thumb-2"]
        let kind = characteristics & 0x2000 != 0 ? "library (DLL)" : "program"
        return (end, [kind, machines[machine]].compactMap { $0 }.joined(separator: ", ") + ", \(sections) sections")
    }

    /// MP4, QuickTime, HEIF and AVIF: boxes, each a size and a type, from the ftyp box on.
    static func isoMedia(_ source: ByteSource, _ start: Int64, _ measuring: Measuring) -> (length: Int64, detail: String)? {
        let total = source.count
        let head = window(source, start, 16)
        guard let ftypSize = head.u32(start, .big), ftypSize >= 16, ftypSize <= 1024, ftypSize % 4 == 0, let brand = head.slice(start + 8, 4), printable(brand) else { return nil }
        var at = start
        var boxes = 0
        var sawMedia = false
        while at + 8 <= total, boxes < 100_000 {
            let box = window(source, at, 16)
            guard let size32 = box.u32(at, .big), let type = box.slice(at + 4, 4),
                  type.allSatisfy({ ($0 >= 0x61 && $0 <= 0x7A) || ($0 >= 0x30 && $0 <= 0x39) || $0 == 0x20 || ($0 >= 0x41 && $0 <= 0x5A) || $0 == 0xA9 }) else { break }
            var size = Int64(size32)
            if size32 == 1 {
                guard let large = box.u64(at + 8, .big), large >= 16, large < 1 << 50 else { break }
                size = Int64(large)
            } else if size32 == 0 {
                size = total - at
            }
            guard size >= 8, at + size <= total else { break }
            if ["moov", "mdat", "meta", "moof"].contains(String(decoding: type, as: UTF8.self)) { sawMedia = true }
            at += size
            boxes += 1
            if size32 == 0 { break }
        }
        guard sawMedia, boxes >= 2 else { return nil }
        return (at - start, "brand \(String(decoding: brand, as: UTF8.self).trimmingCharacters(in: .whitespaces))")
    }

    /// PEM: text from a BEGIN line to the END line with the same label.
    static func pem(_ source: ByteSource, _ start: Int64, _ measuring: Measuring) -> (length: Int64, detail: String)? {
        let head = source.read(start + 11..<min(source.count, start + 11 + 80))
        guard let dash = head.firstIndex(of: 0x2D), dash > 0, head.count >= dash + 5, Array(head[dash..<(dash + 5)]) == Array("-----".utf8),
              printable(head[0..<dash]) else { return nil }
        let label = Array(head[0..<dash])
        let scanner = measuring.scanner(source, limit: 1 << 20)
        defer { measuring.spent(scanner) }
        let closing = Array("-----END ".utf8) + label + Array("-----".utf8)
        guard let found = scanner.find(closing, from: start + 16 + Int64(label.count), end: min(source.count, start + (1 << 20))) else { return nil }
        var end = found + Int64(closing.count)
        if scanner.byte(at: end) == 13 { end += 1 }
        if scanner.byte(at: end) == 10 { end += 1 }
        return (end - start, String(decoding: label, as: UTF8.self))
    }
}
