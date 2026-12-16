import Foundation

/// A URL's query string as editable rows, kept as a *view* of the URL text.
///
/// The URL string is the only source of truth. `HTTPQueryItems(parsing:)` reads
/// it, and `text` writes it back. Nothing here goes through `URLComponents`,
/// which would normalise away exactly what this type exists to keep:
/// order, duplicate keys, `a` versus `a=`, raw percent-encoding, `;`, `{{vars}}`
/// and the fragment. Rows that are not edited serialize back byte for byte,
/// so `HTTPQueryItems(parsing: s).text == s` for every string `s`. Editing a
/// name or value re-encodes *that field's* whole text from what is shown, so
/// its raw spelling can change: a raw `+` becomes `%2B`, `%7B%7B` becomes a live
/// `{{`, and a `%E9` that is not UTF-8 becomes `%25E9`.
///
/// Only `&` separates rows. A `;` stays inside whatever name or value holds it.
/// Foundation only, so it can join the logic check.
struct HTTPQueryItems: Equatable {
    struct Row: Equatable {
        /// As written in the URL, still percent-encoded.
        var name: String
        var value: String
        /// `a=` has one and `a` does not, though both have an empty value.
        var hasEquals: Bool
    }

    /// Everything before the `?`: scheme, host, path.
    private(set) var prefix: String
    /// The `?` itself is kept even when no row follows it (`https://x/?`).
    private(set) var hasQuestionMark: Bool
    private(set) var rows: [Row]
    /// From the first `#` on, with the `#`; nil when there is none.
    private(set) var fragment: String?

    init(parsing url: String) {
        var rest = Substring(url)
        if let hash = rest.firstIndex(of: "#") {
            fragment = String(rest[hash...])
            rest = rest[..<hash]
        } else {
            fragment = nil
        }
        if let mark = rest.firstIndex(of: "?") {
            prefix = String(rest[..<mark])
            hasQuestionMark = true
            let query = rest[rest.index(after: mark)...]
            // An empty query is no rows, not one empty row; `&&` is three.
            rows = query.isEmpty ? [] : query.split(separator: "&", omittingEmptySubsequences: false).map(Self.row)
        } else {
            prefix = String(rest)
            hasQuestionMark = false
            rows = []
        }
    }

    private static func row(_ segment: Substring) -> Row {
        guard let equals = segment.firstIndex(of: "=") else {
            return Row(name: String(segment), value: "", hasEquals: false)
        }
        return Row(name: String(segment[..<equals]),
                   value: String(segment[segment.index(after: equals)...]),
                   hasEquals: true)
    }

    /// The URL, rebuilt from the pieces.
    var text: String {
        var out = prefix
        if hasQuestionMark {
            out += "?"
            out += rows.map { $0.hasEquals ? "\($0.name)=\($0.value)" : $0.name }.joined(separator: "&")
        }
        return out + (fragment ?? "")
    }

    // MARK: What the person sees

    /// A name or value as it reads, with `%41` shown as `A`. Text that is not
    /// valid percent-encoding is shown as it is rather than guessed at.
    static func display(_ raw: String) -> String { raw.removingPercentEncoding ?? raw }

    // MARK: Edits

    /// An edit that leaves the shown text as it was changes nothing, so a row
    /// the person only clicked in keeps the exact bytes it had.
    mutating func setName(_ text: String, at index: Int) {
        guard rows.indices.contains(index), text != Self.display(rows[index].name) else { return }
        rows[index].name = Self.encodeEdited(text)
    }

    mutating func setValue(_ text: String, at index: Int) {
        guard rows.indices.contains(index), text != Self.display(rows[index].value) else { return }
        rows[index].value = Self.encodeEdited(text)
        if !text.isEmpty { rows[index].hasEquals = true }
    }

    /// A new row always has its `=`, so a blank one (`?=`) is still a row when the
    /// URL is read again; without it `https://x?` would read back as no rows.
    mutating func append(name: String = "", value: String = "") {
        rows.append(Row(name: Self.encodeEdited(name), value: Self.encodeEdited(value), hasEquals: true))
        hasQuestionMark = true
    }

    /// Puts a row back exactly as it was taken out, at `index` or the end.
    mutating func insert(_ row: Row, at index: Int) {
        rows.insert(row, at: min(max(index, 0), rows.count))
        hasQuestionMark = true
    }

    mutating func remove(at index: Int) {
        guard rows.indices.contains(index) else { return }
        rows.remove(at: index)
        if rows.isEmpty { hasQuestionMark = false }
    }

    mutating func move(from source: Int, to destination: Int) {
        guard rows.indices.contains(source), rows.indices.contains(destination), source != destination else { return }
        rows.insert(rows.remove(at: source), at: destination)
    }

    // MARK: Encoding edited text

    /// What an edited name or value becomes in the URL. Only text the person
    /// typed passes through here, never a row they left alone. `{{variable}}`
    /// spans are copied as they are, because they are replaced before the
    /// request goes out and must not turn into `%7B%7B`.
    static func encodeEdited(_ text: String) -> String {
        var out = ""
        var index = text.startIndex
        while index < text.endIndex {
            // A variable is copied whole only when it holds nothing the URL would
            // read differently; otherwise its characters are escaped like any other.
            if text[index...].hasPrefix("{{"), let close = text.range(of: "}}", range: index..<text.endIndex),
               !text[index..<close.upperBound].contains(where: { "&#=%".contains($0) }) {
                out += text[index..<close.upperBound]
                index = close.upperBound
                continue
            }
            let character = text[index]
            for scalar in character.unicodeScalars {
                if needsEscaping(scalar) {
                    for byte in String(scalar).utf8 { out += String(format: "%%%02X", byte) }
                } else {
                    out.unicodeScalars.append(scalar)
                }
            }
            index = text.index(after: index)
        }
        return out
    }

    /// Whether a character typed into a name or value must be written as
    /// `%XX` in the URL.
    ///
    /// Conservative: everything except letters, digits and a short list of
    /// query-safe punctuation is escaped, so what the person typed always reads
    /// back the same (`display(encodeEdited(x)) == x`).
    /// - `%` is escaped, so typing `%41` stays `%41` instead of turning into `A`.
    /// - `&` and `#` would split the row and start a fragment.
    /// - `+` is escaped because servers disagree on whether it means a space.
    /// - `=` is escaped so a name cannot swallow its own separator.
    /// - Space, controls, non-ASCII and `" < > \ ^ ` { | }` are not valid raw.
    /// `? / : @ ; , ! $ ' ( ) * [ ]` stay as typed.
    private static func needsEscaping(_ scalar: Unicode.Scalar) -> Bool {
        switch scalar.value {
        case 0x30...0x39, 0x41...0x5A, 0x61...0x7A: return false     // 0-9 A-Z a-z
        case 0x2D, 0x2E, 0x5F, 0x7E: return false                      // - . _ ~
        case 0x3F, 0x2F, 0x3A, 0x40, 0x3B, 0x2C: return false         // ? / : @ ; ,
        case 0x21, 0x24, 0x27, 0x28, 0x29, 0x2A, 0x5B, 0x5D: return false // ! $ ' ( ) * [ ]
        default: return true
        }
    }
}
