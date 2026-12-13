import SwiftUI
import AppKit

/// The sidebar's history list: every request sent from this pane, pinned ones
/// first and the rest newest first. A row loads its request back into the
/// builder — load, don't run, the same shape every suggestion surface in this
/// app already follows; it never sends anything on its own.
struct HTTPHistoryListView: View {
    @ObservedObject var model: HTTPClientModel
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.appThemeID) private var appThemeID
    @State private var selection: UUID?
    @State private var query = ""

    var body: some View {
        let theme = Theme.current(for: colorScheme, themeID: appThemeID)
        VStack(spacing: 0) {
            if model.history.isEmpty {
                VStack {
                    Spacer()
                    Text("No requests sent yet")
                        .font(.system(size: 12))
                        .foregroundStyle(theme.textSecondary)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 12)
                    Spacer()
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                searchField(theme: theme)
                FadedDivider()
                list(theme: theme)
                FadedDivider()
                HStack {
                    Spacer()
                    Button("Clear History", role: .destructive, action: model.clearHistory)
                        .buttonStyle(.plain)
                        .font(.system(size: 11))
                        .foregroundStyle(theme.textSecondary)
                        .padding(8)
                        .help(model.history.contains(where: \.isPinned)
                              ? "Removes every request that is not pinned"
                              : "Removes every request")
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
            TextField("Filter — try post 404", text: $query)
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
        let shown = HTTPHistoryList.visible(model.history, query: query)
        if shown.isEmpty {
            VStack {
                Spacer()
                Text("Nothing matches “\(query.trimmingCharacters(in: .whitespaces))”")
                    .font(.system(size: 12))
                    .foregroundStyle(theme.textSecondary)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 12)
                Spacer()
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            List(shown, selection: $selection) { entry in
                HTTPHistoryRow(entry: entry, theme: theme)
                    .tag(entry.id)
                    .contentShape(Rectangle())
                    .help("Saved request and status. The response body and headers are unavailable in history.")
                    .gesture(TapGesture(count: 2).onEnded { model.loadFromHistory(entry) })
                    .simultaneousGesture(TapGesture().onEnded { selection = entry.id })
                    .contextMenu {
                        Button("Load") { model.loadFromHistory(entry) }
                        Button(entry.isPinned ? "Unpin" : "Pin") { model.togglePin(entry) }
                        Divider()
                        Button("Copy Address") { copy(entry.url) }
                        Button("Delete", role: .destructive) { remove(entry) }
                    }
            }
            .listStyle(.inset)
            .scrollContentBackground(.hidden)
            // Arrow keys already move `selection` for free via the List's own
            // selection binding; Return loads the row, as a double-click does,
            // and Delete removes it.
            .onKeyPress(.return) {
                guard let selection, let entry = model.history.first(where: { $0.id == selection }) else {
                    return .ignored
                }
                model.loadFromHistory(entry)
                return .handled
            }
            .onDeleteCommand {
                guard let selection, let entry = model.history.first(where: { $0.id == selection }) else { return }
                remove(entry)
            }
        }
    }

    private func remove(_ entry: HTTPHistoryEntry) {
        if selection == entry.id { selection = nil }
        model.deleteHistory(entry)
    }

    private func copy(_ text: String) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
    }
}

private struct HTTPHistoryRow: View {
    let entry: HTTPHistoryEntry
    let theme: Theme

    var body: some View {
        HStack(spacing: 8) {
            if entry.isPinned {
                Image(systemName: "pin.fill")
                    .font(.system(size: 9))
                    .foregroundStyle(theme.textSecondary)
                    .accessibilityLabel("Pinned")
            }
            Text(entry.method)
                .font(.system(size: 10, weight: .semibold, design: .monospaced))
                .foregroundStyle(theme.textSecondary)
                .frame(width: 44, alignment: .leading)
            Text(entry.url)
                .font(.system(size: 12))
                .lineLimit(1)
                .truncationMode(.middle)
                .foregroundStyle(theme.textPrimary)
            Spacer(minLength: 8)
            Text(HTTPHistoryList.ageLabel(for: entry.sentAt))
                .font(.system(size: 10))
                .foregroundStyle(theme.textSecondary.opacity(0.8))
                .help(entry.sentAt.formatted(date: .abbreviated, time: .standard))
            statusBadge
        }
        .padding(.vertical, 1)
    }

    @ViewBuilder
    private var statusBadge: some View {
        if let status = entry.statusCode {
            Text("\(status)")
                .font(.system(size: 10, weight: .medium, design: .monospaced))
                .foregroundStyle(HTTPStatusClass(code: status).color)
                .frame(minWidth: 24, alignment: .trailing)
        } else if entry.errorDescription != nil {
            Image(systemName: "exclamationmark.triangle")
                .font(.system(size: 10))
                .foregroundStyle(.orange)
        }
    }
}
