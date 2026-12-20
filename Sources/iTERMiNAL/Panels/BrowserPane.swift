import SwiftUI
import WebKit
import AppKit

enum BrowserError: LocalizedError {
    case invalidURL(String)
    case elementNotFound(String)
    case timedOut(String)
    case snapshotFailed

    var errorDescription: String? {
        switch self {
        case .invalidURL(let text): return "Not a usable URL: \(text)"
        case .elementNotFound(let selector): return "No element matched \(selector)"
        case .timedOut(let what): return "Timed out waiting for \(what)"
        case .snapshotFailed: return "Could not capture the page"
        }
    }
}

/// Owns one WKWebView and its navigation state. Lives either in the sliding
/// side panel or as a leaf pane inside a tab's split layout.
///
/// Beyond the visible chrome, every action is also exposed as a scriptable
/// method so the local API can drive the page — navigate, click, fill,
/// read text, screenshot — which is what makes this useful for testing a
/// web UI from an agent or a script.
final class BrowserModel: NSObject, ObservableObject, Identifiable {
    let id = UUID()

    @Published var urlText: String
    /// False until this tab has actually loaded something, so a fresh tab can
    /// show an empty state instead of a blank web view.
    @Published private(set) var hasNavigated = false
    @Published private(set) var isLoading = false
    @Published private(set) var canGoBack = false
    @Published private(set) var canGoForward = false
    @Published private(set) var pageTitle = ""

    /// What the page is told this browser is. Changing it reloads, since a
    /// site only reads it when it is asked for the page.
    @Published var userAgent: BrowserUserAgent = .defaultAgent {
        didSet {
            guard userAgent != oldValue else { return }
            webView.customUserAgent = userAgent.string
            if hasNavigated { webView.reload() }
        }
    }

    /// Whether pages may run scripts. Applied per navigation, so it takes
    /// effect on the reload that follows.
    @Published var javaScriptEnabled = true {
        didSet {
            guard javaScriptEnabled != oldValue else { return }
            if hasNavigated { webView.reload() }
        }
    }

    let webView: WKWebView

    /// What this tab's pages have asked for and been served: shown in the Network
    /// view, and kept in memory only.
    let network: BrowserNetworkLog

    /// The status of the last page this tab was served, kept until the next one's.
    fileprivate var lastMainFrameStatus: Int?

    /// Follows the page's own title. A page names itself when its `<title>` is
    /// read, which is not always before the load is reported finished, and a
    /// script can rename it at any time after — so the tab's title is kept in
    /// step with it, not read at those two moments only.
    private var titleObservation: NSKeyValueObservation?

    /// Completions waiting for the current navigation to settle.
    private var navigationCompletions: [(Result<String, Error>) -> Void] = []

    /// `autoLoad: false` produces an empty tab — used by the panel's "new
    /// tab", which should land on the empty state rather than the homepage.
    init(initialURL: String? = nil, autoLoad: Bool = true) {
        let configuration = WKWebViewConfiguration()
        // Puts "Inspect Element" in the page's right-click menu.
        configuration.preferences.setValue(true, forKey: "developerExtrasEnabled")
        // Wraps the page's fetch and XMLHttpRequest, so the Network view can list them.
        let log = BrowserNetworkLog()
        network = log
        configuration.userContentController.addUserScript(WKUserScript(
            source: NetworkCapture.hookScript,
            injectionTime: .atDocumentStart,
            forMainFrameOnly: false
        ))
        configuration.userContentController.add(
            NetworkMessageHandler(log: log),
            name: NetworkCapture.handlerName
        )
        webView = WKWebView(frame: .zero, configuration: configuration)
        webView.isInspectable = true
        urlText = initialURL ?? (autoLoad ? AppSettings.shared.browserHomepage : "")
        super.init()
        webView.navigationDelegate = self
        webView.allowsBackForwardNavigationGestures = true
        // A title arriving is news; one going away is left to the navigation
        // callbacks, so the old title stays in the tab until the new page has
        // one rather than flashing "New tab" between the two.
        titleObservation = webView.observe(\.title, options: [.new]) { [weak self] web, _ in
            guard let title = web.title, !title.isEmpty else { return }
            DispatchQueue.main.async { self?.pageTitle = title }
        }
        if autoLoad || initialURL != nil {
            loadCurrentText()
        }
    }

