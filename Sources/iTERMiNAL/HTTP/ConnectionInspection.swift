import Foundation

// What the HTTP client's Connection tab and Lookup read out of a response and
// out of DNS: notes on a response's security headers, and DNS records decoded
// from their wire form. Foundation only, so it is checked off a Mac.
// See docs/design/tls-dns-inspector.md.

/// Notes on what a response's headers say about HSTS, CSP, framing, cookies and
/// the rest. Advice that names what it saw, never a score: the absence of a note
/// does not mean a site is safe.
enum SecurityHeaders {
    struct Note: Equatable {
        enum Level: Equatable { case info, warning }
        let header: String
        let text: String
        let level: Level
    }

    /// A cookie a response sets: its name and flags. Never its value — cookies
    /// are masked whole everywhere else in this app (`HTTPRedaction`).
    struct Cookie: Equatable {
        let name: String
        var secure = false
        var httpOnly = false
        var sameSite: String?
        var domain: String?
        var path: String?
        /// `Max-Age` or `Expires`, as written; nil for a session cookie.
        var lifetime: String?
    }

    private static func values(_ name: String, in headers: [HTTPHeaderField]) -> [String] {
        headers.filter { $0.name.caseInsensitiveCompare(name) == .orderedSame }.map(\.value)
    }

