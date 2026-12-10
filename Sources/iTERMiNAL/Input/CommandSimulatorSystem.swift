import Foundation

// Previews for the system and network commands. Nothing here reads this Mac: every
// table is made up, the same way the folder is, so the preview is the same each time.

fileprivate struct PreviewProcess {
    var user: String, pid: Int, ppid: Int
    var cpu: Double, mem: Double, vsz: Int, rss: Int
    var tty: String, stat: String, start: String, time: String
    var short: String, full: String
}

fileprivate struct PreviewSocket {
    var proto: String, localHost: String, localPort: String
    var foreignHost: String, foreignPort: String, state: String
    var command: String, pid: Int, user: String, fd: String, device: String
}

extension CommandSimulator {
    static func lpad(_ s: String, _ n: Int) -> String { String(repeating: " ", count: max(0, n - s.count)) + s }
    static func rpad(_ s: String, _ n: Int) -> String { s + String(repeating: " ", count: max(0, n - s.count)) }

    private static func waitingFor(_ st: CommandExplainer.Stage, _ why: String) -> StageResult {
        StageResult(status: .waiting, stage: st, message: why)
    }

    private static func skippedChange(_ st: CommandExplainer.Stage, _ what: String) -> StageResult {
        StageResult(status: .skipped, stage: st, message: "\(what) Nothing is run in this preview.")
    }

    private static func withErr(_ st: CommandExplainer.Stage, _ lines: [String]) -> StageResult {
        var r = ok(st, [])
        r.err = lines
        return r
    }

    /// An address for a name: numbers stay as they are, `localhost` is this Mac, anything else is one made-up host.
    private static func resolve(_ host: String) -> String {
        if isMatch("^[0-9]{1,3}(\\.[0-9]{1,3}){3}$", host) { return host }
        if host == "localhost" { return "127.0.0.1" }
        return "93.184.216.34"
    }

    // MARK: less, which, env, touch

    static func lessCmd(_ st: CommandExplainer.Stage, _ stdin: [String]?) -> StageResult {
        if let bad = usedOutside(st, ["-N", "-R", "-F", "-i", "-I", "-S", "-X", "-s", "-q", "-Q", "-M", "-m", "-e", "-E", "-r", "-c"]) { return notYet(bad, st) }
        let i = lines(st, stdin, argVals(st))
        if let early = i.early { return early }
        var out = i.lines
        if st.has("-s") {
            var squeezed: [String] = []
            for l in out where !(l.isEmpty && squeezed.last?.isEmpty == true) { squeezed.append(l) }
            out = squeezed
        }
        if st.has("-N") { out = out.enumerated().map { lpad(String($0.offset + 1), 6) + " " + $0.element } }
        var r = ok(st, out)
        r.note = "less is a pager: on screen it shows these lines a page at a time, and q quits."
        return r
    }

    private static let whichPaths: [String: String] = {
        var t: [String: String] = [:]
        for n in ["cat", "ls", "cp", "mv", "rm", "mkdir", "rmdir", "chmod", "ln", "ps", "sh", "bash", "zsh", "date", "df", "sleep", "dd", "ps"] { t[n] = "/bin/\(n)" }
        for n in ["grep", "sed", "awk", "sort", "uniq", "cut", "wc", "head", "tail", "tr", "tee", "find", "xargs", "diff", "du", "stat", "curl",
                  "git", "ssh", "scp", "tar", "zip", "unzip", "open", "make", "python3", "ruby", "perl", "less", "man", "touch", "env", "which",
                  "lsof", "swift", "defaults", "plutil", "pbcopy", "pbpaste", "basename", "dirname", "dscacheutil", "say", "sips", "xattr",
                  "mdfind", "caffeinate", "screencapture", "hdiutil", "tmutil", "log"] { t[n] = "/usr/bin/\(n)" }
        for n in ["ping", "ifconfig", "route"] { t[n] = "/sbin/\(n)" }
        for n in ["netstat", "arp", "traceroute", "scutil", "diskutil", "softwareupdate", "pmset", "ipconfig", "launchctl", "networksetup"] { t[n] = "/usr/sbin/\(n)" }
        t["mdutil"] = "/usr/bin/mdutil"
        for n in ["brew", "jq", "node", "npm", "cargo"] { t[n] = "/opt/homebrew/bin/\(n)" }
        t["docker"] = "/usr/local/bin/docker"
        return t
    }()

    private static let whichBuiltins: Set<String> = ["cd", "echo", "pwd", "kill", "type", "alias", "source", "export", "test", "read", "exit", "history", "printf"]

    static func whichCmd(_ st: CommandExplainer.Stage) -> StageResult {
        if let bad = usedOutside(st, ["-a", "-s"]) { return notYet(bad, st) }
        let names = argVals(st)
        guard !names.isEmpty else { return waitingFor(st, "which needs a command name, such as which python3.") }
        if st.has("-s") { return ok(st, []) }
        var out: [String] = []
        for n in names {
            if whichBuiltins.contains(n) { out.append("\(n): shell built-in command") }
            else if let p = whichPaths[n] { out.append(p) }
            else { out.append("\(n) not found") }
        }
        var r = ok(st, out)
        r.note = "The paths are the usual ones on a Mac. Yours may differ."
        return r
    }

