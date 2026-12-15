import AppKit
import SwiftUI

/// The Containers panel's state: which engine's tool it talks to, what that tool
/// says is there, and a watch on its events while the panel is on screen.
final class ContainersModel: ObservableObject {
    @Published private(set) var tools: [ContainerEngine: String] = [:]
    @Published var engine: ContainerEngine? {
        didSet {
            if let engine { UserDefaults.standard.set(engine.rawValue, forKey: "containersEngine") }
            containers = []
            refresh()
        }
    }
    @Published private(set) var containers: [Container] = []
    @Published private(set) var isLoading = false
    @Published private(set) var problem: String?
    @Published private(set) var notRunning = false
    @Published private(set) var context: String?
    @Published var message: String?

    private var events: Process?
    private var fallbackTimer: Timer?
    private var pendingRefresh = false

    var binary: String? { engine.flatMap { tools[$0] } }

    /// Finds the engines' tools on this Mac: the usual folders and PATH, then
    /// where OrbStack, Docker Desktop and Rancher Desktop keep theirs.
    func findTools() {
        var found: [ContainerEngine: String] = [:]
        let home = NSHomeDirectory()
        for engine in ContainerEngine.allCases {
            if let path = SessionLaunch.resolveExecutable(engine.rawValue) {
                found[engine] = path
            } else if let path = engine.extraCandidates(home: home).first(where: { FileManager.default.isExecutableFile(atPath: $0) }) {
                found[engine] = path
            }
        }
        tools = found
        let remembered = UserDefaults.standard.string(forKey: "containersEngine").flatMap(ContainerEngine.init(rawValue:))
        let chosen = remembered.flatMap { found[$0] != nil ? $0 : nil } ?? ContainerEngine.allCases.first { found[$0] != nil }
        if engine != chosen { engine = chosen } else { refresh() }
    }

    /// `ps -a`, off the main thread.
    func refresh() {
        guard let engine, let binary else { return }
        isLoading = true
        DispatchQueue.global(qos: .userInitiated).async {
            let result = ProcessRunner.run(binary, engine.listArguments, timeout: 15)
            var context: String?
            if engine == .docker, let shown = ProcessRunner.run(binary, ["context", "show"], timeout: 5), shown.status == 0 {
                context = shown.output.trimmingCharacters(in: .whitespacesAndNewlines)
            }
            DispatchQueue.main.async {
                // A list from the engine that was chosen before this one.
                guard self.engine == engine else { return }
                self.isLoading = false
                self.context = context
                guard let result else {
                    self.problem = "\(binary) could not be started."
                    return
                }
                if result.status == 0 {
                    self.containers = engine.list(result.output)
                    self.problem = nil
                    self.notRunning = false
                } else {
                    let said = result.errorOutput.trimmingCharacters(in: .whitespacesAndNewlines)
                    self.notRunning = ContainerListing.isNotRunning(said)
                    self.problem = self.notRunning ? "\(engine.title) isn't running." : (said.isEmpty ? "\(engine.title) gave no list." : said)
                    self.containers = []
                }
            }
        }
    }

    // MARK: Watching

    /// While the panel is on screen: one `events` process, each container event
    /// asking for one list a moment later. Without events, a list every 5 s.
    func startWatching() {
        stopWatching()
        guard let engine, let binary else { return }
        let process = Process()
        process.executableURL = URL(fileURLWithPath: binary)
        process.arguments = engine.eventArguments
        process.standardInput = FileHandle.nullDevice
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = FileHandle.nullDevice
        pipe.fileHandleForReading.readabilityHandler = { [weak self] handle in
            let data = handle.availableData
            guard !data.isEmpty else { handle.readabilityHandler = nil; return }
            DispatchQueue.main.async { self?.eventArrived() }
        }
        process.terminationHandler = { [weak self] _ in
            DispatchQueue.main.async { self?.eventsEnded() }
        }
        do {
            try process.run()
            events = process
        } catch {
            startFallback()
        }
    }

