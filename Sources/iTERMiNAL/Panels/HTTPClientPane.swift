import SwiftUI
import AppKit
import Combine

/// Which half of the pane is showing: composing a request, or walking a
/// site's published paths from a command line.
enum HTTPPaneMode: String, CaseIterable {
    case request, explore, lookup
}

/// What the response area is showing: the body as it came, or the response read
/// into lists and tables.
enum HTTPResponseTab: String, CaseIterable {
    case body, extract
    /// How it came: protocol, TLS, timing, certificates, security headers.
    case connection
}

/// One request/response pane: the fields that make up a request, what came
/// back, and history of what was sent before. Used both as a split-pane
/// leaf and as the right-hand sliding panel — the same view, the same way
/// `FilePaneView` is reused in both places, since this panel (unlike
/// Browser's tabbed one) only ever holds one request at a time.
///
/// Nothing here runs anything on its own. A request is sent only from
/// `send(settings:)`, and that is only ever called in response to a
/// person's own action — pressing Return, ⌘Return, or choosing a history
/// row loads it into the fields but still waits for one of those.
/// Not `@MainActor`: like `BrowserModel`/`FileBrowserModel`, this is stored
/// in `PaneContent` and read synchronously from nonisolated code elsewhere
/// (`PaneNode.snapshot()`/`.restore()`, `APIRouter.describePanes`) — the
/// same reason neither of those two carries the annotation either. `send()`
/// pins its own continuation to the main actor instead, so the `@Published`
/// mutations that follow the network await still land on the main thread.
final class HTTPClientModel: ObservableObject, Identifiable {
    /// Also this pane's history scope — `HTTPHistoryStore` keys its on-disk
    /// directory by this value, so two panes never show or clear each
    /// other's requests. For a split-pane leaf this is persisted in
    /// `PaneSnapshot.http` and passed back into `init(id:)` on restore, so
    /// the pane's history survives a relaunch under the same scope. The
    /// side panel's single instance uses `sidePanelHistoryID`: its builder
    /// fields start empty each launch, but its history is kept, and a fixed
    /// ID means it doesn't leave a new directory behind every time.
    let id: UUID

    static let sidePanelHistoryID = UUID(uuidString: "6F0C5A0E-8B1D-4E55-9C47-3D2A1B7E9F10")!

    @Published var method: HTTPMethod = .get
    @Published var urlText: String = ""
    @Published var headerFields: [HTTPHeaderField] = [HTTPHeaderField(name: "", value: "")]
    @Published var bodyText: String = ""
    @Published var mode: HTTPPaneMode = .request
    @Published var responseTab: HTTPResponseTab = .body

    /// The command-line site explorer. Not part of what is saved with a
    /// layout: a map is rebuilt by asking, never by reopening the app.
    let explorer = SiteExplorerModel()

    /// The Lookup tab: names, addresses and, if allowed, where an address is.
    /// Rebuilt by asking, like the explorer.
    let lookup = IPLookupModel()
    let networkInspector = NetworkInspectorModel()

    /// The response read into lists, tables and queries (the Extract tab).
    /// Like the explorer, it is rebuilt by asking and is not saved with a layout.
    let extraction = PageExtractionModel()

    @Published private(set) var isSending = false
    @Published private(set) var lastResponse: HTTPResponseSummary?
    @Published private(set) var responseComparison = HTTPResponseComparison()

    func setComparisonResponse(_ side: HTTPResponseComparison.Side, useLast: Bool) {
        if useLast {
            guard let lastResponse, !isSending else { return }
            responseComparison.set(lastResponse, at: side)
        } else {
            responseComparison.set(nil, at: side)
        }
    }

    /// `lastResponse`'s body, decoded and pretty-printed once when it arrives.
    /// Formatting inside the response view's body re-parsed up to a 10 MB
    /// JSON document on every redraw — and every keystroke in the URL or body
    /// field redraws it, because the view observes this same model.
    @Published private(set) var lastFormatted: HTTPResponseFormatter.FormattedBody?
    @Published private(set) var lastError: HTTPClientError?
    /// The address the last response was asked of, as it was in the field: what a
    /// redirect is told against, since `lastResponse` only knows where it ended up.
    @Published private(set) var lastRequestedURL: String?
    @Published private(set) var history: [HTTPHistoryEntry]
    /// A line under the toolbar until it is dismissed: a cURL command was loaded,
    /// or a draft that was restored left something out.
    @Published var builderNote: String?

    // MARK: Collections

    /// A request as a `.http` file holds it, for telling whether the builder
    /// still says what was opened or saved.
    struct Snapshot: Equatable {
        var method: String
        var url: String
        var headers: [HTTPFile.Request.Header]
        var body: String?
    }

    /// The request open from a collection: which file, where in it, and what it
    /// said when it was opened or last saved.
    struct OpenedRequest: Equatable {
        let file: URL
        var index: Int
        var name: String?
        var snapshot: Snapshot
    }

