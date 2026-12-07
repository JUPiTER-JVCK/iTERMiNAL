import Foundation

/// A run of readable text found in a file, as `strings` finds them.
struct FoundString: Equatable {
    enum Encoding: Equatable {
        /// Plain ASCII: letters, digits, punctuation, spaces and tabs.
        case ascii
        /// ASCII with UTF-8 characters beyond it among them.
        case utf8
        case utf16LittleEndian
        case utf16BigEndian

        var title: String {
            switch self {
            case .ascii: return "ASCII"
            case .utf8: return "UTF-8"
            case .utf16LittleEndian: return "UTF-16 LE"
            case .utf16BigEndian: return "UTF-16 BE"
            }
        }
    }

    let offset: Int64
    /// In bytes.
    let length: Int64
    let encoding: Encoding
    /// How many characters it is.
    let characters: Int
    /// The text, or its start when it is longer than `StringScanner.Options.maxTextCharacters`.
    let text: String

    var end: Int64 { offset + length }
}

/// What a look through a file for text found.
struct StringScan: Equatable {
    var strings: [FoundString] = []
    /// Bytes looked through.
    var scanned: Int64 = 0
    /// Why the look stopped before the end, in words.
    var stoppedEarly: String?
}

/// Finds the runs of readable text in a file: what `strings` prints, with where each is.
///
/// One pass, a megabyte at a time, with every byte seen once by each of five readers that do not need the
/// pass to be in pieces of any size: one for ASCII and UTF-8, and one for each byte order and alignment of
/// UTF-16. So a run across the join of two pieces is found whole. UTF-16 is taken to be text only in the
/// scripts most text is in (Latin, Greek and Cyrillic), since random bytes make a run of anything else.
enum StringScanner {
    struct Options: Equatable {
        /// The fewest characters a run must have.
        var minLength = 4
        var findsUTF8 = true
        var findsUTF16 = true
        var maxStrings = 200_000
        /// The most characters of each kept as text.
        var maxTextCharacters = 400
    }

    static let pieceSize: Int64 = 1 << 20

    static func scan(_ source: ByteSource, options: Options = Options(), isCancelled: () -> Bool = { false },
                     progress: (Double) -> Void = { _ in }) -> StringScan {
        var result = StringScan()
        let total = source.count
        let minimum = max(1, options.minLength)
        var found: [FoundString] = []
        var wide: [FoundString] = []
        var full = false
        func emit(_ string: FoundString) {
            guard !full else { return }
            switch string.encoding {
            case .ascii, .utf8: found.append(string)
            case .utf16LittleEndian, .utf16BigEndian: wide.append(string)
            }
            if found.count + wide.count >= options.maxStrings { full = true }
        }

        var narrow = NarrowRun(minimum: minimum, keep: options.maxTextCharacters)
        var wideRuns = [
            WideRun(bigEndian: false, minimum: minimum, keep: options.maxTextCharacters),
            WideRun(bigEndian: false, minimum: minimum, keep: options.maxTextCharacters),
            WideRun(bigEndian: true, minimum: minimum, keep: options.maxTextCharacters),
            WideRun(bigEndian: true, minimum: minimum, keep: options.maxTextCharacters),
        ]
        var previous: UInt8?
        var at: Int64 = 0
        while at < total {
            if isCancelled() {
                result.stoppedEarly = "Stopped at \(FieldText.bytes(at)) of \(FieldText.bytes(total))."
                break
            }
            let piece = source.read(at..<min(total, at + pieceSize))
            if piece.isEmpty {
                result.stoppedEarly = "The file could not be read past \(FieldText.bytes(at))."
                break
            }
            piece.withUnsafeBufferPointer { bytes in
                for index in 0..<bytes.count {
                    let byte = bytes[index]
                    let offset = at + Int64(index)
                    if options.findsUTF8 { narrow.feed(byte, at: offset, emit: emit) }
                    if options.findsUTF16, let before = previous {
                        // The unit that ends here starts one byte back, at an even or an odd offset.
                        let phase = Int((offset - 1) & 1)
                        wideRuns[phase].feed(UInt16(before) | UInt16(byte) << 8, at: offset - 1, emit: emit)
                        wideRuns[2 + phase].feed(UInt16(before) << 8 | UInt16(byte), at: offset - 1, emit: emit)
                    }
                    previous = byte
                }
            }
            at += Int64(piece.count)
            result.scanned = at
            progress(Double(at) / Double(max(total, 1)))
            if full { break }
        }
        narrow.finish(emit: emit)
        for index in wideRuns.indices { wideRuns[index].finish(emit: emit) }
        if full {
            result.stoppedEarly = "Only the first \(options.maxStrings.formatted()) runs of text are listed."
        }
        result.strings = (found + dropOverlaps(wide)).sorted { $0.offset != $1.offset ? $0.offset < $1.offset : $0.length > $1.length }
        return result
    }

    /// UTF-16 text in one byte order reads, one byte along, as shorter text in the other: "H\0e\0l\0l\0o\0" is
    /// "Hello" little-endian and "ello" big-endian. Of runs that overlap, the one with more characters is kept, and
    /// of two as long, the one that starts first.
    static func dropOverlaps(_ runs: [FoundString]) -> [FoundString] {
        let ordered = runs.sorted { $0.offset != $1.offset ? $0.offset < $1.offset : $0.characters > $1.characters }
        var kept: [FoundString] = []
        for run in ordered {
            if let last = kept.last, run.offset < last.end {
                if run.characters > last.characters { kept[kept.count - 1] = run }
                continue
            }
            kept.append(run)
        }
        return kept
    }

