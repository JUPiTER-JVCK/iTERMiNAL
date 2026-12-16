import SwiftUI
import AppKit

extension HTTPStatusClass {
    /// A 2xx is green, a 3xx blue — a redirect is not a failure, and was drawn as
    /// a success — a 4xx orange, and a 5xx red.
    var color: Color {
        switch self {
        case .success: return .ink(.good)
        case .redirect: return .ink(.redirect)
        case .clientError: return .ink(.caution)
        case .serverError, .unknown: return .ink(.danger)
        case .informational: return .secondary
        }
    }
}

/// What came back: status, timing, size, collapsible headers, and the body
/// — pretty-printed when it parses as JSON, truncated with a visible marker
/// when it is large, searchable, and wrapped or scrolled sideways as asked.
/// Read-only throughout: it is never a text field, which would invite editing
/// content that was never going anywhere.
struct HTTPResponseView: View {
    @ObservedObject var model: HTTPClientModel
    /// Opens the pane's Compare Responses sheet. Compares responses the pane
    /// already holds; never sends.
    let compareResponses: () -> Void
    @EnvironmentObject private var settings: AppSettings
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.appThemeID) private var appThemeID
    @Environment(\.openSettings) private var openSettings
    @AppStorage("httpResponseWrap") private var wrapLines = true
    @StateObject private var textController = ResponseTextController()
    @State private var copied = false

    /// This view's height, read only to choose whether the detail line shows.
    @State private var height: CGFloat = 0

    var body: some View {
        let theme = Theme.current(for: colorScheme, themeID: appThemeID)
        Group {
            if model.isSending {
                sendingView(theme: theme)
            } else if let error = model.lastError {
                errorView(error, theme: theme)
            } else if let response = model.lastResponse, let formatted = model.lastFormatted {
                responseView(response, formatted: formatted, theme: theme)
            } else {
                emptyView(theme: theme)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { height = $0 }
        .background(theme.background)
    }

    /// The content type, header count and connection line under the tabs. A short
    /// response gives it up first (Phase 8): Extract says the kind, and the Headers
    /// and Connection tabs hold the rest.
    private var showsDetail: Bool { PanelFit.responseDetailLine(height: Double(height)) }

    private func sendingView(theme: Theme) -> some View {
        HStack(spacing: 6) {
            ProgressView()
                .controlSize(.small)
            Text("Sending…")
                .font(.system(size: 12))
                .foregroundStyle(theme.textSecondary)
        }
        .padding(10)
    }

    private func emptyView(theme: Theme) -> some View {
        VStack(spacing: 4) {
            Spacer()
            Text("Nothing sent yet")
                .font(.system(size: 12))
                .foregroundStyle(theme.textSecondary)
            Text("Return in the address field, or ⌘↩ anywhere in the pane, sends it.")
                .font(.system(size: 11))
                .foregroundStyle(theme.textSecondary)
            Spacer()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    // MARK: Errors

    private func errorView(_ error: HTTPClientError, theme: Theme) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Image(systemName: "exclamationmark.triangle")
                    .foregroundStyle(Color.ink(.caution))
                Text(error.errorDescription ?? "The request failed.")
                    .font(.system(size: 12))
                    .foregroundStyle(theme.textPrimary)
                    .textSelection(.enabled)
                Spacer()
            }
            errorActions(error, theme: theme)
        }
        .padding(10)
    }

    /// The one thing that mends each kind of error, as a button. Changing the
    /// address does not send it: the request goes out when it is sent.
    @ViewBuilder
    private func errorActions(_ error: HTTPClientError, theme: Theme) -> some View {
        switch error {
        case .plainHTTPBlocked:
            if let secure = HTTPAddress.upgradedToHTTPS(model.urlText) {
                actionButton("Use https:// instead", theme: theme) {
                    model.urlText = secure
                    model.clearError()
                }
                .help("Changes the address to \(secure). Press Send to try it.")
            }
        case .responseTooLarge:
            actionButton("Raise the size limit in Settings…", theme: theme) {
                SettingsNavigator.request(.http)
                openSettings()
            }
        case .timedOut:
            actionButton("Raise the timeout in Settings…", theme: theme) {
                SettingsNavigator.request(.http)
                openSettings()
            }
        case .invalidURL, .unsupportedScheme, .transport, .invalidMethod, .cancelled:
            EmptyView()
        }
    }

    private func actionButton(_ title: String, theme: Theme, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(theme.textPrimary)
                .padding(.horizontal, 9)
                .padding(.vertical, 3)
                .background(Capsule().fill(settings.accentColor.opacity(0.16)))
        }
        .buttonStyle(.plain)
    }

    // MARK: A response

    private func responseView(
        _ response: HTTPResponseSummary,
        formatted: HTTPResponseFormatter.FormattedBody,
        theme: Theme
    ) -> some View {
        VStack(spacing: 0) {
            responseHeader(response, theme: theme)

            switch model.responseTab {
            case .body:
                bodyTab(response, formatted: formatted, theme: theme)
            case .headers:
                FadedDivider()
                ResponseHeadersView(headers: response.headers, theme: theme)
            case .extract:
                FadedDivider()
                PageExtractView(
                    extraction: model.extraction, crawl: model.crawl, response: response,
                    proposeCrawl: { [model, settings] in model.proposeCrawl(settings: settings) }
                )
            case .connection:
                FadedDivider()
                ConnectionTabView(response: response, inspectAddress: model.openInIPCalculator)
            }
        }
    }

    /// JSON, YAML or TOML, by the response's declared type — the Data panel's
    /// way in for a response. Nil for anything else, or a body over its limit.
    static func dataFormat(of response: HTTPResponseSummary) -> DataFormat? {
        guard !response.body.isEmpty, response.body.count <= DataParsing.maxBytes else { return nil }
        let type = (response.headers.first { $0.name.lowercased() == "content-type" }?.value ?? "").lowercased()
        if type.contains("ndjson") || type.contains("jsonl") { return .jsonLines }
        if type.contains("json") { return .json }
        if type.contains("yaml") { return .yaml }
        if type.contains("toml") { return .toml }
        return nil
    }

    private func contentType(of response: HTTPResponseSummary) -> String? {
        response.headers.first { $0.name.lowercased() == "content-type" }?.value
    }

    /// Status, timing, size, the tabs and the actions, in whichever of these
    /// fits (item 01). Each value is one unbreakable line, the status code and a
    /// trust warning are always shown, and nothing is squeezed to make room.
    private func responseHeader(_ response: HTTPResponseSummary, theme: Theme) -> some View {
        ViewThatFits(in: .horizontal) {
            // One row, with the connection in it.
            VStack(spacing: 0) {
                HStack(spacing: PanelMetrics.compact) {
                    statusCode(response)
                    if !showsDetail { redirectMark(response) }
                    metrics(response, theme: theme)
                    connectionLink(response, theme: theme)
                    Spacer(minLength: 0)
                    tabChoice.fixedSize()
                    actions(response)
                }
                if showsDetail { detailLine(response, theme: theme, connection: false) }
            }
            // Values and actions, then the tabs.
            VStack(spacing: 0) {
                HStack(spacing: PanelMetrics.compact) {
                    statusCode(response)
                    if !showsDetail { redirectMark(response) }
                    trustWarning(response)
                    metrics(response, theme: theme)
                    Spacer(minLength: 0)
                    actions(response)
                }
                tabRow
                if showsDetail { detailLine(response, theme: theme, connection: true) }
            }
            // The actions in a menu.
            VStack(spacing: 0) {
                HStack(spacing: PanelMetrics.compact) {
                    statusCode(response)
                    if !showsDetail { redirectMark(response) }
                    trustWarning(response)
                    metrics(response, theme: theme)
                    Spacer(minLength: 0)
                    actionsMenu(response)
                }
                tabRow
                if showsDetail { detailLine(response, theme: theme, connection: true) }
            }
            // Timing and size on their own line.
            VStack(spacing: 0) {
                HStack(spacing: PanelMetrics.compact) {
                    statusCode(response)
                    if !showsDetail { redirectMark(response) }
                    trustWarning(response)
                    Spacer(minLength: 0)
                    actionsMenu(response)
                }
                HStack(spacing: PanelMetrics.compact) {
                    metrics(response, theme: theme)
                    Spacer(minLength: 0)
                }
                .padding(.top, PanelMetrics.iconGap)
                tabRow
                if showsDetail { detailLine(response, theme: theme, connection: true) }
            }
        }
        .padding(.horizontal, PanelMetrics.inset)
        .padding(.top, PanelMetrics.compact)
        .padding(.bottom, 6)
    }

    private var tabChoice: some View {
        PanelChoice(title: "Show",
                    options: [PanelChoiceOption(value: HTTPResponseTab.body, label: "Body"),
                              PanelChoiceOption(value: HTTPResponseTab.headers, label: "Headers"),
                              PanelChoiceOption(value: HTTPResponseTab.extract, label: "Extract"),
                              PanelChoiceOption(value: HTTPResponseTab.connection, label: "Connection")],
                    selection: $model.responseTab)
        .help("Body: the response as it came · Headers: every header line, in order, with search and copy · Extract: links, images, media, files, tables, text, and a query box · Connection: protocol, TLS, timing, certificates and security headers")
    }

    private var tabRow: some View {
        HStack {
            tabChoice
            Spacer(minLength: 0)
        }
        .padding(.top, 6)
    }

    /// Where the detail line is left out, the one thing in it that is not a tab
    /// away: that the response came from another address (review H1).
    @ViewBuilder
    private func redirectMark(_ response: HTTPResponseSummary) -> some View {
        if let redirect = HTTPAddress.redirectTarget(requested: model.lastRequestedURL ?? "", final: response.finalURL) {
            Image(systemName: "arrow.turn.down.right")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(Color.ink(.caution))
                .help("Redirected: this response came from \(redirect)")
                .accessibilityElement()
                .accessibilityLabel("Redirected: the response came from \(redirect)")
        }
    }

    private func statusCode(_ response: HTTPResponseSummary) -> some View {
        let statusClass = HTTPStatusClass(code: response.statusCode)
        return Text("\(response.statusCode)")
            .font(.system(size: 13, weight: .semibold, design: .monospaced))
            .foregroundStyle(statusClass.color)
            .fixedSize()
            .help(statusClass.summary)
            .accessibilityLabel("Status \(response.statusCode), \(statusClass.summary)")
    }

    private func metrics(_ response: HTTPResponseSummary, theme: Theme) -> some View {
        HStack(spacing: PanelMetrics.compact) {
            Text(String(format: "%.0f ms", response.duration * 1000))
            Text(ByteCountFormatter.string(fromByteCount: Int64(response.body.count), countStyle: .file))
        }
        .font(.system(size: 11, design: .monospaced))
        .foregroundStyle(theme.textSecondary)
        .lineLimit(1)
        .fixedSize()
    }

    @ViewBuilder
    private func connectionLink(_ response: HTTPResponseSummary, theme: Theme) -> some View {
        if let summary = response.connection?.summary() {
            // A refused certificate differs from an unknown one by icon and
            // colour here, and by name for VoiceOver (review R4 F3): a label's
            // icon is not spoken, and the summary text holds no trust word.
            let trust = response.connection?.trust
            let refused: Bool = { if case .refused? = trust { return true }; return false }()
            let spoken = trust == .trusted ? "trusted" : refused ? "not trusted" : "trust not known"
            Button {
                model.responseTab = .connection
            } label: {
                Label(summary, systemImage: trust == .trusted ? "lock" : refused ? "lock.slash" : "lock.open")
                    .font(.system(size: 11, design: .monospaced))
                    .lineLimit(1)
                    .fixedSize()
                    .frame(minHeight: PanelMetrics.iconTarget)
            }
            .buttonStyle(.plain)
            .foregroundStyle(refused ? Color.ink(.caution) : theme.textSecondary)
            .help(refused ? "Not trusted. The connection: protocol, TLS, timing and certificates"
                          : "The connection: protocol, TLS, timing and certificates")
            .accessibilityLabel("Connection \(summary), \(spoken)")
        }
    }

    /// Where the connection summary has left the row, a failed trust stays on it.
    @ViewBuilder
    private func trustWarning(_ response: HTTPResponseSummary) -> some View {
        // Only what the system refused: a resumed session is often never asked about.
        if case .refused? = response.connection?.trust {
            Button {
                model.responseTab = .connection
            } label: {
                Label("Not trusted", systemImage: "lock.open")
                    .font(.system(size: 11, weight: .semibold))
                    .lineLimit(1)
                    .fixedSize()
                    .frame(minHeight: PanelMetrics.iconTarget)
            }
            .buttonStyle(.plain)
            .foregroundStyle(Color.ink(.caution))
            .help("The connection: protocol, TLS, timing and certificates")
        }
    }

    private func openInData(_ response: HTTPResponseSummary, format: DataFormat) {
        WorkspaceStore.shared.openInData(
            text: String(decoding: response.body, as: UTF8.self),
            title: URL(string: response.finalURL)?.lastPathComponent ?? "Response",
            format: format
        )
    }

    /// The same actions in every tab (spec 5.5): none of them depends on what
    /// the response area is showing, and none sends anything.
    private func actions(_ response: HTTPResponseSummary) -> some View {
        HStack(spacing: PanelMetrics.compact) {
            if let format = Self.dataFormat(of: response) {
                Button("Inspect Data") { openInData(response, format: format) }
                    .help("Read the body as a tree in the Data panel")
            }
            Button("Save Response…") { model.extraction.saveBody(response) }
                .help("Save the whole response body to a file, not only what is shown")
            Button("Compare…", action: compareResponses)
                .help("Compare Responses: two responses this pane already has, side by side. Nothing is sent.")
                .accessibilityLabel("Compare Responses")
        }
        .buttonStyle(PanelActionStyle(height: PanelMetrics.iconTarget, horizontalPadding: 8, fontSize: 11))
        .fixedSize()
    }

    private func actionsMenu(_ response: HTTPResponseSummary) -> some View {
        Menu("Actions") {
            if let format = Self.dataFormat(of: response) {
                Button("Inspect Data") { openInData(response, format: format) }
            }
            Button("Save Response…") { model.extraction.saveBody(response) }
            Button("Compare Responses…", action: compareResponses)
        }
        .font(.system(size: 11, weight: .medium))
        .fixedSize()
    }

    /// Under the status: what kind of thing came back, how many headers (a way
    /// to the Headers tab, where Body used to show them), where it really came
    /// from after a redirect, and the connection when the row above has no room.
    @ViewBuilder
    private func detailLine(_ response: HTTPResponseSummary, theme: Theme, connection: Bool) -> some View {
        let mediaType = HTTPAddress.mediaType(fromContentType: contentType(of: response))
        let redirect = HTTPAddress.redirectTarget(requested: model.lastRequestedURL ?? "", final: response.finalURL)
        if mediaType != nil || redirect != nil || !response.headers.isEmpty
            || (connection && response.connection?.summary() != nil) {
            HStack(spacing: PanelMetrics.compact) {
                if let mediaType {
                    Text(mediaType)
                        .font(.system(size: 10, weight: .medium, design: .monospaced))
                        .foregroundStyle(theme.textSecondary)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 1)
                        .background(Capsule().fill(theme.surface))
                        .lineLimit(1)
                        .help("The Content-Type the server sent")
                }
                if !response.headers.isEmpty && model.responseTab != .headers {
                    Button(ResponseHeaderFilter.countLabel(shown: response.headers.count, total: response.headers.count)) {
                        model.responseTab = .headers
                    }
                    .buttonStyle(.plain)
                    .font(.system(size: 10, design: .monospaced))
                    .foregroundStyle(theme.textSecondary)
                    .lineLimit(1)
                    .fixedSize()
                    .help("Show the response headers")
                }
                if connection, let summary = response.connection?.summary() {
                    Button(summary) { model.responseTab = .connection }
                        .buttonStyle(.plain)
                        .font(.system(size: 10, design: .monospaced))
                        .foregroundStyle(theme.textSecondary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                        .help("The connection: protocol, TLS, timing and certificates · \(summary)")
                }
                if let redirect {
                    Image(systemName: "arrow.turn.down.right")
                        .font(.system(size: 10))
                        .foregroundStyle(theme.textSecondary)
                    Text(redirect)
                        .font(.system(size: 11, design: .monospaced))
                        .foregroundStyle(theme.textSecondary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                        .textSelection(.enabled)
                        .help("Redirected: this response came from \(redirect)")
                }
                Spacer(minLength: 0)
            }
            .frame(minWidth: 0, idealWidth: 0)
            .padding(.top, 6)
        }
    }

    // MARK: Body tab

    private func bodyTab(
        _ response: HTTPResponseSummary,
        formatted: HTTPResponseFormatter.FormattedBody,
        theme: Theme
    ) -> some View {
        VStack(spacing: 0) {
            if formatted.kind == .binary {
                // Its own view, so what it has chosen to show goes with the response.
                BinaryResponseView(model: model, response: response, contentType: contentType(of: response), theme: theme)
                    .id(response.startedAt)
            } else {
                textBody(formatted, theme: theme)
            }
        }
    }

    private func textBody(_ formatted: HTTPResponseFormatter.FormattedBody, theme: Theme) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 10) {
                Button("Find") { textController.showFind() }
                    .buttonStyle(PanelActionStyle(height: PanelMetrics.iconTarget, horizontalPadding: 8, fontSize: 11))
                    .help("Search the response (⌘F while it has the keyboard)")
                Toggle("Wrap", isOn: $wrapLines)
                    .toggleStyle(.checkbox)
                    .font(.system(size: 11))
                    .foregroundStyle(theme.textSecondary)
                    .help("Wrap long lines to the pane, or scroll sideways")
                Button(copied ? "Copied" : "Copy") { copy(formatted.text) }
                    .buttonStyle(PanelActionStyle(height: PanelMetrics.iconTarget, horizontalPadding: 8, fontSize: 11))
                Spacer(minLength: 0)
                if formatted.wasTruncated {
                    Text("Only the start is shown")
                        .font(.system(size: 11))
                        .foregroundStyle(Color.ink(.caution))
                        .help("Rendering stops at \(HTTPClientModel.maxRenderedCharacters) characters. Save Response… keeps the whole response.")
                }
            }

            ResponseTextView(
                text: formatted.text,
                wrap: wrapLines,
                textColor: NSColor(theme.textPrimary),
                controller: textController
            )
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .padding(8)
        .background(
            // The composer's opaque input-field colour, so a block of fetched
            // text reads as part of the same family as the rest of the app,
            // the same reasoning `CodeBlockView` already uses for AI replies.
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(Color(hex: Theme.inputFieldHex(for: colorScheme, themeID: appThemeID)))
        )
        .padding(.horizontal, PanelMetrics.inset)
        .padding(.bottom, 10)
    }

    private func copy(_ text: String) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
        copied = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) { copied = false }
    }
}

