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
            case flag(name: String)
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

        var id: String {
            switch source {
            case .flag(let name): return "s\(stage).flag.\(name)"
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

        /// The options' sections, in the order the table first names them.
        var groups: [String] {
            var out: [String] = []
            for field in options where !out.contains(field.group) { out.append(field.group) }
            return out
        }
    }

    /// The section for flags the table puts in none.
    static let otherGroup = "Options"

    func forms(context: CommandExplainer.Context = CommandExplainer.Context()) -> [Form] {
        CommandExplainer.explain(text, context: context).stages.compactMap { st in
            guard let spec = st.spec, let program = st.command else { return nil }
            var arguments: [Field] = []
            for (j, slot) in spec.args.enumerated() where slot.unless.isEmpty || !st.hasAny(slot.unless) {
                let words = st.positional.indices.filter { CommandExplainer.argSlot(st, $0) == slot }.map { st.positional[$0] }
                for n in 0..<max(1, words.count) {
                    let word = n < words.count ? words[n] : nil
                    arguments.append(Field(stage: st.index, source: .argument(slot: j, occurrence: n), label: slot.role, detail: "",
                                           kind: slot.kind, group: "", isOn: word != nil, value: word?.value, disabledReason: nil))
                }
            }
            let used = st.uses.filter { !$0.synthetic || $0.shorthand }
            let options = spec.options(after: st.subcommand).map { entry -> Field in
                let use = used.first { $0.entry.names.contains(entry.names[0]) }
                let blocker = use == nil ? used.first { entry.excludes($0.entry) } : nil
                return Field(stage: st.index, source: .flag(name: entry.names[0]), label: entry.display, detail: entry.detail,
                             kind: entry.valueKind, group: entry.group ?? Self.otherGroup, isOn: use != nil, value: use?.value,
                             disabledReason: blocker.map { "conflicts with \($0.typed)" })
            }
            return Form(stage: st.index, program: program, subcommand: st.subcommand?.names[0], arguments: arguments, options: options)
        }
    }

    /// The draft with `field`'s flag added, or taken out when it is there. An argument is left alone.
    func toggling(_ field: Field, context: CommandExplainer.Context = CommandExplainer.Context()) -> CommandDraft {
        guard case .flag(let name) = field.source,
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
        case .flag(let name):
            guard field.kind != nil, !value.isEmpty else { return self }
            var line = self
            if use(name, stage: field.stage, context: context) == nil { line = toggling(field, context: context) }
            guard let use = line.use(name, stage: field.stage, context: context) else { return self }
            return CommandDraft(CommandExplainer.setValue(in: line.text, of: use, to: value, expand: expand), context: context)
        }
    }

    private func use(_ name: String, stage: Int, context: CommandExplainer.Context) -> CommandExplainer.Use? {
        let stages = CommandExplainer.explain(text, context: context).stages
        guard stages.indices.contains(stage) else { return nil }
        return stages[stage].uses.first { ($0.shorthand || !$0.synthetic) && $0.entry.names.contains(name) }
    }

    private func flag(_ name: String, stage: Int, context: CommandExplainer.Context) -> (String, String?, SpecEntry)? {
        let stages = CommandExplainer.explain(text, context: context).stages
        guard stages.indices.contains(stage), let spec = stages[stage].spec, let program = stages[stage].command,
              let entry = spec.options(after: stages[stage].subcommand).first(where: { $0.names[0] == name }) else { return nil }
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
