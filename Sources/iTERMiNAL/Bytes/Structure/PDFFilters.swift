import Foundation

/// A PDF value, read from bytes held in memory: as much of the language as working out how a stream is
/// encoded needs, and the names an object holds.
///
/// Names are kept as they mean, not as they are spelt: `/J#61vaScript` is the name JavaScript, which is
/// how a reader takes it and so how it is looked for here; that it was spelt with an escape is kept too.
indirect enum PDFValue: Equatable {
    case null
    case boolean(Bool)
    case integer(Int64)
    case real(Double)
    case name(String)
    /// A literal or hex string, its escapes undone.
    case string([UInt8])
    case array([PDFValue])
    case dictionary([PDFEntry])
    case reference(Int64, Int64)
    /// A word that is none of the above.
    case keyword(String)

    /// The value of `key` when this is a dictionary.
    subscript(key: String) -> PDFValue? {
        guard case .dictionary(let entries) = self else { return nil }
        return entries.first { $0.key == key }?.value
    }

    var integerValue: Int64? {
        switch self {
        case .integer(let value): return value
        case .real(let value) where value.rounded() == value && abs(value) < 1e15: return Int64(value)
        default: return nil
        }
    }

    var nameValue: String? {
        if case .name(let name) = self { return name }
        return nil
    }
}

struct PDFEntry: Equatable {
    let key: String
    let value: PDFValue
}

/// Reads PDF values out of bytes in memory. Every read is checked; nesting, and the number of values, are
/// limited, so a hostile dictionary costs no more than its bytes.
struct PDFValueReader {
    let bytes: [UInt8]
    private(set) var position: Int
    private var made = 0
    static let maxDepth = 32
    static let maxValues = 20_000

    init(_ bytes: [UInt8], at position: Int = 0) {
        self.bytes = bytes
        self.position = position
    }

    static func isWhite(_ byte: UInt8) -> Bool { PDFParser.isWhite(byte) }
    static func isDelimiter(_ byte: UInt8) -> Bool { PDFParser.isDelimiter(byte) }

    /// The value at the reader's position, or nil if there is none or it does not end.
    mutating func value() -> PDFValue? {
        value(depth: 0)
    }

    private mutating func skipSpace() {
        while position < bytes.count {
            let byte = bytes[position]
            if PDFValueReader.isWhite(byte) {
                position += 1
            } else if byte == 0x25 {
                while position < bytes.count, bytes[position] != 10, bytes[position] != 13 { position += 1 }
            } else {
                return
            }
        }
    }

    private func peek(_ offset: Int = 0) -> UInt8? {
        position + offset < bytes.count ? bytes[position + offset] : nil
    }

    private mutating func value(depth: Int) -> PDFValue? {
        guard depth < PDFValueReader.maxDepth, made < PDFValueReader.maxValues else { return nil }
        made += 1
        skipSpace()
        guard let first = peek() else { return nil }
        switch first {
        case 0x3C where peek(1) == 0x3C:
            position += 2
            var entries: [PDFEntry] = []
            while true {
                skipSpace()
                if peek() == 0x3E, peek(1) == 0x3E {
                    position += 2
                    return .dictionary(entries)
                }
                guard peek() == 0x2F, case .name(let key)? = value(depth: depth + 1) else { return nil }
                guard let item = entryValue(depth: depth + 1) else { return nil }
                entries.append(PDFEntry(key: key, value: item))
            }
        case 0x3C:
            position += 1
            var digits: [UInt8] = []
            while let byte = peek() {
                position += 1
                if byte == 0x3E {
                    if digits.count % 2 == 1 { digits.append(0) }
                    var out: [UInt8] = []
                    out.reserveCapacity(digits.count / 2)
                    for index in stride(from: 0, to: digits.count, by: 2) { out.append(digits[index] << 4 | digits[index + 1]) }
                    return .string(out)
                }
                if PDFValueReader.isWhite(byte) { continue }
                guard let digit = PDFFilters.hexDigit(byte) else { return nil }
                digits.append(digit)
            }
            return nil
        case 0x28:
            position += 1
            return literalString().map { .string($0) }
        case 0x5B:
            position += 1
            var items: [PDFValue] = []
            while true {
                skipSpace()
                if peek() == 0x5D {
                    position += 1
                    return .array(items)
                }
                guard peek() != nil, let item = entryValue(depth: depth + 1) else { return nil }
                items.append(item)
            }
        case 0x2F:
            position += 1
            return .name(PDFValueReader.decodeName(readRegular()).name)
        case 0x29, 0x3E, 0x5D, 0x7B, 0x7D:
            return nil
        default:
            let word = readRegular()
            guard !word.isEmpty else { return nil }
            let text = String(decoding: word, as: UTF8.self)
            switch text {
            case "true": return .boolean(true)
            case "false": return .boolean(false)
            case "null": return .null
            default: break
            }
            if let integer = Int64(text) { return .integer(integer) }
            if text.contains("."), let real = Double(text), real.isFinite { return .real(real) }
            return .keyword(text)
        }
    }

