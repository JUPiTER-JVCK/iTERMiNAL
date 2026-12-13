import SwiftUI

/// Handles `@ai …` submission from the composer, and Explain / Fix it for what
/// a terminal printed: configuration checks, context building, consent,
/// cancelable completion, and banner state.
///
/// Nothing here runs anything. A reply is text; the most this does with a
/// suggested command is hand it to the composer's input, where only a person
/// pressing Return sends it.
@MainActor
final class ComposerAIController: ObservableObject {
    enum Banner: Equatable {
        case notConfigured
        case thinking
        case reply(String)
        case failure(String)
        /// A command printed something that reads like an error, and Explain /
        /// Fix it are on offer. Nothing has been sent.
        case offer(ErrorOffer)
        /// About to send output to the assistant, and waiting to be told to.
        case consent(ErrorHelpRequest)
    }

    @Published var banner: Banner?

    #if SCREENSHOTS
    init() {
        ScreenshotMode.composerAssistant = self
    }
    #endif

    private var task: Task<Void, Never>?
    /// Whether an assistant is set up, remembered briefly. Asking reads the
    /// keychain, and the composer asks on every command it sends.
    private var configuredCheck: (workspaceID: UUID, value: Bool, at: Date)?

    func assistantIsConfigured(workspaceID: UUID?, store: WorkspaceStore) -> Bool {
        guard let workspaceID else { return false }
        if let check = configuredCheck, check.workspaceID == workspaceID,
           Date().timeIntervalSince(check.at) < 30 { return check.value }
        let value = AssistantServiceProvider.service(for: workspaceID, in: store).isConfigured
        configuredCheck = (workspaceID, value, Date())
        return value
    }

    func cancel() {
        task?.cancel()
        task = nil
    }

    func clearBanner() {
        banner = nil
    }

    static func stripAIPrefix(_ command: String) -> String {
        let trimmed = command.trimmingCharacters(in: .whitespacesAndNewlines)
        let lower = trimmed.lowercased()
        let rest: String
        if lower.hasPrefix("@ai:") {
            rest = String(trimmed.dropFirst(4))
        } else if lower.hasPrefix("@ai") {
            rest = String(trimmed.dropFirst(3))
        } else {
            rest = trimmed
        }
        return rest.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    func submit(prompt: String, store: WorkspaceStore, settings: AppSettings) {
        task?.cancel()

        let session = store.focusedSession ?? store.composerSession
        let workspace = store.assistantWorkspace(for: session?.id)
        let service = AssistantServiceProvider.service(for: workspace?.id, in: store)
        if let issue = service.configurationIssue {
            show(issue)
            return
        }

        let context = Self.buildContext(session: session, workspace: workspace, settings: settings)
        banner = .thinking
        run(prompt: prompt, context: context, service: service)
    }

    // MARK: Error help

    /// An offer from the failure watcher. It never replaces something the
    /// person is waiting on or reading.
    func offer(_ offer: ErrorOffer) {
        switch banner {
        case nil, .offer?:
            banner = .offer(offer)
        default:
            break
        }
    }

    /// Explain or Fix it. With an `offer` it is about that command and what it
    /// printed; without one it is about what the composer's terminal shows now.
    ///
    /// When "Include recent terminal output" is off this asks first, naming
    /// where the text would go. It does not turn the setting on.
    func requestHelp(
        _ kind: ErrorHelpKind,
        offer: ErrorOffer?,
        selection: String? = nil,
        typed: String? = nil,
        originatingWorkspaceID: UUID? = nil,
        originatingSessionID: UUID? = nil,
        store: WorkspaceStore,
        settings: AppSettings
    ) {
        task?.cancel()

        let session = store.composerDestinationSession ?? store.focusedSession ?? store.composerSession
        let workspaceID: UUID?
        if let offer {
            workspaceID = offer.workspaceID
        } else if selection != nil || originatingWorkspaceID != nil {
            workspaceID = originatingWorkspaceID
        } else {
            workspaceID = store.assistantWorkspace(for: session?.id)?.id
        }
        let workspace = store.workspaces.first { $0.id == workspaceID }
        let service = AssistantServiceProvider.service(for: workspaceID, in: store)
        if let issue = service.configurationIssue {
            show(issue)
            return
        }

        let command: String?
        let output: String
        if kind == .explainCommand {
            // What is in the input field, which has not been run: no output, and
            // nothing taken from the screen.
            command = typed
            output = ""
            guard !(typed ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                banner = .failure("There's no command typed to explain.")
                return
            }
        } else if let selection {
            // What the person selected, and only that: no command, and no
            // screen capture of a terminal they may not have been looking at.
            command = nil
            output = selection
        } else if let offer {
            command = offer.command
            output = offer.output
        } else {
            guard let session = store.composerDestinationSession else {
                banner = .failure("There's nothing to look at yet — run something first.")
                return
            }
            if let originatingSessionID, originatingSessionID != session.id {
                banner = .failure("The terminal changed. Ask again from the terminal you want to share.")
                return
            }
            output = session.captureVisibleText()
            // The exact command sent from the composer to this terminal — and
            // only while it is still on screen, so it cannot be a command whose
            // output has long scrolled away. Not the terminal's own `lastCommand`:
            // that is a two-word label for the sidebar, with the arguments gone.
            // A command typed straight into the terminal is already on screen,
            // prompt line and all, so the output carries it.
            if let sent = store.lastComposerSend, sent.sessionID == session.id,
               !sent.command.isEmpty, output.contains(sent.command) {
                command = sent.command
            } else {
                command = nil
            }
        }
        guard kind == .explainCommand || !output.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            banner = .failure(selection != nil ? "There's no text selected." : "There's no output to look at yet.")
            return
        }

        // The context switches are applied here, once, and the result travels
        // inside the request: what the consent prompt shows is what is sent.
        let request = ErrorHelpRequest.make(
            kind: kind,
            command: command,
            rawOutput: output,
            baseURL: (try? service.endpoint().baseURL.absoluteString) ?? "",
            // Not for a selection: the folder and branch are the composer's
            // terminal's, which need not be where the text was selected.
            workingDirectory: settings.assistantIncludeCwd && selection == nil && offer == nil ? session?.currentDirectory : nil,
            gitBranch: settings.assistantIncludeGitBranch && selection == nil && offer == nil ? session?.gitBranch : nil,
            workspaceName: settings.assistantIncludeWorkspace ? workspace?.name : nil,
            workspaceID: workspaceID
        )
        // Typed text is not "recent output", so the switch for output does not
        // stand in for agreeing to send it: it is always asked.
        if settings.assistantIncludeRecentOutput && kind != .explainCommand {
            send(request, store: store, settings: settings)
        } else {
            banner = .consent(request)
        }
    }

