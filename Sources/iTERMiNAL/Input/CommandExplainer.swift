import Foundation

/// Explains a command line as it is typed: what each word is, and what the whole line
/// does, in plain words. Foundation only, so scripts/input-logic-check compiles it.
///
/// It never runs anything and never fails on a half-typed line. It reads the flag
/// tables in `CommandSpecs` for what a flag means, and takes a program's one-line
/// summary and what it knows about files from the caller, so it has no view of the
/// Command Studio's data or the disk. A port of the mock in docs/design/command-center-workbench-mock
/// (engine.js), which is the reference for the wording.
enum CommandExplainer {

    // MARK: Results

    enum RowKind: Equatable { case assign, prefix, command, sub, flag, unknown, arg, redirect }

    /// One piece of the line and what it means.
    struct Row: Equatable {
        var id: String
        var stage: Int
        var kind: RowKind
        /// UTF-16 offsets into the text.
        var range: Range<Int>
        var text: String
        var label: String
        /// A flag's value (`3` in `-n 3`), when it has one.
        var value: String?
        var missingValue = false
        /// `-3` standing for `-n 3`.
        var shorthand = false
        /// A command word that is on no Command Studio page and has no flag table.
        var unknownTool = false
        /// The name inside `{{name}}`, for an argument still to be filled in.
        var placeholder: String?
    }

    struct Stage {
        var index = 0
        var range: Range<Int>
        var command: String?
        var spec: CommandSpec?
        var subcommand: SpecEntry?
        var rows: [Row] = []
        var words: [Word] = []
        var redirects: [Redirect] = []
        var assigns: [Word] = []
        var prefixes: [Word] = []
        var uses: [Use] = []
        var unknown: [Word] = []
        var positional: [Word] = []
        var commandWord: Word?
        var subWord: Word?
        var commandIsPlaceholder = false

        func has(_ names: String...) -> Bool { hasAny(names) }
        func hasAny(_ names: [String]) -> Bool {
            uses.contains { u in names.contains { u.entry.names.contains($0) } }
        }
        func value(_ names: String...) -> String? {
            uses.first { u in names.contains { u.entry.names.contains($0) } }?.value
        }
    }

    struct Link: Equatable {
        var op: String
        var range: Range<Int>
    }

    enum NoteLevel: Equatable { case info, warn, danger }
    struct Note: Equatable {
        var level: NoteLevel
        var text: String
        var stage: Int?
        /// What this note says the command risks. Separate from `level`, which is
        /// how the note is shown: "macOS grep has no -P" is a warning, not a risk.
        var risk: Risk = .normal
    }

    /// One thing wrong, or worth a look, in the command as it stands: an open
    /// quote, a line that stops at an operator, a flag the program does not list,
    /// a value of the wrong kind, what is still to be filled in.
    struct Issue: Equatable {
        var level: NoteLevel
        var text: String
        /// About flags that do not go together, or one that needs another.
        var isCompatibility = false
        /// UTF-16 range in the draft the issue describes.
        var sourceRange: Range<Int>? = nil
        var replacement: String? = nil
    }

    /// What the whole command, read together, is known to risk.
    ///
    /// Advice, never a gate: nothing here runs, blocks or allows a command, and
    /// no caller may use it to decide to run one. `level == .normal` means no
    /// danger was found among the ones this knows, not that the command is safe:
    /// `unassessed` names the commands it knows nothing about.
    struct RiskAssessment: Equatable {
        var level: Risk
        /// The notes behind `level`, most serious first.
        var reasons: [Note]
        /// Commands in the line that are not in the table of tools, so nothing
        /// is known about what they do.
        var unassessed: [String]
    }

    enum Effect: String, CaseIterable, Equatable {
        case informational = "Informational"
        case readOnly = "Read-only"
        case modification = "Modification"
        case elevated = "Elevated"
        case network = "Network"
        case destructive = "Destructive"
    }

    struct EffectFinding: Equatable {
        var effect: Effect
        var reason: String
        /// UTF-16 offsets in the original command.
        var range: Range<Int>
    }

    struct EffectReview: Equatable {
        enum Coverage: Equatable {
            case checked, partial, skipped, unavailable
        }

        var coverage: Coverage
        var findings: [EffectFinding] = []
        var coverageReason: String? = nil

        var labels: [String] {
            Effect.allCases.filter { effect in findings.contains { $0.effect == effect } }.map(\.rawValue)
        }

        var summary: String {
            switch coverage {
            case .checked: return labels.joined(separator: " · ")
            case .partial, .skipped, .unavailable:
                let status = coverage == .skipped ? "Analysis skipped" : "Effects unknown"
                return (labels + [status]).joined(separator: " · ")
            }
        }
    }

    /// Before and after of a `chmod`, as nine read/write/run bits.
    struct ChmodLens: Equatable {
        var before: [Bool]
        var after: [Bool]
        var beforeText: String
        var afterText: String
        var octal: String
        var file: String?
        var known: Bool
        var isDirectory: Bool
        var words: String
        var same: Bool
    }

    struct ResetLens: Equatable {
        enum Mode: String { case soft, mixed, hard }
        var mode: Mode
        var target: String
        /// How many commits back `HEAD~n` goes; 0 for `HEAD`.
        var back: Int
        var isRevision: Bool
        /// `git reset file`: it unstages a file and moves nothing.
        var fileReset: Bool
    }

    enum Lens: Equatable {
        case chmod(ChmodLens)
        case gitReset(ResetLens)
    }

    struct Explanation {
        var text: String
        var stages: [Stage]
        var links: [Link]
        var sentence: String
        var pattern: String?
        var notes: [Note]
        var lens: Lens?
        /// `{{name}}` still to be filled in, in order.
        var placeholders: [(name: String, range: Range<Int>)]
        var issues: [Issue]
        var risk: RiskAssessment
        var effects: EffectReview
    }

    /// What the caller knows about the world the line would run in.
    struct Context {
        var spec: (String) -> CommandSpec?
        /// A program's one-line summary from its Command Studio page.
        var summary: (String) -> String?
        /// Mode string (`rw-r--r--`) and whether it is a folder, for a file the caller knows about.
        var file: (String) -> (mode: String, isDirectory: Bool)?

        init(spec: @escaping (String) -> CommandSpec? = { CommandSpecs.spec(named: $0) },
             summary: @escaping (String) -> String? = { _ in nil },
             file: @escaping (String) -> (mode: String, isDirectory: Bool)? = { _ in nil }) {
            self.spec = spec
            self.summary = summary
            self.file = file
        }
    }

    // MARK: Entry point

    static func explain(_ text: String, context: Context = Context()) -> Explanation {
        let parsed = parse(text, context: context)
        let notes = notes(parsed)
        return Explanation(
            text: text,
            stages: parsed.stages,
            links: parsed.links,
            sentence: sentence(parsed, context),
            pattern: pattern(parsed),
            notes: notes,
            lens: lens(parsed, context),
            placeholders: placeholders(in: text),
            issues: issues(parsed, notes: notes),
            risk: assessment(parsed, notes: notes),
            effects: reviewEffects(parsed, notes: notes))
    }

    // MARK: Lexer

    struct Word {
        enum Kind { case word, op, comment }
        var kind: Kind
        var start: Int
        var end: Int
        var raw: String
        /// The text with quotes and backslashes taken out.
        var value: String
        var quoted = false
        var op = ""
    }

    struct Redirect {
        var op: String
        var word: Word?
        var range: Range<Int>
        var missing = false
    }

    struct Use {
        var entry: SpecEntry
        var typed: String
        var start: Int
        var end: Int
        var value: String?
        var valueWord: Word?
        var attached = false
        var missingValue = false
        var shorthand = false
        var synthetic = false
    }

    fileprivate struct Parsed {
        var text: String
        var stages: [Stage]
        var links: [Link]
        var unterminated: String?
        var dangling: Link?
    }

    private static let operators = ["2>&1", "&>>", "2>>", ">>", "&&", "||", "&>", "2>", ">", "<", "|", ";", "&"]
    private static let redirectOperators: Set<String> = ["2>&1", "&>>", "2>>", ">>", "&>", "2>", ">", "<"]

    private static func lex(_ text: String) -> (words: [Word], unterminated: String?) {
        let chars = Array(text)
        // UTF-16 offset of each character, so ranges can go straight into an NSRange.
        var offset = [Int](); offset.reserveCapacity(chars.count + 1)
        var running = 0
        for c in chars { offset.append(running); running += String(c).utf16.count }
        offset.append(running)

        let n = chars.count
        func starts(_ s: String, at i: Int) -> Bool {
            let u = Array(s)
            guard i + u.count <= n else { return false }
            for k in 0..<u.count where chars[i + k] != u[k] { return false }
            return true
        }
        func slice(_ a: Int, _ b: Int) -> String { String(chars[a..<min(b, n)]) }
        func isSpace(_ c: Character) -> Bool { c == " " || c == "\t" || c == "\n" }

        var words: [Word] = []
        var unterminated: String?
        var i = 0
        while i < n {
            let c = chars[i]
            if isSpace(c) { i += 1; continue }
            if c == "#" {
                words.append(Word(kind: .comment, start: offset[i], end: offset[n], raw: slice(i, n), value: slice(i, n)))
                break
            }
            if let op = operators.first(where: { starts($0, at: i) }) {
                let len = op.count
                words.append(Word(kind: .op, start: offset[i], end: offset[i + len], raw: op, value: op, op: op))
                i += len
                continue
            }
            let start = i
            var value = ""
            var quoted = false
            while i < n {
                let ch = chars[i]
                if isSpace(ch) || ch == "|" || ch == "&" || ch == ";" || ch == "<" || ch == ">" { break }
                if ch == "{", i + 1 < n, chars[i + 1] == "{" {
                    var e = i + 2
                    var found = -1
                    while e + 1 < n { if chars[e] == "}" && chars[e + 1] == "}" { found = e; break }; e += 1 }
                    if found >= 0 { value += slice(i, found + 2); i = found + 2; continue }
                }
                if ch == "$", i + 1 < n, chars[i + 1] == "(" {
                    var depth = 0
                    var j = i + 1
                    while j < n {
                        if chars[j] == "(" { depth += 1 }
                        else if chars[j] == ")" { depth -= 1; if depth == 0 { j += 1; break } }
                        j += 1
                    }
                    value += slice(i, j)
                    i = j
                    continue
                }
                if ch == "'" {
                    i += 1
                    while i < n, chars[i] != "'" { value.append(chars[i]); i += 1 }
                    quoted = true
                    if i >= n { unterminated = "single" } else { i += 1 }
                    continue
                }
                if ch == "\"" {
                    i += 1
                    while i < n, chars[i] != "\"" {
                        if chars[i] == "\\", i + 1 < n { value.append(chars[i + 1]); i += 2; continue }
                        value.append(chars[i]); i += 1
                    }
                    quoted = true
                    if i >= n { unterminated = "double" } else { i += 1 }
                    continue
                }
                if ch == "\\", i + 1 < n { value.append(chars[i + 1]); i += 2; continue }
                value.append(ch)
                i += 1
            }
            words.append(Word(kind: .word, start: offset[start], end: offset[i], raw: slice(start, i), value: value, quoted: quoted))
        }
        return (words, unterminated)
    }

    // MARK: Placeholders

    static func isPlaceholder(_ v: String) -> Bool { placeholderName(v) != nil }

    static func placeholderName(_ v: String) -> String? {
        guard v.hasPrefix("{{"), v.hasSuffix("}}"), v.count >= 4 else { return nil }
        let inner = v.dropFirst(2).dropLast(2)
        return inner.contains("{") || inner.contains("}") ? nil : String(inner)
    }

    private static func placeholders(in text: String) -> [(name: String, range: Range<Int>)] {
        let ns = text as NSString
        guard let re = try? NSRegularExpression(pattern: "\\{\\{[^{}]*\\}\\}") else { return [] }
        return re.matches(in: text, range: NSRange(location: 0, length: ns.length)).map { m -> (name: String, range: Range<Int>) in
            let s = ns.substring(with: m.range)
            return (String(s.dropFirst(2).dropLast(2)), m.range.location..<(m.range.location + m.range.length))
        }
    }

