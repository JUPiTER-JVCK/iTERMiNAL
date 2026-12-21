import Foundation

/// What a flag's value is. It decides which control the builder offers and what
/// is checked about the value, and nothing else: it never makes a command safe.
enum ValueKind: Equatable {
    case text
    /// A whole number, 0 or more: `grep -A 3`.
    case number
    /// A whole number that may start with + or -: `tail -n +5`.
    case signedNumber
    /// A path. Used for any path not known to be a folder.
    case file
    case folder
    /// A wildcard pattern the program itself reads (`find -name '*.log'`), so
    /// it has to reach the program without the shell expanding it first.
    case glob
    case regex
    case choice([Choice])

    struct Choice: Equatable {
        var value: String
        var label: String
    }

    /// The word the table spells it with. A choice is written out in full.
    static func named(_ word: String) -> ValueKind? {
        switch word {
        case "text": return .text
        case "number": return .number
        case "signed-number": return .signedNumber
        case "file": return .file
        case "folder": return .folder
        case "glob": return .glob
        case "regex": return .regex
        default: return nil
        }
    }

    /// The kind a `<placeholder>` name says, when it says one without doubt.
    ///
    /// Deliberately short. `<pattern>` is a glob for `find`, a regular
    /// expression for `grep` and an author pattern for `git`, so it stays text
    /// until the table says which. `<n>` is a number for `git --depth` but `all`
    /// is allowed for `docker --tail`; `<seconds>` takes `2.5` for `curl`;
    /// `<pid>` takes a list for `ps`; `<port>` takes `host:port` for `ssh -D`.
    /// A wrong "must be a number" on a command that works costs more trust than
    /// the check earns, so those are left as text and an explicit `kind:` can
    /// say more.
    ///
    /// No name means a number here, not even `<num>` or `<count>`: BSD `tail`
    /// takes `-n 1k`, and `git log -n -1` means no limit. A flag is a number
    /// only when its line says `kind: number`, written after checking the
    /// macOS man page and the tool itself.
    static func inferred(fromPlaceholder name: String?) -> ValueKind {
        switch name {
        case "file", "path": return .file
        case "dir", "folder", "directory": return .folder
        case "glob": return .glob
        case "regex": return .regex
        default: return .text
        }
    }
}

/// How much harm a flag, or a whole command, could do. A reading of the text
/// for the dangers the table and the explainer know about, and nothing more:
/// `normal` means none was found, never that the command is safe.
enum Risk: Int, Comparable {
    /// No known danger was found.
    case normal
    /// Can overwrite, expose or change things, or reach beyond what was named.
    case careful
    /// Removes or overwrites data in a way that cannot be taken back.
    case destructive

    static func < (a: Risk, b: Risk) -> Bool { a.rawValue < b.rawValue }

    var word: String {
        switch self {
        case .normal: return "normal"
        case .careful: return "careful"
        case .destructive: return "destructive"
        }
    }

    init?(word: String) {
        switch word {
        case "careful": self = .careful
        case "destructive": self = .destructive
        default: return nil
        }
    }
}

/// One flag or one subcommand a tool understands, as the composer lists it.
struct SpecEntry: Equatable {
    /// Every spelling that means it, as typed: `-a`, `--all`. A name that ends
    /// in `=` (`--author=`) has its value written straight after it.
    var names: [String]
    /// The spellings as a list shows them, with what a value looks like:
    /// `-m <message>, --message=<message>`.
    var display: String
    var detail: String
    /// The next word is this flag's value: `-m "text"`.
    var takesSeparateValue: Bool
    /// What the value is, when the table says (`kind:`). It wins over what the
    /// placeholder's name suggests.
    var kind: ValueKind? = nil
    /// What using this flag risks by itself (`risk:`). What the whole command
    /// risks is worked out from every flag and argument together, by
    /// `CommandExplainer`.
    var risk: Risk = .normal
    /// How the flag reads in a sentence about the command (`says:`): "named {v}", with `{v}` where its
    /// value goes. Without one, the sentence uses the flag's description.
    var says: String? = nil
    /// Where the builder puts the flag when it adds it (`place:`). Without one it goes right after
    /// the command word, which is wrong for a tool like `find` that wants its paths first.
    var place: Placement? = nil
    /// The section a form lists the flag under (`group:`). Without one it is with the rest.
    var group: String? = nil
    /// The flag does nothing unless one of these is there too (`requires:`).
    var requires: [String] = []
    /// The tool refuses the flag together with any of these (`conflicts:`).
    var conflicts: [String] = []
    /// The tool takes both, but only one of the two takes effect (`overrides:`).
    var overrides: [String] = []

    /// Whether this flag and `other` cannot both take effect, whichever of the two the table says it on.
    func excludes(_ other: SpecEntry) -> Bool {
        (conflicts + overrides).contains { other.names.contains($0) }
            || (other.conflicts + other.overrides).contains { names.contains($0) }
    }

    enum Placement: Equatable {
        /// After the plain arguments, and before any flag that goes last.
        case afterArgs
        /// At the end of the command: `find -delete`, after every test that narrows it.
        case last
    }

    /// A value follows, separately (`-m text`) or after an `=` (`--author=x`).
    var takesValue: Bool { takesSeparateValue || names.contains { $0.hasSuffix("=") } }

    /// The first `<name>` in how the flag is shown: `num` for `-A <num>`.
    var placeholder: String? {
        guard let open = display.firstIndex(of: "<"), let close = display[open...].firstIndex(of: ">") else { return nil }
        return String(display[display.index(after: open)..<close])
    }

    /// What the value is: written in the table, else read from the placeholder,
    /// else text. Nil for a flag that takes no value.
    var valueKind: ValueKind? {
        guard takesValue else { return nil }
        return kind ?? ValueKind.inferred(fromPlaceholder: placeholder)
    }
}

/// What a plain argument (one that is not a flag or a flag's value) is, by its place.
///
/// A tool lists its slots in order. The last slot covers every argument past it, so
/// `ln`'s "The name of the link" is the second slot and the rest.
struct ArgSlot: Equatable {
    var role: String
    /// What the argument is, when the table says (`kind:`); text otherwise.
    var kind: ValueKind = .text
    /// Taken only by the final argument, and only when there are two or more
    /// (`cp a b c`: the destination; `cp a`: just something to copy).
    var isLast = false
    /// The slot is not there when any of these flags is: `grep -e x file` has no
    /// pattern argument, since the flag gave it.
    var unless: [String] = []
    /// What the argument starts as when the builder starts the command (`start:`): `find` looks in `.`.
    var start: String? = nil
    /// How the argument reads in a sentence ("under {v}"). Without one it is left out of it.
    var says: String? = nil
}

/// Command behavior recorded for one implementation. A missing entry is unknown.
struct CommandBehavior: Equatable {
    enum Stream: String, CaseIterable { case stdin, stdout, stderr }
    enum Format: String { case none, bytes, text, json, unknown }

    struct StreamCase: Equatable {
        var format: Format
        /// Nil describes the stream for every invocation.
        var condition: String?
    }

    enum Effect: String, CaseIterable { case read, write, delete, network }
    enum Occurrence: String { case none, expected, conditional }

    struct EffectCase: Equatable {
        var occurrence: Occurrence
        var detail: String?
    }

    enum AccessLevel: String { case ordinary, resource, elevated }

    struct Access: Equatable {
        var level: AccessLevel
        var detail: String?
    }

    var streams: [Stream: [StreamCase]] = [:]
    var effects: [Effect: EffectCase] = [:]
    var access: Access?
}

/// Evidence about one implementation on one operating system. Missing facts are unknown.
struct CommandVariant: Equatable {
    var operatingSystem: String?
    var implementation: String?
    /// Inclusive versions of the implementation.
    var minimumVersion: String?
    var maximumVersion: String?
    var source: String
    var behavior = CommandBehavior()
    var sourceRevision: String?
    var verificationDate: String?
    var testedRelease: String?
    /// Observed results for a flag or an exact flag and value, e.g. -n=-1.
    var flagFindings: [String: String] = [:]

    func flagFinding(_ flag: String, value: String? = nil) -> String? {
        if let value, let exact = flagFindings["\(flag)=\(value)"] { return exact }
        return flagFindings[flag]
    }
}

/// What the composer knows about one tool.
struct CommandSpec: Equatable {
    var name: String
    /// Observed variants for reference and coverage reporting.
    var variants: [CommandVariant] = []
    /// The tool's own flags. For a tool with subcommands these are the ones
    /// that come before the subcommand: `git -C dir status`.
    var options: [SpecEntry] = []
    var subcommands: [SpecEntry] = []
    /// A subcommand's flags, by the subcommand's first name.
    var subcommandOptions: [String: [SpecEntry]] = [:]
    /// What its plain arguments are, in order. Empty for a tool whose arguments
    /// are named in code (`CommandExplainer.positionalRole`).
    var args: [ArgSlot] = []
    /// The documented reason a positional argument definition is unnecessary.
    var noArgumentsReason: String?
    /// What the tool does, as the start of a sentence ("find files and folders"). A tool that has
    /// one gets its sentence from this, its arguments' and its flags' `says`; one that has not
    /// keeps the plain description the explainer falls back to.
    var verb: String? = nil
    /// The tool runs a command given as its arguments, starting at this plain argument (`runs`):
    /// 1 for `xargs grep -s x`, 2 for `ssh host ls -l`. That word and every one after it belong to
    /// the command it runs, so none of them is one of the tool's own flags. Nil for most tools.
    var runsAt: Int? = nil

    var hasSubcommands: Bool { !subcommands.isEmpty }

    func subcommand(named word: String) -> SpecEntry? {
        subcommands.first { $0.names.contains(word) }
    }

    /// The flags that apply after `subcommand`, or the tool's own before one.
    func options(after subcommand: SpecEntry?) -> [SpecEntry] {
        guard let subcommand else { return options }
        return subcommandOptions[subcommand.names[0]] ?? []
    }
}

/// A short table of common tools, for completing their flags and subcommands
/// with a line on what each does.
///
/// It is written by hand, for the versions macOS ships (BSD `ls`, `grep`, `sed`,
/// `tar`; Apple's `open`), and it is not read from the tools: nothing is run to
/// find out. A tool that is not in it gets no completion, and a flag that is not
/// in it is simply not offered. Foundation only, so the table is checked in CI:
/// every line must parse and no name may be given twice.
///
/// One directive to a line, fields separated by ` | `:
///
///     cmd NAME                          starts a tool
///     opt | NAMES | DESCRIPTION         a flag of the tool
///     sub NAMES | DESCRIPTION           a subcommand
///     sopt SUBS | NAMES | DESCRIPTION   a flag of those subcommands
///     variant OS | IMPLEMENTATION | SOURCE | min: VERSION | max: VERSION
///     no-args | SOURCE OR RATIONALE
///     stream stdin | FORMAT | CONDITION
///     effect read | OCCURRENCE | DETAIL
///     access | LEVEL | DETAIL
///
/// A variant records evidence for the OS and implementation. Either can be `unknown`.
/// Optional bounds are inclusive dotted implementation versions. An omitted bound is unknown.
/// Use `revision:`, `verified:` and `tested:` for the evidence build, date and release.
///
/// `NAMES` are comma-separated. `-m <message>` takes the next word as its value;
/// `--author=<pattern>` takes it after the `=`.
///
/// `runs | N` says the tool runs a command given as its arguments, from the Nth plain argument on
/// (`xargs`, `caffeinate`: 1; `ssh`, after the host: 2). From there every word is that command's,
/// flags included. Only for a tool with no subcommands.
///
/// `does | VERB` says what a tool does, as the start of a sentence; `says: named {v}` on a flag or an
/// `arg` line says how it reads in one. A tool with a `does` line is explained from these.
///
/// `arg | ROLE` says what a plain argument is, in order, with the same optional parts and
/// `unless: -e, -f` (the slot is absent when any of those flags is), `start: .` (what the builder
/// puts there when it starts the command) and a bare `last`
/// (the final argument, when there are two or more). The final slot covers any more.
///
/// A `sub`, `opt` or `sopt` line may end with more ` | key: value` parts:
///
///     kind: number | signed-number | file | folder | glob | regex | text
///     kind: choice f=file d=folder          (what a value may be, and what each means)
///     risk: careful | destructive           (what using the flag does by itself)
///     place: after-args | last              (where an added flag goes, when not after the command)
///     group: Match                          (the section a form lists the flag under)
///     requires: -a, -r                      (does nothing without one of these)
///     conflicts: -c                         (the tool refuses the two together)
///     overrides: -f                         (both are taken, but only one takes effect)
///
/// `kind` overrides what the `<placeholder>`'s name suggests, which is only a
/// fallback (see `ValueKind.inferred`). `risk` is the flag's own; the risk of a
/// whole command is worked out from all of it by `CommandExplainer`.
enum CommandSpecs {
    static func spec(named name: String) -> CommandSpec? {
        table.specs[name]
    }

    /// Everything wrong with the table; empty when it is sound.
    static var problems: [String] { table.problems }

    /// The tools the table covers.
    static var toolNames: [String] { table.specs.keys.sorted() }

    private static let table = parse(text)

    /// Reads the table now if nothing has, so that the first thing to ask for a
    /// program does not wait on it. Safe to call off the main thread.
    static func warmUp() { _ = table }

    /// One for the whole table: making one for each dated `variant` line was most
    /// of the time the table took to read.
    private static let verifiedDateFormatter: ISO8601DateFormatter = {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withFullDate]
        return formatter
    }()

    static let maxDetailLength = 64
    static let maxGroupLength = 24

    // MARK: Parsing

    static func parse(_ text: String) -> (specs: [String: CommandSpec], problems: [String]) {
        var specs: [String: CommandSpec] = [:]
        var problems: [String] = []
        var current: CommandSpec?

        func finish() {
            guard let spec = current else { return }
            // A tool with no flags at all (`dirname`) still has something to say about its arguments.
            if spec.options.isEmpty && spec.subcommands.isEmpty && spec.args.isEmpty {
                problems.append("\(spec.name) has nothing in it")
            }
            // Which argument starts the command would depend on the subcommand, which a `runs` line cannot say.
            if spec.runsAt != nil && !spec.subcommands.isEmpty {
                problems.append("\(spec.name): `runs` is for a tool with no subcommands")
            }
            if spec.noArgumentsReason != nil && (!spec.args.isEmpty || !spec.subcommands.isEmpty || spec.runsAt != nil) {
                problems.append("\(spec.name): `no-args` conflicts with arguments, subcommands or `runs`")
            }
            // A flag named here that the tool does not have would never be seen, and the
            // slot would always be there.
            let flags = Set(spec.options.flatMap(\.names) + spec.subcommandOptions.values.flatMap { $0.flatMap(\.names) })
            for slot in spec.args {
                for name in slot.unless where !flags.contains(name) {
                    problems.append("\(spec.name): `\(name)` in `unless:` is not a flag of \(spec.name)")
                }
            }
            // The same for the flags another flag names, which have to be in the same list.
            for list in [spec.options] + spec.subcommandOptions.sorted(by: { $0.key < $1.key }).map(\.value) {
                let known = Set(list.flatMap(\.names))
                for entry in list {
                    for name in entry.requires + entry.conflicts + entry.overrides {
                        if entry.names.contains(name) { problems.append("\(spec.name): \(entry.names[0]) names itself") }
                        else if !known.contains(name) { problems.append("\(spec.name): `\(name)`, named by \(entry.names[0]), is not a flag beside it") }
                    }
                }
            }
            specs[spec.name] = spec
            current = nil
        }

        let lines = text.components(separatedBy: "\n")
        for (number, raw) in lines.enumerated() {
            let line = raw.trimmingCharacters(in: .whitespaces)
            if line.isEmpty || line.hasPrefix("#") { continue }
            func problem(_ message: String) {
                problems.append("line \(number + 1): \(message): \(line)")
            }

            let allParts = line.components(separatedBy: " | ")
            let head = allParts[0].split(separator: " ", maxSplits: 1).map(String.init)
            guard let directive = head.first else { continue }
            let argument = head.count > 1 ? head[1] : ""
            // What a directive has to say comes first; anything after is a
            // `key: value` part. Counting from the front means a description
            // that contains a colon is never mistaken for one.
            let fixedParts: Int
            switch directive {
            case "opt", "sopt", "variant": fixedParts = 3
            case "sub", "arg", "does", "runs": fixedParts = 2
            default: fixedParts = allParts.count
            }
            let parts = Array(allParts.prefix(fixedParts))
            let attributes = Array(allParts.dropFirst(fixedParts))

            switch directive {
            case "cmd":
                finish()
                guard parts.count == 1, !argument.isEmpty, !argument.contains(" ") else {
                    problem("a cmd line is `cmd name`")
                    continue
                }
                if specs[argument] != nil { problem("\(argument) is described twice") }
                current = CommandSpec(name: argument)

            case "variant":
                guard current != nil, parts.count == 3, !argument.isEmpty else {
                    problem("a variant line is `variant OS | implementation | source`, inside a cmd")
                    continue
                }
                guard let variant = parseVariant(os: argument, implementation: parts[1], source: parts[2],
                                                 bounds: attributes, problem: problem) else { continue }
                if current!.variants.contains(where: {
                    $0.operatingSystem == variant.operatingSystem && $0.implementation == variant.implementation
                }) {
                    problem("the same OS and implementation are described twice")
                    continue
                }
                current!.variants.append(variant)

            case "variant-flag":
                guard let index = current?.variants.indices.last, parts.count == 2,
                      argument.hasPrefix("-"), !argument.dropFirst().isEmpty,
                      !argument.contains(where: \.isWhitespace), !parts[1].isEmpty else {
                    problem("use `variant-flag -f[=value] | observed behavior` after a variant")
                    continue
                }
                guard current!.variants[index].flagFindings[argument] == nil else {
                    problem("the same flag or flag value is described twice for this variant")
                    continue
                }
                current!.variants[index].flagFindings[argument] = parts[1]

            case "stream", "effect", "access":
                guard let index = current?.variants.indices.last else {
                    problem("a \(directive) line needs a preceding variant in the same cmd")
                    continue
                }
                applyBehavior(directive, argument: argument, parts: Array(parts.dropFirst()),
                              to: &current!.variants[index].behavior, problem: problem)

            case "no-args":
                guard current != nil, argument.isEmpty, parts.count == 2, !parts[1].isEmpty,
                      current!.noArgumentsReason == nil else {
                    problem("give one `no-args | source or rationale` inside a cmd")
                    continue
                }
                current!.noArgumentsReason = parts[1]

            case "opt":
                guard current != nil, parts.count == 3, argument.isEmpty else {
                    problem("an opt line is `opt | names | description`, inside a cmd")
                    continue
                }
                guard var entry = entry(names: parts[1], detail: parts[2], isOption: true, problem: problem) else { continue }
                apply(attributes, to: &entry, isOption: true, problem: problem)
                if let clash = clashing(entry, with: current!.options) { problem("\(clash) is given twice") }
                current!.options.append(entry)

            case "sub":
                guard current != nil, parts.count == 2, !argument.isEmpty else {
                    problem("a sub line is `sub names | description`, inside a cmd")
                    continue
                }
                guard var entry = entry(names: argument, detail: parts[1], isOption: false, problem: problem) else { continue }
                apply(attributes, to: &entry, isOption: false, problem: problem)
                if let clash = clashing(entry, with: current!.subcommands) { problem("\(clash) is given twice") }
                current!.subcommands.append(entry)

            case "does":
                guard current != nil, parts.count == 2, argument.isEmpty, attributes.isEmpty else {
                    problem("a does line is `does | what it does`, inside a cmd")
                    continue
                }
                let verb = parts[1].trimmingCharacters(in: .whitespaces)
                guard !verb.isEmpty, !verb.contains("{"), verb.count <= maxDetailLength, !verb.hasSuffix(".") else {
                    problem("what a tool does is one line of at most \(maxDetailLength) characters, with no full stop and no `{`")
                    continue
                }
                if current!.verb != nil { problem("\(current!.name) says what it does twice") }
                current!.verb = verb

            case "runs":
                guard current != nil, parts.count == 2, argument.isEmpty, attributes.isEmpty else {
                    problem("a runs line is `runs | n`, inside a cmd")
                    continue
                }
                guard let n = Int(parts[1].trimmingCharacters(in: .whitespaces)), n >= 1 else {
                    problem("`runs` names the plain argument the command starts at: 1, 2 and so on")
                    continue
                }
                if current!.runsAt != nil { problem("\(current!.name) says where its command starts twice") }
                current!.runsAt = n

            case "arg":
                guard current != nil, parts.count == 2, argument.isEmpty else {
                    problem("an arg line is `arg | role`, inside a cmd")
                    continue
                }
                let role = parts[1].trimmingCharacters(in: .whitespaces)
                guard !role.isEmpty, role.count <= maxDetailLength, !role.hasSuffix(".") else {
                    problem("a role is one line of at most \(maxDetailLength) characters with no full stop")
                    continue
                }
                var slot = ArgSlot(role: role)
                applySlot(attributes, to: &slot, problem: problem)
                if slot.isLast, current!.args.contains(where: \.isLast) { problem("a tool has one last argument") }
                if slot.isLast, current!.args.isEmpty { problem("the last argument comes after another one") }
                if current!.args.contains(where: \.isLast) { problem("no argument comes after the last one") }
                current!.args.append(slot)

            case "sopt":
                guard current != nil, parts.count == 3, !argument.isEmpty else {
                    problem("a sopt line is `sopt subs | names | description`, inside a cmd")
                    continue
                }
                guard var entry = entry(names: parts[1], detail: parts[2], isOption: true, problem: problem) else { continue }
                apply(attributes, to: &entry, isOption: true, problem: problem)
                for word in argument.components(separatedBy: ", ") {
                    guard let sub = current!.subcommand(named: word) else {
                        problem("\(word) is not a subcommand of \(current!.name) (declare it with sub first)")
                        continue
                    }
                    let key = sub.names[0]
                    let existing = current!.subcommandOptions[key] ?? []
                    if let clash = clashing(entry, with: existing) { problem("\(clash) is given twice for \(key)") }
                    current!.subcommandOptions[key, default: []].append(entry)
                }

            default:
                problem("unknown directive `\(directive)`")
            }
        }
        finish()
        return (specs, problems)
    }

    private static func applyBehavior(_ directive: String, argument: String, parts: [String],
                                      to behavior: inout CommandBehavior, problem: (String) -> Void) {
        guard (1...2).contains(parts.count), let value = parts.first, !value.isEmpty else {
            problem("a \(directive) line needs a value and can have one condition or detail")
            return
        }
        let detail = parts.count == 2 ? parts[1] : nil
        guard detail != "" else {
            problem("omit an empty condition or detail")
            return
        }
        switch directive {
        case "stream":
            guard let stream = CommandBehavior.Stream(rawValue: argument),
                  let format = CommandBehavior.Format(rawValue: value) else {
                problem("use stdin, stdout or stderr with format none, bytes, text, json or unknown")
                return
            }
            let existing = behavior.streams[stream] ?? []
            guard !existing.contains(where: { $0.condition == nil || detail == nil || $0.condition == detail }) else {
                problem("use one unconditional stream format or distinct conditions")
                return
            }
            behavior.streams[stream, default: []].append(.init(format: format, condition: detail))
        case "effect":
            guard let effect = CommandBehavior.Effect(rawValue: argument),
                  let occurrence = CommandBehavior.Occurrence(rawValue: value),
                  behavior.effects[effect] == nil, occurrence != .conditional || detail != nil else {
                problem("record each effect once as none, expected or conditional with a condition")
                return
            }
            behavior.effects[effect] = .init(occurrence: occurrence, detail: detail)
        default: // access
            guard argument.isEmpty, let level = CommandBehavior.AccessLevel(rawValue: value), behavior.access == nil else {
                problem("record access once as ordinary, resource or elevated")
                return
            }
            behavior.access = .init(level: level, detail: detail)
        }
    }

    private static func parseVariant(os: String, implementation: String, source: String, bounds: [String],
                                     problem: (String) -> Void) -> CommandVariant? {
        let os = os.trimmingCharacters(in: .whitespaces)
        let implementation = implementation.trimmingCharacters(in: .whitespaces)
        let source = source.trimmingCharacters(in: .whitespaces)
        guard !os.isEmpty, !implementation.isEmpty, !source.isEmpty, source != "unknown",
              os != "unknown" || implementation != "unknown" else {
            problem("a variant needs a source and at least one known fact about its OS or implementation")
            return nil
        }
        var versions: [String: (text: String, components: [Int])] = [:]
        var provenance: [String: String] = [:]
        for bound in bounds {
            let parts = bound.split(separator: ":", maxSplits: 1, omittingEmptySubsequences: false)
            guard parts.count == 2 else {
                problem("a variant attribute is a `key: value` part")
                return nil
            }
            let key = String(parts[0])
            let value = parts[1].trimmingCharacters(in: .whitespaces)
            if ["revision", "verified", "tested"].contains(key) {
                guard !value.isEmpty, provenance[key] == nil else {
                    problem("give one nonempty value for `\(key):`")
                    return nil
                }
                if key == "verified" {
                    let formatter = verifiedDateFormatter
                    guard let date = formatter.date(from: value), formatter.string(from: date) == value else {
                        problem("a verification date uses YYYY-MM-DD")
                        return nil
                    }
                }
                provenance[key] = value
                continue
            }
            guard key == "min" || key == "max", implementation != "unknown" else {
                problem("a known implementation can have `min:` and `max:` version bounds")
                return nil
            }
            guard versions[key] == nil else {
                problem("the `\(key):` implementation version is given twice")
                return nil
            }
            let segments = value.split(separator: ".", omittingEmptySubsequences: false)
            var components = segments.compactMap { segment in
                segment.utf8.allSatisfy { (48...57).contains($0) } ? Int(segment) : nil
            }
            guard !components.isEmpty, components.count == segments.count else {
                problem("an implementation version uses dot-separated whole numbers")
                return nil
            }
            while components.last == 0 { components.removeLast() }
            versions[key] = (value, components)
        }
        let minimum = versions["min"]
        let maximum = versions["max"]
        if let minimum, let maximum, maximum.components.lexicographicallyPrecedes(minimum.components) {
            problem("the maximum implementation version precedes the minimum")
            return nil
        }
        return CommandVariant(operatingSystem: os == "unknown" ? nil : os,
                              implementation: implementation == "unknown" ? nil : implementation,
                              minimumVersion: minimum?.text, maximumVersion: maximum?.text, source: source,
                              sourceRevision: provenance["revision"], verificationDate: provenance["verified"],
                              testedRelease: provenance["tested"])
    }

    /// Reads the trailing `key: value` parts of a line into the entry. A part
    /// it does not understand is a problem, never silently dropped: a typo in
    /// `risk:` would otherwise leave a destructive flag looking harmless.
    private static func apply(_ attributes: [String], to entry: inout SpecEntry, isOption: Bool, problem: (String) -> Void) {
        var seen = Set<String>()
        for attribute in attributes {
            guard let colon = attribute.firstIndex(of: ":") else {
                problem("`\(attribute)` is not a `key: value` part")
                continue
            }
            let key = attribute[..<colon].trimmingCharacters(in: .whitespaces)
            let value = attribute[attribute.index(after: colon)...].trimmingCharacters(in: .whitespaces)
            guard seen.insert(key).inserted else {
                problem("`\(key):` is given twice")
                continue
            }
            switch key {
            case "risk":
                guard let risk = Risk(word: value) else {
                    problem("`risk:` is careful or destructive, not `\(value)`")
                    continue
                }
                entry.risk = risk
            case "kind":
                guard isOption, entry.takesValue else {
                    problem("`kind:` is for a flag that takes a value")
                    continue
                }
                if let kind = parseKind(value, problem: problem) { entry.kind = kind }
            case "says":
                guard isOption else {
                    problem("`says:` is for a flag")
                    continue
                }
                if let says = checkedSays(value, takesValue: entry.takesValue, problem: problem) { entry.says = says }
            case "place":
                guard isOption else {
                    problem("`place:` is for a flag")
                    continue
                }
                switch value {
                case "after-args": entry.place = .afterArgs
                case "last": entry.place = .last
                default: problem("`place:` is after-args or last, not `\(value)`")
                }
            case "group":
                guard isOption else {
                    problem("`group:` is for a flag")
                    continue
                }
                guard !value.isEmpty, value.count <= maxGroupLength else {
                    problem("`group:` is a name of at most \(maxGroupLength) characters")
                    continue
                }
                entry.group = value
            case "requires", "conflicts", "overrides":
                guard isOption else {
                    problem("`\(key):` is for a flag")
                    continue
                }
                let names = value.components(separatedBy: ",").map { $0.trimmingCharacters(in: .whitespaces) }
                guard !names.contains(where: \.isEmpty) else {
                    problem("`\(key):` is a list of flags, separated by commas")
                    continue
                }
                if key == "requires" { entry.requires = names }
                else if key == "conflicts" { entry.conflicts = names }
                else { entry.overrides = names }
            default:
                problem("`\(key):` is not a part a line can have (they are kind, risk, says, place, group, requires, conflicts and overrides)")
            }
        }
    }

    /// The trailing parts of an `arg` line: `kind: regex`, `unless: -e, -f` and the bare word `last`.
    private static func applySlot(_ attributes: [String], to slot: inout ArgSlot, problem: (String) -> Void) {
        var seen = Set<String>()
        for attribute in attributes {
            let text = attribute.trimmingCharacters(in: .whitespaces)
            if text == "last" {
                if !seen.insert("last").inserted { problem("`last` is given twice") }
                slot.isLast = true
                continue
            }
            guard let colon = text.firstIndex(of: ":") else {
                problem("`\(text)` is not `last` or a `key: value` part")
                continue
            }
            let key = text[..<colon].trimmingCharacters(in: .whitespaces)
            let value = text[text.index(after: colon)...].trimmingCharacters(in: .whitespaces)
            guard seen.insert(key).inserted else {
                problem("`\(key):` is given twice")
                continue
            }
            switch key {
            case "kind":
                if let kind = parseKind(value, problem: problem) { slot.kind = kind }
            case "unless":
                let names = value.components(separatedBy: ",").map { $0.trimmingCharacters(in: .whitespaces) }
                if names.contains(where: \.isEmpty) { problem("`unless:` is a list of flags, separated by commas") }
                else { slot.unless = names }
            case "says":
                if let says = checkedSays(value, takesValue: true, problem: problem) { slot.says = says }
            case "start":
                if value.isEmpty || value.contains(" ") { problem("`start:` is one word") }
                else { slot.start = value }
            default:
                problem("`\(key):` is not a part an arg line can have (they are kind, says, unless, start and last)")
            }
        }
    }

    /// A `says:` fragment: it has `{v}` once where the value goes if there is a value, and not otherwise.
    private static func checkedSays(_ text: String, takesValue: Bool, problem: (String) -> Void) -> String? {
        let slots = text.components(separatedBy: "{v}").count - 1
        let stray = text.replacingOccurrences(of: "{v}", with: "").contains { $0 == "{" || $0 == "}" }
        guard !text.isEmpty, text.count <= maxDetailLength, !text.hasSuffix("."), !stray, slots == (takesValue ? 1 : 0) else {
            problem("`says: \(text)` is a fragment of at most \(maxDetailLength) characters with no full stop, "
                + (takesValue ? "with `{v}` once, where the value goes" : "and no `{v}`, since the flag takes no value"))
            return nil
        }
        return text
    }

    /// `number`, `glob` and the rest by name, or `choice f=file d=folder`.
    private static func parseKind(_ text: String, problem: (String) -> Void) -> ValueKind? {
        let words = text.split(separator: " ").map(String.init)
        guard let first = words.first else {
            problem("`kind:` needs a kind")
            return nil
        }
        if first != "choice" {
            guard words.count == 1, let kind = ValueKind.named(first) else {
                problem("`kind: \(text)` is not text, number, signed-number, file, folder, glob, regex or choice")
                return nil
            }
            return kind
        }
        var choices: [ValueKind.Choice] = []
        for word in words.dropFirst() {
            let pair = word.split(separator: "=", maxSplits: 1, omittingEmptySubsequences: false).map(String.init)
            guard pair.count == 2, !pair[0].isEmpty, !pair[1].isEmpty else {
                problem("a choice is written `value=label`, not `\(word)`")
                return nil
            }
            if choices.contains(where: { $0.value == pair[0] }) {
                problem("choice `\(pair[0])` is given twice")
                return nil
            }
            choices.append(ValueKind.Choice(value: pair[0], label: pair[1]))
        }
        guard !choices.isEmpty else {
            problem("`kind: choice` needs at least one `value=label`")
            return nil
        }
        return .choice(choices)
    }

    private static func clashing(_ entry: SpecEntry, with others: [SpecEntry]) -> String? {
        let used = Set(others.flatMap(\.names))
        return entry.names.first { used.contains($0) }
    }

    private static func entry(
        names part: String,
        detail: String,
        isOption: Bool,
        problem: (String) -> Void
    ) -> SpecEntry? {
        var names: [String] = []
        var separateValue = false
        for piece in part.components(separatedBy: ", ") {
            var name = piece
            if let hint = piece.range(of: " <") {
                name = String(piece[..<hint.lowerBound])
                separateValue = true
            } else if let attached = piece.range(of: "=<") {
                name = String(piece[..<piece.index(after: attached.lowerBound)])
            }
            let looksRight = !name.isEmpty && !name.contains(" ") && !name.contains("<")
                && (isOption ? name.hasPrefix("-") : !name.hasPrefix("-"))
            guard looksRight else {
                problem("`\(piece)` is not a \(isOption ? "flag" : "subcommand") name")
                return nil
            }
            names.append(name)
        }
        let described = detail.trimmingCharacters(in: .whitespaces)
        guard !described.isEmpty, described.count <= maxDetailLength, !described.hasSuffix(".") else {
            problem("a description is one line of at most \(maxDetailLength) characters with no full stop")
            return nil
        }
        return SpecEntry(names: names, display: part, detail: described, takesSeparateValue: separateValue)
    }

    // MARK: The table

    // swiftlint:disable line_length
    private static let text = """
    # --- git -----------------------------------------------------------------
    cmd git
    opt | -C <path> | Run as if git was started in this folder | kind: folder
    opt | -c <name=value> | Set a configuration value for this command | kind: text
    opt | --version | Show the git version
    opt | --help | Show help
    opt | --no-pager | Do not pipe output through a pager
    sub add | Stage changes
    sub bisect | Find the commit that introduced a bug
    sub blame | Show who last changed each line
    sub branch | List, create or delete branches
    sub checkout | Switch branches or restore files
    sub cherry-pick | Apply the changes of existing commits
    sub clean | Remove untracked files
    sub clone | Copy a repository
    sub commit | Record staged changes
    sub config | Get and set options
    sub diff | Show changes
    sub fetch | Download from a remote without merging
    sub grep | Search the files git tracks
    sub init | Create an empty repository
    sub log | Show the commit history
    sub merge | Join two or more histories
    sub mv | Move or rename a file
    sub pull | Fetch from a remote, then merge or rebase
    sub push | Send local commits to a remote
    sub rebase | Replay commits on top of another base
    sub reflog | Show where HEAD has been
    sub remote | Manage the remotes
    sub reset | Move HEAD, and optionally the index and files
    sub restore | Restore files in the working tree or index
    sub revert | Undo commits by making new ones
    sub rm | Remove files from the working tree and index
    sub show | Show a commit or other object
    sub stash | Set uncommitted changes aside
    sub status | Show what has changed
    sub submodule | Manage submodules
    sub switch | Switch branches
    sub tag | Create, list or delete tags
    sub worktree | Manage extra working trees
    sopt add | -A, --all | Stage all changes, including deletions
    sopt add | -p, --patch | Choose the hunks to stage
    sopt add | -u, --update | Stage changes to tracked files only
    sopt add | -n, --dry-run | Show what would be staged
    sopt add | -f, --force | Allow adding ignored files
    sopt add | -v, --verbose | Show each file as it is added
    sopt add | -N, --intent-to-add | Record that a file will be added later
    sopt commit | -m <message>, --message=<message> | Use this commit message | kind: text
    sopt commit | -a, --all | Stage every modified tracked file first
    sopt commit | --amend | Replace the last commit
    sopt commit | --no-edit | Keep the existing message (with --amend)
    sopt commit | -v, --verbose | Show the diff in the message editor
    sopt commit | -n, --no-verify | Skip the pre-commit and commit-msg hooks
    sopt commit | -s, --signoff | Add a Signed-off-by line
    sopt commit | --allow-empty | Allow a commit that changes nothing
    sopt commit | -p, --patch | Choose the hunks to commit
    sopt push | -u, --set-upstream | Remember this remote branch for pull and push
    sopt push | -f, --force | Overwrite the remote branch, even if it loses commits | overrides: --force-with-lease
    sopt push | --force-with-lease | Overwrite only if the remote is as you last saw it
    sopt push | --tags | Push all tags
    sopt push | --delete | Delete the remote branch
    sopt push | -n, --dry-run | Show what would be pushed
    sopt push | --no-verify | Skip the pre-push hook
    sopt push | -v, --verbose | Show more detail
    sopt pull | --rebase | Rebase instead of merging
    sopt pull | --no-rebase | Merge instead of rebasing
    sopt pull | --ff-only | Refuse unless it can fast-forward
    sopt pull | --autostash | Stash local changes around the pull
    sopt pull | -p, --prune | Remove remote branches that are gone
    sopt pull | --all | Fetch from all remotes
    sopt pull | -v, --verbose | Show more detail
    sopt fetch | --all | Fetch from all remotes
    sopt fetch | -p, --prune | Remove remote branches that are gone
    sopt fetch | -t, --tags | Fetch all tags
    sopt fetch | --depth=<n> | Limit the history fetched
    sopt fetch | -v, --verbose | Show more detail
    sopt checkout | -b <branch> | Create a branch and switch to it | kind: text
    sopt checkout | -B <branch> | Create or reset a branch and switch to it | kind: text
    sopt checkout | -f, --force | Throw away local changes
    sopt checkout | --detach | Detach HEAD at the commit
    sopt switch | -c <branch>, --create <branch> | Create a branch and switch to it | kind: text
    sopt switch | -d, --detach | Detach HEAD at the commit
    sopt switch | -f, --force | Throw away local changes
    sopt branch | -a, --all | List local and remote branches
    sopt branch | -r, --remotes | List remote branches
    sopt branch | -d, --delete | Delete a branch that has been merged
    sopt branch | -D | Delete a branch even if it has not been merged
    sopt branch | -m, --move | Rename a branch
    sopt branch | -v, --verbose | Show the latest commit of each branch
    sopt branch | --merged | Only branches merged into HEAD
    sopt branch | --no-merged | Only branches not merged into HEAD
    sopt branch | --show-current | Print the name of the current branch
    sopt branch | -u <upstream>, --set-upstream-to=<upstream> | Set the upstream of a branch
    sopt log | --oneline | One line per commit
    sopt log | --graph | Draw the branch graph
    sopt log | --all | Include every branch
    sopt log | -p, --patch | Show the changes in each commit
    sopt log | --stat | Show which files changed and by how much
    sopt log | -n <number>, --max-count=<number> | Limit the number of commits | kind: signed-number
    sopt log | --author=<pattern> | Only commits by matching authors | kind: text
    sopt log | --since=<date> | Only commits after the date | kind: text
    sopt log | --until=<date> | Only commits before the date | kind: text
    sopt log | --grep=<pattern> | Only commits whose message matches | kind: text
    sopt log | --follow | Follow a file across renames
    sopt log | --no-merges | Hide merge commits
    sopt log | --decorate | Show branch and tag names
    sopt log | --name-only | Show only the names of changed files
    sopt diff | --staged, --cached | Show staged changes
    sopt diff | --stat | Show which files changed and by how much
    sopt diff | --name-only | Show only the names of changed files
    sopt diff | --name-status | Show names and the kind of change
    sopt diff | -w, --ignore-all-space | Ignore white space changes
    sopt diff | --word-diff | Show changes word by word
    sopt diff | --check | Warn about white space errors
    sopt status | -s, --short | Short format
    sopt status | -b, --branch | Show the branch and its tracking info
    sopt status | --porcelain | Stable output for scripts
    sopt status | --ignored | Show ignored files too
    sopt stash | -u, --include-untracked | Also stash untracked files
    sopt stash | -a, --all | Also stash ignored files
    sopt stash | -k, --keep-index | Leave staged changes in place
    sopt rebase | -i, --interactive | Edit the list of commits to replay
    sopt rebase | --continue | Resume after resolving conflicts
    sopt rebase | --abort | Stop and go back to how it was
    sopt rebase | --skip | Skip the current commit
    sopt rebase | --onto <newbase> | Replay onto a different base
    sopt rebase | --autosquash | Fold fixup commits in automatically
    sopt rebase | --autostash | Stash local changes around the rebase
    sopt rebase | --root | Rebase all commits from the first
    sopt merge | --no-ff | Always make a merge commit
    sopt merge | --ff-only | Refuse unless it can fast-forward
    sopt merge | --squash | Combine the changes without committing
    sopt merge | --no-commit | Merge but stop before committing
    sopt merge | --abort | Undo a merge in progress
    sopt merge | --continue | Finish a merge after fixing conflicts
    sopt merge | -m <message> | Use this merge commit message
    sopt reset | --soft | Keep changes staged
    sopt reset | --mixed | Keep changes in the working tree, unstaged (default)
    sopt reset | --hard | Discard all uncommitted changes
    sopt restore | -S, --staged | Restore the index (unstage)
    sopt restore | -W, --worktree | Restore the working tree files (the default)
    sopt restore | -s <tree>, --source=<tree> | Restore from this commit | kind: text
    sopt clone | --depth=<n> | Copy only this many commits | kind: number
    sopt clone | -b <branch>, --branch=<branch> | Check out this branch | kind: text
    sopt clone | --recursive, --recurse-submodules | Also clone submodules
    sopt clone | --single-branch | Clone only one branch
    sopt clone | --bare | Make a bare repository
    sopt tag | -a, --annotate | Make an annotated tag
    sopt tag | -d, --delete | Delete a tag
    sopt tag | -l, --list | List tags
    sopt tag | -m <message>, --message=<message> | Use this tag message | kind: text
    sopt tag | -f, --force | Replace an existing tag
    sopt remote | -v, --verbose | Show the URLs
    sopt show | --stat | Show which files changed and by how much
    sopt show | --name-only | Show only the names of changed files
    sopt show | -s, --no-patch | Hide the diff
    sopt clean | -f, --force | Required before it removes anything
    sopt clean | -d | Also remove untracked folders
    sopt clean | -n, --dry-run | Show what would be removed
    sopt clean | -x | Also remove ignored files
    sopt clean | -i, --interactive | Choose what to remove
    sopt cherry-pick | -x | Add the original commit id to the message
    sopt cherry-pick | -n, --no-commit | Apply without committing
    sopt cherry-pick | --continue | Resume after resolving conflicts
    sopt cherry-pick | --abort | Stop and go back to how it was
    sopt cherry-pick | --skip | Skip the current commit
    sopt revert | --no-edit | Keep the generated message
    sopt revert | -n, --no-commit | Apply without committing
    sopt revert | --continue | Resume after resolving conflicts
    sopt revert | --abort | Stop and go back to how it was
    sopt blame | -L <range> | Only these lines (start,end) | kind: text
    sopt blame | -w | Ignore white space changes
    sopt grep | -n, --line-number | Show line numbers
    sopt grep | -i, --ignore-case | Ignore upper and lower case
    sopt grep | -l, --files-with-matches | Show only the names of files that match
    sopt grep | -c, --count | Show a count of matches per file
    sopt grep | -w, --word-regexp | Match whole words only
    sopt grep | -E, --extended-regexp | Use extended regular expressions
    sopt grep | -I | Skip binary files
    sopt grep | --untracked | Also search untracked files
    sopt config | --global | Use the user-wide configuration
    sopt config | --local | Use this repository's configuration
    sopt config | -l, --list | Show all settings
    sopt config | -e, --edit | Open the configuration file in an editor
    opt | --config-env=<name=variable> | Set a configuration value from a variable | kind: text
    opt | --exec-path | Show or set where git's programs are
    opt | --html-path | Show where the web documentation is
    opt | --man-path | Show where the manual pages are
    opt | --info-path | Show where the Info files are
    opt | --git-dir=<folder> | Use this .git folder | kind: folder
    opt | --work-tree=<folder> | Use this folder for the working files | kind: folder
    opt | --namespace=<name> | Use this namespace | kind: text
    opt | --no-replace-objects | Ignore replacement refs
    opt | --no-lazy-fetch | Never fetch missing objects on demand
    opt | --no-optional-locks | Skip work that needs a lock
    opt | --no-advice | Hide hints
    opt | --literal-pathspecs | Treat paths exactly as written
    opt | --glob-pathspecs | Treat paths as wildcards
    opt | --noglob-pathspecs | Do not treat paths as wildcards
    opt | --icase-pathspecs | Match paths ignoring capitals
    opt | --list-cmds=<groups> | List commands in these groups | kind: text
    opt | --attr-source=<tree> | Read attributes from this commit | kind: text
    variant macOS | Apple Git | /usr/bin/git --version and isolated repository fixtures | revision: 25G342 | tested: 2.50.1 (Apple Git-155) | verified: 2026-12-12

    # --- files and text ------------------------------------------------------
    cmd ls
    opt | -a | Include entries that start with a dot
    opt | -A | Like -a, but without the . and .. entries
    opt | -l | Long format
    opt | -h | Sizes people can read (with -l)
    opt | -t | Sort by time modified, newest first
    opt | -r | Reverse the sort order
    opt | -S | Sort by size, largest first
    opt | -R | List subfolders too
    opt | -1 | One entry per line
    opt | -d | List folders themselves, not what is in them
    opt | -F | Mark folders, programs and links
    opt | -G | Colorize the output
    opt | -i | Show inode numbers
    opt | -s | Show the size in blocks
    opt | -n | Long format, with user and group as numbers
    opt | -@ | Show extended attributes (with -l)
    opt | -C | List in columns
    opt | -H | Follow a link named on the command line
    opt | -L | Show what links point to, not the links
    opt | -P | Show links themselves (the default)
    opt | -O | Show file flags (with -l)
    opt | -T | Show the full date and time (with -l)
    opt | -b | Escape unprintable characters like C does
    opt | -c | Use the time the file status changed
    opt | -e | Show access control lists (with -l)
    opt | -f | Do not sort (also shows hidden entries)
    opt | -g | Accepted for compatibility; has no effect
    opt | -k | Sizes in blocks of 1024 bytes
    opt | -m | List across the page, separated by commas
    opt | -o | Long format without the group
    opt | -p | Add a slash after folders
    opt | -q | Show unprintable characters as ?
    opt | -u | Use the time the file was last opened
    opt | -U | Use the time the file was created
    opt | -w | Show unprintable characters as they are
    opt | -x | List in columns, sorted across
    opt | -X | Do not cross onto other volumes when recursing
    opt | -v | Show unprintable characters unedited
    opt | -B | Show unprintable characters as octal codes
    opt | -W | Show whiteout entries
    opt | -I | Do not add -A automatically for root
    opt | -y | With -t, sort equal times by name in the same order
    opt | -D <format> | Date format for -l (strftime style) | kind: text
    opt | --color=<when> | Colorize: always, auto or never | kind: choice always=colorize-always auto=colorize-on-terminal never=no-colour
    opt | -% | Mark files that are stored only in the cloud
    opt | -, | With -l, group digits in file sizes
    variant macOS | macOS bundled ls | macOS runtime image executable /bin/ls | revision: 25G342 | tested: macOS 26.7.3 | verified: 2026-12-12
    variant Linux | Debian coreutils ls | Debian bookworm-slim /usr/bin/ls and dpkg package inventory | revision: sha256:e67eeead736ff7bbe258ef088bff683635c561b1fcfefad0806c1df4ab49ce0e | tested: coreutils 9.1-1 | verified: 2026-12-12
    variant Linux | BusyBox ls | BusyBox image applet inventory | revision: sha256:a7dbc319b1438115a207e11930dc4bb3e643dcb3ec0bdd694bb36cd8fad289ec | tested: 1.37.0 | verified: 2026-12-12

    cmd cp
    arg | What to copy
    arg | Where to copy to | last
    opt | -R, -r | Copy folders and everything in them
    opt | -i | Ask before overwriting
    opt | -f | Overwrite without asking | overrides: -i
    opt | -n | Never overwrite an existing file | overrides: -f, -i
    opt | -p | Keep times, modes and ownership
    opt | -v | Show each file as it is copied
    opt | -a | Archive: recursive, keeping attributes and links
    opt | -c | Clone files (copy on write) where the volume can
    opt | -H | With -R, follow links named on the command line
    opt | -L | With -R, follow every link to a folder
    opt | -P | With -R, copy links as links (the default)
    opt | -x | Stay on the same volume
    opt | -l | Make hard links instead of copying
    opt | -N | With -p, do not copy file flags
    opt | -S | Do not keep the holes in sparse files
    opt | -s | Make symbolic links instead of copying
    opt | -X | Leave out extended attributes and resource forks
    variant macOS | macOS bundled cp | macOS runtime image executable /bin/cp | revision: 25G342 | tested: macOS 26.7.3 | verified: 2026-12-12
    variant Linux | Debian coreutils cp | Debian bookworm-slim /usr/bin/cp and dpkg package inventory | revision: sha256:e67eeead736ff7bbe258ef088bff683635c561b1fcfefad0806c1df4ab49ce0e | tested: coreutils 9.1-1 | verified: 2026-12-12
    variant Linux | BusyBox cp | BusyBox image applet inventory | revision: sha256:a7dbc319b1438115a207e11930dc4bb3e643dcb3ec0bdd694bb36cd8fad289ec | tested: 1.37.0 | verified: 2026-12-12

    cmd mv
    arg | What to move
    arg | Where to move it to (or the new name) | last
    opt | -i | Ask before overwriting
    opt | -f | Overwrite without asking | overrides: -i
    opt | -n | Never overwrite an existing file | overrides: -f, -i
    opt | -v | Show each file as it is moved
    opt | -h | Replace a link to a folder instead of moving into it
    variant macOS | macOS bundled mv | macOS runtime image executable /bin/mv | revision: 25G342 | tested: macOS 26.7.3 | verified: 2026-12-12
    variant Linux | Debian coreutils mv | Debian bookworm-slim /usr/bin/mv and dpkg package inventory | revision: sha256:e67eeead736ff7bbe258ef088bff683635c561b1fcfefad0806c1df4ab49ce0e | tested: coreutils 9.1-1 | verified: 2026-12-12
    variant Linux | BusyBox mv | BusyBox image applet inventory | revision: sha256:a7dbc319b1438115a207e11930dc4bb3e643dcb3ec0bdd694bb36cd8fad289ec | tested: 1.37.0 | verified: 2026-12-12

    cmd rm
    arg | What to delete
    opt | -r, -R | Remove folders and everything in them
    opt | -f | Never ask; ignore files that do not exist
    opt | -i | Ask before each removal | overrides: -f
    opt | -v | Show each file as it is removed
    opt | -d | Remove empty folders too
    opt | -I | Ask once before removing more than three files
    opt | -P | Has no effect; kept for compatibility
    opt | -x | Stay on the same volume when removing folders
    opt | -W | Try to bring back a deleted file (rarely supported)
    variant macOS | macOS bundled rm | macOS runtime image executable /bin/rm | revision: 25G342 | tested: macOS 26.7.3 | verified: 2026-12-12
    variant Linux | Debian coreutils rm | Debian bookworm-slim /usr/bin/rm and dpkg package inventory | revision: sha256:e67eeead736ff7bbe258ef088bff683635c561b1fcfefad0806c1df4ab49ce0e | tested: coreutils 9.1-1 | verified: 2026-12-12
    variant Linux | BusyBox rm | BusyBox image applet inventory | revision: sha256:a7dbc319b1438115a207e11930dc4bb3e643dcb3ec0bdd694bb36cd8fad289ec | tested: 1.37.0 | verified: 2026-12-12

    cmd mkdir
    variant macOS | BSD mkdir | macOS mkdir(1) and /bin/mkdir | revision: 25G342 | tested: macOS 26.7.3 | verified: 2026-12-12
    stream stdin | none
    stream stdout | text | -v lists newly created directories
    stream stdout | none | Ordinary creation without -v
    stream stderr | text | Reports errors
    effect write | conditional | Creates missing directories when permissions allow
    effect delete | none
    effect network | none
    access | resource | Write and search access to the parent directory for creation
    arg | The folder to make
    opt | -p | Make parent folders as needed
    opt | -m <mode> | Set the mode of the new folder | kind: text
    opt | -v | Show each folder as it is made
    variant Linux | Debian coreutils mkdir | Debian bookworm-slim /usr/bin/mkdir and dpkg package inventory | revision: sha256:e67eeead736ff7bbe258ef088bff683635c561b1fcfefad0806c1df4ab49ce0e | tested: coreutils 9.1-1 | verified: 2026-12-12
    variant Linux | BusyBox mkdir | BusyBox image applet inventory | revision: sha256:a7dbc319b1438115a207e11930dc4bb3e643dcb3ec0bdd694bb36cd8fad289ec | tested: 1.37.0 | verified: 2026-12-12

    cmd ln
    does | make a link
    arg | What to link to | says: to {v}
    arg | The name of the link | says: named {v}
    opt | -s | Make a symbolic link | says: as a symbolic link
    opt | -f | Replace an existing destination | says: replacing anything already there
    opt | -i | Ask before replacing | says: asking before replacing
    opt | -v | Show each link as it is made | says: showing each link
    opt | -F | Replace an existing folder when making the link | risk: careful
    opt | -L | Hard link to the file a symbolic link points at
    opt | -P | Hard link to the symbolic link itself
    opt | -h | Do not follow the target if it is a symbolic link
    opt | -n | Same as -h
    opt | -w | Warn if the link will point at nothing
    variant macOS | macOS bundled ln | macOS runtime image executable /bin/ln | revision: 25G342 | tested: macOS 26.7.3 | verified: 2026-12-12
    variant Linux | Debian coreutils ln | Debian bookworm-slim /usr/bin/ln and dpkg package inventory | revision: sha256:e67eeead736ff7bbe258ef088bff683635c561b1fcfefad0806c1df4ab49ce0e | tested: coreutils 9.1-1 | verified: 2026-12-12
    variant Linux | BusyBox ln | BusyBox image applet inventory | revision: sha256:a7dbc319b1438115a207e11930dc4bb3e643dcb3ec0bdd694bb36cd8fad289ec | tested: 1.37.0 | verified: 2026-12-12

    cmd cat
    variant macOS | BSD cat | macOS cat(1) and /bin/cat | revision: 25G342 | tested: macOS 26.7.3 | verified: 2026-12-12
    stream stdin | bytes | No operands, or an operand is a single dash
    stream stdin | none | All operands name input paths
    stream stdout | bytes
    stream stderr | text | Reports errors
    effect read | conditional | An operand names an input file
    effect write | none | Output goes to the inherited stdout
    effect delete | none
    effect network | none | Unix-domain socket operands use local IPC
    access | resource | Named inputs require permission to open them
    arg | A file to read
    opt | -n | Number every line
    opt | -b | Number the lines that are not blank
    opt | -s | Squeeze runs of blank lines into one
    opt | -v | Show non-printing characters visibly
    opt | -e | Show $ at the end of each line (implies -v)
    opt | -t | Show tabs as ^I (implies -v)
    opt | -u | Do not buffer the output
    opt | -l | Lock the output while writing to it
    variant Linux | GNU cat | Debian bookworm-slim cat command fixtures | revision: sha256:e67eeead736ff7bbe258ef088bff683635c561b1fcfefad0806c1df4ab49ce0e | tested: coreutils 9.1 | verified: 2026-12-12
    stream stdout | text | Copies the contents of a named text file
    effect read | conditional | An operand names the input file
    variant Linux | BusyBox cat | BusyBox cat applet command fixtures | revision: sha256:a7dbc319b1438115a207e11930dc4bb3e643dcb3ec0bdd694bb36cd8fad289ec | tested: 1.37.0 | verified: 2026-12-12
    stream stdout | text | Copies the contents of a named text file
    effect read | conditional | An operand names the input file

    cmd head
    variant macOS | BSD head | /usr/bin/head command fixtures | revision: 25G342 | tested: macOS 26.7.3 | verified: 2026-12-12
    variant-flag -n=-1 | Negative count rejected in the tested release
    stream stdout | text | Prints leading lines from a named text file
    effect read | conditional | An operand names the input file
    variant Linux | GNU head | Debian bookworm-slim head command fixtures | revision: sha256:e67eeead736ff7bbe258ef088bff683635c561b1fcfefad0806c1df4ab49ce0e | tested: coreutils 9.1 | verified: 2026-12-12
    variant-flag -n=-1 | A count of -1 omits the final line
    stream stdout | text | Prints leading lines from a named text file
    effect read | conditional | An operand names the input file
    variant Linux | BusyBox head | BusyBox head applet command fixtures | revision: sha256:a7dbc319b1438115a207e11930dc4bb3e643dcb3ec0bdd694bb36cd8fad289ec | tested: 1.37.0 | verified: 2026-12-12
    variant-flag -n=-1 | A count of -1 omits the final line
    stream stdout | text | Prints leading lines from a named text file
    effect read | conditional | An operand names the input file
    arg | A file to read
    opt | -n <count>, --lines=<count> | Number of lines to show | kind: number | conflicts: -c
    opt | -c <bytes>, --bytes=<bytes> | Number of bytes to show | kind: number

    cmd tail
    variant macOS | BSD tail | /usr/bin/tail command fixtures | revision: 25G342 | tested: macOS 26.7.3 | verified: 2026-12-12
    variant-flag -r | Reverse line order verified
    stream stdout | text | Prints trailing lines from a named text file
    effect read | conditional | An operand names the input file
    variant Linux | GNU tail | Debian bookworm-slim tail command fixtures | revision: sha256:e67eeead736ff7bbe258ef088bff683635c561b1fcfefad0806c1df4ab49ce0e | tested: coreutils 9.1 | verified: 2026-12-12
    variant-flag -r | Flag rejected in the tested release
    stream stdout | text | Prints trailing lines from a named text file
    effect read | conditional | An operand names the input file
    variant Linux | BusyBox tail | BusyBox tail applet command fixtures | revision: sha256:a7dbc319b1438115a207e11930dc4bb3e643dcb3ec0bdd694bb36cd8fad289ec | tested: 1.37.0 | verified: 2026-12-12
    variant-flag -r | Flag rejected in the tested release
    stream stdout | text | Prints trailing lines from a named text file
    effect read | conditional | An operand names the input file
    arg | A file to read
    opt | -n <count>, --lines=<count> | Number of lines to show | kind: text
    opt | -c <bytes>, --bytes=<bytes> | Number of bytes to show | kind: text
    opt | -b <blocks>, --blocks=<blocks> | Number of 512-byte blocks to show | kind: text
    opt | -f | Keep showing new lines as they are added
    opt | -F | Like -f, but follow a file that is renamed or replaced
    opt | -r | Show the lines in reverse order
    opt | -q, --quiet, --silent | Never print file name headers
    opt | -v, --verbose | Always print file name headers

    cmd wc
    variant macOS | BSD wc | /usr/bin/wc command fixtures | revision: 25G342 | tested: macOS 26.7.3 | verified: 2026-12-12
    variant-flag -l | Newline counting verified
    stream stdin | text | Text supplied through stdin in the fixture
    stream stdout | text | Prints a line count with -l on text from stdin
    variant Linux | GNU wc | Debian bookworm-slim wc command fixtures | revision: sha256:e67eeead736ff7bbe258ef088bff683635c561b1fcfefad0806c1df4ab49ce0e | tested: coreutils 9.1 | verified: 2026-12-12
    variant-flag -l | Newline counting verified
    stream stdin | text | Text supplied through stdin in the fixture
    stream stdout | text | Prints a line count with -l on text from stdin
    variant Linux | BusyBox wc | BusyBox wc applet command fixtures | revision: sha256:a7dbc319b1438115a207e11930dc4bb3e643dcb3ec0bdd694bb36cd8fad289ec | tested: 1.37.0 | verified: 2026-12-12
    variant-flag -l | Newline counting verified
    stream stdin | text | Text supplied through stdin in the fixture
    stream stdout | text | Prints a line count with -l on text from stdin
    arg | A file to read
    opt | -l | Count lines
    opt | -w | Count words
    opt | -c | Count bytes
    opt | -m | Count characters
    opt | --libxo | Print as JSON, XML or HTML
    opt | -L | Show the length of the longest line

    cmd sort
    variant macOS | BSD sort | /usr/bin/sort command fixtures | revision: 25G342 | tested: macOS 26.7.3 | verified: 2026-12-12
    stream stdout | text | Prints the sorted lines of a named text file
    effect read | conditional | An operand names the input file
    variant Linux | GNU sort | Debian bookworm-slim sort command fixtures | revision: sha256:e67eeead736ff7bbe258ef088bff683635c561b1fcfefad0806c1df4ab49ce0e | tested: coreutils 9.1 | verified: 2026-12-12
    stream stdout | text | Prints the sorted lines of a named text file
    effect read | conditional | An operand names the input file
    variant Linux | BusyBox sort | BusyBox sort applet command fixtures | revision: sha256:a7dbc319b1438115a207e11930dc4bb3e643dcb3ec0bdd694bb36cd8fad289ec | tested: 1.37.0 | verified: 2026-12-12
    stream stdout | text | Prints the sorted lines of a named text file
    effect read | conditional | An operand names the input file
    arg | A file to read
    opt | -n, --numeric-sort | Compare as numbers
    opt | -r, --reverse | Reverse the order
    opt | -u, --unique | Keep only the first of equal lines
    opt | -k <key>, --key=<key> | Sort on this field (for example 2,2) | kind: text
    opt | -t <char>, --field-separator=<char> | Field separator | kind: text
    opt | -f, --ignore-case | Ignore upper and lower case
    opt | -h, --human-numeric-sort | Compare sizes like 2K and 1G
    opt | -V, --version-sort | Sort by version number
    opt | -b, --ignore-leading-blanks | Ignore leading blanks
    opt | -s, --stable | Keep equal lines in their original order
    opt | -o <file>, --output=<file> | Write the result to a file | kind: file
    opt | -c, --check | Only check whether the input is sorted
    opt | -C, --check=silent | Check quietly; only the exit status
    opt | -d, --dictionary-order | Look only at letters, digits and blanks
    opt | -g, --general-numeric-sort | Compare as general numbers (handles 1e3)
    opt | -i, --ignore-nonprinting | Ignore unprintable characters
    opt | -m, --merge | Merge files that are already sorted
    opt | -M, --month-sort | Compare as month names (JAN to DEC)
    opt | -R, --random-sort | Shuffle, keeping equal keys together
    opt | -S <size>, --buffer-size=<size> | Use this much memory (for example 1G) | kind: text
    opt | -T <dir>, --temporary-directory=<dir> | Folder for temporary files | kind: folder
    opt | -z, --zero-terminated | Lines end in a zero byte, not a newline
    opt | --version | Show the version
    opt | --help | Show help
    opt | --batch-size=<num> | Merge at most this many files at once
    opt | --compress-program=<program> | Compress temporary files with this program
    opt | --random-source=<file> | Take randomness for -R from this file
    opt | --debug | Show how the keys are being read
    opt | --parallel=<num> | Use this many threads
    opt | --files0-from=<file> | Read file names, separated by NUL, from this file
    opt | --radixsort | Sort with radix sort where possible
    opt | --mergesort | Sort with merge sort
    opt | --qsort | Sort with quicksort
    opt | --heapsort | Sort with heapsort
    opt | --mmap | Read files by mapping them into memory

    cmd diff
    does | compare two files or folders
    arg | The first file or folder | says: starting with {v}
    arg | The second file or folder | says: with {v}
    opt | -u | Unified format | says: in unified format
    opt | -r | Compare folders recursively | says: going through folders
    opt | -q | Only say whether the files differ | says: only saying whether they differ
    opt | -w | Ignore all white space | says: ignoring all white space
    opt | -b | Ignore changes in the amount of white space | says: ignoring changes in white space
    opt | -i | Ignore upper and lower case | says: ignoring upper and lower case
    opt | -c | Show changes with three lines of context
    opt | -e, --ed | Print the changes as an ed script
    opt | -f, --forward-ed | Like -e, in forward order
    opt | --help | Show help
    opt | -n | Print the changes in RCS format
    opt | --version | Show the version
    opt | -y, --side-by-side | Show the two files in columns
    opt | -A <algorithm>, --algorithm=<algorithm> | Choose how differences are found | kind: text
    opt | -a, --text | Treat every file as text
    opt | -B, --ignore-blank-lines | Ignore changes that are only blank lines
    opt | --color=<when> | Colour added and removed lines | kind: text
    opt | -d, --minimal | Look harder for the smallest difference
    opt | -F <pattern>, --show-function-line=<pattern> | Show the last line matching this above changes | kind: regex
    opt | -l, --paginate | Send the output through pr to make pages
    opt | -p, --show-c-function | Show which function each change is in
    opt | -T, --initial-tab | Line up text with a tab
    opt | -t, --expand-tabs | Turn tabs into spaces in the output
    opt | --changed-group-format=<format> | Format for groups of changed lines | kind: text
    opt | --ignore-file-name-case | Ignore capitals in file names
    opt | --no-dereference | Compare links themselves, not their targets
    opt | --no-ignore-file-name-case | Treat capitals in file names as different
    opt | --normal | Print the plain diff format
    opt | --speed-large-files | Does nothing; kept for compatibility
    opt | --strip-trailing-cr | Ignore Windows line endings
    opt | --suppress-common-lines | With -y, hide lines that match
    opt | --tabsize=<number> | How many spaces a tab stands for | kind: number
    opt | -N, --new-file | Treat a missing file as empty
    opt | -P, --unidirectional-new-file | Treat a file missing from the first folder as empty
    opt | -s, --report-identical-files | Also say when files are the same
    variant macOS | macOS bundled diff | macOS runtime image executable /usr/bin/diff | revision: 25G342 | tested: macOS 26.7.3 | verified: 2026-12-12
    variant Linux | Debian diffutils diff | Debian bookworm-slim /usr/bin/diff and dpkg package inventory | revision: sha256:e67eeead736ff7bbe258ef088bff683635c561b1fcfefad0806c1df4ab49ce0e | tested: diffutils 1:3.8-4 | verified: 2026-12-12
    variant Linux | BusyBox diff | BusyBox image applet inventory | revision: sha256:a7dbc319b1438115a207e11930dc4bb3e643dcb3ec0bdd694bb36cd8fad289ec | tested: 1.37.0 | verified: 2026-12-12

    cmd grep
    variant macOS | BSD grep | macOS grep(1), /usr/bin/grep --version and grep fixtures | revision: 25G342 | tested: 2.6.0-FreeBSD | verified: 2026-12-12
    variant-flag -P | Perl patterns rejected in the tested release
    variant-flag -x | Whole-line matching verified
    variant Linux | GNU grep | Debian bookworm-slim image grep --version and grep fixtures | revision: sha256:e67eeead736ff7bbe258ef088bff683635c561b1fcfefad0806c1df4ab49ce0e | tested: 3.8 | verified: 2026-12-12
    variant-flag -P | Perl patterns supported in the tested release
    variant-flag -x | Whole-line matching verified
    variant Linux | BusyBox grep | BusyBox image banner and grep fixtures | revision: sha256:a7dbc319b1438115a207e11930dc4bb3e643dcb3ec0bdd694bb36cd8fad289ec | tested: 1.37.0 | verified: 2026-12-12
    variant-flag -P | Perl patterns rejected in the tested release
    variant-flag -x | Whole-line matching verified
    arg | The pattern to look for | kind: regex | unless: -e, -f, --regexp=, --file=
    arg | A file to search
    opt | -i, --ignore-case | Ignore upper and lower case | group: Match
    opt | -v, --invert-match | Show lines that do not match | group: Match
    opt | -n, --line-number | Show line numbers | group: Output
    opt | -r, -R, --recursive | Search folders recursively | group: Files
    opt | -l, --files-with-matches | Show only the names of files that match | group: Output
    opt | -L, --files-without-match | Show only the names of files with no match | group: Output
    opt | -c, --count | Show a count of matching lines per file | group: Output
    opt | -w, --word-regexp | Match whole words only | group: Match
    opt | -x, --line-regexp | Match whole lines only | group: Match
    opt | -o, --only-matching | Show only the matching part of each line | group: Output
    opt | -E, --extended-regexp | Use extended regular expressions | overrides: -F | group: Match
    opt | -F, --fixed-strings | Treat the pattern as plain text | group: Match
    opt | -A <num>, --after-context=<num> | Also show this many lines after each match | kind: number | group: Context
    opt | -B <num>, --before-context=<num> | Also show this many lines before each match | kind: number | group: Context
    opt | -C <num>, --context=<num> | Also show this many lines around each match | kind: number | group: Context
    opt | -h, --no-filename | Do not print file names | group: Output
    opt | -H, --with-filename | Always print file names | group: Output
    opt | -q, --quiet, --silent | No output; only the exit status | group: Output
    opt | -s, --no-messages | Hide errors about unreadable files | group: Files
    opt | -e <pattern>, --regexp=<pattern> | Use this pattern (can be repeated) | kind: regex | group: Match
    opt | -f <file>, --file=<file> | Read patterns from a file | kind: file | group: Match
    opt | -m <num>, --max-count=<num> | Stop after this many matching lines | kind: number | group: Output
    opt | -I | Skip binary files | group: Files
    opt | --include=<glob> | Search only files whose name matches | kind: glob | group: Files
    opt | --exclude=<glob> | Skip files whose name matches | kind: glob | group: Files
    opt | --exclude-dir=<glob> | Skip folders whose name matches | kind: glob | group: Files
    opt | --color, --colour | Highlight the matches
    opt | -a, --text | Treat binary files as text | group: Files
    opt | -b, --byte-offset | Show the byte offset of each match | group: Output
    opt | --null | Print a zero byte after each file name
    opt | --line-buffered | Flush output after every line
    opt | --binary-files=<type> | What to do with binary files: binary, text or without-match | kind: choice binary=search-as-binary without-match=skip-binary-files text=treat-as-text | group: Files
    opt | -d <action>, --directories=<action> | What to do with folders: read, skip or recurse | kind: choice read=read-as-files skip=skip-folders recurse=search-recursively | group: Files
    opt | -D <action>, --devices=<action> | What to do with devices: read or skip | kind: choice read=read-devices skip=skip-devices | group: Files
    opt | -G, --basic-regexp | Use basic regular expressions (the default) | overrides: -E, -F | group: Match
    opt | -U, --binary | Search binary files, but do not print them | group: Files
    opt | -z, --null-data | Treat input lines as ending in a zero byte | group: Files
    opt | -y | Same as -i (obsolete) | group: Match
    opt | --label=<name> | Name to show for standard input | kind: text | group: Output
    opt | -V, --version | Show the version and exit
    opt | -Z, --decompress | Read compressed files (gzip, bzip2, xz) | group: Files
    opt | -S | With -R, follow every link | group: Files
    opt | -O | With -R, follow links named on the command line | group: Files
    opt | -p | With -R, never follow links | group: Files
    opt | --include-dir=<glob> | Search only folders whose name matches | kind: glob | group: Files
    opt | --help | Show help
    opt | -J, --bz2decompress | Search inside bzip2 files
    opt | --mmap | Read files by mapping them into memory
    opt | -M, --lzma | Search inside LZMA files
    opt | -u | Does nothing; kept for compatibility
    opt | -X, --xz | Search inside xz files

    cmd sed
    variant macOS | BSD sed | /usr/bin/sed command fixtures and sed(1) | revision: 25G342 | tested: macOS 26.7.3 | verified: 2026-12-12
    stream stdout | text | Prints the selected substitution in the -n and p fixture
    effect read | conditional | An operand names the input file
    effect write | conditional | With -i or -I, edits named files and writes a backup when a suffix is given
    variant Linux | GNU sed | Debian bookworm-slim sed command fixtures | revision: sha256:e67eeead736ff7bbe258ef088bff683635c561b1fcfefad0806c1df4ab49ce0e | tested: 4.9 | verified: 2026-12-12
    stream stdout | text | Prints the selected substitution in the -n and p fixture
    effect read | conditional | An operand names the input file
    variant Linux | BusyBox sed | BusyBox sed applet command fixtures | revision: sha256:a7dbc319b1438115a207e11930dc4bb3e643dcb3ec0bdd694bb36cd8fad289ec | tested: 1.37.0 | verified: 2026-12-12
    stream stdout | text | Prints the selected substitution in the -n and p fixture
    effect read | conditional | An operand names the input file
    arg | The edit to apply | unless: -e, -f
    arg | A file to edit
    opt | -i <suffix> | Edit files in place (macOS needs a suffix; use '' for none) | kind: text
    opt | -E | Use extended regular expressions
    opt | -n | Only print what the script prints
    opt | -e <script> | Add this script | kind: text
    opt | -f <file> | Read the script from a file | kind: file
    opt | -I <suffix> | Edit in place as one stream ('' for no backup) | risk: careful | kind: text
    opt | -r | Same as -E
    opt | -H | Turn on enhanced regular expression features
    opt | -a | Open files for w only when first written to
    opt | -l | Buffer the output by line
    opt | -u | Do not buffer the output

    cmd find
    arg | Where to start looking | start: .
    arg | A path to search
    opt | -name <pattern> | Name matches the pattern (case sensitive) | kind: glob | place: after-args | group: Match
    opt | -iname <pattern> | Name matches the pattern (ignoring case) | kind: glob | place: after-args | group: Match
    opt | -type <kind> | Kind: f file, d folder, l link | kind: choice b=block-device c=character-device d=folder f=file l=link p=pipe s=socket | place: after-args | group: Match
    opt | -maxdepth <levels> | Go no deeper than this | kind: number | place: after-args | group: Depth
    opt | -mindepth <levels> | Skip entries above this depth | kind: number | place: after-args | group: Depth
    opt | -mtime <days> | Modified this many days ago (+n older, -n newer) | place: after-args | kind: text | group: Match
    opt | -size <size> | Size, for example +10M for over 10 MB | place: after-args | kind: text | group: Match
    opt | -newer <file> | Modified more recently than the file | place: after-args | kind: file | group: Match
    opt | -perm <mode> | Permissions match the mode | place: after-args | kind: text | group: Match
    opt | -empty | An empty file or folder | place: after-args | group: Match
    opt | -print0 | Separate names with NUL (for xargs -0) | place: after-args | group: Act
    opt | -delete | Delete what matches | risk: destructive | place: last | group: Act
    opt | -not | Reverse the next test | place: after-args | group: Match
    opt | -L | Follow every link
    opt | -H | Follow links named on the command line
    opt | -P | Never follow links (the default)
    opt | -E | Use extended regular expressions with -regex
    opt | -x | Do not cross onto other volumes
    opt | -s | Visit entries in sorted order
    opt | -X | Skip names that xargs would split
    opt | -d | List folder contents before the folder
    opt | -amin <minutes> | Opened this many minutes ago (+n older, -n newer) | place: after-args | kind: text | group: Match
    opt | -cmin <minutes> | Status changed this many minutes ago | place: after-args | kind: text | group: Match
    opt | -mmin <minutes> | Modified this many minutes ago | place: after-args | kind: text | group: Match
    opt | -atime <days> | Opened this many days ago (+n older, -n newer) | place: after-args | kind: text | group: Match
    opt | -ctime <days> | Status changed this many days ago | place: after-args | kind: text | group: Match
    opt | -anewer <file> | Opened more recently than the file was modified | place: after-args | kind: file | group: Match
    opt | -cnewer <file> | Status changed more recently than the file was | place: after-args | kind: file | group: Match
    opt | -path <pattern> | Whole path matches the pattern | place: after-args | kind: glob | group: Match
    opt | -ipath <pattern> | Whole path matches (ignoring case) | place: after-args | kind: glob | group: Match
    opt | -regex <pattern> | Whole path matches the regular expression | place: after-args | kind: regex | group: Match
    opt | -iregex <pattern> | Whole path matches the regex (ignoring case) | place: after-args | kind: regex | group: Match
    opt | -user <name> | Owned by this user | place: after-args | kind: text | group: Match
    opt | -group <name> | Belongs to this group | place: after-args | kind: text | group: Match
    opt | -links <n> | Has this many hard links | place: after-args | kind: text | group: Match
    opt | -inum <n> | Has this inode number | place: after-args | kind: text | group: Match
    opt | -fstype <type> | On a volume of this type | place: after-args | kind: text | group: Match
    opt | -nouser | Owner no longer exists | place: after-args | group: Match
    opt | -nogroup | Group no longer exists | place: after-args | group: Match
    opt | -depth | List folder contents before the folder | place: after-args | group: Depth
    opt | -prune | Do not go into a matching folder | place: after-args | group: Act
    opt | -print | Print each match (the default) | place: after-args | group: Act
    opt | -ls | List matches in long format | place: after-args | group: Act
    opt | -f <folder> | Also search this folder | kind: folder
    opt | -Bmin <minutes> | Created this many minutes ago | kind: signed-number
    opt | -Bnewer <file> | Created after this file | kind: file
    opt | -Btime <days> | Created this many days ago | kind: text
    opt | -acl | Has an access control list
    opt | -flags <flags> | Has these file flags | kind: text
    opt | -gid <group> | Belongs to this group | kind: text
    opt | -ignore_readdir_race | Do not complain about files that vanish mid-search
    opt | -ilname <pattern> | Link target matches, ignoring capitals | kind: glob
    opt | -iwholename <pattern> | Path matches, ignoring capitals | kind: glob
    opt | -lname <pattern> | Link target matches | kind: glob
    opt | -mnewer <file> | Modified after this file | kind: file
    opt | -mount | Stay on the same volume
    opt | -newermt <date> | Modified after this date | kind: text
    opt | -noignore_readdir_race | Complain about files that vanish (the default)
    opt | -noleaf | Ignored; kept for compatibility
    opt | -quit | Stop searching at once
    opt | -samefile <file> | Is a hard link to this file | kind: file
    opt | -sparse | Is a sparse file
    opt | -uid <user> | Belongs to this user | kind: text
    opt | -wholename <pattern> | Path matches | kind: glob
    opt | -xattr | Has extended attributes
    opt | -xattrname <name> | Has this extended attribute | kind: text
    opt | -false | Never matches
    opt | -true | Always matches
    variant macOS | macOS bundled find | macOS runtime image executable /usr/bin/find | revision: 25G342 | tested: macOS 26.7.3 | verified: 2026-12-12
    variant Linux | Debian findutils find | Debian bookworm-slim /usr/bin/find and dpkg package inventory | revision: sha256:e67eeead736ff7bbe258ef088bff683635c561b1fcfefad0806c1df4ab49ce0e | tested: findutils 4.9.0-4 | verified: 2026-12-12
    variant Linux | BusyBox find | BusyBox image applet inventory | revision: sha256:a7dbc319b1438115a207e11930dc4bb3e643dcb3ec0bdd694bb36cd8fad289ec | tested: 1.37.0 | verified: 2026-12-12

    cmd tar
    does | work with an archive
    arg | A file or folder | says: on {v}
    opt | -c, --create | Create an archive | says: creating it
    opt | -x, --extract, --get | Extract an archive | says: extracting it
    opt | -t, --list | List what is in an archive | says: listing it
    opt | -f <file>, --file=<file> | The archive to use | kind: file | says: using {v}
    opt | -v, --verbose | List files as they are processed | says: listing each file
    opt | -z, --gzip, --gunzip | Compress with gzip | says: compressed with gzip
    opt | -j, --bzip2, --bzip, --bunzip2 | Compress with bzip2 | says: compressed with bzip2
    opt | -J, --xz | Compress with xz | says: compressed with xz
    opt | -a | Pick the compression from the file name | says: choosing compression from the name
    opt | -C <dir>, --directory=<dir> | Change to this folder first | kind: folder | says: in {v}
    opt | -p, --preserve-permissions | Keep permissions when extracting | says: keeping permissions
    opt | -k, --keep-old-files | Do not overwrite existing files | says: without overwriting existing files
    opt | --exclude=<pattern> | Leave out files that match | kind: glob
    opt | --strip-components=<n> | Drop this many leading folders when extracting | kind: number
    opt | --lz4 | Compress with lz4 | says: compressed with lz4
    opt | --zstd | Compress with zstd | says: compressed with zstd
    opt | -X <file>, --exclude-from=<file> | Leave out files matching the patterns in this file | kind: file
    opt | -T <file>, --files-from=<file> | Read the names to archive from this file | kind: file
    opt | -O, --to-stdout | Write extracted files to the screen | says: writing to the screen
    opt | -P, --absolute-paths | Keep leading slashes in names | says: keeping leading slashes
    opt | -r | Append files to an archive
    opt | -u | Add files that are newer than the archived copy
    opt | -U, --unlink-first | Remove each file before extracting over it
    opt | -w, --interactive | Ask before each action
    opt | -m, --modification-time | Do not restore modification times
    opt | -n, --no-recursion | Do not go into folders
    opt | -h, -L, --dereference | Archive what links point to, not the links
    opt | -H | Follow links named on the command line
    opt | --include=<pattern> | Use only files that match | kind: glob
    opt | --newer=<date> | Only files newer than this date | kind: text
    opt | --keep-newer-files | Do not overwrite files that are newer
    opt | --one-file-system | Stay on one volume
    opt | --no-same-owner | Extract files as yourself
    opt | --use-compress-program=<program> | Filter through this program | kind: text
    opt | --totals | Show the total bytes written
    opt | --null | Names read with -T end in a zero byte
    opt | -b <blocks>, --block-size=<blocks> | Block size in 512-byte records | kind: number
    opt | --numeric-owner | Use user and group numbers, not names
    opt | --version | Show the version and exit
    opt | --acls | Keep access control lists
    opt | -B, --read-full-blocks | Ignored; kept for compatibility
    opt | --chroot | When extracting, confine tar to this folder
    opt | --clear-nochange-fflags | Unlock protected files before replacing them
    opt | --exclude-vcs | Leave out version control folders such as .git
    opt | --fflags | Keep file flags
    opt | --format <format> | Archive format, such as ustar or pax | kind: text
    opt | --gid <id> | Record or apply this group number | kind: number
    opt | --gname <name> | Record or apply this group name | kind: text
    opt | --group <name> | Record this group for every file | kind: text
    opt | -I <file> | Same as -T: read names from this file | kind: file
    opt | --help | Show help
    opt | --hfsCompression | Compress extracted files on disk
    opt | --ignore-zeros | Read joined archives to the end
    opt | -l, --check-links | Warn if hard links are missing from the archive
    opt | --lrzip | Compress with lrzip
    opt | --lzma | Compress with LZMA
    opt | --lzop | Compress with lzop
    opt | --mac-metadata | Keep Mac metadata such as ACLs and attributes
    opt | --newer-mtime <date> | Only files modified after this date | kind: text
    opt | --newer-than <file> | Only files created after this one | kind: file
    opt | --newer-mtime-than <file> | Only files modified after this one | kind: file
    opt | --nodump | Skip files flagged not to be backed up
    opt | --nopreserveHFSCompression | Do not keep disk compression when extracting
    opt | --no-acls | Leave out access control lists
    opt | --no-fflags | Leave out file flags
    opt | --no-mac-metadata | Leave out Mac metadata
    opt | --no-read-sparse | Do not look for holes in sparse files
    opt | --no-safe-writes | Overwrite files directly when extracting
    opt | --no-same-permissions | Apply your umask to extracted files
    opt | --no-xattrs | Leave out extended attributes
    opt | -o | Extracted files belong to you
    opt | --older <date> | Only files created before this date | kind: text
    opt | --older-mtime <date> | Only files modified before this date | kind: text
    opt | --older-than <file> | Only files created before this one | kind: file
    opt | --older-mtime-than <file> | Only files modified before this one | kind: file
    opt | --options <options> | Settings for the archive format | kind: text
    opt | --passphrase <passphrase> | Password for an encrypted archive | kind: text
    opt | --posix | Same as --format pax
    opt | -q, --fast-read | Stop after the first match for each name
    opt | --read-sparse | Record holes in sparse files
    opt | -S | Extract files as sparse files
    opt | -s <pattern> | Rename files with a substitution pattern | kind: regex
    opt | --safe-writes | Replace files in one step when extracting
    opt | --same-owner | Keep the original owner and group
    opt | --uid <id> | Record or apply this user number | kind: number
    opt | --uname <name> | Record or apply this user name | kind: text
    opt | --owner <name> | Record this owner for every file | kind: text
    opt | --xattrs | Keep extended attributes
    opt | -y | Compress with bzip2
    opt | -Z, --compress, --uncompress | Compress with the old compress format
    variant macOS | macOS bundled tar | macOS runtime image executable /usr/bin/tar | revision: 25G342 | tested: macOS 26.7.3 | verified: 2026-12-12
    variant Linux | Debian tar tar | Debian bookworm-slim /usr/bin/tar and dpkg package inventory | revision: sha256:e67eeead736ff7bbe258ef088bff683635c561b1fcfefad0806c1df4ab49ce0e | tested: tar 1.34+dfsg-1.2+deb12u1 | verified: 2026-12-12
    variant Linux | BusyBox tar | BusyBox image applet inventory | revision: sha256:a7dbc319b1438115a207e11930dc4bb3e643dcb3ec0bdd694bb36cd8fad289ec | tested: 1.37.0 | verified: 2026-12-12

    cmd unzip
    does | unpack a zip archive
    arg | The archive to open | says: from {v}
    arg | What to extract | says: taking only {v}
    opt | -l | List what is in the archive | says: only listing what is inside
    opt | -d <dir> | Extract into this folder | says: into {v} | kind: folder
    opt | -o | Overwrite without asking | says: overwriting without asking
    opt | -n | Never overwrite existing files | says: never overwriting existing files
    opt | -q | Quiet | says: quietly
    opt | -x <member> | Leave these files out | kind: text
    opt | -P <password> | Password for encrypted files (others can see it) | kind: text | risk: careful
    opt | -Z | Behave as zipinfo and describe the archive
    opt | -c | Print the files to the screen, with their names
    opt | -f | Update only files that already exist | risk: careful
    opt | -p | Print the file contents only, for piping
    opt | -t | Test that the archive is not damaged
    opt | -T | Date the archive like its newest file
    opt | -u | Update older files and add new ones | risk: careful
    opt | -v | List the contents in detail
    opt | -z | Show only the archive's comment
    variant macOS | macOS bundled unzip | macOS runtime image executable /usr/bin/unzip | revision: 25G342 | tested: macOS 26.7.3 | verified: 2026-12-12
    variant Linux | BusyBox unzip | BusyBox image applet inventory | revision: sha256:a7dbc319b1438115a207e11930dc4bb3e643dcb3ec0bdd694bb36cd8fad289ec | tested: 1.37.0 | verified: 2026-12-12

    cmd du
    does | show how much space is used
    arg | A folder or file to measure | kind: file | says: by {v}
    opt | -h | Sizes people can read | says: with sizes people can read
    opt | -s | Show only a total for each argument | says: as one total for each argument
    opt | -d <depth> | Go this many levels down | kind: number | says: going {v} levels down
    opt | -a | Show files as well as folders | says: counting files as well as folders
    opt | -c | Add a grand total | says: with a grand total
    opt | -x | Stay on one file system | says: staying on one file system
    opt | -k | Sizes in kilobytes | says: in kilobytes
    opt | -A | Apparent sizes, not disk use | says: using apparent sizes
    opt | -B <size> | Block size to report in | kind: number | says: in blocks of {v} bytes
    opt | -H | Follow links named on the command line | says: following links named on the command line
    opt | -L | Follow every link | says: following every link
    opt | -P | Do not follow links (the default) | says: without following links
    opt | -I <mask> | Skip names that match | kind: glob | says: skipping {v}
    opt | -g | Sizes in gigabytes | says: in gigabytes
    opt | -m | Sizes in megabytes | says: in megabytes
    opt | -l | Count hard-linked files each time | says: counting hard links each time
    opt | -n | Skip files marked nodump | says: skipping nodump files
    opt | -r | Report unreadable folders (the default) | says: reporting unreadable folders
    opt | -t <threshold> | Hide entries below this size (negative: above) | kind: text | says: hiding entries below {v}
    opt | --si | Readable sizes in powers of 1000
    variant macOS | macOS bundled du | macOS runtime image executable /usr/bin/du | revision: 25G342 | tested: macOS 26.7.3 | verified: 2026-12-12
    variant Linux | Debian coreutils du | Debian bookworm-slim /usr/bin/du and dpkg package inventory | revision: sha256:e67eeead736ff7bbe258ef088bff683635c561b1fcfefad0806c1df4ab49ce0e | tested: coreutils 9.1-1 | verified: 2026-12-12
    variant Linux | BusyBox du | BusyBox image applet inventory | revision: sha256:a7dbc319b1438115a207e11930dc4bb3e643dcb3ec0bdd694bb36cd8fad289ec | tested: 1.37.0 | verified: 2026-12-12

    cmd df
    does | show free space on disks
    arg | A volume or folder | kind: file | says: for {v}
    opt | -h | Sizes people can read (powers of 1024) | says: in sizes people can read (powers of 1024)
    opt | -H | Sizes people can read (powers of 1000) | says: in sizes people can read (powers of 1000)
    opt | -k | Sizes in kilobytes | says: in kilobytes
    opt | -i | Show inode counts | says: with inode counts
    opt | -P | POSIX output (512-byte blocks) | says: in POSIX format
    opt | -b | Sizes in 512-byte blocks | says: in 512-byte blocks
    opt | -T <type> | Only this kind of volume | kind: text | says: only for {v} volumes
    opt | -a | Show every mount, including hidden ones | says: including every mount
    opt | -g | Sizes in gigabytes | says: in gigabytes
    opt | -m | Sizes in megabytes | says: in megabytes
    opt | -l | Only local volumes | says: for local volumes only
    opt | -n | Use figures from the last read (do not ask again) | says: using the figures from the last read
    opt | --libxo | Print as JSON, XML or HTML
    opt | -c | Add a grand total
    opt | -I | Leave out the inode counts
    opt | -t <type> | Only file systems of this type | kind: text
    opt | -Y | Show each file system's type
    opt | -, | Group digits with thousands separators
    variant macOS | macOS bundled df | macOS runtime image executable /bin/df | revision: 25G342 | tested: macOS 26.7.3 | verified: 2026-12-12
    variant Linux | Debian coreutils df | Debian bookworm-slim /usr/bin/df and dpkg package inventory | revision: sha256:e67eeead736ff7bbe258ef088bff683635c561b1fcfefad0806c1df4ab49ce0e | tested: coreutils 9.1-1 | verified: 2026-12-12
    variant Linux | BusyBox df | BusyBox image applet inventory | revision: sha256:a7dbc319b1438115a207e11930dc4bb3e643dcb3ec0bdd694bb36cd8fad289ec | tested: 1.37.0 | verified: 2026-12-12

    cmd jq
    does | filter JSON
    arg | The jq filter | says: with {v}
    arg | A JSON file | says: from {v}
    opt | -r, --raw-output | Print strings without quotes | says: printing strings without quotes
    opt | -c, --compact-output | Compact output, one value per line | says: in compact form
    opt | -s, --slurp | Read all the input into one array | says: reading all the input as one array
    opt | -n, --null-input | Use null as the input | says: with no input
    opt | -S, --sort-keys | Sort the keys of objects | says: with the keys sorted
    opt | -R, --raw-input | Read each line as text rather than JSON
    opt | --raw-output0 | Like -r, ending each result with NUL
    opt | -j, --join-output | Like -r, with no newline between results
    opt | -a, --ascii-output | Write non-ASCII characters as escapes
    opt | -C, --color-output | Colour the output even when piped
    opt | -M, --monochrome-output | Do not colour the output
    opt | --tab | Indent with tabs
    opt | --indent <spaces> | Indent with this many spaces | kind: number
    opt | --unbuffered | Print each result immediately
    opt | --stream | Read huge input piece by piece
    opt | --stream-errors | Report input errors as part of the stream
    opt | --seq | Use the JSON sequence format
    opt | -f <file>, --from-file <file> | Read the filter from a file | kind: file
    opt | -L <folder> | Look for modules in this folder | kind: folder
    opt | --arg <name> | Make a text variable; the value follows | kind: text
    opt | --argjson <name> | Make a JSON variable; the value follows | kind: text
    opt | --slurpfile <name> | Load a JSON file into a variable | kind: text
    opt | --rawfile <name> | Load a text file into a variable | kind: text
    opt | --args | The remaining words are text values
    opt | --jsonargs | The remaining words are JSON values
    opt | -e, --exit-status | Fail if the last result is false or null
    opt | -b, --binary | Do not convert line endings
    opt | -V, --version | Show the version
    opt | --build-configuration | Show how jq was built
    opt | -h, --help | Show help
    opt | --run-tests | Run tests from a file
    variant macOS | macOS bundled jq | macOS runtime image executable /usr/bin/jq | revision: 25G342 | tested: macOS 26.7.3 | verified: 2026-12-12

    # --- network and remote --------------------------------------------------
    cmd curl
    variant macOS | curl | /usr/bin/curl --version and --manual, local file and loopback fixtures | revision: 25G342 | tested: 8.7.1 | verified: 2026-12-12
    effect network | conditional | A transfer uses a network protocol with an IP endpoint
    does | transfer data
    arg | The address (URL) | says: from {v}
    opt | -s, --silent | No progress meter or error messages | says: quietly
    opt | -S, --show-error | Show errors even with -s | says: showing errors
    opt | -L, --location | Follow redirects | says: following redirects
    opt | -o <file>, --output <file> | Write the response to a file | kind: file | says: saving to {v}
    opt | -O, --remote-name | Save under the file name in the address | says: saving under the file name in the address
    opt | -X <method>, --request <method> | Use this HTTP method | kind: text | says: using the {v} method
    opt | -H <header>, --header <header> | Add a request header | kind: text | says: with the header {v}
    opt | -d <data>, --data <data> | Send this data in a POST | kind: text | says: sending the data {v}
    opt | -F <name=content>, --form <name=content> | Send a multipart form field | kind: text | says: sending the form field {v}
    opt | -T <file>, --upload-file <file> | Upload a file | kind: file | says: uploading {v}
    opt | -I, --head | Fetch the headers only | says: fetching only the headers
    opt | -i, --include | Include the response headers in the output | says: including the response headers
    opt | -v, --verbose | Show the whole exchange | says: showing the whole exchange
    opt | -u <user:password>, --user <user:password> | Log in as user:password (shows up in ps) | kind: text | says: logging in as {v}
    opt | -A <name>, --user-agent <name> | Send this User-Agent | kind: text | says: identifying as {v}
    opt | -k, --insecure | Skip certificate checks (unsafe) | says: skipping certificate checks
    opt | -f, --fail | Fail on HTTP errors instead of printing them | says: failing on HTTP errors
    opt | -m <seconds>, --max-time <seconds> | Give up after this many seconds | kind: text | says: giving up after {v} seconds
    opt | --connect-timeout <seconds> | Give up connecting after this many seconds | kind: text | says: giving up connecting after {v} seconds
    opt | --compressed | Ask for a compressed response | says: asking for a compressed response
    opt | --retry <n> | Retry this many times on a temporary error | kind: number | says: retrying up to {v} times
    opt | --data-raw <data> | Send data exactly as given (no @file) | kind: text | says: sending the data {v}
    opt | --data-binary <data> | Send data without changing it | kind: text | says: sending the data {v}
    opt | --data-urlencode <data> | Send data after URL-encoding it | kind: text | says: sending the data {v}, URL-encoded
    opt | --json <data> | Send JSON and set the JSON headers | kind: text | says: sending the JSON {v}
    opt | -b <data>, --cookie <data> | Send cookies (name=value or a file) | kind: text | says: with the cookies {v}
    opt | -c <file>, --cookie-jar <file> | Save received cookies here | kind: file | says: saving cookies to {v}
    opt | --cacert <file> | Trust this certificate authority file | kind: file
    opt | -E <cert>, --cert <cert> | Client certificate to present | kind: file
    opt | --key <file> | Private key for the client certificate | kind: file
    opt | -x <proxy>, --proxy <proxy> | Use this proxy | kind: text | says: through the proxy {v}
    opt | -e <url>, --referer <url> | Send this Referer | kind: text | says: with the referer {v}
    opt | -w <format>, --write-out <format> | Print this after the transfer (for example %{http_code}) | kind: text | says: then printing {v}
    opt | -C <offset>, --continue-at <offset> | Resume at this byte offset (- to detect) | kind: text
    opt | -r <range>, --range <range> | Fetch only this byte range | kind: text | says: fetching the byte range {v}
    opt | -D <file>, --dump-header <file> | Save the response headers to a file | kind: file | says: saving the headers to {v}
    opt | -g, --globoff | Do not treat [] and {} in the address as ranges
    opt | -n, --netrc | Read login details from ~/.netrc
    opt | -4, --ipv4 | Use IPv4 only | says: over IPv4
    opt | -6, --ipv6 | Use IPv6 only | says: over IPv6
    opt | --http1.1 | Use HTTP/1.1 | says: over HTTP/1.1
    opt | --http2 | Use HTTP/2 | says: over HTTP/2
    opt | --resolve <host:port:addr> | Pretend a host name has this address | kind: text
    opt | --max-redirs <n> | Follow at most this many redirects | kind: number | says: following at most {v} redirects
    opt | -Z, --parallel | Run several transfers at once
    opt | -K <file>, --config <file> | Read options from a file | kind: file
    opt | --progress-bar | Show a simple progress bar
    opt | -N, --no-buffer | Show output as it arrives
    opt | -y <seconds>, --speed-time <seconds> | Time below the speed limit before giving up | kind: number
    opt | -Y <bytes>, --speed-limit <bytes> | Give up below this speed (bytes a second) | kind: number
    opt | --limit-rate <speed> | Cap the transfer speed (for example 200K) | kind: text | says: at no more than {v}
    opt | --retry-delay <seconds> | Wait this long between retries | kind: number
    opt | --oauth2-bearer <token> | Send this bearer token (shows up in ps) | kind: text
    opt | --basic | Use basic authentication
    opt | --digest | Use digest authentication
    opt | --no-keepalive | Do not keep the connection alive
    opt | -G, --get | Send -d data in the address, as a GET | says: as a GET with the data in the address
    opt | -J, --remote-header-name | With -O, use the file name the server suggests
    opt | --create-dirs | Create missing folders for -o
    opt | -z <date>, --time-cond <date> | Only fetch if newer than this date or file | kind: text
    opt | --trace <file> | Save a full trace to a file | kind: file
    opt | --trace-ascii <file> | Save a readable trace to a file | kind: file
    opt | --abstract-unix-socket <path> | Connect through an abstract Unix socket | kind: text
    opt | --anyauth | Let curl pick the sign-in method
    opt | -a, --append | Add to the remote file instead of replacing it
    opt | --ca-native | Trust the certificates the system trusts
    opt | --capath <folder> | Trust the certificates in this folder | kind: folder
    opt | --cert-status | Ask the server to prove its certificate is current
    opt | --cert-type <type> | Format of your certificate, such as PEM | kind: text
    opt | --compressed-ssh | Compress data sent over SSH
    opt | --connect-to <mapping> | Send requests for one host and port to another | kind: text
    opt | --create-file-mode <mode> | Permissions for files created remotely | kind: text
    opt | --crlfile <file> | List of revoked certificates | kind: file
    opt | --data-ascii <data> | Same as -d: send this data | kind: text
    opt | --delegation <level> | How far the server may act as you | kind: text
    opt | --disable-eprt | Do not use the newer FTP active commands
    opt | --disable-epsv | Do not use the newer FTP passive command
    opt | -q, --disable | Ignore your .curlrc (must be the first flag)
    opt | --disallow-username-in-url | Fail if the address contains a user name
    opt | --dns-interface <interface> | Send name lookups through this interface | kind: text
    opt | --dns-ipv4-addr <address> | Local IPv4 address for name lookups | kind: text
    opt | --dns-ipv6-addr <address> | Local IPv6 address for name lookups | kind: text
    opt | --dns-servers <addresses> | Use these name servers | kind: text
    opt | --doh-cert-status | Check the certificate of the DNS-over-HTTPS server
    opt | --doh-insecure | Do not verify the DNS-over-HTTPS server | risk: careful
    opt | --doh-url <url> | Look up names over HTTPS using this server | kind: text
    opt | --egd-file <file> | Old option with no effect | kind: file
    opt | --engine <name> | Use this crypto engine | kind: text
    opt | --etag-compare <file> | Download only if the tag in this file changed | kind: file
    opt | --etag-save <file> | Save the response's tag to this file | kind: file
    opt | --expect100-timeout <seconds> | How long to wait before sending the body | kind: number
    opt | --fail-early | Stop at the first transfer that fails
    opt | --fail-with-body | Fail on server errors but still show the reply
    opt | --false-start | Start sending before the secure handshake ends
    opt | --form-escape | Escape form field names with backslashes
    opt | --form-string <name=text> | Send a form field exactly as written | kind: text
    opt | --ftp-account <data> | Account details an FTP server asks for | kind: text
    opt | --ftp-alternative-to-user <command> | Command to try if FTP sign-in fails | kind: text
    opt | --ftp-create-dirs | Create missing folders on the server
    opt | --ftp-method <method> | How to move between FTP folders | kind: text
    opt | --ftp-pasv | Use passive mode (the default)
    opt | -P <address>, --ftp-port <address> | Use active FTP, listening on this address | kind: text
    opt | --ftp-pret | Send PRET before asking for passive mode
    opt | --ftp-skip-pasv-ip | Ignore the address the FTP server suggests
    opt | --ftp-ssl-ccc-mode <mode> | How to switch the control channel to plain | kind: text
    opt | --ftp-ssl-ccc | Drop encryption on commands after signing in
    opt | --ftp-ssl-control | Encrypt the sign-in but not the files
    opt | --happy-eyeballs-timeout-ms <ms> | Head start given to IPv6 before trying IPv4 | kind: number
    opt | --haproxy-protocol | Send a HAProxy header first
    opt | -h, --help | Show help
    opt | --hostpubmd5 <hash> | Expected MD5 of the server's key | kind: text
    opt | --hostpubsha256 <hash> | Expected SHA256 of the server's key | kind: text
    opt | -0, --http1.0 | Use HTTP 1.0
    opt | --http2-prior-knowledge | Assume the server speaks HTTP/2
    opt | --http3-only | Use HTTP/3 or fail
    opt | --http3 | Try HTTP/3 first
    opt | --ignore-content-length | Ignore the size the server announces
    opt | --interface <name> | Send through this network interface | kind: text
    opt | --ipfs-gateway <url> | Gateway for IPFS addresses | kind: text
    opt | -j, --junk-session-cookies | Forget session cookies read from a file
    opt | --keepalive-time <seconds> | Idle time before checking the connection | kind: number
    opt | --key-type <type> | Format of your private key | kind: text
    opt | --krb <level> | Use Kerberos for FTP | kind: text
    opt | --libcurl <file> | Write C code that does the same request | kind: file
    opt | -l, --list-only | List names only
    opt | --local-port <port> | Use this local port or range | kind: text
    opt | --location-trusted | Follow redirects and keep sending your password | risk: careful
    opt | --login-options <options> | Extra sign-in options for mail protocols | kind: text
    opt | --mail-auth <address> | Original sender of a relayed email | kind: text
    opt | --mail-from <address> | Sender of an email | kind: text
    opt | --mail-rcpt-allowfails | Send even if some recipients are refused
    opt | --mail-rcpt <address> | Recipient of an email | kind: text
    opt | -M, --manual | Show the full manual
    opt | --max-filesize <bytes> | Refuse to download anything larger | kind: text
    opt | --metalink | Old option that is no longer supported
    opt | --negotiate | Sign in with Negotiate (SPNEGO)
    opt | --netrc-file <file> | Read passwords from this netrc file | kind: file
    opt | --netrc-optional | Use .netrc if it exists
    opt | --no-alpn | Do not negotiate the protocol during TLS
    opt | --no-clobber | Never overwrite a file that exists
    opt | --no-npn | Old option with no effect
    opt | --no-progress-meter | Hide the progress bar but keep messages
    opt | --no-sessionid | Do not reuse secure sessions
    opt | --noproxy <hosts> | Reach these hosts without the proxy | kind: text
    opt | --ntlm-wb | Sign in with NTLM through a helper
    opt | --output-dir <folder> | Save files in this folder | kind: folder
    opt | --parallel-immediate | Open new connections rather than wait
    opt | --parallel-max <number> | Most transfers to run at once | kind: number
    opt | --pass <phrase> | Passphrase for your private key | kind: text
    opt | --path-as-is | Do not tidy /../ in the address
    opt | --pinnedpubkey <hashes> | Accept only a server with this public key | kind: text
    opt | --post301 | Keep POST when following a 301
    opt | --post302 | Keep POST when following a 302
    opt | --post303 | Keep POST when following a 303
    opt | --preproxy <proxy> | Go through a SOCKS proxy first | kind: text
    opt | --proto-default <protocol> | Protocol for addresses without one | kind: text
    opt | --proto-redir <protocols> | Protocols a redirect may use | kind: text
    opt | --proto <protocols> | Protocols that may be used at all | kind: text
    opt | --proxy-anyauth | Let curl pick the proxy sign-in method
    opt | --proxy-basic | Sign in to the proxy with a plain password
    opt | --proxy-ca-native | Trust system certificates for the proxy
    opt | --proxy-cacert <file> | Certificate authority for the proxy | kind: file
    opt | --proxy-capath <folder> | Certificate folder for the proxy | kind: folder
    opt | --proxy-cert-type <type> | Certificate format for the proxy | kind: text
    opt | --proxy-cert <certificate> | Your certificate for the proxy | kind: text
    opt | --proxy-ciphers <list> | Ciphers to use with the proxy | kind: text
    opt | --proxy-crlfile <file> | Revoked certificates for the proxy | kind: file
    opt | --proxy-digest | Sign in to the proxy with Digest
    opt | --proxy-header <header> | Extra header sent only to the proxy | kind: text
    opt | --proxy-http2 | Try HTTP/2 with the proxy
    opt | --proxy-insecure | Do not verify the proxy's certificate | risk: careful
    opt | --proxy-key-type <type> | Key format for the proxy | kind: text
    opt | --proxy-key <key> | Your private key for the proxy | kind: text
    opt | --proxy-negotiate | Sign in to the proxy with Negotiate
    opt | --proxy-ntlm | Sign in to the proxy with NTLM
    opt | --proxy-pass <phrase> | Passphrase for the proxy key | kind: text
    opt | --proxy-pinnedpubkey <hashes> | Accept only a proxy with this public key | kind: text
    opt | --proxy-service-name <name> | Service name for proxy sign-in | kind: text
    opt | --proxy-ssl-allow-beast | Allow an old weakness for old proxies | risk: careful
    opt | --proxy-ssl-auto-client-cert | Pick a certificate for the proxy automatically
    opt | --proxy-tlsauthtype <type> | TLS sign-in type for the proxy | kind: text
    opt | --proxy-tlspassword <password> | TLS password for the proxy | kind: text
    opt | --proxy-tlsuser <name> | TLS user name for the proxy | kind: text
    opt | --proxy-tlsv1 | Use TLS 1 or newer with the proxy
    opt | -U <user:password>, --proxy-user <user:password> | Name and password for the proxy | kind: text
    opt | -p, --proxytunnel | Tunnel everything through the proxy
    opt | --pubkey <file> | Your public key file | kind: file
    opt | -Q <command>, --quote <command> | Send a command to the FTP server first | kind: text
    opt | --random-file <file> | Old option with no effect | kind: file
    opt | --raw | Do not decode the reply
    opt | --remote-name-all | Save every address under its own file name
    opt | -R, --remote-time | Give the file the server's date
    opt | --remove-on-error | Delete the partial file if the download fails
    opt | --request-target <path> | Send this path in the request line | kind: text
    opt | --retry-all-errors | Retry after any error
    opt | --retry-connrefused | Also retry when the connection is refused
    opt | --retry-max-time <seconds> | Stop retrying after this long | kind: number
    opt | --sasl-authzid <identity> | Act as this identity when signing in | kind: text
    opt | --sasl-ir | Send sign-in details with the first message
    opt | --service-name <name> | Service name for Negotiate | kind: text
    opt | --socks4 <host:port> | Use a SOCKS4 proxy | kind: text
    opt | --socks4a <host:port> | Use a SOCKS4a proxy that looks up names | kind: text
    opt | --socks5-basic | Sign in to SOCKS5 with a password
    opt | --socks5-gssapi-nec | Work with the NEC style of SOCKS5 sign-in
    opt | --socks5-gssapi-service <name> | Service name for the SOCKS server | kind: text
    opt | --socks5-gssapi | Sign in to SOCKS5 with Kerberos
    opt | --socks5-hostname <host:port> | Use a SOCKS5 proxy that looks up names | kind: text
    opt | --socks5 <host:port> | Use a SOCKS5 proxy | kind: text
    opt | --ssl-allow-beast | Allow an old weakness for old servers | risk: careful
    opt | --ssl-auto-client-cert | Pick a client certificate automatically
    opt | --ssl-no-revoke | Do not check for revoked certificates | risk: careful
    opt | --ssl-reqd | Fail unless the connection is encrypted
    opt | --ssl-revoke-best-effort | Ignore a revocation list that cannot be reached
    opt | --ssl | Use encryption if the server offers it
    opt | -2, --sslv2 | Old option for SSL 2, now ignored
    opt | -3, --sslv3 | Old option for SSL 3, now ignored
    opt | --stderr <file> | Write error messages to this file | kind: file
    opt | --styled-output | Show header names in bold
    opt | --suppress-connect-headers | Hide the proxy's tunnel headers
    opt | --tcp-fastopen | Send data with the first packet
    opt | --tcp-nodelay | Send small packets without waiting
    opt | -t <option>, --telnet-option <option> | Set a telnet option | kind: text
    opt | --tftp-blksize <bytes> | Block size for TFTP | kind: number
    opt | --tftp-no-options | Do not send TFTP options
    opt | --tls-max <version> | Newest TLS version allowed | kind: text
    opt | --tlsauthtype <type> | TLS sign-in type | kind: text
    opt | --tlspassword <password> | TLS password | kind: text
    opt | --tlsuser <name> | TLS user name | kind: text
    opt | -1, --tlsv1 | Use TLS 1 or newer
    opt | --tr-encoding | Ask for the transfer to be compressed
    opt | --trace-config <parts> | Choose what a trace includes | kind: text
    opt | --trace-ids | Number each transfer in the trace
    opt | --trace-time | Put the time on each trace line
    opt | --unix-socket <path> | Connect through this Unix socket | kind: file
    opt | --url-query <data> | Add this to the address after the question mark | kind: text
    opt | --url <url> | The address to fetch | kind: text
    opt | -B, --use-ascii | Transfer as text
    opt | --variable <name=value> | Set a variable to use elsewhere in the command | kind: text
    opt | -V, --version | Show the version
    opt | --xattr | Save the address in the file's attributes

    cmd ssh
    does | connect over ssh
    runs | 2
    arg | Where to connect (user@host) | says: to {v}
    arg | A command to run there | says: and run {v}
    opt | -p <port> | Port to connect to | kind: text | says: on port {v}
    opt | -i <file> | Private key to use | kind: file | says: with the key {v}
    opt | -l <user> | Log in as this user | kind: text | says: as {v}
    opt | -L <spec> | Forward a local port (port:host:hostport) | kind: text | says: forwarding the local port {v}
    opt | -R <spec> | Forward a remote port (port:host:hostport) | kind: text | says: forwarding the remote port {v}
    opt | -D <port> | Forward a local port as a SOCKS proxy | kind: text | says: as a SOCKS proxy on port {v}
    opt | -J <host> | Connect through a jump host | kind: text | says: through {v}
    opt | -o <option> | Set an option, as in ssh_config (Name=value) | kind: text | says: with the option {v}
    opt | -F <file> | Use this config file | kind: file | says: using the config {v}
    opt | -N | Do not run a command (for forwarding only) | says: without running a command
    opt | -f | Go to the background before running the command | says: going to the background
    opt | -t | Force a terminal, even for a command | says: forcing a terminal
    opt | -T | Do not allocate a terminal | says: without a terminal
    opt | -A | Forward the authentication agent | says: forwarding the agent
    opt | -a | Do not forward the authentication agent | says: without forwarding the agent
    opt | -C | Compress the connection | says: compressed
    opt | -q | Quiet: hide warnings and messages | says: quietly
    opt | -v | Verbose: show what is happening (repeat for more) | says: verbosely
    opt | -4 | Use IPv4 only | says: over IPv4
    opt | -6 | Use IPv6 only | says: over IPv6
    opt | -B <interface> | Bind to this interface address | kind: text
    opt | -E <file> | Write debug logs to a file | kind: file | says: logging to {v}
    opt | -G | Print the settings that would be used and exit | says: printing the settings and exiting
    opt | -g | Let remote hosts use forwarded local ports | says: letting remote hosts use forwarded ports
    opt | -I <library> | PKCS#11 library for a hardware key | kind: file
    opt | -K | Pass on GSSAPI credentials
    opt | -k | Do not pass on GSSAPI credentials
    opt | -M | Be the master of a shared connection | says: as a shared-connection master
    opt | -O <command> | Control the master: check, forward, cancel, exit or stop | kind: text
    opt | -P <tag> | Tag to select config sections | kind: text
    opt | -Q <query> | List supported algorithms (cipher, mac, kex, key) | kind: text
    opt | -S <path> | Control socket for connection sharing | kind: file | says: using the control socket {v}
    opt | -V | Show the version and exit | says: showing the version
    opt | -W <host:port> | Forward standard input and output to this address | kind: text | says: forwarding standard input and output to {v}
    opt | -X | Forward X11 windows | says: forwarding X11
    opt | -Y | Forward X11 windows (trusted) | says: forwarding X11 (trusted)
    opt | -x | Do not forward X11 windows | says: without forwarding X11
    opt | -y | Log to syslog instead of the screen
    opt | -b <address> | Use this local source address | kind: text | says: from the address {v}
    opt | -c <ciphers> | Ciphers to use, in order of preference | kind: text | says: with the ciphers {v}
    opt | -e <char> | Escape character for terminal sessions (none to turn off) | kind: text | says: with the escape character {v}
    opt | -m <macs> | Message authentication algorithms, in order | kind: text | says: with the MACs {v}
    opt | -n | Read nothing from standard input (for background use) | says: reading no input
    opt | -s | Run a subsystem on the remote end (such as sftp) | says: as a subsystem
    opt | -w <tun[:tun]> | Forward a tunnel device | kind: text | says: with the tunnel {v}
    variant macOS | macOS bundled ssh | macOS runtime image executable /usr/bin/ssh | revision: 25G342 | tested: macOS 26.7.3 | verified: 2026-12-12

    cmd scp
    does | copy files over ssh
    opt | -r | Copy folders recursively | says: including folders
    opt | -P <port> | Port to connect to | kind: text | says: on port {v}
    opt | -i <file> | Private key to use | kind: file | says: with the key {v}
    opt | -J <host> | Connect through a jump host | kind: text | says: through {v}
    opt | -o <option> | Set an option, as in ssh_config (Name=value) | kind: text | says: with the option {v}
    opt | -F <file> | Use this ssh config file | kind: file | says: using the config {v}
    opt | -C | Compress the transfer | says: compressed
    opt | -p | Keep times and modes | says: keeping times and modes
    opt | -q | Quiet: hide the progress meter | says: quietly
    opt | -v | Verbose | says: verbosely
    opt | -3 | Route a remote-to-remote copy through this Mac
    opt | -4 | Use IPv4 only
    opt | -6 | Use IPv6 only
    opt | -A | Let the remote machine use your ssh agent | risk: careful
    opt | -B | Never ask for a password
    opt | -c <cipher> | Encrypt with this cipher | kind: text
    opt | -D <path> | Talk to a local SFTP server program | kind: file
    opt | -l <kbits> | Limit the speed, in kilobits a second | kind: number
    opt | -O | Use the old SCP protocol instead of SFTP
    opt | -R | Copy straight between two remote hosts
    opt | -S <program> | Connect with this program instead of ssh | kind: text
    opt | -T | Do not check that file names match the request | risk: careful
    opt | -X <option> | Pass an option to SFTP | kind: text
    variant macOS | macOS bundled scp | macOS runtime image executable /usr/bin/scp | revision: 25G342 | tested: macOS 26.7.3 | verified: 2026-12-12

    cmd ssh-keygen
    does | work with ssh keys
    opt | -t <type> | Key type: ed25519, rsa or ecdsa | kind: text | says: of type {v}
    opt | -b <bits> | Key size in bits (rsa, ecdsa) | kind: number | says: with {v} bits
    opt | -C <comment> | Comment stored with the key | kind: text | says: with the comment {v}
    opt | -f <file> | File to write the key to, or read | kind: file | says: using the file {v}
    opt | -l | Show the fingerprint of a key | says: showing the fingerprint
    opt | -y | Print the public key for a private key | says: printing the public key
    opt | -p | Change the passphrase of a key | says: changing the passphrase
    opt | -R <host> | Remove a host from known_hosts | kind: text | says: removing {v} from known_hosts
    opt | -E <hash> | Hash for fingerprints: sha256 or md5 | kind: text | says: using the hash {v}
    opt | -A | Make any host keys that are missing
    opt | -a <rounds> | Rounds used to protect the passphrase | kind: number
    opt | -B | Show the bubblebabble fingerprint
    opt | -c | Change the comment on a key
    opt | -D <library> | Get public keys from a smart card library | kind: file
    opt | -e | Print the key in another format
    opt | -g | Print DNS records in the generic format
    opt | -H | Scramble the host names in known_hosts
    opt | -h | Sign a host certificate instead of a user one
    opt | -I <identity> | Name to put in a certificate being signed | kind: text
    opt | -i | Convert a key from another format
    opt | -K | Download keys stored on a security key
    opt | -k | Make a list of revoked keys
    opt | -L | Print what is in a certificate
    opt | -M <step> | Make or screen Diffie-Hellman groups | kind: text
    opt | -m <format> | Key file format, such as PEM or RFC4716 | kind: text
    opt | -N <passphrase> | The new passphrase | kind: text
    opt | -n <names> | Users or hosts a certificate is valid for | kind: text
    opt | -O <option> | Set an extra key or certificate option | kind: text
    opt | -P <passphrase> | The old passphrase | kind: text
    opt | -Q | Check whether keys have been revoked
    opt | -q | Run quietly
    opt | -r <hostname> | Print the DNS fingerprint record for a host | kind: text
    opt | -s <ca_key> | Sign a public key with this authority key | kind: file
    opt | -U | The signing key is held by the ssh agent
    opt | -u | Add to an existing list of revoked keys
    opt | -V <interval> | How long a certificate is valid | kind: text
    opt | -v | Show debugging messages
    opt | -w <provider> | Library that talks to the security key | kind: file
    opt | -Y <operation> | Sign or verify a file with a key | kind: text
    opt | -Z <cipher> | Cipher used to encrypt the private key | kind: text
    opt | -z <serial> | Serial number for a certificate | kind: text
    variant macOS | macOS bundled ssh-keygen | macOS runtime image executable /usr/bin/ssh-keygen | revision: 25G342 | tested: macOS 26.7.3 | verified: 2026-12-12

    # --- macOS ---------------------------------------------------------------
    cmd open
    does | open
    arg | What to open | kind: file | says: {v}
    opt | -a <app> | Open with this application | says: with {v} | kind: text
    opt | -b <bundle-id> | Open with the application that has this bundle id | says: with the application whose bundle id is {v} | kind: text
    opt | -e | Open in TextEdit | says: in TextEdit
    opt | -t | Open in the default text editor | says: in the default text editor
    opt | -R | Reveal in Finder instead of opening | says: revealing it in Finder instead of opening it
    opt | -n | Open a new instance of the application | says: in a new instance of the application
    opt | -W | Wait until the application quits | says: and waiting until the application quits
    opt | -g | Do not bring the application to the front | says: without bringing the application to the front
    opt | -f | Open what is piped in with the default text editor
    opt | -F | Open the app fresh, without restoring its windows
    opt | -j | Launch the app hidden
    opt | --arch <arch> | Launch for this processor type | kind: text
    opt | -h | Open a matching header file from the SDK
    opt | -s <sdk> | With -h, search only this SDK | kind: text
    opt | -u <url> | Open this URL with the app that handles it | kind: text
    opt | --args | Pass everything after this to the app
    opt | --env <var> | Set an environment variable for the app | kind: text
    opt | --stdin <path> | Feed the app's input from this file | kind: file
    opt | --stdout <path> | Send the app's output to this file | kind: file
    opt | --stderr <path> | Send the app's errors to this file | kind: file
    variant macOS | macOS bundled open | macOS runtime image executable /usr/bin/open | revision: 25G342 | tested: macOS 26.7.3 | verified: 2026-12-12

    cmd defaults
    sub read | Print a setting, or all the settings of a domain
    sub write | Set a setting
    sub delete | Remove a setting
    sub domains | List the domains that have settings
    sub find | Search every domain for a word
    sub rename | Rename a key
    sub export | Write a domain out as a plist
    sub import | Read a domain from a plist
    sub read-type | Print the type of a setting
    opt | -currentHost | Only settings for this Mac
    opt | -host <hostname> | Only settings for the named computer | kind: text
    sopt read, write, delete | -app <name> | Name an app instead of its domain | kind: text
    sopt write | -string <text> | Store as text | kind: text
    sopt write | -data <hex> | Store raw data, written in hex | kind: text
    sopt write | -int <number> | Store as a whole number | kind: text
    sopt write | -float <number> | Store as a decimal number | kind: text
    sopt write | -bool <value> | Store as true or false | kind: text
    sopt write | -date <date> | Store as a date | kind: text
    sopt write | -array | Store as a list
    sopt write | -array-add | Add to the end of a list
    sopt write | -dict | Store as keys and values
    sopt write | -dict-add | Add keys and values
    variant macOS | macOS bundled defaults | macOS runtime image executable /usr/bin/defaults | revision: 25G342 | tested: macOS 26.7.3 | verified: 2026-12-12

    # --- macOS system tools --------------------------------------------------
    # Written from Apple's published manual pages for these tools, and checked
    # against them: every flag and subcommand below is one the page documents,
    # with one exception, `ipconfig getiflist`, which the tool's own usage text
    # prints though its page does not list it. Apple's pages
    # are for one release, so a Mac may have more than is here; the Command Center
    # also shows the manual page installed on the Mac itself.
    cmd ipconfig
    sub getiflist | List the network interfaces
    sub getifaddr | Print the IPv4 address of an interface
    sub ifcount | Print how many interfaces can be configured
    sub getsummary | Show the IP configuration of an interface
    sub getoption | Print one DHCP option the interface was given
    sub getpacket | Print the DHCP packet the interface was given
    sub getv6packet | Print the DHCPv6 packet the interface was given
    sub getra | Print the IPv6 router advertisement received
    sub getdhcpduid | Print this Mac's DHCP unique identifier
    sub getdhcpiaid | Print the DHCPv6 identity association id of an interface
    sub waitall | Wait until every network service has finished configuring
    sub set | Give an interface a temporary configuration (needs root)
    sub setverbose | Turn verbose agent logging on or off (needs root)
    variant macOS | macOS bundled ipconfig | macOS runtime image executable /usr/sbin/ipconfig | revision: 25G342 | tested: macOS 26.7.3 | verified: 2026-12-12

    cmd ifconfig
    does | show network interfaces
    opt | -a | Show every interface, including ones that are down | says: including ones that are down
    opt | -l | List only the names of the interfaces | says: listing only the names
    opt | -u | With -a or -l, only interfaces that are up | says: only ones that are up
    opt | -d | With -a or -l, only interfaces that are down | says: only ones that are down
    opt | -v | Show more detail | says: in more detail
    opt | -L | Show how long each address is valid | says: with address lifetimes
    opt | -m | Show the media types an interface supports | says: with supported media
    opt | -r | Show how many routes refer to each interface | says: with route counts
    opt | -alias | Remove an address from the interface | risk: careful
    opt | -arp | Stop using address resolution
    opt | -debug | Turn driver debugging off
    opt | -mediaopt <options> | Turn media options off | kind: text
    opt | -rxcsum | Stop the hardware checking incoming data
    opt | -txcsum | Stop the hardware summing outgoing data
    opt | -tso | Turn TCP send offloading off
    opt | -lro | Turn TCP receive offloading off
    opt | -av | Turn audio video bridging off
    opt | -vlanmtu | Turn large virtual network packets off
    opt | -vlanhwtag | Turn hardware virtual network tagging off
    opt | -link | Turn a link-level option off
    opt | -nud | Stop checking that neighbours are reachable
    opt | -ifdisabled | Allow IPv6 on the interface again
    opt | -insecure | Require secure neighbour discovery again
    opt | -dad | Stop checking for duplicate addresses
    opt | -replicated | Stop the modified duplicate address check
    opt | -bonddev <interface> | Take an interface out of a bond | kind: text
    opt | -tunnel | Remove a tunnel's end points | risk: careful
    opt | -discover <interface> | Stop a bridge member discovering addresses | kind: text
    opt | -learn <interface> | Stop a bridge member learning addresses | kind: text
    opt | -stp <interface> | Turn spanning tree off for a member | kind: text
    opt | -hostfilter <interface> | Accept any computer on a member | kind: text
    opt | -vlandev | Detach a virtual network from its port
    opt | -disableinput | Allow incoming traffic again
    variant macOS | macOS bundled ifconfig | macOS runtime image executable /sbin/ifconfig | revision: 25G342 | tested: macOS 26.7.3 | verified: 2026-12-12
    variant Linux | BusyBox ifconfig | BusyBox image applet inventory | revision: sha256:a7dbc319b1438115a207e11930dc4bb3e643dcb3ec0bdd694bb36cd8fad289ec | tested: 1.37.0 | verified: 2026-12-12

    cmd networksetup
    opt | -listallnetworkservices | List every network service
    opt | -listallhardwareports | List hardware ports with their devices and MAC addresses
    opt | -listnetworkserviceorder | List the services in the order they are tried
    opt | -getinfo <service> | Show a service's IP address, subnet mask, router and MAC
    opt | -getdnsservers <service> | Show the DNS servers a service uses
    opt | -setdnsservers <service> | Set a service's DNS servers (Empty clears them)
    opt | -getsearchdomains <service> | Show a service's search domains
    opt | -setdhcp <service> | Use DHCP on a service
    opt | -setmanual <service> | Give a service a fixed address, mask and router
    opt | -getwebproxy <service> | Show a service's HTTP proxy
    opt | -setwebproxy <service> | Set a service's HTTP proxy
    opt | -setwebproxystate <service> | Turn a service's HTTP proxy on or off
    opt | -setsecurewebproxystate <service> | Turn a service's HTTPS proxy on or off
    opt | -getairportpower <device> | Show whether Wi-Fi is on
    opt | -setairportpower <device> | Turn Wi-Fi on or off
    opt | -getairportnetwork <device> | Show the Wi-Fi network joined
    opt | -setairportnetwork <device> | Join a Wi-Fi network
    opt | -listpreferredwirelessnetworks <device> | List the Wi-Fi networks remembered
    opt | -setnetworkserviceenabled <service> | Turn a network service on or off
    opt | -getcomputername | Show this Mac's computer name
    opt | -setcomputername | Set this Mac's computer name
    opt | -detectnewhardware | Look for network hardware that was added
    opt | -getmacaddress <port> | Show a port's hardware address | kind: text
    opt | -setbootp <service> | Get the address with BootP | kind: text
    opt | -getadditionalroutes <service> | Show extra IPv4 routes | kind: text
    opt | -setv4off <service> | Turn IPv4 off | kind: text | risk: careful
    opt | -setv6off <service> | Turn IPv6 off | kind: text | risk: careful
    opt | -setv6automatic <service> | Get IPv6 addresses automatically | kind: text
    opt | -setv6linklocal <service> | Use only local IPv6 addresses | kind: text
    opt | -getv6additionalroutes <service> | Show extra IPv6 routes | kind: text
    opt | -create6to4service <name> | Make a new 6to4 service | kind: text
    opt | -set6to4automatic <name> | Configure a 6to4 service automatically | kind: text
    opt | -getsecurewebproxy <service> | Show the HTTPS proxy | kind: text
    opt | -getsocksfirewallproxy <service> | Show the SOCKS proxy | kind: text
    opt | -getproxybypassdomains <service> | Show addresses that skip the proxy | kind: text
    opt | -getproxyautodiscovery <service> | Show whether proxies are found automatically | kind: text
    opt | -getautoproxyurl <service> | Show the proxy settings file address | kind: text
    opt | -removeallpreferredwirelessnetworks <port> | Forget every saved Wi-Fi network | kind: text | risk: destructive
    opt | -getnetworkserviceenabled <service> | Show whether a service is on | kind: text
    opt | -removenetworkservice <service> | Delete a network service | kind: text | risk: destructive
    opt | -setMTUAndMediaAutomatically <port> | Reset packet size and speed | kind: text
    opt | -getMTU <port> | Show the largest packet size | kind: text
    opt | -listValidMTURange <port> | Show the allowed packet sizes | kind: text
    opt | -getMedia <port> | Show the speed and mode | kind: text
    opt | -listValidMedia <port> | Show the allowed speeds and modes | kind: text
    opt | -listVLANs | List virtual networks
    opt | -listdevicesthatsupportVLAN | List devices that can use virtual networks
    opt | -isBondSupported <device> | Show whether a device can be bonded | kind: text
    opt | -deleteBond <bond> | Delete a bond | kind: text | risk: destructive
    opt | -listBonds | List bonds
    opt | -showBondStatus <bond> | Show a bond's status | kind: text
    opt | -listpppoeservices | List PPPoE services
    opt | -showpppoestatus <name> | Show a PPPoE service's status | kind: text
    opt | -deletepppoeservice <service> | Delete a PPPoE service | kind: text | risk: destructive
    opt | -connectpppoeservice <service> | Connect a PPPoE service | kind: text
    opt | -disconnectpppoeservice <service> | Disconnect a PPPoE service | kind: text
    opt | -listlocations | List network locations
    opt | -getcurrentlocation | Show the location in use
    opt | -deletelocation <location> | Delete a location | kind: text | risk: destructive
    opt | -switchtolocation <location> | Change to a location | kind: text
    opt | -version | Show the version
    opt | -help | List every command
    opt | -printcommands | List commands without descriptions
    variant macOS | macOS bundled networksetup | macOS runtime image executable /usr/sbin/networksetup | revision: 25G342 | tested: macOS 26.7.3 | verified: 2026-12-12

    cmd scutil
    does | work with system network settings
    opt | --get <pref> | Print a name: ComputerName, LocalHostName or HostName | says: reading {v}
    opt | --set <pref> | Set one of those names | says: setting {v}
    opt | --dns | Show the DNS configuration | says: showing the DNS configuration
    opt | --proxy | Show the proxy configuration | says: showing the proxy configuration
    opt | --nc | Work with network connections such as VPNs | says: for network connections
    opt | --renew <interface> | Renew the DHCP lease on an interface | says: renewing the lease on {v}
    opt | -r <host> | Check whether a host or address is reachable | says: checking whether {v} is reachable
    opt | -W | With -r, keep watching and report changes | says: and watching for changes
    opt | -w <key> | Wait for a dynamic store key to appear | says: waiting for the key {v}
    opt | -t <seconds> | How long -w waits | says: for up to {v} seconds
    variant macOS | macOS bundled scutil | macOS runtime image executable /usr/sbin/scutil | revision: 25G342 | tested: macOS 26.7.3 | verified: 2026-12-12

    cmd route
    opt | -n | Show addresses as numbers, without looking up names | says: with numeric addresses
    opt | -v | Print more detail | says: in more detail
    opt | -q | Print nothing | says: quietly
    opt | -d | Debug: do not change the routing tables | says: in debug mode, changing nothing
    opt | -t | Test: do not send the change to the kernel | says: as a test
    sub get | Show the route used to reach a destination
    sub add | Add a route
    sub delete | Delete a route
    sub change | Change a route
    sub flush | Delete all gateway routes
    sub monitor | Watch routing changes as they happen
    sopt add, delete, change, get | -net | The destination is a network | says: to a network
    sopt add, delete, change, get | -host | The destination is a host | says: to a host
    sopt add, delete, change, get | -inet6 | Use IPv6 addresses | says: using IPv6
    sopt add, delete, change | -netmask <mask> | The netmask of the destination | says: with the netmask {v}
    sopt add, delete, change | -interface | The gateway is an interface of this Mac | says: through an interface of this Mac
    opt | -cloning | Make a new route each time this one is used
    opt | -xresolve | Send a message when the route is used
    opt | -iface | The destination is directly reachable
    opt | -static | Mark as added by hand
    opt | -nostatic | Treat as added by the system
    opt | -reject | Answer that the destination is unreachable | risk: careful
    opt | -blackhole | Silently drop packets sent this way | risk: careful
    opt | -proto1 | Set protocol flag 1
    opt | -proto2 | Set protocol flag 2
    opt | -llinfo | Translate addresses at the link layer
    variant macOS | macOS bundled route | macOS runtime image executable /sbin/route | revision: 25G342 | tested: macOS 26.7.3 | verified: 2026-12-12
    variant Linux | BusyBox route | BusyBox image applet inventory | revision: sha256:a7dbc319b1438115a207e11930dc4bb3e643dcb3ec0bdd694bb36cd8fad289ec | tested: 1.37.0 | verified: 2026-12-12

    cmd arp
    does | work with the ARP table
    opt | -a | Show every entry in the ARP table | says: showing every entry
    opt | -n | Show addresses as numbers, without looking up names | says: with numeric addresses
    opt | -d <host> | Delete an entry (use -a instead of a host for all) | says: deleting the entry for {v}
    opt | -s <host> | Add a static entry: the host, then its Ethernet address | says: adding a static entry for {v}
    opt | -S <host> | Like -s, but replace an entry that is already there | says: replacing the entry for {v}
    opt | -i <interface> | Limit to one interface | says: on {v}
    opt | -l | Show link-layer reachability | says: with link-layer reachability
    opt | -x | Show the extended link-layer reachability | says: with extended reachability
    opt | -f <file> | Add the entries listed in a file | says: adding the entries in {v}
    variant macOS | macOS bundled arp | macOS runtime image executable /usr/sbin/arp | revision: 25G342 | tested: macOS 26.7.3 | verified: 2026-12-12
    variant Linux | BusyBox arp | BusyBox image applet inventory | revision: sha256:a7dbc319b1438115a207e11930dc4bb3e643dcb3ec0bdd694bb36cd8fad289ec | tested: 1.37.0 | verified: 2026-12-12

    cmd netstat
    does | show network status
    opt | -a | Show all sockets, including listening ones | says: for all sockets
    opt | -n | Show addresses and ports as numbers | says: with numeric addresses
    opt | -r | Show the routing table | says: for the routing table
    opt | -i | Show the network interfaces and their traffic | says: for the interfaces
    opt | -I <interface> | Limit to one interface | kind: text | says: for {v}
    opt | -s | Show statistics for each protocol | says: as statistics for each protocol
    opt | -p <protocol> | Show one protocol, such as tcp or udp | kind: text | says: for {v}
    opt | -f <family> | Show one address family: inet, inet6 or unix | kind: text | says: for the {v} family
    opt | -b | With -i, show the bytes in and out | says: with bytes in and out
    opt | -m | Show memory buffer (mbuf) statistics | says: for memory buffers
    opt | -L | Show the sizes of the listen queues | says: for listen queues
    opt | -w <seconds> | Repeat the interface display at this interval | kind: text | says: repeating every {v} seconds
    opt | -v | Show more detail | says: in more detail
    opt | -A | Show the address of each protocol control block
    opt | -B | Show packet filter (bpf) statistics
    opt | -c <queue> | With -q, show only this queue | kind: text
    opt | -d | Show dropped packets with interface statistics
    opt | -g | Show multicast group memberships
    opt | -l | Print IPv6 addresses in full
    opt | -q | Show interface send queue statistics
    opt | -R | Show reachability information
    opt | -S | Show interface link status
    opt | -W | Do not cut addresses short
    opt | -x | Show extended link-layer information
    variant macOS | macOS bundled netstat | macOS runtime image executable /usr/sbin/netstat | revision: 25G342 | tested: macOS 26.7.3 | verified: 2026-12-12
    variant Linux | BusyBox netstat | BusyBox image applet inventory | revision: sha256:a7dbc319b1438115a207e11930dc4bb3e643dcb3ec0bdd694bb36cd8fad289ec | tested: 1.37.0 | verified: 2026-12-12

    cmd traceroute
    does | trace the route to a host
    opt | -n | Print addresses as numbers, without looking up names | says: with numeric addresses
    opt | -m <max_ttl> | The most hops to try | kind: number | says: up to {v} hops
    opt | -q <nqueries> | How many probes to send for each hop | kind: number | says: sending {v} probes per hop
    opt | -w <seconds> | How long to wait for each reply | kind: number | says: waiting {v} seconds for each reply
    opt | -I | Use ICMP echo requests instead of UDP | says: using ICMP
    opt | -P <protocol> | Send probes using this protocol | kind: text | says: using {v}
    opt | -p <port> | The port to probe | kind: number | says: to port {v}
    opt | -f <first_ttl> | Start at this hop | kind: number | says: starting at hop {v}
    opt | -s <address> | Use this source address | kind: text | says: from {v}
    opt | -i <interface> | Send probes from this interface | kind: text | says: from interface {v}
    opt | -a | Look up the AS number of each hop | says: looking up AS numbers
    opt | -S | Summarise how many probes went unanswered for each hop | says: summarising unanswered probes
    opt | -v | Show every ICMP packet received | says: showing every ICMP packet
    opt | -A <server> | Look up network (AS) numbers using this server | kind: text
    opt | -d | Turn socket debugging on
    opt | -D | Show how each reply differs from what was sent
    opt | -E | Detect routers that strip congestion marks
    opt | -e | Use fixed ports, to get past firewalls
    opt | -F | Set the do-not-fragment bit
    opt | -g <gateway> | Route through this gateway | kind: text
    opt | -M <ttl> | Start at this number of hops | kind: number
    opt | -r | Skip the routing table
    opt | -t <tos> | Set the type of service | kind: number
    opt | -x | Switch checksum calculation on or off
    opt | -z <ms> | Pause this long between probes | kind: number
    variant macOS | macOS bundled traceroute | macOS runtime image executable /usr/sbin/traceroute | revision: 25G342 | tested: macOS 26.7.3 | verified: 2026-12-12
    variant Linux | BusyBox traceroute | BusyBox image applet inventory | revision: sha256:a7dbc319b1438115a207e11930dc4bb3e643dcb3ec0bdd694bb36cd8fad289ec | tested: 1.37.0 | verified: 2026-12-12

    cmd pmset
    opt | -g | Show settings and state: try batt, log, assertions or sched | says: showing settings and state
    opt | -a | Apply settings to every power source | says: for every power source
    opt | -b | Apply settings to battery power | says: on battery power
    opt | -c | Apply settings to the charger | says: on the charger
    opt | -u | Apply settings to the UPS | says: on the UPS
    sub sleepnow | Sleep right now
    sub displaysleepnow | Turn the display off right now
    sub schedule | Schedule a one-time sleep, wake or power on
    sub repeat | Schedule a repeating sleep, wake or power on
    sub noidle | Keep the Mac from idle sleeping while this runs
    sub restoredefaults | Put every power setting back to its default
    variant macOS | macOS bundled pmset | macOS runtime image executable /usr/bin/pmset | revision: 25G342 | tested: macOS 26.7.3 | verified: 2026-12-12

    cmd launchctl
    sub list | List the jobs that are loaded
    sub print | Print the state of a service, a domain or the whole system
    sub print-disabled | List the services that are disabled in a domain
    sub bootstrap | Load a service from a property list into a domain
    sub bootout | Unload a service from a domain
    sub enable | Let a service load
    sub disable | Stop a service loading, and remember that across restarts
    sub kickstart | Start a service now
    sub kill | Send a signal to a service
    sub load | Load a property list (the older form of bootstrap)
    sub unload | Unload a property list (the older form of bootout)
    sub start | Start a job by its label
    sub stop | Stop a job by its label
    sub remove | Remove a job by its label
    sub blame | Say why a service was started
    sub error | Explain an error code
    sopt kickstart | -k | Kill the service first if it is running | says: killing it first if it is running
    sopt kickstart | -p | Print the process id afterwards | says: printing the process id
    sopt load, unload | -w | Also record that the job is enabled or disabled | says: recording that it is enabled or disabled
    variant macOS | macOS bundled launchctl | macOS runtime image executable /bin/launchctl | revision: 25G342 | tested: macOS 26.7.3 | verified: 2026-12-12

    cmd mdutil
    does | manage Spotlight indexing
    opt | -s | Show the indexing status | says: showing the status
    opt | -a | Apply to every volume | says: for every volume
    opt | -i <on|off> | Turn Spotlight indexing on or off | says: turning indexing {v}
    opt | -E | Erase the index and rebuild it | says: erasing and rebuilding the index
    opt | -d | Turn Spotlight searches off for the volume | says: turning searches off
    opt | -p | Publish the index of a network volume | says: publishing the index
    opt | -v | Print more detail | says: in more detail
    opt | -t | Find a file from its number
    opt | -V <volume> | Act on every index on this volume | kind: folder
    opt | -r <plugins> | Re-read files these importers handle | kind: text
    opt | -L <volume> | List what is in the index folder | kind: folder
    opt | -P <volume> | Print the index's settings for a volume | kind: folder
    opt | -X <volume> | Delete the index folder on a volume | kind: folder | risk: destructive
    variant macOS | macOS bundled mdutil | macOS runtime image executable /usr/bin/mdutil | revision: 25G342 | tested: macOS 26.7.3 | verified: 2026-12-12

    cmd softwareupdate
    does | check for and install macOS updates
    opt | -l, --list | List the updates that are available | says: listing what is available
    opt | -i, --install | Install the updates named, or those chosen by the flags below | says: installing them
    opt | -d, --download | Download updates without installing them | says: downloading without installing
    opt | -a, --all | Every update that applies to this Mac | says: for every update
    opt | -r, --recommended | Only the recommended updates | says: recommended ones only
    opt | -R, --restart | Restart afterwards if the install needs it | says: restarting if needed
    opt | --os-only | Only macOS updates | says: for macOS only
    opt | --safari-only | Only Safari updates | says: for Safari only
    opt | --list-full-installers | List the full macOS installers on offer | says: listing the full installers
    opt | --install-rosetta | Install Rosetta, for apps built for Intel | says: installing Rosetta
    opt | --agree-to-license | With --install-rosetta, accept the licence | says: accepting the licence
    opt | --background | Check for updates in the background now
    opt | --fetch-full-installer | Download the full macOS installer
    opt | --schedule | Show whether automatic checks are on
    variant macOS | macOS bundled softwareupdate | macOS runtime image executable /usr/sbin/softwareupdate | revision: 25G342 | tested: macOS 26.7.3 | verified: 2026-12-12

    cmd tmutil
    sub startbackup | Start a backup
    sub stopbackup | Stop the backup that is running
    sub enable | Turn automatic backups on
    sub disable | Turn automatic backups off
    sub listbackups | List the backups on the destination
    sub latestbackup | Print the path of the newest backup
    sub destinationinfo | Show the backup destinations
    sub localsnapshot | Make a local snapshot now
    sub listlocalsnapshots | List the local snapshots of a volume
    sub deletelocalsnapshots | Delete the local snapshot made on a given date
    sub thinlocalsnapshots | Free space by thinning local snapshots
    sub addexclusion | Leave a file or folder out of backups
    sub removeexclusion | Put an excluded file or folder back
    sub isexcluded | Say whether a file or folder is excluded
    sub restore | Restore a file or folder from a backup
    sub compare | Compare a backup with the current files
    sopt startbackup | -a, --auto | Behave like an automatic backup | says: as an automatic backup
    sopt startbackup | -b, --block | Wait until the backup finishes | says: waiting until it finishes
    sopt addexclusion, removeexclusion | -p | A fixed path, whatever is there (needs root) | says: by a fixed path
    sopt addexclusion, removeexclusion | -v | A whole volume, tracked by its UUID (needs root) | says: as a whole volume
    variant macOS | macOS bundled tmutil | macOS runtime image executable /usr/bin/tmutil | revision: 25G342 | tested: macOS 26.7.3 | verified: 2026-12-12

    cmd hdiutil
    sub attach | Mount a disk image
    sub detach | Unmount and eject a disk image
    sub create | Make a new disk image
    sub convert | Convert a disk image to another format
    sub resize | Change the size of a disk image
    sub verify | Check a disk image for errors
    sub info | Show the images that are attached
    sub imageinfo | Show information about a disk image
    sub eject | Eject a disk image or disk
    sub compact | Reclaim space from a sparse image
    sub checksum | Print the checksum of a disk image
    sub chpass | Change the password of an encrypted image
    sopt attach | -readonly | Mount it read-only
    sopt attach | -mountpoint <path> | Mount it here
    sopt attach | -nobrowse | Keep it out of Finder's sidebar
    sopt attach | -noverify | Skip checking the image first
    sopt detach | -force | Eject even if files are open
    sopt create | -size <size> | How big the image is
    sopt create | -srcfolder <path> | Fill it from this folder
    sopt create | -volname <name> | The volume name
    sopt create | -fs <filesystem> | The filesystem, such as APFS or HFS+
    sopt create | -format <format> | The image format, such as UDZO
    sopt create | -encryption | Encrypt the image
    sopt create | -ov | Overwrite a file that is already there
    sopt convert | -format <format> | The format to convert to
    sopt convert | -o <file> | Where to write the result
    opt | -quiet | Print nothing; only set the exit status
    opt | -debug | Print detailed debugging output
    opt | -plist | Print results as a property list
    opt | -puppetstrings | Print progress for another program to read
    opt | -srcimagekey <key=value> | Hint for reading the source image | kind: text
    opt | -tgtimagekey <key=value> | Setting for the image being made | kind: text
    opt | -stdinpass | Read the passphrase from standard input
    opt | -agentpass | Ask for the passphrase in a dialog
    opt | -recover <keychain> | Unlock using a recovery keychain | kind: file
    opt | -certificate <file> | Add a second certificate that can open it | kind: file
    opt | -pubkey <keys> | Public keys that can open the image | kind: text
    opt | -cacert <file> | Certificate authority to trust | kind: file
    opt | -insecurehttp | Do not check the server's certificate | risk: careful
    opt | -shadow <file> | Write changes to a separate shadow file | kind: file
    variant macOS | macOS bundled hdiutil | macOS runtime image executable /usr/bin/hdiutil | revision: 25G342 | tested: macOS 26.7.3 | verified: 2026-12-12

    cmd plutil
    does | work with a property list
    opt | -p | Print a property list in a readable form | says: printing it readably
    opt | -lint | Check a property list for errors | says: checking it for errors
    opt | -convert <format> | Convert to xml1, binary1, json, swift, objc or raw | says: converting to {v}
    opt | -extract <keypath> <format> | Print the value at a key path
    opt | -insert <keypath> | Add a value at a key path
    opt | -replace <keypath> | Replace the value at a key path
    opt | -remove <keypath> | Remove the value at a key path | says: removing {v}
    opt | -type <keypath> | Print the type of the value at a key path | says: printing the type at {v}
    opt | -create <format> | Create an empty property list
    opt | -o <file> | Write the result to this file | says: writing to {v}
    opt | -s | Print nothing when it succeeds | says: silently
    opt | -r | Add whitespace to JSON output to make it readable | says: with readable JSON
    opt | -help | Show help
    opt | -n | With -extract raw, leave off the final newline
    opt | -e <extension> | Give converted files this extension | kind: text
    variant macOS | macOS bundled plutil | macOS runtime image executable /usr/bin/plutil | revision: 25G342 | tested: macOS 26.7.3 | verified: 2026-12-12

    cmd xattr
    does | work with extended attributes
    opt | -l | Print the names and the values | says: listing names and values
    opt | -p <name> | Print one attribute | says: printing {v} | kind: text
    opt | -w <name> | Set an attribute to the value that follows | says: setting {v} | kind: text
    opt | -d <name> | Delete one attribute | says: deleting {v} | kind: text
    opt | -c | Clear every attribute | says: clearing every attribute
    opt | -r | Go into folders | says: going into folders
    opt | -s | Act on a symbolic link itself, not what it points to | says: on the link itself
    opt | -v | Always print the file name | says: always printing file names
    opt | -x | Read and print values as hexadecimal | says: in hexadecimal
    variant macOS | macOS bundled xattr | macOS runtime image executable /usr/bin/xattr | revision: 25G342 | tested: macOS 26.7.3 | verified: 2026-12-12

    cmd say
    does | speak text aloud
    opt | -v <voice>, --voice=<voice> | The voice to use (-v '?' lists them) | kind: text | says: in the voice {v}
    opt | -r <rate>, --rate=<rate> | The speed, in words per minute | kind: text | says: at {v} words a minute
    opt | -f <file>, --input-file=<file> | Speak the contents of a file | kind: file | says: reading from {v}
    opt | -o <file>, --output-file=<file> | Write the speech to an audio file | kind: file | says: saving to {v}
    opt | -a <device>, --audio-device=<device> | Play through this audio device | kind: text | says: through {v}
    opt | --file-format=<format> | The format of the file to write | kind: text
    opt | --progress | Show a progress meter
    opt | -i, --interactive | Print the text and highlight words as they are spoken | says: highlighting words as they are spoken
    opt | -n <service>, --network-send=<service> | Send the speech over the network | kind: text
    variant macOS | macOS bundled say | macOS runtime image executable /usr/bin/say | revision: 25G342 | tested: macOS 26.7.3 | verified: 2026-12-12

    cmd screencapture
    does | take a screenshot
    opt | -c | Send the picture to the clipboard | says: to the clipboard
    opt | -i | Pick an area or a window with the mouse | says: choosing with the mouse
    opt | -x | Do not play the shutter sound | says: without the shutter sound
    opt | -T <seconds> | Wait this long before taking it | kind: text | says: after {v} seconds
    opt | -t <format> | The image format, such as png or jpg | kind: text | says: as {v}
    opt | -w | Only allow choosing a window | says: choosing a window
    opt | -s | Only allow choosing an area | says: choosing an area
    opt | -R <x,y,w,h> | Capture this rectangle | kind: text | says: of the rectangle {v}
    opt | -l <windowid> | Capture the window with this id | kind: text | says: of window {v}
    opt | -m | Only capture the main display | says: of the main display only
    opt | -C | Include the pointer | says: with the pointer
    opt | -o | Leave the window's shadow out | says: without the window shadow
    opt | -P | Open the picture in Preview afterwards | says: opening it in Preview
    opt | -b | Capture the Touch Bar
    opt | -d | Show errors in a dialog
    opt | -D <display> | Capture this display | kind: number
    opt | -p | Use the saved capture settings
    opt | -M | Open the picture in a new email
    opt | -B <bundleid> | Open the picture in this app | kind: text
    opt | -S | In window mode, capture the screen instead
    opt | -J <style> | Start interactive capture in this style | kind: text
    opt | -W | Start by choosing a window
    opt | -a | Leave out attached windows
    opt | -r | Leave out the screen resolution metadata
    opt | -v | Record video of the screen
    opt | -V <seconds> | Record video for this many seconds | kind: number
    opt | -G <id> | Record audio from this device | kind: text
    opt | -g | Record audio from the default input
    opt | -k | Show clicks in the video
    opt | -U | Show the capture toolbar
    opt | -u | Show the editing interface afterwards
    variant macOS | macOS bundled screencapture | macOS runtime image executable /usr/sbin/screencapture | revision: 25G342 | tested: macOS 26.7.3 | verified: 2026-12-12

    cmd sips
    does | change or inspect an image
    opt | -g <key>, --getProperty <key> | Print a property such as pixelWidth or format | says: reading {v}
    opt | -s <key> <value>, --setProperty <key> <value> | Set a property | says: setting {v}
    opt | -z <height> <width>, --resampleHeightWidth <height> <width> | Resize to a height and width | says: resizing to {v}
    opt | -Z <size>, --resampleHeightWidthMax <size> | Fit within a size, keeping the proportions | says: fitting within {v}
    opt | -r <degrees>, --rotate <degrees> | Rotate clockwise | says: rotated {v} degrees
    opt | -f <direction>, --flip <direction> | Flip horizontally or vertically | says: flipped {v}
    opt | -c <height> <width>, --cropToHeightWidth <height> <width> | Crop to a height and width | says: cropped to {v}
    opt | -o <path>, --out <path> | Write the result here and leave the original alone | says: writing to {v}
    variant macOS | macOS bundled sips | macOS runtime image executable /usr/bin/sips | revision: 25G342 | tested: macOS 26.7.3 | verified: 2026-12-12

    cmd diskutil
    sub list | List the disks and their partitions
    sub info | Show details of a disk or volume
    sub mount | Mount a volume
    sub mountDisk | Mount every volume on a disk
    sub unmount | Unmount a volume
    sub unmountDisk | Unmount every volume on a disk
    sub eject | Eject a disk
    sub eraseDisk | Erase a whole disk and give it a new format
    sub eraseVolume | Erase a volume and give it a new format
    sub partitionDisk | Divide a disk into partitions
    sub rename | Rename a volume
    sub verifyVolume | Check a volume for errors
    sub repairVolume | Repair a volume
    sub verifyDisk | Check a disk's partition map
    sub repairDisk | Repair a disk's partition map
    sub apfs | Work with APFS containers and volumes
    sub listFilesystems | List the formats a disk can be given
    sopt list, info | -plist | Print as a property list | says: as a property list
    variant macOS | macOS bundled diskutil | macOS runtime image executable /usr/sbin/diskutil | revision: 25G342 | tested: macOS 26.7.3 | verified: 2026-12-12

    cmd caffeinate
    does | keep the Mac awake
    runs | 1
    opt | -d | Keep the display from sleeping | says: keeping the display on
    opt | -i | Keep the Mac from idle sleeping | says: preventing idle sleep
    opt | -m | Keep the disk from idle sleeping | says: keeping the disk awake
    opt | -s | Keep the Mac from sleeping while on the charger | says: while on the charger
    opt | -u | Say the user is active, which wakes the display | says: as if the user were active
    opt | -t <seconds> | Stop after this long | kind: number | says: for {v} seconds
    opt | -w <pid> | Stop when this process ends | kind: number | says: until process {v} ends
    variant macOS | macOS bundled caffeinate | macOS runtime image executable /usr/bin/caffeinate | revision: 25G342 | tested: macOS 26.7.3 | verified: 2026-12-12

    # --- build tools ---------------------------------------------------------
    cmd make
    does | build with a makefile
    opt | -j, --jobs | Run jobs in parallel (give a number, for example -j8) | says: in parallel
    opt | -n, --just-print, --dry-run | Print the commands without running them | says: only printing the commands
    opt | -k, --keep-going | Keep going after an error | says: continuing after errors
    opt | -s, --silent, --quiet | Do not echo the commands | says: quietly
    opt | -B, --always-make | Rebuild everything | says: rebuilding everything
    opt | -C <dir>, --directory=<dir> | Change to this folder first | kind: folder | says: in {v}
    opt | -f <file>, --file=<file> | Use this makefile | says: using {v}
    opt | -b, -m | Ignored; kept for compatibility
    opt | -d | Print debugging information
    opt | --debug=<flags> | Print the chosen kinds of debugging information
    opt | -e, --environment-overrides | Environment variables win over the makefile
    opt | -i, --ignore-errors | Carry on when a command fails | risk: careful
    opt | -I <dir>, --include-dir=<dir> | Look here for included makefiles | kind: folder
    opt | -l <load>, --load-average=<load> | Start no new jobs while the load is above this | kind: text
    opt | -L, --check-symlink-times | Use the newer time of a link or its target
    opt | -o <file>, --old-file=<file> | Never remake this file | kind: file
    opt | -p, --print-data-base | Print every rule and variable
    opt | -q, --question | Only report whether anything needs doing
    opt | -r, --no-builtin-rules | Do not use the built-in rules
    opt | -R, --no-builtin-variables | Do not define the built-in variables
    opt | -S, --no-keep-going, --stop | Stop at the first error (undoes -k)
    opt | -t, --touch | Mark targets up to date without building
    opt | -v, --version | Show the version
    opt | -w, --print-directory | Say which folder it is working in
    opt | --no-print-directory | Do not say which folder it is working in
    opt | -W <file>, --what-if=<file> | Act as if this file had just changed | kind: file
    opt | --warn-undefined-variables | Warn about variables that were never set
    variant macOS | macOS bundled make | macOS runtime image executable /usr/bin/make | revision: 25G342 | tested: macOS 26.7.3 | verified: 2026-12-12

    cmd swift
    opt | --version | Show the Swift version
    sub build | Build the package
    sub run | Build and run an executable
    sub test | Build and run the tests
    sub package | Manage the package: resolve, update, init
    sopt build, run, test | -c <configuration>, --configuration <configuration> | debug or release | says: in {v} mode
    sopt build, run, test | -v, --verbose | Show more detail | says: in more detail
    sopt build, run, test | --build-path <path> | Where to put the build output | says: putting the output in {v}
    sopt build | --show-bin-path | Print where the built products go | says: printing where the products go
    sopt build | --target <name> | Build only this target | says: only for {v}
    sopt build | --product <name> | Build only this product | says: only for {v}
    sopt build | --build-tests | Build the test targets too | says: including the tests
    sopt test | --filter <regex> | Run only the tests that match | says: only the tests matching {v}
    sopt test | --parallel | Run tests in parallel | says: in parallel
    variant macOS | macOS bundled swift | macOS runtime image executable /usr/bin/swift | revision: 25G342 | tested: macOS 26.7.3 | verified: 2026-12-12

    cmd cargo
    variant Linux | Debian cargo | Debian bookworm amd64 package metadata and executable file list | revision: sha256:2b12583c9ed71fae0707f7e568afbc232bace5a9e25e94b3800480aa7d295c39 | tested: 0.66.0+ds1-1 | verified: 2026-12-12
    sub build, b | Compile the current package
    sub check, c | Check for errors without building
    sub run, r | Build and run the program
    sub test, t | Run the tests
    sub bench | Run the benchmarks
    sub clippy | Lint with Clippy
    sub fmt | Format the code
    sub doc, d | Build the documentation
    sub new | Create a package in a new folder
    sub init | Create a package in this folder
    sub add | Add a dependency
    sub remove, rm | Remove a dependency
    sub update | Update the dependencies in Cargo.lock
    sub clean | Delete the target folder
    sub publish | Upload the package to crates.io
    sub install | Install a program from crates.io
    sub search | Search crates.io
    sub tree | Show the dependency tree
    sopt build, check, run, test, clippy, doc | -r, --release | Build with optimizations | says: optimized
    sopt build, check, run, test, clippy, doc | -p <spec>, --package <spec> | Only this package | says: for the package {v}
    sopt build, check, test, clippy, doc | --workspace | Every package in the workspace | says: for the whole workspace
    sopt build, check, run, test, clippy, doc | -F <features>, --features <features> | Features to enable | says: with the features {v}
    sopt build, check, run, test, clippy, doc | --all-features | Enable every feature | says: with every feature
    sopt build, check, run, test, clippy, doc | --no-default-features | Leave out the default features | says: without the default features
    sopt build, check, run, test, clippy, doc | -q, --quiet | Print less | says: quietly
    sopt build, check, run, test, clippy, doc | -v, --verbose | Print more | says: in more detail
    sopt build, check, run, test, clippy, doc | --offline | Do not use the network | says: without the network
    sopt build, check, run, test, clippy, doc | --locked | Require Cargo.lock to be up to date | says: requiring Cargo.lock to be current
    sopt run | --bin <name> | Run this binary | says: of {v}
    sopt run | --example <name> | Run this example | says: of {v}
    sopt test | --no-run | Compile the tests but do not run them | says: compiling only
    sopt test | --doc | Run only the documentation tests | says: for the documentation tests only
    sopt doc | --open | Open the documentation in a browser | says: then opening it in a browser
    sopt fmt | --check | Report differences instead of changing files | says: only reporting differences
    sopt add | --dev | Add as a dev dependency | says: as a dev dependency
    sopt add | --build | Add as a build dependency | says: as a build dependency
    sopt new, init | --lib | Make a library | says: as a library

    cmd npm
    variant macOS | npm CLI | /usr/local/bin/npm --version and launcher digest | revision: sha256:8e5f6f3429f8cdbe693cdc29904e9d5a7b127a494bd15c804bd54c7403bfcbe7 | tested: 11.20.0 | verified: 2026-12-12
    opt | -v, --version | Show the npm version
    opt | -h, --help | Show help
    sub install, i, add | Install packages
    sub ci | Clean install from the lockfile
    sub uninstall, remove, rm | Remove packages
    sub update, up | Update packages
    sub run, run-script | Run a script from package.json
    sub start | Run the start script
    sub test, t | Run the test script
    sub init | Create a package.json
    sub list, ls | List installed packages
    sub outdated | Show packages that have newer versions
    sub audit | Check dependencies for known vulnerabilities
    sub publish | Publish a package
    sub pack | Make a tarball of the package
    sub link, ln | Link a local package
    sub exec | Run a command from a package
    sub version | Bump the package version
    sub view, info | Show a package's details from the registry
    sub search | Search the registry
    sub cache | Manage the cache
    sub config | Manage npm configuration
    sopt install | -g, --global | Install globally | says: globally
    sopt install | -D, --save-dev | Save as a dev dependency | says: as a dev dependency
    sopt install | -E, --save-exact | Save the exact version | says: with the exact version
    sopt install | --no-save | Do not change package.json | says: without changing package.json
    sopt install | --legacy-peer-deps | Ignore peer dependency conflicts | says: ignoring peer dependency conflicts
    sopt uninstall | -g, --global | Remove a global package | says: globally
    sopt update | -g, --global | Update global packages | says: globally
    sopt list | -g, --global | List global packages | says: globally
    sopt list | --depth=<n> | Limit how deep to list | says: to depth {v}
    sopt outdated | -g, --global | Check global packages | says: globally
    sopt publish | --access <level> | public or restricted | says: as {v}
    sopt publish | --tag <tag> | Publish under this tag | says: under the tag {v}
    sopt publish | --dry-run | Show what would be published | says: as a dry run

    cmd brew
    variant macOS | Homebrew | /usr/local/bin/brew --version and Homebrew checkout | revision: b8443ca5951c6e793802490f83ebfab3c45aa338 | tested: 7.0.19 | verified: 2026-12-12
    sub install | Install a formula or cask
    sub uninstall, remove, rm | Remove a formula or cask
    sub update | Fetch the latest Homebrew and formulae
    sub upgrade | Upgrade installed formulae and casks
    sub list, ls | List installed formulae and casks
    sub search | Search for formulae and casks
    sub info | Show details about a formula or cask
    sub outdated | Show what has a newer version
    sub cleanup | Remove old versions and cache files
    sub doctor | Check for problems
    sub services | Manage background services
    sub tap | Add a third-party repository
    sub untap | Remove a tap
    sub link | Link a formula's files into place
    sub unlink | Unlink a formula's files
    sub pin | Hold a formula at its version
    sub unpin | Let a pinned formula upgrade again
    sub autoremove | Remove dependencies nothing uses
    sub deps | Show a formula's dependencies
    sub uses | Show what depends on a formula
    sub leaves | List formulae that nothing else needs
    sub bundle | Install from a Brewfile
    sub home | Open a formula's homepage
    sub fetch | Download a formula's files
    sub config | Show Homebrew's configuration
    sopt install | --cask | Treat the name as a cask | says: for casks
    sopt install | --formula | Treat the name as a formula | says: for formulae
    sopt install | -v, --verbose | Show more detail | says: in more detail
    sopt install | --HEAD | Install the development version | says: from the development version
    sopt install | -s, --build-from-source | Compile instead of using a bottle | says: compiled from source
    sopt uninstall | --cask | Treat the name as a cask | says: for casks
    sopt uninstall | --zap | Also remove all the files a cask left behind | says: removing every file it left behind
    sopt uninstall | -f, --force | Remove every installed version | says: removing every installed version
    sopt upgrade | --cask | Upgrade casks only | says: for casks
    sopt upgrade | --formula | Upgrade formulae only | says: for formulae
    sopt upgrade | --greedy | Also upgrade casks that update themselves | says: including casks that update themselves
    sopt list | --cask | Show only casks | says: for casks
    sopt list | --formula | Show only formulae | says: for formulae
    sopt list | --versions | Show the installed versions | says: with the installed versions
    sopt search | --cask | Search casks only | says: for casks
    sopt search | --formula | Search formulae only | says: for formulae
    sopt search | --desc | Search descriptions too | says: in descriptions too
    sopt info | --cask | Treat the name as a cask | says: for casks
    sopt info | --formula | Treat the name as a formula | says: for formulae
    sopt outdated | --cask | Check casks only | says: for casks
    sopt outdated | --formula | Check formulae only | says: for formulae
    sopt outdated | --greedy | Include casks that update themselves | says: including casks that update themselves
    sopt cleanup | -n, --dry-run | Show what would be removed | says: only showing what would be removed
    sopt cleanup | -s | Scrub the cache, including downloads of the latest versions | says: scrubbing the cache
    opt | --appdir=<folder> | Where casks put apps | kind: folder
    opt | --fontdir=<folder> | Where casks put fonts | kind: folder
    opt | --language=<codes> | Preferred languages for a cask | kind: text
    opt | --colorpickerdir=<folder> | Where casks put colour pickers | kind: folder
    opt | --prefpanedir=<folder> | Where casks put preference panes | kind: folder
    opt | --qlplugindir=<folder> | Where casks put Quick Look plugins | kind: folder
    opt | --mdimporterdir=<folder> | Where casks put Spotlight plugins | kind: folder
    opt | --dictionarydir=<folder> | Where casks put dictionaries | kind: folder
    opt | --servicedir=<folder> | Where casks put services | kind: folder
    opt | --input-methoddir=<folder> | Where casks put input methods | kind: folder
    opt | --internet-plugindir=<folder> | Where casks put internet plugins | kind: folder
    opt | --audio-unit-plugindir=<folder> | Where casks put Audio Unit plugins | kind: folder
    opt | --vst-plugindir=<folder> | Where casks put VST plugins | kind: folder
    opt | --vst3-plugindir=<folder> | Where casks put VST3 plugins | kind: folder
    opt | --screen-saverdir=<folder> | Where casks put screen savers | kind: folder
    opt | --appimagedir=<folder> | Where casks put AppImages | kind: folder
    opt | --keyboard-layoutdir=<folder> | Where casks put keyboard layouts | kind: folder
    opt | -d, --debug | Show debugging information
    opt | -q, --quiet | Print less
    opt | -h, --help | Show help

    cmd docker
    variant macOS | Docker CLI | Docker Desktop bundled CLI --version | revision: c48360f | tested: 29.10.1 | verified: 2026-12-12
    opt | -v, --version | Show the Docker version
    opt | --help | Show help
    sub build | Build an image from a Dockerfile
    sub run | Create and start a container
    sub exec | Run a command in a running container
    sub ps | List containers
    sub images | List images
    sub pull | Download an image
    sub push | Upload an image
    sub logs | Show a container's output
    sub start | Start stopped containers
    sub stop | Stop running containers
    sub restart | Restart containers
    sub rm | Remove containers
    sub rmi | Remove images
    sub cp | Copy files between a container and this Mac
    sub inspect | Show low-level details
    sub tag | Give an image another name
    sub login | Sign in to a registry
    sub logout | Sign out of a registry
    sub compose | Run multi-container applications
    sub network | Manage networks
    sub volume | Manage volumes
    sub system | Manage Docker itself (info, prune)
    sub container | Manage containers
    sub image | Manage images
    sopt run | -d, --detach | Run in the background | says: in the background
    sopt run | -i, --interactive | Keep standard input open | says: keeping input open
    sopt run | -t, --tty | Allocate a terminal | says: with a terminal
    sopt run | --rm | Remove the container when it exits | says: removing it on exit
    sopt run | -p <ports>, --publish <ports> | Publish a port (host:container) | says: publishing {v}
    sopt run | -v <mount>, --volume <mount> | Mount a volume or folder | says: mounting {v}
    sopt run | -e <name=value>, --env <name=value> | Set an environment variable | says: setting {v}
    sopt run | --name <name> | Name the container | says: named {v}
    sopt run | -w <dir>, --workdir <dir> | Working folder inside the container | says: in {v}
    sopt run | --network <network> | Connect to a network | says: on the network {v}
    sopt run | --platform <platform> | Platform, for example linux/amd64 | says: for the platform {v}
    sopt run | --entrypoint <command> | Replace the image's entrypoint | says: with the entrypoint {v}
    sopt exec | -i, --interactive | Keep standard input open | says: keeping input open
    sopt exec | -t, --tty | Allocate a terminal | says: with a terminal
    sopt exec | -e <name=value>, --env <name=value> | Set an environment variable | says: setting {v}
    sopt exec | -w <dir>, --workdir <dir> | Working folder inside the container | says: in {v}
    sopt exec | -u <user>, --user <user> | Run as this user | says: as the user {v}
    sopt ps | -a, --all | Include stopped containers | says: including hidden ones
    sopt ps | -q, --quiet | Show only container IDs | says: showing only IDs
    sopt images | -a, --all | Include intermediate images | says: including hidden ones
    sopt images | -q, --quiet | Show only image IDs | says: showing only IDs
    sopt build | -t <name:tag>, --tag <name:tag> | Name and tag the image | says: tagged {v}
    sopt build | -f <file>, --file <file> | The Dockerfile to use | says: using {v}
    sopt build | --no-cache | Do not use cached layers | says: without cached layers
    sopt build | --platform <platform> | Platform, for example linux/amd64 | says: for the platform {v}
    sopt build | --build-arg <name=value> | Set a build argument | says: with the build argument {v}
    sopt logs | -f, --follow | Keep showing new output | says: following new output
    sopt logs | --tail <n> | Show only the last n lines | says: showing the last {v} lines
    sopt logs | -t, --timestamps | Show timestamps | says: with timestamps
    sopt logs | --since <time> | Only output after a time or age, such as 10m | says: since {v}
    sopt logs | --until <time> | Only output before a time or age, such as 1h | says: until {v}
    sopt logs | --details | Show extra details given to the container | says: with extra details
    sopt rm | -f, --force | Remove even if running | says: even if running
    sopt rm | -v, --volumes | Also remove anonymous volumes | says: with its volumes
    sopt rmi | -f, --force | Force removal | says: forcibly
    # Tools whose Command Center page had no flag table. Written from the option lists in
    # the BSD manual pages and kept to flags that are certain; check them against Apple's
    # pages the way the rest of the table was before relying on them.
    cmd chmod
    arg | The new permissions
    arg | A file to change
    opt | -R | Change folders and everything in them
    opt | -v | Print each file as it is changed
    opt | -h | Change a link itself, not what it points to
    opt | -f | Do not report files it could not change
    opt | -H | With -R, follow links named on the command line
    opt | -L | With -R, follow every symbolic link
    opt | -P | With -R, follow no symbolic links (the default)
    opt | -a | Remove matching entries from the access control list
    opt | -E | Read access control entries from standard input
    opt | -C | Fail if any file's access control list is out of order
    opt | -i | Clear the inherited mark on access control entries
    opt | -I | Remove inherited access control entries
    opt | -N | Remove the whole access control list | risk: careful
    variant macOS | macOS bundled chmod | macOS runtime image executable /bin/chmod | revision: 25G342 | tested: macOS 26.7.3 | verified: 2026-12-12
    variant Linux | Debian coreutils chmod | Debian bookworm-slim /usr/bin/chmod and dpkg package inventory | revision: sha256:e67eeead736ff7bbe258ef088bff683635c561b1fcfefad0806c1df4ab49ce0e | tested: coreutils 9.1-1 | verified: 2026-12-12
    variant Linux | BusyBox chmod | BusyBox image applet inventory | revision: sha256:a7dbc319b1438115a207e11930dc4bb3e643dcb3ec0bdd694bb36cd8fad289ec | tested: 1.37.0 | verified: 2026-12-12
    cmd chown
    does | change the owner
    arg | The new owner | says: to {v}
    arg | A file to change | says: of {v}
    opt | -R | Change folders and everything in them | says: including everything inside folders
    opt | -v | Print each file as it is changed | says: printing each file
    opt | -h | Change a link itself, not what it points to | says: on links themselves
    opt | -H | With -R, follow links named on the command line
    opt | -L | With -R, follow every symbolic link
    opt | -P | With -R, follow no symbolic links (the default)
    opt | -f | Do not report failures
    opt | -n | Read owner and group as numbers, without looking up names
    opt | -x | Stay on the same volume
    variant macOS | macOS bundled chown | macOS runtime image executable /usr/sbin/chown | revision: 25G342 | tested: macOS 26.7.3 | verified: 2026-12-12
    variant Linux | Debian coreutils chown | Debian bookworm-slim /usr/bin/chown and dpkg package inventory | revision: sha256:e67eeead736ff7bbe258ef088bff683635c561b1fcfefad0806c1df4ab49ce0e | tested: coreutils 9.1-1 | verified: 2026-12-12
    variant Linux | BusyBox chown | BusyBox image applet inventory | revision: sha256:a7dbc319b1438115a207e11930dc4bb3e643dcb3ec0bdd694bb36cd8fad289ec | tested: 1.37.0 | verified: 2026-12-12
    cmd kill
    does | send a signal
    arg | A process ID | says: to process {v}
    opt | -s <signal> | Send this signal by name | kind: text | says: using the signal {v}
    opt | -l | List the signal names | says: listing the signal names
    opt | -9 | Stop at once (KILL); the program gets no chance to clean up | says: to stop it at once
    opt | -15 | Ask politely to stop (TERM), the default | says: asking it to stop
    opt | -1 | Hang up (HUP); many programs reload their settings | says: to hang up
    opt | -2 | Interrupt (INT), as Control-C does | says: to interrupt it
    opt | -3 | Quit (QUIT) and dump a core file | says: to quit with a core dump
    opt | -KILL | Stop at once; the program gets no chance to clean up | says: to stop it at once
    opt | -TERM | Ask politely to stop, the default | says: asking it to stop
    opt | -HUP | Hang up; many programs reload their settings | says: to hang up
    opt | -INT | Interrupt, as Control-C does | says: to interrupt it
    opt | -STOP | Pause the process | says: to pause it
    opt | -CONT | Resume a paused process | says: to resume it
    variant macOS | macOS bundled kill | macOS runtime image executable /bin/kill | revision: 25G342 | tested: macOS 26.7.3 | verified: 2026-12-12
    variant macOS | zsh builtin kill | /bin/zsh builtin table | revision: 25G342 | tested: zsh 5.9 | verified: 2026-12-12
    variant Linux | dash builtin kill | Debian bookworm-slim /bin/sh command lookup and dash package inventory | revision: sha256:e67eeead736ff7bbe258ef088bff683635c561b1fcfefad0806c1df4ab49ce0e | tested: dash 0.5.12-2 | verified: 2026-12-12
    variant Linux | BusyBox kill | BusyBox image applet inventory | revision: sha256:a7dbc319b1438115a207e11930dc4bb3e643dcb3ec0bdd694bb36cd8fad289ec | tested: 1.37.0 | verified: 2026-12-12
    cmd ps
    does | list processes
    opt | -A | Show every process | says: across the whole system
    opt | -a | Show processes from all users | says: including other users' processes
    opt | -x | Include processes with no terminal | says: including ones with no terminal
    opt | -u | Show user, CPU and memory columns | says: with user, CPU and memory
    opt | -e | Same as -A: show every process | says: across the whole system
    opt | -E | Show each process's environment as well | says: with their environment
    opt | -r | Sort by CPU use | says: sorted by CPU use
    opt | -m | Sort by memory use | says: sorted by memory use
    opt | -p <pid> | Only this process | kind: text | says: only process {v}
    opt | -o <columns> | Choose the columns to show | kind: text | says: showing the columns {v}
    opt | -w | Use a wider line | says: on wide lines
    opt | -C | Use raw CPU time, not decayed
    opt | -c | Show only the program name | says: showing only program names
    opt | -f | Full format | says: in full format
    opt | -h | Repeat the header on each page
    opt | -j | Job format
    opt | -l | Long format | says: in long format
    opt | -v | Virtual memory format
    opt | -M | Show threads | says: with threads
    opt | -L | List the columns -o can use
    opt | -S | Add finished children time to the parent
    opt | -T | Only processes on this terminal
    opt | -X | Skip processes with no terminal
    opt | -O <columns> | Add these columns to the default | kind: text
    opt | -G <group> | Only processes of this real group | kind: text
    opt | -U <user> | Only processes of this user | kind: text | says: for user {v}
    opt | -t <tty> | Only processes on this terminal | kind: text | says: on terminal {v}
    opt | -d | Every process except session leaders
    opt | -g <groups> | Processes in these process groups | kind: text
    variant macOS | macOS bundled ps | macOS runtime image executable /bin/ps | revision: 25G342 | tested: macOS 26.7.3 | verified: 2026-12-12
    variant Linux | BusyBox ps | BusyBox image applet inventory | revision: sha256:a7dbc319b1438115a207e11930dc4bb3e643dcb3ec0bdd694bb36cd8fad289ec | tested: 1.37.0 | verified: 2026-12-12
    cmd lsof
    does | list open files
    arg | A file to check | says: for {v}
    opt | -i <address> | Network connections, for example :8080 | kind: text | says: for connections matching {v}
    opt | -t | Print only process IDs | says: printing only process IDs
    opt | -p <pid> | Files opened by this process | kind: text | says: held by process {v}
    opt | -u <user> | Files opened by this user | kind: text | says: held by {v}
    opt | -P | Show port numbers, not names | says: with port numbers
    opt | -n | Do not look up host names | says: without looking up host names
    opt | -c <name> | Processes whose command starts with this | kind: text | says: for commands starting with {v}
    opt | -a | Require every condition, not any one of them
    opt | -b | Avoid calls that might hang
    opt | -C | Do not report path names from the kernel
    opt | -g <groups> | Filter by process group, and show it | kind: text
    opt | -h | Show help
    opt | -l | Show user numbers instead of names
    opt | -N | List files on network (NFS) volumes
    opt | -o | Show file offsets rather than sizes
    opt | -O | Skip the precautions against hanging
    opt | -R | Show each parent process number
    opt | -s <state> | Show sizes, or filter by protocol state | kind: text
    opt | -S <seconds> | Time limit for calls that might hang | kind: text
    opt | -T <what> | Choose which TCP details to show | kind: text
    opt | -U | List Unix domain sockets
    opt | -v | Show the version
    opt | -V | Say which searches found nothing
    opt | -x <what> | Let +d and +D cross links or volumes | kind: text
    opt | -X | Skip files held by the kernel's own handles
    variant macOS | macOS bundled lsof | macOS runtime image executable /usr/sbin/lsof | revision: 25G342 | tested: macOS 26.7.3 | verified: 2026-12-12
    variant Linux | BusyBox lsof | BusyBox image applet inventory | revision: sha256:a7dbc319b1438115a207e11930dc4bb3e643dcb3ec0bdd694bb36cd8fad289ec | tested: 1.37.0 | verified: 2026-12-12
    cmd mdfind
    does | search with Spotlight
    arg | What to search for | says: for {v}
    opt | -name <name> | Match file names only | kind: text | says: by file name {v}
    opt | -onlyin <folder> | Search only inside this folder | kind: folder | says: inside {v}
    opt | -count | Print how many matched, not the matches | says: counting the matches
    opt | -0 | Separate results with NUL (for xargs -0) | says: separated by NUL
    opt | -live | Keep running and show the count as it changes
    opt | -literal | Treat the query exactly as written
    opt | -interpret | Treat the query as if typed into Spotlight
    variant macOS | macOS bundled mdfind | macOS runtime image executable /usr/bin/mdfind | revision: 25G342 | tested: macOS 26.7.3 | verified: 2026-12-12
    cmd pbcopy
    arg | Unused: pbcopy reads what is piped in
    opt | -pboard <name> | Use this pasteboard instead of the general one
    opt | -Prefer <format> | When pasting, ask for txt, rtf or ps | kind: text
    opt | -help | Show help
    variant macOS | macOS bundled pbcopy | macOS runtime image executable /usr/bin/pbcopy | revision: 25G342 | tested: macOS 26.7.3 | verified: 2026-12-12
    cmd ping
    does | send test packets
    arg | The machine to contact | says: to {v}
    opt | -c <count> | Stop after this many replies | kind: number | says: stopping after {v} replies
    opt | -i <seconds> | Wait this long between packets | kind: text
    opt | -t <seconds> | Give up after this long | kind: number
    opt | -q | Print only the summary | says: printing only the summary
    opt | -n | Show addresses, not names | says: showing addresses, not names
    opt | -A | Beep when a reply does not arrive
    opt | -a | Beep for every reply
    opt | -b <interface> | Send through this interface | kind: text
    opt | -C | Do not use the cellular interface
    opt | -D | Set the do-not-fragment bit
    opt | -d | Turn socket debugging on
    opt | -f | Flood: send as fast as replies arrive (needs sudo) | risk: careful
    opt | -G <bytes> | Largest size in a size sweep | kind: number
    opt | -g <bytes> | Starting size in a size sweep | kind: number
    opt | -h <bytes> | Size step in a size sweep | kind: number
    opt | -I <interface> | Send multicast through this address | kind: text
    opt | -k <class> | Send with this traffic class | kind: text
    opt | -K <type> | Send with this network service type | kind: text
    opt | -L | Do not loop multicast packets back
    opt | -l <count> | Send this many at once before pacing | kind: number
    opt | -m <ttl> | Set the time-to-live | kind: number
    opt | -o | Stop after the first reply
    opt | -P <policy> | Use this IPsec policy | kind: text
    opt | -p <pattern> | Fill packets with this hex pattern | kind: text
    opt | -Q | Do not show error messages from the network
    opt | -R | Record the route the packet takes
    opt | -r | Skip the routing table
    opt | -S <address> | Send from this address | kind: text
    opt | -s <bytes> | Send this many data bytes | kind: number
    opt | -T <ttl> | Set the time-to-live for multicast | kind: number
    opt | -v | Show other ICMP packets too
    opt | -W <ms> | Wait this long for each reply | kind: number
    opt | -z <tos> | Set the type of service | kind: text
    opt | --apple-connect | Connect the socket to the destination
    opt | --apple-time | Print when each reply arrived
    opt | --apple-print-id | Print the ICMP echo ID
    opt | --apple-print-req | Print each request as it is sent
    variant macOS | macOS bundled ping | macOS runtime image executable /sbin/ping | revision: 25G342 | tested: macOS 26.7.3 | verified: 2026-12-12
    variant Linux | BusyBox ping | BusyBox image applet inventory | revision: sha256:a7dbc319b1438115a207e11930dc4bb3e643dcb3ec0bdd694bb36cd8fad289ec | tested: 1.37.0 | verified: 2026-12-12
    cmd rsync
    does | copy files with rsync
    opt | -a, --archive | Keep permissions, dates and links; copy folders | says: keeping permissions, dates and links
    opt | -r, --recursive | Copy folders and everything in them | says: including folders
    opt | -d, --dirs | Copy folders themselves, without going into them | says: copying folders without their contents
    opt | -v, --verbose | Show each file as it is copied | says: listing each file
    opt | -z, --compress | Compress data on the way | says: compressing on the way
    opt | -n, --dry-run | Show what would be copied | says: only showing what would be copied
    opt | -h, --human-readable | Show sizes people can read | says: with readable sizes
    opt | -P | Show progress and keep partly copied files | says: showing progress and keeping partial files
    opt | --progress | Show progress for each file | says: showing progress
    opt | --delete | Delete files at the destination that are not in the source | requires: -a, -r, -d | says: deleting files at the destination that are not in the source
    opt | --exclude=<pattern> | Leave out files that match
    opt | -e <command> | Use this remote shell, for example ssh | says: over {v}
    opt | -4, --ipv4 | Connect using IPv4
    opt | -6, --ipv6 | Connect using IPv6
    opt | -8, --8-bit-output | Print unusual characters as they are
    opt | --address=<address> | Connect from this local address | kind: text
    opt | --append | Add to the end of files that are shorter at the destination
    opt | -b, --backup | Keep a copy of anything replaced
    opt | --backup-dir=<folder> | Put replaced files in this folder | kind: folder
    opt | -B <bytes>, --block-size=<bytes> | Compare files in blocks of this size | kind: number
    opt | --blocking-io | Ignored; kept for compatibility
    opt | --bwlimit=<kbps> | Limit the speed, in kilobytes a second | kind: text
    opt | --cache | Use the system's disk cache
    opt | --no-cache | Bypass the system's disk cache
    opt | -c, --checksum | Compare file contents, not just size and date
    opt | --checksum-seed=<number> | Seed for the checksums | kind: number
    opt | --chmod=<mode> | Set permissions on the copied files | kind: text
    opt | --compare-dest=<folder> | Skip files already identical in this folder | kind: folder
    opt | --compress-level=<level> | How hard to compress with -z | kind: number
    opt | --contimeout=<seconds> | Give up connecting after this long | kind: number
    opt | --copy-dest=<folder> | Copy unchanged files from this folder | kind: folder
    opt | -L, --copy-links | Copy what links point to, not the links
    opt | --copy-unsafe-links | Follow only links that point outside the copy
    opt | -k, --copy-dirlinks | Follow links that point to folders
    opt | -C, --cvs-exclude | Skip version control and build files
    opt | -D | Also copy device and special files
    opt | --delay-updates | Put all updated files in place at the end
    opt | --delete-before | Delete extra files before copying | risk: destructive
    opt | --delete-during | Delete extra files while copying | risk: destructive
    opt | --delete-delay | Find extra files while copying, delete after | risk: destructive
    opt | --delete-after | Delete extra files after copying | risk: destructive
    opt | --delete-excluded | Also delete excluded files at the destination | risk: destructive
    opt | --exclude-from=<file> | Read patterns to skip from this file | kind: file
    opt | -E, --extended-attributes | Copy extended attributes and resource forks
    opt | --executability | Keep files executable
    opt | -0, --from0 | Names in list files are separated by NUL
    opt | --files-from=<file> | Copy only the files listed here | kind: file
    opt | --force | Replace folders even if they are not empty | risk: destructive
    opt | --ignore-errors | Delete even if there were read errors | risk: careful
    opt | -y, --fuzzy | Look for similar files to speed up the copy
    opt | --ignore-existing | Skip files that already exist at the destination
    opt | --existing | Only update files that already exist
    opt | -I, --ignore-times | Copy even if size and date match
    opt | --include=<pattern> | Do not skip files matching this | kind: glob
    opt | --include-from=<file> | Read patterns to keep from this file | kind: file
    opt | --devices | Also copy device files
    opt | -F | Obey .rsync-filter files in each folder
    opt | -f <rule>, --filter=<rule> | Add a rule for what to copy or skip | kind: text
    opt | -g, --group | Keep the group
    opt | -H, --hard-links | Keep hard links as hard links
    opt | --help | Show help
    opt | -l, --links | Copy symbolic links as links
    opt | --inplace | Write straight into files, without a temporary copy
    opt | --keep-dirlinks | Treat a link to a folder at the destination as a folder
    opt | --link-dest=<folder> | Hard link unchanged files from this folder | kind: folder
    opt | --list-only | List files instead of copying them
    opt | --log-file=<file> | Write a log to this file | kind: file
    opt | --log-file-format=<format> | How each line of the log looks | kind: text
    opt | --max-delete=<count> | Delete no more than this many files | kind: number
    opt | --max-size=<size> | Skip files bigger than this | kind: text
    opt | --min-size=<size> | Skip files smaller than this | kind: text
    opt | --modify-window=<seconds> | Treat times this close as equal | kind: number
    opt | --no-motd | Hide the server's welcome message
    opt | --numeric-ids | Keep user and group numbers, not names
    opt | -O, --omit-dir-times | Do not set folder dates
    opt | -o, --owner | Keep the owner (needs sudo)
    opt | -p, --perms | Keep permissions
    opt | --partial | Keep half-copied files if interrupted
    opt | --partial-dir=<folder> | Keep half-copied files in this folder | kind: folder
    opt | --password-file=<file> | Read the server password from this file | kind: file
    opt | --port=<port> | Connect to this port | kind: number
    opt | -m, --prune-empty-dirs | Do not create empty folders
    opt | -q, --quiet | Print only errors
    opt | --protocol=<version> | Use an older protocol version | kind: number
    opt | --read-batch=<file> | Apply changes saved in a batch file | kind: file
    opt | --remove-source-files | Delete originals after copying them | risk: destructive
    opt | -R, --relative | Recreate the full path at the destination
    opt | --no-implied-dirs | With -R, do not copy the parent folders' settings
    opt | --rsync-path=<program> | Program to run on the other machine | kind: text
    opt | --size-only | Copy only when sizes differ
    opt | --safe-links | Skip links that point outside the copy
    opt | --sockopts=<options> | Set network socket options | kind: text
    opt | -S, --sparse | Keep holes in sparse files
    opt | --specials | Also copy named pipes and sockets
    opt | --stats | Print totals at the end
    opt | --suffix=<suffix> | Ending added to backup files | kind: text
    opt | --super | Try things that need administrator rights
    opt | -T <folder>, --temp-dir=<folder> | Build temporary files in this folder | kind: folder
    opt | --timeout=<seconds> | Give up if nothing moves for this long | kind: number
    opt | -t, --times | Keep modification dates
    opt | -u, --update | Skip files that are newer at the destination
    opt | -x, --one-file-system | Do not cross into other volumes
    opt | -V, --version | Show the version
    opt | -W, --whole-file | Send whole files, not just the changes
    opt | --only-write-batch=<file> | Save the changes to a file without applying them | kind: file
    opt | --write-batch=<file> | Apply the changes and also save them to a file | kind: file
    opt | --config=<file> | Server settings file | kind: file
    opt | --no-detach | Keep the server in the foreground
    variant macOS | macOS bundled rsync | macOS runtime image executable /usr/bin/rsync | revision: 25G342 | tested: macOS 26.7.3 | verified: 2026-12-12
    cmd tmux
    variant Linux | Debian tmux | Debian bookworm amd64 package metadata and executable file list | revision: sha256:6bd1558face5e145d66d72c9557cbc7ff5ad66701e94dcd568e6daf081269018 | tested: 3.3a-3 | verified: 2026-12-12
    sub new, new-session | Start a new session
    sub attach, attach-session, a | Reattach to a session
    sub ls, list-sessions | List sessions
    sub kill-session | End a session
    sub kill-server | End every session and the server
    sub split-window | Split the pane
    sopt new | -s <name> | Name the session | says: named {v}
    sopt new | -d | Start it detached, without attaching | says: detached
    sopt attach | -t <name> | Session to attach to | says: to {v}
    sopt attach | -d | Detach other clients first | says: detaching other clients
    sopt kill-session | -t <name> | Session to end | says: named {v}
    sopt split-window | -h | Split side by side | says: side by side
    sopt split-window | -v | Split top and bottom | says: top and bottom
    cmd xargs
    does | run a command on each input
    runs | 1
    arg | The command to run on each input | says: using {v}
    arg | An argument for that command | says: with {v}
    opt | -n <count>, --max-args=<count> | Use at most this many arguments per command | kind: number | says: with at most {v} arguments at a time
    opt | -I <name> | Replace this name in the command with each input line | kind: text | says: putting each input line where {v} is
    opt | -0, --null | Input items are separated by NUL, not whitespace | says: with inputs separated by NUL
    opt | -P <jobs>, --max-procs=<jobs> | Run this many commands at once | kind: number | says: {v} at a time
    opt | -p, --interactive | Ask before running each command | says: asking before each one
    opt | -t, --verbose | Print each command before running it | says: printing each command first
    opt | -L <lines> | Run the command once for this many input lines | kind: number | says: once for every {v} lines
    opt | -J <name> | Put the inputs where this name is, not at the end | kind: text | says: putting the inputs where {v} is
    opt | -E <word> | Stop reading input at this word | kind: text | says: stopping at the word {v}
    opt | -R <count> | With -I, replace in at most this many arguments | kind: signed-number | requires: -I
    opt | -S <bytes> | With -I, let a replaced argument grow to this size | kind: number | requires: -I
    opt | -s <bytes>, --max-chars=<bytes> | Keep each command line within this many bytes | kind: number
    opt | -x, --exit | With -n, stop if a command line would be too long | requires: -n
    opt | -o | Give the command the terminal as its input | says: with the terminal as its input
    opt | -r, --no-run-if-empty | Accepted and ignored: empty input runs nothing anyway
    variant macOS | macOS bundled xargs | macOS runtime image executable /usr/bin/xargs | revision: 25G342 | tested: macOS 26.7.3 | verified: 2026-12-12
    variant Linux | Debian findutils xargs | Debian bookworm-slim /usr/bin/xargs and dpkg package inventory | revision: sha256:e67eeead736ff7bbe258ef088bff683635c561b1fcfefad0806c1df4ab49ce0e | tested: findutils 4.9.0-4 | verified: 2026-12-12
    variant Linux | BusyBox xargs | BusyBox image applet inventory | revision: sha256:a7dbc319b1438115a207e11930dc4bb3e643dcb3ec0bdd694bb36cd8fad289ec | tested: 1.37.0 | verified: 2026-12-12
    cmd zip
    does | make a zip archive
    arg | The archive to make | says: called {v}
    arg | What to put in it | says: holding {v}
    opt | -r | Include folders and everything in them | says: including folders and what is in them
    opt | -e | Encrypt with a password | says: encrypted with a password
    opt | -q | Run quietly | says: quietly
    opt | -j | Store file names without their folders | says: without folder names
    opt | -x <pattern> | Leave out files that match | kind: glob | says: leaving out {v}
    opt | -9 | Compress as much as possible | says: compressed as much as possible
    opt | -b <path>, --temp-path <path> | Keep the temporary archive in this folder | kind: folder
    opt | -A, --adjust-sfx | Repair a self-extracting archive
    opt | -c, --entry-comments | Add a comment to each file
    opt | -d, --delete | Remove files from the archive | risk: careful
    opt | -db, --display-bytes | Show bytes done and left
    opt | -dc, --display-counts | Show files done and left
    opt | -dd, --display-dots | Show dots while working
    opt | -df, --datafork | Store only the data part of each file
    opt | -dg, --display-globaldots | Show progress dots for the whole archive
    opt | --dot-size <size> | How much data each progress dot stands for | kind: text
    opt | -du, --display-usize | Show each file's uncompressed size
    opt | -dv, --display-volume | Show which disk part is being read
    opt | -D, --no-dir-entries | Do not store entries for folders themselves
    opt | -DF, --difference-archive | Make an archive of only new and changed files
    opt | -f, --freshen | Update only files already in the archive
    opt | -F, --fix | Try to repair a damaged archive
    opt | -FF, --fixfix | Try harder to repair a damaged archive
    opt | --fifo | Read named pipes instead of skipping them
    opt | -FS, --filesync | Make the archive match the files, removing others | risk: careful
    opt | -g, --grow | Add to the end of an existing archive
    opt | -h, --help | Show help
    opt | -h2, --more-help | Show the long help
    opt | -i, --include <pattern> | Include only files matching this | kind: glob
    opt | -jj, --absolute-path | Store the full path, including the volume
    opt | -J, --junk-sfx | Remove the self-extracting part
    opt | -k, --DOS-names | Convert names to short DOS style
    opt | -l, --to-crlf | Convert line endings to Windows style
    opt | -la, --log-append | Add to the log file instead of replacing it
    opt | --logfile-path <file> | Write a log to this file | kind: file
    opt | -li, --log-info | Put file names in the log too
    opt | -ll, --from-crlf | Convert Windows line endings to Unix
    opt | -L, --license | Show the licence
    opt | -m, --move | Move files into the archive, deleting originals | risk: destructive
    opt | -MM, --must-match | Fail if a name matches nothing
    opt | -n <list>, --suffixes <list> | Do not compress files with these endings | kind: text
    opt | -nw, --no-wild | Treat wildcards in names literally
    opt | -o, --latest-time | Date the archive like its newest file
    opt | -O <file>, --output-file <file>, --out <file> | Write the result to a new archive | kind: file
    opt | -p, --paths | Keep folder paths (the default)
    opt | -P <password>, --password <password> | Encrypt with this password (others can see it) | kind: text | risk: careful
    opt | -R, --recurse-patterns | Search folders below here for matching names
    opt | -s, --split-size <size> | Split into pieces of this size | kind: text
    opt | -sb, --split-bell | Beep when pausing between pieces
    opt | -sc, --show-command | Show the command as zip reads it, then stop
    opt | -sf, --show-files | List what would be done, then stop
    opt | -so, --show-options | List every option zip supports
    opt | -sp, --split-pause | Pause between pieces to change disks
    opt | -su, --show-unicode | Like -sf, also showing Unicode names
    opt | -sU, --show-just-unicode | Like -sf, showing only Unicode names
    opt | -sv, --split-verbose | Describe the splitting
    opt | -t, --from-date <date> | Skip files changed before this date | kind: text
    opt | -tt, --before-date <date> | Skip files changed on or after this date | kind: text
    opt | -T, --test | Test the archive after making it
    opt | --unzip-command <command> | Use this command for the test | kind: text
    opt | -u, --update | Add new files and replace older ones
    opt | -U, --copy-entries | Copy files from one archive to another
    opt | --unicode <how> | How to treat Unicode file names | kind: text
    opt | -v, --verbose | Say more about what is happening
    opt | -ws, --wild-stop-dirs | Do not let wildcards cross folder boundaries
    opt | -X, --no-extra | Leave out extra file attributes
    opt | -y, --symlinks | Store links as links, not the files they point to
    opt | -z, --archive-comment | Ask for a comment on the whole archive
    opt | -Z, --compression-method <method> | Compress with deflate, store or bzip2 | kind: text
    opt | -@, --names-stdin | Read the file names from standard input
    variant macOS | macOS bundled zip | macOS runtime image executable /usr/bin/zip | revision: 25G342 | tested: macOS 26.7.3 | verified: 2026-12-12
    cmd awk
    arg | The awk program, run on every line | unless: -f
    arg | A file to read
    opt | -F <separator> | Split each line on this separator | kind: text
    opt | -f <file> | Read the program from a file | kind: file
    opt | -v <name=value> | Set a variable before the program runs | kind: text
    opt | --version | Show the version
    variant macOS | macOS bundled awk | macOS runtime image executable /usr/bin/awk | revision: 25G342 | tested: macOS 26.7.3 | verified: 2026-12-12
    variant Linux | Debian mawk awk | Debian bookworm-slim /usr/bin/awk and dpkg package inventory | revision: sha256:e67eeead736ff7bbe258ef088bff683635c561b1fcfefad0806c1df4ab49ce0e | tested: mawk 1.3.4.20200120-3.1 | verified: 2026-12-12
    variant Linux | BusyBox awk | BusyBox image applet inventory | revision: sha256:a7dbc319b1438115a207e11930dc4bb3e643dcb3ec0bdd694bb36cd8fad289ec | tested: 1.37.0 | verified: 2026-12-12
    cmd tr
    variant macOS | BSD tr | /usr/bin/tr command fixtures | revision: 25G342 | tested: macOS 26.7.3 | verified: 2026-12-12
    stream stdin | text | Text supplied through stdin in the fixture
    stream stdout | text | Translates text read from stdin
    variant Linux | GNU tr | Debian bookworm-slim tr command fixtures | revision: sha256:e67eeead736ff7bbe258ef088bff683635c561b1fcfefad0806c1df4ab49ce0e | tested: coreutils 9.1 | verified: 2026-12-12
    stream stdin | text | Text supplied through stdin in the fixture
    stream stdout | text | Translates text read from stdin
    variant Linux | BusyBox tr | BusyBox tr applet command fixtures | revision: sha256:a7dbc319b1438115a207e11930dc4bb3e643dcb3ec0bdd694bb36cd8fad289ec | tested: 1.37.0 | verified: 2026-12-12
    stream stdin | text | Text supplied through stdin in the fixture
    stream stdout | text | Translates text read from stdin
    does | change characters
    arg | The characters to change or delete | says: from {v}
    arg | What to change them into | says: to {v}
    opt | -C | Use every character except the ones listed | says: using every other character
    opt | -c | Use every value except the ones listed | says: using every other character
    opt | -d | Delete the listed characters | says: deleting them
    opt | -s | Squeeze repeats of the last list into one | says: squeezing repeats into one
    opt | -u | Do not buffer the output | says: without buffering

    cmd which
    does | find where a command lives
    arg | A command to look for | says: for {v}
    opt | -a | List every match, not just the first | says: listing every match
    opt | -s | Print nothing; the exit code says if all were found | says: printing nothing, only the exit status
    variant macOS | macOS bundled which | macOS runtime image executable /usr/bin/which | revision: 25G342 | tested: macOS 26.7.3 | verified: 2026-12-12
    variant macOS | zsh builtin which | /bin/zsh builtin table | revision: 25G342 | tested: zsh 5.9 | verified: 2026-12-12
    variant Linux | Debian debianutils which | Debian bookworm-slim /usr/bin/which and dpkg package inventory | revision: sha256:e67eeead736ff7bbe258ef088bff683635c561b1fcfefad0806c1df4ab49ce0e | tested: debianutils 5.7-0.5~deb12u1 | verified: 2026-12-12
    variant Linux | BusyBox which | BusyBox image applet inventory | revision: sha256:a7dbc319b1438115a207e11930dc4bb3e643dcb3ec0bdd694bb36cd8fad289ec | tested: 1.37.0 | verified: 2026-12-12

    cmd touch
    does | create or update the times of a file
    arg | A file to create or update | says: named {v}
    opt | -A <adjust> | Shift the times by this much: [-][[hh]mm]SS | kind: text
    opt | -a | Change the access time only | says: changing only the access time
    opt | -c | Do not create a file that is missing | says: without creating it if missing
    opt | -d <date> | Use this date: YYYY-MM-DDThh:mm:SS[.frac][Z] | kind: text | says: using the date {v}
    opt | -h | Change a symbolic link itself, not its target | says: changing a link itself
    opt | -m | Change the modification time only | says: changing only the modification time
    opt | -r <file> | Use the times of this file | kind: file | says: using the times of {v}
    opt | -t <time> | Use this time: [[CC]YY]MMDDhhmm[.SS] | kind: text | says: using the time {v}
    variant macOS | macOS bundled touch | macOS runtime image executable /usr/bin/touch | revision: 25G342 | tested: macOS 26.7.3 | verified: 2026-12-12
    variant Linux | Debian coreutils touch | Debian bookworm-slim /usr/bin/touch and dpkg package inventory | revision: sha256:e67eeead736ff7bbe258ef088bff683635c561b1fcfefad0806c1df4ab49ce0e | tested: coreutils 9.1-1 | verified: 2026-12-12
    variant Linux | BusyBox touch | BusyBox image applet inventory | revision: sha256:a7dbc319b1438115a207e11930dc4bb3e643dcb3ec0bdd694bb36cd8fad289ec | tested: 1.37.0 | verified: 2026-12-12

    cmd basename
    variant macOS | BSD basename | /usr/bin/basename command fixtures | revision: 25G342 | tested: macOS 26.7.3 | verified: 2026-12-12
    stream stdout | text | Prints the final component of a text path operand
    variant Linux | GNU basename | Debian bookworm-slim basename command fixtures | revision: sha256:e67eeead736ff7bbe258ef088bff683635c561b1fcfefad0806c1df4ab49ce0e | tested: coreutils 9.1 | verified: 2026-12-12
    stream stdout | text | Prints the final component of a text path operand
    variant Linux | BusyBox basename | BusyBox basename applet command fixtures | revision: sha256:a7dbc319b1438115a207e11930dc4bb3e643dcb3ec0bdd694bb36cd8fad289ec | tested: 1.37.0 | verified: 2026-12-12
    stream stdout | text | Prints the final component of a text path operand
    does | get the file name from a path
    arg | A path to take the name from | says: of {v}
    arg | A suffix to remove, or with -a more paths | says: without the suffix {v}
    opt | -a | Treat every argument as a path | says: for every path
    opt | -s <suffix> | Remove this suffix from each name | kind: text | says: without the suffix {v}

    cmd dirname
    variant macOS | BSD dirname | /usr/bin/dirname command fixtures | revision: 25G342 | tested: macOS 26.7.3 | verified: 2026-12-12
    stream stdout | text | Prints the directory component of a text path operand
    variant Linux | GNU dirname | Debian bookworm-slim dirname command fixtures | revision: sha256:e67eeead736ff7bbe258ef088bff683635c561b1fcfefad0806c1df4ab49ce0e | tested: coreutils 9.1 | verified: 2026-12-12
    stream stdout | text | Prints the directory component of a text path operand
    variant Linux | BusyBox dirname | BusyBox dirname applet command fixtures | revision: sha256:a7dbc319b1438115a207e11930dc4bb3e643dcb3ec0bdd694bb36cd8fad289ec | tested: 1.37.0 | verified: 2026-12-12
    stream stdout | text | Prints the directory component of a text path operand
    does | get the folder from a path
    arg | A path to take the folder from | says: of {v}

    cmd dscacheutil
    arg | The value after -a, or the category after -entries
    opt | -h | List the options
    opt | -q <category> | Look something up | kind: choice host=host user=user group=group mount=mount protocol=protocol rpc=rpc service=service
    opt | -a <key> | A key to look up with -q; the value follows it | kind: text | requires: -q
    opt | -cachedump | Show an overview of the cache
    opt | -buckets | With -cachedump, show hash bucket use | requires: -cachedump
    opt | -entries | With -cachedump, show every entry | requires: -cachedump
    opt | -configuration | Show the search policy and cache settings
    opt | -flushcache | Flush the whole cache | risk: careful
    opt | -statistics | Show cache statistics
    variant macOS | macOS bundled dscacheutil | macOS runtime image executable /usr/bin/dscacheutil | revision: 25G342 | tested: macOS 26.7.3 | verified: 2026-12-12

    cmd log
    arg | A command to ask help for, or a message to emit
    sub help | Show help for log or for one command
    sub collect | Collect the logs into a .logarchive
    sub config | Show or change how the logging system works | risk: careful
    sub emit | Write a message to the system log
    sub erase | Delete log data | risk: destructive
    sub show | Show the stored log messages
    sub stats | Show a breakdown of the events in the log
    sub stream | Watch log messages as they arrive
    sub diagnose | Print diagnostics for a log archive
    sub repack | Copy the matching events into a new archive
    sopt collect | --output <path> | Where to save the archive | kind: file
    sopt collect | --start <date> | Collect from this date and time on | kind: text
    sopt collect | --last <time> | Collect this far back: 2m, 3h or 1d | kind: text
    sopt collect | --size <size> | Collect about this much: 100k or 20m | kind: text
    sopt collect | --device | Collect from the first paired device
    sopt collect | --device-name <name> | Collect from the paired device with this name | kind: text
    sopt collect | --device-udid <udid> | Collect from the paired device with this UDID | kind: text
    sopt collect | --directory <folder> | Read this log store, not the local one | kind: folder
    sopt config | --reset | Put the settings back to their defaults | risk: careful
    sopt config | --status | Show the current settings
    sopt config | --mode <mode> | Set a mode, for example level:debug | kind: text
    sopt config | --subsystem <name> | Act on one subsystem | kind: text
    sopt config | --category <name> | Act on one category of the subsystem | kind: text | requires: --subsystem
    sopt config | --process <pid> | Act on one process | kind: number
    sopt emit | --type <type> | The kind of message to write | kind: choice debug=debug info=info default=default error=error fault=fault signpost-event=signpost-event signpost-begin=signpost-begin signpost-end=signpost-end
    sopt emit | --subsystem <name> | The subsystem to log under | kind: text
    sopt emit | --category <name> | The category within the subsystem | kind: text | requires: --subsystem
    sopt emit | --signpost-id <id> | Match a signpost begin with its end | kind: number
    sopt emit | --public | Write the message as public, not private | risk: careful
    sopt erase | --all | Also delete time-to-live data, faults and errors | risk: destructive
    sopt erase | --ttl | Delete only the time-to-live data | risk: destructive
    sopt show | --archive <archive> | Read this .logarchive | kind: file
    sopt show | --file <file> | Read this .tracev3 file | kind: file
    sopt show, stats | --pager, --no-pager | Page the output through less, or do not
    sopt show, stats, stream, repack | --predicate <filter> | Keep only events that match this filter | kind: text
    sopt show, stream | --process <process> | Keep only this process, by pid or name | kind: text
    sopt show, stream | --source | Include symbol names and source lines
    sopt show | --style <style> | How to print each event | kind: choice default=default compact=compact json=json ndjson=ndjson syslog=syslog
    sopt show, stream | --color <when> | When to colour the output | kind: choice auto=auto always=always none=none
    sopt show | --directory <folder> | Read this log store, not the local one | kind: folder
    sopt show, stats | --start <date> | Start from this date and time | kind: text
    sopt show, stats | --end <date> | Stop at this date and time | kind: text
    sopt show, stats | --last <time> | Only this far back: 2m, 3h, 1d or boot | kind: text
    sopt show | --timezone <zone> | Show times in local time or this time zone | kind: text
    sopt show | --info, --no-info | Show info messages, or hide them
    sopt show | --debug, --no-debug | Show debug messages, or hide them
    sopt show | --signpost, --no-signpost | Show signposts, or hide them
    sopt show | --loss, --no-loss | Show loss events, or hide them
    sopt stats, diagnose, repack | --archive <archive> | Use this .logarchive | kind: file
    sopt stats | --sort <by> | Sort the tables by events or bytes | kind: choice events=events bytes=bytes
    sopt stats | --count <count> | Show this many lines of each table, or all | kind: text
    sopt stats | --style <style> | How to print the statistics | kind: choice human=human json=json
    sopt stats | --overview | Show statistics for the whole archive
    sopt stats | --per-book | Show statistics for each book of the archive
    sopt stats | --per-file | Show statistics for each file of the archive
    sopt stats | --sender <sender> | Show statistics for one sender image | kind: text
    sopt stats, diagnose | --process <process> | Limit to one originating process | kind: text
    sopt stream | --level <level> | Show messages at this level and below | kind: choice default=default info=info debug=debug
    sopt stream | --style <style> | How to print each event | kind: choice default=default compact=compact json=json syslog=syslog
    sopt stream | --timeout <time> | Stop after this long: 30, 5m, 1h or 1d | kind: text
    sopt stream | --type <type> | Only this kind of event | kind: choice activity=activity log=log trace=trace
    sopt diagnose, repack | --verbose | Print extra debugging output
    sopt diagnose | --json | Print the result as JSON
    sopt diagnose | --all | Print every diagnostic
    sopt diagnose | --erase | Print when logd purged the archive
    sopt diagnose | --logd-starts | Print when logd started
    sopt diagnose | --time | Print when each log book began
    sopt diagnose | --quarantine | Print quarantine details for each process
    sopt repack | --no-timeout | Remove the five-minute limit
    sopt repack | --fatal-warnings | Treat warnings as errors and stop
    sopt repack | --mutate | Change the archive itself, with no way back | risk: destructive
    sopt repack | --skip-uuid-purge | Keep unused UUIDs in the new archive
    variant macOS | macOS bundled log | macOS runtime image executable /usr/bin/log | revision: 25G342 | tested: macOS 26.7.3 | verified: 2026-12-12
    variant macOS | zsh builtin log | /bin/zsh builtin table | revision: 25G342 | tested: zsh 5.9 | verified: 2026-12-12

    cmd env
    arg | A NAME=value to set, or the command to run
    opt | -0 | End each line with NUL, not a newline
    opt | -i | Start with an empty environment
    opt | -C <folder> | Run the command in this folder | kind: folder
    opt | -P <folders> | Search these folders, colon-separated, for the command | kind: text
    opt | -S <string> | Split the string into separate arguments | kind: text
    opt | -u <name> | Remove this variable first | kind: text
    opt | -v | Print each step (twice for more)
    variant macOS | macOS bundled env | macOS runtime image executable /usr/bin/env | revision: 25G342 | tested: macOS 26.7.3 | verified: 2026-12-12
    variant Linux | Debian coreutils env | Debian bookworm-slim /usr/bin/env and dpkg package inventory | revision: sha256:e67eeead736ff7bbe258ef088bff683635c561b1fcfefad0806c1df4ab49ce0e | tested: coreutils 9.1-1 | verified: 2026-12-12
    variant Linux | BusyBox env | BusyBox image applet inventory | revision: sha256:a7dbc319b1438115a207e11930dc4bb3e643dcb3ec0bdd694bb36cd8fad289ec | tested: 1.37.0 | verified: 2026-12-12

    cmd date
    does | show the date and time
    arg | A +format to print, or a new date to set | says: as {v}
    opt | -f <format> | Read the date to show with this strptime format | kind: text | says: read with the format {v}
    opt | -I, -Idate, -Ihours, -Iminutes, -Iseconds, -Ins | Print in ISO 8601, down to the unit named | conflicts: -R | says: in ISO 8601 format
    opt | -j | Do not set the date | says: without setting it
    opt | -n | Accepted and ignored
    opt | -R | Print in RFC 2822 format | conflicts: -I | says: in RFC 2822 format
    opt | -r <time> | Show a time in seconds since 1970, or a file's | kind: text | says: for {v}
    opt | -u | Use UTC | says: in UTC
    opt | -v <change> | Adjust the date: +1d, -2H, 1m, -fri | kind: text | says: adjusted by {v}
    opt | -z <zone> | Show the time in this time zone | kind: text | says: in the time zone {v}
    variant macOS | macOS bundled date | macOS runtime image executable /bin/date | revision: 25G342 | tested: macOS 26.7.3 | verified: 2026-12-12
    variant Linux | Debian coreutils date | Debian bookworm-slim /usr/bin/date and dpkg package inventory | revision: sha256:e67eeead736ff7bbe258ef088bff683635c561b1fcfefad0806c1df4ab49ce0e | tested: coreutils 9.1-1 | verified: 2026-12-12
    variant Linux | BusyBox date | BusyBox image applet inventory | revision: sha256:a7dbc319b1438115a207e11930dc4bb3e643dcb3ec0bdd694bb36cd8fad289ec | tested: 1.37.0 | verified: 2026-12-12

    cmd less
    does | page through a file
    arg | A file to page through | says: {v}
    opt | -?, --help | Show the help
    opt | -V, --version | Show the version
    opt | -a, --search-skip-screen | Searches start after the screen, not at its top
    opt | -A, --SEARCH-SKIP-SCREEN | Searches start after the last match
    opt | -b <n>, --buffers=<n> | Use this many kilobytes of buffer | kind: signed-number
    opt | -B, --auto-buffers | Do not grow the buffer for piped input
    opt | -c, --clear-screen | Repaint from the top instead of scrolling
    opt | -C, --CLEAR-SCREEN | Same as -c, kept for older versions of less
    opt | -d, --dumb | Do not complain that the terminal is dumb
    opt | -D <xcolor>, --color=<xcolor> | Set a colour: a letter, then the colour | kind: text
    opt | -e, --quit-at-eof | Quit the second time the end is reached
    opt | -E, --QUIT-AT-EOF | Quit the first time the end is reached
    opt | -f, --force | Open folders and special files too
    opt | -F, --quit-if-one-screen | Quit at once if the file fits on one screen | says: quitting if it fits on one screen
    opt | -g, --hilite-search | Highlight only the last match found
    opt | -G, --HILITE-SEARCH | Highlight no matches
    opt | -h <n>, --max-back-scroll=<n> | Scroll back at most this many lines | kind: number
    opt | -i, --ignore-case | Ignore case in searches with no capital letters | says: ignoring case in searches
    opt | -I, --IGNORE-CASE | Ignore case in every search
    opt | -j <n>, --jump-target=<n> | Put a found line on this screen line | kind: text
    opt | -J, --status-column | Show a column that marks matched lines
    opt | -k <file>, --lesskey-file=<file> | Read key bindings from this lesskey file | kind: file
    opt | --lesskey-src=<file> | Read key bindings from this lesskey source file | kind: file
    opt | --lesskey-content=<text> | Take the key bindings from this text | kind: text
    opt | -K, --quit-on-intr | Quit when Ctrl-C is pressed
    opt | -L, --no-lessopen | Ignore the LESSOPEN variable
    opt | -m, --long-prompt | Use the medium prompt
    opt | -M, --LONG-PROMPT | Use the long prompt
    opt | -n, --line-numbers | Do not calculate line numbers
    opt | -N, --LINE-NUMBERS | Show a line number on every line | says: with line numbers
    opt | -o <file>, --log-file=<file> | Copy piped input to this file, asking before replacing it | kind: file
    opt | -O <file>, --LOG-FILE=<file> | Copy piped input to this file, replacing it | kind: file | risk: careful
    opt | -p <pattern>, --pattern=<pattern> | Start at the first match of this pattern | kind: regex | says: starting at {v}
    opt | -P <prompt>, --prompt=<prompt> | Change the prompt | kind: text
    opt | -q, --quiet, --silent | Do not ring the bell
    opt | -Q, --QUIET, --SILENT | Never ring the bell
    opt | -r, --raw-control-chars | Show control characters as they are
    opt | -R, --RAW-CONTROL-CHARS | Show colour codes, and keep the screen tidy | says: showing colour codes
    opt | -s, --squeeze-blank-lines | Squeeze runs of blank lines into one | says: squeezing blank lines
    opt | -S, --chop-long-lines | Cut long lines instead of wrapping them | says: cutting long lines
    opt | -t <tag>, --tag=<tag> | Start at this tag | kind: text
    opt | -T <file>, --tag-file=<file> | Read tags from this file | kind: file
    opt | -u, --underline-special | Send backspaces and carriage returns to the terminal as is
    opt | -U, --UNDERLINE-SPECIAL | Show tabs, backspaces and returns as ^ codes
    opt | -w, --hilite-unread | Highlight the first new line after a forward move
    opt | -W, --HILITE-UNREAD | Like -w, after any forward move of more than a line
    opt | -x <n>, --tabs=<n> | Set the tab stops, for example 4 or 4,8 | kind: text
    opt | -X, --no-init | Leave the screen as it was when less quits | says: leaving the screen as it was
    opt | -y <n>, --max-forw-scroll=<n> | Scroll forward at most this many lines | kind: number
    opt | -z <n>, --window=<n> | Scroll this many lines per page | kind: signed-number
    opt | --quotes=<cc> | Set the open and close quote characters | kind: text
    opt | -~, --tilde | Do not show ~ on lines past the end
    opt | -# <n>, --shift=<n> | Scroll sideways this many columns | kind: text
    opt | --exit-follow-on-close | Stop following a file when it is closed
    opt | --file-size | Work out the file size at the start
    opt | --follow-name | Follow the file by name, not by descriptor
    opt | --header=<lines,cols,start> | Keep this many top lines and columns fixed | kind: text
    opt | --incsearch | Search as you type
    opt | --intr=<c> | Use this character, not ^X, to stop waiting for data | kind: text
    opt | --line-num-width=<n> | Make the line number column this wide | kind: number
    opt | --match-shift=<n> | Keep a match this many columns from the edge | kind: number
    opt | --modelines=<n> | Look at this many lines for a vim modeline | kind: number
    opt | --mouse | Scroll with the mouse wheel
    opt | --MOUSE | Scroll with the mouse wheel, reversed
    opt | --no-keypad | Do not send the keypad on and off codes
    opt | --no-histdups | Keep no duplicate lines in the history
    opt | --no-number-headers | Do not number the header lines
    opt | --no-search-header-lines | Searches skip the header lines
    opt | --no-search-header-columns | Searches skip the header columns
    opt | --no-search-headers | Searches skip headers entirely
    opt | --no-vbell | Do not flash the screen as a bell
    opt | --proc-backspace | Use backspaces for underline and bold, whatever -u or -U say
    opt | --PROC-BACKSPACE | Treat backspaces as control characters (^H)
    opt | --proc-return | Drop a carriage return before a newline, whatever -u or -U say
    opt | --PROC-RETURN | Treat carriage returns as control characters (^M)
    opt | --proc-tab | Expand tabs to spaces, whatever -U says
    opt | --PROC-TAB | Treat tabs as control characters (^I)
    opt | --redraw-on-quit | Redraw the last screen when less quits
    opt | --rscroll=<c> | Mark cut-off lines with this character | kind: text
    opt | --save-marks | Keep marks between runs
    opt | --search-options=<flags> | Set search options, for example W or E | kind: text
    opt | --show-preproc-errors | Show errors from the preprocessor
    opt | --status-col-width=<n> | Make the status column this wide | kind: number
    opt | --status-line | Colour the whole line for a status mark
    opt | --use-backslash | Take a backslash in options as an escape
    opt | --use-color | Use colour for the prompt, search and so on
    opt | --wheel-lines=<n> | Scroll this many lines per wheel step | kind: number
    opt | --wordwrap | Wrap long lines at spaces
    variant macOS | macOS bundled less | macOS runtime image executable /usr/bin/less | revision: 25G342 | tested: macOS 26.7.3 | verified: 2026-12-12
    variant Linux | BusyBox less | BusyBox image applet inventory | revision: sha256:a7dbc319b1438115a207e11930dc4bb3e643dcb3ec0bdd694bb36cd8fad289ec | tested: 1.37.0 | verified: 2026-12-12

    cmd stat
    variant macOS | BSD stat | macOS stat(1), /usr/bin/stat and stat fixtures | revision: 25G342 | tested: macOS 26.7.3 | verified: 2026-12-12
    variant-flag -f | Uses a format string
    variant-flag -c | Flag rejected in the tested release
    variant Linux | GNU stat | Debian bookworm-slim image stat --version and stat fixtures | revision: sha256:e67eeead736ff7bbe258ef088bff683635c561b1fcfefad0806c1df4ab49ce0e | tested: coreutils 9.1 | verified: 2026-12-12
    variant-flag -f | Reports filesystem status
    variant-flag -c | Uses a format string
    variant Linux | BusyBox stat | BusyBox image banner and stat fixtures | revision: sha256:a7dbc319b1438115a207e11930dc4bb3e643dcb3ec0bdd694bb36cd8fad289ec | tested: 1.37.0 | verified: 2026-12-12
    variant-flag -f | Reports filesystem status
    variant-flag -c | Uses a format string
    does | show details of a file
    arg | A file to describe | says: for {v}
    opt | -F | Mark each name by type: / * @ = |, in -l style | conflicts: -f, -r, -s, -x | says: marking each name by type
    opt | -L | Follow a symbolic link to its target | says: following links
    opt | -f <format> | Print only these fields, for example %z %N | kind: text | conflicts: -l, -r, -s, -x | says: showing only {v}
    opt | -l | Print like ls -lT | conflicts: -r, -s, -x | says: in the style of ls -l
    opt | -n | Do not add a newline after each output | says: without a newline
    opt | -q | Hide failure messages | says: hiding failure messages
    opt | -r | Print raw numbers, times as seconds | conflicts: -s, -x | says: with raw numbers
    opt | -s | Print as shell variable assignments | conflicts: -x | says: as shell variables
    opt | -t <format> | Print times with this strftime format | kind: text | says: with times in the format {v}
    opt | -x | Print in the longer Linux style | says: in the long style

    cmd tee
    variant macOS | BSD tee | /usr/bin/tee command fixtures | revision: 25G342 | tested: macOS 26.7.3 | verified: 2026-12-12
    stream stdin | text | Text supplied through stdin in the fixture
    stream stdout | text | Copies text from stdin when no output file is named
    variant Linux | GNU tee | Debian bookworm-slim tee command fixtures | revision: sha256:e67eeead736ff7bbe258ef088bff683635c561b1fcfefad0806c1df4ab49ce0e | tested: coreutils 9.1 | verified: 2026-12-12
    stream stdin | text | Text supplied through stdin in the fixture
    stream stdout | text | Copies text from stdin when no output file is named
    variant Linux | BusyBox tee | BusyBox tee applet command fixtures | revision: sha256:a7dbc319b1438115a207e11930dc4bb3e643dcb3ec0bdd694bb36cd8fad289ec | tested: 1.37.0 | verified: 2026-12-12
    stream stdin | text | Text supplied through stdin in the fixture
    stream stdout | text | Copies text from stdin when no output file is named
    does | copy input to the screen and also to
    arg | A file to write a copy to | says: {v}
    opt | -a | Add to the files instead of replacing them | says: adding to the files instead of replacing them
    opt | -i | Ignore Ctrl-C | says: ignoring Ctrl-C

    # Pipeline staples with no Command Center page of their own.
    cmd uniq
    variant macOS | BSD uniq | /usr/bin/uniq command fixtures | revision: 25G342 | tested: macOS 26.7.3 | verified: 2026-12-12
    stream stdout | text | Prints lines from a named text file with adjacent duplicates collapsed
    effect read | conditional | An operand names the input file
    variant Linux | GNU uniq | Debian bookworm-slim uniq command fixtures | revision: sha256:e67eeead736ff7bbe258ef088bff683635c561b1fcfefad0806c1df4ab49ce0e | tested: coreutils 9.1 | verified: 2026-12-12
    stream stdout | text | Prints lines from a named text file with adjacent duplicates collapsed
    effect read | conditional | An operand names the input file
    variant Linux | BusyBox uniq | BusyBox uniq applet command fixtures | revision: sha256:a7dbc319b1438115a207e11930dc4bb3e643dcb3ec0bdd694bb36cd8fad289ec | tested: 1.37.0 | verified: 2026-12-12
    stream stdout | text | Prints lines from a named text file with adjacent duplicates collapsed
    effect read | conditional | An operand names the input file
    arg | A file to read
    arg | Where to write the result
    opt | -c, --count | Put the number of repeats in front of each line
    opt | -d, --repeated | Show only lines that are repeated
    opt | -u, --unique | Show only lines that are not repeated
    opt | -i, --ignore-case | Ignore upper and lower case
    opt | -f <num>, --skip-fields <num> | Ignore this many fields at the start of each line | kind: number
    opt | -s <chars>, --skip-chars <chars> | Ignore this many characters at the start of each line | kind: number
    opt | -D, --all-repeated | Print every copy of each repeated line
    cmd cut
    variant macOS | BSD cut | /usr/bin/cut command fixtures | revision: 25G342 | tested: macOS 26.7.3 | verified: 2026-12-12
    stream stdout | text | Prints selected positions from a named text file
    effect read | conditional | An operand names the input file
    variant Linux | GNU cut | Debian bookworm-slim cut command fixtures | revision: sha256:e67eeead736ff7bbe258ef088bff683635c561b1fcfefad0806c1df4ab49ce0e | tested: coreutils 9.1 | verified: 2026-12-12
    stream stdout | text | Prints selected positions from a named text file
    effect read | conditional | An operand names the input file
    variant Linux | BusyBox cut | BusyBox cut applet command fixtures | revision: sha256:a7dbc319b1438115a207e11930dc4bb3e643dcb3ec0bdd694bb36cd8fad289ec | tested: 1.37.0 | verified: 2026-12-12
    stream stdout | text | Prints selected positions from a named text file
    effect read | conditional | An operand names the input file
    arg | A file to read
    opt | -d <char> | Fields are separated by this character | kind: text
    opt | -f <list> | Keep these fields, for example 1,3 or 2-4 | kind: text
    opt | -c <list> | Keep these character positions | kind: text
    opt | -b <list> | Keep these byte positions | kind: text
    opt | -n | With -b, do not split a multi-byte character | requires: -b
    opt | -s | With -f, drop lines that have no separator | requires: -f
    opt | -w | Fields are separated by spaces and tabs | conflicts: -d
    cmd echo
    arg | Text to print
    opt | -n | Do not print the final newline
    variant macOS | macOS bundled echo | macOS runtime image executable /bin/echo | revision: 25G342 | tested: macOS 26.7.3 | verified: 2026-12-12
    variant macOS | zsh builtin echo | /bin/zsh builtin table | revision: 25G342 | tested: zsh 5.9 | verified: 2026-12-12
    variant Linux | dash builtin echo | Debian bookworm-slim /bin/sh command lookup and dash package inventory | revision: sha256:e67eeead736ff7bbe258ef088bff683635c561b1fcfefad0806c1df4ab49ce0e | tested: dash 0.5.12-2 | verified: 2026-12-12
    variant Linux | BusyBox echo | BusyBox image applet inventory | revision: sha256:a7dbc319b1438115a207e11930dc4bb3e643dcb3ec0bdd694bb36cd8fad289ec | tested: 1.37.0 | verified: 2026-12-12

    # --- nmap, tshark, wireshark -----------------------------------------------
    # Written from the tools' own manual pages (nmap.org/book/man.html and the
    # wireshark.org man pages for tshark and wireshark), not from a Mac: neither
    # ships one, so check a flag against `man nmap` once they are installed.
    # nmap writes a flag such as -sS or -Pn as one word, so each is listed whole.
    cmd nmap
    variant Linux | Debian nmap | Debian bookworm amd64 package metadata and executable file list | revision: sha256:1ac65a0a1038ffa8de7ee13a146c4cbb9dac3180c7faef703f3efb3adad098b2 | tested: 7.93+dfsg1-1 | verified: 2026-12-12
    does | scan for open ports and services
    arg | The hosts or networks to scan | says: on {v}
    opt | -iL <file> | Read the targets from a file | kind: file | says: reading targets from {v}
    opt | -iR <count> | Pick this many random targets (0 never stops) | kind: number | risk: careful
    opt | --exclude=<hosts> | Leave out these hosts or networks | kind: text
    opt | --excludefile=<file> | Leave out the hosts listed in a file | kind: file
    opt | -sL | List the targets without scanning them
    opt | -sn | Find live hosts only; skip the port scan | says: skipping the port scan
    opt | -Pn | Treat every host as up; skip host discovery | says: skipping host discovery
    opt | -PS | TCP SYN ping (ports may follow: -PS22,80)
    opt | -PA | TCP ACK ping (ports may follow)
    opt | -PU | UDP ping (ports may follow)
    opt | -PY | SCTP INIT ping (ports may follow)
    opt | -PE | ICMP echo ping
    opt | -PP | ICMP timestamp ping
    opt | -PM | ICMP netmask ping
    opt | -PO | IP protocol ping (protocols may follow)
    opt | -PR | ARP ping (the default on a local network)
    opt | --disable-arp-ping | Skip ARP and neighbour discovery on a local network
    opt | -n | Never resolve names with DNS | says: without DNS lookups
    opt | -R | Always resolve names with DNS
    opt | --dns-servers=<servers> | Use these DNS servers | kind: text
    opt | --system-dns | Use this Mac's own DNS resolver
    opt | --traceroute | Trace the path to each host
    opt | -sS | TCP SYN scan (fast; the default as root) | says: using a SYN scan
    opt | -sT | TCP connect scan (the default without root)
    opt | -sA | TCP ACK scan, to map firewall rules
    opt | -sW | TCP window scan
    opt | -sM | TCP Maimon scan
    opt | -sU | UDP scan (slow; needs root) | says: including UDP
    opt | -sN | TCP null scan
    opt | -sF | TCP FIN scan
    opt | -sX | TCP Xmas scan
    opt | --scanflags=<flags> | Set your own TCP flags for the scan | kind: text
    opt | -sI <zombie> | Idle scan, bounced off a zombie host (host:port) | kind: text | risk: careful
    opt | -sY | SCTP INIT scan
    opt | -sZ | SCTP COOKIE-ECHO scan
    opt | -sO | IP protocol scan: which protocols a host speaks
    opt | -b <relay> | FTP bounce scan, through an FTP server | kind: text | risk: careful
    opt | -p <ports> | Scan only these ports (22, 1-1024, U:53,T:80) | kind: text | says: limited to ports {v}
    opt | --exclude-ports=<ports> | Leave these ports out | kind: text
    opt | -F | Fast: scan fewer ports than usual | says: on the common ports only
    opt | -r | Scan ports in order, not randomly
    opt | --top-ports=<number> | Scan this many of the most common ports | kind: number | says: on the {v} most common ports
    opt | --port-ratio=<ratio> | Scan ports more common than this ratio (0 to 1) | kind: text
    opt | -sV | Probe open ports for the service and version | says: detecting service versions
    opt | --version-intensity=<level> | How hard to probe, 0 (light) to 9 (every probe) | kind: number | requires: -sV, -A
    opt | --version-light | Try only the most likely probes | requires: -sV, -A
    opt | --version-all | Try every probe | requires: -sV, -A
    opt | --version-trace | Show what version detection is doing | requires: -sV, -A
    opt | -sC | Run the default scripts | overrides: --script=
    opt | --script=<scripts> | Run these scripts, categories or folders | kind: text | risk: careful | says: running scripts {v}
    opt | --script-args=<args> | Give the scripts arguments (name=value,...) | kind: text | requires: --script=, -sC, -A
    opt | --script-args-file=<file> | Read the script arguments from a file | kind: file | requires: --script=, -sC, -A
    opt | --script-trace | Show all the data the scripts send and receive | requires: --script=, -sC, -A
    opt | --script-updatedb | Rebuild the script database
    opt | --script-help=<scripts> | Explain these scripts, then exit | kind: text
    opt | -O | Guess the operating system (needs root) | says: guessing the operating system
    opt | --osscan-limit | Try OS detection only on promising hosts | requires: -O, -A
    opt | --osscan-guess, --fuzzy | Guess OS matches more aggressively | requires: -O, -A
    opt | -T0, -T1, -T2, -T3, -T4, -T5 | Timing: 0 slowest and quietest, 5 fastest
    opt | --min-hostgroup=<size> | Fewest hosts to scan at once | kind: number
    opt | --max-hostgroup=<size> | Most hosts to scan at once | kind: number
    opt | --min-parallelism=<number> | Fewest probes in flight at once | kind: number
    opt | --max-parallelism=<number> | Most probes in flight at once | kind: number
    opt | --min-rtt-timeout=<time> | Shortest wait for a probe reply (100ms, 2s, 1m) | kind: text
    opt | --max-rtt-timeout=<time> | Longest wait for a probe reply | kind: text
    opt | --initial-rtt-timeout=<time> | First guess at the wait for a reply | kind: text
    opt | --max-retries=<tries> | Most times to resend a probe | kind: number
    opt | --host-timeout=<time> | Give up on a host after this long (30s, 5m) | kind: text
    opt | --scan-delay=<time> | Wait this long between probes | kind: text
    opt | --max-scan-delay=<time> | Longest wait between probes | kind: text
    opt | --min-rate=<number> | Send at least this many packets a second | kind: number
    opt | --max-rate=<number> | Send at most this many packets a second | kind: number
    opt | -f | Split the packets into small fragments | risk: careful
    opt | --mtu=<value> | Fragment with this MTU (a multiple of 8) | kind: number | risk: careful
    opt | -D <decoys> | Hide the scan among decoys (decoy1,ME,decoy2) | kind: text | risk: careful
    opt | -S <address> | Spoof the source address | kind: text | risk: careful
    opt | -e <interface> | Send and receive on this interface | kind: text
    opt | -g <port>, --source-port=<port> | Send from this source port | kind: number
    opt | --proxies=<urls> | Relay connections through HTTP or SOCKS4 proxies | kind: text
    opt | --data=<hex> | Add this hex payload to the packets | kind: text
    opt | --data-string=<text> | Add this text payload to the packets | kind: text
    opt | --data-length=<number> | Add this many random bytes to the packets | kind: number
    opt | --ip-options=<options> | Send packets with these IP options | kind: text
    opt | --ttl=<value> | Set the IP time-to-live | kind: number
    opt | --spoof-mac=<mac> | Spoof the MAC address (an address, prefix or vendor) | kind: text | risk: careful
    opt | --badsum | Send packets with a bad checksum | risk: careful
    opt | -oN <file> | Write normal output to a file (overwrites it) | kind: file | risk: careful | says: saving to {v}
    opt | -oX <file> | Write XML output to a file (overwrites it) | kind: file | risk: careful | says: saving XML to {v}
    opt | -oS <file> | Write script-kiddie output to a file (overwrites it) | kind: file | risk: careful
    opt | -oG <file> | Write grepable output to a file (overwrites it) | kind: file | risk: careful | says: saving grepable output to {v}
    opt | -oA <basename> | Write all three main formats, as basename.* | kind: text | risk: careful | says: saving all formats as {v}
    opt | -v | More detail (repeat for more)
    opt | -d | Debugging output (repeat for more)
    opt | --reason | Show why each port is in its state
    opt | --open | Show only open (or possibly open) ports | says: showing only open ports
    opt | --packet-trace | Show every packet sent and received
    opt | --iflist | List interfaces and routes, then exit
    opt | --append-output | Append to output files, not overwrite them
    opt | --resume <file> | Resume an interrupted scan from its output file | kind: file
    opt | --noninteractive | Turn off the runtime keyboard controls
    opt | --stylesheet=<path> | XSL stylesheet for XML output | kind: file
    opt | --webxml | Use Nmap.Org's stylesheet for XML output
    opt | --no-stylesheet | Do not attach a stylesheet to XML output
    opt | -6 | Scan IPv6 targets
    opt | -A | Aggressive: OS, version, scripts and traceroute | says: with OS, version and script detection
    opt | --datadir=<folder> | Use this folder for Nmap's data files | kind: folder
    opt | --send-eth | Send raw ethernet frames
    opt | --send-ip | Send raw IP packets
    opt | --privileged | Assume full privileges for raw sockets
    opt | --unprivileged | Assume no privileges for raw sockets
    opt | -V, --version | Print the version, then exit
    opt | -h, --help | Show the help, then exit

    cmd tshark
    variant macOS | Wireshark TShark | Wireshark application Info.plist and bundled tshark digest | revision: sha256:a9f0dd3ad6488be6dd4bf4506c3d72e667933a8aceaa6ada1a5fe9284b69774f | tested: 4.6.9 | verified: 2026-12-12
    does | capture and read network packets
    opt | -h, --help | Show the help, then exit
    opt | -v, --version | Print the version, then exit
    opt | -2 | Read the file twice, to fill in fields that look ahead | conflicts: -i
    opt | -a <condition>, --autostop=<condition> | Stop capturing on a condition (duration:60) | kind: text
    opt | -A <user:password> | Login for an rpcap:// interface (shows up in ps) | kind: text
    opt | -b <option>, --ring-buffer=<option> | Keep a ring of files (filesize:1000, files:5) | kind: text | requires: -w
    opt | -B <size>, --buffer-size=<size> | Capture buffer size, in MiB | kind: number
    opt | -c <count> | Stop after this many packets | kind: number | says: stopping after {v} packets
    opt | -C <profile> | Use this configuration profile | kind: text
    opt | -d <layer==selector,protocol> | Decode traffic as another protocol | kind: text
    opt | -D, --list-interfaces | List the interfaces, then exit
    opt | -e <field> | Print this field (repeat for more) | kind: text | requires: -T
    opt | -E <option=value> | Field print options (header=y, separator=,) | kind: text | requires: -T
    opt | -f <filter> | Capture filter, for example port 53 | kind: text
    opt | -F <format> | File format for the output file | kind: text
    opt | -g | Let the group read the output files
    opt | -G <report> | Print a list of what TShark knows (fields, protocols) | kind: text
    opt | -H <file> | Read host names from this hosts file | kind: file
    opt | -i <interface>, --interface=<interface> | Capture on this interface (- is a pipe on stdin) | kind: text | says: capturing on {v}
    opt | -I, --monitor-mode | Capture in monitor mode (wireless)
    opt | -j <protocols> | With -T json or ek, include only these protocols | kind: text | requires: -T
    opt | -J <protocols> | Like -j, with everything below those protocols | kind: text | requires: -T
    opt | -K <keytab> | Kerberos keytab file, for decrypting | kind: file
    opt | -l | Flush the output after each packet
    opt | -L, --list-data-link-types | List the link types of the interface, then exit
    opt | -M <count> | Reset the analysis every this many packets | kind: number
    opt | -n | Do not resolve names | says: without name lookups
    opt | -N <flags> | Resolve only these kinds of name (m, n, N, t, d, v) | kind: text
    opt | -o <preference:value> | Override a preference for this run | kind: text
    opt | -O <protocols> | Show the details of only these protocols | kind: text
    opt | -p, --no-promiscuous-mode | Do not use promiscuous mode
    opt | -P, --print | Show packet summaries even when writing with -w
    opt | -q | Quiet: no packet counts or packet output
    opt | -Q | Quieter: only errors on stderr
    opt | -r <file>, --read-file=<file> | Read packets from this capture file | kind: file | says: reading {v}
    opt | -R <filter>, --read-filter=<filter> | Filter packets as they are read | kind: text
    opt | -s <bytes>, --snapshot-length=<bytes> | Keep only this many bytes of each packet | kind: number
    opt | -S <separator> | Put this between packets in the output | kind: text
    opt | -t <format> | Time format: a, ad, d, dd, e, r, u, ud | kind: text
    opt | -T <format> | Output format | kind: choice ek=Elasticsearch fields=Fields json=JSON jsonraw=JSON-raw pdml=PDML ps=PostScript psml=PSML tabs=Tabs text=Text | says: as {v}
    opt | -u <unit> | Show relative times as seconds or hours-minutes-seconds | kind: choice s=seconds hms=hours-minutes-seconds
    opt | -U <tap> | Run a tap by name, as -z does | kind: text
    opt | -V | Show the full details of each packet
    opt | -w <file> | Write packets to a file (- is stdout; overwrites it) | kind: file | risk: careful | says: saving to {v}
    opt | -W <option> | File format options (n saves resolved names) | kind: text
    opt | -x | Add a hex and ASCII dump of each packet
    opt | -X <extension:value> | Pass an option to a module (lua_script:file.lua) | kind: text | risk: careful
    opt | -y <type>, --linktype=<type> | Capture with this link-layer type | kind: text
    opt | -Y <filter>, --display-filter=<filter> | Show only packets that match this filter | kind: text | says: showing only {v}
    opt | -z <statistic> | Print statistics, for example io,stat,1 or conv,tcp | kind: text
    opt | --hexdump=<option> | Choose what the hex dump holds | kind: choice all=all frames=frames ascii=ascii delimit=delimit noascii=noascii time=time notime=notime
    opt | --color | Colour packets as the Wireshark window does
    opt | --no-duplicate-keys | Merge repeated JSON keys into one array | requires: -T
    opt | --json-compact | Write compact JSON, without indentation | requires: -T
    opt | --export-objects=<protocol,folder> | Save the files found in a protocol's traffic | kind: text | risk: careful
    opt | --print-timers | Print how long each pass took, as JSON
    opt | --compress=<type> | Compress the output file | kind: text
    opt | --capture-comment=<comment> | Add a comment to the capture file | kind: text
    opt | --list-time-stamp-types | List the time stamp types, then exit
    opt | --time-stamp-type=<type> | Use this time stamp type | kind: text
    opt | --update-interval=<ms> | Milliseconds between packet reports | kind: number
    opt | --temp-dir=<folder> | Folder for temporary files | kind: folder
    opt | --no-optimize | Do not optimise the capture filter
    opt | --only-protocols=<protocols> | Dissect only these protocols | kind: text
    opt | --enable-protocol=<name> | Turn a protocol dissector on | kind: text
    opt | --disable-protocol=<name> | Turn a protocol dissector off | kind: text
    opt | --disable-all-protocols | Turn every protocol dissector off
    opt | --enable-heuristic=<name> | Turn a heuristic dissector on | kind: text
    opt | --disable-heuristic=<name> | Turn a heuristic dissector off | kind: text
    opt | --log-level=<level> | Show log messages at this level or higher | kind: choice noisy=noisy debug=debug info=info message=message warning=warning critical=critical error=error

    cmd wireshark
    variant macOS | Wireshark | Wireshark application Info.plist and bundled executable digest | revision: sha256:4612a63c24c2865a26734a9321cf2d3874a26b4a5129a24f409952f8af26cc85 | tested: 4.6.9 | verified: 2026-12-12
    does | open network packets in a window
    arg | A capture file to open | kind: file | says: from {v}
    opt | -h, --help | Show the help, then exit
    opt | -v, --version | Print the version, then exit
    opt | -a <condition>, --autostop=<condition> | Stop capturing on a condition (duration:60) | kind: text
    opt | -b <option>, --ring-buffer=<option> | Keep a ring of files (filesize:1000, files:5) | kind: text | requires: -w
    opt | -B <size>, --buffer-size=<size> | Capture buffer size, in MiB | kind: number
    opt | -c <count> | Stop after this many packets | kind: number
    opt | -C <profile> | Start with this configuration profile | kind: text
    opt | --capture-comment=<comment> | Add a comment to the capture file | kind: text
    opt | -d <layer==selector,protocol> | Decode traffic as another protocol | kind: text
    opt | -D, --list-interfaces | List the interfaces, then exit
    opt | -f <filter> | Capture filter, for example port 53 | kind: text
    opt | -F <format> | File format for the output file | kind: text
    opt | --fullscreen | Start full screen
    opt | -g <packet> | Go to this packet number after reading a file | kind: number
    opt | -H | Hide the capture info dialog
    opt | -i <interface>, --interface=<interface> | Capture on this interface (- is a pipe on stdin) | kind: text | says: capturing on {v}
    opt | -I, --monitor-mode | Capture in monitor mode (wireless)
    opt | -j | With -J, select the packet before when there is no exact match | requires: -J
    opt | -J <filter> | After reading a file, jump to the packet matching this | kind: text
    opt | -k | Start capturing straight away
    opt | -K <keytab> | Kerberos keytab file, for decrypting | kind: file
    opt | -l | Scroll automatically while capturing
    opt | -L, --list-data-link-types | List the link types of the interface, then exit
    opt | --list-time-stamp-types | List the time stamp types, then exit
    opt | -n | Do not resolve names | says: without name lookups
    opt | -N <flags> | Resolve only these kinds of name (m, n, N, t, d, v) | kind: text
    opt | --no-optimize | Do not optimise the capture filter
    opt | --only-protocols=<protocols> | Dissect only these protocols | kind: text
    opt | -o <preference:value> | Override a preference or recent setting | kind: text
    opt | -p, --no-promiscuous-mode | Do not use promiscuous mode
    opt | -P <path=folder> | Set a path, for example persconf:folder | kind: text
    opt | -r <file>, --read-file=<file> | Read packets from this capture file | kind: file | says: reading {v}
    opt | -R <filter>, --read-filter=<filter> | Filter packets as they are read | kind: text
    opt | -s <bytes>, --snapshot-length=<bytes> | Keep only this many bytes of each packet | kind: number
    opt | -S | Update the display as packets arrive
    opt | -t <format> | Time format: a, ad, d, dd, e, r, u, ud | kind: text
    opt | -u <unit> | Show relative times as seconds or hours-minutes-seconds | kind: choice s=seconds hms=hours-minutes-seconds
    opt | --temp-dir=<folder> | Folder for temporary files | kind: folder
    opt | --time-stamp-type=<type> | Use this time stamp type | kind: text
    opt | --update-interval=<ms> | Milliseconds between packet reports | kind: number
    opt | -w <file> | Default name for the capture file (- is stdout) | kind: file | risk: careful | says: saving to {v}
    opt | -X <extension:value> | Pass an option to a module (lua_script:file.lua) | kind: text | risk: careful
    opt | -y <type>, --linktype=<type> | Capture with this link-layer type | kind: text
    opt | -Y <filter>, --display-filter=<filter> | Show only packets that match this filter | kind: text | says: showing only {v}
    opt | -z <statistic> | Open a statistics window, for example io,stat | kind: text
    opt | --disable-all-protocols | Turn every protocol dissector off
    opt | --enable-protocol=<name> | Turn a protocol dissector on | kind: text
    opt | --disable-protocol=<name> | Turn a protocol dissector off | kind: text
    opt | --enable-heuristic=<name> | Turn a heuristic dissector on | kind: text
    opt | --disable-heuristic=<name> | Turn a heuristic dissector off | kind: text
    opt | --log-level=<level> | Show log messages at this level or higher | kind: choice noisy=noisy debug=debug info=info message=message warning=warning critical=critical error=error

    cmd rmdir
    variant macOS | BSD rmdir | macOS rmdir(1) and /bin/rmdir | revision: 25G342 | tested: macOS 26.7.3 | verified: 2026-12-12
    stream stdin | none
    stream stdout | text | -v lists removed directories
    stream stdout | none | Ordinary removal without -v
    stream stderr | text | Reports errors
    effect delete | conditional | Removes named directories when empty and permitted, and empty parents with -p
    effect network | none
    access | resource | The user needs permission to remove the directory entry
    does | remove empty folders
    arg | A folder to remove
    opt | -p | Also remove parent folders that become empty
    opt | -v | Show each folder as it is removed
    variant Linux | Debian coreutils rmdir | Debian bookworm-slim /usr/bin/rmdir and dpkg package inventory | revision: sha256:e67eeead736ff7bbe258ef088bff683635c561b1fcfefad0806c1df4ab49ce0e | tested: coreutils 9.1-1 | verified: 2026-12-12
    variant Linux | BusyBox rmdir | BusyBox image applet inventory | revision: sha256:a7dbc319b1438115a207e11930dc4bb3e643dcb3ec0bdd694bb36cd8fad289ec | tested: 1.37.0 | verified: 2026-12-12
    cmd file
    does | say what kind of file this is
    arg | A file to inspect | kind: file
    opt | -b, --brief | Leave out the file name
    opt | -I, --mime | Print the MIME type and encoding
    opt | --mime-type | Print only the MIME type
    opt | --mime-encoding | Print only the text encoding
    opt | -i | For regular files, do not inspect the contents
    opt | -k, --keep-going | Report every match, not just the first
    opt | -L, --dereference | Follow symbolic links
    opt | -h, --no-dereference | Describe a link itself
    opt | -z, --uncompress | Look inside compressed files
    opt | -Z, --uncompress-noreport | Look inside, reporting only what is inside
    opt | -0, --print0 | End each name with a NUL character
    opt | -F <text>, --separator <text> | Put this between the name and the answer | kind: text
    opt | -f <file>, --files-from <file> | Read the names to check from a file | kind: file
    opt | -m <files>, --magic-file <files> | Use these rules to recognise files | kind: file
    opt | -M <files> | Use only these rules | kind: file
    opt | -e <test>, --exclude <test> | Skip one kind of test | kind: text
    opt | --exclude-quiet <test> | Skip a test, ignoring unknown names | kind: text
    opt | --extension | Print the usual endings for this kind of file
    opt | -p, --preserve-date | Leave the file's access date unchanged
    opt | -P <setting>, --parameter <setting> | Change an internal limit | kind: text
    opt | -r, --raw | Does nothing; kept for compatibility
    opt | -s, --special-files | Read block and character devices too
    opt | -n, --no-buffer | Print each answer straight away
    opt | -c, --checking-printout | Show the recognition rules as read
    opt | -C, --compile | Compile a rules file
    opt | -d | Use the default tests
    opt | -D | Print debugging messages
    opt | -E | Treat file errors as failures
    opt | -l, --list | List the recognition rules by strength
    opt | -v, --version | Show the version
    opt | --help | Show help
    variant macOS | macOS bundled file | macOS runtime image executable /usr/bin/file | revision: 25G342 | tested: macOS 26.7.3 | verified: 2026-12-12
    cmd readlink
    does | print where a symbolic link points
    arg | The link to read | kind: file
    opt | -f | Follow every link to the final real path
    opt | -n | Leave off the final newline
    variant macOS | macOS bundled readlink | macOS runtime image executable /usr/bin/readlink | revision: 25G342 | tested: macOS 26.7.3 | verified: 2026-12-12
    variant Linux | Debian coreutils readlink | Debian bookworm-slim /usr/bin/readlink and dpkg package inventory | revision: sha256:e67eeead736ff7bbe258ef088bff683635c561b1fcfefad0806c1df4ab49ce0e | tested: coreutils 9.1-1 | verified: 2026-12-12
    variant Linux | BusyBox readlink | BusyBox image applet inventory | revision: sha256:a7dbc319b1438115a207e11930dc4bb3e643dcb3ec0bdd694bb36cd8fad289ec | tested: 1.37.0 | verified: 2026-12-12
    cmd realpath
    does | print the full path of a file
    arg | A file or folder | kind: file
    opt | -q | Do not complain about missing files
    variant macOS | macOS bundled realpath | macOS runtime image executable /bin/realpath | revision: 25G342 | tested: macOS 26.7.3 | verified: 2026-12-12
    variant Linux | Debian coreutils realpath | Debian bookworm-slim /usr/bin/realpath and dpkg package inventory | revision: sha256:e67eeead736ff7bbe258ef088bff683635c561b1fcfefad0806c1df4ab49ce0e | tested: coreutils 9.1-1 | verified: 2026-12-12
    variant Linux | BusyBox realpath | BusyBox image applet inventory | revision: sha256:a7dbc319b1438115a207e11930dc4bb3e643dcb3ec0bdd694bb36cd8fad289ec | tested: 1.37.0 | verified: 2026-12-12
    cmd mktemp
    does | make a new temporary file
    arg | A name pattern ending in XXXXXX | kind: text
    opt | -d, --directory | Make a folder instead of a file
    opt | -t <prefix> | Make it in the temporary folder, with this prefix | kind: text
    opt | -p <folder>, --tmpdir <folder> | Folder to use with -t | kind: folder
    opt | -q, --quiet | Fail without printing a message
    opt | -u, --dry-run | Print a name without keeping the file | risk: careful
    variant macOS | macOS bundled mktemp | macOS runtime image executable /usr/bin/mktemp | revision: 25G342 | tested: macOS 26.7.3 | verified: 2026-12-12
    variant Linux | Debian coreutils mktemp | Debian bookworm-slim /usr/bin/mktemp and dpkg package inventory | revision: sha256:e67eeead736ff7bbe258ef088bff683635c561b1fcfefad0806c1df4ab49ce0e | tested: coreutils 9.1-1 | verified: 2026-12-12
    variant Linux | BusyBox mktemp | BusyBox image applet inventory | revision: sha256:a7dbc319b1438115a207e11930dc4bb3e643dcb3ec0bdd694bb36cd8fad289ec | tested: 1.37.0 | verified: 2026-12-12
    cmd chflags
    does | change file flags, such as locked or hidden
    arg | The flags to set, such as hidden or uchg | kind: text
    arg | A file to change | kind: file
    opt | -R | Apply to folders and everything inside
    opt | -h | Change a link itself, not its target
    opt | -H | With -R, follow links named on the command line
    opt | -L | With -R, follow every symbolic link
    opt | -P | With -R, follow no symbolic links
    opt | -f | Do not report failures
    opt | -v | Show each file as it changes
    opt | -x | Stay on the same volume
    variant macOS | macOS bundled chflags | macOS runtime image executable /usr/bin/chflags | revision: 25G342 | tested: macOS 26.7.3 | verified: 2026-12-12
    cmd chgrp
    does | change the group that owns files
    arg | The new group | kind: text
    arg | A file to change | kind: file
    opt | -R | Apply to folders and everything inside | risk: careful
    opt | -h | Change a link itself, not its target
    opt | -H | With -R, follow links named on the command line
    opt | -L | With -R, follow every symbolic link
    opt | -P | With -R, follow no symbolic links
    opt | -f | Ignore errors
    opt | -n | Treat the group as a number
    opt | -v | Show each file as it changes
    opt | -x | Stay on the same volume
    variant macOS | macOS bundled chgrp | macOS runtime image executable /usr/bin/chgrp | revision: 25G342 | tested: macOS 26.7.3 | verified: 2026-12-12
    variant Linux | Debian coreutils chgrp | Debian bookworm-slim /usr/bin/chgrp and dpkg package inventory | revision: sha256:e67eeead736ff7bbe258ef088bff683635c561b1fcfefad0806c1df4ab49ce0e | tested: coreutils 9.1-1 | verified: 2026-12-12
    variant Linux | BusyBox chgrp | BusyBox image applet inventory | revision: sha256:a7dbc319b1438115a207e11930dc4bb3e643dcb3ec0bdd694bb36cd8fad289ec | tested: 1.37.0 | verified: 2026-12-12
    cmd umask
    does | set the permissions new files will start without
    arg | The permissions to take away, such as 022 | kind: text
    opt | -S | Show it as letters
    variant macOS | macOS bundled umask | macOS runtime image executable /usr/bin/umask | revision: 25G342 | tested: macOS 26.7.3 | verified: 2026-12-12
    variant macOS | zsh builtin umask | /bin/zsh builtin table | revision: 25G342 | tested: zsh 5.9 | verified: 2026-12-12
    variant Linux | dash builtin umask | Debian bookworm-slim /bin/sh command lookup and dash package inventory | revision: sha256:e67eeead736ff7bbe258ef088bff683635c561b1fcfefad0806c1df4ab49ce0e | tested: dash 0.5.12-2 | verified: 2026-12-12
    variant Linux | BusyBox ash builtin umask | BusyBox image /bin/sh command lookup | revision: sha256:a7dbc319b1438115a207e11930dc4bb3e643dcb3ec0bdd694bb36cd8fad289ec | tested: 1.37.0 | verified: 2026-12-12
    cmd ditto
    does | copy files, keeping Mac metadata
    arg | What to copy | kind: file
    arg | Where to put it | kind: folder | last
    opt | -c | Create an archive at the destination
    opt | -x | Extract the given archives
    opt | -k | Use the zip format
    opt | -z | Compress the archive with gzip
    opt | -j | Compress the archive with bzip2
    opt | --keepParent | Put the folder itself inside the archive
    opt | --sequesterRsrc | In a zip, store Mac metadata in its own folder
    opt | -v | List each folder as it is copied
    opt | -V | List every file as it is copied
    opt | -X | Do not cross into other volumes
    opt | -h, --help | Show help
    opt | --rsrc | Keep resource forks (the default)
    opt | --norsrc | Leave out resource forks
    opt | --extattr | Keep extended attributes
    opt | --noextattr | Leave out extended attributes
    opt | --qtn | Keep the quarantine mark
    opt | --noqtn | Remove the quarantine mark | risk: careful
    opt | --acl | Keep access control lists
    opt | --noacl | Leave out access control lists
    opt | --arch <arch> | Keep only this processor type in apps | kind: text
    opt | --bom <file> | Copy only what this list names | kind: file
    opt | --outBom <file> | Write a list of what was copied | kind: file
    opt | --lang <language> | With --bom, keep only this language | kind: text
    opt | --nocache | Copy without using the disk cache
    opt | --clone | Make instant clones where the disk can
    opt | --noclone | Always copy the data
    opt | --hfsCompression | Compress copied files on disk
    opt | --nohfsCompression | Do not compress copied files
    opt | --preserveHFSCompression | Keep existing disk compression
    opt | --nopreserveHFSCompression | Drop existing disk compression
    opt | --zlibCompressionLevel <level> | How hard to compress a zip, 0 to 9 | kind: number
    opt | --password | Ask for the password of an encrypted zip
    opt | --persistRootless | Keep system protection marks
    opt | --nopersistRootless | Drop system protection marks
    opt | --nonAtomicCopies | Overwrite files in place
    opt | --segmentLargeFiles | Split very large files in cpio archives
    opt | --keepBinaries | Set aside programs instead of replacing them
    opt | --keepBinariesList <file> | Record which programs were set aside | kind: file
    opt | --keepBinariesPattern <regex> | Also set aside files matching this | kind: regex
    opt | --option <key=value> | Pass a setting to the copier | kind: text
    variant macOS | macOS bundled ditto | macOS runtime image executable /usr/bin/ditto | revision: 25G342 | tested: macOS 26.7.3 | verified: 2026-12-12
    cmd mdls
    does | show a file's Spotlight metadata
    arg | A file to inspect | kind: file
    opt | -name <attribute> | Show only this attribute | kind: text
    opt | -attr <attribute> | Same as -name | kind: text
    opt | -raw | Print just the values
    opt | -nullMarker <text> | Print this for missing values with -raw | kind: text
    opt | -plist <file> | Write the result as a property list | kind: file
    variant macOS | macOS bundled mdls | macOS runtime image executable /usr/bin/mdls | revision: 25G342 | tested: macOS 26.7.3 | verified: 2026-12-12
    cmd cmp
    does | compare two files byte by byte
    arg | The first file | kind: file
    arg | The second file | kind: file
    opt | -s, --silent, --quiet | Print nothing; only set the exit status
    opt | -l, --verbose | List every byte that differs
    opt | -x | Like -l, in hexadecimal
    opt | -b, --print-bytes | Show the bytes that differ
    opt | -n <bytes>, --bytes <bytes> | Compare only this many bytes | kind: number
    opt | -i <bytes>, --ignore-initial <bytes> | Skip this many bytes first | kind: text
    opt | -h | Do not follow symbolic links
    opt | -z | Compare sizes first
    variant macOS | macOS bundled cmp | macOS runtime image executable /usr/bin/cmp | revision: 25G342 | tested: macOS 26.7.3 | verified: 2026-12-12
    variant Linux | Debian diffutils cmp | Debian bookworm-slim /usr/bin/cmp and dpkg package inventory | revision: sha256:e67eeead736ff7bbe258ef088bff683635c561b1fcfefad0806c1df4ab49ce0e | tested: diffutils 1:3.8-4 | verified: 2026-12-12
    variant Linux | BusyBox cmp | BusyBox image applet inventory | revision: sha256:a7dbc319b1438115a207e11930dc4bb3e643dcb3ec0bdd694bb36cd8fad289ec | tested: 1.37.0 | verified: 2026-12-12
    cmd comm
    does | show lines two sorted files share or not
    arg | The first sorted file | kind: file
    arg | The second sorted file | kind: file
    opt | -1 | Hide lines found only in the first file
    opt | -2 | Hide lines found only in the second file
    opt | -3 | Hide lines found in both
    opt | -i | Ignore capitals
    variant macOS | macOS bundled comm | macOS runtime image executable /usr/bin/comm | revision: 25G342 | tested: macOS 26.7.3 | verified: 2026-12-12
    variant Linux | Debian coreutils comm | Debian bookworm-slim /usr/bin/comm and dpkg package inventory | revision: sha256:e67eeead736ff7bbe258ef088bff683635c561b1fcfefad0806c1df4ab49ce0e | tested: coreutils 9.1-1 | verified: 2026-12-12
    variant Linux | BusyBox comm | BusyBox image applet inventory | revision: sha256:a7dbc319b1438115a207e11930dc4bb3e643dcb3ec0bdd694bb36cd8fad289ec | tested: 1.37.0 | verified: 2026-12-12
    cmd shasum
    does | print or check SHA checksums
    arg | A file to checksum | kind: file
    opt | -a <bits>, --algorithm <bits> | Which SHA: 1, 256, 384 or 512 | kind: text
    opt | -c, --check | Check files against a checksum list
    opt | -b, --binary | Read in binary mode
    opt | -t, --text | Read in text mode
    opt | -U, --UNIVERSAL | Treat all line endings the same
    opt | -0, --01 | Read the file as bits written as 0 and 1
    opt | --tag | Print in BSD style
    opt | -q, --quiet | When checking, only report failures
    opt | -s, --status | When checking, print nothing
    opt | --strict | Fail on badly formed checksum lines
    opt | --ignore-missing | Skip files in the list that are not here
    opt | -w, --warn | Warn about badly formed lines
    opt | -h, --help | Show help
    opt | -v, --version | Show the version
    variant macOS | macOS bundled shasum | macOS runtime image executable /usr/bin/shasum | revision: 25G342 | tested: macOS 26.7.3 | verified: 2026-12-12
    cmd md5
    does | print MD5 checksums
    arg | A file to checksum | kind: file
    opt | -q, --quiet | Print only the checksum
    opt | -r, --reverse | Put the checksum before the name
    opt | -s <text>, --string <text> | Checksum this text instead of a file | kind: text
    opt | -c <hash>, --check <hash> | Compare against this checksum | kind: text
    opt | -p, --passthrough | Copy the input through and add the checksum
    opt | -t, --time-trial | Time how fast it runs
    opt | -x, --self-test | Run the built-in tests
    opt | -b, --binary | Read in binary mode
    opt | --tag | Print in BSD style
    opt | -z, --zero | End lines with NUL
    opt | -w, --warn | Warn about badly formed lines
    opt | --strict | Fail on badly formed lines
    opt | --status | Print nothing when checking
    opt | --ignore-missing | Skip files that are not here
    opt | --help | Show help
    opt | --version | Show the version
    variant macOS | macOS bundled md5 | macOS runtime image executable /sbin/md5 | revision: 25G342 | tested: macOS 26.7.3 | verified: 2026-12-12
    cmd split
    does | cut a file into smaller pieces
    arg | The file to split | kind: file
    arg | A prefix for the pieces | kind: text
    opt | -l <lines> | Put this many lines in each piece | kind: number
    opt | -b <size> | Make pieces of this size, such as 10m | kind: text
    opt | -n <count> | Make this many pieces | kind: number
    opt | -p <pattern> | Start a new piece at each matching line | kind: regex
    opt | -d | Number the pieces instead of lettering them
    opt | -a <length> | How many characters in each ending | kind: number
    opt | -c | Never overwrite existing pieces
    variant macOS | macOS bundled split | macOS runtime image executable /usr/bin/split | revision: 25G342 | tested: macOS 26.7.3 | verified: 2026-12-12
    variant Linux | Debian coreutils split | Debian bookworm-slim /usr/bin/split and dpkg package inventory | revision: sha256:e67eeead736ff7bbe258ef088bff683635c561b1fcfefad0806c1df4ab49ce0e | tested: coreutils 9.1-1 | verified: 2026-12-12
    variant Linux | BusyBox split | BusyBox image applet inventory | revision: sha256:a7dbc319b1438115a207e11930dc4bb3e643dcb3ec0bdd694bb36cd8fad289ec | tested: 1.37.0 | verified: 2026-12-12
    cmd nl
    does | number the lines of a file
    arg | The file to number | kind: file
    opt | -b <which> | Which lines to number: a all, t non-empty, n none | kind: text
    opt | -n <format> | Number style: ln, rn or rz | kind: text
    opt | -w <width> | Width of the number column | kind: number
    opt | -s <text> | Put this between the number and the line | kind: text
    opt | -v <start> | Start counting here | kind: number
    opt | -i <step> | Count up by this much | kind: number
    opt | -h <which> | Which header lines to number | kind: text
    opt | -f <which> | Which footer lines to number | kind: text
    opt | -d <chars> | Characters that mark page sections | kind: text
    opt | -l <count> | Count this many blank lines as one | kind: number
    opt | -p | Do not restart numbering on a new page
    variant macOS | macOS bundled nl | macOS runtime image executable /usr/bin/nl | revision: 25G342 | tested: macOS 26.7.3 | verified: 2026-12-12
    variant Linux | Debian coreutils nl | Debian bookworm-slim /usr/bin/nl and dpkg package inventory | revision: sha256:e67eeead736ff7bbe258ef088bff683635c561b1fcfefad0806c1df4ab49ce0e | tested: coreutils 9.1-1 | verified: 2026-12-12
    variant Linux | BusyBox nl | BusyBox image applet inventory | revision: sha256:a7dbc319b1438115a207e11930dc4bb3e643dcb3ec0bdd694bb36cd8fad289ec | tested: 1.37.0 | verified: 2026-12-12
    cmd od
    does | show a file's bytes in octal or other forms
    arg | The file to dump | kind: file
    opt | -c | Show characters, with escapes
    opt | -a | Show names for control characters
    opt | -t <type> | Choose the format, such as x1 or c | kind: text
    opt | -A <base> | Show positions in d, o, x, or n for none | kind: text
    opt | -x | Show two-byte hexadecimal
    opt | -b | Show one-byte octal
    opt | -d | Show two-byte unsigned decimal
    opt | -j <bytes> | Skip this many bytes first | kind: text
    opt | -N <bytes> | Show only this many bytes | kind: number
    opt | -v | Show repeated lines instead of an asterisk
    opt | -o, -B | Show two-byte octal
    opt | -D | Show four-byte unsigned decimal
    opt | -s | Show two-byte signed decimal
    opt | -i | Show four-byte signed decimal
    opt | -I, -l, -L | Show long signed decimal
    opt | -O | Show four-byte octal
    opt | -X, -H | Show four-byte hexadecimal
    opt | -h | Show two-byte hexadecimal
    opt | -f | Show floating point numbers
    opt | -e, -F | Show double precision numbers
    variant macOS | macOS bundled od | macOS runtime image executable /usr/bin/od | revision: 25G342 | tested: macOS 26.7.3 | verified: 2026-12-12
    variant Linux | Debian coreutils od | Debian bookworm-slim /usr/bin/od and dpkg package inventory | revision: sha256:e67eeead736ff7bbe258ef088bff683635c561b1fcfefad0806c1df4ab49ce0e | tested: coreutils 9.1-1 | verified: 2026-12-12
    variant Linux | BusyBox od | BusyBox image applet inventory | revision: sha256:a7dbc319b1438115a207e11930dc4bb3e643dcb3ec0bdd694bb36cd8fad289ec | tested: 1.37.0 | verified: 2026-12-12
    cmd xxd
    does | show a file in hex, or turn hex back into bytes
    arg | The file to dump | kind: file
    opt | -r | Turn a hex dump back into the original file
    opt | -p | Print plain hex with no addresses
    opt | -b | Show bits instead of hex
    opt | -i | Output as a C array
    opt | -l <bytes> | Stop after this many bytes | kind: number
    opt | -s <offset> | Start at this position | kind: text
    opt | -c <columns> | Bytes on each line | kind: number
    opt | -g <bytes> | Group bytes in blocks of this size | kind: number
    opt | -u | Use capital hex letters
    opt | -d | Show positions in decimal
    opt | -e | Show as little-endian words
    opt | -o <offset> | Add this to the positions shown | kind: number
    opt | -n <name> | Name of the C array with -i | kind: text
    opt | -R <when> | Colour the output: always, auto or never | kind: text
    opt | -a | Replace runs of zero lines with an asterisk
    opt | -C | With -i, capitalise the variable names
    opt | -E | Show text as EBCDIC
    opt | -h | Show help
    opt | -v | Show the version
    opt | -seek <offset> | With -r, add this to every position | kind: number
    variant macOS | macOS bundled xxd | macOS runtime image executable /usr/bin/xxd | revision: 25G342 | tested: macOS 26.7.3 | verified: 2026-12-12
    variant Linux | BusyBox xxd | BusyBox image applet inventory | revision: sha256:a7dbc319b1438115a207e11930dc4bb3e643dcb3ec0bdd694bb36cd8fad289ec | tested: 1.37.0 | verified: 2026-12-12
    cmd hexdump
    does | show a file's bytes in hex
    arg | The file to dump | kind: file
    opt | -C | Hex and text side by side
    opt | -n <bytes> | Show only this many bytes | kind: number
    opt | -s <offset> | Skip this far in first | kind: text
    opt | -v | Show repeated lines instead of an asterisk
    opt | -x | Two-byte hexadecimal
    opt | -c | One-byte characters
    opt | -b | One-byte octal
    opt | -d | Two-byte decimal
    opt | -o | Two-byte octal
    opt | -e <format> | Use a custom output format | kind: text
    opt | -f <file> | Read the format from a file | kind: file
    variant macOS | macOS bundled hexdump | macOS runtime image executable /usr/bin/hexdump | revision: 25G342 | tested: macOS 26.7.3 | verified: 2026-12-12
    variant Linux | BusyBox hexdump | BusyBox image applet inventory | revision: sha256:a7dbc319b1438115a207e11930dc4bb3e643dcb3ec0bdd694bb36cd8fad289ec | tested: 1.37.0 | verified: 2026-12-12
    cmd strings
    does | pull readable text out of a binary file
    arg | The file to search | kind: file
    opt | -n <length> | Only strings at least this long | kind: number
    opt | -a | Search the whole file
    opt | -o | Show where each string was found
    opt | -t <format> | Show positions in d, o or x | kind: text
    opt | -arch <arch> | Search only this processor type | kind: text
    variant macOS | macOS bundled strings | macOS runtime image executable /usr/bin/strings | revision: 25G342 | tested: macOS 26.7.3 | verified: 2026-12-12
    variant Linux | BusyBox strings | BusyBox image applet inventory | revision: sha256:a7dbc319b1438115a207e11930dc4bb3e643dcb3ec0bdd694bb36cd8fad289ec | tested: 1.37.0 | verified: 2026-12-12
    cmd paste
    does | join files side by side
    arg | A file to join | kind: file
    opt | -d <list> | Separate columns with these characters | kind: text
    opt | -s | Join all the lines of each file into one line
    variant macOS | macOS bundled paste | macOS runtime image executable /usr/bin/paste | revision: 25G342 | tested: macOS 26.7.3 | verified: 2026-12-12
    variant Linux | Debian coreutils paste | Debian bookworm-slim /usr/bin/paste and dpkg package inventory | revision: sha256:e67eeead736ff7bbe258ef088bff683635c561b1fcfefad0806c1df4ab49ce0e | tested: coreutils 9.1-1 | verified: 2026-12-12
    variant Linux | BusyBox paste | BusyBox image applet inventory | revision: sha256:a7dbc319b1438115a207e11930dc4bb3e643dcb3ec0bdd694bb36cd8fad289ec | tested: 1.37.0 | verified: 2026-12-12
    cmd join
    does | match up lines of two sorted files
    arg | The first sorted file | kind: file
    arg | The second sorted file | kind: file
    opt | -t <char> | Fields are separated by this character | kind: text
    opt | -1 <field> | Match on this field of the first file | kind: number
    opt | -2 <field> | Match on this field of the second file | kind: number
    opt | -a <file> | Also print unmatched lines from file 1 or 2 | kind: number
    opt | -v <file> | Print only unmatched lines from file 1 or 2 | kind: number
    opt | -o <list> | Choose which fields to print | kind: text
    opt | -e <text> | Print this for empty fields | kind: text
    variant macOS | macOS bundled join | macOS runtime image executable /usr/bin/join | revision: 25G342 | tested: macOS 26.7.3 | verified: 2026-12-12
    variant Linux | Debian coreutils join | Debian bookworm-slim /usr/bin/join and dpkg package inventory | revision: sha256:e67eeead736ff7bbe258ef088bff683635c561b1fcfefad0806c1df4ab49ce0e | tested: coreutils 9.1-1 | verified: 2026-12-12
    cmd column
    does | line text up into columns
    arg | The file to lay out | kind: file
    opt | -t | Make a table, lining up the fields
    opt | -s <chars> | Fields are separated by these characters | kind: text
    opt | -c <width> | Fit output to this width | kind: number
    opt | -x | Fill across rows before down columns
    variant macOS | macOS bundled column | macOS runtime image executable /usr/bin/column | revision: 25G342 | tested: macOS 26.7.3 | verified: 2026-12-12
    cmd fold
    does | wrap long lines
    arg | The file to wrap | kind: file
    opt | -w <width> | Wrap at this many characters | kind: number
    opt | -s | Break at spaces, not mid-word
    opt | -b | Count bytes instead of columns
    variant macOS | macOS bundled fold | macOS runtime image executable /usr/bin/fold | revision: 25G342 | tested: macOS 26.7.3 | verified: 2026-12-12
    variant Linux | Debian coreutils fold | Debian bookworm-slim /usr/bin/fold and dpkg package inventory | revision: sha256:e67eeead736ff7bbe258ef088bff683635c561b1fcfefad0806c1df4ab49ce0e | tested: coreutils 9.1-1 | verified: 2026-12-12
    variant Linux | BusyBox fold | BusyBox image applet inventory | revision: sha256:a7dbc319b1438115a207e11930dc4bb3e643dcb3ec0bdd694bb36cd8fad289ec | tested: 1.37.0 | verified: 2026-12-12
    cmd rev
    does | reverse the characters of each line
    arg | The file to reverse | kind: file
    variant macOS | macOS bundled rev | macOS runtime image executable /usr/bin/rev | revision: 25G342 | tested: macOS 26.7.3 | verified: 2026-12-12
    variant Linux | Debian util-linux rev | Debian bookworm-slim /usr/bin/rev and dpkg package inventory | revision: sha256:e67eeead736ff7bbe258ef088bff683635c561b1fcfefad0806c1df4ab49ce0e | tested: util-linux 2.38.1-5+deb12u3 | verified: 2026-12-12
    variant Linux | BusyBox rev | BusyBox image applet inventory | revision: sha256:a7dbc319b1438115a207e11930dc4bb3e643dcb3ec0bdd694bb36cd8fad289ec | tested: 1.37.0 | verified: 2026-12-12
    cmd iconv
    does | convert text between encodings
    arg | The file to convert | kind: file
    opt | -f <encoding> | The encoding the file is in now | kind: text
    opt | -t <encoding> | The encoding to convert to | kind: text
    opt | -l | List the encodings it knows
    opt | -c | Drop characters that cannot be converted | risk: careful
    opt | -s | Do not report invalid characters
    variant macOS | macOS bundled iconv | macOS runtime image executable /usr/bin/iconv | revision: 25G342 | tested: macOS 26.7.3 | verified: 2026-12-12
    variant Linux | Debian libc-bin iconv | Debian bookworm-slim /usr/bin/iconv and dpkg package inventory | revision: sha256:e67eeead736ff7bbe258ef088bff683635c561b1fcfefad0806c1df4ab49ce0e | tested: libc-bin 2.36-9+deb12u14 | verified: 2026-12-12
    cmd textutil
    does | convert documents between formats
    arg | The documents to convert | kind: file
    opt | -convert <format> | Convert to txt, rtf, html, docx and more | kind: text
    opt | -cat <format> | Join the files into one document | kind: text
    opt | -info | Describe the files
    opt | -output <file> | Name the output file | kind: file
    opt | -stdout | Print the result instead of saving it
    opt | -stdin | Read the document from standard input
    opt | -format <format> | Treat the input as this format | kind: text
    opt | -extension <ext> | Give output files this ending | kind: text
    opt | -font <name> | Font for converted plain text | kind: text
    opt | -fontsize <points> | Font size for converted plain text | kind: number
    opt | -strip | Remove document metadata
    opt | -title <text> | Set the document's title | kind: text
    opt | -author <text> | Set the author | kind: text
    opt | -subject <text> | Set the subject | kind: text
    opt | -comment <text> | Set the comment | kind: text
    opt | -editor <text> | Set the editor | kind: text
    opt | -company <text> | Set the company | kind: text
    opt | -creationtime <time> | Set when it was created | kind: text
    opt | -modificationtime <time> | Set when it was changed | kind: text
    opt | -noload | Do not load linked resources
    opt | -nostore | Do not save linked resources
    opt | -baseurl <url> | Base address for relative links | kind: text
    opt | -timeout <seconds> | How long to wait for resources | kind: number
    opt | -textsizemultiplier <factor> | Scale all text by this much | kind: text
    opt | -prefixspaces <count> | Indent nested HTML by this much | kind: number
    opt | -help | Show help
    variant macOS | macOS bundled textutil | macOS runtime image executable /usr/bin/textutil | revision: 25G342 | tested: macOS 26.7.3 | verified: 2026-12-12
    cmd printf
    does | print text laid out by a format
    arg | The format, such as "%s" | kind: text
    arg | A value to put into it | kind: text
    opt | -v <name> | In zsh, store the result in a variable | kind: text
    variant macOS | macOS bundled printf | macOS runtime image executable /usr/bin/printf | revision: 25G342 | tested: macOS 26.7.3 | verified: 2026-12-12
    variant macOS | zsh builtin printf | /bin/zsh builtin table | revision: 25G342 | tested: zsh 5.9 | verified: 2026-12-12
    variant Linux | dash builtin printf | Debian bookworm-slim /bin/sh command lookup and dash package inventory | revision: sha256:e67eeead736ff7bbe258ef088bff683635c561b1fcfefad0806c1df4ab49ce0e | tested: dash 0.5.12-2 | verified: 2026-12-12
    variant Linux | BusyBox printf | BusyBox image applet inventory | revision: sha256:a7dbc319b1438115a207e11930dc4bb3e643dcb3ec0bdd694bb36cd8fad289ec | tested: 1.37.0 | verified: 2026-12-12
    cmd seq
    does | print a series of numbers
    arg | The first number, or the last if alone | kind: signed-number
    arg | The step or the last number | kind: signed-number
    opt | -w, --fixed-width | Pad with zeros to the same width
    opt | -s <text>, --separator <text> | Put this between numbers | kind: text
    opt | -t <text>, --terminator <text> | Print this at the end | kind: text
    opt | -f <format>, --format <format> | Format each number, printf style | kind: text
    variant macOS | macOS bundled seq | macOS runtime image executable /usr/bin/seq | revision: 25G342 | tested: macOS 26.7.3 | verified: 2026-12-12
    variant Linux | Debian coreutils seq | Debian bookworm-slim /usr/bin/seq and dpkg package inventory | revision: sha256:e67eeead736ff7bbe258ef088bff683635c561b1fcfefad0806c1df4ab49ce0e | tested: coreutils 9.1-1 | verified: 2026-12-12
    variant Linux | BusyBox seq | BusyBox image applet inventory | revision: sha256:a7dbc319b1438115a207e11930dc4bb3e643dcb3ec0bdd694bb36cd8fad289ec | tested: 1.37.0 | verified: 2026-12-12
    cmd bc
    does | calculate
    arg | A file of calculations | kind: file
    opt | -l, --mathlib | Load maths functions and use 20 decimal places
    opt | -q, --quiet | Do not print the welcome message
    opt | -e <expression>, --expression <expression> | Calculate this, then exit | kind: text
    opt | -f <file>, --file <file> | Run calculations from a file | kind: file
    opt | -i, --interactive | Behave as if typed at a terminal
    opt | -s, --standard | Stick to the POSIX language
    opt | -w, --warn | Warn about non-standard features
    opt | -S <places>, --scale <places> | Start with this many decimal places | kind: number
    opt | -I <base>, --ibase <base> | Read numbers in this base | kind: number
    opt | -O <base>, --obase <base> | Print numbers in this base | kind: number
    opt | -E <seed>, --seed <seed> | Seed the random numbers | kind: text
    opt | -g, --global-stacks | Make settings local to functions
    opt | -L, --no-line-length | Never wrap long numbers
    opt | -P, --no-prompt | Hide the prompt
    opt | -R, --no-read-prompt | Hide the input prompt
    opt | -r <word>, --redefine <word> | Let a keyword be used as a name | kind: text
    opt | -z, --leading-zeroes | Print 0.5 rather than .5
    opt | -c, --digit-clamp | Clamp digits too big for the base
    opt | -C, --no-digit-clamp | Do not clamp large digits
    opt | -h, --help | Show help
    opt | -v, -V, --version | Show the version
    variant macOS | macOS bundled bc | macOS runtime image executable /usr/bin/bc | revision: 25G342 | tested: macOS 26.7.3 | verified: 2026-12-12
    variant Linux | BusyBox bc | BusyBox image applet inventory | revision: sha256:a7dbc319b1438115a207e11930dc4bb3e643dcb3ec0bdd694bb36cd8fad289ec | tested: 1.37.0 | verified: 2026-12-12
    cmd patch
    does | apply a file of changes
    arg | The file to change | kind: file
    arg | The patch to apply | kind: file
    opt | -p <count>, --strip <count> | Drop this many folders from paths in the patch | kind: number
    opt | -i <file>, --input <file> | Read the patch from this file | kind: file
    opt | -R, --reverse | Undo the patch
    opt | -C, --check, --dry-run | Check it would apply, changing nothing
    opt | -b, --backup | Keep a copy of each original
    opt | -d <folder>, --directory <folder> | Change to this folder first | kind: folder
    opt | -o <file>, --output <file> | Write the result to a new file | kind: file
    opt | -r <file>, --reject-file <file> | Put failed pieces in this file | kind: file
    opt | -s, --quiet, --silent | Only report errors
    opt | -f, --force | Do not ask questions | risk: careful
    opt | -t, --batch | Do not ask; skip patches that look reversed
    opt | -N, --forward | Skip changes already applied
    opt | -l, --ignore-whitespace | Match even if spacing differs
    opt | -F <lines>, --fuzz <lines> | How much mismatched context to allow | kind: number
    opt | -u, --unified | The patch is a unified diff
    opt | -c, --context | The patch is a context diff
    opt | -n, --normal | The patch is a plain diff
    opt | -e, --ed | The patch is an ed script
    opt | -E, --remove-empty-files | Delete files the patch leaves empty | risk: careful
    opt | -D <symbol>, --ifdef <symbol> | Wrap changes in #ifdef | kind: text
    opt | -g <number>, --get <number> | Control fetching from version control | kind: text
    opt | -B <prefix>, --prefix <prefix> | Prefix for backup names | kind: text
    opt | -Y <prefix>, --basename-prefix <prefix> | Prefix for backup file names | kind: text
    opt | -z <suffix>, --suffix <suffix> | Ending for backup names | kind: text
    opt | --backup-if-mismatch | Back up when a patch does not fit exactly
    opt | --no-backup-if-mismatch | Do not back up inexact patches
    opt | -T, --set-time | Use the file times in the patch
    opt | -Z, --set-utc | Use the file times in the patch, as UTC
    opt | --quoting-style <style> | How to quote file names | kind: text
    opt | -x <number>, --debug <number> | Debugging level | kind: number
    opt | --posix | Follow the POSIX standard strictly
    opt | -v, --version | Show the version
    opt | --help | Show help
    variant macOS | macOS bundled patch | macOS runtime image executable /usr/bin/patch | revision: 25G342 | tested: macOS 26.7.3 | verified: 2026-12-12
    variant Linux | BusyBox patch | BusyBox image applet inventory | revision: sha256:a7dbc319b1438115a207e11930dc4bb3e643dcb3ec0bdd694bb36cd8fad289ec | tested: 1.37.0 | verified: 2026-12-12
    cmd vim
    does | edit text in the terminal
    arg | The file to edit | kind: file
    opt | -R | Open read-only
    opt | -d | Compare files side by side
    opt | -o | Open each file in a horizontal split
    opt | -O | Open each file in a vertical split
    opt | -p | Open each file in a tab
    opt | -n | Do not use a swap file
    opt | -r | Recover a file after a crash
    opt | -u <file> | Use this settings file, or NONE | kind: text
    opt | -c <command> | Run this command after opening | kind: text
    opt | -b | Edit as a binary file
    opt | -e | Start in Ex mode
    opt | -v | Start in normal editing mode
    opt | -M | Do not allow any changes
    opt | -m | Do not allow saving
    opt | -N | Behave as Vim, not old vi
    opt | -Z | Restricted mode, no shell commands
    opt | -h, --help | Show help
    opt | --version | Show the version
    opt | --noplugin | Do not load plugins
    opt | -t <tag> | Open at the definition of this tag | kind: text
    opt | -q <errorfile> | Step through the errors listed in this file | kind: file
    opt | -A | Start in right-to-left Arabic mode
    opt | -C | Behave like the original vi
    opt | -D | Debug the startup commands
    opt | -E | Start in the improved Ex line mode
    opt | -f | Stay attached to the terminal (graphical version)
    opt | -F | Start in Farsi mode
    opt | -g | Open the graphical version
    opt | -H | Start in right-to-left mode
    opt | -i <file> | Keep history and marks in this file | kind: file
    opt | -l | Set up for editing Lisp
    opt | -L | List files left over from a crash, like -r
    opt | -nb | Act as an editor server for NetBeans
    opt | -s | Keep quiet, for scripts that use Ex mode
    opt | -S <file> | Run this Vim script after opening | kind: file
    opt | -T <terminal> | Say what kind of terminal this is | kind: text
    opt | -V | Show what Vim loads as it starts
    opt | -w <file> | Record every key you type to this file | kind: file
    opt | -W <file> | Like -w, but replace the file | kind: file | risk: careful
    opt | -x | Encrypt the file with a password
    opt | -X | Do not connect to the X display server
    opt | -Y | Do not connect to the Wayland display server
    opt | -y | Easy mode, which behaves like a plain editor
    opt | --clean | Ignore your settings and plugins
    opt | --cmd <command> | Run a command before reading your settings | kind: text
    opt | --literal | Take file names as written, with no wildcards
    opt | --log <file> | Write a debugging log | kind: file
    opt | --nofork | Stay attached to the terminal (graphical version)
    opt | --not-a-term | Do not warn when there is no terminal
    opt | --remote | Open the files in a Vim that is already running
    opt | --remote-expr <expression> | Ask a running Vim to work something out | kind: text
    opt | --remote-send <keys> | Type these keys into a running Vim | kind: text
    opt | --remote-silent | Like --remote, with no warning if none is running
    opt | --remote-wait | Like --remote, and wait until you finish
    opt | --remote-wait-silent | Like --remote-wait, with no warning if none is running
    opt | --serverlist | List the running Vim servers
    opt | --servername <name> | Name this Vim, or pick which one to talk to | kind: text
    opt | --clientserver <method> | How running Vims talk to each other | kind: text
    opt | --startuptime <file> | Record how long each part of startup takes | kind: file
    opt | --ttyfail | Quit if there is no terminal
    variant macOS | macOS bundled vim | macOS runtime image executable /usr/bin/vim | revision: 25G342 | tested: macOS 26.7.3 | verified: 2026-12-12
    cmd nano
    does | edit text in a simple terminal editor
    arg | The file to edit | kind: file
    opt | -v | View the file without changing it
    opt | -w | Do not wrap long lines
    opt | -b | Wrap long lines as you type
    opt | -a | Show hidden files in the file browser
    opt | -d | Make Delete remove the character under the cursor
    opt | -e | Complete file names
    opt | -k | Cut only from the cursor to the end of the line
    opt | -m | Use the mouse, inside an X terminal
    opt | -o <folder> | Only allow files inside this folder | kind: folder
    opt | -s <speller> | Spell-check with this program | kind: text
    opt | -t | Save on exit without asking | risk: careful
    opt | -x | Hide the key help at the bottom
    opt | -z | Let Control-Z pause the editor
    opt | -j | Allow jumping to a folder in the file browser
    opt | -g | Show the cursor beside the selection in the file browser
    opt | -f | Use function keys for commands
    opt | -p | Pass Control-Q and Control-S through
    opt | -q | Prefer the terminal's own key definitions
    opt | -h | List the options
    opt | -Q <text> | The mark that starts a quoted line | kind: text
    opt | -W <characters> | Characters that split one word into two | kind: text
    opt | -version | Show the version
    opt | -setlocale_ctype | Use your language's character settings
    variant macOS | macOS bundled nano | macOS runtime image executable /usr/bin/nano | revision: 25G342 | tested: macOS 26.7.3 | verified: 2026-12-12
    cmd gzip
    does | compress files
    arg | A file to compress | kind: file
    opt | -d, --decompress, --uncompress | Unpack instead of compressing
    opt | -k, --keep | Keep the original file
    opt | -c, --stdout, --to-stdout | Write to the screen or a pipe, keeping the file
    opt | -r, --recursive | Compress every file inside folders
    opt | -l, --list | Show sizes and how much was saved
    opt | -t, --test | Check the file is not damaged
    opt | -f, --force | Overwrite without asking | risk: careful
    opt | -v, --verbose | Show how much each file shrank
    opt | -9, --best | Compress as small as possible
    opt | -1, --fast | Compress as fast as possible
    opt | -q, --quiet | Hide warnings
    opt | -n, --no-name | Do not store the name and date
    opt | -N, --name | Restore the stored name and date
    opt | -S <suffix>, --suffix <suffix> | Use this ending instead of .gz | kind: text
    opt | -h, --help | Show help
    opt | -V, --version | Show the version
    opt | -L, --license | Show the licence
    variant macOS | macOS bundled gzip | macOS runtime image executable /usr/bin/gzip | revision: 25G342 | tested: macOS 26.7.3 | verified: 2026-12-12
    variant Linux | Debian gzip gzip | Debian bookworm-slim /usr/bin/gzip and dpkg package inventory | revision: sha256:e67eeead736ff7bbe258ef088bff683635c561b1fcfefad0806c1df4ab49ce0e | tested: gzip 1.12-1 | verified: 2026-12-12
    variant Linux | BusyBox gzip | BusyBox image applet inventory | revision: sha256:a7dbc319b1438115a207e11930dc4bb3e643dcb3ec0bdd694bb36cd8fad289ec | tested: 1.37.0 | verified: 2026-12-12
    cmd gunzip
    does | unpack .gz files
    arg | A compressed file | kind: file
    opt | -k, --keep | Keep the compressed file
    opt | -c, --stdout | Print the contents instead of writing a file
    opt | -f, --force | Overwrite without asking | risk: careful
    opt | -l, --list | Show sizes without unpacking
    opt | -t, --test | Check the file is not damaged
    opt | -v, --verbose | Show each file as it is unpacked
    opt | -r, --recursive | Unpack every .gz inside folders
    opt | -N, --name | Restore the stored name
    opt | -d, --decompress, --uncompress | Unpack, which gunzip does anyway
    opt | -h, --help | Show a short summary of the options
    opt | -L, --license | Show the licence
    opt | -n, --no-name | Ignore the name and time stored inside
    opt | -q, --quiet | Hide warnings
    opt | -S, --suffix <suffix> | Also accept this file ending | kind: text
    opt | -V, --version | Show the version
    variant macOS | macOS bundled gunzip | macOS runtime image executable /usr/bin/gunzip | revision: 25G342 | tested: macOS 26.7.3 | verified: 2026-12-12
    variant Linux | Debian gzip gunzip | Debian bookworm-slim /usr/bin/gunzip and dpkg package inventory | revision: sha256:e67eeead736ff7bbe258ef088bff683635c561b1fcfefad0806c1df4ab49ce0e | tested: gzip 1.12-1 | verified: 2026-12-12
    variant Linux | BusyBox gunzip | BusyBox image applet inventory | revision: sha256:a7dbc319b1438115a207e11930dc4bb3e643dcb3ec0bdd694bb36cd8fad289ec | tested: 1.37.0 | verified: 2026-12-12
    cmd bzip2
    does | compress files more tightly than gzip
    arg | A file to compress | kind: file
    opt | -d, --decompress | Unpack instead
    opt | -z, --compress | Compress (the default)
    opt | -k, --keep | Keep the original file
    opt | -c, --stdout | Write to the screen or a pipe
    opt | -t, --test | Check the file is not damaged
    opt | -f, --force | Overwrite existing files | risk: careful
    opt | -v, --verbose | Show how much each file shrank
    opt | -q, --quiet | Hide warnings
    opt | -s, --small | Use less memory
    opt | -9, --best | Largest block size
    opt | -1, --fast | Smallest block size
    opt | -h, --help | Show help
    variant macOS | macOS bundled bzip2 | macOS runtime image executable /usr/bin/bzip2 | revision: 25G342 | tested: macOS 26.7.3 | verified: 2026-12-12
    variant Linux | BusyBox bzip2 | BusyBox image applet inventory | revision: sha256:a7dbc319b1438115a207e11930dc4bb3e643dcb3ec0bdd694bb36cd8fad289ec | tested: 1.37.0 | verified: 2026-12-12
    cmd xz
    does | compress files very tightly
    arg | A file to compress | kind: file
    opt | -d, --decompress | Unpack instead
    opt | -z, --compress | Compress (the default)
    opt | -k, --keep | Keep the original file
    opt | -c, --stdout | Write to the screen or a pipe
    opt | -t, --test | Check the file is not damaged
    opt | -l, --list | Show information about a .xz file
    opt | -f, --force | Overwrite existing files | risk: careful
    opt | -v, --verbose | Show progress
    opt | -q, --quiet | Hide warnings
    opt | -9 | Compress as small as possible
    opt | -e, --extreme | Try even harder, much more slowly
    opt | -T <count>, --threads <count> | Use this many processors, 0 for all | kind: number
    variant Linux | BusyBox xz | BusyBox image applet inventory | revision: sha256:a7dbc319b1438115a207e11930dc4bb3e643dcb3ec0bdd694bb36cd8fad289ec | tested: 1.37.0 | verified: 2026-12-12
    cmd zcat
    does | print what is inside a compressed file
    arg | A compressed file | kind: file
    opt | -f | Also print files that are not compressed
    opt | -l | Show sizes instead of contents
    opt | -c, --stdout, --to-stdout | Print to the screen, which zcat does anyway
    opt | -d, --decompress, --uncompress | Unpack, which zcat does anyway
    opt | -h, --help | Show a short summary of the options
    opt | -k, --keep | Keep the compressed file, which zcat does anyway
    opt | -L, --license | Show the licence
    opt | -N, --name | Use the name stored inside the file
    opt | -n, --no-name | Ignore the name and time stored inside
    opt | -q, --quiet | Hide warnings
    opt | -r, --recursive | Read every compressed file inside folders
    opt | -S, --suffix <suffix> | Also accept this file ending | kind: text
    opt | -t, --test | Check the file is not damaged
    opt | -v, --verbose | Say more about each file
    opt | -V, --version | Show the version
    opt | -9, --best | A compression level, with no effect when reading
    variant macOS | macOS bundled zcat | macOS runtime image executable /usr/bin/zcat | revision: 25G342 | tested: macOS 26.7.3 | verified: 2026-12-12
    variant Linux | Debian gzip zcat | Debian bookworm-slim /usr/bin/zcat and dpkg package inventory | revision: sha256:e67eeead736ff7bbe258ef088bff683635c561b1fcfefad0806c1df4ab49ce0e | tested: gzip 1.12-1 | verified: 2026-12-12
    variant Linux | BusyBox zcat | BusyBox image applet inventory | revision: sha256:a7dbc319b1438115a207e11930dc4bb3e643dcb3ec0bdd694bb36cd8fad289ec | tested: 1.37.0 | verified: 2026-12-12
    cmd cpio
    does | pack and unpack cpio archives
    arg | A pattern or destination folder | kind: text
    opt | -i | Unpack an archive from standard input
    opt | -o | Pack the files named on standard input
    opt | -p | Copy files into another folder
    opt | -t, --list | List the contents
    opt | -d, --make-directories | Create folders as needed
    opt | -v, --verbose | Name each file
    opt | -u, --unconditional | Overwrite newer files | risk: careful
    opt | -m, --preserve-modification-time | Keep file dates
    opt | -0, --null | Names are separated by NUL
    opt | -F <file>, --file <file> | Use this archive file | kind: file
    opt | -I <file> | Read the archive from this file | kind: file
    opt | -O <file> | Write the archive to this file | kind: file
    opt | -H <format>, --format <format> | Archive format to write | kind: text
    opt | -E <file> | Read name patterns from this file | kind: file
    opt | -f <pattern> | Skip files matching this | kind: glob
    opt | -a | Leave access times unchanged
    opt | -A | Append to an archive
    opt | -B | Write in blocks of 5120 bytes
    opt | -C <bytes> | Write in blocks of this size | kind: number
    opt | -c | Use the old portable format
    opt | -L | Follow symbolic links
    opt | -l, --link | Make links instead of copies
    opt | -r | Ask for a new name for each file
    opt | -V, --dot | Print a dot for each file
    opt | -y | Compress with bzip2
    opt | -z | Compress with gzip
    opt | -j | Same as -y
    opt | -J, --xz | Compress with xz
    opt | -Z | Compress with compress
    opt | --lzma | Compress with lzma
    opt | --lz4 | Compress with lz4
    opt | --zstd | Compress with zstd
    opt | --lrzip | Compress with lrzip
    opt | --lzop | Compress with lzop
    opt | -6, --pwb | Read the old PWB binary format
    opt | -7, --binary | Write the binary format
    opt | -n, --numeric-uid-gid | With -t, show owners as numbers
    opt | -R <owner>, --owner <owner> | Set the owner of files | kind: text
    opt | --preserve-owner | Restore file owners
    opt | --no-preserve-owner | Do not restore file owners
    opt | --insecure | Skip safety checks when unpacking | risk: careful
    opt | --passphrase <passphrase> | Password for an encrypted archive | kind: text
    opt | --quiet | Print less
    opt | -h, --help | Show help
    opt | --version | Show the version
    variant macOS | macOS bundled cpio | macOS runtime image executable /usr/bin/cpio | revision: 25G342 | tested: macOS 26.7.3 | verified: 2026-12-12
    variant Linux | BusyBox cpio | BusyBox image applet inventory | revision: sha256:a7dbc319b1438115a207e11930dc4bb3e643dcb3ec0bdd694bb36cd8fad289ec | tested: 1.37.0 | verified: 2026-12-12
    cmd top
    does | show running processes, updating live
    opt | -o <key> | Sort by cpu, mem, time and so on | kind: text
    opt | -n <count> | Show only this many processes | kind: number
    opt | -l <samples> | Print this many snapshots, then exit | kind: number
    opt | -s <seconds> | Wait this long between updates | kind: number
    opt | -stats <list> | Choose the columns to show | kind: text
    opt | -pid <pid> | Watch only this process | kind: number
    opt | -user <user>, -U <user> | Only this user's processes | kind: text
    opt | -u | Sort by processor use, then time
    opt | -O <key> | Second sort key | kind: text
    opt | -a | Count events since top started
    opt | -d | Show changes since the last update
    opt | -e | Show total counts
    opt | -c <mode> | Choose how events are counted | kind: text
    opt | -F | Skip shared library statistics
    opt | -f | Include shared library statistics
    opt | -i <samples> | How often to refresh library figures | kind: number
    opt | -R | Do not walk each process's memory map
    opt | -r | Walk each process's memory map
    opt | -S | Show swap statistics
    opt | -ncols <columns> | Width when printing snapshots | kind: number
    opt | -h | Show help
    variant macOS | macOS bundled top | macOS runtime image executable /usr/bin/top | revision: 25G342 | tested: macOS 26.7.3 | verified: 2026-12-12
    variant Linux | BusyBox top | BusyBox image applet inventory | revision: sha256:a7dbc319b1438115a207e11930dc4bb3e643dcb3ec0bdd694bb36cd8fad289ec | tested: 1.37.0 | verified: 2026-12-12
    cmd pgrep
    does | find process IDs by name
    arg | Part of the process name | kind: regex
    opt | -l | Show the name as well as the ID
    opt | -f | Match against the whole command line
    opt | -i | Ignore capitals
    opt | -x | The name must match exactly
    opt | -n | Only the newest match
    opt | -o | Only the oldest match
    opt | -u <user> | Only this user's processes | kind: text
    opt | -U <user> | Only processes started by this real user | kind: text
    opt | -G <group> | Only this group's processes | kind: text
    opt | -g <group> | Only this process group | kind: text
    opt | -P <pid> | Only children of this process | kind: number
    opt | -t <terminal> | Only processes on this terminal | kind: text
    opt | -v | Show everything that does not match
    opt | -d <text> | Put this between the IDs | kind: text
    opt | -a | Include parent processes of this one
    opt | -q | Print nothing; only set the exit status
    opt | -F <file> | Match the process ID stored in a file | kind: file
    opt | -L | With -F, require the file to be locked
    variant macOS | macOS bundled pgrep | macOS runtime image executable /usr/bin/pgrep | revision: 25G342 | tested: macOS 26.7.3 | verified: 2026-12-12
    variant Linux | BusyBox pgrep | BusyBox image applet inventory | revision: sha256:a7dbc319b1438115a207e11930dc4bb3e643dcb3ec0bdd694bb36cd8fad289ec | tested: 1.37.0 | verified: 2026-12-12
    cmd pkill
    does | end processes by name
    arg | Part of the process name | kind: regex
    opt | -f | Match against the whole command line
    opt | -i | Ignore capitals
    opt | -x | The name must match exactly
    opt | -n | Only the newest match
    opt | -o | Only the oldest match
    opt | -u <user> | Only this user's processes | kind: text
    opt | -P <pid> | Only children of this process | kind: number
    opt | -I | Ask before each one
    opt | -l | Show what is being signalled
    opt | -9 | Force it to stop, with no cleanup | risk: destructive
    opt | -HUP | Ask it to reload its settings
    opt | -STOP | Pause it
    opt | -CONT | Resume it
    opt | -F <pidfile> | Match the process whose ID is stored in this file | kind: file
    opt | -G <gid> | Only processes with this real group ID | kind: text
    opt | -L | Require the -F file to be locked, as a running service does
    opt | -U <uid> | Only processes run by this real user | kind: text
    opt | -a | Let this command's own parent processes match too
    opt | -g <pgrp> | Only processes in this process group | kind: text
    opt | -t <tty> | Only processes on this terminal | kind: text
    opt | -v | Match everything except the pattern | risk: destructive
    variant macOS | macOS bundled pkill | macOS runtime image executable /usr/bin/pkill | revision: 25G342 | tested: macOS 26.7.3 | verified: 2026-12-12
    variant Linux | BusyBox pkill | BusyBox image applet inventory | revision: sha256:a7dbc319b1438115a207e11930dc4bb3e643dcb3ec0bdd694bb36cd8fad289ec | tested: 1.37.0 | verified: 2026-12-12
    cmd killall
    does | end every process with a name
    arg | The exact process name | kind: text
    opt | -9 | Force them to stop, with no cleanup | risk: destructive
    opt | -HUP | Ask them to reload their settings
    opt | -u <user> | Only this user's processes | kind: text
    opt | -m | Treat the name as a pattern
    opt | -I | Ask before each one
    opt | -v | Say what is being done
    opt | -s | Show what would be done, doing nothing
    opt | -d | Explain in detail, doing nothing
    opt | -c <name> | Only processes of this name, with -u or -t | kind: text
    opt | -t <terminal> | Only processes on this terminal | kind: text
    opt | -e | Match the effective user
    opt | -q | Do not complain if nothing matches
    opt | -l | List the signal names
    opt | -z | Include finished processes
    opt | -help | Show help
    variant macOS | macOS bundled killall | macOS runtime image executable /usr/bin/killall | revision: 25G342 | tested: macOS 26.7.3 | verified: 2026-12-12
    variant Linux | BusyBox killall | BusyBox image applet inventory | revision: sha256:a7dbc319b1438115a207e11930dc4bb3e643dcb3ec0bdd694bb36cd8fad289ec | tested: 1.37.0 | verified: 2026-12-12
    cmd nice
    opt | -n <amount> | How much to lower its priority, up to 20 | kind: number
    variant macOS | macOS bundled nice | macOS runtime image executable /usr/bin/nice | revision: 25G342 | tested: macOS 26.7.3 | verified: 2026-12-12
    variant Linux | Debian coreutils nice | Debian bookworm-slim /usr/bin/nice and dpkg package inventory | revision: sha256:e67eeead736ff7bbe258ef088bff683635c561b1fcfefad0806c1df4ab49ce0e | tested: coreutils 9.1-1 | verified: 2026-12-12
    variant Linux | BusyBox nice | BusyBox image applet inventory | revision: sha256:a7dbc319b1438115a207e11930dc4bb3e643dcb3ec0bdd694bb36cd8fad289ec | tested: 1.37.0 | verified: 2026-12-12
    cmd renice
    does | change the priority of a running process
    arg | The new priority, -20 to 20 | kind: signed-number
    arg | A process ID | kind: number
    opt | -n <amount> | Add this much to the current priority | kind: signed-number
    opt | -p | The numbers are process IDs (the default)
    opt | -g | The numbers are process groups
    opt | -u | The names are users
    variant macOS | macOS bundled renice | macOS runtime image executable /usr/bin/renice | revision: 25G342 | tested: macOS 26.7.3 | verified: 2026-12-12
    variant Linux | Debian bsdutils renice | Debian bookworm-slim /usr/bin/renice and dpkg package inventory | revision: sha256:e67eeead736ff7bbe258ef088bff683635c561b1fcfefad0806c1df4ab49ce0e | tested: bsdutils 1:2.38.1-5+deb12u3 | verified: 2026-12-12
    variant Linux | BusyBox renice | BusyBox image applet inventory | revision: sha256:a7dbc319b1438115a207e11930dc4bb3e643dcb3ec0bdd694bb36cd8fad289ec | tested: 1.37.0 | verified: 2026-12-12
    cmd nohup
    arg | The command to keep running
    variant macOS | macOS bundled nohup | macOS runtime image executable /usr/bin/nohup | revision: 25G342 | tested: macOS 26.7.3 | verified: 2026-12-12
    variant Linux | Debian coreutils nohup | Debian bookworm-slim /usr/bin/nohup and dpkg package inventory | revision: sha256:e67eeead736ff7bbe258ef088bff683635c561b1fcfefad0806c1df4ab49ce0e | tested: coreutils 9.1-1 | verified: 2026-12-12
    variant Linux | BusyBox nohup | BusyBox image applet inventory | revision: sha256:a7dbc319b1438115a207e11930dc4bb3e643dcb3ec0bdd694bb36cd8fad289ec | tested: 1.37.0 | verified: 2026-12-12
    cmd time
    opt | -p | Print in the plain POSIX format
    opt | -l | Also show memory and system statistics
    opt | -h | Show times in hours, minutes and seconds
    opt | -o <file> | Write the timing to a file | kind: file
    opt | -a | With -o, add to the file
    variant macOS | macOS bundled time | macOS runtime image executable /usr/bin/time | revision: 25G342 | tested: macOS 26.7.3 | verified: 2026-12-12
    variant Linux | BusyBox time | BusyBox image applet inventory | revision: sha256:a7dbc319b1438115a207e11930dc4bb3e643dcb3ec0bdd694bb36cd8fad289ec | tested: 1.37.0 | verified: 2026-12-12
    cmd sleep
    does | wait for a while
    arg | Seconds, or with s, m, h or d | kind: text
    variant macOS | macOS bundled sleep | macOS runtime image executable /bin/sleep | revision: 25G342 | tested: macOS 26.7.3 | verified: 2026-12-12
    variant Linux | Debian coreutils sleep | Debian bookworm-slim /usr/bin/sleep and dpkg package inventory | revision: sha256:e67eeead736ff7bbe258ef088bff683635c561b1fcfefad0806c1df4ab49ce0e | tested: coreutils 9.1-1 | verified: 2026-12-12
    variant Linux | BusyBox sleep | BusyBox image applet inventory | revision: sha256:a7dbc319b1438115a207e11930dc4bb3e643dcb3ec0bdd694bb36cd8fad289ec | tested: 1.37.0 | verified: 2026-12-12
    cmd vm_stat
    does | show how memory is being used
    arg | Seconds between updates | kind: number
    opt | -c <count> | Stop after this many updates | kind: number
    variant macOS | macOS bundled vm_stat | macOS runtime image executable /usr/bin/vm_stat | revision: 25G342 | tested: macOS 26.7.3 | verified: 2026-12-12
    cmd sample
    does | record what a process is busy doing
    arg | A process ID or name | kind: text
    arg | How many seconds to record | kind: number
    opt | -file <file> | Save the report to this file | kind: file
    opt | -mayDie | Record details in case the process exits
    opt | -wait | Wait for the process to start
    opt | -fullPaths | Show full paths in the report
    variant macOS | macOS bundled sample | macOS runtime image executable /usr/bin/sample | revision: 25G342 | tested: macOS 26.7.3 | verified: 2026-12-12
    cmd fs_usage
    does | watch which files programs are touching
    arg | A process name or ID to watch | kind: text
    opt | -w | Wider output with more detail
    opt | -f <filter> | Only network, filesys, pathname or exec events | kind: text
    opt | -t <seconds> | Stop after this many seconds | kind: number
    opt | -e | Leave out this tool and the listed processes
    opt | -b | Add boot cache notes to disk events
    opt | -F | Cut long paths from the right
    opt | -R <file> | Read a saved trace file | kind: file
    opt | -S <time> | With -R, start at this time | kind: text
    opt | -E <time> | With -R, end at this time | kind: text
    variant macOS | macOS bundled fs_usage | macOS runtime image executable /usr/bin/fs_usage | revision: 25G342 | tested: macOS 26.7.3 | verified: 2026-12-12
    cmd uname
    no-args | macOS uname(1) synopsis lists options only
    does | print the name of the system
    opt | -a | Print everything
    opt | -s | The system name, such as Darwin
    opt | -o | Same as -s
    opt | -r | The kernel release number
    opt | -v | The kernel version in full
    opt | -m | The hardware type, such as arm64 or x86_64
    opt | -p | The processor type
    opt | -n | This computer's network name
    variant macOS | macOS bundled uname | macOS runtime image executable /usr/bin/uname | revision: 25G342 | tested: macOS 26.7.3 | verified: 2026-12-12
    variant Linux | Debian coreutils uname | Debian bookworm-slim /usr/bin/uname and dpkg package inventory | revision: sha256:e67eeead736ff7bbe258ef088bff683635c561b1fcfefad0806c1df4ab49ce0e | tested: coreutils 9.1-1 | verified: 2026-12-12
    variant Linux | BusyBox uname | BusyBox image applet inventory | revision: sha256:a7dbc319b1438115a207e11930dc4bb3e643dcb3ec0bdd694bb36cd8fad289ec | tested: 1.37.0 | verified: 2026-12-12
    cmd sw_vers
    variant macOS | Apple sw_vers | macOS sw_vers(1) and /usr/bin/sw_vers | revision: 25G342 | tested: macOS 26.7.3 | verified: 2026-12-12
    no-args | macOS sw_vers(1) synopsis lists options only
    stream stdin | none
    stream stdout | text | Prints version fields or usage
    stream stderr | text | Reports errors
    effect write | none
    effect delete | none
    effect network | none
    access | ordinary
    does | print the macOS version
    opt | --productName | Print only the product name
    opt | --productVersion | Print only the version number
    opt | --productVersionExtra | Print only the rapid update letter
    opt | --buildVersion | Print only the build number
    cmd sysctl
    does | read or set kernel settings
    arg | The name of a setting | kind: text
    opt | -a | List every setting
    opt | -n | Print only the value
    opt | -d | Describe the setting
    opt | -h | Print numbers people can read
    opt | -N | Print only names
    opt | -t | Print each setting's type
    opt | -W | List only settings that can be changed
    opt | -e | Separate name and value with =
    opt | -b | Print the raw bytes
    opt | -x | Print as hex
    opt | -X | Print every setting as hex
    opt | -A | List everything, including unusual values
    opt | -o | Show values normally hidden
    opt | -l | Show the length of each value
    opt | -F | Show the format of each value
    opt | -q | Hide some warnings
    opt | -i | Ignore unknown names
    opt | -f <file> | Set values listed in a file | kind: file
    opt | -B <bytes> | Size of the read buffer | kind: number
    variant macOS | macOS bundled sysctl | macOS runtime image executable /usr/sbin/sysctl | revision: 25G342 | tested: macOS 26.7.3 | verified: 2026-12-12
    variant Linux | BusyBox sysctl | BusyBox image applet inventory | revision: sha256:a7dbc319b1438115a207e11930dc4bb3e643dcb3ec0bdd694bb36cd8fad289ec | tested: 1.37.0 | verified: 2026-12-12
    cmd system_profiler
    does | report on this Mac's hardware and software
    arg | The kind of information, such as SPHardwareDataType | kind: text
    opt | -listDataTypes | List the kinds of information available
    opt | -json | Print as JSON
    opt | -xml | Print as XML
    opt | -detailLevel <level> | mini, basic or full | kind: text
    opt | -timeout <seconds> | Give up after this long | kind: number
    opt | -usage | Show help with examples
    variant macOS | macOS bundled system_profiler | macOS runtime image executable /usr/sbin/system_profiler | revision: 25G342 | tested: macOS 26.7.3 | verified: 2026-12-12
    cmd hostname
    does | print this computer's network name
    opt | -s | Leave off the domain
    opt | -f | Include the domain
    opt | -d | Print only the domain
    variant macOS | macOS bundled hostname | macOS runtime image executable /bin/hostname | revision: 25G342 | tested: macOS 26.7.3 | verified: 2026-12-12
    variant Linux | Debian hostname hostname | Debian bookworm-slim /usr/bin/hostname and dpkg package inventory | revision: sha256:e67eeead736ff7bbe258ef088bff683635c561b1fcfefad0806c1df4ab49ce0e | tested: hostname 3.23+nmu1 | verified: 2026-12-12
    variant Linux | BusyBox hostname | BusyBox image applet inventory | revision: sha256:a7dbc319b1438115a207e11930dc4bb3e643dcb3ec0bdd694bb36cd8fad289ec | tested: 1.37.0 | verified: 2026-12-12
    cmd uptime
    no-args | macOS uptime(1) synopsis lists options only
    does | show how long the Mac has been running
    opt | --libxo | Print as JSON, XML or HTML
    variant macOS | macOS bundled uptime | macOS runtime image executable /usr/bin/uptime | revision: 25G342 | tested: macOS 26.7.3 | verified: 2026-12-12
    variant Linux | BusyBox uptime | BusyBox image applet inventory | revision: sha256:a7dbc319b1438115a207e11930dc4bb3e643dcb3ec0bdd694bb36cd8fad289ec | tested: 1.37.0 | verified: 2026-12-12
    cmd w
    does | show who is logged in and what they are doing
    arg | A user to show | kind: text
    opt | -h | Leave out the heading
    opt | -i | Sort by how long they have been idle
    opt | --libxo <format> | Print as JSON, XML or HTML | kind: text
    opt | -n | Show network addresses as numbers
    variant macOS | macOS bundled w | macOS runtime image executable /usr/bin/w | revision: 25G342 | tested: macOS 26.7.3 | verified: 2026-12-12
    variant Linux | BusyBox w | BusyBox image applet inventory | revision: sha256:a7dbc319b1438115a207e11930dc4bb3e643dcb3ec0bdd694bb36cd8fad289ec | tested: 1.37.0 | verified: 2026-12-12
    cmd who
    does | list who is logged in
    opt | -a | Show everything
    opt | -b | When the Mac last started
    opt | -H | Add column headings
    opt | -m | Show only this terminal
    opt | -q | Just names and a count
    opt | -s | Names, terminals and times (the default)
    opt | -T | Show whether each accepts messages
    opt | -u | Show how long each has been idle
    variant macOS | macOS bundled who | macOS runtime image executable /usr/bin/who | revision: 25G342 | tested: macOS 26.7.3 | verified: 2026-12-12
    variant Linux | Debian coreutils who | Debian bookworm-slim /usr/bin/who and dpkg package inventory | revision: sha256:e67eeead736ff7bbe258ef088bff683635c561b1fcfefad0806c1df4ab49ce0e | tested: coreutils 9.1-1 | verified: 2026-12-12
    variant Linux | BusyBox who | BusyBox image applet inventory | revision: sha256:a7dbc319b1438115a207e11930dc4bb3e643dcb3ec0bdd694bb36cd8fad289ec | tested: 1.37.0 | verified: 2026-12-12
    cmd id
    does | show a user's ID numbers and groups
    arg | A user name | kind: text
    opt | -u | Print only the user number
    opt | -g | Print only the main group number
    opt | -G | Print all group numbers
    opt | -n | Print names instead of numbers, with -u, -g or -G
    opt | -r | Use the real ID rather than the effective one
    opt | -p | Print in a readable layout
    opt | -P | Print as a password file line
    opt | -F | Print the full name
    opt | -A | Print audit information
    opt | -a | Ignored; kept for compatibility
    variant macOS | macOS bundled id | macOS runtime image executable /usr/bin/id | revision: 25G342 | tested: macOS 26.7.3 | verified: 2026-12-12
    variant Linux | Debian coreutils id | Debian bookworm-slim /usr/bin/id and dpkg package inventory | revision: sha256:e67eeead736ff7bbe258ef088bff683635c561b1fcfefad0806c1df4ab49ce0e | tested: coreutils 9.1-1 | verified: 2026-12-12
    variant Linux | BusyBox id | BusyBox image applet inventory | revision: sha256:a7dbc319b1438115a207e11930dc4bb3e643dcb3ec0bdd694bb36cd8fad289ec | tested: 1.37.0 | verified: 2026-12-12
    cmd groups
    does | list the groups a user belongs to
    arg | A user name | kind: text
    variant macOS | macOS bundled groups | macOS runtime image executable /usr/bin/groups | revision: 25G342 | tested: macOS 26.7.3 | verified: 2026-12-12
    variant Linux | Debian coreutils groups | Debian bookworm-slim /usr/bin/groups and dpkg package inventory | revision: sha256:e67eeead736ff7bbe258ef088bff683635c561b1fcfefad0806c1df4ab49ce0e | tested: coreutils 9.1-1 | verified: 2026-12-12
    variant Linux | BusyBox groups | BusyBox image applet inventory | revision: sha256:a7dbc319b1438115a207e11930dc4bb3e643dcb3ec0bdd694bb36cd8fad289ec | tested: 1.37.0 | verified: 2026-12-12
    cmd last
    does | show past logins and restarts
    arg | A user or terminal | kind: text
    opt | -n <count> | Show only this many | kind: number
    opt | -t <terminal> | Only logins on this terminal | kind: text
    opt | -h <host> | Only logins from this computer | kind: text
    opt | -y | Include the year
    opt | -s | Show session length in seconds
    opt | -w | Show seconds in durations
    opt | -d <date> | Show who was logged in at this time | kind: text
    opt | -f <file> | Read a different log file | kind: file
    opt | --libxo | Print as JSON, XML or HTML
    variant macOS | macOS bundled last | macOS runtime image executable /usr/bin/last | revision: 25G342 | tested: macOS 26.7.3 | verified: 2026-12-12
    variant Linux | Debian util-linux last | Debian bookworm-slim /usr/bin/last and dpkg package inventory | revision: sha256:e67eeead736ff7bbe258ef088bff683635c561b1fcfefad0806c1df4ab49ce0e | tested: util-linux 2.38.1-5+deb12u3 | verified: 2026-12-12
    variant Linux | BusyBox last | BusyBox image applet inventory | revision: sha256:a7dbc319b1438115a207e11930dc4bb3e643dcb3ec0bdd694bb36cd8fad289ec | tested: 1.37.0 | verified: 2026-12-12
    cmd arch
    does | run a program as a chosen processor type
    arg | The program to run | kind: text
    opt | -arm64 | Run as Apple silicon
    opt | -x86_64 | Run as Intel, using Rosetta
    opt | -arm64e | Run as arm64e
    opt | -i386 | Run as 32-bit Intel
    opt | -64 | Allow any 64-bit type
    opt | -32 | Allow any 32-bit type
    opt | -c | Start with an empty environment
    opt | -d <name> | Remove an environment variable | kind: text
    opt | -e <name=value> | Set an environment variable | kind: text
    opt | -h | Show help
    variant macOS | macOS bundled arch | macOS runtime image executable /usr/bin/arch | revision: 25G342 | tested: macOS 26.7.3 | verified: 2026-12-12
    variant Linux | Debian coreutils arch | Debian bookworm-slim /usr/bin/arch and dpkg package inventory | revision: sha256:e67eeead736ff7bbe258ef088bff683635c561b1fcfefad0806c1df4ab49ce0e | tested: coreutils 9.1-1 | verified: 2026-12-12
    variant Linux | BusyBox arch | BusyBox image applet inventory | revision: sha256:a7dbc319b1438115a207e11930dc4bb3e643dcb3ec0bdd694bb36cd8fad289ec | tested: 1.37.0 | verified: 2026-12-12
    cmd ioreg
    does | show the tree of hardware devices
    opt | -l | Show every property
    opt | -c <class> | Only objects of this class | kind: text
    opt | -r | Show matching objects as the roots
    opt | -n <name> | Only the object with this name | kind: text
    opt | -k <key> | Only objects with this property | kind: text
    opt | -d <depth> | Go no deeper than this | kind: number
    opt | -p <plane> | Walk this view of the tree | kind: text
    opt | -w <width> | Cut lines at this width, 0 for none | kind: number
    opt | -a | Print as XML
    opt | -f | Format values smartly
    opt | -x | Show numbers in hex
    opt | -i | Show each object's class chain
    opt | -t | Show where each subtree sits
    opt | -b | Show names in bold
    variant macOS | macOS bundled ioreg | macOS runtime image executable /usr/sbin/ioreg | revision: 25G342 | tested: macOS 26.7.3 | verified: 2026-12-12
    cmd iostat
    does | show how busy the disks and processor are
    arg | A disk to watch | kind: text
    opt | -w <seconds> | Repeat this often | kind: number
    opt | -c <count> | Stop after this many readings | kind: number
    opt | -d | Show only disks
    opt | -C | Include processor figures
    opt | -I | Show totals instead of rates
    opt | -n <count> | Show at most this many disks | kind: number
    opt | -o | Use the old layout
    opt | -K | With -o, count in kilobytes
    opt | -T | Include terminal figures
    opt | -U | Include load averages
    variant macOS | macOS bundled iostat | macOS runtime image executable /usr/sbin/iostat | revision: 25G342 | tested: macOS 26.7.3 | verified: 2026-12-12
    variant Linux | BusyBox iostat | BusyBox image applet inventory | revision: sha256:a7dbc319b1438115a207e11930dc4bb3e643dcb3ec0bdd694bb36cd8fad289ec | tested: 1.37.0 | verified: 2026-12-12
    cmd sudo
    opt | -u <user>, --user <user> | Run as this user instead of root | kind: text
    opt | -i, --login | Open a login shell as that user | risk: careful
    opt | -s, --shell | Open a shell as that user | risk: careful
    opt | -k, --reset-timestamp | Forget your password, so it asks again
    opt | -K, --remove-timestamp | Remove every saved password check
    opt | -v, --validate | Check your password now, extending the grace period
    opt | -l, --list | Show what you are allowed to run
    opt | -e <file>, --edit <file> | Edit a file safely as root | kind: file
    opt | -E, --preserve-env | Keep your environment variables
    opt | -H, --set-home | Use the other user's home folder
    opt | -b, --background | Run the command in the background
    opt | -n, --non-interactive | Fail instead of asking for a password
    opt | -g <group>, --group <group> | Run with this group | kind: text
    opt | -D <folder>, --chdir <folder> | Run in this folder | kind: folder
    opt | -R <folder>, --chroot <folder> | Treat this folder as the root | kind: folder
    opt | -p <prompt>, --prompt <prompt> | Use this password prompt | kind: text
    opt | -S, --stdin | Read the password from standard input
    opt | -A, --askpass | Ask for the password with a helper program
    opt | -B, --bell | Beep when asking for the password
    opt | -N, --no-update | Do not extend the grace period
    opt | -P, --preserve-groups | Keep your group memberships
    opt | -C <number>, --close-from <number> | Close open files above this number | kind: number
    opt | -T <seconds>, --command-timeout <seconds> | Stop the command after this long | kind: text
    opt | -U <user>, --other-user <user> | With -l, show another user's rights | kind: text
    opt | -h, --help | Show help
    opt | -V, --version | Show the version
    variant macOS | macOS bundled sudo | macOS runtime image executable /usr/bin/sudo | revision: 25G342 | tested: macOS 26.7.3 | verified: 2026-12-12
    cmd su
    does | switch to another user
    arg | The user to become | kind: text
    opt | -l | Start as if that user had just logged in
    opt | -m | Keep your current environment
    opt | -f | In csh, skip the startup file
    variant macOS | macOS bundled su | macOS runtime image executable /usr/bin/su | revision: 25G342 | tested: macOS 26.7.3 | verified: 2026-12-12
    variant Linux | Debian util-linux su | Debian bookworm-slim /usr/bin/su and dpkg package inventory | revision: sha256:e67eeead736ff7bbe258ef088bff683635c561b1fcfefad0806c1df4ab49ce0e | tested: util-linux 2.38.1-5+deb12u3 | verified: 2026-12-12
    variant Linux | BusyBox su | BusyBox image applet inventory | revision: sha256:a7dbc319b1438115a207e11930dc4bb3e643dcb3ec0bdd694bb36cd8fad289ec | tested: 1.37.0 | verified: 2026-12-12
    cmd passwd
    does | change a password
    arg | The user whose password to change | kind: text
    opt | -i <system> | Where to change it, such as opendirectory | kind: text
    opt | -l <location> | Which directory or file to change | kind: text
    opt | -u <user> | User to sign in to the directory as | kind: text
    variant macOS | macOS bundled passwd | macOS runtime image executable /usr/bin/passwd | revision: 25G342 | tested: macOS 26.7.3 | verified: 2026-12-12
    variant Linux | Debian passwd passwd | Debian bookworm-slim /usr/bin/passwd and dpkg package inventory | revision: sha256:e67eeead736ff7bbe258ef088bff683635c561b1fcfefad0806c1df4ab49ce0e | tested: passwd 1:4.13+dfsg1-1+deb12u2 | verified: 2026-12-12
    variant Linux | BusyBox passwd | BusyBox image applet inventory | revision: sha256:a7dbc319b1438115a207e11930dc4bb3e643dcb3ec0bdd694bb36cd8fad289ec | tested: 1.37.0 | verified: 2026-12-12
    cmd chsh
    does | change your login shell
    arg | The user to change | kind: text
    opt | -s <shell> | Set this shell | kind: file
    opt | -l <location> | Which directory to change | kind: text
    opt | -u <user> | User to sign in to the directory as | kind: text
    variant macOS | macOS bundled chsh | macOS runtime image executable /usr/bin/chsh | revision: 25G342 | tested: macOS 26.7.3 | verified: 2026-12-12
    variant Linux | Debian passwd chsh | Debian bookworm-slim /usr/bin/chsh and dpkg package inventory | revision: sha256:e67eeead736ff7bbe258ef088bff683635c561b1fcfefad0806c1df4ab49ce0e | tested: passwd 1:4.13+dfsg1-1+deb12u2 | verified: 2026-12-12
    cmd dscl
    does | read and change user accounts
    arg | The directory, usually . for this Mac | kind: text
    opt | -u <user> | Sign in as this user | kind: text
    opt | -P <password> | Password for that user | kind: text
    opt | -p | Ask for the password
    opt | -f <file> | Use a different directory database | kind: file
    opt | -raw | Do not shorten the output
    opt | -plist | Print as a property list
    opt | -url | Print values in URL form
    opt | -q | Run quietly
    variant macOS | macOS bundled dscl | macOS runtime image executable /usr/bin/dscl | revision: 25G342 | tested: macOS 26.7.3 | verified: 2026-12-12
    cmd dseditgroup
    does | create and edit groups
    arg | The group to work on | kind: text
    opt | -o <operation> | read, create, edit, delete or checkmember | kind: text
    opt | -a <member> | Add this member | kind: text
    opt | -d <member> | Remove this member | kind: text
    opt | -t <type> | The member is a user or a group | kind: text
    opt | -m <user> | With checkmember, the user to check | kind: text
    opt | -n <node> | Which directory to use | kind: text
    opt | -u <user> | Administrator to sign in as | kind: text
    opt | -P <password> | That administrator's password | kind: text
    opt | -p | Ask for the password
    opt | -q | Do not ask to confirm | risk: careful
    opt | -v | Show each step
    opt | -i <number> | Group number | kind: number
    opt | -g <id> | Unique identifier | kind: text
    opt | -r <name> | Full name of the group | kind: text
    opt | -k <word> | Keyword | kind: text
    opt | -c <comment> | Comment | kind: text
    opt | -s <seconds> | How long the record is valid | kind: number
    opt | -T <type> | Type of group record | kind: text
    opt | -L | Also keep the computer list
    variant macOS | macOS bundled dseditgroup | macOS runtime image executable /usr/sbin/dseditgroup | revision: 25G342 | tested: macOS 26.7.3 | verified: 2026-12-12
    cmd sysadminctl
    does | manage user accounts
    opt | -addUser <name> | Create a user | kind: text | risk: careful
    opt | -deleteUser <name> | Delete a user | kind: text | risk: destructive
    opt | -fullName <name> | The new user's full name | kind: text
    opt | -password <password> | The new user's password, or - to be asked | kind: text
    opt | -hint <text> | Password hint | kind: text
    opt | -admin | Make the new user an administrator | risk: careful
    opt | -resetPasswordFor <name> | Reset a user's password | kind: text
    opt | -newPassword <password> | The replacement password | kind: text
    opt | -secureTokenStatus <name> | Check whether a user can unlock the disk | kind: text
    opt | -guestAccount <state> | Turn the guest account on, off, or show status | kind: text
    opt | -screenLock <setting> | Set or show the screen lock delay | kind: text
    opt | -secure | With -deleteUser, overwrite the home folder first | risk: destructive
    opt | -keepHome | With -deleteUser, keep the user's files
    opt | -adminUser <name> | An administrator who approves the change | kind: text
    opt | -adminPassword <password> | That administrator's password, or - to be asked | kind: text
    opt | -oldPassword <password> | The current password | kind: text
    opt | -passwordHint <text> | Hint to show for the new password | kind: text
    opt | -UID <number> | Give the new user this ID number | kind: number
    opt | -GID <number> | Give the new user this group ID | kind: number
    opt | -shell <path> | The new user's shell | kind: file
    opt | -home <path> | The new user's home folder | kind: folder
    opt | -roleAccount | Make an account for a service, not a person
    opt | -secureTokenOn <name> | Let this user unlock the disk | kind: text | risk: careful
    opt | -secureTokenOff <name> | Stop this user unlocking the disk | kind: text | risk: careful
    opt | -autologin <action> | Set, turn off or show automatic login | kind: text | risk: careful
    opt | -userName <name> | With -autologin set, who to log in | kind: text
    opt | -afpGuestAccess <state> | Guest access to AFP file sharing, on or off | kind: text
    opt | -smbGuestAccess <state> | Guest access to Windows file sharing, on or off | kind: text
    opt | -automaticTime <state> | Set the clock automatically, on or off | kind: text
    opt | -use12HourClockForLoginWindow <state> | 12-hour clock on the login screen, on or off | kind: text
    opt | -filesystem <action> | With status, show how disks are formatted | kind: text
    variant macOS | macOS bundled sysadminctl | macOS runtime image executable /usr/sbin/sysadminctl | revision: 25G342 | tested: macOS 26.7.3 | verified: 2026-12-12
    cmd nvram
    does | read and set startup settings
    arg | A variable, or name=value to set it | kind: text
    opt | -p | Print every variable
    opt | -x | Use XML
    opt | -d <name> | Delete a variable | kind: text | risk: careful
    opt | -r <name> | Delete a variable, failing if missing | kind: text | risk: careful
    opt | -c | Delete every variable | risk: destructive
    opt | -f <file> | Set variables from a file | kind: file | risk: careful
    variant macOS | macOS bundled nvram | macOS runtime image executable /usr/sbin/nvram | revision: 25G342 | tested: macOS 26.7.3 | verified: 2026-12-12
    cmd dig
    does | look up DNS records
    arg | The name to look up | kind: text
    arg | The record type, such as MX | kind: text
    opt | -x <address> | Find the name for an IP address | kind: text
    opt | -t <type> | Record type to ask for | kind: text
    opt | -4 | Use IPv4 only
    opt | -6 | Use IPv6 only
    opt | -p <port> | Ask on this port | kind: number
    opt | -q <name> | The name to look up | kind: text
    opt | -f <file> | Look up every name in a file | kind: file
    opt | -b <address> | Send from this address | kind: text
    opt | -c <class> | Query class, normally IN | kind: text
    opt | -k <file> | Sign queries with a key file | kind: file
    opt | -y <key> | Sign queries with this key | kind: text
    opt | -i | Old style IPv6 reverse lookup
    opt | -m | Debug memory use
    opt | -v | Show the version
    variant macOS | macOS bundled dig | macOS runtime image executable /usr/bin/dig | revision: 25G342 | tested: macOS 26.7.3 | verified: 2026-12-12
    cmd nslookup
    does | look up DNS records
    arg | The name to look up | kind: text
    arg | A DNS server to ask | kind: text
    variant macOS | macOS bundled nslookup | macOS runtime image executable /usr/bin/nslookup | revision: 25G342 | tested: macOS 26.7.3 | verified: 2026-12-12
    variant Linux | BusyBox nslookup | BusyBox image applet inventory | revision: sha256:a7dbc319b1438115a207e11930dc4bb3e643dcb3ec0bdd694bb36cd8fad289ec | tested: 1.37.0 | verified: 2026-12-12
    cmd host
    does | look up DNS records
    arg | The name or address to look up | kind: text
    arg | A DNS server to ask | kind: text
    opt | -t <type> | Record type to ask for | kind: text
    opt | -a | Show everything
    opt | -v | Show the full exchange
    opt | -4 | Use IPv4 only
    opt | -6 | Use IPv6 only
    opt | -T | Use TCP
    opt | -r | Do not ask the server to look further
    opt | -W <seconds> | Wait this long for a reply | kind: number
    opt | -w | Wait forever for a reply
    opt | -R <count> | Retry this many times | kind: number
    opt | -l | List every record in a zone
    opt | -C | Check the name servers agree
    opt | -c <class> | Query class | kind: text
    opt | -N <dots> | Dots before a name counts as complete | kind: number
    opt | -s | Stop if a server reports failure
    opt | -d | Show debugging output
    opt | -i | Old style IPv6 reverse lookup
    opt | -m <flag> | Debug memory use | kind: text
    opt | -V | Show the version
    variant macOS | macOS bundled host | macOS runtime image executable /usr/bin/host | revision: 25G342 | tested: macOS 26.7.3 | verified: 2026-12-12
    cmd nc
    does | open raw network connections
    arg | The computer to connect to | kind: text
    arg | The port | kind: number
    opt | -l | Listen for a connection instead
    opt | -z | Only check whether ports are open
    opt | -v | Say what is happening
    opt | -u | Use UDP
    opt | -w <seconds> | Give up after this long idle | kind: number
    opt | -G <seconds> | Give up connecting after this long | kind: number
    opt | -k | Keep listening after a connection closes
    opt | -n | Do not look up names
    opt | -4 | Use IPv4 only
    opt | -6 | Use IPv6 only
    opt | -p <port> | Connect from this port | kind: number
    opt | -s <address> | Connect from this address | kind: text
    opt | -b <interface> | Use this network interface | kind: text
    opt | -i <seconds> | Pause between lines or ports | kind: number
    opt | -c | Send Windows line endings
    opt | -d | Ignore keyboard input
    opt | -r | Choose ports at random
    opt | -t | Answer telnet negotiation
    opt | -U | Use a Unix socket
    opt | -X <protocol> | Proxy protocol: 4, 5 or connect | kind: text
    opt | -x <proxy> | Connect through this proxy | kind: text
    opt | -h | Show help
    opt | -D | Turn socket debugging on
    opt | -A | Accept connections on any interface
    opt | -C | Do not use cellular data
    opt | -H <seconds> | Idle time before keep-alive checks | kind: number
    opt | -I <seconds> | Time between keep-alive checks | kind: number
    opt | -J <count> | How many keep-alive checks to send | kind: number
    opt | -L <count> | Probes before giving up on the peer | kind: number
    opt | --apple-delegate-pid <pid> | Account traffic to this process | kind: number
    opt | --apple-delegate-uuid <id> | Account traffic to this identifier | kind: text
    opt | --apple-ext-bk-idle | Allow longer idle in the background
    opt | --apple-nowakefromsleep | Do not wake the Mac for this socket
    opt | --apple-ecn <mode> | Set congestion notification | kind: text
    variant macOS | macOS bundled nc | macOS runtime image executable /usr/bin/nc | revision: 25G342 | tested: macOS 26.7.3 | verified: 2026-12-12
    variant Linux | BusyBox nc | BusyBox image applet inventory | revision: sha256:a7dbc319b1438115a207e11930dc4bb3e643dcb3ec0bdd694bb36cd8fad289ec | tested: 1.37.0 | verified: 2026-12-12
    cmd sftp
    does | transfer files over SSH
    arg | The user and server to connect to | kind: text
    opt | -P <port> | Port on the server | kind: number
    opt | -i <file> | Sign in with this key | kind: file
    opt | -r | Copy whole folders
    opt | -p | Keep dates and permissions
    opt | -a | Resume interrupted transfers
    opt | -b <file> | Run commands from a file | kind: file
    opt | -C | Compress the data
    opt | -q | Hide progress
    opt | -v | Show connection details
    opt | -J <host> | Go through this server first | kind: text
    opt | -l <kbits> | Limit the speed | kind: number
    opt | -o <option> | Set an ssh option | kind: text
    opt | -F <file> | Use this ssh config file | kind: file
    opt | -A | Forward your ssh agent | risk: careful
    opt | -4 | Use IPv4 only
    opt | -6 | Use IPv6 only
    opt | -B <bytes> | Transfer buffer size | kind: number
    opt | -c <cipher> | Cipher to use | kind: text
    opt | -D <command> | Connect to a local SFTP server | kind: text
    opt | -f | Flush files to disk after copying
    opt | -N | Show progress even in batch mode
    opt | -R <count> | Requests in flight at once | kind: number
    opt | -S <program> | Program to connect with | kind: text
    opt | -X <option> | Set an SFTP option | kind: text
    variant macOS | macOS bundled sftp | macOS runtime image executable /usr/bin/sftp | revision: 25G342 | tested: macOS 26.7.3 | verified: 2026-12-12
    cmd whois
    does | look up who owns a domain or address
    arg | A domain or IP address | kind: text
    opt | -h <server> | Ask this whois server | kind: text
    opt | -p <port> | Connect on this port | kind: number
    opt | -a | Ask ARIN (North America)
    opt | -A | Ask APNIC (Asia Pacific)
    opt | -r | Ask RIPE (Europe)
    opt | -l | Ask LACNIC (Latin America)
    opt | -f | Ask AfriNIC (Africa)
    opt | -I | Ask IANA
    opt | -i | Ask the old InterNIC database
    opt | -k | Ask KRNIC (Korea)
    opt | -g | Ask the US government database
    opt | -b | Ask the abuse contact database
    opt | -m | Ask the routing database
    opt | -P | Ask PeeringDB
    opt | -c <domain> | Ask the server for this top-level domain | kind: text
    opt | -Q | Do not follow referrals
    opt | -R | Follow referrals
    opt | -S | Send the query exactly as typed
    variant macOS | macOS bundled whois | macOS runtime image executable /usr/bin/whois | revision: 25G342 | tested: macOS 26.7.3 | verified: 2026-12-12
    variant Linux | BusyBox whois | BusyBox image applet inventory | revision: sha256:a7dbc319b1438115a207e11930dc4bb3e643dcb3ec0bdd694bb36cd8fad289ec | tested: 1.37.0 | verified: 2026-12-12
    cmd nettop
    does | show network use by process, live
    opt | -P | One line per process
    opt | -m <mode> | Show only tcp, udp or a route | kind: text
    opt | -l <samples> | Print this many snapshots, then exit | kind: number
    opt | -s <seconds> | Seconds between updates | kind: number
    opt | -p <process> | Watch one process | kind: text
    opt | -d | Show changes since the last update
    opt | -x | Show exact numbers
    opt | -n | Do not look up names
    opt | -t <type> | Only this kind of connection, such as wifi or wired | kind: text
    opt | -c | Redraw less often to use less processor
    opt | -L <samples> | Print this many readings as CSV | kind: number
    variant macOS | macOS bundled nettop | macOS runtime image executable /usr/bin/nettop | revision: 25G342 | tested: macOS 26.7.3 | verified: 2026-12-12
    cmd tcpdump
    does | capture network packets
    arg | A filter, such as port 80 | kind: text
    opt | -i <interface> | Listen on this interface | kind: text
    opt | -D, --list-interfaces | List the interfaces
    opt | -n | Show numbers instead of names
    opt | -nn | Show numbers for ports as well as addresses
    opt | -c <count> | Stop after this many packets | kind: number
    opt | -w <file> | Save packets to a file | kind: file | risk: careful
    opt | -r <file> | Read packets from a file | kind: file
    opt | -A | Show packet contents as text
    opt | -X | Show contents as hex and text
    opt | -XX | Like -X, including the link header
    opt | -x | Show contents as hex
    opt | -xx | Like -x, including the link header
    opt | -v | More detail
    opt | -vv | Even more detail
    opt | -vvv | The most detail
    opt | -q | Less detail
    opt | -e | Show hardware addresses
    opt | -t | No time stamps
    opt | -tt | Time as seconds since 1970
    opt | -ttt | Time since the previous packet
    opt | -tttt | Date and time on each line
    opt | -ttttt | Time since the first packet
    opt | -l | Print each line immediately
    opt | -U, --packet-buffered | Save each packet immediately
    opt | -s <bytes>, --snapshot-length <bytes> | Capture this much of each packet | kind: number
    opt | -S, --absolute-tcp-sequence-numbers | Show full sequence numbers
    opt | -K, --dont-verify-checksums | Do not check checksums
    opt | -p, --no-promiscuous-mode | Only capture this Mac's traffic
    opt | -I, --monitor-mode | Capture raw Wi-Fi
    opt | -F <file> | Read the filter from a file | kind: file
    opt | -V <file> | Read capture file names from a list | kind: file
    opt | -C <size> | Start a new file after this many MB | kind: number
    opt | -G <seconds> | Start a new file this often | kind: number
    opt | -W <count> | Keep at most this many files | kind: number
    opt | -z <command> | Run this on each finished file | kind: text
    opt | -N | Leave off domain names
    opt | -f | Show foreign addresses as numbers
    opt | -T <type> | Decode packets as this protocol | kind: text
    opt | -E <secret> | Key to decrypt IPsec | kind: text
    opt | -M <secret> | Key to check TCP signatures | kind: text
    opt | -m <file> | Load SNMP definitions | kind: file
    opt | -u | Show NFS handles
    opt | -b | Show network numbers in dotted form
    opt | -d | Show the compiled filter
    opt | -dd | Show the compiled filter as C
    opt | -ddd | Show the compiled filter as numbers
    opt | -O, --no-optimize | Do not optimise the filter
    opt | -L, --list-data-link-types | List link types
    opt | -J, --list-time-stamp-types | List time stamp types
    opt | -H | Detect draft mesh headers
    opt | --count | With -r, only count the packets
    opt | --print | Print packets even while saving them
    opt | --immediate-mode | Deliver packets as soon as they arrive
    opt | -Q <direction>, --direction=<direction> | Only in, out or inout packets, or an Apple metadata filter | kind: text
    opt | -B <kb>, --buffer-size=<kb> | Capture buffer size, in KiB | kind: number
    opt | -y <type>, --linktype=<type> | Capture with this link type | kind: text
    opt | -#, --number | Number each packet
    opt | --version | Show the version
    opt | -g, --apple-oneline | Keep the IP header on one line in detailed output
    opt | --interface=<name> | Capture on this network interface | kind: text
    opt | -j <type>, --time-stamp-type=<type> | Where the time stamps come from | kind: text
    opt | --time-stamp-precision=<unit> | Time stamps in micro or nano seconds | kind: text
    opt | --micro | Time stamps to the microsecond
    opt | --nano | Time stamps to the nanosecond
    opt | --apple-md-print=<fields> | Which of Apple's extra packet details to print | kind: text
    opt | -P, --apple-pcapng | Save in the pcapng format
    opt | --apple-md-filter=<expression> | Filter by Apple's extra packet details | kind: text
    opt | -Z <user>, --relinquish-privileges=<user> | Switch to this user once capture has started | kind: text
    variant macOS | macOS bundled tcpdump | macOS runtime image executable /usr/sbin/tcpdump | revision: 25G342 | tested: macOS 26.7.3 | verified: 2026-12-12
    cmd networkQuality
    does | measure internet speed
    opt | -v | Show more detail
    opt | -s | Test download and upload one at a time
    opt | -d | Skip the download test
    opt | -u | Skip the upload test
    opt | -I <interface> | Test this network interface | kind: text
    opt | -c | Print results as JSON
    opt | -p | Test through iCloud Private Relay
    opt | -f <protocols> | Force particular protocols | kind: text
    opt | -r <host> | Test against this server | kind: text
    opt | -S <port> | Run a local test server | kind: number
    opt | -k | Do not verify the server | risk: careful
    opt | -b | List test servers on this network
    opt | -h | Show help
    variant macOS | macOS bundled networkQuality | macOS runtime image executable /usr/bin/networkQuality | revision: 25G342 | tested: macOS 26.7.3 | verified: 2026-12-12
    cmd ssh-add
    does | add keys to the SSH agent
    arg | A private key file | kind: file
    opt | -l | List the loaded keys' fingerprints
    opt | -L | List the loaded public keys
    opt | -d | Remove a key
    opt | -D | Remove every key
    opt | -t <time> | Forget the key after this long | kind: text
    opt | --apple-use-keychain | Save the passphrase in your keychain
    opt | --apple-load-keychain | Load keys using saved passphrases
    opt | -c | Ask before each use
    opt | -x | Lock the agent with a password
    opt | -X | Unlock the agent
    opt | -q | Run quietly
    opt | -v | Show debugging messages
    opt | -K | Load keys from a security key
    opt | -k | Load plain keys only, no certificates
    opt | -C | Load certificates only
    opt | -E <hash> | Fingerprint style: md5 or sha256 | kind: text
    opt | -s <library> | Add smart card keys | kind: file
    opt | -e <library> | Remove smart card keys | kind: file
    opt | -S <library> | Library for security keys | kind: file
    opt | -h <constraint> | Limit which hosts may use the key | kind: text
    opt | -H <file> | known_hosts file used with -h | kind: file
    opt | -N | Do not remove certificates when they expire
    variant macOS | macOS bundled ssh-add | macOS runtime image executable /usr/bin/ssh-add | revision: 25G342 | tested: macOS 26.7.3 | verified: 2026-12-12
    cmd ssh-agent
    does | start the program that holds SSH keys
    arg | A command to run with the agent | kind: text
    opt | -s | Print settings for sh or zsh
    opt | -c | Print settings for csh
    opt | -k | Stop the current agent
    opt | -t <time> | Forget keys after this long | kind: text
    opt | -d | Debug mode, in the foreground
    opt | -D | Stay in the foreground
    opt | -a <path> | Use this socket path | kind: file
    opt | -E <hash> | Fingerprint style | kind: text
    opt | -P <patterns> | Allowed security libraries | kind: text
    opt | -O <option> | Set an agent option | kind: text
    opt | -T | Put the socket in a temporary folder
    opt | -U | Do not clean up old sockets
    opt | -u | Only clean up old sockets
    variant macOS | macOS bundled ssh-agent | macOS runtime image executable /usr/bin/ssh-agent | revision: 25G342 | tested: macOS 26.7.3 | verified: 2026-12-12
    cmd openssl
    does | work with encryption and certificates
    sub rand | Make random bytes
    sub dgst | Compute a digest or signature
    sub enc | Encrypt or decrypt a file
    sub x509 | Read and convert certificates
    sub req | Make certificate requests and self-signed certificates
    sub s_client | Open a TLS connection and show what happens
    sub genrsa | Make an RSA key
    sub genpkey | Make a private key
    sub pkey | Read and convert keys
    sub verify | Check a certificate chain
    sub passwd | Hash a password
    sub base64 | Encode or decode Base64
    sub version | Show the version
    sopt rand | -hex | Print as hex
    sopt rand | -base64 | Print as Base64
    sopt x509 | -in <file> | The certificate to read | kind: file
    sopt x509 | -noout | Do not print the encoded certificate
    sopt x509 | -text | Print every field
    sopt x509 | -dates | Print the valid-from and expiry dates
    sopt x509 | -subject | Print who it was issued to
    sopt x509 | -issuer | Print who issued it
    sopt enc | -aes-256-cbc | Use AES with a 256-bit key
    sopt enc | -d | Decrypt
    sopt enc | -salt | Add random salt
    sopt enc | -pbkdf2 | Derive the key safely from a password
    sopt enc, req, pkey | -in <file> | The file to read | kind: file
    sopt enc, req, pkey, genpkey, genrsa | -out <file> | The file to write | kind: file
    sopt s_client | -connect <host:port> | Server to connect to | kind: text
    sopt s_client | -servername <name> | Name to ask the server for | kind: text
    sopt req | -x509 | Make a self-signed certificate
    sopt req | -newkey <type> | Make a new key of this type | kind: text
    sopt req | -keyout <file> | Where to save the new key | kind: file
    sopt req | -days <number> | How long the certificate is valid | kind: number
    sopt req | -nodes | Do not encrypt the key
    sopt rand | -out <file> | Write the bytes to this file | kind: file
    sopt x509 | -startdate | Print when it starts being valid
    sopt x509 | -enddate | Print when it expires
    sopt x509 | -checkend <seconds> | Fail if it expires within this many seconds | kind: number
    sopt x509 | -fingerprint | Print its fingerprint
    sopt x509 | -serial | Print its serial number
    sopt x509 | -modulus | Print the key's modulus, to match it with a key
    sopt x509 | -pubkey | Print the public key
    sopt x509 | -email | Print any email addresses in it
    sopt x509 | -purpose | Say what it may be used for
    sopt x509 | -inform <format> | Format of the input, PEM or DER | kind: text
    sopt x509 | -outform <format> | Format to write, PEM or DER | kind: text
    sopt x509 | -out <file> | Write the result to this file | kind: file
    sopt enc | -e | Encrypt, which is the default
    sopt enc | -a | Read or write Base64 text
    sopt enc | -A | Keep the Base64 on one line
    sopt enc | -iter <count> | Rounds used to turn the password into a key | kind: number
    sopt enc | -md <digest> | Digest used to turn the password into a key | kind: text
    sopt enc | -pass <source> | Where to get the password | kind: text
    sopt enc | -K <hex> | The key itself, in hexadecimal | kind: text
    sopt enc | -iv <hex> | The starting value, in hexadecimal | kind: text
    sopt enc | -S <hex> | The salt, in hexadecimal | kind: text
    sopt enc | -p | Print the key and salt, then carry on
    sopt enc | -P | Print the key and salt, then stop
    sopt enc | -nopad | Do not pad the last block
    sopt req | -new | Make a new certificate request
    sopt req | -key <file> | Use this existing key | kind: file
    sopt req | -subj <name> | Give the certificate's name without being asked | kind: text
    sopt req | -addext <extension> | Add an extension, such as other host names | kind: text
    sopt req | -config <file> | Take settings from this file | kind: file
    sopt req | -batch | Do not ask any questions
    sopt req | -noout | Do not print the encoded request
    sopt req | -text | Print every field
    sopt req | -verify | Check the request's signature
    sopt s_client | -showcerts | Print the whole certificate chain
    sopt s_client | -starttls <protocol> | Upgrade a mail or similar connection to TLS | kind: text
    sopt s_client | -quiet | Leave out the certificate details
    sopt s_client | -CAfile <file> | Trust the authorities in this file | kind: file
    sopt s_client | -cert <file> | Present this client certificate | kind: file
    sopt s_client | -key <file> | The client certificate's key | kind: file
    sopt s_client | -verify <depth> | Check the chain this many steps deep | kind: number
    sopt s_client | -verify_return_error | Stop if the certificate does not check out
    sopt s_client | -alpn <protocols> | Offer these application protocols | kind: text
    sopt s_client | -status | Ask whether the certificate has been revoked
    sopt s_client | -tls1_2 | Use TLS 1.2 only
    sopt s_client | -tls1_3 | Use TLS 1.3 only
    sopt s_client | -crlf | End each line the way web servers expect
    sopt s_client | -ign_eof | Stay connected when the input ends
    variant macOS | macOS bundled openssl | macOS runtime image executable /usr/bin/openssl | revision: 25G342 | tested: macOS 26.7.3 | verified: 2026-12-12
    cmd security
    does | use the keychain and certificates
    sub find-generic-password | Look up a saved password
    sub add-generic-password | Save a password
    sub delete-generic-password | Delete a saved password
    sub find-internet-password | Look up a website password
    sub find-certificate | Find a certificate
    sub find-identity | List identities that can sign code
    sub list-keychains | Show the keychains in use
    sub unlock-keychain | Unlock a keychain
    sub lock-keychain | Lock a keychain
    sub dump-keychain | List what a keychain holds
    sub import | Add a certificate or key to a keychain
    sub export | Copy items out of a keychain
    sub cms | Sign or decode signed messages
    sub verify-cert | Check a certificate
    sopt find-generic-password, add-generic-password, delete-generic-password | -s <service> | The name it is saved under | kind: text
    sopt find-generic-password, add-generic-password, delete-generic-password | -a <account> | The account name | kind: text
    sopt find-generic-password, find-internet-password | -w | Print only the password
    sopt add-generic-password | -w <password> | The password to save | kind: text
    sopt add-generic-password | -U | Update it if it already exists
    sopt find-identity | -v | Only valid identities
    sopt find-identity | -p <policy> | Only identities for this use | kind: text
    sopt find-certificate | -a | Show every match
    sopt find-certificate | -c <name> | Match this name | kind: text
    sopt find-certificate | -p | Print as PEM
    opt | -h | Show help, listing every command
    opt | -i | Run interactively, with a security> prompt
    opt | -l | Check for memory leaks before quitting
    opt | -q | Print less
    variant macOS | macOS bundled security | macOS runtime image executable /usr/bin/security | revision: 25G342 | tested: macOS 26.7.3 | verified: 2026-12-12
    cmd codesign
    does | sign apps and check signatures
    arg | The app or program | kind: file
    opt | -s <identity>, --sign <identity> | Sign with this identity, - for ad hoc | kind: text
    opt | -v, --verify | Check the signature is valid
    opt | -d, --display | Show details of the signature
    opt | -f, --force | Replace an existing signature | risk: careful
    opt | --deep | Include nested code
    opt | --verbose | Show more detail
    opt | --remove-signature | Remove the signature | risk: careful
    opt | --entitlements <file> | Attach these entitlements | kind: file
    opt | -o <flags>, --options <flags> | Signing options, such as runtime | kind: text
    opt | --timestamp | Add a trusted timestamp
    opt | -i <id>, --identifier <id> | Set the identifier | kind: text
    opt | -r <requirements>, --requirements <requirements> | Set designated requirements | kind: text
    opt | -R <requirement>, --test-requirement <requirement> | Check against a requirement | kind: text
    opt | --strict | Check more strictly
    opt | --check-notarization | Confirm Apple has notarised it
    opt | -D <file>, --detached <file> | Keep the signature in a separate file | kind: file
    opt | -a <arch>, --architecture <arch> | Only this processor type | kind: text
    opt | --all-architectures | Check every processor type
    opt | -h, --hosting | Show what is hosting a running program
    opt | -P <bytes>, --pagesize <bytes> | Signing page size | kind: number
    opt | --bundle-version <version> | Which framework version | kind: text
    opt | --continue | Carry on after a failure
    opt | --dryrun | Do everything except write the signature
    opt | --keychain <file> | Look for the identity here | kind: file
    opt | --prefix <text> | Prefix for generated identifiers | kind: text
    opt | --preserve-metadata=<list> | Keep these parts when re-signing | kind: text
    opt | --ignore-resources | Do not check resource files
    opt | --extract-certificates | Save the certificates to files
    opt | --file-list <file> | List the files involved | kind: file
    opt | --detached-database | Keep the signature in the system database
    opt | --force-library-entitlements | Attach entitlements even to libraries
    opt | --generate-entitlement-der | Also write entitlements in binary form
    opt | --enforce-constraint-validity | Reject bad launch constraints
    opt | --runtime-version <version> | Runtime version to record | kind: text
    opt | --launch-constraint-self <file> | Rules for launching this program | kind: file
    opt | --launch-constraint-parent <file> | Rules for what may launch it | kind: file
    opt | --launch-constraint-responsible <file> | Rules for the responsible process | kind: file
    opt | --library-constraint <file> | Rules for libraries it may load | kind: file
    opt | --strip-disallowed-xattrs | Remove attributes that break signing
    opt | --single-threaded-signing | Sign using one thread
    opt | --validate-constraint | Check a constraint file is valid
    variant macOS | macOS bundled codesign | macOS runtime image executable /usr/bin/codesign | revision: 25G342 | tested: macOS 26.7.3 | verified: 2026-12-12
    cmd spctl
    does | ask Gatekeeper about apps
    arg | The app to check | kind: file
    opt | -a, --assess | Say whether this would be allowed to run
    opt | -v, --verbose | Show why
    opt | -t <type>, --type <type> | execute, install or open | kind: text
    opt | --status | Show whether Gatekeeper is on
    opt | --global-enable | Turn Gatekeeper on
    opt | --global-disable | Allow turning Gatekeeper off | risk: destructive
    opt | --disable-status | Show whether turning it off is allowed
    opt | --add | Add a rule | risk: careful
    opt | --remove | Remove a rule | risk: careful
    opt | --enable | Turn rules on
    opt | --disable | Turn rules off | risk: careful
    opt | --reset-default | Restore the original rules | risk: careful
    opt | --label <label> | Name a rule | kind: text
    opt | --priority <number> | Rule priority | kind: number
    opt | --path | The arguments are paths
    opt | --hash | The arguments are code hashes
    opt | --anchor | The arguments are certificate hashes
    opt | --requirement | The arguments are requirements
    opt | --rule | The arguments are rule numbers
    opt | --raw | Print the raw result
    opt | --continue | Carry on after a failure
    opt | --ignore-cache | Do not use cached results
    opt | --no-cache | Do not save results
    variant macOS | macOS bundled spctl | macOS runtime image executable /usr/sbin/spctl | revision: 25G342 | tested: macOS 26.7.3 | verified: 2026-12-12
    cmd csrutil
    does | check System Integrity Protection
    sub status | Say whether protection is on
    sub enable | Turn protection on (from Recovery)
    sub disable | Turn protection off (from Recovery)
    sub authenticated-root | Manage the sealed system volume
    variant macOS | macOS bundled csrutil | macOS runtime image executable /usr/bin/csrutil | revision: 25G342 | tested: macOS 26.7.3 | verified: 2026-12-12
    cmd tccutil
    does | reset privacy permissions
    sub reset | Forget the choices for a kind of access
    variant macOS | macOS bundled tccutil | macOS runtime image executable /usr/bin/tccutil | revision: 25G342 | tested: macOS 26.7.3 | verified: 2026-12-12
    cmd mount
    does | attach a disk, or list what is attached
    arg | The disk or share | kind: text
    arg | The folder to attach it to | kind: folder
    opt | -t <type> | The file system type | kind: text
    opt | -o <options> | Mount options, such as nobrowse | kind: text
    opt | -r | Mount read-only
    opt | -w | Mount for reading and writing
    opt | -u | Change the options of a mounted disk
    opt | -v | Show more detail
    opt | -a | Mount everything listed in fstab
    opt | -d | Go through the motions without mounting
    opt | -f | Force, even if the disk was not unmounted cleanly | risk: careful
    opt | -F | Treat the type as an FSKit file system module
    opt | -k | Do not follow shortcuts in the mount folder's path
    variant macOS | macOS bundled mount | macOS runtime image executable /sbin/mount | revision: 25G342 | tested: macOS 26.7.3 | verified: 2026-12-12
    variant Linux | Debian mount mount | Debian bookworm-slim /usr/bin/mount and dpkg package inventory | revision: sha256:e67eeead736ff7bbe258ef088bff683635c561b1fcfefad0806c1df4ab49ce0e | tested: mount 2.38.1-5+deb12u3 | verified: 2026-12-12
    variant Linux | BusyBox mount | BusyBox image applet inventory | revision: sha256:a7dbc319b1438115a207e11930dc4bb3e643dcb3ec0bdd694bb36cd8fad289ec | tested: 1.37.0 | verified: 2026-12-12
    cmd umount
    does | detach a disk
    arg | The mounted folder or disk | kind: folder
    opt | -f | Force it, even if files are open | risk: careful
    opt | -v | Show what is being detached
    opt | -a | Detach everything listed in fstab | risk: careful
    opt | -A | Detach every mounted disk | risk: destructive
    opt | -t <type> | Only this type of file system | kind: text
    opt | -h <host> | Only shares from this host | kind: text
    variant macOS | macOS bundled umount | macOS runtime image executable /sbin/umount | revision: 25G342 | tested: macOS 26.7.3 | verified: 2026-12-12
    variant Linux | Debian mount umount | Debian bookworm-slim /usr/bin/umount and dpkg package inventory | revision: sha256:e67eeead736ff7bbe258ef088bff683635c561b1fcfefad0806c1df4ab49ce0e | tested: mount 2.38.1-5+deb12u3 | verified: 2026-12-12
    variant Linux | BusyBox umount | BusyBox image applet inventory | revision: sha256:a7dbc319b1438115a207e11930dc4bb3e643dcb3ec0bdd694bb36cd8fad289ec | tested: 1.37.0 | verified: 2026-12-12
    cmd dd
    does | copy raw data block by block
    arg | A setting such as if=source or of=destination | kind: text
    variant macOS | macOS bundled dd | macOS runtime image executable /bin/dd | revision: 25G342 | tested: macOS 26.7.3 | verified: 2026-12-12
    variant Linux | Debian coreutils dd | Debian bookworm-slim /usr/bin/dd and dpkg package inventory | revision: sha256:e67eeead736ff7bbe258ef088bff683635c561b1fcfefad0806c1df4ab49ce0e | tested: coreutils 9.1-1 | verified: 2026-12-12
    variant Linux | BusyBox dd | BusyBox image applet inventory | revision: sha256:a7dbc319b1438115a207e11930dc4bb3e643dcb3ec0bdd694bb36cd8fad289ec | tested: 1.37.0 | verified: 2026-12-12
    cmd fsck_apfs
    does | check an APFS disk for damage
    arg | The disk to check | kind: text
    opt | -n | Check only, changing nothing
    opt | -y | Fix problems without asking | risk: careful
    opt | -q | Quick check
    opt | -l | Check a disk that is in use, without fixing
    opt | -d | Show debugging output
    opt | -g | Show progress for a graphical tool
    opt | -x | Print results as XML
    opt | -s | Print a summary of the space check
    opt | -S | Skip checking snapshots
    opt | -o | Repair space that is counted twice | risk: careful
    opt | -b <kilobytes> | Size of each cache block in KB | kind: number
    opt | -c | Print cache statistics
    opt | -C | Sync the disk before freezing it for a live check
    opt | -F | Check encrypted volumes too, asking for their passwords
    opt | -M | Skip checks that would need decryption
    opt | -W | Treat warnings as failures
    opt | -T | Also repair damaged index blocks | risk: careful
    opt | -D | With -T, search free space for lost index blocks
    variant macOS | macOS bundled fsck_apfs | macOS runtime image executable /sbin/fsck_apfs | revision: 25G342 | tested: macOS 26.7.3 | verified: 2026-12-12
    cmd osascript
    does | run AppleScript or JavaScript for the Mac
    arg | A script file | kind: file
    opt | -e <line> | Run this line of script | kind: text
    opt | -l <language> | AppleScript or JavaScript | kind: text
    opt | -i | Type commands interactively
    opt | -s <flags> | Change how results are printed | kind: text
    variant macOS | macOS bundled osascript | macOS runtime image executable /usr/bin/osascript | revision: 25G342 | tested: macOS 26.7.3 | verified: 2026-12-12
    cmd pbpaste
    no-args | macOS pbcopy(1) synopsis lists options only for pbpaste
    does | print what is on the clipboard
    opt | -pboard <name> | general, ruler, find or font | kind: text
    opt | -Prefer <format> | Ask for txt, rtf or ps | kind: text
    opt | -help | Show help
    variant macOS | macOS bundled pbpaste | macOS runtime image executable /usr/bin/pbpaste | revision: 25G342 | tested: macOS 26.7.3 | verified: 2026-12-12
    cmd shortcuts
    does | run your Shortcuts
    sub run | Run a shortcut
    sub list | List your shortcuts
    sub view | Open a shortcut in the app
    sub sign | Sign a shortcut file for sharing
    sopt run | -i <file>, --input-path <file> | Give the shortcut this file | kind: file
    sopt run | -o <file>, --output-path <file> | Save what it produces | kind: file
    sopt run | --output-type <type> | Format of the output | kind: text
    sopt list | -f <name>, --folder-name <name> | Only shortcuts in this folder | kind: text
    sopt list | --folders | List the folders
    sopt list | --show-identifiers | Include each identifier
    sopt sign | -m <mode>, --mode <mode> | Who may open it | kind: text
    sopt sign | -i <file>, --input <file> | The shortcut to sign | kind: file
    sopt sign | -o <file>, --output <file> | The signed copy | kind: file
    variant macOS | macOS bundled shortcuts | macOS runtime image executable /usr/bin/shortcuts | revision: 25G342 | tested: macOS 26.7.3 | verified: 2026-12-12
    cmd qlmanage
    does | preview files with Quick Look
    arg | The file to preview | kind: file
    opt | -p | Show a Quick Look preview
    opt | -t | Make thumbnails
    opt | -s <pixels> | Thumbnail size | kind: number
    opt | -o <folder> | Where to save thumbnails | kind: folder
    opt | -r | Restart the Quick Look service
    opt | -m | List the preview plugins
    opt | -h | Show help
    variant macOS | macOS bundled qlmanage | macOS runtime image executable /usr/bin/qlmanage | revision: 25G342 | tested: macOS 26.7.3 | verified: 2026-12-12
    cmd mdimport
    does | add files to the Spotlight index
    arg | A file or folder to index | kind: file
    opt | -i | Index these files now
    opt | -t | Test importing without saving
    opt | -d1 | Print a summary of a test import
    opt | -d2 | Also print the attributes, except the full text
    opt | -d3 | Print the summary and every attribute
    opt | -p | Report how long the import took
    opt | -o <file> | With -t, save the result | kind: file
    opt | -L | List the installed importers
    opt | -A | Print every attribute Spotlight knows
    opt | -X | Print the attribute schema
    opt | -r | Ask Spotlight to re-read files of an importer
    opt | -d <level> | How much a test import prints, 1 to 3 | kind: number
    opt | -e | List the modern importers
    opt | -m | Import with the modern importers
    opt | -y <type> | With -m, the type of the files | kind: text
    opt | -u <urls> | With -m, the files to import | kind: text
    variant macOS | macOS bundled mdimport | macOS runtime image executable /usr/bin/mdimport | revision: 25G342 | tested: macOS 26.7.3 | verified: 2026-12-12
    cmd afplay
    does | play a sound file
    arg | The sound to play | kind: file
    opt | -v <volume>, --volume <volume> | Loudness, where 1 is normal | kind: text
    opt | -t <seconds>, --time <seconds> | Play for only this long | kind: number
    opt | -r <rate>, --rate <rate> | Playback speed, where 1 is normal | kind: text
    opt | -q <quality>, --rQuality <quality> | Quality when changing speed | kind: number
    opt | -d, --debug | Print debugging information
    opt | -h, --help | Show help
    variant macOS | macOS bundled afplay | macOS runtime image executable /usr/bin/afplay | revision: 25G342 | tested: macOS 26.7.3 | verified: 2026-12-12
    cmd afconvert
    does | convert audio files
    arg | The audio file | kind: file
    arg | The converted file | kind: file
    opt | -f, --file <format> | File format, such as m4af or WAVE | kind: text
    opt | -d, --data <format> | Data format, such as aac or LEI16 | kind: text
    opt | -b, --bitrate <bits> | Bit rate in bits per second | kind: number
    opt | -c, --channels <channels> | Number of channels | kind: number
    opt | -q, --quality <quality> | Quality, 0 to 127 | kind: number
    opt | -s, --strategy <strategy> | Bit rate strategy | kind: number
    opt | -v, --verbose | Show progress details
    opt | -h, --help | Show help
    opt | -m, --channelmap <list> | Which input channel goes to each output | kind: text
    opt | -l, --channellayout <layout> | Name the speaker layout | kind: text
    opt | -r, --src-quality <quality> | Quality of sample rate conversion | kind: number
    opt | -u, --userproperty <property> | Set an extra converter property | kind: text
    opt | -t, --tag | Mark the file so quality can be measured later
    opt | -hf, --help-formats | List the formats it can write
    variant macOS | macOS bundled afconvert | macOS runtime image executable /usr/bin/afconvert | revision: 25G342 | tested: macOS 26.7.3 | verified: 2026-12-12
    cmd pkgutil
    does | inspect installer packages
    opt | --pkgs | List every installed package
    opt | --pkg-info <id> | Show details of an installed package | kind: text
    opt | --files <id> | List the files a package installed | kind: text
    opt | --file-info <path> | Say which package a file came from | kind: file
    opt | --expand <file> | Unpack a .pkg to look inside | kind: file
    opt | --expand-full <file> | Unpack a .pkg and its contents | kind: file
    opt | --flatten <folder> | Pack a folder back into a .pkg | kind: folder
    opt | --payload-files <file> | List what a .pkg would install | kind: file
    opt | --check-signature <file> | Check who signed a package | kind: file
    opt | --forget <id> | Forget a package was installed | kind: text | risk: careful
    opt | --volume <path> | Look at packages on this disk | kind: folder
    opt | -h, --help | Show a summary of the commands
    opt | -f, --force | Do not ask before removing or changing things | risk: careful
    opt | -v, --verbose | Print extra headings and detail
    opt | --edit-pkg <package-id> | The receipt that --learn changes | kind: text
    opt | --only-files | With --files, leave out folders
    opt | --only-dirs | With --files, list only folders
    opt | --regexp | Treat package IDs as regular expressions
    variant macOS | macOS bundled pkgutil | macOS runtime image executable /usr/sbin/pkgutil | revision: 25G342 | tested: macOS 26.7.3 | verified: 2026-12-12
    cmd installer
    does | install a .pkg file
    opt | -pkg <file> | The package to install | kind: file
    opt | -target <volume> | Where to install, usually / | kind: text
    opt | -verbose | Show progress in words
    opt | -dumplog | Print the installer log
    opt | -allowUntrusted | Allow an untrusted signature | risk: careful
    opt | -pkginfo | Show what the package is
    opt | -volinfo | List disks it can install onto
    opt | -dominfo | Show where it can be installed
    opt | -showChoicesXML | Show the optional parts
    opt | -applyChoiceChangesXML <file> | Choose optional parts from a file | kind: file
    opt | -query <flag> | Ask a package about itself | kind: text
    opt | -help | Show every option
    opt | -verboseR | Show progress in a form other programs can read
    opt | -vers | Show the version
    opt | -config | Print these settings so they can be reused
    opt | -plist | Print results as XML
    opt | -file <settings> | Read the settings from this XML file | kind: file
    opt | -lang <code> | Language for the installed system | kind: text
    opt | -listiso | List the language codes it understands
    opt | -showChoiceChangesXML | Print the optional parts of the package as XML
    opt | -showChoicesAfterApplyingChangesXML <file> | Preview the parts after applying these changes | kind: file
    opt | -store | Install a product archive the way the App Store does
    variant macOS | macOS bundled installer | macOS runtime image executable /usr/sbin/installer | revision: 25G342 | tested: macOS 26.7.3 | verified: 2026-12-12
    cmd xcode-select
    no-args | macOS xcode-select(1) documents the switch path as an option value
    does | choose which Xcode the tools use
    opt | -p, --print-path | Show which developer folder is in use
    opt | --install | Install the command line tools
    opt | -s <path>, --switch <path> | Use a different Xcode | kind: folder
    opt | -r, --reset | Go back to the default
    opt | -v, --version | Show the version
    opt | -h, --help | Show help
    variant macOS | macOS bundled xcode-select | macOS runtime image executable /usr/bin/xcode-select | revision: 25G342 | tested: macOS 26.7.3 | verified: 2026-12-12
    cmd xcrun
    does | run a tool from the active Xcode
    arg | The tool to run | kind: text
    opt | --find <tool>, -f <tool> | Show where a tool is | kind: text
    opt | --sdk <name> | Use this SDK | kind: text
    opt | --show-sdk-path | Show where the SDK is
    opt | --show-sdk-version | Show the SDK version
    opt | --toolchain <name> | Use this toolchain | kind: text
    opt | -v, --verbose | Show what it runs
    opt | -n, --no-cache | Do not use the cache
    opt | -k, --kill-cache | Clear the cache
    opt | -l, --log | Print the command before running it
    opt | -h, --help | Show help
    opt | -r, --run | Run the tool that is found
    opt | --show-sdk-build-version | Print the SDK's build number
    opt | --show-sdk-platform-path | Print where the SDK's platform lives
    opt | --show-sdk-platform-version | Print the platform's version
    opt | --show-toolchain-path | Print where the toolchain lives
    variant macOS | macOS bundled xcrun | macOS runtime image executable /usr/bin/xcrun | revision: 25G342 | tested: macOS 26.7.3 | verified: 2026-12-12
    cmd xcodebuild
    does | build Xcode projects
    arg | What to do: build, test, clean or archive | kind: text
    opt | -project <file> | The Xcode project | kind: file
    opt | -workspace <file> | The workspace | kind: file
    opt | -scheme <name> | Which scheme to build | kind: text
    opt | -configuration <name> | Debug or Release | kind: text
    opt | -destination <spec> | Which device to build for | kind: text
    opt | -sdk <name> | Which SDK to use | kind: text
    opt | -target <name> | Build one target | kind: text
    opt | -derivedDataPath <folder> | Where to put build products | kind: folder
    opt | -archivePath <path> | Where to save the archive | kind: text
    opt | -list | List the schemes and targets
    opt | -showBuildSettings | Show every build setting
    opt | -showsdks | List installed SDKs
    opt | -showdestinations | List devices you can build for
    opt | -quiet | Print only warnings and errors
    opt | -version | Show the Xcode version
    opt | -allowProvisioningUpdates | Let Xcode update signing profiles
    opt | -alltargets | Build every target in the project
    opt | -destination-timeout <seconds> | How long to wait for a device to appear | kind: number
    opt | -arch <architecture> | Build for this processor type | kind: text
    opt | -showBuildTimingSummary | Report how long each step took
    opt | -showTestPlans | List the scheme's test plans
    opt | -testPlan <name> | Use this test plan | kind: text
    opt | -testLanguage <language> | Run the tests in this language | kind: text
    opt | -testRegion <region> | Run the tests as if in this region | kind: text
    opt | -resultBundlePath <path> | Save a report of the results here | kind: folder
    opt | -allowProvisioningDeviceRegistration | Let Xcode register your device with Apple | risk: careful
    opt | -authenticationKeyPath <file> | App Store Connect key file | kind: file
    opt | -authenticationKeyID <id> | The App Store Connect key's ID | kind: text
    opt | -authenticationKeyIssuerID <id> | The ID of whoever issued the key | kind: text
    opt | -exportArchive | Turn an archive into an app you can ship
    opt | -exportNotarizedApp | Export an archive that Apple has notarised
    opt | -exportPath <folder> | Where to put the exported app | kind: folder
    opt | -exportOptionsPlist <file> | Settings for the export | kind: file
    opt | -exportLocalizations | Export the app's text for translation
    opt | -importLocalizations | Bring translations back into the project
    opt | -localizationPath <path> | Where the translation files are | kind: file
    opt | -exportLanguage <language> | Include this language in the export | kind: text
    opt | -xcconfig <file> | Take build settings from this file | kind: file
    opt | -testProductsPath <path> | Where the built tests are | kind: file
    opt | -xctestrun <file> | Use this saved test run description | kind: file
    opt | -only-testing <test> | Run only this target, class or test | kind: text
    opt | -skip-testing <test> | Run everything except this test | kind: text
    opt | -only-test-configuration <name> | Run only this test configuration | kind: text
    opt | -skip-test-configuration <name> | Leave out this test configuration | kind: text
    opt | -disable-concurrent-destination-testing | Test one device at a time
    opt | -maximum-concurrent-test-device-destinations <count> | Most real devices to test at once | kind: number
    opt | -maximum-concurrent-test-simulator-destinations <count> | Most simulators to test at once | kind: number
    opt | -parallel-testing-worker-count <count> | Run exactly this many test runners | kind: number
    opt | -maximum-parallel-testing-workers <count> | Most test runners to start | kind: number
    opt | -parallelize-tests-among-destinations | Share the tests out between devices
    opt | -default-test-execution-time-allowance <seconds> | Time each test gets unless it asks for more | kind: number
    opt | -maximum-test-execution-time-allowance <seconds> | Longest any test may run | kind: number
    opt | -test-iterations <count> | Run the tests this many times | kind: number
    opt | -retry-tests-on-failure | Try a failed test again
    opt | -run-tests-until-failure | Repeat the tests until one fails
    opt | -enumerate-tests | List the tests without running them
    opt | -skipUnavailableActions | Skip what cannot be done instead of failing
    opt | -verbose | Print more detail
    opt | -license | Read and accept the Xcode licence
    opt | -checkFirstLaunchStatus | Check whether Xcode still has setup to do
    opt | -runFirstLaunch | Install extra components and accept the licence | risk: careful
    opt | -downloadAllPlatforms | Download every platform Xcode supports
    opt | -usage | Show how to use xcodebuild
    variant macOS | macOS bundled xcodebuild | macOS runtime image executable /usr/bin/xcodebuild | revision: 25G342 | tested: macOS 26.7.3 | verified: 2026-12-12
    cmd clang
    does | compile C, C++ and Objective-C
    arg | A source file | kind: file
    opt | -o <file> | Name the program it makes | kind: file
    opt | -c | Compile without linking
    opt | -g | Include debugging information
    opt | -O0 | No optimisation
    opt | -O2 | Optimise
    opt | -Os | Optimise for size
    opt | -Wall | Turn on common warnings
    opt | -Wextra | Turn on more warnings
    opt | -Werror | Treat warnings as errors
    opt | -std=<standard> | Language version, such as c17 | kind: text
    opt | -I <folder> | Look for headers here | kind: folder
    opt | -L <folder> | Look for libraries here | kind: folder
    opt | -l <library> | Link this library | kind: text
    opt | -framework <name> | Link a Mac framework | kind: text
    opt | -arch <arch> | Build for this processor | kind: text
    opt | -D <name=value> | Define a macro | kind: text
    opt | -E | Only run the preprocessor
    opt | -S | Produce assembly
    opt | -v | Show every step
    opt | --version | Show the version
    opt | -fsanitize=<kinds> | Check for memory or other errors while running | kind: text
    opt | -fsyntax-only | Check the code for errors without building
    opt | -x <language> | Treat the files that follow as this language | kind: text
    opt | -stdlib=<library> | Which C++ standard library to use | kind: text
    opt | -rtlib=<library> | Which compiler support library to use | kind: text
    opt | -ansi | Follow the 1989 C standard
    opt | -ObjC | Treat the files as Objective-C
    opt | -ObjC++ | Treat the files as Objective-C++
    opt | -trigraphs | Allow three-character stand-ins such as ??=
    opt | -ffreestanding | Build for a system with no standard library
    opt | -fno-builtin | Do not swap library calls for built-in versions
    opt | -fmath-errno | Have maths functions report errors in errno
    opt | -fpascal-strings | Allow Pascal-style strings
    opt | -fms-extensions | Allow Microsoft's language extensions
    opt | -fborland-extensions | Allow Borland's language extensions
    opt | -fwritable-strings | Let text written in the code be changed
    opt | -flax-vector-conversions | Be lenient about converting vector types
    opt | -fno-lax-vector-conversions | Be strict about converting vector types
    opt | -fblocks | Allow blocks, Apple's closures for C
    opt | -fobjc-abi-version=<version> | Which Objective-C binary interface to use | kind: number
    opt | -fobjc-nonfragile-abi-version=<version> | Which non-fragile Objective-C interface to use | kind: number
    opt | -fobjc-nonfragile-abi | Use the modern Objective-C object layout
    opt | -fno-objc-nonfragile-abi | Use the old Objective-C object layout
    opt | -target <triple> | Build for another system or processor | kind: text
    opt | -mmacos-version-min=<version> | Oldest macOS the program should run on | kind: text
    opt | -miphoneos-version-min=<version> | Oldest iOS the program should run on | kind: text
    opt | -march=<cpu> | Use the instructions of this processor | kind: text
    opt | -mcpu=<cpu> | Optimise for this processor | kind: text
    opt | -mtune=<cpu> | Tune for this processor but still run on others | kind: text
    opt | --print-supported-cpus | List the processors it can build for
    opt | --print-enabled-extensions | List the processor features that are turned on
    opt | --print-supported-extensions | List every processor feature it knows
    opt | -fstandalone-debug | Put full type details in the debugging data
    opt | -fno-standalone-debug | Keep the debugging data smaller
    opt | -feliminate-unused-debug-types | Leave unused types out of the debugging data
    opt | -fexceptions | Let exceptions pass through this code
    opt | -ftrapv | Crash when whole-number arithmetic overflows
    opt | -fvisibility=<level> | Which names can be seen outside a library | kind: text
    opt | -fcommon | Merge global variables that share a name
    opt | -fno-common | Report global variables that share a name
    opt | -ftls-model=<model> | How per-thread variables are stored | kind: text
    opt | -flto | Optimise across all files at once when linking
    opt | -emit-llvm | Produce LLVM code instead of machine code
    opt | -### | Show the commands it would run, without running them
    opt | -Qunused-arguments | Do not warn about options that did nothing
    opt | -Xanalyzer <argument> | Pass this on to the code analyser | kind: text
    opt | -Xassembler <argument> | Pass this on to the assembler | kind: text
    opt | -Xlinker <argument> | Pass this on to the linker | kind: text
    opt | -Xpreprocessor <argument> | Pass this on to the preprocessor | kind: text
    opt | -print-file-name=<file> | Show where a library file is | kind: text
    opt | -print-libgcc-file-name | Show where the compiler support library is
    opt | -print-prog-name=<name> | Show where a helper program is | kind: text
    opt | -print-search-dirs | Show where it looks for libraries and tools
    opt | -save-temps | Keep the in-between files
    opt | -save-stats | Save the compiler's own statistics
    opt | -integrated-as | Use the built-in assembler
    opt | -no-integrated-as | Use the separate system assembler
    opt | -time | Time each step
    opt | -ftime-report | Report how long each stage took
    opt | -include <file> | Include this header at the top of every file | kind: file
    opt | -nostdinc | Do not look in the standard header folders
    opt | -nostdlibinc | Skip only the system header folders
    opt | -nobuiltininc | Skip the compiler's own header folder
    opt | -fkeep-system-includes | With -E, leave system headers unexpanded
    opt | -fshow-column | Include the column number in messages
    opt | -fshow-source-location | Include the file and line in messages
    opt | -fcaret-diagnostics | Point at the problem with a ^ mark
    opt | -fdiagnostics-fixit-info | Suggest fixes in messages
    opt | -fdiagnostics-parseable-fixits | Print fixes in a form editors can read
    opt | -fdiagnostics-print-source-range-info | Include the character range in messages
    opt | -fdiagnostics-show-option | Say which option turned on each warning
    opt | -fmessage-length=<columns> | Wrap messages at this width | kind: number
    variant macOS | macOS bundled clang | macOS runtime image executable /usr/bin/clang | revision: 25G342 | tested: macOS 26.7.3 | verified: 2026-12-12
    cmd lldb
    does | debug a program
    arg | The program to debug | kind: file
    opt | -p, --attach-pid <pid> | Attach to a running process | kind: number
    opt | -n, --attach-name <name> | Attach to a process by name | kind: text
    opt | -w, --wait-for | Wait for the named process to start, then attach
    opt | -o, --one-line <command> | Run this debugger command after loading | kind: text
    opt | -O, --one-line-before-file <command> | Run this command before loading | kind: text
    opt | -k, --one-line-on-crash <command> | Run this command if the program crashes | kind: text
    opt | -s, --source <file> | Run commands from a file after loading | kind: file
    opt | -S, --source-before-file <file> | Run commands from a file before loading | kind: file
    opt | -K, --source-on-crash <file> | Run commands from a file on a crash | kind: file
    opt | -Q, --source-quietly | Do not echo commands read from files
    opt | -b, --batch | Run the commands, then quit
    opt | -c, --core <file> | Examine a crash dump | kind: file
    opt | -f, --file <file> | The program to debug | kind: file
    opt | -a, --arch <architecture> | Debug this processor type | kind: text
    opt | -x, --no-lldbinit | Ignore your .lldbinit settings
    opt | --local-lldbinit | Also read .lldbinit from this folder
    opt | -d, --debug | Print details about the debugger itself
    opt | -e, --editor | Open source files in your editor
    opt | -X, --no-use-colors | Turn colours off
    opt | -r, --repl | Start an interactive Swift prompt
    opt | -R, --repl-language <language> | Language for the interactive prompt | kind: text
    opt | -l, --script-language <language> | Language for debugger scripts | kind: text
    opt | -P, --python-path | Show where the Python module is
    opt | --print-script-interpreter-info | Describe the script engine as JSON
    opt | -v, --version | Show the version
    opt | -h, --help | Show help
    variant macOS | macOS bundled lldb | macOS runtime image executable /usr/bin/lldb | revision: 25G342 | tested: macOS 26.7.3 | verified: 2026-12-12
    cmd python3
    does | run Python
    arg | A script to run | kind: file
    opt | -c <code> | Run this code | kind: text
    opt | -m <module> | Run a module | kind: text
    opt | -i | Stay in Python after the script finishes
    opt | -u | Do not buffer output
    opt | -V, --version | Show the version
    opt | -O | Remove assert statements
    opt | -B | Do not write .pyc files
    opt | -E | Ignore Python environment variables
    opt | -I | Isolated mode, ignoring your settings
    opt | -q | Skip the welcome message
    opt | -v | Show every import
    opt | -W <rule> | Control warnings | kind: text
    opt | -h, --help | Show help
    opt | -b | Warn about mixing bytes and text
    opt | -d | Print how the code is being parsed
    opt | -OO | Like -O, and also drop docstrings
    opt | -s | Do not use packages installed just for you
    opt | -S | Do not load the site packages setup
    opt | -x | Skip the first line of the script
    opt | -X <option> | Set an option specific to this version of Python | kind: text
    opt | --check-hash-based-pycs <mode> | When to recheck compiled files | kind: text
    variant macOS | macOS bundled python3 | macOS runtime image executable /usr/bin/python3 | revision: 25G342 | tested: macOS 26.7.3 | verified: 2026-12-12
    cmd perl
    does | run Perl
    arg | A script to run | kind: file
    opt | -e <code> | Run this code | kind: text
    opt | -n | Run the code for every line of input
    opt | -p | Like -n, and print each line afterwards
    opt | -i | Change files in place | risk: careful
    opt | -l | Handle line endings automatically
    opt | -a | Split each line into words
    opt | -F <pattern> | What to split on, with -a | kind: regex
    opt | -E <code> | Like -e, with newer features | kind: text
    opt | -w | Turn on warnings
    opt | -c | Check syntax without running
    opt | -M <module> | Load a module | kind: text
    opt | -v | Show the version
    variant macOS | macOS bundled perl | macOS runtime image executable /usr/bin/perl | revision: 25G342 | tested: macOS 26.7.3 | verified: 2026-12-12
    variant Linux | Debian perl-base perl | Debian bookworm-slim /usr/bin/perl and dpkg package inventory | revision: sha256:e67eeead736ff7bbe258ef088bff683635c561b1fcfefad0806c1df4ab49ce0e | tested: perl-base 5.36.0-7+deb12u4 | verified: 2026-12-12
    cmd sqlite3
    does | work with SQLite databases
    arg | The database file | kind: file
    arg | An SQL statement | kind: text
    opt | -header | Show column names
    opt | -column | Line results up in columns
    opt | -csv | Print as CSV
    opt | -json | Print as JSON
    opt | -markdown | Print as a Markdown table
    opt | -line | One value per line
    opt | -readonly | Do not allow changes
    opt | -separator <text> | Put this between columns | kind: text
    opt | -init <file> | Run commands from a file first | kind: file
    opt | -cmd <command> | Run this command first | kind: text
    opt | -version | Show the version
    opt | -help | Show help
    opt | -A <arguments> | Treat the database as an archive, then quit | kind: text
    opt | -append | Keep the database at the end of another file
    opt | -ascii | Separate output with ASCII control characters
    opt | -bail | Stop at the first error
    opt | -batch | Read input without prompting
    opt | -box | Draw results in boxes
    opt | -deserialize | Load the whole database into memory
    opt | -echo | Print each statement before running it
    opt | -escape <style> | How to show control characters | kind: text
    opt | -hexkey <key> | Encryption key written in hexadecimal | kind: text
    opt | -html | Print as an HTML table
    opt | -interactive | Prompt even when input is piped in
    opt | -key <key> | Encryption key | kind: text
    opt | -list | Separate columns with a bar, the usual way
    opt | -maxsize <bytes> | Largest database -deserialize may load | kind: number
    opt | -memtrace | Report every memory allocation
    opt | -newline <text> | Put this at the end of each row | kind: text
    opt | -nofollow | Refuse to open a database through a symbolic link
    opt | -noheader | Hide column names
    opt | -nonce <text> | Password for leaving safe mode | kind: text
    opt | -no-rowid-in-view | Do not give views a row number column
    opt | -nullvalue <text> | Show this in place of empty values | kind: text
    opt | -pcachetrace | Report page cache activity
    opt | -quote | Print values quoted as they would be in SQL
    opt | -safe | Block anything that reaches outside the database
    opt | -stats | Print memory use after each statement
    opt | -table | Draw results as a text table
    opt | -tabs | Separate columns with tabs
    opt | -textkey <passphrase> | Make the encryption key from this phrase | kind: text
    opt | -unsafe-testing | Allow commands meant only for testing SQLite | risk: careful
    opt | -vfs <name> | Use this file system layer | kind: text
    opt | -vfstrace | Report file system calls
    opt | -zip | Open a ZIP file as a database
    variant macOS | macOS bundled sqlite3 | macOS runtime image executable /usr/bin/sqlite3 | revision: 25G342 | tested: macOS 26.7.3 | verified: 2026-12-12
    cmd crontab
    does | schedule commands to run repeatedly
    arg | A file of schedules to install | kind: file
    opt | -l | List your schedule
    opt | -e | Edit your schedule
    opt | -r | Delete your whole schedule | risk: destructive
    opt | -u <user> | Work on another user's schedule | kind: text
    variant macOS | macOS bundled crontab | macOS runtime image executable /usr/bin/crontab | revision: 25G342 | tested: macOS 26.7.3 | verified: 2026-12-12
    variant Linux | BusyBox crontab | BusyBox image applet inventory | revision: sha256:a7dbc319b1438115a207e11930dc4bb3e643dcb3ec0bdd694bb36cd8fad289ec | tested: 1.37.0 | verified: 2026-12-12
    cmd at
    does | run a command once, later
    arg | When, such as now + 1 hour | kind: text
    opt | -f <file> | Read the commands from a file | kind: file
    opt | -l | List waiting jobs
    opt | -d | Delete a waiting job
    opt | -r | Delete a waiting job
    opt | -c | Show what a job will run
    opt | -m | Send mail when it finishes
    opt | -q <queue> | Use this queue | kind: text
    opt | -b | Run when the Mac is not busy
    opt | -t <time> | Run at this exact time | kind: text
    variant macOS | macOS bundled at | macOS runtime image executable /usr/bin/at | revision: 25G342 | tested: macOS 26.7.3 | verified: 2026-12-12
    cmd man
    does | show the manual for a command
    arg | The command to read about | kind: text
    opt | -k | Search the manuals for a word
    opt | -f | Show a one-line description
    opt | -a | Show every matching page
    opt | -w | Show where the manual file is
    opt | -p <letters> | Run these preprocessors first | kind: text
    opt | -s <sections> | Only these sections, the same as -S | kind: text
    opt | -S <sections> | Only these sections | kind: text
    opt | -P <pager> | Use this program to show it | kind: text
    opt | -d | Show what it would do
    opt | -h | Show help
    opt | -M <path> | Look for manuals here | kind: folder
    opt | -m <system> | Manuals for another system | kind: text
    opt | -o | Prefer untranslated pages
    opt | -t | Format for printing
    variant macOS | macOS bundled man | macOS runtime image executable /usr/bin/man | revision: 25G342 | tested: macOS 26.7.3 | verified: 2026-12-12
    variant Linux | BusyBox man | BusyBox image applet inventory | revision: sha256:a7dbc319b1438115a207e11930dc4bb3e643dcb3ec0bdd694bb36cd8fad289ec | tested: 1.37.0 | verified: 2026-12-12
    cmd apropos
    does | search the manuals for a subject
    arg | A word to search for | kind: text
    opt | -s <sections> | Only search these sections | kind: text
    opt | -d | Show what it is doing, for debugging
    variant macOS | macOS bundled apropos | macOS runtime image executable /usr/bin/apropos | revision: 25G342 | tested: macOS 26.7.3 | verified: 2026-12-12
    cmd cd
    does | change folder
    arg | The folder to go to | kind: folder | says: to {v}
    opt | -q | Do not run folder-change hooks
    opt | -s | Refuse to follow symbolic links
    opt | -L | Follow symbolic links logically
    opt | -P | Use the real folder behind any links
    variant macOS | macOS bundled cd | macOS runtime image executable /usr/bin/cd | revision: 25G342 | tested: macOS 26.7.3 | verified: 2026-12-12
    variant macOS | zsh builtin cd | /bin/zsh builtin table | revision: 25G342 | tested: zsh 5.9 | verified: 2026-12-12
    variant Linux | dash builtin cd | Debian bookworm-slim /bin/sh command lookup and dash package inventory | revision: sha256:e67eeead736ff7bbe258ef088bff683635c561b1fcfefad0806c1df4ab49ce0e | tested: dash 0.5.12-2 | verified: 2026-12-12
    variant Linux | BusyBox ash builtin cd | BusyBox image /bin/sh command lookup | revision: sha256:a7dbc319b1438115a207e11930dc4bb3e643dcb3ec0bdd694bb36cd8fad289ec | tested: 1.37.0 | verified: 2026-12-12
    cmd pwd
    no-args | macOS pwd(1) synopsis lists options only
    does | print the current folder
    opt | -L | Show the path as you got there, through links
    opt | -P | Show the real path, with links resolved
    variant macOS | macOS bundled pwd | macOS runtime image executable /bin/pwd | revision: 25G342 | tested: macOS 26.7.3 | verified: 2026-12-12
    variant macOS | zsh builtin pwd | /bin/zsh builtin table | revision: 25G342 | tested: zsh 5.9 | verified: 2026-12-12
    variant Linux | dash builtin pwd | Debian bookworm-slim /bin/sh command lookup and dash package inventory | revision: sha256:e67eeead736ff7bbe258ef088bff683635c561b1fcfefad0806c1df4ab49ce0e | tested: dash 0.5.12-2 | verified: 2026-12-12
    variant Linux | BusyBox pwd | BusyBox image applet inventory | revision: sha256:a7dbc319b1438115a207e11930dc4bb3e643dcb3ec0bdd694bb36cd8fad289ec | tested: 1.37.0 | verified: 2026-12-12
    cmd alias
    does | give a command a short name
    arg | A name=command pair | kind: text
    opt | -g | Expand anywhere on the line, not just at the start
    opt | -s | Open files with this ending using a command
    opt | -L | Print in a form you can paste into .zshrc
    opt | -m | Treat the argument as a pattern
    opt | -r | Only ordinary aliases
    variant macOS | macOS bundled alias | macOS runtime image executable /usr/bin/alias | revision: 25G342 | tested: macOS 26.7.3 | verified: 2026-12-12
    variant macOS | zsh builtin alias | /bin/zsh builtin table | revision: 25G342 | tested: zsh 5.9 | verified: 2026-12-12
    variant Linux | dash builtin alias | Debian bookworm-slim /bin/sh command lookup and dash package inventory | revision: sha256:e67eeead736ff7bbe258ef088bff683635c561b1fcfefad0806c1df4ab49ce0e | tested: dash 0.5.12-2 | verified: 2026-12-12
    variant Linux | BusyBox ash builtin alias | BusyBox image /bin/sh command lookup | revision: sha256:a7dbc319b1438115a207e11930dc4bb3e643dcb3ec0bdd694bb36cd8fad289ec | tested: 1.37.0 | verified: 2026-12-12
    cmd unalias
    does | remove an alias
    arg | The alias to remove | kind: text
    opt | -a | Remove every alias
    opt | -m | Treat the argument as a pattern
    opt | -s | Remove an ending alias
    variant macOS | macOS bundled unalias | macOS runtime image executable /usr/bin/unalias | revision: 25G342 | tested: macOS 26.7.3 | verified: 2026-12-12
    variant macOS | zsh builtin unalias | /bin/zsh builtin table | revision: 25G342 | tested: zsh 5.9 | verified: 2026-12-12
    variant Linux | dash builtin unalias | Debian bookworm-slim /bin/sh command lookup and dash package inventory | revision: sha256:e67eeead736ff7bbe258ef088bff683635c561b1fcfefad0806c1df4ab49ce0e | tested: dash 0.5.12-2 | verified: 2026-12-12
    variant Linux | BusyBox ash builtin unalias | BusyBox image /bin/sh command lookup | revision: sha256:a7dbc319b1438115a207e11930dc4bb3e643dcb3ec0bdd694bb36cd8fad289ec | tested: 1.37.0 | verified: 2026-12-12
    cmd export
    does | set a variable that other programs can see
    arg | A NAME=value pair | kind: text
    opt | -p | Print exported variables
    variant macOS | zsh builtin export | /bin/zsh builtin table | revision: 25G342 | tested: zsh 5.9 | verified: 2026-12-12
    variant Linux | dash builtin export | Debian bookworm-slim /bin/sh command lookup and dash package inventory | revision: sha256:e67eeead736ff7bbe258ef088bff683635c561b1fcfefad0806c1df4ab49ce0e | tested: dash 0.5.12-2 | verified: 2026-12-12
    variant Linux | BusyBox ash builtin export | BusyBox image /bin/sh command lookup | revision: sha256:a7dbc319b1438115a207e11930dc4bb3e643dcb3ec0bdd694bb36cd8fad289ec | tested: 1.37.0 | verified: 2026-12-12
    cmd unset
    does | delete a variable
    arg | The variable to delete | kind: text
    opt | -f | Delete a function instead
    opt | -v | Delete a variable (the default)
    opt | -m | Treat the argument as a pattern
    variant macOS | zsh builtin unset | /bin/zsh builtin table | revision: 25G342 | tested: zsh 5.9 | verified: 2026-12-12
    variant Linux | dash builtin unset | Debian bookworm-slim /bin/sh command lookup and dash package inventory | revision: sha256:e67eeead736ff7bbe258ef088bff683635c561b1fcfefad0806c1df4ab49ce0e | tested: dash 0.5.12-2 | verified: 2026-12-12
    variant Linux | BusyBox ash builtin unset | BusyBox image /bin/sh command lookup | revision: sha256:a7dbc319b1438115a207e11930dc4bb3e643dcb3ec0bdd694bb36cd8fad289ec | tested: 1.37.0 | verified: 2026-12-12
    cmd set
    does | change shell settings
    opt | -e | Stop a script at the first command that fails
    opt | -u | Treat unset variables as errors
    opt | -x | Print each command before running it
    opt | -o <option> | Turn a named option on | kind: text
    opt | -v | Print each line as it is read
    opt | -n | Check syntax without running
    opt | -F | Do not expand wildcards
    opt | -a | Export every variable you set
    variant macOS | zsh builtin set | /bin/zsh builtin table | revision: 25G342 | tested: zsh 5.9 | verified: 2026-12-12
    variant Linux | dash builtin set | Debian bookworm-slim /bin/sh command lookup and dash package inventory | revision: sha256:e67eeead736ff7bbe258ef088bff683635c561b1fcfefad0806c1df4ab49ce0e | tested: dash 0.5.12-2 | verified: 2026-12-12
    variant Linux | BusyBox ash builtin set | BusyBox image /bin/sh command lookup | revision: sha256:a7dbc319b1438115a207e11930dc4bb3e643dcb3ec0bdd694bb36cd8fad289ec | tested: 1.37.0 | verified: 2026-12-12
    cmd setopt
    does | turn zsh options on
    arg | The option to turn on | kind: text
    opt | -m | Treat the argument as a pattern
    opt | -o <option> | Turn on the option with this name | kind: text
    variant macOS | zsh builtin setopt | /bin/zsh builtin table | revision: 25G342 | tested: zsh 5.9 | verified: 2026-12-12
    cmd source
    does | run a file in this shell
    arg | The file to run | kind: file
    variant macOS | zsh builtin source | /bin/zsh builtin table | revision: 25G342 | tested: zsh 5.9 | verified: 2026-12-12
    variant Linux | BusyBox ash builtin source | BusyBox image /bin/sh command lookup | revision: sha256:a7dbc319b1438115a207e11930dc4bb3e643dcb3ec0bdd694bb36cd8fad289ec | tested: 1.37.0 | verified: 2026-12-12
    cmd history
    does | show commands you have run
    arg | Where to start in the list | kind: signed-number
    opt | -n | Leave out the numbers
    opt | -r | Newest first
    opt | -d | Show when each was run
    opt | -i | Show dates as year-month-day
    opt | -E | Show dates as day.month.year
    opt | -D | Show how long each took
    opt | -m | Show only commands matching a pattern
    variant macOS | zsh builtin history | /bin/zsh builtin table | revision: 25G342 | tested: zsh 5.9 | verified: 2026-12-12
    variant Linux | BusyBox ash builtin history | BusyBox image /bin/sh command lookup | revision: sha256:a7dbc319b1438115a207e11930dc4bb3e643dcb3ec0bdd694bb36cd8fad289ec | tested: 1.37.0 | verified: 2026-12-12
    cmd type
    does | say what a name runs
    arg | The command to look up | kind: text
    opt | -a | Show every match, not just the first
    opt | -f | Print a function's body
    opt | -p | Search only the programs on your PATH
    opt | -w | Say whether it is an alias, builtin or file
    opt | -s | Follow symbolic links to the real file
    opt | -m | Treat the argument as a pattern
    variant macOS | macOS bundled type | macOS runtime image executable /usr/bin/type | revision: 25G342 | tested: macOS 26.7.3 | verified: 2026-12-12
    variant macOS | zsh builtin type | /bin/zsh builtin table | revision: 25G342 | tested: zsh 5.9 | verified: 2026-12-12
    variant Linux | dash builtin type | Debian bookworm-slim /bin/sh command lookup and dash package inventory | revision: sha256:e67eeead736ff7bbe258ef088bff683635c561b1fcfefad0806c1df4ab49ce0e | tested: dash 0.5.12-2 | verified: 2026-12-12
    variant Linux | BusyBox ash builtin type | BusyBox image /bin/sh command lookup | revision: sha256:a7dbc319b1438115a207e11930dc4bb3e643dcb3ec0bdd694bb36cd8fad289ec | tested: 1.37.0 | verified: 2026-12-12
    cmd whence
    does | show what a name stands for
    arg | The command to look up | kind: text
    opt | -v | Describe it in words
    opt | -c | Print like which does
    opt | -a | Show every match
    opt | -w | Say what kind of thing it is
    opt | -p | Search only the PATH
    opt | -f | Print a function's body
    opt | -s | Follow symbolic links
    opt | -m | Treat the argument as a pattern
    opt | -S | Show every step when following symbolic links
    opt | -x <spaces> | Indent printed functions by this much | kind: number
    variant macOS | zsh builtin whence | /bin/zsh builtin table | revision: 25G342 | tested: zsh 5.9 | verified: 2026-12-12
    cmd read
    does | read a line of input into a variable
    arg | The variable to fill, with an optional ?prompt | kind: text
    opt | -r | Keep backslashes as they are
    opt | -s | Do not show what is typed
    opt | -q | Wait for a single y or n
    opt | -k <count> | Read this many characters | kind: number
    opt | -t <seconds> | Give up after this long | kind: number
    opt | -A | Split the words into a list
    opt | -d <char> | Stop at this character | kind: text
    opt | -u <number> | Read from this file number | kind: number
    variant macOS | macOS bundled read | macOS runtime image executable /usr/bin/read | revision: 25G342 | tested: macOS 26.7.3 | verified: 2026-12-12
    variant macOS | zsh builtin read | /bin/zsh builtin table | revision: 25G342 | tested: zsh 5.9 | verified: 2026-12-12
    variant Linux | dash builtin read | Debian bookworm-slim /bin/sh command lookup and dash package inventory | revision: sha256:e67eeead736ff7bbe258ef088bff683635c561b1fcfefad0806c1df4ab49ce0e | tested: dash 0.5.12-2 | verified: 2026-12-12
    variant Linux | BusyBox ash builtin read | BusyBox image /bin/sh command lookup | revision: sha256:a7dbc319b1438115a207e11930dc4bb3e643dcb3ec0bdd694bb36cd8fad289ec | tested: 1.37.0 | verified: 2026-12-12
    cmd test
    does | check whether something is true
    arg | The thing to test | kind: text
    opt | -e <path> | It exists | kind: file
    opt | -f <path> | It is a file | kind: file
    opt | -d <path> | It is a folder | kind: folder
    opt | -s <path> | It exists and is not empty | kind: file
    opt | -r <path> | You can read it | kind: file
    opt | -w <path> | You can write to it | kind: file
    opt | -x <path> | You can run it | kind: file
    opt | -L <path> | It is a symbolic link | kind: file
    opt | -z <text> | The text is empty | kind: text
    opt | -n <text> | The text is not empty | kind: text
    opt | -b <path> | It is a block device | kind: file
    opt | -c <path> | It is a character device | kind: file
    opt | -g <path> | Its set-group-ID bit is on | kind: file
    opt | -h <path> | It is a symbolic link, the same as -L | kind: file
    opt | -k <path> | Its sticky bit is on | kind: file
    opt | -p <path> | It is a named pipe | kind: file
    opt | -t <number> | This stream number is a terminal | kind: number
    opt | -u <path> | Its set-user-ID bit is on | kind: file
    opt | -O <path> | You own it | kind: file
    opt | -G <path> | Its group is yours | kind: file
    opt | -S <path> | It is a socket | kind: file
    variant macOS | macOS bundled test | macOS runtime image executable /bin/test | revision: 25G342 | tested: macOS 26.7.3 | verified: 2026-12-12
    variant macOS | zsh builtin test | /bin/zsh builtin table | revision: 25G342 | tested: zsh 5.9 | verified: 2026-12-12
    variant Linux | dash builtin test | Debian bookworm-slim /bin/sh command lookup and dash package inventory | revision: sha256:e67eeead736ff7bbe258ef088bff683635c561b1fcfefad0806c1df4ab49ce0e | tested: dash 0.5.12-2 | verified: 2026-12-12
    variant Linux | BusyBox test | BusyBox image applet inventory | revision: sha256:a7dbc319b1438115a207e11930dc4bb3e643dcb3ec0bdd694bb36cd8fad289ec | tested: 1.37.0 | verified: 2026-12-12
    cmd jobs
    does | list jobs running in this shell
    arg | A job number such as %1 | kind: text
    opt | -l | Include process IDs
    opt | -p | Show process group IDs
    opt | -r | Only running jobs
    opt | -s | Only paused jobs
    opt | -d | Show each job's folder
    variant macOS | macOS bundled jobs | macOS runtime image executable /usr/bin/jobs | revision: 25G342 | tested: macOS 26.7.3 | verified: 2026-12-12
    variant macOS | zsh builtin jobs | /bin/zsh builtin table | revision: 25G342 | tested: zsh 5.9 | verified: 2026-12-12
    variant Linux | dash builtin jobs | Debian bookworm-slim /bin/sh command lookup and dash package inventory | revision: sha256:e67eeead736ff7bbe258ef088bff683635c561b1fcfefad0806c1df4ab49ce0e | tested: dash 0.5.12-2 | verified: 2026-12-12
    variant Linux | BusyBox ash builtin jobs | BusyBox image /bin/sh command lookup | revision: sha256:a7dbc319b1438115a207e11930dc4bb3e643dcb3ec0bdd694bb36cd8fad289ec | tested: 1.37.0 | verified: 2026-12-12
    cmd fg
    does | bring a job to the front
    arg | A job number such as %1 | kind: text
    variant macOS | macOS bundled fg | macOS runtime image executable /usr/bin/fg | revision: 25G342 | tested: macOS 26.7.3 | verified: 2026-12-12
    variant macOS | zsh builtin fg | /bin/zsh builtin table | revision: 25G342 | tested: zsh 5.9 | verified: 2026-12-12
    variant Linux | dash builtin fg | Debian bookworm-slim /bin/sh command lookup and dash package inventory | revision: sha256:e67eeead736ff7bbe258ef088bff683635c561b1fcfefad0806c1df4ab49ce0e | tested: dash 0.5.12-2 | verified: 2026-12-12
    variant Linux | BusyBox ash builtin fg | BusyBox image /bin/sh command lookup | revision: sha256:a7dbc319b1438115a207e11930dc4bb3e643dcb3ec0bdd694bb36cd8fad289ec | tested: 1.37.0 | verified: 2026-12-12
    cmd bg
    does | let a paused job carry on in the background
    arg | A job number such as %1 | kind: text
    variant macOS | macOS bundled bg | macOS runtime image executable /usr/bin/bg | revision: 25G342 | tested: macOS 26.7.3 | verified: 2026-12-12
    variant macOS | zsh builtin bg | /bin/zsh builtin table | revision: 25G342 | tested: zsh 5.9 | verified: 2026-12-12
    variant Linux | dash builtin bg | Debian bookworm-slim /bin/sh command lookup and dash package inventory | revision: sha256:e67eeead736ff7bbe258ef088bff683635c561b1fcfefad0806c1df4ab49ce0e | tested: dash 0.5.12-2 | verified: 2026-12-12
    variant Linux | BusyBox ash builtin bg | BusyBox image /bin/sh command lookup | revision: sha256:a7dbc319b1438115a207e11930dc4bb3e643dcb3ec0bdd694bb36cd8fad289ec | tested: 1.37.0 | verified: 2026-12-12
    cmd disown
    does | detach a job from this shell
    arg | A job number such as %1 | kind: text
    variant macOS | zsh builtin disown | /bin/zsh builtin table | revision: 25G342 | tested: zsh 5.9 | verified: 2026-12-12
    cmd wait
    does | wait for background jobs to finish
    arg | A job or process ID | kind: text
    variant macOS | macOS bundled wait | macOS runtime image executable /usr/bin/wait | revision: 25G342 | tested: macOS 26.7.3 | verified: 2026-12-12
    variant macOS | zsh builtin wait | /bin/zsh builtin table | revision: 25G342 | tested: zsh 5.9 | verified: 2026-12-12
    variant Linux | dash builtin wait | Debian bookworm-slim /bin/sh command lookup and dash package inventory | revision: sha256:e67eeead736ff7bbe258ef088bff683635c561b1fcfefad0806c1df4ab49ce0e | tested: dash 0.5.12-2 | verified: 2026-12-12
    variant Linux | BusyBox ash builtin wait | BusyBox image /bin/sh command lookup | revision: sha256:a7dbc319b1438115a207e11930dc4bb3e643dcb3ec0bdd694bb36cd8fad289ec | tested: 1.37.0 | verified: 2026-12-12
    cmd trap
    does | run a command when a signal arrives
    arg | The command to run | kind: text
    arg | The signal, such as INT or EXIT | kind: text
    variant macOS | zsh builtin trap | /bin/zsh builtin table | revision: 25G342 | tested: zsh 5.9 | verified: 2026-12-12
    variant Linux | dash builtin trap | Debian bookworm-slim /bin/sh command lookup and dash package inventory | revision: sha256:e67eeead736ff7bbe258ef088bff683635c561b1fcfefad0806c1df4ab49ce0e | tested: dash 0.5.12-2 | verified: 2026-12-12
    variant Linux | BusyBox ash builtin trap | BusyBox image /bin/sh command lookup | revision: sha256:a7dbc319b1438115a207e11930dc4bb3e643dcb3ec0bdd694bb36cd8fad289ec | tested: 1.37.0 | verified: 2026-12-12
    cmd pushd
    does | go to a folder, remembering where you were
    arg | The folder to go to | kind: folder
    opt | -q | Do not print the stack
    variant macOS | zsh builtin pushd | /bin/zsh builtin table | revision: 25G342 | tested: zsh 5.9 | verified: 2026-12-12
    cmd popd
    does | go back to the last remembered folder
    opt | -q | Do not print the stack
    variant macOS | zsh builtin popd | /bin/zsh builtin table | revision: 25G342 | tested: zsh 5.9 | verified: 2026-12-12
    cmd dirs
    does | list remembered folders
    opt | -v | One per line, numbered
    opt | -c | Forget them all
    opt | -l | Show full paths
    opt | -p | One per line
    variant macOS | zsh builtin dirs | /bin/zsh builtin table | revision: 25G342 | tested: zsh 5.9 | verified: 2026-12-12
    """
    // swiftlint:enable line_length
}
