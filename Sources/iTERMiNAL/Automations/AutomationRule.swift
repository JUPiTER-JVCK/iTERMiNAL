import Foundation

// The rules of the Automations panel: when something happens, if some conditions
// hold, do something. Foundation only, so every rule about rules is checked off a
// Mac; `AutomationEngine` is what watches the app and acts on them.
//
// Nothing a rule does runs a command. The strongest action puts text where a
// person can read it — the composer's input, or a new tab's prompt — and Return
// is still the one thing that runs anything (see docs/design/automations.md).

/// One rule: a trigger, the conditions that must also hold, and an action.
struct AutomationRule: Identifiable, Equatable {
    var id = UUID()
    var name: String
    var enabled = true
    var trigger: AutomationTrigger
    var conditions = AutomationConditions()
    var action: AutomationAction
    /// The least time between two firings of this rule, in seconds.
    var cooldownSeconds = AutomationRule.defaultCooldown

    static let defaultCooldown = 60
    static let minimumCooldown = 10
    static let maximumCooldown = 86_400
    static let maxNameLength = 80
}

// MARK: - Triggers

/// What starts a rule.
enum AutomationTrigger: Equatable {
    /// A command ended, as zsh's shell integration reports it.
    case commandFinished
    /// A terminal's process ended: a shell that exited, an ssh session that dropped.
    case sessionEnded
    /// A bell, or a program asking for attention (OSC 9 / 777).
    case attention
    /// A line of output contains some text.
    case outputMatches(OutputPattern)
    /// A time of day, or every so often, while the app is running.
    case schedule(AutomationSchedule)
    /// Written by a later version of the app. Kept so the rule is not lost, and
    /// never fires.
    case unsupported(String)

    var kindName: String {
        switch self {
        case .commandFinished: return "commandFinished"
        case .sessionEnded: return "sessionEnded"
        case .attention: return "attention"
        case .outputMatches: return "outputMatches"
        case .schedule: return "schedule"
        case .unsupported(let kind): return kind
        }
    }

    /// Whether it is about one terminal, which conditions on a terminal and
    /// actions on a terminal need.
    var isAboutASession: Bool {
        switch self {
        case .commandFinished, .sessionEnded, .attention, .outputMatches: return true
        case .schedule, .unsupported: return false
        }
    }
}

/// The text an output trigger looks for, one line at a time.
struct OutputPattern: Equatable, Codable {
    var text: String
    /// A regular expression rather than plain text.
    var isRegex = false
    var caseSensitive = false

    /// Longer than any pattern a person writes to spot a line, and short enough
    /// that one cannot be built to take minutes over a line.
    static let maxLength = 200
}

/// When a scheduled rule fires. Times are in this Mac's time zone.
enum AutomationSchedule: Equatable {
    /// At `hour:minute` on the given weekdays (1 is Sunday, as `Calendar` counts).
    /// Empty means every day.
    case daily(hour: Int, minute: Int, weekdays: Set<Int>)
    /// Every `minutes`, counted from when the app started or the rule was saved.
    case every(minutes: Int)

    static let minimumInterval = 5
    static let maximumInterval = 10_080
}

// MARK: - Conditions

/// What must also be true. Every field is optional, and all that are set must hold.
struct AutomationConditions: Equatable, Codable {
    enum ExitFilter: String, Codable, CaseIterable {
        case any, success, failure
    }

    /// Where the terminal is.
    enum Place: Equatable {
        case anywhere
        case local
        case remote
        /// A tab to one saved host, by its id.
        case host(UUID)
    }

    var exit: ExitFilter = .any
    /// A command that ran at least this long, in seconds.
    var minimumSeconds: Int?
    /// The command line, as `*`/`?` wildcards over the whole line: `make *`, `npm test`.
    var commandPattern: String?
    var place: Place = .anywhere
    /// Only when the terminal is not the one in front of the person.
    var onlyWhenNotLooking = false

    var isEmpty: Bool { self == AutomationConditions() }

    static let maxCommandPatternLength = 200
}

// MARK: - Actions