    // MARK: Parse into stages

    private static let prefixWords: Set<String> = ["sudo", "doas", "time", "nohup", "nice", "env", "command", "exec"]
    /// The wrapper words that take flags of their own before the command they run.
    private static let wrappersWithFlags: Set<String> = ["sudo", "doas", "time", "nice"]

    private static func parse(_ text: String, context: Context) -> Parsed {
        let (words, unterminated) = lex(text)
        var stages: [Stage] = []
        var links: [Link] = []
        var cur = Stage(range: 0..<0)
        func close(_ s: inout Stage) {
            let end = s.words.last?.end ?? s.range.lowerBound
            s.range = s.range.lowerBound..<end
        }
        var k = 0
        while k < words.count {
            let w = words[k]
            if w.kind == .comment { k += 1; continue }
            if w.kind == .op {
                if redirectOperators.contains(w.op) {
                    if w.op == "2>&1" {
                        cur.redirects.append(Redirect(op: w.op, word: nil, range: w.start..<w.end))
                    } else if k + 1 < words.count, words[k + 1].kind == .word {
                        let t = words[k + 1]
                        cur.redirects.append(Redirect(op: w.op, word: t, range: w.start..<t.end))
                        k += 1
                    } else {
                        cur.redirects.append(Redirect(op: w.op, word: nil, range: w.start..<w.end, missing: true))
                    }
                    k += 1
                    continue
                }
                close(&cur)
                stages.append(cur)
                links.append(Link(op: w.op, range: w.start..<w.end))
                cur = Stage(range: w.end..<w.end)
                k += 1
                continue
            }
            cur.words.append(w)
            k += 1
        }
        close(&cur)
        let dangling = cur.words.isEmpty && cur.redirects.isEmpty && !links.isEmpty
        if !dangling { stages.append(cur) }
        for i in stages.indices {
            stages[i].index = i
            analyze(&stages[i], context)
        }
        return Parsed(text: text, stages: stages, links: links, unterminated: unterminated, dangling: dangling ? links.last : nil)
    }

    // MARK: Stage analysis

    private static func lookup(_ lists: [[SpecEntry]], _ name: String) -> SpecEntry? {
        for list in lists { if let e = list.first(where: { $0.names.contains(name) }) { return e } }
        return nil
    }

    private static func isAssignment(_ raw: String) -> Bool {
        guard let eq = raw.firstIndex(of: "=") else { return false }
        let name = raw[raw.startIndex..<eq]
        guard let f = name.first, f == "_" || f.isLetter, f.isASCII else { return false }
        return name.allSatisfy { ($0 == "_" || $0.isLetter || $0.isNumber) && $0.isASCII }
    }

    private static func matches(_ pattern: String, _ s: String) -> Bool {
        s.range(of: pattern, options: .regularExpression) != nil
    }

    /// Capture groups of the first match, or nil.
    private static func groups(_ pattern: String, _ s: String) -> [String?]? {
        guard let re = try? NSRegularExpression(pattern: pattern) else { return nil }
        let ns = s as NSString
        guard let m = re.firstMatch(in: s, range: NSRange(location: 0, length: ns.length)) else { return nil }
        return (0..<m.numberOfRanges).map { i in
            let r = m.range(at: i)
            return r.location == NSNotFound ? nil : ns.substring(with: r)
        }
    }

    private static func analyze(_ stage: inout Stage, _ context: Context) {
        let ws = stage.words
        var wi = 0
        while wi < ws.count, isAssignment(ws[wi].raw) { stage.assigns.append(ws[wi]); wi += 1 }
        // A bare `env` is the command that prints the environment, not a prefix for one.
        while wi < ws.count, prefixWords.contains(ws[wi].value), !(ws[wi].value == "env" && wi + 1 == ws.count) {
            let p = ws[wi]
            stage.prefixes.append(p)
            wi += 1
            if wrappersWithFlags.contains(p.value) {
                // The table says which of those flags take a value: `nice -n 10 tar` runs tar, not 10.
                let own = context.spec(p.value)?.options ?? []
                while wi < ws.count, ws[wi].value.hasPrefix("-") {
                    let f = ws[wi]
                    stage.prefixes.append(f)
                    wi += 1
                    if wi < ws.count, (p.value == "doas" && f.value == "-u"
                        || own.contains(where: { $0.takesSeparateValue && $0.names.contains(f.value) })) {
                        stage.prefixes.append(ws[wi])
                        wi += 1
                    }
                }
            }
        }
        // `sudo -k` runs nothing else, so sudo is the command there and the flags are its own.
        if wi == ws.count, stage.prefixes.count > 1, wrappersWithFlags.contains(stage.prefixes[0].value) {
            wi -= stage.prefixes.count
            stage.prefixes = []
        }
        guard wi < ws.count else { return }
        let command = ws[wi]
        stage.commandWord = command
        stage.command = command.value
        stage.commandIsPlaceholder = isPlaceholder(command.value)
        stage.spec = context.spec(command.value)
        let args = Array(ws[(wi + 1)...])
        let spec = stage.spec
        var optLists: [[SpecEntry]] = spec.map { [$0.options] } ?? []
        var k = 0
        var afterDashDash = false

        while k < args.count {
            let w = args[k], v = w.value
            // `xargs grep -s x`: from the command it runs on, every word is that command's, `--` and flags included.
            if let at = spec?.runsAt, stage.positional.count >= at { stage.positional.append(w); k += 1; continue }
            if afterDashDash || (w.quoted && !v.hasPrefix("-")) || isPlaceholder(v) { stage.positional.append(w); k += 1; continue }
            if v == "--" { afterDashDash = true; k += 1; continue }
            // BSD ps takes its flags with no dash: `ps aux`.
            let bareCluster = stage.command == "ps" && stage.positional.isEmpty && stage.uses.isEmpty
                && !v.isEmpty && v.allSatisfy { $0.isASCII && $0.isLetter }
            // `--include='*.swift'` is still the flag: only its value is quoted.
            let flagish = v.count > 1 && v.hasPrefix("-") && (!w.quoted || matches("^--[A-Za-z0-9][A-Za-z0-9-]*=", w.raw))
            if !flagish && !bareCluster {
                if let spec, spec.hasSubcommands, stage.subcommand == nil, let sub = spec.subcommand(named: v) {
                    stage.subcommand = sub
                    stage.subWord = w
                    optLists = [spec.subcommandOptions[sub.names[0]] ?? [], spec.options]
                    k += 1
                    continue
                }
                stage.positional.append(w)
                k += 1
                continue
            }
            guard spec != nil else { stage.unknown.append(w); k += 1; continue }
            switch consumeFlag(stage, args, k, optLists, bareCluster) {
            case .unknown(let used): stage.unknown.append(w); k += used
            case .positional(let used): stage.positional.append(w); k += used
            case .uses(let u, let used): stage.uses.append(contentsOf: u); k += used
            }
        }
        buildRows(&stage, context)
    }

    private enum Consumed {
        case unknown(Int)
        case positional(Int)
        case uses([Use], Int)
    }

    private static func numericShorthand(_ cmd: String, _ digits: String) -> String? {
        let s = digits == "1" ? "" : "s"
        switch cmd {
        case "head": return "Show the first \(digits) line\(s) (shorthand for -n \(digits))"
        case "tail": return "Show the last \(digits) line\(s) (shorthand for -n \(digits))"
        default: return nil
        }
    }

    private static func consumeFlag(_ stage: Stage, _ args: [Word], _ k: Int, _ lists: [[SpecEntry]], _ bare: Bool) -> Consumed {
        let w = args[k], v = w.value
        func find(_ name: String) -> SpecEntry? { lookup(lists, name) }
        func next() -> Word? { k + 1 < args.count ? args[k + 1] : nil }
        func use(_ e: SpecEntry, _ typed: String, _ s: Int, _ e2: Int, _ value: String?, _ vw: Word? = nil) -> Use {
            Use(entry: e, typed: typed, start: s, end: e2, value: value, valueWord: vw)
        }

        if v.hasPrefix("-"), let eq = v.firstIndex(of: "=") {
            let long = v.hasPrefix("--")
            let name = String(v[v.startIndex..<eq])
            let rest = String(v[v.index(after: eq)...])
            // A long flag takes `=value` however the table writes it; a one-dash flag only
            // when the table writes it that way (`clang -std=c11`).
            if let e = find(name + "=") ?? (long ? find(name) : nil) { return .uses([use(e, name, w.start, w.end, rest)], 1) }
            if long { return .unknown(1) }
        }
        if !bare {
            var e = find(v)
            var viaEquals = false
            if e == nil, v.hasPrefix("--"), let withEq = find(v + "=") { e = withEq; viaEquals = true }
            if let e {
                if e.takesSeparateValue || viaEquals {
                    if let nw = next(), nw.kind == .word { return .uses([use(e, v, w.start, nw.end, nw.value, nw)], 2) }
                    var u = use(e, v, w.start, w.end, nil)
                    u.missingValue = true
                    return .uses([u], 1)
                }
                return .uses([use(e, v, w.start, w.end, nil)], 1)
            }
            if matches("^-[0-9]+$", v), let cmd = stage.command {
                let digits = String(v.dropFirst())
                if let detail = numericShorthand(cmd, digits) {
                    var entry = SpecEntry(names: ["-n"], display: v, detail: detail, takesSeparateValue: true)
                    entry.conflicts = find("-n")?.conflicts ?? []
                    var u = use(entry, v, w.start, w.end, digits)
                    u.shorthand = true
                    u.synthetic = true
                    return .uses([u], 1)
                }
            }
            if stage.command == "chmod", matches("^-[rwxXst]+$", v) { return .positional(1) }
            // `seq 5 -1 1` counts down: a negative number is not a flag.
            if stage.command == "seq", matches("^-[0-9]*\\.?[0-9]+$", v) { return .positional(1) }
            if v == "-" { return .positional(1) }
        }
        // A cluster of one-letter flags: -lth, or BSD ps's aux.
        let body = bare ? v : String(v.dropFirst())
        guard let first = body.first, first.isASCII, first.isLetter || first.isNumber || first == "@" else { return .unknown(1) }
        var uses: [Use] = []
        var used = 1
        let letters = Array(body)
        for j in 0..<letters.count {
            guard let e = find("-" + String(letters[j])) else { return .unknown(1) }
            let pos = w.start + (bare ? j : j + 1)
            let typed = "-" + String(letters[j])
            if e.takesSeparateValue {
                let rest = String(letters[(j + 1)...])
                if !rest.isEmpty {
                    var u = use(e, typed, pos, w.end, rest)
                    u.attached = true
                    uses.append(u)
                } else if let nw = next(), nw.kind == .word {
                    uses.append(use(e, typed, pos, nw.end, nw.value, nw))
                    used = 2
                } else {
                    var u = use(e, typed, pos, pos + 1, nil)
                    u.missingValue = true
                    uses.append(u)
                }
                break
            }
            uses.append(use(e, typed, pos, pos + 1, nil))
        }
        return .uses(uses, used)
    }

    // MARK: What each plain argument is

    private static func revisionText(_ v: String) -> String? {
        if v == "HEAD" { return "the latest commit" }
        if let g = groups("^HEAD~([0-9]+)$", v), let n = g[1] {
            return n == "1" ? "one commit before the latest" : "\(n) commits before the latest"
        }
        if v == "HEAD^" { return "one commit before the latest" }
        return nil
    }

    /// The slot of the tool's table that argument `i` of `st` falls in, if the table names its arguments.
    ///
    /// Slots whose `unless:` flag is on the line are left out. With a `last` slot and two or more
    /// arguments, the final argument takes it; any other takes the slot at its place, the last of
    /// them covering the rest.
    static func argSlot(_ st: Stage, _ i: Int) -> ArgSlot? {
        guard let spec = st.spec, !spec.args.isEmpty else { return nil }
        let present = spec.args.filter { slot in slot.unless.isEmpty || !st.hasAny(slot.unless) }
        let last = present.first(where: \.isLast)
        let rest = present.filter { !$0.isLast }
        if let last, st.positional.count > 1, i == st.positional.count - 1 { return last }
        if rest.isEmpty { return last }
        return rest[min(i, rest.count - 1)]
    }

