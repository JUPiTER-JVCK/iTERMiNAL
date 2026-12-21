import SwiftUI
import AppKit
import Combine

// `HTTPPaneMode` and `HTTPResponseTab` live in WebStudio/WebStudioNavigation.swift,
// beside the routing that reads them.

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
/// The row editors the request builder switches between. View state only.
enum HTTPBuilderSection: String, CaseIterable, Identifiable {
    case headers = "Headers"
    case params = "Params"
    var id: String { rawValue }
}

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
    /// Which secret variables add an authorization header when a request is prepared.
    /// Names only: nothing here is a credential, and it never becomes a header row.
    /// Every replacement of the builder resets it (A29: nothing of the request
    /// before is carried to a new address).
    @Published var auth = HTTPAuth()
    @Published var bodyText: String = ""
    @Published var mode: HTTPPaneMode = .request
    @Published var responseTab: HTTPResponseTab = .body
    /// The Network page and Neighbors table on show. Kept while the pane is open,
    /// so coming back to Network finds them; never saved.
    @Published var networkDestination: NetworkDestination = .hostLookup
    /// The Site Explorer page on show (Phase 7). Kept while the pane is open; never saved.
    @Published var explorerDestination: ExplorerDestination = .console
    /// Which row editor the request builder shows (O1). Kept while the pane is open; never saved.
    @Published var builderSection: HTTPBuilderSection = .headers
    @Published var neighborTable: NeighborTable = .arp

    /// The command-line site explorer. Not part of what is saved with a
    /// layout: a map is rebuilt by asking, never by reopening the app.
    let explorer = SiteExplorerModel()

    /// The Network Inspector: names, addresses and, if allowed, where an address is.
    /// Rebuilt by asking, like the explorer.
    let lookup = IPLookupModel()
    let networkInspector = NetworkInspectorModel()
    /// What is chosen and filtered in the library, kept while its lists come and go.
    let library = HTTPLibraryState()

    /// The response read into lists, tables and queries (the Extract tab).
    /// Like the explorer, it is rebuilt by asking and is not saved with a layout.
    let extraction: PageExtractionModel

    /// This pane's one crawl and the one question that starts it (Phase 7, A10).
    /// Rebuilt by asking, like the explorer; nothing of it is saved.
    let crawl = CrawlCoordinator()
    /// Which response of this pane is the latest, for a crawl's seed.
    private(set) var responseSerial = 0

    @Published private(set) var isSending = false
    /// The request height a person dragged to; nil while the pane decides.
    @Published var requestHeight: CGFloat?
    /// Set when something outside the pane opens into its library, so a narrow
    /// pane shows it once.
    @Published var libraryRevealPending = false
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
    /// A Browser visit between being asked for and being sent: its cookies are
    /// looked up first, and nothing else reads as busy in that gap.
    @Published private(set) var isFetchingVisit = false
    private var visitTask: Task<Void, Never>?
    var isBusy: Bool { isSending || isFetchingVisit }
    /// A variable so the checks can supply a cookie without a real cookie store.
    var cookieHeader: (String) async -> String? = { await BrowserVisitLog.cookieHeader(for: $0) }
    /// What the builder said when it was last sent or filled from somewhere.
    private var kept: BuilderState?

    /// Everything in the builder, rows switched off and a body the method hides
    /// included: what replacing it would lose.
    private struct BuilderState: Equatable {
        var method: String
        var url: String
        var headers: [Row]
        var body: String
        var auth = HTTPAuth()

        struct Row: Equatable { var name: String; var value: String; var isEnabled: Bool }
        var isEmpty: Bool { url.isEmpty && headers.isEmpty && body.isEmpty }
    }

    private var builderState: BuilderState {
        BuilderState(method: method.rawValue, url: urlText,
                     headers: headerFields.filter { !$0.name.isEmpty || !$0.value.isEmpty }
                         .map { BuilderState.Row(name: $0.name, value: $0.value, isEnabled: $0.isEnabled) },
                     body: bodyText, auth: auth)
    }
    private var draftSaver: AnyCancellable?
    /// What the draft was last written as, so a change that comes to nothing
    /// writes nothing. Touched only on `draftQueue`.
    private var lastSavedDraft: HTTPDraft?
    private let draftQueue = DispatchQueue(label: "iTERMiNAL.HTTPDraft", qos: .utility)
    /// The file the last "Open in #HEX" wrote, removed when the next one is.
    private var bytesFile: URL?

    /// `assistantService` is where AI Extraction's provider comes from; only a
    /// test passes one (to count its requests), fixed when the pane is made.
    init(id: UUID = UUID(),
         assistantService: (@MainActor (UUID?) -> OpenAICompatibleAssistant)? = nil) {
        self.id = id
        extraction = assistantService.map { PageExtractionModel(assistantService: $0) } ?? PageExtractionModel()
        history = HTTPHistoryStore.loadAll(scope: id)
        // A `get` typed at the explorer's prompt is a request this pane sent,
        // so it goes through the same history and event as any other.
        explorer.recordRequest = { [weak self] spec, statusCode, errorDescription, space in
            self?.recordHistory(spec: spec, statusCode: statusCode, errorDescription: errorDescription, space: space)
        }
        explorer.sendContext = { [weak self] in self?.eventSpace() }
        explorer.loadIntoBuilder = { [weak self] url in
            self?.askToLoadAddress(url, from: .consoleLoad) ?? false
        }
        extraction.openInBrowser = { address in
            WorkspaceStore.shared.openLinkFromTerminal(address)
        }
        // The Site Map's Open in Browser: one address a person chose on that page.
        explorer.openInBrowser = { address in
            WorkspaceStore.shared.openLinkFromTerminal(address)
        }
        // A row's Load as Request / Fetch: the one way from a page's links to the
        // next page, and a person's click each time.
        extraction.loadRequest = { [weak self] address, send in
            self?.askToLoadAddress(address, from: send ? .extractionFetch : .extractionLoad)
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
        if let stored = draft.auth {
            let clean = stored.sanitized()
            auth = clean.auth
        }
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
        let (method, url, headers, body, scope, auth) = (self.method, urlText, headerFields, bodyText, id, self.auth)
        draftQueue.async { [weak self] in
            let draft = HTTPDraftStore.prepared(method: method, url: url, headers: headers, body: body, auth: auth)
            guard draft != self?.lastSavedDraft else { return }
            self?.lastSavedDraft = draft
            HTTPDraftStore.save(draft, scope: scope)
        }
    }

    /// SwiftUI delivers key presses while updating the view. Publish the
    /// send state on the next turn, only for the draft the user confirmed.
    func sendFromKeyboard(settings: AppSettings) {
        guard !isBusy else { return }
        let draft = builderState
        DispatchQueue.main.async { [weak self] in
            guard let self, !self.isBusy, self.mode == .request, self.builderState == draft else { return }
            self.send(settings: settings)
        }
    }

    /// Builds a request from the current fields and sends it, replacing any
    /// send already in flight from this pane — there is only ever one
    /// outstanding request per pane, matching how the toolbar only ever
    /// shows one Send/Cancel control.
    func send(settings: AppSettings) {
        sendTask?.cancel()
        endVisitFetch()
        guard let ready = prepared() else { return }
        let (spec, recorded) = (ready.send, ready.keep)
        // A request that carries generated authorization follows a redirect only to
        // a host every secret in it may go to; anything else comes back as the 3xx.
        let redirectHosts = ready.redirectHosts
        let origin = HTTPMessage.normalizedURL(from: spec.url)
        kept = builderState
        let responseKey = opened.flatMap { opened in opened.name.map { Self.chainKey(opened.file, $0) } }
        isSending = true
        lastError = nil
        // The Space is read now, as it sends, not when the answer comes (A55).
        let space = eventSpace()
        sendTask = Task { @MainActor [weak self] in
            guard let self else { return }
            do {
                let response = try await self.executor.execute(
                    spec, settings: settings,
                    followRedirectTo: redirectHosts.map { hosts in { HTTPAuth.redirectAllowed(to: $0, hosts: hosts, from: origin) } }
                )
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
                self.receiveForAnalysis(response)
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
                self.recordHistory(spec: recorded, statusCode: response.statusCode, errorDescription: nil, space: space)
            } catch is CancellationError {
                return
            } catch {
                guard !Task.isCancelled else { return }
                let clientError = (error as? HTTPClientError) ?? .transport(error.localizedDescription)
                self.lastError = clientError
                self.networkInspector.recordHTTPFailure()
                self.recordHistory(spec: recorded, statusCode: nil, errorDescription: clientError.errorDescription, space: space)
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
    ///
    /// With authorization set (`auth`), the generated header is added here and
    /// nowhere else, through the same `HTTPTemplate.resolve`; `redirectHosts` is
    /// then the hosts a redirect may be followed to (nil: no restriction added).
    private func prepared() -> (send: HTTPRequestSpec, keep: HTTPRequestSpec, redirectHosts: Set<String>?)? {
        let raw = builderSpec
        var spec = raw
        var keep = raw
        var redirectHosts: Set<String>?
        if auth.isActive || HTTPTemplate.hasVariables(raw) {
            let collections = HTTPCollections.shared
            let file = opened.flatMap { opened in
                collections.collection(containing: opened.file)?.files.first { $0.url == opened.file }?.content
            }
            let context = collections.context(collection: collectionID, file: file, responses: chainResponsesForOpenedFile)
            if auth.isActive {
                guard collectionID != nil else {
                    builderNote = "Not sent. Authorization reads a secret variable, and this request isn't using a collection. Choose one in the toolbar, or switch Authorization to No Auth."
                    return nil
                }
                switch auth.prepare(raw, context: context) {
                case .failure(let failure):
                    builderNote = failure.message.hasPrefix("Not sent.") ? failure.message : "Not sent. " + failure.message
                    return nil
                case .success(let ready):
                    spec = ready.resolved.spec
                    keep = ready.resolved.masked
                    redirectHosts = ready.redirectHosts
                }
            } else {
                switch HTTPTemplate.resolve(raw, context) {
                case .failure(let list):
                    builderNote = "Not sent. " + list.problems.map(\.description).joined(separator: " ")
                    return nil
                case .success(let resolved):
                    spec = resolved.spec
                    keep = resolved.masked
                }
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
        return (spec, keep, redirectHosts)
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
        guard filledIn else { return writtenSpec().map(HTTPMessage.curlCommand(for:)) }
        let note = builderNote
        guard let spec = prepared()?.send else { return nil }
        builderNote = note
        builderNote = filledInNote
        return HTTPMessage.curlCommand(for: spec)
    }

    /// The request as written, with generated authorization as `{{names}}`, or nil
    /// (with the reason) when it would duplicate a header or address of the person's own.
    private func writtenSpec() -> HTTPRequestSpec? {
        switch auth.asWritten(builderSpec) {
        case .success(let spec): return spec
        case .failure(let failure):
            builderNote = failure.message.replacingOccurrences(of: "Not sent. ", with: "Not copied. ")
            return nil
        }
    }

    /// What the clipboard now holds, said when it holds a value: nil when nothing
    /// was filled in.
    private var filledInNote: String? {
        if auth.isActive {
            return "Copied with its credentials filled in. The clipboard now holds the secret as it is."
        }
        return HTTPTemplate.hasVariables(builderSpec)
            ? "Copied with its variables filled in. Anything secret in it is on the clipboard as it is."
            : builderNote
    }

    /// "Copy as Code": the request "Copy as cURL" gives, as code in `language`,
    /// as written or filled in — which is said in the same way.
    func codeSnippet(_ language: HTTPCodeExport.Language, filledIn: Bool) -> String? {
        guard filledIn else { return writtenSpec().map { HTTPCodeExport.code(for: $0, in: language) } }
        let note = builderNote
        guard let spec = prepared()?.send else { return nil }
        builderNote = note
        builderNote = filledInNote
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

    /// Whether replacing the builder would lose something: edits to the open
    /// request, or a request written here and never sent.
    var holdsUnsentWork: Bool {
        if openedIsEdited { return true }
        let now = builderState
        return !now.isEmpty && now != kept
    }

    // MARK: Replacing the builder

    /// What a route puts in the builder: values only. What is done with them is
    /// decided in one place, `apply(_:from:)`.
    enum BuilderLoad {
        case history(HTTPHistoryEntry)
        case collection(HTTPFile.Request, index: Int, file: URL, collection: UUID)
        /// A `.http` file opened from outside the pane: its first request, if it has one.
        case httpFile(HTTPFile.Request?, file: URL)
        case browserVisit(BrowserVisit, settings: AppSettings, sendCookies: Bool)
        /// A request from somewhere else, written into a cleared builder.
        case request(method: HTTPMethod, url: String, headers: [HTTPHeaderField], body: String,
                     responseTab: HTTPResponseTab?, note: String?)
    }

    /// The one waiting replacement, if any (D33, D41, A19). Every route that fills
    /// the builder goes through it; nothing else stores a pending load.
    @Published private(set) var replacementGate = BuilderReplacementGate<BuilderLoad>()

    /// The waiting replacement as the dialog shows it. Read from the gate, never
    /// stored apart from it; setting it to nil is the no.
    struct PendingReplacement {
        let id: Int
        let confirm: String
        let perform: () -> Void
    }

    var pendingReplacement: PendingReplacement? {
        get {
            guard let pending = replacementGate.pending else { return nil }
            return PendingReplacement(id: pending.id, confirm: pending.source.confirmTitle) { [weak self] in
                self?.confirmReplacement(pending.id)
            }
        }
        set {
            if newValue == nil { replacementGate.cancel() }
        }
    }

    /// The yes. It applies the replacement it was asked about, once; a second yes,
    /// or one to a question a newer route replaced, does nothing.
    func confirmReplacement(_ id: Int) {
        guard let pending = replacementGate.confirm(id) else { return }
        apply(pending.payload, from: pending.source)
    }

    /// The dialog went away. SwiftUI may reset its binding before or after it runs
    /// the chosen button, so the no waits a turn and is only for this question:
    /// after a yes there is nothing left to cancel, and a newer question stays.
    func dismissReplacement(_ id: Int) {
        DispatchQueue.main.async { [weak self] in self?.replacementGate.cancel(id) }
    }

    /// Replaces at once when nothing would be lost, and asks first when it would.
    private func replaceBuilder(_ source: BuilderReplacementSource, _ load: BuilderLoad) {
        if let now = replacementGate.request(source, load, holdsUnsentWork: holdsUnsentWork) {
            apply(now, from: source)
        }
    }

    /// Every replacement ends here. Each one starts from a cleared builder: no
    /// header or body of the request before it is carried to the next address
    /// (D42). Only the two Fetch routes send, and each sends once.
    private func apply(_ load: BuilderLoad, from source: BuilderReplacementSource) {
        // A Browser visit still reading cookies was about the builder before this one.
        if case .browserVisit = load {} else { endVisitFetch() }
        switch load {
        case .history(let entry):
            loadFromHistory(entry)
            show(.requests)
        case .collection(let request, let index, let file, let collection):
            open(request, index: index, file: file, collection: collection)
        case .httpFile(let request, let file):
            openFile(request, file: file)
        case .browserVisit(let visit, let settings, let sendCookies):
            guard !isBusy else {
                builderNote = "A request was already being sent, so the Browser visit wasn't fetched. Fetch it again when it is done."
                return
            }
            loadBrowserVisit(visit, settings: settings, sendCookies: sendCookies)
        case .request(let method, let url, let headers, let body, let responseTab, let note):
            // A Fetch while another request is on its way would cancel that one:
            // refuse it the way a Browser visit is refused (review R2 #2).
            if source.sendsAfterReplacing && isBusy {
                builderNote = "A request was already being sent, so \(url) wasn't fetched. Fetch it again when it is done."
                return
            }
            auth = HTTPAuth()
            opened = nil
            self.method = method
            urlText = url
            headerFields = headers.isEmpty ? [HTTPHeaderField(name: "", value: "")] : headers
            bodyText = body
            show(responseTab.map { .response($0) } ?? .requests)
            kept = builderState
            builderNote = note
            if source.sendsAfterReplacing { send(settings: AppSettings.shared) }
        }
    }

    func askToLoad(_ entry: HTTPHistoryEntry) {
        replaceBuilder(.history, .history(entry))
    }

    func askToOpen(_ request: HTTPFile.Request, index: Int, file: URL, collection: UUID) {
        replaceBuilder(.collection, .collection(request, index: index, file: file, collection: collection))
    }

    func askToFetch(_ visit: BrowserVisit, settings: AppSettings, sendCookies: Bool) {
        guard !isBusy else { return }
        replaceBuilder(.browserVisit, .browserVisit(visit, settings: settings, sendCookies: sendCookies))
    }

    /// A `.http` file opened from Files. With a request in it, that request is put
    /// in the builder, asking first like any other load. Nothing is written — not
    /// the collection, not the library's settings — until it is (D45). With none,
    /// nothing is replaced, so nothing is asked.
    func askToOpenFile(_ file: URL, first request: HTTPFile.Request?) {
        guard let request else { return apply(.httpFile(nil, file: file), from: .httpFile) }
        replaceBuilder(.httpFile, .httpFile(request, file: file))
    }

    /// A request the Browser's page made, put in the builder. Nothing is sent.
    func askToLoadNetworkEntry(_ entry: NetworkEntry) {
        let spec = entry.requestSpec
        var note = "Loaded from the Browser's Network list. Nothing was sent."
        if entry.source == .navigation {
            note += " WebKit does not tell the app what it sent for a page, so no request headers were available."
        }
        replaceBuilder(.networkEntry, .request(method: spec.method, url: spec.url, headers: spec.headers,
                                               body: spec.body ?? "", responseTab: .body, note: note))
    }

    /// A plain GET of an address, ready to send. Nothing is sent.
    func askToLoadURL(_ url: String) {
        replaceBuilder(.containerURL, .request(method: .get, url: url, headers: [], body: "",
                                               responseTab: nil, note: nil))
    }

    /// A GET of an address from the explorer's `req`, or from a page's list of
    /// links. `send` is that list's Fetch: it sends once, after any yes.
    /// True when it was put in the builder now, false when it waits for a yes.
    @discardableResult
    private func askToLoadAddress(_ address: String, from source: BuilderReplacementSource) -> Bool {
        replaceBuilder(source, .request(method: .get, url: address, headers: [], body: "",
                                        responseTab: nil, note: nil))
        return replacementGate.pending == nil
    }

    private func openFile(_ request: HTTPFile.Request?, file: URL) {
        let collections = HTTPCollections.shared
        collections.reload()
        let id = collections.collection(containing: file)?.id
            ?? collections.add(folder: file.deletingLastPathComponent())
        // The file as the library lists it, when it does, so its own variables are
        // found by the same address. One deeper than the library reads is opened
        // from where it is, without them.
        let listed = collections.collection(id)?.files
            .first { $0.url.standardizedFileURL.resolvingSymlinksInPath() == file.resolvingSymlinksInPath() }?.url
        if let request {
            open(request, index: 0, file: listed ?? file, collection: id)
        } else {
            collectionID = id
            show(.requests)
            builderNote = "No request could be read from \(file.lastPathComponent). Its collection is in the library."
        }
        // The same two settings as before, written only now.
        UserDefaults.standard.set("collections", forKey: "httpSidebarContent")
        UserDefaults.standard.set("shown", forKey: "httpHistoryPlacement")
        revealLibrary()
    }

    // MARK: Reading a response

    /// A new response is in hand: Extract reads it when someone looks, and a
    /// crawl question open about the page before it is dropped (D54). A crawl
    /// that runs or ran is left as it is (A10). The one way a response reaches them.
    /// A58: the pane moved to another host (into or out of a window of its own).
    /// Every question waiting for a yes — crawl, AI Extraction, download, and a
    /// builder replacement — goes, with one notice (also to VoiceOver), so a yes
    /// is never given in a window that is not the one that asked. A request, a
    /// crawl, a download or a tunnel that is running carries on.
    func hostChanged() {
        let reason = "Web Studio moved to another window"
        let crawlDropped = crawl.dropQuestion(because: reason)
        let replacing = replacementGate.pending != nil
        if replacing {
            replacementGate.cancel()
            builderNote = reason + ", so the request in the builder was not replaced."
        }
        var also: [String] = crawlDropped ? [CrawlCoordinator.droppedByResponse] : []
        if replacing { also.append("the request in the builder was not replaced") }
        let dropped = extraction.cancelWaiting(because: reason, alsoCancelled: also)
        if replacing && !dropped {
            AccessibilityNotification.Announcement(builderNote ?? reason).post()
        }
    }

    func receiveForAnalysis(_ response: HTTPResponseSummary) {
        responseSerial += 1
        let crawlDropped = crawl.responseArrived()
        extraction.attach(response, alsoCancelled: crawlDropped ? [CrawlCoordinator.droppedByResponse] : [])
    }

    // MARK: Crawling

    /// Where a crawl would start now: the current response, when it is a web
    /// page Extract has read. Nil when there is none.
    var crawlSeedAddress: String? {
        guard extraction.extraction?.page != nil, let response = extraction.attachedResponse else { return nil }
        return response.finalURL
    }

    /// Opens the crawl sheet for the page on show, capturing it as the seed now:
    /// whatever arrives later, a yes starts from this page or not at all.
    /// Requests nothing.
    @discardableResult
    func proposeCrawl(settings: AppSettings) -> Bool {
        guard let page = extraction.extraction?.page, let response = extraction.attachedResponse else { return false }
        let seed = CrawlSeed(
            id: UUID(), responseSerial: responseSerial, paneID: id, pageURL: response.finalURL, page: page,
            status: response.statusCode, bytes: response.body.count, milliseconds: Int(response.duration * 1_000)
        )
        let limits = CrawlLimits(maxPages: settings.httpCrawlPages, maxDepth: settings.httpCrawlDepth, delay: settings.httpCrawlDelay)
        return crawl.propose(seed, limits: limits)
    }

    /// The crawl sheet's Start: one crawl, from the question's seed, then Site
    /// Explorer › Crawl. A stale or repeated yes does nothing.
    @discardableResult
    func confirmCrawl(_ id: Int, limits: CrawlLimits, settings: AppSettings) -> Bool {
        guard crawl.confirm(id, limits: limits, settings: settings) else { return false }
        show(.siteExplorer(.crawl))
        return true
    }

    // MARK: Where the pane shows

    /// Changes only what is shown: nothing is loaded, sent or looked up.
    func show(_ destination: WebStudioDestination) {
        mode = destination.mode
        if let tab = destination.responseTab { responseTab = tab }
        if let page = destination.networkDestination { networkDestination = page }
        if let page = destination.explorerDestination { explorerDestination = page }
    }

    /// Network → Overview's way to the last response's connection, which is shown
    /// in one place only: Requests → Response → Connection. Without a response
    /// there is nothing to show, and it stays where it is.
    func showLastConnection() {
        guard canShowLastConnection else { return }
        show(.response(.connection))
    }

    /// Whether Response would show the last response's connection now: not while
    /// a request is sending, and not when the latest one failed — Response then
    /// shows that instead.
    var canShowLastConnection: Bool {
        lastResponse != nil && lastError == nil && !isSending
    }

    /// Puts an address in the IP Calculator and shows it. The calculator works
    /// on what it is given: nothing is looked up.
    func openInIPCalculator(_ address: String) {
        networkInspector.address.goHome()
        networkInspector.address.set(.ipAddress, "input", to: address)
        show(.network(.ipCalculator))
    }

    /// Requests, with the library brought into view once — by the pane when it is
    /// next on screen, if it is not now.
    func revealLibrary() {
        show(.requests)
        libraryRevealPending = true
    }

    /// The rows a save writes: the builder's own, and for Bearer or an API key the
    /// generated header as `Authorization: Bearer {{token}}` (a name, never a value).
    /// Basic has no row in a `.http` file, so it is left out and the note says so.
    /// Nil, with the reason, when the generated header would duplicate one of the
    /// person's own.
    private func writableHeaders(_ now: Snapshot) -> (headers: [HTTPFile.Request.Header], note: String?)? {
        guard auth.isActive else { return (now.headers, nil) }
        if let conflict = auth.conflicts(headers: headerFields, url: urlText).first {
            builderNote = "Not saved. This request already has \(conflict), and \(auth.kind.title) authorization would add a second one. Remove it, or choose No Auth."
            return nil
        }
        guard let row = auth.fileRow else {
            return (now.headers, auth.kind == .basic
                ? "Authorization wasn't written: a .http file has no way to hold Basic from two variables, so Basic is added only when sending."
                : "Authorization wasn't written: choose its variable first.")
        }
        return (now.headers + [HTTPFile.Request.Header(name: row.name, value: row.value)],
                "Saved with \(row.name): \(row.value) as a header row. The value is the variable's name; the secret stays in the Keychain.")
    }

    /// Whether the builder no longer says what the open request's file says.
    var openedIsEdited: Bool {
        guard let opened else { return false }
        return opened.snapshot != snapshot
    }

    /// Puts a request from a collection in the builder. Nothing is sent.
    func open(_ request: HTTPFile.Request, index: Int, file: URL, collection: UUID) {
        auth = HTTPAuth()
        method = HTTPMethod.custom(from: request.method) ?? .get
        urlText = request.url
        headerFields = request.headers.isEmpty
            ? [HTTPHeaderField(name: "", value: "")]
            : request.headers.map { HTTPHeaderField(name: $0.name, value: $0.value) }
        bodyText = request.body ?? ""
        collectionID = collection
        mode = .request
        opened = OpenedRequest(file: file, index: index, name: request.name, snapshot: snapshot)
        kept = builderState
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
        guard let written = writableHeaders(now) else { return }
        let updated = file.replacing(index, name: opened.name, method: now.method, url: now.url, headers: written.headers, body: now.body)
        do {
            try HTTPCollections.shared.write(updated, to: opened.file)
            self.opened = OpenedRequest(file: opened.file, index: index, name: opened.name, snapshot: now)
            kept = builderState
            builderNote = headerFields.contains(where: { !$0.isEnabled && !$0.name.isEmpty })
                ? "Saved. Header rows that are switched off weren't written: a .http file has no way to keep one switched off."
                : nil
            if let note = written.note { builderNote = [builderNote, note].compactMap { $0 }.joined(separator: " ") }
        } catch {
            builderNote = "Couldn't save: \(error.localizedDescription)"
        }
    }

    /// Adds the builder's request to the end of `file` — a new file if it is not
    /// there yet — and opens it from there.
    func save(as name: String, into file: URL) {
        let existing = (try? Data(contentsOf: file)).flatMap { String(data: $0, encoding: .utf8) } ?? ""
        let now = snapshot
        guard let written = writableHeaders(now) else { return }
        let trimmed = name.trimmingCharacters(in: .whitespaces)
        let updated = HTTPFile(text: existing).appending(
            name: trimmed.isEmpty ? nil : trimmed, method: now.method, url: now.url, headers: written.headers, body: now.body
        )
        do {
            try HTTPCollections.shared.write(updated, to: file)
            collectionID = HTTPCollections.shared.collection(containing: file)?.id ?? collectionID
            opened = OpenedRequest(file: file, index: updated.requests.count - 1, name: trimmed.isEmpty ? nil : trimmed, snapshot: now)
            kept = builderState
            builderNote = written.note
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
        show(.siteExplorer(.console))
        explorer.mapSite(urlText, settings: settings)
    }

    private func endVisitFetch() {
        visitTask?.cancel()
        visitTask = nil
        isFetchingVisit = false
    }

    func cancelInFlightRequest() {
        endVisitFetch()
        sendTask?.cancel()
        sendTask = nil
        isSending = false
    }

    /// Puts a history entry's request back into the builder fields without
    /// sending it — load, don't run, the same shape every suggestion
    /// surface in this app already follows.
    func loadFromHistory(_ entry: HTTPHistoryEntry) {
        auth = HTTPAuth()
        opened = nil
        method = HTTPMethod(entry.method)
        urlText = entry.url
        // A57 (D64): history keeps a secret-looking value only as the mask. A row
        // that carries the mask is switched off, as a restored draft's is, so
        // Send never transmits "[redacted]" as if it were the value.
        var masked = 0
        var headers = entry.headers
        for index in headers.indices where headers[index].isEnabled && headers[index].value.contains(HTTPRedaction.mask) {
            headers[index].isEnabled = false
            masked += 1
        }
        headerFields = headers.isEmpty ? [HTTPHeaderField(name: "", value: "")] : headers
        bodyText = entry.body ?? ""
        kept = builderState
        let maskedElsewhere = entry.url.contains(HTTPRedaction.mask) || (entry.body ?? "").contains(HTTPRedaction.mask)
        if masked > 0 || maskedElsewhere {
            builderNote = "History keeps secret-looking values only as \(HTTPRedaction.mask). "
                + (masked > 0 ? "Header rows holding one are switched off — fill them in and switch them on. " : "")
                + (maskedElsewhere ? "Replace it in the address or body before sending." : "")
        } else {
            // It was about the request that was here before.
            builderNote = nil
        }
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
    ///
    /// By then the field already holds the command, so the address goes back to what
    /// it was, and the question is whether *that* builder held unsent work. A no
    /// leaves it as it was before the paste.
    func noteAddressEdit(from old: String, to new: String) {
        guard new.count - old.count > 8, CurlImport.looksLikeCurl(new) else { return }
        guard let load = curlLoad(new) else { return }
        urlText = old
        replaceBuilder(.curlPaste, load)
    }

    /// Fills the builder from a curl command, asking first like any other load.
    /// Nothing is sent: the person looks at what was read, and sends it.
    func loadCurl(_ text: String) {
        guard let load = curlLoad(text) else { return }
        replaceBuilder(.curlImport, load)
    }

    /// A curl command read into a request, or nil with a note saying why not.
    private func curlLoad(_ text: String) -> BuilderLoad? {
        guard let imported = CurlImport.parse(text) else {
            builderNote = "That looks like a cURL command, but no address could be read from it."
            return nil
        }
        var note = "Loaded from a cURL command. Nothing was sent."
        if !imported.notApplied.isEmpty { note += " Not applied: " + imported.notApplied.joined(separator: "; ") + "." }
        return .request(method: imported.spec.method, url: imported.spec.url, headers: imported.spec.headers,
                        body: imported.spec.body ?? "", responseTab: nil, note: note)
    }

    /// A page the Browser loaded, fetched again and shown: a GET of its address with the user
    /// agent the Browser used and the cookies it holds for that address. Both go into the
    /// builder as headers, so what was sent is there to read and to change. The cookies are
    /// masked in history like any other credential.
    func loadBrowserVisit(_ visit: BrowserVisit, settings: AppSettings, sendCookies: Bool) {
        guard !isBusy else { return }
        isFetchingVisit = true
        let before = builderState
        visitTask = Task { @MainActor [weak self] in
            guard let self else { return }
            // Left out unless asked for: a cookie ties the request to whoever is signed in.
            let cookie = sendCookies ? await self.cookieHeader(visit.url) : nil
            guard !Task.isCancelled else { return }
            // What was typed or loaded during the lookup was never asked about.
            guard self.builderState == before else {
                self.endVisitFetch()
                self.builderNote = "The request changed while the Browser's cookies were being read, so nothing was fetched."
                return
            }
            var fields: [HTTPHeaderField] = []
            if let agent = visit.userAgent { fields.append(HTTPHeaderField(name: "User-Agent", value: agent)) }
            if let cookie { fields.append(HTTPHeaderField(name: "Cookie", value: cookie)) }
            self.auth = HTTPAuth()
            self.opened = nil
            self.method = .get
            self.urlText = visit.url
            self.headerFields = fields.isEmpty ? [HTTPHeaderField(name: "", value: "")] : fields
            self.bodyText = ""
            self.mode = .request
            self.responseTab = .body
            let identity = sendCookies ? "the Browser's cookies and user agent" : "the Browser's user agent and no cookies"
            self.builderNote = "Fetched again, with \(identity). This is the page as the site returns it now, which may differ from what the Browser showed."
            self.visitTask = nil
            self.send(settings: settings)
        }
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

    /// The Space a request of this pane's is attributed to in `http.sent`: the
    /// selected one for the shared side panel, none for a split pane (the API
    /// finds a split pane's Space from its tab). Read when the request starts.
    private func eventSpace() -> UUID? {
        id == Self.sidePanelHistoryID ? WorkspaceStore.shared.currentWorkspace?.id : nil
    }

    private func recordHistory(spec: HTTPRequestSpec, statusCode: Int?, errorDescription: String?, space: UUID?) {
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
        // A split pane belongs to the Space whose tab holds it, which the API
        // finds by the pane's ID. The shared side panel belongs to none, so it
        // is attributed to the Space selected when it sent (A55, D44), read by
        // `eventSpace()` as the request started: a client scoped to that Space
        // receives it, one scoped to another never does, and an unscoped client
        // receives every event as before.
        EventBus.shared.publish(APIEvent("http.sent", eventData, workspaceID: space))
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
    /// This pane's own temporary drawer; never saved, and never opened by a resize.
    @State private var drawerOpen = false
    @State private var drawerFromToggle = false
    @FocusState private var libraryToggleFocused: Bool
    /// The library width last dragged to. Clamped where it is used, so a narrow
    /// moment does not overwrite it.
    @AppStorage("httpLibraryWidth") private var libraryWidth = 260.0
    @State private var libraryDragStart: Double?

    var body: some View {
        let theme = Theme.current(for: colorScheme, themeID: appThemeID)
        VStack(spacing: 0) {
            modeBar(theme: theme)
            FadedDivider()
            switch model.mode {
            case .request:
                GeometryReader { proxy in
                    requestMode(theme: theme, width: proxy.size.width)
                        .frame(width: proxy.size.width, height: proxy.size.height)
                }
            case .explore:
                SiteExplorerShell(pane: model)
            case .lookup:
                NetworkShellView(pane: model)
            }
        }
        .background(theme.background)
        .panelViewport(width: 220, height: 260)
        // The crawl and download questions belong to the pane, not to the view
        // that asked: they stay up across Requests, Extract and Site Explorer.
        .webStudioPaneSheets(model)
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
            guard press.modifiers.subtracting([.capsLock, .numericPad]) == .command, model.mode == .request else { return .ignored }
            save()
            return .handled
        }
        .onAppear {
            if model.mode == .request && WorkspaceStore.shared.restoringTerminalID == nil {
                urlFieldFocused = true
            }
        }
        .onChange(of: model.id) { _, _ in drawerOpen = false }
        .confirmationDialog("Replace the request in the builder?",
                            isPresented: Binding(get: { model.pendingReplacement != nil },
                                                 set: { if !$0, let id = model.pendingReplacement?.id { model.dismissReplacement(id) } }),
                            titleVisibility: .visible, presenting: model.pendingReplacement) { pending in
            Button(pending.confirm, role: .destructive, action: pending.perform)
            Button("Cancel", role: .cancel) {}
        } message: { _ in
            Text("Replacing this request discards your unsent or unsaved changes. Choose Cancel to keep editing.")
        }
        .onChange(of: model.mode) { _, mode in
            if mode == .request { urlFieldFocused = true }
        }
    }

    private func requestMode(theme: Theme, width: CGFloat) -> some View {
        let library = PanelFit.library(width: Double(width), placement: HTTPLibraryPlacement(stored: historyPlacement).rawValue,
                                       drawerOpen: drawerOpen, preferred: libraryWidth)
        let drawer: CGFloat? = { if case .drawer(let w) = library { return CGFloat(w) }; return nil }()
        return VStack(spacing: 0) {
            toolbar(theme: theme, width: width, library: library)
                // Behind the drawer too, so Tab stays inside it.
                .disabled(drawer != nil)
            FadedDivider()
            if let note = model.builderNote {
                noteBanner(note, theme: theme)
                FadedDivider()
            }
            HStack(spacing: 0) {
                if case .beside(let beside) = library {
                    HTTPSidebarView(model: model)
                        .frame(width: CGFloat(beside))
                    libraryDivider(current: beside, width: Double(width), theme: theme)
                }
                HTTPRequestStack(model: model) { comparingResponses = true }
                    .frame(maxWidth: .infinity)
                    .disabled(drawer != nil)
            }
            .overlay(alignment: .leading) {
                if let drawer {
                    HTTPLibraryDrawer(model: model, width: drawer, close: closeDrawer)
                }
            }
        }
        // ⌘Return sends from anywhere in this pane, not only the URL field —
        // and only while focus is inside it (A53), like ⌘S. A window-wide key
        // equivalent sent this draft from a terminal or another pane of the
        // same window, and with two Web Studio panes either one could send.
        // Not while the library drawer is open (the toolbar is disabled then).
        .onKeyPress(keys: [.return]) { press in
            guard press.modifiers.subtracting([.capsLock, .numericPad]) == .command, drawer == nil else { return .ignored }
            model.sendFromKeyboard(settings: settings)
            return .handled
        }
        .onAppear { revealLibraryIfAsked(width: width) }
        .onChange(of: model.libraryRevealPending) { _, _ in revealLibraryIfAsked(width: width) }
        // Room to set it beside again: the drawer has nothing left to do.
        .onChange(of: PanelFit.splits(width: Double(width))) { _, splits in
            if splits { drawerOpen = false }
        }
    }

    private func libraryDivider(current: Double, width: Double, theme: Theme) -> some View {
        Rectangle()
            .fill(theme.divider)
            .frame(width: CGFloat(PanelFit.divider))
            .overlay {
                SeamGrabArea(
                    horizontal: true, help: "Drag to resize the library. Double-click to reset.",
                    onHover: { _ in },
                    onChange: { travel in
                        let start = libraryDragStart ?? current
                        libraryDragStart = start
                        let cap = min(PanelFit.libraryMaximum, width - PanelFit.divider - PanelFit.responseMinimum)
                        libraryWidth = min(max(start + Double(travel), PanelFit.libraryMinimum), cap)
                    },
                    onEnd: { _ in libraryDragStart = nil },
                    onReset: { libraryWidth = 260 })
                    .frame(width: 8)
            }
            .zIndex(1)
    }

    private func revealLibraryIfAsked(width: CGFloat) {
        guard model.libraryRevealPending else { return }
        // Beside the request it is already in view, and a drawer left open
        // there would spring out at the next narrow moment.
        if !PanelFit.splits(width: Double(width)) { openDrawer() }
        model.libraryRevealPending = false
    }

    private func openDrawer() {
        drawerFromToggle = libraryToggleFocused
        drawerOpen = true
    }

    /// Back to whatever the keyboard was on when it opened.
    private func closeDrawer() {
        drawerOpen = false
        if drawerFromToggle { DispatchQueue.main.async { libraryToggleFocused = true } }
        else { DispatchQueue.main.async { urlFieldFocused = true } }
    }

    /// Show and Hide change the saved choice. In a pane too narrow to set the
    /// library beside, showing it also opens the drawer.
    private func toggleLibrary(_ library: PanelFit.Library, width: CGFloat) {
        switch library {
        case .beside, .drawer:
            historyPlacement = HTTPLibraryPlacement.hidden.rawValue
            drawerOpen = false
        case .away:
            historyPlacement = HTTPLibraryPlacement.shown.rawValue
            if !PanelFit.splits(width: Double(width)) { openDrawer() }
        }
    }

    /// Requests, Site Explorer or Network. A segmented control rather than a menu item: the
    /// explorer is half of what this pane is for, and should be visible.
    private func modeBar(theme: Theme) -> some View {
        let modes: [(value: HTTPPaneMode, title: String)] = [
            (.request, "Requests"), (.explore, "Site Explorer"), (.lookup, "Network")
        ]
        return HStack {
            // At large text sizes the three no longer fit: a named menu then.
            ViewThatFits(in: .horizontal) {
                UnderlinedTabBar(selection: $model.mode, items: modes)
                Picker("Mode", selection: $model.mode) {
                    ForEach(modes, id: \.value) { Text($0.title).tag($0.value) }
                }
                .fixedSize()
            }
            .help("Requests: build and send one request · Site Explorer: walk the paths a site publishes, like a directory · Network: endpoint and local network details")
            Spacer(minLength: 0)
            PopOutButton()
                .foregroundStyle(.secondary)
        }
        .padding(.horizontal, PanelMetrics.inset)
        .padding(.vertical, 6)
    }

    /// The least the address is given before other controls make way (item 13).
    private static let addressMinimum: CGFloat = 160

    private func toolbar(theme: Theme, width: CGFloat, library: PanelFit.Library) -> some View {
        let methodText = (model.method.rawValue as NSString).size(withAttributes: [
            .font: NSFont.monospacedSystemFont(ofSize: 12, weight: .semibold)
        ]).width
        let methodWidth = max(64, methodText + 16)
        // Edges, the library toggle, Send's slot, More, and the gaps between them.
        let fixed = 2 * PanelMetrics.inset + PanelMetrics.iconTarget + 64 + 36 + 4 * PanelMetrics.compact
        let methodBelow = width - fixed - methodWidth < Self.addressMinimum
        let mapShown = !methodBelow
            && width - fixed - methodWidth - PanelMetrics.iconTarget - PanelMetrics.compact >= Self.addressMinimum

        // A host cut off by the field is said in full under it.
        let field = width - fixed + (methodBelow ? PanelMetrics.iconTarget + PanelMetrics.compact : -methodWidth)
            - (mapShown ? PanelMetrics.iconTarget + PanelMetrics.compact : 0)
        let hiddenHost = Self.hiddenHost(of: model.urlText, field: field)

        return VStack(spacing: PanelMetrics.compact) {
            HStack(spacing: PanelMetrics.compact) {
                if !methodBelow {
                    libraryToggle(library, width: width)
                    methodMenu
                }
                addressField
                // Next to Send, so an address typed here can be mapped as well as
                // sent. It is also in More, at every width.
                if mapShown {
                    Button(action: mapSite) { Image(systemName: "list.bullet.indent") }
                        .buttonStyle(PanelIconStyle())
                        .focusEffectDisabled()
                        .help("Map this site — read the paths it publishes (robots.txt, sitemaps) and walk them like a directory")
                        .accessibilityLabel("Map site")
                }
                sendButton
                moreMenu
            }
            if methodBelow || model.opened != nil || model.collectionID != nil || hiddenHost != nil {
                HStack(spacing: PanelMetrics.compact) {
                    if methodBelow {
                        libraryToggle(library, width: width)
                        methodMenu
                    }
                    openedRequest
                    if let hiddenHost {
                        Text(hiddenHost)
                            .font(.system(size: 11, design: .monospaced))
                            .lineLimit(1)
                            .truncationMode(.middle)
                            .help("Where this request goes")
                            .accessibilityLabel("Host \(hiddenHost)")
                    }
                    Spacer(minLength: 0)
                    HTTPEnvironmentMenu(model: model, editingEnvironments: $editingEnvironments)
                }
            }
        }
        .foregroundStyle(theme.textSecondary)
        .padding(.horizontal, PanelMetrics.inset)
        .padding(.vertical, PanelMetrics.compact)
    }

    /// The host, when `field` points of the address end before it does.
    private static func hiddenHost(of address: String, field: CGFloat) -> String? {
        let redacted = HTTPRedaction.redactedURL(address)
        guard let scheme = redacted.range(of: "://") else { return nil }
        let host = PanelFit.addressLabel(redacted: redacted).host
        guard host.count > 1, host != "/" else { return nil }
        let shown = String(redacted[..<scheme.upperBound]) + host
        let width = (shown as NSString).size(withAttributes: [
            .font: NSFont.monospacedSystemFont(ofSize: 12, weight: .regular)
        ]).width
        return width > field ? host : nil
    }

    private func libraryToggle(_ library: PanelFit.Library, width: CGFloat) -> some View {
        let showing = library != .away
        let label = showing ? "Hide Library" : "Show Library"
        return Button { toggleLibrary(library, width: width) } label: {
            Image(systemName: "sidebar.left")
                // Kept shown, with no room beside: the mark says it is one press away.
                .overlay(alignment: .topTrailing) {
                    if !showing && HTTPLibraryPlacement(stored: historyPlacement) == .shown {
                        Circle().fill(settings.accentColor).frame(width: 5, height: 5).offset(x: 3, y: -3)
                    }
                }
        }
        .buttonStyle(PanelIconStyle(isActive: showing))
        .focusEffectDisabled()
        .focused($libraryToggleFocused)
        .help(label)
        .accessibilityLabel(label)
        .contextMenu {
            libraryPlacementPicker
                .pickerStyle(.inline)
        }
    }

    /// Where the library sits. The tags are `httpHistoryPlacement`'s stored values.
    private var libraryPlacementPicker: some View {
        Picker("Library Placement", selection: $historyPlacement) {
            ForEach(HTTPLibraryPlacement.allCases, id: \.self) { Text($0.title).tag($0.rawValue) }
        }
    }

    private var methodMenu: some View {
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
            HStack(spacing: PanelMetrics.iconGap) {
                Text(model.method.rawValue)
                    .font(.system(size: 12, weight: .semibold, design: .monospaced))
                Image(systemName: "chevron.down")
                    .font(.system(size: 8, weight: .semibold))
                    .accessibilityHidden(true)
            }
                .frame(minWidth: 64, minHeight: PanelMetrics.iconTarget, alignment: .leading)
                .contentShape(Rectangle())
        }
        .menuStyle(.button)
        .menuIndicator(.hidden)
        .buttonStyle(PanelPressStyle())
        .fixedSize()
        .popover(isPresented: $customMethodOpen, arrowEdge: .bottom) {
            customMethodEditor
        }
    }

    private var addressField: some View {
        TextField("https://example.com", text: $model.urlText)
            .textFieldStyle(.plain)
            .font(.system(size: 12, design: .monospaced))
            .focused($urlFieldFocused)
            .onSubmit(send)
            // A paste that is a curl command fills the builder instead.
            .onChange(of: model.urlText) { old, new in
                model.noteAddressEdit(from: old, to: new)
            }
            .frame(minWidth: 0, maxWidth: .infinity, minHeight: PanelMetrics.prominentHeight)
            .help(HTTPRedaction.redactedURL(model.urlText))
    }

    /// Send and Cancel share one slot, so the field beside it never shifts.
    private var sendButton: some View {
        Group {
            if model.isBusy {
                Button(action: model.cancelInFlightRequest) {
                    Text("Cancel").frame(maxWidth: .infinity)
                }
                .buttonStyle(PanelActionStyle(height: PanelMetrics.prominentHeight, horizontalPadding: 4))
            } else {
                Button(action: send) {
                    Text("Send").fontWeight(.semibold).frame(maxWidth: .infinity)
                }
                .buttonStyle(PanelActionStyle(height: PanelMetrics.prominentHeight, horizontalPadding: 4, prominent: true))
            }
        }
        .frame(width: 64)
    }

    @ViewBuilder
    private var openedRequest: some View {
        if let opened = model.opened {
            HStack(spacing: PanelMetrics.iconGap) {
                Image(systemName: "doc.text")
                    .font(.system(size: 10))
                Text(opened.name ?? opened.file.deletingPathExtension().lastPathComponent)
                    .font(.system(size: 11, weight: .medium))
                    .lineLimit(1)
                    .truncationMode(.middle)
                if model.openedIsEdited {
                    Circle().frame(width: 6, height: 6)
                        .help("Changed since it was saved.")
                        .accessibilityLabel("Unsaved changes")
                    Button("Save", action: save)
                        .buttonStyle(PanelActionStyle(height: PanelMetrics.denseTarget, fontSize: 11))
                        .help("Save it to \(opened.file.lastPathComponent) (⌘S)")
                }
                Button {
                    model.closeOpened()
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 8, weight: .semibold))
                }
                .buttonStyle(PanelIconStyle(size: PanelMetrics.denseTarget))
                .focusEffectDisabled()
                .help("Stop editing this saved request. The builder keeps what it has.")
                .accessibilityLabel("Close saved request")
            }
            .help("Open from \(opened.file.lastPathComponent)")
        }
    }

    private var moreMenu: some View {
            Menu {
                // The same actions as before, grouped by what they act on.
                Section("Request") {
                    if model.opened != nil {
                        Button("Save", action: save)
                    }
                    Button("Save to Collection…") { savingToCollection = true }
                    if model.collectionID != nil {
                        Button("Edit Environments…") { editingEnvironments = true }
                    }
                    Button("Paste cURL", action: model.pasteCurl)
                }
                Section("Copy") {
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
                }
                Section("Compare and Explore") {
                    Button("Compare Responses…") { comparingResponses = true }
                    Button("Map This Site", action: mapSite)
                }
                Section("Library") {
                    libraryPlacementPicker
                }
            } label: {
                Image(systemName: "ellipsis.circle")
                    .frame(width: PanelMetrics.iconTarget, height: PanelMetrics.iconTarget)
                    .contentShape(Rectangle())
            }
            .menuStyle(.button)
            .buttonStyle(PanelPressStyle())
        .fixedSize()
        .accessibilityLabel("More")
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
                    .foregroundStyle(Color.ink(.danger))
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
        .padding(.horizontal, PanelMetrics.inset)
        .padding(.vertical, 6)
    }

    private func send() {
        // A repeated key while one is on its way must not cancel and send again.
        guard !model.isBusy else { return }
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

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.appThemeID) private var appThemeID
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let theme = Theme.current(for: colorScheme, themeID: appThemeID)
        HStack(spacing: 16) {
            ForEach(items, id: \.value) { item in
                let isSelected = selection == item.value
                // Written at once, outside any animation: only the line moves (item 24).
                Button {
                    selection = item.value
                } label: {
                    ZStack {
                        // Holds the heavier weight's width, so no label shifts.
                        Text(item.title).fontWeight(.medium).hidden()
                        Text(item.title)
                            .fontWeight(isSelected ? .medium : .regular)
                            .foregroundStyle(isSelected ? theme.textPrimary : theme.textSecondary)
                    }
                    .font(.system(size: 13))
                    .lineLimit(1)
                    .fixedSize()
                    .padding(.vertical, 4)
                    .contentShape(Rectangle())
                }
                .buttonStyle(PanelPressStyle())
                .id(item.value)
                .anchorPreference(key: UnderlineAnchor.self, value: .bounds) { isSelected ? $0 : nil }
                .accessibilityAddTraits(isSelected ? .isSelected : [])
            }
        }
        .overlayPreferenceValue(UnderlineAnchor.self) { anchor in
            GeometryReader { space in
                if let anchor {
                    let frame = space[anchor]
                    Rectangle()
                        .fill(theme.textPrimary)
                        .frame(width: frame.width, height: 2)
                        .offset(x: frame.minX, y: frame.maxY - 2)
                        .animation(reduceMotion ? nil : Motion.hover, value: selection)
                        .accessibilityHidden(true)
                }
            }
            .allowsHitTesting(false)
        }
    }
}

private struct UnderlineAnchor: PreferenceKey {
    static var defaultValue: Anchor<CGRect>? { nil }
    static func reduce(value: inout Anchor<CGRect>?, nextValue: () -> Anchor<CGRect>?) {
        value = value ?? nextValue()
    }
}
