import SwiftUI

/// The Automations panel: rules of the form when / only if / do, and what they
/// have done since the app started.
///
/// No rule runs a command. A rule can tell you something happened, mark a tab,
/// offer a skill — which you take with Use, and which then sits in the
/// composer's input — or, on a schedule, open a tab with a skill's text at its
/// prompt. Return is always yours.
struct AutomationsView: View {
    @EnvironmentObject private var settings: AppSettings
    @ObservedObject private var engine = AutomationEngine.shared
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.appThemeID) private var appThemeID
    @Environment(\.openSettings) private var openSettings

    @State private var editing: AutomationRule?
    @State private var editingIsNew = false
    /// Relative times ("fired 3m ago") are worked out again on this tick.
    @State private var now = Date()
    private static let clock = Timer.publish(every: 30, on: .main, in: .common).autoconnect()

    var body: some View {
        let theme = Theme.current(for: colorScheme, themeID: appThemeID)
        VStack(alignment: .leading, spacing: 0) {
            header(theme)
            ScrollView {
                VStack(alignment: .leading, spacing: 10) {
                    notices(theme)
                    if settings.automationRules.isEmpty {
                        empty(theme)
                    } else {
                        ForEach(settings.automationRules) { rule in
                            row(rule, theme: theme)
                        }
                    }
                    activity(theme)
                }
                .padding(.horizontal, 28)
                .padding(.bottom, 28)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .onReceive(Self.clock) { now = $0 }
        .sheet(item: $editing) { rule in
            AutomationEditor(rule: rule, isNew: editingIsNew) { saved in
                if let index = settings.automationRules.firstIndex(where: { $0.id == saved.id }) {
                    settings.automationRules[index] = saved
                } else {
                    settings.automationRules.append(saved)
                }
            }
            .environmentObject(settings)
        }
    }

    // MARK: Parts

    private func header(_ theme: Theme) -> some View {
        HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 6) {
                Text("Automations")
                    .font(.system(size: 26, weight: .semibold))
                    .foregroundStyle(theme.textPrimary)
                Text("Get told, or have a command ready, when something happens. Nothing here runs a command: Return is always yours.")
                    .font(.system(size: 13))
                    .foregroundStyle(theme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 16)
            Menu {
                Button("New Rule") { startNew(AutomationRule(name: "", trigger: .commandFinished, action: .notify)) }
                Divider()
                Button("A long command fails where I'm not looking") {
                    var rule = AutomationRule(name: "Long command failed", trigger: .commandFinished, action: .notify)
                    rule.conditions.exit = .failure
                    rule.conditions.minimumSeconds = 60
                    rule.conditions.onlyWhenNotLooking = true
                    startNew(rule)
                }
                Button("An ssh session ends with an error") {
                    var rule = AutomationRule(name: "ssh session dropped", trigger: .sessionEnded, action: .notify)
                    rule.conditions.exit = .failure
                    rule.conditions.place = .remote
                    startNew(rule)
                }
                Button("Output contains text…") {
                    startNew(AutomationRule(name: "", trigger: .outputMatches(OutputPattern(text: "")), action: .mark))
                }
                Button("Every weekday at 9:00…") {
                    startNew(AutomationRule(
                        name: "",
                        trigger: .schedule(.daily(hour: 9, minute: 0, weekdays: [2, 3, 4, 5, 6])),
                        action: .notify
                    ))
                }
            } label: {
                Label("New Rule", systemImage: "plus")
            }
            .fixedSize()
        }
        .padding(.horizontal, 28)
        .padding(.top, 26)
        .padding(.bottom, 22)
    }

    private func startNew(_ rule: AutomationRule) {
        var rule = rule
        if rule.name.isEmpty {
            rule.name = AutomationRule.newName(avoiding: settings.automationRules.map(\.name))
        }
        editingIsNew = true
        editing = rule
    }

    @ViewBuilder
    private func notices(_ theme: Theme) -> some View {
        if let until = engine.heldUntil, until > now {
            note(theme, icon: "pause.circle",
                 text: "Rules are paused until \(until.formatted(date: .omitted, time: .shortened)): they fired more than \(AutomationLimiter.ceiling) times in a minute.")
        }
        let needsIntegration = settings.automationRules.contains { $0.enabled && $0.trigger == .commandFinished }
        if needsIntegration, !settings.shellIntegration {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Image(systemName: "exclamationmark.triangle")
                Text("Rules about commands finishing need shell integration, which is off. It works in zsh.")
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 8)
                Button("Settings…") {
                    SettingsNavigator.request(.terminal)
                    openSettings()
                }
            }
            .font(.system(size: 12))
            .foregroundStyle(theme.textSecondary)
            .padding(10)
            .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(theme.surface))
        }
        if settings.automationRules.contains(where: { $0.enabled && ($0.trigger == .attention || $0.action == .notify) }),
           AttentionSettings.shared.mode == .off {
            note(theme, icon: "bell.slash",
                 text: "Pane attention is off (Settings → Terminal), so rules about attention never fire and Notify shows nothing.")
        }
    }

    private func note(_ theme: Theme, icon: String, text: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Image(systemName: icon)
            Text(text).fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .font(.system(size: 12))
        .foregroundStyle(theme.textSecondary)
        .padding(10)
        .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(theme.surface))
    }

    private func empty(_ theme: Theme) -> some View {
        VStack(spacing: 8) {
            Image(systemName: "clock")
                .font(.system(size: 26, weight: .light))
                .foregroundStyle(theme.textSecondary)
            Text("No automations yet")
                .font(.system(size: 14, weight: .medium))
                .foregroundStyle(theme.textPrimary)
            Text("Hear when a long build fails in another tab, or have a skill ready when a session ends.")
                .font(.system(size: 12))
                .foregroundStyle(theme.textSecondary)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 30)
    }

    private func skillName(_ id: UUID) -> String? {
        settings.skills.first { $0.id == id }?.displayName
    }

    private func row(_ rule: AutomationRule, theme: Theme) -> some View {
        let problems = rule.problems(skills: Set(settings.skills.map(\.id)))
        return VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Toggle("", isOn: enabledBinding(rule.id))
                    .labelsHidden()
                    .toggleStyle(.switch)
                    .controlSize(.small)
                    .disabled(!problems.isEmpty && !rule.enabled)
                    .help(rule.enabled ? "Switch this rule off" : "Switch this rule on")
                Text(rule.displayName)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(theme.textPrimary)
                    .lineLimit(1)
                Spacer()
                if let fired = engine.lastFired(rule.id) {
                    Text(RelativeTime.short(since: fired, now: now) == "now" ? "fired just now" : "fired \(RelativeTime.short(since: fired, now: now)) ago")
                        .font(.system(size: 11))
                        .foregroundStyle(theme.textSecondary)
                }
                Button("Edit") {
                    editingIsNew = false
                    editing = rule
                }
                Button(role: .destructive) {
                    settings.automationRules.removeAll { $0.id == rule.id }
                } label: {
                    Image(systemName: "trash")
                }
                .help("Delete this rule")
            }
            Text(rule.summary(skillName: skillName))
                .font(.system(size: 12))
                .foregroundStyle(theme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
            ForEach(problems, id: \.self) { problem in
                Text(problem)
                    .font(.caption)
                    .foregroundStyle(.red)
            }
        }
        .padding(12)
        .opacity(rule.enabled ? 1 : 0.7)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .strokeBorder(theme.surfaceBorder, lineWidth: 1)
        )
    }

    private func enabledBinding(_ id: UUID) -> Binding<Bool> {
        Binding(
            get: { settings.automationRules.first { $0.id == id }?.enabled ?? false },
            set: { value in
                guard let index = settings.automationRules.firstIndex(where: { $0.id == id }) else { return }
                settings.automationRules[index].enabled = value
            }
        )
    }

    @ViewBuilder
    private func activity(_ theme: Theme) -> some View {
        if !engine.entries.isEmpty {
            HStack {
                Text("Activity")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(theme.textPrimary)
                Text("since iTERMiNAL started; not saved")
                    .font(.system(size: 11))
                    .foregroundStyle(theme.textSecondary)
                Spacer()
                Button("Clear") { engine.clearActivity() }
                    .controlSize(.small)
            }
            .padding(.top, 14)
            ForEach(engine.entries) { entry in
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(entry.time.formatted(date: .omitted, time: .shortened))
                        .font(.system(size: 11, design: .monospaced))
                        .foregroundStyle(theme.textSecondary)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(entry.place.map { "\(entry.ruleName) · \($0)" } ?? entry.ruleName)
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(theme.textPrimary)
                            .lineLimit(1)
                        Text(entry.outcome)
                            .font(.system(size: 11))
                            .foregroundStyle(theme.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: 8)
                    if let offer = entry.offer {
                        if offer.used {
                            Text("Used")
                                .font(.system(size: 11))
                                .foregroundStyle(theme.textSecondary)
                        } else {
                            Button("Use") { engine.use(entry.id) }
                                .controlSize(.small)
                                .disabled(!engine.canUse(offer))
                                .help("Go to that terminal and put the skill in the composer's input. It is not run.")
                        }
                    }
                }
                .padding(.vertical, 4)
            }
        }
    }
}

