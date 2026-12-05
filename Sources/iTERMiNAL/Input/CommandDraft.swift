import Foundation

/// A command line as structured data: what runs, with which options and arguments, and what
/// is known about each.
///
/// It is the explainer's parse made public, not a second parser, so the Cheatsheet, the
/// builder and the validator read one reading of the line. `text` is the line as written, and
/// an edit goes through the same functions the Cheatsheet page already uses
/// (`toggleFlag`, `fillPlaceholder`, `useSubcommand`) and reads the result again, so the
/// draft and the text cannot disagree.
///
/// A draft says what the table knows. `isClean` is true only when nothing was found wrong and
/// nothing was left unread: a tool the table lacks, or a command substitution, keeps it false.
/// It never means the command is safe: see `risk`.
struct CommandDraft: Equatable {
    /// A flag as used: which one, what it was given, and what the table says about it.
    struct Option: Equatable {
        /// The flag's first name in the table (`--ignore-case` is `-i`).
        var name: String
        /// How it was typed.
        var typed: String
        var value: String?
        /// What the value is; nil for a flag that takes none.
        var kind: ValueKind?
        /// What using this flag risks by itself.
        var risk: Risk
        var detail: String
        /// The flag needs a value and the line has none.
        var missingValue: Bool
    }

    /// A plain argument, by its place.
    struct Argument: Equatable {
        /// As written, quotes included.
        var text: String
        /// What the program receives.
        var value: String
        /// What the table says it is (the pattern to look for, a file to search).
        var role: String
        /// The name inside `{{name}}`, for an argument still to be filled in.
        var placeholder: String?
    }

    /// One command of the line, between pipes and the like.
    struct Stage: Equatable {
        /// The program, nil for an empty stage or one still to be chosen.
        var executable: String?
        /// The table has a page for it. False means its flags and arguments are not checked.
        var isKnown: Bool
        var subcommand: String?
        var options: [Option]
        var arguments: [Argument]
        /// Words that look like flags the table does not list for this program.
        var unrecognized: [String]
        /// The stage contains `$(…)` or backticks, which are not read.
        var runsInnerCommand: Bool
    }

    var text: String
    var stages: [Stage]
    /// What joins the stages, in order: `|`, `&&`, `||`, `;`.
    var links: [String]
    var sentence: String
    /// Everything the check found that is a warning or worse.
    var problems: [CommandExplainer.Issue]
    var risk: CommandExplainer.RiskAssessment

    init(_ text: String, context: CommandExplainer.Context = CommandExplainer.Context()) {
        self.init(CommandExplainer.explain(text, context: context))
    }

    /// The draft of a line already explained.
    init(_ e: CommandExplainer.Explanation) {
        self.text = e.text
        self.links = e.links.map(\.op)
        self.sentence = e.sentence
        self.problems = e.issues.filter { $0.level != .info }
        self.risk = e.risk
        self.stages = e.stages.map { st in
            let roles = st.rows.filter { $0.kind == .arg }
            return Stage(
                executable: st.command,
                isKnown: st.spec != nil,
                subcommand: st.subcommand?.names[0],
                options: st.uses.filter { !$0.synthetic }.map { u in
                    Option(name: u.entry.names[0], typed: u.typed, value: u.value, kind: u.entry.valueKind,
                           risk: u.entry.risk, detail: u.entry.detail, missingValue: u.missingValue)
                },
                arguments: st.positional.enumerated().map { i, w in
                    Argument(text: w.raw, value: w.value, role: i < roles.count ? roles[i].label : "An argument",
                             placeholder: CommandExplainer.placeholderName(w.value))
                },
                unrecognized: st.unknown.map(\.value),
                runsInnerCommand: CommandExplainer.runsInnerCommand(st))
        }
    }

    /// The line to run.
    var commandLine: String { text }

    /// The parts nothing was checked for: programs the table does not know, and command
    /// substitutions. Empty means every part was read.
    var uncheckedParts: [String] {
        var out: [String] = []
        for st in stages {
            if !st.isKnown, let name = st.executable, !out.contains(name) { out.append(name) }
            if st.runsInnerCommand, !out.contains("a command substitution") { out.append("a command substitution") }
        }
        return out
    }

