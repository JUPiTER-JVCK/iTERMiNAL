import AppKit
import Combine
import SwiftTerm

/// One live session: a local shell or a remote host, owning the engine (and
/// therefore the PTY child process) and publishing the metadata the sidebar
/// shows — title, working directory, git branch. The session object outlives
/// view attachment, which is what keeps processes alive while the user
/// switches tabs or workspaces.
final class TerminalSession: ObservableObject, Identifiable {
    let id: UUID
    let kind: SessionKind

    @Published private(set) var title: String = ""
    @Published private(set) var currentDirectory: String
    @Published private(set) var gitBranch: String?
    @Published private(set) var isRunning = false
    @Published private(set) var launchedForwards: [PortForward] = []
    @Published private(set) var lastExitCode: Int32?
    /// Set when the session could not be launched at all (missing binary,
    /// deleted connection) — distinct from a process that ran and exited.
    @Published private(set) var launchError: String?
    /// Set when ssh ended with `No route to host` for a host on the local
    /// network, which is what a missing Local Network permission looks like
    /// (see `LocalNetwork`). The banner offers that setting. A launch clears it.
    @Published private(set) var localNetworkBlocked = false
    /// What ssh's last words said went wrong, when that is more than "the
    /// session ended" (see `TabConnectionProblem`). The banner names it and
    /// offers its buttons. A launch clears it.
    @Published private(set) var endProblem: RemoteProblem?
    /// Whether SwiftTerm's Metal renderer ended up active for this session —
    /// requesting GPU rendering can silently fall back to the CPU path.
    @Published private(set) var isGPUAccelerated = false
    /// When the terminal last drew something — output, or the echo of a key —
    /// at most four times a second, as the engine passes it on. For the
    /// sidebar's idle time and the task list's order.
    ///
    /// Not published. It changes as fast as anyone types, and every view that
    /// watches this session — its sidebar row, the status bar, its pane, the
    /// quick reference — redrew with each change, on the main thread, between
    /// a key and its echo. What any of them shows from it changes only when an
    /// idle stretch long enough to be shown ends, so only then are they told
    /// (`noteActivity`). Anything that follows each change subscribes to
    /// `activity`.
    private(set) var lastActivityAt = Date()
    /// Each new `lastActivityAt`, as it is set.
    let activity = PassthroughSubject<Date, Never>()
    /// When the shell was launched, for the task manager's uptime column.
    /// Nil until it actually starts, so a session that never launched reads
    /// as "not started" rather than claiming zero seconds of uptime.
    @Published private(set) var startedAt: Date?
    /// The most recent command this shell was given, so a tab can be
    /// identified by what it is doing rather than by its directory — which is
    /// the same for every tab opened in one project. Only a line the shell was
    /// reading as Return was pressed: never one typed into a program it
    /// started, which at a sudo or ssh prompt is a password (`EnteredLine`).
    /// A zsh with the integration hooks says itself which line it runs, a
    /// line Tab or ↑ changed on the way included (`noteShellCommandLine`).
    @Published private(set) var lastCommand: String?
    /// True after a bell / OSC attention while this pane was not in front of
    /// the user. Cleared when the session (or its tab) becomes focused.
    @Published private(set) var needsAttention = false {
        didSet {
            // For whatever counts marks across every terminal — the menu bar
            // item — without watching each session.
            if oldValue != needsAttention {
                NotificationCenter.default.post(name: TerminalSession.attentionDidChange, object: self)
            }
        }
    }
    static let attentionDidChange = Notification.Name("iTERMiNAL.TerminalSession.attentionDidChange")
    /// What the last command did, when this shell reports it (Settings →
    /// Terminal → Shell integration). Cleared when the next command starts.
    @Published private(set) var lastCommandResult: CommandResult?
    /// The latest completed blocks from this live shell, newest first.
    @Published private(set) var commandBlocks: [ShellIntegration.CommandBlock] = []
    @Published private(set) var blockBookmarks: [TerminalBlockBookmark] = []
    @Published private(set) var resourceBudget: TerminalResourceBudget = .standard
    let recording = TerminalRecording()
    var reportsCommandHistory: Bool { shellIntegrationActive }
    /// The shell's PATH as its own hook last reported it, after its startup
    /// files — only from a zsh with shell integration, and only PATH.
    @Published private(set) var livePath: String?
    /// When `livePath` last arrived.
    private(set) var livePathAt: Date?
    /// What is in front of this terminal, for the quick reference strip: a
    /// program it has keys for, a command being typed, the prompt. Kept up to
    /// date only while the strip is switched on (Settings → Appearance →
    /// Status), and published only when it changes.
    @Published private(set) var activeProgram: ActiveProgram = .shell(remote: false)
    /// The last command line given to a shell at its prompt, for seeing past
    /// `sudo` and for what runs on the far end of ssh. Not a line typed into a
    /// program — a password at sudo's prompt, text in a remote editor — which
    /// is why it is taken only while a shell is in front, and never shown
    /// unless it names a program the strip lists.
    private var programLine: String?
    /// The command now running, as the shell's own hook reported it — signed
    /// with this shell's code, so never a line rebuilt from keys or printed by a
    /// program. Only this is what an automation's command pattern is matched
    /// against. Cleared when the prompt comes back.
    private var signedCommandLine: String?
    private var pendingCommandLine: String?
    /// The kernel's last answer about this terminal's foreground group, reused
    /// between keystrokes rather than asked again for each one.
    private var lastForeground: ActiveProgram.ForegroundGroup?
    private var programRecheck: DispatchWorkItem?
    /// The prefix key tmux on this Mac says is set, for the strip to show in
    /// place of tmux's own ⌃B. Nil until tmux has been asked, and over ssh.
    @Published private(set) var tmuxPrefix: String?
    /// The command key ~/.screenrc sets for screen, shown in place of ⌃A.
    @Published private(set) var screenEscape: String?
    /// The command in the current pane of the tmux in front, from tmux.
    private var tmuxPaneCommand: String?
    private var tmuxAsking = false
    private var tmuxAskedAt: Date?
    private var tmuxAskLater: DispatchWorkItem?
    private var screenrcReadAt: Date?
    /// Whether the group in front is a shell the kernel cannot see into —
    /// `docker exec -it`, `sudo -i` — decided when the group came to the front
    /// and kept while it stays there (`ActiveProgram.hiddenShell`).
    private var hiddenShellGroup: (id: Int32, kind: ActiveProgram.HiddenShell?)?

    struct CommandResult: Equatable {
        let exitCode: Int?
        /// How long it ran, when its start was seen.
        let seconds: Double?
        let finishedAt: Date
    }

    let engine: SwiftTermEngine
    /// Coalesces rapid bells / identical OSC text to about one event per
    /// second. Private because nothing outside `noteAttention` has any business
    /// moving the debounce window.
    private var lastAttentionAt = Date.distantPast
    private var lastAttentionFingerprint: String?
    private var hasStarted = false
    /// Whether this shell was started with the integration hooks. Marks are
    /// believed only if so: anything a program prints can look like one.
    private var shellIntegrationActive = false
    private var commandTracker = ShellIntegration.CommandTracker()
    /// Set while the question about forwarding the agent is on screen, so a
    /// second start cannot put a second copy of it up.
    private var awaitingAgentAnswer = false
    /// The same, for the question a host from an imported snapshot asks before
    /// its first connection — which may also be waiting its turn.
    private var awaitingImportAnswer = false

    /// Everything `applyStyling` reads. Held so the work can be skipped when
    /// none of it has changed — see the guard there for why that matters.
    private struct StylingInputs: Equatable {
        var themeID: String
        /// What "auto" (Match app) resolves through.
        var appThemeID: String
        var darkMode: Bool
        var fontName: String
        var fontSize: Double
        var backgroundOpacity: Double
        var gpuRequested: Bool
        var cursorStyleTag: String
        var cursorColorHex: String
        var cursorTextColorHex: String
        var selectionColorHex: String
        var boldAsBright: Bool
        var optionAsMeta: Bool
        var lineSpacing: Double
    }
    private var appliedStyling: StylingInputs?