    private static func positionalRole(_ st: Stage, _ i: Int, _ w: Word) -> String {
        if let slot = argSlot(st, i) { return slot.role }
        // What the table's `arg` lines cannot say. `ls` names the current folder by its value; `git`
        // by its subcommand and the revision written; `scp` calls even a lone argument the
        // destination, where `cp` calls it what to copy, and its labels are kept as they were.
        let c = st.command ?? "", total = st.positional.count, v = w.value
        switch c {
        case "ls": return v == "." ? "The current folder" : "A folder or file to list"
        case "scp": return i == total - 1 ? "Where to copy to" : "What to copy"
        case "git": return gitPositional(st, i, w)
        default:
            if let name = placeholderName(v), !name.isEmpty { return "Yours to fill in: \(name)" }
            return "An argument"
        }
    }

    private static func gitPositional(_ st: Stage, _ i: Int, _ w: Word) -> String {
        let sub = st.subcommand?.names[0]
        let rev = revisionText(w.value)
        switch sub {
        case "clone": return i == 0 ? "The repository address" : "The folder to clone into"
        case "add": return "A file or folder to stage"
        case "checkout", "switch": return "The branch to switch to"
        case "branch": return "The branch name"
        case "reset", "revert", "show": return rev.map { "The commit: \($0)" } ?? "The commit (or file)"
        case "merge", "rebase": return "The branch to bring in"
        case "restore": return "A file to restore"
        case "diff", "log": return rev.map { "The commit: \($0)" } ?? "A commit, branch or file"
        case "tag": return "The tag name"
        case "push", "pull", "fetch": return i == 0 ? "The remote (usually origin)" : "The branch"
        default: return "An argument"
        }
    }

    // MARK: Rows

    private static func buildRows(_ stage: inout Stage, _ context: Context) {
        var rows: [Row] = []
        let si = stage.index
        func add(_ kind: RowKind, _ s: Int, _ e: Int, _ text: String, _ label: String) -> Int {
            rows.append(Row(id: "", stage: si, kind: kind, range: s..<e, text: text, label: label))
            return rows.count - 1
        }
        for w in stage.assigns { _ = add(.assign, w.start, w.end, w.raw, "Sets a variable for this command only") }
        let prefixLabels = [
            "sudo": "Runs the command as the administrator", "time": "Times how long the command takes",
            "nohup": "Keeps the command running after the terminal closes", "nice": "Runs the command at a lower priority",
            "env": "Runs the command with an altered environment", "command": "Skips shell aliases and functions",
            "exec": "Replaces the shell with this command",
        ]
        for w in stage.prefixes { _ = add(.prefix, w.start, w.end, w.raw, prefixLabels[w.value] ?? "Modifies how the command runs") }
        if let cw = stage.commandWord {
            let summary = stage.command.flatMap { context.summary($0) }
            let label: String
            if stage.commandIsPlaceholder { label = "Your command goes here" }
            else if let summary { label = summary }
            else if stage.spec != nil { label = "A tool with a flag table" }
            else { label = "Not on a Command Studio page yet" }
            let i = add(.command, cw.start, cw.end, cw.raw, label)
            rows[i].unknownTool = summary == nil && stage.spec == nil && !stage.commandIsPlaceholder
        }
        if let sub = stage.subcommand, let sw = stage.subWord { _ = add(.sub, sw.start, sw.end, sw.raw, sub.detail) }
        for u in stage.uses {
            let text: String
            if let vw = u.valueWord { text = "\(u.typed) \(vw.raw)" }
            else if u.attached { text = u.typed + (u.value ?? "") }
            else if let v = u.value, !u.shorthand, writtenWithEquals(u) { text = "\(u.typed)=\(v)" }
            else { text = u.typed }
            let i = add(.flag, u.start, u.end, text, u.entry.detail)
            rows[i].value = u.value
            rows[i].missingValue = u.missingValue
            rows[i].shorthand = u.shorthand
        }
        for w in stage.unknown {
            let label = stage.spec != nil ? "Not in \(stage.command ?? "")'s flag table yet" : "\(stage.command ?? "") has no flag table yet"
            _ = add(.unknown, w.start, w.end, w.value, label)
        }
        for (i, w) in stage.positional.enumerated() {
            let r = add(.arg, w.start, w.end, w.raw, positionalRole(stage, i, w))
            rows[r].placeholder = placeholderName(w.value)
        }
        for r in stage.redirects {
            let t = r.word?.value ?? ""
            let text = r.word.map { "\(r.op) \($0.raw)" } ?? r.op
            let named = t.isEmpty ? "a file" : t
            let label: String
            switch r.op {
            case ">": label = "Writes the output to \(named), replacing what is there"
            case ">>": label = "Adds the output to the end of \(named)"
            case "<": label = "Reads input from \(named) instead of the keyboard"
            case "2>": label = "Sends error messages to \(named)"
            case "2>>": label = "Adds error messages to the end of \(named)"
            case "2>&1": label = "Sends error messages along with the normal output"
            case "&>": label = "Writes output and errors to \(named)"
            default: label = "Adds output and errors to \(named)"
            }
            _ = add(.redirect, r.range.lowerBound, r.range.upperBound, text, label)
        }
        rows.sort { ($0.range.lowerBound, $0.range.upperBound) < ($1.range.lowerBound, $1.range.upperBound) }
        for i in rows.indices { rows[i].id = "s\(si)r\(i)" }
        stage.rows = rows
    }

    // MARK: The sentence

    private static func lc(_ s: String) -> String { s.prefix(1).lowercased() + s.dropFirst() }
    private static func uc(_ s: String) -> String { s.prefix(1).uppercased() + s.dropFirst() }
    private static func plural(_ n: String, _ w: String) -> String { "\(n) \(w)\(n == "1" ? "" : "s")" }
    private static func quote(_ v: String) -> String { v.contains(where: { $0 == " " || $0 == "\t" || $0 == "\n" }) ? "\"\(v)\"" : v }

    private static func phrase(_ st: Stage, _ context: Context) -> String {
        guard let cmd = st.command else { return "" }
        if st.commandIsPlaceholder { return "run your command" }
        let files = st.positional.map { $0.value }
        let f0 = files.first
        func has(_ names: String...) -> Bool { st.hasAny(names) }
        func val(_ names: String...) -> String? { st.uses.first { u in names.contains { u.entry.names.contains($0) } }?.value }

        var special: String?
        switch cmd {
        case "ls":
            var s = "list the files " + (f0.map { "in \(quote($0))" } ?? "in this folder")
            if has("-l") { s += " in long format" + (has("-h") ? " with readable sizes" : "") }
            else if has("-1") { s += ", one per line" }
            var extras: [String] = []
            if has("-a") { extras.append("including hidden ones") }
            else if has("-A") { extras.append("including hidden ones (not . and ..)") }
            if has("-t") { extras.append(has("-r") ? "oldest first" : "newest first") }
            else if has("-S") { extras.append(has("-r") ? "smallest first" : "largest first") }
            else if has("-r") { extras.append("in reverse order") }
            if has("-R") { extras.append("and the folders inside") }
            if has("-F") { extras.append("marking folders with /") }
            special = ([s] + extras).joined(separator: ", ")
        case "cat":
            special = (files.isEmpty ? "print what it is given" : "print " + files.map(quote).joined(separator: " and ")) + (has("-n") ? " with line numbers" : "")
        case "head":
            let n = val("-n") ?? "10"
            special = f0.map { "show the first \(plural(n, "line")) of \(quote($0))" } ?? "keep only the first \(plural(n, "line"))"
        case "tail":
            let n = val("-n") ?? "10"
            if matches("^\\+[0-9]+$", n) {
                let from = "from line \(n.dropFirst()) on"
                special = f0.map { "show everything \(from) in \(quote($0))" } ?? "keep everything \(from)"
            } else {
                let body = has("-r") && val("-n") == nil ? "all lines, last first" : "the last \(plural(n, "line"))"
                special = f0.map { "show \(body) of \(quote($0))" } ?? "keep only \(body)"
            }
        case "wc":
            var what: [String] = []
            if has("-l") { what.append("lines") }
            if has("-w") { what.append("words") }
            if has("-c") { what.append("bytes") }
            if has("-m") { what.append("characters") }
            let list = what.isEmpty ? "lines, words and bytes" : what.joined(separator: " and ")
            special = "count the \(list)" + (f0.map { " in \(quote($0))" } ?? "")
        case "sort":
            var s = f0.map { "sort the lines of \(quote($0))" } ?? "sort the lines"
            var extras: [String] = []
            if let k = val("-k") {
                var field = k.replacingOccurrences(of: "[nrfhb]+$", with: "", options: .regularExpression)
                if let comma = field.firstIndex(of: ",") { field = String(field[field.startIndex..<comma]) }
                s += " by field \(field)"
            }
            if has("-n") { s += " as numbers" }
            else if has("-h") { s += " by human-readable size" }
            else if has("-f") { s += ", ignoring case" }
            if has("-n", "-h") { extras.append(has("-r") ? "largest first" : "smallest first") }
            else if has("-r") { extras.append("in reverse order") }
            if has("-u") { extras.append("dropping repeats") }
            special = ([s] + extras).joined(separator: ", ")
        case "uniq":
            if has("-c") { special = "count each run of repeated lines" }
            else if has("-d") { special = "keep only the lines that are repeated" }
            else if has("-u") { special = "keep only the lines that are not repeated" }
            else { special = "collapse neighbouring repeated lines into one" }
        case "cut":
            if let f = val("-f") { special = "keep field \(f)" + (val("-d").map { " (split on \"\($0)\")" } ?? " (split on tabs)") }
            else if let c = val("-c") { special = "keep characters \(c)" }
            else { special = "cut pieces out of each line" }
        case "grep":
            let pattern = val("-e") ?? (!has("-e", "-f") ? f0 : nil)
            let fileList = val("-e") != nil ? files : Array(files.dropFirst())
            let shown = pattern.map { isPlaceholder($0) ? $0 : "“\($0)”" } ?? "the pattern"
            var s: String
            if has("-c") { s = "count the lines that contain \(shown)" }
            else if has("-l") { s = "list the files that contain \(shown)" }
            else if has("-o") { s = "show just the part that matches \(shown)" }
            else { s = "keep the lines that \(has("-v") ? "do not contain" : "contain") \(shown)" }
            if has("-w") { s += " as a whole word" }
            if has("-i") { s += " (ignoring case)" }
            if has("-n") { s += ", with line numbers" }
            if let first = fileList.first { s += " in \(quote(first))" }
            special = s
        case "find":
            let type = val("-type")
            let kind = type == "f" ? "files" : type == "d" ? "folders" : type == "l" ? "links" : "files and folders"
            let nm = val("-name") ?? val("-iname")
            let start = (f0 == nil || f0 == ".") ? "this folder" : quote(f0!)
            var s = "find \(kind)" + (nm.map { " named \($0)" } ?? "") + " under \(start)"
            if let d = val("-maxdepth") { s += ", at most \(plural(d, "level")) deep" }
            if has("-delete") { s += ", and delete them" }
            special = s
        case "echo":
            special = files.isEmpty ? "print an empty line" : "print “\(files.joined(separator: " "))”"
        case "sed":
            let script = val("-e") ?? f0
            if let script, let g = groups("^s(.)(.*?)\\1(.*?)\\1([gI]*)$", script) {
                special = "replace \((g[4] ?? "").contains("g") ? "every" : "the first") “\(g[2] ?? "")” with “\(g[3] ?? "")” on each line"
            } else if let script, has("-n"), let p = groups("^([0-9]+)(?:,([0-9]+))?p$", script) {
                if let to = p[2] { special = "print lines \(p[1] ?? "") to \(to)" } else { special = "print line \(p[1] ?? "")" }
            } else { special = "edit the text as it streams through" }
        case "awk":
            let prog = (f0 != nil && !has("-f")) ? f0! : ""
            if let m = groups("\\{\\s*print\\s+([^}]*)\\}", prog), !matches("\\bEND\\b|\\bBEGIN\\b", prog) {
                let cols = (m[1] ?? "").split(separator: ",", omittingEmptySubsequences: false).map { s -> String in
                    let t = s.trimmingCharacters(in: .whitespaces)
                    if t == "$0" { return "the whole line" }
                    if matches("^\\$[0-9]+$", t) { return "column \(t.dropFirst())" }
                    return t
                }
                let sep = val("-F")
                special = "print \(cols.joined(separator: " and "))" + (sep.map { " (columns split on “\($0)”)" } ?? " (columns split on spaces)")
            } else { special = "run a small program on every line" }
        case "chmod":
            let target = files.dropFirst().map(quote).joined(separator: ", ")
            if let l = chmodLens(st, context) { special = "set \(target.isEmpty ? "the file" : target)'s permissions so \(l.words)" }
            else { special = "change the permissions of \(target.isEmpty ? "the file" : target)" }
        case "rm":
            var s = "delete " + (files.isEmpty ? "files" : files.map(quote).joined(separator: ", "))
            if has("-r", "-R") { s += " and everything inside folders" }
            if has("-f") { s += ", without asking" } else if has("-i") { s += ", asking first" }
            special = s
        case "mkdir":
            special = "make the folder " + (files.isEmpty ? "you name" : files.map(quote).joined(separator: ", ")) + (has("-p") ? " and any missing parents" : "")
        case "cp":
            if files.count > 1 {
                special = "copy \(files.dropLast().map(quote).joined(separator: ", ")) to \(quote(files.last!))" + (has("-R", "-r") ? ", folders included" : "")
            } else { special = "copy files" }
        case "mv":
            special = files.count > 1 ? "move or rename \(files.dropLast().map(quote).joined(separator: ", ")) to \(quote(files.last!))" : "move or rename files"
        case "pbcopy":
            special = "put it on the clipboard"
        case "git":
            let sub = st.subcommand?.names[0]
            if sub == "reset", let l = resetLens(st) {
                let where_ = l.back == 0 ? "the latest commit" : (revisionText(l.target) ?? "“\(l.target)”")
                if !st.positional.isEmpty, !l.target.hasPrefix("HEAD"), l.fileReset { special = "unstage \(quote(l.target))" }
                else if l.mode == .hard { special = "move the branch back to \(where_), throwing away every uncommitted change" }
                else if l.mode == .soft { special = "move the branch back to \(where_), keeping the undone work staged" }
                else { special = "move the branch back to \(where_), keeping the undone work as unstaged changes" }
            } else if sub == "commit" {
                let m = val("-m", "--message=")
                special = "record" + (has("-a") ? " every tracked change" : " what is staged") + (m.map { " as “\($0)”" } ?? "") + (has("--amend") ? ", replacing the last commit" : "")
            }
        default: break
        }
        if let special { return special }
        if let sentence = tableSentence(st) { return sentence }

        var s: String
        if let sub = st.subcommand { s = lc(sub.detail) }
        else if let summary = context.summary(cmd) { s = lc(summary) }
        else { s = "run \(cmd)" }
        let mods = st.uses.map { u -> String in
            lc(u.entry.detail.replacingOccurrences(of: "\\s*\\(.*\\)$", with: "", options: .regularExpression))
        }
        if !mods.isEmpty { s += " (\(mods.prefix(2).joined(separator: "; "))\(mods.count > 2 ? "; …" : ""))" }
        return s
    }

