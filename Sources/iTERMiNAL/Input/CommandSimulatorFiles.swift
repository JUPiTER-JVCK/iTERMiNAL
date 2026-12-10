import Foundation

// Before-and-after previews for the commands that change files: cp, mv, rm, mkdir, ln,
// chown, touch, tar, zip, unzip, rsync and scp. They run on the made-up folder
// (~/projects/atlas) and show the folders they touch as they are now and as they
// would be afterwards. The point is a picture of what the command does, not a
// copy of anyone's real files, and nothing is ever run.

fileprivate typealias Node = CommandSimulator.Node
fileprivate typealias EffectLine = CommandSimulator.EffectLine

fileprivate struct FSNote {
    var text: String
    var kind: EffectLine.Kind
}

/// A place a path can point to. `here` is ~/projects/atlas; `away` is everything else on this Mac;
/// anything else is a remote machine, named by user@host.
fileprivate struct Loc {
    var space: String
    var comps: [String]
    var key: String { space + "|" + comps.joined(separator: "/") }
    var name: String { comps.last ?? "" }
    var parent: Loc { Loc(space: space, comps: Array(comps.dropLast())) }
    func child(_ n: String) -> Loc { Loc(space: space, comps: comps + [n]) }
}

fileprivate struct FSArg {
    var text: String
    var isNew = false
}

fileprivate func emptyDir(_ name: String) -> Node {
    Node(name: name, isDirectory: true, mode: "rwxr-xr-x", links: 2, size: 64, mtime: CommandSimulator.now)
}

fileprivate func newFile(_ name: String, size: Int = 0) -> Node {
    Node(name: name, isDirectory: false, mode: "rw-r--r--", links: 1, size: size, mtime: CommandSimulator.now)
}

fileprivate func sortKids(_ kids: inout [Node]) { kids.sort { $0.name.lowercased() < $1.name.lowercased() } }

fileprivate func nodeAt(_ root: Node, _ comps: [String]) -> Node? {
    guard let first = comps.first else { return root }
    guard let child = root.children.first(where: { $0.name == first }) else { return nil }
    return nodeAt(child, Array(comps.dropFirst()))
}

/// Puts `node` at the end of `comps`, replacing what is there. Missing folders on the way are made when `makeParents`.
fileprivate func putNode(_ root: inout Node, _ comps: [String], _ node: Node, makeParents: Bool) -> Bool {
    guard let first = comps.first else { return false }
    if comps.count == 1 {
        if let i = root.children.firstIndex(where: { $0.name == first }) { root.children[i] = node } else { root.children.append(node) }
        sortKids(&root.children)
        return true
    }
    var i = root.children.firstIndex(where: { $0.name == first })
    if i == nil {
        guard makeParents else { return false }
        root.children.append(emptyDir(first))
        sortKids(&root.children)
        i = root.children.firstIndex(where: { $0.name == first })
    }
    guard let at = i, root.children[at].isDirectory else { return false }
    return putNode(&root.children[at], Array(comps.dropFirst()), node, makeParents: makeParents)
}

fileprivate func dropNode(_ root: inout Node, _ comps: [String]) -> Node? {
    guard let first = comps.first, let i = root.children.firstIndex(where: { $0.name == first }) else { return nil }
    if comps.count == 1 { return root.children.remove(at: i) }
    return dropNode(&root.children[i], Array(comps.dropFirst()))
}

fileprivate func fileCount(_ n: Node) -> Int { n.isDirectory ? n.children.reduce(0) { $0 + fileCount($1) } : 1 }

/// Every path under `n` (folders first, then what is in them), each with a trailing slash for a folder.
fileprivate func flatten(_ n: Node, prefix: String) -> [(path: String, node: Node)] {
    var out: [(path: String, node: Node)] = []
    let me = prefix + n.name + (n.isDirectory ? "/" : "")
    out.append((me, n))
    for c in n.children { out += flatten(c, prefix: prefix + n.name + "/") }
    return out
}

fileprivate func renamed(_ n: Node, _ name: String) -> Node { var c = n; c.name = name; return c }

fileprivate func derivedName(_ source: String, _ suffix: String) -> String {
    let base = source.split(separator: "/").last.map(String.init) ?? source
    guard let dot = base.lastIndex(of: "."), dot != base.startIndex else { return base + suffix }
    return String(base[..<dot]) + suffix + String(base[dot...])
}

fileprivate func expandBraces(_ s: String) -> [String] {
    guard let open = s.firstIndex(of: "{"), let close = s[open...].firstIndex(of: "}"), s[open..<close].contains(",") else { return [s] }
    let head = String(s[..<open]), tail = String(s[s.index(after: close)...])
    let inner = String(s[s.index(after: open)..<close])
    return inner.components(separatedBy: ",").flatMap { expandBraces(head + $0 + tail) }
}

fileprivate func commas(_ n: Int) -> String {
    let f = NumberFormatter()
    f.numberStyle = .decimal
    f.groupingSeparator = ","
    return f.string(from: NSNumber(value: n)) ?? String(n)
}

fileprivate func globMatches(_ pattern: String, _ text: String) -> Bool {
    var re = "^"
    for ch in pattern {
        switch ch {
        case "*": re += ".*"
        case "?": re += "."
        default: re += NSRegularExpression.escapedPattern(for: String(ch))
        }
    }
    re += "$"
    return text.range(of: re, options: .regularExpression) != nil
}