    static func notes(for headers: [HTTPHeaderField], isHTTPS: Bool) -> [Note] {
        var out: [Note] = []
        func add(_ header: String, _ text: String, _ level: Note.Level = .info) {
            out.append(Note(header: header, text: text, level: level))
        }

        // HSTS.
        if let hsts = values("Strict-Transport-Security", in: headers).first {
            if !isHTTPS {
                add("Strict-Transport-Security", "Sent over plain HTTP, where browsers ignore it.")
            } else {
                let directives = directivesOf(hsts)
                if let maxAge = directives["max-age"].flatMap({ Int($0) }) {
                    if maxAge == 0 {
                        add("Strict-Transport-Security", "max-age=0: tells browsers to forget HSTS for this host.", .warning)
                    } else {
                        var text = "Browsers use HTTPS only, for \(maxAge / 86_400) days"
                        if directives.keys.contains("includesubdomains") { text += ", subdomains included" }
                        if directives.keys.contains("preload") { text += "; asks to be preloaded" }
                        add("Strict-Transport-Security", text + ".")
                    }
                } else {
                    add("Strict-Transport-Security", "Has no max-age, so browsers ignore it.", .warning)
                }
            }
        } else if isHTTPS {
            add("Strict-Transport-Security", "Not sent: a browser may still try plain HTTP first.", .warning)
        }

        // CSP.
        let csp = values("Content-Security-Policy", in: headers)
        if csp.isEmpty {
            add("Content-Security-Policy", "Not sent.")
        } else {
            let policy = cspDirectives(csp.joined(separator: ";"))
            let scripts = policy["script-src"] ?? policy["default-src"]
            if let scripts {
                if scripts.contains("'unsafe-inline'") {
                    add("Content-Security-Policy", "Scripts allow 'unsafe-inline': inline scripts run, which is what CSP is usually there to stop.", .warning)
                }
                if scripts.contains("'unsafe-eval'") {
                    add("Content-Security-Policy", "Scripts allow 'unsafe-eval'.", .warning)
                }
            } else {
                add("Content-Security-Policy", "Has no script-src or default-src, so scripts are not limited.", .warning)
            }
            // With no warning above, say plainly that there is one.
            let warned = scripts.map { $0.contains("'unsafe-inline'") || $0.contains("'unsafe-eval'") } ?? true
            if !warned {
                add("Content-Security-Policy", "Sent, with \(policy.count) directive\(policy.count == 1 ? "" : "s").")
            }
        }
        if !values("Content-Security-Policy-Report-Only", in: headers).isEmpty {
            add("Content-Security-Policy-Report-Only", "Report-only: violations are reported, not blocked.")
        }

        // Framing.
        let frameAncestors = csp.isEmpty ? nil : cspDirectives(csp.joined(separator: ";"))["frame-ancestors"]
        let xfo = values("X-Frame-Options", in: headers).first
        switch (frameAncestors, xfo) {
        case (nil, nil):
            add("X-Frame-Options", "Neither it nor CSP frame-ancestors is sent, so any site can show this page in a frame.")
        case (.some, .some):
            add("X-Frame-Options", "CSP frame-ancestors is sent too, and browsers that read it use it instead.")
        case (nil, .some(let value)):
            add("X-Frame-Options", "\(value.trimmingCharacters(in: .whitespaces)).")
        case (.some, nil):
            break
        }

        // The rest.
        if let nosniff = values("X-Content-Type-Options", in: headers).first {
            if nosniff.trimmingCharacters(in: .whitespaces).lowercased() != "nosniff" {
                add("X-Content-Type-Options", "\"\(nosniff)\" is not nosniff, the one value it has.", .warning)
            }
        } else {
            add("X-Content-Type-Options", "Not sent: a browser may guess a type other than the one declared.")
        }
        if let referrer = values("Referrer-Policy", in: headers).first {
            add("Referrer-Policy", referrer.trimmingCharacters(in: .whitespaces) + ".")
        }
        if !values("Permissions-Policy", in: headers).isEmpty {
            add("Permissions-Policy", "Sent.")
        }
        for name in ["Cross-Origin-Opener-Policy", "Cross-Origin-Embedder-Policy", "Cross-Origin-Resource-Policy"] {
            if let value = values(name, in: headers).first { add(name, value.trimmingCharacters(in: .whitespaces) + ".") }
        }

        // Cookies.
        for cookie in cookies(from: headers) {
            var flags: [String] = []
            if cookie.secure { flags.append("Secure") }
            if cookie.httpOnly { flags.append("HttpOnly") }
            if let sameSite = cookie.sameSite { flags.append("SameSite=\(sameSite)") }
            let summary = "\(cookie.name): " + (flags.isEmpty ? "no flags" : flags.joined(separator: ", "))
                + (cookie.lifetime == nil ? ", for the session" : "")
            if isHTTPS && !cookie.secure {
                add("Set-Cookie", summary + ". Not Secure, so it can go out over plain HTTP too.", .warning)
            } else if cookie.sameSite?.lowercased() == "none" && !cookie.secure {
                add("Set-Cookie", summary + ". SameSite=None without Secure is refused by browsers.", .warning)
            } else {
                add("Set-Cookie", summary + ".")
            }
        }
        return out
    }

    /// Each `Set-Cookie`, read for its name and attributes; its value is dropped
    /// on the spot.
    static func cookies(from headers: [HTTPHeaderField]) -> [Cookie] {
        values("Set-Cookie", in: headers).compactMap { line in
            let parts = line.split(separator: ";").map { $0.trimmingCharacters(in: .whitespaces) }
            guard let first = parts.first, let equals = first.firstIndex(of: "=") else { return nil }
            var cookie = Cookie(name: String(first[..<equals]).trimmingCharacters(in: .whitespaces))
            for attribute in parts.dropFirst() {
                let pieces = attribute.split(separator: "=", maxSplits: 1).map { String($0).trimmingCharacters(in: .whitespaces) }
                let key = pieces[0].lowercased()
                let value = pieces.count > 1 ? pieces[1] : nil
                switch key {
                case "secure": cookie.secure = true
                case "httponly": cookie.httpOnly = true
                case "samesite": cookie.sameSite = value
                case "domain": cookie.domain = value
                case "path": cookie.path = value
                case "max-age": cookie.lifetime = value.map { "Max-Age=\($0)" }
                case "expires": if cookie.lifetime == nil { cookie.lifetime = value.map { "Expires=\($0)" } }
                default: break
                }
            }
            return cookie.name.isEmpty ? nil : cookie
        }
    }