    @Published private(set) var opened: OpenedRequest?
    /// The collection whose chosen environment fills in `{{variables}}`: the one
    /// the open request came from, or one chosen in the toolbar.
    @Published var collectionID: UUID?
    /// The latest response of each named request, by file and name, for
    /// `{{name.response…}}`. In memory only, and only for this pane.
    private var chainResponses: [String: HTTPTemplate.StoredResponse] = [:]

    /// How much of a body is turned into on-screen text. Separate from
    /// `settings.httpMaxResponseBytes`, the real download-abort cap enforced
    /// upstream in the networking layer — this one only bounds the rendered
    /// string.
    static let maxRenderedCharacters = 200_000

    private let executor = HTTPRequestExecutor()
    private var sendTask: Task<Void, Never>?
    private var draftSaver: AnyCancellable?
    /// What the draft was last written as, so a change that comes to nothing
    /// writes nothing. Touched only on `draftQueue`.
    private var lastSavedDraft: HTTPDraft?
    private let draftQueue = DispatchQueue(label: "iTERMiNAL.HTTPDraft", qos: .utility)
    /// The file the last "Open in #HEX" wrote, removed when the next one is.
    private var bytesFile: URL?

    init(id: UUID = UUID()) {
        self.id = id
        history = HTTPHistoryStore.loadAll(scope: id)
        // A `get` typed at the explorer's prompt is a request this pane sent,
        // so it goes through the same history and event as any other.
        explorer.recordRequest = { [weak self] spec, statusCode, errorDescription in
            self?.recordHistory(spec: spec, statusCode: statusCode, errorDescription: errorDescription)
        }
        explorer.loadIntoBuilder = { [weak self] url in
            guard let self else { return }
            self.opened = nil
            self.method = .get
            self.urlText = url
            self.mode = .request
        }
        extraction.openInBrowser = { address in
            WorkspaceStore.shared.openLinkFromTerminal(address)
        }
        // A row's Load as Request / Fetch: the one way from a page's links to the
        // next page, and a person's click each time.
        extraction.loadRequest = { [weak self] address, send in
            guard let self else { return }
            self.opened = nil
            self.method = .get
            self.urlText = address
            self.mode = .request
            if send { self.send(settings: AppSettings.shared) }
        }
        restoreDraft()
        startSavingDraft()
    }

    // MARK: Draft

    /// Puts back what was being built when the app last closed. A restored layout
    /// sets the address itself afterwards, so this only fills the address in when
    /// nothing else has.
    private func restoreDraft() {
        guard let draft = HTTPDraftStore.load(scope: id) else { return }
        method = HTTPMethod.custom(from: draft.method) ?? .get
        if urlText.isEmpty, let url = draft.url { urlText = url }
        headerFields = draft.headers.isEmpty ? [HTTPHeaderField(name: "", value: "")] : draft.headers
        bodyText = draft.body
        if draft.leftOut {
            builderNote = "Parts of this request weren't kept when the app closed: values that look like secrets, "
                + "or a very large body. Header rows that lost a value are switched off — fill them in and switch them on."
        }
    }

    /// Writes the draft a second after the last change to the pane, off the main
    /// thread. Any published change wakes this; the write is skipped when what
    /// would be written is what already was.
    private func startSavingDraft() {
        draftSaver = objectWillChange
            .debounce(for: .seconds(1), scheduler: DispatchQueue.main)
            .sink { [weak self] _ in self?.saveDraft() }
    }

    private func saveDraft() {
        let (method, url, headers, body, scope) = (self.method, urlText, headerFields, bodyText, id)
        draftQueue.async { [weak self] in
            let draft = HTTPDraftStore.prepared(method: method, url: url, headers: headers, body: body)
            guard draft != self?.lastSavedDraft else { return }
            self?.lastSavedDraft = draft
            HTTPDraftStore.save(draft, scope: scope)
        }
    }

    /// Builds a request from the current fields and sends it, replacing any
    /// send already in flight from this pane — there is only ever one
    /// outstanding request per pane, matching how the toolbar only ever
    /// shows one Send/Cancel control.
    func send(settings: AppSettings) {
        sendTask?.cancel()
        guard let (spec, recorded) = prepared() else { return }
        let responseKey = opened.flatMap { opened in opened.name.map { Self.chainKey(opened.file, $0) } }
        isSending = true
        lastError = nil
        sendTask = Task { @MainActor [weak self] in
            guard let self else { return }
            do {
                let response = try await self.executor.execute(spec, settings: settings)
                // Off the main actor: pretty-printing a large body takes
                // long enough to be felt, and `HTTPResponseFormatter` is
                // plain Foundation with no shared state.
                let contentType = response.headers.first { $0.name.lowercased() == "content-type" }?.value
                let formatted = await Task.detached(priority: .userInitiated) {
                    HTTPResponseFormatter.format(
                        response.body,
                        contentType: contentType,
                        maxCharacters: HTTPClientModel.maxRenderedCharacters
                    )
                }.value
                guard !Task.isCancelled else { return }
                self.lastRequestedURL = spec.url
                self.lastResponse = response
                self.networkInspector.recordHTTP(response)
                self.lastFormatted = formatted
                self.extraction.attach(response)
                // A page fetched here counts as one the person fetched: if it
                // is on the site being explored, its links join the map.
                self.explorer.recordDiscovered(from: response, settings: settings)
                if let responseKey {
                    self.chainResponses[responseKey] = HTTPTemplate.StoredResponse(
                        host: URLComponents(string: spec.url)?.host?.lowercased() ?? "",
                        headers: response.headers,
                        body: response.body
                    )
                }
                self.recordHistory(spec: recorded, statusCode: response.statusCode, errorDescription: nil)
            } catch is CancellationError {
                return
            } catch {
                guard !Task.isCancelled else { return }
                let clientError = (error as? HTTPClientError) ?? .transport(error.localizedDescription)
                self.lastError = clientError
                self.networkInspector.recordHTTPFailure()
                self.recordHistory(spec: recorded, statusCode: nil, errorDescription: clientError.errorDescription)
            }
            self.isSending = false
        }
    }

