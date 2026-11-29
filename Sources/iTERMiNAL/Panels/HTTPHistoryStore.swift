import Foundation

/// One request that was sent, kept for the history list and for loading
/// back into the builder.
///
/// Deliberately slim: no response headers or body, and no record of which
/// values (if any) came from a saved collection's `{{variable}}` — that
/// redaction scheme arrives with collections themselves. What *is* kept
/// here — the request's own headers and body — is run through
/// `SecretRedactor` before `HTTPHistoryStore.append` ever writes it, the
/// same way `ContextSanitizer` redacts before the AI assistant's path sends
/// anything anywhere. The in-session builder and response view still show
/// the real, unredacted values; only the persisted copy is masked.
struct HTTPHistoryEntry: Codable, Identifiable, Equatable {
    var id: UUID
    var sentAt: Date
    var method: String
    var url: String
    var headers: [HTTPHeaderField]
    var body: String?
    var statusCode: Int?
    var errorDescription: String?
    /// Kept through pruning and a Clear History until it is unpinned. Optional,
    /// so files written before pinning existed still decode.
    var pinned: Bool?

    var isPinned: Bool { pinned == true }
}

/// Keeps sent requests on disk as small, individual files, the way
/// `TranscriptStore` keeps closed-session transcripts — one file per entry,
/// not one growing array in one file, so a single bad write can't corrupt
/// the whole history.
///
/// Excluded from the exported workspace archive, for the same reason
/// `TranscriptStore` gives for terminal transcripts: this is the least
/// predictable content in the app. A typed header or body can hold anything
/// a person pastes, redaction is best-effort, and none of that belongs in a
/// file meant to be shared.
enum HTTPHistoryStore {
    /// Plenty for a useful history list without growing without bound.
    static let maxEntries = 200

    /// One subdirectory per pane, named by that pane's stable history ID —
    /// without this, every `HTTPClientModel` read and wrote the same flat
    /// directory, so opening a second pane showed the first one's requests,
    /// and clearing history in either one cleared both.
    ///
    /// A `var` for the checks, which point it at a folder of their own.
    static var rootDirectory: URL = {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        return base
            .appendingPathComponent("iTERMiNAL", isDirectory: true)
            .appendingPathComponent("HTTPHistory", isDirectory: true)
    }()

    /// A pinned entry's file says so in its name, so pruning and clearing can
    /// spare it without decoding every file in the folder.
    private static let pinnedSuffix = ".pinned.json"

    private static func fileName(for id: UUID, pinned: Bool) -> String {
        id.uuidString + (pinned ? pinnedSuffix : ".json")
    }

    private static func isPinnedFile(_ url: URL) -> Bool {
        url.lastPathComponent.hasSuffix(pinnedSuffix)
    }

    /// Only names the directory. Creating it here made every pane — including
    /// every one that never sent anything — leave an empty folder behind just
    /// by being opened; `append` creates it when there is something to put in
    /// it.
    private static func directory(for scope: UUID) -> URL {
        rootDirectory.appendingPathComponent(scope.uuidString, isDirectory: true)
    }

    /// Redacts the request's own URL, headers, and body, then writes one
    /// new file into `scope`'s own directory, then prunes that directory
    /// down to `maxEntries` — oldest first, by modification date, not by
    /// trying to parse every file's own timestamp.
    static func append(_ entry: HTTPHistoryEntry, scope: UUID) {
        write(entry, scope: scope)
        prune(in: directory(for: scope))
    }

    /// What is written for `entry`: the same request with its credentials masked.
    /// Masking what is already masked changes nothing, so an entry that was
    /// loaded back from disk can be written again.
    static func redacted(_ entry: HTTPHistoryEntry) -> HTTPHistoryEntry {
        var redacted = entry
        redacted.url = HTTPRedaction.redactedURL(entry.url)
        redacted.headers = entry.headers.map {
            HTTPHeaderField(
                id: $0.id, name: $0.name,
                value: HTTPRedaction.redactedHeaderValue(name: $0.name, value: $0.value),
                isEnabled: $0.isEnabled
            )
        }
        redacted.body = entry.body.map(SecretRedactor.redact)
        return redacted
    }

