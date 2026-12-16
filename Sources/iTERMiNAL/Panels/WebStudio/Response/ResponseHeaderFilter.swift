import Foundation

// The Response › Headers search and copy text, kept apart from the view so it can
// be checked on its own (scripts/input-logic-check). Foundation only: it is in the
// "Check input logic" list in .github/workflows/build.yml.

/// Reads a response's header list as the model holds it. Nothing here reorders,
/// merges or drops a line, and it never turns the list into a dictionary (spec 5.2).
/// (Before it gets here, URLSession has already joined a repeated header into one
/// value and the executor has sorted by name: A39.)
enum ResponseHeaderFilter {
    /// The lines a search shows, in their original order. An empty or
    /// all-whitespace query shows every line.
    static func filter(_ headers: [HTTPHeaderField], query: String) -> [HTTPHeaderField] {
        let needle = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !needle.isEmpty else { return headers }
        return headers.filter { matches($0, needle: needle) }
    }

    /// Whether one header line matches a search. `needle` is already trimmed and
    /// never empty.
    static func matches(_ header: HTTPHeaderField, needle: String) -> Bool {
        // The `Name: value` line as copied holds both the name and the value, so
        // one search covers either, and "content-type: text" finds the line it
        // reads like. Case- and accent-insensitive, the same in every locale.
        line(header).range(of: needle, options: [.caseInsensitive, .diacriticInsensitive], locale: nil) != nil
    }

    /// One line as it is copied: `Name: value`, the value exactly as it came
    /// (an empty value stays empty).
    static func line(_ header: HTTPHeaderField) -> String {
        "\(header.name): \(header.value)"
    }

    /// The lines shown, one per line, in order: what "Copy All" puts on the
    /// clipboard. Only what the view already shows; nothing is added or redacted
    /// here beyond what the response holds.
    static func text(_ headers: [HTTPHeaderField]) -> String {
        headers.map(line).joined(separator: "\n")
    }

    /// The count under the search field: "12 headers", "3 of 12".
    static func countLabel(shown: Int, total: Int) -> String {
        let noun = total == 1 ? "header" : "headers"
        return shown == total ? "\(total) \(noun)" : "\(shown) of \(total) \(noun)"
    }
}