    func loadCurrentText() {
        guard let url = Self.url(fromUserInput: urlText) else { return }
        urlText = url.absoluteString
        hasNavigated = true
        load(url)
    }

    /// Local files need `loadFileURL`: a plain request for a `file://` URL
    /// loads the document but denies it its own stylesheets, scripts and
    /// images. Read access is the file's folder, no wider.
    private func load(_ url: URL) {
        if url.isFileURL {
            webView.loadFileURL(url, allowingReadAccessTo: url.deletingLastPathComponent())
        } else {
            webView.load(URLRequest(url: url))
        }
    }

    /// Bare domains get https:// prefixed; anything that doesn't look like a
    /// URL becomes a web search. `file://` URLs and paths to a file that
    /// exists (absolute or `~`) open as local files.
    static func url(fromUserInput text: String) -> URL? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        if trimmed.hasPrefix("file://") {
            return URL(string: trimmed) ?? URL(string: trimmed.addingPercentEncoding(withAllowedCharacters: .urlFragmentAllowed) ?? "")
        }
        if trimmed.hasPrefix("/") || trimmed.hasPrefix("~") {
            let path = (trimmed as NSString).expandingTildeInPath
            if FileManager.default.fileExists(atPath: path) {
                return URL(fileURLWithPath: path)
            }
        }
        if trimmed.hasPrefix("http://") || trimmed.hasPrefix("https://") {
            return URL(string: trimmed)
        }
        if trimmed.hasPrefix("localhost") || trimmed.hasPrefix("127.0.0.1") {
            return URL(string: "http://" + trimmed)
        }
        if !trimmed.contains(" "), trimmed.contains(".") {
            return URL(string: "https://" + trimmed)
        }
        let query = trimmed.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? trimmed
        return URL(string: "https://www.google.com/search?q=" + query)
    }

    func goBack() { webView.goBack() }
    func goForward() { webView.goForward() }
    func reload() { webView.reload() }

    // MARK: Zoom

    /// Steps the page zoom. `pageZoom` is the whole-page scale, which is what
    /// a browser's zoom means — distinct from `magnification`, which is the
    /// pinch gesture and resets on navigation.
    private static let zoomSteps: [Double] = [0.5, 0.67, 0.8, 0.9, 1.0, 1.1, 1.25, 1.5, 1.75, 2.0]

    var zoomPercent: Int { Int((webView.pageZoom * 100).rounded()) }
    var canZoomIn: Bool { webView.pageZoom < Self.zoomSteps.last! - 0.001 }
    var canZoomOut: Bool { webView.pageZoom > Self.zoomSteps.first! + 0.001 }

    func zoomIn() {
        let current = webView.pageZoom
        if let next = Self.zoomSteps.first(where: { $0 > current + 0.001 }) {
            webView.pageZoom = next
            objectWillChange.send()
        }
    }

    func zoomOut() {
        let current = webView.pageZoom
        if let previous = Self.zoomSteps.last(where: { $0 < current - 0.001 }) {
            webView.pageZoom = previous
            objectWillChange.send()
        }
    }

    func resetZoom() {
        webView.pageZoom = 1.0
        objectWillChange.send()
    }

    // MARK: Page actions

    func printPage() {
        let info = NSPrintInfo.shared
        let operation = webView.printOperation(with: info)
        operation.view?.frame = webView.bounds
        if let window = webView.window {
            operation.runModal(for: window, delegate: nil, didRun: nil, contextInfo: nil)
        } else {
            operation.run()
        }
    }

    /// Clears cookies, caches and local storage for every site. Scoped to
    /// this app's data store, so it touches nothing Safari owns.
    func clearBrowsingData(completion: @escaping () -> Void) {
        // The HTTP client's Browser visits list goes with the data it points at.
        BrowserVisitLog.shared.clear()
        network.clear()
        let types = WKWebsiteDataStore.allWebsiteDataTypes()
        WKWebsiteDataStore.default().removeData(
            ofTypes: types,
            modifiedSince: Date(timeIntervalSince1970: 0),
            completionHandler: completion
        )
    }

    /// Cancels an in-flight load — what the toolbar's stop affordance needs.
    func stop() {
        webView.stopLoading()
        finishNavigation(.success(webView.url?.absoluteString ?? urlText))
    }
    func goHome() {
        urlText = AppSettings.shared.browserHomepage
        loadCurrentText()
    }

    private func syncNavigationState() {
        canGoBack = webView.canGoBack
        canGoForward = webView.canGoForward
        pageTitle = webView.title ?? ""
    }

    private func finishNavigation(_ result: Result<String, Error>) {
        isLoading = false
        syncNavigationState()
        let waiting = navigationCompletions
        navigationCompletions.removeAll()
        waiting.forEach { $0(result) }
    }

    // MARK: - Scripting surface

    /// Loads `text` (URL or search) and calls back once the page settles.
    func navigate(to text: String, completion: @escaping (Result<String, Error>) -> Void) {
        guard let url = Self.url(fromUserInput: text) else {
            completion(.failure(BrowserError.invalidURL(text)))
            return
        }
        urlText = url.absoluteString
        hasNavigated = true
        navigationCompletions.append(completion)
        isLoading = true
        load(url)
    }

    func evaluate(_ javaScript: String, completion: @escaping (Result<String, Error>) -> Void) {
        webView.evaluateJavaScript(javaScript) { value, error in
            if let error {
                completion(.failure(error))
            } else {
                completion(.success(Self.describe(value)))
            }
        }
    }

    func click(selector: String, completion: @escaping (Result<String, Error>) -> Void) {
        let script = """
        (function() {
            const el = document.querySelector(\(Self.jsString(selector)));
            if (!el) { return "__not_found__"; }
            el.click();
            return "clicked";
        })()
        """
        evaluate(script) { result in
            completion(Self.mapNotFound(result, selector: selector))
        }
    }

    /// Sets a field's value and fires input/change so reactive frameworks
    /// (React, Vue) notice the edit rather than silently ignoring it.
    func fill(selector: String, value: String, completion: @escaping (Result<String, Error>) -> Void) {
        let script = """
        (function() {
            const el = document.querySelector(\(Self.jsString(selector)));
            if (!el) { return "__not_found__"; }
            const setter = Object.getOwnPropertyDescriptor(el.__proto__, "value");
            if (setter && setter.set) {
                setter.set.call(el, \(Self.jsString(value)));
            } else {
                el.value = \(Self.jsString(value));
            }
            el.dispatchEvent(new Event("input", { bubbles: true }));
            el.dispatchEvent(new Event("change", { bubbles: true }));
            return "filled";
        })()
        """
        evaluate(script) { result in
            completion(Self.mapNotFound(result, selector: selector))
        }
    }

    /// Visible page text, or the text of one element when a selector is given.
    func text(selector: String?, completion: @escaping (Result<String, Error>) -> Void) {
        let script: String
        if let selector, !selector.isEmpty {
            script = """
            (function() {
                const el = document.querySelector(\(Self.jsString(selector)));
                return el ? el.innerText : "__not_found__";
            })()
            """
        } else {
            script = "document.body ? document.body.innerText : \"\""
        }
        evaluate(script) { result in
            completion(Self.mapNotFound(result, selector: selector ?? "body"))
        }
    }

    func html(completion: @escaping (Result<String, Error>) -> Void) {
        evaluate("document.documentElement.outerHTML") { completion($0) }
    }

    /// Polls until the selector matches or the timeout elapses.
    func waitForSelector(_ selector: String, timeout: TimeInterval, authorized: @escaping () -> Bool = { true },
                         completion: @escaping (Result<String, Error>) -> Void) {
        let deadline = Date().addingTimeInterval(max(0.1, timeout))

        func poll() {
            guard authorized() else {
                completion(.failure(CocoaError(.userCancelled)))
                return
            }
            let script = "document.querySelector(\(Self.jsString(selector))) ? \"found\" : \"__not_found__\""
            evaluate(script) { result in
                switch result {
                case .success(let value) where value == "found":
                    completion(.success("found"))
                case .failure(let error) where Date() >= deadline:
                    completion(.failure(error))
                default:
                    if Date() >= deadline {
                        completion(.failure(BrowserError.timedOut(selector)))
                    } else {
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) { poll() }
                    }
                }
            }
        }
        poll()
    }

    /// Captures the visible page as PNG data.
    func screenshot(completion: @escaping (Result<Data, Error>) -> Void) {
        let config = WKSnapshotConfiguration()
        webView.takeSnapshot(with: config) { image, error in
            if let error {
                completion(.failure(error))
                return
            }
            guard let image,
                  let tiff = image.tiffRepresentation,
                  let bitmap = NSBitmapImageRep(data: tiff),
                  let png = bitmap.representation(using: .png, properties: [:]) else {
                completion(.failure(BrowserError.snapshotFailed))
                return
            }
            completion(.success(png))
        }
    }

    // MARK: - Helpers

    private static func mapNotFound(_ result: Result<String, Error>, selector: String) -> Result<String, Error> {
        switch result {
        case .success(let value) where value == "__not_found__":
            return .failure(BrowserError.elementNotFound(selector))
        default:
            return result
        }
    }

    /// Encodes a Swift string as a JavaScript string literal, so selectors
    /// and values containing quotes can't break out of the script.
    static func jsString(_ value: String) -> String {
        guard let data = try? JSONSerialization.data(withJSONObject: [value]),
              let text = String(data: data, encoding: .utf8),
              text.count >= 2 else { return "\"\"" }
        return String(text.dropFirst().dropLast())
    }

    private static func describe(_ value: Any?) -> String {
        switch value {
        case nil, is NSNull: return ""
        case let string as String: return string
        case let number as NSNumber: return number.stringValue
        default:
            if let value,
               JSONSerialization.isValidJSONObject(value),
               let data = try? JSONSerialization.data(withJSONObject: value),
               let text = String(data: data, encoding: .utf8) {
                return text
            }
            return value.map { String(describing: $0) } ?? ""
        }
    }
}