    /// The request as the builder holds it, before any variable is filled in.
    private var builderSpec: HTTPRequestSpec {
        HTTPRequestSpec(
            method: method,
            url: urlText,
            headers: HTTPHeaderField.sendable(headerFields),
            body: HTTPMethod.bodylessByConvention.contains(method) ? nil : bodyText
        )
    }

    /// What to send, and what may be kept of it. A request with no `{{…}}` in it
    /// is sent exactly as typed and kept as it always was. One with variables is
    /// filled in from its collection, and kept with each secret written back as
    /// its `{{name}}` — or not sent at all, with the reason, when a name has no
    /// value or a secret would go to a host not its own.
    private func prepared() -> (send: HTTPRequestSpec, keep: HTTPRequestSpec)? {
        let raw = builderSpec
        var spec = raw
        var keep = raw
        if HTTPTemplate.hasVariables(raw) {
            let collections = HTTPCollections.shared
            let file = opened.flatMap { opened in
                collections.collection(containing: opened.file)?.files.first { $0.url == opened.file }?.content
            }
            let context = collections.context(collection: collectionID, file: file, responses: chainResponsesForOpenedFile)
            switch HTTPTemplate.resolve(raw, context) {
            case .failure(let list):
                builderNote = "Not sent. " + list.problems.map(\.description).joined(separator: " ")
                return nil
            case .success(let resolved):
                spec = resolved.spec
                keep = resolved.masked
            }
        }
        // `< ./file` sends a file beside the collection's `.http` file. Only a
        // text file, and only one inside the collection's folder.
        if let body = spec.body, let reference = Self.bodyFileReference(body) {
            guard let folder = opened?.file.deletingLastPathComponent() else {
                builderNote = "Not sent. A body read from a file (< \(reference)) needs the request to be open from a collection."
                return nil
            }
            guard let url = HTTPFile.bodyFileURL(reference, in: folder) else {
                builderNote = "Not sent. \(reference) is outside the collection's folder, so it is not read."
                return nil
            }
            guard let size = (try? url.resourceValues(forKeys: [.fileSizeKey]))?.fileSize, size <= Self.maxBodyFileBytes,
                  let data = try? Data(contentsOf: url), let text = String(data: data, encoding: .utf8) else {
                builderNote = "Not sent. Only a text file of up to 1 MB can be sent as a body: \(reference)."
                return nil
            }
            spec.body = text
        }
        return (spec, keep)
    }

    static let maxBodyFileBytes = 1_000_000

    /// The path in a body that is only `< path`.
    static func bodyFileReference(_ body: String) -> String? {
        let trimmed = body.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.hasPrefix("< "), !trimmed.contains("\n") else { return nil }
        let path = trimmed.dropFirst(2).trimmingCharacters(in: .whitespaces)
        return path.isEmpty ? nil : path
    }

    private static func chainKey(_ file: URL, _ name: String) -> String {
        file.standardizedFileURL.path + "\u{0}" + name
    }

    private var chainResponsesForOpenedFile: [String: HTTPTemplate.StoredResponse] {
        guard let file = opened?.file else { return [:] }
        let prefix = file.standardizedFileURL.path + "\u{0}"
        var out: [String: HTTPTemplate.StoredResponse] = [:]
        for (key, value) in chainResponses where key.hasPrefix(prefix) {
            out[String(key.dropFirst(prefix.count))] = value
        }
        return out
    }

    /// "Copy as cURL": as written, with `{{…}}` left in, or filled in — secrets
    /// and all, which is said, because the clipboard is where they leak from.
    func curlCommand(filledIn: Bool) -> String? {
        guard filledIn else { return HTTPMessage.curlCommand(for: builderSpec) }
        let note = builderNote
        guard let (spec, _) = prepared() else { return nil }
        builderNote = note
        if HTTPTemplate.hasVariables(builderSpec) {
            builderNote = "Copied with its variables filled in. Anything secret in it is on the clipboard as it is."
        }
        return HTTPMessage.curlCommand(for: spec)
    }