    private static let envBase = ["TERM_PROGRAM=iTERMiNAL", "SHELL=/bin/zsh", "TERM=xterm-256color", "USER=you", "LOGNAME=you", "HOME=/Users/you",
                                  "PATH=/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin:/usr/sbin:/sbin", "PWD=/Users/you/projects/atlas",
                                  "LANG=en_US.UTF-8", "EDITOR=nano", "TMPDIR=/var/folders/zz/atlas/T/"]

    static func envCmd(_ st: CommandExplainer.Stage) -> StageResult {
        if let bad = usedOutside(st, ["-i", "-u"]) { return notYet(bad, st) }
        let args = argVals(st)
        let sets = args.prefix { $0.contains("=") && !$0.hasPrefix("-") }
        let command = args.dropFirst(sets.count)
        if let c = command.first {
            return skippedChange(st, "env would run \(c) with those settings, so it is not simulated.")
        }
        var vars = st.has("-i") ? [] : envBase
        for u in st.uses where u.entry.names.contains("-u") {
            if let name = u.value { vars.removeAll { $0.hasPrefix(name + "=") } }
        }
        for s in sets {
            let name = s.components(separatedBy: "=")[0]
            vars.removeAll { $0.hasPrefix(name + "=") }
            vars.append(s)
        }
        var r = ok(st, vars)
        r.note = "A short, made-up environment. Yours has more."
        return r
    }

    static func touchCmd(_ st: CommandExplainer.Stage) -> StageResult {
        if let bad = usedOutside(st, ["-c"]) { return notYet(bad, st) }
        let names = argVals(st)
        guard !names.isEmpty else { return waitingFor(st, "touch needs a file name, such as notes.txt.") }
        let did = names.map { node(at: $0) != nil ? "sets the modified time of \($0) to now" : (st.has("-c") ? "leaves \($0) alone, since it does not exist" : "creates an empty \($0)") }
        var r = ok(st, [])
        r.note = "touch prints nothing. It " + did.joined(separator: ", and ") + ". Nothing is run in this preview."
        return r
    }

    // MARK: ps

    private static let processes: [PreviewProcess] = [
        PreviewProcess(user: "root", pid: 1, ppid: 0, cpu: 0.0, mem: 0.1, vsz: 408_500_000, rss: 11_200, tty: "??", stat: "Ss", start: "8:00AM", time: "0:42.17",
                       short: "launchd", full: "/sbin/launchd"),
        PreviewProcess(user: "_windowserver", pid: 365, ppid: 1, cpu: 3.2, mem: 1.4, vsz: 415_900_000, rss: 233_000, tty: "??", stat: "Ss", start: "8:00AM", time: "9:05.31",
                       short: "WindowServer", full: "/System/Library/PrivateFrameworks/SkyLight.framework/Resources/WindowServer -daemon"),
        PreviewProcess(user: "you", pid: 688, ppid: 1, cpu: 0.0, mem: 0.3, vsz: 411_300_000, rss: 47_000, tty: "??", stat: "S", start: "8:01AM", time: "0:03.40",
                       short: "Finder", full: "/System/Library/CoreServices/Finder.app/Contents/MacOS/Finder"),
        PreviewProcess(user: "you", pid: 692, ppid: 1, cpu: 0.0, mem: 0.2, vsz: 411_100_000, rss: 31_000, tty: "??", stat: "S", start: "8:01AM", time: "0:01.12",
                       short: "Dock", full: "/System/Library/CoreServices/Dock.app/Contents/MacOS/Dock"),
        PreviewProcess(user: "you", pid: 1012, ppid: 1, cpu: 1.8, mem: 2.6, vsz: 1_623_000_000, rss: 437_000, tty: "??", stat: "S", start: "8:03AM", time: "4:21.09",
                       short: "Google Chrome", full: "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome"),
        PreviewProcess(user: "you", pid: 4150, ppid: 1, cpu: 0.4, mem: 0.5, vsz: 411_800_000, rss: 82_000, tty: "??", stat: "S", start: "8:05AM", time: "0:18.66",
                       short: "iTERMiNAL", full: "/Applications/iTERMiNAL.app/Contents/MacOS/iTERMiNAL"),
        PreviewProcess(user: "you", pid: 4201, ppid: 4150, cpu: 0.0, mem: 0.1, vsz: 410_400_000, rss: 9_100, tty: "s000", stat: "Ss", start: "8:05AM", time: "0:00.14",
                       short: "-zsh", full: "-zsh"),
        PreviewProcess(user: "you", pid: 4388, ppid: 4201, cpu: 0.1, mem: 0.4, vsz: 412_600_000, rss: 66_000, tty: "s001", stat: "S+", start: "8:09AM", time: "0:02.51",
                       short: "node", full: "node /Users/you/projects/atlas/server.js"),
        PreviewProcess(user: "you", pid: 4402, ppid: 4201, cpu: 0.0, mem: 0.0, vsz: 410_000_000, rss: 1_800, tty: "s000", stat: "R+", start: "8:11AM", time: "0:00.00",
                       short: "ps", full: "ps"),
    ]

