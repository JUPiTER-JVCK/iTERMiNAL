import Foundation

/// Two deliberately retained previews. They never reach request history or an executor.
struct HTTPResponseComparison {
    enum Side: String, CaseIterable {
        case left = "Left"
        case right = "Right"
    }

    struct Snapshot {
        static let bodyLimit = 64 * 1024
        static let headerLimit = 256

        let status: Int
        let at: Date
        let bodySize: Int
        let preview: Data
        let headers: [HTTPHeaderField]
        let headersIncomplete: Bool

        init(_ response: HTTPResponseSummary) {
            status = response.statusCode
            at = response.startedAt
            bodySize = response.body.count
            preview = response.body.withUnsafeBytes { bytes in
                guard let start = bytes.baseAddress, !bytes.isEmpty else { return Data() }
                return Data(bytes: start, count: min(bytes.count, Self.bodyLimit))
            }
            let available = response.headers.prefix(Self.headerLimit)
            headersIncomplete = response.headers.count > available.count ||
                available.contains { $0.name.utf8.count > 256 || $0.value.utf8.count > 4096 }
            headers = available.map {
                HTTPHeaderField(name: Self.bounded($0.name, to: 256), value: Self.bounded($0.value, to: 4096))
            }
        }

        var bodyTruncated: Bool { preview.count < bodySize }

        var bodyText: String? {
            // A preview may end in the middle of a UTF-8 scalar.
            let maxCut = bodyTruncated ? min(3, preview.count) : 0
            for cut in 0...maxCut {
                guard let text = String(data: preview.dropLast(cut), encoding: .utf8) else { continue }
                let binary = text.unicodeScalars.contains {
                    $0.value < 32 && ![UInt32(9), 10, 13].contains($0.value)
                }
                return binary ? nil : text
            }
            return nil
        }

        private static func bounded(_ text: String, to bytes: Int) -> String {
            let prefix = text.utf8.prefix(bytes)
            let value = String(decoding: prefix, as: UTF8.self)
            return prefix.count < text.utf8.count ? value + "…" : value
        }
    }

    struct Header: Identifiable {
        let id: String
        let left: [String]
        let right: [String]
        var differs: Bool { left != right }
    }

    private(set) var left: Snapshot?
    private(set) var right: Snapshot?

    mutating func set(_ response: HTTPResponseSummary?, at side: Side) {
        let snapshot = response.map(Snapshot.init)
        switch side {
        case .left: left = snapshot
        case .right: right = snapshot
        }
    }

    var headers: [Header] {
        let a = Dictionary(grouping: left?.headers ?? [], by: { $0.name.lowercased() })
        let b = Dictionary(grouping: right?.headers ?? [], by: { $0.name.lowercased() })
        return Set(a.keys).union(b.keys).sorted().map {
            Header(id: $0, left: a[$0]?.map(\.value) ?? [], right: b[$0]?.map(\.value) ?? [])
        }
    }

    var bodySummary: String {
        guard let left, let right else { return "Choose both responses to compare their bodies." }
        if left.bodySize != right.bodySize || left.preview != right.preview { return "Bodies differ." }
        return left.bodyTruncated || right.bodyTruncated
            ? "Retained previews match. The remaining bytes are unavailable."
            : "Bodies match byte for byte."
    }
}
