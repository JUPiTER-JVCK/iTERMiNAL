import SwiftUI

/// What Command Studio page shows: the library, what has been typed in the
/// search field, what that found, and which program is open.
///
/// Held for the life of the app, so the page opens where it was left. The pages
/// written for this app are all there is, and are there at once. A search runs off
/// the main thread, and a newer one makes an older one's answer stale, so typing is
/// never held up by the one before it.
final class CommandCenterStore: ObservableObject {
    static let shared = CommandCenterStore()
    private static let modeKey = "commandCenter.searchMode"

    /// A program as the list on the left shows it.
    struct Row: Equatable, Identifiable {
        var name: String
        var summary: String
        /// How many of its examples matched; 0 when nothing is being searched.
        var matchCount: Int
        var nameIndices: [Int]

        var id: String { name }
    }

    /// Where asking the assistant has got to. Optional, explicit, and never started
    /// by typing.
    enum AskState: Equatable {
        case idle
        /// Choosing which entries to offer it.
        case preparing(UUID)
        /// Waiting for the person to say yes to exactly this.
        case confirming(CommandCenterAskRequest, workspaceID: UUID)
        case asking(question: String)
        case answered(question: String, picks: [CommandCenterAskRequest.Candidate])
        /// No assistant is set up, which is a thing to fix and not an error.
        case notConfigured
        case failed(String)
    }

    /// Where reading a program's manual page has got to.
    enum ManualState: Equatable {
        case loading
        case found(ManPage.Excerpt)
        /// There is no page by that name on this Mac.
        case missing
        case failed(String)
    }

    @Published private(set) var library: CommandCenterLibrary
    private var index: CommandCenterIndex
    private var positions: [String: Int]

    @Published var query = "" {
        didSet {
            guard query != oldValue else { return }
            linkedProgram = nil
            startSearch()
        }
    }
    /// Letters, words, or whichever the text looks like.
    /// Remembered between launches; Settings → Command Studio changes it too.
    @Published var mode = UserDefaults.standard.string(forKey: CommandCenterStore.modeKey)
        .flatMap(CommandCenterSearchMode.init(rawValue:)) ?? .auto {
        didSet {
            guard mode != oldValue else { return }
            UserDefaults.standard.set(mode.rawValue, forKey: Self.modeKey)
            startSearch()
        }
    }
    @Published var selectedProgram: String?
    @Published private(set) var referenceRequest = UUID()
    /// A program's page was asked for and the Studio has yet to show it.
    var pageAsked = false
    /// The programs in the list: best match first while searching; otherwise A to Z.
    @Published private(set) var rows: [Row] = []
    @Published private(set) var result = CommandCenterSearchResult()
    @Published private(set) var ask: AskState = .idle
    /// Each program's manual page on this Mac, for the ones that have been asked for.
    @Published private(set) var manuals: [String: ManualState] = [:]

    private var generation = 0
    private var token = CommandCenterSearchToken()
    private var askTask: Task<Void, Never>?
    private var linkedProgram: String?

    init(library: CommandCenterLibrary = CommandCenterCurated.library) {
        self.library = library
        self.index = CommandCenterIndex(library: library)
        self.positions = Self.positions(of: library)
        self.rows = Self.allRows(library)
        self.selectedProgram = library.programs.first?.name
    }

    var trimmedQuery: String { query.trimmingCharacters(in: .whitespacesAndNewlines) }
    var isSearching: Bool { !trimmedQuery.isEmpty }

    /// What the text is being searched as: the letters or the words.
    var resolvedMode: CommandCenterQuery.Resolved { CommandCenterQuery.resolve(trimmedQuery, mode: mode) }

    /// The open program.
    var selection: CommandCenterProgram? { program(named: selectedProgram) }

    func program(named name: String?) -> CommandCenterProgram? {
        guard let name, let position = positions[name] else { return nil }
        return library.programs[position]
    }

    /// What the search found inside the open program, best first. Empty when
    /// nothing is being searched, or when the program matched by name alone.
    var hitsInSelection: [CommandCenterHit] { hits(in: selectedProgram) }

