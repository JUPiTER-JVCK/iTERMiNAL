import Foundation

// What the request builder offers to fill in for a person — header names and the
// values that go with them, what kind of body a request carries — and the check on
// a JSON body. Words to choose from, never sent by themselves.

// MARK: - Headers

enum HTTPHeaderCatalog {
    /// Headers worth a menu: the ones typed most often when building a request by
    /// hand. A shortlist, as the method picker's is; any name can still be typed.
    static let names: [String] = [
        "Accept", "Accept-Encoding", "Accept-Language", "Authorization", "Cache-Control", "Content-Type",
        "Cookie", "If-Match", "If-Modified-Since", "If-None-Match", "Origin", "Range", "Referer",
        "User-Agent", "X-Api-Key", "X-Forwarded-For", "X-Requested-With",
    ]

    /// Values that make sense for a header, as the start of one where the value
    /// is the person's own (`Bearer ` waits for a token).
    static func values(for name: String) -> [String] {
        switch name.trimmingCharacters(in: .whitespaces).lowercased() {
        case "content-type":
            return HTTPBodyKind.allCases.map(\.contentType) + ["multipart/form-data", "application/octet-stream"]
        case "accept":
            return ["application/json", "text/html", "text/plain", "application/xml", "*/*"]
        case "accept-encoding":
            return ["gzip, deflate, br", "identity"]
        case "accept-language":
            return ["en-US,en;q=0.9", "en"]
        case "authorization":
            return ["Bearer ", "Basic "]
        case "cache-control":
            return ["no-cache", "no-store", "max-age=0"]
        case "x-requested-with":
            return ["XMLHttpRequest"]
        default:
            return []
        }
    }
}

// MARK: - Body kinds

/// What a body is, as far as the `Content-Type` header goes. Choosing one writes
/// that header, so the picker and the header row never disagree.
enum HTTPBodyKind: String, CaseIterable, Identifiable {
    case json, text, xml, form

    var id: String { rawValue }

    var title: String {
        switch self {
        case .json: return "JSON"
        case .text: return "Text"
        case .xml: return "XML"
        case .form: return "Form (URL-encoded)"
        }
    }

    var contentType: String {
        switch self {
        case .json: return "application/json"
        case .text: return "text/plain; charset=utf-8"
        case .xml: return "application/xml"
        case .form: return "application/x-www-form-urlencoded"
        }
    }

    /// The kind a `Content-Type` value names, if it is one of these. Anything
    /// ending in `+json` or `+xml` counts, so `application/vnd.api+json` is JSON.
    static func kind(forContentType value: String) -> HTTPBodyKind? {
        guard let type = HTTPAddress.mediaType(fromContentType: value) else { return nil }
        if type.contains("json") { return .json }
        if type.contains("xml") { return .xml }
        if type == "application/x-www-form-urlencoded" { return .form }
        if type.hasPrefix("text/") { return .text }
        return nil
    }

    /// The first `Content-Type` row that is switched on.
    static func contentType(in headers: [HTTPHeaderField]) -> String? {
        headers.first { $0.isEnabled && $0.name.lowercased() == "content-type" && !$0.value.isEmpty }?.value
    }

    static func detect(in headers: [HTTPHeaderField]) -> HTTPBodyKind? {
        contentType(in: headers).flatMap(kind(forContentType:))
    }

    /// `headers` with `Content-Type` set to `kind`'s. An existing row is changed
    /// and switched on; otherwise an empty row is used if there is one, so the
    /// builder's blank line is not left behind, and failing that a row is added.
    static func applying(_ kind: HTTPBodyKind, to headers: [HTTPHeaderField]) -> [HTTPHeaderField] {
        var result = headers
        if let index = result.firstIndex(where: { $0.name.lowercased() == "content-type" }) {
            result[index].value = kind.contentType
            result[index].isEnabled = true
        } else if let blank = result.firstIndex(where: { $0.name.isEmpty && $0.value.isEmpty }) {
            result[blank].name = "Content-Type"
            result[blank].value = kind.contentType
            result[blank].isEnabled = true
        } else {
            result.append(HTTPHeaderField(name: "Content-Type", value: kind.contentType))
        }
        return result
    }
}

// MARK: - JSON bodies

/// Checking and tidying a JSON body a person is writing. It reads with the same
/// parser the Extract tab uses, which keeps an object's keys in the order they
/// were typed and a number as it was written — a formatter that sorted keys or
/// rounded an id would be changing what is about to be sent.
enum JSONBodyTools {
    struct Problem: Error, Equatable {
        let message: String
        let line: Int
        let column: Int

        var summary: String { "Line \(line), column \(column): \(message)" }
    }

    /// Nil when `text` is one JSON value, or has nothing in it to check.
    static func problem(in text: String) -> Problem? {
        if text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { return nil }
        do {
            _ = try JSONValue.parse(Data(text.utf8))
            return nil
        } catch let error as JSONValue.ParseError {
            let place = location(ofByte: error.position, in: text)
            return Problem(message: error.message, line: place.line, column: place.column)
        } catch {
            return Problem(message: error.localizedDescription, line: 1, column: 1)
        }
    }

    /// `text` indented, or what is wrong with it.
    static func formatted(_ text: String, indent: Int = 2) -> Result<String, Problem> {
        do {
            return .success(try JSONValue.parse(Data(text.utf8)).pretty(indent: indent))
        } catch let error as JSONValue.ParseError {
            let place = location(ofByte: error.position, in: text)
            return .failure(Problem(message: error.message, line: place.line, column: place.column))
        } catch {
            return .failure(Problem(message: error.localizedDescription, line: 1, column: 1))
        }
    }

    /// Line and column, counting from 1, of a byte offset into `text`'s UTF-8. The
    /// column counts characters, not bytes, so it is where a person's cursor is.
    static func location(ofByte offset: Int, in text: String) -> (line: Int, column: Int) {
        var line = 1
        var column = 1
        var seen = 0
        for byte in text.utf8 {
            if seen >= offset { break }
            seen += 1
            if byte == 0x0A {
                line += 1
                column = 1
            } else if byte & 0b1100_0000 != 0b1000_0000 {
                // Not a continuation byte: the start of a new character.
                column += 1
            }
        }
        return (line, column)
    }
}
