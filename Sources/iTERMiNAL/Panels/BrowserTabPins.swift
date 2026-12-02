import Foundation

/// Where the browser panel's tabs go when some are pinned. Foundation only, so
/// the order it makes is checked off a Mac; `BrowserTabsModel` applies it to
/// the tabs, which hold web views and cannot be built here.
///
/// A pinned tab sits with the other pinned ones at the left of the strip, in the
/// order they were pinned, and the rest follow in the order they were opened. So
/// a tab is pinned when it is among the first ones, and every rule below only
/// has to keep the pinned ones in front.
enum BrowserTabPins {
    /// `ids` — the tabs from left to right — and the pinned set, with `id`
    /// pinned (`pinned` true) or unpinned.
    ///
    /// Pinning moves the tab to just after the ones already pinned. Unpinning
    /// moves it to just before the ones that are not, so it stays where the pinned
    /// tabs end rather than going back to where it was opened or to the far end.
    /// Every other tab keeps its place relative to the rest.
    ///
    /// Asking for what already holds, or for a tab that is not in `ids`, changes
    /// nothing.
    static func setting<ID: Hashable>(
        _ id: ID,
        pinned pin: Bool,
        in ids: [ID],
        pinnedIDs: Set<ID>
    ) -> (ids: [ID], pinnedIDs: Set<ID>) {
        guard ids.contains(id), pinnedIDs.contains(id) != pin else { return (ids, pinnedIDs) }
        var pins = pinnedIDs
        if pin { pins.insert(id) } else { pins.remove(id) }
        var others = ids.filter { $0 != id }
        // The pinned tabs that are left at the front: where this one now goes.
        let front = others.prefix { pins.contains($0) }.count
        others.insert(id, at: front)
        return (others, pins)
    }
}
