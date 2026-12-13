import Foundation

struct EvidenceTimeline {
    struct Event: Identifiable {
        struct ID: Hashable {
            let source: URL
            let line: Int
        }

        enum Time {
            case utc(Date)
            case missingZone
            case invalid
            case missing

            var instant: Date? {
                if case .utc(let date) = self { return date }
                return nil
            }
        }

        let id: ID
        let original: String
        let isBase64: Bool
        let time: Time
    }

    static let maxFiles = 8
    static let maxBytesPerFile: Int64 = 2 << 20
    static let maxLinesPerFile = 20_000
    let events: [Event]
    let notes: [String]

    static func read(_ urls: [URL], cancelled: () -> Bool = { false }) throws -> EvidenceTimeline {
        let seconds = ISO8601DateFormatter()
        let calendar = Calendar(identifier: .gregorian)
        let prefix = try NSRegularExpression(pattern:
            #"^(?:\[)?(\d{4}-\d{2}-\d{2}[T ]\d{2}:\d{2}:\d{2})(\.\d+)?(Z|[+-]\d{2}:?\d{2})?(?=\s|\]|$)"#)
        let dateLike = try NSRegularExpression(pattern: #"^(?:\[)?\d{4}-\d{2}-\d{2}[T ]"#)

        func timestamp(_ line: String) -> Event.Time {
            let text = line as NSString
            let range = NSRange(location: 0, length: text.length)
            guard let match = prefix.firstMatch(in: line, range: range) else {
                return dateLike.firstMatch(in: line, range: range) == nil ? .missing : .invalid
            }
            let zoneRange = match.range(at: 3)
            guard zoneRange.location != NSNotFound else { return .missingZone }
            let date = text.substring(with: match.range(at: 1)).replacingOccurrences(of: " ", with: "T")
            let fields = date.split(whereSeparator: { "-T:".contains($0) }).compactMap { Int($0) }
            guard fields.count == 6, fields[0] > 0, (1...12).contains(fields[1]), fields[2] > 0,
                  fields[3] < 24, fields[4] < 60, fields[5] < 60,
                  let month = calendar.date(from: DateComponents(year: fields[0], month: fields[1], day: 1)),
                  let days = calendar.range(of: .day, in: .month, for: month), days.contains(fields[2])
            else { return .invalid }
            let fractionRange = match.range(at: 2)
            let fraction = fractionRange.location == NSNotFound ? "" : text.substring(with: fractionRange)
            var zone = text.substring(with: zoneRange)
            if zone.count == 5 { zone.insert(":", at: zone.index(zone.startIndex, offsetBy: 3)) }
            guard zone != "-00:00" else { return .missingZone }
            if zone != "Z" {
                guard let hours = Int(zone.dropFirst().prefix(2)), hours < 24,
                      let minutes = Int(zone.suffix(2)), minutes < 60 else { return .invalid }
            }
            guard let utc = seconds.date(from: date + zone) else { return .invalid }
            let subsecond = fraction.isEmpty ? 0 : Double("0" + String(fraction.prefix(10))) ?? 0
            return .utc(utc.addingTimeInterval(subsecond))
        }

        var events: [Event] = []
        var notes: [String] = []
        var seen: Set<URL> = []
        let files = urls.filter { seen.insert($0).inserted }
        if files.count > maxFiles { notes.append("Read the first \(maxFiles) selected files.") }
        for url in files.prefix(maxFiles) {
            if cancelled() { throw CancellationError() }
            do {
                if !EvidencePackage.isPackage(url), EvidencePackage.containingPackage(url) != nil {
                    notes.append("\(url.path) could not be read as a log. Select a verified evidence folder or an ordinary log.")
                    continue
                }
                let source: FileByteSource
                if EvidencePackage.isPackage(url) {
                    let (_, identity) = try EvidencePackage.verify(url, cancelled: cancelled)
                    source = try EvidencePackage.source(at: EvidencePackage.payload(in: url), noFollow: true)
                    guard source.identity == identity else { throw EvidencePackage.Failure.changedSource }
                } else {
                    source = try EvidencePackage.source(at: url)
                }
                let limit = min(source.count, maxBytesPerFile)
                var bytes = source.read(0..<limit)
                guard bytes.count == Int(limit), source.staleness() == .unchanged else {
                    throw EvidencePackage.Failure.incompleteRead
                }
                if limit < source.count {
                    notes.append("\(url.path) was sampled. Only complete lines in the first 2 MiB are shown.")
                    if let last = bytes.lastIndex(of: 0x0A) { bytes = Array(bytes[...last]) }
                    else { bytes = [] }
                }
                if bytes.isEmpty { continue }
                // LF delimits lines. CR in CRLF is a separator, while original line content is kept.
                let sourceEndsInLF = bytes.last == 0x0A
                var lines = bytes.split(separator: 0x0A, maxSplits: maxLinesPerFile + 1, omittingEmptySubsequences: false)
                if lines.last?.isEmpty == true { lines.removeLast() }
                if lines.count > maxLinesPerFile {
                    notes.append("\(url.path) reached the \(maxLinesPerFile.formatted())-line limit.")
                }
                var fileEvents: [Event] = []
                var invalidUTF8 = 0
                for (index, bytes) in lines.prefix(maxLinesPerFile).enumerated() {
                    if cancelled() { throw CancellationError() }
                    let delimited = index < lines.count - 1 || sourceEndsInLF
                    let content = delimited && bytes.last == 0x0D ? bytes.dropLast() : bytes
                    let id = Event.ID(source: url, line: index + 1)
                    if let line = String(bytes: content, encoding: .utf8) {
                        fileEvents.append(Event(id: id, original: line, isBase64: false, time: timestamp(line)))
                    } else {
                        invalidUTF8 += 1
                        fileEvents.append(Event(id: id, original: Data(content).base64EncodedString(),
                                                isBase64: true, time: .invalid))
                    }
                }
                if invalidUTF8 > 0 { notes.append("\(url.path) displays \(invalidUTF8) non-UTF-8 lines as Base64.") }
                events.append(contentsOf: fileEvents)
            } catch is CancellationError {
                throw CancellationError()
            } catch {
                notes.append("\(url.path) could not be read. \(error.localizedDescription)")
            }
        }
        // Stable ties and unresolved timestamps follow input order, then line order.
        let ordered = events.enumerated().sorted { left, right in
            switch (left.element.time.instant, right.element.time.instant) {
            case let (a?, b?) where a != b: return a < b
            case (_?, nil): return true
            case (nil, _?): return false
            default: return left.offset < right.offset
            }
        }.map(\.element)
        return EvidenceTimeline(events: ordered, notes: notes)
    }
}
