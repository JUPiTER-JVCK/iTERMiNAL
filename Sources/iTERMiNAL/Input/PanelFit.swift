import Foundation

/// How panes arrange themselves in the room they have.
///
/// Arithmetic only, so each threshold can be checked from both sides without a
/// window.
enum PanelFit {
    // MARK: The HTTP client's library (item 02)

    static let libraryMinimum: Double = 240
    static let libraryMaximum: Double = 320
    static let responseMinimum: Double = 360
    static let divider: Double = 1

    // MARK: The Extract tab's section list (Phase 6)

    static let extractionSidebarMinimumWidth: Double = 520
    static let extractionSidebarMinimumHeight: Double = 340

    /// Whether the Extract tab's grouped list sits beside the section (true) or is
    /// one menu above it (false). Short panes take the menu, which costs one row
    /// instead of a column the height cannot show.
    static func extractionSidebar(width: Double, height: Double) -> Bool {
        width >= extractionSidebarMinimumWidth && height >= extractionSidebarMinimumHeight
    }

    /// Below this the Extract tab is too short for the section menu to have a row
    /// of its own as well as the header, a few rows and the footer, so the menu
    /// moves into the header's row (Phase 8, A43). Header 34 + menu row 30 + the
    /// footer 31 + three rows of 22.
    static let extractionMenuRowMinimumHeight: Double = 170

    /// Whether the section menu (when it is a menu) keeps a row of its own under
    /// the header (true) or joins the header's row (false).
    static func extractionMenuRow(height: Double) -> Bool {
        height >= extractionMenuRowMinimumHeight
    }

    /// The least the Extract tab is drawn at: its header, two rows and the
    /// footer. Shorter than this — a 301 pt pop-out under its bar — the tab
    /// scrolls as a whole, so the footer stays reachable instead of falling out
    /// of the pane.
    static let extractionMinimumHeight: Double = 110

    static func extractionScrolls(height: Double) -> Bool {
        height < extractionMinimumHeight
    }

    // MARK: The response's detail line (Phase 8)

    /// Below this a response gives up the line under its tabs (content type,
    /// header count, connection), each of which is also a tab away, so a
    /// short pane — a pop-out under its bar, a 301 pt split — keeps its list
    /// and footer. Status row 26 + tabs 30 + detail 30 + Extract's header 34,
    /// three rows of 22 and its footer 31.
    static let responseDetailMinimumHeight: Double = 230

    static func responseDetailLine(height: Double) -> Bool {
        height >= responseDetailMinimumHeight
    }

    // MARK: Result lists' note and footer (Phase 8)

    /// A list's explanatory note is shown only where it leaves room for the
    /// footer and about three rows; below, it is the count's help instead.
    static let resultNoteMinimumHeight: Double = 120

    static func resultNote(height: Double) -> Bool {
        height >= resultNoteMinimumHeight
    }

    /// The width the full footer needs: Filter at its narrowest, the count,
    /// All, Download and Export with their words; Images also has "Image Previews".
    static let resultFooterFullWidth: Double = 360
    static let resultFooterFullWidthWithPreviews: Double = 480

    enum ResultFooter: Equatable {
        /// Every control with its words.
        case full
        /// Image Previews, Download and Export as icons (their names stay for
        /// VoiceOver and in help); All moves into the Download menu.
        case compact
    }

    static func resultFooter(width: Double, previewsToggle: Bool) -> ResultFooter {
        width >= (previewsToggle ? resultFooterFullWidthWithPreviews : resultFooterFullWidth) ? .full : .compact
    }

    // MARK: Network's tool list (Phase 3, A35; moved here in Phase 8)

    /// Below this the page beside the list would get under the ~320 its fields need.
    static let networkListMinimumWidth: Double = 520

    /// Whether Network shows its tools as a menu above the page (true) rather
    /// than as a list beside it.
    static func networkMenu(width: Double) -> Bool {
        width < networkListMinimumWidth
    }

    enum Library: Equatable {
        case beside(width: Double)
        /// Left out. `available` says whether a drawer may still be opened.
        case away
        case drawer(width: Double)
    }

    static func splits(width: Double) -> Bool {
        width >= libraryMinimum + divider + responseMinimum
    }

    /// `placement` is the saved choice (auto, shown or hidden), `drawerOpen` this
    /// pane's own temporary one, and `preferred` the width last dragged to.
    static func library(width: Double, placement: String, drawerOpen: Bool, preferred: Double) -> Library {
        if splits(width: width) {
            guard placement != "hidden" else { return .away }
            let cap = min(libraryMaximum, width - divider - responseMinimum)
            return .beside(width: min(max(preferred, libraryMinimum), cap))
        }
        return drawerOpen ? .drawer(width: min(libraryMaximum, width)) : .away
    }

    // MARK: Request above response (item 12)

    static let builderMinimum: Double = 120
    static let summaryHeight: Double = 34

    enum Stack: Equatable {
        /// Both, with the request this tall.
        case split(request: Double)
        /// The request put down to one line.
        case summary
        /// One at a time.
        case tabs
    }

