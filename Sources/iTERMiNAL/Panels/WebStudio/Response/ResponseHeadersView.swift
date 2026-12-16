import AppKit
import SwiftUI

/// Response › Headers: every header the selected response holds, in the order the
/// model holds them, with a search and copy (spec 5.2, V17).
///
/// The model gets its headers from `HTTPURLResponse.allHeaderFields`: macOS has
/// already joined a repeated header (two `Set-Cookie`) into one value with ", ",
/// and the executor sorts them by name. The raw lines are not available from
/// URLSession, so the view says so rather than implying wire order (A39).
///
/// Read-only. It shows only what `HTTPResponseSummary.headers` already holds;
/// nothing is logged or saved, and the clipboard is written only on a click.
struct ResponseHeadersView: View {
    let headers: [HTTPHeaderField]
    let theme: Theme

    @State private var query = ""
    @State private var copiedID: UUID?
    @State private var copiedAll = false

    var body: some View {
        let shown = ResponseHeaderFilter.filter(headers, query: query)
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: PanelMetrics.compact) {
                TextField("Search headers", text: $query)
                    .textFieldStyle(.roundedBorder)
                    .font(.system(size: 11))
                    .frame(minWidth: 120, maxWidth: 260)
                    .accessibilityLabel("Search response headers")
                    .disabled(headers.isEmpty)
                Text(ResponseHeaderFilter.countLabel(shown: shown.count, total: headers.count))
                    .font(.system(size: 11, design: .monospaced))
                    .foregroundStyle(theme.textSecondary)
                    .lineLimit(1)
                    .fixedSize()
                Spacer(minLength: 0)
                Button(copiedAll ? "Copied" : "Copy All") { copyAll(shown) }
                    .buttonStyle(PanelActionStyle(height: PanelMetrics.iconTarget, horizontalPadding: 8, fontSize: 11))
                    .disabled(shown.isEmpty)
                    .fixedSize()
                    .help("Copy the headers shown, one per line, in order")
            }

            if !headers.isEmpty {
                Text("Sorted by name. A header sent more than once arrives as one line, its values joined by commas, as macOS hands it over.")
                    .font(.system(size: 10))
                    .foregroundStyle(theme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if headers.isEmpty {
                absent("This response has no headers.")
            } else if shown.isEmpty {
                absent("No headers match “\(query.trimmingCharacters(in: .whitespacesAndNewlines))”.")
            } else {
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 0) {
                        ForEach(shown) { header in
                            row(header)
                            Divider().opacity(0.4)
                        }
                    }
                }
            }
        }
        .padding(.horizontal, PanelMetrics.inset)
        .padding(.vertical, 8)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Response Headers")
        // A new response starts with an empty search.
        .onChange(of: headers.map(\.id)) { _, _ in
            query = ""
            copiedID = nil
        }
    }

    private func row(_ header: HTTPHeaderField) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: PanelMetrics.compact) {
            // One selectable line, so a selection can run across name and value.
            (Text(header.name).fontWeight(.semibold).foregroundColor(theme.textPrimary)
                + Text(": ").foregroundColor(theme.textSecondary)
                + Text(header.value).foregroundColor(theme.textSecondary))
                .font(.system(size: 11, design: .monospaced))
                .textSelection(.enabled)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
            Button { copy(header) } label: {
                Text(copiedID == header.id ? "Copied" : "Copy")
                    .font(.system(size: 10, weight: .medium))
                    .frame(minWidth: PanelMetrics.iconTarget, minHeight: PanelMetrics.iconTarget)
                    .contentShape(Rectangle())
            }
                .buttonStyle(.plain)
                .foregroundStyle(theme.textSecondary)
                .fixedSize()
                .help("Copy this header line")
                .accessibilityLabel("Copy \(header.name)")
        }
        .padding(.vertical, 3)
    }

    private func absent(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 11))
            .foregroundStyle(theme.textSecondary)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .padding(.top, 6)
    }

    private func copy(_ header: HTTPHeaderField) {
        put(ResponseHeaderFilter.line(header))
        copiedID = header.id
        // "Copied" replaces the button's text, which VoiceOver does not read
        // under its own label (review R4 F7).
        AccessibilityNotification.Announcement("Copied \(header.name)").post()
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) {
            if copiedID == header.id { copiedID = nil }
        }
    }

    private func copyAll(_ shown: [HTTPHeaderField]) {
        put(ResponseHeaderFilter.text(shown))
        copiedAll = true
        AccessibilityNotification.Announcement("Copied \(shown.count) headers").post()
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) { copiedAll = false }
    }

    private func put(_ text: String) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
    }
}
