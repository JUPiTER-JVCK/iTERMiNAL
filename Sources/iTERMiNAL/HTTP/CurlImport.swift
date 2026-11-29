import Foundation

/// A `curl` command read back into a request, for pasting one into the HTTP
/// client — the other half of "Copy as cURL".
///
/// It only reads text. Nothing here sends anything, and what it makes is loaded
/// into the builder for a person to look at and send themselves.
///
/// What curl does that this client does not is not hidden: `notApplied` names
/// each such option, so a command that asked for `-k` (skip certificate checks)
/// or a proxy is not loaded as if it had been honoured.
struct CurlImport: Equatable {
    var spec: HTTPRequestSpec
    /// Options in the command that were understood or skipped but have no effect
    /// here, as they were written (`-k`, `--proxy`).
    var notApplied: [String]

    /// Whether `text` is the start of a curl command, which is all a paste needs
    /// to be offered it: `curl` followed by something, after an optional `$ `.
    static func looksLikeCurl(_ text: String) -> Bool {
        var trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.hasPrefix("$ ") { trimmed = String(trimmed.dropFirst(2)) }
        guard trimmed.hasPrefix("curl") else { return false }
        guard let next = trimmed.dropFirst(4).first else { return false }
        return next.isWhitespace || next == "\\"
    }

    // MARK: Parsing

    /// Options that take the next word, by their long name.
    private static let longWithValue: Set<String> = [
        "request", "header", "data", "data-raw", "data-binary", "data-ascii", "data-urlencode", "json",
        "user", "user-agent", "referer", "cookie", "cookie-jar", "output", "max-time", "connect-timeout",
        "form", "form-string", "proxy", "proxy-user", "upload-file", "url", "write-out", "retry",
        "retry-delay", "retry-max-time", "range", "resolve", "connect-to", "cacert", "capath", "cert",
        "key", "limit-rate", "interface", "dns-servers", "continue-at", "dump-header", "config",
        "request-target", "proto", "oauth2-bearer", "max-redirs", "noproxy", "pinnedpubkey", "time-cond",
        "trace", "trace-ascii", "expect100-timeout", "keepalive-time", "local-port", "aws-sigv4",
    ]

    /// The same, by their short letter, and the long name each stands for.
    private static let shortWithValue: [Character: String] = [
        "X": "request", "H": "header", "d": "data", "u": "user", "A": "user-agent", "e": "referer",
        "b": "cookie", "o": "output", "m": "max-time", "F": "form", "x": "proxy", "T": "upload-file",
        "c": "cookie-jar", "w": "write-out", "C": "continue-at", "r": "range", "D": "dump-header",
        "K": "config", "E": "cert", "U": "proxy-user", "y": "speed-time", "Y": "speed-limit",
        "z": "time-cond", "Q": "quote", "P": "ftp-port", "t": "telnet-option",
    ]

    /// Short letters that take no value, by the long name they stand for.
    private static let shortFlags: [Character: String] = [
        "I": "head", "G": "get", "k": "insecure", "L": "location", "s": "silent", "S": "show-error",
        "v": "verbose", "i": "include", "f": "fail", "g": "globoff", "N": "no-buffer", "O": "remote-name",
        "#": "progress-bar", "4": "ipv4", "6": "ipv6", "0": "http1.0", "1": "tlsv1", "2": "sslv2",
        "3": "sslv3", "a": "append", "B": "use-ascii", "j": "junk-session-cookies", "J": "remote-header-name",
        "l": "list-only", "n": "netrc", "p": "proxytunnel", "q": "disable", "R": "remote-time",
        "V": "version", "Z": "parallel", "M": "manual", "h": "help",
    ]

    /// Options that change nothing about the request, or only how curl reports
    /// on it: not worth telling a person about.
    private static let harmless: Set<String> = [
        "silent", "show-error", "verbose", "include", "compressed", "location", "fail", "globoff",
        "no-buffer", "progress-bar", "http1.1", "http2", "http1.0", "http2-prior-knowledge", "ipv4", "ipv6",
        "tlsv1.2", "tlsv1.3", "tcp-nodelay", "no-keepalive", "location-trusted", "post301", "post302",
        "post303", "parallel", "fail-with-body", "no-progress-meter", "styled-output", "create-dirs",
    ]