    func hits(in name: String?) -> [CommandCenterHit] {
        guard isSearching, let name, let position = positions[name] else { return [] }
        return result.hits(inProgram: position)
    }

    /// The command that Return would insert: the open program's best match.
    var bestExampleInSelection: CommandCenterExample? {
        guard let hit = hitsInSelection.first, let program = selection else { return nil }
        return program.examples[hit.example]
    }

    // MARK: Selection

    /// Opens Reference even if Studio is already showing another section, or the same query.
    func showReference(for program: String) {
        guard positions[program] != nil else { return }
        query = program
        linkedProgram = program
        selectedProgram = program
        pageAsked = true
        referenceRequest = UUID()
    }

    /// Moves the open program up or down the list, stopping at its ends.
    func moveSelection(by delta: Int) {
        guard !rows.isEmpty else { return }
        let current = rows.firstIndex { $0.name == selectedProgram } ?? (delta > 0 ? -1 : rows.count)
        let next = min(max(current + delta, 0), rows.count - 1)
        selectedProgram = rows[next].name
    }

    // MARK: Searching

    private func startSearch() {
        generation += 1
        // The search before this one, if still running, is no longer wanted; nor is a
        // question to the assistant about the words before these.
        token.cancel()
        token = CommandCenterSearchToken()
        if ask != .idle { cancelAsk() }
        let text = trimmedQuery
        let resolved = resolvedMode
        guard !text.isEmpty else {
            // Back to the whole list, with the program that was open still open.
            result = CommandCenterSearchResult()
            rows = Self.allRows(library)
            return
        }
        let generation = self.generation
        let index = self.index
        let token = self.token
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let found = index.search(text, as: resolved, token: token)
            DispatchQueue.main.async {
                guard let self, self.generation == generation else { return }
                self.apply(found)
            }
        }
    }

    private func apply(_ found: CommandCenterSearchResult) {
        result = found
        rows = found.programs.map { hit in
            let program = library.programs[hit.program]
            return Row(
                name: program.name,
                summary: program.summary,
                matchCount: hit.matchCount,
                nameIndices: hit.nameIndices
            )
        }
        // As in fzf, the best match is the one under the cursor.
        selectedProgram = linkedProgram ?? rows.first?.name
    }

    // MARK: The manual on this Mac

    /// Runs `/usr/bin/man` for a name and hands back what it printed. All it does is read a
    /// file and format it; it does not run the program the page is about. Called off the main
    /// thread, with a time limit and `ProcessRunner`'s cap on how much it may say.
    private static func runMan(_ name: String) -> ManPageReader.Outcome? {
        let environment = [
            // No pager, and nothing a terminal would be asked about.
            "MANPAGER": "cat",
            "PAGER": "cat",
            "TERM": "dumb",
            // The commands Homebrew installs are found by their folders on the path.
            "PATH": ManPage.searchPath(base: ProcessInfo.processInfo.environment["PATH"]),
        ]
        guard let result = ProcessRunner.run("/usr/bin/man", [name], timeout: 4, environment: environment) else { return nil }
        return ManPageReader.Outcome(status: result.status, output: result.output, timedOut: result.timedOut)
    }

    private let manPages = ManPageReader(run: CommandCenterStore.runMan)

    /// Reads `name`'s manual page, unless it already has or is. Called when the section is
    /// opened, not when a program is chosen: moving down the list starts nothing.
    func loadManual(_ name: String) {
        switch manuals[name] {
        case .loading?, .found?, .missing?:
            return                      // in hand, or on its way
        case .failed?, nil:
            break                       // not asked for yet, or it failed: try
        }
        manuals[name] = .loading
        let reader = manPages
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let result = reader.read(name)
            DispatchQueue.main.async {
                switch result {
                case .found(let excerpt): self?.manuals[name] = .found(excerpt)
                case .missing: self?.manuals[name] = .missing
                case .failed(let message): self?.manuals[name] = .failed(message)
                }
            }
        }
    }

    // MARK: Asking the assistant

    /// Begins asking the assistant to choose among the entries closest to what is
    /// typed. Nothing is sent: this prepares the question, and the person is shown
    /// exactly what would go, and where, before `confirmAsk` sends it.
    ///
    /// Whether an assistant is set up is looked up here, once, and not as the page
    /// is drawn: it reads the Keychain.
    @MainActor
    func beginAsk(workspaceID: UUID?) {
        guard isSearching else { return }
        switch ask {
        case .preparing, .asking: return
        default: break
        }
        guard let workspaceID else {
            ask = .failed(AssistantError.workspaceUnavailable.localizedDescription)
            return
        }
        let service = AssistantServiceProvider.service(for: workspaceID)
        if let issue = service.configurationIssue {
            setConfigurationIssue(issue)
            return
        }
        guard let baseURL = try? service.endpoint().baseURL.absoluteString else { return }
        let question = trimmedQuery
        let attempt = UUID()
        ask = .preparing(attempt)
        let index = self.index
        let library = self.library
        Task { @MainActor [weak self] in
            let entries = await Task.detached(priority: .userInitiated) {
                // The closest entries by meaning, whatever mode the page is in: a question
                // is words.
                let found = index.searchNatural(question, programLimit: 0, exampleLimit: CommandCenterAskRequest.candidateLimit)
                return found.examples.map { hit -> (program: String, description: String, command: String) in
                    let program = library.programs[hit.program]
                    let example = program.examples[hit.example]
                    return (program.name, example.description, example.command)
                }
            }.value
            guard let self, case .preparing(attempt) = self.ask, self.trimmedQuery == question else { return }
            if let request = CommandCenterAskRequest.make(question: question, candidates: entries, baseURL: baseURL) {
                self.ask = .confirming(request, workspaceID: workspaceID)
            } else {
                self.ask = .failed("Nothing in Command Studio comes close to that, so there is nothing for the assistant to choose from.")
            }
        }
    }

    /// Sends what `beginAsk` prepared, now that the person has seen it.
    @MainActor
    func confirmAsk() {
        guard case .confirming(let request, let workspaceID) = ask else { return }
        let service = AssistantServiceProvider.service(for: workspaceID)
        if let issue = service.configurationIssue {
            setConfigurationIssue(issue)
            return
        }
        ask = .asking(question: request.question)
        askTask = Task { [weak self] in
            do {
                let reply = try await service.complete(
                    system: CommandCenterAskRequest.systemPrompt,
                    user: request.userContent,
                    temperature: nil
                )
                guard !Task.isCancelled else { return }
                let picks = request.picks(from: reply)
                // A `let` for the hop to the main thread: a weak capture is a
                // `var`, and a closure that runs concurrently may not read one.
                guard let store = self else { return }
                await MainActor.run {
                    store.finishAsk(question: request.question, .answered(question: request.question, picks: picks))
                }
            } catch is CancellationError {
                return
            } catch {
                guard !Task.isCancelled, let store = self else { return }
                let message = error.localizedDescription
                await MainActor.run { store.finishAsk(question: request.question, .failed(message)) }
            }
        }
    }

    /// Stops asking, or drops the answer, and goes back to the search.
    private func setConfigurationIssue(_ issue: any Error) {
        if case AssistantError.notConfigured = issue {
            ask = .notConfigured
        } else {
            ask = .failed(issue.localizedDescription)
        }
    }

    func cancelAsk() {
        askTask?.cancel()
        askTask = nil
        ask = .idle
    }

    /// An answer counts only for the question it was asked.
    private func finishAsk(question: String, _ state: AskState) {
        guard case .asking(let asked) = ask, asked == question else { return }
        askTask = nil
        ask = state
    }

    // MARK: Building the lists

    private static func positions(of library: CommandCenterLibrary) -> [String: Int] {
        var positions: [String: Int] = [:]
        positions.reserveCapacity(library.programs.count)
        for (i, program) in library.programs.enumerated() { positions[program.name] = i }
        return positions
    }

    private static func allRows(_ library: CommandCenterLibrary) -> [Row] {
        library.programs.map {
            Row(name: $0.name, summary: $0.summary, matchCount: 0, nameIndices: [])
        }
    }
}
