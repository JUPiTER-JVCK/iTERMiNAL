import Foundation

/// A set comparison ignores answer order and duplicate records. Only DNS names
/// are case-folded; record data such as TXT and service parameters keep case.
struct DNSInspectorSnapshot {
    let name: String
    let at: Date
    let answers: Set<String>
    let complete: Bool

    init(name: String, groups: [(type: DNSRecord.RecordType, records: [DNSRecord])], at: Date, complete: Bool) {
        self.name = Self.canonicalName(name)
        self.at = at
        self.complete = complete
        self.answers = Set(groups.flatMap { group in
            group.records.map { "\(group.type.name) \(Self.normalized($0).text)" }
        })
    }

    private static func canonicalName(_ name: String) -> String {
        let lower = name.lowercased()
        return lower.count > 1 && lower.hasSuffix(".") ? String(lower.dropLast()) : lower
    }

    private static func normalized(_ record: DNSRecord) -> DNSRecord {
        switch record {
        case .name(let name):
            return .name(canonicalName(name))
        case .mx(let preference, let host):
            return .mx(preference: preference, host: canonicalName(host))
        case .soa(let primary, let mailbox, let serial, let refresh, let retry, let expire, let minimum):
            return .soa(primary: canonicalName(primary), mailbox: canonicalName(mailbox),
                        serial: serial, refresh: refresh, retry: retry, expire: expire, minimum: minimum)
        case .srv(let priority, let weight, let port, let target):
            return .srv(priority: priority, weight: weight, port: port, target: canonicalName(target))
        case .service(let priority, let target, let parameters):
            return .service(priority: priority, target: canonicalName(target), parameters: parameters)
        default:
            return record
        }
    }
}
