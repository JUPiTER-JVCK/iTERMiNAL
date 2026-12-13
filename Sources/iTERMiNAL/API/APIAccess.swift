import AppKit
import Combine
import Foundation
import Security

/// Metadata, authorization and stream membership are owned by the main queue.
/// Credentials are stored separately in Keychain and omitted from backups.
final class APIAccess: ObservableObject {
    static let shared = APIAccess()
    static let capacity = 64
    private static let grantsKey = "apiClientGrants"

    enum Identity: Hashable {
        case shared, client(UUID)
    }

    struct Client: Identifiable {
        let id: UUID
        let identity: Identity
        var lastUse: Date
    }

    struct Entry: Identifiable {
        let id = UUID()
        let time = Date()
        let client: String
        let command: String
        let decision: String

        func matches(_ query: String) -> Bool {
            query.isEmpty || [client, command, decision].contains {
                $0.localizedCaseInsensitiveContains(query)
            }
        }
    }

    @Published private(set) var grants: [APIGrant]
    @Published private(set) var clients: [UUID: Client] = [:]
    @Published private(set) var activity: [Entry] = []
    @Published private(set) var status: String?
    @Published private(set) var stopReport: String?

    private var secrets: [Identity: String] = [:]
    private var deadlines: [UUID: ContinuousClock.Instant] = [:]
    private var timer: Timer?
    private var observers: [NSObjectProtocol] = []
    private var wakeObserver: NSObjectProtocol?

    private init() {
        let data = UserDefaults.standard.data(forKey: Self.grantsKey)
        grants = data.flatMap { try? JSONDecoder().decode([APIGrant].self, from: $0) } ?? []
    }