    static func psCmd(_ st: CommandExplainer.Stage) -> StageResult {
        let allowed = ["-a", "-x", "-u", "-e", "-A", "-f", "-p"]
        for u in st.uses where !u.entry.names.contains(where: { allowed.contains($0) }) { return notYet(u.typed, st) }
        if let w = st.unknown.first { return notYet(w.value, st) }
        if let extra = argVals(st).first { return notYet(extra, st) }

        var rows = processes
        if let p = st.value("-p") {
            let pid = Int(flagVal(st, p)) ?? -1
            rows = rows.filter { $0.pid == pid }
        } else if st.has("-e") || st.has("-A") || (st.has("-a") && st.has("-x")) {
            // every process
        } else if st.has("-x") {
            rows = rows.filter { $0.user == "you" }
        } else if st.has("-a") {
            rows = rows.filter { $0.tty != "??" }
        } else {
            rows = rows.filter { $0.tty == "s000" }
        }

        var out: [String] = []
        if st.has("-u") {
            out.append(rpad("USER", 16) + lpad("PID", 6) + lpad("%CPU", 6) + lpad("%MEM", 5) + lpad("VSZ", 11) + lpad("RSS", 8) + "   " + rpad("TT", 5) + rpad("STAT", 5) + lpad("STARTED", 8) + lpad("TIME", 9) + " COMMAND")
            for p in rows {
                out.append(rpad(p.user, 16) + lpad(String(p.pid), 6) + lpad(String(format: "%.1f", p.cpu), 6) + lpad(String(format: "%.1f", p.mem), 5)
                           + lpad(String(p.vsz), 11) + lpad(String(p.rss), 8) + "   " + rpad(p.tty, 5) + rpad(p.stat, 5) + lpad(p.start, 8) + lpad(p.time, 9) + " " + p.full)
            }
        } else if st.has("-f") {
            out.append(lpad("UID", 5) + lpad("PID", 6) + lpad("PPID", 6) + lpad("C", 4) + " " + rpad("STIME", 7) + " " + rpad("TTY", 8) + lpad("TIME", 10) + " CMD")
            for p in rows {
                out.append(lpad(p.user == "you" ? "501" : "0", 5) + lpad(String(p.pid), 6) + lpad(String(p.ppid), 6) + lpad("0", 4) + " " + rpad(p.start, 7) + " "
                           + rpad(p.tty == "??" ? "??" : "tty" + p.tty, 8) + lpad(p.time, 10) + " " + p.full)
            }
        } else {
            out.append(lpad("PID", 5) + " " + rpad("TTY", 8) + lpad("TIME", 10) + " CMD")
            for p in rows { out.append(lpad(String(p.pid), 5) + " " + rpad(p.tty == "??" ? "??" : "tty" + p.tty, 8) + lpad(p.time, 10) + " " + p.short) }
        }
        var r = ok(st, out)
        r.note = "These nine processes are made up. A real Mac runs hundreds."
        return r
    }

    // MARK: df

    private static let volumes: [(fs: String, size: Int, used: Int, avail: Int, iused: Int, ifree: Int, mount: String)] = [
        ("/dev/disk3s1s1", 482_344_960, 10_485_760, 178_257_920, 404_620, 1_782_575_200, "/"),
        ("devfs", 205, 205, 0, 710, 0, "/dev"),
        ("/dev/disk3s6", 482_344_960, 1_048_576, 178_257_920, 1, 1_782_575_200, "/System/Volumes/VM"),
        ("/dev/disk3s5", 482_344_960, 284_164_096, 178_257_920, 2_840_000, 1_782_575_200, "/System/Volumes/Data"),
        ("map auto_home", 0, 0, 0, 0, 0, "/System/Volumes/Data/home"),
    ]

    private static func percent(_ part: Int, _ whole: Int) -> String {
        whole == 0 ? "100%" : "\(Int((Double(part) / Double(whole) * 100).rounded(.up)))%"
    }

    private static func readable(_ kb: Int) -> String {
        if kb >= 1_048_576 { return "\(Int((Double(kb) / 1_048_576).rounded()))Gi" }
        if kb >= 1024 { return "\(Int((Double(kb) / 1024).rounded()))Mi" }
        return kb == 0 ? "0Bi" : "\(kb)Ki"
    }

    static func dfCmd(_ st: CommandExplainer.Stage) -> StageResult {
        if let bad = usedOutside(st, ["-h", "-k"]) { return notYet(bad, st) }
        let human = st.has("-h"), kilo = st.has("-k")
        func row(_ a: String, _ b: String, _ c: String, _ d: String, _ e: String, _ f: String, _ g: String, _ h: String) -> String {
            rpad(a, 16) + " " + lpad(b, 10) + " " + lpad(c, 9) + " " + lpad(d, 9) + " " + lpad(e, 8) + " " + lpad(f, 7) + " " + lpad(g, 10) + " " + lpad(h, 6) + "  "
        }
        let sizeLabel = human ? "Size" : (kilo ? "1024-blocks" : "512-blocks")
        var out = [row("Filesystem", sizeLabel, human ? "Used" : "Used", human ? "Avail" : "Available", "Capacity", "iused", "ifree", "%iused") + "Mounted on"]
        var chosen = volumes
        if let path = argVals(st).first {
            chosen = volumes.filter { $0.mount == (path == "/" ? "/" : "/System/Volumes/Data") }
        }
        for v in chosen {
            func fig(_ kb: Int) -> String { human ? readable(kb) : String(kilo ? kb : kb * 2) }
            out.append(row(v.fs, fig(v.size), fig(v.used), fig(v.avail), percent(v.used, v.used + v.avail), String(v.iused), String(v.ifree),
                           percent(v.iused, v.iused + v.ifree)) + v.mount)
        }
        var r = ok(st, out)
        r.note = "A made-up 500 GB disk."
        return r
    }

