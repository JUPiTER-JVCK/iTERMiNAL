import AppKit
import Combine

struct NetworkHealthTransitions {
    struct Signal: Equatable {
        let key: String
        let title: String
        let message: String
        let isHealthy: Bool
    }

    private struct State {
        var healthy: Bool?
        var lastFault: Date?
        var announcedFault = false
    }

    let cooldown: TimeInterval
    let wakeDelay: TimeInterval
    private var states: [String: State] = [:]
    private var deferred: [String: Signal] = [:]
    private var sleeping = false
    private var quietUntil: Date?

    init(cooldown: TimeInterval = 90, wakeDelay: TimeInterval = 10) {
        self.cooldown = cooldown
        self.wakeDelay = wakeDelay
    }

    mutating func enterSleep() {
        sleeping = true
        quietUntil = nil
    }

    mutating func wake(at now: Date) {
        sleeping = false
        quietUntil = now.addingTimeInterval(wakeDelay)
    }

    mutating func observe(_ signal: Signal, at now: Date) -> Signal? {
        if sleeping || quietUntil.map({ now < $0 }) == true {
            deferred[signal.key] = signal
            return nil
        }
        deferred[signal.key] = nil
        return transition(signal, at: now)
    }

    mutating func flush(at now: Date) -> [Signal] {
        guard !sleeping, let quietUntil, now >= quietUntil else { return [] }
        self.quietUntil = nil
        let ready = deferred.values.sorted { $0.key < $1.key }
        deferred.removeAll()
        return ready.compactMap { transition($0, at: now) }
    }

    mutating func remove(_ key: String) {
        deferred[key] = nil
        states[key] = nil
    }

    private mutating func transition(_ signal: Signal, at now: Date) -> Signal? {
        var state = states[signal.key] ?? State()
        guard state.healthy != signal.isHealthy else { return nil }
        state.healthy = signal.isHealthy
        defer { states[signal.key] = state }
        if signal.isHealthy {
            guard state.announcedFault else { return nil }
            state.announcedFault = false
        } else {
            if let last = state.lastFault, now.timeIntervalSince(last) < cooldown { return nil }
            state.lastFault = now
            state.announcedFault = true
        }
        return signal
    }
}

/// Event-only notifications. The sole delayed operation coalesces changes that
/// arrive while the Mac is asleep or settling after wake.
final class NetworkHealth: ObservableObject {
    static let shared = NetworkHealth()
    private static let preference = "networkHealthNotifications"

    @Published private(set) var enabled: Bool
    private let defaults: UserDefaults
    private let authorize: () -> Void
    private let notify: (NetworkHealthTransitions.Signal) -> Void
    private let wakeDelay: TimeInterval
    private var transitions: NetworkHealthTransitions
    private var subscriptions: Set<AnyCancellable> = []
    private var wakeWork: DispatchWorkItem?
    private var priorNetwork: Bool?
    private var savedStates: [UUID: SavedTunnelRunner.State] = [:]

    init(defaults: UserDefaults = .standard, wakeDelay: TimeInterval = 10,
         authorize: @escaping () -> Void = { AttentionNotifier.shared.requestAuthorizationIfNeeded() },
         notify: @escaping (NetworkHealthTransitions.Signal) -> Void = {
             AttentionNotifier.shared.notifyNetworkHealth(id: $0.key, title: $0.title, body: $0.message)
         }) {
        self.defaults = defaults
        self.wakeDelay = wakeDelay
        self.authorize = authorize
        self.notify = notify
        enabled = defaults.bool(forKey: Self.preference)
        transitions = NetworkHealthTransitions(wakeDelay: wakeDelay)
    }

    func startIfEnabled() {
        guard enabled, subscriptions.isEmpty else { return }
        let center = NSWorkspace.shared.notificationCenter
        center.publisher(for: NSWorkspace.willSleepNotification).sink { [weak self] _ in
            self?.wakeWork?.cancel()
            self?.transitions.enterSleep()
        }.store(in: &subscriptions)
        center.publisher(for: NSWorkspace.didWakeNotification).sink { [weak self] _ in
            self?.wake()
        }.store(in: &subscriptions)
        priorNetwork = NetworkWatch.shared.observation.map { $0.status == "Available" }
        NotificationCenter.default.publisher(for: NetworkWatch.observedPath).sink { [weak self] note in
            guard let self, let path = note.object as? NetworkWatch.Observation else { return }
            let available = path.status == "Available"
            let changed = self.priorNetwork.map { $0 != available } ?? false
            self.priorNetwork = available
            if changed {
                self.signal(key: "mac", title: "Mac network",
                            message: available ? "Network connectivity recovered." : "macOS reports no available network path.",
                            healthy: available)
            }
        }.store(in: &subscriptions)
        let runner = SavedTunnelRunner.shared
        savedStates = runner.states
        runner.$states.sink { [weak self] states in
            guard let self else { return }
            for (id, state) in states where state != self.savedStates[id] {
                let key = "saved-\(id)"
                switch state {
                case .failed:
                    self.signal(key: key, title: "Saved SSH tunnel", message: "A background tunnel failed.", healthy: false)
                case .running:
                    self.signal(key: key, title: "Saved SSH tunnel", message: "The background SSH client is running again.", healthy: true)
                default: break
                }
            }
            self.savedStates = states
        }.store(in: &subscriptions)
        NetworkWatch.shared.start()
    }

    func setEnabled(_ value: Bool) {
        guard value != enabled else { return }
        enabled = value
        defaults.set(value, forKey: Self.preference)
        if value {
            authorize()
            startIfEnabled()
        } else {
            subscriptions.removeAll()
            wakeWork?.cancel()
            wakeWork = nil
            transitions = NetworkHealthTransitions(wakeDelay: wakeDelay)
        }
    }

    func onDemand(_ connectionID: UUID, host: String, port: Int, healthy: Bool) {
        signal(key: "on-demand-\(connectionID)-\(host)-\(port)", title: "On-demand SSH tunnel",
               message: healthy ? "The tunnel reopened." : "The tunnel could not open or its connection ended.",
               healthy: healthy)
    }

    func reconnectWaiting(_ sessionID: UUID) {
        signal(key: "session-\(sessionID)", title: "SSH reconnect",
               message: "An SSH session is waiting to reconnect.", healthy: false)
    }

    func sessionClosed(_ id: UUID) {
        transitions.remove("session-\(id)")
    }

    private func wake() {
        transitions.wake(at: Date())
        wakeWork?.cancel()
        let work = DispatchWorkItem { [weak self] in
            guard let self, self.enabled else { return }
            self.transitions.flush(at: Date()).forEach(self.deliver)
        }
        wakeWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + transitions.wakeDelay + 0.1, execute: work)
    }

    private func signal(key: String, title: String, message: String, healthy: Bool) {
        guard enabled else { return }
        let observed = NetworkHealthTransitions.Signal(key: key, title: title, message: message, isHealthy: healthy)
        if let announcement = transitions.observe(observed, at: Date()) { deliver(announcement) }
    }

    private func deliver(_ signal: NetworkHealthTransitions.Signal) {
        notify(signal)
    }
}