    /// "Copy as Code": the request "Copy as cURL" gives, as code in `language`,
    /// as written or filled in — which is said in the same way.
    func codeSnippet(_ language: HTTPCodeExport.Language, filledIn: Bool) -> String? {
        guard filledIn else { return HTTPCodeExport.code(for: builderSpec, in: language) }
        let note = builderNote
        guard let (spec, _) = prepared() else { return nil }
        builderNote = note
        if HTTPTemplate.hasVariables(builderSpec) {
            builderNote = "Copied with its variables filled in. Anything secret in it is on the clipboard as it is."
        }
        return HTTPCodeExport.code(for: spec, in: language)
    }

    // MARK: Collections

    /// The builder as a `.http` file would hold it. Rows switched off are left
    /// out: a `.http` file has no way to say a header is off.
    var snapshot: Snapshot {
        let spec = builderSpec
        let body = spec.body.flatMap { $0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? nil : $0 }
        return Snapshot(
            method: spec.method.rawValue,
            url: spec.url,
            headers: spec.headers.map { HTTPFile.Request.Header(name: $0.name, value: $0.value) },
            body: body
        )
    }

    /// Whether the builder no longer says what the open request's file says.
    var openedIsEdited: Bool {
        guard let opened else { return false }
        return opened.snapshot != snapshot
    }

    /// Puts a request from a collection in the builder. Nothing is sent.
    func open(_ request: HTTPFile.Request, index: Int, file: URL, collection: UUID) {
        method = HTTPMethod.custom(from: request.method) ?? .get
        urlText = request.url
        headerFields = request.headers.isEmpty
            ? [HTTPHeaderField(name: "", value: "")]
            : request.headers.map { HTTPHeaderField(name: $0.name, value: $0.value) }
        bodyText = request.body ?? ""
        collectionID = collection
        mode = .request
        opened = OpenedRequest(file: file, index: index, name: request.name, snapshot: snapshot)
        builderNote = request.notes.isEmpty ? nil
            : "This request has " + request.notes.joined(separator: ", and ") + ". It stays in the file as it is."
    }

    /// Lets go of the open request, leaving the builder as it is.
    func closeOpened() {
        opened = nil
    }

    /// ⌘S: writes the builder back over the open request, changing only its lines
    /// in the file.
    func saveOpened() {
        guard let opened else {
            builderNote = "This request isn't in a collection yet. Choose Save to Collection… to put it in one."
            return
        }
        guard let data = try? Data(contentsOf: opened.file), let text = String(data: data, encoding: .utf8) else {
            builderNote = "Couldn't read \(opened.file.lastPathComponent) to save into it."
            return
        }
        let file = HTTPFile(text: text)
        // The same place, if it is still the same request; else by its name.
        let index: Int?
        if file.requests.indices.contains(opened.index), file.requests[opened.index].name == opened.name {
            index = opened.index
        } else if let name = opened.name {
            index = file.requests.firstIndex { $0.name == name }
        } else {
            index = nil
        }
        guard let index else {
            builderNote = "\(opened.file.lastPathComponent) changed since this request was opened, and it isn't there any more. Save to Collection… puts it in as a new one."
            return
        }
        let now = snapshot
        let updated = file.replacing(index, name: opened.name, method: now.method, url: now.url, headers: now.headers, body: now.body)
        do {
            try HTTPCollections.shared.write(updated, to: opened.file)
            self.opened = OpenedRequest(file: opened.file, index: index, name: opened.name, snapshot: now)
            builderNote = headerFields.contains(where: { !$0.isEnabled && !$0.name.isEmpty })
                ? "Saved. Header rows that are switched off weren't written: a .http file has no way to keep one switched off."
                : nil
        } catch {
            builderNote = "Couldn't save: \(error.localizedDescription)"
        }
    }

    /// Adds the builder's request to the end of `file` — a new file if it is not
    /// there yet — and opens it from there.
    func save(as name: String, into file: URL) {
        let existing = (try? Data(contentsOf: file)).flatMap { String(data: $0, encoding: .utf8) } ?? ""
        let now = snapshot
        let trimmed = name.trimmingCharacters(in: .whitespaces)
        let updated = HTTPFile(text: existing).appending(
            name: trimmed.isEmpty ? nil : trimmed, method: now.method, url: now.url, headers: now.headers, body: now.body
        )
        do {
            try HTTPCollections.shared.write(updated, to: file)
            collectionID = HTTPCollections.shared.collection(containing: file)?.id ?? collectionID
            opened = OpenedRequest(file: file, index: updated.requests.count - 1, name: trimmed.isEmpty ? nil : trimmed, snapshot: now)
            builderNote = nil
        } catch {
            builderNote = "Couldn't save: \(error.localizedDescription)"
        }
    }

    /// Takes a request out of its file. The caller has asked first.
    func delete(_ request: HTTPFile.Request, index: Int, file: URL) {
        guard let data = try? Data(contentsOf: file), let text = String(data: data, encoding: .utf8) else { return }
        let current = HTTPFile(text: text)
        guard current.requests.indices.contains(index), current.requests[index].name == request.name,
              current.requests[index].url == request.url else {
            builderNote = "\(file.lastPathComponent) changed since it was listed. Nothing was deleted."
            HTTPCollections.shared.reload()
            return
        }
        do {
            try HTTPCollections.shared.write(current.removing(index), to: file)
            if opened?.file == file { opened = nil }
        } catch {
            builderNote = "Couldn't delete: \(error.localizedDescription)"
        }
    }