    // MARK: Addresses on this made-up Mac

    private static let wifiMAC = "a4:83:e7:1c:5e:90"
    private static let routerMAC = "a0:36:bc:12:34:56"

    // MARK: ifconfig, ipconfig, arp, route

    private static let lo0Block = [
        "lo0: flags=8049<UP,LOOPBACK,RUNNING,MULTICAST> mtu 16384",
        "\toptions=1203<RXCSUM,TXCSUM,TXSTATUS,SW_TIMESTAMP>",
        "\tinet 127.0.0.1 netmask 0xff000000",
        "\tinet6 ::1 prefixlen 128",
        "\tinet6 fe80::1%lo0 prefixlen 64 scopeid 0x1",
        "\tnd6 options=201<PERFORMNUD,DAD>",
    ]
    private static let en0Block = [
        "en0: flags=8863<UP,BROADCAST,SMART,RUNNING,SIMPLEX,MULTICAST> mtu 1500",
        "\toptions=6460<TSO4,TSO6,CHANNEL_IO,PARTIAL_CSUM,ZEROINVERT_CSUM>",
        "\tether \(wifiMAC)",
        "\tinet6 fe80::1c3b:7a2e:55d1:9a4c%en0 prefixlen 64 secured scopeid 0xc",
        "\tinet 192.168.1.23 netmask 0xffffff00 broadcast 192.168.1.255",
        "\tnd6 options=201<PERFORMNUD,DAD>",
        "\tmedia: autoselect",
        "\tstatus: active",
    ]

    static func ifconfigCmd(_ st: CommandExplainer.Stage) -> StageResult {
        if let bad = usedOutside(st, ["-a", "-l", "-u", "-d"]) { return notYet(bad, st) }
        let args = argVals(st)
        if st.has("-l") { return ok(st, [st.has("-d") ? "" : "lo0 gif0 stf0 en0 awdl0 llw0 bridge0 utun0"]) }
        if let name = args.first {
            switch name {
            case "lo0": return ok(st, lo0Block)
            case "en0": return ok(st, en0Block)
            default: return withErr(st, ["ifconfig: interface \(name) does not exist"])
            }
        }
        var r = ok(st, lo0Block + en0Block)
        r.note = "Only the two interfaces that matter here are made up. A real Mac lists more."
        return r
    }

    static func ipconfigCmd(_ st: CommandExplainer.Stage) -> StageResult {
        guard let sub = st.subcommand?.names[0] else { return unsupported("ipconfig needs a subcommand, such as getifaddr en0.", st) }
        let args = argVals(st)
        switch sub {
        case "getiflist": return ok(st, ["en0"])
        case "ifcount": return ok(st, ["1"])
        case "getifaddr":
            guard let name = args.first else { return waitingFor(st, "getifaddr needs an interface, such as en0.") }
            return name == "en0" ? ok(st, ["192.168.1.23"]) : ok(st, [])
        case "getoption":
            guard args.count >= 2 else { return waitingFor(st, "getoption needs an interface and an option, such as en0 router.") }
            let options = ["router": "192.168.1.1", "subnet_mask": "255.255.255.0", "domain_name_server": "192.168.1.1", "domain_name": "lan", "lease_time": "0x15180"]
            return args[0] == "en0" ? ok(st, options[args[1]].map { [$0] } ?? []) : ok(st, [])
        case "set", "setverbose", "waitall":
            return skippedChange(st, "ipconfig \(sub) changes how this Mac's network is set up, and needs root.")
        default:
            return unsupported("ipconfig \(sub) is not simulated yet.", st)
        }
    }

    static func arpCmd(_ st: CommandExplainer.Stage) -> StageResult {
        if st.has("-d") || st.has("-s") || st.has("-S") || st.has("-f") {
            return skippedChange(st, "This changes the ARP table, which needs root.")
        }
        if let bad = usedOutside(st, ["-a", "-n"]) { return notYet(bad, st) }
        let named = !st.has("-n")
        let table: [(ip: String, mac: String, name: String, extra: String)] = [
            ("192.168.1.1", routerMAC, named ? "router.lan" : "?", " ifscope [ethernet]"),
            ("192.168.1.7", "3c:22:fb:4e:11:08", "?", " ifscope [ethernet]"),
            ("192.168.1.19", "f0:18:98:5b:77:ce", "?", " ifscope [ethernet]"),
            ("192.168.1.255", "ff:ff:ff:ff:ff:ff", "?", " ifscope [ethernet]"),
            ("224.0.0.251", "1:0:5e:0:0:fb", "mdns.mcast.net", " ifscope permanent [ethernet]"),
        ]
        func line(_ e: (ip: String, mac: String, name: String, extra: String)) -> String { "\(e.name) (\(e.ip)) at \(e.mac) on en0\(e.extra)" }
        if let host = argVals(st).first, !st.has("-a") {
            let ip = resolve(host)
            if let e = table.first(where: { $0.ip == ip }) { return ok(st, [line(e)]) }
            return ok(st, ["\(host) (\(ip)) -- no entry"])
        }
        guard st.has("-a") else { return unsupported("arp needs -a, or the name of a machine to look up.", st) }
        return ok(st, table.map(line))
    }