/// The files being changed, as they are now and as they will be.
fileprivate struct FSState {
    let original: [String: Node]
    var spaces: [String: Node]
    var beforeNotes: [String: FSNote] = [:]
    var afterNotes: [String: FSNote] = [:]
    var folders: [Loc] = []
    var inside: [Loc] = []
    var err: [String] = []
    var out: [String] = []

    init() {
        let s: [String: Node] = ["here": CommandSimulator.tree]
        original = s
        spaces = s
    }

    func root(_ space: String, in all: [String: Node]) -> Node { all[space] ?? emptyDir(space == "away" ? "/" : space) }
    func node(_ l: Loc) -> Node? { nodeAt(root(l.space, in: spaces), l.comps) }
    func originalNode(_ l: Loc) -> Node? { nodeAt(root(l.space, in: original), l.comps) }

    mutating func put(_ node: Node, at l: Loc, parents: Bool = false) -> Bool {
        var r = root(l.space, in: spaces)
        let done = putNode(&r, l.comps, node, makeParents: parents || l.space != "here")
        if done { spaces[l.space] = r }
        return done
    }

    mutating func drop(_ l: Loc) -> Node? {
        var r = root(l.space, in: spaces)
        let n = dropNode(&r, l.comps)
        if n != nil { spaces[l.space] = r }
        return n
    }

    mutating func show(_ l: Loc) { if !folders.contains(where: { $0.key == l.key }) { folders.append(l) } }
}

/// The folder as a heading: here, `atlas/src/`; elsewhere, `~/Desktop/` or `user@host:~/uploads/`.
fileprivate func prettyFolder(_ l: Loc) -> String {
    let path = l.comps.joined(separator: "/")
    switch l.space {
    case "here": return "atlas/" + (path.isEmpty ? "" : path + "/")
    case "away":
        let full = "/" + path
        let shown = full == "/Users/you" ? "~" : (full.hasPrefix("/Users/you/") ? "~" + String(full.dropFirst("/Users/you".count)) : full)
        return shown.hasSuffix("/") ? shown : shown + "/"
    default: return l.space + ":" + path + (path.isEmpty ? "" : "/")
    }
}

fileprivate func prettyPath(_ l: Loc) -> String {
    let folder = prettyFolder(l.parent)
    return folder + l.name
}

fileprivate func listLines(_ root: Node?, _ loc: Loc, notes: [String: FSNote]) -> [EffectLine] {
    guard let root, let dir = nodeAt(root, loc.comps), dir.isDirectory else {
        return [EffectLine(text: loc.space == "here" ? "  (does not exist yet)" : "  … (other files)")]
    }
    var rows: [(text: String, noted: Bool, kind: EffectLine.Kind)] = []
    var kids = dir.children
    sortKids(&kids)
    for k in kids {
        let note = notes[loc.child(k.name).key]
        if k.name.hasPrefix(".") && note == nil { continue }
        let text = "  " + k.name + (k.isDirectory ? "/" : "") + (note.map { "   " + $0.text } ?? "")
        rows.append((text, note != nil, note?.kind ?? .plain))
    }
    var lines: [EffectLine] = []
    let limit = 14
    if rows.count > limit {
        let noted = rows.filter { $0.noted }.count
        var room = max(4, limit - noted)
        var hidden = 0
        for r in rows {
            if r.noted { lines.append(EffectLine(text: r.text, kind: r.kind)) }
            else if room > 0 { lines.append(EffectLine(text: r.text, kind: r.kind)); room -= 1 }
            else { hidden += 1 }
        }
        if hidden > 0 { lines.append(EffectLine(text: "  … \(hidden) more")) }
    } else {
        lines = rows.map { EffectLine(text: $0.text, kind: $0.kind) }
    }
    if loc.space != "here" { lines.append(EffectLine(text: "  … (other files)")) }
    if lines.isEmpty { lines.append(EffectLine(text: "  (empty)")) }
    return lines
}

fileprivate func effectLines(_ s: FSState) -> [EffectLine] {
    var out: [EffectLine] = []
    for f in s.folders {
        let label = prettyFolder(f)
        out.append(EffectLine(text: "\(label) — before", kind: .heading))
        out += listLines(s.original[f.space], f, notes: s.beforeNotes)
        out.append(EffectLine(text: "\(label) — after", kind: .heading))
        out += listLines(s.spaces[f.space], f, notes: s.afterNotes)
    }
    for f in s.inside where !s.folders.contains(where: { $0.key == f.key }) {
        out.append(EffectLine(text: "\(prettyFolder(f)) — new, with", kind: .heading))
        out += listLines(s.spaces[f.space], f, notes: [:])
    }
    return out
}

extension CommandSimulator {
    typealias Stage = CommandExplainer.Stage

    // MARK: Reading the arguments

    private static func archiveName(_ st: Stage, _ inner: String) -> String {
        let ext = inner.lowercased().hasPrefix("archive.") ? String(inner.dropFirst("archive".count)) : ".tar.gz"
        switch st.command ?? "" {
        case "tar": return (st.has("-c") ? "atlas" : "backup") + ext
        case "unzip": return "bundle" + ext
        default: return "atlas" + ext
        }
    }

    /// A made-up value for a `{{name}}` placeholder, chosen for what the command does with it.
    private static func fsPlaceholder(_ st: Stage, _ inner: String) -> FSArg {
        let cmd = st.command ?? ""
        let n = inner.lowercased()
        switch n {
        case "source", "old_name": return FSArg(text: cmd == "rsync" ? "src" : "notes.txt")
        case "file", "file1": return FSArg(text: cmd == "touch" ? "todo.txt" : "notes.txt")
        case "file2": return FSArg(text: "names.txt")
        case "folder", "dir", "directory": return FSArg(text: cmd == "mkdir" ? "build" : "src")
        case "project": return FSArg(text: cmd == "mkdir" ? "myapp" : "src")
        case "target":
            if cmd == "cp" || cmd == "mv" { return FSArg(text: "", isNew: true) }
            return FSArg(text: cmd == "rsync" ? "backup" : "notes.txt")
        case "new_name": return FSArg(text: "", isNew: true)
        case "link": return FSArg(text: "notes-link")
        case "path/to/folder": return FSArg(text: "build/output/images")
        case "path/in/archive": return FSArg(text: "src/main.swift")
        case "user": return FSArg(text: "alex")
        case "group": return FSArg(text: "devs")
        case "host": return FSArg(text: "example.com")
        case "remote_path": return FSArg(text: "~/uploads/")
        case "remote_file": return FSArg(text: "~/report.pdf")
        case "remote_folder": return FSArg(text: "~/projects/site")
        case "local_path": return FSArg(text: ".")
        case "port": return FSArg(text: "2222")
        default:
            if n.hasPrefix("archive.") { return FSArg(text: archiveName(st, inner)) }
            return FSArg(text: phText(st, inner))
        }
    }

