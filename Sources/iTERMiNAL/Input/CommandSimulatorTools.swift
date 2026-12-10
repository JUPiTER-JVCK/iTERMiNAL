import Foundation

// Previews for git, kill, diskutil, docker, brew, npm, swift and cargo. Like the
// rest of the simulator they run on made-up data: a small repository, a few
// processes, two containers, four packages. They give the general idea of what
// a command shows or changes, and nothing is ever run.

extension CommandSimulator {
    private static func line(_ text: String, _ kind: EffectLine.Kind = .plain) -> EffectLine { EffectLine(text: text, kind: kind) }

    private static func held(_ st: Stage, _ text: String) -> StageResult {
        StageResult(status: .skipped, stage: st, message: text + " Nothing is run in this preview.")
    }

    private static func missing(_ st: Stage, _ text: String) -> StageResult {
        StageResult(status: .waiting, stage: st, message: text)
    }

    private static func plain(_ n: Int, _ word: String) -> String { "\(n) \(word)\(n == 1 ? "" : "s")" }

    /// A flag's value with a placeholder filled in: `{{message}}` becomes a message, `{{branch}}` a branch.
    private static func toolValue(_ st: Stage, _ raw: String) -> String {
        guard let inner = CommandExplainer.placeholderName(raw) else { return fillPlaceholders(st, raw) }
        switch inner.lowercased() {
        case "message", "msg": return "Update the parser"
        case "branch": return "feature/search"
        case "pid": return "4388"
        case "container", "name": return "atlas-db"
        case "formula", "package", "pkg": return st.command == "npm" ? "express" : "wget"
        case "image": return "redis:7"
        default: return phText(st, inner)
        }
    }

    private static func toolArgs(_ st: Stage) -> [String] { st.positional.map { toolValue(st, $0.value) } }

    private static func sideBySide(_ heading: String, before: [EffectLine], after: [EffectLine]) -> [EffectLine] {
        [line("\(heading) — before", .heading)] + before + [line("\(heading) — after", .heading)] + after
    }

    // MARK: git

    private static let repoLog: [(hash: String, refs: String, subject: String, date: String)] = [
        ("a1b2c3d", " (HEAD -> main, origin/main)", "Fix parser crash on empty input", "Sun Dec 31 14:02:11 1989 -0800"),
        ("e4f5a6b", "", "Add server log viewer", "Thu Dec 28 10:15:40 1989 -0800"),
        ("9c8d7e6", "", "Initial commit", "Mon Dec 25 09:00:03 1989 -0800"),
    ]

    /// Index column, work-tree column and path, as `git status -s` shows them.
    private static let repoChanges: [(index: String, work: String, path: String)] = [
        ("M", " ", "readme.md"), (" ", "M", "src/parser.swift"), ("?", "?", "notes.txt"),
    ]

    private static let parserDiff = [
        "diff --git a/src/parser.swift b/src/parser.swift", "index 3f2a1c4..8b9d0e7 100644", "--- a/src/parser.swift", "+++ b/src/parser.swift",
        "@@ -12,3 +12,4 @@ func parse(_ input: String) -> Node? {", "     var index = 0", "-    let first = input.first!",
        "+    guard let first = input.first else { return nil }", "+    // an empty input has nothing to parse", "     return Node(first)",
    ]

    private static let readmeDiff = [
        "diff --git a/readme.md b/readme.md", "index 51c0f3a..e2b7d44 100644", "--- a/readme.md", "+++ b/readme.md", "@@ -3,3 +3,4 @@",
        " A small mapping tool.", " Run build.sh to build it.", " Notes live in notes.txt.", "+See src/ for the code.",
    ]

    private static func shortStatus(_ changes: [(index: String, work: String, path: String)]) -> [String] {
        changes.map { "\($0.index)\($0.work) \($0.path)" }
    }

    private static func fullHash(_ short: String) -> String { String((short + "9f8e7d6c5b4a39281706f5e4d3c2b1a09182736455").prefix(40)) }