    static func routeCmd(_ st: CommandExplainer.Stage) -> StageResult {
        guard let sub = st.subcommand?.names[0] else { return unsupported("route needs a subcommand. Try route get default.", st) }
        guard sub == "get" else { return skippedChange(st, "route \(sub) changes or watches this Mac's routing table.") }
        if let bad = usedOutside(st, ["-n"]) { return notYet(bad, st) }
        guard let dest = argVals(st).first else { return waitingFor(st, "route get needs a destination, such as default or example.com.") }
        if dest == "localhost" || dest.hasPrefix("127.") {
            return ok(st, ["   route to: \(dest)", "destination: \(dest)", "    gateway: 127.0.0.1", "  interface: lo0",
                           "      flags: <UP,HOST,DONE,LOCAL>"])
        }
        return ok(st, ["   route to: \(dest)", "destination: default", "       mask: default", "    gateway: 192.168.1.1", "  interface: en0",
                       "      flags: <UP,GATEWAY,DONE,STATIC,PRCLONING,GLOBAL>",
                       " recvpipe  sendpipe  ssthresh  rtt,msec    rttvar  hopcount      mtu     expire",
                       "       0         0         0         0         0         0      1500         0 "])
    }

    // MARK: Sockets: netstat and lsof

    private static let sockets: [PreviewSocket] = [
        PreviewSocket(proto: "tcp4", localHost: "*", localPort: "8080", foreignHost: "*", foreignPort: "*", state: "LISTEN",
                      command: "node", pid: 4388, user: "you", fd: "23u", device: "0x7e1b0f1e5a2c3d4b"),
        PreviewSocket(proto: "tcp4", localHost: "*", localPort: "5000", foreignHost: "*", foreignPort: "*", state: "LISTEN",
                      command: "ControlCe", pid: 1129, user: "you", fd: "7u", device: "0x3a9d4c2e1b5f6a70"),
        PreviewSocket(proto: "tcp4", localHost: "127.0.0.1", localPort: "5432", foreignHost: "*", foreignPort: "*", state: "LISTEN",
                      command: "postgres", pid: 902, user: "you", fd: "7u", device: "0x5c0e9a3b7d2f1e84"),
        PreviewSocket(proto: "tcp4", localHost: "192.168.1.23", localPort: "52814", foreignHost: "140.82.112.4", foreignPort: "443", state: "ESTABLISHED",
                      command: "Google", pid: 1012, user: "you", fd: "31u", device: "0x6f2b8d1c4e9a0357"),
        PreviewSocket(proto: "tcp4", localHost: "192.168.1.23", localPort: "53010", foreignHost: "93.184.216.34", foreignPort: "443", state: "ESTABLISHED",
                      command: "Google", pid: 1012, user: "you", fd: "34u", device: "0x1d7a5e3c9b8f2460"),
        PreviewSocket(proto: "udp4", localHost: "*", localPort: "5353", foreignHost: "*", foreignPort: "*", state: "",
                      command: "mDNSRespo", pid: 380, user: "_mdnsres", fd: "10u", device: "0x4b8c2f6a0d3e9175"),
    ]

    private static let portNames = ["443": "https", "8080": "http-alt", "5000": "commplex-main", "5432": "postgresql", "5353": "mdns"]