    /// A flag's value, with a whole-word placeholder filled in.
    private static func fsValue(_ st: Stage, _ raw: String) -> String {
        if let inner = CommandExplainer.placeholderName(raw) { return fsPlaceholder(st, inner).text }
        return fsInline(st, raw)
    }

    private static func fsInline(_ st: Stage, _ arg: String) -> String {
        guard arg.contains("{{"), let re = regex("\\{\\{(.*?)\\}\\}") else { return arg }
        let ns = arg as NSString
        var out = ns
        for m in re.matches(in: arg, range: NSRange(location: 0, length: ns.length)).reversed() {
            out = out.replacingCharacters(in: m.range, with: fsPlaceholder(st, ns.substring(with: m.range(at: 1))).text) as NSString
        }
        return out as String
    }

    private static func fsWords(_ st: Stage) -> [FSArg] {
        var out: [FSArg] = []
        for w in st.positional {
            if let inner = CommandExplainer.placeholderName(w.value) {
                out.append(fsPlaceholder(st, inner))
            } else {
                for piece in expandBraces(fsInline(st, w.value)) { out.append(FSArg(text: piece)) }
            }
        }
        return out
    }

    /// Where a path points. Paths inside ~/projects/atlas stay in the made-up folder; others are "away" or on a remote machine.
    private static func fsLoc(_ raw: String) -> Loc {
        var s = raw
        var space = "here"
        if let g = groups("^((?:[^/@\\s:]+@)?[A-Za-z0-9-]+(?:\\.[A-Za-z0-9-]+)+):(.*)$", s), let host = g[1], let path = g[2] {
            space = host
            s = path
        } else {
            let base = "/Users/you/projects/atlas"
            if s == "~" || s.hasPrefix("~/") { s = "/Users/you" + String(s.dropFirst()) }
            if s == ".." || s.hasPrefix("../") { s = "/Users/you/projects" + String(s.dropFirst(2)) }
            if s == base || s.hasPrefix(base + "/") { s = String(s.dropFirst(base.count)) }
            else if s.hasPrefix("/") { space = "away" }
        }
        var comps: [String] = []
        for part in s.split(separator: "/").map(String.init) {
            if part == "." { continue }
            if part == ".." { if !comps.isEmpty { comps.removeLast() }; continue }
            comps.append(part)
        }
        return Loc(space: space, comps: comps)
    }

    /// Whether a place that is not in the made-up folder reads as a folder: a trailing slash, or no extension.
    private static func looksLikeFolder(_ raw: String, _ l: Loc) -> Bool {
        raw.hasSuffix("/") || l.comps.isEmpty || !l.name.contains(".")
    }

    private static func fsWaiting(_ st: Stage, _ why: String) -> StageResult {
        StageResult(status: .waiting, stage: st, message: why)
    }

    private static func fsResult(_ st: Stage, _ s: FSState, note: String? = nil) -> StageResult {
        var r = ok(st, s.out)
        r.err = s.err
        r.effect = effectLines(s)
        r.note = note ?? "The folder is made up. Nothing is run in this preview."
        return r
    }

    /// The node a source path means: from the made-up folder, or a stand-in for something elsewhere.
    private static func source(_ s: FSState, _ l: Loc) -> Node? {
        if let n = s.node(l) { return n }
        guard l.space != "here" else { return nil }
        if l.name.contains(".") { return newFile(l.name, size: 2048) }
        var d = emptyDir(l.name)
        d.children = [newFile("notes.txt", size: 96), newFile("data.csv", size: 410)]
        return d
    }

    // MARK: cp and mv

    static func cpCmd(_ st: Stage) -> StageResult { transferCmd(st, move: false) }
    static func mvCmd(_ st: Stage) -> StageResult { transferCmd(st, move: true) }