    func stopWatching() {
        fallbackTimer?.invalidate()
        fallbackTimer = nil
        if let events {
            (events.standardOutput as? Pipe)?.fileHandleForReading.readabilityHandler = nil
            events.terminationHandler = nil
            if events.isRunning { events.terminate() }
        }
        events = nil
    }

    private func eventArrived() {
        guard !pendingRefresh else { return }
        pendingRefresh = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [weak self] in
            self?.pendingRefresh = false
            self?.refresh()
        }
    }

    private func eventsEnded() {
        guard events != nil else { return }
        events = nil
        startFallback()
    }

    private func startFallback() {
        fallbackTimer?.invalidate()
        let timer = Timer(timeInterval: 5, repeats: true) { [weak self] _ in self?.refresh() }
        RunLoop.main.add(timer, forMode: .common)
        fallbackTimer = timer
    }

    deinit { stopWatching() }

    // MARK: Acting

    func perform(_ action: ContainerListing.Action, on container: Container) {
        guard let binary, let arguments = ContainerListing.arguments(action, id: container.id) else { return }
        run(binary, arguments, doing: "\(action.title) \(container.name)")
    }

    func perform(_ action: ContainerListing.Action, project: String) {
        guard let binary, let arguments = ContainerListing.composeArguments(action, project: project) else { return }
        run(binary, arguments, doing: "\(action.title) \(project)")
    }

    private func run(_ binary: String, _ arguments: [String], doing: String) {
        message = "\(doing)…"
        DispatchQueue.global(qos: .userInitiated).async {
            let result = ProcessRunner.run(binary, arguments, timeout: 60)
            DispatchQueue.main.async {
                if let result, result.status == 0 {
                    self.message = nil
                } else {
                    let said = result?.errorOutput.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
                    self.message = "\(doing): " + (said.isEmpty ? "it did not work." : said)
                }
                self.refresh()
            }
        }
    }

    /// `inspect`, read in the Data panel.
    func inspect(_ container: Container) {
        guard let binary, ContainerListing.isContainerID(container.id) || ContainerListing.isShortID(container.id) else { return }
        DispatchQueue.global(qos: .userInitiated).async {
            let result = ProcessRunner.run(binary, ["inspect", container.id], timeout: 15)
            DispatchQueue.main.async {
                guard let result, result.status == 0 else {
                    self.message = "Inspect \(container.name): " + (result?.errorOutput ?? "it did not work.")
                    return
                }
                WorkspaceStore.shared.openInData(text: result.output, title: "\(container.name).json", format: .json)
            }
        }
    }

    /// A shell in the container, in a new tab: the command is the tool and the
    /// container's ID, never its name.
    func openShell(_ container: Container) {
        guard let binary, let line = ContainerListing.shellLine(binary: binary, id: container.id) else { return }
        WorkspaceStore.shared.newTab(directory: nil, running: line + "\r")
    }

    /// Its log, followed, in a new tab: a real terminal, so find and copy work.
    func openLogs(_ container: Container) {
        guard let binary, let line = ContainerListing.logsLine(binary: binary, id: container.id) else { return }
        WorkspaceStore.shared.newTab(directory: nil, running: line + "\r")
    }
}