extension BrowserModel: WKNavigationDelegate {
    func webView(
        _ webView: WKWebView,
        decidePolicyFor navigationAction: WKNavigationAction,
        preferences: WKWebpagePreferences,
        decisionHandler: @escaping (WKNavigationActionPolicy, WKWebpagePreferences) -> Void
    ) {
        preferences.allowsContentJavaScript = javaScriptEnabled
        decisionHandler(.allow, preferences)
    }

    func webView(_ webView: WKWebView, didStartProvisionalNavigation navigation: WKNavigation!) {
        isLoading = true
        syncNavigationState()
    }

    /// The status the page was served with, for the HTTP client's Browser visits list.
    func webView(
        _ webView: WKWebView,
        decidePolicyFor navigationResponse: WKNavigationResponse,
        decisionHandler: @escaping (WKNavigationResponsePolicy) -> Void
    ) {
        if navigationResponse.isForMainFrame, let http = navigationResponse.response as? HTTPURLResponse {
            lastMainFrameStatus = http.statusCode
        }
        recordNavigation(navigationResponse.response, isMainFrame: navigationResponse.isForMainFrame)
        decisionHandler(.allow)
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        if let url = webView.url {
            urlText = url.absoluteString
            BrowserVisitLog.shared.record(
                url: url,
                title: webView.title ?? pageTitle,
                statusCode: lastMainFrameStatus,
                userAgent: userAgent.string
            )
        }
        finishNavigation(.success(webView.url?.absoluteString ?? urlText))
        EventBus.shared.publish(APIEvent("browser.navigated", [
            "pane": id.uuidString,
            "url": urlText,
            "title": pageTitle,
        ]))
        WorkspaceStore.shared.scheduleSave()
    }

    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
        finishNavigation(.failure(error))
    }

    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
        finishNavigation(.failure(error))
    }

    /// Honour the certificate a user pinned for a saved Proxmox host.
    ///
    /// WKWebView runs its own trust evaluation and never consults URLSession's
    /// delegate, so pinning on the API client alone leaves the console — which
    /// is a web page on the very same self-signed host — failing TLS. A host
    /// could be discovered fine and then refuse to open.
    ///
    /// This is not a bypass. Anything the system already trusts is left to the
    /// system, and the only additional certificate accepted is the exact one
    /// the user confirmed for that exact host and port. An unpinned host, or a
    /// pinned host presenting a different certificate, is refused as before.
    func webView(
        _ webView: WKWebView,
        didReceive challenge: URLAuthenticationChallenge,
        completionHandler: @escaping (URLSession.AuthChallengeDisposition, URLCredential?) -> Void
    ) {
        guard challenge.protectionSpace.authenticationMethod == NSURLAuthenticationMethodServerTrust,
              let trust = challenge.protectionSpace.serverTrust else {
            completionHandler(.performDefaultHandling, nil)
            return
        }

        let pin = AppSettings.shared.pinnedFingerprint(
            forHost: challenge.protectionSpace.host,
            port: challenge.protectionSpace.port
        )

        switch PinnedTrust.evaluate(trust, against: pin) {
        case .systemTrusted:
            completionHandler(.performDefaultHandling, nil)
        case .pinned:
            completionHandler(.useCredential, URLCredential(trust: trust))
        case .refused:
            completionHandler(.performDefaultHandling, nil)
        }
    }
}

