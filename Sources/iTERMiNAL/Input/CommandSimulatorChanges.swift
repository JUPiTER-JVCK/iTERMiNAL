import Foundation

/// Before-and-after previews for commands that change files. Nothing is run: each command
/// is carried out on a copy of a small made-up folder, and the two copies are shown side
/// by side. Foundation only.
extension CommandSimulator {

    // MARK: What a change looks like

    struct Change: Equatable {
        struct Row: Equatable {
            enum Mark: Equatable { case same, removed, added, changed }
            /// The tree lines in front of the name, such as "│   └── ". Empty for a list.
            var branch: String
            var name: String
            var mark: Mark
            /// What happened to it: "removed", "new", "rwxr-xr-x".
            var note: String?
        }
        /// The folder shown, or what the rows are ("Processes").
        var title: String
        var before: [Row]
        var after: [Row]
        var summary: String
    }

    // MARK: The made-up folders

    struct Scene {
        var path: String
        var root: Node
    }

    private static func folder(_ name: String, _ children: [Node]) -> Node {
        dir(name, Stamp(12, 1, 10, 0), size: 32 * (children.count + 2), links: children.count + 2, children)
    }

    private static func picture(_ name: String, _ minute: Int) -> Node {
        file(name, Stamp(11, 14, 18, minute), size: name.hasSuffix(".gif") ? 311_296 : 2_097_152)
    }

    /// Three photos and three animations: the folder a wildcard example needs.
    static let pictures = Scene(path: "~/pictures", root: folder(".", [
        picture("1.jpg", 1), picture("2.jpg", 2), picture("3.jpg", 3),
        picture("1.gif", 4), picture("2.gif", 5), picture("3.gif", 6),
    ]))

    /// Logs, notes, a build folder and archives: something for every file command.
    static let workspace = Scene(path: "~/work", root: folder(".", [
        file("app.log", Stamp(12, 3, 8, 40), content: "service started\nlistening on port 3000\nrequest handled"),
        file("error.log", Stamp(12, 2, 22, 15), content: "connection refused\nretrying"),
        file("notes.txt", Stamp(12, 3, 8, 55), content: "buy milk\ncall the bank"),
        file("todo.txt", Stamp(12, 1, 9, 30), content: "write the report\nbook flights"),
        file("script.sh", Stamp(11, 21, 10, 2), content: "#!/bin/sh\necho hello"),
        file("report.pdf", Stamp(12, 2, 17, 40), size: 48 * 1024),
        file("archive.zip", Stamp(11, 1, 12, 0), size: 5 * 1_048_576),
        file("backup.tar.gz", Stamp(10, 14, 20, 11), size: 24 * 1_048_576),
        folder("build", [file("app", Stamp(12, 2, 15, 0), size: 1_572_864, mode: "rwxr-xr-x"), file("app.o", Stamp(12, 2, 14, 59), size: 262_144)]),
        folder("drafts", [file("idea.txt", Stamp(11, 30, 9, 15), content: "a better map"), file("plan.txt", Stamp(11, 29, 16, 0), content: "ship in March")]),
        folder("empty", []),
    ]))

    static var atlas: Scene { Scene(path: "~/projects/atlas", root: tree) }

    /// The first made-up folder that has everything the command reads; the workspace if none does.
    static func scene(reading words: [ShellWord]) -> Scene {
        let wanted = words.flatMap { $0.quoted ? [$0.value] : braces($0.value) }.filter { !parts($0).isEmpty }
        guard !wanted.isEmpty else { return workspace }
        return [pictures, workspace, atlas].first { s in
            wanted.allSatisfy { isWildcard($0) ? !matches($0, in: s.root).isEmpty : lookUp(parts($0), in: s.root) != nil }
        } ?? workspace
    }

    // MARK: Paths

    static func parts(_ path: String) -> [String] {
        path.split(separator: "/").map(String.init).filter { $0 != "." }
    }

    static func lookUp(_ path: [String], in root: Node) -> Node? {
        var node = root
        for part in path {
            guard let next = node.children.first(where: { $0.name == part }) else { return nil }
            node = next
        }
        return node
    }

    private static func edit(_ node: inout Node, at path: ArraySlice<String>, _ body: (inout Node) -> Void) {
        guard let first = path.first else { body(&node); return }
        guard let i = node.children.firstIndex(where: { $0.name == first }) else { return }
        edit(&node.children[i], at: path.dropFirst(), body)
    }

    private static func remove(_ path: [String], from root: inout Node) {
        guard let name = path.last else { return }
        edit(&root, at: path.dropLast()) { $0.children.removeAll { $0.name == name } }
    }

    /// Adds `node` to the folder at `path`, replacing anything of the same name.
    private static func put(_ node: Node, in path: [String], of root: inout Node) {
        edit(&root, at: path[...]) { parent in
            if let i = parent.children.firstIndex(where: { $0.name == node.name }) { parent.children[i] = node }
            else { parent.children.append(node) }
        }
    }

    private static func makeFolders(_ path: [String], in root: inout Node) {
        guard !path.isEmpty else { return }
        for depth in 1...path.count where lookUp(Array(path.prefix(depth)), in: root) == nil {
            var made = folder(path[depth - 1], [])
            made.mtime = now
            put(made, in: Array(path.prefix(depth - 1)), of: &root)
        }
    }

    private static func visit(_ node: inout Node, deep: Bool, _ body: (inout Node) -> Void) {
        body(&node)
        if deep { for i in node.children.indices { visit(&node.children[i], deep: true, body) } }
    }

    // MARK: What the shell does first

    struct ShellWord {
        var value: String
        var quoted: Bool
    }

    static func isWildcard(_ s: String) -> Bool { s.contains("*") || s.contains("?") || (s.contains("[") && s.contains("]")) }

    /// The most words one brace list is written out into. The preview runs as you type.
    private static let braceLimit = 500

    /// `{a,b}`, `{1..5}` and `{a..c}`, which zsh writes out before looking for files.
    /// A list too long to preview is left as typed.
    static func braces(_ s: String) -> [String] {
        var count = 0
        return writtenOut(s, &count) ?? [s]
    }

