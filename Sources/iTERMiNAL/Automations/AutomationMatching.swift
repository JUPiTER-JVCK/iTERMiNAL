import Foundation

/// Something that happened, as the Automations engine hands it to the rules.
/// Foundation only; the engine fills it in from a `TerminalSession`.
struct AutomationEvent: Equatable {
    enum Kind: Equatable {
        case commandFinished
        case sessionEnded
        case attention
        case output
    }

    var kind: Kind
    var sessionID: UUID
    var isRemote = false
    /// The saved host a remote terminal is connected to, when it is one.
    var hostID: UUID?
    /// The command's status, or the terminal's on `sessionEnded`.
    var exitCode: Int?
    /// How long the command ran.
    var seconds: Double?
    /// The command line as the shell's own hook reported it, signed with that
    /// shell's code. Never a line read off the screen, which anything printed
    /// could pretend to be.
    var commandLine: String?
    /// The line of output, for `output`.
    var outputLine: String?
    /// The person is looking at this terminal: it is focused and the app is in front.
    var personIsLooking = false
}

/// The rules about rules: which events a rule fires on, the wildcards and
/// patterns it matches with, how often it may fire, and when a schedule is next.
enum AutomationMatching {
    // MARK: Events

    /// Whether `rule` fires for `event`, leaving aside how recently it fired
    /// (`AutomationLimiter`) and the output pattern, which the engine compiles once
    /// (`OutputMatcher`).
    static func matches(_ rule: AutomationRule, _ event: AutomationEvent) -> Bool {
        guard rule.isRunnable else { return false }
        switch (rule.trigger, event.kind) {
        case (.commandFinished, .commandFinished),
             (.sessionEnded, .sessionEnded),
             (.attention, .attention),
             (.outputMatches, .output):
            break
        default:
            return false
        }

        let conditions = rule.conditions
        if conditions.onlyWhenNotLooking, event.personIsLooking { return false }

        switch conditions.place {
        case .anywhere: break
        case .local: if event.isRemote { return false }
        case .remote: if !event.isRemote { return false }
        case .host(let id): if event.hostID != id { return false }
        }

        switch conditions.exit {
        case .any: break
        // No status means the shell did not say, which is neither.
        case .success: if event.exitCode != 0 { return false }
        case .failure:
            guard let code = event.exitCode, code != 0 else { return false }
        }

        if let minimum = conditions.minimumSeconds {
            guard let seconds = event.seconds, seconds >= Double(minimum) else { return false }
        }

        if let pattern = conditions.commandPattern {
            // A rule about a command matches only a command the shell named.
            guard let line = event.commandLine, globMatches(pattern, line) else { return false }
        }
        return true
    }

    // MARK: Command wildcards

    /// `*` for any run of characters and `?` for one, over the whole line, after
    /// spaces at either end are trimmed from both. Case matters, as it does to a
    /// shell. Only the last `*` is ever returned to, so the work is at most the
    /// product of the two lengths — a pattern of 200 characters against a command
    /// line of a thousand — and no pattern can be built to make it explode.
    static func globMatches(_ pattern: String, _ text: String) -> Bool {
        let p = Array(pattern.trimmingCharacters(in: .whitespaces))
        let t = Array(text.trimmingCharacters(in: .whitespaces))
        var pi = 0, ti = 0
        var star: Int?
        var mark = 0
        while ti < t.count {
            if pi < p.count, p[pi] == "?" || p[pi] == t[ti] {
                pi += 1
                ti += 1
            } else if pi < p.count, p[pi] == "*" {
                star = pi
                mark = ti
                pi += 1
            } else if let s = star {
                pi = s + 1
                mark += 1
                ti = mark
            } else {
                return false
            }
        }
        while pi < p.count, p[pi] == "*" { pi += 1 }
        return pi == p.count
    }

    // MARK: Output patterns

    /// The most of one line a pattern is matched against. A pattern that takes
    /// long over a line takes long in proportion to the line, so the line is what
    /// is bounded: the redactor once took minutes over a run of dots.
    static let maxLineLength = 4_096

    /// What is wrong with a pattern, or nil.
    static func patternProblem(_ pattern: OutputPattern) -> String? {
        let text = pattern.text
        if text.trimmingCharacters(in: .whitespaces).isEmpty { return "Output to look for needs some text." }
        if text.count > OutputPattern.maxLength { return "Output to look for is at most \(OutputPattern.maxLength) characters." }
        if text.contains("\n") || text.contains("\r") { return "Output is matched one line at a time, so the text is one line." }
        if pattern.isRegex {
            do {
                _ = try NSRegularExpression(pattern: text, options: [])
            } catch {
                return "That is not a regular expression this Mac can read."
            }
        }
        return nil
    }

    /// A pattern ready to match lines with.
    struct OutputMatcher {
        let pattern: OutputPattern
        private let regex: NSRegularExpression?
        private let needle: String

        /// Nil for a pattern with a problem.
        init?(_ pattern: OutputPattern) {
            guard AutomationMatching.patternProblem(pattern) == nil else { return nil }
            self.pattern = pattern
            if pattern.isRegex {
                guard let regex = try? NSRegularExpression(
                    pattern: pattern.text,
                    options: pattern.caseSensitive ? [] : [.caseInsensitive]
                ) else { return nil }
                self.regex = regex
                needle = ""
            } else {
                regex = nil
                needle = pattern.caseSensitive ? pattern.text : pattern.text.lowercased()
            }
        }

