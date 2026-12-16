import Foundation

/// Numeric, read-only OS listings. These commands never resolve names or
/// contact the endpoints they report.
enum LocalNetworkSnapshot: String, CaseIterable, Identifiable {
    case interfaces = "Interfaces"
    case routes = "Routes"
    case ipv4Neighbors = "IPv4 neighbors"
    case ipv6Neighbors = "IPv6 neighbors"
    case connections = "Connections by process"

    var id: Self { self }

    /// What Web Studio shows. The raw values stay as they were (A23): they are what
    /// earlier versions showed, and tests and announcements may still name them.
    var title: String {
        switch self {
        case .interfaces: return "Interfaces"
        case .routes: return "Routing Table"
        case .ipv4Neighbors: return NeighborTable.arp.title
        case .ipv6Neighbors: return NeighborTable.ndp.title
        case .connections: return "Sockets"
        }
    }

    /// The listing a Network page reads, if it reads one.
    init?(_ destination: NetworkDestination, neighbors: NeighborTable) {
        switch destination {
        case .interfaces: self = .interfaces
        case .routingTable: self = .routes
        case .neighbors: self = neighbors == .arp ? .ipv4Neighbors : .ipv6Neighbors
        case .sockets: self = .connections
        default: return nil
        }
    }

    var source: String {
        switch self {
        case .interfaces: return "ifconfig · Link and network layers"
        case .routes: return "netstat · Network layer"
        case .ipv4Neighbors: return "arp · Link to network layer"
        case .ipv6Neighbors: return "ndp · Link to network layer"
        case .connections: return "lsof · Transport layer"
        }
    }

    var note: String {
        switch self {
        case .interfaces: return "Addresses, interface flags, media and link status are shown where macOS reports them."
        case .routes: return "Destination, gateway, interface and expiry are shown where macOS reports them. Route age is unavailable."
        case .ipv4Neighbors: return "The local ARP cache includes incomplete entries. macOS may omit expiry."
        case .ipv6Neighbors: return "The local IPv6 neighbor cache includes expiry and neighbor state when available."
        case .connections: return "Process ownership is limited to sockets this account can inspect. Other processes may be hidden."
        }
    }

    struct Reading {
        let at: Date
        let output: String
        let problem: String?

        enum Status: String {
            case current = "Current snapshot"
            case stale = "Stale snapshot"
            case partial = "Partial snapshot"
            case denied = "Permission denied"
            case unavailable = "Snapshot unavailable"
        }

        func status(at now: Date, pathObservedAt: Date? = nil) -> Status {
            if let problem, output.isEmpty {
                let reason = problem.lowercased()
                if reason.contains("permission denied") || reason.contains("operation not permitted") {
                    return .denied
                }
                return .unavailable
            }
            if now.timeIntervalSince(at) >= 5 * 60 || pathObservedAt.map({ $0 > at }) == true {
                return .stale
            }
            return problem == nil ? .current : .partial
        }
    }

    func read() -> Reading {
        let command: (String, [String])
        switch self {
        case .interfaces: command = ("/sbin/ifconfig", ["-a"])
        case .routes: command = ("/usr/sbin/netstat", ["-rn"])
        case .ipv4Neighbors: command = ("/usr/sbin/arp", ["-an"])
        case .ipv6Neighbors: command = ("/usr/sbin/ndp", ["-an"])
        case .connections: command = ("/usr/sbin/lsof", ["-nP", "-i", "-FpcfPnT"])
        }

        guard let result = ProcessRunner.run(command.0, command.1, timeout: 5, environment: ["LC_ALL": "C"]) else {
            return Reading(at: Date(), output: "", problem: "The system tool could not be started.")
        }
        let at = Date()
        let warning = result.errorOutput.trimmingCharacters(in: .whitespacesAndNewlines)
        if result.timedOut {
            return Reading(at: at, output: "", problem: "The system tool timed out. Refresh to try again.")
        }
        // lsof uses status 1 when the selection has no matches.
        let noMatches = self == .connections && result.status == 1 && result.output.isEmpty && warning.isEmpty
        guard result.status == 0 || noMatches else {
            return Reading(at: at, output: "", problem: warning.isEmpty ? "Snapshot unavailable (exit \(result.status))." : String(warning.prefix(1000)))
        }
        let limited = result.output.utf8.count >= ProcessRunner.maxBytes
        let output = self == .connections ? Self.groupSockets(result.output) : result.output
        let problem = limited ? "Snapshot reached the output limit." : (warning.isEmpty ? nil : String(warning.prefix(1000)))
        return Reading(at: at, output: output.trimmingCharacters(in: .whitespacesAndNewlines), problem: problem)
    }

    /// lsof's field format keeps PID and command records separate from socket
    /// fields. There can be several endpoints (or protocols) for each process.
    static func groupSockets(_ fields: String) -> String {
        var lines: [String] = []
        var heading: Int?
        var transport = ""
        for line in fields.split(separator: "\n") {
            let value = String(line.dropFirst())
            switch line.first {
            case "p":
                heading = lines.count
                lines.append("PID \(value)")
                transport = ""
            case "c":
                if let heading { lines[heading] += " · \(value)" }
            case "f":
                transport = ""
            case "P":
                transport = value
            case "n":
                let endpoint = transport.isEmpty ? value : "\(transport) \(value)"
                lines.append("  " + endpoint)
            case "T":
                if value.hasPrefix("ST="), let last = lines.indices.last, lines[last].hasPrefix("  ") {
                    lines[last] += " (\(value.dropFirst(3)))"
                }
            default:
                break
            }
        }
        return lines.joined(separator: "\n")
    }
}
