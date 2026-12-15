import Foundation

// Foundation only: compiled into scripts/input-logic-check (see build.yml).

/// The page a crawl starts from, taken when its sheet opens (Phase 7, D54).
///
/// Every field is a `let`: once captured, nothing about the pane — a newer
/// response, another page read into Extract — can change what this crawl is of.
/// In memory only; never saved (A10).
struct CrawlSeed: Equatable, Identifiable {
    let id: UUID
    /// Which response of its pane this is. The pane counts them, so two
    /// responses are never told apart by a timestamp.
    let responseSerial: Int
    /// The pane whose response it is.
    let paneID: UUID
    /// The address the response actually came from, after redirects.
    let pageURL: String
    /// What was read from that response.
    let page: ExtractedPage
    let status: Int
    let bytes: Int
    let milliseconds: Int

    var host: String { URL(string: pageURL)?.host ?? "" }
}

/// What a new crawl would replace, so the sheet can say so.
struct CrawlReplacement: Equatable {
    let site: String
    let pages: Int
}

/// What a crawl is about to do, shown for a yes before it does any of it.
/// Built only from its seed and the limits; reads nothing else.
struct CrawlProposal: Identifiable, Equatable {
    let id: Int
    let seed: CrawlSeed
    let startURL: String
    let host: String
    let limits: CrawlLimits
    /// The start page's folder, for "stay in this section".
    let directory: String
    /// Links on the page that are on this site and would join the queue.
    let candidates: Int
    /// Why this site cannot be crawled, when it cannot.
    let refusal: String?
    /// The crawl whose results starting this one would clear, if there is one.
    let replacing: CrawlReplacement?

    /// The same checks the crawl sheet always made, now from the captured seed:
    /// the frontier the crawler will start from, the links it would queue, and
    /// the download rule for the start address. Requests nothing.
    static func make(id: Int, seed: CrawlSeed, limits requested: CrawlLimits, replacing: CrawlReplacement?) -> CrawlProposal {
        let limits = requested.clamped()
        guard var frontier = CrawlFrontier(start: seed.pageURL, limits: limits) else {
            return CrawlProposal(
                id: id, seed: seed, startURL: seed.pageURL, host: seed.host, limits: limits, directory: "/",
                candidates: 0, refusal: "This page's address can't be crawled from.", replacing: replacing
            )
        }
        frontier.offer(seed.page.links.rows.compactMap(\.url), foundOn: frontier.start, depth: 0)
        return CrawlProposal(
            id: id, seed: seed, startURL: frontier.start, host: URL(string: frontier.start)?.host ?? "", limits: limits,
            directory: CrawlFrontier.directory(of: frontier.start), candidates: frontier.pendingCount,
            refusal: DownloadPolicy.refusal(for: frontier.start, from: frontier.start), replacing: replacing
        )
    }
}

/// The one crawl question a pane may have open (same idea as
/// `BuilderReplacementGate`). A yes is taken by id, once; a newer response
/// drops the question, so a late yes starts nothing.
struct CrawlConfirmationGate {
    private(set) var pending: CrawlProposal?
    private var lastID = 0

    /// Asks about a crawl from `seed`. Any older question is gone.
    mutating func open(seed: CrawlSeed, limits: CrawlLimits, replacing: CrawlReplacement?) -> CrawlProposal {
        lastID += 1
        let proposal = CrawlProposal.make(id: lastID, seed: seed, limits: limits, replacing: replacing)
        pending = proposal
        return proposal
    }

    /// The yes for one question: handed over once, then cleared. A second yes,
    /// or a yes to a question that was dropped or replaced, gets nil.
    mutating func confirm(_ id: Int) -> CrawlProposal? {
        guard let pending, pending.id == id else { return nil }
        self.pending = nil
        return pending
    }

    /// No to one question only; a newer one is left alone.
    mutating func cancel(_ id: Int) {
        if pending?.id == id { pending = nil }
    }

    /// The page it was about is no longer the one shown. Returns whether a
    /// question was open.
    @discardableResult
    mutating func invalidate() -> Bool {
        defer { pending = nil }
        return pending != nil
    }
}