    /// The sentence a tool's own table gives it: what it does, then its arguments, then its flags in
    /// the order they were typed, each as the table says it reads. Nil for a tool whose table does
    /// not say what it does (or, for a tool of subcommands, whose flags say nothing), which keeps the plain description. Used only where `phrase` has no
    /// clause written by hand, since a clause written for one tool can say what a template cannot.
    private static func tableSentence(_ st: Stage) -> String? {
        guard let spec = st.spec else { return nil }
        // A tool built around subcommands has no one thing it does; the subcommand says it. That reads as
        // a sentence only when the flags it takes say how they read in one, so a subcommand none of whose
        // flags do keeps the plain description.
        var verb = spec.verb
        if verb == nil, let sub = st.subcommand,
           (spec.options + (spec.subcommandOptions[sub.names[0]] ?? [])).contains(where: { $0.says != nil }) {
            verb = lc(sub.detail)
        }
        guard let verb else { return nil }
        // Arguments, by slot, in the order the slots come.
        var bySlot: [(slot: ArgSlot, values: [String])] = []
        for (i, w) in st.positional.enumerated() {
            guard let slot = argSlot(st, i) else { continue }
            if let at = bySlot.firstIndex(where: { $0.slot == slot }) { bySlot[at].values.append(shown(w.value, slot.kind)) }
            else { bySlot.append((slot, [shown(w.value, slot.kind)])) }
        }
        var s = verb
        for (slot, values) in bySlot {
            if let says = slot.says { s += " " + says.replacingOccurrences(of: "{v}", with: values.joined(separator: " and ")) }
        }
        // Flags the table gives words for read as part of the sentence. The rest are listed after it, as
        // the plain description always has: a description is an instruction ("use this pattern"), and
        // would read badly as a clause.
        var plain: [String] = []
        for u in st.uses where !u.synthetic && !u.missingValue {
            let entry = u.entry
            if let says = entry.says {
                s += ", " + says.replacingOccurrences(of: "{v}", with: shown(u.value ?? "", entry.valueKind ?? .text))
            } else {
                plain.append(lc(entry.detail.replacingOccurrences(of: "\\s*\\(.*\\)$", with: "", options: .regularExpression)))
            }
        }
        if !plain.isEmpty { s += " (\(plain.prefix(2).joined(separator: "; "))\(plain.count > 2 ? "; …" : ""))" }
        return s
    }

    /// A value as a sentence shows it: text, a pattern or an expression in quotes, a number or a path as it is,
    /// a choice by what it means. A value still to be filled in is shown as written.
    private static func shown(_ value: String, _ kind: ValueKind) -> String {
        if isPlaceholder(value) { return value }
        switch kind {
        case .text, .glob, .regex: return "“\(value)”"
        case .number, .signedNumber: return value
        case .file, .folder: return quote(value)
        case .choice(let choices): return choices.first { $0.value == value }?.label ?? value
        }
    }

    private static func linkWords(_ op: String) -> String {
        switch op {
        case "|": return ", then "
        case "&&": return ", and if that worked, "
        case "||": return ", and if that failed, "
        case ";": return ". Next, "
        case "&": return " in the background, then "
        default: return ", then "
        }
    }

    private static func sentence(_ parsed: Parsed, _ context: Context) -> String {
        if parsed.stages.isEmpty { return "" }
        var parts: [String] = []
        for (i, st) in parsed.stages.enumerated() {
            var p = phrase(st, context)
            if p.isEmpty { continue }
            for r in st.redirects {
                let t = r.word.map { quote($0.value) } ?? "a file"
                switch r.op {
                case ">": p += ", and save the result to \(t) (replacing what is there)"
                case ">>": p += ", and add the result to the end of \(t)"
                case "<": p += ", reading from \(t)"
                case "2>&1": p += ", with error messages mixed into the output"
                case "2>": p += ", sending errors to \(t)"
                case "&>": p += ", writing output and errors to \(t)"
                default: break
                }
            }
            if i > 0 {
                let op = i - 1 < parsed.links.count ? parsed.links[i - 1].op : "|"
                parts.append(linkWords(op) + p)
            } else { parts.append(p) }
        }
        if let d = parsed.dangling { parts.append(", then … (waiting for the next command after \(d.op))") }
        var s = parts.joined()
        if s.trimmingCharacters(in: .whitespaces).isEmpty { return "" }
        s = s.replacingOccurrences(of: ". Next, ,", with: ". Next,")
        s = s.replacingOccurrences(of: ". Next, ", with: ". Then ")
        return uc(s) + "."
    }

    // MARK: Known patterns and notes

    private static func pattern(_ parsed: Parsed) -> String? {
        guard parsed.links.allSatisfy({ $0.op == "|" }) else { return nil }
        let st = parsed.stages
        if st.count >= 3 {
            for i in 0...(st.count - 3) {
                let a = st[i], b = st[i + 1], c = st[i + 2]
                if a.command == "sort", b.command == "uniq", b.has("-c"), c.command == "sort", c.has("-n"), c.has("-r") {
                    return "Known pattern: count how many times each line appears, most frequent first."
                }
            }
        }
        if st.count >= 2 {
            for i in 0...(st.count - 2) where st[i].command == "sort" && st[i + 1].command == "uniq" && !st[i + 1].has("-c", "-d", "-u") {
                return "Known pattern: list each different line once."
            }
        }
        return nil
    }

    /// The stage has a word with a command substitution in it (`$(…)` or backticks, not inside single
    /// quotes). What it runs is not read, so nothing said about the stage covers it.
    static func runsInnerCommand(_ st: Stage) -> Bool {
        st.words.contains { w in
            guard w.kind == .word, !(w.raw.hasPrefix("'") && w.raw.hasSuffix("'") && w.raw.count > 1) else { return false }
            return w.raw.contains("$(") || w.raw.contains("`")
        }
    }