    /// When the running process was launched. `startedAt` is the first
    /// launch only; Restart launches again.
    private var launchedAt: Date?

    // MARK: Automatic reconnect (see `AutoReconnect`)

    /// A reconnect that is waiting for its turn: which try it is, out of how
    /// many, and when it starts. Nil when none is.
    struct ReconnectPlan: Equatable {
        let attempt: Int
        let total: Int
        let at: Date
        /// Held because there is no network: it starts a few seconds after one
        /// comes back (see `NetworkWatch`), and `at` means nothing until then.
        var waitingForNetwork = false
    }
    @Published private(set) var reconnectPlan: ReconnectPlan?
    /// Why automatic reconnecting stopped, when the person would want to know.
    /// Cleared by the next launch.
    @Published private(set) var reconnectNote: String?
    /// Tries made in the current run of them; 0 for a session the person started.
    private var reconnectAttempts = 0
    private var reconnectWork: DispatchWorkItem?
    /// `NetworkWatch.mayReconnect`, taken the first time a reconnect waits.
    /// Ends with the session.
    private var networkSubscription: AnyCancellable?
    /// Set when the person ended the session — closed it, or stopped it — so
    /// the end that follows is not a drop to retry. A launch clears it.
    private var endedByUser = false

    /// A shell for this session alone, overriding the global setting. The
    /// composer uses it so switching to bash there leaves every other terminal
    /// on whatever the user configured.
    private let shellOverride: String?

    /// Where this session's `ssh` listens, when it is the sign-in the file
    /// browser shares. Held so a reconnect makes the same offer.
    private let controlPath: String?

    /// The profile this session was opened with, by id. It is looked up when
    /// the shell starts, so a profile edited in Settings applies to the next
    /// shell and one that has been deleted is simply not applied.
    let profileID: UUID?

    init(
        id: UUID = UUID(),
        kind: SessionKind = .localShell,
        initialDirectory: String? = nil,
        shellOverride: String? = nil,
        controlPath: String? = nil,
        profileID: UUID? = nil
    ) {
        let settings = AppSettings.shared
        self.id = id
        self.kind = kind
        self.shellOverride = shellOverride
        self.controlPath = controlPath
        self.profileID = profileID
        // Where a folder was asked for, else the profile's, else the default. A
        // restored shell is given the folder it was in, so it keeps that.
        self.currentDirectory = initialDirectory
            ?? settings.profile(withID: profileID)?.resolvedStartDirectory(exists: { SessionLaunch.isFolder($0) })
            ?? settings.resolvedInitialDirectory

        let options = TerminalOptions(
            cursorStyle: CursorStyle(tagName: settings.cursorStyleTag) ?? .steadyBlock,
            scrollback: max(100, settings.scrollbackLines)
        )
        engine = SwiftTermEngine(options: options)
        engine.delegate = self
        // A path on this Mac means nothing to a remote shell, and a bundled
        // tool draws its own screen: neither is typed into by a drop.
        engine.dropPolicy = kind.isTool ? .nothing : (kind.isRemote ? .textOnly : .filesAndText)
        engine.onFocusGained = { [weak self] in
            guard let self else { return }
            WorkspaceStore.shared.noteFocused(session: self)
        }
        engine.onActivity = { [weak self] in
            // SwiftTerm makes no promise about which queue this arrives on —
            // the engine says so where it coalesces these — and everything
            // below either publishes observable state or reads an AppKit
            // view, so the hop has to happen before any of it. The event bus
            // hops on its own, which is why this was survivable before, but
            // the activity time was already being set off-thread.
            DispatchQueue.main.async {
                guard let self else { return }
                // Already debounced by the engine, so this is cheap.
                self.noteActivity()
                // A prompt redraw after `cd` is activity, so this is where a
                // directory change becomes visible in a shell with no OSC 7
                // hook.
                self.refreshDirectoryFromProcess()
                // And where a program that has just started, or just quit,
                // shows itself: it draws. Once now and once as the drawing
                // settles, because the engine passes on at most one repaint in
                // each quarter second and drops the rest rather than holding
                // the last: a page that is drawn whole just after the echo of
                // return, and then sits still — man, less — never sent one of
                // its own.
                self.refreshActiveProgram()
                self.recheckActiveProgram(after: 0.5)
                EventBus.shared.publish(APIEvent("session.activity", ["session": self.id.uuidString]))
            }
        }
        engine.onEnteredFromScreen = { [weak self] line, moment in
            // A line Tab or ↑ had changed, read off the screen: for the strip's
            // record of what was run, as a line the keys spelled out is.
            DispatchQueue.main.async {
                self?.noteProgramLine(line, at: moment)
            }
        }
        engine.onLineEdited = { [weak self] _ in
            // The keystroke path. The kernel's last answer is reused: a key
            // typed at a prompt does not change what is in front.
            DispatchQueue.main.async {
                self?.refreshActiveProgram(askKernel: false)
            }
        }
        engine.onAttention = { [weak self] attention in
            DispatchQueue.main.async {
                self?.noteAttention(attention)
            }
        }
        engine.onCommand = { [weak self] command, moment in
            // Same queue caveat as the activity callback above. `moment` was
            // read as Return was pressed, so the hop does not change it.
            DispatchQueue.main.async {
                self?.noteCommand(command, at: moment)
            }
        }
        engine.onShellMark = { [weak self] mark, output in
            // Same queue caveat as the callbacks above.
            DispatchQueue.main.async {
                self?.noteShellMark(mark, output: output)
            }
        }
        engine.onLinkActivated = { [weak self] link in
            guard let self else { return }
            EventBus.shared.publish(APIEvent("session.link", [
                "session": self.id.uuidString,
                "url": link,
            ]))
            WorkspaceStore.shared.openLinkFromTerminal(link)
        }
        engine.contextMenuActions = { [weak self] in
            self?.contextMenuActions() ?? []
        }
        engine.selectionActions = { [weak self] text in
            self?.selectionActions(for: text) ?? []
        }
        engine.onClearScrollback = { [weak self] in self?.clearCommandOutput() }
        // `activeProgram` is first worked out when the strip shows this
        // session, not here: that asks the workspace store, which may be the
        // one creating this session while it restores the last workspace.
    }

