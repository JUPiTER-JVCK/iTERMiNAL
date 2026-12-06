import Foundation

/// Shows what a command line would print, on a made-up folder, without running anything.
///
/// Only read-only text and file commands are modelled (`ls cat head tail wc sort uniq cut grep find echo sed
/// awk pbcopy`), and only the flags listed for each. A command or flag it does not model stops that stage with
/// a message, so the preview never guesses. Foundation only. A port of the mock's engine.js.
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
    }

    struct Pipeline {
        var stages: [StageResult]
        /// The operator before this pipeline (`&&`, `||`, `;`, `&`), nil for the first.
        var linkBefore: String?
        var redirect: (op: String, file: String)?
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
        return groups.map { run($0.stages, linkBefore: $0.link) }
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
    }

    static let now = Stamp(12, 3, 9, 30)

    private static func utf8Size(_ s: String) -> Int { s.isEmpty ? 0 : s.utf8.count + 1 }

    private static func file(_ name: String, _ mtime: Stamp, size: Int = 0, mode: String = "rw-r--r--", content: String? = nil) -> Node {
        Node(name: name, isDirectory: false, mode: mode, links: 1, size: content.map(utf8Size) ?? size, mtime: mtime, content: content)
    }

    private static func dir(_ name: String, _ mtime: Stamp, size: Int = 96, links: Int = 3, _ children: [Node]) -> Node {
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

    static func node(at path: String) -> Node? {
        if path == "." || path == "./" { return tree }
        var p = path
        if p.hasPrefix("./") { p.removeFirst(2) }
        while p.hasSuffix("/") { p.removeLast() }
        var current = tree
        for part in p.components(separatedBy: "/") {
            guard let next = current.children.first(where: { $0.name == part }) else { return nil }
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

    private static func pad(_ s: String, _ width: Int) -> String { String(repeating: " ", count: max(0, width - s.count)) + s }

    // MARK: Small helpers

    private static func regex(_ pattern: String, ignoreCase: Bool = false) -> NSRegularExpression? {
        try? NSRegularExpression(pattern: pattern, options: ignoreCase ? [.caseInsensitive] : [])
    }

    private static func test(_ re: NSRegularExpression, _ s: String) -> Bool {
        re.firstMatch(in: s, range: NSRange(location: 0, length: (s as NSString).length)) != nil
    }

    private static func groups(_ pattern: String, _ s: String) -> [String?]? {
        guard let re = regex(pattern) else { return nil }
        let ns = s as NSString
        guard let m = re.firstMatch(in: s, range: NSRange(location: 0, length: ns.length)) else { return nil }
        return (0..<m.numberOfRanges).map { i in
            let r = m.range(at: i)
            return r.location == NSNotFound ? nil : ns.substring(with: r)
        }
    }

    private static func isMatch(_ pattern: String, _ s: String) -> Bool { regex(pattern).map { test($0, s) } ?? false }

    private static func plural(_ n: Int, _ w: String) -> String { "\(n) \(w)\(n == 1 ? "" : "s")" }

    private static func fields(_ line: String, separator: String?) -> [String] {
        if let separator, !separator.isEmpty { return line.components(separatedBy: separator) }
        return line.split(whereSeparator: { $0 == " " || $0 == "\t" || $0 == "\n" }).map(String.init)
    }

    // MARK: Stage plumbing

    private static func unsupported(_ why: String, _ st: CommandExplainer.Stage) -> StageResult {
        StageResult(status: .unsupported, stage: st, message: why)
    }

    private static func ok(_ st: CommandExplainer.Stage, _ out: [String], from: [Int]? = nil) -> StageResult {
        StageResult(status: .ok, stage: st, out: out, from: from)
    }

    /// The first flag typed that the simulation does not model.
    private static func usedOutside(_ st: CommandExplainer.Stage, _ allowed: [String]) -> String? {
        for u in st.uses where !u.entry.names.contains(where: { allowed.contains($0) }) { return u.typed }
        return st.unknown.first?.value
    }

    private static func notYet(_ flag: String, _ st: CommandExplainer.Stage) -> StageResult {
        unsupported("\(flag) is not simulated yet, so the preview stops here.", st)
    }

    /// A placeholder gets a plausible value from the made-up folder.
    private static func phValue(_ st: CommandExplainer.Stage, _ w: CommandExplainer.Word) -> String {
        guard let inner = CommandExplainer.placeholderName(w.value) else { return w.value }
        return phText(st, inner)
    }

    private static func phText(_ st: CommandExplainer.Stage, _ inner: String) -> String {
        if isMatch("^[0-9]+$", inner) { return inner }
        if isMatch("^[*.\\w-]*[*.][\\w*.-]*$", inner), inner.contains(where: { $0 == "*" || $0 == "." }), !isMatch("^[a-z_]+$", inner.lowercased()) { return inner }
        let byCommand = ["sort": "names.txt", "uniq": "names.txt", "cut": "data.csv", "awk": "data.csv", "grep": "server.log",
                         "wc": "server.log", "cat": "notes.txt", "head": "server.log", "tail": "server.log"]
        if isMatch("^(file|filename|path)$", inner.lowercased()) { return byCommand[st.command ?? ""] ?? "notes.txt" }
        if isMatch("^(folder|dir|directory)$", inner.lowercased()) { return "." }
        if isMatch("^(text|pattern|string|query)$", inner.lowercased()) { return "error" }
        if isMatch("^(count|number|n|lines)$", inner.lowercased()) { return "5" }
        return inner
    }

    private static func argVals(_ st: CommandExplainer.Stage) -> [String] { st.positional.map { phValue(st, $0) } }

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
        func fromFile(_ name: String) -> Input {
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

    private static func waitMessage(_ name: String) -> String {
        "No file was given, so \(name) would wait for you to type input (press ⌃D to finish). Add a file name to preview it."
    }

    /// The input of a text command, or the result that ends the stage early.
    private static func lines(_ st: CommandExplainer.Stage, _ stdin: [String]?, _ files: [String]) -> (lines: [String], source: String, name: String?, early: StageResult?) {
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
        if args.isEmpty || (args.count == 1 && (args[0] == "." || args[0] == "./")) { entries = tree.children }
        else if args.count == 1 {
            guard let n = node(at: args[0]) else {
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
                "\(e.isDirectory ? "d" : "-")\(e.mode)  \(pad(String(e.links), lw)) you  staff  \(pad(sizes[i], sw)) \(formatDate(e.mtime)) \(label(e))"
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
        return ok(st, out)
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
        var idx = Array(i.lines.indices)
        if head {
            if let n = nraw, !isMatch("^[0-9]+$", n) { return unsupported("The count “\(n)” is not a number.", st) }
            idx = Array(idx.prefix(nraw.flatMap { Int($0) } ?? 10))
        } else {
            let rev = st.has("-r")
            if let n = nraw, isMatch("^\\+[0-9]+$", n) { idx = Array(idx.dropFirst(max(0, (Int(n.dropFirst()) ?? 1) - 1))) }
            else if let n = nraw, !isMatch("^[0-9]+$", n) { return unsupported("The count “\(n)” is not a number.", st) }
            else if !(rev && nraw == nil) {
                let n = nraw.flatMap { Int($0) } ?? 10
                idx = n == 0 ? [] : Array(idx.suffix(n))
            }
            if rev { idx.reverse() }
        }
        return ok(st, idx.map { i.lines[$0] }, from: idx)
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
        if let bad = usedOutside(st, ["-d", "-f", "-c"]) { return notYet(bad, st) }
        let f = st.value("-f"), c = st.value("-c")
        guard let spec = f ?? c else { return unsupported("Give -f (fields) or -c (characters) to preview cut.", st) }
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
        let out = i.lines.map { line -> String in
            if c != nil { return String(line.enumerated().filter { inList($0.offset + 1) }.map(\.element)) }
            if !line.contains(d) { return line }
            return line.components(separatedBy: d).enumerated().filter { inList($0.offset + 1) }.map(\.element).joined(separator: d)
        }
        return ok(st, out, from: Array(out.indices))
    }

    private static func grep(_ st: CommandExplainer.Stage, _ stdin: [String]?) -> StageResult {
        if let bad = usedOutside(st, ["-i", "-v", "-n", "-c", "-w", "-o", "-E", "-F", "-e", "-l", "-h", "-H"]) { return notYet(bad, st) }
        let args = argVals(st)
        var pattern = st.value("-e")
        var files = args
        if pattern == nil { pattern = args.first; files = Array(args.dropFirst()) }
        guard var p = pattern else { return StageResult(status: .waiting, stage: st, message: "grep needs a pattern to look for.") }
        if let inner = CommandExplainer.placeholderName(p) { p = phText(st, inner) }
        let i = lines(st, stdin, files)
        if var early = i.early {
            if let e = early.err.first { early.err = ["grep: " + (e.hasPrefix("grep: ") ? String(e.dropFirst(6)) : e)] }
            return early
        }
        guard let re = patternRegex(p, extended: st.has("-E"), fixed: st.has("-F"), ignoreCase: st.has("-i"), word: st.has("-w")) else {
            return unsupported("“\(p)” is not a pattern this preview can read.", st)
        }
        let inv = st.has("-v")
        let hits = i.lines.indices.filter { test(re, i.lines[$0]) != inv }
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
        return ok(st, hits.map { (st.has("-n") ? "\($0 + 1):" : "") + i.lines[$0] }, from: hits)
    }

    private static func find(_ st: CommandExplainer.Stage) -> StageResult {
        if let bad = usedOutside(st, ["-name", "-iname", "-type", "-maxdepth", "-mindepth"]) { return notYet(bad, st) }
        let start = argVals(st).first ?? "."
        guard let root = node(at: start) else { var r = ok(st, [], from: []); r.err = ["find: \(start): No such file or directory"]; return r }
        let glob = st.value("-name") ?? st.value("-iname")
        let ic = st.value("-iname") != nil && st.value("-name") == nil
        var re: NSRegularExpression?
        if let glob {
            var src = "^"
            for ch in glob {
                if ch == "*" { src += ".*" } else if ch == "?" { src += "." }
                else { if ".+^${}()|\\[]".contains(ch) { src += "\\" }; src.append(ch) }
            }
            re = regex(src + "$", ignoreCase: ic)
            if re == nil { return unsupported("That name pattern is not simulated yet.", st) }
        }
        let type = st.value("-type")
        if let type, !["f", "d"].contains(type) { return unsupported("-type \(type) is not simulated yet.", st) }
        let maxDepth = st.value("-maxdepth").flatMap { Int($0) } ?? Int.max
        let minDepth = st.value("-mindepth").flatMap { Int($0) } ?? 0
        var out: [String] = []
        func walk(_ n: Node, _ path: String, _ depth: Int) {
            let okType = type == nil || (type == "d") == n.isDirectory
            let okName = re.map { test($0, n.name) } ?? true
            if depth >= minDepth && okType && okName { out.append(path) }
            if depth < maxDepth {
                var base = path
                if base.hasSuffix("/") { base.removeLast() }
                for c in n.children.sorted(by: { $0.name < $1.name }) { walk(c, "\(base)/\(c.name)", depth + 1) }
            }
        }
        walk(root, start, 0)
        var r = ok(st, out)
        r.note = "Real find lists in the folder’s own order, which can differ from this."
        return r
    }

    private static func echo(_ st: CommandExplainer.Stage) -> StageResult {
        if let bad = usedOutside(st, ["-n"]) { return unsupported("\(bad) is not simulated yet.", st) }
        return ok(st, [argVals(st).joined(separator: " ")])
    }

    private static func sed(_ st: CommandExplainer.Stage, _ stdin: [String]?) -> StageResult {
        let bad = usedOutside(st, ["-n", "-E", "-e"])
        if st.has("-i") { return StageResult(status: .skipped, stage: st, message: "sed -i rewrites the file, so it is not simulated. Drop -i to see what it would print.") }
        if let bad { return notYet(bad, st) }
        let args = argVals(st)
        let script = st.value("-e") ?? args.first
        let files = st.value("-e") != nil ? args : Array(args.dropFirst())
        guard let script else { return StageResult(status: .waiting, stage: st, message: "sed needs an edit to apply, such as 's/old/new/g'.") }
        let i = lines(st, stdin, files)
        if let early = i.early { var e = early; e.from = nil; return e }
        if let sub = groups("^s(.)(.*?)\\1(.*?)\\1([gi]*)$", script) {
            let flags = sub[4] ?? ""
            guard let re = patternRegex(sub[2] ?? "", extended: st.has("-E"), fixed: false, ignoreCase: flags.contains("i"), word: false) else {
                return unsupported("That pattern is not simulated yet.", st)
            }
            if st.has("-n") { return unsupported("-n with s///p is not simulated yet.", st) }
            var template = ""
            let rep = Array(sub[3] ?? "")
            var k = 0
            while k < rep.count {
                let ch = rep[k]
                if ch == "\\", k + 1 < rep.count, rep[k + 1].isNumber { template += "$" + String(rep[k + 1]); k += 2; continue }
                if ch == "&" { template += "$0" } else if ch == "$" || ch == "\\" { template += "\\" + String(ch) } else { template.append(ch) }
                k += 1
            }
            let out = i.lines.map { line -> String in
                let ns = line as NSString
                let range = NSRange(location: 0, length: ns.length)
                if flags.contains("g") { return re.stringByReplacingMatches(in: line, range: range, withTemplate: template) }
                guard let m = re.firstMatch(in: line, range: range) else { return line }
                return ns.replacingCharacters(in: m.range, with: re.replacementString(for: m, in: line, offset: 0, template: template))
            }
            return ok(st, out, from: Array(out.indices))
        }
        if st.has("-n"), let p = groups("^([0-9]+)(?:,([0-9]+))?p$", script), let a = p[1].flatMap({ Int($0) }) {
            let b = p[2].flatMap { Int($0) } ?? a
            let idx = i.lines.indices.filter { $0 + 1 >= a && $0 + 1 <= b }
            return ok(st, idx.map { i.lines[$0] }, from: idx)
        }
        return unsupported("The edit “\(script)” is not simulated yet. Only s/old/new/ and -n 'N,Mp' are.", st)
    }

    private static func awk(_ st: CommandExplainer.Stage, _ stdin: [String]?) -> StageResult {
        if let bad = usedOutside(st, ["-F"]) { return notYet(bad, st) }
        let args = argVals(st)
        guard let prog = args.first else { return StageResult(status: .waiting, stage: st, message: "awk needs a program, such as '{print $1}'.") }
        guard let m = groups("^\\s*(?:/(.*)/\\s*)?\\{\\s*print\\s*([^}]*)\\}\\s*$", prog) else {
            return unsupported("Only  { print $1, $3 }  (optionally after /pattern/) is simulated.", st)
        }
        let list = (m[2] ?? "").trimmingCharacters(in: .whitespaces)
        let cols = list.isEmpty ? ["$0"] : list.components(separatedBy: ",").map { $0.trimmingCharacters(in: .whitespaces) }
        if cols.contains(where: { !isMatch("^\\$[0-9]+$", $0) }) { return unsupported("Only plain column references like $1 are simulated.", st) }
        let i = lines(st, stdin, Array(args.dropFirst()))
        if let early = i.early { var e = early; e.from = nil; return e }
        var filter: NSRegularExpression?
        if let p = m[1] { filter = regex(p); if filter == nil { return unsupported("That pattern is not simulated yet.", st) } }
        let sep = st.value("-F")
        var rows: [String] = [], from: [Int] = []
        for (idx, l) in i.lines.enumerated() {
            if let filter, !test(filter, l) { continue }
            let f = fields(l, separator: sep)
            rows.append(cols.map { c in c == "$0" ? l : ((Int(c.dropFirst()).map { $0 >= 1 && $0 <= f.count ? f[$0 - 1] : "" }) ?? "") }.joined(separator: " "))
            from.append(idx)
        }
        return ok(st, rows, from: from)
    }

    private static func pbcopy(_ st: CommandExplainer.Stage, _ stdin: [String]?) -> StageResult {
        guard let stdin else { return StageResult(status: .waiting, stage: st, message: "pbcopy copies what is piped into it.") }
        var r = ok(st, [])
        r.sink = "Copied \(plural(stdin.count, "line")) to the clipboard. Nothing is printed."
        r.consumesAll = true
        return r
    }

    private static let mutating: Set<String> = ["cp", "mv", "rm", "mkdir", "ln", "chmod", "chown", "tar", "zip", "unzip", "rsync", "scp", "git", "defaults",
                                                "make", "swift", "cargo", "npm", "brew", "docker", "kill", "diskutil", "caffeinate", "ssh", "ssh-keygen",
                                                "curl", "open", "tmux", "xargs", "sudo", "nmap", "tshark", "wireshark"]

    // MARK: A pipeline

    private static func run(_ stages: [CommandExplainer.Stage], linkBefore: String?) -> Pipeline {
        var results: [StageResult] = []
        var stdin: [String]?
        var blocked: Int?
        for (k, st) in stages.enumerated() {
            let isLast = k == stages.count - 1
            let toTerminal = isLast && !st.redirects.contains { [">", ">>", "&>", "&>>"].contains($0.op) }
            var r: StageResult
            if st.command == nil { r = StageResult(status: .waiting, stage: st, message: "Nothing to run here yet.") }
            else if let b = blocked { r = StageResult(status: .blocked, stage: st, message: "Waiting on step \(b + 1), which cannot be previewed.") }
            else if st.prefixes.contains(where: { $0.value == "sudo" }) {
                r = StageResult(status: .skipped, stage: st, message: "sudo changes how a command runs with the system, so it is not simulated.")
            } else if st.commandIsPlaceholder {
                r = ok(st, ["line one", "line two", "line three", "line four", "line five", "line six"])
            } else {
                let c = st.command ?? ""
                switch c {
                case "ls": r = ls(st, toTerminal: toTerminal)
                case "cat": r = cat(st, stdin)
                case "head": r = headTail(st, stdin, head: true)
                case "tail": r = headTail(st, stdin, head: false)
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
                default:
                    if c == "git" { r = StageResult(status: .skipped, stage: st, message: "git works on a repository, so it is not simulated here. The diagram above shows the effect.") }
                    else if mutating.contains(c) { r = StageResult(status: .skipped, stage: st, message: "\(c) changes things or reaches outside this Mac, so a made-up preview would only be a guess. Nothing is run.") }
                    else { r = StageResult(status: .skipped, stage: st, message: "\(c) is not simulated in this preview.") }
                }
            }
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
        return Pipeline(stages: results, linkBefore: linkBefore, redirect: redirect)
    }
}