    /// `max-age=31536000; includeSubDomains` → lower-cased keys and their values.
    private static func directivesOf(_ value: String) -> [String: String] {
        var out: [String: String] = [:]
        for part in value.split(separator: ";") {
            let pieces = part.split(separator: "=", maxSplits: 1).map { $0.trimmingCharacters(in: .whitespaces) }
            guard let key = pieces.first?.lowercased(), !key.isEmpty else { continue }
            out[key] = pieces.count > 1 ? pieces[1].trimmingCharacters(in: CharacterSet(charactersIn: "\"")) : ""
        }
        return out
    }

    /// A CSP's directives: name → its sources, as written.
    static func cspDirectives(_ policy: String) -> [String: [String]] {
        var out: [String: [String]] = [:]
        for part in policy.split(separator: ";") {
            let words = part.split(whereSeparator: \.isWhitespace).map(String.init)
            guard let name = words.first?.lowercased(), out[name] == nil else { continue }
            out[name] = Array(words.dropFirst())
        }
        return out
    }
}

/// A DNS record's data, decoded from the wire form the system's resolver hands
/// back for one record (`DNSServiceQueryRecord`'s rdata).
enum DNSRecord: Equatable {
    case a(String)
    case aaaa(String)
    /// CNAME and NS: one name.
    case name(String)
    case mx(preference: Int, host: String)
    case txt([String])
    case soa(primary: String, mailbox: String, serial: UInt32, refresh: UInt32, retry: UInt32, expire: UInt32, minimum: UInt32)
    case srv(priority: Int, weight: Int, port: Int, target: String)
    case caa(critical: Bool, tag: String, value: String)
    /// HTTPS and SVCB: priority 0 is an alias to `target`; otherwise the
    /// service's parameters, as `alpn=h2,h3 port=443`.
    case service(priority: Int, target: String, parameters: [String])
    case other(type: UInt16, bytes: Int)

    enum RecordType: UInt16, CaseIterable {
        case a = 1, ns = 2, cname = 5, soa = 6, mx = 15, txt = 16, aaaa = 28, srv = 33, svcb = 64, https = 65, caa = 257

        var name: String {
            switch self {
            case .a: return "A"
            case .ns: return "NS"
            case .cname: return "CNAME"
            case .soa: return "SOA"
            case .mx: return "MX"
            case .txt: return "TXT"
            case .aaaa: return "AAAA"
            case .srv: return "SRV"
            case .svcb: return "SVCB"
            case .https: return "HTTPS"
            case .caa: return "CAA"
            }
        }
    }

    /// The record as one line of text.
    var text: String {
        switch self {
        case .a(let address), .aaaa(let address): return address
        case .name(let name): return name
        case .mx(let preference, let host): return "\(preference) \(host)"
        case .txt(let strings): return strings.map { "\"\($0)\"" }.joined(separator: " ")
        case .soa(let primary, let mailbox, let serial, let refresh, let retry, let expire, let minimum):
            return "\(primary) \(mailbox) \(serial) \(refresh) \(retry) \(expire) \(minimum)"
        case .srv(let priority, let weight, let port, let target): return "\(priority) \(weight) \(port) \(target)"
        case .caa(let critical, let tag, let value): return "\(critical ? 128 : 0) \(tag) \"\(value)\""
        case .service(let priority, let target, let parameters):
            return ([String(priority), target] + parameters).joined(separator: " ")
        case .other(let type, let bytes): return "type \(type), \(bytes) bytes"
        }
    }

