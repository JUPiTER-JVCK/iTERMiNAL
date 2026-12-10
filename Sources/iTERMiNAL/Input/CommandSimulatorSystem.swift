import Foundation

/// Previews on a made-up Mac: processes that `kill` can end, a few small text tools, and
/// example output for commands that would have to read the real machine or the network.
extension CommandSimulator {

    // MARK: The made-up processes

    struct Process {
        var pid: Int
        var user: String
        var command: String

        /// `Safari` for the long path, `node` for `node server.js`, `zsh` for `-zsh`.
        var name: String {
            var first = command.components(separatedBy: " ")[0]
            if first.hasPrefix("-") { first.removeFirst() }
            return first.components(separatedBy: "/").last ?? first
        }
    }

    /// The same processes the example output of `ps`, `top` and `lsof` shows.
    static let processes: [Process] = [
        Process(pid: 312, user: "you", command: "/Applications/Safari.app/Contents/MacOS/Safari"),
        Process(pid: 388, user: "you", command: "/System/Library/CoreServices/Finder.app/Contents/MacOS/Finder"),
        Process(pid: 402, user: "you", command: "/System/Library/CoreServices/Dock.app/Contents/MacOS/Dock"),
        Process(pid: 420, user: "you", command: "/System/Library/CoreServices/SystemUIServer.app/Contents/MacOS/SystemUIServer"),
        Process(pid: 4213, user: "you", command: "node server.js"),
        Process(pid: 4388, user: "you", command: "python3 -m http.server 8000"),
        Process(pid: 5120, user: "you", command: "-zsh"),
        Process(pid: 6001, user: "ana", command: "vim report.txt"),
    ]

    /// Programs macOS starts again as soon as they end.
    private static let restarted: Set<String> = ["Dock", "Finder", "SystemUIServer"]

    /// macOS's signals: a signal's number is its place in this list, counting from 1.
    private static let signals = ["HUP", "INT", "QUIT", "ILL", "TRAP", "ABRT", "EMT", "FPE", "KILL", "BUS", "SEGV", "SYS", "PIPE", "ALRM", "TERM",
                                  "URG", "STOP", "TSTP", "CONT", "CHLD", "TTIN", "TTOU", "IO", "XCPU", "XFSZ", "VTALRM", "PROF", "WINCH", "INFO", "USR1", "USR2"]

    /// `9`, `KILL`, `SIGKILL` or `kill` as the signal's name; "0" for no signal; nil if it is none.
    static func signalName(_ word: String) -> String? {
        if let n = Int(word) { return n == 0 ? "0" : (n > 0 && n <= signals.count) ? signals[n - 1] : nil }
        var name = word.uppercased()
        if name.hasPrefix("SIG") { name.removeFirst(3) }
        return signals.contains(name) ? name : nil
    }

    private static func row(_ p: Process, mark: Change.Row.Mark = .same, note: String? = nil) -> Change.Row {
        let user = p.user + String(repeating: " ", count: max(0, 4 - p.user.count))
        let shown = p.command.hasPrefix("/") ? p.name : p.command
        return Change.Row(branch: "", name: "\(pad(String(p.pid), 5))  \(user)  \(shown)", mark: mark, note: note)
    }

    /// The words typed after the command's name, quotes taken off.
    static func arguments(_ st: CommandExplainer.Stage) -> [CommandExplainer.Word] {
        guard let command = st.commandWord else { return [] }
        return st.words.filter { $0.kind == .word && $0.start > command.start }
    }