    /// The "Map" button beside the address: switch to Explore and map the
    /// site that address is on, the same as typing `open <address>` there.
    /// Nothing is sent until this is pressed — Send still sends one request.
    func mapSite(settings: AppSettings) {
        mode = .explore
        explorer.mapSite(urlText, settings: settings)
    }

    func cancelInFlightRequest() {
        sendTask?.cancel()
        sendTask = nil
        isSending = false
    }

    /// Puts a history entry's request back into the builder fields without
    /// sending it — load, don't run, the same shape every suggestion
    /// surface in this app already follows.
    func loadFromHistory(_ entry: HTTPHistoryEntry) {
        opened = nil
        method = HTTPMethod(entry.method)
        urlText = entry.url
        headerFields = entry.headers.isEmpty ? [HTTPHeaderField(name: "", value: "")] : entry.headers
        bodyText = entry.body ?? ""
    }

    /// Clears what is not pinned: a pin is how a request is kept.
    func clearHistory() {
        history = history.filter(\.isPinned)
        HTTPHistoryStore.clear(scope: id, keepingPinned: true)
    }

    func deleteHistory(_ entry: HTTPHistoryEntry) {
        history.removeAll { $0.id == entry.id }
        HTTPHistoryStore.remove(id: entry.id, scope: id)
    }

    func togglePin(_ entry: HTTPHistoryEntry) {
        guard let index = history.firstIndex(where: { $0.id == entry.id }) else { return }
        history[index].pinned = history[index].isPinned ? nil : true
        HTTPHistoryStore.setPinned(history[index], scope: id)
    }

    /// Dismisses the error shown in place of a response.
    func clearError() {
        lastError = nil
    }

    // MARK: cURL

    /// Every change to the address field comes through here. Several characters
    /// arriving at once is a paste, and a paste that starts as a curl command is
    /// loaded as one — typing `curl` a letter at a time never is.
    func noteAddressEdit(from old: String, to new: String) {
        guard new.count - old.count > 8, CurlImport.looksLikeCurl(new) else { return }
        loadCurl(new)
    }

    /// Fills the builder from a curl command. Nothing is sent: the person looks at
    /// what was read, and sends it.
    func loadCurl(_ text: String) {
        guard let imported = CurlImport.parse(text) else {
            builderNote = "That looks like a cURL command, but no address could be read from it."
            return
        }
        opened = nil
        method = imported.spec.method
        urlText = imported.spec.url
        headerFields = imported.spec.headers.isEmpty ? [HTTPHeaderField(name: "", value: "")] : imported.spec.headers
        bodyText = imported.spec.body ?? ""
        mode = .request
        var note = "Loaded from a cURL command. Nothing was sent."
        if !imported.notApplied.isEmpty { note += " Not applied: " + imported.notApplied.joined(separator: "; ") + "." }
        builderNote = note
    }

    /// A page the Browser loaded, fetched again and shown: a GET of its address with the user
    /// agent the Browser used and the cookies it holds for that address. Both go into the
    /// builder as headers, so what was sent is there to read and to change. The cookies are
    /// masked in history like any other credential.
    func loadBrowserVisit(_ visit: BrowserVisit, settings: AppSettings, sendCookies: Bool) {
        Task { @MainActor [weak self] in
            guard let self else { return }
            // Left out unless asked for: a cookie ties the request to whoever is signed in.
            let cookie = sendCookies ? await BrowserVisitLog.cookieHeader(for: visit.url) : nil
            var fields: [HTTPHeaderField] = []
            if let agent = visit.userAgent { fields.append(HTTPHeaderField(name: "User-Agent", value: agent)) }
            if let cookie { fields.append(HTTPHeaderField(name: "Cookie", value: cookie)) }
            self.opened = nil
            self.method = .get
            self.urlText = visit.url
            self.headerFields = fields.isEmpty ? [HTTPHeaderField(name: "", value: "")] : fields
            self.bodyText = ""
            self.mode = .request
            self.responseTab = .body
            let identity = sendCookies ? "the Browser's cookies and user agent" : "the Browser's user agent and no cookies"
            self.builderNote = "Fetched again, with \(identity). This is the page as the site returns it now, which may differ from what the Browser showed."
            self.send(settings: settings)
        }
    }

    /// A request the Browser's page made, loaded into the builder. Nothing is sent.
    func loadNetworkEntry(_ entry: NetworkEntry) {
        let spec = entry.requestSpec
        opened = nil
        method = spec.method
        urlText = spec.url
        headerFields = spec.headers.isEmpty ? [HTTPHeaderField(name: "", value: "")] : spec.headers
        bodyText = spec.body ?? ""
        mode = .request
        responseTab = .body
        var note = "Loaded from the Browser's Network list. Nothing was sent."
        if entry.source == .navigation {
            note += " WebKit does not tell the app what it sent for a page, so no request headers were available."
        }
        builderNote = note
    }