    /// The person agreed to what the consent banner showed.
    func confirm(_ request: ErrorHelpRequest, store: WorkspaceStore, settings: AppSettings) {
        send(request, store: store, settings: settings)
    }

    private func send(_ request: ErrorHelpRequest, store: WorkspaceStore, settings: AppSettings) {
        task?.cancel()
        let service = AssistantServiceProvider.service(for: request.workspaceID, in: store)
        if let issue = service.configurationIssue {
            show(issue)
            return
        }
        // From the request alone: nothing is gathered again here, so nothing
        // goes that the person was not shown.
        var context = AssistantContext()
        context.workingDirectory = request.workingDirectory
        context.gitBranch = request.gitBranch
        context.workspaceName = request.workspaceName
        if request.kind == .explainSelection {
            context.selection = request.output
        } else if request.kind != .explainCommand {
            context.recentOutput = request.output
        }
        context.lastCommand = request.command
        banner = .thinking
        run(prompt: request.prompt, context: context, service: service)
    }

    private func run(prompt: String, context: AssistantContext, service: AssistantService) {
        task = Task { [weak self] in
            do {
                let reply = try await service.complete(prompt: prompt, context: context)
                guard !Task.isCancelled else { return }
                self?.banner = .reply(reply)
            } catch is CancellationError {
                return
            } catch {
                guard !Task.isCancelled else { return }
                self?.banner = .failure(error.localizedDescription)
            }
        }
    }

    private func show(_ issue: any Error) {
        if case AssistantError.notConfigured = issue {
            banner = .notConfigured
        } else {
            banner = .failure(issue.localizedDescription)
        }
    }

    private static func buildContext(session: TerminalSession?, workspace: Workspace?, settings: AppSettings) -> AssistantContext {
        var context = AssistantContext()
        if settings.assistantIncludeCwd {
            context.workingDirectory = session?.currentDirectory
        }
        if settings.assistantIncludeGitBranch {
            context.gitBranch = session?.gitBranch
        }
        if settings.assistantIncludeWorkspace {
            context.workspaceName = workspace?.name
        }
        if settings.assistantIncludeRecentOutput, let session {
            context.recentOutput = ContextSanitizer.sanitizeRecentOutput(
                session.captureVisibleText()
            )
        }
        return context
    }
}