    static func netstatCmd(_ st: CommandExplainer.Stage) -> StageResult {
        if let bad = usedOutside(st, ["-a", "-n", "-r", "-i", "-p", "-f"]) { return notYet(bad, st) }
        let numeric = st.has("-n")
        if st.has("-r") {
            func routeRow(_ d: String, _ g: String, _ f: String, _ n: String, _ e: String) -> String { rpad(d, 19) + rpad(g, 19) + rpad(f, 20) + lpad(n, 6) + lpad(e, 7) }
            let table = [("default", "192.168.1.1", "UGScg", "en0", ""), ("127", "127.0.0.1", "UCS", "lo0", ""), ("127.0.0.1", "127.0.0.1", "UH", "lo0", ""),
                         ("169.254", "link#12", "UCS", "en0", "!"), ("192.168.1", "link#12", "UCS", "en0", "!"), ("192.168.1.1/32", "link#12", "UCS", "en0", "!"),
                         ("192.168.1.1", routerMAC, "UHLWIir", "en0", "1189"), ("192.168.1.23/32", "link#12", "UCS", "en0", "!"),
                         ("192.168.1.255", "ff:ff:ff:ff:ff:ff", "UHLWbI", "en0", "!")]
            return ok(st, ["Routing tables", "", "Internet:", routeRow("Destination", "Gateway", "Flags", "Netif", "Expire")] + table.map { routeRow($0.0, $0.1, $0.2, $0.3, $0.4) })
        }
        if st.has("-i") {
            func ifaceRow(_ n: String, _ m: String, _ net: String, _ a: String, _ ip: String, _ ie: String, _ op: String, _ oe: String, _ c: String) -> String {
                rpad(n, 6) + lpad(m, 6) + " " + rpad(net, 13) + rpad(a, 19) + lpad(ip, 10) + lpad(ie, 6) + lpad(op, 10) + lpad(oe, 6) + lpad(c, 6)
            }
            return ok(st, [ifaceRow("Name", "Mtu", "Network", "Address", "Ipkts", "Ierrs", "Opkts", "Oerrs", "Coll"),
                           ifaceRow("lo0", "16384", "<Link#1>", "", "4120934", "0", "4120934", "0", "0"),
                           ifaceRow("lo0", "16384", "127", "127.0.0.1", "4120934", "-", "4120934", "-", "-"),
                           ifaceRow("en0", "1500", "<Link#12>", wifiMAC, "9033312", "0", "5120007", "0", "0"),
                           ifaceRow("en0", "1500", "192.168.1", "192.168.1.23", "9033312", "-", "5120007", "-", "-")])
        }
        var rows = sockets
        if let fam = st.value("-f") {
            guard flagVal(st, fam) == "inet" else { return notYet("-f \(flagVal(st, fam))", st) }
        }
        if let p = st.value("-p") {
            let proto = flagVal(st, p).lowercased()
            guard proto == "tcp" || proto == "udp" else { return notYet("-p \(proto)", st) }
            rows = rows.filter { $0.proto.hasPrefix(proto) }
        }
        if !st.has("-a") { rows = rows.filter { $0.state == "ESTABLISHED" } }
        func host(_ h: String, _ p: String) -> String {
            let port = numeric ? p : (portNames[p] ?? p)
            return h + "." + port
        }
        func sockRow(_ proto: String, _ local: String, _ foreign: String, _ state: String) -> String {
            rpad(proto, 6) + lpad("0", 6) + " " + lpad("0", 6) + "  " + rpad(local, 22) + rpad(foreign, 22) + state
        }
        var out = [st.has("-a") ? "Active Internet connections (including servers)" : "Active Internet connections",
                   rpad("Proto", 6) + lpad("Recv-Q", 6) + " " + lpad("Send-Q", 6) + "  " + rpad("Local Address", 22) + rpad("Foreign Address", 22) + "(state)"]
        for s in rows { out.append(sockRow(s.proto, host(s.localHost, s.localPort), host(s.foreignHost, s.foreignPort), s.state)) }
        var r = ok(st, out)
        r.note = "A few made-up connections. A real Mac has many more."
        return r
    }

    static func lsofCmd(_ st: CommandExplainer.Stage) -> StageResult {
        if let bad = usedOutside(st, ["-i", "-t", "-P", "-n", "-p", "-c", "-u"]) { return notYet(bad, st) }
        guard st.has("-i") else {
            return unsupported("lsof without -i lists every open file, which is not simulated. Try lsof -i :8080 for network connections.", st)
        }
        var rows = sockets
        if let raw = st.value("-i") {
            var spec = flagVal(st, raw)
            if spec.hasPrefix("4") || spec.hasPrefix("6") { spec.removeFirst() }
            let parts = spec.components(separatedBy: ":")
            let proto = parts[0].lowercased()
            if !proto.isEmpty {
                guard proto == "tcp" || proto == "udp" else { return notYet("-i \(spec)", st) }
                rows = rows.filter { $0.proto.hasPrefix(proto) }
            }
            if parts.count > 1, !parts[1].isEmpty {
                guard parts[1].allSatisfy({ $0.isNumber }) else { return notYet("-i \(spec)", st) }
                rows = rows.filter { $0.localPort == parts[1] || $0.foreignPort == parts[1] }
            }
        }
        if let p = st.value("-p") { let pid = Int(flagVal(st, p)) ?? -1; rows = rows.filter { $0.pid == pid } }
        if let c = st.value("-c") { let name = flagVal(st, c); rows = rows.filter { $0.command.hasPrefix(name) } }
        if let u = st.value("-u") { let name = flagVal(st, u); rows = rows.filter { $0.user == name } }
        if st.has("-t") {
            var seen: [Int] = []
            for s in rows where !seen.contains(s.pid) { seen.append(s.pid) }
            return ok(st, seen.map(String.init))
        }
        if rows.isEmpty { return ok(st, []) }
        func row(_ c: String, _ pid: String, _ user: String, _ fd: String, _ type: String, _ dev: String, _ size: String, _ node: String, _ name: String) -> String {
            rpad(c, 9) + " " + lpad(pid, 5) + " " + rpad(user, 8) + " " + rpad(fd, 4) + " " + rpad(type, 5) + " " + lpad(dev, 18) + " " + lpad(size, 8) + " " + rpad(node, 4) + " " + name
        }
        var out = [row("COMMAND", "PID", "USER", "FD", "TYPE", "DEVICE", "SIZE/OFF", "NODE", "NAME")]
        for s in rows {
            let local = "\(s.localHost):\(s.localPort)"
            let name = s.state == "ESTABLISHED" ? "\(local)->\(s.foreignHost):\(s.foreignPort) (\(s.state))" : (s.state.isEmpty ? local : "\(local) (\(s.state))")
            out.append(row(s.command, String(s.pid), s.user, s.fd, "IPv4", s.device, s.proto.hasPrefix("tcp") ? "0t0" : "0t0", s.proto.hasPrefix("tcp") ? "TCP" : "UDP", name))
        }
        var r = ok(st, out)
        r.note = "These connections are made up."
        return r
    }