    /// A character a run of text can hold: what prints, and tabs.
    static func isTextScalar(_ value: UInt32) -> Bool {
        switch value {
        case 0x09, 0x20...0x7E: return true
        case 0x00...0x9F: return false
        case 0xD800...0xDFFF, 0xFFFE, 0xFFFF: return false
        case 0xFFF9...0xFFFD: return false
        default: return value <= 0x10FFFF
        }
    }

    /// The UTF-16 units taken for text: printable ASCII and tab, the letters of Latin-1 and Latin Extended, Greek,
    /// and Cyrillic. Latin-1's symbols (« © °) are left out: a stray byte next to a zero reads as one, and would join
    /// UTF-16 text read the other way round to the run.
    static func isWideText(_ unit: UInt16) -> Bool {
        switch unit {
        case 0xD7, 0xF7: return false
        case 0x09, 0x20...0x7E, 0xC0...0x24F, 0x370...0x3FF, 0x400...0x4FF: return true
        default: return false
        }
    }

    /// ASCII and UTF-8: a character is a printable ASCII byte or tab, or a whole, valid, printable UTF-8 sequence.
    struct NarrowRun {
        let minimum: Int
        let keep: Int
        var start: Int64?
        var end: Int64 = 0
        var characters = 0
        var text: [UInt8] = []
        var wide = false
        // A UTF-8 sequence begun and not yet whole.
        var pending: [UInt8] = []
        var pendingStart: Int64 = 0
        var needed = 0

        init(minimum: Int, keep: Int) {
            self.minimum = minimum
            self.keep = keep
        }

        mutating func feed(_ byte: UInt8, at offset: Int64, emit: (FoundString) -> Void) {
            if needed > 0 {
                if byte & 0xC0 == 0x80 {
                    pending.append(byte)
                    needed -= 1
                    if needed == 0 {
                        if let scalar = NarrowRun.decode(pending), StringScanner.isTextScalar(scalar) {
                            add(pending, at: pendingStart)
                            wide = true
                        } else {
                            finish(emit: emit)
                        }
                        pending = []
                    }
                    return
                }
                // Cut short: the run ends before the sequence, and this byte starts afresh.
                pending = []
                needed = 0
                finish(emit: emit)
            }
            switch byte {
            case 0x09, 0x20...0x7E:
                add([byte], at: offset)
            case 0xC2...0xDF:
                begin(byte, at: offset, needing: 1)
            case 0xE0...0xEF:
                begin(byte, at: offset, needing: 2)
            case 0xF0...0xF4:
                begin(byte, at: offset, needing: 3)
            default:
                finish(emit: emit)
            }
        }

        private mutating func begin(_ byte: UInt8, at offset: Int64, needing count: Int) {
            pending = [byte]
            pendingStart = offset
            needed = count
        }

        private mutating func add(_ bytes: [UInt8], at offset: Int64) {
            if start == nil { start = offset }
            end = offset + Int64(bytes.count)
            if characters < keep { text += bytes }
            characters += 1
        }

        mutating func finish(emit: (FoundString) -> Void) {
            if let start, characters >= minimum {
                emit(FoundString(offset: start, length: end - start, encoding: wide ? .utf8 : .ascii, characters: characters,
                                 text: String(decoding: text, as: UTF8.self)))
            }
            start = nil
            characters = 0
            text = []
            wide = false
        }

        /// The scalar a whole sequence stands for, or nil for one that is too long for its value or a surrogate.
        static func decode(_ bytes: [UInt8]) -> UInt32? {
            guard let lead = bytes.first else { return nil }
            var value: UInt32
            let least: UInt32
            switch bytes.count {
            case 2: value = UInt32(lead & 0x1F); least = 0x80
            case 3: value = UInt32(lead & 0x0F); least = 0x800
            case 4: value = UInt32(lead & 0x07); least = 0x10000
            default: return nil
            }
            for byte in bytes.dropFirst() { value = value << 6 | UInt32(byte & 0x3F) }
            guard value >= least, value <= 0x10FFFF, !(0xD800...0xDFFF).contains(value) else { return nil }
            return value
        }
    }

    /// UTF-16 in one byte order, at one alignment: it is given every other unit.
    struct WideRun {
        let bigEndian: Bool
        let minimum: Int
        let keep: Int
        var start: Int64?
        var end: Int64 = 0
        var characters = 0
        var units: [UInt16] = []

        init(bigEndian: Bool, minimum: Int, keep: Int) {
            self.bigEndian = bigEndian
            self.minimum = minimum
            self.keep = keep
        }

        mutating func feed(_ unit: UInt16, at offset: Int64, emit: (FoundString) -> Void) {
            if StringScanner.isWideText(unit) {
                if start == nil { start = offset }
                end = offset + 2
                if characters < keep { units.append(unit) }
                characters += 1
            } else {
                finish(emit: emit)
            }
        }

        mutating func finish(emit: (FoundString) -> Void) {
            if let start, characters >= minimum {
                emit(FoundString(offset: start, length: end - start, encoding: bigEndian ? .utf16BigEndian : .utf16LittleEndian,
                                 characters: characters, text: String(decoding: units, as: UTF16.self)))
            }
            start = nil
            characters = 0
            units = []
        }
    }

    /// The runs whose text holds `query`, ignoring case; all of them for an empty query.
    static func filter(_ strings: [FoundString], query: String) -> [FoundString] {
        let needle = query.trimmingCharacters(in: .whitespaces)
        guard !needle.isEmpty else { return strings }
        return strings.filter { $0.text.range(of: needle, options: [.caseInsensitive, .diacriticInsensitive]) != nil }
    }
}