    static func gitCmd(_ st: Stage) -> StageResult {
        let sub = st.subcommand?.names[0] ?? ""
        let args = toolArgs(st)
        switch sub {
        case "status":
            if let bad = usedOutside(st, ["-s", "-b", "--porcelain"]) { return notYet(bad, st) }
            if st.has("-s") || st.has("--porcelain") {
                var out = shortStatus(repoChanges)
                if st.has("-b") { out.insert("## main...origin/main", at: 0) }
                return note(ok(st, out), "A made-up repository: one staged file, one changed file and one new file.")
            }
            let out = ["On branch main", "Your branch is up to date with 'origin/main'.", "",
                       "Changes to be committed:", "  (use \"git restore --staged <file>...\" to unstage)", "\tmodified:   readme.md", "",
                       "Changes not staged for commit:", "  (use \"git add <file>...\" to update what will be committed)",
                       "  (use \"git restore <file>...\" to discard changes in working directory)", "\tmodified:   src/parser.swift", "",
                       "Untracked files:", "  (use \"git add <file>...\" to include in what will be committed)", "\tnotes.txt"]
            return note(ok(st, out), "A made-up repository: one staged file, one changed file and one new file.")

        case "log":
            if let bad = usedOutside(st, ["--oneline", "--graph", "-n", "--all", "--decorate"]) { return notYet(bad, st) }
            var commits = repoLog
            if let raw = st.value("-n"), let n = Int(toolValue(st, raw)), n >= 0 { commits = Array(commits.prefix(n)) }
            if st.has("--oneline") {
                let prefix = st.has("--graph") ? "* " : ""
                return note(ok(st, commits.map { "\(prefix)\($0.hash)\($0.refs) \($0.subject)" }), "Three made-up commits.")
            }
            var out: [String] = []
            for (k, c) in commits.enumerated() {
                if k > 0 { out.append("") }
                out += ["commit \(fullHash(c.hash))\(c.refs)", "Author: You <you@example.com>", "Date:   \(c.date)", "", "    \(c.subject)"]
            }
            return note(ok(st, out), "Three made-up commits.")

        case "diff":
            if let bad = usedOutside(st, ["--staged", "--stat", "--name-only"]) { return notYet(bad, st) }
            let staged = st.has("--staged")
            let file = staged ? "readme.md" : "src/parser.swift"
            if st.has("--name-only") { return ok(st, [file]) }
            if st.has("--stat") {
                return ok(st, staged ? [" readme.md | 1 +", " 1 file changed, 1 insertion(+)"]
                                     : [" src/parser.swift | 3 ++-", " 1 file changed, 2 insertions(+), 1 deletion(-)"])
            }
            return note(ok(st, staged ? readmeDiff : parserDiff), "A made-up change. Your real diff shows what you changed.")

        case "branch":
            if let bad = usedOutside(st, ["-a", "-v", "--show-current", "-d", "-D", "-m", "-r"]) { return notYet(bad, st) }
            if st.has("--show-current") { return ok(st, ["main"]) }
            let name = args.first
            if name == nil {
                if st.has("-r") { return ok(st, ["  origin/main"]) }
                var out = st.has("-v") ? ["  feature/preview 7f3a9b2 Try a preview pane", "* main            a1b2c3d Fix parser crash on empty input"] : ["  feature/preview", "* main"]
                if st.has("-a") { out.append(st.has("-v") ? "  remotes/origin/main a1b2c3d Fix parser crash on empty input" : "  remotes/origin/main") }
                return ok(st, out)
            }
            let before = [line("  feature/preview"), line("* main")]
            guard let name else { return ok(st, []) }
            if st.has("-d") || st.has("-D") {
                guard name == "feature/preview" else {
                    var r = ok(st, []); r.err = ["error: branch '\(name)' not found."]; return r
                }
                var r = ok(st, ["Deleted branch \(name) (was 7f3a9b2)."])
                r.effect = sideBySide("git branch", before: [line("  feature/preview   ← will be deleted", .removed), line("* main")], after: [line("* main")])
                return note(r, "Nothing is run in this preview.")
            }
            if st.has("-m") {
                var r = ok(st, [])
                r.effect = sideBySide("git branch", before: [line("  feature/preview"), line("* main   ← will be renamed", .changed)],
                                      after: [line("  feature/preview"), line("* \(name)   ← was main", .changed)])
                return note(r, "Renaming a branch keeps its commits. Nothing is run in this preview.")
            }
            var r = ok(st, [])
            r.effect = sideBySide("git branch", before: before,
                                  after: (before + [line("  \(name)   ← new branch at a1b2c3d", .added)]).sorted { $0.text.dropFirst(2) < $1.text.dropFirst(2) })
            return note(r, "A new branch is just a new name for the current commit. Nothing is run in this preview.")

        case "switch", "checkout":
            if let bad = usedOutside(st, ["-c", "-b", "-B", "-f", "--force"]) { return notYet(bad, st) }
            let newName = st.value("-c").map { toolValue(st, $0) } ?? st.value("-b").map { toolValue(st, $0) }
            let before = [line("  feature/preview"), line("* main")]
            var r: StageResult
            if let newName {
                r = ok(st, ["Switched to a new branch '\(newName)'"])
                r.effect = sideBySide("git branch", before: before,
                                      after: [line("  feature/preview"), line("* \(newName)   ← new, and now checked out", .added), line("  main")])
                return note(r, "Your files stay as they are; only the branch you are on changes. Nothing is run in this preview.")
            }
            guard let target = args.first else { return missing(st, "\(sub) needs a branch name, such as \(sub) feature/preview.") }
            guard target == "main" || target == "feature/preview" else {
                r = ok(st, []); r.err = ["fatal: invalid reference: \(target)"]; return r
            }
            r = ok(st, target == "main" ? ["Already on 'main'"] : ["Switched to branch '\(target)'"])
            if target != "main" {
                r.effect = sideBySide("git branch", before: before, after: [line("* feature/preview   ← now checked out", .changed), line("  main")])
            }
            return note(r, "Switching swaps the files in your folder for the other branch's. Nothing is run in this preview.")

        case "add":
            if let bad = usedOutside(st, ["-A", "-u", "-v", "-n", "-f", "-p"]) { return notYet(bad, st) }
            if st.has("-p") { return held(st, "git add -p asks about each change in turn, so it is not simulated.") }
            let all = st.has("-A") || st.has("-u") || args.contains(".")
            guard all || !args.isEmpty else { return missing(st, "git add needs a file, such as git add notes.txt, or -A for everything.") }
            var after = repoChanges
            for i in after.indices where all || args.contains(after[i].path) {
                if after[i].index == "?" && st.has("-u") { continue }
                if after[i].work == "M" { after[i] = ("M", " ", after[i].path) }
                if after[i].index == "?" { after[i] = ("A", " ", after[i].path) }
            }
            var r = ok(st, [])
            r.effect = sideBySide("git status -s", before: shortStatus(repoChanges).map { line($0) },
                                  after: zip(repoChanges, after).map { old, new in
                                      old.index == new.index && old.work == new.work ? line("\(new.index)\(new.work) \(new.path)") : line("\(new.index)\(new.work) \(new.path)   ← now staged", .changed)
                                  })
            return note(r, "Staging chooses what the next commit holds; the files themselves do not change.")

        case "commit":
            if let bad = usedOutside(st, ["-m", "-a", "--amend", "--no-edit"]) { return notYet(bad, st) }
            let message = st.value("-m").map { toolValue(st, $0) }
            if message == nil && !st.has("--no-edit") { return held(st, "git commit without -m opens your editor for the message, so it is not simulated.") }
            let everything = st.has("-a")
            let files = everything ? 2 : 1
            let ins = everything ? 3 : 1, del = everything ? 1 : 0
            let subject = message ?? repoLog[0].subject
            var out = ["[main 5d6e7f8] \(subject)", " \(plain(files, "file")) changed, \(plain(ins, "insertion"))(+)" + (del > 0 ? ", \(plain(del, "deletion"))(-)" : "")]
            if st.has("--amend") { out[0] = "[main 5d6e7f8] \(subject)" ; out.insert(" Date: Mon Jan 1 08:00:00 1990 -0800", at: 1) }
            var r = ok(st, out)
            let top = repoLog.map { "\($0.hash) \($0.subject)" }
            var afterLog = top
            let newLine = line("5d6e7f8 \(subject)   ← new commit", .added)
            var afterLines: [EffectLine]
            if st.has("--amend") {
                afterLog.removeFirst()
                afterLines = [line("5d6e7f8 \(subject)   ← replaces a1b2c3d", .changed)] + afterLog.map { line($0) }
            } else {
                afterLines = [newLine] + afterLog.map { line($0) }
            }
            let remaining = everything ? repoChanges.filter { $0.index == "?" } : repoChanges.filter { $0.index != "M" }
            r.effect = sideBySide("git log --oneline", before: top.map { line($0) }, after: afterLines)
                + [line("git status -s — after", .heading)] + (remaining.isEmpty ? [line("(clean)")] : shortStatus(remaining).map { line($0) })
            return note(r, "A commit saves what is staged as a new snapshot. Nothing is run in this preview.")

        case "reset":
            return StageResult(status: .skipped, stage: st, message: "git works on a repository, so it is not simulated here. The diagram above shows the effect.")

        default:
            return held(st, "git \(sub.isEmpty ? "" : sub + " ")changes a repository or reaches a remote, so a made-up preview would only be a guess.")
        }
    }

