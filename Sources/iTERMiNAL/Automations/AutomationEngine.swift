import AppKit
import Combine
import Foundation

/// Watches the app for what the Automations panel's rules are about, and does
/// what they say. The rules themselves, and every decision about whether one
/// fires, are in `AutomationRule` and `AutomationMatching`, checked off a Mac;
/// this is the part that reads terminals and acts.
///
/// Main thread only. Each hook returns at once when no rule that is switched on
/// has its trigger, so a terminal pays nothing for a panel it does not use.
final class AutomationEngine: ObservableObject {
    static let shared = AutomationEngine()

    /// One line of the panel's Activity list. In memory only, like the log of
    /// scripts run on hosts: gone when the app quits. It names the rule and the
    /// terminal, never what the terminal printed or the command it ran.
    struct Entry: Identifiable {
        let id = UUID()
        let time: Date
        let ruleID: UUID?
        let ruleName: String
        /// The terminal it was about, as the sidebar names it.
        let place: String?
        let outcome: String
        /// A skill waiting for the person to use it, for `offerSkill`.
        var offer: Offer?
    }

    struct Offer: Equatable {
        let skillID: UUID
        let sessionID: UUID
        var used = false
    }

    static let capacity = 50

    @Published private(set) var entries: [Entry] = []
    /// When firing was held because rules fired too often, until when.
    @Published private(set) var heldUntil: Date?

    private var rules: [AutomationRule] = []
    /// The triggers that switched-on rules have, by `AutomationTrigger.kindName`.
    private var liveTriggers: Set<String> = []
    private var limiter = AutomationLimiter()
    /// Set while a rule's own action is reaching a terminal, so that a rule about
    /// attention cannot be started by another rule's banner — or its own.
    private var acting = false
    private var subscription: AnyCancellable?

    // Output rules.
    /// Each output rule's pattern, compiled once.
    private var matchers: [UUID: AutomationMatching.OutputMatcher] = [:]
    /// What each watched terminal showed when it was last read, so that only
    /// lines printed since are matched — never what was already on screen when
    /// a rule was made.
    private var baselines: [UUID: String] = [:]
    /// Terminals with a read already waiting. A read waits a second and is not
    /// pushed back by more output, so a build that never stops printing is
    /// still read, once a second.
    private var pendingReads: Set<UUID> = []
    private var readGeneration = UUID()
    static let readDelay: TimeInterval = 1.0
    /// The most of a terminal's scrollback read each time, from its end.
    static let captureBytes = 64 * 1024

    // Scheduled rules.
    /// When each scheduled rule fires next.
    private(set) var nextFires: [UUID: Date] = [:]
    /// Where an `every` schedule counts its intervals from: when the app
    /// started, or when the rule was saved.
    private var anchors: [UUID: Date] = [:]
    private var timer: Timer?
    private var wakeObserver: NSObjectProtocol?