    /// A value, taking `12 0 R` as one.
    private mutating func entryValue(depth: Int) -> PDFValue? {
        guard let first = value(depth: depth) else { return nil }
        guard case .integer(let number) = first else { return first }
        let saved = position
        let savedMade = made
        if case .integer(let generation)? = value(depth: depth) {
            skipSpace()
            if peek() == 0x52, peek(1).map({ PDFValueReader.isWhite($0) || PDFValueReader.isDelimiter($0) }) ?? true {
                position += 1
                return .reference(number, generation)
            }
        }
        position = saved
        made = savedMade
        return first
    }

    private mutating func readRegular() -> [UInt8] {
        let start = position
        while let byte = peek(), !PDFValueReader.isWhite(byte), !PDFValueReader.isDelimiter(byte) { position += 1 }
        return Array(bytes[start..<position])
    }

    /// The bytes of a literal string whose opening parenthesis has been read.
    private mutating func literalString() -> [UInt8]? {
        var out: [UInt8] = []
        var level = 1
        while let byte = peek() {
            position += 1
            switch byte {
            case 0x5C:
                guard let next = peek() else { return nil }
                position += 1
                switch next {
                case 0x6E: out.append(10)
                case 0x72: out.append(13)
                case 0x74: out.append(9)
                case 0x62: out.append(8)
                case 0x66: out.append(12)
                case 0x0D:
                    if peek() == 0x0A { position += 1 }
                case 0x0A:
                    break
                case 0x30...0x37:
                    var value = Int(next - 0x30)
                    for _ in 0..<2 {
                        guard let digit = peek(), digit >= 0x30, digit <= 0x37 else { break }
                        value = value * 8 + Int(digit - 0x30)
                        position += 1
                    }
                    out.append(UInt8(value & 0xFF))
                default:
                    out.append(next)
                }
            case 0x28:
                level += 1
                out.append(byte)
            case 0x29:
                level -= 1
                if level == 0 { return out }
                out.append(byte)
            default:
                out.append(byte)
            }
        }
        return nil
    }

    /// A name's bytes (after the slash) with its `#xx` escapes undone, and whether any escape stood for a
    /// letter or digit: something no writer needs to do, and a way to hide a name from a plain search.
    static func decodeName(_ raw: [UInt8]) -> (name: String, disguised: Bool) {
        var out: [UInt8] = []
        out.reserveCapacity(raw.count)
        var disguised = false
        var index = 0
        while index < raw.count {
            if raw[index] == 0x23, index + 2 < raw.count, let high = PDFFilters.hexDigit(raw[index + 1]), let low = PDFFilters.hexDigit(raw[index + 2]) {
                let byte = high << 4 | low
                if (byte >= 0x30 && byte <= 0x39) || (byte >= 0x41 && byte <= 0x5A) || (byte >= 0x61 && byte <= 0x7A) { disguised = true }
                out.append(byte)
                index += 3
            } else {
                out.append(raw[index])
                index += 1
            }
        }
        return (String(decoding: out, as: UTF8.self), disguised)
    }
}