    private static func note(_ r: StageResult, _ text: String) -> StageResult {
        var c = r
        c.note = text
        return c
    }

    // MARK: kill

    static func killCmd(_ st: Stage) -> StageResult {
        if st.has("-l") {
            return ok(st, ["HUP INT QUIT ILL TRAP ABRT EMT FPE KILL BUS SEGV SYS PIPE ALRM TERM URG STOP TSTP CONT CHLD TTIN TTOU IO XCPU XFSZ VTALRM PROF WINCH INFO USR1 USR2"])
        }
        var signal = "TERM"
        for u in st.uses {
            switch u.entry.names.first ?? "" {
            case "-9", "-KILL": signal = "KILL"
            case "-15", "-TERM": signal = "TERM"
            case "-1", "-HUP": signal = "HUP"
            case "-2", "-INT": signal = "INT"
            case "-3": signal = "QUIT"
            case "-STOP": signal = "STOP"
            case "-CONT": signal = "CONT"
            case "-s": signal = (u.value.map { toolValue(st, $0) } ?? "TERM").uppercased().replacingOccurrences(of: "SIG", with: "")
            default: break
            }
        }
        let args = toolArgs(st)
        guard !args.isEmpty else { return missing(st, "kill needs a process number, such as kill 4388. ps shows the numbers.") }
        let mine = processes.filter { $0.user == "you" }
        var gone: [Int: String] = [:]
        var changed: [Int: String] = [:]
        var err: [String] = []
        for a in args {
            guard let pid = Int(a) else { err.append("kill: illegal process id: \(a)"); continue }
            guard let p = processes.first(where: { $0.pid == pid }) else { err.append("kill: \(pid): No such process"); continue }
            guard p.user == "you" else { err.append("kill: \(pid): Operation not permitted"); continue }
            switch signal {
            case "STOP": changed[pid] = "← paused until it gets CONT"
            case "CONT": changed[pid] = "← resumes"
            case "HUP": changed[pid] = "← told to reload its settings, keeps running"
            default: gone[pid] = "← stopped (\(signal))"
            }
        }
        func row(_ p: PreviewProcess) -> String { "  " + lpad(String(p.pid), 5) + "  " + p.short }
        var r = ok(st, [])
        r.err = err
        let before = mine.map { p -> EffectLine in
            if let g = gone[p.pid] { return line(row(p) + "   " + g, .removed) }
            if let c = changed[p.pid] { return line(row(p) + "   " + c, .changed) }
            return line(row(p))
        }
        let after = mine.filter { gone[$0.pid] == nil }.map { p -> EffectLine in
            if let c = changed[p.pid] { return line(row(p) + "   " + c, .changed) }
            return line(row(p))
        }
        if !gone.isEmpty || !changed.isEmpty { r.effect = sideBySide("Your processes", before: before, after: after) }
        switch signal {
        case "KILL": r.note = "-9 cannot be caught or ignored: the program gets no chance to save or clean up."
        case "TERM": r.note = "TERM asks politely, so the program can save and exit. One that ignores it needs -9."
        default: r.note = "The process list is made up. Nothing is run in this preview."
        }
        return r
    }