    /// Nil for data that is not what the type says it is.
    static func parse(type: UInt16, rdata bytes: [UInt8]) -> DNSRecord? {
        var reader = Reader(bytes)
        switch RecordType(rawValue: type) {
        case .a:
            guard bytes.count == 4 else { return nil }
            return .a(bytes.map(String.init).joined(separator: "."))
        case .aaaa:
            guard bytes.count == 16, let text = X509Certificate.ipText(bytes) else { return nil }
            return .aaaa(text)
        case .ns, .cname:
            guard let name = reader.name(), reader.atEnd else { return nil }
            return .name(name)
        case .mx:
            guard let preference = reader.u16(), let host = reader.name(), reader.atEnd else { return nil }
            return .mx(preference: Int(preference), host: host)
        case .txt:
            var strings: [String] = []
            while !reader.atEnd {
                guard let string = reader.characterString() else { return nil }
                strings.append(string)
            }
            return strings.isEmpty ? nil : .txt(strings)
        case .soa:
            guard let primary = reader.name(), let mailbox = reader.name(),
                  let serial = reader.u32(), let refresh = reader.u32(), let retry = reader.u32(),
                  let expire = reader.u32(), let minimum = reader.u32(), reader.atEnd else { return nil }
            return .soa(primary: primary, mailbox: mailbox, serial: serial, refresh: refresh, retry: retry, expire: expire, minimum: minimum)
        case .srv:
            guard let priority = reader.u16(), let weight = reader.u16(), let port = reader.u16(),
                  let target = reader.name(), reader.atEnd else { return nil }
            return .srv(priority: Int(priority), weight: Int(weight), port: Int(port), target: target)
        case .caa:
            guard let flags = reader.u8(), let tagLength = reader.u8(), tagLength > 0,
                  let tag = reader.bytes(Int(tagLength)) else { return nil }
            let value = reader.rest()
            return .caa(critical: flags & 0x80 != 0, tag: String(decoding: tag, as: UTF8.self), value: String(decoding: value, as: UTF8.self))
        case .svcb, .https:
            guard let priority = reader.u16(), let target = reader.name() else { return nil }
            var parameters: [String] = []
            var lastKey: Int = -1
            while !reader.atEnd {
                guard let key = reader.u16(), let length = reader.u16(), let value = reader.bytes(Int(length)),
                      Int(key) > lastKey else { return nil }
                lastKey = Int(key)
                parameters.append(serviceParameter(key: key, value: value))
            }
            return .service(priority: Int(priority), target: target.isEmpty ? "." : target, parameters: parameters)
        case nil:
            return .other(type: type, bytes: bytes.count)
        }
    }

    private static func serviceParameter(key: UInt16, value: [UInt8]) -> String {
        var reader = Reader(value)
        switch key {
        case 0:
            var keys: [String] = []
            while let k = reader.u16() { keys.append(serviceKeyName(k)) }
            return "mandatory=" + keys.joined(separator: ",")
        case 1:
            var ids: [String] = []
            while let id = reader.characterString() { ids.append(id) }
            return "alpn=" + ids.joined(separator: ",")
        case 2: return "no-default-alpn"
        case 3: return reader.u16().map { "port=\($0)" } ?? "port=?"
        case 4:
            return "ipv4hint=" + stride(from: 0, to: value.count - value.count % 4, by: 4)
                .map { value[$0..<($0 + 4)].map(String.init).joined(separator: ".") }.joined(separator: ",")
        case 5: return "ech=present (\(value.count) bytes)"
        case 6:
            return "ipv6hint=" + stride(from: 0, to: value.count - value.count % 16, by: 16)
                .compactMap { X509Certificate.ipText(Array(value[$0..<($0 + 16)])) }.joined(separator: ",")
        default: return "key\(key) (\(value.count) bytes)"
        }
    }

    private static func serviceKeyName(_ key: UInt16) -> String {
        ["mandatory", "alpn", "no-default-alpn", "port", "ipv4hint", "ech", "ipv6hint"].indices.contains(Int(key))
            ? ["mandatory", "alpn", "no-default-alpn", "port", "ipv4hint", "ech", "ipv6hint"][Int(key)]
            : "key\(key)"
    }