/// The names in a run of PDF syntax, in order, skipping what is inside strings and comments, so that
/// `(/JavaScript)` (a string that says it) is not taken for the name. What the findings look through.
enum PDFNames {
    struct Hit: Equatable {
        let name: String
        /// Where its slash is, in the bytes given.
        let offset: Int
        let disguised: Bool
    }

    /// At most `limit` names.
    static func scan(_ bytes: [UInt8], limit: Int = 50_000) -> [Hit] {
        var hits: [Hit] = []
        var position = 0
        let count = bytes.count
        while position < count, hits.count < limit {
            let byte = bytes[position]
            switch byte {
            case 0x2F:
                let start = position
                position += 1
                let nameStart = position
                while position < count, !PDFParser.isWhite(bytes[position]), !PDFParser.isDelimiter(bytes[position]) { position += 1 }
                let decoded = PDFValueReader.decodeName(Array(bytes[nameStart..<position]))
                if !decoded.name.isEmpty { hits.append(Hit(name: decoded.name, offset: start, disguised: decoded.disguised)) }
            case 0x28:
                position += 1
                var level = 1
                while position < count, level > 0 {
                    switch bytes[position] {
                    case 0x5C: position += 1
                    case 0x28: level += 1
                    case 0x29: level -= 1
                    default: break
                    }
                    position += 1
                }
            case 0x3C where position + 1 < count && bytes[position + 1] != 0x3C:
                position += 1
                while position < count, bytes[position] != 0x3E { position += 1 }
                position += 1
            case 0x3C:
                position += 2
            case 0x25:
                while position < count, bytes[position] != 10, bytes[position] != 13 { position += 1 }
            default:
                position += 1
            }
        }
        return hits
    }
}

/// Undoes the filters a PDF stream was written with: the compressions and encodings a reader applies
/// before it can use the bytes.
///
/// Each filter reads what it is given and writes at most `limit` bytes, so a small stream that would
/// expand to gigabytes costs no more than the limit; every code, length and digit is checked, and what
/// does not make sense ends the decoding with words saying where. What was made before a fault is kept,
/// as a reader would show it.
///
/// Foundation only, and checked in CI against what pypdf decodes.
enum PDFFilters {
    /// The most a stream is decoded to, unless asked for more.
    static let defaultLimit: Int64 = 16 * 1024 * 1024

    /// What happened to one stream.
    struct Decoded: Equatable {
        /// The bytes made: all of them, or as far as decoding got.
        var bytes: [UInt8]
        /// The filters undone, by their full names, in the order they were applied.
        var applied: [String]
        /// Why decoding stopped short, in words; nil when every filter was undone.
        var failure: String?
        /// The filter left in place, when the stream is in a format of its own (an image) or one not decoded
        /// here; `bytes` then holds the stream as that filter has it.
        var leftEncoded: String?
    }

    enum Failure: Error, Equatable {
        case message(String)
    }

    /// A fault part of the way through, with what was made before it.
    struct Partial: Error {
        let failure: Failure
        let made: [UInt8]
    }

    /// The full names of the abbreviations inline images use, which some writers use in streams too.
    static let abbreviations: [String: String] = ["Fl": "FlateDecode", "AHx": "ASCIIHexDecode", "A85": "ASCII85Decode", "LZW": "LZWDecode",
                                                  "RL": "RunLengthDecode", "DCT": "DCTDecode", "CCF": "CCITTFaxDecode"]

    /// Filters whose output is a file format of its own, kept as it is: the stream is that file.
    static let formats: [String: String] = ["DCTDecode": "a JPEG image", "JPXDecode": "a JPEG 2000 image", "JBIG2Decode": "a JBIG2 image",
                                            "CCITTFaxDecode": "a CCITT fax image"]