    /// - Parameters:
    ///   - dragged: the request height a person set, if they have.
    ///   - natural: what the builder's rows need.
    ///   - answered: a successful request with no body, not edited since.
    static func stack(height: Double, responseNeeds: Double, dragged: Double?, natural: Double,
                      hasResponse: Bool, answered: Bool) -> Stack {
        let room = height - divider - responseNeeds
        if room >= builderMinimum {
            if let dragged { return .split(request: min(max(dragged, builderMinimum), room)) }
            guard hasResponse else { return .split(request: min(max(builderMinimum, height / 2), room)) }
            return .split(request: min(max(builderMinimum, natural), room))
        }
        if answered && height >= summaryHeight + divider + responseNeeds { return .summary }
        return .tabs
    }

    // MARK: Command Studio (items 07 and 10)

    static let draftMinimum: Double = 180
    static let draftMaximum: Double = 620

    /// The draft body's height in `available` points, or nil when it has to
    /// fold to its command bar. `preferred` is what was dragged to and is only
    /// read: a short window never writes over it.
    static func draftBody(available: Double, preferred: Double) -> Double? {
        guard available >= draftMinimum else { return nil }
        return min(max(preferred, draftMinimum), draftMaximum, available)
    }

    static let programMinimum: Double = 210
    static let programMaximum: Double = 250
    static let readingMinimum: Double = 320
    static let comfortableDetail: Double = 480
    static let blueprint: Double = 380

    struct Studio: Equatable {
        /// Programs and the reading page one at a time.
        var oneColumn: Bool
        var programs: Double
        var sideBlueprint: Bool
    }

    static func studio(width: Double) -> Studio {
        Studio(oneColumn: width < programMinimum + divider + readingMinimum,
               programs: min(max(width - divider - comfortableDetail, programMinimum), programMaximum),
               sideBlueprint: width >= programMaximum + divider + comfortableDetail + divider + blueprint)
    }

    // MARK: History labels (item 14)

    struct AddressLabel: Equatable {
        /// What tells this address from its neighbours: the end of the path.
        var path: String
        var host: String
    }

    /// `redacted` must already have been through `HTTPRedaction`. The query and
    /// any credentials are left out of the compact label altogether.
    static func addressLabel(redacted: String) -> AddressLabel {
        var rest = redacted[...]
        if let scheme = rest.range(of: "://") { rest = rest[scheme.upperBound...] }
        if let cut = rest.firstIndex(where: { $0 == "?" || $0 == "#" }) { rest = rest[..<cut] }
        let slash = rest.firstIndex(of: "/")
        var authority = rest[..<(slash ?? rest.endIndex)]
        if let at = authority.lastIndex(of: "@") { authority = authority[authority.index(after: at)...] }
        let host = String(authority)
        let parts = (slash.map { rest[$0...] } ?? "").split(separator: "/")
        guard let last = parts.last else {
            return AddressLabel(path: host.isEmpty ? redacted : host, host: host.isEmpty ? "" : "/")
        }
        let path = parts.count > 1 ? "…/\(parts[parts.count - 2])/\(last)" : "/\(last)"
        return AddressLabel(path: parts.count == 2 ? "/\(parts[0])/\(last)" : path, host: host)
    }

    /// A label for each address, told against the others: where two on one host
    /// end alike, each also gets the nearest parent that sets it apart.
    static func addressLabels(redacted: [String]) -> [String: AddressLabel] {
        func parts(_ address: String) -> [Substring] {
            var rest = address[...]
            if let scheme = rest.range(of: "://") { rest = rest[scheme.upperBound...] }
            if let cut = rest.firstIndex(where: { $0 == "?" || $0 == "#" }) { rest = rest[..<cut] }
            return rest.firstIndex(of: "/").map { rest[$0...].split(separator: "/") } ?? []
        }
        var out: [String: AddressLabel] = [:]
        for address in redacted where out[address] == nil { out[address] = addressLabel(redacted: address) }
        let alike = Dictionary(grouping: out.keys) { (out[$0]?.host ?? "") + "\u{0}" + (out[$0]?.path ?? "") }
        for group in alike.values where group.count > 1 {
            let paths = group.map(parts)
            // Only the query differs, which the label leaves out on purpose.
            guard Set(paths).count > 1 else { continue }
            var kept = [Int]()
            func key(_ path: [Substring], _ depths: [Int]) -> [Substring] {
                depths.map { path.count >= $0 ? path[path.count - $0] : "" }
            }
            for depth in 3...max(3, paths.map(\.count).max() ?? 3) {
                let now = Set(paths.map { key($0, kept) }).count
                if now == Set(paths).count { break }
                if Set(paths.map { key($0, kept + [depth]) }).count > now { kept.append(depth) }
            }
            for (address, path) in zip(group, paths) {
                guard let last = path.last else { continue }
                let parents = kept.reversed().filter { path.count >= $0 }.map { String(path[path.count - $0]) }
                if !parents.isEmpty { out[address]?.path = (parents + [String(last)]).joined(separator: "/…/") }
            }
        }
        return out
    }
}