    // MARK: diskutil

    static func diskutilCmd(_ st: Stage) -> StageResult {
        guard st.subcommand?.names[0] == "list" else {
            return StageResult(status: .skipped, stage: st, message: "diskutil changes things or reaches outside this Mac, so a made-up preview would only be a guess. Nothing is run.")
        }
        let out = [
            "/dev/disk0 (internal, physical):",
            "   #:                       TYPE NAME                    SIZE       IDENTIFIER",
            "   0:      GUID_partition_scheme                        *500.3 GB   disk0",
            "   1:             Apple_APFS_ISC Container disk1         524.3 MB   disk0s1",
            "   2:                 Apple_APFS Container disk3         494.4 GB   disk0s2",
            "   3:        Apple_APFS_Recovery Container disk2         5.4 GB     disk0s3",
            "",
            "/dev/disk3 (synthesized):",
            "   #:                       TYPE NAME                    SIZE       IDENTIFIER",
            "   0:      APFS Container Scheme -                      +494.4 GB   disk3",
            "                                 Physical Store disk0s2",
            "   1:                APFS Volume Macintosh HD            10.5 GB    disk3s1",
            "   2:              APFS Snapshot com.apple.os.update-... 10.5 GB    disk3s1s1",
            "   3:                APFS Volume Preboot                 6.6 GB     disk3s2",
            "   4:                APFS Volume Recovery                1.0 GB     disk3s3",
            "   5:                APFS Volume Data                    291.0 GB   disk3s5",
            "   6:                APFS Volume VM                      1.1 GB     disk3s6",
        ]
        return note(ok(st, out), "A made-up 500 GB internal disk.")
    }

