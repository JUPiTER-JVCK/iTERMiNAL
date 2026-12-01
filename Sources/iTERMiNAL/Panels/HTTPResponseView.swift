import SwiftUI
import AppKit

extension HTTPStatusClass {
    /// A 2xx is green, a 3xx blue — a redirect is not a failure, and was drawn as
    /// a success — a 4xx orange, and a 5xx red.
    var color: Color {
        switch self {
        case .success: return .green
        case .redirect: return .blue
        case .clientError: return .orange
        case .serverError, .unknown: return .red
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
    @EnvironmentObject private var settings: AppSettings
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.appThemeID) private var appThemeID
    @Environment(\.openSettings) private var openSettings
    @AppStorage("httpResponseWrap") private var wrapLines = true
    @StateObject private var textController = ResponseTextController()
    @State private var headersExpanded = false
    @State private var copied = false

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
        .background(theme.background)
    }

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
                .foregroundStyle(theme.textSecondary.opacity(0.7))
            Spacer()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    // MARK: Errors

    private func errorView(_ error: HTTPClientError, theme: Theme) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Image(systemName: "exclamationmark.triangle")
                    .foregroundStyle(.orange)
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
            HStack(spacing: 8) {
                statusLine(response, theme: theme)
                Picker("Show", selection: $model.responseTab) {
                    Text("Body").tag(HTTPResponseTab.body)
                    Text("Extract").tag(HTTPResponseTab.extract)
                    Text("Connection").tag(HTTPResponseTab.connection)
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .fixedSize()
                .help("Body: the response as it came · Extract: links, images, media, files, tables, text, and a query box · Connection: protocol, TLS, timing, certificates and security headers")
                if let format = Self.dataFormat(of: response) {
                    Button("Open in Data") {
                        WorkspaceStore.shared.openInData(
                            text: String(decoding: response.body, as: UTF8.self),
                            title: URL(string: response.finalURL)?.lastPathComponent ?? "Response",
                            format: format
                        )
                    }
                    .buttonStyle(.plain)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(theme.textPrimary)
                    .help("Read the body as a tree in the Data panel")
                }
                Button("Save…") { model.extraction.saveBody(response) }
                    .buttonStyle(.plain)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(theme.textPrimary)
                    .help("Save the response body to a file")
            }
            .padding(.horizontal, 10)
            .padding(.top, 8)
            .padding(.bottom, 6)

            detailLine(response, theme: theme)

            switch model.responseTab {
            case .body:
                bodyTab(response, formatted: formatted, theme: theme)
            case .extract:
                FadedDivider()
                PageExtractView(extraction: model.extraction, response: response)
            case .connection:
                FadedDivider()
                ConnectionTabView(response: response)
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

    private func statusLine(_ response: HTTPResponseSummary, theme: Theme) -> some View {
        let statusClass = HTTPStatusClass(code: response.statusCode)
        return HStack(spacing: 8) {
            Text("\(response.statusCode)")
                .font(.system(size: 13, weight: .semibold, design: .monospaced))
                .foregroundStyle(statusClass.color)
                .help(statusClass.summary)
                .accessibilityLabel("Status \(response.statusCode), \(statusClass.summary)")
            Text(String(format: "%.0f ms", response.duration * 1000))
                .font(.system(size: 11, design: .monospaced))
                .foregroundStyle(theme.textSecondary)
            Text(ByteCountFormatter.string(fromByteCount: Int64(response.body.count), countStyle: .file))
                .font(.system(size: 11, design: .monospaced))
                .foregroundStyle(theme.textSecondary)
            if let summary = response.connection?.summary() {
                Button {
                    model.responseTab = .connection
                } label: {
                    Label(summary, systemImage: response.connection?.trust == .trusted ? "lock" : "lock.open")
                        .font(.system(size: 11, design: .monospaced))
                }
                .buttonStyle(.plain)
                .foregroundStyle(theme.textSecondary)
                .help("The connection: protocol, TLS, timing and certificates")
            }
            Spacer()
        }
    }

    /// Under the status: what kind of thing came back, and — when the request was
    /// redirected — where it was really from. Nothing at all when there is
    /// neither, so a plain response takes no extra line.
    @ViewBuilder
    private func detailLine(_ response: HTTPResponseSummary, theme: Theme) -> some View {
        let mediaType = HTTPAddress.mediaType(fromContentType: contentType(of: response))
        let redirect = HTTPAddress.redirectTarget(requested: model.lastRequestedURL ?? "", final: response.finalURL)
        if mediaType != nil || redirect != nil {
            HStack(spacing: 8) {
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
            .padding(.horizontal, 10)
            .padding(.bottom, 6)
        }
    }

    // MARK: Body tab

    private func bodyTab(
        _ response: HTTPResponseSummary,
        formatted: HTTPResponseFormatter.FormattedBody,
        theme: Theme
    ) -> some View {
        VStack(spacing: 0) {
            if !response.headers.isEmpty {
                headersSection(response, theme: theme)
            }
            if formatted.kind == .binary {
                // Its own view, so what it has chosen to show goes with the response.
                BinaryResponseView(model: model, response: response, contentType: contentType(of: response), theme: theme)
                    .id(response.startedAt)
            } else {
                textBody(formatted, theme: theme)
            }
        }
    }

    private func headersSection(_ response: HTTPResponseSummary, theme: Theme) -> some View {
        DisclosureGroup("Headers (\(response.headers.count))", isExpanded: $headersExpanded) {
            // Its own scroll, with a ceiling: a long list of headers is not allowed
            // to push the body out of the pane.
            ScrollView {
                VStack(alignment: .leading, spacing: 2) {
                    ForEach(response.headers) { header in
                        Text("\(header.name): \(header.value)")
                            .font(.system(size: 11, design: .monospaced))
                            .foregroundStyle(theme.textSecondary)
                            .textSelection(.enabled)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
            }
            .frame(maxHeight: 160)
            .padding(.top, 4)
        }
        .font(.system(size: 11, weight: .medium))
        .foregroundStyle(theme.textSecondary)
        .padding(.horizontal, 10)
        .padding(.bottom, 6)
    }

    private func textBody(_ formatted: HTTPResponseFormatter.FormattedBody, theme: Theme) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 10) {
                Button("Find") { textController.showFind() }
                    .buttonStyle(.plain)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(theme.textPrimary)
                    .help("Search the response (⌘F while it has the keyboard)")
                Toggle("Wrap", isOn: $wrapLines)
                    .toggleStyle(.checkbox)
                    .font(.system(size: 11))
                    .foregroundStyle(theme.textSecondary)
                    .help("Wrap long lines to the pane, or scroll sideways")
                Button(copied ? "Copied" : "Copy") { copy(formatted.text) }
                    .buttonStyle(.plain)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(theme.textPrimary)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 2)
                    .background(Capsule().fill(settings.accentColor.opacity(0.16)))
                Spacer(minLength: 0)
                if formatted.wasTruncated {
                    Text("Only the start is shown")
                        .font(.system(size: 11))
                        .foregroundStyle(.orange)
                        .help("Rendering stops at \(HTTPClientModel.maxRenderedCharacters) characters. Save… keeps the whole response.")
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
        .padding(.horizontal, 10)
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
                        .foregroundStyle(.orange)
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
                button("Open in Bytes") { model.openResponseInBytes() }
                    .help("See the bytes in the Bytes panel")
                button("Save…") { model.extraction.saveBody(response) }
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
