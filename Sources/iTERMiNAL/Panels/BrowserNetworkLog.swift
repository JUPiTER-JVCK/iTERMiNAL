import SwiftUI
import WebKit
import AppKit

/// What one Browser tab's page has asked for and been served, newest last.
///
/// Held in memory for the life of the tab and never written to disk: a captured
/// request carries whatever the page sent, tokens and cookies included. The HTTP
/// client's history masks those when a request is sent from here; this list does not,
/// so it is cleared with the tab, by its Clear button, and with Clear browsing data.
final class BrowserNetworkLog: ObservableObject {
    @Published private(set) var entries: [NetworkEntry] = []

    /// Whether new traffic is kept. Off, the page's script still runs but its
    /// reports are dropped.
    @Published var isRecording = true

    func append(_ entry: NetworkEntry) {
        guard isRecording else { return }
        entries.append(entry)
        if entries.count > NetworkCapture.maxEntries {
            entries.removeFirst(entries.count - NetworkCapture.maxEntries)
        }
    }

    func clear() {
        entries.removeAll()
    }
}

/// Receives what the injected script posts. Holds the log weakly: the web view's
/// content controller keeps its handlers alive, and a strong reference back would keep
/// the tab alive after it closes.
final class NetworkMessageHandler: NSObject, WKScriptMessageHandler {
    private weak var log: BrowserNetworkLog?

    init(log: BrowserNetworkLog) {
        self.log = log
    }

    func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage) {
        guard let entry = NetworkCapture.entry(fromMessage: message.body) else { return }
        DispatchQueue.main.async { [weak log] in log?.append(entry) }
    }
}

extension BrowserModel {
    /// A page the Browser was served: what WebKit tells the app about a response,
    /// which is the status and headers and not the body.
    func recordNavigation(_ response: URLResponse, isMainFrame: Bool) {
        guard let http = response as? HTTPURLResponse, let url = http.url?.absoluteString else { return }
        let headers = http.allHeaderFields.compactMap { key, value -> HTTPHeaderField? in
            guard let name = key as? String else { return nil }
            return HTTPHeaderField(name: name, value: String(describing: value))
        }.sorted { $0.name.lowercased() < $1.name.lowercased() }
        network.append(NetworkEntry(
            source: .navigation,
            method: "GET",
            url: url,
            status: http.statusCode,
            mimeType: http.mimeType ?? "",
            responseHeaders: headers
        ))
    }
}

// MARK: - Where an entry can go

/// What the Network view does with an entry: hand it to the HTTP client, copy it as a
/// command, or type a network tool's command into the focused terminal. Nothing here
/// runs a command: it is typed without Return, to be read and run by the person.
enum NetworkEntryActions {
    static func sendToHTTPClient(_ entry: NetworkEntry) {
        // Always the shared side panel (D43), never a split pane, asking first there
        // when its builder holds unsent work.
        let store = WorkspaceStore.shared
        store.openPanel(.http)
        store.panelHTTPClient.askToLoadNetworkEntry(entry)
    }

    static func copy(_ text: String) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
    }

    static func curl(_ entry: NetworkEntry) -> String {
        HTTPMessage.curlCommand(for: entry.requestSpec)
    }

    /// Types `command` at the focused terminal's prompt without running it. Where there
    /// is no terminal it goes to the clipboard instead. Returns which happened.
    @discardableResult
    static func typeInTerminal(_ command: String) -> Bool {
        if let session = WorkspaceStore.shared.focusedSession {
            session.send(text: command)
            return true
        }
        copy(command)
        return false
    }
}