    // MARK: docker

    private static let containers: [(id: String, image: String, command: String, created: String, status: String, ports: String, name: String, running: Bool)] = [
        ("3f2a9c1d7e5b", "postgres:16", "\"docker-entrypoint.s…\"", "2 hours ago", "Up 2 hours", "0.0.0.0:5432->5432/tcp", "atlas-db", true),
        ("8b4e6d0a2c91", "redis:7", "\"docker-entrypoint.s…\"", "2 hours ago", "Up 2 hours", "6379/tcp", "atlas-cache", true),
        ("c91a7b3e5d02", "node:20", "\"docker-entrypoint.s…\"", "3 days ago", "Exited (0) 3 days ago", "", "old-build", false),
    ]

    private static let dockerImages: [(repo: String, tag: String, id: String, created: String, size: String)] = [
        ("postgres", "16", "a1b2c3d4e5f6", "3 weeks ago", "432MB"), ("redis", "7", "b2c3d4e5f6a7", "3 weeks ago", "138MB"), ("node", "20", "c3d4e5f6a7b8", "5 weeks ago", "1.1GB"),
    ]

    static func dockerCmd(_ st: Stage) -> StageResult {
        let sub = st.subcommand?.names[0] ?? ""
        let args = toolArgs(st)
        func cols(_ a: String, _ b: String, _ c: String, _ d: String, _ e: String, _ f: String, _ g: String) -> String {
            rpad(a, 15) + rpad(b, 15) + rpad(c, 25) + rpad(d, 15) + rpad(e, 23) + rpad(f, 25) + g
        }
        switch sub {
        case "ps":
            if let bad = usedOutside(st, ["-a", "-q"]) { return notYet(bad, st) }
            let rows = containers.filter { st.has("-a") || $0.running }
            if st.has("-q") { return ok(st, rows.map { String($0.id.prefix(12)) }) }
            let out = [cols("CONTAINER ID", "IMAGE", "COMMAND", "CREATED", "STATUS", "PORTS", "NAMES")] + rows.map { cols($0.id, $0.image, $0.command, $0.created, $0.status, $0.ports, $0.name) }
            return note(ok(st, out), "Two made-up containers are running.")
        case "images":
            if let bad = usedOutside(st, ["-a", "-q"]) { return notYet(bad, st) }
            if st.has("-q") { return ok(st, dockerImages.map { $0.id }) }
            func row(_ a: String, _ b: String, _ c: String, _ d: String, _ e: String) -> String { rpad(a, 13) + rpad(b, 10) + rpad(c, 15) + rpad(d, 15) + e }
            return note(ok(st, [row("REPOSITORY", "TAG", "IMAGE ID", "CREATED", "SIZE")] + dockerImages.map { row($0.repo, $0.tag, $0.id, $0.created, $0.size) }), "Three made-up images.")
        case "stop", "start", "restart", "rm":
            if let bad = usedOutside(st, ["-f"]) { return notYet(bad, st) }
            guard !args.isEmpty else { return missing(st, "docker \(sub) needs a container name, such as docker \(sub) atlas-db.") }
            var out: [String] = [], err: [String] = []
            var before: [EffectLine] = [], after: [EffectLine] = []
            var touched = Set<String>()
            for a in args {
                guard let c = containers.first(where: { $0.name == a || $0.id.hasPrefix(a) }) else { err.append("Error response from daemon: No such container: \(a)"); continue }
                if sub == "rm" && c.running && !st.has("-f") {
                    err.append("Error response from daemon: cannot remove container \"/\(c.name)\": container is running: stop the container before removing or force remove")
                    continue
                }
                out.append(a)
                touched.insert(c.name)
            }
            for c in containers {
                let status = c.status
                let now: String?
                let note: String
                switch sub {
                case "stop": now = c.running && touched.contains(c.name) ? "Exited (0) just now" : status; note = "← stopped"
                case "start": now = !c.running && touched.contains(c.name) ? "Up just now" : status; note = "← started"
                case "restart": now = touched.contains(c.name) ? "Up just now" : status; note = "← restarted"
                default: now = touched.contains(c.name) ? nil : status; note = "← deleted"
                }
                let hit = touched.contains(c.name) && now != status
                before.append(line("  " + rpad(c.name, 13) + status + (hit && sub == "rm" ? "   ← will be deleted" : ""), hit && sub == "rm" ? .removed : .plain))
                if let now { after.append(line("  " + rpad(c.name, 13) + now + (hit ? "   " + note : ""), hit ? .changed : .plain)) }
            }
            var r = ok(st, out)
            r.err = err
            if !touched.isEmpty { r.effect = sideBySide("docker ps -a", before: before, after: after) }
            r.note = sub == "stop" ? "stop asks the program to exit, then kills it after 10 seconds. The containers are made up." : "The containers are made up. Nothing is run in this preview."
            return r
        case "rmi":
            guard let name = args.first else { return missing(st, "docker rmi needs an image, such as docker rmi redis:7.") }
            guard let img = dockerImages.first(where: { "\($0.repo):\($0.tag)" == name || $0.repo == name || $0.id.hasPrefix(name) }) else {
                var r = ok(st, []); r.err = ["Error response from daemon: No such image: \(name)"]; return r
            }
            var r = ok(st, ["Untagged: \(img.repo):\(img.tag)", "Deleted: sha256:\(img.id)0f9e8d7c6b5a49382716"])
            func row(_ i: (repo: String, tag: String, id: String, created: String, size: String), _ tail: String) -> String { "  " + rpad("\(i.repo):\(i.tag)", 14) + i.size + tail }
            r.effect = sideBySide("docker images", before: dockerImages.map { $0.id == img.id ? line(row($0, "   ← will be deleted"), .removed) : line(row($0, "")) },
                                  after: dockerImages.filter { $0.id != img.id }.map { line(row($0, "")) })
            r.note = "An image that a container still uses cannot be removed. The images are made up."
            return r
        default:
            return held(st, "docker \(sub.isEmpty ? "" : sub + " ")starts, builds or reaches outside this Mac, so a made-up preview would only be a guess.")
        }
    }

