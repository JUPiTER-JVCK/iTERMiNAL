import Foundation

/// A request as code that sends it, for "Copy as Code": the same request
/// "Copy as cURL" gives, in a language's own HTTP library.
///
/// Every value is written as a string literal of the language, escaped by its
/// rules, so a quote, a backslash, a line break, `$`, `${`, `\(` or a
/// non-ASCII character in a header or the body is sent as typed and cannot end
/// the literal or run anything. The address goes through the same resolution
/// sending does: `example.com` is `https://example.com`.
///
/// Each snippet prints the status and the body. Nothing here runs it.
///
/// Foundation only, so every language's escaping is checked off a Mac — and
/// each snippet was run against a local server when this was written.
enum HTTPCodeExport {
    enum Language: String, CaseIterable, Identifiable {
        case python, javaScript, go, swift

        var id: String { rawValue }

        var title: String {
            switch self {
            case .python: return "Python (requests)"
            case .javaScript: return "JavaScript (fetch)"
            case .go: return "Go (net/http)"
            case .swift: return "Swift (URLSession)"
            }
        }
    }

    static func code(for spec: HTTPRequestSpec, in language: Language) -> String {
        let url = HTTPMessage.normalizedURL(from: spec.url)?.absoluteString ?? spec.url
        let headers = spec.headers.filter { !$0.name.isEmpty }
        let body = spec.body.flatMap { $0.isEmpty ? nil : $0 }
        let method = spec.method.rawValue
        switch language {
        case .python: return python(method: method, url: url, headers: headers, body: body)
        case .javaScript: return javaScript(method: method, url: url, headers: headers, body: body)
        case .go: return go(method: method, url: url, headers: headers, body: body)
        case .swift: return swift(method: method, url: url, headers: headers, body: body)
        }
    }

    // MARK: Python

    private static func python(method: String, url: String, headers: [HTTPHeaderField], body: String?) -> String {
        var lines = ["import requests", "", "response = requests.request(", "    \(pythonString(method)),", "    \(pythonString(url)),"]
        // A dict holds a name once: a header sent twice goes as one, its
        // values joined with ", " as HTTP allows.
        let merged = mergedHeaders(headers)
        if !merged.isEmpty {
            lines.append("    headers={")
            for (name, value) in merged { lines.append("        \(pythonString(name)): \(pythonString(value)),") }
            lines.append("    },")
        }
        if let body {
            // Bytes, not a str: requests sends a str body as Latin-1.
            lines.append("    data=\(pythonString(body)).encode(\"utf-8\"),")
        }
        lines += [")", "print(response.status_code)", "print(response.text)"]
        return lines.joined(separator: "\n") + "\n"
    }

    static func pythonString(_ text: String) -> String {
        var out = "\""
        for scalar in text.unicodeScalars {
            switch scalar {
            case "\\": out += "\\\\"
            case "\"": out += "\\\""
            case "\n": out += "\\n"
            case "\r": out += "\\r"
            case "\t": out += "\\t"
            default:
                if scalar.value < 0x20 || scalar.value == 0x7F || (0x80...0x9F).contains(scalar.value) {
                    out += String(format: "\\x%02x", scalar.value)
                } else if scalar.value == 0x2028 || scalar.value == 0x2029 {
                    out += String(format: "\\u%04x", scalar.value)
                } else {
                    out.unicodeScalars.append(scalar)
                }
            }
        }
        return out + "\""
    }

    // MARK: JavaScript

    private static func javaScript(method: String, url: String, headers: [HTTPHeaderField], body: String?) -> String {
        var lines: [String] = []
        if body != nil, method == "GET" || method == "HEAD" {
            lines.append("// fetch refuses a body on a \(method) request; this throws as written.")
        }
        lines += ["const response = await fetch(\(jsString(url)), {", "  method: \(jsString(method)),"]
        if !headers.isEmpty {
            // Pairs, not an object, so a header sent twice is sent twice.
            lines.append("  headers: [")
            for header in headers { lines.append("    [\(jsString(header.name)), \(jsString(header.value))],") }
            lines.append("  ],")
        }
        if let body { lines.append("  body: \(jsString(body)),") }
        lines += ["});", "console.log(response.status);", "console.log(await response.text());"]
        return lines.joined(separator: "\n") + "\n"
    }

    static func jsString(_ text: String) -> String {
        var out = "\""
        for scalar in text.unicodeScalars {
            switch scalar {
            case "\\": out += "\\\\"
            case "\"": out += "\\\""
            case "\n": out += "\\n"
            case "\r": out += "\\r"
            case "\t": out += "\\t"
            default:
                if scalar.value < 0x20 || scalar.value == 0x7F || scalar.value == 0x2028 || scalar.value == 0x2029 {
                    out += String(format: "\\u%04x", scalar.value)
                } else {
                    out.unicodeScalars.append(scalar)
                }
            }
        }
        return out + "\""
    }