    /// The filters, by full name, and their parameters, from a stream's dictionary.
    static func chain(of dictionary: PDFValue) -> Result<[(name: String, parms: PDFValue?)], Failure> {
        func full(_ value: PDFValue) -> String? {
            guard let name = value.nameValue else { return nil }
            return abbreviations[name] ?? name
        }
        let filter = dictionary["Filter"]
        let parms = dictionary["DecodeParms"] ?? dictionary["DP"]
        switch filter {
        case nil, .null?:
            return .success([])
        case .name?:
            guard let name = filter.flatMap(full) else { return .failure(.message("its filter is not a name")) }
            if case .array(let list)? = parms { return .success([(name, list.first)]) }
            return .success([(name, parms)])
        case .array(let list)?:
            guard list.count <= 8 else { return .failure(.message("it names \(list.count) filters, more than are ever needed")) }
            var out: [(name: String, parms: PDFValue?)] = []
            for (index, item) in list.enumerated() {
                guard let name = full(item) else { return .failure(.message("filter \(index + 1) is not a name")) }
                var own: PDFValue?
                if case .array(let all)? = parms, index < all.count { own = all[index] }
                out.append((name, own))
            }
            return .success(out)
        case .reference?:
            return .failure(.message("its filter is given by another object"))
        default:
            return .failure(.message("its filter is not a name or a list of names"))
        }
    }

    /// Decodes `range` of `source` through the filters `dictionary` names.
    static func decode(_ source: ByteSource, range: Range<Int64>, dictionary: PDFValue, limit: Int64 = defaultLimit,
                       isCancelled: () -> Bool = { false }) -> Decoded {
        let filters: [(name: String, parms: PDFValue?)]
        switch chain(of: dictionary) {
        case .success(let list): filters = list
        case .failure(.message(let words)):
            return Decoded(bytes: [], applied: [], failure: "It is not decoded: \(words).", leftEncoded: nil)
        }
        var applied: [String] = []
        // The first filter reads the file; the rest read what the one before made.
        var current: [UInt8]?
        for (index, filter) in filters.enumerated() {
            if isCancelled() { return Decoded(bytes: current ?? [], applied: applied, failure: "Stopped.", leftEncoded: nil) }
            if let format = formats[filter.name] {
                let bytes = current ?? source.read(range.lowerBound..<min(range.upperBound, range.lowerBound + limit))
                let rest = filters.count - index - 1
                return Decoded(bytes: bytes, applied: applied, failure: rest > 0 ? "\(rest) more \(rest == 1 ? "filter follows" : "filters follow") \(filter.name), and \(format) is not decoded here." : nil,
                               leftEncoded: filter.name)
            }
            let result: Result<[UInt8], Failure>
            switch filter.name {
            case "FlateDecode", "LZWDecode":
                let made = filter.name == "FlateDecode"
                    ? flate(current.map { DataByteSource($0) } ?? source, range: current.map { 0..<Int64($0.count) } ?? range, limit: limit, isCancelled: isCancelled)
                    : lzw(current ?? source.read(range), earlyChange: filter.parms?["EarlyChange"]?.integerValue ?? 1, limit: limit)
                switch made {
                case .success(let bytes): result = predict(bytes, parms: filter.parms)
                case .failure(let partial):
                    result = .failure(partial.failure)
                    current = partial.made
                }
            case "ASCIIHexDecode": result = asciiHex(current ?? source.read(range), limit: limit)
            case "ASCII85Decode": result = ascii85(current ?? source.read(range), limit: limit)
            case "RunLengthDecode": result = runLength(current ?? source.read(range), limit: limit)
            case "Crypt":
                return Decoded(bytes: current ?? [], applied: applied, failure: "It is encrypted (the Crypt filter), and is not decoded here.", leftEncoded: "Crypt")
            default:
                return Decoded(bytes: current ?? [], applied: applied, failure: "\(filter.name) is not a filter this knows.", leftEncoded: filter.name)
            }
            switch result {
            case .success(let bytes):
                current = bytes
                applied.append(filter.name)
            case .failure(.message(let words)):
                return Decoded(bytes: current ?? [], applied: applied, failure: "\(filter.name) stopped: \(words).", leftEncoded: nil)
            }
        }
        return Decoded(bytes: current ?? source.read(range.lowerBound..<min(range.upperBound, range.lowerBound + limit)), applied: applied, failure: nil, leftEncoded: nil)
    }