    private static func transferCmd(_ st: Stage, move: Bool) -> StageResult {
        let name = move ? "mv" : "cp"
        if let bad = usedOutside(st, move ? ["-i", "-f", "-n", "-v", "-h"] : ["-r", "-R", "-i", "-f", "-n", "-p", "-v", "-a", "-c", "-H", "-L", "-P", "-x"]) { return notYet(bad, st) }
        var args = fsWords(st)
        guard args.count >= 2 else {
            return fsWaiting(st, "\(name) needs what to \(move ? "move" : "copy") and where to put it, such as \(name) notes.txt backup/.")
        }
        let destArg = args.removeLast()
        var s = FSState()
        let recursive = st.has("-r") || st.has("-R") || st.has("-a")
        var destText = destArg.text
        if destArg.isNew, let first = args.first {
            destText = derivedName(first.text, move ? "-renamed" : "-copy")
        }
        let dest = fsLoc(destText)
        let destIsFolder: Bool
        if dest.space == "here" {
            destIsFolder = s.node(dest)?.isDirectory ?? false
            if !destIsFolder && (destText.hasSuffix("/") || args.count > 1) {
                s.err.append(args.count > 1 && !destText.hasSuffix("/") ? "\(name): \(destText) is not a directory" : "\(name): directory \(destText.trimmingCharacters(in: CharacterSet(charactersIn: "/"))) does not exist")
                return fsResult(st, s)
            }
        } else {
            destIsFolder = looksLikeFolder(destText, dest)
        }
        for a in args {
            let src = fsLoc(a.text)
            guard let node = source(s, src) else {
                s.err.append(move ? "mv: rename \(a.text) to \(destText): No such file or directory" : "cp: \(a.text): No such file or directory")
                continue
            }
            if node.isDirectory && !recursive && !move {
                s.err.append("cp: \(a.text) is a directory (not copied).")
                continue
            }
            let target = destIsFolder ? dest.child(node.name) : dest
            if target.key == src.key {
                s.err.append("\(name): \(a.text) and \(destText) are identical" + (move ? "" : " (not copied)") + ".")
                continue
            }
            let existing = s.node(target)
            if existing != nil && st.has("-n") { continue }
            var placed = renamed(node, target.name)
            placed.mtime = now
            if move { _ = s.drop(src) }
            guard s.put(placed, at: target) else {
                s.err.append("\(name): \(destText): No such file or directory")
                continue
            }
            let size = node.isDirectory ? " (\(fileCount(node)) file\(fileCount(node) == 1 ? "" : "s"))" : ""
            if move {
                s.beforeNotes[src.key] = FSNote(text: "→ moves to \(prettyPath(target))", kind: .removed)
                let sameFolder = src.parent.key == target.parent.key
                s.afterNotes[target.key] = FSNote(text: (sameFolder ? "← renamed from \(src.name)" : "← moved here from \(prettyPath(src))") + (existing != nil ? ", replacing the old one" : ""), kind: existing != nil ? .changed : .added)
                s.show(src.parent)
            } else {
                s.afterNotes[target.key] = FSNote(text: existing != nil ? "← replaced by a copy of \(a.text)" : "← new copy of \(a.text)\(size)", kind: existing != nil ? .changed : .added)
            }
            if existing != nil { s.beforeNotes[target.key] = FSNote(text: "← will be overwritten", kind: .changed) }
            s.show(target.parent)
            if node.isDirectory && !move { s.inside.append(target) }
            if st.has("-v") { s.out.append("\(a.text) -> " + (target.space == "here" ? target.comps.joined(separator: "/") : prettyPath(target))) }
        }
        var note: String?
        if st.has("-i") { note = "-i asks before replacing a file; this shows the result if you answer y." }
        else if st.has("-c") { note = "-c makes a copy-on-write clone: it takes no extra disk space until one of the two changes." }
        return fsResult(st, s, note: note)
    }

    // MARK: rm

    static func rmCmd(_ st: Stage) -> StageResult {
        if let bad = usedOutside(st, ["-r", "-R", "-f", "-i", "-v", "-d", "-I", "-P", "-x"]) { return notYet(bad, st) }
        let args = fsWords(st)
        guard !args.isEmpty else { return fsWaiting(st, "rm needs something to delete, such as rm notes.txt.") }
        var s = FSState()
        let recursive = st.has("-r") || st.has("-R")
        for a in args {
            let l = fsLoc(a.text)
            guard let node = source(s, l) else {
                if !st.has("-f") { s.err.append("rm: \(a.text): No such file or directory") }
                continue
            }
            if node.isDirectory {
                if !recursive && !st.has("-d") { s.err.append("rm: \(a.text): is a directory"); continue }
                if !recursive && !node.children.isEmpty { s.err.append("rm: \(a.text): Directory not empty"); continue }
            }
            _ = s.drop(l)
            let inside = node.isDirectory ? " (\(fileCount(node)) file\(fileCount(node) == 1 ? "" : "s") inside)" : ""
            s.beforeNotes[l.key] = FSNote(text: "← deleted for good\(inside)", kind: .removed)
            s.show(l.parent)
            if st.has("-v") {
                if node.isDirectory {
                    let prefix = l.parent.comps.isEmpty ? "" : l.parent.comps.joined(separator: "/") + "/"
                    for item in flatten(node, prefix: prefix).reversed() { s.out.append(item.path.hasSuffix("/") ? String(item.path.dropLast()) : item.path) }
                } else {
                    s.out.append(a.text)
                }
            }
        }
        var note = "rm does not use the Trash: what it deletes is gone."
        if st.has("-i") || st.has("-I") { note = "-i asks before each delete; this shows the result if you answer y. " + note }
        return fsResult(st, s, note: note)
    }

    // MARK: mkdir

    static func mkdirCmd(_ st: Stage) -> StageResult {
        if let bad = usedOutside(st, ["-p", "-m", "-v"]) { return notYet(bad, st) }
        let args = fsWords(st)
        guard !args.isEmpty else { return fsWaiting(st, "mkdir needs a folder name, such as mkdir build.") }
        var s = FSState()
        var mode = "rwxr-xr-x"
        if let raw = st.value("-m") {
            let v = fsValue(st, raw)
            guard v.count == 3, v.allSatisfy({ "01234567".contains($0) }) else { return unsupported("-m \(v) is not simulated yet. Try a number such as 755.", st) }
            mode = v.map { c -> String in
                let n = Int(String(c)) ?? 0
                return (n & 4 != 0 ? "r" : "-") + (n & 2 != 0 ? "w" : "-") + (n & 1 != 0 ? "x" : "-")
            }.joined()
        }
        for a in args {
            let l = fsLoc(a.text)
            if s.node(l) != nil {
                if !st.has("-p") { s.err.append("mkdir: \(a.text): File exists") }
                continue
            }
            var made = emptyDir(l.name)
            made.mode = mode
            if !st.has("-p") && l.space == "here" && s.node(l.parent) == nil {
                s.err.append("mkdir: \(a.text): No such file or directory")
                continue
            }
            // The first folder on the way that does not exist yet is the one to point at.
            var top = l
            while l.space == "here", top.comps.count > 1, s.node(top.parent) == nil { top = top.parent }
            guard s.put(made, at: l, parents: st.has("-p")) else { s.err.append("mkdir: \(a.text): No such file or directory"); continue }
            let extra = top.key == l.key ? "" : ", with the folders inside it"
            s.afterNotes[top.key] = FSNote(text: "← new folder\(extra)" + (mode == "rwxr-xr-x" ? "" : " (mode \(mode))"), kind: .added)
            s.show(top.parent)
            if top.key != l.key { s.inside.append(top) }
            if st.has("-v") { s.out.append(a.text) }
        }
        return fsResult(st, s)
    }