    private static func writtenOut(_ s: String, _ count: inout Int) -> [String]? {
        let chars = Array(s)
        for open in chars.indices where chars[open] == "{" {
            var depth = 0
            var close: Int?
            var commas: [Int] = []
            for j in open..<chars.count {
                if chars[j] == "{" { depth += 1 }
                else if chars[j] == "}" { depth -= 1; if depth == 0 { close = j; break } }
                else if chars[j] == "," && depth == 1 { commas.append(j) }
            }
            guard let close else { continue }
            var items: [String]?
            if commas.isEmpty {
                items = braceRange(String(chars[(open + 1)..<close]))
            } else {
                var from = open + 1
                var list: [String] = []
                for end in commas + [close] { list.append(String(chars[from..<end])); from = end + 1 }
                items = list
            }
            guard let items else { continue }
            let head = String(chars[..<open]), tail = String(chars[(close + 1)...])
            var out: [String] = []
            for item in items {
                guard let more = writtenOut(head + item + tail, &count) else { return nil }
                out += more
            }
            return out
        }
        count += 1
        return count > braceLimit ? nil : [s]
    }

    /// `1..5`, `01..10`, `1..9..2` or `a..c`.
    private static func braceRange(_ body: String) -> [String]? {
        if let g = groups("^(-?[0-9]+)\\.\\.(-?[0-9]+)(?:\\.\\.-?([0-9]+))?$", body),
           let x = g[1], let y = g[2], let a = Int(x), let b = Int(y) {
            let step = max(1, Int(g[3] ?? "1") ?? 1)
            let (span, overflowed) = b.subtractingReportingOverflow(a)
            guard !overflowed, span.magnitude / step.magnitude <= UInt(braceLimit) else { return nil }
            // A leading zero pads every number to the same width.
            let padded = [x, y].contains { isMatch("^-?0[0-9]", $0) }
            let width = max(x.count, y.count)
            return stride(from: a, through: b, by: a <= b ? step : -step).map { padded ? String(format: "%0*ld", width, $0) : String($0) }
        }
        if let g = groups("^([A-Za-z])\\.\\.([A-Za-z])$", body),
           let a = g[1]?.unicodeScalars.first?.value, let b = g[2]?.unicodeScalars.first?.value {
            return stride(from: Int(a), through: Int(b), by: a <= b ? 1 : -1).compactMap { UnicodeScalar($0).map { String(Character($0)) } }
        }
        return nil
    }

    private static func wildcard(_ part: String) -> NSRegularExpression? {
        var source = "^"
        // A run of stars means one, and as many `.*` would take for ever to match.
        for ch in part.replacingOccurrences(of: "\\*{2,}", with: "*", options: .regularExpression) {
            switch ch {
            case "*": source += ".*"
            case "?": source += "."
            case "[", "]": source.append(ch)
            default: source += NSRegularExpression.escapedPattern(for: String(ch))
            }
        }
        return regex(source + "$")
    }

    /// The paths in `root` that a wildcard matches, sorted, as the shell lists them.
    static func matches(_ pattern: String, in root: Node) -> [String] {
        var found: [(path: String, node: Node)] = [("", root)]
        for part in parts(pattern) {
            let re = isWildcard(part) ? wildcard(part) : nil
            found = found.flatMap { here in
                here.node.children.filter { child in
                    if child.name.hasPrefix(".") && !part.hasPrefix(".") { return false }
                    return re.map { test($0, child.name) } ?? (child.name == part)
                }.map { (here.path.isEmpty ? $0.name : here.path + "/" + $0.name, $0) }
            }
        }
        return found.filter { !$0.path.isEmpty && (!pattern.hasSuffix("/") || $0.node.isDirectory) }.map(\.path).sorted()
    }

    struct Expansion {
        var words: [String] = []
        var notes: [String] = []
        var error: String?
    }

    static func expand(_ words: [ShellWord], command: String, in root: Node) -> Expansion {
        var result = Expansion()
        for w in words {
            if w.quoted { result.words.append(w.value); continue }
            var here: [String] = []
            for word in braces(w.value) {
                guard isWildcard(word) else { here.append(word); continue }
                let found = matches(word, in: root)
                if found.isEmpty { result.error = "zsh: no matches found: \(word)"; return result }
                here += found
            }
            if here == [w.value] && isMatch("\\{[^{}]*(,|\\.\\.)[^{}]*\\}", w.value) { result.notes.append("That list is too long to preview.") }
            if here != [w.value] { result.notes.append("zsh turns \(w.value) into \(here.joined(separator: " ")) before \(command) sees it.") }
            result.words += here
        }
        return result
    }

    // MARK: Placeholders

    /// A made-up value for a placeholder, chosen so the command has something to work on.
    static func changeValue(_ inner: String, command: String, flags: Set<String>) -> String {
        if isMatch("^[0-7]{3,4}$", inner) || inner.contains("*") { return inner }
        let creating = flags.contains("-c") || command == "zip"
        let name = inner.lowercased()
        if name.hasPrefix("archive") {
            if command == "tar" { return creating ? "new.tar.gz" : "backup.tar.gz" }
            return creating ? "new.zip" : "archive.zip"
        }
        let fresh = command == "touch"
        switch name {
        case "file", "source", "old_name", "reference": return fresh ? "new.txt" : "notes.txt"
        case "file1": return fresh ? "a.txt" : "notes.txt"
        case "file2": return fresh ? "b.txt" : "todo.txt"
        case "file3": return fresh ? "c.txt" : "app.log"
        case "folder", "dir", "directory":
            if command == "mkdir" { return "projects" }
            if command == "unzip" || command == "tar" && !creating { return "unpacked" }
            if command == "rmdir" || command == "rm" && flags.contains("-d") && !flags.contains("-r") { return "empty" }
            return "drafts"
        case "path/to/folder": return "projects/web/css"
        case "project": return "site"
        case "target":
            if command == "ln" { return "notes.txt" }
            return flags.contains("-R") ? "drafts-copy" : "copy.txt"
        case "destination", "dest", "new_name": return "renamed.txt"
        case "link", "link_name": return "shortcut.txt"
        case "user": return "ana"
        case "group": return "admin"
        case "mode": return "755"
        case "path/in/archive": return command == "unzip" ? "archive/readme.txt" : "backup/readme.txt"
        default: return inner
        }
    }