    // MARK: Filters

    static func hexDigit(_ byte: UInt8) -> UInt8? {
        switch byte {
        case 0x30...0x39: return byte - 0x30
        case 0x41...0x46: return byte - 0x41 + 10
        case 0x61...0x66: return byte - 0x61 + 10
        default: return nil
        }
    }

    /// zlib: a two-byte header, deflate, and an Adler-32. Some writers leave the header out, so data whose first
    /// two bytes are not one is tried as bare deflate. On a fault, what was made so far comes back with it.
    static func flate(_ source: ByteSource, range: Range<Int64>, limit: Int64, isCancelled: () -> Bool = { false }) -> Result<[UInt8], Partial> {
        let head = source.read(range.lowerBound..<min(range.upperBound, range.lowerBound + 2))
        var start = range.lowerBound
        if head.count == 2, head[0] & 0x0F == 8, head[0] >> 4 <= 7, (UInt16(head[0]) << 8 | UInt16(head[1])) % 31 == 0 {
            guard head[1] & 0x20 == 0 else { return .failure(Partial(failure: .message("it needs a preset dictionary, which a PDF cannot give"), made: [])) }
            start += 2
        }
        var out: [UInt8] = []
        let outcome = Inflate.inflate(source, range: start..<range.upperBound, limit: limit, isCancelled: isCancelled) { out.append(contentsOf: $0) }
        switch outcome {
        case .success: return .success(out)
        case .failure(.tooLarge(let limit)): return .failure(Partial(failure: .message("it expands to more than \(FieldText.bytes(limit)), so only that much is shown"), made: out))
        case .failure(let failure): return .failure(Partial(failure: .message(Inflate.message(failure)), made: out))
        }
    }

    static func asciiHex(_ bytes: [UInt8], limit: Int64) -> Result<[UInt8], Failure> {
        var out: [UInt8] = []
        var high: UInt8?
        for (index, byte) in bytes.enumerated() {
            if byte == 0x3E { break }
            if PDFParser.isWhite(byte) { continue }
            guard let digit = hexDigit(byte) else { return .failure(.message("byte \(index) is \(FieldText.hexNumber(UInt64(byte), size: 1)), not a hex digit")) }
            if let first = high {
                out.append(first << 4 | digit)
                high = nil
                if Int64(out.count) >= limit { return .failure(.message("it is longer than \(FieldText.bytes(limit))")) }
            } else {
                high = digit
            }
        }
        if let first = high { out.append(first << 4) }
        return .success(out)
    }