    private static func notes(_ parsed: Parsed) -> [Note] {
        var notes: [Note] = []
        func push(_ level: NoteLevel, _ text: String, _ stage: Int? = nil, risk: Risk = .normal) {
            if !notes.contains(where: { $0.text == text }) { notes.append(Note(level: level, text: text, stage: stage, risk: risk)) }
        }
        let stages = parsed.stages, links = parsed.links
        if let u = parsed.unterminated {
            push(.info, "A \(u == "single" ? "single" : "double") quote is still open, so the shell would wait for the rest instead of running this.")
        }
        if let d = parsed.dangling { push(.info, "Ends with \(d.op), so the shell would wait for the next command.") }
        if parsed.text.hasSuffix("\\") { push(.info, "Ends with a backslash, so the shell would wait for the next line.") }
        for (i, st) in stages.enumerated() {
            guard let c = st.command else { continue }
            let targets = st.positional.map { $0.value }
            let rec = st.has("-r", "-R")
            let sub = st.subcommand?.names[0]
            if c == "rm" && rec && st.has("-f") { push(.danger, "rm -rf deletes without asking and cannot be undone. There is no Trash.", i, risk: .destructive) }
            else if c == "rm" && rec { push(.warn, "rm -r deletes folders and everything in them. There is no Trash.", i, risk: .destructive) }
            else if c == "rm" && st.has("-f") { push(.warn, "rm -f deletes without asking, and says nothing if the file is missing.", i, risk: .destructive) }
            else if c == "rm" { push(.info, "rm deletes for good. There is no Trash.", i, risk: .destructive) }
            if c == "rm", let wide = broadTarget(st, currentFolder: true) { push(.danger, wide, i, risk: .destructive) }
            // Syntax this reads as one opaque word. What runs inside it is not looked at, so the line
            // is not assessed past it: a risk of "normal" here would mean "not found", never "safe".
            if runsInnerCommand(st) {
                push(.info, "A command substitution ($(…) or backticks) runs another command first. That command is not checked here.", i)
            }
            if ["eval", "sh", "bash", "zsh"].contains(c), c == "eval" || st.words.contains(where: { $0.kind == .word && $0.value == "-c" }) {
                push(.warn, "\(c) runs the text it is given as a command. That text is not checked here.", i, risk: .careful)
            }
            if st.prefixes.contains(where: { $0.value == "sudo" }) { push(.warn, "sudo runs this as the administrator, so a mistake can reach system files.", i, risk: .careful) }
            // 0777, a+rwx and ugo=rwx open a file as wide as 777 does.
            if c == "chmod", let mode = targets.first, opensToEveryone(mode) {
                let same = mode == "777" ? "" : " (the same as 777)"
                if st.has("-R") { push(.danger, "chmod -R \(mode) lets everyone change everything below this folder\(same).", i, risk: .careful) }
                else { push(.warn, "\(mode) lets every user on the Mac read, change and run the file\(same).", i, risk: .careful) }
            }
            for found in systemRisks(st, sub: sub) { push(found.level, found.text, i, risk: found.risk) }
            // A shell with nothing to read but the pipe runs whatever arrives on it. What a download
            // sends it is reported on the downloading step.
            if ["sh", "bash", "zsh", "dash", "ksh", "fish"].contains(c), i > 0, i - 1 < links.count, ["|", "|&"].contains(links[i - 1].op),
               st.positional.isEmpty || st.words.contains(where: { $0.value == "-s" }),!st.words.contains(where: { $0.value == "-c" }),
               !["curl", "wget", "fetch"].contains(stages[i - 1].command ?? "") {
                push(.warn, "\(c) runs whatever is piped into it as commands. They are not checked here.", i, risk: .careful)
            }
            // What a flag risks by itself comes from the table. What the whole line
            // risks also depends on what it is aimed at and what else is on it.
            for u in st.uses where !u.synthetic && u.entry.risk > .normal {
                push(u.entry.risk == .destructive ? .danger : .warn,
                     "\(u.typed): \(lc(u.entry.detail)). Marked \(u.entry.risk.word), so look at what it would touch before you run it.",
                     i, risk: u.entry.risk)
            }
            if st.uses.contains(where: { !$0.synthetic && $0.entry.risk > .normal }), let wide = broadTarget(st) {
                push(.danger, wide, i, risk: .destructive)
            }
            if c == "find", let del = st.uses.first(where: { !$0.synthetic && $0.entry.names.contains("-delete") }) {
                // -maxdepth and -mindepth limit how far find goes, -print0 only prints:
                // none of them chooses what is deleted.
                let notTests: Set<String> = ["-maxdepth", "-mindepth", "-print0"]
                let others = st.uses.filter { !$0.synthetic && $0.start != del.start && !notTests.contains($0.entry.names[0]) }
                if others.isEmpty {
                    push(.danger, "Nothing narrows this: with no test such as -name or -type, -delete removes everything find reaches.", i, risk: .destructive)
                } else if let late = others.first(where: { $0.start > del.start }) {
                    push(.danger, "find checks its tests from left to right, so \(late.typed) comes after -delete, when what it would have kept is already gone. Put -delete last.", i, risk: .destructive)
                }
            }
            if c == "git" && sub == "reset" && st.has("--hard") { push(.danger, "git reset --hard throws away uncommitted work. It cannot be brought back.", i, risk: .destructive) }
            if c == "git" && sub == "push" {
                // A + before a refspec (git push origin +main) forces that branch as --force does.
                let force = st.has("-f", "--force") || targets.contains { $0.hasPrefix("+") && $0.count > 1 }
                let lease = st.has("--force-with-lease")
                if st.has("-n", "--dry-run") {
                    if force || lease { push(.info, "--dry-run only shows what would be pushed. Nothing on the remote changes.", i) }
                } else if force {
                    // With both, the plain force is assumed: what wins is not something to guess low on.
                    push(.danger, "A forced push overwrites the remote branch, and commits only the remote had are lost. --force-with-lease is safer.", i, risk: .destructive)
                } else if lease {
                    push(.warn, "--force-with-lease overwrites the remote branch, but only if it is still where you last fetched it.", i, risk: .careful)
                }
            }
            if c == "git" && sub == "clean" {
                if st.has("-n", "--dry-run") { push(.info, "git clean -n only lists what it would delete.", i) }
                else if st.has("-f", "--force") { push(.warn, "git clean deletes untracked files for good.", i, risk: .destructive) }
                else if st.has("-i", "--interactive") { push(.warn, "git clean -i asks what to delete, then deletes it for good.", i, risk: .careful) }
                else { push(.info, "Without -f, git clean refuses to delete anything, unless clean.requireForce is set to false.", i, risk: .careful) }
            }
            if c == "sed" && st.has("-i") {
                if let suffix = st.value("-i") {
                    if suffix.isEmpty { push(.info, "sed -i '' edits the file in place, with no backup.", i, risk: .careful) }
                    else { push(.info, "sed -i edits the file in place and keeps a backup with that suffix.", i, risk: .careful) }
                } else {
                    push(.warn, "On macOS, sed -i needs a suffix argument. Use  sed -i '' …  to edit in place without a backup.", i, risk: .careful)
                }
            }
            if c == "ls" && st.words.contains(where: { $0.value == "--color" || $0.value.hasPrefix("--color=") }) { push(.warn, "macOS ls has no --color. Use -G, or set CLICOLOR=1.", i) }
            if c == "grep" && st.words.contains(where: { matches("^-[A-Za-z]*P[A-Za-z]*$", $0.value) }) { push(.warn, "macOS grep has no -P (Perl patterns). Use -E, or install GNU grep.", i) }
            if c == "du" && st.words.contains(where: { $0.value.hasPrefix("--max-depth") }) { push(.warn, "macOS du spells this -d <depth>.", i) }
            if c == "xargs" && st.has("-r") { push(.info, "macOS xargs already skips running on empty input, so -r is not needed.", i) }
            if c == "head", let n = st.value("-n"), matches("^-[0-9]+$", n) { push(.warn, "macOS head cannot take a negative count.", i) }
            if c == "head", st.uses.contains(where: { $0.shorthand }), let n = st.value("-n") { push(.info, "-\(n) is the older way to write -n \(n). It still works.", i) }
            if c == "uniq" && (i == 0 || stages[i - 1].command != "sort") { push(.info, "uniq only joins repeats that are next to each other. Sort first to catch them all.", i) }
            if c == "grep" && i > 0 && stages[i - 1].command == "ps" { push(.info, "ps lists the grep process too, so the search can match itself.", i) }
            if c == "head" && i > 0 && stages[i - 1].command == "ls" && stages[i - 1].has("-l") && i - 1 < links.count && links[i - 1].op == "|" {
                if let hn = st.value("-n").flatMap({ Int($0) }), hn > 0 {
                    push(.info, "ls -l prints a “total” line first, so head -\(hn) shows that line" + (hn > 1 ? " plus only \(plural(String(hn - 1), "file"))" : " and no files") + ".", i)
                } else {
                    push(.info, "ls -l prints a “total” line first, which counts as one of the lines head keeps.", i)
                }
            }
            // >, 2> and &> all replace a file. Thrown away in /dev/null, the output overwrites nothing.
            for r in st.redirects {
                guard let append = ["&>": "&>>", "2>": "2>>", ">": ">>"][r.op], let w = r.word,
                      !["/dev/null", "/dev/stdout", "/dev/stderr", "/dev/tty"].contains(w.value) else { continue }
                push(.warn, "\(r.op) replaces \(w.value) if it already exists. \(append) would add to it instead.", i, risk: .careful)
            }
            if ["curl", "wget", "fetch"].contains(c), i < links.count, links[i].op == "|", i + 1 < stages.count, let next = stages[i + 1].command,
               ["sh", "bash", "zsh", "dash", "ksh", "fish"].contains(next) {
                push(.danger, "This runs whatever the address returns as a script. Read it first.", i, risk: .destructive)
            }
            if st.commandIsPlaceholder { push(.info, "The command in {{command}} is yours to fill in.", i) }
        }
        return notes
    }

    /// What a stage's plain arguments reach that is wider than they look: the whole disk or home
    /// folder, or everything in the current folder. Read from each word as typed, so a name the
    /// shell will not expand is just a name: `'$HOME'` and `'~'` are files called that, while
    /// `"$HOME"`, `~/` and an unquoted `*` are what they stand for.
    ///
    /// The current folder counts only for what deletes its arguments (`rm *`): for `find . -delete`
    /// the `.` is where the search starts, and macOS `rm` refuses `.` itself.
    private static func broadTarget(_ st: Stage, currentFolder: Bool = false) -> String? {
        let home = "(\\$HOME|\\$\\{HOME\\}|\"\\$HOME\"|\"\\$\\{HOME\\}\"|\"\\$HOME/\"|~)"
        for w in st.positional {
            let r = w.raw
            if w.value == "/" || r == "/*" || matches("^\(home)(/|/\\*)?$", r) {
                return "That target is your whole disk or home folder."
            }
        }
        for w in st.positional where currentFolder && ["*", "./*"].contains(w.raw) {
            return "That target is everything in the current folder."
        }
        return nil
    }

    /// Whether a `chmod` mode leaves a file readable, writable and runnable by every user, starting
    /// from nothing: `777`, `0777`, `a+rwx`, `ugo=rwx`.
    static func opensToEveryone(_ mode: String) -> Bool {
        applyMode(Array(repeating: false, count: 9), mode, isDirectory: false) == Array(repeating: true, count: 9)
    }

    /// Dangers that come from a command and its words together, beyond what its flags are marked with.
    private static func systemRisks(_ st: Stage, sub: String?) -> [(level: NoteLevel, text: String, risk: Risk)] {
        guard let c = st.command, let cw = st.commandWord else { return [] }
        let rest = st.words.filter { $0.start > cw.start }.map(\.value)
        let plain = rest.filter { !$0.hasPrefix("-") }
        var out: [(level: NoteLevel, text: String, risk: Risk)] = []
        if ["chmod", "chown", "chgrp"].contains(c), rest.contains(where: { $0 == "--recursive" || matches("^-[A-Za-z]*R[A-Za-z]*$", $0) }) {
            out.append((.warn, "\(c) -R changes everything in the folder tree below what is named.", .careful))
        }
        if c == "dd", let target = rest.first(where: { $0.hasPrefix("of=") })?.dropFirst(3), !["/dev/null", "/dev/stdout", "/dev/stderr"].contains(String(target)) {
            out.append((.danger, "dd writes raw data straight over \(target). What was there cannot be brought back.", .destructive))
        }
        if c == "mkfs" || c.hasPrefix("mkfs.") || c == "newfs" || c.hasPrefix("newfs_") {
            out.append((.danger, "\(c) makes a new, empty file system, erasing the disk or volume.", .destructive))
        }
        if c == "diskutil", let verb = plain.first?.lowercased() {
            let erasing = ["erasedisk", "erasevolume", "reformat", "partitiondisk", "zerodisk", "randomdisk", "secureerase", "eraseoptical"]
            let removing = ["deletecontainer", "deletevolume", "deletevolumegroup", "erasevolume", "deletesnapshot"]
            if erasing.contains(verb) || (["apfs", "ap"].contains(verb) && plain.count > 1 && removing.contains(plain[1].lowercased())) {
                out.append((.danger, "This diskutil command erases or removes a disk, volume or snapshot.", .destructive))
            }
        }
        if ["shutdown", "reboot", "halt"].contains(c) {
            out.append((.warn, "\(c) shuts down or restarts the Mac, and unsaved work in open programs can be lost.", .careful))
        }
        if c == "git", sub == "checkout" {
            let afterDashes = rest.firstIndex(of: "--").map { $0 + 1 < rest.count } ?? false
            if st.has("-f", "--force") || plain.contains(".") || afterDashes {
                out.append((.danger, "This git checkout throws away uncommitted changes. They cannot be brought back.", .destructive))
            }
        }
        if c == "git", sub == "restore", !st.positional.isEmpty, !st.has("-S", "--staged") || st.has("-W", "--worktree") {
            out.append((.danger, "git restore throws away uncommitted changes to those files. They cannot be brought back.", .destructive))
        }
        if c == "git", sub == "branch", st.has("-D") || (st.has("-d", "--delete") && rest.contains(where: { $0 == "-f" || $0 == "--force" })) {
            out.append((.warn, "This deletes a branch even if it was never merged. Its commits become hard to find.", .careful))
        }
        return out
    }

    // MARK: Issues and risk

