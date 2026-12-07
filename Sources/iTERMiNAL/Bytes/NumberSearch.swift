import Foundation

/// A number to look for in a file: a value, or a range of them, stored as one of the usual integer or
/// floating-point types in either byte order.
struct NumberQuery: Equatable {
    enum Kind: String, CaseIterable {
        case int8, uint8, int16, uint16, int32, uint32, int64, uint64, float32, float64

        var width: Int {
            switch self {
            case .int8, .uint8: return 1
            case .int16, .uint16: return 2
            case .int32, .uint32, .float32: return 4
            case .int64, .uint64, .float64: return 8
            }
        }

        var title: String {
            switch self {
            case .int8: return "Int8"
            case .uint8: return "UInt8"
            case .int16: return "Int16"
            case .uint16: return "UInt16"
            case .int32: return "Int32"
            case .uint32: return "UInt32"
            case .int64: return "Int64"
            case .uint64: return "UInt64"
            case .float32: return "Float32"
            case .float64: return "Float64"
            }
        }

        var isSigned: Bool { [.int8, .int16, .int32, .int64].contains(self) }
        var isFloat: Bool { self == .float32 || self == .float64 }
    }

    enum Failure: Error, Equatable {
        case empty
        case notANumber(String)
        case outOfRange(String)
        case backwards
    }

    /// The values matched, in the type's own terms.
    enum Bounds: Equatable {
        case signed(ClosedRange<Int64>)
        case unsigned(ClosedRange<UInt64>)
        /// Bit patterns: a typed decimal is matched exactly as the type stores it.
        case exactFloat32(UInt32)
        case exactFloat64(UInt64)
        case float(ClosedRange<Double>)
    }

    let kind: Kind
    let bigEndian: Bool
    /// Only at offsets that are a multiple of the width.
    let aligned: Bool
    let bounds: Bounds

    var width: Int { kind.width }

    /// "100", "-5", "0x1F", "3.14", or a range: "100..200", "100...200", "-1 to 1".
    static func parse(_ text: String, kind: Kind, bigEndian: Bool, aligned: Bool) -> Result<NumberQuery, Failure> {
        let trimmed = text.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty else { return .failure(.empty) }
        var parts: [String] = [trimmed]
        for separator in ["...", "..", " to "] {
            if let range = trimmed.range(of: separator) {
                parts = [String(trimmed[..<range.lowerBound]), String(trimmed[range.upperBound...])]
                    .map { $0.trimmingCharacters(in: .whitespaces) }
                break
            }
        }
        if parts.contains(where: { $0.isEmpty }) { return .failure(.notANumber(trimmed)) }

        func query(_ bounds: Bounds) -> Result<NumberQuery, Failure> {
            .success(NumberQuery(kind: kind, bigEndian: bigEndian, aligned: aligned, bounds: bounds))
        }
        if kind.isFloat {
            var values: [Double] = []
            for part in parts {
                guard let value = parseFloat(part) else { return .failure(.notANumber(part)) }
                values.append(value)
            }
            if values.count == 1 {
                let value = values[0]
                if kind == .float32 {
                    let single = Float(value)
                    if single.isInfinite && !value.isInfinite { return .failure(.outOfRange(parts[0])) }
                    return query(.exactFloat32(single.bitPattern))
                }
                return query(.exactFloat64(value.bitPattern))
            }
            guard values[0] <= values[1] else { return .failure(.backwards) }
            return query(.float(values[0]...values[1]))
        }
        if kind.isSigned {
            let bits = kind.width * 8
            let lowest = bits == 64 ? Int64.min : -(Int64(1) << (bits - 1))
            let highest = bits == 64 ? Int64.max : (Int64(1) << (bits - 1)) - 1
            var values: [Int64] = []
            for part in parts {
                guard let value = parseSigned(part) else {
                    return .failure(parseUnsigned(part) == nil && !isInteger(part) ? .notANumber(part) : .outOfRange(part))
                }
                guard value >= lowest, value <= highest else { return .failure(.outOfRange(part)) }
                values.append(value)
            }
            let range = values.count == 1 ? values[0]...values[0] : nil
            if let range { return query(.signed(range)) }
            guard values[0] <= values[1] else { return .failure(.backwards) }
            return query(.signed(values[0]...values[1]))
        }
        let bits = kind.width * 8
        let highest = bits == 64 ? UInt64.max : (UInt64(1) << bits) - 1
        var values: [UInt64] = []
        for part in parts {
            guard let value = parseUnsigned(part) else {
                return .failure(isInteger(part) ? .outOfRange(part) : .notANumber(part))
            }
            guard value <= highest else { return .failure(.outOfRange(part)) }
            values.append(value)
        }
        if values.count == 1 { return query(.unsigned(values[0]...values[0])) }
        guard values[0] <= values[1] else { return .failure(.backwards) }
        return query(.unsigned(values[0]...values[1]))
    }

