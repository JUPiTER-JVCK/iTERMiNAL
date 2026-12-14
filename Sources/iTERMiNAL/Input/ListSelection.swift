import Foundation

/// Which row of a list the keyboard is on, held by the row's identity so that a
/// list which changes under it keeps the same one chosen (item 21).
///
/// `inert` rows say something and do nothing; they are passed over.
enum ListSelection {
    /// The row `selected` is on now. When it has gone, or nothing was chosen,
    /// the first row that does something from where it was, else before it.
    static func resolve(ids: [String], selected: String?, last: Int, inert: Set<String> = []) -> Int? {
        if let selected, let at = ids.firstIndex(of: selected) { return at }
        guard !ids.isEmpty else { return nil }
        let start = min(max(last, 0), ids.count - 1)
        return (start..<ids.count).first { !inert.contains(ids[$0]) }
            ?? (0..<start).reversed().first { !inert.contains(ids[$0]) }
    }

    /// The next row that does something, `step` being 1 or -1; `from` if none.
    static func move(ids: [String], from: Int, by step: Int, inert: Set<String> = []) -> Int {
        var at = from + step
        while ids.indices.contains(at) {
            if !inert.contains(ids[at]) { return at }
            at += step
        }
        return from
    }
}
