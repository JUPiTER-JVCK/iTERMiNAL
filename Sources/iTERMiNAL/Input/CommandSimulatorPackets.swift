import Foundation

/// `tcpdump` over a few made-up packets. Its flags are mostly independent ways of printing the
/// same traffic, so working the output out means any combination of them shows.
extension CommandSimulator {
    private struct Packet {
        /// Microseconds after 09:14:00.
        var at: Int
        var peer: String
        var port: Int
        var local: Int
        var outgoing: Bool
        var info: String
        var length = 0
        var payload = ""
        /// The TCP header's fields; unused for UDP.
        var tcp: (flags: UInt8, seq: Int, ack: Int, window: Int) = (0, 0, 0, 0)
        var udp: Bool { port == 53 }
        /// The IP packet's length: its header, the TCP or UDP header, and what is carried.
        var total: Int { 20 + (udp ? 8 : 20) + length }
    }

    private static let packets: [Packet] = [
        Packet(at: 2_118214, peer: "example.com", port: 443, local: 52114, outgoing: true, info: "Flags [S], seq 1842, win 65535, length 0", tcp: (0x02, 1842, 0, 65535)),
        Packet(at: 2_136882, peer: "example.com", port: 443, local: 52114, outgoing: false, info: "Flags [S.], seq 9021, ack 1843, win 65535, length 0", tcp: (0x12, 9021, 1843, 65535)),
        Packet(at: 2_136951, peer: "example.com", port: 443, local: 52114, outgoing: true, info: "Flags [.], ack 1, win 2058, length 0", tcp: (0x10, 1843, 9022, 2058)),
        Packet(at: 2_140332, peer: "example.com", port: 80, local: 52120, outgoing: true, info: "Flags [P.], seq 1:36, ack 1, win 2058, length 35", length: 35, payload: "GET / HTTP/1.1\r\nHost: example.com\r\n", tcp: (0x18, 5107, 7730, 2058)),
        Packet(at: 2_171905, peer: "example.com", port: 80, local: 52120, outgoing: false, info: "Flags [P.], seq 1:18, ack 36, win 501, length 17", length: 17, payload: "HTTP/1.1 200 OK\r\n", tcp: (0x18, 7730, 5142, 501)),
        Packet(at: 3_004127, peer: "router.lan", port: 53, local: 61022, outgoing: true, info: "4120+ A? example.com. (29)", length: 29),
        Packet(at: 3_019554, peer: "router.lan", port: 53, local: 61022, outgoing: false, info: "4120 1/0/0 A 93.184.215.14 (45)", length: 45),
    ]

    private static let addresses = ["example.com": "93.184.215.14", "router.lan": "192.168.1.1"]
    private static let services = [443: "https", 80: "http", 53: "domain"]
    private static let thisMac = "192.168.1.20"

    /// The flags that change what is printed here. The others are listed under the output.
    private static let shownByTcpdump: Set<String> = [
        "-n", "-nn", "-N", "-c", "-t", "-tt", "-ttt", "-tttt", "-ttttt", "-q", "-e", "-v", "-vv", "-vvv", "-A", "-x", "-xx",
        "-X", "-XX", "-#", "-i", "--interface=", "-r", "-w", "--print", "-D", "-L", "--count", "-d", "-dd", "-ddd",
        "--version", "-J", "-K", "--dont-verify-checksums",
    ]

    /// How many times a letter was given, however it was typed: `-tt`, `-ttn`, `-n -t -t`.
    private static func level(_ letter: Character, _ st: CommandExplainer.Stage) -> Int {
        st.uses.reduce(0) { total, use in
            let name = use.entry.names.first { $0.count > 1 && $0.first == "-" && $0.dropFirst().allSatisfy { $0 == letter } }
            return total + (name.map { $0.count - 1 } ?? 0)
        }
    }

