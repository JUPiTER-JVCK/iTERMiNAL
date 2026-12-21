import SwiftUI
import AppKit

/// The sidebar's Browser visits list (stored as `cache`): the pages the built-in Browser has
/// loaded, newest first. A click selects and sends nothing. Fetch again asks the site for the
/// page, with the Browser's user agent (and its cookies, when Send cookies is on), and the
/// response fills Body, Extract and Connection as any other request's does. What was sent
/// shows in the builder, cookies included, before the answer arrives.
struct HTTPCacheListView: View {
    @ObservedObject var model: HTTPClientModel
    @ObservedObject private var library: HTTPLibraryState
    @ObservedObject private var log = BrowserVisitLog.shared
    @State private var confirmingClear = false
    @EnvironmentObject private var settings: AppSettings
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.appThemeID) private var appThemeID
    /// Off by default, so a fetch does not carry a signed-in session unless that is the point.
    /// Kept across launches, and shared by every pane.
    @AppStorage("httpCacheSendCookies") private var sendCookies = false

    init(model: HTTPClientModel) {
        self.model = model
        library = model.library
    }

    var body: some View {
        let theme = Theme.current(for: colorScheme, themeID: appThemeID)
        VStack(spacing: 0) {
            if log.visits.isEmpty {
                VStack(spacing: 6) {
                    Spacer()
                    Text("No pages loaded yet")
                        .font(.system(size: 12))
                        .foregroundStyle(theme.textSecondary)
                    Text("Pages you open in the Browser are listed here. Select one, then choose Fetch again to look at it here.")
                        .font(.system(size: 11))
                        .foregroundStyle(theme.textSecondary)
                        .multilineTextAlignment(.center)
                    Spacer()
                }
                .padding(.horizontal, 12)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                searchField(theme: theme)
                FadedDivider()
                list(theme: theme)
                FadedDivider()
                footer(theme: theme)
            }
        }
        .background(theme.background)
        .confirmationDialog("Clear browser visits?", isPresented: $confirmingClear, titleVisibility: .visible) {
            Button("Clear Visits", role: .destructive) {
                log.clear()
                library.visit = nil
                library.visitQuery = ""
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("This clears the entire visits list across Web Studio panes, including filtered-out visits. Open pages and cookies are unchanged.")
        }
    }

    /// The chosen visit, only while the filter still shows it.
    private var chosen: BrowserVisit? {
        BrowserVisitLog.visible(log.visits, query: library.visitQuery).first { $0.id == library.visit }
    }

    private func fetch(_ visit: BrowserVisit) {
        model.askToFetch(visit, settings: settings, sendCookies: sendCookies)
    }

    private func footer(theme: Theme) -> some View {
        VStack(alignment: .leading, spacing: PanelMetrics.compact) {
            Text(chosen.map { HTTPRedaction.redactedURL($0.url) } ?? "Select a visit to fetch it again.")
                .font(.system(size: 11))
                .foregroundStyle(theme.textSecondary)
                .lineLimit(2)
                .truncationMode(.middle)
            Toggle("Send cookies", isOn: $sendCookies)
                .toggleStyle(.checkbox)
                .font(.system(size: 11))
                .foregroundStyle(theme.textPrimary)
                .help("Send the Browser's cookies for the page with the fetch, as if signed in. Off, the site sees no session.")
            HStack {
                Button("Fetch again") { if let chosen { fetch(chosen) } }
                    .buttonStyle(PanelActionStyle(height: PanelMetrics.iconTarget, horizontalPadding: 8, fontSize: 11))
                    .disabled(chosen == nil || model.isBusy)
                    .help("Sends a GET for the selected page and replaces the request in the builder")
                Spacer()
                Button("Clear Visits…") { confirmingClear = true }
                    .buttonStyle(PanelActionStyle(height: PanelMetrics.iconTarget, horizontalPadding: 8, fontSize: 11))
                    .help("Removes the list. The Browser's own pages and cookies are not touched.")
            }
        }
        .padding(PanelMetrics.compact)
    }

    private func searchField(theme: Theme) -> some View {
        HStack(spacing: 6) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 11))
                .foregroundStyle(theme.textSecondary)
            TextField("Filter pages", text: $library.visitQuery)
                .textFieldStyle(.plain)
                .font(.system(size: 12))
            if !library.visitQuery.isEmpty {
                Button {
                    library.visitQuery = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 11))
                        .foregroundStyle(theme.textSecondary)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Clear the filter")
            }
        }
        .padding(.horizontal, PanelMetrics.inset)
        .padding(.vertical, 6)
    }

    @ViewBuilder
    private func list(theme: Theme) -> some View {
        let shown = BrowserVisitLog.visible(log.visits, query: library.visitQuery)
        if shown.isEmpty {
            VStack {
                Spacer()
                Text("Nothing matches “\(library.visitQuery.trimmingCharacters(in: .whitespaces))”")
                    .font(.system(size: 12))
                    .foregroundStyle(theme.textSecondary)
                Spacer()
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            // AppKit can report selection while SwiftUI is updating the list.
            // Deliver changes in order after that update, on the originating pane.
            let selection = Binding<UUID?>(get: { library.visit }, set: { [library] id in
                DispatchQueue.main.async {
                    if library.visit != id { library.visit = id }
                }
            })
            List(shown, selection: selection) { visit in
                CacheRow(visit: visit, theme: theme)
                    .tag(visit.id)
                    .contentShape(Rectangle())
                    .help(HTTPRedaction.redactedURL(visit.url))
                    .contextMenu {
                        Button(sendCookies ? "Fetch Again with Cookies" : "Fetch Again without Cookies") { fetch(visit) }
                            .disabled(model.isBusy)
                        Button("Copy Address") {
                            NSPasteboard.general.clearContents()
                            NSPasteboard.general.setString(visit.url, forType: .string)
                        }
                        Divider()
                        Button("Remove", role: .destructive) { log.remove(visit) }
                    }
            }
            .listStyle(.inset)
            .scrollContentBackground(.hidden)
        }
    }
}

private struct CacheRow: View {
    let visit: BrowserVisit
    let theme: Theme

    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            VStack(alignment: .leading, spacing: 1) {
                Text(visit.title.isEmpty ? host : visit.title)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(theme.textPrimary)
                    .lineLimit(1)
                Text(HTTPRedaction.redactedURL(visit.url))
                    .font(.system(size: 10))
                    .foregroundStyle(theme.textSecondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
            Spacer(minLength: 6)
            VStack(alignment: .trailing, spacing: 1) {
                Text(HTTPHistoryList.ageLabel(for: visit.visitedAt))
                    .font(.system(size: 10))
                    .foregroundStyle(theme.textSecondary)
                    .help(visit.visitedAt.formatted(date: .abbreviated, time: .standard))
                if let status = visit.statusCode {
                    Text("\(status)")
                        .font(.system(size: 10, weight: .medium, design: .monospaced))
                        .foregroundStyle(HTTPStatusClass(code: status).color)
                }
            }
        }
        .padding(.vertical, 2)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var host: String { URL(string: visit.url)?.host ?? visit.url }
}