    // MARK: brew

    private static let formulae: [(name: String, version: String)] = [("git", "2.43.0"), ("jq", "1.7.1"), ("node", "20.10.0"), ("wget", "1.21.4")]

    static func brewCmd(_ st: Stage) -> StageResult {
        let sub = st.subcommand?.names[0] ?? ""
        let args = toolArgs(st)
        switch sub {
        case "list":
            if let bad = usedOutside(st, ["--versions", "--formula"]) { return notYet(bad, st) }
            return note(ok(st, formulae.map { st.has("--versions") ? "\($0.name) \($0.version)" : $0.name }), "Four made-up packages.")
        case "leaves":
            return note(ok(st, formulae.map { $0.name }), "Four made-up packages.")
        case "outdated":
            return note(ok(st, ["node (20.10.0) < 21.5.0", "wget (1.21.4) < 1.24.5"]), "Two made-up packages are behind.")
        case "install", "uninstall":
            if let bad = usedOutside(st, []) { return notYet(bad, st) }
            guard !args.isEmpty else { return missing(st, "brew \(sub) needs a package name, such as brew \(sub) wget.") }
            let known = ["tree": "2.1.1", "wget": "1.24.5", "ripgrep": "14.0.3", "fd": "9.0.0"]
            var installed = formulae
            var out: [String] = [], err: [String] = []
            var marks: [String: (String, EffectLine.Kind)] = [:]
            for a in args {
                let have = installed.firstIndex { $0.name == a }
                if sub == "install" {
                    if let have {
                        out.append("Warning: \(a) \(installed[have].version) is already installed and up-to-date.")
                        out.append("To reinstall \(installed[have].version), run:")
                        out.append("  brew reinstall \(a)")
                        continue
                    }
                    let v = known[a] ?? "1.0.0"
                    out += ["==> Fetching \(a)", "==> Pouring \(a)--\(v).arm64_sonoma.bottle.tar.gz", "🍺  /opt/homebrew/Cellar/\(a)/\(v): 12 files, 2.4MB"]
                    installed.append((a, v))
                    marks[a] = ("← new, version \(v)", .added)
                } else {
                    guard let have else { err.append("Error: No such keg: /opt/homebrew/Cellar/\(a)"); continue }
                    out.append("Uninstalling /opt/homebrew/Cellar/\(a)/\(installed[have].version)... (19 files, 1.3MB)")
                    marks[a] = ("← will be removed", .removed)
                    installed.remove(at: have)
                }
            }
            installed.sort { $0.name < $1.name }
            var r = ok(st, out)
            r.err = err
            let before = formulae.map { f -> EffectLine in marks[f.name].map { line("  \(f.name) \(f.version)   \($0.0)", $0.1) } ?? line("  \(f.name) \(f.version)") }
            let after = installed.map { f -> EffectLine in
                if let m = marks[f.name], m.1 == .added { return line("  \(f.name) \(f.version)   \(m.0)", .added) }
                return line("  \(f.name) \(f.version)")
            }
            if !marks.isEmpty { r.effect = sideBySide("brew list", before: before, after: after) }
            r.note = "The packages are made up. Homebrew puts each one under /opt/homebrew/Cellar and links it into place."
            return r
        default:
            return held(st, "brew \(sub.isEmpty ? "" : sub + " ")downloads or changes software, so a made-up preview would only be a guess.")
        }
    }