    static func parse(_ text: String) -> CurlImport? {
        guard looksLikeCurl(text), var words = words(in: text) else { return nil }
        if words.first == "$" { words.removeFirst() }
        guard words.first == "curl" else { return nil }
        words.removeFirst()

        var method: String?
        var url: String?
        var positional: [String] = []
        var headers: [HTTPHeaderField] = []
        var data: [String] = []
        var jsonOnly = true
        var sawBody = false
        var sawForm = false
        var head = false
        var getMode = false
        var user: String?
        var bearer: String?
        var cookies: [String] = []
        var notApplied: [String] = []

        func skip(_ option: String) {
            if !notApplied.contains(option) { notApplied.append(option) }
        }

        func apply(_ name: String, value: String?, written: String) {
            let value = value ?? ""
            switch name {
            case "request":
                method = value.uppercased()
            case "header":
                if let colon = value.firstIndex(of: ":") {
                    let headerName = value[..<colon].trimmingCharacters(in: .whitespacesAndNewlines)
                    let headerValue = value[value.index(after: colon)...].trimmingCharacters(in: .whitespacesAndNewlines)
                    // A line break inside a header would start another one.
                    if headerName.contains(where: \.isNewline) || headerValue.contains(where: \.isNewline) {
                        skip("\(written) (a line break in a header)")
                    } else if !headerName.isEmpty {
                        headers.append(HTTPHeaderField(name: headerName, value: headerValue))
                    }
                } else if value.hasSuffix(";") {
                    // `-H 'X-Empty;'` is how curl sends a header with nothing in it.
                    headers.append(HTTPHeaderField(name: String(value.dropLast()), value: ""))
                } else {
                    skip(written)
                }
            case "data", "data-ascii", "data-binary", "data-raw":
                sawBody = true
                jsonOnly = false
                if name != "data-raw", value.hasPrefix("@") {
                    skip("\(written) \(value) (reads a file)")
                } else {
                    data.append(value)
                }
            case "data-urlencode":
                sawBody = true
                jsonOnly = false
                if let part = urlEncodedPart(value) { data.append(part) } else { skip("\(written) \(value) (reads a file)") }
            case "json":
                sawBody = true
                if value.hasPrefix("@") { skip("\(written) \(value) (reads a file)") } else { data.append(value) }
                if headers.first(where: { $0.name.lowercased() == "accept" }) == nil {
                    headers.append(HTTPHeaderField(name: "Accept", value: "application/json"))
                }
                if headers.first(where: { $0.name.lowercased() == "content-type" }) == nil {
                    headers.append(HTTPHeaderField(name: "Content-Type", value: "application/json"))
                }
            case "user": user = value
            case "oauth2-bearer": bearer = value
            case "user-agent": headers.append(HTTPHeaderField(name: "User-Agent", value: value))
            case "referer": headers.append(HTTPHeaderField(name: "Referer", value: value))
            case "cookie":
                if value.contains("=") { cookies.append(value) } else { skip("\(written) \(value) (reads a file)") }
            case "url": url = value
            case "head": head = true
            case "get": getMode = true
            case "form", "form-string":
                sawForm = true
                skip("\(written) (multipart forms aren't supported)")
            case "insecure": skip("\(written) (certificates are always checked)")
            case "proxy", "proxy-user": skip("\(written) (no proxy is used)")
            case "output", "remote-name", "dump-header", "upload-file":
                skip("\(written) (nothing is written to or read from a file)")
            default:
                if !harmless.contains(name) { skip(written) }
            }
        }

        var index = 0
        while index < words.count {
            let word = words[index]
            index += 1
            if word == "--" {
                positional.append(contentsOf: words[index...])
                break
            }
            if word.hasPrefix("--"), word.count > 2 {
                let body = String(word.dropFirst(2))
                // `--header=value` is not curl's own form, but is common enough
                // in what people write, and costs nothing to take.
                var name = body
                var value: String?
                if let equals = body.firstIndex(of: "="), longWithValue.contains(String(body[..<equals])) {
                    name = String(body[..<equals])
                    value = String(body[body.index(after: equals)...])
                }
                if longWithValue.contains(name), value == nil {
                    guard index < words.count else { return nil }
                    value = words[index]
                    index += 1
                }
                apply(name, value: value, written: "--" + name)
            } else if word.hasPrefix("-"), word.count > 1 {
                // Short letters, possibly several together: `-sSL`, `-XPOST`.
                let letters = Array(word.dropFirst())
                var position = 0
                while position < letters.count {
                    let letter = letters[position]
                    position += 1
                    if let long = shortWithValue[letter] {
                        var value: String
                        if position < letters.count {
                            value = String(letters[position...])
                        } else {
                            guard index < words.count else { return nil }
                            value = words[index]
                            index += 1
                        }
                        apply(long, value: value, written: "-\(letter)")
                        position = letters.count
                    } else if let long = shortFlags[letter] {
                        apply(long, value: nil, written: "-\(letter)")
                    } else {
                        skip("-\(letter)")
                    }
                }
            } else {
                positional.append(word)
            }
        }

        // A word an option this table does not know took for its value would be
        // the first positional; the address is the one that looks like one.
        let found = url ?? positional.first(where: { $0.contains("://") }) ?? positional.first
        guard let address = found, !address.isEmpty else { return nil }
        var finalAddress = address

        // What is sent as the body, or, with -G, what is added to the address.
        var body: String?
        if !data.isEmpty {
            let joined = data.joined(separator: jsonOnly ? "" : "&")
            if getMode {
                finalAddress += (address.contains("?") ? "&" : "?") + joined
            } else {
                body = joined
            }
        }

        let chosen: String
        if let method, !method.isEmpty {
            chosen = method
        } else if head {
            chosen = "HEAD"
        } else if (sawBody || sawForm) && !getMode {
            chosen = "POST"
        } else {
            chosen = "GET"
        }
        guard HTTPMethod.isValid(chosen) else { return nil }

        func has(_ name: String) -> Bool { headers.contains { $0.name.lowercased() == name } }
        if body != nil, !has("content-type") {
            headers.append(HTTPHeaderField(name: "Content-Type", value: "application/x-www-form-urlencoded"))
        }
        if let user, !has("authorization") {
            headers.append(HTTPHeaderField(name: "Authorization", value: "Basic " + Data(user.utf8).base64EncodedString()))
        }
        if let bearer, !has("authorization") {
            headers.append(HTTPHeaderField(name: "Authorization", value: "Bearer " + bearer))
        }
        if !cookies.isEmpty, !has("cookie") {
            headers.append(HTTPHeaderField(name: "Cookie", value: cookies.joined(separator: "; ")))
        }

        return CurlImport(
            spec: HTTPRequestSpec(method: HTTPMethod(chosen), url: finalAddress, headers: headers, body: body),
            notApplied: notApplied
        )
    }