/// What a rule does. None of them sends a keystroke to a terminal.
enum AutomationAction: Equatable {
    /// Marks the terminal, and shows a system banner when Pane attention allows one.
    case notify
    /// Marks the terminal in the sidebar, quietly.
    case mark
    /// Offers a skill for the terminal: listed under Activity with a Use button,
    /// which puts its text in the composer's input. Never sent.
    case offerSkill(UUID)
    /// Opens a new tab on this Mac with a skill's text at its prompt, not run.
    case openTab(skill: UUID, directory: String?)
    case unsupported(String)

    var kindName: String {
        switch self {
        case .notify: return "notify"
        case .mark: return "mark"
        case .offerSkill: return "offerSkill"
        case .openTab: return "openTab"
        case .unsupported(let kind): return kind
        }
    }

    /// The skill it uses, if it uses one.
    var skillID: UUID? {
        switch self {
        case .offerSkill(let id): return id
        case .openTab(let id, _): return id
        case .notify, .mark, .unsupported: return nil
        }
    }
}

// MARK: - What may be saved

extension AutomationRule {
    /// What is wrong with the rule as written, for the editor, which saves only a
    /// rule with none. `skills` are the ids of the skills that exist.
    func problems(skills: Set<UUID>) -> [String] {
        var found: [String] = []
        if case .unsupported(let kind) = trigger {
            found.append("This rule's trigger (\(kind)) is from a newer version of iTERMiNAL.")
        }
        if case .unsupported(let kind) = action {
            found.append("This rule's action (\(kind)) is from a newer version of iTERMiNAL.")
        }
        if name.count > Self.maxNameLength {
            found.append("A name is at most \(Self.maxNameLength) characters.")
        }
        if cooldownSeconds < Self.minimumCooldown || cooldownSeconds > Self.maximumCooldown {
            found.append("The pause between firings is from \(Self.minimumCooldown) seconds to a day.")
        }

        switch trigger {
        case .outputMatches(let pattern):
            if let problem = AutomationMatching.patternProblem(pattern) { found.append(problem) }
            // Output is text anyone can write — a file shown with cat, a page
            // fetched with curl, a server at the far end of ssh — so it may only
            // ever cost a banner, never put a command in front of anyone.
            switch action {
            case .notify, .mark, .unsupported: break
            case .offerSkill, .openTab:
                found.append("A rule started by output can only notify or mark: output can be written by anyone.")
            }
        case .schedule(let schedule):
            if let problem = AutomationMatching.scheduleProblem(schedule) { found.append(problem) }
        case .commandFinished, .sessionEnded, .attention, .unsupported:
            break
        }

        if let pattern = conditions.commandPattern {
            if pattern.trimmingCharacters(in: .whitespaces).isEmpty {
                found.append("A command to match needs some text.")
            } else if pattern.count > AutomationConditions.maxCommandPatternLength {
                found.append("A command to match is at most \(AutomationConditions.maxCommandPatternLength) characters.")
            }
            if trigger != .commandFinished {
                found.append("Matching the command needs the trigger “A command finishes”.")
            }
        }
        if let seconds = conditions.minimumSeconds {
            if seconds < 1 { found.append("A command's length is at least one second.") }
            if trigger != .commandFinished {
                found.append("How long a command ran needs the trigger “A command finishes”.")
            }
        }
        if conditions.exit != .any, trigger != .commandFinished, trigger != .sessionEnded {
            found.append("Success or failure needs a command finishing or a terminal ending.")
        }
        if case .schedule = trigger, conditions.place != .anywhere || conditions.onlyWhenNotLooking {
            found.append("A schedule is not about a terminal, so it cannot be limited to one.")
        }

        switch action {
        case .offerSkill(let id):
            if !trigger.isAboutASession {
                found.append("A skill is offered for the terminal that started the rule, which a schedule has not got.")
            }
            if !skills.contains(id) { found.append("The skill it offers no longer exists.") }
        case .openTab(let id, let directory):
            if case .schedule = trigger {} else {
                found.append("Opening a tab is only for a schedule.")
            }
            if !skills.contains(id) { found.append("The skill it puts in the tab no longer exists.") }
            if let directory, !directory.isEmpty, !directory.hasPrefix("/"), !directory.hasPrefix("~") {
                found.append("The folder is a full path, starting with / or ~.")
            }
        case .notify, .mark, .unsupported:
            break
        }
        return found
    }

