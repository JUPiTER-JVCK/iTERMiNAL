import Foundation

/// Which list the Requests library shows. The raw values are what
/// `httpSidebarContent` has always stored, and must stay so: they are read
/// back from every earlier launch. Declared in the order they are shown.
enum HTTPLibrarySection: String, CaseIterable {
    case collections
    case history
    case cache

    var title: String {
        switch self {
        case .collections: return "Collections"
        case .history: return "Request History"
        case .cache: return "Browser Visits"
        }
    }

    /// An approved shorter form, used only when the full titles do not fit.
    var short: String? {
        switch self {
        case .collections: return nil
        case .history: return "History"
        case .cache: return "Visits"
        }
    }

    /// The section a stored value names. Reading never writes: a value from a
    /// later version, or a damaged one, is shown as something safe and left
    /// as it is.
    init(stored: String?) {
        // Exact matches only: a value no version wrote is not guessed at.
        self = stored.flatMap(Self.init(rawValue:)) ?? .history
    }
}

/// Where the library sits. The raw values are `httpHistoryPlacement`'s.
enum HTTPLibraryPlacement: String, CaseIterable {
    /// Beside the request when there is room for both.
    case auto
    case shown
    case hidden

    init(stored: String?) {
        self = stored.flatMap(Self.init(rawValue:)) ?? .auto
    }

    var title: String {
        switch self {
        case .auto: return "Automatic"
        case .shown: return "Shown"
        case .hidden: return "Hidden"
        }
    }
}