/// A response that is not text: what it is, and what can be done with it. A
/// picture is drawn only when asked for, and only within the limits previews in
/// the Extract tab keep to — a picture is a file a stranger made, and the system
/// decodes it.
private struct BinaryResponseView: View {
    @ObservedObject var model: HTTPClientModel
    let response: HTTPResponseSummary
    let contentType: String?
    let theme: Theme
    @EnvironmentObject private var settings: AppSettings
    @State private var image: NSImage?
    @State private var problem: String?

    private var mediaType: String {
        HTTPAddress.mediaType(fromContentType: contentType) ?? "unknown type"
    }

    /// Why this cannot be shown as a picture, or nil if it can.
    private var previewRefusal: String? {
        guard mediaType.hasPrefix("image/") else { return nil }
        if let reason = ImagePreviewPolicy.refusal(contentType: contentType) { return reason }
        if Int64(response.body.count) > ImagePreviewPolicy.maxBytes {
            return "larger than \(ImagePreviewPolicy.maxBytes / 1_000_000) MB"
        }
        return nil
    }

    private var canPreview: Bool {
        mediaType.hasPrefix("image/") && previewRefusal == nil
    }

    var body: some View {
        VStack(spacing: 10) {
            if let image {
                ScrollView([.horizontal, .vertical]) {
                    Image(nsImage: image)
                        .resizable()
                        .scaledToFit()
                        .frame(maxWidth: 640, maxHeight: 480)
                        .padding(4)
                }
                .frame(maxHeight: .infinity)
            } else {
                Spacer(minLength: 0)
                Image(systemName: mediaType.hasPrefix("image/") ? "photo" : "doc")
                    .font(.system(size: 28))
                    .foregroundStyle(theme.textSecondary)
                Text("Not text")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(theme.textPrimary)
                Text("\(mediaType) · \(ByteCountFormatter.string(fromByteCount: Int64(response.body.count), countStyle: .file))")
                    .font(.system(size: 11, design: .monospaced))
                    .foregroundStyle(theme.textSecondary)
                if let reason = previewRefusal {
                    Text("Not shown as a picture: \(reason).")
                        .font(.system(size: 11))
                        .foregroundStyle(theme.textSecondary)
                }
                if let problem {
                    Text(problem)
                        .font(.system(size: 11))
                        .foregroundStyle(Color.ink(.caution))
                }
                Spacer(minLength: 0)
            }

            HStack(spacing: 10) {
                if canPreview, image == nil {
                    button("Show Image") { showImage() }
                        .help("Decode and draw this picture. It is the system's image code reading a file a server sent.")
                }
                if image != nil {
                    button("Hide Image") { image = nil }
                }
                button("Open in #HEX") { model.openResponseInBytes() }
                    .help("See the bytes in the #HEX panel")
                button("Save Response…") { model.extraction.saveBody(response) }
            }
            .padding(.bottom, 4)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(10)
    }

    private func button(_ title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(theme.textPrimary)
                .padding(.horizontal, 9)
                .padding(.vertical, 3)
                .background(Capsule().fill(settings.accentColor.opacity(0.16)))
        }
        .buttonStyle(.plain)
    }

    private func showImage() {
        switch ImageThumbnail.make(from: response.body, longerSide: 1_280) {
        case .success(let picture):
            image = picture
            problem = nil
        case .failure(let failure):
            problem = "Couldn't show it: \(failure.message)."
        }
    }
}
