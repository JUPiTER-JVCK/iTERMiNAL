import Foundation

/// The order panels are listed in the window: by name, the way the panels menu
/// has listed them since its Tools section went, so the same panels come in the
/// same order in each list that uses this, rather than in the order the code
/// happens to declare them. Foundation only, so the order it makes is checked
/// off a Mac; `SidePanel.alphabetical` and `RailItem.pinnableByTitle` apply it.
///
/// Not for a list a person arranges themselves — the buttons pinned to the rail,
/// or where panels sit in the region — which keep the order they were given.
enum PanelOrder {
    /// `items` by `title`: without regard to case, and the way the person's own
    /// language sorts, so "btop" falls between "Browser" and "Bytes" rather than
    /// after every name that starts with a capital.
    ///
    /// The comparison is the one the panels menu already used, so a list that
    /// switches to this does not reorder against it.
    static func byTitle<Item>(_ items: [Item], title: (Item) -> String) -> [Item] {
        items.sorted { title($0).localizedCaseInsensitiveCompare(title($1)) == .orderedAscending }
    }
}
