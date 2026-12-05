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
        let e = CommandExplainer.explain(text, context: context)
        self.text = text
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