    /// `--data-urlencode`'s forms: `content`, `=content`, `name=content`; one
    /// that reads a file (`@file`, `name@file`) is nil.
    private static func urlEncodedPart(_ value: String) -> String? {
        if let equals = value.firstIndex(of: "=") {
            let name = String(value[..<equals])
            let content = String(value[value.index(after: equals)...])
            return (name.isEmpty ? "" : name + "=") + percentEncoded(content)
        }
        if value.contains("@") { return nil }
        return percentEncoded(value)
    }

    private static let unreserved = CharacterSet(
        charactersIn: "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~"
    )

    private static func percentEncoded(_ text: String) -> String {
        text.addingPercentEncoding(withAllowedCharacters: unreserved) ?? text
    }

    // MARK: Words

    /// The words of a shell command line: split on whitespace, with single and
    /// double quotes, `$'…'` (with its escapes), and a backslash — which, before a
    /// newline, joins the lines, as in a command copied from a browser's network
    /// tab. Nil for a quote left open.
    static func words(in text: String) -> [String]? {
        // Swift reads a CRLF as one character, which no case below would match.
        let chars = Array(text.replacingOccurrences(of: "\r\n", with: "\n"))
        var words: [String] = []
        var current = ""
        var inWord = false
        var index = 0

        while index < chars.count {
            let char = chars[index]
            switch char {
            case " ", "\t", "\n", "\r":
                if inWord { words.append(current); current = ""; inWord = false }
                index += 1
            case "\\":
                index += 1
                guard index < chars.count else { break }
                let next = chars[index]
                if next == "\n" {
                    index += 1
                } else {
                    current.append(next)
                    inWord = true
                    index += 1
                }
            case "'":
                guard let end = chars[(index + 1)...].firstIndex(of: "'") else { return nil }
                current += String(chars[(index + 1)..<end])
                inWord = true
                index = end + 1
            case "\"":
                index += 1
                inWord = true
                var closed = false
                while index < chars.count {
                    let inner = chars[index]
                    if inner == "\"" { closed = true; index += 1; break }
                    if inner == "\\", index + 1 < chars.count {
                        let escaped = chars[index + 1]
                        if "\"\\$`".contains(escaped) { current.append(escaped); index += 2; continue }
                        if escaped == "\n" { index += 2; continue }
                    }
                    current.append(inner)
                    index += 1
                }
                if !closed { return nil }
            case "$" where index + 1 < chars.count && chars[index + 1] == "'":
                index += 2
                inWord = true
                var closed = false
                while index < chars.count {
                    let inner = chars[index]
                    if inner == "'" { closed = true; index += 1; break }
                    if inner == "\\", index + 1 < chars.count {
                        index += 1
                        index = appendEscape(from: chars, at: index, to: &current)
                        continue
                    }
                    current.append(inner)
                    index += 1
                }
                if !closed { return nil }
            default:
                current.append(char)
                inWord = true
                index += 1
            }
        }
        if inWord { words.append(current) }
        return words
    }

    /// One escape inside `$'…'`, starting at the letter after the backslash.
    /// Returns where reading goes on.
    private static func appendEscape(from chars: [Character], at start: Int, to out: inout String) -> Int {
        let letter = chars[start]
        switch letter {
        case "n": out.append("\n")
        case "t": out.append("\t")
        case "r": out.append("\r")
        case "\\": out.append("\\")
        case "'": out.append("'")
        case "\"": out.append("\"")
        case "x", "u", "U":
            let width = letter == "x" ? 2 : (letter == "u" ? 4 : 8)
            var digits = ""
            var position = start + 1
            while position < chars.count, digits.count < width, chars[position].isHexDigit {
                digits.append(chars[position])
                position += 1
            }
            if let code = UInt32(digits, radix: 16), let scalar = Unicode.Scalar(code), !digits.isEmpty {
                out.unicodeScalars.append(scalar)
                return position
            }
            out.append("\\")
            out.append(letter)
        default:
            out.append("\\")
            out.append(letter)
        }
        return start + 1
    }
}