    // MARK: ping and traceroute

    static func pingCmd(_ st: CommandExplainer.Stage) -> StageResult {
        if let bad = usedOutside(st, ["-c", "-q", "-n", "-i", "-t"]) { return notYet(bad, st) }
        guard let host = argVals(st).first else { return waitingFor(st, "ping needs a machine to contact, such as example.com.") }
        var count = 4
        var endless = true
        if let raw = st.value("-c") {
            guard let n = Int(flagVal(st, raw)), n > 0 else { return unsupported("-c needs a number, such as 4.", st) }
            guard n <= 10 else { return unsupported("-c \(n) is more replies than a preview lists. Try 10 or fewer.", st) }
            count = n
            endless = false
        }
        let ip = resolve(host)
        let local = ip == "127.0.0.1"
        let base = local ? [0.061, 0.082, 0.057, 0.074, 0.069, 0.058, 0.077, 0.063, 0.071, 0.060] : [11.842, 10.917, 12.303, 11.215, 11.508, 10.964, 12.071, 11.390, 11.126, 11.732]
        let times = Array(base.prefix(count))
        let digits = local ? "%.3f" : "%.3f"
        var out = ["PING \(host) (\(ip)): 56 data bytes"]
        if !st.has("-q") {
            for (k, t) in times.enumerated() { out.append("64 bytes from \(ip): icmp_seq=\(k) ttl=\(local ? 64 : 57) time=\(String(format: digits, t)) ms") }
        }
        let mean = times.reduce(0, +) / Double(times.count)
        let dev = (times.map { ($0 - mean) * ($0 - mean) }.reduce(0, +) / Double(times.count)).squareRoot()
        out += ["", "--- \(host) ping statistics ---",
                "\(count) packets transmitted, \(count) packets received, 0.0% packet loss",
                "round-trip min/avg/max/stddev = \(String(format: "%.3f", times.min() ?? 0))/\(String(format: "%.3f", mean))/\(String(format: "%.3f", times.max() ?? 0))/\(String(format: "%.3f", dev)) ms"]
        var r = ok(st, out)
        r.note = endless
            ? "Without -c, ping keeps going until you press ⌃C. This shows the first four replies, then the summary ⌃C prints."
            : "The replies and times are made up."
        return r
    }

    static func tracerouteCmd(_ st: CommandExplainer.Stage) -> StageResult {
        if let bad = usedOutside(st, ["-n", "-m"]) { return notYet(bad, st) }
        guard let host = argVals(st).first else { return waitingFor(st, "traceroute needs a machine to reach, such as example.com.") }
        var maxHops = 64
        if let raw = st.value("-m") {
            guard let n = Int(flagVal(st, raw)), n > 0 else { return unsupported("-m needs a number, such as 5.", st) }
            maxHops = n
        }
        let ip = resolve(host)
        let numeric = st.has("-n")
        var out = ["traceroute to \(host) (\(ip)), \(maxHops) hops max, 52 byte packets"]
        func hop(_ n: Int, _ name: String?, _ addr: String, _ t: [String]) -> String {
            let who = numeric || name == nil ? addr : "\(name ?? addr) (\(addr))"
            return lpad(String(n), 2) + "  " + who + "  " + t.map { $0 + " ms" }.joined(separator: "  ")
        }
        if ip == "127.0.0.1" {
            out.append(hop(1, "localhost", "127.0.0.1", ["0.062", "0.071", "0.049"]))
        } else {
            let hops: [(Int, String?, String, [String])?] = [
                (1, "router.lan", "192.168.1.1", ["2.114", "1.870", "1.992"]),
                (2, nil, "10.64.0.1", ["8.403", "7.915", "8.221"]),
                nil,
                (4, "ae-2.core1.isp.net", "72.14.215.85", ["10.532", "11.016", "10.874"]),
                (5, nil, ip, ["11.311", "11.025", "11.470"]),
            ]
            for (k, h) in hops.enumerated() where k + 1 <= maxHops {
                if let h { out.append(hop(h.0, h.1, h.2, h.3)) } else { out.append(lpad(String(k + 1), 2) + "  * * *") }
            }
        }
        var r = ok(st, out)
        r.note = "The hops are made up."
        return r
    }

    // MARK: Settings: networksetup, scutil, dscacheutil