    private static func write(_ entry: HTTPHistoryEntry, scope: UUID) {
        let redacted = redacted(entry)
        let directory = directory(for: scope)
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        guard let data = try? JSONEncoder.httpHistory.encode(redacted) else { return }
        let fileURL = directory.appendingPathComponent(fileName(for: redacted.id, pinned: redacted.isPinned))
        try? data.write(to: fileURL, options: [.atomic])
        try? FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: fileURL.path)
    }

    /// Pins or unpins `entry`, whose `pinned` the caller has already set: it is
    /// written under the name that goes with it, and the other name is removed.
    static func setPinned(_ entry: HTTPHistoryEntry, scope: UUID) {
        let directory = directory(for: scope)
        try? FileManager.default.removeItem(at: directory.appendingPathComponent(fileName(for: entry.id, pinned: !entry.isPinned)))
        write(entry, scope: scope)
    }

    /// One entry gone, pinned or not.
    static func remove(id: UUID, scope: UUID) {
        let directory = directory(for: scope)
        for pinned in [false, true] {
            try? FileManager.default.removeItem(at: directory.appendingPathComponent(fileName(for: id, pinned: pinned)))
        }
    }

    /// Every entry saved for `scope`, newest first.
    static func loadAll(scope: UUID) -> [HTTPHistoryEntry] {
        let directory = directory(for: scope)
        let files = (try? FileManager.default.contentsOfDirectory(
            at: directory,
            includingPropertiesForKeys: [.contentModificationDateKey]
        )) ?? []
        let entries = files.compactMap { file -> HTTPHistoryEntry? in
            guard let data = try? Data(contentsOf: file) else { return nil }
            return try? JSONDecoder.httpHistory.decode(HTTPHistoryEntry.self, from: data)
        }
        return entries.sorted { $0.sentAt > $1.sentAt }
    }

    /// Everything for `scope`, or with `keepingPinned` everything but what was
    /// pinned.
    static func clear(scope: UUID, keepingPinned: Bool = false) {
        let directory = directory(for: scope)
        let files = (try? FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)) ?? []
        for file in files where !(keepingPinned && isPinnedFile(file)) {
            try? FileManager.default.removeItem(at: file)
        }
    }

    /// Removes the history of every pane that isn't in `ids`: panes closed
    /// since the last launch, an import that replaced the layout, a previous
    /// launch's side panel, and the flat files the pre-scoping layout left
    /// directly under the root. A closed pane's history is unreachable —
    /// nothing in the UI can name it again — so keeping it would only be
    /// keeping a (redacted, best-effort) record of requests on disk for no
    /// one.
    static func pruneAll(keeping ids: Set<UUID>) {
        let items = (try? FileManager.default.contentsOfDirectory(
            at: rootDirectory,
            includingPropertiesForKeys: nil
        )) ?? []
        for item in items {
            guard let id = UUID(uuidString: item.lastPathComponent), ids.contains(id) else {
                try? FileManager.default.removeItem(at: item)
                continue
            }
        }
    }

    /// Drops the oldest files once there are more than `maxEntries`, by
    /// each file's own modification date — cheaper than decoding every file
    /// just to read its `sentAt`, and just as correct, since `append`
    /// writes a fresh file for every new entry.
    private static func prune(in directory: URL) {
        // Pinned entries are not counted and never dropped: pinning is how a
        // request is kept past the limit.
        let files = ((try? FileManager.default.contentsOfDirectory(
            at: directory,
            includingPropertiesForKeys: [.contentModificationDateKey]
        )) ?? []).filter { !isPinnedFile($0) }
        guard files.count > maxEntries else { return }
        let sorted = files.sorted { lhs, rhs in
            let lhsDate = (try? lhs.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate ?? .distantPast
            let rhsDate = (try? rhs.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate ?? .distantPast
            return lhsDate < rhsDate
        }
        for file in sorted.prefix(sorted.count - maxEntries) {
            try? FileManager.default.removeItem(at: file)
        }
    }
}

/// The history list as the sidebar shows it, apart from the sidebar: what a
/// search finds, what order it is in, how old a row says it is, and what is
/// dropped when there are too many.
enum HTTPHistoryList {
    /// Every word of `query` is somewhere in the method, the address, the
    /// status or the error, in any case — `post 404 api` finds the failed
    /// POSTs to a path with `api` in it.
    static func matches(_ entry: HTTPHistoryEntry, query: String) -> Bool {
        let terms = query.lowercased().split(whereSeparator: \.isWhitespace)
        guard !terms.isEmpty else { return true }
        let text = [entry.method, entry.url, entry.statusCode.map(String.init) ?? "", entry.errorDescription ?? ""]
            .joined(separator: " ")
            .lowercased()
        return terms.allSatisfy { text.contains($0) }
    }

    /// What the list shows for `query`: pinned entries first, then the rest,
    /// each newest first.
    static func visible(_ entries: [HTTPHistoryEntry], query: String) -> [HTTPHistoryEntry] {
        let found = entries.filter { matches($0, query: query) }
        func newestFirst(_ lhs: HTTPHistoryEntry, _ rhs: HTTPHistoryEntry) -> Bool { lhs.sentAt > rhs.sentAt }
        return found.filter(\.isPinned).sorted(by: newestFirst) + found.filter { !$0.isPinned }.sorted(by: newestFirst)
    }

    /// `entries` with the oldest of the unpinned ones dropped until `limit` are
    /// left. Pinned entries do not count towards it and are never dropped.
    static func trimmed(_ entries: [HTTPHistoryEntry], limit: Int) -> [HTTPHistoryEntry] {
        let unpinned = entries.filter { !$0.isPinned }
        guard unpinned.count > limit else { return entries }
        let doomed = Set(unpinned.sorted { $0.sentAt < $1.sentAt }.prefix(unpinned.count - limit).map(\.id))
        return entries.filter { !doomed.contains($0.id) }
    }

    /// How long ago a row was sent, in a few characters: `now`, `5m`, `3h`,
    /// `2d`, and after a week the date. The list is not redrawn as time passes,
    /// so it is as old as the last change to it.
    static func ageLabel(
        for date: Date, now: Date = Date(),
        calendar: Calendar = .current, locale: Locale = .current
    ) -> String {
        let seconds = now.timeIntervalSince(date)
        if seconds < 60 { return "now" }
        if seconds < 3_600 { return "\(Int(seconds / 60))m" }
        if seconds < 86_400 { return "\(Int(seconds / 3_600))h" }
        if seconds < 7 * 86_400 { return "\(Int(seconds / 86_400))d" }
        let formatter = DateFormatter()
        formatter.locale = locale
        formatter.timeZone = calendar.timeZone
        formatter.setLocalizedDateFormatFromTemplate("MMMd")
        return formatter.string(from: date)
    }
}

private extension JSONEncoder {
    static let httpHistory: JSONEncoder = {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        return encoder
    }()
}

private extension JSONDecoder {
    static let httpHistory: JSONDecoder = {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return decoder
    }()
}