private struct WebViewRepresentable: NSViewRepresentable {
    let webView: WKWebView
    func makeNSView(context: Context) -> WKWebView { webView }
    func updateNSView(_ nsView: WKWebView, context: Context) {}
}

/// The panel's web view and its empty state.
///
/// Exists to observe the *tab's* model rather than the tab list. The panel
/// view around it holds a `BrowserTabsModel`, and `hasNavigated` is published
/// by `BrowserModel` — a different object. Reading it from there compiled and
/// looked right, but nothing invalidated the panel when a page finished
/// loading: the web view stayed at `opacity(0)` underneath the empty state
/// until some unrelated change — expanding the panel, resizing the window —
/// happened to re-evaluate the body and pick up the new value. That is why the
/// browser appeared to work only once the panel was expanded, and why the
/// address bar (which does observe the tab) updated while the page did not.
///
/// `BrowserPaneView` never had the bug because it takes the `BrowserModel`
/// directly, which is what this now does too.
private struct BrowserPanelContent: View {
    @ObservedObject var browser: BrowserModel
    let theme: Theme

    var body: some View {
        ZStack {
            // Identity follows the tab. Without it SwiftUI sees the same view
            // in the same slot when you switch tabs, calls updateNSView, and
            // the container keeps hosting the previous tab's web view — the
            // same trap the terminal dock hit with its sessions.
            WebViewRepresentable(webView: browser.webView)
                .id(browser.id)
                .opacity(browser.hasNavigated ? 1 : 0)
            if !browser.hasNavigated {
                BrowserEmptyState(theme: theme)
            }
        }
    }
}