    private static func filled(_ text: String, command: String, flags: Set<String>) -> String {
        var result = text
        while let open = result.range(of: "{{"), let close = result.range(of: "}}", range: open.upperBound..<result.endIndex) {
            let inner = String(result[open.upperBound..<close.lowerBound])
            result.replaceSubrange(open.lowerBound..<close.upperBound, with: changeValue(inner, command: command, flags: flags))
        }
        return result
    }

    // MARK: Carrying a command out

    struct FileRun {
        var command: String
        var flags: Set<String>
        var values: [String: String] = [:]
        var args: [String]
        /// What `zip -x`, `unzip -x` and `tar --exclude=` leave out.
        var excludes: [String] = []
    }

    struct Outcome {
        var out: [String] = []
        var err: [String] = []
        var notes: [String] = []
    }

    /// The flags each command is worked out with. Any other leaves it to a sample, or unsaid.
    static let modelled: [String: Set<String>] = [
        "rm": ["-r", "-R", "-f", "-i", "-d", "-v", "-I", "-P", "-x"],
        "rmdir": ["-p", "-v"],
        "mkdir": ["-p", "-v", "-m"],
        "touch": ["-c", "-a", "-m", "-d", "-t", "-r", "-A", "-h"],
        "mv": ["-f", "-i", "-n", "-v", "-h"],
        "cp": ["-R", "-r", "-a", "-f", "-i", "-n", "-v", "-p", "-c", "-P", "-L", "-H", "-x"],
        "ln": ["-s", "-f", "-n", "-h", "-v", "-i", "-F"],
        "chmod": ["-R", "-v", "-f", "-h"],
        "chown": ["-R", "-v", "-f", "-h", "-n"],
        "chgrp": ["-R", "-v", "-f", "-h", "-n"],
        "gzip": ["-k", "-d", "-v", "-f", "-9", "-1", "-q", "-r", "-S"],
        "gunzip": ["-k", "-v", "-f", "-q", "-r", "-S"],
        "zip": ["-r", "-q", "-e", "-u", "-9", "-j", "-v", "-x", "-P", "-b", "-n", "--output-file", "-MM", "-sv", "-c", "-z", "-m"],
        "unzip": ["-o", "-q", "-d", "-n", "-l", "-f", "-x", "-P"],
        "tar": ["-c", "-x", "-t", "-f", "-z", "-j", "-J", "-v", "-C", "-a", "-p", "-k", "-w", "--exclude="],
    ]