    /// `kill`, `killall`, `pkill` and `pgrep` on the made-up processes.
    static func changeProcesses(_ st: CommandExplainer.Stage) -> StageResult? {
        guard let command = st.command, ["kill", "killall", "pkill", "pgrep"].contains(command) else { return nil }
        // The flags worked out here, and which of them take the next word.
        let switches: Set<String>, valued: Set<String>
        switch command {
        case "kill": (switches, valued) = (["l"], ["s", "n"])
        case "killall": (switches, valued) = (["v", "m", "s", "I"], ["u"])
        case "pkill": (switches, valued) = (["f", "i", "x", "n", "o", "I"], ["u", "U"])
        default: (switches, valued) = (["f", "l", "i", "x", "n", "o", "v", "q"], ["u", "U"])
        }
        var signal: String?
        var flags: Set<String> = []
        var user: String?
        var typed: [String] = []
        var words = arguments(st).map(\.value)[...]
        while let word = words.popFirst() {
            guard word.hasPrefix("-"), word.count > 1 else { typed.append(word); continue }
            if word == "--" { typed += words; break }
            let bare = String(word.dropFirst())
            // `kill -9 -1`: once the signal is given, -1 means every process of yours.
            if command == "kill" && signal != nil && word == "-1" { typed.append(word); continue }
            // A signal is a number, or a name in capitals: pkill's `-io` stays two flags.
            if command != "pgrep", signal == nil, !(command == "kill" && (switches.contains(bare) || valued.contains(bare))),
               command == "kill" || bare == bare.uppercased(), let named = signalName(bare) {
                signal = named
                continue
            }
            var letters = bare[...]
            while let letter = letters.popFirst() {
                let flag = String(letter)
                if switches.contains(flag) {
                    flags.insert(flag)
                } else if valued.contains(flag) {
                    let value = letters.isEmpty ? words.popFirst() : String(letters)
                    letters = ""
                    guard let value else { return StageResult(status: .waiting, stage: st, message: "-\(flag) needs a value after it.") }
                    let blank = CommandExplainer.placeholderName(value) != nil
                    if command == "kill" {
                        guard let named = blank ? "TERM" : signalName(value) else { return invalid("kill: unknown signal \(value)", st) }
                        signal = named
                    } else {
                        user = blank ? "you" : value
                    }
                } else if command == "kill" {
                    return invalid("kill: unknown signal \(bare)", st)
                } else {
                    return nil
                }
            }
        }
        if command == "kill" && flags.contains("l") { return ok(st, [signals.joined(separator: " ")]) }
        let targets = typed.map { word -> String in
            // `%1` is the first job this shell started: here, the server.
            if command == "kill" && word == "%1" { return "4213" }
            guard let inner = CommandExplainer.placeholderName(word) else { return word }
            switch command {
            case "kill": return "4213"
            case "killall": return "node"
            default: return inner.lowercased() == "text" ? "http.server" : "node"
            }
        }
        guard !targets.isEmpty || (command != "kill" && user != nil) else {
            return StageResult(status: .waiting, stage: st, message: "Say which process, and the preview shows what happens to it.")
        }
        let sent = signal ?? "TERM"
        let pool = user.map { who in processes.filter { $0.user == who } } ?? processes
        var found: [Process] = []
        var errors: [String] = []
        if command == "kill" {
            for target in targets {
                if target == "-1" { found += processes.filter { $0.user == "you" } }
                else if let match = processes.first(where: { String($0.pid) == target }) { found.append(match) }
                else { errors.append("kill: kill \(target) failed: no such process") }
            }
        } else if targets.isEmpty {
            found = pool
        } else {
            for target in targets {
                let source = command == "killall" ? (flags.contains("m") ? target : "^\(NSRegularExpression.escapedPattern(for: target))$")
                    : flags.contains("x") ? "^(?:\(target))$" : target
                guard let re = regex(source, ignoreCase: flags.contains("i")) else { return invalid("That pattern is not a valid regular expression.", st) }
                let matching = pool.filter { test(re, command != "killall" && flags.contains("f") ? $0.command : $0.name) }
                if matching.isEmpty && command == "killall" { errors.append("No matching processes belonging to you were found") }
                found += matching.filter { p in !found.contains { $0.pid == p.pid } }
            }
        }
        // `-n` keeps only the newest match, `-o` only the oldest. Higher numbers started later.
        if command != "killall", flags.contains("n") { found = found.max { $0.pid < $1.pid }.map { [$0] } ?? [] }
        if command != "killall", flags.contains("o") { found = found.min { $0.pid < $1.pid }.map { [$0] } ?? [] }

        if command == "pgrep" {
            if flags.contains("v") { let matched = Set(found.map(\.pid)); found = pool.filter { !matched.contains($0.pid) } }
            if flags.contains("q") {
                var r = ok(st, [])
                r.sink = "(prints nothing: -q only sets the exit status)"
                return r
            }
            var r = ok(st, found.map { flags.contains("l") ? "\($0.pid) \($0.name)" : String($0.pid) })
            r.note = found.isEmpty ? "Nothing matched, so pgrep prints nothing and reports failure." : "The process numbers that match, one per line."
            return r
        }
        for other in found where other.user != "you" {
            errors.append("\(command): kill \(other.pid) failed: operation not permitted")
        }
        let hit = found.filter { $0.user == "you" }
        var r = ok(st, [])
        r.err = errors
        if command == "killall" && flags.contains("s") {
            r.out = hit.map { "kill -\(sent) \($0.pid)" }
            r.note = "-s only shows what would be sent. Nothing is signalled."
            return r
        }
        guard !hit.isEmpty else {
            if !errors.isEmpty { r.note = "Only your own processes can be signalled without sudo." }
            return r
        }
        if sent == "0" {
            r.note = "Signal 0 sends nothing; it only checks that the process exists."
            return r
        }
        let ids = Set(hit.map(\.pid))
        var before: [Change.Row] = [], after: [Change.Row] = []
        for p in processes {
            guard ids.contains(p.pid) else { before.append(row(p)); after.append(row(p)); continue }
            let states: (was: String, now: String)?
            switch sent {
            case "STOP", "TSTP", "TTIN", "TTOU": states = ("running", "paused")
            case "CONT": states = ("paused", "running again")
            case "HUP": states = ("running", "told to reload")
            case "URG", "CHLD", "IO", "WINCH", "INFO", "USR1", "USR2": states = ("running", "signal sent")
            default: states = nil
            }
            if let states {
                before.append(row(p, mark: .changed, note: states.was))
                after.append(row(p, mark: .changed, note: states.now))
            } else {
                before.append(row(p, mark: .removed, note: "ended"))
                if restarted.contains(p.name) {
                    var again = p
                    again.pid += 7000
                    after.append(row(again, mark: .added, note: "started again by macOS"))
                }
            }
        }
        r.change = Change(title: "Processes", before: before, after: after, summary: "SIG\(sent) sent to \(hit.map { "\($0.name) (\($0.pid))" }.joined(separator: ", "))")
        var notes: [String] = []
        if sent == "KILL" { notes.append("SIGKILL cannot be caught, so the program gets no chance to save.") }
        if sent == "TERM" { notes.append("SIGTERM asks the program to finish, and lets it save first.") }
        if sent == "USR1" || sent == "USR2" { notes.append("A program that has not been written to handle this signal ends.") }
        if flags.contains("I") { notes.append("It asks first; this shows what happens if you answer y.") }
        r.note = notes.isEmpty ? nil : notes.joined(separator: " ")
        return r
    }