/// The Containers panel: what the engine says is there, by Compose project, with
/// start, stop, logs and a shell one click away.
struct ContainersPanelView: View {
    @ObservedObject var model: ContainersModel
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.appThemeID) private var appThemeID
    @State private var filter = ""
    @State private var runningOnly = false
    @State private var removing: Container?

    var body: some View {
        let theme = Theme.current(for: colorScheme, themeID: appThemeID)
        VStack(spacing: 0) {
            header(theme)
            FadedDivider()
            content(theme)
            footer(theme)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(theme.background)
        .onAppear {
            model.findTools()
            model.startWatching()
        }
        .onDisappear { model.stopWatching() }
        .onChange(of: model.engine) { model.startWatching() }
        .confirmationDialog(
            "Remove \(removing?.name ?? "")?",
            isPresented: Binding(get: { removing != nil }, set: { if !$0 { removing = nil } }),
            titleVisibility: .visible
        ) {
            Button("Remove", role: .destructive) {
                if let removing { model.perform(.remove, on: removing) }
                removing = nil
            }
        } message: {
            Text("The container is deleted, with whatever it wrote outside a volume. Its image and its volumes stay.")
        }
    }

    private func header(_ theme: Theme) -> some View {
        HStack(spacing: 8) {
            if model.tools.count > 1 {
                Picker("", selection: Binding(get: { model.engine }, set: { model.engine = $0 })) {
                    ForEach(ContainerEngine.allCases.filter { model.tools[$0] != nil }, id: \.self) { engine in
                        Text(engine.title).tag(ContainerEngine?.some(engine))
                    }
                }
                .labelsHidden()
                .fixedSize()
            } else {
                Text(model.engine?.title ?? "Containers")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(theme.textPrimary)
            }
            TextField("Filter", text: $filter)
                .textFieldStyle(.roundedBorder)
                .controlSize(.small)
            Toggle("Running", isOn: $runningOnly)
                .toggleStyle(.button)
                .controlSize(.small)
            if model.isLoading { ProgressView().controlSize(.mini) }
            Button {
                model.refresh()
            } label: {
                Image(systemName: "arrow.clockwise")
            }
            .buttonStyle(.plain)
            .foregroundStyle(theme.textSecondary)
            .help("List them again")
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
    }

    @ViewBuilder
    private func content(_ theme: Theme) -> some View {
        if model.tools.isEmpty {
            message("No docker, podman or nerdctl was found on this Mac, in the usual folders, on PATH, or where OrbStack, Docker Desktop and Rancher Desktop keep theirs.", theme: theme)
        } else if let problem = model.problem {
            VStack(alignment: .leading, spacing: 8) {
                Text(problem).font(.system(size: 12)).foregroundStyle(model.notRunning ? theme.textSecondary : .red)
                if model.notRunning, model.engine == .docker {
                    Text("Start Docker Desktop or OrbStack, or `colima start` in a terminal. The panel does not start it for you.")
                        .font(.system(size: 11))
                        .foregroundStyle(theme.textSecondary)
                    HStack {
                        Button("Put colima start in a New Tab") { WorkspaceStore.shared.newTab(typing: "colima start") }
                        Button("Try Again") { model.refresh() }
                    }
                    .controlSize(.small)
                }
            }
            .padding(12)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        } else {
            let needle = filter.trimmingCharacters(in: .whitespaces).lowercased()
            let shown = model.containers.filter { c in
                (!runningOnly || c.state.isRunning)
                    && (needle.isEmpty || "\(c.name) \(c.image) \(c.project ?? "")".lowercased().contains(needle))
            }
            if shown.isEmpty {
                message(model.containers.isEmpty ? "No containers." : "None match.", theme: theme)
            } else {
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 4) {
                        ForEach(Array(ContainerListing.groups(shown).enumerated()), id: \.offset) { _, group in
                            groupHeader(group.project, theme: theme)
                            ForEach(group.containers) { container in
                                row(container, theme: theme)
                            }
                        }
                    }
                    .padding(.vertical, 6)
                }
            }
        }
    }

    private func message(_ text: String, theme: Theme) -> some View {
        Text(text)
            .font(.system(size: 12))
            .foregroundStyle(theme.textSecondary)
            .padding(12)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    @ViewBuilder
    private func groupHeader(_ project: String?, theme: Theme) -> some View {
        HStack {
            Text(project.map { "Compose: \($0)" } ?? "Other containers")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(theme.textSecondary)
            Spacer()
            if let project {
                Menu {
                    Button("Start All") { model.perform(.start, project: project) }
                    Button("Stop All") { model.perform(.stop, project: project) }
                    Button("Restart All") { model.perform(.restart, project: project) }
                } label: {
                    Image(systemName: "ellipsis.circle")
                }
                .menuStyle(.borderlessButton)
                .fixedSize()
            }
        }
        .padding(.horizontal, 10)
        .padding(.top, 6)
    }

    private func stateColor(_ state: Container.State) -> Color {
        switch state {
        case .running: return .green
        case .paused, .restarting: return .yellow
        case .exited(let code): return (code ?? 0) == 0 ? Color.secondary : .red
        case .dead: return .red
        default: return .secondary
        }
    }

    /// Exited with an error, or dead: the status line says so in red.
    private func failed(_ state: Container.State) -> Bool {
        if case .exited(let code) = state, let code { return code != 0 }
        return state == .dead
    }

    private func row(_ container: Container, theme: Theme) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 6) {
                Circle().fill(stateColor(container.state)).frame(width: 7, height: 7)
                Text(container.name)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(theme.textPrimary)
                    .lineLimit(1)
                Text(container.image)
                    .font(.system(size: 11, design: .monospaced))
                    .foregroundStyle(theme.textSecondary)
                    .lineLimit(1)
                Spacer()
                actions(container)
            }
            HStack(spacing: 6) {
                Text(container.status)
                    .font(.system(size: 10))
                    .foregroundStyle(failed(container.state) ? Color.ink(.danger) : theme.textSecondary)
                ForEach(container.publishedPorts, id: \.text) { port in
                    if let hostPort = port.hostPort {
                        Button(port.text) {
                            WorkspaceStore.shared.openLinkFromTerminal("http://localhost:\(hostPort)")
                        }
                        .buttonStyle(.plain)
                        .font(.system(size: 10, design: .monospaced))
                        .padding(.horizontal, 5)
                        .padding(.vertical, 1)
                        .background(Capsule().fill(theme.surface))
                        .help("Open http://localhost:\(hostPort) in the browser panel")
                        .contextMenu {
                            Button("Open in \(RailItem.http.title)") {
                                let store = WorkspaceStore.shared
                                store.openPanel(.http)
                                store.panelHTTPClient.askToLoadURL("http://localhost:\(hostPort)")
                            }
                            Button("Copy Address") {
                                NSPasteboard.general.clearContents()
                                NSPasteboard.general.setString("http://localhost:\(hostPort)", forType: .string)
                            }
                        }
                    }
                }
            }
            .padding(.leading, 13)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 4)
    }

    private func actions(_ container: Container) -> some View {
        HStack(spacing: 8) {
            if container.state.isRunning {
                Button { model.openShell(container) } label: { Image(systemName: "terminal") }
                    .help("A shell in it, in a new tab")
            }
            Button { model.openLogs(container) } label: { Image(systemName: "text.alignleft") }
                .help("Follow its log in a new tab")
            Menu {
                switch container.state {
                case .running:
                    Button("Stop") { model.perform(.stop, on: container) }
                    Button("Restart") { model.perform(.restart, on: container) }
                    Button("Pause") { model.perform(.pause, on: container) }
                case .paused:
                    Button("Resume") { model.perform(.unpause, on: container) }
                default:
                    Button("Start") { model.perform(.start, on: container) }
                }
                Divider()
                Button("Inspect") { model.inspect(container) }
                Button("Copy ID") { copy(container.id) }
                Button("Copy Name") { copy(container.name) }
                Button("Copy Image") { copy(container.image) }
                if !container.state.isRunning {
                    Divider()
                    Button("Remove…", role: .destructive) { removing = container }
                }
            } label: {
                Image(systemName: "ellipsis.circle")
            }
            .menuStyle(.borderlessButton)
            .fixedSize()
        }
        .buttonStyle(.plain)
        .font(.system(size: 11))
    }

    private func copy(_ text: String) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
    }

    private func footer(_ theme: Theme) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            if let message = model.message {
                Text(message)
                    .font(.system(size: 11))
                    .foregroundStyle(theme.textSecondary)
                    .lineLimit(2)
            }
            if let binary = model.binary {
                Text(binary + (model.context.map { " · context \($0)" } ?? ""))
                    .font(.system(size: 10, design: .monospaced))
                    .foregroundStyle(theme.textSecondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
    }
}