    /// A plain GET of an address, ready to send. Nothing is sent.
    func loadURL(_ url: String) {
        opened = nil
        method = .get
        urlText = url
        headerFields = [HTTPHeaderField(name: "", value: "")]
        bodyText = ""
        mode = .request
        builderNote = nil
    }

    /// "Paste cURL" in the menu: the clipboard, read as a command.
    func pasteCurl() {
        guard let text = NSPasteboard.general.string(forType: .string), CurlImport.looksLikeCurl(text) else {
            builderNote = "The clipboard doesn't hold a cURL command."
            return
        }
        loadCurl(text)
    }

    // MARK: Bytes

    /// Shows the last response's bytes in the #HEX panel. The panel opens files,
    /// so the body is written to one first: private to this user, and replaced by
    /// the next one this pane writes.
    func openResponseInBytes() {
        guard let body = lastResponse?.body, !body.isEmpty else { return }
        if let old = bytesFile { try? FileManager.default.removeItem(at: old) }
        let file = FileManager.default.temporaryDirectory.appendingPathComponent("iTERMiNAL-response-\(UUID().uuidString).bin")
        do {
            try body.write(to: file, options: .atomic)
            try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: file.path)
        } catch {
            builderNote = "The response couldn't be written out to open in #HEX: \(error.localizedDescription)"
            return
        }
        bytesFile = file
        WorkspaceStore.shared.openInBytes(path: file.path)
    }

    private func recordHistory(spec: HTTPRequestSpec, statusCode: Int?, errorDescription: String?) {
        let entry = HTTPHistoryEntry(
            id: UUID(),
            sentAt: Date(),
            method: spec.method.rawValue,
            url: spec.url,
            headers: spec.headers,
            body: spec.body,
            statusCode: statusCode,
            errorDescription: errorDescription
        )
        history.insert(entry, at: 0)
        // The store prunes its own on-disk copy to this same limit — this
        // keeps the in-memory list, which `append` never trims, from
        // growing without bound for as long as the pane stays open. Pinned
        // entries are not counted, and never dropped.
        history = HTTPHistoryList.trimmed(history, limit: HTTPHistoryStore.maxEntries)
        HTTPHistoryStore.append(entry, scope: id)

        // Built as two separately-optional keys, not one boxed as `Any` —
        // a present-but-nil value isn't how this app's other API events
        // represent "no value", and would depend on JSONSerialization
        // handling a boxed Optional the same way on every platform rather
        // than just the one this was checked on.
        // The URL goes out redacted, the same as it is written to history:
        // an API subscriber has no more business seeing `?code=…` or
        // `user:password@` than the history file does.
        var eventData: [String: Any] = [
            "pane": id.uuidString,
            "method": spec.method.rawValue,
            "url": HTTPRedaction.redactedURL(spec.url),
        ]
        if let statusCode { eventData["status"] = statusCode }
        if let errorDescription { eventData["error"] = errorDescription }
        EventBus.shared.publish(APIEvent("http.sent", eventData))
    }
}