    /// Does what the command would to `root`. Nil when this use of it is not worked out.
    static func perform(_ run: FileRun, on root: inout Node) -> Outcome? {
        var o = Outcome()
        let c = run.command
        func has(_ names: String...) -> Bool { names.contains { run.flags.contains($0) } }
        func missing(_ path: String) { o.err.append("\(c): \(path): No such file or directory") }

        // Only the made-up folder can be drawn: `/`, `~` and `..` are somewhere else.
        var places = run.args
        if ["chmod", "chown", "chgrp"].contains(c) || c == "ln" && has("-s") { places = Array(places.dropFirst()) }
        if c == "tar" { places += [run.values["-C"], run.values["-f"]].compactMap { $0 } }
        if c == "unzip" { places = Array(places.prefix(1)) + [run.values["-d"]].compactMap { $0 } }
        if let away = places.first(where: { isOutside($0) && !(c == "rm" && $0 == "..") }) {
            if c == "rm" && away == "/" {
                o.err.append("rm: \"/\" may not be removed")
            } else if c == "rm" && (away == "~" || away == "~/") && has("-r", "-R") {
                o.notes.append("This deletes everything in your home folder. There is no undo.")
            } else {
                o.notes.append("\(away) is outside the made-up folder, so nothing is drawn.")
            }
            return o
        }

        switch c {
        case "rm":
            // `-I` asks once, and only for more than three files or a whole folder.
            let asks = has("-i") || has("-I") && (run.args.count > 3 || has("-r", "-R") && run.args.contains { lookUp(parts($0), in: root)?.isDirectory == true })
            for a in run.args {
                let p = parts(a)
                if p.isEmpty || p.last == ".." { o.err.append("rm: \".\" and \"..\" may not be removed"); continue }
                guard let node = lookUp(p, in: root) else { if !has("-f") { missing(a) }; continue }
                if node.isDirectory && !has("-r", "-R") {
                    if !has("-d") { o.err.append("rm: \(a): is a directory"); continue }
                    if !node.children.isEmpty { o.err.append("rm: \(a): Directory not empty"); continue }
                }
                remove(p, from: &root)
                if has("-v") { o.out.append(a) }
            }
            if asks { o.notes.append("It asks first; this shows what happens if you answer y.") }
            else if o.err.isEmpty { o.notes.append("rm does not use the Trash. There is no undo.") }

        case "rmdir":
            for a in run.args {
                var p = parts(a)
                guard !p.isEmpty, let node = lookUp(p, in: root) else { missing(a); continue }
                guard node.isDirectory else { o.err.append("rmdir: \(a): Not a directory"); continue }
                guard node.children.isEmpty else { o.err.append("rmdir: \(a): Directory not empty"); continue }
                remove(p, from: &root)
                if has("-v") { o.out.append(a) }
                if has("-p") {
                    p.removeLast()
                    while !p.isEmpty, lookUp(p, in: root)?.children.isEmpty == true { remove(p, from: &root); p.removeLast() }
                }
            }

        case "mkdir":
            for a in run.args {
                let p = parts(a)
                if lookUp(p, in: root) != nil { if !has("-p") { o.err.append("mkdir: \(a): File exists") }; continue }
                if !has("-p") && lookUp(Array(p.dropLast()), in: root) == nil { missing(p.dropLast().joined(separator: "/")); continue }
                makeFolders(p, in: &root)
                if let m = run.values["-m"], let mode = modeString(m, from: "rwxr-xr-x", isDirectory: true) {
                    edit(&root, at: p[...]) { $0.mode = mode }
                }
                if has("-v") { o.out.append(a) }
            }

        case "touch":
            for a in run.args {
                let p = parts(a)
                if lookUp(p, in: root) != nil {
                    if has("-a") && !has("-m") { o.notes.append("-a changes only the access time of \(a), which this view does not show.") }
                    else { edit(&root, at: p[...]) { $0.mtime = now } }
                    continue
                }
                if has("-c", "-h", "-A") { o.notes.append("\(a) does not exist, and it is not created."); continue }
                guard let name = p.last, lookUp(Array(p.dropLast()), in: root) != nil else { missing(a); continue }
                put(file(name, now), in: Array(p.dropLast()), of: &root)
            }

        case "mv", "cp":
            guard run.args.count >= 2, let last = run.args.last else { o.err.append("usage: \(c) source ... target"); break }
            let sources = run.args.dropLast()
            let target = parts(last)
            let intoFolder = lookUp(target, in: root)?.isDirectory == true
            if !intoFolder && (sources.count > 1 || last.hasSuffix("/")) { o.err.append("\(c): \(last) is not a directory"); break }
            for s in sources {
                let from = parts(s)
                guard !from.isEmpty, var node = lookUp(from, in: root) else { missing(s); continue }
                if c == "cp" && node.isDirectory && !has("-R", "-r", "-a") { o.err.append("cp: \(s) is a directory (not copied)."); continue }
                // `cp -R drafts/ there` copies what is in drafts, not the folder itself.
                if c == "cp" && s.hasSuffix("/") && node.isDirectory && intoFolder && target != from {
                    for child in node.children {
                        let path = target + [child.name]
                        if lookUp(path, in: root) != nil {
                            if has("-n") { o.notes.append("\(path.joined(separator: "/")) exists, so -n leaves it alone."); continue }
                            if has("-i") { o.notes.append("It asks before replacing \(path.joined(separator: "/")); this shows what happens if you answer y.") }
                        }
                        var copy = child
                        if !has("-p", "-a") { copy.mtime = now }
                        put(copy, in: target, of: &root)
                        if has("-v") { o.out.append("\(s)\(child.name) -> \(path.joined(separator: "/"))") }
                    }
                    continue
                }
                let to = intoFolder ? target + [node.name] : target
                let shown = to.joined(separator: "/")
                if to == from { o.err.append("\(c): \(s) and \(shown) are identical"); continue }
                if to.starts(with: from) { o.err.append("\(c): cannot put \(s) inside itself"); continue }
                guard let name = to.last, lookUp(Array(to.dropLast()), in: root)?.isDirectory == true else { missing(last); continue }
                if lookUp(to, in: root) != nil {
                    if has("-n") { o.notes.append("\(shown) exists, so -n leaves it alone."); continue }
                    if has("-i") { o.notes.append("It asks before replacing \(shown); this shows what happens if you answer y.") }
                    else if !has("-f") { o.notes.append("\(shown) is replaced without asking. -i would ask first.") }
                }
                node.name = name
                if c == "cp" && !has("-p", "-a") { node.mtime = now }
                if c == "mv" { remove(from, from: &root) }
                put(node, in: Array(to.dropLast()), of: &root)
                if has("-v") { o.out.append("\(s) -> \(shown)") }
            }

        case "ln":
            guard let first = run.args.first else { return nil }
            var sources = [first]
            var target = run.args.count > 1 ? run.args[1] : (parts(first).last ?? first)
            // With more than two names, the last is the folder all the links go in.
            if run.args.count > 2, let last = run.args.last {
                guard lookUp(parts(last), in: root)?.isDirectory == true else { o.err.append("ln: \(last): Not a directory"); break }
                sources = Array(run.args.dropLast())
                target = last
            }
            var hard = false
            for source in sources {
                // `-F` replaces a folder instead of putting the link inside it.
                let replacesFolder = has("-F") && has("-s")
                var to = parts(target)
                if !replacesFolder, lookUp(to, in: root)?.isDirectory == true, let n = parts(source).last { to.append(n) }
                guard let name = to.last, lookUp(Array(to.dropLast()), in: root) != nil else { missing(target); continue }
                if let there = lookUp(to, in: root) {
                    if replacesFolder && there.isDirectory && !there.children.isEmpty { o.err.append("ln: \(target): Directory not empty"); continue }
                    if !has("-f", "-i") && !(replacesFolder && there.isDirectory) { o.err.append("ln: \(to.joined(separator: "/")): File exists"); continue }
                    if has("-i") { o.notes.append("It asks before replacing \(to.joined(separator: "/")); this shows what happens if you answer y.") }
                }
                if has("-s") {
                    var link = file(name, now, size: source.utf8.count, mode: "rwxr-xr-x")
                    link.linkTarget = source
                    if lookUp(parts(source), in: root) == nil { o.notes.append("\(source) does not exist, so the link points at nothing.") }
                    put(link, in: Array(to.dropLast()), of: &root)
                } else {
                    guard var original = lookUp(parts(source), in: root) else { missing(source); continue }
                    guard !original.isDirectory else { o.err.append("ln: \(source): Is a directory"); continue }
                    original.name = name
                    put(original, in: Array(to.dropLast()), of: &root)
                    hard = true
                }
                if has("-v") { o.out.append("\(to.joined(separator: "/")) \(has("-s") ? "->" : "=>") \(source)") }
            }
            if hard { o.notes.append("A hard link is the same file under a second name.") }

        case "chmod":
            guard let mode = run.args.first, run.args.count > 1, modeString(mode, from: "rw-r--r--", isDirectory: false) != nil else { return nil }
            for a in run.args.dropFirst() {
                let p = parts(a)
                guard let node = lookUp(p, in: root) else { missing(a); continue }
                if has("-v") { o.out += listing(a, node, deep: has("-R")) }
                edit(&root, at: p[...]) { node in
                    visit(&node, deep: has("-R")) { n in
                        if let m = modeString(mode, from: n.mode, isDirectory: n.isDirectory) { n.mode = m }
                    }
                }
            }

        case "chown", "chgrp":
            guard let who = run.args.first, run.args.count > 1 else { return nil }
            let pieces = c == "chgrp" ? ["", who] : who.components(separatedBy: ":")
            for a in run.args.dropFirst() {
                let p = parts(a)
                guard let node = lookUp(p, in: root) else { missing(a); continue }
                if has("-v") { o.out += listing(a, node, deep: has("-R")) }
                edit(&root, at: p[...]) { node in
                    visit(&node, deep: has("-R")) { n in
                        if let user = pieces.first, !user.isEmpty { n.owner = user }
                        if pieces.count > 1 && !pieces[1].isEmpty { n.group = pieces[1] }
                    }
                }
            }
            if c == "chown" { o.notes.append("On a real Mac, giving a file to someone else needs sudo.") }

        case "gzip", "gunzip":
            let unpack = c == "gunzip" || has("-d")
            let suffix = run.values["-S"] ?? ".gz"
            func packed(_ name: String) -> String? {
                [suffix, ".gz"].first { !$0.isEmpty && name.hasSuffix($0) && name.count > $0.count }
            }
            // `-r` takes each file in a folder in turn.
            var files: [String] = []
            for a in run.args {
                if has("-r"), let node = lookUp(parts(a), in: root), node.isDirectory {
                    let top = a.hasSuffix("/") ? String(a.dropLast()) : a
                    files += listing(top, node, deep: true).filter { path in
                        lookUp(parts(path), in: root)?.isDirectory == false && (!unpack || packed(path) != nil)
                    }
                } else {
                    files.append(a)
                }
            }
            for a in files {
                let p = parts(a)
                guard let node = lookUp(p, in: root), let name = p.last else { missing(a); continue }
                if node.isDirectory { o.err.append("gzip: \(a) is a directory -- ignored"); continue }
                var made = node
                if unpack {
                    guard let end = packed(name) else { o.err.append("gzip: \(a): unknown suffix -- ignored"); continue }
                    made.name = String(name.dropLast(end.count))
                    made.size = node.size * 3
                } else {
                    made.name = name + suffix
                    made.size = max(32, node.size / 3)
                    made.content = nil
                }
                if !has("-k") { remove(p, from: &root) }
                put(made, in: Array(p.dropLast()), of: &root)
                if has("-v") {
                    let path = (p.dropLast() + [made.name]).joined(separator: "/")
                    o.out.append("\(a):\t  66.7% -- \(has("-k") ? "created" : "replaced with") \(path)")
                }
            }

        case "zip":
            guard run.args.count >= 2 else { return nil }
            let archive = run.args[0].contains(".") ? run.args[0] : run.args[0] + ".zip"
            var entries: [(path: String, file: String, isDirectory: Bool, top: Bool)] = []
            var unmatched = false
            for a in run.args.dropFirst() {
                guard let node = lookUp(parts(a), in: root) else { o.err.append("zip warning: name not matched: \(a)"); unmatched = true; continue }
                let top = a.hasSuffix("/") ? String(a.dropLast()) : a
                entries.append((top, top, node.isDirectory, true))
                if node.isDirectory {
                    if has("-r") { entries += listing(top, node, deep: true).dropFirst().map { ($0, $0, lookUp(parts($0), in: root)?.isDirectory == true, false) } }
                    else { o.notes.append("Without -r only the folder’s name goes in, not what is in it.") }
                }
            }
            entries.removeAll { entry in run.excludes.contains { glob($0, entry.path + (entry.isDirectory ? "/" : "")) } }
            // `-j` stores the files alone, without their folders.
            if has("-j") {
                entries = entries.filter { !$0.isDirectory }.map { (parts($0.path).last ?? $0.path, $0.file, false, $0.top) }
            }
            // `-MM`: one missing name and nothing is made.
            if has("-MM") && unmatched { break }
            o.out = entries.map { "  adding: \($0.path)\($0.isDirectory ? "/" : "") (deflated \($0.top ? 62 : 58)%)" }
            let to = parts(run.values["--output-file"] ?? archive)
            if !entries.isEmpty, let name = to.last {
                put(file(name, now, size: 2_097_152 * max(1, entries.filter(\.top).count)), in: Array(to.dropLast()), of: &root)
                if has("-m") {
                    for entry in entries where !entry.isDirectory { remove(parts(entry.file), from: &root) }
                    for folder in entries.filter(\.isDirectory).map({ parts($0.file) }).sorted(by: { $0.count > $1.count }) where lookUp(folder, in: root)?.children.isEmpty == true {
                        remove(folder, from: &root)
                    }
                    o.notes.append("-m deletes the originals once the archive is made.")
                }
            }
            if has("-c", "-z") { o.notes.append("zip then asks you to type a comment.") }
            if has("-q") { o.out = [] }

        case "unzip":
            guard let archive = run.args.first else { return nil }
            guard lookUp(parts(archive), in: root) != nil else { o.err.append("unzip:  cannot find or open \(archive)."); break }
            var inside = contents(of: archive)
            let wanted = Array(run.args.dropFirst())
            for name in wanted where !inside.children.contains(where: { glob(name, "\(inside.name)/\($0.name)") }) {
                o.err.append("caution: filename not matched:  \(name)")
            }
            inside.children = inside.children.filter { child in
                let path = "\(inside.name)/\(child.name)"
                return (wanted.isEmpty || wanted.contains { glob($0, path) }) && !run.excludes.contains { glob($0, path) }
            }
            if has("-l") {
                o.out = ["  Length      Date    Time    Name", "---------  ---------- -----   ----"]
                    + inside.children.map { "\(pad(String($0.size), 9))  12-03-2026 09:30   \(inside.name)/\($0.name)" }
                break
            }
            let into = run.values["-d"].map(parts) ?? []
            let there = into + [inside.name]
            let existing = lookUp(there, in: root)
            // `-f` only updates files that are already there.
            if has("-f") {
                inside.children = inside.children.filter { child in (existing?.children.first { $0.name == child.name }).map { $0.mtime.minutes < child.mtime.minutes } ?? false }
                o.notes.append("-f only updates files that are already there.")
            } else if has("-n") {
                inside.children = inside.children.filter { child in !(existing?.children.contains { $0.name == child.name } ?? false) }
            }
            if !inside.children.isEmpty {
                makeFolders(into, in: &root)
                if existing?.isDirectory == true { for child in inside.children { put(child, in: there, of: &root) } }
                else { put(inside, in: into, of: &root) }
            }
            if !has("-q") {
                let prefix = there.joined(separator: "/")
                o.out = ["Archive:  \(archive)"] + (existing == nil && !inside.children.isEmpty ? ["   creating: \(prefix)/"] : [])
                    + inside.children.map { "  inflating: \(prefix)/\($0.name)" }
            }

        case "tar":
            guard let archive = run.values["-f"] else { return nil }
            let folderArgument = run.values["-C"]
            if let c = folderArgument, lookUp(parts(c), in: root)?.isDirectory != true {
                o.err.append("tar: could not chdir to '\(c)'")
                break
            }
            let base = folderArgument.map(parts) ?? []
            func excluded(_ path: String) -> Bool {
                run.excludes.contains { pattern in glob(pattern, path) || parts(path).contains { glob(pattern, $0) } }
            }
            if has("-w") { o.notes.append("It asks before each file; this shows what happens if you answer y.") }
            if has("-c") {
                var added: [String] = []
                for a in run.args {
                    if lookUp(base + parts(a), in: root) == nil { o.err.append("tar: \(a): Cannot stat: No such file or directory") }
                    else if !excluded(a) { added.append(a) }
                }
                let to = parts(archive)
                if !added.isEmpty, let name = to.last { put(file(name, now, size: 3_145_728), in: Array(to.dropLast()), of: &root) }
                if has("-v") { o.out = added.map { "a \($0)" } }
            } else if has("-x", "-t") {
                guard lookUp(parts(archive), in: root) != nil else { o.err.append("tar: Error opening archive: Failed to open '\(archive)'"); break }
                var inside = contents(of: archive)
                let all = [inside.name + "/"] + inside.children.map { "\(inside.name)/\($0.name)" }
                func asked(_ name: String, _ path: String) -> Bool {
                    let want = parts(name).joined(separator: "/"), have = parts(path).joined(separator: "/")
                    return have == want || have.hasPrefix(want + "/") || glob(want, have)
                }
                for name in run.args where !all.contains(where: { asked(name, $0) }) { o.err.append("tar: \(name): Not found in archive") }
                let names = all.filter { path in (run.args.isEmpty || run.args.contains { asked($0, path) }) && !excluded(path) }
                if has("-t") { o.out = names; break }
                inside.children = inside.children.filter { names.contains("\(inside.name)/\($0.name)") }
                if !names.isEmpty {
                    if lookUp(base + [inside.name], in: root)?.isDirectory == true { for child in inside.children { put(child, in: base + [inside.name], of: &root) } }
                    else { put(inside, in: base, of: &root) }
                }
                if has("-v") { o.out = names.map { "x \($0)" } }
            } else {
                return nil
            }

        default:
            return nil
        }
        return o
    }