    /// Nothing was found wrong and nothing was left unread. Not a claim that the command is safe.
    var isClean: Bool { problems.isEmpty && uncheckedParts.isEmpty && risk.level == .normal }

    /// The few words a badge says about the line's risk; nil when no command is written yet.
    /// There is no word for safe: nothing here can say that.
    var riskBadge: String? {
        guard stages.contains(where: { $0.executable != nil }) else { return nil }
        switch risk.level {
        case .destructive: return "Destructive"
        case .careful: return "Careful"
        case .normal: return uncheckedParts.isEmpty ? "No known risk" : "Not fully checked"
        }
    }

    // MARK: Edits

    /// The draft with `flag` of `program` added, or taken out when it is there.
    func toggling(_ flag: SpecEntry, of program: String, subcommand: String? = nil,
                  context: CommandExplainer.Context = CommandExplainer.Context()) -> CommandDraft {
        CommandDraft(CommandExplainer.toggleFlag(in: text, program: program, flag: flag, subcommand: subcommand, context: context), context: context)
    }

    /// The draft with `subcommand` of `program` in place of the one there.
    func using(subcommand: String, of program: String,
               context: CommandExplainer.Context = CommandExplainer.Context()) -> CommandDraft {
        CommandDraft(CommandExplainer.useSubcommand(in: text, program: program, subcommand: subcommand, context: context), context: context)
    }

    /// The draft with the `index`th `{{name}}` filled in, or nil when there is no such one.
    func filling(placeholder index: Int, with value: String, expand: Bool = false,
                 context: CommandExplainer.Context = CommandExplainer.Context()) -> CommandDraft? {
        CommandExplainer.fillPlaceholder(in: text, index: index, with: value, expand: expand).map { CommandDraft($0, context: context) }
    }
}

// MARK: - The form

extension CommandDraft {
    /// One control of a form for a step: a flag, or an argument slot. Everything a view needs to
    /// draw it comes from the table, so what the controls are can be checked without a window.
    struct Field: Equatable, Identifiable {
        enum Source: Equatable {
            /// A flag by its first name; `occurrence` counts the times a repeated one is on the line.
            case flag(name: String, occurrence: Int = 0)
            /// A slot by its place among the tool's `arg` lines, and which of the words it holds.
            case argument(slot: Int, occurrence: Int)
        }

        var stage: Int
        var source: Source
        /// The flag as the table shows it, or the argument's role.
        var label: String
        /// What the flag does; empty for an argument, whose label says it.
        var detail: String
        /// What the value is; nil for a flag that takes none.
        var kind: ValueKind?
        var group: String
        var isOn: Bool
        /// What the program receives, when the line gives one.
        var value: String?
        /// Why the flag cannot be turned on, when something on the line rules it out.
        var disabledReason: String?
        /// What using the flag risks by itself.
        var risk: Risk = .normal
        /// The shell works on the value as it is written now.
        var isExpanded = false
        /// What is wrong with the value for its kind.
        var problem: String?

        var id: String {
            switch source {
            case .flag(let name, let n): return "s\(stage).flag.\(name)" + (n > 0 ? ".\(n)" : "")
            case .argument(let slot, let n): return "s\(stage).arg\(slot).\(n)"
            }
        }
    }

    /// The controls for one step whose program the table knows.
    struct Form: Equatable {
        var stage: Int
        var program: String
        var subcommand: String?
        var arguments: [Field]
        var options: [Field]
        /// Every plain argument on the line has a field. When not, a view has to offer them as words.
        var coversArguments: Bool

        /// The options' sections, in the order the table first names them.
        var groups: [String] {
            var out: [String] = []
            for field in options where !out.contains(field.group) { out.append(field.group) }
            return out
        }
    }

    /// The section for flags the table puts in none.
    static let otherGroup = "Options"
    /// The section for a tool's own flags typed before its subcommand.
    static let beforeSubcommandGroup = "Before the subcommand"