/// The pane itself: a toolbar (method, URL, Send/Cancel, overflow), then
/// history beside a stacked request builder and response view. Used
/// directly for both a split-pane leaf and the right-hand sliding panel —
/// this one, unlike Browser's, only ever holds one request at a time, so
/// there is no separate tabbed wrapper the way `BrowserPanelView` needs.
struct HTTPClientPaneView: View {
    @ObservedObject var model: HTTPClientModel
    @EnvironmentObject private var settings: AppSettings
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.appThemeID) private var appThemeID
    @FocusState private var urlFieldFocused: Bool
    /// "auto" shows the history when the pane is wide enough for it and the
    /// builder both, and "shown" or "hidden" is a choice made with its button.
    /// Kept across launches, and shared by every pane.
    @AppStorage("httpHistoryPlacement") private var historyPlacement = "auto"
    @State private var customMethodOpen = false
    @State private var customMethodText = ""
    @State private var savingToCollection = false
    @State private var editingEnvironments = false
    @State private var comparingResponses = false

    /// Under this the history is left out unless it was asked for: at the
    /// right-hand panel's narrowest it would take most of the room the request has.
    private static let historyMinimumPaneWidth: CGFloat = 560

    private func showsHistory(width: CGFloat) -> Bool {
        switch historyPlacement {
        case "shown": return true
        case "hidden": return false
        default: return width >= Self.historyMinimumPaneWidth
        }
    }

    var body: some View {
        let theme = Theme.current(for: colorScheme, themeID: appThemeID)
        VStack(spacing: 0) {
            modeBar(theme: theme)
            FadedDivider()
            switch model.mode {
            case .request:
                GeometryReader { proxy in
                    let historyShown = showsHistory(width: proxy.size.width)
                    VStack(spacing: 0) {
                        toolbar(theme: theme, historyShown: historyShown)
                        FadedDivider()
                        if let note = model.builderNote {
                            noteBanner(note, theme: theme)
                            FadedDivider()
                        }
                        HSplitView {
                            if historyShown {
                                HTTPSidebarView(model: model)
                                    .frame(minWidth: 180, idealWidth: 220, maxWidth: 320)
                            }
                            VSplitView {
                                HTTPRequestBuilderView(model: model)
                                    .frame(minHeight: 120)
                                HTTPResponseView(model: model)
                                    .frame(minHeight: 120)
                            }
                        }
                    }
                    .frame(width: proxy.size.width, height: proxy.size.height)
                }
            case .explore:
                SiteExplorerView(explorer: model.explorer)
            case .lookup:
                NetworkInspectorView(model: model.networkInspector, lookup: model.lookup, response: model.lastResponse)
            }
        }
        .background(theme.background)
        .sheet(isPresented: $comparingResponses) {
            HTTPResponseComparisonView(model: model)
        }
        .sheet(isPresented: $savingToCollection) {
            HTTPSaveToCollectionSheet(model: model)
        }
        .sheet(isPresented: $editingEnvironments) {
            if let id = model.collectionID {
                HTTPEnvironmentEditorSheet(collectionID: id)
            }
        }
        // ⌘S saves while this pane has focus, and only then: the #HEX panel
        // saves with ⌘S too, so a window-wide key here would take it from Bytes.
        // Save is also in the toolbar and the … menu, for wherever focus is.
        .onKeyPress(keys: ["s"]) { press in
            guard press.modifiers == .command, model.mode == .request else { return .ignored }
            save()
            return .handled
        }
        .onAppear { if model.mode == .request { urlFieldFocused = true } }
        .onChange(of: model.mode) { _, mode in
            if mode == .request { urlFieldFocused = true }
        }
    }

    /// Request or Explore. A segmented control rather than a menu item: the
    /// explorer is half of what this pane is for, and should be visible.
    private func modeBar(theme: Theme) -> some View {
        HStack {
            UnderlinedTabBar(
                selection: $model.mode,
                items: [
                    (HTTPPaneMode.request, "Request"),
                    (HTTPPaneMode.explore, "Explore"),
                    (HTTPPaneMode.lookup, "Network Inspector")
                ]
            )
            .help("Request: build and send one request · Explore: walk the paths a site publishes, like a directory · Network Inspector: endpoint and local network details")
            Spacer(minLength: 0)
            PopOutButton()
                .foregroundStyle(.secondary)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
    }

    private func toolbar(theme: Theme, historyShown: Bool) -> some View {
        HStack(spacing: 8) {
            Button {
                historyPlacement = historyShown ? "hidden" : "shown"
            } label: {
                Image(systemName: "sidebar.left")
            }
            .buttonStyle(.plain)
            .help(historyShown ? "Hide history and collections" : "Show history and collections")
            .accessibilityLabel(historyShown ? "Hide history and collections" : "Show history and collections")

            if let opened = model.opened {
                HStack(spacing: 4) {
                    Image(systemName: "doc.text")
                        .font(.system(size: 10))
                    Text(opened.name ?? opened.file.deletingPathExtension().lastPathComponent)
                        .font(.system(size: 11, weight: .medium))
                        .lineLimit(1)
                        .frame(maxWidth: 140, alignment: .leading)
                    if model.openedIsEdited {
                        Circle().frame(width: 6, height: 6)
                            .help("Changed since it was saved.")
                        Button("Save", action: save)
                            .buttonStyle(.plain)
                            .font(.system(size: 11, weight: .medium))
                            .help("Save it to \(opened.file.lastPathComponent) (⌘S)")
                    }
                    Button {
                        model.closeOpened()
                    } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 8, weight: .semibold))
                    }
                    .buttonStyle(.plain)
                    .help("Stop editing this saved request. The builder keeps what it has.")
                }
                .help("Open from \(opened.file.lastPathComponent)")
            }
            HTTPEnvironmentMenu(model: model, editingEnvironments: $editingEnvironments)

            Menu {
                ForEach(HTTPMethod.common, id: \.self) { method in
                    Button(method.rawValue) { model.method = method }
                }
                Divider()
                Button("Other…") {
                    customMethodText = HTTPMethod.common.contains(model.method) ? "" : model.method.rawValue
                    customMethodOpen = true
                }
            } label: {
                Text(model.method.rawValue)
                    .font(.system(size: 12, weight: .semibold, design: .monospaced))
                    .frame(minWidth: 64, alignment: .leading)
            }
            .menuStyle(.borderlessButton)
            .fixedSize()
            .popover(isPresented: $customMethodOpen, arrowEdge: .bottom) {
                customMethodEditor
            }

            TextField("https://example.com", text: $model.urlText)
                .textFieldStyle(.plain)
                .font(.system(size: 12, design: .monospaced))
                .focused($urlFieldFocused)
                .onSubmit(send)
                // A paste that is a curl command fills the builder instead.
                .onChange(of: model.urlText) { old, new in
                    model.noteAddressEdit(from: old, to: new)
                }

            // Next to Send, so an address typed here can be mapped as well as
            // sent: Explore reads what the site publishes and lets you walk it.
            Button(action: mapSite) {
                Image(systemName: "list.bullet.indent")
            }
            .buttonStyle(.plain)
            .help("Map this site — read the paths it publishes (robots.txt, sitemaps) and walk them like a directory")
            .accessibilityLabel("Map site")

            if model.isSending {
                Button("Cancel", action: model.cancelInFlightRequest)
                    .buttonStyle(.plain)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(.red)
            } else {
                Button("Send", action: send)
                    .buttonStyle(.plain)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(theme.textPrimary)
            }

            Menu {
                if model.opened != nil {
                    Button("Save", action: save)
                }
                Button("Save to Collection…") { savingToCollection = true }
                if model.collectionID != nil {
                    Button("Edit Environments…") { editingEnvironments = true }
                }
                Divider()
                Button("Compare Responses…") { comparingResponses = true }
                Button("Map This Site", action: mapSite)
                Button("Copy as cURL") { copyAsCURL(filledIn: false) }
                Button("Copy as cURL, Variables Filled In") { copyAsCURL(filledIn: true) }
                Menu("Copy as Code") {
                    ForEach(HTTPCodeExport.Language.allCases) { language in
                        Button(language.title) { copyAsCode(language, filledIn: false) }
                    }
                    Section("Variables Filled In") {
                        ForEach(HTTPCodeExport.Language.allCases) { language in
                            Button(language.title) { copyAsCode(language, filledIn: true) }
                        }
                    }
                }
                Button("Paste cURL", action: model.pasteCurl)
            } label: {
                Image(systemName: "ellipsis.circle")
            }
            .menuStyle(.borderlessButton)
            .fixedSize()
        }
        .foregroundStyle(theme.textSecondary)
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .background(
            // ⌘Return sends from anywhere in the pane, not only the URL
            // field — an invisible button carrying only the shortcut.
            // `allowsHitTesting(false)` keeps it from swallowing a stray
            // click that lands in a gap between the real toolbar controls.
            Button(action: send) { EmptyView() }
                .keyboardShortcut(.return, modifiers: .command)
                .opacity(0)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        )

    }

    /// What the "Other…" entry in the method menu opens: a method nobody listed,
    /// like `PROPFIND`, which the request type has always carried and the picker
    /// had no way to ask for.
    private var customMethodEditor: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Method")
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(.secondary)
            TextField("PROPFIND", text: $customMethodText)
                .textFieldStyle(.roundedBorder)
                .font(.system(size: 12, design: .monospaced))
                .frame(width: 180)
                .onSubmit(applyCustomMethod)
            if !customMethodText.isEmpty, HTTPMethod.custom(from: customMethodText) == nil {
                Text("Letters, digits and symbols such as - or _. No spaces.")
                    .font(.system(size: 11))
                    .foregroundStyle(.red)
            }
            HStack {
                Spacer()
                Button("Use", action: applyCustomMethod)
                    .disabled(HTTPMethod.custom(from: customMethodText) == nil)
            }
        }
        .padding(12)
    }

    private func applyCustomMethod() {
        guard let method = HTTPMethod.custom(from: customMethodText) else { return }
        model.method = method
        customMethodOpen = false
    }

    private func noteBanner(_ text: String, theme: Theme) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Image(systemName: "info.circle")
                .foregroundStyle(theme.textSecondary)
            Text(text)
                .font(.system(size: 11))
                .foregroundStyle(theme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
            Button {
                model.builderNote = nil
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 9, weight: .semibold))
            }
            .buttonStyle(.plain)
            .foregroundStyle(theme.textSecondary)
            .accessibilityLabel("Dismiss")
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
    }

    private func send() {
        model.send(settings: settings)
    }

    private func mapSite() {
        model.mapSite(settings: settings)
    }

    private func copyAsCURL(filledIn: Bool) {
        guard let command = model.curlCommand(filledIn: filledIn) else { return }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(command, forType: .string)
    }

    private func copyAsCode(_ language: HTTPCodeExport.Language, filledIn: Bool) {
        guard let code = model.codeSnippet(language, filledIn: filledIn) else { return }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(code, forType: .string)
    }

    private func save() {
        if model.opened != nil {
            model.saveOpened()
        } else {
            savingToCollection = true
        }
    }
}

/// Text tabs with a line under the selected one — a lighter look than a
/// segmented control.
struct UnderlinedTabBar<Value: Hashable>: View {
    @Binding var selection: Value
    let items: [(value: Value, title: String)]

    @Namespace private var underline
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.appThemeID) private var appThemeID

    var body: some View {
        let theme = Theme.current(for: colorScheme, themeID: appThemeID)
        HStack(spacing: 16) {
            ForEach(items, id: \.value) { item in
                let isSelected = selection == item.value
                Button {
                    withAnimation(Motion.hover) { selection = item.value }
                } label: {
                    Text(item.title)
                        .font(.system(size: 13, weight: isSelected ? .medium : .regular))
                        .foregroundStyle(isSelected ? theme.textPrimary : theme.textSecondary)
                        .padding(.vertical, 4)
                        .overlay(alignment: .bottom) {
                            if isSelected {
                                Rectangle()
                                    .fill(theme.textPrimary)
                                    .frame(height: 2)
                                    .matchedGeometryEffect(id: "underline", in: underline)
                            }
                        }
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(isSelected ? .isSelected : [])
            }
        }
    }
}