    /// The command checked. This is the list the builder shows, kept here, with
    /// no SwiftUI in reach, so what it says and when it stays quiet is checked off
    /// a Mac.
    private static func issues(_ parsed: Parsed, notes: [Note]) -> [Issue] {
        let t = parsed.text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !t.isEmpty else { return [] }
        var out: [Issue] = []
        var seen = Set<String>()
        func add(_ level: NoteLevel, _ s: String, range: Range<Int>? = nil,
                 replacement: String? = nil, compatibility: Bool = false) {
            if seen.insert(s).inserted {
                out.append(Issue(level: level, text: s, isCompatibility: compatibility,
                                 sourceRange: range, replacement: replacement))
            }
        }
        if let quote = danglingQuote(in: parsed.text) {
            add(.danger, "A quote is opened and never closed.", range: quote.offset..<parsed.text.utf16.count)
        }
        if let link = parsed.dangling, ["&&", "||", "|"].contains(link.op) {
            add(.danger, "The line ends with \(link.op), and nothing follows it.", range: link.range, replacement: "")
        }
        for st in parsed.stages {
            for row in st.rows {
                if row.missingValue { add(.danger, "\(row.text) needs a value.", range: row.range) }
                if row.kind == .unknown && row.text.hasPrefix("-") {
                    add(.warn, "\(row.text) is not a flag \(st.command ?? "this program") lists.", range: row.range)
                }
                if row.unknownTool { add(.info, "\(row.text) is not in Command Studio, so its flags cannot be checked.", range: row.range) }
            }
            for u in st.uses where !u.synthetic && !u.missingValue {
                if let problem = valueProblem(u, in: st, text: parsed.text) {
                    let range = u.valueWord.map { $0.start..<$0.end } ?? (u.start..<u.end)
                    add(problem.level, problem.text, range: range)
                }
            }
            for found in compatibility(st) { add(found.level, found.text, range: found.range, compatibility: true) }
            // A plain argument is held to the kind its slot names, as a flag's value is.
            // Slot kinds are only ever written in the table, so a mismatch is an error.
            for (i, w) in st.positional.enumerated() {
                guard let slot = argSlot(st, i), !isPlaceholder(w.value),
                      !w.value.contains("$"), !w.value.contains("`"),
                      let wrong = mismatch(w.value, slot.kind, named: "“\(slot.role)”") else { continue }
                add(.danger, wrong, range: w.start..<w.end)
            }
            // A plain argument the table says is a pattern is read by the program, not the shell.
            for (i, w) in st.positional.enumerated() {
                guard let slot = argSlot(st, i), slot.kind == .regex || slot.kind == .glob,
                      !w.quoted, !w.raw.contains("\\"), !isPlaceholder(w.value), !w.value.contains("$"), !w.value.contains("`"),
                      w.value.contains(where: { "*?[".contains($0) }) else { continue }
                add(.warn, unexpandedPattern(w.value, command: st.command), range: w.start..<w.end,
                    replacement: shellQuote(w.value))
            }
        }
        // Include placeholders embedded in a token as well as standalone ones.
        for p in placeholders(in: parsed.text) { add(.warn, "Fill in {{\(p.name)}} before running.", range: p.range) }
        for n in notes where n.level != .info {
            add(n.level, n.text, range: parsed.stages.first { $0.index == n.stage }?.range)
        }
        return out
    }

    /// Flags that do not go together, and flags that need another, as the table says. Each pair is
    /// said once, in the order the two were typed.
    private static func compatibility(_ st: Stage) -> [(level: NoteLevel, text: String, range: Range<Int>)] {
        let uses = st.uses.filter { !$0.synthetic || $0.shorthand }
        var out: [(level: NoteLevel, text: String, range: Range<Int>)] = []
        for (i, a) in uses.enumerated() {
            for b in uses.dropFirst(i + 1) where a.entry.names != b.entry.names && a.entry.excludes(b.entry) {
                let range = min(a.start, b.start)..<max(a.end, b.end)
                let refused = a.entry.conflicts.contains { b.entry.names.contains($0) }
                    || b.entry.conflicts.contains { a.entry.names.contains($0) }
                if refused {
                    out.append((.danger, "\(st.command ?? "This program") does not take \(a.typed) and \(b.typed) together.", range))
                } else {
                    out.append((.warn, "\(a.typed) and \(b.typed) do not combine: only one of them takes effect.", range))
                }
            }
            if !a.entry.requires.isEmpty, !st.hasAny(a.entry.requires) {
                out.append((.danger, "\(a.typed) needs \(either(a.entry.requires)) as well.", a.start..<a.end))
            }
        }
        return out
    }

    private static func either(_ names: [String]) -> String {
        names.count < 2 ? names.joined() : names.dropLast().joined(separator: ", ") + " or " + names.last!
    }

    /// What is wrong with a flag's value for the kind of value the flag takes, if anything.
    ///
    /// A value the command cannot be checked on is left alone: one still to be
    /// filled in (`{{name}}`), or one the shell works out (`$x`, `$(…)`, a
    /// backtick). A kind the table wrote down is trusted more than one guessed
    /// from a placeholder's name, so a mismatch with the first is an error and
    /// with the second only a warning.
    static func valueProblem(_ u: Use, in st: Stage, text: String) -> (level: NoteLevel, text: String)? {
        guard let value = u.value, let kind = u.entry.valueKind, !isPlaceholder(value),
              !value.contains("$"), !value.contains("`") else { return nil }
        let level: NoteLevel = u.entry.kind == nil ? .warn : .danger
        if let wrong = mismatch(value, kind, named: u.typed) { return (level, wrong) }
        switch kind {
        case .glob, .regex:
            // Written bare, the shell reads * ? and [ itself and may replace them with
            // file names before the program sees the pattern.
            guard value.contains(where: { "*?[".contains($0) }), isBare(u, text: text) else { return nil }
            return (.warn, unexpandedPattern(value, command: st.command))
        default:
            return nil
        }
    }

    /// What is wrong with `value` for a number or choice `kind`, said of `name`
    /// (a flag as typed, or an argument's role). Nil when it fits, and for any
    /// other kind: text, paths and patterns take anything.
    static func mismatch(_ value: String, _ kind: ValueKind, named name: String) -> String? {
        switch kind {
        case .number where !matches("^[0-9]+$", value):
            return "\(name) takes a whole number, not “\(value)”."
        case .signedNumber where !matches("^[+-]?[0-9]+$", value):
            return "\(name) takes a whole number (it may start with + or -), not “\(value)”."
        case .choice(let choices) where !choices.contains(where: { $0.value == value }):
            return "\(name) takes one of \(choices.map(\.value).joined(separator: ", ")), not “\(value)”."
        default:
            return nil
        }
    }

    private static func unexpandedPattern(_ value: String, command: String?) -> String {
        "The shell may turn \(value) into file names before \(command ?? "the program") sees it. Quote it: \(shellQuote(value))."
    }

    /// Whether this flag's value is joined to it by `=`.
    private static func writtenWithEquals(_ u: Use) -> Bool {
        u.typed.hasPrefix("--") || u.entry.names.contains(u.typed + "=")
    }

    /// Whether the value was typed with no quote or backslash around it, from the text as typed.
    private static func isBare(_ u: Use, text: String) -> Bool {
        if let w = u.valueWord { return !w.quoted && !w.raw.contains("\\") }
        guard !u.attached, writtenWithEquals(u) else { return false }
        let ns = text as NSString
        guard u.start >= 0, u.end <= ns.length, u.start < u.end else { return false }
        let raw = ns.substring(with: NSRange(location: u.start, length: u.end - u.start))
        guard let eq = raw.firstIndex(of: "=") else { return false }
        let after = raw[raw.index(after: eq)...]
        return !after.contains { $0 == "'" || $0 == "\"" || $0 == "\\" }
    }

    /// The quote still open at the end of `s`, if one is: `'` or `"`.
    private static func openQuote(in s: String) -> Character? { danglingQuote(in: s)?.character }

    private static func danglingQuote(in s: String) -> (character: Character, offset: Int)? {
        var open: (character: Character, offset: Int)?
        var escaped = false
        var offset = 0
        for c in s {
            defer { offset += c.utf16.count }
            if escaped { escaped = false; continue }
            if c == "\\" && open?.character != "'" { escaped = true; continue }
            if let q = open { if c == q.character { open = nil } } else if c == "\"" || c == "'" { open = (c, offset) }
        }
        return open
    }

    /// What the line as a whole is known to risk: the most serious of its notes,
    /// with the notes that say why. Reads the text; never runs, blocks or allows it.
    private static func assessment(_ parsed: Parsed, notes: [Note]) -> RiskAssessment {
        let reasons = notes.enumerated()
            .filter { $0.element.risk > .normal }
            .sorted { $0.element.risk != $1.element.risk ? $0.element.risk > $1.element.risk : $0.offset < $1.offset }
            .map(\.element)
        var unassessed: [String] = []
        for st in parsed.stages {
            if let c = st.command, st.spec == nil, !st.commandIsPlaceholder, !unassessed.contains(c) { unassessed.append(c) }
        }
        return RiskAssessment(level: reasons.first?.risk ?? .normal, reasons: reasons, unassessed: unassessed)
    }

    /// A bounded composer call can use the shared parser without building the full explanation.
    static func reviewEffects(_ text: String) -> EffectReview {
        let parsed = parse(text, context: Context())
        return reviewEffects(parsed, notes: notes(parsed))
    }

    private static func isDryRun(_ stage: Stage) -> Bool {
        let command = stage.command
        let subcommand = stage.subcommand?.names.first
        guard command == "rsync" || command == "git" && ["push", "clean"].contains(subcommand ?? "") else {
            return false
        }
        return stage.has("-n", "--dry-run")
    }

    static func isGitDryRun(_ arguments: [String]) -> Bool {
        guard arguments.contains(where: { $0.hasPrefix("-") && $0.contains("n") }) else { return false }
        let source = "git " + arguments.map(shellQuote).joined(separator: " ")
        return parse(source, context: Context()).stages.first.map(isDryRun) == true
    }

