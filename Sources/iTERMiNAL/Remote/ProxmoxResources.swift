import Combine
import Foundation

struct ProxmoxResources {
    let nodes: [ProxmoxNode]
    var guests: [ProxmoxGuest]
    let missingLists: [String]

    static func load(
        nodes getNodes: () async throws -> [ProxmoxNode],
        guests getGuests: (String, ProxmoxGuestKind) async throws -> [ProxmoxGuest]
    ) async throws -> ProxmoxResources {
        let nodes = try await getNodes()
        var guests: [ProxmoxGuest] = []
        var missing: [String] = []
        var succeeded = 0
        var lastFailure: Error?
        var firstDenied: Error?
        for node in nodes {
            for kind in [ProxmoxGuestKind.qemu, .lxc] {
                try Task.checkCancellation()
                do {
                    guests.append(contentsOf: try await getGuests(node.node, kind))
                    succeeded += 1
                } catch {
                    try Task.checkCancellation()
                    lastFailure = error
                    if isDenied(error), firstDenied == nil { firstDenied = error }
                    missing.append("\(node.node) \(kind.label)\(isDenied(error) ? " (denied)" : "")")
                }
            }
        }
        if succeeded == 0, let failure = firstDenied ?? lastFailure { throw failure }
        return ProxmoxResources(nodes: nodes.sorted { $0.node < $1.node },
                                guests: guests.sorted { ($0.node, $0.kind.rawValue, $0.vmid) < ($1.node, $1.kind.rawValue, $1.vmid) },
                                missingLists: missing)
    }

    static func isDenied(_ error: Error) -> Bool {
        guard case .http(let code, _) = error as? ProxmoxError else { return false }
        return code == 401 || code == 403
    }
}

/// The settings browser and inspector share successful discoveries in memory.
/// Merely reading a snapshot or changing an inspector tab performs no requests.
@MainActor
final class ProxmoxInventory: ObservableObject {
    static let shared = ProxmoxInventory()

    struct Snapshot {
        let resources: ProxmoxResources
        let at: Date

        func isStale(now: Date = Date()) -> Bool { now.timeIntervalSince(at) >= 5 * 60 }
    }

    enum Failure {
        case denied
        case trust
        case other(String)

        var label: String {
            switch self {
            case .denied: return "Access denied. Check the Proxmox API token and its read permissions."
            case .trust: return "Certificate refused. Verify the host or pin its certificate in Connections settings."
            case .other(let description): return description
            }
        }
    }

    private struct Endpoint: Hashable {
        let id: UUID
        let address: URL?
        let token: String
        let fingerprint: String?

        init(_ host: ProxmoxHost) {
            id = host.id
            address = host.baseURL
            token = host.tokenID
            fingerprint = host.pinnedFingerprint
        }
    }

    @Published private var snapshots: [Endpoint: Snapshot] = [:]
    @Published private var failures: [Endpoint: Failure] = [:]
    @Published private var refreshing: Set<Endpoint> = []

    func snapshot(for host: ProxmoxHost) -> Snapshot? { snapshots[Endpoint(host)] }
    func failure(for host: ProxmoxHost) -> Failure? { failures[Endpoint(host)] }
    func isRefreshing(_ host: ProxmoxHost) -> Bool { refreshing.contains(Endpoint(host)) }

    func record(_ resources: ProxmoxResources, for host: ProxmoxHost, at: Date = Date()) {
        let endpoint = Endpoint(host)
        failures[endpoint] = nil
        snapshots[endpoint] = Snapshot(resources: resources, at: at)
    }

    func refresh(_ host: ProxmoxHost) async {
        let client = ProxmoxClient(host: host)
        await refresh(host, load: client.discoverResources, refusedTrust: { client.lastRefusedFingerprint != nil })
    }

    func refresh(_ host: ProxmoxHost, load: () async throws -> ProxmoxResources,
                 refusedTrust: () -> Bool = { false }) async {
        let endpoint = Endpoint(host)
        guard refreshing.insert(endpoint).inserted else { return }
        defer { refreshing.remove(endpoint) }
        do {
            let resources = try await load()
            try Task.checkCancellation()
            record(resources, for: host)
        } catch {
            guard !Task.isCancelled else { return }
            failures[endpoint] = refusedTrust() ? .trust :
                (ProxmoxResources.isDenied(error) ? .denied : .other(error.localizedDescription))
        }
    }
}