        func matches(_ line: String) -> Bool {
            let line = line.count > AutomationMatching.maxLineLength
                ? String(line.prefix(AutomationMatching.maxLineLength))
                : line
            if let regex {
                return regex.firstMatch(in: line, options: [], range: NSRange(line.startIndex..., in: line)) != nil
            }
            return (pattern.caseSensitive ? line : line.lowercased()).contains(needle)
        }
    }

    // MARK: Schedules

    static func scheduleProblem(_ schedule: AutomationSchedule) -> String? {
        switch schedule {
        case .daily(let hour, let minute, let weekdays):
            if !(0...23).contains(hour) || !(0...59).contains(minute) { return "That is not a time of day." }
            if weekdays.contains(where: { !(1...7).contains($0) }) { return "A weekday is 1 (Sunday) to 7 (Saturday)." }
        case .every(let minutes):
            if minutes < AutomationSchedule.minimumInterval {
                return "A rule repeats at most every \(AutomationSchedule.minimumInterval) minutes."
            }
            if minutes > AutomationSchedule.maximumInterval { return "A rule repeats at least once a week." }
        }
        return nil
    }

    /// When `schedule` next fires after `date`. For `every`, counted in whole
    /// intervals from `anchor`. Nil for a schedule with a problem.
    static func nextFire(
        _ schedule: AutomationSchedule,
        after date: Date,
        anchor: Date,
        calendar: Calendar = .current
    ) -> Date? {
        guard scheduleProblem(schedule) == nil else { return nil }
        switch schedule {
        case .every(let minutes):
            let interval = Double(minutes) * 60
            let elapsed = date.timeIntervalSince(anchor)
            if elapsed < 0 { return anchor }
            let periods = (elapsed / interval).rounded(.down) + 1
            return anchor.addingTimeInterval(periods * interval)
        case .daily(let hour, let minute, let weekdays):
            let days = weekdays.isEmpty ? [nil] : weekdays.sorted().map { Optional($0) }
            // `.nextTime` takes a time the clocks skip over (2:30 on the night
            // they go forward) as the first moment after it, rather than skipping
            // the day; an hour that happens twice fires on the first of the two.
            return days.compactMap { weekday -> Date? in
                var components = DateComponents()
                components.hour = hour
                components.minute = minute
                components.second = 0
                components.weekday = weekday
                return calendar.nextDate(after: date, matching: components, matchingPolicy: .nextTime, repeatedTimePolicy: .first, direction: .forward)
            }.min()
        }
    }

    /// How late a scheduled time may be noticed and still fire. Past this — the
    /// Mac was asleep, or the app closed — it is reported as missed, not run late:
    /// a burst of stale firings on waking is worse than none.
    static let lateness: TimeInterval = 120

    static func isMissed(scheduled: Date, now: Date) -> Bool {
        now.timeIntervalSince(scheduled) > lateness
    }

    /// "Every weekday at 9:00", "Every day at 18:30", "Every 15 minutes".
    static func scheduleText(_ schedule: AutomationSchedule) -> String {
        switch schedule {
        case .every(let minutes):
            if minutes % 60 == 0 {
                let hours = minutes / 60
                return hours == 1 ? "Every hour" : "Every \(hours) hours"
            }
            return "Every \(minutes) minutes"
        case .daily(let hour, let minute, let weekdays):
            let time = String(format: "%d:%02d", hour, minute)
            return "\(daysText(weekdays)) at \(time)"
        }
    }

    private static let dayNames = ["Sunday", "Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday"]

    static func daysText(_ weekdays: Set<Int>) -> String {
        let days = weekdays.filter { (1...7).contains($0) }
        if days.isEmpty || days.count == 7 { return "Every day" }
        if days == [2, 3, 4, 5, 6] { return "Every weekday" }
        if days == [1, 7] { return "Every weekend" }
        let names = days.sorted().map { String(dayNames[$0 - 1].prefix(3)) }
        return "Every " + names.joined(separator: ", ")
    }
}

/// How often rules may fire: each rule waits out its own pause between firings,
/// and all of them together fire at most `ceiling` times a minute. Past that,
/// every rule is held for `holdSeconds`, and the engine says so — once — so that
/// a rule that answers its own output, or a terminal printing a matched line in a
/// loop, cannot bury the person in banners.
struct AutomationLimiter {
    static let ceiling = 20
    static let window: TimeInterval = 60
    static let holdSeconds: TimeInterval = 60

    enum Decision: Equatable {
        case fire
        /// The rule fired too recently.
        case coolingDown
        /// Everything is held. `justStarted` is true the first time, to say so once.
        case held(justStarted: Bool)
    }

    private(set) var lastFired: [UUID: Date] = [:]
    private(set) var recent: [Date] = []
    private(set) var heldUntil: Date?

    /// Whether `rule` may fire `now`, and, when it may, a note that it did.
    mutating func permit(_ rule: AutomationRule, now: Date) -> Decision {
        if let until = heldUntil {
            if now < until { return .held(justStarted: false) }
            heldUntil = nil
        }
        if let last = lastFired[rule.id], now.timeIntervalSince(last) < Double(max(rule.cooldownSeconds, AutomationRule.minimumCooldown)) {
            return .coolingDown
        }
        recent.removeAll { now.timeIntervalSince($0) >= Self.window }
        if recent.count >= Self.ceiling {
            heldUntil = now.addingTimeInterval(Self.holdSeconds)
            recent.removeAll()
            return .held(justStarted: true)
        }
        recent.append(now)
        lastFired[rule.id] = now
        return .fire
    }

    /// Forgets a rule, when it is changed or removed, so a fixed rule is not held
    /// back by the firings of the old one.
    mutating func forget(_ id: UUID) {
        lastFired.removeValue(forKey: id)
    }
}