    private static func reviewEffects(_ parsed: Parsed, notes: [Note]) -> EffectReview {
        let readCommands: Set<String> = ["ls", "cat", "head", "tail", "wc", "grep", "stat", "du", "df", "pwd", "cut"]
        let informationCommands: Set<String> = ["echo", "true", "false", "uname", "whoami", "id"]
        let modifyingCommands: Set<String> = ["cp", "mv", "mkdir", "touch", "chmod", "chown", "chgrp", "tee", "rmdir", "rm"]
        let communicatingCommands: Set<String> = ["curl", "wget", "fetch", "ssh", "scp", "sftp", "ping", "dig", "host", "nslookup"]
        var findings: [EffectFinding] = []
        var reads: [EffectFinding] = []
        var covered = 0
        let syntax = AutoPairing.scan(parsed.text)
        var incomplete = parsed.unterminated != nil || parsed.dangling != nil
            || syntax.endsWithBackslash || !syntax.open.isEmpty || syntax.state == .backtick
            || parsed.text.contains(where: \.isNewline)
        let stages = parsed.stages.filter { !$0.words.isEmpty || !$0.redirects.isEmpty }
        for stage in stages {
            func add(_ effect: Effect, _ reason: String, _ range: Range<Int>) {
                let finding = EffectFinding(effect: effect, reason: reason, range: range)
                if !findings.contains(finding) { findings.append(finding) }
            }

            var writes = false
            for redirect in stage.redirects {
                if redirect.missing { incomplete = true }
                guard let target = redirect.word, redirect.op.contains(">"),
                      !["/dev/null", "/dev/stdout", "/dev/stderr", "/dev/tty"].contains(target.value) else { continue }
                writes = true
                add(.modification, "This redirection writes output.", redirect.range)
            }
            guard let word = stage.commandWord, !stage.commandIsPlaceholder else {
                incomplete = true
                continue
            }
            let command = (word.value as NSString).lastPathComponent
            let commandRange = word.start..<word.end
            for prefix in stage.prefixes where ["sudo", "doas"].contains(prefix.value) {
                add(.elevated, "This wrapper requests elevated privileges.", prefix.start..<prefix.end)
            }
            if command == "sudo" || command == "doas" {
                add(.elevated, "This command can request elevated privileges.", commandRange)
            }

            let subcommand = stage.subcommand?.names.first
            let dryRun = isDryRun(stage)
            let reasons = notes.filter { $0.stage == stage.index && $0.risk == .destructive }
            let removes = ["rm", "rmdir"].contains(command) && !stage.positional.isEmpty
                || command == "find" && stage.has("-delete")
                || command == "git" && subcommand == "branch" && stage.has("-D", "-d", "--delete")
            if !dryRun && (removes || !reasons.isEmpty) {
                add(.destructive, reasons.first?.text ?? "This command can permanently remove its targets.", commandRange)
            }

            let gitWrites = command == "git" && ["add", "commit", "reset", "restore", "checkout", "switch", "merge", "rebase", "clean", "pull", "fetch", "clone", "push"].contains(subcommand ?? "")
            let findWrites = command == "find" && (stage.has("-delete", "-fprint", "-fprint0", "-fprintf"))
            let curlWrites = command == "curl" && stage.has("-o", "--output", "-O", "--remote-name")
            let downloadWrites = command == "wget" || command == "fetch"
            if !dryRun && (modifyingCommands.contains(command) || gitWrites || findWrites || curlWrites || downloadWrites
                           || command == "rsync" || command == "sed" && stage.has("-i")
                           || command == "sort" && stage.has("-o", "--output")
                           || command == "dd" && stage.positional.contains(where: { $0.value.hasPrefix("of=") })
                           || !reasons.isEmpty && ["dd", "diskutil", "mkfs", "newfs"].contains(command)) {
                add(.modification, "This command can modify files, devices or repository state.", commandRange)
                writes = true
            }

            let remoteGit = command == "git" && ["push", "pull", "fetch", "clone", "ls-remote"].contains(subcommand ?? "")
            let remoteCopy = command == "rsync" && stage.positional.contains { $0.value.contains(":") }
            let curlMayUseNetwork = command != "curl" || stage.positional.contains {
                !$0.value.lowercased().hasPrefix("file://")
            } || stage.has("--config", "-K", "--url")
            if communicatingCommands.contains(command) && curlMayUseNetwork || remoteGit || remoteCopy {
                add(.network, "This invocation can communicate with another endpoint.", commandRange)
            }

            let dynamicWords = stage.words + stage.redirects.compactMap(\.word)
            let hasDynamicShellSyntax = dynamicWords.contains { word in
                let literal = word.raw.hasPrefix("'") && word.raw.hasSuffix("'") && word.raw.count > 1
                return !literal && ["$(", "${", "`"].contains { word.raw.contains($0) }
            } || stage.redirects.contains { redirect in
                redirect.word?.raw.hasPrefix("(") == true
            }
            let opaqueOperation = ["ssh", "sed"].contains(command)
                || command == "curl" && stage.has("--config", "-K")
            let incompleteStage = hasDynamicShellSyntax || opaqueOperation || !stage.unknown.isEmpty
                || stage.prefixes.contains { $0.value == "env" || $0.value == "exec" }
                || stage.rows.contains { $0.missingValue || $0.placeholder != nil }
                || stage.words.contains { !$0.quoted && ["(", ")", "{", "}"].contains($0.value) }
                || stage.redirects.contains { $0.missing }
            let commandIsKnown = stage.spec != nil || informationCommands.contains(command)
            let localRead = readCommands.contains(command) && commandIsKnown && !writes
            let localInfo = informationCommands.contains(command) && !writes
            if dryRun {
                add(.informational, "Dry run previews the operation.", stage.range)
            } else if localInfo {
                add(.informational, "This command displays information or returns a status.", commandRange)
            }
            if localRead && !incompleteStage {
                reads.append(EffectFinding(effect: .readOnly, reason: "This stage reads or lists information.", range: commandRange))
            }
            if !incompleteStage && (localRead || localInfo || dryRun || writes && commandIsKnown || remoteGit
                                    || communicatingCommands.contains(command) && commandIsKnown) {
                covered += 1
            }
            if incompleteStage { incomplete = true }
        }
        let fullyChecked = !incomplete && !stages.isEmpty && covered == stages.count
        let mutatingEffects: Set<Effect> = [.modification, .network, .destructive]
        if fullyChecked && !reads.isEmpty && !findings.contains(where: { mutatingEffects.contains($0.effect) })
            && reads.count == stages.count {
            findings.append(contentsOf: reads)
        }
        if fullyChecked { return EffectReview(coverage: .checked, findings: findings) }
        if stages.isEmpty { return EffectReview(coverage: .unavailable, coverageReason: "Enter a shell command to review its effects.") }
        return EffectReview(coverage: covered == 0 && findings.isEmpty ? .unavailable : .partial,
                            findings: findings, coverageReason: "Some syntax, options or command effects could not be checked.")
    }

    // MARK: Quoting

    /// `value` as one shell word: as it is when nothing in it means anything to
    /// the shell, otherwise in single quotes. The value is what the program is to
    /// receive; this is how to write it. `{{name}}` is left as it is, since it is
    /// still to be filled in.
    ///
    /// It does not stop a value that starts with `-` from being read as a flag as
    /// well. That takes a `--` before it, which is the command's business.
    static func shellQuote(_ value: String) -> String {
        if value.isEmpty { return "''" }
        if isPlaceholder(value) { return value }
        let plain = value.enumerated().allSatisfy { i, c in
            if c.isLetter || c.isNumber || "-_./:@%+,".contains(c) { return true }
            if c == "=" { return i > 0 }   // a word that starts with = is expanded by zsh
            if c == "~" { return i == 0 }  // ~ is the home folder only at the start
            return false
        }
        if plain { return value }
        return "'" + value.replacingOccurrences(of: "'", with: "'\\''") + "'"
    }

    // MARK: Lenses

    /// Applies a `chmod` mode (octal or symbolic) to nine permission bits, or nil when it is not one.
    static func applyMode(_ current: [Bool], _ mode: String, isDirectory: Bool) -> [Bool]? {
        var bits = current
        if matches("^[0-7]{3,4}$", mode) {
            let digits = mode.suffix(3).compactMap { Int(String($0)) }
            bits = []
            for n in digits { bits += [n & 4 != 0, n & 2 != 0, n & 1 != 0] }
            return bits
        }
        for clause in mode.split(separator: ",", omittingEmptySubsequences: false).map(String.init) {
            guard let m = groups("^([ugoa]*)((?:[-+=][rwxXst]*)+)$", clause) else { return nil }
            let who = (m[1] ?? "").isEmpty ? "a" : (m[1] ?? "")
            var targets: [Int] = []
            if who.contains("a") || who.contains("u") { targets.append(0) }
            if who.contains("a") || who.contains("g") { targets.append(1) }
            if who.contains("a") || who.contains("o") { targets.append(2) }
            let spec = m[2] ?? ""
            var ops: [String] = []
            var curOp = ""
            for ch in spec {
                if "-+=".contains(ch) { if !curOp.isEmpty { ops.append(curOp) }; curOp = String(ch) } else { curOp.append(ch) }
            }
            if !curOp.isEmpty { ops.append(curOp) }
            for op in ops {
                let kind = op.first!
                let perms = op.dropFirst().filter { $0 != "s" && $0 != "t" }
                for t in targets {
                    if kind == "=" { for k in 0..<3 { bits[t * 3 + k] = false } }
                    for p in perms {
                        if p == "X" {
                            if isDirectory || (0..<9).contains(where: { $0 % 3 == 2 && bits[$0] }) { bits[t * 3 + 2] = kind != "-" }
                            continue
                        }
                        let idx = p == "r" ? 0 : p == "w" ? 1 : 2
                        bits[t * 3 + idx] = kind != "-"
                    }
                }
            }
        }
        return bits
    }

    private static func bits(of mode: String) -> [Bool] { mode.map { $0 != "-" } }
    private static func bitString(_ b: [Bool]) -> String { String(b.enumerated().map { $0.element ? Array("rwx")[$0.offset % 3] : "-" }) }
    private static func octal(_ b: [Bool]) -> String {
        (0..<3).map { g in String((b[g * 3] ? 4 : 0) + (b[g * 3 + 1] ? 2 : 0) + (b[g * 3 + 2] ? 1 : 0)) }.joined()
    }
    private static func describe(_ b: ArraySlice<Bool>) -> String {
        let a = Array(b)
        var parts: [String] = []
        if a[0] { parts.append("read") }
        if a[1] { parts.append("change") }
        if a[2] { parts.append("run") }
        if parts.isEmpty { return "nothing" }
        return parts.count == 1 ? parts[0] : parts.dropLast().joined(separator: ", ") + " and " + parts.last!
    }

    private static func chmodLens(_ st: Stage, _ context: Context) -> ChmodLens? {
        guard st.command == "chmod", let mode = st.positional.first?.value, !isPlaceholder(mode) else { return nil }
        let targetName = st.positional.count > 1 ? st.positional[1].value : nil
        let known = targetName.flatMap { context.file($0) }
        let isDir = known?.isDirectory ?? false
        let cur = known?.mode ?? "rw-r--r--"
        guard cur.count == 9, let after = applyMode(bits(of: cur), mode, isDirectory: isDir) else { return nil }
        let before = bits(of: cur)
        let o = describe(after[0..<3]), g = describe(after[3..<6]), e = describe(after[6..<9])
        let words = g == e ? "the owner can \(o), everyone else can \(g)" : "the owner can \(o), the group can \(g), everyone else can \(e)"
        return ChmodLens(before: before, after: after, beforeText: cur, afterText: bitString(after), octal: octal(after),
                         file: targetName, known: known != nil, isDirectory: isDir, words: words, same: before == after)
    }

    private static func resetLens(_ st: Stage) -> ResetLens? {
        guard st.command == "git", st.subcommand?.names[0] == "reset" else { return nil }
        let mode: ResetLens.Mode = st.has("--hard") ? .hard : st.has("--soft") ? .soft : .mixed
        let target = st.positional.first?.value ?? "HEAD"
        var back = 0
        if let g = groups("^HEAD~([0-9]+)$", target), let n = g[1] { back = Int(n) ?? 0 }
        else if target == "HEAD^" { back = 1 }
        let isRev = matches("^HEAD([~^][0-9]*)?$", target)
        return ResetLens(mode: mode, target: target, back: back, isRevision: isRev,
                         fileReset: !st.positional.isEmpty && !isRev && mode == .mixed)
    }

    private static func lens(_ parsed: Parsed, _ context: Context) -> Lens? {
        guard parsed.stages.count == 1 else { return nil }
        let st = parsed.stages[0]
        if st.command == "chmod" { return chmodLens(st, context).map { Lens.chmod($0) } }
        if let l = resetLens(st) {
            if !l.isRevision || l.back > 3 { return nil }
            return .gitReset(l)
        }
        return nil
    }
}

// MARK: Editing the line from the page