    /// Whether it can fire: switched on and nothing in it from a newer app.
    var isRunnable: Bool {
        guard enabled else { return false }
        if case .unsupported = trigger { return false }
        if case .unsupported = action { return false }
        return true
    }
}

// MARK: - How it reads

extension AutomationRule {
    /// Its name, or a name made from what it does.
    var displayName: String {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? summary : trimmed
    }

    /// One line for the list: "When a command fails after 1m or more, in a tab
    /// you are not looking at → notify".
    func summary(skillName: (UUID) -> String?) -> String {
        "\(whenText) → \(actionText(skillName: skillName))"
    }

    var summary: String { summary(skillName: { _ in nil }) }

    private var whenText: String {
        var text: String
        switch trigger {
        case .commandFinished:
            let what = conditions.commandPattern.map { "“\($0)”" } ?? "a command"
            switch conditions.exit {
            case .any: text = "When \(what) finishes"
            case .success: text = "When \(what) succeeds"
            case .failure: text = "When \(what) fails"
            }
            if let seconds = conditions.minimumSeconds {
                text += " after \(ShellIntegration.durationText(Double(seconds))) or more"
            }
        case .sessionEnded:
            switch conditions.exit {
            case .any: text = "When a terminal ends"
            case .success: text = "When a terminal ends with status 0"
            case .failure: text = "When a terminal ends with an error"
            }
        case .attention:
            text = "When a terminal asks for attention"
        case .outputMatches(let pattern):
            text = pattern.isRegex ? "When output matches /\(pattern.text)/" : "When output contains “\(pattern.text)”"
        case .schedule(let schedule):
            text = AutomationMatching.scheduleText(schedule)
        case .unsupported(let kind):
            text = "When \(kind)"
        }
        switch conditions.place {
        case .anywhere: break
        case .local: text += ", on this Mac"
        case .remote: text += ", over ssh"
        case .host: text += ", on one host"
        }
        if conditions.onlyWhenNotLooking { text += ", where you are not looking" }
        return text
    }

    private func actionText(skillName: (UUID) -> String?) -> String {
        switch action {
        case .notify: return "notify"
        case .mark: return "mark the tab"
        case .offerSkill(let id): return "offer “\(skillName(id) ?? "a skill")”"
        case .openTab(let id, _): return "open a tab with “\(skillName(id) ?? "a skill")”"
        case .unsupported(let kind): return kind
        }
    }

    /// "Rule 1", "Rule 2"…: the first not already used.
    static func newName(avoiding existing: [String]) -> String {
        let used = Set(existing.map { $0.trimmingCharacters(in: .whitespaces).lowercased() })
        var number = 1
        while used.contains("rule \(number)") { number += 1 }
        return "Rule \(number)"
    }
}

// MARK: - Saving

// Written by hand, with a "kind" beside each enum's fields, so that a rule
// written by a later version — a trigger or action this one does not know —
// still loads: as `.unsupported`, switched off, and kept, instead of making
// every saved rule unreadable.

extension AutomationRule: Codable {
    private enum Keys: String, CodingKey {
        case id, name, enabled, trigger, conditions, action, cooldownSeconds
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: Keys.self)
        id = try c.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        name = try c.decodeIfPresent(String.self, forKey: .name) ?? ""
        enabled = try c.decodeIfPresent(Bool.self, forKey: .enabled) ?? false
        trigger = (try? c.decode(AutomationTrigger.self, forKey: .trigger)) ?? .unsupported("unknown")
        conditions = (try? c.decode(AutomationConditions.self, forKey: .conditions)) ?? AutomationConditions()
        action = (try? c.decode(AutomationAction.self, forKey: .action)) ?? .unsupported("unknown")
        cooldownSeconds = try c.decodeIfPresent(Int.self, forKey: .cooldownSeconds) ?? Self.defaultCooldown
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: Keys.self)
        try c.encode(id, forKey: .id)
        try c.encode(name, forKey: .name)
        try c.encode(enabled, forKey: .enabled)
        try c.encode(trigger, forKey: .trigger)
        try c.encode(conditions, forKey: .conditions)
        try c.encode(action, forKey: .action)
        try c.encode(cooldownSeconds, forKey: .cooldownSeconds)
    }

    /// The saved list, one rule at a time: a rule that cannot be read at all is
    /// dropped, and the rest still load.
    static func decodeList(_ data: Data) -> [AutomationRule] {
        guard let items = try? JSONDecoder().decode([Lenient].self, from: data) else { return [] }
        return items.compactMap(\.rule)
    }

    private struct Lenient: Decodable {
        let rule: AutomationRule?
        init(from decoder: Decoder) throws {
            rule = try? AutomationRule(from: decoder)
        }
    }
}