    static func message(_ failure: Failure, kind: Kind) -> String {
        switch failure {
        case .empty: return "Type a number, or a range such as 100..200."
        case .notANumber(let text): return "\"\(text)\" is not a number."
        case .outOfRange(let text): return "\(text) does not fit in a \(kind.title)."
        case .backwards: return "The range is the wrong way round: write the smaller number first."
        }
    }

    private static func isInteger(_ text: String) -> Bool {
        var body = Substring(text)
        if body.hasPrefix("-") || body.hasPrefix("+") { body = body.dropFirst() }
        if body.lowercased().hasPrefix("0x") { return body.count > 2 && body.dropFirst(2).allSatisfy(\.isHexDigit) }
        return !body.isEmpty && body.allSatisfy(\.isNumber)
    }

    private static func parseUnsigned(_ text: String) -> UInt64? {
        var body = text.replacingOccurrences(of: "_", with: "")
        if body.hasPrefix("+") { body.removeFirst() }
        if body.lowercased().hasPrefix("0x") { return UInt64(body.dropFirst(2), radix: 16) }
        return UInt64(body)
    }

    private static func parseSigned(_ text: String) -> Int64? {
        let body = text.replacingOccurrences(of: "_", with: "")
        if body.hasPrefix("-") {
            guard let magnitude = parseUnsigned(String(body.dropFirst())) else { return nil }
            if magnitude == UInt64(Int64.max) + 1 { return Int64.min }
            guard magnitude <= UInt64(Int64.max) else { return nil }
            return -Int64(magnitude)
        }
        guard let value = parseUnsigned(body), value <= UInt64(Int64.max) else { return nil }
        return Int64(value)
    }

    private static func parseFloat(_ text: String) -> Double? {
        switch text.lowercased() {
        case "inf", "+inf", "infinity": return .infinity
        case "-inf", "-infinity": return -.infinity
        default: break
        }
        if let integer = parseSigned(text) { return Double(integer) }
        return Double(text.replacingOccurrences(of: "_", with: ""))
    }

    /// Whether the `width` bytes at `index` of `data` hold a value this matches.
    func matches(_ data: UnsafeBufferPointer<UInt8>, at index: Int) -> Bool {
        var raw: UInt64 = 0
        if bigEndian {
            for i in 0..<width { raw = raw << 8 | UInt64(data[index + i]) }
        } else {
            for i in stride(from: width - 1, through: 0, by: -1) { raw = raw << 8 | UInt64(data[index + i]) }
        }
        switch bounds {
        case .unsigned(let range):
            return range.contains(raw)
        case .signed(let range):
            let shift = UInt64(64 - width * 8)
            let value = Int64(bitPattern: raw << shift) >> Int64(shift)
            return range.contains(value)
        case .exactFloat32(let pattern):
            let value = Float(bitPattern: UInt32(truncatingIfNeeded: raw))
            // 0 and -0 are the same number.
            return UInt32(truncatingIfNeeded: raw) == pattern || (value == 0 && Float(bitPattern: pattern) == 0)
        case .exactFloat64(let pattern):
            return raw == pattern || (Double(bitPattern: raw) == 0 && Double(bitPattern: pattern) == 0)
        case .float(let range):
            let value = kind == .float32 ? Double(Float(bitPattern: UInt32(truncatingIfNeeded: raw))) : Double(bitPattern: raw)
            return range.contains(value)
        }
    }