    func forms(context: CommandExplainer.Context = CommandExplainer.Context()) -> [Form] {
        CommandExplainer.explain(text, context: context).stages.compactMap { st in
            guard let spec = st.spec, let program = st.command else { return nil }
            var arguments: [Field] = []
            var placed = 0
            for (j, slot) in spec.args.enumerated() where slot.unless.isEmpty || !st.hasAny(slot.unless) {
                let words = st.positional.indices.filter { CommandExplainer.argSlot(st, $0) == slot }.map { st.positional[$0] }
                placed += words.count
                for n in 0..<max(1, words.count) {
                    let word = n < words.count ? words[n] : nil
                    var field = Field(stage: st.index, source: .argument(slot: j, occurrence: n), label: slot.role, detail: "",
                                      kind: slot.kind, group: "", isOn: word != nil, value: word?.value, disabledReason: nil)
                    if let word, !CommandExplainer.isPlaceholder(word.value) {
                        field.isExpanded = CommandExplainer.isExpanded(raw: word.raw, value: word.value)
                        if !field.isExpanded { field.problem = CommandExplainer.mismatch(word.value, slot.kind, named: "“\(slot.role)”") }
                    }
                    arguments.append(field)
                }
            }
            let used = st.uses.filter { !$0.synthetic || $0.shorthand }
            func fields(_ entry: SpecEntry, group: String) -> [Field] {
                let matching = used.filter { $0.entry.names.contains(entry.names[0]) }
                let blocker = matching.isEmpty ? used.first { entry.excludes($0.entry) } : nil
                // A flag that takes a value can be given again, each time with its own.
                let count = entry.takesValue ? max(1, matching.count) : 1
                return (0..<count).map { n in
                    let use = n < matching.count ? matching[n] : nil
                    var field = Field(stage: st.index, source: .flag(name: entry.names[0], occurrence: n), label: entry.display,
                                      detail: entry.detail, kind: entry.valueKind, group: group, isOn: use != nil, value: use?.value,
                                      disabledReason: blocker.map { "conflicts with \($0.typed)" }, risk: entry.risk)
                    if let use, let value = use.value {
                        field.isExpanded = CommandExplainer.isExpanded(raw: CommandExplainer.rawValue(of: use, in: text), value: value)
                        field.problem = CommandExplainer.valueProblem(use, in: st, text: text)?.text
                    }
                    return field
                }
            }
            let own = spec.options(after: st.subcommand)
            var options = own.flatMap { fields($0, group: $0.group ?? Self.otherGroup) }
            if st.subcommand != nil {
                options += spec.options.filter { entry in
                    used.contains { $0.entry == entry } && !own.contains { $0.names[0] == entry.names[0] }
                }.flatMap { fields($0, group: Self.beforeSubcommandGroup) }
            }
            return Form(stage: st.index, program: program, subcommand: st.subcommand?.names[0], arguments: arguments,
                        options: options, coversArguments: !spec.args.isEmpty && placed == st.positional.count)
        }
    }

    /// The line a builder starts `program` with: the program, and what the table says its first
    /// arguments start as.
    static func starter(for program: String) -> String {
        let starts = CommandSpecs.spec(named: program)?.args.prefix { $0.start != nil }.compactMap(\.start) ?? []
        return ([program] + starts).joined(separator: " ")
    }

    /// A number field's value one step up or down, or nil when it holds no number to step from.
    static func stepped(_ value: String, by delta: Int, kind: ValueKind) -> String? {
        guard kind == .number || kind == .signedNumber else { return nil }
        if value.isEmpty { return delta > 0 ? "1" : nil }
        guard let n = Int(value), !n.addingReportingOverflow(delta).overflow else { return nil }
        let next = n + delta
        if kind == .number { return next < 0 || value.hasPrefix("-") || value.hasPrefix("+") ? nil : String(next) }
        return (value.hasPrefix("+") && next >= 0 ? "+" : "") + String(next)
    }

    /// The draft with `field`'s flag added, or taken out when it is there. An argument is left alone.
    func toggling(_ field: Field, context: CommandExplainer.Context = CommandExplainer.Context()) -> CommandDraft {
        guard case .flag(let name, 0) = field.source,
              let (program, sub, entry) = flag(name, stage: field.stage, context: context) else { return self }
        return CommandDraft(CommandExplainer.toggleFlag(in: text, program: program, flag: entry, subcommand: sub,
                                                        stage: field.stage, context: context), context: context)
    }