    /// A folder or file, and with `deep` everything under it, as paths.
    private static func listing(_ path: String, _ node: Node, deep: Bool) -> [String] {
        [path] + (deep ? node.children.flatMap { listing(path + "/" + $0.name, $0, deep: true) } : [])
    }

    /// Whether a pattern such as `*.log` matches a path. Here `*` crosses `/`.
    private static func glob(_ pattern: String, _ path: String) -> Bool {
        wildcard(pattern).map { test($0, path) } ?? (pattern == path)
    }

    /// A path that leads out of the made-up folder.
    static func isOutside(_ path: String) -> Bool {
        path.hasPrefix("/") || path.hasPrefix("~") || path.components(separatedBy: "/").contains("..")
    }

    /// What every made-up archive holds: a folder named after it, with two files.
    private static func contents(of archive: String) -> Node {
        let stem = (parts(archive).last ?? "archive").components(separatedBy: ".")[0]
        return folder(stem, [file("readme.txt", now, content: "what is inside"), file("data.csv", now, content: "id,name\n1,ana")])
    }

    /// `755`, `+x`, `go-rwx` or `u=rw,go=r` applied to a mode such as `rw-r--r--`.
    static func modeString(_ spec: String, from old: String, isDirectory: Bool) -> String? {
        var bits = old.map { $0 != "-" }
        guard bits.count == 9 else { return nil }
        if isMatch("^[0-7]{3,4}$", spec) {
            bits = spec.suffix(3).compactMap { $0.wholeNumberValue }.flatMap { [$0 & 4 != 0, $0 & 2 != 0, $0 & 1 != 0] }
        } else {
            for clause in spec.components(separatedBy: ",") {
                guard let g = groups("^([ugoa]*)([+=-])([rwxX]*)$", clause), let op = g[2] else { return nil }
                let who = g[1] ?? "", letters = g[3] ?? ""
                let classes = who.isEmpty || who.contains("a") ? [0, 1, 2] : "ugo".enumerated().filter { who.contains($0.element) }.map(\.offset)
                let runs = letters.contains("x") || letters.contains("X") && (isDirectory || bits[2] || bits[5] || bits[8])
                let wanted = [letters.contains("r"), letters.contains("w"), runs]
                for c in classes {
                    for k in 0..<3 {
                        if op == "=" { bits[c * 3 + k] = wanted[k] }
                        else if wanted[k] { bits[c * 3 + k] = op == "+" }
                    }
                }
            }
        }
        let letters: [Character] = ["r", "w", "x"]
        return String(bits.enumerated().map { i, on in on ? letters[i % 3] : "-" })
    }