    private init() {
        subscription = AppSettings.shared.$automationRules
            .receive(on: DispatchQueue.main)
            .sink { [weak self] rules in self?.load(rules) }
        load(AppSettings.shared.automationRules)
        // After sleep a timer is late. Look straight away: a time that passed
        // while asleep is reported as missed, not run late.
        wakeObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didWakeNotification, object: nil, queue: .main
        ) { [weak self] _ in self?.tick() }
    }

    /// Starts the engine, so that scheduled rules run from launch rather than
    /// from the first time a terminal has something to say.
    func start() {}

    func applyEmergencyStop() {
        let settings = AppSettings.shared
        readGeneration = UUID()
        pendingReads.removeAll()
        baselines.removeAll()
        load(settings.automationRules)
    }

    private func load(_ newRules: [AutomationRule]) {
        // A rule that was changed starts afresh, so a fixed rule is not held back
        // by the firings of the old one.
        // Not `uniqueKeysWithValues`, which traps on a repeated id: a saved
        // list edited by hand could have one.
        let newRules = AppSettings.shared.apiEmergencyStopped ? [] : newRules
        let old = Dictionary(rules.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        for rule in newRules where old[rule.id] != nil && old[rule.id] != rule {
            limiter.forget(rule.id)
        }
        rules = newRules
        liveTriggers = Set(newRules.filter(\.isRunnable).map(\.trigger.kindName))

        matchers = [:]
        for rule in newRules where rule.isRunnable {
            if case .outputMatches(let pattern) = rule.trigger {
                matchers[rule.id] = AutomationMatching.OutputMatcher(pattern)
            }
        }
        if matchers.isEmpty { baselines = [:] }

        let now = Date()
        var fires: [UUID: Date] = [:]
        var keptAnchors: [UUID: Date] = [:]
        for rule in newRules where rule.isRunnable {
            guard case .schedule(let schedule) = rule.trigger else { continue }
            // A rule that is unchanged keeps its count; a new or changed one
            // counts from now.
            let anchor = (old[rule.id] == rule ? anchors[rule.id] : nil) ?? now
            keptAnchors[rule.id] = anchor
            if old[rule.id] == rule, let next = nextFires[rule.id] {
                fires[rule.id] = next
            } else if let next = AutomationMatching.nextFire(schedule, after: now, anchor: anchor) {
                fires[rule.id] = next
            }
        }
        anchors = keptAnchors
        nextFires = fires
        if fires.isEmpty {
            timer?.invalidate()
            timer = nil
        } else if timer == nil {
            // Every 15 seconds is plenty for times given to the minute, and
            // costs nothing to speak of. It runs only while a schedule exists.
            let timer = Timer(timeInterval: 15, repeats: true) { [weak self] _ in self?.tick() }
            timer.tolerance = 5
            RunLoop.main.add(timer, forMode: .common)
            self.timer = timer
        }
    }

    // MARK: Hooks, called by `TerminalSession`

    /// A command ended, as zsh's shell integration reported it. `commandLine`
    /// is the line the shell's own hook sent, signed with its code — never a
    /// line rebuilt from keystrokes or read off the screen.
    func commandFinished(session: TerminalSession, exitCode: Int?, seconds: Double?, commandLine: String?) {
        guard liveTriggers.contains("commandFinished") else { return }
        var event = baseEvent(.commandFinished, session)
        event.exitCode = exitCode
        event.seconds = seconds
        event.commandLine = commandLine
        consider(event, session: session)
    }

    /// A terminal's process ended, with its exit code as a shell's `$?` has it.
    func sessionEnded(session: TerminalSession, exitCode: Int32?) {
        guard liveTriggers.contains("sessionEnded") else { return }
        var event = baseEvent(.sessionEnded, session)
        event.exitCode = exitCode.map(Int.init)
        consider(event, session: session)
    }

    /// A bell, OSC 9 or OSC 777 reached the terminal, with Pane attention on.
    func attention(session: TerminalSession) {
        guard !acting, liveTriggers.contains("attention") else { return }
        consider(baseEvent(.attention, session), session: session)
    }

    private func baseEvent(_ kind: AutomationEvent.Kind, _ session: TerminalSession) -> AutomationEvent {
        AutomationEvent(
            kind: kind,
            sessionID: session.id,
            isRemote: session.isRemote,
            hostID: session.kind.connectionID,
            personIsLooking: WorkspaceStore.shared.focusedSessionID == session.id && NSApp.isActive
        )
    }

    private func consider(_ event: AutomationEvent, session: TerminalSession, among candidates: [AutomationRule]? = nil) {
        let now = Date()
        for rule in candidates ?? rules where AutomationMatching.matches(rule, event) {
            switch limiter.permit(rule, now: now) {
            case .fire:
                perform(rule, session: session, at: now)
            case .coolingDown:
                continue
            case .held(let justStarted):
                heldUntil = limiter.heldUntil
                if justStarted {
                    record(Entry(
                        time: now, ruleID: nil, ruleName: "Automations",
                        place: nil,
                        outcome: "Paused for a minute: rules fired more than \(AutomationLimiter.ceiling) times in a minute.",
                        offer: nil
                    ))
                }
                return
            }
        }
    }

    // MARK: Output

    /// The terminal drew something. Read a second later — at most once a second
    /// per terminal — when a rule is watching output in terminals like it.
    func outputArrived(session: TerminalSession) {
        guard !matchers.isEmpty, !session.kind.isTool, !pendingReads.contains(session.id),
              watchesOutput(of: session) else { return }
        pendingReads.insert(session.id)
        let generation = readGeneration
        DispatchQueue.main.asyncAfter(deadline: .now() + Self.readDelay) { [weak self, weak session] in
            guard let self, self.readGeneration == generation, let session else { return }
            guard self.pendingReads.remove(session.id) != nil else { return }
            self.read(session)
        }
    }

    /// Whether any output rule could be about this terminal, by where it is.
    /// Terminals no rule is about are never read.
    private func watchesOutput(of session: TerminalSession) -> Bool {
        rules.contains { rule in
            guard matchers[rule.id] != nil else { return false }
            switch rule.conditions.place {
            case .anywhere: return true
            case .local: return !session.isRemote
            case .remote: return session.isRemote
            case .host(let id): return session.kind.connectionID == id
            }
        }
    }

    private func read(_ session: TerminalSession) {
        guard !matchers.isEmpty else { return }
        let current = session.captureScrollback(maxBytes: Self.captureBytes)
        guard let baseline = baselines[session.id] else {
            // The first look sets the baseline. What was on screen before the
            // rule was watching is not news.
            baselines[session.id] = current
            pruneBaselines()
            return
        }
        baselines[session.id] = current
        let fresh = OutputDiff.newLines(baseline: baseline, current: current)
        guard !fresh.isEmpty else { return }
        let event = baseEvent(.output, session)
        for rule in rules {
            guard let matcher = matchers[rule.id], fresh.contains(where: matcher.matches) else { continue }
            consider(event, session: session, among: [rule])
        }
    }

    /// Lets go of what closed terminals showed.
    private func pruneBaselines() {
        guard baselines.count > 32 else { return }
        let store = WorkspaceStore.shared
        baselines = baselines.filter { store.session(withID: $0.key) != nil }
    }

    // MARK: Schedules

    private func tick() {
        let now = Date()
        for rule in rules where rule.isRunnable {
            guard case .schedule(let schedule) = rule.trigger, let due = nextFires[rule.id], due <= now else { continue }
            nextFires[rule.id] = AutomationMatching.nextFire(schedule, after: now, anchor: anchors[rule.id] ?? now)
            if AutomationMatching.isMissed(scheduled: due, now: now) {
                record(Entry(
                    time: now, ruleID: rule.id, ruleName: rule.displayName, place: nil,
                    outcome: "Missed \(due.formatted(date: .omitted, time: .shortened)): the Mac was asleep or iTERMiNAL was busy. Not run late.",
                    offer: nil
                ))
                continue
            }
            switch limiter.permit(rule, now: now) {
            case .fire:
                perform(rule, session: nil, at: now)
            case .coolingDown:
                continue
            case .held:
                heldUntil = limiter.heldUntil
            }
        }
    }

    // MARK: Actions

    private func perform(_ rule: AutomationRule, session: TerminalSession?, at now: Date) {
        heldUntil = nil
        let place = session?.displayTitle
        let outcome: String
        var offer: Offer?
        switch rule.action {
        case .notify:
            guard AttentionSettings.shared.mode != .off else {
                outcome = "Nothing shown: Pane attention is off (Settings → Terminal)."
                break
            }
            if let session {
                acting = true
                session.noteAttention(.osc777(title: rule.displayName, body: session.displayTitle))
                acting = false
                outcome = "Notified."
            } else {
                AttentionNotifier.shared.notifyAutomation(ruleID: rule.id, title: rule.displayName, body: rule.summary)
                outcome = AttentionSettings.shared.mode == .inAppAndSystem
                    ? "Notified."
                    : "Listed here only: system banners are off in Pane attention."
            }
        case .mark:
            guard let session else { return }
            session.markForAutomation()
            outcome = "Marked the tab."
        case .offerSkill(let skillID):
            guard let session else { return }
            guard let skill = AppSettings.shared.skills.first(where: { $0.id == skillID }), skill.inputText != nil else {
                outcome = "The skill it offers no longer exists, or has text that cannot be typed."
                break
            }
            session.markForAutomation()
            offer = Offer(skillID: skillID, sessionID: session.id)
            outcome = "Offered “\(skill.displayName)”."
        case .openTab(let skillID, let directory):
            guard let skill = AppSettings.shared.skills.first(where: { $0.id == skillID }), let text = skill.inputText else {
                outcome = "The skill it uses no longer exists, or has text that cannot be typed."
                break
            }
            guard !text.contains("\n") else {
                outcome = "“\(skill.displayName)” has several lines, and a tab's prompt takes one. Nothing was opened."
                break
            }
            let folder = directory.map { ($0 as NSString).expandingTildeInPath }
            var isFolder: ObjCBool = false
            if let folder, !(FileManager.default.fileExists(atPath: folder, isDirectory: &isFolder) && isFolder.boolValue) {
                WorkspaceStore.shared.newTab(typing: text)
                outcome = "Opened a tab with “\(skill.displayName)” at its prompt, in the usual folder: \(directory ?? "") is not a folder."
            } else {
                WorkspaceStore.shared.newTab(typing: text, directory: folder)
                outcome = "Opened a tab with “\(skill.displayName)” at its prompt. Not run."
            }
        case .unsupported:
            return
        }
        record(Entry(time: now, ruleID: rule.id, ruleName: rule.displayName, place: place, outcome: outcome, offer: offer))
        var data: [String: Any] = ["rule": rule.id.uuidString, "name": rule.displayName, "action": rule.action.kindName]
        if let session { data["session"] = session.id.uuidString }
        EventBus.shared.publish(APIEvent("automation.fired", data))
    }

    /// Takes up an offer: brings its terminal to the front and puts the skill's
    /// text in the composer's input, after anything already typed there. Nothing
    /// is sent; Return is still the person's.
    func use(_ entryID: UUID) {
        guard !AppSettings.shared.apiEmergencyStopped, let index = entries.firstIndex(where: { $0.id == entryID }),
              var offer = entries[index].offer, !offer.used else { return }
        let store = WorkspaceStore.shared
        guard let text = AppSettings.shared.skills.first(where: { $0.id == offer.skillID })?.inputText else { return }
        if let task = store.allTasks().first(where: { $0.session.id == offer.sessionID }) {
            store.reveal(task)
        }
        store.insertIntoComposer(text)
        offer.used = true
        entries[index].offer = offer
    }

    /// Whether an offer's terminal is still open.
    func canUse(_ offer: Offer) -> Bool {
        !offer.used && WorkspaceStore.shared.session(withID: offer.sessionID) != nil
            && AppSettings.shared.skills.contains { $0.id == offer.skillID }
    }

    func clearActivity() {
        entries = []
    }

    private func record(_ entry: Entry) {
        entries.insert(entry, at: 0)
        if entries.count > Self.capacity { entries.removeLast(entries.count - Self.capacity) }
    }

    /// When a rule last fired, for its row in the list.
    func lastFired(_ ruleID: UUID) -> Date? {
        limiter.lastFired[ruleID]
    }
}