    /// What the bytes at a match say, written as this type.
    func describe(_ bytes: [UInt8]) -> String? {
        guard bytes.count >= width else { return nil }
        var raw: UInt64 = 0
        let ordered = bigEndian ? Array(bytes.prefix(width)) : Array(bytes.prefix(width).reversed())
        for byte in ordered { raw = raw << 8 | UInt64(byte) }
        switch kind {
        case .float32: return "\(Float(bitPattern: UInt32(truncatingIfNeeded: raw)))"
        case .float64: return "\(Double(bitPattern: raw))"
        default:
            if kind.isSigned {
                let shift = UInt64(64 - width * 8)
                return "\(Int64(bitPattern: raw << shift) >> Int64(shift))"
            }
            return "\(raw)"
        }
    }
}

/// Looks for a number the way `ByteSearcher` looks for bytes: from a place, either way, and round again.
enum NumberSearcher {
    static func find(_ query: NumberQuery, in source: ByteSource, startingAt start: Int64, direction: SearchDirection, wraps: Bool = true,
                     chunk: Int = ByteSearcher.defaultChunk, isCancelled: () -> Bool = { false }, progress: ((Double) -> Void)? = nil) -> SearchOutcome {
        let width = Int64(query.width)
        let total = source.count
        guard total >= width else { return .notFound }
        let lastStart = total - width
        let size = Int64(max(chunk, 1))
        var scanned: Int64 = 0
        let budget = Double(lastStart + 1)

        func allowed(_ offset: Int64) -> Bool { !query.aligned || offset % width == 0 }

        func scan(_ lo: Int64, _ hi: Int64) -> SearchOutcome? {
            guard lo <= hi else { return nil }
            switch direction {
            case .forward:
                var blockLow = lo
                while blockLow <= hi {
                    if isCancelled() { return .cancelled }
                    let blockHigh = min(blockLow + size - 1, hi)
                    let data = source.read(blockLow..<(blockHigh + width))
                    let usable = min(Int64(data.count) - width, blockHigh - blockLow)
                    if usable >= 0 {
                        let hit: Int64? = data.withUnsafeBufferPointer { bytes in
                            for index in 0...Int(usable) where allowed(blockLow + Int64(index)) && query.matches(bytes, at: index) {
                                return blockLow + Int64(index)
                            }
                            return nil
                        }
                        if let hit { return .found(hit..<(hit + width)) }
                    }
                    scanned += blockHigh - blockLow + 1
                    progress?(min(1, Double(scanned) / budget))
                    blockLow = blockHigh + 1
                }
            case .backward:
                var blockHigh = hi
                while blockHigh >= lo {
                    if isCancelled() { return .cancelled }
                    let blockLow = max(blockHigh - size + 1, lo)
                    let data = source.read(blockLow..<(blockHigh + width))
                    let usable = min(Int64(data.count) - width, blockHigh - blockLow)
                    if usable >= 0 {
                        let hit: Int64? = data.withUnsafeBufferPointer { bytes in
                            for index in stride(from: Int(usable), through: 0, by: -1) where allowed(blockLow + Int64(index)) && query.matches(bytes, at: index) {
                                return blockLow + Int64(index)
                            }
                            return nil
                        }
                        if let hit { return .found(hit..<(hit + width)) }
                    }
                    scanned += blockHigh - blockLow + 1
                    progress?(min(1, Double(scanned) / budget))
                    blockHigh = blockLow - 1
                }
            }
            return nil
        }

        switch direction {
        case .forward:
            let from = min(max(start, 0), total)
            if let result = scan(from, lastStart) { return result }
            if wraps, let result = scan(0, min(from - 1, lastStart)) { return result }
        case .backward:
            let from = min(start, lastStart)
            if let result = scan(0, from) { return result }
            if wraps, let result = scan(max(start + 1, 0), lastStart) { return result }
        }
        return .notFound
    }
}