    // MARK: Small tools worked out in full

    /// `seq`, `nl`, `rev`, `column -t` and `pwd`. Nil for anything else.
    static func smallTool(_ st: CommandExplainer.Stage, _ stdin: [String]?) -> StageResult? {
        guard let command = st.command else { return nil }
        let args = argVals(st)
        switch command {
        case "pwd":
            return ok(st, ["/Users/you/projects/atlas"])
        case "seq":
            let numbers = args.compactMap { Int($0) }
            guard st.uses.isEmpty, numbers.count == args.count, (1...3).contains(numbers.count) else { return nil }
            let first = numbers.count > 1 ? numbers[0] : 1
            let last = numbers[numbers.count - 1]
            let step = numbers.count == 3 ? numbers[1] : (first <= last ? 1 : -1)
            let (span, overflowed) = last.subtractingReportingOverflow(first)
            guard step != 0, !overflowed, span.magnitude / step.magnitude < 200 else { return nil }
            return ok(st, stride(from: first, through: last, by: step).map(String.init))
        case "nl", "rev", "column":
            if command == "column" && !st.has("-t") { return nil }
            if command != "column" && !st.uses.isEmpty { return nil }
            if command == "column" && usedOutside(st, ["-t", "-s"]) != nil { return nil }
            let input = lines(st, stdin, args)
            if let early = input.early { return early }
            if command == "rev" { return ok(st, input.lines.map { String($0.reversed()) }) }
            if command == "nl" {
                var n = 0
                return ok(st, input.lines.map { line in
                    if line.isEmpty { return "" }
                    n += 1
                    return "\(pad(String(n), 6))\t\(line)"
                })
            }
            let rows = input.lines.map { fields($0, separator: st.value("-s")) }
            var widths: [Int] = []
            for cells in rows {
                for (i, cell) in cells.enumerated() {
                    if i == widths.count { widths.append(cell.count) } else { widths[i] = max(widths[i], cell.count) }
                }
            }
            return ok(st, rows.map { cells in
                cells.enumerated().map { i, cell in
                    i == cells.count - 1 ? cell : cell + String(repeating: " ", count: widths[i] - cell.count + 2)
                }.joined()
            })
        default:
            return nil
        }
    }