    static func ascii85(_ bytes: [UInt8], limit: Int64) -> Result<[UInt8], Failure> {
        var out: [UInt8] = []
        var group: [UInt32] = []
        var index = 0
        if bytes.count >= 2, bytes[0] == 0x3C, bytes[1] == 0x7E { index = 2 }
        func flush(_ digits: [UInt32], keep: Int) -> Bool {
            var value: UInt64 = 0
            for digit in digits { value = value * 85 + UInt64(digit) }
            guard value <= UInt64(UInt32.max) else { return false }
            let word = UInt32(value)
            let four = [UInt8(word >> 24), UInt8(word >> 16 & 0xFF), UInt8(word >> 8 & 0xFF), UInt8(word & 0xFF)]
            out.append(contentsOf: four.prefix(keep))
            return true
        }
        while index < bytes.count {
            let byte = bytes[index]
            index += 1
            if byte == 0x7E { break }
            if PDFParser.isWhite(byte) { continue }
            if byte == 0x7A, group.isEmpty {
                out.append(contentsOf: [0, 0, 0, 0])
            } else if byte >= 0x21, byte <= 0x75 {
                group.append(UInt32(byte - 0x21))
                if group.count == 5 {
                    guard flush(group, keep: 4) else { return .failure(.message("a group of five near byte \(index) is more than four bytes can hold")) }
                    group = []
                }
            } else {
                return .failure(.message("byte \(index - 1) is \(FieldText.hexNumber(UInt64(byte), size: 1)), which is not in ASCII85"))
            }
            if Int64(out.count) > limit { return .failure(.message("it is longer than \(FieldText.bytes(limit))")) }
        }
        if group.count == 1 { return .failure(.message("it ends with a lone character, which stands for no byte")) }
        if !group.isEmpty {
            let keep = group.count - 1
            while group.count < 5 { group.append(84) }
            guard flush(group, keep: keep) else { return .failure(.message("its last group is more than four bytes can hold")) }
        }
        return .success(out)
    }

    /// LZW as PDF and TIFF write it: codes of 9 to 12 bits, highest bit first, 256 to start again and 257 to end.
    static func lzw(_ bytes: [UInt8], earlyChange: Int64, limit: Int64) -> Result<[UInt8], Partial> {
        var out: [UInt8] = []
        // Each entry is (where its bytes start in `out`, how many): an entry's bytes are always already in the output.
        var table: [(start: Int, length: Int)] = []
        var width = 9
        var bitBuffer: UInt32 = 0
        var bitCount = 0
        var index = 0
        var previous: (start: Int, length: Int)?
        let early = earlyChange == 0 ? 0 : 1
        func reset() {
            table = []
            width = 9
            previous = nil
        }
        while true {
            while bitCount < width, index < bytes.count {
                bitBuffer = bitBuffer << 8 | UInt32(bytes[index])
                bitCount += 8
                index += 1
            }
            guard bitCount >= width else { return .success(out) }
            let code = Int(bitBuffer >> UInt32(bitCount - width)) & ((1 << width) - 1)
            bitCount -= width
            bitBuffer &= (1 << UInt32(bitCount)) - 1
            if code == 256 { reset(); continue }
            if code == 257 { return .success(out) }
            let entry: (start: Int, length: Int)
            let start = out.count
            if code < 256 {
                out.append(UInt8(code))
                entry = (start, 1)
            } else if code - 258 < table.count {
                let known = table[code - 258]
                for offset in 0..<known.length { out.append(out[known.start + offset]) }
                entry = (start, known.length)
            } else if code - 258 == table.count, let previous {
                for offset in 0..<previous.length { out.append(out[previous.start + offset]) }
                out.append(out[previous.start])
                entry = (start, previous.length + 1)
            } else {
                return .failure(Partial(failure: .message("code \(code) is not in the table yet"), made: out))
            }
            if let previous, table.count + 258 < 4096 {
                // The entry before, and the first byte of this one: the run in `out` from where the previous entry was copied.
                table.append((previous.start, previous.length + 1))
            }
            previous = entry
            if table.count + 258 + early >= (1 << width), width < 12 { width += 1 }
            if Int64(out.count) > limit { return .failure(Partial(failure: .message("it expands to more than \(FieldText.bytes(limit)), so only that much is shown"), made: Array(out.prefix(Int(limit))))) }
        }
    }