private struct BrowserAddressField: View {
    @ObservedObject var model: BrowserModel
    let theme: Theme
    @FocusState private var focused: Bool

    var body: some View {
        TextField("Search or enter URL", text: $model.urlText)
            .focused($focused)
            .textFieldStyle(.plain)
            .font(.system(size: 12))
            .foregroundStyle(theme.textPrimary)
            .accessibilityLabel("Search or enter address")
            .onSubmit { model.loadCurrentText() }
            .padding(.horizontal, 9)
            .frame(height: 28)
            .background(RoundedRectangle(cornerRadius: 7).fill(theme.surface))
            .overlay {
                RoundedRectangle(cornerRadius: 7)
                    .strokeBorder(focused ? theme.textSecondary : theme.surfaceBorder)
                    .allowsHitTesting(false)
            }
    }
}

struct BrowserPaneView: View {
    @ObservedObject var model: BrowserModel
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.appThemeID) private var appThemeID

    @State private var compact = false

    var body: some View {
        let theme = Theme.current(for: colorScheme, themeID: appThemeID)
        VStack(spacing: 0) {
            HStack(spacing: PanelMetrics.iconGap) {
                if !compact {
                    BrowserNavigationButtons(model: model)
                }

                BrowserAddressField(model: model, theme: theme)

                if !compact {
                    Button(action: model.goHome) {
                        Image(systemName: "house")
                    }
                    .buttonStyle(PanelIconStyle())
                    .focusEffectDisabled()
                    .help("Home")
                    .accessibilityLabel("Home")
                } else {
                    Menu {
                        CompactBrowserCommands(model: model)
                        Button("Home", action: model.goHome)
                    } label: {
                        Image(systemName: "ellipsis.circle")
                    }
                    .menuStyle(.button)
                    .menuIndicator(.hidden)
                    .buttonStyle(PanelIconStyle())
                    .accessibilityLabel("Browser actions")
                }

                PopOutButton()
            }
            .foregroundStyle(theme.textSecondary)
            .padding(.horizontal, PanelMetrics.inset)
            .padding(.vertical, 6)

            FadedDivider()

            BrowserPanelContent(browser: model, theme: theme)
        }
        .background(theme.background)
        .onGeometryChange(for: Bool.self) { $0.size.width < 270 } action: { compact = $0 }
    }
}

// MARK: - Tabbed browser panel