    // MARK: Build tools

    /// atlas/ as it is, then with some entries added (each as name and note).
    private static func folderEffect(_ adds: [(name: String, note: String, kind: EffectLine.Kind)]) -> [EffectLine] {
        let names = tree.children.filter { !$0.name.hasPrefix(".") }.map { ($0.name + ($0.isDirectory ? "/" : ""), $0.name) }
        let before = names.map { line("  " + $0.0) }
        var after = names.map { n -> EffectLine in
            if let a = adds.first(where: { $0.name == n.1 || $0.name + "/" == n.0 }) { return line("  " + n.0 + "   " + a.note, a.kind) }
            return line("  " + n.0)
        }
        for a in adds where !names.contains(where: { $0.1 == a.name || $0.0 == a.name + "/" }) { after.append(line("  " + a.name + "   " + a.note, a.kind)) }
        after.sort { $0.text.lowercased() < $1.text.lowercased() }
        return sideBySide("atlas/", before: before, after: after)
    }

    static func npmCmd(_ st: Stage) -> StageResult {
        let names = st.subcommand?.names ?? []
        let sub = names.contains("install") || names.contains("i") || names.contains("add") ? "install" : (names.first ?? "")
        guard sub == "install" || sub == "ci" else {
            return held(st, "npm \(sub.isEmpty ? "" : sub + " ")runs scripts or reaches the network, so a made-up preview would only be a guess.")
        }
        if let bad = usedOutside(st, ["--save-dev", "-D", "-g"]) { return notYet(bad, st) }
        let pkgs = toolArgs(st)
        var r: StageResult
        if pkgs.isEmpty || sub == "ci" {
            r = ok(st, ["", "added 142 packages, and audited 143 packages in 4s", "", "27 packages are looking for funding", "  run `npm fund` for details", "", "found 0 vulnerabilities"])
            r.effect = folderEffect([("node_modules", "← new (142 packages)", .added), ("package-lock.json", "← new", .added)])
        } else {
            r = ok(st, ["", "added 58 packages, and audited 59 packages in 2s", "", "found 0 vulnerabilities"])
            r.effect = folderEffect([("node_modules", "← new (58 packages)", .added), ("package.json", "← \(pkgs.joined(separator: ", ")) added to dependencies", .changed), ("package-lock.json", "← new", .added)])
        }
        r.note = "Package counts are made up. npm downloads what package.json lists into node_modules."
        return r
    }