    static func runLength(_ bytes: [UInt8], limit: Int64) -> Result<[UInt8], Failure> {
        var out: [UInt8] = []
        var index = 0
        while index < bytes.count {
            let length = Int(bytes[index])
            index += 1
            if length == 128 { return .success(out) }
            if length < 128 {
                guard index + length + 1 <= bytes.count else { return .failure(.message("a run of \(length + 1) bytes runs past the end")) }
                out.append(contentsOf: bytes[index..<(index + length + 1)])
                index += length + 1
            } else {
                guard index < bytes.count else { return .failure(.message("a repeat has no byte to repeat")) }
                out.append(contentsOf: repeatElement(bytes[index], count: 257 - length))
                index += 1
            }
            if Int64(out.count) > limit { return .failure(.message("it expands to more than \(FieldText.bytes(limit))")) }
        }
        return .success(out)
    }

    // MARK: Predictors

    /// Undoes a predictor named in the parameters of a Flate or LZW filter: the PNG ones (10 to 15), each row
    /// with a byte saying how it was predicted, and TIFF's (2) for components of 8 bits.
    static func predict(_ bytes: [UInt8], parms: PDFValue?) -> Result<[UInt8], Failure> {
        let predictor = parms?["Predictor"]?.integerValue ?? 1
        guard predictor > 1 else { return .success(bytes) }
        let colors = parms?["Colors"]?.integerValue ?? 1
        let bits = parms?["BitsPerComponent"]?.integerValue ?? 8
        let columns = parms?["Columns"]?.integerValue ?? 1
        guard (1...32).contains(colors), [1, 2, 4, 8, 16].contains(bits), (1...1_000_000).contains(columns) else {
            return .failure(.message("its predictor's parameters (Colors \(colors), BitsPerComponent \(bits), Columns \(columns)) are not ones a writer uses"))
        }
        let rowBytes = Int((colors * bits * columns + 7) / 8)
        let pixelBytes = max(1, Int((colors * bits + 7) / 8))
        if predictor == 2 {
            guard bits == 8 else { return .failure(.message("the TIFF predictor is undone here only for 8-bit components")) }
            var out = bytes
            var row = 0
            while row < out.count {
                let end = min(row + rowBytes, out.count)
                if row + pixelBytes < end {
                    for index in (row + pixelBytes)..<end { out[index] = out[index] &+ out[index - pixelBytes] }
                }
                row += rowBytes
            }
            return .success(out)
        }
        guard (10...15).contains(predictor) else { return .failure(.message("predictor \(predictor) is not one PDF defines")) }
        var out: [UInt8] = []
        out.reserveCapacity(bytes.count)
        var above = [UInt8](repeating: 0, count: rowBytes)
        var index = 0
        var rowNumber = 0
        while index < bytes.count {
            let type = bytes[index]
            index += 1
            let available = min(rowBytes, bytes.count - index)
            var row = Array(bytes[index..<(index + available)])
            index += available
            switch type {
            case 0: break
            case 1: for i in pixelBytes..<max(pixelBytes, row.count) { row[i] = row[i] &+ row[i - pixelBytes] }
            case 2: for i in 0..<row.count { row[i] = row[i] &+ above[i] }
            case 3:
                for i in 0..<row.count {
                    let left = i >= pixelBytes ? Int(row[i - pixelBytes]) : 0
                    row[i] = row[i] &+ UInt8((left + Int(above[i])) / 2)
                }
            case 4:
                for i in 0..<row.count {
                    let a = i >= pixelBytes ? Int(row[i - pixelBytes]) : 0
                    let b = Int(above[i])
                    let c = i >= pixelBytes ? Int(above[i - pixelBytes]) : 0
                    let p = a + b - c
                    let pa = abs(p - a), pb = abs(p - b), pc = abs(p - c)
                    row[i] = row[i] &+ UInt8(pa <= pb && pa <= pc ? a : (pb <= pc ? b : c))
                }
            default:
                return .failure(.message("row \(rowNumber + 1) says it was predicted by method \(type), which PNG does not have"))
            }
            out.append(contentsOf: row)
            for i in 0..<row.count { above[i] = row[i] }
            rowNumber += 1
        }
        return .success(out)
    }
}