    // MARK: Comparing the two folders

    private static func same(_ a: Node, _ b: Node) -> Bool {
        a.isDirectory == b.isDirectory && a.mode == b.mode && a.owner == b.owner && a.group == b.group
            && (a.isDirectory || a.size == b.size) && a.content == b.content && a.linkTarget == b.linkTarget && a.mtime.minutes == b.mtime.minutes
    }

    static func untouched(_ a: Node, _ b: Node) -> Bool {
        same(a, b) && a.children.count == b.children.count
            && a.children.allSatisfy { child in b.children.contains { $0.name == child.name && untouched(child, $0) } }
    }

    static func compare(_ before: Node, _ after: Node, title: String) -> Change {
        var old: [Change.Row] = [], new: [Change.Row] = []
        draw(before, against: after, prefix: "", isBefore: true, into: &old)
        draw(after, against: before, prefix: "", isBefore: false, into: &new)
        return Change(title: title, before: old, after: new, summary: summary(old, new))
    }

    static func summary(_ before: [Change.Row], _ after: [Change.Row]) -> String {
        let counts = [(before.filter { $0.mark == .removed }.count, "removed"),
                      (after.filter { $0.mark == .added }.count, "added"),
                      (after.filter { $0.mark == .changed }.count, "changed")]
        let said = counts.filter { $0.0 > 0 }.map { "\($0.0) \($0.1)" }
        return said.isEmpty ? "Nothing changes" : said.joined(separator: ", ")
    }