    /// Reads a record's data front to back. Every read is bounded by what is left.
    struct Reader {
        private let bytes: [UInt8]
        private var index = 0

        init(_ bytes: [UInt8]) { self.bytes = bytes }

        var atEnd: Bool { index >= bytes.count }

        mutating func u8() -> UInt8? {
            guard index < bytes.count else { return nil }
            defer { index += 1 }
            return bytes[index]
        }

        mutating func u16() -> UInt16? {
            guard index + 2 <= bytes.count else { return nil }
            defer { index += 2 }
            return UInt16(bytes[index]) << 8 | UInt16(bytes[index + 1])
        }

        mutating func u32() -> UInt32? {
            guard let high = u16(), let low = u16() else { return nil }
            return UInt32(high) << 16 | UInt32(low)
        }

        mutating func bytes(_ count: Int) -> [UInt8]? {
            guard count >= 0, index + count <= bytes.count else { return nil }
            defer { index += count }
            return Array(bytes[index..<(index + count)])
        }

        mutating func rest() -> [UInt8] {
            defer { index = bytes.count }
            return Array(bytes[min(index, bytes.count)...])
        }

        /// A length byte and that many bytes, as text.
        mutating func characterString() -> String? {
            guard let length = u8(), let text = bytes(Int(length)) else { return nil }
            return String(decoding: text, as: UTF8.self)
        }

        /// A domain name, label by label, ending at the root's empty label: at
        /// most 255 bytes, each label at most 63. A compression pointer is refused:
        /// one record's data on its own has no message for it to point into.
        mutating func name() -> String? {
            var labels: [String] = []
            var total = 0
            while true {
                guard let length = u8() else { return nil }
                if length == 0 { break }
                guard length & 0xC0 == 0, length <= 63, let label = bytes(Int(length)) else { return nil }
                total += Int(length) + 1
                guard total <= 255 else { return nil }
                labels.append(String(decoding: label, as: UTF8.self))
            }
            return labels.isEmpty ? "" : labels.joined(separator: ".") + "."
        }
    }
}

/// What one request's connection was: each hop (redirects included), the
/// certificates the server presented, and the system's verdict on them. Held
/// with the response in memory, never written: it says nothing a person needs
/// after a relaunch.
struct ConnectionDetails: Equatable {
    enum Phase: String, CaseIterable {
        case dns = "DNS"
        case connect = "Connect"
        case tls = "TLS"
        case request = "Request"
        case waiting = "Waiting"
        case download = "Download"
    }

    struct Timing: Equatable {
        struct Interval: Equatable {
            let start: TimeInterval
            let end: TimeInterval
            var duration: TimeInterval { end - start }
        }

        var intervals: [Phase: Interval] = [:]
        var dns: TimeInterval? { intervals[.dns]?.duration }
        var connect: TimeInterval? { intervals[.connect]?.duration }
        var tls: TimeInterval? { intervals[.tls]?.duration }
        var request: TimeInterval? { intervals[.request]?.duration }
        var waiting: TimeInterval? { intervals[.waiting]?.duration }
        var download: TimeInterval? { intervals[.download]?.duration }

        static func from(
            origin: Date, dnsStart: Date?, dnsEnd: Date?, connectStart: Date?, connectEnd: Date?,
            secureStart: Date?, secureEnd: Date?, requestStart: Date?, requestEnd: Date?,
            responseStart: Date?, responseEnd: Date?
        ) -> Timing {
            let phases: [(Phase, Date?, Date?)] = [
                (.dns, dnsStart, dnsEnd), (.connect, connectStart, secureStart ?? connectEnd),
                (.tls, secureStart, secureEnd), (.request, requestStart, requestEnd),
                (.waiting, requestEnd, responseStart), (.download, responseStart, responseEnd)
            ]
            var intervals: [Phase: Interval] = [:]
            for (phase, start, end) in phases {
                guard let start, let end, start >= origin, end >= start else { continue }
                intervals[phase] = Interval(start: start.timeIntervalSince(origin), end: end.timeIntervalSince(origin))
            }
            return Timing(intervals: intervals)
        }
    }

