import Combine
import SwiftUI

final class NetworkInspectorModel: ObservableObject {
    struct Observation: Identifiable {
        let id = UUID()
        let at: Date
        let source: String
        let detail: String
    }

    @Published private(set) var history: [Observation] = []
    @Published private(set) var recording = false
    @Published private(set) var path: NetworkWatch.Observation?
    @Published private(set) var snapshots: [LocalNetworkSnapshot: LocalNetworkSnapshot.Reading] = [:]
    @Published private(set) var refreshing: Set<LocalNetworkSnapshot> = []
    let address = ByteToolsModel()
    private var pathUpdates: AnyCancellable?

    func start() {
        guard pathUpdates == nil else { return }
        path = NetworkWatch.shared.observation
        pathUpdates = NotificationCenter.default.publisher(for: NetworkWatch.observedPath).sink { [weak self] note in
            guard let self, let observation = note.object as? NetworkWatch.Observation else { return }
            self.path = observation
            self.append(at: observation.at, source: "macOS network path", detail: Self.pathDetail(observation))
        }
        NetworkWatch.shared.start()
    }

    static func pathDetail(_ path: NetworkWatch.Observation) -> String {
        let interfaces = path.interfaces.isEmpty ? "Interfaces unknown" : path.interfaces.joined(separator: ", ")
        let capabilities = path.capabilities.isEmpty ? "Capabilities unknown" : path.capabilities
        return "\(path.status) · \(interfaces) · \(capabilities)"
    }

    func refresh(_ category: LocalNetworkSnapshot) {
        guard refreshing.insert(category).inserted else { return }
        DispatchQueue.global(qos: .utility).async { [weak self] in
            let reading = category.read()
            DispatchQueue.main.async {
                self?.snapshots[category] = reading
                self?.refreshing.remove(category)
            }
        }
    }

    func setRecording(_ enabled: Bool) {
        guard enabled != recording else { return }
        recording = enabled
        add(at: Date(), source: "Recording", detail: enabled ? "Started. Earlier observations are unavailable." : "Paused. Observations during this gap are unavailable.")
    }

    func clearHistory() {
        history.removeAll()
    }

    func recordHTTP(_ response: HTTPResponseSummary) {
        guard recording else { return }
        let hops = response.connection?.hops ?? []
        let timings = hops.flatMap { hop in
            let time = hop.timing
            return [time.dns, time.connect, time.tls, time.request, time.waiting, time.download].compactMap { $0 }
        }
        let detail = timings.isEmpty
            ? "Response received · timing unknown"
            : "Response received · \(Int(timings.reduce(0, +) * 1000)) ms in measured phases"
        append(at: response.startedAt.addingTimeInterval(response.duration), source: "HTTP request", detail: detail)
    }

    func recordHTTPFailure() {
        append(at: Date(), source: "HTTP request", detail: "Request failed · timing unknown")
    }

    private func append(at: Date, source: String, detail: String) {
        guard recording else { return }
        add(at: at, source: source, detail: detail)
    }

    private func add(at: Date, source: String, detail: String) {
        history.append(Observation(at: at, source: source, detail: detail))
        if history.count > 100 { history.removeFirst() }
    }
}