    /// The draft with `field` given `value`. A flag that is not on the line is added first.
    func setting(_ field: Field, to value: String, expand: Bool = false,
                 context: CommandExplainer.Context = CommandExplainer.Context()) -> CommandDraft {
        switch field.source {
        case .argument(let slot, let n):
            return CommandDraft(CommandExplainer.setArgument(in: text, stage: field.stage, slot: slot, occurrence: n, to: value,
                                                             expand: expand, context: context), context: context)
        case .flag(let name, let n):
            guard field.kind != nil, !value.isEmpty else { return self }
            var line = self
            if n == 0, use(name, stage: field.stage, context: context) == nil { line = toggling(field, context: context) }
            guard let use = line.use(name, occurrence: n, stage: field.stage, context: context) else { return self }
            return CommandDraft(CommandExplainer.setValue(in: line.text, of: use, to: value, expand: expand), context: context)
        }
    }

    private func use(_ name: String, occurrence: Int = 0, stage: Int, context: CommandExplainer.Context) -> CommandExplainer.Use? {
        let stages = CommandExplainer.explain(text, context: context).stages
        guard stages.indices.contains(stage) else { return nil }
        let found = stages[stage].uses.filter { ($0.shorthand || !$0.synthetic) && $0.entry.names.contains(name) }
        return found.indices.contains(occurrence) ? found[occurrence] : nil
    }

    private func flag(_ name: String, stage: Int, context: CommandExplainer.Context) -> (String, String?, SpecEntry)? {
        let stages = CommandExplainer.explain(text, context: context).stages
        guard stages.indices.contains(stage), let spec = stages[stage].spec, let program = stages[stage].command,
              let entry = (spec.options(after: stages[stage].subcommand) + spec.options).first(where: { $0.names[0] == name }) else { return nil }
        return (program, stages[stage].subcommand?.names[0], entry)
    }

    // MARK: Suggestions

    /// Values worth offering for a value of `kind`. `name` (a placeholder's) is only consulted for
    /// plain text, and never to offer a number: a number is offered when the table says it is one.
    static func suggestions(kind: ValueKind, name: String = "") -> [String] {
        let files = ["notes.txt", "names.txt", "server.log", "data.csv", "readme.md"]
        let folders = [".", "src", "photos"]
        let words = ["error", "warn", "TODO"]
        switch kind {
        case .number: return ["3", "5", "10", "20"]
        case .signedNumber: return ["5", "+5", "-5"]
        case .file: return files
        case .folder: return folders
        case .glob: return ["*.txt", "*.log", "*.md"]
        case .regex: return ["error", "^TODO", "warn|error"]
        case .choice(let choices): return choices.map(\.value)
        case .text:
            let n = name.lowercased()
            if n.contains("folder") || n.contains("dir") { return folders }
            if n.contains("file") || n.contains("path") { return files }
            if n.contains("text") || n.contains("pattern") || n.contains("query") || n.contains("string") { return words }
            if n.contains("branch") { return ["main", "dev"] }
            return []
        }
    }

    /// Values worth offering for the `index`th `{{name}}` of an explained line, from what the table
    /// says the flag or argument holding it takes.
    static func suggestions(forPlaceholder index: Int, in e: CommandExplainer.Explanation) -> [String] {
        guard e.placeholders.indices.contains(index) else { return [] }
        let found = e.placeholders[index]
        func holds(_ a: Int, _ b: Int) -> Bool { a <= found.range.lowerBound && found.range.upperBound <= b }
        for st in e.stages {
            for u in st.uses where holds(u.valueWord?.start ?? u.start, u.valueWord?.end ?? u.end) {
                return suggestions(kind: u.entry.valueKind ?? .text, name: found.name)
            }
            for (i, w) in st.positional.enumerated() where holds(w.start, w.end) {
                return suggestions(kind: CommandExplainer.argSlot(st, i)?.kind ?? .text, name: found.name)
            }
        }
        return suggestions(kind: .text, name: found.name)
    }
}
