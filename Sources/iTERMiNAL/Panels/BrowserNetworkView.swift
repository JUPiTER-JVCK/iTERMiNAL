import SwiftUI
import AppKit

/// The page's traffic as the Browser could see it: the pages it was served and the
/// `fetch` / `XMLHttpRequest` calls its scripts made, with headers and bodies for
/// the calls. Images, styles and plain script loads are not in it — WebKit does not
/// tell the app about those. Safari's Web Inspector (Developer ▸ Show Web Inspector)
/// shows everything WebKit did, so the two can be read against each other.
struct BrowserNetworkSheet: View {
    @ObservedObject var model: BrowserModel
    @ObservedObject private var log: BrowserNetworkLog
    @Environment(\.dismiss) private var dismiss
    @State private var query = ""
    @State private var selection: UUID?
    @State private var note: String?

    init(model: BrowserModel) {
        self.model = model
        _log = ObservedObject(wrappedValue: model.network)
    }

    private var shown: [NetworkEntry] {
        NetworkCapture.filter(log.entries, query: query).reversed()
    }

    private var selected: NetworkEntry? {
        guard let selection else { return nil }
        return log.entries.first { $0.id == selection }
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 10) {
                Text("Network").font(.headline)
                Text("\(log.entries.count) captured").font(.caption).foregroundStyle(.secondary)
                Spacer()
                TextField("Filter", text: $query)
                    .textFieldStyle(.roundedBorder)
                    .frame(width: 200)
                Toggle("Record", isOn: $log.isRecording).toggleStyle(.switch).controlSize(.small)
                Button("Clear") {
                    log.clear()
                    selection = nil
                }
                .disabled(log.entries.isEmpty)
                Button("Done") { dismiss() }.keyboardShortcut(.defaultAction)
            }
            .padding(12)
            Divider()
            HSplitView {
                list.frame(minWidth: 320, idealWidth: 380)
                detail.frame(minWidth: 340)
            }
            if let note {
                Divider()
                Text(note)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 12).padding(.vertical, 6)
            }
        }
        .frame(minWidth: 860, minHeight: 500)
    }

    private var list: some View {
        Group {
            if shown.isEmpty {
                VStack(spacing: 6) {
                    Text(log.entries.isEmpty ? "Nothing captured yet" : "Nothing matches")
                        .foregroundStyle(.secondary)
                    if log.entries.isEmpty {
                        Text("Load a page or use it. Requests made from now on appear here.")
                            .font(.caption).foregroundStyle(.tertiary)
                            .multilineTextAlignment(.center)
                    }
                }
                .padding(24)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                List(shown, selection: $selection) { entry in
                    HStack(spacing: 8) {
                        Text(entry.status.map(String.init) ?? "—")
                            .font(.system(size: 11, weight: .semibold, design: .monospaced))
                            .foregroundStyle(Self.statusColor(entry))
                            .frame(width: 32, alignment: .leading)
                        Text(entry.method)
                            .font(.system(size: 11, design: .monospaced))
                            .frame(width: 52, alignment: .leading)
                        Text(entry.url)
                            .font(.system(size: 11))
                            .lineLimit(1).truncationMode(.middle)
                        Spacer(minLength: 4)
                        Text(entry.source.title)
                            .font(.system(size: 9))
                            .foregroundStyle(.secondary)
                    }
                    .tag(entry.id)
                }
            }
        }
    }

    private var detail: some View {
        Group {
            if let entry = selected {
                VStack(alignment: .leading, spacing: 0) {
                    actions(for: entry).padding(10)
                    Divider()
                    ScrollView {
                        VStack(alignment: .leading, spacing: 12) {
                            section("Request", "\(entry.method) \(entry.url)")
                            if !entry.requestHeaders.isEmpty {
                                section("Request headers", Self.text(entry.requestHeaders))
                            } else if entry.source == .navigation {
                                Text("WebKit does not tell the app what it sent for a page, so there are no request headers here.")
                                    .font(.caption).foregroundStyle(.secondary)
                            }
                            if let body = entry.requestBody, !body.isEmpty {
                                section("Request body", body)
                            }
                            section("Response", Self.responseLine(entry))
                            if !entry.responseHeaders.isEmpty {
                                section("Response headers", Self.text(entry.responseHeaders))
                            }
                            if let body = entry.responseBody, !body.isEmpty {
                                section(entry.bodyTruncated ? "Response body (cut short)" : "Response body", body)
                            } else if entry.source != .navigation {
                                Text("No body was kept for this response — it is not text, or the page's script could not read it.")
                                    .font(.caption).foregroundStyle(.secondary)
                            }
                        }
                        .padding(12)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
            } else {
                Text("Select a request")
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
    }

    private func actions(for entry: NetworkEntry) -> some View {
        HStack(spacing: 8) {
            Button("Send to \(RailItem.http.title)") {
                NetworkEntryActions.sendToHTTPClient(entry)
                note = "Loaded into Web Studio. Nothing was sent."
            }
            Button("Copy as cURL") {
                NetworkEntryActions.copy(NetworkEntryActions.curl(entry))
                note = "Copied as a cURL command."
            }
            Menu("Copy as Code") {
                ForEach(HTTPCodeExport.Language.allCases) { language in
                    Button(language.title) {
                        NetworkEntryActions.copy(HTTPCodeExport.code(for: entry.requestSpec, in: language))
                        note = "Copied as \(language.title) code."
                    }
                }
            }
            Menu("Network Tools") {
                tool("nmap — this port", NetworkTools.nmapCommand(for: entry.url))
                tool("nmap — this host", NetworkTools.nmapHostCommand(for: entry.url))
                Divider()
                tool("tshark — capture this host", NetworkTools.tsharkCommand(for: entry.url))
                tool("Wireshark — capture this host", NetworkTools.wiresharkCommand(for: entry.url))
                Divider()
                copyItem("Copy capture filter", NetworkTools.captureFilter(for: entry.url))
                copyItem("Copy display filter", NetworkTools.displayFilter(for: entry.url))
            }
            .disabled(NetworkTools.target(from: entry.url) == nil)
            Spacer()
        }
    }

    /// Types the command at the focused terminal's prompt. It is not run: scanning or
    /// capturing a host is for the person to start, on a network they may test.
    @ViewBuilder
    private func tool(_ title: String, _ command: String?) -> some View {
        if let command {
            Button(title) {
                let typed = NetworkEntryActions.typeInTerminal(command)
                note = typed
                    ? "Typed at the terminal's prompt, not run: \(command)"
                    : "No terminal is open, so the command was copied: \(command)"
            }
        }
    }

    @ViewBuilder
    private func copyItem(_ title: String, _ text: String?) -> some View {
        if let text {
            Button(title) {
                NetworkEntryActions.copy(text)
                note = "Copied: \(text)"
            }
        }
    }

    private func section(_ title: String, _ text: String) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title).font(.caption).foregroundStyle(.secondary)
            Text(text)
                .font(.system(size: 11, design: .monospaced))
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private static func text(_ headers: [HTTPHeaderField]) -> String {
        headers.map { "\($0.name): \($0.value)" }.joined(separator: "\n")
    }

    private static func responseLine(_ entry: NetworkEntry) -> String {
        var parts: [String] = []
        if let status = entry.status { parts.append("\(status)") }
        if !entry.mimeType.isEmpty { parts.append(entry.mimeType) }
        if let duration = entry.duration { parts.append("\(Int(duration)) ms") }
        if let failure = entry.failure { parts.append(failure) }
        return parts.isEmpty ? "No response recorded" : parts.joined(separator: " · ")
    }

    private static func statusColor(_ entry: NetworkEntry) -> Color {
        guard let status = entry.status else { return .secondary }
        switch status {
        case 200..<300: return .ink(.good)
        case 300..<400: return .ink(.redirect)
        case 400..<500: return .ink(.caution)
        default: return .ink(.danger)
        }
    }
}