    func startMonitoring() {
        sweep()
        guard timer == nil else { return }
        let timer = Timer(timeInterval: 1, repeats: true) { [weak self] _ in self?.sweep() }
        timer.tolerance = 0.1
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
        observers.append(NotificationCenter.default.addObserver(
            forName: .NSSystemClockDidChange, object: nil, queue: .main
        ) { [weak self] _ in self?.sweep() })
        wakeObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didWakeNotification, object: nil, queue: .main
        ) { [weak self] _ in self?.sweep() }
    }

    func stopMonitoring() {
        timer?.invalidate()
        timer = nil
        for observer in observers { NotificationCenter.default.removeObserver(observer) }
        observers.removeAll()
        if let wakeObserver { NSWorkspace.shared.notificationCenter.removeObserver(wakeObserver) }
        wakeObserver = nil
        clients.removeAll()
        secrets.removeAll()
    }

    func startOrStop() {
        let settings = AppSettings.shared
        status = LocalAPIServer.shared.applyEnabledState(settings.localAPIEnabled && !settings.apiEmergencyStopped)
        if LocalAPIServer.shared.isRunning { startMonitoring() }
        else { stopMonitoring() }
    }

    func updateMirror() {
        status = LocalAPIServer.shared.setMirror(enabled: AppSettings.shared.apiWriteTokenMirror)
        if LocalAPIServer.shared.sharedToken == nil { disconnect(.shared) }
    }

    func sharedScopeChanged() {
        disconnect(.shared)
    }

    func emergencyStop() {
        let dispatched = APIRouter.shared.inFlightCount
        AppSettings.shared.apiEmergencyStopped = true
        stopReport = dispatched == 0
            ? "API connections closed and automation rules paused. Work already sent to terminals, browsers or remote hosts can continue."
            : "API connections closed and automation rules paused. \(dispatched) dispatched API operation(s) had not finished. Work already sent to terminals, browsers or remote hosts can continue."
    }

    func resumeAfterStop() {
        AppSettings.shared.apiEmergencyStopped = false
        stopReport = nil
    }

    func issue(label: String, commands: Set<String>, workspace: UUID?, lifetime: TimeInterval) -> APIGrant? {
        sweep()
        let label = label.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !label.isEmpty, label.count <= 64, !commands.isEmpty,
              commands.isSubset(of: Set(APIRouter.commands)), lifetime.isFinite,
              (60...2_592_000).contains(lifetime), grants.count < Self.capacity,
              workspace == nil || commands.isDisjoint(with: APIAccessPolicy.globalOnly) else { return nil }
        let now = Date()
        let grant = APIGrant(id: UUID(), label: label, commands: commands, workspace: workspace,
                             issuedAt: now, expiresAt: now.addingTimeInterval(lifetime))
        guard let secret = LocalAPIServer.makeSecret(),
              KeychainStore.set("\(grant.id.uuidString).\(secret)", for: KeychainStore.apiClientAccount(grant.id)) else {
            return nil
        }
        grants.append(grant)
        persistGrants()
        return grant
    }

    func revoke(_ id: UUID) {
        grants.removeAll { $0.id == id }
        deadlines.removeValue(forKey: id)
        persistGrants()
        disconnect(.client(id))
        if !KeychainStore.delete(KeychainStore.apiClientAccount(id), allowInteraction: false) {
            status = "Access ended. macOS could not remove the inactive credential from Keychain."
        }
    }

    func regenerateShared() -> Bool {
        guard LocalAPIServer.shared.regenerateSharedToken() else { return false }
        disconnect(.shared)
        updateMirror()
        return LocalAPIServer.shared.sharedToken != nil
    }

    func sharedToken() -> String? {
        guard LocalAPIServer.shared.isRunning else { return nil }
        return LocalAPIServer.shared.sharedToken
    }

    func grant(for identity: Identity) -> APIGrant? {
        guard case .client(let id) = identity else { return nil }
        return grants.first { $0.id == id }
    }

    func label(for identity: Identity) -> String {
        identity == .shared ? "Shared token" : grant(for: identity)?.label ?? "Inactive client"
    }

    func commands(for identity: Identity) -> Set<String> {
        let settings = AppSettings.shared
        let grant = grant(for: identity)
        let allowed = identity == .shared
            ? (settings.apiAllowSharedControl ? Set(APIRouter.commands) : APIAccessPolicy.discovery)
            : (grant?.commands ?? [])
        return allowed.filter {
            APIAccessPolicy.permits($0, commands: allowed, workspace: grant?.workspace,
                                    terminalInput: settings.apiAllowTerminalInput,
                                    browserControl: settings.apiAllowBrowserControl)
        }
    }

    func authenticate(_ token: String?, connection: UUID) -> Identity? {
        guard let token, token.utf8.count <= 128, LocalAPIServer.shared.contains(connection) else { return nil }
        let identity: Identity
        if let dot = token.firstIndex(of: "."), let id = UUID(uuidString: String(token[..<dot])) {
            identity = .client(id)
        } else {
            identity = .shared
        }
        if let existing = clients[connection], existing.identity != identity { return nil }
        guard isValid(identity) else { return nil }
        let expected: String?
        switch identity {
        case .shared:
            expected = LocalAPIServer.shared.sharedToken
        case .client(let id):
            expected = secrets[identity] ?? KeychainStore.get(KeychainStore.apiClientAccount(id), allowInteraction: false)
        }
        guard let expected, APIAccessPolicy.matches(expected, token) else { return nil }
        if identity != .shared { secrets[identity] = expected }
        clients[connection] = Client(id: connection, identity: identity, lastUse: Date())
        return identity
    }

    func isAuthorized(_ identity: Identity, connection: UUID, command: String) -> Bool {
        clients[connection]?.identity == identity && LocalAPIServer.shared.contains(connection)
            && isValid(identity) && commands(for: identity).contains(command)
    }

    func connectionClosed(_ id: UUID) {
        if let client = clients.removeValue(forKey: id) {
            EventBus.shared.unsubscribe(id: id)
            if !clients.values.contains(where: { $0.identity == client.identity }) {
                secrets.removeValue(forKey: client.identity)
            }
        }
    }

    func record(_ command: String?, client: Identity?, decision: String) {
        // Command is the only request field included, and only after matching a
        // public command name. Never record request IDs, parameters or errors.
        let action = command.flatMap { APIRouter.commands.contains($0) ? $0 : nil } ?? "Unknown request"
        activity.append(Entry(client: client.map(label(for:)) ?? "Unauthenticated", command: action, decision: decision))
        if activity.count > 500 { activity.removeFirst(activity.count - 500) }
    }

    func clearActivity() { activity.removeAll() }

    private func isValid(_ identity: Identity, at now: Date = Date()) -> Bool {
        if identity == .shared { return LocalAPIServer.shared.sharedToken != nil }
        guard let grant = grant(for: identity), grant.isValid(at: now) else { return false }
        let clock = ContinuousClock()
        let wallDeadline = clock.now + .seconds(grant.expiresAt.timeIntervalSince(now))
        let deadline = min(deadlines[grant.id] ?? wallDeadline, wallDeadline)
        deadlines[grant.id] = deadline
        return clock.now < deadline
    }

    private func sweep() {
        let now = Date()
        for grant in grants where !isValid(.client(grant.id), at: now) {
            revoke(grant.id)
        }
    }

    private func disconnect(_ identity: Identity) {
        secrets.removeValue(forKey: identity)
        for client in Array(clients.values) where client.identity == identity {
            LocalAPIServer.shared.disconnect(client.id)
            connectionClosed(client.id)
        }
    }

    private func persistGrants() {
        guard let data = try? JSONEncoder().encode(grants) else { return }
        UserDefaults.standard.set(data, forKey: Self.grantsKey)
    }
}

/// Serialize the final admission check and process launch with revocation.
enum APIProcessStart {
    private struct Refused: LocalizedError {
        var errorDescription: String? { "API authorization ended before the operation started." }
    }

    static func run(_ process: Process, authorized: () -> Bool) throws {
        try DispatchQueue.main.sync {
            guard authorized() else { throw Refused() }
            try process.run()
        }
    }
}