    // MARK: Go

    private static func go(method: String, url: String, headers: [HTTPHeaderField], body: String?) -> String {
        var imports = ["\"fmt\"", "\"io\"", "\"net/http\""]
        if body != nil { imports.append("\"strings\"") }
        var lines = ["package main", "", "import ("]
        lines += imports.map { "\t\($0)" }
        lines += [")", "", "func main() {"]
        if let body {
            lines.append("\tbody := strings.NewReader(\(goString(body)))")
            lines.append("\treq, err := http.NewRequest(\(goString(method)), \(goString(url)), body)")
        } else {
            lines.append("\treq, err := http.NewRequest(\(goString(method)), \(goString(url)), nil)")
        }
        lines += ["\tif err != nil {", "\t\tpanic(err)", "\t}"]
        for header in headers {
            // Go sends Host from req.Host and ignores it in the header map.
            if header.name.lowercased() == "host" {
                lines.append("\treq.Host = \(goString(header.value))")
            } else {
                lines.append("\treq.Header.Add(\(goString(header.name)), \(goString(header.value)))")
            }
        }
        lines += [
            "\tresp, err := http.DefaultClient.Do(req)",
            "\tif err != nil {", "\t\tpanic(err)", "\t}",
            "\tdefer resp.Body.Close()",
            "\tdata, err := io.ReadAll(resp.Body)",
            "\tif err != nil {", "\t\tpanic(err)", "\t}",
            "\tfmt.Println(resp.StatusCode)",
            "\tfmt.Println(string(data))",
            "}",
        ]
        return lines.joined(separator: "\n") + "\n"
    }

    static func goString(_ text: String) -> String {
        var out = "\""
        for scalar in text.unicodeScalars {
            switch scalar {
            case "\\": out += "\\\\"
            case "\"": out += "\\\""
            case "\n": out += "\\n"
            case "\r": out += "\\r"
            case "\t": out += "\\t"
            default:
                if scalar.value < 0x20 || scalar.value == 0x7F {
                    out += String(format: "\\x%02x", scalar.value)
                } else if scalar.value == 0xFEFF {
                    out += "\\uFEFF"
                } else {
                    out.unicodeScalars.append(scalar)
                }
            }
        }
        return out + "\""
    }

    // MARK: Swift

    private static func swift(method: String, url: String, headers: [HTTPHeaderField], body: String?) -> String {
        var lines = ["import Foundation", "", "var request = URLRequest(url: URL(string: \(swiftString(url)))!)", "request.httpMethod = \(swiftString(method))"]
        for header in headers {
            lines.append("request.addValue(\(swiftString(header.value)), forHTTPHeaderField: \(swiftString(header.name)))")
        }
        if let body { lines.append("request.httpBody = Data(\(swiftString(body)).utf8)") }
        lines += [
            "",
            "let (data, response) = try await URLSession.shared.data(for: request)",
            "print((response as! HTTPURLResponse).statusCode)",
            "print(String(decoding: data, as: UTF8.self))",
        ]
        return lines.joined(separator: "\n") + "\n"
    }

    static func swiftString(_ text: String) -> String {
        var out = "\""
        for scalar in text.unicodeScalars {
            switch scalar {
            case "\\": out += "\\\\"
            case "\"": out += "\\\""
            case "\n": out += "\\n"
            case "\r": out += "\\r"
            case "\t": out += "\\t"
            case "\0": out += "\\0"
            default:
                if scalar.value < 0x20 || scalar.value == 0x7F {
                    out += "\\u{\(String(scalar.value, radix: 16))}"
                } else {
                    out.unicodeScalars.append(scalar)
                }
            }
        }
        return out + "\""
    }

    // MARK: Shared

    /// Headers by name, in the order each name first appears, the values of a
    /// name sent more than once joined with ", ".
    static func mergedHeaders(_ headers: [HTTPHeaderField]) -> [(String, String)] {
        var order: [String] = []
        var values: [String: (name: String, values: [String])] = [:]
        for header in headers {
            let key = header.name.lowercased()
            if values[key] == nil {
                order.append(key)
                values[key] = (header.name, [header.value])
            } else {
                values[key]?.values.append(header.value)
            }
        }
        return order.compactMap { key in values[key].map { ($0.name, $0.values.joined(separator: ", ")) } }
    }
}
