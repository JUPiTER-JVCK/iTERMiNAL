import Foundation

// The words and counts of Network → Overview (O4), kept apart from its view so
// they can be checked on their own (scripts/input-logic-check). Foundation only: it
// is in the "Check input logic" list in .github/workflows/build.yml.
//
// Everything here takes plain values that the app has already recorded. Nothing in
// this file reads a system tool, looks a host up, or knows the shared services.

/// How much to trust a line, said in words by the page and never by colour alone.
enum OverviewFreshness: Equatable, CaseIterable {
    /// Recorded and recent.
    case current
    /// Recorded, but old enough, or overtaken by a newer network path, that it may no longer hold.
    case stale
    /// Recorded, and what was recorded is a problem (a failed tunnel, a refused read).
    case attention
    /// The app has not been told yet (the Mac's path before macOS reports it).
    case unknown
    /// Nothing was ever recorded in this pane or this run, and nothing will be unless asked for.
    case notRecorded

    var label: String {
        switch self {
        case .current: return "Recorded"
        case .stale: return "Stale"
        case .attention: return "Needs attention"
        case .unknown: return "Unknown"
        case .notRecorded: return "Not recorded"
        }
    }
}

/// One row of the Overview: what is known, how far to trust it, and the page that owns it.
struct OverviewLine: Equatable, Identifiable {
    let id: String
    let title: String
    let detail: String
    let freshness: OverviewFreshness
    /// When it was observed, shown by the page next to the detail. Nil when nothing was.
    let observedAt: Date?
    /// The page that shows this in full. Nil for a line that has none to open.
    let link: NetworkDestination?

    /// What a screen reader says for the row as a whole.
    var spoken: String {
        var parts = [title, freshness.label, detail]
        if let observedAt { parts.append("Recorded " + observedAt.formatted(date: .abbreviated, time: .standard)) }
        if let link { parts.append("Opens \(link.title)") }
        return parts.joined(separator: ". ")
    }
}

/// What a local snapshot (Interfaces, Routing Table, Neighbors, Sockets) has recorded,
/// as the Overview needs it. Mirrors `LocalNetworkSnapshot.Reading.Status` plus "never read".
enum OverviewSnapshotState: Equatable {
    case notRead, current, stale, partial, denied, unavailable
}

/// One saved Proxmox host, as recorded by its inventory.
struct OverviewProxmoxHost: Equatable {
    enum State: Equatable { case notRead, current, stale, failed }
    let name: String
    let state: State
}

enum NetworkOverviewSummary {
    static func plural(_ count: Int, _ singular: String, _ plural: String? = nil) -> String {
        count == 1 ? "1 \(singular)" : "\(count) \(plural ?? singular + "s")"
    }

    // MARK: This Mac

    /// macOS's own report of the network path. It is pushed to the app, so it has no age
    /// to go stale by: it is either known or still awaited.
    static func pathLine(status: String?, interfaces: [String], capabilities: String, at: Date?) -> OverviewLine {
        guard let status else {
            return OverviewLine(id: "path", title: "This Mac's network path",
                                detail: "Unknown · waiting for macOS to report.",
                                freshness: .unknown, observedAt: nil, link: .interfaces)
        }
        let names = interfaces.isEmpty ? "interfaces unknown" : interfaces.joined(separator: ", ")
        let caps = capabilities.isEmpty ? "capabilities unknown" : capabilities
        return OverviewLine(id: "path", title: "This Mac's network path",
                            detail: "\(status) · \(names) · \(caps)",
                            freshness: status == "Available" ? .current : .attention,
                            observedAt: at, link: .interfaces)
    }

    static func snapshotLine(id: String, title: String, state: OverviewSnapshotState,
                             at: Date?, link: NetworkDestination) -> OverviewLine {
        let detail: String
        let freshness: OverviewFreshness
        switch state {
        case .notRead:
            detail = "Not read yet. Reading happens only when Refresh is pressed on its page."
            freshness = .notRecorded
        case .current: detail = "Read."; freshness = .current
        case .stale: detail = "Read earlier; the network may have changed since."; freshness = .stale
        case .partial: detail = "Read in part; some of it was unavailable."; freshness = .attention
        case .denied: detail = "Permission denied when it was last read."; freshness = .attention
        case .unavailable: detail = "The last read did not return anything."; freshness = .attention
        }
        return OverviewLine(id: id, title: title, detail: detail, freshness: freshness,
                            observedAt: state == .notRead ? nil : at, link: link)
    }

    // MARK: Requests and lookups

