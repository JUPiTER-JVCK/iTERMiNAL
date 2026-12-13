import Foundation

/// Shows what a command line would print, on a made-up folder, without running anything.
///
/// Three kinds of preview. Text and file commands (`ls cat grep sort sed awk` and more) are worked out from
/// the made-up folder, and only for the flags listed for each. Commands that change things (`rm mv cp chmod
/// kill` and more) are carried out on a copy and shown before and after (`CommandSimulatorChanges`,
/// `CommandSimulatorSystem`). Commands that would have to read the real machine or the network show example
/// output, marked as such (`CommandSamples`). A flag that is not modelled stops that stage with a message.
/// Foundation only. Began as a port of the mock's engine.js.
enum CommandSimulator {

    // MARK: Results

    struct StageResult {
        enum Status: Equatable { case ok, unsupported, skipped, waiting, blocked }
        var status: Status
        var stage: CommandExplainer.Stage
        var out: [String] = []
        var err: [String] = []
        /// For each output line, the index of the input line it came from; nil when it does not map one to one.
        var from: [Int]?
        /// Output lines the next stage does not keep, for dimming.
        var dropped: [Bool]?
        var reorders = false
        /// The stage reads everything and prints a summary (`wc`, `grep -c`).
        var consumesAll = false
        var sink: String?
        var note: String?
        var message: String?
        /// The message is about a mistake in what was typed, which an example of the output would hide.
        var rejected = false
        /// Before and after, for a command that changes something.
        var change: Change?
        /// The command the output is an example of; nil when the output was worked out.
        var sample: String?
        /// Flags on the line that the output does not reflect, in the order typed.
        var unshown: [String] = []
        /// What each of those flags does, from its table.
        var meanings: [String: String] = [:]
        /// For a command that changes files: the made-up folders before and after, as lines to show beneath the output.
        var effect: [EffectLine] = []
    }

    /// One line of a before-and-after folder listing.
    struct EffectLine {
        enum Kind { case heading, plain, added, removed, changed }
        var text: String
        var kind: Kind = .plain
    }

    struct Pipeline {
        var stages: [StageResult]
        /// The operator before this pipeline (`&&`, `||`, `;`, `&`), nil for the first.
        var linkBefore: String?
        var redirect: (op: String, file: String)?
    }

    /// The first Studio lesson, graded against the same fixture the simulator reads.
    static func checkLogLesson(_ text: String) -> (passed: Bool, feedback: String, output: [String]) {
        let command = CommandExplainer.explain(text)
        guard command.stages.count == 1, command.links.isEmpty,
              let stage = command.stages.first, stage.command == "grep", stage.redirects.isEmpty,
              stage.positional.last?.value == "server.log",
              !command.issues.contains(where: { $0.level == .danger }) else {
            return (false, "Use grep to select the ERROR lines from server.log.", [])
        }
        guard let result = simulate(command).first?.stages.first, result.status == .ok,
              result.sample == nil, result.unshown.isEmpty, result.err.isEmpty else {
            return (false, "Try an option and pattern supported by the preview.", [])
        }
        let expected = log.components(separatedBy: "\n").filter { $0.split(separator: " ").dropFirst(2).first == "ERROR" }
        let passed = result.out == expected
        return (passed, passed ? "Correct. Only the ERROR lines are shown." : "The output should contain every ERROR line and only those lines.", result.out)
    }

    static let findCountExample = "find . -type f -name '*.txt' | wc -l"
    static let findCountCaveat = "wc -l counts newline characters. A filename containing a newline can add to the count."

    static func checkFindCountLesson(_ text: String) -> (passed: Bool, feedback: String, output: [String]) {
        let command = CommandExplainer.explain(text)
        let failure = (false, "Pipe newline-delimited .txt file paths from find into wc -l.", [String]())
        guard command.stages.count == 2, command.links.map(\.op) == ["|"],
              let find = command.stages.first, let wc = command.stages.last,
              find.command == "find", wc.command == "wc", find.has("-type"),
              find.value("-type") == "f", find.value("-name") == "*.txt",
              !find.has("-print0", "-delete"), wc.has("-l"), wc.positional.isEmpty,
              command.stages.allSatisfy({ $0.redirects.isEmpty && $0.prefixes.isEmpty && $0.unknown.isEmpty }),
              !command.issues.contains(where: { $0.level == .danger }),
              let steps = simulate(command).first?.stages, steps.count == 2,
              steps.allSatisfy({ $0.status == .ok && $0.sample == nil && $0.unshown.isEmpty && $0.err.isEmpty }),
              let result = steps.last else { return failure }
        let fixture = simulate(CommandExplainer.explain(findCountExample)).first?.stages
        let matches = steps.first?.out == fixture?.first?.out && result.out == fixture?.last?.out
        return (matches, matches ? "Correct. The count matches the sample folder." : failure.1, result.out)
    }

    /// Runs each pipeline of the line over the made-up folder.
    static func simulate(_ explanation: CommandExplainer.Explanation) -> [Pipeline] {
        var groups: [(stages: [CommandExplainer.Stage], link: String?)] = []
        for (i, st) in explanation.stages.enumerated() {
            let link = i > 0 && i - 1 < explanation.links.count ? explanation.links[i - 1].op : nil
            if groups.isEmpty || (link != nil && link != "|") {
                groups.append(([], link != nil && link != "|" ? link : nil))
            }
            groups[groups.count - 1].stages.append(st)
        }
        // What one command changes, the next one on the line finds: `mkdir x && mv *.gif x/`.
        var folder = startingScene(explanation.stages)
        var pipelines: [Pipeline] = []
        for group in groups { pipelines.append(run(group.stages, linkBefore: group.link, folder: &folder)) }
        return pipelines
    }

    // MARK: The made-up folder

    struct Stamp {
        var year: Int, month: Int, day: Int, hour: Int, minute: Int
        init(_ month: Int, _ day: Int, _ hour: Int = 0, _ minute: Int = 0, year: Int = 2026) {
            self.year = year; self.month = month; self.day = day; self.hour = hour; self.minute = minute
        }
        /// Minutes since 1970, for ordering and for ages.
        var minutes: Int {
            let y = month <= 2 ? year - 1 : year
            let era = (y >= 0 ? y : y - 399) / 400
            let yoe = y - era * 400
            let doy = (153 * (month + (month > 2 ? -3 : 9)) + 2) / 5 + day - 1
            let doe = yoe * 365 + yoe / 4 - yoe / 100 + doy
            let days = era * 146097 + doe - 719468
            return (days * 24 + hour) * 60 + minute
        }
    }

    struct Node {
        var name: String
        var isDirectory: Bool
        var mode: String
        var links: Int
        var size: Int
        var mtime: Stamp
        /// A text file's lines; nil for a binary file or a folder.
        var content: String?
        var children: [Node] = []
        var owner = "you"
        var group = "staff"
        /// Where a symbolic link points.
        var linkTarget: String?
    }

    static let now = Stamp(12, 3, 9, 30)

    static func utf8Size(_ s: String) -> Int { s.isEmpty ? 0 : s.utf8.count + 1 }

    static func file(_ name: String, _ mtime: Stamp, size: Int = 0, mode: String = "rw-r--r--", content: String? = nil) -> Node {
        Node(name: name, isDirectory: false, mode: mode, links: 1, size: content.map(utf8Size) ?? size, mtime: mtime, content: content)
    }

    static func dir(_ name: String, _ mtime: Stamp, size: Int = 96, links: Int = 3, _ children: [Node]) -> Node {
        Node(name: name, isDirectory: true, mode: "rwxr-xr-x", links: links, size: size, mtime: mtime, content: nil, children: children)
    }

    private static let log = [
        "2026-12-03 07:30:12 INFO  GET /index 200", "2026-12-03 07:30:14 INFO  GET /about 200",
        "2026-12-03 07:31:02 ERROR GET /api/orders 500", "2026-12-03 07:31:09 INFO  POST /login 200",
        "2026-12-03 07:32:45 WARN  GET /api/orders 429", "2026-12-03 07:33:01 INFO  GET /index 200",
        "2026-12-03 07:35:18 ERROR POST /api/pay 502", "2026-12-03 07:36:40 INFO  GET /about 200",
        "2026-12-03 07:38:22 INFO  GET /index 304", "2026-12-03 07:40:05 ERROR GET /api/orders 500",
        "2026-12-03 07:41:17 INFO  GET /pricing 200", "2026-12-03 07:42:56 WARN  POST /login 401",
    ].joined(separator: "\n")
    private static let names = ["mango", "apple", "pear", "apple", "fig", "mango", "apple", "kiwi", "pear", "fig"].joined(separator: "\n")
    private static let csv = ["id,name,city,amount", "1,ana,lisbon,120", "2,ben,oslo,75", "3,cy,lisbon,310", "4,dee,paris,42",
                              "5,eli,oslo,198", "6,fay,paris,87", "7,gus,lisbon,15"].joined(separator: "\n")
    private static let readme = ["# Atlas", "", "A small mapping tool.", "Run build.sh to build it.", "Notes live in notes.txt."].joined(separator: "\n")
    private static let notes = ["buy milk", "call the bank", "review the parser change", "book flights for March"].joined(separator: "\n")

    /// `~/projects/atlas`. Names are lower case so no ordering question comes up.
    static let tree: Node = dir(".", Stamp(12, 3, 9, 12), size: 448, links: 14, [
        file(".env", Stamp(10, 30, 16, 4), size: 241),
        file(".gitignore", Stamp(11, 12, 10, 20), size: 118),
        file("backup.tar.gz", Stamp(1, 14, 20, 11), size: 24 * 1_048_576),
        file("build.sh", Stamp(11, 21, 10, 2), mode: "rwxr-xr-x", content: "#!/bin/sh\nswift build -c release"),
        file("data.csv", Stamp(11, 28, 11, 7), content: csv),
        file("names.txt", Stamp(11, 9, 14, 45), content: names),
        file("notes.txt", Stamp(12, 3, 8, 55), content: notes),
        dir("photos", Stamp(11, 14, 18, 30), size: 128, links: 4, [
            file("beach.jpg", Stamp(11, 14, 18, 30), size: 2_411_724), file("city.jpg", Stamp(11, 14, 18, 28), size: 1_887_436)]),
        file("readme.md", Stamp(12, 3, 9, 12), content: readme),
        file("report.pdf", Stamp(12, 2, 17, 40), size: 48 * 1024),
        file("server.log", Stamp(12, 3, 7, 42), content: log),
        dir("src", Stamp(12, 2, 15, 21), size: 160, links: 5, [
            file("main.swift", Stamp(12, 2, 15, 21), content: "import Foundation\nprint(\"atlas\")"),
            file("parser.swift", Stamp(12, 2, 14, 2), size: 6211),
            dir("tests", Stamp(11, 30, 9, 15), size: 64, links: 3, [file("parser_tests.swift", Stamp(11, 30, 9, 15), size: 3402)]),
            dir("ui", Stamp(12, 1, 12, 40), size: 96, links: 4, [file("theme.swift", Stamp(12, 1, 12, 40), size: 988), file("view.swift", Stamp(12, 1, 12, 38), size: 4120)]),
        ]),
    ])

    /// Files that examples name but the made-up folder does not list. Reading one works.
    private static let elsewhere: [String: String] = [
        "/etc/passwd": "##\n# User Database\n##\nroot:*:0:0:System Administrator:/var/root:/bin/sh\nyou:*:501:20:You:/Users/you:/bin/zsh\nana:*:502:20:Ana:/Users/ana:/bin/zsh",
        "/etc/shells": "/bin/bash\n/bin/csh\n/bin/dash\n/bin/ksh\n/bin/sh\n/bin/tcsh\n/bin/zsh",
        "file.csv": "id,name,city\n1,ana,oslo\n2,ben,lima\n3,cy,lisbon",
        "file1": "apple\nbanana\ncherry",
        "file2": "apple\nblueberry\ncherry\ndate",
        "old": "name = atlas\nport = 3000\ndebug = true",
        "new": "name = atlas\nport = 8080\ndebug = false",
        "access.log": "10.0.0.5 GET /index.html 200\n10.0.0.9 GET /about.html 200\n10.0.0.5 GET /missing 404\n10.0.0.7 POST /login 200",
        "urls.txt": "https://example.com/a.zip\nhttps://example.com/b.zip",
        "packages.txt": "git\njq\nwget",
        "nohup.out": "started\nworking\ndone",
    ]

    static func node(at path: String) -> Node? {
        if path == "." || path == "./" { return tree }
        var p = path
        if p.hasPrefix("./") { p.removeFirst(2) }
        while p.hasSuffix("/") { p.removeLast() }
        var current = tree
        for part in p.components(separatedBy: "/") {
            guard let next = current.children.first(where: { $0.name == part }) else {
                return elsewhere[p].map { file((p as NSString).lastPathComponent, Stamp(12, 1, 9, 0), content: $0) }
            }
            current = next
        }
        return current
    }

    /// What the explainer needs to know about a file, from this folder.
    static func fileFacts(_ name: String) -> (mode: String, isDirectory: Bool)? {
        node(at: name).map { ($0.mode, $0.isDirectory) }
    }

    // MARK: Formatting