    // MARK: Example output

    /// Made-up output for a command that cannot be worked out here, if there is some.
    static func sample(_ st: CommandExplainer.Stage) -> StageResult? {
        guard let command = st.command,
              let found = CommandSamples.match(command, arguments(st).map(\.value)) else { return nil }
        var r = ok(st, found.lines)
        r.sample = found.title
        r.note = found.effect
        leaveOut(typedFlags(st).filter { !found.key.contains($0.word) && !found.key.contains($0.typed) }, on: &r)
        if found.lines.isEmpty { r.sink = "(prints nothing)" }
        return r
    }

    // MARK: Flags the output does not reflect

    struct TypedFlag {
        /// As the preview names it.
        var name: String
        var meaning: String
        /// The flag itself, and the whole word it came in: `-a` from `-an`.
        var typed = ""
        var word = ""
        var start = 0
        var end = 0
        /// Every spelling the table gives it.
        var names: [String] = []
    }

    /// Every flag on the line, in the order typed.
    static func typedFlags(_ st: CommandExplainer.Stage) -> [TypedFlag] {
        let words = arguments(st)
        let known = st.uses.map { (typed: $0.typed, meaning: $0.entry.detail, start: $0.start, end: $0.end, names: $0.entry.names) }
        let other = st.unknown.map { (typed: $0.value, meaning: "Not a flag \(st.command ?? "this command") lists", start: $0.start, end: $0.end, names: [$0.value]) }
        return (known + other).sorted { $0.start < $1.start }.map { f in
            let word = words.first { $0.start <= f.start && f.start < $0.end }?.value ?? f.typed
            // `ps aux` has no dash, so it is named the way it was typed. A blank such as
            // `-j{{4}}` loses its braces.
            let name = (word.hasPrefix("-") ? f.typed : word)
                .replacingOccurrences(of: "{{", with: "").replacingOccurrences(of: "}}", with: "")
            return TypedFlag(name: name, meaning: f.meaning, typed: f.typed, word: word, start: f.start, end: f.end, names: f.names)
        }
    }

    /// The flags among `words` that belong to a wrapper such as `sudo` or `env`.
    static func wrapperFlags(_ wrapper: String, _ words: [String]) -> [TypedFlag] {
        let options = CommandSpecs.spec(named: wrapper)?.options ?? []
        return words.filter { $0.hasPrefix("-") && $0.count > 1 && $0 != "--" }.compactMap { flag in
            let known = options.first { $0.names.contains(flag) }
            // A number is a value (`nice -n -10`) unless the table lists it (`env -0`).
            if known == nil && Int(flag) != nil { return nil }
            let name = flag.replacingOccurrences(of: "{{", with: "").replacingOccurrences(of: "}}", with: "")
            return TypedFlag(name: name, meaning: known?.detail ?? "Not a flag \(wrapper) lists")
        }
    }

    static func leaveOut(_ flags: [TypedFlag], on r: inout StageResult) {
        for flag in flags {
            if !r.unshown.contains(flag.name) {
                r.unshown.append(flag.name)
                r.meanings[flag.name] = flag.meaning
            } else if let said = r.meanings[flag.name], !said.contains(flag.meaning) {
                // `ps aux` is one name for three flags.
                r.meanings[flag.name] = said + "; " + flag.meaning.prefix(1).lowercased() + flag.meaning.dropFirst()
            }
        }
    }

    /// The commands whose output is worked out rather than written by hand.
    private static let workedOut: Set<String> = Set([
        "ls", "cat", "head", "tail", "wc", "sort", "uniq", "cut", "grep", "find", "echo", "sed", "awk", "pbcopy", "tr",
        "tee", "basename", "dirname", "diff", "du", "stat", "seq", "nl", "rev", "column", "pwd", "kill", "killall",
        "pkill", "pgrep", "xargs",
    ]).union(modelled.keys)

