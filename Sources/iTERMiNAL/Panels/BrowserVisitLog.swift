import Foundation
import WebKit

/// One page the built-in Browser finished loading, kept for the HTTP client's Browser visits list.
///
/// It is a record of the visit, not a copy of the page: WebKit does not hand the bytes it
/// received to the app, so clicking a visit asks the site for the page again, with the
/// Browser's own cookies and user agent, and the HTTP client shows what comes back.
struct BrowserVisit: Identifiable, Codable, Equatable {
    var id: UUID
    var visitedAt: Date
    var url: String
    var title: String
    /// The status the page was served with, when the Browser saw one.
    var statusCode: Int?
    /// What the Browser told the site it was. Nil is WebKit's own, which the app cannot read.
    var userAgent: String?
}

/// The pages the Browser has loaded, newest first, for every Browser tab at once.
///
/// Only web pages are kept (`http` and `https`): a local file or a blank tab has nothing to
/// fetch again. On disk the address is masked the way the HTTP history masks it, so a token
/// in a query string is never written out; in memory it is whole, so a page visited this
/// session can be fetched again exactly. Like the HTTP history it is left out of the exported
/// workspace archive, and Clear browsing data empties it too.
final class BrowserVisitLog: ObservableObject {
    static let shared = BrowserVisitLog()

    /// Plenty to look back over, without growing without bound.
    static let maxEntries = 200

    @Published private(set) var visits: [BrowserVisit]

    /// A `var` for the checks, which point it at a file of their own.
    static var fileURL: URL = {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        return base
            .appendingPathComponent("iTERMiNAL", isDirectory: true)
            .appendingPathComponent("BrowserVisits.json")
    }()

    private init() {
        if let data = try? Data(contentsOf: Self.fileURL),
           let saved = try? Self.decoder.decode([BrowserVisit].self, from: data) {
            visits = Array(saved.prefix(Self.maxEntries))
        } else {
            visits = []
        }
    }

    private static let decoder: JSONDecoder = {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return decoder
    }()

    private static let encoder: JSONEncoder = {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        return encoder
    }()

    /// Notes a page that finished loading. Loading the same address again, straight after,
    /// is one visit that is newer, not two.
    func record(url: URL, title: String, statusCode: Int?, userAgent: String?, at date: Date = Date()) {
        guard let scheme = url.scheme?.lowercased(), scheme == "http" || scheme == "https" else { return }
        let address = url.absoluteString
        if let first = visits.first, first.url == address {
            visits[0].visitedAt = date
            if !title.isEmpty { visits[0].title = title }
            visits[0].statusCode = statusCode ?? first.statusCode
            visits[0].userAgent = userAgent
        } else {
            visits.insert(
                BrowserVisit(id: UUID(), visitedAt: date, url: address, title: title,
                             statusCode: statusCode, userAgent: userAgent),
                at: 0
            )
            if visits.count > Self.maxEntries { visits.removeLast(visits.count - Self.maxEntries) }
        }
        save()
    }

    func remove(_ visit: BrowserVisit) {
        visits.removeAll { $0.id == visit.id }
        save()
    }

    func clear() {
        visits = []
        save()
    }

    /// The visits that match what was typed: every word in the title or the address, whatever
    /// the case. Nothing typed is the whole list.
    static func visible(_ visits: [BrowserVisit], query: String) -> [BrowserVisit] {
        let words = query.lowercased().split(whereSeparator: \.isWhitespace).map(String.init)
        guard !words.isEmpty else { return visits }
        return visits.filter { visit in
            let haystack = (visit.title + " " + visit.url).lowercased()
            return words.allSatisfy { haystack.contains($0) }
        }
    }

    private func save() {
        let masked = visits.map { visit -> BrowserVisit in
            var copy = visit
            copy.url = HTTPRedaction.redactedURL(visit.url)
            return copy
        }
        guard let data = try? Self.encoder.encode(masked) else { return }
        let url = Self.fileURL
        try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? data.write(to: url, options: .atomic)
        try? FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: url.path)
    }

    // MARK: The Browser's cookies

    /// The `Cookie` header the Browser would send to `address`: the cookies in its data store
    /// that are for this host and path, not expired, and not secure-only on a plain address.
    /// Nil when there are none. Called from the main thread, as WebKit's cookie store requires.
    @MainActor
    static func cookieHeader(for address: String) async -> String? {
        guard let url = URL(string: address), let host = url.host?.lowercased() else { return nil }
        let cookies: [HTTPCookie] = await withCheckedContinuation { continuation in
            WKWebsiteDataStore.default().httpCookieStore.getAllCookies { continuation.resume(returning: $0) }
        }
        let now = Date()
        let path = url.path.isEmpty ? "/" : url.path
        let matching = cookies.filter { cookie in
            if let expires = cookie.expiresDate, expires < now { return false }
            if cookie.isSecure && url.scheme?.lowercased() != "https" { return false }
            let domain = cookie.domain.lowercased()
            let domainMatches = domain.hasPrefix(".")
                ? (host == String(domain.dropFirst()) || host.hasSuffix(domain))
                : host == domain
            return domainMatches && path.hasPrefix(cookie.path)
        }
        guard !matching.isEmpty else { return nil }
        return HTTPCookie.requestHeaderFields(with: matching)["Cookie"]
    }
}
