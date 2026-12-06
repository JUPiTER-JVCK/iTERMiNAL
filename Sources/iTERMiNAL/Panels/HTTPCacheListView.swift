import SwiftUI
import AppKit

/// The sidebar's Cache list: the pages the built-in Browser has loaded, newest first. A click
/// asks the site for the page again, with the Browser's user agent (and its cookies, when
/// Send cookies is on), and the
/// response fills Body, Extract and Connection as any other request's does.
///
/// This is the one list in the sidebar where a click sends something: the whole point of the
/// list is to look at a page, and the request is a plain GET of an address the Browser already
/// opened. What was sent shows in the builder, cookies included, before the answer arrives.
struct HTTPCacheListView: View {
    @ObservedObject var model: HTTPClientModel
    @ObservedObject private var log = BrowserVisitLog.shared
    @EnvironmentObject private var settings: AppSettings
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.appThemeID) private var appThemeID
    @State private var query = ""
    /// Off by default, so a fetch does not carry a signed-in session unless that is the point.
    /// Kept across launches, and shared by every pane.
    @AppStorage("httpCacheSendCookies") private var sendCookies = false

    var body: some View {
        let theme = Theme.current(for: colorScheme, themeID: appThemeID)
        VStack(spacing: 0) {
            if log.visits.isEmpty {
                VStack(spacing: 6) {
                    Spacer()
                    Text("No pages loaded yet")
                        .font(.system(size: 12))
                        .foregroundStyle(theme.textSecondary)
                    Text("Pages you open in the Browser are listed here. Click one to fetch it again and look at it here.")
                        .font(.system(size: 11))
                        .foregroundStyle(theme.textSecondary.opacity(0.8))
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
                HStack {
                    Toggle("Send cookies", isOn: $sendCookies)
                        .toggleStyle(.checkbox)
                        .font(.system(size: 11))
                        .foregroundStyle(theme.textSecondary)
                        .help("Send the Browser's cookies for the page with the fetch, as if signed in. Off, the site sees no session.")
                    Spacer()
                    Button("Clear Cache List", role: .destructive) { log.clear() }
                        .buttonStyle(.plain)
                        .font(.system(size: 11))
                        .foregroundStyle(theme.textSecondary)
                        .padding(8)
                        .help("Removes the list. The Browser's own pages and cookies are not touched.")
                }
            }
        }
        .background(theme.background)
    }

    private func searchField(theme: Theme) -> some View {
        HStack(spacing: 6) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 11))
                .foregroundStyle(theme.textSecondary)
            TextField("Filter pages", text: $query)
                .textFieldStyle(.plain)
                .font(.system(size: 12))
            if !query.isEmpty {
                Button {
                    query = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 11))
                        .foregroundStyle(theme.textSecondary)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Clear the filter")
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
    }

    @ViewBuilder
    private func list(theme: Theme) -> some View {
        let shown = BrowserVisitLog.visible(log.visits, query: query)
        if shown.isEmpty {
            VStack {
                Spacer()
                Text("Nothing matches “\(query.trimmingCharacters(in: .whitespaces))”")
                    .font(.system(size: 12))
                    .foregroundStyle(theme.textSecondary)
                Spacer()
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            ScrollView {
                LazyVStack(spacing: 0) {
                    ForEach(shown) { visit in
                        Button {
                            model.loadBrowserVisit(visit, settings: settings, sendCookies: sendCookies)
                        } label: {
                            CacheRow(visit: visit, theme: theme, selected: model.lastRequestedURL == visit.url)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .help(sendCookies
                              ? "Fetch this page again with the Browser's cookies and user agent, and show it here"
                              : "Fetch this page again with the Browser's user agent and no cookies, and show it here")
                        .contextMenu {
                            Button("Fetch") { model.loadBrowserVisit(visit, settings: settings, sendCookies: sendCookies) }
                            Button("Copy Address") {
                                NSPasteboard.general.clearContents()
                                NSPasteboard.general.setString(visit.url, forType: .string)
                            }
                            Divider()
                            Button("Remove", role: .destructive) { log.remove(visit) }
                        }
                    }
                }
                .padding(.vertical, 4)
            }
        }
    }
}

private struct CacheRow: View {
    let visit: BrowserVisit
    let theme: Theme
    let selected: Bool

    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            VStack(alignment: .leading, spacing: 1) {
                Text(visit.title.isEmpty ? host : visit.title)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(theme.textPrimary)
                    .lineLimit(1)
                Text(visit.url)
                    .font(.system(size: 10))
                    .foregroundStyle(theme.textSecondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
            Spacer(minLength: 6)
            VStack(alignment: .trailing, spacing: 1) {
                Text(HTTPHistoryList.ageLabel(for: visit.visitedAt))
                    .font(.system(size: 10))
                    .foregroundStyle(theme.textSecondary.opacity(0.8))
                    .help(visit.visitedAt.formatted(date: .abbreviated, time: .standard))
                if let status = visit.statusCode {
                    Text("\(status)")
                        .font(.system(size: 10, weight: .medium, design: .monospaced))
                        .foregroundStyle(HTTPStatusClass(code: status).color)
                }
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(selected ? theme.surface : Color.clear)
    }

    private var host: String { URL(string: visit.url)?.host ?? visit.url }
}