// MARK: - Editor

/// A rule in a sheet: When, Only if, Do.
private struct AutomationEditor: View {
    @EnvironmentObject private var settings: AppSettings
    @State private var draft: Draft
    let isNew: Bool
    let save: (AutomationRule) -> Void
    @Environment(\.dismiss) private var dismiss

    init(rule: AutomationRule, isNew: Bool, save: @escaping (AutomationRule) -> Void) {
        _draft = State(initialValue: Draft(rule))
        self.isNew = isNew
        self.save = save
    }

    var body: some View {
        let problems = draft.problems(skills: settings.skills)
        VStack(alignment: .leading, spacing: 0) {
            Text(isNew ? "New Rule" : "Edit Rule")
                .font(.headline)
                .padding([.horizontal, .top], 20)
                .padding(.bottom, 8)
            Form {
                TextField("Name", text: $draft.name)
                whenSection
                onlyIfSection
                doSection
                Section {
                    Stepper(value: $draft.cooldownSeconds, in: AutomationRule.minimumCooldown...3600, step: 10) {
                        Text("Wait at least \(ShellIntegration.durationText(Double(draft.cooldownSeconds))) between firings")
                    }
                }
            }
            .formStyle(.grouped)
            if !problems.isEmpty {
                VStack(alignment: .leading, spacing: 4) {
                    ForEach(problems, id: \.self) { problem in
                        Text(problem).font(.caption).foregroundStyle(.red)
                    }
                }
                .padding(.horizontal, 20)
            }
            HStack {
                Text("Nothing a rule does runs a command.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Spacer()
                Button("Cancel") { dismiss() }
                    .keyboardShortcut(.cancelAction)
                Button("Save") {
                    save(draft.rule)
                    dismiss()
                }
                .keyboardShortcut(.defaultAction)
                .disabled(!problems.isEmpty)
            }
            .padding(20)
        }
        .frame(width: 520, height: 620)
    }

    // MARK: When

    private var whenSection: some View {
        Section("When") {
            Picker("", selection: $draft.triggerKind) {
                ForEach(Draft.TriggerKind.allCases, id: \.self) { kind in
                    Text(kind.title).tag(kind)
                }
            }
            .labelsHidden()
            switch draft.triggerKind {
            case .commandFinished:
                if !settings.shellIntegration {
                    Text("Needs shell integration (Settings → Terminal), which is off. It works in zsh.")
                        .font(.caption).foregroundStyle(.secondary)
                }
            case .attention:
                Text("A bell, a program asking for attention, or a long command finishing in another tab. Needs Pane attention on.")
                    .font(.caption).foregroundStyle(.secondary)
            case .output:
                TextField("Text to look for", text: $draft.patternText)
                    .font(.system(size: 12, design: .monospaced))
                Toggle("Regular expression", isOn: $draft.patternIsRegex)
                Toggle("Match case", isOn: $draft.patternCaseSensitive)
                Text("Read one line at a time, only in terminals that match Where below. Output can be written by anyone, so a rule about it can only notify or mark.")
                    .font(.caption).foregroundStyle(.secondary)
            case .schedule:
                Picker("Repeat", selection: $draft.scheduleIsDaily) {
                    Text("At a time of day").tag(true)
                    Text("Every so often").tag(false)
                }
                if draft.scheduleIsDaily {
                    HStack {
                        Picker("At", selection: $draft.hour) {
                            ForEach(0..<24, id: \.self) { Text(String(format: "%02d", $0)).tag($0) }
                        }
                        .fixedSize()
                        Picker(":", selection: $draft.minute) {
                            ForEach(Array(stride(from: 0, to: 60, by: 5)), id: \.self) { Text(String(format: "%02d", $0)).tag($0) }
                        }
                        .fixedSize()
                    }
                    HStack(spacing: 4) {
                        ForEach(1...7, id: \.self) { day in
                            Toggle(Draft.dayLetters[day - 1], isOn: weekdayBinding(day))
                                .toggleStyle(.button)
                                .controlSize(.small)
                        }
                    }
                    Text(AutomationMatching.daysText(draft.weekdays))
                        .font(.caption).foregroundStyle(.secondary)
                } else {
                    Stepper(value: $draft.everyMinutes, in: AutomationSchedule.minimumInterval...AutomationSchedule.maximumInterval, step: 5) {
                        Text(AutomationMatching.scheduleText(.every(minutes: draft.everyMinutes)))
                    }
                }
                Text("Only while iTERMiNAL is running. A time missed while the Mac slept is listed as missed, not run late.")
                    .font(.caption).foregroundStyle(.secondary)
            case .sessionEnded:
                EmptyView()
            }
        }
    }

    private func weekdayBinding(_ day: Int) -> Binding<Bool> {
        Binding(
            get: { draft.weekdays.contains(day) },
            set: { on in
                if on { draft.weekdays.insert(day) } else { draft.weekdays.remove(day) }
            }
        )
    }

    // MARK: Only if

    @ViewBuilder
    private var onlyIfSection: some View {
        if draft.triggerKind != .schedule {
            Section("Only if") {
                if draft.triggerKind == .commandFinished || draft.triggerKind == .sessionEnded {
                    Picker("It", selection: $draft.exit) {
                        Text(draft.triggerKind == .commandFinished ? "Succeeds or fails" : "Ends either way").tag(AutomationConditions.ExitFilter.any)
                        Text("Succeeds (status 0)").tag(AutomationConditions.ExitFilter.success)
                        Text("Fails (any other status)").tag(AutomationConditions.ExitFilter.failure)
                    }
                }
                if draft.triggerKind == .commandFinished {
                    Toggle("It ran at least", isOn: $draft.useMinimum)
                    if draft.useMinimum {
                        Stepper(value: $draft.minimumSeconds, in: 1...86_400, step: draft.minimumSeconds < 60 ? 5 : 30) {
                            Text(ShellIntegration.durationText(Double(draft.minimumSeconds)))
                        }
                    }
                    Toggle("The command matches", isOn: $draft.useCommandPattern)
                    if draft.useCommandPattern {
                        TextField("make *", text: $draft.commandPattern)
                            .font(.system(size: 12, design: .monospaced))
                        Text("The whole line as you typed it; * is any run of characters and ? one. Case matters.")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                }
                Picker("Where", selection: $draft.placeKind) {
                    Text("Any terminal").tag(Draft.PlaceKind.anywhere)
                    Text("On this Mac").tag(Draft.PlaceKind.local)
                    Text("Over ssh").tag(Draft.PlaceKind.remote)
                    if !settings.sshConnections.isEmpty {
                        Text("To one saved host").tag(Draft.PlaceKind.host)
                    }
                }
                if draft.placeKind == .host {
                    Picker("Host", selection: $draft.hostID) {
                        Text("Choose…").tag(UUID?.none)
                        ForEach(settings.sshConnections) { connection in
                            Text(connection.name.isEmpty ? connection.destination : connection.name)
                                .tag(UUID?.some(connection.id))
                        }
                    }
                }
                Toggle("You are not looking at it", isOn: $draft.onlyWhenNotLooking)
            }
        }
    }

    // MARK: Do

    private var doSection: some View {
        Section("Do") {
            Picker("", selection: $draft.actionKind) {
                ForEach(draft.allowedActions, id: \.self) { kind in
                    Text(kind.title).tag(kind)
                }
            }
            .labelsHidden()
            .onChange(of: draft.triggerKind) {
                if !draft.allowedActions.contains(draft.actionKind) { draft.actionKind = .notify }
            }
            switch draft.actionKind {
            case .notify:
                Text("Marks the tab, and shows a system banner when Pane attention allows banners.")
                    .font(.caption).foregroundStyle(.secondary)
            case .mark:
                Text("Marks the tab in the sidebar, quietly.")
                    .font(.caption).foregroundStyle(.secondary)
            case .offerSkill, .openTab:
                if settings.skills.isEmpty {
                    Text("There are no skills yet. Save one on the Skills page first.")
                        .font(.caption).foregroundStyle(.secondary)
                } else {
                    Picker("Skill", selection: $draft.skillID) {
                        Text("Choose…").tag(UUID?.none)
                        ForEach(settings.skills) { skill in
                            Text(skill.displayName).tag(UUID?.some(skill.id))
                        }
                    }
                    if let id = draft.skillID, let skill = settings.skills.first(where: { $0.id == id }) {
                        Text(Skill.normalized(skill.text))
                            .font(.system(size: 11, design: .monospaced))
                            .foregroundStyle(.secondary)
                            .lineLimit(4)
                        ForEach(CommandRisk.warnings(for: Skill.normalized(skill.text)), id: \.self) { warning in
                            Label(warning, systemImage: "exclamationmark.triangle")
                                .font(.caption)
                                .foregroundStyle(.orange)
                        }
                    }
                }
                if draft.actionKind == .openTab {
                    TextField("In folder (optional)", text: $draft.directory, prompt: Text("~/work"))
                    Text("Opens a tab on this Mac with the skill's text at the prompt. It is not run.")
                        .font(.caption).foregroundStyle(.secondary)
                } else {
                    Text("Listed under Activity with a Use button, which goes to that terminal and puts the text in the composer's input. It is not run.")
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
        }
    }
}

/// The editor's working copy of a rule, flat, so each control has a field of its
/// own and switching the trigger back and forth does not lose what was typed.
private struct Draft {
    enum TriggerKind: CaseIterable, Hashable {
        case commandFinished, sessionEnded, attention, output, schedule

        var title: String {
            switch self {
            case .commandFinished: return "A command finishes"
            case .sessionEnded: return "A terminal ends"
            case .attention: return "A terminal asks for attention"
            case .output: return "Output contains text"
            case .schedule: return "On a schedule"
            }
        }
    }

    enum PlaceKind: Hashable { case anywhere, local, remote, host }

    enum ActionKind: Hashable {
        case notify, mark, offerSkill, openTab

        var title: String {
            switch self {
            case .notify: return "Notify"
            case .mark: return "Mark the tab"
            case .offerSkill: return "Offer a skill"
            case .openTab: return "Open a tab with a skill"
            }
        }
    }

    static let dayLetters = ["S", "M", "T", "W", "T", "F", "S"]

    let id: UUID
    var name: String
    var enabled: Bool
    var cooldownSeconds: Int
    var triggerKind: TriggerKind
    var patternText = ""
    var patternIsRegex = false
    var patternCaseSensitive = false
    var scheduleIsDaily = true
    var hour = 9
    var minute = 0
    var weekdays: Set<Int> = [2, 3, 4, 5, 6]
    var everyMinutes = 30
    var exit: AutomationConditions.ExitFilter
    var useMinimum: Bool
    var minimumSeconds: Int
    var useCommandPattern: Bool
    var commandPattern: String
    var placeKind: PlaceKind
    var hostID: UUID?
    var onlyWhenNotLooking: Bool
    var actionKind: ActionKind = .notify
    var skillID: UUID?
    var directory = ""
    /// What the rule had that this editor cannot show, kept as it was.
    private var unsupportedTrigger: String?
    private var unsupportedAction: String?

    init(_ rule: AutomationRule) {
        id = rule.id
        name = rule.name
        enabled = rule.enabled
        cooldownSeconds = rule.cooldownSeconds
        switch rule.trigger {
        case .commandFinished: triggerKind = .commandFinished
        case .sessionEnded: triggerKind = .sessionEnded
        case .attention: triggerKind = .attention
        case .outputMatches(let pattern):
            triggerKind = .output
            patternText = pattern.text
            patternIsRegex = pattern.isRegex
            patternCaseSensitive = pattern.caseSensitive
        case .schedule(let schedule):
            triggerKind = .schedule
            switch schedule {
            case .daily(let h, let m, let days):
                scheduleIsDaily = true
                hour = h
                minute = m - m % 5
                weekdays = days
            case .every(let minutes):
                scheduleIsDaily = false
                everyMinutes = minutes
            }
        case .unsupported(let kind):
            triggerKind = .commandFinished
            unsupportedTrigger = kind
        }
        let conditions = rule.conditions
        exit = conditions.exit
        useMinimum = conditions.minimumSeconds != nil
        minimumSeconds = conditions.minimumSeconds ?? 60
        useCommandPattern = conditions.commandPattern != nil
        commandPattern = conditions.commandPattern ?? ""
        switch conditions.place {
        case .anywhere: placeKind = .anywhere
        case .local: placeKind = .local
        case .remote: placeKind = .remote
        case .host(let id):
            placeKind = .host
            hostID = id
        }
        onlyWhenNotLooking = conditions.onlyWhenNotLooking
        switch rule.action {
        case .notify: actionKind = .notify
        case .mark: actionKind = .mark
        case .offerSkill(let id):
            actionKind = .offerSkill
            skillID = id
        case .openTab(let id, let folder):
            actionKind = .openTab
            skillID = id
            directory = folder ?? ""
        case .unsupported(let kind):
            unsupportedAction = kind
        }
    }

    /// The actions a trigger allows; the rest are not offered at all.
    var allowedActions: [ActionKind] {
        switch triggerKind {
        case .output: return [.notify, .mark]
        case .schedule: return [.notify, .openTab]
        case .commandFinished, .sessionEnded, .attention: return [.notify, .mark, .offerSkill]
        }
    }

    var rule: AutomationRule {
        let trigger: AutomationTrigger
        if let unsupportedTrigger {
            trigger = .unsupported(unsupportedTrigger)
        } else {
            switch triggerKind {
            case .commandFinished: trigger = .commandFinished
            case .sessionEnded: trigger = .sessionEnded
            case .attention: trigger = .attention
            case .output:
                trigger = .outputMatches(OutputPattern(text: patternText, isRegex: patternIsRegex, caseSensitive: patternCaseSensitive))
            case .schedule:
                trigger = .schedule(scheduleIsDaily
                    ? .daily(hour: hour, minute: minute, weekdays: weekdays)
                    : .every(minutes: everyMinutes))
            }
        }

        var conditions = AutomationConditions()
        if triggerKind == .commandFinished || triggerKind == .sessionEnded { conditions.exit = exit }
        if triggerKind == .commandFinished {
            if useMinimum { conditions.minimumSeconds = minimumSeconds }
            if useCommandPattern { conditions.commandPattern = commandPattern }
        }
        if triggerKind != .schedule {
            switch placeKind {
            case .anywhere: conditions.place = .anywhere
            case .local: conditions.place = .local
            case .remote: conditions.place = .remote
            // No host chosen yet: a placeholder that matches no terminal, which
            // `problems` below refuses to save.
            case .host: conditions.place = .host(hostID ?? UUID())
            }
            conditions.onlyWhenNotLooking = onlyWhenNotLooking
        }

        let action: AutomationAction
        if let unsupportedAction {
            action = .unsupported(unsupportedAction)
        } else {
            switch actionKind {
            case .notify: action = .notify
            case .mark: action = .mark
            case .offerSkill: action = .offerSkill(skillID ?? UUID())
            case .openTab:
                let folder = directory.trimmingCharacters(in: .whitespaces)
                action = .openTab(skill: skillID ?? UUID(), directory: folder.isEmpty ? nil : folder)
            }
        }

        return AutomationRule(
            id: id,
            name: name.trimmingCharacters(in: .whitespacesAndNewlines),
            enabled: enabled,
            trigger: trigger,
            conditions: conditions,
            action: action,
            cooldownSeconds: cooldownSeconds
        )
    }

    /// The rule's own problems, worded for what is on screen: a skill or host
    /// not chosen yet is "choose one", not "no longer exists".
    func problems(skills: [Skill]) -> [String] {
        var found: [String] = []
        let needsSkill = actionKind == .offerSkill || actionKind == .openTab
        if needsSkill, skillID == nil { found.append("Choose a skill.") }
        if triggerKind != .schedule, placeKind == .host, hostID == nil { found.append("Choose a host.") }
        // A tab's prompt takes one line: `newTab(typing:)` would turn the line
        // breaks into spaces, and two commands into one different command.
        if actionKind == .openTab, let id = skillID, let skill = skills.first(where: { $0.id == id }),
           Skill.normalized(skill.text).contains("\n") {
            found.append("A tab's prompt takes one line, and “\(skill.displayName)” has several.")
        }
        let own = rule.problems(skills: Set(skills.map(\.id)))
            .filter { !(needsSkill && skillID == nil && $0.contains("no longer exists")) }
        return found + own
    }
}
