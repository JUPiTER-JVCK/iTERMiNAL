import Foundation

// Before-and-after previews for rsync and scp, which copy between this Mac and
// another one. (The commands that change files here are in CommandSimulatorChanges.) They run on the made-up folder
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
        if let g = groups("^([^/@\\s:]+@[A-Za-z0-9-]+(?:\\.[A-Za-z0-9-]+)*|[A-Za-z0-9-]+(?:\\.[A-Za-z0-9-]+)+):(.*)$", s), let host = g[1], let path = g[2] {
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