/// A collection of browser tabs for the right-hand panel. Each tab owns its
/// own `WKWebView`, so switching tabs keeps every page alive and scrolled
/// where it was.
final class BrowserTabsModel: ObservableObject {
    /// In the order they are shown: the pinned ones first (see `BrowserTabPins`),
    /// then the rest in the order they were opened.
    @Published private(set) var tabs: [BrowserModel] = []
    /// The tabs that are pinned. A pin lasts as long as its tab. The panel's tabs
    /// are not saved, so after a relaunch it starts with one empty tab and no pins.
    @Published private(set) var pinned: Set<UUID> = []
    @Published var selectedID: UUID?

    var active: BrowserModel? {
        guard let selectedID else { return tabs.first }
        return tabs.first { $0.id == selectedID } ?? tabs.first
    }

    var pinnedTabs: [BrowserModel] { tabs.filter { pinned.contains($0.id) } }
    var unpinnedTabs: [BrowserModel] { tabs.filter { !pinned.contains($0.id) } }

    func isPinned(_ id: UUID) -> Bool { pinned.contains(id) }

    /// Pins a tab, which moves it in with the other pinned ones at the left of the
    /// strip, or lets it go. The tab being shown stays the one shown.
    func setPinned(_ pin: Bool, for id: UUID) {
        let before = tabs.map(\.id)
        let after = BrowserTabPins.setting(id, pinned: pin, in: before, pinnedIDs: pinned)
        pinned = after.pinnedIDs
        guard after.ids != before else { return }
        let byID = Dictionary(uniqueKeysWithValues: tabs.map { ($0.id, $0) })
        tabs = after.ids.compactMap { byID[$0] }
    }

    /// Pin or unpin, whichever it is not now — read when it is asked for, not
    /// when the menu that asks was drawn.
    func togglePin(_ id: UUID) {
        setPinned(!pinned.contains(id), for: id)
    }

    @discardableResult
    func newTab(url: String? = nil) -> BrowserModel {
        // A tab opened by hand starts empty; one opened for a link loads it.
        let model = BrowserModel(initialURL: url, autoLoad: false)
        tabs.append(model)
        selectedID = model.id
        EventBus.shared.publish(APIEvent("browser.tab.created", ["tab": model.id.uuidString]))
        return model
    }

    func closeTab(_ id: UUID) {
        guard let index = tabs.firstIndex(where: { $0.id == id }) else { return }
        tabs.remove(at: index)
        pinned.remove(id)
        if selectedID == id {
            // Prefer the neighbour on the left, the way browsers do.
            selectedID = tabs[max(0, index - 1)..<tabs.count].first?.id ?? tabs.last?.id
        }
        EventBus.shared.publish(APIEvent("browser.tab.closed", ["tab": id.uuidString]))
    }
}