    // MARK: ln

    static func lnCmd(_ st: Stage) -> StageResult {
        if let bad = usedOutside(st, ["-s", "-f", "-i", "-v"]) { return notYet(bad, st) }
        let args = fsWords(st)
        guard args.count >= 2 else { return fsWaiting(st, "ln needs what to link to and a name for the link, such as ln -s notes.txt shortcut.") }
        var s = FSState()
        let targetText = args[0].text
        let target = fsLoc(targetText)
        var link = fsLoc(args[1].text)
        if let dir = s.node(link), dir.isDirectory { link = link.child(target.name) }
        if !st.has("-s"), source(s, target) == nil {
            s.err.append("ln: \(targetText): No such file or directory")
            return fsResult(st, s)
        }
        let existing = s.node(link)
        if existing != nil && !st.has("-f") {
            s.err.append("ln: \(args[1].text): File exists")
            return fsResult(st, s)
        }
        var made = newFile(link.name, size: st.has("-s") ? targetText.count : (source(s, target)?.size ?? 0))
        if st.has("-s") { made.mode = "rwxr-xr-x" }
        guard s.put(made, at: link) else { s.err.append("ln: \(args[1].text): No such file or directory"); return fsResult(st, s) }
        let what = st.has("-s") ? "← symbolic link to \(targetText)" : "← second name for the same file as \(targetText)"
        s.afterNotes[link.key] = FSNote(text: what, kind: existing != nil ? .changed : .added)
        if existing != nil { s.beforeNotes[link.key] = FSNote(text: "← replaced by the link", kind: .changed) }
        s.show(link.parent)
        if st.has("-v") { s.out.append("\(link.name) -> \(targetText)") }
        let note = st.has("-s")
            ? "A symbolic link is a shortcut: it points at the name, so it breaks if the target moves."
            : "A hard link is a second name for the same data: deleting one name leaves the other."
        return fsResult(st, s, note: note)
    }

    // MARK: chown

    static func chownCmd(_ st: Stage) -> StageResult {
        if let bad = usedOutside(st, ["-R", "-v", "-h"]) { return notYet(bad, st) }
        let args = fsWords(st)
        guard args.count >= 2 else { return fsWaiting(st, "chown needs a new owner and a file, such as chown alex notes.txt.") }
        let spec = args[0].text
        let parts = spec.components(separatedBy: CharacterSet(charactersIn: ":."))
        let owner = parts[0].isEmpty ? nil : parts[0]
        let group = parts.count > 1 && !parts[1].isEmpty ? parts[1] : nil
        var lines: [EffectLine] = []
        let s = FSState()
        func row(_ n: Node, _ o: String, _ g: String, _ name: String) -> String {
            (n.isDirectory ? "d" : "-") + n.mode + "  " + rpad(o, 6) + " " + rpad(g, 6) + " " + name + (n.isDirectory ? "/" : "")
        }
        var outLines: [String] = []
        var errLines: [String] = []
        for a in args.dropFirst() {
            let l = fsLoc(a.text)
            guard let n = s.node(l) else { errLines.append("chown: \(a.text): No such file or directory"); continue }
            let o = owner ?? "you", g = group ?? "staff"
            lines.append(EffectLine(text: "\(a.text) — before", kind: .heading))
            lines.append(EffectLine(text: "  " + row(n, "you", "staff", n.name)))
            lines.append(EffectLine(text: "\(a.text) — after", kind: .heading))
            lines.append(EffectLine(text: "  " + row(n, o, g, n.name) + "   ← owner and group changed", kind: .changed))
            if n.isDirectory && st.has("-R") {
                lines.append(EffectLine(text: "  … and the \(fileCount(n)) file\(fileCount(n) == 1 ? "" : "s") inside get the same owner", kind: .changed))
            } else if n.isDirectory {
                lines.append(EffectLine(text: "  (only the folder itself; add -R for what is inside)"))
            }
            if st.has("-v") { outLines.append(a.text) }
        }
        var r = ok(st, outLines)
        r.err = errLines
        r.effect = lines
        r.note = (owner != nil && owner != "you")
            ? "Giving a file to another user needs administrator rights: add sudo in front. Nothing is run in this preview."
            : "The folder is made up. Nothing is run in this preview."
        return r
    }

    // MARK: touch

    static func touchCmd(_ st: Stage) -> StageResult {
        if let bad = usedOutside(st, ["-c", "-a", "-m", "-t", "-d", "-r", "-h", "-A"]) { return notYet(bad, st) }
        let args = fsWords(st)
        guard !args.isEmpty else { return fsWaiting(st, "touch needs a file name, such as touch todo.txt.") }
        var s = FSState()
        var did: [String] = []
        for a in args {
            let l = fsLoc(a.text)
            if let n = s.node(l) {
                var updated = n
                updated.mtime = now
                _ = s.put(updated, at: l)
                s.beforeNotes[l.key] = FSNote(text: "← modified \(formatDate(n.mtime))", kind: .changed)
                s.afterNotes[l.key] = FSNote(text: "← modified just now", kind: .changed)
                did.append("sets the modified time of \(a.text) to now")
            } else if st.has("-c") {
                did.append("leaves \(a.text) alone, since it does not exist")
                continue
            } else {
                guard s.put(newFile(l.name), at: l) else { s.err.append("touch: \(a.text): No such file or directory"); continue }
                s.afterNotes[l.key] = FSNote(text: "← new, empty file", kind: .added)
                did.append("creates an empty \(a.text)")
            }
            s.show(l.parent)
        }
        return fsResult(st, s, note: "touch prints nothing. It " + did.joined(separator: ", and ") + ". Nothing is run in this preview.")
    }