    /// `toTerminal` is false in a pipe, where the next command gets the packets and not the heading.
    static func tcpdump(_ st: CommandExplainer.Stage, toTerminal: Bool) -> StageResult {
        func has(_ names: String...) -> Bool { st.hasAny(names) }
        func filled(_ word: String) -> String { CommandExplainer.placeholderName(word) ?? word }
        let skipped = typedFlags(st).filter { flag in
            !st.uses.contains { $0.start == flag.start && $0.entry.names.contains(where: shownByTcpdump.contains) }
        }
        func finish(_ out: [String], note: String? = nil, sink: String? = nil) -> StageResult {
            var r = ok(st, out)
            r.note = note
            r.sink = sink
            leaveOut(skipped, on: &r)
            return r
        }
        let device = filled(st.value("-i", "--interface=") ?? "en0")
        // These print something about tcpdump and capture nothing.
        if has("--version") { return finish(["tcpdump version 4.99.1 -- Apple version 158", "libpcap version 1.10.1"]) }
        if has("-D") { return finish(["1.en0 [Up, Running]", "2.awdl0 [Up, Running]", "3.lo0 [Up, Running, Loopback]"]) }
        if has("-L") {
            let types = device == "lo0" ? ["  NULL (BSD loopback)"] : ["  EN10MB (Ethernet)", "  RAW (Raw IP)"]
            return finish(["Data link types for \(device) (use option -y to set):"] + types)
        }
        if has("-J") { return finish(["Time stamp types for \(device) (use option -j to set):", "  host (Host)"]) }
        let dump = level("d", st)
        if dump > 0 {
            let readable = ["(000) ldh      [12]", "(001) jeq      #0x800           jt 2\tjf 3", "(002) ret      #262144", "(003) ret      #0"]
            let asC = ["{ 0x28, 0, 0, 0x0000000c },", "{ 0x15, 0, 1, 0x00000800 },", "{ 0x6, 0, 0, 0x00040000 },", "{ 0x6, 0, 0, 0x00000000 },"]
            let numbers = ["4", "40 0 0 12", "21 0 1 2048", "6 0 0 262144", "6 0 0 0"]
            return finish(dump == 1 ? readable : dump == 2 ? asC : numbers, note: "An example: the code for the filter ip. Yours depends on your filter. No packets are captured.")
        }

        var notes = ["Made-up packets. Yours will differ."]
        var found = packets
        let words = st.positional.map { filled($0.value).lowercased() }.joined(separator: " ")
        switch PacketFilter.read(words) {
        case .keeps(let keeps): found = packets.filter(keeps)
        case .unknown: notes.append("This filter is not worked out, so every packet is shown.")
        case .broken: return invalid("tcpdump cannot parse this filter: syntax error.", st)
        }
        if let raw = st.value("-c") {
            guard let n = Int(filled(raw)), n > 0 else { return invalid("-c needs a number, such as 5.", st) }
            found = Array(found.prefix(n))
        }
        if has("--count") { return finish([plural(found.count, "packet")], note: notes.joined(separator: " ")) }
        if let file = st.value("-w"), !has("--print") {
            return finish([], note: notes.joined(separator: " "),
                          sink: "(\(plural(found.count, "packet")) \(found.count == 1 ? "is" : "are") saved to \(filled(file)), and none are printed)")
        }

        var out: [String] = []
        if toTerminal {
            if let file = st.value("-r") { out.append("reading from file \(filled(file)), link-type EN10MB (Ethernet)") }
            else if st.value("-i", "--interface=") != nil { out.append("listening on \(device), link-type EN10MB (Ethernet)") }
        }
        let times = level("t", st), verbose = level("v", st)
        var previous: Int?
        for (index, p) in found.enumerated() {
            let numeric = level("n", st) > 0
            func host(_ name: String, _ address: String) -> String {
                numeric ? address : has("-N") ? String(name.prefix { $0 != "." }) : name
            }
            let near = "\(host("Atlas-Mac.local", thisMac)).\(p.local)"
            let far = "\(host(p.peer, addresses[p.peer] ?? p.peer)).\(numeric ? String(p.port) : services[p.port] ?? String(p.port))"
            let ends = "\(p.outgoing ? near : far) > \(p.outgoing ? far : near)"
            var body = !has("-q") ? p.info : p.udp ? "UDP, length \(p.length)" : "tcp \(p.length)"
            // From -v on, the checksum is checked: TCP's after the flags, UDP's only from -vv.
            if verbose > 0 && !has("-q", "-K", "--dont-verify-checksums") {
                if p.udp {
                    if verbose > 1 { body = "[udp sum ok] " + body }
                } else if let cut = body.range(of: "], ") {
                    body.replaceSubrange(cut, with: "], cksum 0x\(String(0x1c40 + index, radix: 16)) (correct), ")
                }
            }
            var line = "IP \(ends): \(body)"
            if verbose > 0 {
                line = "IP (tos 0x0, ttl \(p.outgoing ? 64 : 57), id \(4120 + index), offset 0, flags [DF], proto \(p.udp ? "UDP (17)" : "TCP (6)"), length \(p.total))\n    \(ends): \(body)"
            }
            if has("-e") {
                let mac = "a4:83:e7:2b:10:4c", router = "3c:37:86:1a:9f:01"
                line = "\(p.outgoing ? mac : router) > \(p.outgoing ? router : mac), ethertype IPv4 (0x0800), length \(p.total + 14): " + line
            }
            let second = p.at / 1_000_000, micro = String(format: "%06d", p.at % 1_000_000)
            let clock = String(format: "09:14:%02d.", second) + micro
            let stamp: String
            switch times {
            case 0: stamp = clock + " "
            case 1: stamp = ""
            case 2: stamp = "\(1_796_894_040 + second).\(micro) "
            case 3: stamp = String(format: " 00:00:00.%06d ", p.at - (previous ?? p.at))
            case 4: stamp = "2026-12-10 \(clock) "
            default: stamp = String(format: " 00:00:%02d.%06d ", (p.at - found[0].at) / 1_000_000, (p.at - found[0].at) % 1_000_000)
            }
            previous = p.at
            let number = has("-#") ? pad(String(index + 1), 5) + "  " : ""
            out += (number + stamp + line).components(separatedBy: "\n")
            if has("-A") || level("x", st) > 0 || level("X", st) > 0 { out += contents(p, st) }
        }
        if found.isEmpty { return finish(out, note: "No packet here matches that filter.", sink: "(no packets)") }
        return finish(out, note: notes.joined(separator: " "))
    }