    /// What a right-click on selected text offers: for an address, to open or
    /// copy it; for a file or folder that exists on this Mac, to reveal it,
    /// open a tab there, or copy it ready to paste into a command; and, for any
    /// of it, to ask the assistant what it means. A bundled tool draws its own
    /// screen, so nothing is offered there.
    private func selectionActions(for text: String) -> [TerminalMenuAction] {
        guard !kind.isTool else { return [] }
        var items: [TerminalMenuAction] = []
        // A remote session's paths are on another machine, so none are looked
        // for here.
        let folder: String? = kind.isRemote ? nil : currentDirectory
        switch TerminalSelection.classify(text, directory: folder, exists: { FileManager.default.fileExists(atPath: $0) }) {
        case .url(let address):
            if let page = TerminalLinks.webURL(address) {
                items.append(TerminalMenuAction(title: "Open Link", modifiers: []) {
                    WorkspaceStore.shared.openLinkFromTerminal(page.absoluteString)
                })
                items.append(TerminalMenuAction(title: "Open in Default Browser", modifiers: []) {
                    NSWorkspace.shared.open(page)
                })
            }
            items.append(TerminalMenuAction(title: "Copy Link", modifiers: []) {
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(address, forType: .string)
            })
        case .path(let path):
            var isFolder: ObjCBool = false
            _ = FileManager.default.fileExists(atPath: path, isDirectory: &isFolder)
            items.append(TerminalMenuAction(title: "Reveal in Finder", modifiers: []) {
                NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: path)])
            })
            // A file opens its folder, as in the file browser: there is no `cd`
            // to a file, and the folder is where you wanted to be.
            let tabFolder = isFolder.boolValue ? path : (path as NSString).deletingLastPathComponent
            items.append(TerminalMenuAction(title: "Open in New Tab", modifiers: []) {
                WorkspaceStore.shared.newTab(directory: tabFolder)
            })
            items.append(TerminalMenuAction(title: "Copy as Quoted Path", modifiers: []) {
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(EditorCommand.quote(path), forType: .string)
            })
            // The #HEX panel refuses a folder in its own words, but offering
            // it one is offering something that cannot work.
            if !isFolder.boolValue {
                items.append(TerminalMenuAction(title: "Open in #HEX", modifiers: []) {
                    WorkspaceStore.shared.openInBytes(path: path)
                })
            }
        case .text:
            break
        }
        // The selected text itself, as its bytes: hex, Base64, hashes and the
        // rest are one "Send to…" away once Bytes has it. Left out when
        // it is more than a tool takes, rather than offered and ignored.
        let selectedBytes = Array(text.utf8)
        if WorkspaceStore.fitsByteTools(byteCount: selectedBytes.count) {
            items.append(TerminalMenuAction(title: "Send to Bytes", modifiers: []) {
                WorkspaceStore.shared.sendToByteTools(selectedBytes)
            })
        }
        // Structured text — an object or a list in JSON, YAML or TOML — as a tree.
        if let format = DataParsing.structuredFormat(of: text) {
            items.append(TerminalMenuAction(title: "Open in Data", modifiers: []) {
                WorkspaceStore.shared.openInData(text: text, title: "Selection", format: format)
            })
        }
        items.append(TerminalMenuAction(title: "Explain Selection", modifiers: []) {
            WorkspaceStore.shared.requestComposerHelp(.explainSelection, selection: text, sessionID: self.id)
        })
        return items
    }

    /// What a right-click here offers beyond copy and paste. Splitting acts on
    /// the focused pane of the selected tab, which a right-click has just made
    /// this one (as does closing it) — so it only belongs to a terminal that is a pane. A bundled
    /// tool sits in a side panel and a dock terminal in the dock; "split" there
    /// would divide something the person was not pointing at.
    private func contextMenuActions() -> [TerminalMenuAction] {
        let store = WorkspaceStore.shared
        guard !kind.isTool else { return [] }
        let history = TerminalMenuAction(title: "Session History…") { [weak self] in
            guard let self else { return }
            TerminalHistoryWindow.show(self)
        }
        guard !store.isDockSession(id) else { return [history] }
        let overrides = AppSettings.shared.shortcutOverrides
        func action(_ title: String, _ id: String, _ perform: @escaping () -> Void) -> TerminalMenuAction {
            let chord = ShortcutCatalog.resolvedChord(for: id, overrides: overrides)
            return TerminalMenuAction(title: title, key: chord?.eventKey ?? "",
                                      modifiers: chord?.appKitModifiers ?? [], perform: perform)
        }
        return [
            action("Split Right", "split.right") {
                store.splitFocusedPane(.horizontal, kind: .terminal)
            },
            action("Split Down", "split.down") {
                store.splitFocusedPane(.vertical, kind: .terminal)
            },
            action("New Tab", "tab.new") {
                store.openTab()
            },
            action("Close Pane", "pane.close") {
                store.closeFocusedPane()
            },
            history,
        ] + environmentMenuAction(store)
    }

    /// "Inspect Environment" for a shell on this Mac: the Environment panel,
    /// about this terminal. Not for a remote one, whose environment is on
    /// another machine.
    private func environmentMenuAction(_ store: WorkspaceStore) -> [TerminalMenuAction] {
        guard !isRemote else { return [] }
        let sessionID = id
        return [TerminalMenuAction(title: "Inspect Environment", modifiers: []) {
            store.focusedSessionID = sessionID
            store.openPanel(.environment)
        }]
    }

    var isRemote: Bool { kind.isRemote }

    var connection: SSHConnection? {
        guard let id = kind.connectionID else { return nil }
        return AppSettings.shared.sshConnections.first { $0.id == id }
    }

    /// The terminal drew something. Views that watch this session hear of it
    /// only when the sidebar was showing how long it had been idle, which this
    /// ends; while someone types, nothing they show changes.
    private func noteActivity(at now: Date = Date()) {
        if RelativeTime.short(since: lastActivityAt, now: now) != "now" { objectWillChange.send() }
        lastActivityAt = now
        activity.send(now)
        AutomationEngine.shared.outputArrived(session: self)
    }

    /// Records a command line, shortened for display to the program and its
    /// first argument (`EnteredLine.label`) — if it was one.
    ///
    /// The line is rebuilt from keystrokes, whatever was reading them, so it is
    /// judged by `moment`: what was true as Return was pressed. A line typed at
    /// a password prompt, into an editor or into a program on the far end of
    /// a local `ssh` is not a command and leaves the name as it was.
    private func noteCommand(_ command: String, at moment: EnteredLine.Moment) {
        // The line buffer behind this assumes a shell prompt. Inside btop or
        // superfile, Enter confirms a selection, and what was "typed" before
        // it is navigation keys — recorded, it would retitle the panel "jjk".
        guard !kind.isTool else { return }
        noteProgramLine(command, at: moment)
        guard EnteredLine.isCommand(at: moment, remote: isRemote),
              let label = EnteredLine.label(for: command) else { return }
        lastCommand = label
    }

    var displayTitle: String {
        // A title the shell set itself wins: it is the most deliberate signal
        // available, and a program that sets one is saying what it is.
        if !title.isEmpty { return title }
        if let tool = kind.tool { return tool.title }
        if let lastCommand { return lastCommand }
        if let connection { return connection.name.isEmpty ? connection.destination : connection.name }
        let component = (currentDirectory as NSString).lastPathComponent
        return component.isEmpty ? "Terminal" : component
    }

    var abbreviatedDirectory: String {
        if isRemote { return connection?.subtitle ?? currentDirectory }
        let home = NSHomeDirectory()
        if currentDirectory == home { return "~" }
        if currentDirectory.hasPrefix(home + "/") {
            return "~" + currentDirectory.dropFirst(home.count)
        }
        return currentDirectory
    }

    /// "exit 1" after a command that failed, for the sidebar. Nil after one that
    /// succeeded, while one is running, and for a shell that does not report.
    var failedCommandNote: String? {
        guard let code = lastCommandResult?.exitCode, code != 0 else { return nil }
        return "exit \(code)"
    }

    /// A mark from the shell's own hooks.
    private func noteShellMark(_ mark: ShellIntegration.Mark, output: TerminalBlockOutput?) {
        guard shellIntegrationActive else { return }
        if case .commandLine(let line) = mark {
            noteShellCommandLine(line)
            return
        }
        if case .path(let value) = mark {
            livePath = value
            livePathAt = Date()
            return
        }
        // A command starting or a prompt coming back is the moment what is in
        // front changes.
        refreshActiveProgram()
        // A command is starting: whatever the last one did is no longer the news.
        let now = Date()
        if case .commandStart = mark {
            retainInterruptedCommand(at: now)
            lastCommandResult = nil
            signedCommandLine = pendingCommandLine
            pendingCommandLine = nil
        }
        guard let finished = commandTracker.handle(mark, at: now) else {
            if case .promptStart = mark {
                retainInterruptedCommand(at: now)
                pendingCommandLine = nil
            }
            return
        }
        lastCommandResult = CommandResult(exitCode: finished.exitCode, seconds: finished.seconds, finishedAt: now)
        if finished.seconds != nil,
           var block = ShellIntegration.CommandBlock(signedLine: signedCommandLine, finish: finished, at: now) {
            block.output = output?.text
            block.outputTruncated = output?.truncated ?? false
            commandBlocks = resourceBudget.retaining([block] + commandBlocks)
        }
        announceIfLong(finished)
        // The status and how long it took — never the command line, which
        // stays where a typed line stays.
        var data: [String: Any] = ["session": id.uuidString, "exitCode": finished.exitCode ?? -1]
        if let seconds = finished.seconds { data["seconds"] = seconds }
        EventBus.shared.publish(APIEvent("session.command.finished", data))
        AutomationEngine.shared.commandFinished(
            session: self,
            exitCode: finished.exitCode,
            seconds: finished.seconds,
            commandLine: signedCommandLine
        )
        signedCommandLine = nil
    }

    private func retainInterruptedCommand(at date: Date) {
        defer { signedCommandLine = nil }
        guard let block = ShellIntegration.CommandBlock(
            signedLine: signedCommandLine, finish: .init(exitCode: nil, seconds: nil), at: date
        ) else { return }
        commandBlocks = resourceBudget.retaining([block] + commandBlocks)
    }

    func toggleBookmark(_ block: ShellIntegration.CommandBlock) {
        if blockBookmarks.contains(where: { $0.id == block.id }) {
            removeBookmark(block.id)
        } else {
            guard commandBlocks.contains(where: { $0.id == block.id }), blockBookmarks.count < 100 else { return }
            blockBookmarks.append(.init(id: block.id, title: block.preview))
        }
    }

    func removeBookmark(_ id: UUID) {
        blockBookmarks.removeAll { $0.id == id }
    }

    func setResourceBudget(_ budget: TerminalResourceBudget) {
        guard budget != resourceBudget else { return }
        resourceBudget = budget
        engine.setScrollbackLimit(budget.scrollbackLines ?? max(100, AppSettings.shared.scrollbackLines))
        commandBlocks = budget.retaining(commandBlocks)
    }

    func clearCommandOutput() {
        commandBlocks = commandBlocks.map { value in
            var block = value
            block.output = nil
            return block
        }
    }

    /// The command zsh is about to run, as its own hook reports it (the first
    /// line, as typed). Exact where the keys were not — Tab finished a word, ↑
    /// brought a command back — and only ever a line the shell itself runs, so
    /// never one read by a program it started. It comes just after the Return
    /// that entered it, so it has the last word on that command: the record of
    /// what was run, for the quick reference, and the tab's name, by the same
    /// rule as a typed line — not one that starts with a space. Never kept
    /// anywhere a typed line is not.
    private func noteShellCommandLine(_ line: String) {
        programLine = line
        pendingCommandLine = line
        if let label = EnteredLine.label(for: line) { lastCommand = label }
    }

    /// Says so when a command that ran for a long time ends where nobody is
    /// looking — by the same route as a bell, so it follows Settings → Terminal →
    /// Notifications (off, in-app marks, or system banners as well).
    private func announceIfLong(_ finished: ShellIntegration.Finished) {
        let settings = AppSettings.shared
        guard settings.notifyLongCommands,
              let seconds = finished.seconds,
              seconds >= Double(settings.longCommandSeconds) else { return }
        // A command finishing in the pane you are watching needs no announcing.
        guard !(WorkspaceStore.shared.focusedSessionID == id && NSApp.isActive) else { return }
        noteAttention(.osc777(
            title: "\(lastCommand ?? "Command") finished",
            body: ShellIntegration.summary(exitCode: finished.exitCode, seconds: seconds)
        ))
    }

    // MARK: Quick reference (see `ActiveProgram`)

    /// Whether the quick reference strip is describing this terminal: it is
    /// switched on, and this is the focused one. Only then is what is in front
    /// kept up to date — a build printing away in a background tab has no one
    /// reading its keys — and the strip asks again when focus arrives.
    private var quickReferenceWatches: Bool {
        AppSettings.shared.showQuickReference && WorkspaceStore.shared.focusedSession === self
    }

    /// Works out again what is in front of this terminal. Two sysctls when the
    /// kernel is asked, and nothing published unless the answer changed.
    func refreshActiveProgram(askKernel: Bool = true) {
        guard quickReferenceWatches else { return }
        if askKernel {
            // Only a shell on this Mac: a remote session's child is ssh, and a
            // tool's is the tool.
            lastForeground = (isRemote || kind.isTool || !isRunning) ? nil : engine.foregroundGroup(reusing: lastForeground)
            if let client = lastForeground?.tmux { askTmux(client) }
        }
        if lastForeground?.tmux == nil { tmuxPaneCommand = nil }
        noteHiddenShell()
        var signals = ActiveProgram.Signals()
        signals.foreground = lastForeground?.names
        signals.foregroundParent = lastForeground?.parent
        signals.foregroundArguments = lastForeground?.arguments
        signals.tmuxPaneCommand = tmuxPaneCommand
        signals.hiddenShell = hiddenShellGroup?.kind
        signals.alternateScreen = engine.isAlternateScreen
        signals.isRemote = isRemote
        signals.tool = kind.tool?.rawValue
        signals.lastCommandLine = programLine
        signals.typedLine = kind.isTool ? nil : engine.typedLine
        signals.title = title
        let resolved = ActiveProgram.resolve(signals)
        if resolved != activeProgram { activeProgram = resolved }
        if case .program(.screen, _, _) = resolved, !isRemote { readScreenEscapeIfDue() }
    }

    /// Decides, for a group just come to the front, whether it is a shell the
    /// kernel cannot see into, by the line that started it — and keeps a yes
    /// for as long as that group stays in front, since a line typed into the
    /// shell soon takes that one's place. A no is asked again: the line may
    /// not have been kept yet when the group was first seen.
    private func noteHiddenShell() {
        guard let group = lastForeground, group.id != 0, let leader = group.names.first else {
            hiddenShellGroup = nil
            return
        }
        if let known = hiddenShellGroup, known.id == group.id, known.kind != nil { return }
        hiddenShellGroup = (group.id, ActiveProgram.hiddenShell(leader: leader, line: programLine))
    }

    /// Asks tmux, on this Mac, what the pane in front runs and which prefix is
    /// set — at most once a second, with one more look once that second is up,
    /// so a pane changed in a burst of drawing is still caught.
    private func askTmux(_ client: ActiveProgram.TmuxClient) {
        guard !tmuxAsking, let terminal = engine.terminalDevicePath else { return }
        if let asked = tmuxAskedAt, Date().timeIntervalSince(asked) < 1 {
            if tmuxAskLater == nil {
                let work = DispatchWorkItem { [weak self] in
                    self?.tmuxAskLater = nil
                    self?.refreshActiveProgram()
                }
                tmuxAskLater = work
                DispatchQueue.main.asyncAfter(deadline: .now() + 1, execute: work)
            }
            return
        }
        tmuxAsking = true
        tmuxAskedAt = Date()
        TmuxQuery.ask(client, terminal: terminal) { [weak self] answer in
            guard let self else { return }
            self.tmuxAsking = false
            if answer?.prefix != self.tmuxPrefix { self.tmuxPrefix = answer?.prefix }
            guard answer?.paneCommand != self.tmuxPaneCommand else { return }
            self.tmuxPaneCommand = answer?.paneCommand
            self.refreshActiveProgram(askKernel: false)
        }
    }

    /// The command key ~/.screenrc sets, read again no more than every half
    /// minute while screen is in front. Over ssh the far end's is not
    /// readable, and screen's own ⌃A is shown.
    private func readScreenEscapeIfDue() {
        if let read = screenrcReadAt, Date().timeIntervalSince(read) < 30 { return }
        screenrcReadAt = Date()
        let path = (NSHomeDirectory() as NSString).appendingPathComponent(".screenrc")
        let escape = (try? String(contentsOfFile: path, encoding: .utf8)).flatMap(ActiveProgram.screenEscape(fromScreenrc:))
        if escape != screenEscape { screenEscape = escape }
    }

    /// Keeps a command line given at a prompt, for `ActiveProgram` to see past
    /// `sudo` and across ssh. Judged by what was in front as return was
    /// pressed — the program it starts may already be running by now — so a
    /// line typed into a program is never taken for a command. Two readings
    /// of that must agree: the strip's last look (`activeProgram`), and
    /// `moment`, read as the Return was pressed (see `EnteredLine`), which
    /// does not depend on the strip having looked since the program started.
    private func noteProgramLine(_ command: String, at moment: EnteredLine.Moment) {
        guard quickReferenceWatches else { return }
        // A shell the kernel cannot see into — ssh typed here, a container's,
        // sudo -i's — has ssh, docker or sudo in front as far as the kernel can
        // say, so only what this Mac can still see decides: not a password
        // being read, not a full-screen program. A line kept that way is only
        // ever used if it names a program the strip lists, never shown.
        let hidden = hiddenShellGroup?.kind != nil && hiddenShellGroup?.id == lastForeground?.id
        switch activeProgram {
        case .shell(let farEnd) where farEnd || hidden || isRemote:
            if EnteredLine.isCommand(at: moment, remote: true) { programLine = command }
        case .typing where hidden || isRemote:
            if EnteredLine.isCommand(at: moment, remote: true) { programLine = command }
        case .shell, .typing:
            if EnteredLine.isCommand(at: moment, remote: false) { programLine = command }
        case .program, .running: break
        }
        // What a command starts may print nothing at first — `sleep 30` — so
        // look again a moment after return rather than wait for it to draw.
        recheckActiveProgram(after: 0.3)
    }

    /// Asks again after `delay`, replacing a look already waiting: one look
    /// once things have settled, however much was drawn before then.
    private func recheckActiveProgram(after delay: TimeInterval) {
        guard quickReferenceWatches else { return }
        programRecheck?.cancel()
        let work = DispatchWorkItem { [weak self] in self?.refreshActiveProgram() }
        programRecheck = work
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: work)
    }

    /// Types what a quick reference key sends — if what it was shown for is
    /// still what is in front. The strip can be a moment behind a program that
    /// has just quit, and keys meant for Vim must not land at the shell.
    /// Returns whether anything was typed.
    @discardableResult
    func typeProgramKeys(_ text: String, expecting program: ActiveProgram) -> Bool {
        refreshActiveProgram()
        guard isRunning, !text.isEmpty, activeProgram == program else { return false }
        send(text: text)
        engine.takeFocus()
        return true
    }

    var connectionPresentation: ConnectionPresentation? {
        guard isRemote else { return nil }
        if localNetworkBlocked { return .denied }
        if let plan = reconnectPlan { return plan.waitingForNetwork ? .offline : .retrying }
        if launchError != nil || endProblem != nil { return .failed }
        // A running PTY proves the client started. Authentication can still be pending.
        if isRunning { return .unknown }
        if awaitingImportAnswer || awaitingAgentAnswer { return .awaitingApproval }
        return hasStarted ? .disconnected : .unknown
    }

    /// Short status for the sidebar: nil while healthy.
    var statusNote: String? {
        if launchError != nil { return "failed" }
        if hasStarted && !isRunning { return isRemote ? "disconnected" : "exited" }
        return nil
    }

    func startIfNeeded() {
        guard !hasStarted else { return }
        hasStarted = true
        startedAt = Date()
        launch()
    }

    /// Re-runs the session in place — the natural action after a remote
    /// connection drops or a launch failed.
    func reconnect() {
        guard !isRunning else { return }
        cancelAutoReconnect()
        reconnectAttempts = 0
        endedByUser = false
        launch()
    }

    /// Stops a reconnect that is counting down, from its banner.
    func stopAutoReconnect() {
        guard reconnectPlan != nil else { return }
        cancelAutoReconnect()
        reconnectAttempts = 0
        reconnectNote = "Automatic reconnecting was stopped."
    }

    /// `agentApproved` is nil on the first call. A connection set to ask whether
    /// to forward the agent puts the question and comes back here with the
    /// answer; anything else carries straight on.
    private func launch(agentApproved: Bool? = nil, unattended: Bool = false) {
        let settings = AppSettings.shared
        reconnectNote = nil
        localNetworkBlocked = false
        endProblem = nil
        // Watching from the first remote launch, so that when one drops it is
        // already known whether there is a network to reconnect over.
        if isRemote { NetworkWatch.shared.start() }
        // A host from an imported snapshot asks before anything else about the
        // connection, the agent included: whether to make it at all.
        if let connection = connectionAwaitingConfirmation(settings) {
            guard !awaitingImportAnswer else { return }
            awaitingImportAnswer = true
            ImportedHostPrompt.ask(about: connection.id) { [weak self] confirmed in
                guard let self else { return }
                self.awaitingImportAnswer = false
                // Closed while its question waited its turn: nothing to start.
                guard !self.endedByUser else { return }
                if confirmed {
                    self.launch(agentApproved: agentApproved, unattended: unattended)
                } else {
                    self.launchError = ImportedHostPrompt.declinedNote
                }
            }
            return
        }
        if agentApproved == nil, let connection = connectionThatAsksAboutAgent(settings) {
            guard !awaitingAgentAnswer else { return }
            awaitingAgentAnswer = true
            AgentForwardingPrompt.ask(for: connection) { [weak self] approved in
                guard let self else { return }
                self.awaitingAgentAnswer = false
                self.launch(agentApproved: approved)
            }
            return
        }
        switch SessionLaunch.configuration(
            for: kind,
            settings: settings,
            directory: isRemote ? nil : currentDirectory,
            shellOverride: shellOverride,
            controlPath: controlPath ?? sharedPathForSharing(settings),
            agentApproved: agentApproved ?? false,
            unattended: unattended,
            profile: settings.profile(withID: profileID)
        ) {
        case .success(let configuration):
            launchError = nil
            shellIntegrationActive = configuration.shellIntegration
            commandTracker = ShellIntegration.CommandTracker()
            signedCommandLine = nil
            pendingCommandLine = nil
            commandBlocks = []
            lastCommandResult = nil
            // Before ssh connects, so macOS has its question up — if it still
            // has one to ask — rather than refusing the connection unasked.
            if let connection, LocalNetwork.isLocal(host: connection.host) {
                LocalNetworkPermission.ask()
            }
            launchedForwards = connection?.transport == .ssh ? connection?.forwards.filter(\.isValid) ?? [] : []
            engine.start(configuration)
            launchedAt = Date()
            isRunning = true
            lastExitCode = nil
            noteActivity()
            EventBus.shared.publish(APIEvent("session.started", [
                "session": id.uuidString,
                "remote": isRemote,
                "directory": currentDirectory,
            ]))
            if !isRemote { refreshGitBranch() }
        case .failure(let error):
            launchError = error.localizedDescription
            isRunning = false
        }
    }

    /// Where this tab's ssh should listen so the file browser, the port scan and
    /// the forwards can use its sign-in, when sharing is on (Settings →
    /// Connections) or Remote Ports is, and nothing else decided it.
    ///
    /// Only for an ssh connection, and only when the socket can be made
    /// privately (`SSHControlSocket.prepare` says so); otherwise the tab is
    /// exactly what it was. The file browser, the scan and the forwards sign in
    /// with a key or the agent without it, so this only matters for a host that
    /// wants a password: signed in to once in a tab, the rest ride on it.
    private func sharedPathForSharing(_ settings: AppSettings) -> String? {
        guard settings.shareSignInWithFiles || settings.showRemotePorts,
              case .remote(let id) = kind,
              let connection = settings.sshConnections.first(where: { $0.id == id }),
              connection.transport == .ssh,
              case .master(let path) = SSHControlSocket.prepare(for: connection, base: NSTemporaryDirectory())
        else { return nil }
        return path
    }

    /// The saved connection this session is for, when it came in an imported
    /// snapshot and nobody on this Mac has chosen to connect to it yet. Not one
    /// that would be refused anyway — no address, or one that cannot go on a
    /// command line — where the refusal says what to fix, and the question
    /// waits for a connection that can be made.
    private func connectionAwaitingConfirmation(_ settings: AppSettings) -> SSHConnection? {
        guard case .remote(let id) = kind,
              let connection = settings.sshConnections.first(where: { $0.id == id }),
              connection.confirmBeforeConnecting,
              connection.hasHost,
              connection.connectionRefusal == nil else { return nil }
        return connection
    }

    /// The saved connection this session is for, when it is an ssh one set to
    /// ask before the agent is forwarded. mosh and a custom command do not take
    /// ssh's `-A`, so there is nothing to ask about for them.
    private func connectionThatAsksAboutAgent(_ settings: AppSettings) -> SSHConnection? {
        guard case .remote(let id) = kind,
              let connection = settings.sshConnections.first(where: { $0.id == id }),
              connection.transport == .ssh,
              connection.agentForwarding.needsAnswer else { return nil }
        return connection
    }

    func send(text: String) {
        engine.send(text: text)
    }

    /// Visible screen contents, used by the local API's capture command.
    func captureVisibleText() -> String {
        engine.captureVisibleText()
    }

    /// Scrollback plus screen, saved when a session closes so Recents can
    /// show it again.
    func captureScrollback(maxBytes: Int) -> String {
        engine.captureScrollback(maxBytes: maxBytes)
    }

    /// Paints a previous session's contents into this one, above its own
    /// prompt. Nothing is sent to the shell — this is a record, not a replay.
    func displayRestored(_ transcript: String) {
        guard !transcript.isEmpty else { return }
        engine.display(text: transcript)
        engine.display(text: "\r\n\u{1B}[2m— end of restored session —\u{1B}[0m\r\n")
    }

    /// How see-through this terminal's background is. A bundled tool is always
    /// solid: it sits in a side panel that paints an opaque surface of its own,
    /// so a translucent terminal there would only tint that surface — and
    /// btop and superfile are drawn for a background of a known colour.
    private func effectiveBackgroundOpacity(_ settings: AppSettings) -> Double {
        kind.isTool ? 1 : BackgroundOpacity.clamped(settings.backgroundOpacity)
    }

    /// The profile whose theme and font this terminal is drawn with: the one a
    /// local shell was opened with, or the one a saved host is set to use. Nil
    /// when there is none, it has been deleted, or this is a bundled tool.
    private func appearanceProfile(_ settings: AppSettings) -> TerminalProfile? {
        if kind.isTool { return nil }
        if let connectionID = kind.connectionID {
            let host = settings.sshConnections.first { $0.id == connectionID }
            return settings.profile(withID: host?.profileID)
        }
        return settings.profile(withID: profileID)
    }

    /// Pushes font, colors, ANSI palette, and the GPU renderer preference
    /// into the engine. Safe to call on every SwiftUI update — the engine
    /// ignores values that haven't changed.
    /// Pushes theme, font and rendering settings into the engine.
    ///
    /// Called from `TerminalHostView.updateNSView`, which SwiftUI runs on
    /// every layout pass — so this runs on every frame of a window resize, a
    /// panel drag, or a split seam being moved, once per visible terminal.
    /// Unguarded it did real work each time: constructing an `NSFont`,
    /// rebuilding the full colour palette, and re-asking SwiftTerm about Metal.
    /// That is what made resizing feel heavy. The inputs are cheap to compare,
    /// so compare them and do nothing when a redraw is just a redraw.
    func applyStyling(settings: AppSettings, darkMode: Bool) {
        // A profile's own theme and font, where it made a choice; otherwise
        // the settings. A bundled tool has no profile.
        let look = TerminalProfile.appearance(
            of: appearanceProfile(settings),
            themeID: settings.terminalThemeID,
            fontName: settings.terminalFontName,
            fontSize: settings.terminalFontSize
        )
        let inputs = StylingInputs(
            themeID: look.themeID,
            appThemeID: settings.appThemeID,
            darkMode: darkMode,
            fontName: look.fontName,
            fontSize: look.fontSize,
            backgroundOpacity: effectiveBackgroundOpacity(settings),
            gpuRequested: settings.useGPURendering,
            cursorStyleTag: settings.cursorStyleTag,
            cursorColorHex: settings.cursorColorHex,
            cursorTextColorHex: settings.cursorTextColorHex,
            selectionColorHex: settings.selectionColorHex,
            boldAsBright: settings.boldAsBright,
            optionAsMeta: settings.optionAsMeta,
            lineSpacing: settings.terminalLineSpacing
        )
        guard inputs != appliedStyling else { return }
        appliedStyling = inputs

        let theme = settings.resolvedTerminalTheme(id: look.themeID, darkMode: darkMode)
        engine.applyPalette(theme.palette)
        engine.apply(TerminalAppearance(
            font: settings.resolvedTerminalFont(name: look.fontName, size: look.fontSize),
            background: theme.backgroundColor,
            foreground: theme.foregroundColor,
            backgroundAlpha: CGFloat(inputs.backgroundOpacity),
            // A bundled tool draws its own colours and keeps its own cursor.
            cursorColor: kind.isTool ? nil : settings.colorOverride(inputs.cursorColorHex),
            cursorTextColor: kind.isTool ? nil : settings.colorOverride(inputs.cursorTextColorHex),
            selectionColor: settings.colorOverride(inputs.selectionColorHex),
            boldAsBright: inputs.boldAsBright,
            // A bundled tool keeps the keyboard it was built against.
            optionAsMeta: kind.isTool ? true : inputs.optionAsMeta,
            lineSpacing: kind.isTool ? 1 : CGFloat(inputs.lineSpacing)
        ))
        let active = engine.setGPUAcceleration(settings.useGPURendering)
        // Published a turn later: this is called from `updateNSView`, which runs
        // inside a SwiftUI view update, where changing observable state is
        // logged as a fault ("Publishing changes from within view updates").
        if isGPUAccelerated != active {
            DispatchQueue.main.async { [weak self] in
                guard let self, self.isGPUAccelerated != active else { return }
                self.isGPUAccelerated = active
            }
        }
        // A bundled tool keeps the cursor it asks for.
        if !kind.isTool {
            engine.applyCursor(styleTag: settings.cursorStyleTag)
        }
        // A bundled tool follows the palette the terminal just took on —
        // a theme picked in Settings, or the switch to or from dark mode.
        if let tool = kind.tool, ToolTheming.follow(theme, tool: tool) {
            reloadToolTheme()
        }
    }

    /// Tells a running btop to reread the theme `ToolTheming` just rewrote.
    /// superfile draws in the terminal's palette, so it has already changed
    /// and needs nothing.
    ///
    /// SIGUSR2's default action is to terminate, and btop installs its
    /// handler a moment after it starts. A theme change inside that moment —
    /// dark mode switching as the panel opens — would kill btop instead of
    /// restyling it, so the signal waits until btop has run for two seconds.
    private func reloadToolTheme() {
        guard kind.tool == .btop, isRunning else { return }
        let pid = engine.shellPID
        guard pid > 0 else { return }
        let settle: TimeInterval = 2
        let running = launchedAt.map { Date().timeIntervalSince($0) } ?? settle
        DispatchQueue.main.asyncAfter(deadline: .now() + max(0, settle - running)) { [weak self] in
            // Still the same btop: not quit, and not restarted since.
            guard let self, self.isRunning, self.engine.shellPID == pid else { return }
            kill(pid, SIGUSR2)
        }
    }

    func terminate() {
        recording.stop()
        // Before the guard: a tab closed while it waits to reconnect must not.
        endedByUser = true
        NetworkHealth.shared.sessionClosed(id)
        cancelAutoReconnect()
        guard hasStarted, isRunning else { return }
        engine.terminate()
        isRunning = false
    }

    // MARK: Automatic reconnect

    /// Called when the process has ended. Starts it again after a wait if
    /// `AutoReconnect` says so; every rule about when not to is there.
    private func considerAutoReconnect(terminationStatus: Int32?, ranFor: TimeInterval) {
        // One already waiting is the answer to this end too.
        guard reconnectPlan == nil else { return }
        guard AppSettings.shared.autoReconnect, !endedByUser,
              let connection, AutoReconnect.isEligible(connection) else {
            reconnectAttempts = 0
            return
        }
        // What ssh printed last says whether a retry could work.
        let tail = AutoReconnect.tail(of: engine.captureScrollback(maxBytes: 4_096))
        let decision = AutoReconnect.decide(
            terminationStatus: terminationStatus,
            ranFor: ranFor,
            attemptsSoFar: reconnectAttempts,
            cause: AutoReconnect.cause(ofOutput: tail, connection: connection),
            jitterSample: Double.random(in: 0..<1)
        )
        switch decision {
        case .retry(let delay, let attempt):
            NetworkHealth.shared.reconnectWaiting(id)
            reconnectAttempts = attempt
            reconnectNote = nil
            if NetworkWatch.shared.isOnline {
                scheduleAutoReconnect(after: delay, attempt: attempt)
            } else {
                holdForNetwork(attempt: attempt)
            }
        case .stop(let reason):
            reconnectAttempts = 0
            reconnectNote = reason.note
        }
    }

    /// Try number `attempt` starts after `delay`, unless the network comes back
    /// first and brings it forward (`networkMayHaveReturned`).
    private func scheduleAutoReconnect(after delay: TimeInterval, attempt: Int) {
        reconnectWork?.cancel()
        reconnectPlan = ReconnectPlan(
            attempt: attempt,
            total: AutoReconnect.standard.maxAttempts,
            at: Date().addingTimeInterval(delay)
        )
        watchNetwork()
        let work = DispatchWorkItem { [weak self] in self?.runAutoReconnect() }
        reconnectWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: work)
    }

    /// Try number `attempt` waits for a network to make it over: a try made
    /// with none could not work, and would use up one of the few there are.
    private func holdForNetwork(attempt: Int) {
        reconnectWork?.cancel()
        reconnectWork = nil
        reconnectPlan = ReconnectPlan(
            attempt: attempt,
            total: AutoReconnect.standard.maxAttempts,
            at: Date(),
            waitingForNetwork: true
        )
        watchNetwork()
    }

    private func watchNetwork() {
        guard networkSubscription == nil else { return }
        networkSubscription = NotificationCenter.default
            .publisher(for: NetworkWatch.mayReconnect)
            .sink { [weak self] _ in self?.networkMayHaveReturned() }
    }

    /// There is a network again, a different one, or the Mac has woken: a try
    /// that is waiting starts within a few seconds rather than when its wait
    /// would have ended. It is still the same try, counted the same way.
    private func networkMayHaveReturned() {
        guard let plan = reconnectPlan, !isRunning, !endedByUser else { return }
        let remaining: TimeInterval? = plan.waitingForNetwork ? nil : max(0, plan.at.timeIntervalSinceNow)
        let delay = AutoReconnect.waitAfterNetworkReturns(remaining: remaining, jitterSample: Double.random(in: 0..<1))
        scheduleAutoReconnect(after: delay, attempt: plan.attempt)
    }

    /// The wait is over. Checked again because the person may have turned it
    /// off, closed the tab or reconnected by hand in the meantime — and the
    /// network may have gone, in which case the try waits for it.
    private func runAutoReconnect() {
        reconnectWork = nil
        guard let plan = reconnectPlan else { return }
        guard NetworkWatch.shared.isOnline else {
            holdForNetwork(attempt: plan.attempt)
            return
        }
        reconnectPlan = nil
        guard !isRunning, !endedByUser, AppSettings.shared.autoReconnect,
              let connection, AutoReconnect.isEligible(connection) else { return }
        // `agentApproved` is given, so nothing is asked; a connection that asks
        // is not eligible, and was checked again just above.
        launch(agentApproved: false, unattended: true)
    }

    private func cancelAutoReconnect() {
        reconnectWork?.cancel()
        reconnectWork = nil
        reconnectPlan = nil
    }

    // MARK: Attention

    /// Marks this session as needing attention and publishes `session.attention`.
    ///
    /// Identical repeats within ~1s are coalesced so a ringing bell cannot
    /// flood the bus, but a genuinely different message is reported straight
    /// away rather than being swallowed by an unrelated bell a moment earlier.
    func noteAttention(_ attention: TerminalAttention) {
        // Off means off, for the mark, the bus and the banner alike.
        // Publishing regardless meant a user who had turned pane attention off
        // still saw every bell — and every OSC title and body — on
        // `iterminalctl subscribe events=*`.
        let mode = AttentionSettings.shared.mode
        guard mode != .off else { return }
        // Rules about attention follow the same switch: off means off for them
        // too. A rule's own banner, which arrives here, does not count (see
        // `AutomationEngine.acting`).
        AutomationEngine.shared.attention(session: self)

        let focused = WorkspaceStore.shared.focusedSessionID == id

        // Two separate questions, and the mark answers the one the debounce
        // does not.
        //
        // Pane focus alone is not "the user can see this": a tab with a single
        // pane always holds focus, so a backgrounded app left the headline
        // case — build finishes while you are in another app — marking
        // nothing at all. This is the same test the system banner already
        // applies; the two disagreeing is what made a banner fire with no
        // matching sidebar mark.
        //
        // The mark is also set before the debounce, not after. It is an
        // idempotent flag rather than an event, so throttling it gains
        // nothing, and setting it afterwards meant a pane ringing faster than
        // once a second was never marked at all.
        if !focused || !NSApp.isActive {
            needsAttention = true
        }

        // Only the event and the banner are throttled. The window is not
        // extended by a repeat, so a pane that keeps ringing keeps reporting
        // about once a second instead of falling silent after the first.
        let now = Date()
        let fingerprint = attentionFingerprint(attention)
        if now.timeIntervalSince(lastAttentionAt) < 1.0,
           lastAttentionFingerprint == fingerprint {
            return
        }
        lastAttentionAt = now
        lastAttentionFingerprint = fingerprint

        var data: [String: Any] = [
            "session": id.uuidString,
            "kind": attention.kindName,
            "focused": focused,
        ]
        if let title = attention.title { data["title"] = title }
        if let body = attention.body { data["body"] = body }
        EventBus.shared.publish(APIEvent("session.attention", data))

        // Checked here, not only inside maybeNotify: touching `.shared` builds
        // a UNUserNotificationCenter, which raises in a process without a
        // valid bundle and signature. Behind the guard it is only ever built
        // when the user has actually asked for system banners.
        if mode == .inAppAndSystem {
            AttentionNotifier.shared.maybeNotify(attention, session: self, sessionFocused: focused)
        }
    }

    // MARK: Environment (see `ProcessEnvironment`)

    /// The environment this terminal's shell started with, for a shell on this
    /// Mac. Nil for a remote one — its far end is out of the kernel's sight — a
    /// tool, or a shell that has gone.
    func startEnvironment() -> [(name: String, value: String)]? {
        guard !isRemote, !kind.isTool, isRunning else { return nil }
        return ForegroundProcess.environment(of: engine.shellPID)
    }

    /// The program in front of the shell, and the environment it started with —
    /// which, unlike the shell's, has everything the shell had exported by then.
    /// Nil at a prompt, and for a remote terminal or a tool.
    func foregroundEnvironment() -> (program: String, variables: [(name: String, value: String)])? {
        guard !isRemote, !kind.isTool, isRunning,
              let group = engine.foregroundGroup(reusing: nil), group.id > 0, let leader = group.names.first,
              let variables = ForegroundProcess.environment(of: group.id) else { return nil }
        return (leader, variables)
    }

    /// Marks this terminal in the sidebar for an automation, quietly: no banner,
    /// no event, and — as for a bell — not while the person is looking at it.
    func markForAutomation() {
        let focused = WorkspaceStore.shared.focusedSessionID == id
        if !focused || !NSApp.isActive {
            needsAttention = true
        }
    }

    /// Clears the sidebar attention mark once the user is looking at this pane.
    func clearAttention() {
        guard needsAttention || lastAttentionFingerprint != nil else { return }
        needsAttention = false
        // Reset debounce so a new bell/OSC after the user leaves this pane is
        // not swallowed by the previous attention's 1s window.
        lastAttentionAt = .distantPast
        lastAttentionFingerprint = nil
    }

    private func attentionFingerprint(_ attention: TerminalAttention) -> String {
        switch attention {
        case .bell:
            return "bell"
        case .osc9(let message):
            return "osc9:" + message
        case .osc777(let title, let body):
            return "osc777:" + (title ?? "") + "|" + (body ?? "")
        }
    }

    // MARK: Git metadata

    private func refreshGitBranch() {
        let directory = currentDirectory
        DispatchQueue.global(qos: .utility).async { [weak self] in
            let branch = Self.gitBranch(startingAt: directory)
            DispatchQueue.main.async {
                self?.gitBranch = branch
            }
        }
    }

    /// Walks up from `path` looking for a git directory; returns the branch
    /// name, a short SHA when detached, or nil outside a repository.
    static func gitBranch(startingAt path: String) -> String? {
        var url = URL(fileURLWithPath: path)
        for _ in 0..<16 {
            if let gitDirectory = resolveGitDirectory(url.appendingPathComponent(".git")),
               let contents = try? String(contentsOf: gitDirectory.appendingPathComponent("HEAD"), encoding: .utf8) {
                let trimmed = contents.trimmingCharacters(in: .whitespacesAndNewlines)
                let refPrefix = "ref: refs/heads/"
                if trimmed.hasPrefix(refPrefix) {
                    return String(trimmed.dropFirst(refPrefix.count))
                }
                return String(trimmed.prefix(7))
            }
            if url.path == "/" { break }
            url.deleteLastPathComponent()
        }
        return nil
    }

    /// `.git` is a directory in an ordinary clone, but a *file* containing
    /// `gitdir: <path>` inside linked worktrees and submodules — follow that
    /// pointer so branch detection works in both layouts.
    private static func resolveGitDirectory(_ dotGit: URL) -> URL? {
        var isDirectory: ObjCBool = false
        guard FileManager.default.fileExists(atPath: dotGit.path, isDirectory: &isDirectory) else {
            return nil
        }
        if isDirectory.boolValue { return dotGit }

        guard let contents = try? String(contentsOf: dotGit, encoding: .utf8) else { return nil }
        let prefix = "gitdir:"
        for line in contents.split(separator: "\n") {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            guard trimmed.hasPrefix(prefix) else { continue }
            let target = trimmed.dropFirst(prefix.count).trimmingCharacters(in: .whitespaces)
            guard !target.isEmpty else { continue }
            if target.hasPrefix("/") {
                return URL(fileURLWithPath: target)
            }
            return URL(fileURLWithPath: target, relativeTo: dotGit.deletingLastPathComponent())
                .standardizedFileURL
        }
        return nil
    }
}

