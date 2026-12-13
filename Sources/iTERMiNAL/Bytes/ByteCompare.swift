import Foundation

/// Where two files differ, byte for byte at the same offsets.
struct ByteComparison: Equatable {
    /// The runs of offsets at which the bytes differ, in order, none touching the next.
    var runs: [Range<Int64>] = []
    /// How many bytes differ, of those both files have.
    var differing: Int64 = 0
    let lengthA: Int64
    let lengthB: Int64
    /// Bytes compared: as many as the shorter file has, unless the comparison was stopped.
    var compared: Int64 = 0
    /// Set when more runs differ than are listed; `differing` still counts them all.
    var runsCapped = false
    var stoppedEarly: String?

    /// The bytes only the longer file has.
    var extra: Range<Int64>? {
        let shorter = min(lengthA, lengthB)
        let longer = max(lengthA, lengthB)
        return longer > shorter ? shorter..<longer : nil
    }

    var isIdentical: Bool { stoppedEarly == nil && differing == 0 && lengthA == lengthB }

    /// Every place to go to in turn: the runs, then what only the longer file has.
    var stops: [Range<Int64>] { runs + (extra.map { [$0] } ?? []) }

    /// The first stop that starts after `offset`, round to the first if there is none.
    func next(after offset: Int64) -> Range<Int64>? {
        let all = stops
        guard !all.isEmpty else { return nil }
        var low = 0
        var high = all.count
        while low < high {
            let middle = (low + high) / 2
            if all[middle].lowerBound <= offset { low = middle + 1 } else { high = middle }
        }
        return low < all.count ? all[low] : all[0]
    }

    /// The last stop that starts before `offset`, round to the last if there is none.
    func previous(before offset: Int64) -> Range<Int64>? {
        let all = stops
        guard !all.isEmpty else { return nil }
        var low = 0
        var high = all.count
        while low < high {
            let middle = (low + high) / 2
            if all[middle].lowerBound < offset { low = middle + 1 } else { high = middle }
        }
        return low > 0 ? all[low - 1] : all[all.count - 1]
    }

    /// The runs that touch `window`, for drawing: the stops are in order, so they are found by halving.
    func stops(in window: Range<Int64>) -> [Range<Int64>] {
        let all = stops
        var low = 0
        var high = all.count
        while low < high {
            let middle = (low + high) / 2
            if all[middle].upperBound <= window.lowerBound { low = middle + 1 } else { high = middle }
        }
        var out: [Range<Int64>] = []
        var index = low
        while index < all.count, all[index].lowerBound < window.upperBound {
            out.append(all[index])
            index += 1
        }
        return out
    }
}

enum ByteComparer {
    static let pieceSize: Int64 = 1 << 20
    static let maxRuns = 100_000

    /// Compares `a` and `b` a megabyte at a time. A run of differences that crosses the join of two pieces is one run.
    static func compare(_ a: ByteSource, _ b: ByteSource, maxRuns: Int = maxRuns, isCancelled: () -> Bool = { false },
                        progress: (Double) -> Void = { _ in }) -> ByteComparison {
        var result = ByteComparison(lengthA: a.count, lengthB: b.count)
        let shared = min(a.count, b.count)
        var openRun: Int64?
        var at: Int64 = 0
        func close(at end: Int64) {
            guard let start = openRun else { return }
            openRun = nil
            if result.runs.count < maxRuns {
                result.runs.append(start..<end)
            } else {
                result.runsCapped = true
            }
        }
        while at < shared {
            if isCancelled() {
                result.stoppedEarly = "Stopped at \(FieldText.bytes(at)) of \(FieldText.bytes(shared))."
                break
            }
            let range = at..<min(shared, at + pieceSize)
            let left = a.read(range)
            let right = b.read(range)
            let count = min(left.count, right.count)
            if count == 0 {
                result.stoppedEarly = "The files could not be read past \(FieldText.bytes(at))."
                break
            }
            left.withUnsafeBufferPointer { l in
                right.withUnsafeBufferPointer { r in
                    for index in 0..<count {
                        if l[index] != r[index] {
                            result.differing += 1
                            if openRun == nil { openRun = at + Int64(index) }
                        } else if openRun != nil {
                            close(at: at + Int64(index))
                        }
                    }
                }
            }
            at += Int64(count)
            result.compared = at
            progress(Double(at) / Double(max(shared, 1)))
        }
        close(at: at)
        return result
    }
}