    // MARK: Filters

    /// A filter such as `tcp and not port 80`: which packets it keeps.
    private struct PacketFilter {
        enum Reading { case keeps((Packet) -> Bool), unknown, broken }
        private enum Problem: Error { case unknown, broken }
        private typealias Test = (Packet) -> Bool

        private var words: [String]
        private var at = 0
        /// What the last test looked at, which a bare value after `or` repeats: `port 80 or 443`.
        private var last: (proto: String, side: String, kind: String)?

        static func read(_ text: String) -> Reading {
            let spaced = text.replacingOccurrences(of: "(", with: " ( ").replacingOccurrences(of: ")", with: " ) ")
            let words = spaced.split(separator: " ").map(String.init)
            if words.isEmpty { return .keeps { _ in true } }
            // Longer than any filter worth working out, and deep nesting would run out of stack.
            if words.count > 60 { return .unknown }
            var filter = PacketFilter(words: words)
            do {
                let test = try filter.expression()
                if filter.at < words.count { return filter.word == ")" ? .broken : .unknown }
                return .keeps(test)
            } catch Problem.broken {
                return .broken
            } catch {
                return .unknown
            }
        }

        private var word: String { at < words.count ? words[at] : "" }

        /// `and` and `or` bind equally, left to right.
        private mutating func expression() throws -> Test {
            var test = try factor()
            while ["and", "&&", "or", "||"].contains(word) {
                let both = word == "and" || word == "&&"
                at += 1
                let first = test, second = try factor()
                test = both ? { first($0) && second($0) } : { first($0) || second($0) }
            }
            return test
        }

        private mutating func factor() throws -> Test {
            switch word {
            case "not", "!":
                at += 1
                let inner = try factor()
                return { !inner($0) }
            case "(":
                at += 1
                let inner = try expression()
                guard word == ")" else { throw Problem.broken }
                at += 1
                return inner
            case "", ")", "and", "&&", "or", "||":
                throw Problem.broken
            default:
                return try primitive()
            }
        }

        private mutating func primitive() throws -> Test {
            var proto = "", side = "", kind = ""
            if word == "tcp" || word == "udp" {
                proto = word
                at += 1
                if !["src", "dst", "port", "host"].contains(word) {
                    let udp = proto == "udp"
                    return { $0.udp == udp }
                }
            }
            if word == "src" || word == "dst" {
                side = word
                at += 1
                let other = side == "src" ? "dst" : "src"
                if (word == "and" || word == "or"), at + 1 < words.count, words[at + 1] == other {
                    side = word == "and" ? "both" : "either"
                    at += 2
                }
            }
            if word == "port" || word == "host" {
                kind = word
                at += 1
            }
            if kind.isEmpty {
                if !side.isEmpty {
                    if word == "net" { throw Problem.unknown }
                    kind = "host"
                } else if proto.isEmpty, let last, Int(word) != nil || word.contains(".") {
                    (proto, side, kind) = last
                } else {
                    throw Problem.unknown
                }
            }
            let value = word
            guard !["", "(", ")", "and", "&&", "or", "||"].contains(value) else { throw Problem.broken }
            at += 1
            last = (proto, side, kind)
            let matches: (_ port: Int, _ names: [String]) -> Bool
            if kind == "port" {
                guard let number = Int(value) ?? CommandSimulator.services.first(where: { $0.value == value })?.key else { throw Problem.unknown }
                matches = { port, _ in port == number }
            } else {
                matches = { _, names in names.contains { $0.contains(value) } }
            }
            let wanted = proto, direction = side
            return { p in
                if !wanted.isEmpty && p.udp != (wanted == "udp") { return false }
                // Which end of the packet is this Mac depends on the way it is going.
                let near = matches(p.local, [CommandSimulator.thisMac, "atlas-mac.local"])
                let far = matches(p.port, [CommandSimulator.addresses[p.peer] ?? "", p.peer])
                let source = p.outgoing ? near : far, destination = p.outgoing ? far : near
                switch direction {
                case "src": return source
                case "dst": return destination
                case "both": return source && destination
                default: return source || destination
                }
            }
        }

