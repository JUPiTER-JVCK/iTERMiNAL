import Foundation

// The Site Map's logic, kept apart from its view so it can be checked on its own
// (scripts/input-logic-check). Foundation only: it is in the "Check input logic"
// list in .github/workflows/build.yml.
//
// Everything here reads a `SitePathTree` and nothing else. Nothing in this file
// can ask a server anything.

/// One visible line of the map.
struct SiteMapRow: Equatable, Identifiable {
    /// The raw segments joined with `/`. A raw segment never contains `/` (it
    /// would have been split there), so this is unambiguous.
    let id: String
    let segments: [String]
    let depth: Int
    let entry: SiteEntry
    let isExpanded: Bool

    /// Something is known inside it. A folder written with a trailing slash and
    /// nothing under it is a folder, but there is nothing to open.
    var isExpandable: Bool { entry.childCount > 0 }
}

/// The rows to draw, and whether there were more than the cap allows.
struct SiteMapListing: Equatable {
    var rows: [SiteMapRow]
    var truncated: Bool
}

enum SiteMapKey: Equatable {
    case up, down, home, end, right, left
}

/// What the keyboard moves: which row is selected, and which folders are open.
struct SiteMapState: Equatable {
    var selected: String?
    var expanded: Set<String> = []
}

enum SiteMap {
    /// The most rows drawn at once. A sitemap can name tens of thousands of
    /// paths; only the folders that are open are ever walked, so this bounds
    /// what a person opening all of them can ask the view to hold.
    static let defaultMaxRows = 5_000

    static func id(_ segments: [String]) -> String {
        segments.joined(separator: "/")
    }

    // MARK: Rows

    /// The map as a flat list: the folders in `expanded` are open, the rest are
    /// not walked at all. Folders first, then by name, as `ls` lists them.
    static func rows(tree: SitePathTree, expanded: Set<String>, maxRows: Int = defaultMaxRows) -> SiteMapListing {
        var rows: [SiteMapRow] = []
        var truncated = false

        func visit(_ parent: [String], depth: Int) {
            guard let entries = tree.entries(at: parent) else { return }
            for entry in entries {
                if rows.count >= maxRows {
                    truncated = true
                    return
                }
                let segments = parent + [entry.rawName]
                let key = id(segments)
                let isOpen = entry.childCount > 0 && expanded.contains(key)
                rows.append(SiteMapRow(id: key, segments: segments, depth: depth, entry: entry, isExpanded: isOpen))
                if isOpen {
                    visit(segments, depth: depth + 1)
                    if truncated { return }
                }
            }
        }
        visit([], depth: 0)
        return SiteMapListing(rows: rows, truncated: truncated)
    }

    // MARK: What a row means

    /// The address of a row: its raw segments, with a trailing slash for a folder.
    /// Never a query: variants of a path are counted on the row, not listed.
    static func url(for row: SiteMapRow, in tree: SitePathTree) -> String {
        tree.url(for: row.segments, asDirectory: row.entry.isDirectory)
    }

    /// The directory the Console is put in: the folder itself, or the folder a
    /// file is in.
    static func consoleDirectory(for row: SiteMapRow) -> [String] {
        row.entry.isDirectory ? row.segments : Array(row.segments.dropLast())
    }

    /// The row the Console's directory is, or nil at the root.
    static func selection(forConsole cwd: [String]) -> String? {
        cwd.isEmpty ? nil : id(cwd)
    }

    /// The folders that must be open for the Console's directory to be on screen.
    static func expansionToReveal(_ cwd: [String]) -> Set<String> {
        guard cwd.count > 1 else { return [] }
        return Set((1..<cwd.count).map { id(Array(cwd[..<$0])) })
    }

    // MARK: Words

    /// How a path came to be on the map, for the row and for VoiceOver.
    static func provenanceText(_ provenance: SiteProvenance) -> String {
        var parts: [String] = []
        if provenance.contains(.sitemap) { parts.append("in a sitemap") }
        if provenance.contains(.robotsAllow) { parts.append("allowed in robots.txt") }
        if provenance.contains(.robotsDisallow) { parts.append("disallowed in robots.txt") }
        if provenance.contains(.discovered) { parts.append("linked from a page") }
        return parts.isEmpty ? "implied by a deeper path" : parts.joined(separator: ", ")
    }

    /// The row as one line of speech.
    static func accessibilityLabel(_ row: SiteMapRow) -> String {
        var text = row.entry.name + (row.entry.isDirectory ? ", folder" : ", file")
        if row.isExpandable { text += row.isExpanded ? ", expanded" : ", collapsed" }
        text += ", " + provenanceText(row.entry.provenance)
        if row.entry.queryVariants > 0 {
            text += ", \(row.entry.queryVariants) query variant\(row.entry.queryVariants == 1 ? "" : "s")"
        }
        return text
    }

    // MARK: Keyboard

    /// The row a selection is on when its own row is hidden: the nearest open
    /// ancestor that is on screen (a folder was closed over it), else nil.
    static func visibleSelection(_ selected: String?, in ids: [String]) -> String? {
        guard var parts = selected?.split(separator: "/", omittingEmptySubsequences: true).map(String.init) else { return nil }
        let present = Set(ids)
        while !parts.isEmpty {
            let id = parts.joined(separator: "/")
            if present.contains(id) { return id }
            parts.removeLast()
        }
        return nil
    }

    /// One key. With no row selected, a key that moves picks the first row (the
    /// last for Up and End); a key on a selected row that has gone picks the nearest one
    /// that is left, as `ListSelection` does for every list in the app.
    static func apply(_ key: SiteMapKey, rows: [SiteMapRow], state: SiteMapState) -> SiteMapState {
        guard !rows.isEmpty else { return state }
        var next = state
        let ids = rows.map(\.id)

        // A selection a closed folder has hidden stands for that folder.
        if let hidden = state.selected, !ids.contains(hidden), let shown = visibleSelection(hidden, in: ids) {
            next.selected = shown
        }
        guard let selected = next.selected, ids.contains(selected) else {
            let fromTheEnd = state.selected == nil && (key == .up || key == .end)
            let start = fromTheEnd ? ids.count - 1 : 0
            next.selected = ids[next.selected == nil ? start : ListSelection.resolve(ids: ids, selected: next.selected, last: start) ?? 0]
            return next
        }
        let index = ids.firstIndex(of: selected) ?? 0
        let row = rows[index]

        switch key {
        case .up:
            next.selected = ids[ListSelection.move(ids: ids, from: index, by: -1)]
        case .down:
            next.selected = ids[ListSelection.move(ids: ids, from: index, by: 1)]
        case .home:
            next.selected = ids[0]
        case .end:
            next.selected = ids[ids.count - 1]
        case .right:
            if row.isExpandable, !row.isExpanded {
                next.expanded.insert(row.id)
            } else if row.isExpandable, index + 1 < rows.count, rows[index + 1].depth > row.depth {
                next.selected = ids[index + 1]
            }
        case .left:
            if row.isExpanded {
                next.expanded.remove(row.id)
            } else if let parent = rows[..<index].last(where: { $0.depth < row.depth }) {
                next.selected = parent.id
            }
        }
        return next
    }
}