extension TerminalSession: TerminalEngineDelegate {
    func engineTitleChanged(_ title: String) {
        self.title = title
        EventBus.shared.publish(APIEvent("session.title", [
            "session": id.uuidString,
            "title": title,
        ]))
        // On the far end of ssh, a title is one of the few things that names
        // the program running there.
        refreshActiveProgram(askKernel: false)
    }

    /// Re-reads the shell's working directory from the kernel.
    ///
    /// Only meaningful for local sessions: a remote session's local child is
    /// `ssh`, whose working directory is this Mac's and says nothing about
    /// where you are on the far end. Those still depend on OSC 7.
    func refreshDirectoryFromProcess() {
        guard !isRemote, isRunning else { return }
        guard let path = ProcessDirectory.path(forPID: engine.shellPID),
              path != currentDirectory else { return }
        applyDirectory(path)
    }

    func engineDirectoryChanged(_ directory: String?) {
        guard let directory else { return }
        // OSC 7 reports a file:// URL; fall back to a plain path.
        let path: String
        if directory.hasPrefix("file://"), let url = URL(string: directory) {
            path = url.path
        } else {
            path = directory
        }
        guard !path.isEmpty, path != currentDirectory else { return }
        applyDirectory(path)
    }

    /// Shared by both routes into a directory change — the OSC 7 escape a
    /// cooperating shell emits, and the kernel read that covers every shell
    /// that doesn't.
    private func applyDirectory(_ path: String) {
        currentDirectory = path
        if !isRemote { refreshGitBranch() }
        EventBus.shared.publish(APIEvent("session.directory", [
            "session": id.uuidString,
            "directory": path,
        ]))
        WorkspaceStore.shared.scheduleSave()
    }