    static func networksetupCmd(_ st: CommandExplainer.Stage) -> StageResult {
        guard let use = st.uses.first, let action = use.entry.names.first else {
            return unsupported("networksetup needs an option, such as -listallnetworkservices.", st)
        }
        let arg = use.value.map { flagVal(st, $0) }
        func needs(_ what: String) -> StageResult { waitingFor(st, "\(action) needs \(what).") }
        switch action {
        case "-listallnetworkservices":
            return ok(st, ["An asterisk (*) denotes that a network service is disabled.", "Wi-Fi", "Thunderbolt Bridge"])
        case "-listallhardwareports":
            return ok(st, ["Hardware Port: Wi-Fi", "Device: en0", "Ethernet Address: \(wifiMAC)", "",
                           "Hardware Port: Thunderbolt Bridge", "Device: bridge0", "Ethernet Address: N/A", "",
                           "VLAN Configurations", "==================="])
        case "-listnetworkserviceorder":
            return ok(st, ["An asterisk (*) denotes that a network service is disabled.", "(1) Wi-Fi", "(Hardware Port: Wi-Fi, Device: en0)", "",
                           "(2) Thunderbolt Bridge", "(Hardware Port: Thunderbolt Bridge, Device: bridge0)", ""])
        case "-getcomputername":
            return ok(st, ["Atlas Mac"])
        case "-getinfo", "-getdnsservers", "-getsearchdomains", "-getwebproxy":
            guard let service = arg else { return needs("a service, such as Wi-Fi") }
            guard service == "Wi-Fi" else { return unsupported("Only the Wi-Fi service is made up in this preview.", st) }
            switch action {
            case "-getinfo":
                return ok(st, ["DHCP Configuration", "IP address: 192.168.1.23", "Subnet mask: 255.255.255.0", "Router: 192.168.1.1", "Client ID: ",
                               "IPv6: Automatic", "IPv6 IP address: none", "IPv6 Router: none", "Wi-Fi ID: \(wifiMAC)"])
            case "-getdnsservers": return ok(st, ["1.1.1.1", "1.0.0.1"])
            case "-getsearchdomains": return ok(st, ["There aren't any Search Domains set on Wi-Fi."])
            default: return ok(st, ["Enabled: No", "Server: ", "Port: 0", "Authenticated Proxy Enabled: 0"])
            }
        case "-getairportpower":
            guard let device = arg else { return needs("a device, such as en0") }
            return device == "en0" ? ok(st, ["Wi-Fi Power (en0): On"]) : withErr(st, ["** Error: \(device) is not a Wi-Fi interface."])
        case "-getairportnetwork":
            guard let device = arg else { return needs("a device, such as en0") }
            return device == "en0" ? ok(st, ["Current Wi-Fi Network: HomeNetwork"]) : withErr(st, ["** Error: \(device) is not a Wi-Fi interface."])
        case "-listpreferredwirelessnetworks":
            guard let device = arg else { return needs("a device, such as en0") }
            return device == "en0" ? ok(st, ["Preferred networks on en0:", "\tHomeNetwork", "\tCafe Guest"]) : withErr(st, ["** Error: \(device) is not a Wi-Fi interface."])
        default:
            if action.hasPrefix("-set") || action == "-detectnewhardware" {
                return skippedChange(st, "\(action) changes this Mac's network settings, and needs an administrator.")
            }
            return notYet(action, st)
        }
    }

    static func scutilCmd(_ st: CommandExplainer.Stage) -> StageResult {
        guard let use = st.uses.first, let action = use.entry.names.first else {
            return unsupported("scutil on its own opens an interactive prompt, which is not simulated. Try scutil --get ComputerName.", st)
        }
        let arg = use.value.map { flagVal(st, $0) }
        switch action {
        case "--get":
            guard let pref = arg else { return waitingFor(st, "--get needs a name: ComputerName, LocalHostName or HostName.") }
            switch pref {
            case "ComputerName": return ok(st, ["Atlas Mac"])
            case "LocalHostName": return ok(st, ["Atlas-Mac"])
            case "HostName": return withErr(st, ["HostName: not set"])
            default: return withErr(st, ["\(pref): not set"])
            }
        case "--dns":
            return ok(st, ["DNS configuration", "", "resolver #1", "  search domain[0] : lan", "  nameserver[0] : 192.168.1.1", "  if_index : 12 (en0)",
                           "  flags    : Request A records", "  reach    : 0x00020002 (Reachable,Directly Reachable Address)"])
        case "--proxy":
            return ok(st, ["<dictionary> {", "  ExcludeSimpleHostnames : 1", "  FTPPassive : 1", "}"])
        case "-r":
            return arg == nil ? waitingFor(st, "-r needs a host to check, such as example.com.") : ok(st, ["Reachable"])
        case "--set", "--renew":
            return skippedChange(st, "scutil \(action) changes this Mac's settings, and needs an administrator.")
        default:
            return notYet(action, st)
        }
    }

    static func dscacheutilCmd(_ st: CommandExplainer.Stage) -> StageResult {
        if st.has("-flushcache") { return skippedChange(st, "Flushing the directory cache changes this Mac's state, and needs an administrator.") }
        if let bad = usedOutside(st, ["-q", "-a"]) { return notYet(bad, st) }
        guard let q = st.value("-q").map({ flagVal(st, $0) }) else {
            return unsupported("dscacheutil needs -q with a category. Try dscacheutil -q host -a name example.com.", st)
        }
        guard q == "host" else { return unsupported("Only -q host is made up in this preview.", st) }
        guard st.value("-a").map({ flagVal(st, $0) }) == "name" else { return unsupported("Only -a name is made up in this preview.", st) }
        guard let host = argVals(st).first else { return waitingFor(st, "-a name needs the name to look up, such as example.com.") }
        if host == "localhost" {
            return ok(st, ["name: localhost", "ipv6_address: ::1", "", "name: localhost", "ip_address: 127.0.0.1"])
        }
        return ok(st, ["name: \(host)", "ipv6_address: 2606:2800:220:1:248:1893:25c8:1946", "", "name: \(host)", "ip_address: \(resolve(host))"])
    }
}