    // MARK: Archives

    /// What a made-up archive holds when it is opened: a small project folder named after the archive.
    private static func archiveMembers(_ archive: String) -> [(path: String, node: Node)] {
        var stem = archive.split(separator: "/").last.map(String.init) ?? archive
        for ext in [".tar.gz", ".tgz", ".tar.bz2", ".tar.xz", ".tar", ".zip"] where stem.hasSuffix(ext) { stem = String(stem.dropLast(ext.count)); break }
        if stem.isEmpty { stem = "atlas" }
        var top = emptyDir(stem)
        var src = emptyDir("src")
        src.children = [newFile("main.swift", size: 31), newFile("parser.swift", size: 6211)]
        top.children = [newFile("notes.txt", size: 96), newFile("readme.md", size: 98), src]
        sortKids(&top.children)
        return flatten(top, prefix: "")
    }

    private static func isArchiveWord(_ s: String) -> Bool { isMatch("\\.(tar|tgz|zip|gz|bz2|xz)$", s) }

    static func tarCmd(_ st: Stage) -> StageResult {
        let allowed = ["-c", "-x", "-t", "-f", "-v", "-z", "-j", "-J", "-a", "-C", "-p", "-k", "--exclude", "--strip-components", "-O", "-m", "-n"]
        if let bad = usedOutside(st, allowed) { return notYet(bad, st) }
        let modes = [st.has("-c"), st.has("-x"), st.has("-t")].filter { $0 }.count
        guard modes == 1 else { return unsupported("tar needs one of -c (make), -x (unpack) or -t (list).", st) }
        guard let raw = st.value("-f") else { return fsWaiting(st, "tar needs -f and the archive's name, such as -f backup.tar.gz.") }
        let archive = fsValue(st, raw)
        let inputs = fsWords(st).map { $0.text }
        var s = FSState()
        let exclude = st.value("--exclude").map { fsValue(st, $0) }
        let strip = Int(st.value("--strip-components").map { fsValue(st, $0) } ?? "0") ?? 0

        if st.has("-c") {
            guard !inputs.isEmpty else { return fsWaiting(st, "tar -c needs something to put in the archive, such as src.") }
            var paths: [String] = []
            var bytes = 0
            for i in inputs {
                let l = fsLoc(i)
                guard let n = source(s, l) else { s.err.append("tar: \(i): Cannot stat: No such file or directory"); continue }
                for item in flatten(n, prefix: "") {
                    if let exclude, globMatches(exclude, item.node.name) { continue }
                    paths.append(item.path)
                    bytes += item.node.isDirectory ? 0 : item.node.size
                }
            }
            if paths.isEmpty { return fsResult(st, s) }
            let size = max(1, bytes * (st.has("-z") || archive.hasSuffix("gz") ? 4 : (st.has("-j") || st.has("-J") ? 3 : 10)) / 10)
            let target = fsLoc(archive)
            guard s.put(newFile(target.name, size: size), at: target) else { s.err.append("tar: \(archive): Cannot open: No such file or directory"); return fsResult(st, s) }
            s.afterNotes[target.key] = FSNote(text: "← new archive, about \(humanSize(size)), holding \(paths.count) item\(paths.count == 1 ? "" : "s")", kind: .added)
            s.show(target.parent)
            var r = fsResult(st, s, note: "tar prints nothing unless you add -v. The archive holds copies; the originals stay.")
            r.effect.append(EffectLine(text: "\(archive) — holds", kind: .heading))
            for p in paths.prefix(10) { r.effect.append(EffectLine(text: "  " + p, kind: .added)) }
            if paths.count > 10 { r.effect.append(EffectLine(text: "  … \(paths.count - 10) more")) }
            return r
        }

        var members = archiveMembers(archive)
        if !inputs.isEmpty { members = members.filter { m in inputs.contains { m.path == $0 || m.path.hasPrefix($0.hasSuffix("/") ? $0 : $0 + "/") } } }
        if st.has("-t") {
            var r = ok(st, members.map { $0.path })
            r.note = "Listing changes nothing. The contents are made up, since the real archive is not read."
            return r
        }
        // Unpacking: the members land in -C's folder, or here.
        let dir = st.value("-C").map { fsValue(st, $0) }
        let base = dir.map(fsLoc) ?? Loc(space: "here", comps: [])
        if let dir, s.node(base) == nil { s.err.append("tar: could not chdir to '\(dir)'"); return fsResult(st, s) }
        var placedTop: [String: Int] = [:]
        for m in members {
            var parts = m.path.split(separator: "/").map(String.init)
            if strip > 0 { guard parts.count > strip else { continue }; parts = Array(parts.dropFirst(strip)) }
            let l = Loc(space: base.space, comps: base.comps + parts)
            if m.node.isDirectory { if s.node(l) == nil { _ = s.put(emptyDir(parts.last ?? ""), at: l, parents: true) } } else { _ = s.put(renamed(m.node, parts.last ?? ""), at: l, parents: true) }
            placedTop[parts.first ?? "", default: 0] += m.node.isDirectory ? 0 : 1
        }
        for (name, count) in placedTop.sorted(by: { $0.key < $1.key }) where !name.isEmpty {
            let l = base.child(name)
            let existed = s.originalNode(l) != nil
            s.afterNotes[l.key] = FSNote(text: existed ? "← overwritten by the archive" : "← unpacked from \(archive)\(count > 0 ? " (\(count) file\(count == 1 ? "" : "s"))" : "")", kind: existed ? .changed : .added)
        }
        s.show(base)
        return fsResult(st, s, note: "The archive's contents are made up. Unpacking overwrites files with the same name.")
    }