        init(words: [String]) { self.words = words }
    }

    // MARK: Bytes

    /// What `-A`, `-x` and `-X` print under a packet.
    private static func contents(_ p: Packet, _ st: CommandExplainer.Stage) -> [String] {
        func two(_ n: Int) -> [UInt8] { [UInt8(n >> 8 & 0xff), UInt8(n & 0xff)] }
        func four(_ n: Int) -> [UInt8] { two(n >> 16) + two(n) }
        let mac: [UInt8] = [0xa4, 0x83, 0xe7, 0x2b, 0x10, 0x4c], router: [UInt8] = [0x3c, 0x37, 0x86, 0x1a, 0x9f, 0x01]
        let near: [UInt8] = [192, 168, 1, 20]
        let far: [UInt8] = (addresses[p.peer] ?? "").split(separator: ".").compactMap { UInt8($0) }
        let ports = p.outgoing ? two(p.local) + two(p.port) : two(p.port) + two(p.local)
        var transport = ports
        if p.udp {
            transport += two(8 + p.length) + [0x5c, 0x1a]
        } else {
            transport += four(p.tcp.seq) + four(p.tcp.ack)
            transport += [0x50, p.tcp.flags] + two(p.tcp.window) + [0x8f, 0x3d, 0, 0]
        }
        var data = Array(p.payload.utf8)
        if p.udp {
            // A DNS question for example.com, and in the reply its answer.
            let question: [UInt8] = [7] + Array("example".utf8) + [3] + Array("com".utf8) + [0, 0, 1, 0, 1]
            let header: [UInt8] = p.outgoing ? [0x10, 0x18, 0x01, 0x00, 0, 1, 0, 0, 0, 0, 0, 0] : [0x10, 0x18, 0x81, 0x80, 0, 1, 0, 1, 0, 0, 0, 0]
            data = header + question
            if !p.outgoing { data += [0xc0, 0x0c, 0, 1, 0, 1, 0, 0, 0x0e, 0x10, 0, 4, 93, 184, 215, 14] }
        }
        var bytes: [UInt8] = [0x45, 0x00] + two(p.total) + [0x1c, 0x46, 0x40, 0x00, p.outgoing ? 64 : 57, p.udp ? 17 : 6, 0xb1, 0xe6]
        bytes += p.outgoing ? near + far : far + near
        bytes += transport + data
        // -xx and -XX also show the Ethernet header in front.
        if level("x", st) > 1 || level("X", st) > 1 { bytes = (p.outgoing ? router + mac : mac + router) + [0x08, 0x00] + bytes }
        let hexed = level("x", st) > 0 || level("X", st) > 0
        let lettered = level("X", st) > 0
        func printable(_ b: UInt8) -> String { (32...126).contains(b) ? String(UnicodeScalar(b)) : "." }
        if st.has("-A") && !hexed {
            // The headers come out as noise; the text a program sent is readable after them.
            let headers = bytes.dropLast(p.payload.utf8.count).map(printable).joined()
            return [headers] + p.payload.components(separatedBy: "\r\n").filter { !$0.isEmpty }
        }
        return stride(from: 0, to: bytes.count, by: 16).map { at in
            let row = bytes[at..<min(at + 16, bytes.count)]
            let pairs = stride(from: row.startIndex, to: row.endIndex, by: 2).map { i in
                row[i..<min(i + 2, row.endIndex)].map { String(format: "%02x", $0) }.joined()
            }.joined(separator: " ")
            let hex = "\t0x" + String(format: "%04x", at) + ":  " + pairs
            guard lettered else { return hex }
            return hex + String(repeating: " ", count: max(2, 41 - pairs.count)) + row.map(printable).joined()
        }
    }
}