    func engineProcessTerminated(exitCode: Int32?) {
        isRunning = false
        if isRemote { TunnelManager.shared.reapClosedSharedTunnels() }
        retainInterruptedCommand(at: Date())
        recording.stop()
        refreshActiveProgram()
        // What the engine hands over is the raw wait status; what is shown and
        // published is the exit code, as a shell's `$?` has it.
        let code = ExitStatus.code(fromWaitStatus: exitCode)
        lastExitCode = code
        EventBus.shared.publish(APIEvent("session.exited", [
            "session": id.uuidString,
            "exitCode": code ?? -1,
            "remote": isRemote,
        ]))
        AutomationEngine.shared.sessionEnded(session: self, exitCode: code)
        // The last of what ssh printed is still on its way from the pty, and the
        // decision reads it, so the decision waits a moment for it.
        let launched = launchedAt
        let ranFor = launched.map { Date().timeIntervalSince($0) } ?? 0
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { [weak self] in
            // Not if it has been started again, or ended, in that moment.
            guard let self, !self.isRunning, self.launchedAt == launched else { return }
            self.considerAutoReconnect(terminationStatus: exitCode, ranFor: ranFor)
            self.noteLocalNetworkBlock(terminationStatus: exitCode)
            self.noteEndProblem(terminationStatus: exitCode, ranFor: ranFor)
        }
    }