    static func zipCmd(_ st: Stage) -> StageResult {
        if let bad = usedOutside(st, ["-r", "-e", "-q", "-j", "-x", "-9", "-u", "-d"]) { return notYet(bad, st) }
        let args = fsWords(st)
        guard let archive = args.first?.text else { return fsWaiting(st, "zip needs a name for the archive and what to put in it, such as zip -r atlas.zip src.") }
        var s = FSState()
        let inputs = args.dropFirst().map { $0.text }
        guard !inputs.isEmpty else { return fsWaiting(st, "zip needs something to put in \(archive).") }
        let exclude = st.value("-x").map { fsValue(st, $0) }
        let target = fsLoc(archive.hasSuffix(".zip") ? archive : archive + ".zip")
        if st.has("-d") {
            return fsResult(st, s, note: "-d removes \(inputs.joined(separator: ", ")) from \(archive); the archive's contents are made up, so no listing is shown.")
        }
        var entries: [(path: String, node: Node)] = []
        for i in inputs {
            let l = fsLoc(i)
            guard let n = source(s, l) else { s.out.append("\tzip warning: name not matched: \(i)"); continue }
            if n.isDirectory && !st.has("-r") { entries.append(("\(i.hasSuffix("/") ? i : i + "/")", n)); continue }
            for item in flatten(n, prefix: "") {
                if let exclude, globMatches(exclude, item.node.name) { continue }
                entries.append(item)
            }
        }
        if !st.has("-q") {
            for e in entries {
                let pct = e.node.isDirectory ? "stored 0%" : "deflated \(30 + (e.node.size % 40))%"
                s.out.append("  adding: \(e.path) (\(pct))")
            }
        } else { s.out = [] }
        let bytes = entries.reduce(0) { $0 + ($1.node.isDirectory ? 0 : $1.node.size) }
        let existed = s.node(target) != nil
        guard s.put(newFile(target.name, size: max(1, bytes / 2)), at: target) else { s.err.append("zip error: Could not create output file (\(archive))"); return fsResult(st, s) }
        let verb = st.has("-u") ? "updated" : (existed ? "replaced" : "new")
        s.afterNotes[target.key] = FSNote(text: "← \(verb) archive, about \(humanSize(max(1, bytes / 2))), holding \(entries.count) item\(entries.count == 1 ? "" : "s")", kind: existed ? .changed : .added)
        s.show(target.parent)
        var note = "The originals stay; the archive holds copies."
        if st.has("-e") { note = "-e asks for a password, twice. " + note }
        if !st.has("-r") && inputs.contains(where: { s.node(fsLoc($0))?.isDirectory == true }) { note = "Without -r a folder is stored empty: add -r to include what is inside it. " + note }
        return fsResult(st, s, note: note)
    }

    static func unzipCmd(_ st: Stage) -> StageResult {
        if let bad = usedOutside(st, ["-l", "-d", "-o", "-n", "-q"]) { return notYet(bad, st) }
        let args = fsWords(st)
        guard let archive = args.first?.text else { return fsWaiting(st, "unzip needs an archive, such as unzip bundle.zip.") }
        var s = FSState()
        var members = archiveMembers(archive)
        let wanted = Array(args.dropFirst()).map { $0.text }
        if !wanted.isEmpty { members = members.filter { m in wanted.contains { globMatches($0, m.path) || m.path.hasPrefix($0.hasSuffix("/") ? $0 : $0 + "/") } } }
        if st.has("-l") {
            var out = ["Archive:  \(archive)", "  Length      Date    Time    Name", "---------  ---------- -----   ----"]
            var total = 0
            for m in members {
                let size = m.node.isDirectory ? 0 : m.node.size
                total += size
                out.append(lpad(String(size), 9) + "  01-01-1990 08:00   " + m.path)
            }
            out += ["---------                     -------", lpad(String(total), 9) + "                     \(members.count) file\(members.count == 1 ? "" : "s")"]
            var r = ok(st, out)
            r.note = "Listing changes nothing. The contents are made up."
            return r
        }
        let dir = st.value("-d").map { fsValue(st, $0) }
        let base = dir.map(fsLoc) ?? Loc(space: "here", comps: [])
        if !st.has("-q") { s.out.append("Archive:  \(archive)") }
        var tops: [String: Int] = [:]
        for m in members {
            let parts = m.path.split(separator: "/").map(String.init)
            let l = Loc(space: base.space, comps: base.comps + parts)
            let exists = s.node(l) != nil
            if exists && st.has("-n") && !m.node.isDirectory { continue }
            if m.node.isDirectory { if !exists { _ = s.put(emptyDir(parts.last ?? ""), at: l, parents: true) } } else { _ = s.put(renamed(m.node, parts.last ?? ""), at: l, parents: true) }
            tops[parts.first ?? "", default: 0] += m.node.isDirectory ? 0 : 1
            if !st.has("-q") { s.out.append((m.node.isDirectory ? "   creating: " : "  inflating: ") + m.path) }
        }
        for (name, count) in tops.sorted(by: { $0.key < $1.key }) where !name.isEmpty {
            let l = base.child(name)
            let existed = s.originalNode(l) != nil
            s.afterNotes[l.key] = FSNote(text: existed ? "← files inside are replaced" : "← unpacked from \(archive) (\(count) file\(count == 1 ? "" : "s"))", kind: existed ? .changed : .added)
        }
        s.show(base)
        return fsResult(st, s, note: "The archive's contents are made up. Files with the same name ask before being replaced, unless you add -o.")
    }

    // MARK: rsync and scp