    static func swiftCmd(_ st: Stage) -> StageResult {
        guard st.subcommand?.names[0] == "build" else {
            return held(st, "swift \(st.subcommand?.names[0] ?? "")builds or runs code, so a made-up preview would only be a guess.")
        }
        var r = ok(st, ["Building for debugging...", "[5/5] Linking atlas", "Build complete! (2.31s)"])
        r.effect = [line("atlas/ — after", .heading), line("  .build/   ← new, holds the compiled program (hidden: starts with a dot)", .added)]
        r.note = "The build log is made up. The compiled program ends up in .build/debug/."
        return r
    }

    static func cargoCmd(_ st: Stage) -> StageResult {
        guard st.subcommand?.names.contains("build") == true || st.subcommand?.names.contains("b") == true else {
            return held(st, "cargo \(st.subcommand?.names[0] ?? "")builds or runs code, so a made-up preview would only be a guess.")
        }
        var r = ok(st, ["   Compiling atlas v0.1.0 (~/projects/atlas)", "    Finished dev [unoptimized + debuginfo] target(s) in 1.84s"])
        r.effect = folderEffect([("target", "← new, holds the compiled program", .added), ("Cargo.lock", "← new, records the exact versions used", .added)])
        r.note = "The build log is made up. The compiled program ends up in target/debug/."
        return r
    }
}