    /// Names on the banner what ssh said went wrong, when it said more than
    /// that the session ended (see `TabConnectionProblem`). Not while a
    /// reconnect is waiting — that banner counts down — nor over the Local
    /// Network note, which says the same thing more exactly for that case.
    private func noteEndProblem(terminationStatus: Int32?, ranFor: TimeInterval) {
        guard reconnectPlan == nil, !localNetworkBlocked, !endedByUser, let connection else { return }
        let tail = AutoReconnect.tail(of: engine.captureScrollback(maxBytes: 4_096))
        endProblem = TabConnectionProblem.diagnose(
            tail: tail,
            connection: connection,
            terminationStatus: terminationStatus,
            ranFor: ranFor
        )
    }

    /// Says on the banner when ssh could not reach a host on the local network,
    /// since the likeliest reason is one only System Settings can change. Not
    /// while a reconnect is waiting: that banner says something else.
    private func noteLocalNetworkBlock(terminationStatus: Int32?) {
        guard reconnectPlan == nil, let connection, LocalNetwork.isLocal(host: connection.host),
              AutoReconnect.isConnectionError(terminationStatus: terminationStatus) else { return }
        let tail = AutoReconnect.tail(of: engine.captureScrollback(maxBytes: 4_096))
        guard LocalNetwork.looksBlocked(output: tail) else { return }
        localNetworkBlocked = true
        reconnectNote = LocalNetwork.endNote(host: connection.host)
    }
}