    /// What a transfer from `source` to `dest` puts where, for rsync and scp.
    private static func transferPlan(_ s: FSState, source raw: String) -> (name: String, items: [(path: String, node: Node)], contentsOnly: Bool)? {
        let l = fsLoc(raw)
        guard let n = source(s, l) else { return nil }
        let contentsOnly = raw.hasSuffix("/") && n.isDirectory
        let items = contentsOnly ? n.children.flatMap { flatten($0, prefix: "") } : flatten(n, prefix: "")
        return (n.name, items, contentsOnly)
    }

    static func rsyncCmd(_ st: Stage) -> StageResult {
        if let bad = usedOutside(st, ["-a", "-r", "-d", "-v", "-z", "-n", "-h", "-P", "--progress", "--delete", "--exclude", "-e"]) { return notYet(bad, st) }
        var args = fsWords(st)
        guard args.count >= 2 else { return fsWaiting(st, "rsync needs a source and a target, such as rsync -av src/ backup/.") }
        let destArg = args.removeLast()
        var s = FSState()
        let dry = st.has("-n")
        let exclude = st.value("--exclude").map { fsValue(st, $0) }
        let dest = fsLoc(destArg.text)
        var sent: [String] = []
        var total = 0
        for a in args {
            guard let plan = transferPlan(s, source: a.text) else { s.err.append("rsync: link_stat \"\(a.text)\" failed: No such file or directory (2)"); continue }
            if plan.items.contains(where: { $0.node.isDirectory }) && !(st.has("-a") || st.has("-r") || st.has("-d")) {
                s.err.append("skipping directory \(a.text)")
                continue
            }
            if plan.contentsOnly { sent.append("./") }
            for item in plan.items {
                if let exclude, globMatches(exclude, item.node.name) { continue }
                let l = Loc(space: dest.space, comps: dest.comps + item.path.split(separator: "/").map(String.init))
                if !dry {
                    if item.node.isDirectory { if s.node(l) == nil { _ = s.put(emptyDir(l.name), at: l, parents: true) } }
                    else { _ = s.put(renamed(item.node, l.name), at: l, parents: true) }
                }
                sent.append(item.path)
                if !item.node.isDirectory { total += item.node.size }
            }
        }
        if st.has("-v") || st.has("-P") {
            s.out = ["sending incremental file list"] + sent + [""]
            let bytes = total + sent.count * 21
            s.out.append("sent \(commas(bytes)) bytes  received \(commas(sent.count * 17 + 19)) bytes  \(commas(max(1, bytes / 2))).00 bytes/sec")
            s.out.append("total size is \(commas(total))  speedup is \(String(format: "%.2f", Double(total) / Double(max(1, bytes))))" + (dry ? " (DRY RUN)" : ""))
        }
        // What the target gains: the first level of what lands in it.
        var tops: [String: Int] = [:]
        for p in sent where p != "./" {
            let top = String(p.split(separator: "/").first ?? "")
            if !top.isEmpty { tops[top, default: 0] += p.hasSuffix("/") ? 0 : 1 }
        }
        let destExisted = s.originalNode(dest) != nil
        for (name, count) in tops.sorted(by: { $0.key < $1.key }) {
            let l = dest.child(name)
            let had = s.originalNode(l) != nil
            s.afterNotes[l.key] = FSNote(text: (dry ? "← would be " : "← ") + (had ? "updated" : "new") + (count > 0 ? " (\(count) file\(count == 1 ? "" : "s"))" : ""), kind: had ? .changed : .added)
        }
        if !destExisted && !sent.isEmpty && dest.space == "here" {
            s.afterNotes[dest.key] = FSNote(text: (dry ? "← would be created" : "← new folder"), kind: .added)
            s.show(dest.parent)
        }
        s.show(dest)
        var note = dry ? "-n is a dry run: it lists what would be sent and changes nothing." : "rsync sends only what is new or changed, so a second run is quicker."
        if st.has("--delete") { note += " --delete also removes files in the target that are no longer in the source." }
        return fsResult(st, s, note: note)
    }

    static func scpCmd(_ st: Stage) -> StageResult {
        if let bad = usedOutside(st, ["-r", "-P", "-i", "-J", "-o", "-F", "-C", "-p", "-q", "-v"]) { return notYet(bad, st) }
        var args = fsWords(st)
        guard args.count >= 2 else { return fsWaiting(st, "scp needs a file and where to send it, such as scp notes.txt you@server:~/uploads/.") }
        let destArg = args.removeLast()
        var s = FSState()
        let dest = fsLoc(destArg.text)
        let destFolder = looksLikeFolder(destArg.text, dest) || (s.node(dest)?.isDirectory ?? false)
        for a in args {
            let src = fsLoc(a.text)
            guard let n = source(s, src) else { s.err.append("scp: \(a.text): No such file or directory"); continue }
            if n.isDirectory && !st.has("-r") { s.err.append("scp: \(a.text): not a regular file"); continue }
            let target = destFolder ? dest.child(n.name) : dest
            guard s.put(renamed(n, target.name), at: target) else { s.err.append("scp: \(destArg.text): No such file or directory"); continue }
            for item in flatten(n, prefix: "") where !item.node.isDirectory {
                let shown = n.isDirectory ? n.name + "/" + String(item.path.dropFirst(n.name.count + 1)) : item.path
                let size = item.node.size
                s.out.append(rpad(String(shown), 44) + lpad("100%", 5) + lpad(String(size), 7) + "   " + lpad(String(format: "%.1fKB/s", max(0.1, Double(size) / 1024)), 9) + "   00:00")
            }
            s.afterNotes[target.key] = FSNote(text: "← copied here from \(prettyPath(src))" + (n.isDirectory ? " (\(fileCount(n)) files)" : ""), kind: .added)
            s.show(target.parent)
            if n.isDirectory { s.inside.append(target) }
        }
        return fsResult(st, s, note: "scp copies over SSH and asks for a password unless a key is set up. The remote folder is made up.")
    }
}
