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

struct NetworkInspectorView: View {
    private enum Section: String, CaseIterable {
        case endpoint = "Endpoint"
        case local = "This Mac"
        case address = "IP / CIDR"
        case history = "History"
        case infrastructure = "Infrastructure"
    }

    @ObservedObject var model: NetworkInspectorModel
    @ObservedObject var lookup: IPLookupModel
    let response: HTTPResponseSummary?

    @EnvironmentObject private var settings: AppSettings
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.appThemeID) private var appThemeID
    @State private var section = Section.endpoint
    @State private var category = LocalNetworkSnapshot.interfaces
    @State private var showsResponse = false

    var body: some View {
        let theme = Theme.current(for: colorScheme, themeID: appThemeID)
        VStack(alignment: .leading, spacing: 0) {
            PanelChoice(title: "Inspector section",
                        options: Section.allCases.map { PanelChoiceOption(value: $0, label: $0.rawValue) },
                        selection: $section, menuShowsTitle: true)
            .padding(.horizontal, PanelMetrics.inset)
            .padding(.vertical, PanelMetrics.compact)
            .frame(maxWidth: .infinity, alignment: .leading)
            FadedDivider()
            switch section {
            case .endpoint:
                endpoint
            case .local:
                ScrollView { localSnapshot.padding(12) }
            case .address:
                ScrollView {
                    IPAddressToolView(model: model.address,
                                      ui: BTStyle(theme: theme, accent: settings.accentColor, input: theme.surface))
                        .padding(12)
                }
            case .history:
                ScrollView { history.padding(12) }
            case .infrastructure:
                NetworkInfrastructureView()
            }
        }
        .background(theme.background)
        .onAppear { model.start() }
        .onChange(of: model.refreshing) { old, new in
            for finished in old.subtracting(new) {
                let problem = model.snapshots[finished]?.problem
                AccessibilityNotification.Announcement(
                    problem.map { "\(finished.rawValue): \($0)" } ?? "\(finished.rawValue) refreshed").post()
            }
        }
    }

    private var endpoint: some View {
        VStack(alignment: .leading, spacing: 0) {
            if let response {
                Toggle("Show last HTTP connection", isOn: $showsResponse)
                    .padding(PanelMetrics.inset)
                if showsResponse {
                    HStack {
                        Text("HTTP response · \(response.startedAt.formatted(date: .abbreviated, time: .standard))")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        if let address = response.connection?.hops.last?.remoteAddress {
                            Button("Open Address in IP / CIDR") { inspectAddress(address) }
                                .controlSize(.small)
                        }
                    }
                    .padding(.horizontal, PanelMetrics.inset)
                    ConnectionTabView(response: response)
                } else {
                    lookupView
                }
            } else {
                lookupView
            }
        }
    }

    private var lookupView: some View {
        IPLookupView(model: lookup, inspectAddress: inspectAddress)
    }

    private func inspectAddress(_ address: String) {
        model.address.set(.ipAddress, "input", to: address)
        section = .address
    }

    private var localSnapshot: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let path = model.path {
                Text(NetworkInspectorModel.pathDetail(path))
                Text("macOS network path · \(path.at.formatted(date: .abbreviated, time: .standard))")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            } else {
                Text("Network path unknown · waiting for macOS")
            }
            // Refresh moves under the picker before the chosen name is squeezed.
            ViewThatFits(in: .horizontal) {
                HStack(spacing: PanelMetrics.compact) {
                    snapshotPicker.fixedSize()
                    refreshButton
                }
                VStack(alignment: .leading, spacing: PanelMetrics.compact) {
                    snapshotPicker
                    refreshButton
                }
            }
            Text(category.source).font(.headline).accessibilityAddTraits(.isHeader)
            Text(category.note).font(.caption).foregroundStyle(.secondary)
            if let reading = model.snapshots[category] {
                HStack {
                    TimelineView(.periodic(from: .now, by: 30)) { clock in
                        let status = reading.status(at: clock.date, pathObservedAt: model.path?.at)
                        Label(status.rawValue, systemImage: status == .current ? "checkmark.circle" : "exclamationmark.circle")
                            .foregroundStyle(status == .current ? Color.secondary : Color.ink(.caution))
                    }
                    Text(reading.at, format: .dateTime.month().day().hour().minute())
                    Text(reading.at, style: .relative)
                }
                .font(.caption)
                .foregroundStyle(.secondary)
                if let problem = reading.problem {
                    Text(problem).foregroundStyle(Color.ink(.caution))
                }
                if !reading.output.isEmpty {
                    ScrollView(.horizontal) {
                        Text(reading.output)
                            .font(.system(size: 11, design: .monospaced))
                            .fixedSize()
                            .textSelection(.enabled)
                    }
                } else if reading.problem == nil {
                    Text("No entries visible in this snapshot.")
                }
            } else {
                Text("Refresh to read the local snapshot.")
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var snapshotPicker: some View {
        Picker("Snapshot", selection: $category) {
            ForEach(LocalNetworkSnapshot.allCases) { category in
                Text(category.rawValue).tag(category)
            }
        }
    }

    /// Stays the same size while it reads: only the symbol gives way to a
    /// spinner (item 04).
    private var refreshButton: some View {
        let busy = model.refreshing.contains(category)
        return Button { model.refresh(category) } label: {
            HStack(spacing: 5) {
                ZStack {
                    if busy {
                        ProgressView().controlSize(.mini)
                    } else {
                        Image(systemName: "arrow.clockwise").font(.system(size: 12, weight: .medium))
                    }
                }
                .frame(width: 14, height: 14)
                Text("Refresh").fixedSize()
            }
        }
        .buttonStyle(PanelActionStyle(busy: busy))
        .disabled(busy)
        .accessibilityLabel(busy ? "Refreshing \(category.rawValue)" : "Refresh \(category.rawValue)")
        .accessibilityHint("Reads local system information once.")
    }

    private var history: some View {
        VStack(alignment: .leading, spacing: 8) {
            Toggle("Keep connectivity history", isOn: Binding(get: { model.recording }, set: model.setRecording))
            Text("Up to 100 observations in memory for this HTTP pane. Turning recording off creates a gap.")
                .font(.caption)
                .foregroundStyle(.secondary)
            if !model.history.isEmpty {
                Button("Clear History") { model.clearHistory() }
                ForEach(model.history.reversed()) { observation in
                    VStack(alignment: .leading, spacing: 2) {
                        Text(observation.detail)
                        Text("\(observation.source) · \(observation.at.formatted(date: .abbreviated, time: .standard))")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