extension AutomationTrigger: Codable {
    private enum Keys: String, CodingKey { case kind, pattern, schedule }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: Keys.self)
        let kind = try c.decode(String.self, forKey: .kind)
        switch kind {
        case "commandFinished": self = .commandFinished
        case "sessionEnded": self = .sessionEnded
        case "attention": self = .attention
        case "outputMatches": self = .outputMatches(try c.decode(OutputPattern.self, forKey: .pattern))
        case "schedule": self = .schedule(try c.decode(AutomationSchedule.self, forKey: .schedule))
        default: self = .unsupported(kind)
        }
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: Keys.self)
        try c.encode(kindName, forKey: .kind)
        switch self {
        case .outputMatches(let pattern): try c.encode(pattern, forKey: .pattern)
        case .schedule(let schedule): try c.encode(schedule, forKey: .schedule)
        case .commandFinished, .sessionEnded, .attention, .unsupported: break
        }
    }
}

extension AutomationSchedule: Codable {
    private enum Keys: String, CodingKey { case kind, hour, minute, weekdays, minutes }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: Keys.self)
        switch try c.decode(String.self, forKey: .kind) {
        case "daily":
            self = .daily(
                hour: try c.decode(Int.self, forKey: .hour),
                minute: try c.decode(Int.self, forKey: .minute),
                weekdays: Set(try c.decodeIfPresent([Int].self, forKey: .weekdays) ?? [])
            )
        case "every":
            self = .every(minutes: try c.decode(Int.self, forKey: .minutes))
        case let other:
            throw DecodingError.dataCorruptedError(forKey: .kind, in: c, debugDescription: "unknown schedule \(other)")
        }
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: Keys.self)
        switch self {
        case .daily(let hour, let minute, let weekdays):
            try c.encode("daily", forKey: .kind)
            try c.encode(hour, forKey: .hour)
            try c.encode(minute, forKey: .minute)
            try c.encode(weekdays.sorted(), forKey: .weekdays)
        case .every(let minutes):
            try c.encode("every", forKey: .kind)
            try c.encode(minutes, forKey: .minutes)
        }
    }
}

extension AutomationConditions.Place: Codable {
    private enum Keys: String, CodingKey { case kind, host }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: Keys.self)
        switch try c.decode(String.self, forKey: .kind) {
        case "local": self = .local
        case "remote": self = .remote
        case "host": self = .host(try c.decode(UUID.self, forKey: .host))
        // Wider, never narrower: an unknown place is read as anywhere, which a
        // rule that only notifies can afford, and a rule that can do more is
        // refused for anyway by the editor's checks.
        default: self = .anywhere
        }
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: Keys.self)
        switch self {
        case .anywhere: try c.encode("anywhere", forKey: .kind)
        case .local: try c.encode("local", forKey: .kind)
        case .remote: try c.encode("remote", forKey: .kind)
        case .host(let id):
            try c.encode("host", forKey: .kind)
            try c.encode(id, forKey: .host)
        }
    }
}

extension AutomationAction: Codable {
    private enum Keys: String, CodingKey { case kind, skill, directory }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: Keys.self)
        let kind = try c.decode(String.self, forKey: .kind)
        switch kind {
        case "notify": self = .notify
        case "mark": self = .mark
        case "offerSkill": self = .offerSkill(try c.decode(UUID.self, forKey: .skill))
        case "openTab":
            self = .openTab(
                skill: try c.decode(UUID.self, forKey: .skill),
                directory: try c.decodeIfPresent(String.self, forKey: .directory)
            )
        default: self = .unsupported(kind)
        }
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: Keys.self)
        try c.encode(kindName, forKey: .kind)
        switch self {
        case .offerSkill(let id): try c.encode(id, forKey: .skill)
        case .openTab(let id, let directory):
            try c.encode(id, forKey: .skill)
            try c.encodeIfPresent(directory, forKey: .directory)
        case .notify, .mark, .unsupported: break
        }
    }
}
