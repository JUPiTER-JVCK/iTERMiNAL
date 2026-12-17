import Foundation

// Web Studio's routing, kept apart from its views so it can be checked on its own
// (scripts/input-logic-check). Foundation only: it is in the "Check input logic"
// list in .github/workflows/build.yml.

/// Which half of the pane is showing: composing a request, or walking a
/// site's published paths from a command line.
///
/// The raw values are written into saved layouts. Never change them; change what
/// is shown through `WebStudioDestination` and the views' titles instead.
enum HTTPPaneMode: String, CaseIterable {
    case request, explore, lookup
}

/// What the response area is showing: the body as it came, its headers, or the
/// response read into lists and tables.
///
/// Declared in the order the picker shows them. Only the raw values of the
/// first three (`body`, `extract`, `connection`) date from before Phase 5; none
/// is saved (D62), but keep them as they are.
enum HTTPResponseTab: String, CaseIterable {
    case body
    /// Every header line as it came: in order, repeats kept (spec 5.2).
    case headers
    case extract
    /// How it came: protocol, TLS, timing, certificates, security headers.
    case connection
}

/// One page of the Network section. Every tool is its own destination in one
/// grouped list (spec §2.1): there is no second picker inside any of them.
///
/// Held by the pane while it is open and never saved, so nothing depends on these
/// cases' order or names; what is shown comes from `title`.
enum NetworkDestination: CaseIterable, Hashable {
    case overview
    case hostLookup, ipCalculator, portReference
    case interfaces, routingTable, neighbors, sockets, activityLog
    case assets, ssh, tunnels, proxmox

    enum Group: CaseIterable, Hashable {
        case summary, diagnostics, localNetwork, infrastructure

        var title: String {
            switch self {
            case .summary: return "Summary"
            case .diagnostics: return "Diagnostics"
            case .localNetwork: return "Local Network"
            case .infrastructure: return "Infrastructure"
            }
        }
    }

    var group: Group {
        switch self {
        case .overview: return .summary
        case .hostLookup, .ipCalculator, .portReference: return .diagnostics
        case .interfaces, .routingTable, .neighbors, .sockets, .activityLog: return .localNetwork
        case .assets, .ssh, .tunnels, .proxmox: return .infrastructure
        }
    }

    var title: String {
        switch self {
        case .overview: return "Overview"
        case .hostLookup: return "Host Lookup"
        case .ipCalculator: return "IP Calculator"
        case .portReference: return "Port Reference"
        case .interfaces: return "Interfaces"
        case .routingTable: return "Routing Table"
        case .neighbors: return "Neighbors"
        case .sockets: return "Sockets"
        case .activityLog: return "Activity Log"
        case .assets: return "Assets"
        case .ssh: return "SSH"
        case .tunnels: return "Tunnels"
        case .proxmox: return "Proxmox"
        }
    }

    /// The destinations of one group, in the order they are listed.
    static func destinations(in group: Group) -> [NetworkDestination] {
        allCases.filter { $0.group == group }
    }
}

/// Neighbors shows one of two tables of the same thing: they are representations,
/// so they are a choice inside the page, not two pages.
enum NeighborTable: CaseIterable, Hashable {
    case arp, ndp

    var title: String {
        switch self {
        case .arp: return "ARP (IPv4)"
        case .ndp: return "NDP (IPv6)"
        }
    }
}

/// The pages of Site Explorer: the command line (Phase 7), the one crawl of the
/// pane (Phase 7), and a map of the paths the Console has found (O3). Kept by the
/// pane while it is open; never saved.
enum ExplorerDestination: CaseIterable, Hashable {
    case console, crawl, siteMap

    var title: String {
        switch self {
        case .console: return "Console"
        case .crawl: return "Crawl"
        case .siteMap: return "Site Map"
        }
    }
}

/// Where in a Web Studio pane something can be sent.
///
/// `HTTPPaneMode` and `HTTPResponseTab` stay the stored truth; this reads and
/// writes them, so there is never a second selection to fall out of step.
enum WebStudioDestination: Equatable {
    case requests
    case response(HTTPResponseTab)
    /// A Site Explorer page; nil keeps the one the pane last showed.
    case siteExplorer(ExplorerDestination? = nil)
    /// A Network page; nil keeps the one the pane last showed.
    case network(NetworkDestination? = nil)

    /// Where a pane is, from what it stores. The response is part of Requests:
    /// it is shown as `.requests` unless a tab was asked for.
    init(mode: HTTPPaneMode) {
        switch mode {
        case .request: self = .requests
        case .explore: self = .siteExplorer()
        case .lookup: self = .network()
        }
    }

    /// The mode to store for this destination.
    var mode: HTTPPaneMode {
        switch self {
        case .requests, .response: return .request
        case .siteExplorer: return .explore
        case .network: return .lookup
        }
    }

    /// The response tab to store, when this destination names one.
    var responseTab: HTTPResponseTab? {
        if case .response(let tab) = self { return tab }
        return nil
    }

    /// The Network page to show, when this destination names one.
    var networkDestination: NetworkDestination? {
        if case .network(let page) = self { return page }
        return nil
    }

    /// The Site Explorer page to show, when this destination names one.
    var explorerDestination: ExplorerDestination? {
        if case .siteExplorer(let page) = self { return page }
        return nil
    }
}

/// Every route that fills the request builder, replacing what is in it (D33, D41).
enum BuilderReplacementSource: String, CaseIterable {
    case history, collection, httpFile, browserVisit
    case networkEntry, curlPaste, curlImport, consoleLoad
    case extractionLoad, extractionFetch, containerURL

    /// Whether a yes also sends, once. Every other route only loads.
    var sendsAfterReplacing: Bool {
        self == .browserVisit || self == .extractionFetch
    }

    /// The confirming button's title.
    var confirmTitle: String {
        sendsAfterReplacing ? "Replace and Fetch" : "Replace"
    }
}

/// The one place a replacement of the builder waits for a yes.
///
/// The rule (A19, as #221 had it): replace at once when the builder holds
/// nothing unsent, and ask first when it does. A waiting replacement is taken at
/// most once — a second yes, or a yes to one that a newer request replaced, finds
/// nothing — so a confirmed Fetch can only ever send once.
///
/// Generic over what is loaded, so it can be checked without a model.
struct BuilderReplacementGate<Payload> {
    struct Pending {
        let id: Int
        let source: BuilderReplacementSource
        let payload: Payload
    }

    private(set) var pending: Pending?
    private var lastID = 0

    /// A route asks to fill the builder. Returns what to apply now, or nil when it
    /// now waits for a yes. Either way, an older waiting replacement is gone: it was
    /// about a builder that is about to change, or about one this request replaces.
    mutating func request(_ source: BuilderReplacementSource, _ payload: Payload,
                          holdsUnsentWork: Bool) -> Payload? {
        guard holdsUnsentWork else {
            pending = nil
            return payload
        }
        lastID += 1
        pending = Pending(id: lastID, source: source, payload: payload)
        return nil
    }

    /// The yes for one waiting replacement: it is handed over once and cleared.
    mutating func confirm(_ id: Int) -> Pending? {
        guard let pending, pending.id == id else { return nil }
        self.pending = nil
        return pending
    }

    /// No, or the question went away: nothing is replaced.
    mutating func cancel() {
        pending = nil
    }

    /// No to one question only: a newer question, or one already answered yes,
    /// is left alone. For a dialog whose dismissal may arrive after its own yes.
    mutating func cancel(_ id: Int) {
        if pending?.id == id { pending = nil }
    }
}