/// The right-hand browser panel: a tab strip, a navigation row, and either a
/// live page or the empty state.
struct BrowserPanelView: View {
    @ObservedObject var model: BrowserTabsModel
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.appThemeID) private var appThemeID

    var body: some View {
        let theme = Theme.current(for: colorScheme, themeID: appThemeID)
        VStack(spacing: 0) {
            tabStrip(theme: theme)
            FadedDivider()
            if let active = model.active {
                BrowserNavigationRow(
                    model: active,
                    isPinned: model.isPinned(active.id),
                    onTogglePin: { model.togglePin(active.id) }
                )
                FadedDivider()
                BrowserPanelContent(browser: active, theme: theme)
            } else {
                BrowserEmptyState(theme: theme, newTab: { model.newTab() })
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .background(theme.background)
    }

    private func tabStrip(theme: Theme) -> some View {
        HStack(spacing: 6) {
            SelectedTabScroll(selected: model.active?.id) {
                HStack(spacing: 6) {
                    ForEach(model.pinnedTabs) { tab in
                        chip(for: tab).id(tab.id)
                    }
                    // A rule where the pinned tabs end, when there are tabs on both sides of it.
                    if !model.pinned.isEmpty, model.pinned.count < model.tabs.count {
                        Rectangle()
                            .fill(theme.surfaceBorder)
                            .frame(width: 1, height: 14)
                    }
                    ForEach(model.unpinnedTabs) { tab in
                        chip(for: tab).id(tab.id)
                    }
                }
            }

            Button {
                model.newTab()
            } label: {
                Image(systemName: "plus")
                    .font(.system(size: 12, weight: .medium))
            }
            .buttonStyle(PanelIconStyle())
            .focusEffectDisabled()
            .accessibilityLabel("New tab")
            .help("New tab")

            Spacer(minLength: 0)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 6)
    }

    private func chip(for tab: BrowserModel) -> some View {
        BrowserTabChip(
            tab: tab,
            isSelected: model.active?.id == tab.id,
            isPinned: model.isPinned(tab.id),
            onSelect: { model.selectedID = tab.id },
            onTogglePin: { model.togglePin(tab.id) },
            onClose: { model.closeTab(tab.id) }
        )
    }
}

/// One tab chip: favicon-ish glyph, title, and a close button.
///
/// A pinned tab has a pin for its glyph, is shorter, and has no close button, so
/// a stray click cannot close it; it is closed from its menu, where it is also
/// unpinned. The menu is the right-click one, and the "…" menu has the same
/// pin for the tab in front.
private struct BrowserTabChip: View {
    @ObservedObject var tab: BrowserModel
    let isSelected: Bool
    let isPinned: Bool
    let onSelect: () -> Void
    let onTogglePin: () -> Void
    let onClose: () -> Void

    /// Read here, from the tab this chip observes, and not handed down by the
    /// panel: the panel does not redraw when a page names itself, so a title it
    /// passed in would stay what it was when the strip was last drawn — "New
    /// tab" over a page that has loaded.
    private var title: String {
        tab.pageTitle.isEmpty ? "New tab" : tab.pageTitle
    }

    var body: some View {
        // A pinned tab is kept short, so several still leave room for the rest.
        PanelTab(title: title, icon: isPinned ? "pin.fill" : "globe", isSelected: isSelected,
                 closeSize: PanelMetrics.denseTarget, closeHelp: "Close tab",
                 titleLimit: isPinned ? 80 : 132,
                 // What a pinned tab's shortened title cannot say.
                 help: isPinned ? "\(title)\n\(tab.urlText)" : "",
                 select: onSelect, close: isPinned ? nil : onClose)
            .contextMenu {
                Button(isPinned ? "Unpin Tab" : "Pin Tab", action: onTogglePin)
                Divider()
                Button("Close Tab", action: onClose)
            }
    }
}

/// Back / forward / reload, the address field, and page actions.
private struct BrowserNavigationRow: View {
    @ObservedObject var model: BrowserModel
    /// Whether the tab this row is for is pinned, and what pins or unpins it.
    let isPinned: Bool
    let onTogglePin: () -> Void
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.appThemeID) private var appThemeID
    @State private var confirmClearData = false
    @State private var showSource = false
    @State private var showConsole = false
    @State private var showNetwork = false

    @State private var compact = false

    var body: some View {
        let theme = Theme.current(for: colorScheme, themeID: appThemeID)
        HStack(spacing: PanelMetrics.iconGap) {
            if !compact {
                BrowserNavigationButtons(model: model)
            }

            BrowserAddressField(model: model, theme: theme)

            if !compact {
                Button(action: openExternally) {
                    Image(systemName: "arrow.up.right")
                }
                .buttonStyle(PanelIconStyle())
                .focusEffectDisabled()
                .disabled(model.urlText.isEmpty)
                .help("Open in your default browser")
                .accessibilityLabel("Open in your default browser")
            }

            Menu {
                if compact {
                    CompactBrowserCommands(model: model)
                } else {
                    Button("Reload", action: model.reload)
                        .disabled(!model.hasNavigated)
                }
                Button("Home", action: model.goHome)

                Divider()

                Button(isPinned ? "Unpin Tab" : "Pin Tab", action: onTogglePin)

                Divider()

                Button("Zoom In") { model.zoomIn() }
                    .disabled(!model.canZoomIn)
                Button("Zoom Out") { model.zoomOut() }
                    .disabled(!model.canZoomOut)
                Button("Actual Size (\(model.zoomPercent)%)") { model.resetZoom() }
                    .disabled(model.zoomPercent == 100)

                Divider()

                Button("Print…") { model.printPage() }
                Button("Open in Default Browser", action: openExternally)
                    .disabled(model.urlText.isEmpty)
                Button("Copy Address") {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(model.urlText, forType: .string)
                }
                .disabled(model.urlText.isEmpty)

                Divider()

                Menu("Developer") {
                    Button("Show Web Inspector") { model.showWebInspector() }
                    Button("JavaScript Console…") { showConsole = true }
                    Button("View Page Source…") { showSource = true }
                    Button("Network…") { showNetwork = true }

                    Divider()

                    Picker("User Agent", selection: $model.userAgent) {
                        ForEach(BrowserUserAgent.allCases) { agent in
                            Text(agent.title).tag(agent)
                        }
                    }
                    Toggle("JavaScript", isOn: $model.javaScriptEnabled)

                    Divider()

                    Button("Hard Reload (Ignore Cache)") { model.hardReload() }
                    Button("Copy Screenshot") { model.copyScreenshotToPasteboard() }
                }

                Divider()

                Button("Clear Browsing Data…") { confirmClearData = true }
            } label: {
                Image(systemName: "ellipsis")
            }
            .menuStyle(.button)
            .buttonStyle(PanelIconStyle())
            .menuIndicator(.hidden)
            .fixedSize()
            .accessibilityLabel("Browser actions")
            .help("Browser actions")
        }
        .foregroundStyle(theme.textSecondary)
        .padding(.horizontal, 10)
        .padding(.vertical, 7)
        .onGeometryChange(for: Bool.self) { $0.size.width < 270 } action: { compact = $0 }
        .sheet(isPresented: $showSource) { BrowserSourceSheet(model: model).dismissOnOutsideClick() }
        .sheet(isPresented: $showConsole) { BrowserConsoleSheet(model: model).dismissOnOutsideClick() }
        .sheet(isPresented: $showNetwork) { BrowserNetworkSheet(model: model).dismissOnOutsideClick() }
        // Clearing is irreversible and hits every site, so it asks first.
        .confirmationDialog(
            "Clear browsing data?",
            isPresented: $confirmClearData,
            titleVisibility: .visible
        ) {
            Button("Clear Browsing Data", role: .destructive) {
                model.clearBrowsingData {}
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Removes cookies, caches and local storage for every site in this app's browser. Safari and other browsers are untouched.")
        }
    }

    private func openExternally() {
        if let url = BrowserModel.url(fromUserInput: model.urlText) {
            NSWorkspace.shared.open(url)
        }
    }
}

private struct BrowserNavigationButtons: View {
    @ObservedObject var model: BrowserModel

    var body: some View {
        Button(action: model.goBack) {
            Image(systemName: "chevron.left")
        }
        .buttonStyle(PanelIconStyle())
        .focusEffectDisabled()
        .disabled(!model.canGoBack)
        .accessibilityLabel("Back")
        .help("Back")

        Button(action: model.goForward) {
            Image(systemName: "chevron.right")
        }
        .buttonStyle(PanelIconStyle())
        .focusEffectDisabled()
        .disabled(!model.canGoForward)
        .accessibilityLabel("Forward")
        .help("Forward")

        Button {
            model.isLoading ? model.stop() : model.reload()
        } label: {
            Image(systemName: model.isLoading ? "xmark" : "arrow.clockwise")
        }
        .buttonStyle(PanelIconStyle())
        .focusEffectDisabled()
        .accessibilityLabel(model.isLoading ? "Stop loading" : "Reload")
        .help(model.isLoading ? "Stop loading" : "Reload")
        .disabled(!model.hasNavigated && !model.isLoading)
    }
}

private struct CompactBrowserCommands: View {
    @ObservedObject var model: BrowserModel

    var body: some View {
        Button("Back", action: model.goBack).disabled(!model.canGoBack)
        Button("Forward", action: model.goForward).disabled(!model.canGoForward)
        Button(model.isLoading ? "Stop Loading" : "Reload") {
            model.isLoading ? model.stop() : model.reload()
        }
        .disabled(!model.hasNavigated && !model.isLoading)
    }
}

private struct BrowserEmptyState: View {
    let theme: Theme
    var newTab: (() -> Void)? = nil

    var body: some View {
        ViewThatFits(in: .vertical) {
            VStack(spacing: 8) {
                Image(systemName: "globe")
                    .font(.system(size: 30, weight: .light))
                    .foregroundStyle(theme.textSecondary)
                Text("Start browsing")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(theme.textPrimary)
                if let newTab {
                    openButton(newTab)
                } else {
                    Text("Search or enter a URL above")
                        .font(.system(size: 12))
                        .foregroundStyle(theme.textSecondary)
                        .multilineTextAlignment(.center)
                }
            }
            .padding(8)
            if let newTab {
                openButton(newTab)
            } else {
                Color.clear
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func openButton(_ action: @escaping () -> Void) -> some View {
        Button("Open a new tab", action: action)
            .buttonStyle(PanelActionStyle())
    }
}