    private static let months = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]

    static func formatDate(_ d: Stamp) -> String {
        let old = now.minutes - d.minutes > 182 * 24 * 60
        let day = d.day < 10 ? " \(d.day)" : "\(d.day)"
        let tail = old ? " \(d.year)" : String(format: "%02d:%02d", d.hour, d.minute)
        return "\(months[d.month - 1]) \(day) \(tail)"
    }

    static func humanSize(_ n: Int) -> String {
        if n < 1024 { return "\(n)B" }
        let units = ["K", "M", "G"]
        var v = Double(n) / 1024
        var i = 0
        while v >= 1024 && i < units.count - 1 { v /= 1024; i += 1 }
        let shown = v < 10 ? String(format: "%.1f", (v * 10).rounded() / 10) : String(Int(v.rounded()))
        return shown + units[i]
    }

    static func pad(_ s: String, _ width: Int) -> String { String(repeating: " ", count: max(0, width - s.count)) + s }

    // MARK: Small helpers

    static func regex(_ pattern: String, ignoreCase: Bool = false) -> NSRegularExpression? {
        try? NSRegularExpression(pattern: pattern, options: ignoreCase ? [.caseInsensitive] : [])
    }

    static func test(_ re: NSRegularExpression, _ s: String) -> Bool {
        re.firstMatch(in: s, range: NSRange(location: 0, length: (s as NSString).length)) != nil
    }

    /// Whether `re` matches, or nil if it is still looking at `deadline`: a pattern such as `(a+)+x`
    /// can take for ever, and the preview runs as you type.
    static func search(_ re: NSRegularExpression, _ s: String, until deadline: Date) -> Bool? {
        var found = false, late = false
        re.enumerateMatches(in: s, options: .reportProgress, range: NSRange(location: 0, length: (s as NSString).length)) { match, _, stop in
            if match != nil { found = true; stop.pointee = true }
            else if Date() > deadline { late = true; stop.pointee = true }
        }
        return late ? nil : found
    }

    static func groups(_ pattern: String, _ s: String) -> [String?]? {
        guard let re = regex(pattern) else { return nil }
        let ns = s as NSString
        guard let m = re.firstMatch(in: s, range: NSRange(location: 0, length: ns.length)) else { return nil }
        return (0..<m.numberOfRanges).map { i in
            let r = m.range(at: i)
            return r.location == NSNotFound ? nil : ns.substring(with: r)
        }
    }

    static func isMatch(_ pattern: String, _ s: String) -> Bool { regex(pattern).map { test($0, s) } ?? false }

    static func plural(_ n: Int, _ w: String) -> String { "\(n) \(w)\(n == 1 ? "" : "s")" }

    static func fields(_ line: String, separator: String?) -> [String] {
        if let separator, !separator.isEmpty { return line.components(separatedBy: separator) }
        return line.split(whereSeparator: { $0 == " " || $0 == "\t" || $0 == "\n" }).map(String.init)
    }

    // MARK: Stage plumbing

    static func unsupported(_ why: String, _ st: CommandExplainer.Stage) -> StageResult {
        StageResult(status: .unsupported, stage: st, message: why)
    }

    /// Like `unsupported`, for input the command itself would turn down, or that the preview cannot read.
    static func invalid(_ why: String, _ st: CommandExplainer.Stage) -> StageResult {
        StageResult(status: .unsupported, stage: st, message: why, rejected: true)
    }

    static func ok(_ st: CommandExplainer.Stage, _ out: [String], from: [Int]? = nil) -> StageResult {
        StageResult(status: .ok, stage: st, out: out, from: from)
    }

    /// The first flag typed that the simulation does not model.
    static func usedOutside(_ st: CommandExplainer.Stage, _ allowed: [String]) -> String? {
        for u in st.uses where !u.entry.names.contains(where: { allowed.contains($0) }) { return u.typed }
        return st.unknown.first?.value
    }

    static func notYet(_ flag: String, _ st: CommandExplainer.Stage) -> StageResult {
        unsupported("\(flag) is not simulated yet, so the preview stops here.", st)
    }

    /// A placeholder gets a plausible value from the made-up folder.
    private static func phValue(_ st: CommandExplainer.Stage, _ w: CommandExplainer.Word) -> String {
        guard let inner = CommandExplainer.placeholderName(w.value) else { return w.value }
        return phText(st, inner)
    }

    static func phText(_ st: CommandExplainer.Stage, _ inner: String) -> String {
        if isMatch("^[0-9]+$", inner) { return inner }
        if isMatch("^[*.\\w-]*[*.][\\w*.-]*$", inner), inner.contains(where: { $0 == "*" || $0 == "." }), !isMatch("^[a-z_]+$", inner.lowercased()) { return inner }
        let byCommand = ["sort": "names.txt", "uniq": "names.txt", "cut": "data.csv", "awk": "data.csv", "grep": "server.log",
                         "wc": "server.log", "cat": "notes.txt", "head": "server.log", "tail": "server.log", "less": "server.log", "jq": "data.json"]
        if isMatch("^(file|filename|path)$", inner.lowercased()) { return byCommand[st.command ?? ""] ?? "notes.txt" }
        if isMatch("^(folder|dir|directory)$", inner.lowercased()) { return "." }
        if isMatch("^(text|pattern|string|query|word)$", inner.lowercased()) { return st.command == "grep" ? "ERROR" : "error" }
        if inner == "one|two" { return "ERROR|WARN" }
        if inner.lowercased() == "name" && st.command == "grep" { return "node" }
        if inner.lowercased() == "ext" { return "swift" }
        if isMatch("^(count|number|n|lines)$", inner.lowercased()) { return "5" }
        return inner
    }

    /// Fills the placeholders inside a longer word, such as `1-{{10}}` or `/{{pattern}}/`.
    private static func within(_ st: CommandExplainer.Stage, _ text: String) -> String {
        var result = text
        while let open = result.range(of: "{{"), let close = result.range(of: "}}", range: open.upperBound..<result.endIndex) {
            result.replaceSubrange(open.lowerBound..<close.upperBound, with: phText(st, String(result[open.upperBound..<close.lowerBound])))
        }
        return result
    }

    static func argVals(_ st: CommandExplainer.Stage) -> [String] { st.positional.map { phValue(st, $0) } }

    private enum Input {
        case lines([String], source: String, name: String?)
        case error(String)
        case unsupported(String)
        case waiting
    }

    private static func read(_ name: String) -> (lines: [String]?, error: String?) {
        guard let n = node(at: name) else { return (nil, "\(name): No such file or directory") }
        if n.isDirectory { return (nil, "\(name): Is a directory") }
        guard let c = n.content else { return (["(binary file: made-up content not shown)"], nil) }
        return (c.isEmpty ? [] : c.components(separatedBy: "\n"), nil)
    }

    private static func input(_ st: CommandExplainer.Stage, _ stdin: [String]?, _ files: [String]) -> Input {
        func fromFile(_ typed: String) -> Input {
            var name = typed
            if isWildcard(typed) {
                let found = matches(typed, in: tree)
                if found.count > 1 { return .unsupported("Several files at once are not simulated yet.") }
                name = found.first ?? typed
            }
            let r = read(name)
            if let e = r.error { return .error("\(st.command ?? ""): \(e)") }
            return .lines(r.lines ?? [], source: "file", name: name)
        }
        if !files.isEmpty {
            if files.count > 1 { return .unsupported("Several files at once are not simulated yet.") }
            return fromFile(files[0])
        }
        if let r = st.redirects.first(where: { $0.op == "<" && $0.word != nil }), let w = r.word { return fromFile(w.value) }
        if let stdin { return .lines(stdin, source: "pipe", name: nil) }
        return .waiting
    }

    static func waitMessage(_ name: String) -> String {
        "No file was given, so \(name) would wait for you to type input (press ⌃D to finish). Add a file name to preview it."
    }

    /// The input of a text command, or the result that ends the stage early.
    static func lines(_ st: CommandExplainer.Stage, _ stdin: [String]?, _ files: [String]) -> (lines: [String], source: String, name: String?, early: StageResult?) {
        switch input(st, stdin, files) {
        case .lines(let l, let s, let n): return (l, s, n, nil)
        case .error(let e): var r = ok(st, [], from: []); r.err = [e]; return ([], "", nil, r)
        case .unsupported(let m): return ([], "", nil, unsupported(m, st))
        case .waiting: return ([], "", nil, StageResult(status: .waiting, stage: st, message: waitMessage(st.command ?? "")))
        }
    }

    private static func patternRegex(_ pattern: String, extended: Bool, fixed: Bool, ignoreCase: Bool, word: Bool) -> NSRegularExpression? {
        var src: String
        if fixed { src = NSRegularExpression.escapedPattern(for: pattern) }
        else if extended { src = pattern }
        else {
            src = ""
            for ch in pattern { if "+?|(){}".contains(ch) { src.append("\\") }; src.append(ch) }
        }
        if word { src = "\\b(?:\(src))\\b" }
        return regex(src, ignoreCase: ignoreCase)
    }

    private static func numKey(_ s: String) -> Double {
        guard let g = groups("^\\s*([+-]?[0-9]+(?:\\.[0-9]+)?)", s), let n = g[1] else { return 0 }
        return Double(n) ?? 0
    }

    private static func humanKey(_ s: String) -> Double {
        guard let g = groups("^\\s*([+-]?[0-9]+(?:\\.[0-9]+)?)\\s*([KMGTkmgt]?)", s), let n = g[1], let v = Double(n) else { return 0 }
        let unit = (g[2] ?? "").uppercased()
        let power = unit.isEmpty ? 0 : (" KMGT".firstIndex(of: Character(unit)).map { " KMGT".distance(from: " KMGT".startIndex, to: $0) } ?? 0)
        return v * pow(1024, Double(power))
    }

    // MARK: Commands

    private static func ls(_ st: CommandExplainer.Stage, toTerminal: Bool) -> StageResult {
        if let bad = usedOutside(st, ["-a", "-A", "-l", "-h", "-t", "-r", "-S", "-1", "-F", "-G"]) { return notYet(bad, st) }
        let args = argVals(st)
        var entries: [Node]
        var isDir = true
        var expanded: String?
        if st.positional.contains(where: { !$0.quoted && isWildcard($0.value) }) {
            let words = st.positional.map { ShellWord(value: phValue(st, $0), quoted: $0.quoted) }
            let place = scene(reading: words)
            let expansion = expand(words, command: "ls", in: place.root)
            if let error = expansion.error { var r = ok(st, [], from: []); r.err = [error]; return r }
            entries = expansion.words.compactMap { name in
                lookUp(parts(name), in: place.root).map { found in var n = found; n.name = name; return n }
            }
            isDir = false
            expanded = (expansion.notes + ["Shown from \(place.path)."]).joined(separator: " ")
        }
        else if args.isEmpty || (args.count == 1 && (args[0] == "." || args[0] == "./")) { entries = tree.children }
        else if args.count == 1 {
            guard let n = node(at: args[0]) else {
                if isOutside(args[0]) { return invalid("The preview only has its made-up folder, so it cannot list \(args[0]).", st) }
                var r = ok(st, [], from: []); r.err = ["ls: \(args[0]): No such file or directory"]; return r
            }
            if n.isDirectory { entries = n.children } else { entries = [n]; isDir = false }
        } else {
            let nodes = args.map { node(at: $0) }
            if nodes.contains(where: { $0 == nil || $0!.isDirectory }) { return unsupported("Several folders at once are not simulated yet.", st) }
            entries = nodes.compactMap { $0 }
            isDir = false
        }
        if isDir {
            let dots = [Node(name: ".", isDirectory: true, mode: "rwxr-xr-x", links: 14, size: 448, mtime: tree.mtime),
                        Node(name: "..", isDirectory: true, mode: "rwxr-xr-x", links: 8, size: 256, mtime: Stamp(12, 3, 9, 5))]
            if st.has("-a") { entries = dots + entries }
            else if !st.has("-A") { entries = entries.filter { !$0.name.hasPrefix(".") } }
        }
        entries.sort { $0.name < $1.name }
        if st.has("-t") { entries.sort { $0.mtime.minutes != $1.mtime.minutes ? $0.mtime.minutes > $1.mtime.minutes : $0.name < $1.name } }
        else if st.has("-S") { entries.sort { $0.size != $1.size ? $0.size > $1.size : $0.name < $1.name } }
        if st.has("-r") { entries.reverse() }
        func label(_ e: Node) -> String {
            guard st.has("-F") else { return e.name }
            return e.name + (e.isDirectory ? "/" : e.mode.contains("x") ? "*" : "")
        }
        var out: [String]
        if st.has("-l") {
            let human = st.has("-h")
            let sizes = entries.map { human ? humanSize($0.size) : String($0.size) }
            let lw = max(entries.map { String($0.links).count }.max() ?? 1, 1)
            let sw = max(sizes.map(\.count).max() ?? 1, 1)
            out = entries.enumerated().map { i, e in
                "\(e.isDirectory ? "d" : "-")\(e.mode)  \(pad(String(e.links), lw)) \(e.owner)  \(e.group)  \(pad(sizes[i], sw)) \(formatDate(e.mtime)) \(label(e))"
            }
            if isDir {
                let total = entries.reduce(0) { $0 + ($1.isDirectory ? 0 : ($1.size + 4095) / 4096 * 8) }
                out.insert("total \(total)", at: 0)
            }
        } else if st.has("-1") || !toTerminal {
            out = entries.map(label)
        } else {
            let names = entries.map(label)
            let w = (names.map(\.count).max() ?? 1) + 2
            let cols = max(1, 72 / w)
            let rows = (names.count + cols - 1) / cols
            out = []
            for r in 0..<rows {
                var line = ""
                for c in 0..<cols where c * rows + r < names.count {
                    let n = names[c * rows + r]
                    line += n + String(repeating: " ", count: max(0, w - n.count))
                }
                while line.hasSuffix(" ") { line.removeLast() }
                out.append(line)
            }
        }
        var r = ok(st, out)
        r.note = expanded
        return r
    }

    private static func cat(_ st: CommandExplainer.Stage, _ stdin: [String]?) -> StageResult {
        if let bad = usedOutside(st, ["-n"]) { return notYet(bad, st) }
        let i = lines(st, stdin, argVals(st).filter { $0 != "-" })
        if let early = i.early { return early }
        var out = i.lines
        let from = Array(out.indices)
        if st.has("-n") { out = out.enumerated().map { "\(pad(String($0.offset + 1), 6))\t\($0.element)" } }
        return ok(st, out, from: from)
    }

    private static func headTail(_ st: CommandExplainer.Stage, _ stdin: [String]?, head: Bool) -> StageResult {
        if let bad = usedOutside(st, head ? ["-n"] : ["-n", "-r"]) { return notYet(bad, st) }
        let i = lines(st, stdin, argVals(st))
        if let early = i.early { return early }
        var nraw = st.value("-n")
        if let n = nraw, let inner = CommandExplainer.placeholderName(n) { nraw = inner }
        // To `tail`, `-n -3` is the last three, the same as `-n 3`.
        if !head, let n = nraw, isMatch("^-[0-9]+$", n) { nraw = String(n.dropFirst()) }
        var idx = Array(i.lines.indices)
        if head {
            if let n = nraw, !isMatch("^[0-9]+$", n) { return invalid("The count “\(n)” is not a number.", st) }
            idx = Array(idx.prefix(nraw.flatMap { Int($0) } ?? 10))
        } else {
            let rev = st.has("-r")
            if let n = nraw, isMatch("^\\+[0-9]+$", n) { idx = Array(idx.dropFirst(max(0, (Int(n.dropFirst()) ?? 1) - 1))) }
            else if let n = nraw, !isMatch("^[0-9]+$", n) { return invalid("The count “\(n)” is not a number.", st) }
            else if !(rev && nraw == nil) {
                let n = nraw.flatMap { Int($0) } ?? 10
                idx = n == 0 ? [] : Array(idx.suffix(n))
            }
            if rev { idx.reverse() }
        }
        return ok(st, idx.map { i.lines[$0] }, from: idx)
    }

    private static func firstBytes(_ st: CommandExplainer.Stage, _ stdin: [String]?) -> StageResult {
        if let bad = usedOutside(st, ["-c"]) { return notYet(bad, st) }
        guard let count = st.value("-c").flatMap({ Int(within(st, $0)) }), count >= 0 else { return invalid("-c needs a number.", st) }
        let i = lines(st, stdin, argVals(st))
        if let early = i.early { var e = early; e.from = nil; return e }
        return ok(st, String(i.lines.joined(separator: "\n").prefix(count)).components(separatedBy: "\n"))
    }

    private static func follow(_ st: CommandExplainer.Stage, _ stdin: [String]?) -> StageResult {
        var plain = st
        plain.uses.removeAll { $0.entry.names.contains("-f") || $0.entry.names.contains("-F") }
        var r = headTail(plain, stdin, head: false)
        if r.status == .ok { r.note = "It then keeps running, printing new lines as they are added, until ⌃C." }
        return r
    }

    private static func wc(_ st: CommandExplainer.Stage, _ stdin: [String]?) -> StageResult {
        if let bad = usedOutside(st, ["-l", "-w", "-c", "-m"]) { return notYet(bad, st) }
        let files = argVals(st)
        let i = lines(st, stdin, files)
        if let early = i.early { var e = early; e.from = nil; return e }
        let raw = i.lines
        let joined = raw.joined(separator: "\n")
        let body = raw.isEmpty ? "" : joined + "\n"
        let counts: [String: Int] = [
            "l": raw.count,
            "w": raw.joined(separator: " ").split(whereSeparator: { $0 == " " || $0 == "\t" || $0 == "\n" }).count,
            "c": utf8Size(joined),
            "m": body.count,
        ]
        var sel: [String] = []
        if st.has("-l") { sel.append("l") }
        if st.has("-w") { sel.append("w") }
        if st.has("-c") { sel.append("c") }
        if st.has("-m") { sel.append("m") }
        let use = sel.isEmpty ? ["l", "w", "c"] : sel
        let line = use.map { pad(String(counts[$0] ?? 0), 8) }.joined() + (i.source == "file" && !files.isEmpty ? " " + files[0] : "")
        var r = ok(st, [line])
        r.consumesAll = true
        return r
    }

    private struct SortKey { var from: Int; var to: Int?; var n: Bool; var r: Bool; var f: Bool; var h: Bool; var whole = false }

    private static func sort(_ st: CommandExplainer.Stage, _ stdin: [String]?) -> StageResult {
        if let bad = usedOutside(st, ["-n", "-r", "-u", "-k", "-t", "-f", "-h", "-b"]) { return notYet(bad, st) }
        let i = lines(st, stdin, argVals(st))
        if let early = i.early { var e = early; e.from = nil; return e }
        var keys: [SortKey] = []
        for u in st.uses where u.entry.names.contains("-k") {
            let k = u.value ?? ""
            guard let m = groups("^([0-9]+)(?:,([0-9]+))?([nrfhb]*)(?:,([0-9]+))?$", k), let from = m[1].flatMap({ Int($0) }) else {
                return unsupported("The key “\(k)” is not simulated yet, so the preview stops here.", st)
            }
            let flags = m[3] ?? ""
            keys.append(SortKey(from: from, to: m[2].flatMap { Int($0) }, n: flags.contains("n"), r: flags.contains("r"), f: flags.contains("f"), h: flags.contains("h")))
        }
        let sep = st.value("-t")
        let gN = st.has("-n"), gR = st.has("-r"), gF = st.has("-f"), gH = st.has("-h")
        func keyText(_ line: String, _ k: SortKey) -> String {
            let f = fields(line, separator: sep)
            let lo = max(0, k.from - 1)
            let hi = min(f.count, k.to ?? f.count)
            return lo < hi ? f[lo..<hi].joined(separator: sep ?? " ") : ""
        }
        let defs = keys.isEmpty ? [SortKey(from: 0, to: 0, n: gN, r: false, f: gF, h: gH, whole: true)] : keys
        func cmpKey(_ a: String, _ b: String) -> Double {
            for k in defs {
                var ka = k.whole ? a : keyText(a, k), kb = k.whole ? b : keyText(b, k)
                var c: Double
                if k.n || (!keys.isEmpty && gN && !k.h) { c = numKey(ka) - numKey(kb) }
                else if k.h || (!keys.isEmpty && gH) { c = humanKey(ka) - humanKey(kb) }
                else {
                    if k.f || gF { ka = ka.lowercased(); kb = kb.lowercased() }
                    c = ka < kb ? -1 : ka > kb ? 1 : 0
                }
                if k.r { c = -c }
                if c != 0 { return c }
            }
            return 0
        }
        let src = i.lines
        var order = Array(src.indices)
        order.sort { a, b in
            let c = cmpKey(src[a], src[b])
            let r = gR ? -c : c
            if r != 0 { return r < 0 }
            let s: Double = src[a] < src[b] ? -1 : src[a] > src[b] ? 1 : 0
            let t = gR ? -s : s
            if t != 0 { return t < 0 }
            return a < b
        }
        if st.has("-u") {
            var keep: [Int] = []
            for (p, idx) in order.enumerated() where p == 0 || cmpKey(src[order[p - 1]], src[idx]) != 0 { keep.append(idx) }
            order = keep
        }
        var r = ok(st, order.map { src[$0] }, from: order)
        r.reorders = true
        return r
    }

    private static func uniq(_ st: CommandExplainer.Stage, _ stdin: [String]?) -> StageResult {
        if let bad = usedOutside(st, ["-c", "-d", "-u"]) { return notYet(bad, st) }
        let i = lines(st, stdin, Array(argVals(st).prefix(1)))
        if let early = i.early { var e = early; e.from = nil; return e }
        var runs: [(line: String, n: Int, first: Int)] = []
        for (idx, l) in i.lines.enumerated() {
            if let last = runs.last, last.line == l { runs[runs.count - 1].n += 1 } else { runs.append((l, 1, idx)) }
        }
        var sel = runs
        if st.has("-d") { sel = runs.filter { $0.n > 1 } } else if st.has("-u") { sel = runs.filter { $0.n == 1 } }
        let out = sel.map { st.has("-c") ? "\(pad(String($0.n), 4)) \($0.line)" : $0.line }
        return ok(st, out, from: sel.map(\.first))
    }

    private static func cut(_ st: CommandExplainer.Stage, _ stdin: [String]?) -> StageResult {
        if let bad = usedOutside(st, ["-d", "-f", "-c", "-s"]) { return notYet(bad, st) }
        let f = st.value("-f"), c = st.value("-c")
        guard let typed = f ?? c else { return unsupported("Give -f (fields) or -c (characters) to preview cut.", st) }
        let spec = within(st, typed)
        let i = lines(st, stdin, argVals(st))
        if let early = i.early { var e = early; e.from = nil; return e }
        var parts: [(Int, Int)] = []
        for p in spec.components(separatedBy: ",") {
            guard let m = groups("^([0-9]*)-?([0-9]*)$", p) else { return unsupported("The list “\(spec)” is not simulated yet.", st) }
            let a = m[1].flatMap { Int($0) } ?? 1
            let b = p.contains("-") ? (m[2].flatMap { Int($0) } ?? Int.max) : a
            parts.append((a, b))
        }
        func inList(_ n: Int) -> Bool { parts.contains { n >= $0.0 && n <= $0.1 } }
        let d = st.value("-d") ?? "\t"
        // -s drops the lines that have no separator, instead of passing them through whole.
        let rows = st.has("-s") && c == nil ? i.lines.filter { $0.contains(d) } : i.lines
        let out = rows.map { line -> String in
            if c != nil { return String(line.enumerated().filter { inList($0.offset + 1) }.map(\.element)) }
            if !line.contains(d) { return line }
            return line.components(separatedBy: d).enumerated().filter { inList($0.offset + 1) }.map(\.element).joined(separator: d)
        }
        return ok(st, out, from: Array(out.indices))
    }

    private static func grep(_ st: CommandExplainer.Stage, _ stdin: [String]?) -> StageResult {
        if let bad = usedOutside(st, ["-i", "-v", "-n", "-c", "-w", "-o", "-E", "-F", "-e", "-l", "-h", "-H", "-r", "-R", "-A", "-B", "-C", "--include=", "--line-buffered"]) { return notYet(bad, st) }
        let args = argVals(st)
        var pattern = st.value("-e")
        var files = args
        if pattern == nil { pattern = args.first; files = Array(args.dropFirst()) }
        guard var p = pattern else { return StageResult(status: .waiting, stage: st, message: "grep needs a pattern to look for.") }
        p = within(st, p)
        if st.has("-r", "-R") {
            guard let re = patternRegex(p, extended: st.has("-E"), fixed: st.has("-F"), ignoreCase: st.has("-i"), word: st.has("-w")) else {
                return invalid("“\(p)” is not a pattern this preview can read.", st)
            }
            return grepTree(st, re, start: files.first ?? ".")
        }
        let i = lines(st, stdin, files)
        if var early = i.early {
            if let e = early.err.first { early.err = ["grep: " + (e.hasPrefix("grep: ") ? String(e.dropFirst(6)) : e)] }
            return early
        }
        guard let re = patternRegex(p, extended: st.has("-E"), fixed: st.has("-F"), ignoreCase: st.has("-i"), word: st.has("-w")) else {
            return invalid("“\(p)” is not a pattern this preview can read.", st)
        }
        let inv = st.has("-v")
        let deadline = Date(timeIntervalSinceNow: 0.2)
        var found: [Bool] = []
        for line in i.lines {
            guard let match = search(re, line, until: deadline) else { return invalid("That pattern takes too long to preview.", st) }
            found.append(match)
        }
        let hits = i.lines.indices.filter { found[$0] != inv }
        if st.has("-c") { var r = ok(st, [String(hits.count)]); r.consumesAll = true; return r }
        if st.has("-l") { var r = ok(st, hits.isEmpty ? [] : [i.name ?? "(standard input)"]); r.consumesAll = true; return r }
        if st.has("-o") && !inv {
            var out: [String] = [], from: [Int] = []
            for h in hits {
                let ns = i.lines[h] as NSString
                for m in re.matches(in: i.lines[h], range: NSRange(location: 0, length: ns.length)) { out.append(ns.substring(with: m.range)); from.append(h) }
            }
            return ok(st, out, from: from)
        }
        let after = Int(st.value("-A") ?? st.value("-C").map { within(st, $0) } ?? "") ?? 0
        let before = Int(st.value("-B") ?? st.value("-C").map { within(st, $0) } ?? "") ?? 0
        if after > 0 || before > 0 {
            let a = min(max(after, 0), i.lines.count), b = min(max(before, 0), i.lines.count)
            let shown = i.lines.indices.filter { n in hits.contains { n >= $0 - b && n <= $0 + a } }
            return ok(st, shown.map { (st.has("-n") ? "\($0 + 1)\(hits.contains($0) ? ":" : "-")" : "") + i.lines[$0] }, from: shown)
        }
        return ok(st, hits.map { (st.has("-n") ? "\($0 + 1):" : "") + i.lines[$0] }, from: hits)
    }

    /// `grep -r`: every text file under a folder.
    private static func grepTree(_ st: CommandExplainer.Stage, _ re: NSRegularExpression, start: String) -> StageResult {
        guard let root = node(at: start) else { var r = ok(st, [], from: []); r.err = ["grep: \(start): No such file or directory"]; return r }
        let only = st.value("--include=").map { within(st, $0).replacingOccurrences(of: "*", with: "") }
        var out: [String] = []
        func walk(_ n: Node, _ path: String) {
            if n.isDirectory {
                var base = path
                if base.hasSuffix("/") { base.removeLast() }
                for child in n.children.sorted(by: { $0.name < $1.name }) { walk(child, "\(base)/\(child.name)") }
                return
            }
            if let only, !n.name.hasSuffix(only) { return }
            guard let content = n.content else { return }
            let found = content.components(separatedBy: "\n").enumerated().filter { test(re, $0.element) != st.has("-v") }
            if found.isEmpty { return }
            if st.has("-l") { out.append(path); return }
            out += found.map { "\(path):" + (st.has("-n") ? "\($0.offset + 1):" : "") + $0.element }
        }
        walk(root, start)
        var r = ok(st, out)
        if out.isEmpty { r.note = "Nothing in the made-up folder matches." }
        return r
    }

    /// The tests the preview works out, and the flags that change nothing about which files match.
    private static let findTests = ["-name", "-iname", "-type", "-size", "-mtime", "-mmin", "-empty", "-newer"]
    private static let findHarmless = ["-maxdepth", "-mindepth", "-print", "-print0", "-delete", "-depth", "-d", "-x", "-xdev", "-s", "-L", "-H", "-P", "-E", "-X"]

    private static func find(_ st: CommandExplainer.Stage) -> StageResult {
        if let run = findExec(st) { return run }
        // Dropping a test would make -delete take more than the real command does.
        if st.has("-delete") {
            let allowed = findTests + findHarmless
            let odd = st.uses.first { !$0.entry.names.contains(where: allowed.contains) }?.typed
                ?? st.unknown.first?.value ?? st.positional.first { ["!", "(", ")", "\\(", "\\)"].contains($0.value) }?.value
            if let odd { return invalid("Nothing is drawn: which files -delete removes depends on \(odd), which the preview does not work out.", st) }
        }
        if let bad = usedOutside(st, findTests + ["-maxdepth", "-mindepth", "-print", "-print0", "-delete"]) { return notYet(bad, st) }
        // Every folder named before the first test is searched.
        let expression = (st.uses.filter { $0.entry.names.contains { findTests.contains($0) || ["-maxdepth", "-mindepth", "-print", "-print0", "-delete"].contains($0) } }.map(\.start)).min() ?? Int.max
        var starts = st.positional.filter { $0.start < expression }.map { phValue(st, $0) }
        if starts.isEmpty { starts = ["."] }
        func compare(_ value: Int, _ test: String, _ number: String) -> Bool {
            guard let n = Int(number) else { return true }
            return test.hasPrefix("+") ? value > n : test.hasPrefix("-") ? value < n : value == n
        }
        // Every test must pass, repeated ones included.
        var tests: [(Node) -> Bool] = []
        var lastTest = (name: "", start: -1)
        for use in st.uses {
            guard let test = use.entry.names.first(where: findTests.contains) else { continue }
            lastTest = (test, use.start)
            let value = use.value.map { within(st, $0) } ?? ""
            switch test {
            case "-name", "-iname":
                var src = "^"
                for ch in value.replacingOccurrences(of: "\\*{2,}", with: "*", options: .regularExpression) {
                    if ch == "*" { src += ".*" } else if ch == "?" { src += "." }
                    else { if ".+^${}()|\\[]".contains(ch) { src += "\\" }; src.append(ch) }
                }
                guard let re = regex(src + "$", ignoreCase: test == "-iname") else { return unsupported("That name pattern is not simulated yet.", st) }
                tests.append { self.test(re, $0.name) }
            case "-type":
                if !["f", "d"].contains(value) { return invalid("-type \(value) is not simulated yet.", st) }
                tests.append { (value == "d") == $0.isDirectory }
            case "-size":
                let units = ["c": 1, "k": 1024, "M": 1_048_576, "G": 1_073_741_824]
                let unit = units[String(value.suffix(1))] ?? 512
                tests.append { compare($0.size / unit, value, value.filter(\.isNumber)) }
            case "-mtime":
                tests.append { compare((now.minutes - $0.mtime.minutes) / (24 * 60), value, value.filter(\.isNumber)) }
            case "-mmin":
                tests.append { compare(now.minutes - $0.mtime.minutes, value, value.filter(\.isNumber)) }
            case "-newer":
                if isOutside(value) { return invalid("The preview only has its made-up folder, so it cannot look at \(value).", st) }
                guard let other = node(at: value) else {
                    var r = ok(st, [], from: []); r.err = ["find: \(value): No such file or directory"]; return r
                }
                tests.append { $0.mtime.minutes > other.mtime.minutes }
            default:
                tests.append { $0.isDirectory ? $0.children.isEmpty : $0.size == 0 }
            }
        }
        if let delete = st.uses.first(where: { $0.entry.names.contains("-delete") }), delete.start < lastTest.start {
            return invalid("Nothing is drawn: -delete comes before \(lastTest.name), so it deletes what it reaches before that test is looked at. Put -delete last.", st)
        }
        let maxDepth = st.value("-maxdepth").flatMap { Int($0) } ?? Int.max
        let minDepth = st.value("-mindepth").flatMap { Int($0) } ?? 0
        var out: [String] = [], missing: [String] = []
        func walk(_ n: Node, _ path: String, _ depth: Int) {
            if depth >= minDepth && tests.allSatisfy({ $0(n) }) { out.append(path) }
            if depth < maxDepth {
                var base = path
                if base.hasSuffix("/") { base.removeLast() }
                for c in n.children.sorted(by: { $0.name < $1.name }) { walk(c, "\(base)/\(c.name)", depth + 1) }
            }
        }
        for start in starts {
            if let root = node(at: start) { walk(root, start, 0) }
            else { missing.append("find: \(start): No such file or directory") }
        }
        if st.has("-delete") {
            var r = ok(st, [])
            r.err = missing
            r.change = deletion(of: out)
            r.note = out.isEmpty ? "Nothing matches, so nothing is deleted." : "-delete removes every match without asking."
            return r
        }
        var r = ok(st, out)
        r.err = missing
        r.note = st.has("-print0") ? "-print0 ends each name with a NUL byte; they are shown one to a line."
            : "Real find lists in the folder’s own order, which can differ from this."
        return r
    }

    /// `find … -exec cmd {} ;`: the search, and what would be done to each match. Nil without -exec.
    private static func findExec(_ st: CommandExplainer.Stage) -> StageResult? {
        let words = arguments(st)
        guard let at = words.firstIndex(where: { ["-exec", "-execdir", "-ok", "-okdir"].contains($0.value) }) else { return nil }
        let end = words[(at + 1)...].firstIndex { [";", "\\;", "+"].contains($0.value) } ?? words.count
        let command = words[(at + 1)..<end].map(\.value)
        let inside = words[at].start...words[min(end, words.count - 1)].end
        var search = st
        search.uses.removeAll { inside.contains($0.start) }
        search.unknown.removeAll { inside.contains($0.start) }
        search.positional.removeAll { inside.contains($0.start) }
        search.words.removeAll { inside.contains($0.start) }
        let found = find(search)
        guard found.status == .ok, found.err.isEmpty, let program = command.first else { return found }
        let asks = words[at].value.hasPrefix("-ok")
        if program == "rm" {
            let recursive = command.dropFirst().contains { $0.hasPrefix("-") && ($0.contains("r") || $0.contains("R")) }
            var r = ok(st, [])
            r.change = deletion(of: found.out, recursive: recursive)
            r.note = "find runs rm on every match." + (asks ? " It asks first; this shows what happens if you answer y." : "")
            return r
        }
        if let example = sample(st) { return example }
        var r = ok(st, [])
        r.sink = "(find would run `\(command.joined(separator: " "))` on each of \(plural(found.out.count, "match")); nothing is run here)"
            .replacingOccurrences(of: "matchs", with: "matches")
        return r
    }

    private static func echo(_ st: CommandExplainer.Stage) -> StageResult {
        if let bad = usedOutside(st, ["-n"]) { return unsupported("\(bad) is not simulated yet.", st) }
        // `$?` is a variable, not a wildcard.
        if st.positional.contains(where: { !$0.quoted && !$0.value.contains("$") && (isWildcard($0.value) || braces($0.value).count > 1) }) {
            let words = st.positional.map { ShellWord(value: phValue(st, $0), quoted: $0.quoted) }
            let place = scene(reading: words.filter { isWildcard($0.value) })
            let expansion = expand(words, command: "echo", in: place.root)
            if let error = expansion.error { var r = ok(st, [], from: []); r.err = [error]; return r }
            var r = ok(st, [expansion.words.joined(separator: " ")])
            r.note = expansion.notes.joined(separator: " ")
            return r
        }
        // Nothing on the line has failed, so the last command's status is 0.
        return ok(st, [argVals(st).map { $0.replacingOccurrences(of: "$?", with: "0") }.joined(separator: " ")])
    }

    // MARK: date

    private static let dayNames = ["Sunday", "Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday"]
    private static let monthFull = ["January", "February", "March", "April", "May", "June", "July", "August", "September", "October", "November", "December"]
    /// The made-up clock's zone, eight hours behind UTC.
    private static let clockZone = TimeZone(secondsFromGMT: -8 * 3600) ?? TimeZone(secondsFromGMT: 0)!
    private static let utcZone = TimeZone(secondsFromGMT: 0)!

    /// The made-up moment `date` shows: Monday, January 1, 1990, 08:00:00. It is not the
    /// folder's `now`, so the `ls` dates are unaffected.
    private static var clockDate: Date { stampDate(Stamp(1, 1, 8, 0, year: 1990), seconds: 0) }

    private static func stampDate(_ s: Stamp, seconds: Int = 0) -> Date {
        Date(timeIntervalSince1970: TimeInterval(s.minutes * 60 + seconds + 8 * 3600))
    }

    private static func calendar(_ tz: TimeZone) -> Calendar {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = tz
        return cal
    }

    private static func zoneLabel(_ tz: TimeZone, _ d: Date) -> String {
        if tz.secondsFromGMT(for: d) == 0 && (tz.identifier == "GMT" || tz.identifier == "UTC" || tz.abbreviation(for: d) == "GMT") { return "UTC" }
        if tz.identifier == clockZone.identifier { return "PST" }
        return tz.abbreviation(for: d) ?? "UTC"
    }

    private static func offsetText(_ tz: TimeZone, _ d: Date, colon: Bool) -> String {
        let off = tz.secondsFromGMT(for: d)
        let a = abs(off)
        return (off < 0 ? "-" : "+") + String(format: colon ? "%02d:%02d" : "%02d%02d", a / 3600, a % 3600 / 60)
    }

    /// strftime for the conversions people use; nil when one is not modelled.
    private static func strftime(_ fmt: String, _ d: Date, _ tz: TimeZone) -> String? {
        let cal = calendar(tz)
        let c = cal.dateComponents([.year, .month, .day, .hour, .minute, .second, .weekday], from: d)
        guard let y = c.year, let mo = c.month, let day = c.day, let h = c.hour, let mi = c.minute, let s = c.second, let wk = c.weekday else { return nil }
        let wd = wk - 1
        let doy = cal.ordinality(of: .day, in: .year, for: d) ?? 1
        let h12 = h % 12 == 0 ? 12 : h % 12
        func z2(_ n: Int) -> String { String(format: "%02d", n) }
        func s2(_ n: Int) -> String { String(format: "%2d", n) }
        var out = ""
        var it = fmt.makeIterator()
        while let ch = it.next() {
            guard ch == "%" else { out.append(ch); continue }
            guard let f = it.next() else { out.append("%"); break }
            switch f {
            case "Y": out += String(y)
            case "C": out += z2(y / 100)
            case "y": out += z2(y % 100)
            case "m": out += z2(mo)
            case "d": out += z2(day)
            case "e": out += s2(day)
            case "j": out += String(format: "%03d", doy)
            case "H": out += z2(h)
            case "k": out += s2(h)
            case "I": out += z2(h12)
            case "l": out += s2(h12)
            case "M": out += z2(mi)
            case "S": out += z2(s)
            case "p": out += h < 12 ? "AM" : "PM"
            case "a": out += String(dayNames[wd].prefix(3))
            case "A": out += dayNames[wd]
            case "b", "h": out += months[mo - 1]
            case "B": out += monthFull[mo - 1]
            case "u": out += String(wd == 0 ? 7 : wd)
            case "w": out += String(wd)
            case "U": out += z2((doy - 1 + 7 - wd) / 7)
            case "W": out += z2((doy - 1 + 7 - (wd + 6) % 7) / 7)
            case "s": out += String(Int(d.timeIntervalSince1970))
            case "z": out += offsetText(tz, d, colon: false)
            case "Z": out += zoneLabel(tz, d)
            case "n": out += "\n"
            case "t": out += "\t"
            case "%": out += "%"
            case "c": out += strftime("%a %b %e %H:%M:%S %Y", d, tz) ?? ""
            case "D", "x": out += strftime("%m/%d/%y", d, tz) ?? ""
            case "F": out += strftime("%Y-%m-%d", d, tz) ?? ""
            case "T", "X": out += strftime("%H:%M:%S", d, tz) ?? ""
            case "R": out += strftime("%H:%M", d, tz) ?? ""
            case "r": out += strftime("%I:%M:%S %p", d, tz) ?? ""
            default: return nil
            }
        }
        return out
    }

    /// One `-v` adjustment: `+1d`, `-2H`, `1m` (set), `+fri`, `-fri`, `jan`.
    private static func adjusted(_ d: Date, _ spec: String, _ tz: TimeZone) -> Date? {
        let cal = calendar(tz)
        var c = cal.dateComponents([.year, .month, .day, .hour, .minute, .second, .weekday], from: d)
        if let g = groups("^([+-]?)([0-9]+)([ymwdHMS])$", spec), let sign = g[1], let digits = g[2], let unit = g[3], let n = Int(digits) {
            let set = sign.isEmpty
            let delta = sign == "-" ? -n : n
            switch unit {
            case "y": c.year = set ? n : (c.year ?? 0) + delta
            case "m": c.month = set ? n : (c.month ?? 0) + delta
            case "d": c.day = set ? n : (c.day ?? 0) + delta
            case "H": c.hour = set ? n : (c.hour ?? 0) + delta
            case "M": c.minute = set ? n : (c.minute ?? 0) + delta
            case "S": c.second = set ? n : (c.second ?? 0) + delta
            default:
                if set { return nil }
                c.day = (c.day ?? 0) + 7 * delta
            }
            c.weekday = nil
            return cal.date(from: c)
        }
        if let g = groups("^([+-]?)([A-Za-z]{3,})$", spec), let sign = g[1], let word = g[2]?.lowercased() {
            if let target = dayNames.firstIndex(where: { $0.lowercased() == word || $0.lowercased().hasPrefix(word) && word.count >= 3 }) {
                let wd = (c.weekday ?? 1) - 1
                var step = sign == "-" ? (wd - target + 7) % 7 : (target - wd + 7) % 7
                if step == 0 { step = 7 }
                c.day = (c.day ?? 0) + (sign == "-" ? -step : step)
                c.weekday = nil
                return cal.date(from: c)
            }
            if let m = monthFull.firstIndex(where: { $0.lowercased() == word || $0.lowercased().hasPrefix(word) && word.count >= 3 }) {
                c.month = m + 1
                c.weekday = nil
                return cal.date(from: c)
            }
        }
        return nil
    }

    /// strptime for the common conversions. Fields left out take the current time, as on a Mac.
    private static func strptime(_ text: String, _ format: String, base: Date, _ tz: TimeZone) -> Date? {
        let cal = calendar(tz)
        let b = cal.dateComponents([.year, .month, .day, .hour, .minute, .second], from: base)
        var y = b.year ?? 2026, mo = b.month ?? 1, day = b.day ?? 1, h = b.hour ?? 0, mi = b.minute ?? 0, s = b.second ?? 0
        var pm: Bool?
        var epoch: Int?
        let fmt = Array(format.replacingOccurrences(of: "%T", with: "%H:%M:%S").replacingOccurrences(of: "%F", with: "%Y-%m-%d")
            .replacingOccurrences(of: "%D", with: "%m/%d/%y").replacingOccurrences(of: "%R", with: "%H:%M"))
        let src = Array(text)
        var i = 0, k = 0
        func number(_ maxDigits: Int) -> Int? {
            var j = i
            while j < src.count, j - i < maxDigits, src[j].isNumber { j += 1 }
            guard j > i, let n = Int(String(src[i..<j])) else { return nil }
            i = j
            return n
        }
        func name(_ list: [String]) -> Int? {
            let rest = String(src[i...]).lowercased()
            for (idx, full) in list.enumerated() {
                for cand in [full.lowercased(), String(full.lowercased().prefix(3))] where rest.hasPrefix(cand) {
                    i += cand.count
                    return idx
                }
            }
            return nil
        }
        while k < fmt.count {
            let ch = fmt[k]
            if ch.isWhitespace {
                while i < src.count, src[i].isWhitespace { i += 1 }
                k += 1
                continue
            }
            guard ch == "%", k + 1 < fmt.count else {
                guard i < src.count, src[i] == ch else { return nil }
                i += 1; k += 1
                continue
            }
            let f = fmt[k + 1]
            k += 2
            switch f {
            case "Y": guard let n = number(4) else { return nil }; y = n
            case "y": guard let n = number(2) else { return nil }; y = n < 69 ? 2000 + n : 1900 + n
            case "m": guard let n = number(2), (1...12).contains(n) else { return nil }; mo = n
            case "d", "e":
                while i < src.count, src[i] == " " { i += 1 }
                guard let n = number(2), (1...31).contains(n) else { return nil }; day = n
            case "H": guard let n = number(2), n < 24 else { return nil }; h = n
            case "I": guard let n = number(2), (1...12).contains(n) else { return nil }; h = n % 12
            case "M": guard let n = number(2), n < 60 else { return nil }; mi = n
            case "S": guard let n = number(2), n < 61 else { return nil }; s = min(n, 59)
            case "p":
                let rest = String(src[i...]).lowercased()
                if rest.hasPrefix("am") { pm = false } else if rest.hasPrefix("pm") { pm = true } else { return nil }
                i += 2
            case "b", "B", "h": guard let n = name(monthFull) else { return nil }; mo = n + 1
            case "a", "A": guard name(dayNames) != nil else { return nil }
            case "s": guard let n = number(12) else { return nil }; epoch = n
            case "z":
                guard i < src.count, src[i] == "+" || src[i] == "-" else { return nil }
                i += 1
                _ = number(4)
            case "Z": while i < src.count, src[i].isLetter { i += 1 }
            case "%": guard i < src.count, src[i] == "%" else { return nil }; i += 1
            default: return nil
            }
        }
        guard i == src.count else { return nil }
        if let epoch { return Date(timeIntervalSince1970: TimeInterval(epoch)) }
        if let pm, pm { h = h % 12 + 12 }
        var c = DateComponents()
        c.year = y; c.month = mo; c.day = day; c.hour = h; c.minute = mi; c.second = s
        return cal.date(from: c)
    }

    /// The set form, `[[[[[cc]yy]mm]dd]HH]MM[.SS]`, read from the right.
    private static func setForm(_ text: String, base: Date, _ tz: TimeZone) -> Date? {
        let parts = text.components(separatedBy: ".")
        guard parts.count <= 2, let digits = parts.first, digits.allSatisfy({ $0.isNumber }), [2, 4, 6, 8, 10, 12].contains(digits.count) else { return nil }
        let cal = calendar(tz)
        let b = cal.dateComponents([.year, .month, .day, .hour, .minute], from: base)
        var rest = Array(digits)
        func take(_ n: Int) -> Int? {
            guard rest.count >= n else { return nil }
            let v = Int(String(rest.suffix(n)))
            rest.removeLast(n)
            return v
        }
        var c = DateComponents()
        c.second = parts.count == 2 ? Int(parts[1]) ?? 0 : 0
        c.minute = take(2)
        c.hour = take(2) ?? b.hour
        c.day = take(2) ?? b.day
        c.month = take(2) ?? b.month
        if let yy = take(2) {
            let cc = take(2) ?? (yy < 69 ? 20 : 19)
            c.year = cc * 100 + yy
        } else { c.year = b.year }
        if let m = c.month, !(1...12).contains(m) { return nil }
        return cal.date(from: c)
    }

    static func flagVal(_ st: CommandExplainer.Stage, _ v: String) -> String {
        CommandExplainer.placeholderName(v).map { phText(st, $0) } ?? v
    }

    private static func dateCmd(_ st: CommandExplainer.Stage) -> StageResult {
        if st.unknown.contains(where: { $0.value == "-d" || $0.value.hasPrefix("--date") }) {
            return unsupported("A Mac's date has no -d. Use -v to move a date (-v+1d) or -j -f to read one.", st)
        }
        if let bad = usedOutside(st, ["-f", "-I", "-j", "-n", "-R", "-r", "-u", "-v", "-z"]) { return notYet(bad, st) }

        var tz = clockZone
        if st.has("-u") { tz = utcZone }
        if let raw = st.value("-z") {
            let name = flagVal(st, raw)
            guard let z = TimeZone(identifier: name) ?? TimeZone(abbreviation: name) else { return unsupported("\(name) is not a time zone this preview knows.", st) }
            tz = z
        } else if !st.has("-u"), let a = st.assigns.first(where: { $0.value.hasPrefix("TZ=") }) {
            let name = String(a.value.dropFirst(3))
            guard let z = TimeZone(identifier: name) ?? TimeZone(abbreviation: name) else { return unsupported("\(name) is not a time zone this preview knows.", st) }
            tz = z
        }

        // A placeholder can sit inside a quoted format, as in "+{{%Y-%m-%d}}".
        let args = argVals(st).map { arg -> String in
            guard arg.contains("{{"), let re = regex("\\{\\{(.*?)\\}\\}") else { return arg }
            var out = arg
            for m in re.matches(in: arg, range: NSRange(location: 0, length: (arg as NSString).length)).reversed() {
                let inner = (arg as NSString).substring(with: m.range(at: 1))
                out = (out as NSString).replacingCharacters(in: m.range, with: phText(st, inner))
            }
            return out
        }
        let format = args.first { $0.hasPrefix("+") }.map { String($0.dropFirst()) }
        let rest = args.filter { !$0.hasPrefix("+") }
        var moment = clockDate
        var failure: String?

        if let r = st.value("-r") {
            let value = flagVal(st, r)
            if let secs = Int(value) { moment = Date(timeIntervalSince1970: TimeInterval(secs)) }
            else if let n = node(at: value) { moment = stampDate(n.mtime) }
            else {
                var e = ok(st, [])
                e.err = ["date: \(value): No such file or directory"]
                return e
            }
        } else if st.has("-f") {
            guard let fmt = st.value("-f") else { return StageResult(status: .waiting, stage: st, message: "-f needs the format the date is written in, such as \"%Y-%m-%d\".") }
            guard let text = rest.first else { return StageResult(status: .waiting, stage: st, message: "date -f needs the date to read, such as \"2024-01-31\".") }
            if let d = strptime(text, flagVal(st, fmt), base: moment, tz) { moment = d } else { failure = "date: illegal time format" }
        } else if let text = rest.first {
            if !st.has("-j") {
                return StageResult(status: .skipped, stage: st, message: "date with a new value sets the clock, which needs root and changes this Mac. Nothing is run. Add -j to see the date without setting it.", rejected: true)
            }
            if let d = setForm(text, base: moment, tz) { moment = d } else { failure = "date: illegal time format" }
        }
        if let failure {
            var e = ok(st, [])
            e.err = [failure, "usage: date [-jnRu] [-I[date|hours|minutes|seconds]] [-f input_fmt] [-r seconds | file] [-v[+|-]val[y|m|w|d|H|M|S]] [-z output_zone] [+output_fmt]"]
            return e
        }

        for use in st.uses where use.entry.names.contains("-v") {
            guard let spec = use.value else { return StageResult(status: .waiting, stage: st, message: "-v needs a change, such as +1d or -2H.") }
            guard let next = adjusted(moment, flagVal(st, spec), tz) else { return unsupported("-v \(spec) is not simulated yet. Try a form like +1d, -2H, 1m, or fri.", st) }
            moment = next
        }

        let text: String?
        if let format {
            text = strftime(format, moment, tz)
        } else if st.has("-R") {
            text = strftime("%a, %d %b %Y %H:%M:%S ", moment, tz).map { $0 + offsetText(tz, moment, colon: false) }
        } else if let typed = st.uses.first(where: { $0.entry.names.contains("-I") })?.typed {
            let unit = String(typed.dropFirst(2))
            let day = strftime("%Y-%m-%d", moment, tz) ?? ""
            let off = offsetText(tz, moment, colon: true)
            switch unit {
            case "", "date": text = day
            case "hours": text = day + (strftime("T%H", moment, tz) ?? "") + off
            case "minutes": text = day + (strftime("T%H:%M", moment, tz) ?? "") + off
            case "seconds": text = day + (strftime("T%H:%M:%S", moment, tz) ?? "") + off
            case "ns": text = day + (strftime("T%H:%M:%S", moment, tz) ?? "") + ",000000000" + off
            default: return notYet(typed, st)
            }
        } else {
            text = strftime("%a %b %e %H:%M:%S %Z %Y", moment, tz)
        }
        guard let text else {
            return unsupported("One of the % codes in that format is not simulated yet, so the preview stops here.", st)
        }
        var r = ok(st, text.components(separatedBy: "\n"))
        if !st.has("-r") && !st.has("-f") {
            r.note = "The preview uses a made-up clock, Mon Jan 1 1990, 8:00 AM PST. The real command prints the time you run it."
        }
        return r
    }

    private static func sed(_ st: CommandExplainer.Stage, _ stdin: [String]?) -> StageResult {
        let bad = usedOutside(st, ["-n", "-E", "-r", "-e"])
        if st.has("-i", "-I") { return sedInPlace(st) }
        if let bad { return notYet(bad, st) }
        let args = argVals(st)
        var scripts = st.uses.filter { $0.entry.names.contains("-e") }.compactMap(\.value)
        var files = args
        if scripts.isEmpty {
            guard let first = st.positional.first?.value else { return StageResult(status: .waiting, stage: st, message: "sed needs an edit to apply, such as 's/old/new/g'.") }
            scripts = [first]
            files = Array(args.dropFirst())
        }
        let quiet = st.has("-n")
        // With -n, what each edit prints cannot be fed to the next.
        if quiet && scripts.count > 1 { return invalid("-n with several edits is not simulated yet.", st) }
        let i = lines(st, stdin, files)
        if let early = i.early { var e = early; e.from = nil; return e }
        var out = i.lines
        var from = Array(out.indices)
        for typed in scripts {
            let script = within(st, typed)
            guard let edited = sedEdit(script, out, quiet: quiet, extended: st.has("-E", "-r")) else {
                return unsupported("The edit “\(script)” is not simulated yet. Substitutions, -n 'N,Mp' and deleting lines are.", st)
            }
            from = edited.map { from[$0.from] }
            out = edited.map(\.text)
        }
        return ok(st, out, from: from)
    }

    /// One edit over the lines: each line printed, with the line it came from. Nil when not simulated.
    private static func sedEdit(_ script: String, _ lines: [String], quiet: Bool, extended: Bool) -> [(text: String, from: Int)]? {
        let all = lines.enumerated().map { (text: $0.element, from: $0.offset) }
        func pattern(_ source: String, ignoreCase: Bool = false) -> NSRegularExpression? {
            patternRegex(source, extended: extended, fixed: false, ignoreCase: ignoreCase, word: false)
        }
        if let d = groups("^/(.*)/([dp])$", script), let source = d[1], let re = pattern(source) {
            if d[2] == "d" { return quiet ? [] : all.filter { !test(re, $0.text) } }
            return quiet ? all.filter { test(re, $0.text) } : nil
        }
        if let d = groups("^([0-9]+)(?:,([0-9]+))?([dp])$", script), let a = d[1].flatMap({ Int($0) }) {
            let b = d[2].flatMap { Int($0) } ?? a
            func inRange(_ i: Int) -> Bool { i + 1 >= a && i + 1 <= max(a, b) }
            if d[3] == "d" { return quiet ? [] : all.filter { !inRange($0.from) } }
            return quiet ? all.filter { inRange($0.from) } : nil
        }
        guard let sub = groups("^s(.)(.*?)\\1(.*?)\\1([gip]*)$", script) else { return nil }
        let flags = sub[4] ?? ""
        guard let re = pattern(sub[2] ?? "", ignoreCase: flags.contains("i")) else { return nil }
        var template = ""
        let rep = Array(sub[3] ?? "")
        var k = 0
        while k < rep.count {
            let ch = rep[k]
            if ch == "\\", k + 1 < rep.count, rep[k + 1].isNumber { template += "$" + String(rep[k + 1]); k += 2; continue }
            if ch == "&" { template += "$0" } else if ch == "$" || ch == "\\" { template += "\\" + String(ch) } else { template.append(ch) }
            k += 1
        }
        var out: [(text: String, from: Int)] = []
        for line in all {
            let ns = line.text as NSString
            let range = NSRange(location: 0, length: ns.length)
            var text = line.text
            let match = re.firstMatch(in: line.text, range: range)
            if let match {
                text = flags.contains("g") ? re.stringByReplacingMatches(in: line.text, range: range, withTemplate: template)
                    : ns.replacingCharacters(in: match.range, with: re.replacementString(for: match, in: line.text, offset: 0, template: template))
            }
            if !quiet { out.append((text, line.from)) }
            if flags.contains("p") && match != nil { out.append((text, line.from)) }
        }
        return out
    }

    /// `sed -i`: the file before and after, line by line.
    private static func sedInPlace(_ st: CommandExplainer.Stage) -> StageResult {
        var plain = st
        plain.uses.removeAll { $0.entry.names.contains("-i") || $0.entry.names.contains("-I") }
        let edited = sed(plain, nil)
        guard edited.status == .ok, edited.err.isEmpty, let name = argVals(plain).last,
              let original = node(at: name)?.content else {
            var r = edited
            if r.status == .waiting { r.message = "Name a file for sed -i to rewrite." }
            return r
        }
        let old = original.components(separatedBy: "\n")
        func rows(_ lines: [String], against other: [String], mark: Change.Row.Mark) -> [Change.Row] {
            lines.enumerated().map { i, line in
                let differs = i >= other.count || other[i] != line
                return Change.Row(branch: "", name: line, mark: differs ? mark : .same, note: nil)
            }
        }
        let count = zip(old, edited.out).filter { $0 != $1 }.count + abs(old.count - edited.out.count)
        let suffix = (st.value("-i", "-I") ?? "").trimmingCharacters(in: CharacterSet(charactersIn: "'\""))
        var summary = count == 0 ? "Nothing changes"
            : edited.out.isEmpty ? "the file is left empty"
            : edited.out.count < old.count ? "\(plural(old.count - edited.out.count, "line")) removed"
            : "\(plural(count, "line")) changed"
        if !suffix.isEmpty { summary += ", \(name)\(suffix) added" }
        var r = ok(st, [])
        r.change = Change(title: name, before: rows(old, against: edited.out, mark: .changed), after: rows(edited.out, against: old, mark: .changed),
                          summary: summary)
        r.note = suffix.isEmpty ? "-i rewrites the file itself. With '' as the suffix, no backup is kept."
            : "-i rewrites the file itself. The old contents are kept in \(name)\(suffix)."
        return r
    }

    private static func awk(_ st: CommandExplainer.Stage, _ stdin: [String]?) -> StageResult {
        if let bad = usedOutside(st, ["-F"]) { return notYet(bad, st) }
        let args = argVals(st)
        guard let typed = st.positional.first?.value else { return StageResult(status: .waiting, stage: st, message: "awk needs a program, such as '{print $1}'.") }
        let prog = within(st, typed).trimmingCharacters(in: .whitespaces)
        if let special = awkShape(st, stdin, prog, Array(args.dropFirst())) { return special }
        guard let m = groups("^\\s*(?:/(.*)/\\s*)?\\{\\s*print\\s*([^}]*)\\}\\s*$", prog) else {
            return unsupported("Only  { print $1, $3 }  (optionally after /pattern/) is simulated.", st)
        }
        let list = (m[2] ?? "").trimmingCharacters(in: .whitespaces)
        let cols = list.isEmpty ? ["$0"] : list.components(separatedBy: ",").map { $0.trimmingCharacters(in: .whitespaces) }
        if cols.contains(where: { !isMatch("^\\$([0-9]+|NF)$", $0) }) { return unsupported("Only plain column references like $1 are simulated.", st) }
        let i = lines(st, stdin, Array(args.dropFirst()))
        if let early = i.early { var e = early; e.from = nil; return e }
        var filter: NSRegularExpression?
        if let p = m[1] { filter = regex(p); if filter == nil { return unsupported("That pattern is not simulated yet.", st) } }
        let sep = st.value("-F")
        var rows: [String] = [], from: [Int] = []
        for (idx, l) in i.lines.enumerated() {
            if let filter, !test(filter, l) { continue }
            let f = fields(l, separator: sep)
            rows.append(cols.map { c in c == "$0" ? l : c == "$NF" ? f.last ?? "" : ((Int(c.dropFirst()).map { $0 >= 1 && $0 <= f.count ? f[$0 - 1] : "" }) ?? "") }.joined(separator: " "))
            from.append(idx)
        }
        return ok(st, rows, from: from)
    }

    /// The one-liners that are not `{ print … }`. Nil when `prog` is none of them.
    private static func awkShape(_ st: CommandExplainer.Stage, _ stdin: [String]?, _ prog: String, _ files: [String]) -> StageResult? {
        // `NR==2 {print $5}`: pick the row, then print from it.
        if let picked = groups("^NR\\s*==\\s*([0-9]+)\\s*\\{\\s*print\\s+\\$([0-9]+)\\s*\\}$", prog),
           let row = picked[1].flatMap({ Int($0) }), let column = picked[2].flatMap({ Int($0) }) {
            let i = lines(st, stdin, files)
            if let early = i.early { var e = early; e.from = nil; return e }
            guard row >= 1, row <= i.lines.count else { return ok(st, [], from: []) }
            let f = fields(i.lines[row - 1], separator: st.value("-F"))
            return ok(st, [column >= 1 && column <= f.count ? f[column - 1] : ""], from: [row - 1])
        }
        let matching = groups("^/(.*)/$", prog)?[1]
        let row = groups("^NR\\s*(==|>|<)\\s*([0-9]+)$", prog)
        let longer = groups("^length\\s*>\\s*([0-9]+)$", prog)?[1].flatMap { Int($0) }
        let summed = groups("^\\{\\s*\\w+\\s*\\+=\\s*\\$([0-9]+)\\s*\\}\\s*END", prog)?[1].flatMap { Int($0) }
        let unique = prog == "!seen[$0]++"
        let counting = prog == "{print NF}"
        guard matching != nil || row != nil || longer != nil || summed != nil || unique || counting else { return nil }
        let i = lines(st, stdin, files)
        if let early = i.early { var e = early; e.from = nil; return e }
        let sep = st.value("-F")
        if let summed {
            let total = i.lines.reduce(0.0) { sum, line in
                let f = fields(line, separator: sep)
                return sum + (summed >= 1 && summed <= f.count ? numKey(f[summed - 1]) : 0)
            }
            var r = ok(st, [total == total.rounded() && abs(total) < 1e15 ? String(Int(total)) : String(total)])
            r.consumesAll = true
            return r
        }
        if counting { return ok(st, i.lines.map { String(fields($0, separator: sep).count) }, from: Array(i.lines.indices)) }
        var seen = Set<String>()
        let re = matching.flatMap { regex($0) }
        let kept = i.lines.indices.filter { n in
            let line = i.lines[n]
            if unique { return seen.insert(line).inserted }
            if let longer { return line.count > longer }
            if let row, let value = row[2].flatMap({ Int($0) }) { return row[1] == "==" ? n + 1 == value : row[1] == ">" ? n + 1 > value : n + 1 < value }
            return re.map { test($0, line) } ?? false
        }
        return ok(st, kept.map { i.lines[$0] }, from: kept)
    }

    private static func pbcopy(_ st: CommandExplainer.Stage, _ stdin: [String]?) -> StageResult {
        guard let stdin else { return StageResult(status: .waiting, stage: st, message: "pbcopy copies what is piped into it.") }
        var r = ok(st, [])
        r.sink = "Copied \(plural(stdin.count, "line")) to the clipboard. Nothing is printed."
        r.consumesAll = true
        return r
    }

    // MARK: tr, basename, dirname, tee

    private static let trClasses: [String: [Character]] = {
        func range(_ a: Character, _ b: Character) -> [Character] {
            guard let x = a.asciiValue, let y = b.asciiValue else { return [] }
            return (x...y).map { Character(UnicodeScalar($0)) }
        }
        let lower = range("a", "z"), upper = range("A", "Z"), digit = range("0", "9")
        return [
            "lower": lower, "upper": upper, "digit": digit, "alpha": upper + lower, "alnum": digit + upper + lower,
            "space": [" ", "\t", "\n", "\r", "\u{0B}", "\u{0C}"], "blank": [" ", "\t"],
            "punct": Array("!\"#$%&'()*+,-./:;<=>?@[\\]^_`{|}~"),
        ]
    }()

    /// `tr`'s list of characters: a run like `a-z`, a class like `[:upper:]`, and `\n`, `\t`, `\\`.
    /// Nil for one this preview cannot read (a backwards range, a class it does not know).
    private static func trSet(_ s: String) -> [Character]? {
        let chars = Array(s)
        var out: [Character] = []
        func one(_ i: inout Int) -> Character {
            if chars[i] == "\\", i + 1 < chars.count {
                i += 1
                switch chars[i] {
                case "n": return "\n"
                case "t": return "\t"
                case "r": return "\r"
                default: return chars[i]
                }
            }
            return chars[i]
        }
        var k = 0
        while k < chars.count {
            if chars[k] == "[", k + 1 < chars.count, chars[k + 1] == ":" {
                let rest = String(chars[k...])
                if let close = rest.dropFirst(2).range(of: ":]") {
                    let name = String(rest[rest.index(rest.startIndex, offsetBy: 2)..<close.lowerBound])
                    guard let set = trClasses[name] else { return nil }
                    out += set
                    k += rest.distance(from: rest.startIndex, to: close.upperBound)
                    continue
                }
            }
            let first = one(&k)
            k += 1
            if k + 1 < chars.count, chars[k] == "-" {
                k += 1
                let last = one(&k)
                k += 1
                guard let a = first.asciiValue, let b = last.asciiValue, a <= b else { return nil }
                out += (a...b).map { Character(UnicodeScalar($0)) }
            } else {
                out.append(first)
            }
        }
        return out
    }

    private static func trCmd(_ st: CommandExplainer.Stage, _ stdin: [String]?) -> StageResult {
        if let bad = usedOutside(st, ["-d", "-s"]) { return notYet(bad, st) }
        guard let stdin else {
            return StageResult(status: .waiting, stage: st, message: "tr changes what is piped into it. Pipe something in, as in cat names.txt | tr a-z A-Z.")
        }
        let args = argVals(st)
        let del = st.has("-d"), squeeze = st.has("-s")
        guard let first = args.first else { return StageResult(status: .waiting, stage: st, message: "tr needs the characters to change, such as 'a-z' 'A-Z'.") }
        if args.count > 2 { return invalid("tr takes at most two lists of characters.", st) }
        guard let set1 = trSet(first) else { return invalid("“\(first)” is not a list of characters this preview can read.", st) }
        var set2: [Character] = []
        if args.count == 2 {
            guard let s = trSet(args[1]) else { return invalid("“\(args[1])” is not a list of characters this preview can read.", st) }
            set2 = s
        }
        if del && !squeeze && !set2.isEmpty { return invalid("With -d, give one list: the characters to delete.", st) }
        if del && squeeze && set2.isEmpty { return invalid("With -d and -s, give two lists: what to delete, then what to squeeze.", st) }
        if !del && !squeeze && set2.isEmpty { return StageResult(status: .waiting, stage: st, message: "tr needs a second list to change the first into, such as 'a-z' 'A-Z'.") }

        // The first list becomes the second; a shorter second list repeats its last character.
        var map: [Character: Character] = [:]
        if !del, let tail = set2.last {
            for (i, c) in set1.enumerated() { map[c] = i < set2.count ? set2[i] : tail }
        }
        let deleted = del ? Set(set1) : []
        let squeezed: Set<Character> = squeeze ? Set(del || !set2.isEmpty ? set2 : set1) : []

        let text = stdin.isEmpty ? "" : stdin.joined(separator: "\n") + "\n"
        var result = ""
        var previous: Character?
        for ch in text {
            if deleted.contains(ch) { continue }
            let c = map[ch] ?? ch
            if squeezed.contains(c), previous == c { continue }
            result.append(c)
            previous = c
        }
        var parts = result.components(separatedBy: "\n")
        if result.isEmpty { parts = [] } else if result.hasSuffix("\n") { parts.removeLast() }
        var r = ok(st, parts, from: parts.count == stdin.count ? Array(parts.indices) : nil)
        if !result.isEmpty && !result.hasSuffix("\n") {
            r.note = "The output has no final newline, so in a terminal the next prompt would follow it on the same line."
        }
        return r
    }

    /// The last part of a path, as `basename` prints it.
    private static func baseOf(_ path: String) -> String {
        if path.isEmpty { return "" }
        var p = path
        while p.count > 1, p.hasSuffix("/") { p.removeLast() }
        if p == "/" { return "/" }
        return p.components(separatedBy: "/").last ?? p
    }

    /// Everything before the last part of a path, as `dirname` prints it.
    private static func dirOf(_ path: String) -> String {
        if path.isEmpty { return "." }
        var p = path
        while p.count > 1, p.hasSuffix("/") { p.removeLast() }
        if p == "/" { return "/" }
        guard let slash = p.lastIndex(of: "/") else { return "." }
        var d = String(p[..<slash])
        while d.hasSuffix("/") { d.removeLast() }
        return d.isEmpty ? "/" : d
    }

    private static func basenameCmd(_ st: CommandExplainer.Stage) -> StageResult {
        if let bad = usedOutside(st, ["-a", "-s"]) { return notYet(bad, st) }
        var args = argVals(st)
        guard !args.isEmpty else { return StageResult(status: .waiting, stage: st, message: "basename needs a path, such as /a/b/c.txt.") }
        var suffix = st.value("-s")
        let many = st.has("-a") || suffix != nil
        if !many {
            if args.count > 2 { return invalid("Without -a, basename takes one path and an optional suffix.", st) }
            if args.count == 2 { suffix = args.removeLast() }
        }
        let out = args.map { a -> String in
            let name = baseOf(a)
            if let s = suffix, !s.isEmpty, name != s, name.hasSuffix(s) { return String(name.dropLast(s.count)) }
            return name
        }
        return ok(st, out)
    }

    private static func dirnameCmd(_ st: CommandExplainer.Stage) -> StageResult {
        if let bad = usedOutside(st, []) { return notYet(bad, st) }
        let args = argVals(st)
        guard !args.isEmpty else { return StageResult(status: .waiting, stage: st, message: "dirname needs a path, such as /a/b/c.txt.") }
        return ok(st, args.map(dirOf))
    }

    private static func teeCmd(_ st: CommandExplainer.Stage, _ stdin: [String]?) -> StageResult {
        if let bad = usedOutside(st, ["-a", "-i"]) { return notYet(bad, st) }
        guard let stdin else {
            return StageResult(status: .waiting, stage: st, message: "tee copies what is piped into it, to the screen and to each file named. Pipe something in.")
        }
        let files = argVals(st)
        var r = ok(st, stdin, from: Array(stdin.indices))
        if !files.isEmpty {
            let what = files.map { f -> String in
                node(at: f) == nil ? "creates \(f)" : (st.has("-a") ? "adds to \(f)" : "replaces \(f)")
            }
            r.note = "It prints the same lines, and also " + what.joined(separator: " and ") + ". Nothing is written in this preview."
        }
        return r
    }

    // MARK: diff

    private enum DiffOp { case same(Int, Int), del(Int), add(Int) }

    /// The shortest edit from `a` to `b`, by longest common subsequence. When the choice is open, lines
    /// are deleted before the ones that replace them, as `diff` prints a change.
    private static func diffOps(_ a: [String], _ b: [String]) -> [DiffOp] {
        let n = a.count, m = b.count
        var lcs = Array(repeating: Array(repeating: 0, count: m + 1), count: n + 1)
        if n > 0 && m > 0 {
            for i in stride(from: n - 1, through: 0, by: -1) {
                for j in stride(from: m - 1, through: 0, by: -1) {
                    lcs[i][j] = a[i] == b[j] ? lcs[i + 1][j + 1] + 1 : max(lcs[i + 1][j], lcs[i][j + 1])
                }
            }
        }
        var ops: [DiffOp] = []
        var i = 0, j = 0
        while i < n && j < m {
            if a[i] == b[j] { ops.append(.same(i, j)); i += 1; j += 1 }
            else if lcs[i + 1][j] >= lcs[i][j + 1] { ops.append(.del(i)); i += 1 }
            else { ops.append(.add(j)); j += 1 }
        }
        while i < n { ops.append(.del(i)); i += 1 }
        while j < m { ops.append(.add(j)); j += 1 }
        return ops
    }

    private static func stampText(_ s: Stamp) -> String {
        String(format: "%04d-%02d-%02d %02d:%02d:00", s.year, s.month, s.day, s.hour, s.minute)
    }

    private static func diffCmd(_ st: CommandExplainer.Stage) -> StageResult {
        if let bad = usedOutside(st, ["-u", "-q", "-i", "-w", "-b"]) { return notYet(bad, st) }
        let args = argVals(st)
        guard args.count >= 2 else { return StageResult(status: .waiting, stage: st, message: "diff compares two files, such as diff names.txt notes.txt.") }
        if args.count > 2 { return invalid("diff takes two files.", st) }
        if args.contains("-") { return unsupported("Reading from the pipe is not simulated yet, so name two files.", st) }
        var missing = ok(st, [], from: [])
        for name in args where node(at: name) == nil { missing.err.append("diff: \(name): No such file or directory") }
        if !missing.err.isEmpty { return missing }
        guard let na = node(at: args[0]), let nb = node(at: args[1]) else { return missing }
        if na.isDirectory || nb.isDirectory { return unsupported("Comparing folders is not simulated yet. Name two files.", st) }
        if args[0] == args[1] { return ok(st, []) }
        guard let ca = na.content, let cb = nb.content else {
            return ok(st, ["Binary files \(args[0]) and \(args[1]) differ"])
        }
        let a = ca.isEmpty ? [] : ca.components(separatedBy: "\n")
        let b = cb.isEmpty ? [] : cb.components(separatedBy: "\n")

        func key(_ s: String) -> String {
            var k = s
            if st.has("-i") { k = k.lowercased() }
            if st.has("-w") { k = k.filter { !$0.isWhitespace } }
            else if st.has("-b") {
                k = k.split(whereSeparator: { $0 == " " || $0 == "\t" }).joined(separator: " ")
            }
            return k
        }
        let ops = diffOps(a.map(key), b.map(key))
        if !ops.contains(where: { if case .same = $0 { return false } else { return true } }) { return ok(st, []) }
        if st.has("-q") { return ok(st, ["Files \(args[0]) and \(args[1]) differ"]) }

        var out: [String] = []
        if st.has("-u") {
            out = ["--- \(args[0])\t\(stampText(na.mtime))", "+++ \(args[1])\t\(stampText(nb.mtime))"]
            // How many lines of each file come before each step.
            var aBefore: [Int] = [], bBefore: [Int] = []
            var ai = 0, bi = 0
            for op in ops {
                aBefore.append(ai); bBefore.append(bi)
                switch op {
                case .same: ai += 1; bi += 1
                case .del: ai += 1
                case .add: bi += 1
                }
            }
            let changes = ops.indices.filter { if case .same = ops[$0] { return false } else { return true } }
            var chunks: [(first: Int, last: Int)] = []
            for c in changes {
                // Changes less than seven unchanged lines apart share one hunk.
                if let tail = chunks.last, c - tail.last - 1 <= 6 { chunks[chunks.count - 1].last = c } else { chunks.append((c, c)) }
            }
            func span(_ start: Int, _ count: Int) -> String { count == 1 ? "\(start)" : "\(start),\(count)" }
            for chunk in chunks {
                let lo = max(0, chunk.first - 3), hi = min(ops.count - 1, chunk.last + 3)
                var aCount = 0, bCount = 0
                var body: [String] = []
                for op in ops[lo...hi] {
                    switch op {
                    case .same(let i, _): aCount += 1; bCount += 1; body.append(" " + a[i])
                    case .del(let i): aCount += 1; body.append("-" + a[i])
                    case .add(let j): bCount += 1; body.append("+" + b[j])
                    }
                }
                let aStart = aCount == 0 ? aBefore[lo] : aBefore[lo] + 1
                let bStart = bCount == 0 ? bBefore[lo] : bBefore[lo] + 1
                out.append("@@ -\(span(aStart, aCount)) +\(span(bStart, bCount)) @@")
                out += body
            }
        } else {
            func span(_ s: Int, _ e: Int) -> String { s == e ? "\(s)" : "\(s),\(e)" }
            var ai = 0, bi = 0, k = 0
            while k < ops.count {
                if case .same = ops[k] { ai += 1; bi += 1; k += 1; continue }
                var dels: [Int] = [], adds: [Int] = []
                let a0 = ai, b0 = bi
                while k < ops.count {
                    if case .del(let i) = ops[k] { dels.append(i); ai += 1 }
                    else if case .add(let j) = ops[k] { adds.append(j); bi += 1 }
                    else { break }
                    k += 1
                }
                if adds.isEmpty { out.append("\(span(a0 + 1, a0 + dels.count))d\(b0)") }
                else if dels.isEmpty { out.append("\(a0)a\(span(b0 + 1, b0 + adds.count))") }
                else { out.append("\(span(a0 + 1, a0 + dels.count))c\(span(b0 + 1, b0 + adds.count))") }
                out += dels.map { "< " + a[$0] }
                if !dels.isEmpty && !adds.isEmpty { out.append("---") }
                out += adds.map { "> " + b[$0] }
            }
        }
        var r = ok(st, out)
        if st.has("-u") { r.note = "The file times in a unified diff are made up, like the folder." }
        return r
    }

    // MARK: du, stat, xargs

    /// The blocks (of 512 bytes) a file takes on disk: whole 4 KB pieces, and nothing for a folder itself.
    private static func blocks(_ n: Node) -> Int { n.isDirectory ? 0 : (n.size + 4095) / 4096 * 8 }

    private static func total(_ n: Node) -> Int { blocks(n) + n.children.reduce(0) { $0 + total($1) } }

    private static func duCmd(_ st: CommandExplainer.Stage) -> StageResult {
        if let bad = usedOutside(st, ["-h", "-s", "-d", "-a", "-c", "-k", "-x"]) { return notYet(bad, st) }
        var depth: Int?
        if let raw = st.value("-d") {
            guard let d = Int(raw), d >= 0 else { return invalid("-d needs a number of levels, such as 1.", st) }
            depth = d
        }
        if st.has("-s") { depth = 0 }
        let paths = st.positional.isEmpty ? ["."] : argVals(st)
        var out: [String] = []
        var grand = 0
        func shown(_ b: Int) -> String {
            if st.has("-h") { return humanSize(b * 512) }
            return String(st.has("-k") ? (b + 1) / 2 : b)
        }
        func walk(_ n: Node, _ path: String, _ level: Int) {
            for c in n.children where c.isDirectory || st.has("-a") {
                if depth == nil || level + 1 <= depth! { walk(c, path + "/" + c.name, level + 1) }
            }
            if depth == nil || level <= depth! { out.append(shown(total(n)) + "\t" + path) }
        }
        for path in paths {
            guard let n = node(at: path) else { out.append("du: \(path): No such file or directory"); continue }
            grand += total(n)
            if n.isDirectory { walk(n, path.hasSuffix("/") && path.count > 1 ? String(path.dropLast()) : path, 0) }
            else { out.append(shown(blocks(n)) + "\t" + path) }
        }
        if st.has("-c") { out.append(shown(grand) + "\ttotal") }
        var r = ok(st, out)
        r.note = "Sizes are worked out from the made-up folder, rounded up to 4 KB pieces as the disk does. Real sizes on your Mac will differ."
        return r
    }

    private static func statCmd(_ st: CommandExplainer.Stage) -> StageResult {
        if let bad = usedOutside(st, ["-f", "-L", "-q", "-n"]) { return notYet(bad, st) }
        guard let format = st.value("-f") else {
            return unsupported("Plain stat prints device and inode numbers, which this folder does not have. Try a format, such as stat -f \"%z %N\" notes.txt.", st)
        }
        let files = argVals(st)
        guard !files.isEmpty else { return StageResult(status: .waiting, stage: st, message: "stat needs a file to describe.") }
        var out: [String] = []
        for f in files {
            guard let n = node(at: f) else { out.append("stat: \(f): stat: No such file or directory"); continue }
            var line = ""
            let chars = Array(format)
            var i = 0
            while i < chars.count {
                let c = chars[i]
                if c == "\\", i + 1 < chars.count {
                    switch chars[i + 1] { case "n": line += "\n"; case "t": line += "\t"; default: line.append(chars[i + 1]) }
                    i += 2; continue
                }
                guard c == "%", i + 1 < chars.count else { line.append(c); i += 1; continue }
                var code = String(chars[i + 1]); i += 2
                if code == "S" || code == "H" || code == "L", i < chars.count { code += String(chars[i]); i += 1 }
                switch code {
                case "N", "n": line += f
                case "z": line += String(n.size)
                case "m": line += String(n.mtime.minutes * 60)
                case "Lp": line += String(zip(n.mode, [256, 128, 64, 32, 16, 8, 4, 2, 1]).reduce(0) { $0 + ($1.0 == "-" ? 0 : $1.1) }, radix: 8)
                case "Sm": line += formatDate(n.mtime) + " " + String(n.mtime.year)
                case "Sp": line += (n.isDirectory ? "d" : "-") + n.mode
                case "Su": line += "you"
                case "Sg": line += "staff"
                case "HT": line += n.isDirectory ? "Directory" : "Regular File"
                case "%": line += "%"
                default: return invalid("The field %\(code) is not simulated yet, so the preview stops here.", st)
                }
            }
            out.append(contentsOf: line.components(separatedBy: "\n"))
        }
        var r = ok(st, out)
        r.note = "The times, owner and group are made up, like the folder."
        return r
    }

    private static func xargsCmd(_ st: CommandExplainer.Stage, _ stdin: [String]?) -> StageResult {
        if let bad = usedOutside(st, ["-n", "-I", "-0", "-t", "-P", "-p", "-E", "-J"]) { return notYet(bad, st) }
        guard let stdin else {
            return StageResult(status: .waiting, stage: st, message: "xargs takes its items from what is piped into it. Pipe something in.")
        }
        var words = argVals(st)
        let command = words.isEmpty ? "echo" : words.removeFirst()
        var items: [String] = []
        for line in stdin {
            if st.has("-I") || st.has("-0") { if !line.isEmpty { items.append(line) } }
            else { items += line.split(whereSeparator: { $0 == " " || $0 == "\t" }).map(String.init) }
        }
        if let last = st.value("-E"), let cut = items.firstIndex(of: last) { items.removeSubrange(cut...) }
        // `-J %` puts a whole batch where the % is, not at the end.
        func with(_ batch: [String]) -> [String] {
            guard let mark = st.value("-J"), let at = words.firstIndex(of: mark) else { return words + batch }
            return Array(words[..<at]) + batch + Array(words[(at + 1)...])
        }
        var runs: [[String]] = []
        if let placeholder = st.value("-I") {
            runs = items.map { item in words.map { $0.replacingOccurrences(of: placeholder, with: item) } }
        } else if let raw = st.value("-n") {
            guard let n = Int(raw), n > 0 else { return invalid("-n needs a number, such as 2.", st) }
            runs = stride(from: 0, to: items.count, by: n).map { with(Array(items[$0..<$0 + min(n, items.count - $0)])) }
        } else if !items.isEmpty {
            runs = [with(items)]
        }
        let asking = "xargs asks before running each command; this shows what happens if you answer y."
        if command == "echo" {
            var r = ok(st, runs.map { $0.joined(separator: " ") })
            r.note = "xargs hands the items to echo, which prints them."
            return r
        }
        if var changed = xargsChange(st, command: command, runs: runs) {
            if st.has("-p") { changed.note = [changed.note, asking].compactMap { $0 }.joined(separator: " ") }
            return changed
        }
        if ["kill", "killall", "pkill"].contains(command), !runs.isEmpty {
            let marks = [st.value("-I"), st.value("-J")].compactMap { $0 }
            let line = ([command] + words.filter { !marks.contains($0) } + items).joined(separator: " ")
            if let stage = CommandExplainer.explain(line).stages.first, var ended = changeProcesses(stage) {
                ended.stage = st
                ended.note = ["xargs runs: \(line)", st.has("-p") ? asking : nil].compactMap { $0 }.joined(separator: " ")
                return ended
            }
        }
        let shownRuns = runs.map { ([command] + $0).joined(separator: " ") }
        let list = shownRuns.prefix(5).joined(separator: "\n")
        let more = shownRuns.count > 5 ? "\n… and \(shownRuns.count - 5) more" : ""
        let head = shownRuns.isEmpty ? "xargs would run nothing, since no items arrived." : "xargs would run \(shownRuns.count == 1 ? "this command" : "these \(shownRuns.count) commands"):\n"
        return StageResult(status: .skipped, stage: st, message: head + list + more + "\nNothing is run in this preview.")
    }

    // MARK: A pipeline

    private static func run(_ stages: [CommandExplainer.Stage], linkBefore: String?, folder: inout Scene?) -> Pipeline {
        var results: [StageResult] = []
        var stdin: [String]?
        var blocked: Int?
        for (k, st) in stages.enumerated() {
            let isLast = k == stages.count - 1
            let toTerminal = isLast && !st.redirects.contains { [">", ">>", "&>", "&>>"].contains($0.op) }
            var r: StageResult
            // `tr a-z A-Z < file` reads the file as if it had been piped in.
            if stdin == nil, ["tr", "pbcopy"].contains(st.command ?? ""),
               let word = st.redirects.first(where: { $0.op == "<" })?.word {
                let name = phValue(st, word)
                stdin = read(name).lines ?? ["(what is in \(name))"]
            }
            let before = folder
            r = preview(st, stdin: stdin, blocked: blocked, toTerminal: toTerminal, folder: &folder)
            if blocked == nil, let (fuller, after) = skippingUnmodelled(st, instead: r, stdin: stdin, toTerminal: toTerminal, folder: before) {
                r = fuller
                folder = after
            }
            // Example output is not real input, so `jq` failing to read it says nothing about the line.
            if st.command == "jq", !r.err.isEmpty, results.last?.sample != nil, let shown = sample(st) { r = shown }
            if r.status != .ok && blocked == nil { blocked = k }
            stdin = r.status == .ok ? r.out : nil
            results.append(r)
        }
        // What each stage drops from the one before it.
        for k in results.indices where k > 0 && results[k].status == .ok && results[k - 1].status == .ok {
            if let from = results[k].from {
                let kept = Set(from)
                results[k - 1].dropped = results[k - 1].out.indices.map { !kept.contains($0) }
            }
        }
        var redirect: (op: String, file: String)?
        if let last = stages.last, let r = last.redirects.first(where: { [">", ">>", "&>", "&>>"].contains($0.op) && $0.word != nil }), let w = r.word {
            redirect = (r.op, w.value)
        }
        if let redirect, redirect.op != "2>", let i = results.indices.last, results[i].status == .ok, results[i].change == nil {
            if !parts(redirect.file).isEmpty, lookUp(parts(redirect.file), in: (folder ?? atlas).root)?.isDirectory == true {
                results[i].out = []
                results[i].err = ["zsh: is a directory: \(redirect.file)"]
            } else {
                results[i].change = redirectChange(op: redirect.op, file: redirect.file, in: &folder)
            }
        }
        return Pipeline(stages: results, linkBefore: linkBefore, redirect: redirect)
    }

    /// `env`'s own flags and `NAME=value` settings, without the command it runs or that command's flags.
    private static func envWords(_ st: CommandExplainer.Stage) -> [String] {
        let all = st.words.map(\.value)
        guard let at = all.firstIndex(of: "env") else { return [] }
        var own: [String] = []
        var i = at + 1
        while i < all.count {
            let word = all[i]
            if word == "--" { break }
            if word.hasPrefix("-") {
                own.append(word)
                if ["-u", "-C", "-P", "-S"].contains(word), i + 1 < all.count { i += 1; own.append(all[i]) }
            } else if word.contains("=") {
                own.append(word)
            } else {
                break
            }
            i += 1
        }
        return own
    }

    /// What one stage shows, given what the stage before it printed.
    static func preview(_ st: CommandExplainer.Stage, stdin: [String]?, blocked: Int?, toTerminal: Bool, folder: inout Scene?) -> StageResult {
        var r: StageResult
        let isEnv = st.prefixes.contains { $0.value == "env" }
        // `env` alone and `sudo -l` have nothing after them, and `sudo {{command}}` could be anything:
        // what there is to show is what the first word itself does.
        if st.command == nil || (st.commandIsPlaceholder && !st.prefixes.isEmpty),
           let own = isEnv ? "env" : st.prefixes.first?.value,
           let found = CommandSamples.match(own, st.prefixes.dropFirst().map(\.value)) {
            r = ok(st, found.lines)
            r.sample = found.title
            r.note = found.effect
            leaveOut(wrapperFlags(own, st.prefixes.dropFirst().map(\.value).filter { !found.key.contains($0) }), on: &r)
            if found.lines.isEmpty { r.sink = "(prints nothing)" }
        }
        else if st.command == nil { r = StageResult(status: .waiting, stage: st, message: "Nothing to run here yet.") }
        else if let b = blocked { r = StageResult(status: .blocked, stage: st, message: "Waiting on step \(b + 1), which cannot be previewed.") }
        else if st.prefixes.contains(where: { $0.value == "sudo" }) {
            if st.command == "tcpdump" {
                r = tcpdump(st, toTerminal: toTerminal)
                r.note = ["Shown as if run with sudo.", r.note].compactMap { $0 }.joined(separator: " ")
            } else if var shown = sample(st) {
                shown.note = ["Shown as if run with sudo.", shown.note].compactMap { $0 }.joined(separator: " ")
                r = shown
            } else {
                r = StageResult(status: .skipped, stage: st, message: "sudo runs this with full rights over the system, so it is not previewed.")
            }
        } else if st.positional.contains(where: { $0.value.contains("$(") }) {
            r = StageResult(status: .skipped, stage: st, message: "What is inside $( ) would run first, and the preview runs nothing.")
        } else if st.commandIsPlaceholder {
            r = ok(st, ["line one", "line two", "line three", "line four", "line five", "line six"])
        } else {
            let c = st.command ?? ""
            switch c {
            case "ls": r = ls(st, toTerminal: toTerminal)
            case "cat": r = cat(st, stdin)
            case "head": r = st.has("-c") ? firstBytes(st, stdin) : headTail(st, stdin, head: true)
            case "tail": r = st.has("-f", "-F") ? follow(st, stdin) : headTail(st, stdin, head: false)
            case "wc": r = wc(st, stdin)
            case "sort": r = sort(st, stdin)
            case "uniq": r = uniq(st, stdin)
            case "cut": r = cut(st, stdin)
            case "grep": r = grep(st, stdin)
            case "find": r = find(st)
            case "echo": r = echo(st)
            case "sed": r = sed(st, stdin)
            case "awk": r = awk(st, stdin)
            case "pbcopy": r = pbcopy(st, stdin)
            case "tr": r = trCmd(st, stdin)
            case "tee": r = teeCmd(st, stdin)
            case "basename": r = basenameCmd(st)
            case "dirname": r = dirnameCmd(st)
            case "diff": r = diffCmd(st)
            case "du": r = duCmd(st)
            case "stat": r = statCmd(st)
            case "xargs": r = xargsCmd(st, stdin)
            case "tcpdump": r = tcpdump(st, toTerminal: toTerminal)
            case "date": r = dateCmd(st)
            case "jq": r = jqCmd(st, stdin)
            case "git": r = gitCmd(st)
            case "docker": r = dockerCmd(st)
            case "brew": r = brewCmd(st)
            case "diskutil": r = diskutilCmd(st)
            case "rsync": r = rsyncCmd(st)
            case "scp": r = scpCmd(st)
            default:
                if let worked = changeFiles(st, in: &folder) ?? changeProcesses(st) ?? smallTool(st, stdin) ?? sample(st) { r = worked }
                else { r = StageResult(status: .skipped, stage: st, message: "There is no preview for this use of \(c) yet. Nothing is run.") }
            }
        }
        // These keep their own small made-up data. A line with too little on it yet, or a blank
        // filled with a name that data lacks, gets an example rather than a wait or an error.
        if ["date", "jq", "git", "docker", "brew", "diskutil", "rsync", "scp"].contains(st.command ?? ""),
           r.status == .waiting && blocked == nil && !typedFlags(st).isEmpty
            || !r.err.isEmpty && st.words.contains(where: { $0.value.contains("{{") }),
           let shown = sample(st) {
            r = shown
        }
        // Where it cannot be worked out, an example of the output is better than nothing.
        if r.status == .unsupported && !r.rejected || r.status == .skipped && !r.rejected && st.command != "xargs", var shown = sample(st) {
            if st.prefixes.contains(where: { $0.value == "sudo" }) {
                shown.note = ["Shown as if run with sudo.", shown.note].compactMap { $0 }.joined(separator: " ")
            }
            r = shown
        }
        let own = isEnv ? envWords(st) : []
        if isEnv && r.status == .skipped, let found = CommandSamples.match("env", own) {
            var shown = ok(st, [])
            shown.sample = found.title
            shown.note = found.key.count > 1 ? found.effect : "env sets up the environment, then runs the command in it."
            shown.sink = "(whatever the command prints)"
            leaveOut(wrapperFlags("env", own.filter { !found.key.contains($0) }), on: &shown)
            r = shown
        }
        return r
    }
}