    /// Flags that turn a command into something else, so that drawing it without them would be wrong.
    private static let undrawable: [String: Set<String>] = [
        "rm": ["-W"], "cp": ["-l", "-s"], "chmod": ["-a", "-E", "-C", "-i", "-I", "-N"],
        "gzip": ["-c", "-l", "-t", "-h", "-V", "-L"], "gunzip": ["-c", "-l", "-t", "-h", "-V", "-L"],
        "zip": ["-A", "-d", "-F", "-FF", "-J", "-U", "-FS", "-sc", "-sf", "-su", "-sU", "-so", "-h", "-h2", "-L", "-f", "-DF", "-i", "-t", "-tt", "-R"],
        "unzip": ["-Z", "-c", "-p", "-t", "-v", "-z", "-T"],
        "tar": ["-O", "-r", "-u", "--version", "--help", "--include=", "--strip-components=", "-s", "-X", "-T", "-I", "--newer=",
                "--newer-mtime", "--newer-than", "--newer-mtime-than", "--older", "--older-mtime", "--older-than", "--older-mtime-than", "-q"],
        "killall": ["-d", "-l", "-help", "-t", "-c"], "pkill": ["-v", "-P", "-G", "-g", "-t", "-F", "-L"],
        "pgrep": ["-P", "-G", "-g", "-t", "-F", "-L"], "sed": ["-n", "-f"],
    ]

    /// A flag the preview does not model should not blank it, or swap it for an example that
    /// ignores more: this works the line out without that flag, and says it was left out.
    static func skippingUnmodelled(_ st: CommandExplainer.Stage, instead first: StageResult, stdin: [String]?,
                                   toTerminal: Bool, folder: Scene?) -> (StageResult, Scene?)? {
        // `xargs` also stops on purpose, to say what it would run.
        guard let command = st.command, workedOut.contains(command), command != "xargs" || first.status == .unsupported,
              first.status == .unsupported && !first.rejected || first.status == .skipped || first.status == .ok && !first.unshown.isEmpty
        else { return nil }
        let flags = typedFlags(st)
        guard !flags.isEmpty else { return nil }
        func attempt(_ left: Set<Int>) -> (StageResult, Scene?)? {
            var scene = folder
            let stage = without(left.map { flags[$0] }, from: st)
            let r = preview(stage, stdin: stdin, blocked: nil, toTerminal: toTerminal, folder: &scene)
            return r.status == .ok && r.sample == nil ? (r, scene) : nil
        }
        // Leave out as few as will do.
        var left: Set<Int> = []
        while attempt(left) == nil {
            let remaining = flags.indices.filter { !left.contains($0) }
            guard let final = remaining.last else { return nil }
            left.insert(remaining.reversed().first { attempt(left.union([$0])) != nil } ?? final)
        }
        for i in left.sorted() where attempt(left.subtracting([i])) != nil { left.remove(i) }
        guard !left.isEmpty, first.status != .ok || left.count < first.unshown.count, var (r, scene) = attempt(left) else { return nil }
        let skipped = left.sorted().map { flags[$0] }
        r.stage = st
        // `unzip -t` only tests: drawing the files coming out would say the opposite.
        if skipped.contains(where: { flag in ([flag.typed] + flag.names).contains { undrawable[command]?.contains($0) == true } }) {
            r = ok(st, [])
            r.sink = "(nothing is drawn: what happens depends on \(skipped.map(\.name).joined(separator: " and ")))"
            scene = folder
        }
        leaveOut(skipped, on: &r)
        return (r, scene)
    }

    /// The stage as it would be had these flags not been typed.
    private static func without(_ gone: [TypedFlag], from st: CommandExplainer.Stage) -> CommandExplainer.Stage {
        var s = st
        let starts = Set(gone.map(\.start))
        s.uses = st.uses.filter { !starts.contains($0.start) }
        s.unknown = st.unknown.filter { !starts.contains($0.start) }
        s.words = st.words.compactMap { word in
            // The flag's own word, or the word that was its value.
            let touched = gone.contains { (word.start <= $0.start && $0.start < word.end) || ($0.start < word.start && word.start < $0.end) }
            guard touched else { return word }
            let kept = s.uses.filter { word.start <= $0.start && $0.start < word.end }
            guard !kept.isEmpty else { return nil }
            var word = word
            word.value = "-" + kept.map { String($0.typed.dropFirst()) }.joined()
            word.raw = word.value
            return word
        }
        return s
    }
}
