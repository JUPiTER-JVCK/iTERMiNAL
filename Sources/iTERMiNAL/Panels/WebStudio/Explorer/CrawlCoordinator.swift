import Foundation
import Combine

/// The one crawl of a Web Studio pane (Phase 7, A10).
///
/// It owns the pane's only `SiteCrawler` and the one question that can start
/// it. A crawl is of its seed — the page its sheet was opened on — and nothing
/// that happens to the pane's response afterwards changes that: a newer
/// response neither resets a crawl that ran nor retargets one that runs, and it
/// drops an open question instead of letting a late yes start something else
/// (D54). Clearing and replacing results are explicit.
///
/// Like the models beside it, not `@MainActor`: the pane that holds it is read
/// from nonisolated code. Everything a view reads is changed on the main thread.
final class CrawlCoordinator: ObservableObject {
    let crawler: SiteCrawler
    /// The question on screen, if any. A mirror of `gate.pending`.
    @Published private(set) var proposal: CrawlProposal?
    /// The page the crawl on show was started from.
    @Published private(set) var seed: CrawlSeed?
    /// Why a question went away on its own; cleared by the next one or a Start.
    @Published private(set) var notice: String?
    /// The crawl lists' own filter and picked rows — not Extract's (review M1).
    @Published var filter = ""
    @Published var selection: Set<Int> = []

    private var gate = CrawlConfirmationGate()
    private var watch: AnyCancellable?

    init(crawler: SiteCrawler = SiteCrawler()) {
        self.crawler = crawler
        // A page at a time: what shows the crawl is drawn from here.
        watch = crawler.objectWillChange.sink { [weak self] _ in self?.objectWillChange.send() }
    }

    /// A pane that is closed takes its crawl with it (A47). The run holds the
    /// crawler, not this, so without this a closed pane would go on fetching.
    /// Hiding, docking or popping out a pane keeps its model, so does not end it.
    /// The last owner may let go on another queue (the draft saver), and the
    /// crawler's state is the main thread's: the stop is made there.
    deinit {
        let crawler = crawler
        if Thread.isMainThread {
            crawler.stop()
        } else {
            DispatchQueue.main.async { crawler.stop() }
        }
    }

    var isActive: Bool { crawler.isActive }
    /// Whether there is a crawl to show: running, or finished and not cleared.
    var hasCrawl: Bool { !crawler.isIdle }

    // MARK: The question

    /// Opens the sheet for a crawl from `seed`. Requests nothing. While a crawl
    /// runs there is no new question: it is never cancelled by asking.
    @discardableResult
    func propose(_ seed: CrawlSeed, limits: CrawlLimits) -> Bool {
        guard !crawler.isActive else { return false }
        notice = nil
        let replacing = crawler.isIdle ? nil : CrawlReplacement(site: crawler.site, pages: crawler.results.pages.count)
        proposal = gate.open(seed: seed, limits: limits, replacing: replacing)
        return true
    }

    /// No to this question; a newer one is left alone.
    func cancel(_ id: Int) {
        gate.cancel(id)
        proposal = gate.pending
    }

    /// What the pane says when a new response dropped an open question.
    static let droppedByResponse = "the crawl was not started and nothing was requested"

    /// The pane has a new response. An open question was about the page that was
    /// shown before it, so it goes; returns whether one did, for the pane to say
    /// so (it is announced once, with anything else the response cancelled). A
    /// crawl that runs or ran is not touched (A10).
    @discardableResult
    func responseArrived() -> Bool {
        dropQuestion(because: "The response changed")
    }

    /// Drops an open question for `reason` ("The response changed", "Web Studio
    /// moved to another window"), saying so; returns whether one was open.
    @discardableResult
    func dropQuestion(because reason: String) -> Bool {
        guard gate.invalidate() else { return false }
        proposal = nil
        notice = reason + ", so " + Self.droppedByResponse + "."
        return true
    }

    /// The yes: starts exactly the crawl the question showed — from its seed,
    /// within the limits chosen, clamped — once. Returns whether it started.
    @discardableResult
    func confirm(_ id: Int, limits: CrawlLimits, settings: AppSettings) -> Bool {
        guard !crawler.isActive, let approved = gate.confirm(id) else { return false }
        proposal = nil
        guard approved.refusal == nil else { return false }
        let chosen = limits.clamped()
        settings.httpCrawlPages = chosen.maxPages
        settings.httpCrawlDepth = chosen.maxDepth
        settings.httpCrawlDelay = chosen.delay
        notice = nil
        filter = ""
        selection = []
        seed = approved.seed
        let start = approved.seed
        crawler.start(
            page: start.page, pageURL: start.pageURL, status: start.status, bytes: start.bytes,
            milliseconds: start.milliseconds, limits: chosen, settings: settings
        )
        return true
    }

    // MARK: The crawl

    func stop() {
        crawler.stop()
    }

    /// Forgets the crawl. Only when none is running: a running crawl is stopped
    /// first, with Stop, so nothing is left fetching for results no one sees.
    @discardableResult
    func clear() -> Bool {
        guard !crawler.isActive else { return false }
        crawler.reset(keepingSite: nil)
        seed = nil
        notice = nil
        filter = ""
        selection = []
        return true
    }

    func dismissNotice() {
        notice = nil
    }
}
