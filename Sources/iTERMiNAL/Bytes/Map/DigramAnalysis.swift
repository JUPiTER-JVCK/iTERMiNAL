import Foundation

/// How often each byte is followed by each other byte: the picture Veles called a digram. Text is a block
/// in the middle, machine code a scatter along the lines of common opcodes, compressed or encrypted data an
/// even grey square, and an image's smooth gradients a bright diagonal.
struct DigramCounts: Equatable {
    /// 256 × 256: the count for byte `a` followed by byte `b` is at `a * 256 + b`.
    var counts: [UInt32]
    /// How many pairs were counted.
    var pairs: UInt64
    /// Whether the file was too big to read whole, and was read in samples.
    var sampled: Bool

    func count(first: UInt8, second: UInt8) -> UInt32 { counts[Int(first) << 8 | Int(second)] }
}

enum DigramAnalyzer {
    /// A file up to this size is read whole; a bigger one in `samples` runs of `sampleSize`, spread evenly.
    static let wholeLimit: Int64 = 1 << 30
    static let sampleSize: Int64 = 64 * 1024
    static let samples: Int64 = 16_384

    /// The counts for `source`, or nil when it has fewer than two bytes or `isCancelled` said to stop.
    static func count(_ source: ByteSource, isCancelled: () -> Bool = { false }, progress: (Double) -> Void = { _ in }) -> DigramCounts? {
        let total = source.count
        guard total >= 2 else { return nil }
        var counts = [UInt32](repeating: 0, count: 65_536)
        var pairs: UInt64 = 0
        let sampled = total > wholeLimit
        // The runs to read: the whole file a megabyte at a time, or the samples.
        var runs: [Range<Int64>] = []
        if sampled {
            let stride = total / samples
            for index in 0..<samples {
                let start = index * stride
                runs.append(start..<min(total, start + sampleSize))
            }
        } else {
            var at: Int64 = 0
            while at < total {
                // One byte over, so the pair across the join is counted.
                runs.append(at..<min(total, at + (1 << 20) + 1))
                at += 1 << 20
            }
        }
        for (index, run) in runs.enumerated() {
            if index % 16 == 0, isCancelled() { return nil }
            let bytes = source.read(run)
            guard bytes.count >= 2 else { continue }
            bytes.withUnsafeBufferPointer { data in
                var previous = Int(data[0])
                counts.withUnsafeMutableBufferPointer { table in
                    for i in 1..<data.count {
                        let current = Int(data[i])
                        table[previous << 8 | current] &+= 1
                        previous = current
                    }
                }
            }
            pairs += UInt64(bytes.count - 1)
            progress(Double(index + 1) / Double(runs.count))
        }
        guard pairs > 0 else { return nil }
        return DigramCounts(counts: counts, pairs: pairs, sampled: sampled)
    }

    /// The picture: 256 × 256 RGBA pixels, the first byte down and the second across, each pair as bright as
    /// the logarithm of its count against the commonest's, so that rare pairs show at all.
    static func pixels(_ digram: DigramCounts) -> [UInt8] {
        var out = [UInt8](repeating: 0, count: 65_536 * 4)
        let most = digram.counts.max() ?? 0
        let scale = most > 0 ? log(Double(most) + 1) : 1
        for index in 0..<65_536 {
            let count = digram.counts[index]
            let level = count == 0 ? 0 : 0.18 + 0.82 * log(Double(count) + 1) / scale
            let (r, g, b) = ramp(level)
            out[index * 4] = r
            out[index * 4 + 1] = g
            out[index * 4 + 2] = b
            out[index * 4 + 3] = 255
        }
        return out
    }

    /// Black for none, through blue and green to yellow-white for the commonest.
    static func ramp(_ level: Double) -> (UInt8, UInt8, UInt8) {
        guard level > 0 else { return (0, 0, 0) }
        let t = min(max(level, 0), 1)
        let r = t < 0.5 ? 0.1 + t * 0.4 : 0.3 + (t - 0.5) * 1.4
        let g = t < 0.5 ? 0.15 + t * 1.2 : 0.75 + (t - 0.5) * 0.5
        let b = t < 0.5 ? 0.5 + t * 0.6 : 0.8 - (t - 0.5) * 0.8
        func byte(_ x: Double) -> UInt8 { UInt8(min(max(x, 0), 1) * 255) }
        return (byte(r), byte(g), byte(b))
    }

    /// "0x41 'A' then 0x42 'B': 1,234 times (0.5%)", for the pair under the pointer.
    static func describe(first: UInt8, second: UInt8, in digram: DigramCounts) -> String {
        func name(_ byte: UInt8) -> String {
            let hex = "0x" + String(format: "%02X", byte)
            return (0x21...0x7E).contains(byte) ? "\(hex) '\(Character(UnicodeScalar(byte)))'" : hex
        }
        let count = digram.count(first: first, second: second)
        let share = digram.pairs > 0 ? Double(count) / Double(digram.pairs) * 100 : 0
        let times = count == 1 ? "once" : "\(Int(count).formatted()) times"
        return "\(name(first)) then \(name(second)): \(count == 0 ? "never" : times)" + (count > 0 ? String(format: " (%.3g%%)", share) : "")
    }
}