extension CommandExplainer {
    /// Adds a flag of `program` to the line, or takes it out when it is already there. A letter joins an
    /// existing cluster (`-lt` + `h` is `-lth`); a program not in the line is appended as a new stage.
    static func toggleFlag(in text: String, program: String, flag: SpecEntry, subcommand: String? = nil, stage: Int? = nil, context: Context = Context()) -> String {
        let parsed = parse(text, context: context)
        let ns = text as NSString
        func cut(_ a: Int, _ b: Int) -> String { ns.substring(with: NSRange(location: a, length: b - a)) }
        let name = flag.names[0]
        // `--author=` takes its value straight after the `=`.
        let value = name.hasSuffix("=") ? "{{value}}" : (flag.takesSeparateValue ? " {{value}}" : "")

        guard let st = parsed.stages.first(where: { $0.command == program && (subcommand == nil || $0.subcommand?.names[0] == subcommand) && (stage == nil || $0.index == stage) }) else {
            let sub = subcommand.map { " " + $0 } ?? ""
            let base = !text.trimmingCharacters(in: .whitespaces).isEmpty && !parsed.stages.isEmpty ? text.trimmingCharacters(in: .whitespaces) + " | " : ""
            return base + program + sub + " " + name + value
        }
        if let u = st.uses.first(where: { $0.entry.names.contains(name) }) {
            // A letter inside a cluster: drop the letter, not the dash.
            if let w = st.words.first(where: { u.start >= $0.start && u.end <= $0.end }),
               matches("^-[A-Za-z0-9@]+$", w.raw), w.raw.count > 2, u.end - u.start == 1 {
                return cut(0, u.start) + cut(u.end, ns.length)
            }
            var s = u.start
            // `-A3`: the value is attached to the only letter, so the dash goes with them.
            if let w = st.words.first(where: { u.start == $0.start + 1 && u.end == $0.end && $0.raw.hasPrefix("-") && !$0.raw.hasPrefix("--") }) {
                s = w.start
            }
            while s > 0, ns.character(at: s - 1) == 0x20 { s -= 1 }
            return cut(0, s) + cut(u.end, ns.length)
        }
        if let place = flag.place {
            // A test added after `-delete` would come too late to narrow it.
            if place == .afterArgs, let last = st.uses.first(where: { !$0.synthetic && $0.entry.place == .last }) {
                return cut(0, last.start) + name + value + " " + cut(last.start, ns.length)
            }
            // The end of the command's own words, so a redirect stays after them.
            let end = st.words.last?.end ?? st.commandWord!.end
            return cut(0, end) + " " + name + value + cut(end, ns.length)
        }
        let anchor = st.subWord ?? st.commandWord!
        let isLetter = matches("^-[A-Za-z0-9]$", name) && !flag.takesSeparateValue
        if isLetter,
           let cluster = st.words.first(where: { w in
               matches("^-[A-Za-z0-9@]+$", w.raw) && w.start > anchor.end
                   && st.uses.contains { $0.start >= w.start && $0.end <= w.end && $0.valueWord == nil && !$0.attached }
                   && !st.uses.contains { $0.valueWord != nil && $0.start >= w.start && $0.start < w.end }
           }) {
            return cut(0, cluster.end) + String(name.dropFirst()) + cut(cluster.end, ns.length)
        }
        return cut(0, anchor.end) + " " + name + value + cut(anchor.end, ns.length)
    }

    /// What a value would mean to the shell if it were written into a line just as typed.
    enum ShellMeaning: Equatable {
        /// Nothing in it means anything to the shell.
        case plain
        /// Spaces, quotes or the like, which have to be quoted to reach the program unchanged.
        case literalSpecial
        /// Something the shell would replace: `$VAR`, `$(…)`, backticks, wildcards, braces, a leading `~`.
        case expands
        /// Something that would end the command or redirect it: `;`, `&`, `|`, `<`, `>`, a new line.
        case separatesCommands
    }

    static func shellMeaning(_ value: String) -> ShellMeaning {
        if isPlaceholder(value) || (shellQuote(value) == value && !value.hasPrefix("~")) { return .plain }
        let chars = Array(value)
        var quote: Character?
        var depth = 0
        var backtick = false
        var expands = value.hasPrefix("~") || matches("\\{[^{}]*(,|\\.\\.)[^{}]*\\}", value)
        var i = 0
        while i < chars.count {
            let c = chars[i]
            if c == "\\", quote != "'" { i += 2; continue }
            if quote == "'" { if c == "'" { quote = nil } }
            else if c == "`" { backtick.toggle(); expands = true }
            else if c == "$", i + 1 < chars.count, chars[i + 1] == "(" { depth += 1; expands = true; i += 1 }
            else if c == "$", i + 1 < chars.count { expands = true }
            else if quote == "\"" { if c == "\"" { quote = nil } }
            else if c == "'" || c == "\"" { quote = c }
            else if c == ")", depth > 0 { depth -= 1 }
            else if depth == 0, !backtick, ";&|<>()\n".contains(c) { return .separatesCommands }
            else if "*?[".contains(c) { expands = true }
            i += 1
        }
        return expands ? .expands : .literalSpecial
    }

    /// `value` as it is written into a line outside any quotes. Literal (the default) is one shell
    /// word the program receives unchanged; `expand` writes it as typed, for the shell to work on.
    static func written(_ value: String, expand: Bool = false) -> String {
        expand ? value : shellQuote(value)
    }

    /// Whether a value has something in it the shell would work on, and is still one word if it is
    /// left for the shell.
    static func canExpand(_ value: String) -> Bool {
        !isPlaceholder(value) && value.contains { "$*~`".contains($0) } && !value.contains { $0.isWhitespace }
            && shellMeaning(value) != .separatesCommands
    }

    /// Whether the shell works on a value written as `raw`: bare, or in double quotes with a `$` or a
    /// backtick in it.
    static func isExpanded(raw: String, value: String) -> Bool {
        guard canExpand(value) else { return false }
        if raw == value { return true }
        return isDoubleQuoted(raw) && value.contains { "$`".contains($0) }
    }

    private static func isDoubleQuoted(_ raw: String) -> Bool { raw.count >= 2 && raw.hasPrefix("\"") && raw.hasSuffix("\"") }

    /// How the value of `use` is written in `text`.
    static func rawValue(of use: Use, in text: String) -> String {
        if let w = use.valueWord { return w.raw }
        let ns = text as NSString
        guard use.start >= 0, use.start < use.end, use.end <= ns.length else { return "" }
        if use.shorthand || use.attached { return ns.substring(with: NSRange(location: use.start + 1, length: use.end - use.start - 1)) }
        let word = ns.substring(with: NSRange(location: use.start, length: use.end - use.start))
        return word.firstIndex(of: "=").map { String(word[word.index(after: $0)...]) } ?? ""
    }

    /// `value` written in place of `raw`. One the shell is to work on stays in double quotes if it
    /// was in them, so that what a variable holds is not split into words.
    private static func written(_ value: String, over raw: String, expand: Bool) -> String {
        let expand = expand && canExpand(value)
        guard expand, isDoubleQuoted(raw) else { return written(value, expand: expand) }
        return "\"" + value.reduce(into: "") { out, c in
            if c == "\"" || c == "\\" { out.append("\\") }
            out.append(c)
        } + "\""
    }

    /// The line with `use`'s value set: in the word after the flag, after its `=`, or straight after
    /// its letter, wherever it was written. A flag that takes no value is left alone.
    static func setValue(in text: String, of use: Use, to value: String, expand: Bool = false) -> String {
        let ns = text as NSString
        let q = written(value, over: rawValue(of: use, in: text), expand: expand)
        func replacing(_ a: Int, _ b: Int, _ s: String) -> String {
            guard a >= 0, a <= b, b <= ns.length else { return text }
            return ns.replacingCharacters(in: NSRange(location: a, length: b - a), with: s)
        }
        guard use.entry.takesValue, !use.synthetic || use.shorthand else { return text }
        // `head -3`: the number is the whole word after the dash.
        if use.shorthand { return replacing(use.start + 1, use.end, q) }
        if let w = use.valueWord { return replacing(w.start, w.end, q) }
        if use.attached { return replacing(use.start + 1, use.end, q) }
        if use.value != nil {
            let word = ns.substring(with: NSRange(location: use.start, length: use.end - use.start))
            guard let eq = word.firstIndex(of: "=") else { return text }
            return replacing(use.start, use.end, String(word[...eq]) + q)
        }
        return replacing(use.end, use.end, " " + q)
    }

    /// The line with the `occurrence`th argument of slot `slot` of step `stage` set to `value`. A slot
    /// with nothing in it yet gets a new word in its place, with `{{argument}}` for any that has to come
    /// before it. An empty value takes the argument out, or leaves `{{argument}}` when others follow.
    static func setArgument(in text: String, stage: Int, slot: Int, occurrence: Int = 0, to value: String,
                            expand: Bool = false, context: Context = Context()) -> String {
        let parsed = parse(text, context: context)
        guard parsed.stages.indices.contains(stage) else { return text }
        let st = parsed.stages[stage]
        guard let spec = st.spec, spec.args.indices.contains(slot), let command = st.commandWord else { return text }
        let wanted = spec.args[slot]
        guard wanted.unless.isEmpty || !st.hasAny(wanted.unless) else { return text }
        let ns = text as NSString
        func replacing(_ a: Int, _ b: Int, _ s: String) -> String {
            ns.replacingCharacters(in: NSRange(location: a, length: b - a), with: s)
        }
        let held = st.positional.indices.filter { argSlot(st, $0) == wanted }
        if held.indices.contains(occurrence) {
            let i = held[occurrence], w = st.positional[i]
            if !value.isEmpty { return replacing(w.start, w.end, written(value, over: w.raw, expand: expand)) }
            if i < st.positional.count - 1 { return replacing(w.start, w.end, "{{argument}}") }
            var from = w.start
            while from > 0, ns.character(at: from - 1) == 0x20 { from -= 1 }
            return replacing(from, w.end, "")
        }
        guard !value.isEmpty else { return text }
        let present = spec.args.filter { $0.unless.isEmpty || !st.hasAny($0.unless) }
        let leading = st.positional.indices.filter { argSlot(st, $0)?.isLast != true }.map { st.positional[$0] }
        let before = wanted.isLast ? 1 : (present.filter { !$0.isLast }.firstIndex(of: wanted) ?? 0) + occurrence
        let padding = Array(repeating: "{{argument}}", count: max(0, before - leading.count))
        let new = (padding + [written(value, over: "", expand: expand)]).joined(separator: " ")
        if let last = (wanted.isLast ? st.positional.last : leading.last) {
            return replacing(last.end, last.end, " " + new)
        }
        // A flag that goes after the arguments (`find`'s tests) has to stay after this one.
        if let flag = st.uses.first(where: { !$0.synthetic && $0.entry.place != nil }) {
            return replacing(flag.start, flag.start, new + " ")
        }
        let end = st.words.last?.end ?? command.end
        return replacing(end, end, " " + new)
    }

    /// Replaces the `index`th `{{placeholder}}` with `value`, written to suit the quotes it sits in.
    ///
    /// By default the program receives exactly `value`. With `expand` the shell works on it: it is
    /// written as typed, or inside double quotes with only `"` and `\` escaped, so `$VAR` and `$(…)`
    /// stay live; inside single quotes, where nothing expands, the quote is closed around it.
    static func fillPlaceholder(in text: String, index: Int, with value: String, expand: Bool = false) -> String? {
        let all = placeholders(in: text)
        guard index >= 0, index < all.count, !value.isEmpty else { return nil }
        let r = all[index].range
        let ns = text as NSString
        let before = ns.substring(to: r.lowerBound)
        // Inside quotes the value only has to not end them; outside, it is written as a shell word.
        let shown: String
        switch openQuote(in: before) {
        case "'"?: shown = expand ? "'" + value + "'" : value.replacingOccurrences(of: "'", with: "'\\''")
        case "\""?:
            let escaped = expand ? "\\\"" : "\\\"$`"
            shown = value.reduce(into: "") { out, c in
                if escaped.contains(c) { out.append("\\") }
                out.append(c)
            }
        default: shown = written(value, expand: expand)
        }
        return before + shown + ns.substring(from: r.upperBound)
    }

    /// Puts `subcommand` after `program` in the line (`git` becomes `git commit`), or in place of the one already there.
    static func useSubcommand(in text: String, program: String, subcommand: String, context: Context = Context()) -> String {
        let parsed = parse(text, context: context)
        let ns = text as NSString
        guard let st = parsed.stages.first(where: { $0.command == program }), let cw = st.commandWord else {
            let base = !text.trimmingCharacters(in: .whitespaces).isEmpty && !parsed.stages.isEmpty ? text.trimmingCharacters(in: .whitespaces) + " | " : ""
            return base + program + " " + subcommand
        }
        if let sw = st.subWord {
            return ns.substring(to: sw.start) + subcommand + ns.substring(from: sw.end)
        }
        return ns.substring(to: cw.end) + " " + subcommand + ns.substring(from: cw.end)
    }
}