    /// The host a URL points at, and nothing else: no scheme, user, password, port, path,
    /// query or fragment, so a secret in any of them is never copied onto this page.
    /// Characters that could disguise it (control or bidirectional) stay percent-encoded.
    static func host(of address: String) -> String? {
        guard let host = URLComponents(string: address)?.percentEncodedHost, !host.isEmpty else { return nil }
        // Foundation may or may not keep an IPv6 literal's brackets; the page always shows them.
        let bare = host.hasPrefix("[") && host.hasSuffix("]") ? String(host.dropFirst().dropLast()) : host
        return bare.contains(":") ? "[\(bare)]" : bare
    }

    /// The last HTTP response this pane received. Nil status means none arrived.
    static func responseLine(statusCode: Int?, address: String?, at: Date?) -> OverviewLine {
        guard let statusCode else {
            return OverviewLine(id: "response", title: "Last HTTP response",
                                detail: "No HTTP response in this pane yet.",
                                freshness: .notRecorded, observedAt: nil, link: nil)
        }
        let origin = address.flatMap(host(of:)) ?? "an unknown address"
        return OverviewLine(id: "response", title: "Last HTTP response",
                            detail: "Status \(statusCode) from \(origin).",
                            freshness: .current, observedAt: at, link: nil)
    }

    static func lookupLine(entryCount: Int, message: String?) -> OverviewLine {
        if entryCount == 0 {
            return OverviewLine(id: "lookup", title: "Host Lookup",
                                detail: message ?? "No lookup run in this pane.",
                                freshness: .notRecorded, observedAt: nil, link: .hostLookup)
        }
        return OverviewLine(id: "lookup", title: "Host Lookup",
                            detail: "\(plural(entryCount, "result")) from this pane's lookups.",
                            freshness: .current, observedAt: nil, link: .hostLookup)
    }

    static func logLine(recording: Bool, count: Int, lastAt: Date?) -> OverviewLine {
        if !recording && count == 0 {
            return OverviewLine(id: "log", title: "Activity Log",
                                detail: "Not recording, so nothing has been observed.",
                                freshness: .notRecorded, observedAt: nil, link: .activityLog)
        }
        let state = recording ? "Recording" : "Paused"
        let detail = count == 0 ? "\(state); no observations yet." : "\(state); \(plural(count, "observation")) kept in memory."
        return OverviewLine(id: "log", title: "Activity Log", detail: detail,
                            freshness: .current, observedAt: lastAt, link: .activityLog)
    }

    // MARK: Infrastructure

    static func tunnelLine(open: Int, saved: Int, starting: Int, running: Int, failed: Int) -> OverviewLine {
        if open == 0 && saved == 0 {
            return OverviewLine(id: "tunnels", title: "Tunnels", detail: "No open or saved tunnels.",
                                freshness: .notRecorded, observedAt: nil, link: .tunnels)
        }
        var parts = ["\(open) open on-demand", "\(saved) saved"]
        if running > 0 { parts.append("\(running) running") }
        if starting > 0 { parts.append("\(starting) starting") }
        if failed > 0 { parts.append("\(failed) failed") }
        return OverviewLine(id: "tunnels", title: "Tunnels", detail: parts.joined(separator: " · "),
                            freshness: failed > 0 ? .attention : .current, observedAt: nil, link: .tunnels)
    }

    static func proxmoxLine(hosts: [OverviewProxmoxHost]) -> OverviewLine {
        if hosts.isEmpty {
            return OverviewLine(id: "proxmox", title: "Proxmox", detail: "No saved Proxmox hosts.",
                                freshness: .notRecorded, observedAt: nil, link: .proxmox)
        }
        let count: (OverviewProxmoxHost.State) -> Int = { state in hosts.filter { $0.state == state }.count }
        let notRead = count(.notRead), stale = count(.stale), failed = count(.failed), current = count(.current)
        var parts = [plural(hosts.count, "saved host")]
        if current > 0 { parts.append("\(current) read") }
        if stale > 0 { parts.append("\(stale) stale") }
        if failed > 0 { parts.append("\(failed) refused or failed") }
        if notRead > 0 { parts.append("\(notRead) not read") }
        let freshness: OverviewFreshness
        if failed > 0 { freshness = .attention }
        else if stale > 0 { freshness = .stale }
        else if current == 0 { freshness = .notRecorded }
        else { freshness = .current }
        return OverviewLine(id: "proxmox", title: "Proxmox", detail: parts.joined(separator: " · "),
                            freshness: freshness, observedAt: nil, link: .proxmox)
    }

    static func alertsLine(enabled: Bool) -> OverviewLine {
        OverviewLine(id: "alerts", title: "Network Alerts",
                     detail: enabled ? "On. Changes are announced as notifications." : "Off.",
                     freshness: .current, observedAt: nil, link: nil)
    }
}