    /// One side of the comparison. A folder is opened only when something in it differs.
    private static func draw(_ node: Node, against other: Node?, prefix: String, isBefore: Bool, into rows: inout [Change.Row]) {
        func twin(_ child: Node) -> Node? { other?.children.first { $0.name == child.name } }
        // Hidden files stay hidden unless the command touches them.
        let shown = node.children.filter { child in
            !child.name.hasPrefix(".") || !(twin(child).map { untouched(child, $0) } ?? false)
        }
        for (i, child) in shown.enumerated() {
            let isLast = i == shown.count - 1
            let match = twin(child)
            var mark = Change.Row.Mark.same
            var note: String?
            if let match {
                if !same(child, match) {
                    mark = .changed
                    note = difference(isBefore ? child : match, isBefore ? match : child, isBefore: isBefore)
                }
            } else {
                mark = isBefore ? .removed : .added
                note = isBefore ? "removed" : "new"
            }
            var name = child.name
            if child.isDirectory { name += "/" } else if let target = child.linkTarget { name += " -> \(target)" }
            rows.append(Change.Row(branch: prefix + (isLast ? "└── " : "├── "), name: name, mark: mark, note: note))
            if child.isDirectory && !(match.map { untouched(child, $0) } ?? false) {
                draw(child, against: match, prefix: prefix + (isLast ? "    " : "│   "), isBefore: isBefore, into: &rows)
            }
        }
    }

    private static func difference(_ old: Node, _ new: Node, isBefore: Bool) -> String {
        if old.mode != new.mode { return isBefore ? old.mode : new.mode }
        if old.owner != new.owner || old.group != new.group { return isBefore ? "\(old.owner):\(old.group)" : "\(new.owner):\(new.group)" }
        if old.size != new.size || old.content != new.content || old.linkTarget != new.linkTarget { return isBefore ? "old contents" : "new contents" }
        return isBefore ? "old time" : "time updated"
    }

    // MARK: From a typed command

    /// The words the command reads from, which decide the folder it is shown in.
    private static func sources(_ command: String, _ words: [ShellWord], _ values: [String: String], _ flags: Set<String>) -> [ShellWord] {
        switch command {
        case "mkdir", "touch": return []
        case "mv", "cp": return Array(words.dropLast())
        case "chmod", "chown", "chgrp", "zip": return Array(words.dropFirst())
        case "ln", "unzip": return Array(words.prefix(1))
        case "tar": return flags.contains("-c") ? words : values["-f"].map { [ShellWord(value: $0, quoted: true)] } ?? []
        default: return words
        }
    }

    private struct FileCommand {
        var command: String
        var flags: Set<String>
        var values: [String: String]
        var words: [ShellWord]
        var excludes: [String] = []
    }

    /// `st` as a command that changes files. Nil when it is not one of those, or uses a flag
    /// that is not modelled.
    private static func fileCommand(_ st: CommandExplainer.Stage) -> FileCommand? {
        guard let command = st.command, let allowed = modelled[command] else { return nil }
        if usedOutside(st, Array(allowed)) != nil { return nil }
        var flags = Set(st.uses.flatMap { $0.entry.names })
        // Of the flags that settle what happens to an existing file, the last one typed wins.
        let rivals: [String] = ["cp", "mv"].contains(command) ? ["-f", "-i", "-n"] : command == "rm" ? ["-f", "-i", "-I"] : command == "ln" ? ["-f", "-i"] : []
        if let last = st.uses.compactMap({ use in use.entry.names.first(where: rivals.contains) }).last {
            flags.subtract(Set(rivals).subtracting([last]))
        }
        var values: [String: String] = [:]
        for use in st.uses {
            guard let value = use.value else { continue }
            for name in use.entry.names { values[name] = filled(value, command: command, flags: flags) }
        }
        var positional = st.positional
        var excludes: [String] = []
        // After `-x`, the names are the ones to leave out.
        if ["zip", "unzip"].contains(command), let x = st.uses.first(where: { $0.entry.names.contains("-x") }) {
            excludes = [x.value].compactMap { $0 } + positional.filter { $0.start > x.start }.map(\.value)
            // Typed ahead of the archive, `-x` has only its own value: the names after it are what to act on.
            if positional.contains(where: { $0.start < x.start }) { positional.removeAll { $0.start > x.start } }
            else { excludes = [x.value].compactMap { $0 } }
        }
        if command == "tar" { excludes = st.uses.filter { $0.entry.names.contains("--exclude=") }.compactMap(\.value) }
        let words = positional.map { ShellWord(value: filled($0.value, command: command, flags: flags), quoted: $0.quoted) }
        return FileCommand(command: command, flags: flags, values: values, words: words,
                           excludes: excludes.map { filled($0, command: command, flags: flags) })
    }