    /// All transaction intervals use this task's start as their common origin.
    var measuredTaskDuration: TimeInterval?
    var waterfallDuration: TimeInterval {
        max(measuredTaskDuration ?? 0, hops.flatMap { $0.timing.intervals.values }.map(\.end).max() ?? 0)
    }

    struct Hop: Equatable {
        var url: String
        var status: Int?
        /// `http/1.1`, `h2`, `h3`.
        var protocolName: String?
        var tlsVersion: String?
        var cipherSuite: String?
        var remoteAddress: String?
        var remotePort: Int?
        var reusedConnection = false
        var proxy = false
        var timing = Timing()
    }

    enum Trust: Equatable {
        case trusted
        /// The system's reason, as it gave it.
        case refused(String)
    }

    var hops: [Hop] = []
    /// The host the certificates were presented for.
    var host: String?
    /// DER, the server's own certificate first.
    var certificates: [[UInt8]] = []
    var trust: Trust?

    /// `TLS 1.3`, from the version's number on the wire.
    static func tlsVersionName(_ value: UInt16) -> String {
        switch value {
        case 0x0300: return "SSL 3.0"
        case 0x0301: return "TLS 1.0"
        case 0x0302: return "TLS 1.1"
        case 0x0303: return "TLS 1.2"
        case 0x0304: return "TLS 1.3"
        case 0xFEFF: return "DTLS 1.0"
        case 0xFEFD: return "DTLS 1.2"
        default: return String(format: "0x%04X", value)
        }
    }

    /// The IANA name of a cipher suite, for the ones in use; the number otherwise.
    static func cipherSuiteName(_ value: UInt16) -> String {
        let names: [UInt16: String] = [
            0x1301: "TLS_AES_128_GCM_SHA256", 0x1302: "TLS_AES_256_GCM_SHA384", 0x1303: "TLS_CHACHA20_POLY1305_SHA256",
            0xC02B: "TLS_ECDHE_ECDSA_WITH_AES_128_GCM_SHA256", 0xC02C: "TLS_ECDHE_ECDSA_WITH_AES_256_GCM_SHA384",
            0xC02F: "TLS_ECDHE_RSA_WITH_AES_128_GCM_SHA256", 0xC030: "TLS_ECDHE_RSA_WITH_AES_256_GCM_SHA384",
            0xCCA8: "TLS_ECDHE_RSA_WITH_CHACHA20_POLY1305_SHA256", 0xCCA9: "TLS_ECDHE_ECDSA_WITH_CHACHA20_POLY1305_SHA256",
            0xC009: "TLS_ECDHE_ECDSA_WITH_AES_128_CBC_SHA", 0xC013: "TLS_ECDHE_RSA_WITH_AES_128_CBC_SHA",
            0x009C: "TLS_RSA_WITH_AES_128_GCM_SHA256", 0x009D: "TLS_RSA_WITH_AES_256_GCM_SHA384",
            0x002F: "TLS_RSA_WITH_AES_128_CBC_SHA", 0x0035: "TLS_RSA_WITH_AES_256_CBC_SHA",
        ]
        return names[value] ?? String(format: "0x%04X", value)
    }

    /// The certificates, read; one that does not read is left out.
    var chain: [X509Certificate] {
        certificates.compactMap { try? X509Certificate.parse($0).get() }
    }

    /// "TLS 1.3 · 61 days", for the status line, when there is something to say.
    func summary(now: Date = Date()) -> String? {
        guard let last = hops.last else { return nil }
        var parts: [String] = []
        if let version = last.tlsVersion { parts.append(version) }
        if let leaf = chain.first {
            let days = leaf.daysRemaining(now: now)
            parts.append(days < 0 ? "expired" : "\(days) day\(days == 1 ? "" : "s")")
        }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }
}