    /// The made-up folder a line starts in: the one that holds what its first command to
    /// read anything reads. Nil when none of them reads anything.
    static func startingScene(_ stages: [CommandExplainer.Stage]) -> Scene? {
        for st in stages {
            guard let c = fileCommand(st) else { continue }
            let read = sources(c.command, c.words, c.values, c.flags)
            if !read.isEmpty { return scene(reading: read) }
        }
        return nil
    }

    /// A command that changes files, worked out on a made-up folder, which is left changed
    /// in `carried` for the next command.
    static func changeFiles(_ st: CommandExplainer.Stage, in carried: inout Scene?) -> StageResult? {
        guard let parsed = fileCommand(st) else { return nil }
        let (command, flags, values, words) = (parsed.command, parsed.flags, parsed.values, parsed.words)
        if words.isEmpty && command != "tar" {
            return StageResult(status: .waiting, stage: st, message: "Say what \(command) should act on, and the preview shows the change.")
        }
        let place = carried ?? scene(reading: sources(command, words, values, flags))
        // A placeholder stands for something of yours, so the made-up folder gets one to act on.
        var before = place.root
        let invented = Set(zip(st.positional, words).filter { $0.0.value.contains("{{") }.map { $0.1.value })
        for word in sources(command, words, values, flags) where invented.contains(word.value) && !isWildcard(word.value) {
            let path = parts(word.value)
            guard let name = path.last, !word.value.hasPrefix("/"), !word.value.hasPrefix("~"), lookUp(path, in: before) == nil else { continue }
            let parent = Array(path.dropLast())
            makeFolders(command == "rmdir" ? path : parent, in: &before)
            if command != "rmdir" { put(file(name, now, size: 64), in: parent, of: &before) }
        }
        // tar will not make the folder `-C` names, so a blank one is made for it.
        if command == "tar", let folder = values["-C"], !isOutside(folder), st.value("-C")?.contains("{{") == true {
            makeFolders(parts(folder), in: &before)
        }
        let expansion = expand(words, command: command, in: before)
        if let error = expansion.error {
            var r = ok(st, [], from: [])
            r.err = [error]
            r.note = "Looked in the made-up folder \(place.path)."
            return r
        }
        var after = before
        let run = FileRun(command: command, flags: flags, values: values, args: expansion.words, excludes: parsed.excludes)
        guard let outcome = perform(run, on: &after) else { return nil }
        carried = Scene(path: place.path, root: after)
        var r = ok(st, outcome.out)
        r.err = outcome.err
        if !untouched(before, after) { r.change = compare(before, after, title: place.path) }
        let notes = expansion.notes + outcome.notes
        if !notes.isEmpty { r.note = notes.joined(separator: " ") }
        return r
    }

    /// `… | xargs rm`: the same change, made by the commands xargs would run.
    static func xargsChange(_ st: CommandExplainer.Stage, command: String, runs: [[String]]) -> StageResult? {
        guard modelled[command] != nil, !runs.isEmpty else { return nil }
        var parsed: [FileRun] = []
        for words in runs {
            // Read each command as if it had been typed, so a flag keeps its value.
            let line = ([command] + words.map(shellQuoted)).joined(separator: " ")
            guard let stage = CommandExplainer.explain(line).stages.first, let c = fileCommand(stage) else { return nil }
            parsed.append(FileRun(command: command, flags: c.flags, values: c.values, args: c.words.map(\.value), excludes: c.excludes))
        }
        let read = parsed.flatMap { sources(command, $0.args.map { ShellWord(value: $0, quoted: true) }, [:], $0.flags) }
        let place = scene(reading: read)
        var after = place.root
        var total = Outcome()
        for run in parsed {
            guard let outcome = perform(run, on: &after) else { return nil }
            total.out += outcome.out
            total.err += outcome.err
            total.notes += outcome.notes.filter { !total.notes.contains($0) }
        }
        var r = ok(st, total.out)
        r.err = total.err
        if !untouched(place.root, after) { r.change = compare(place.root, after, title: place.path) }
        let shown = runs.prefix(3).map { ([command] + $0).joined(separator: " ") }.joined(separator: "; ")
        r.note = (["xargs runs: \(shown)\(runs.count > 3 ? "; and \(runs.count - 3) more" : "")"] + total.notes).joined(separator: " ")
        return r
    }

    private static func shellQuoted(_ word: String) -> String {
        isMatch("^[A-Za-z0-9_./:=@%+,{}~-]+$", word) ? word : "'" + word.replacingOccurrences(of: "'", with: "'\\''") + "'"
    }

    /// `> file` and `>> file`: what the folder holds afterwards, left in `carried` for the next command.
    static func redirectChange(op: String, file name: String, in carried: inout Scene?) -> Change? {
        let path = parts(name)
        let place = carried ?? atlas
        guard let last = path.last, !isOutside(name), lookUp(Array(path.dropLast()), in: place.root) != nil else { return nil }
        var after = place.root
        if lookUp(path, in: after) != nil {
            edit(&after, at: path[...]) { node in
                node.mtime = now
                node.size += op.contains(">>") ? 64 : 1
            }
        } else {
            put(file(last, now, size: 64), in: Array(path.dropLast()), of: &after)
        }
        carried = Scene(path: place.path, root: after)
        return compare(place.root, after, title: place.path)
    }

    /// `find … -delete`, given what the search found.
    static func deletion(of found: [String], recursive: Bool = false) -> Change {
        var after = tree
        // The deepest first, so a folder is empty by the time it is reached.
        for path in found.map(parts).sorted(by: { $0.count > $1.count }) where !path.isEmpty {
            if recursive || lookUp(path, in: after)?.children.isEmpty == true { remove(path, from: &after) }
        }
        return compare(tree, after, title: atlas.path)
    }
}
