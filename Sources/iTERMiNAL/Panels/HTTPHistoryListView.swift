import SwiftUI
import AppKit

/// The sidebar's history list: every request sent from this pane, pinned ones
/// first and the rest newest first. A row loads its request back into the
/// builder — load, don't run, the same shape every suggestion surface in this
/// app already follows; it never sends anything on its own.
struct HTTPHistoryListView: View {
    @ObservedObject var model: HTTPClientModel
    @ObservedObject private var library: HTTPLibraryState
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.appThemeID) private var appThemeID
    @FocusState private var listFocused: Bool
    @State private var confirmingClear = false

    init(model: HTTPClientModel) {
        self.model = model
        library = model.library
    }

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
                    Button("Load") { if let chosen { model.askToLoad(chosen) } }
                        .buttonStyle(PanelActionStyle(height: PanelMetrics.iconTarget, horizontalPadding: 8, fontSize: 11))
                        .disabled(chosen == nil)
                        .help("Puts the selected request in the builder. Nothing is sent.")
                        .padding(.leading, PanelMetrics.compact)
                    Spacer()
                    Button("Clear History…") { confirmingClear = true }
                        .disabled(!model.history.contains { !$0.isPinned })
                        .buttonStyle(PanelActionStyle(height: PanelMetrics.iconTarget, horizontalPadding: 8, fontSize: 11))
                        .padding(PanelMetrics.compact)
                        .help(model.history.contains(where: \.isPinned)
                              ? "Removes every request that is not pinned"
                              : "Removes every request")
                }
            }
        }
        .background(theme.background)
        .confirmationDialog("Clear request history?", isPresented: $confirmingClear, titleVisibility: .visible) {
            Button("Clear History", role: .destructive) {
                model.clearHistory()
                library.historyQuery = ""
                if !model.history.contains(where: { $0.id == library.history }) { library.history = nil }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("This removes all unpinned requests from this pane, including those hidden by the filter. Pinned requests stay in history.")
        }
    }

    /// The selected request, only while the filter still shows it.
    private var chosen: HTTPHistoryEntry? {
        HTTPHistoryList.visible(model.history, query: library.historyQuery).first { $0.id == library.history }
    }

    private func searchField(theme: Theme) -> some View {
        HStack(spacing: 6) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 11))
                .foregroundStyle(theme.textSecondary)
            TextField("Filter — try post 404", text: $library.historyQuery)
                .textFieldStyle(.plain)
                .font(.system(size: 12))
            if !library.historyQuery.isEmpty {
                Button {
                    library.historyQuery = ""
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
        let shown = HTTPHistoryList.visible(model.history, query: library.historyQuery)
        if shown.isEmpty {
            VStack {
                Spacer()
                Text("Nothing matches “\(library.historyQuery.trimmingCharacters(in: .whitespaces))”")
                    .font(.system(size: 12))
                    .foregroundStyle(theme.textSecondary)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 12)
                Spacer()
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            let labels = PanelFit.addressLabels(redacted: shown.map { HTTPRedaction.redactedURL($0.url) })
            List(shown, selection: $library.history) { entry in
                HTTPHistoryRow(entry: entry, label: labels[HTTPRedaction.redactedURL(entry.url)], theme: theme)
                    .tag(entry.id)
                    .contentShape(Rectangle())
                    .gesture(TapGesture(count: 2).onEnded { model.askToLoad(entry) })
                    // The row's own gestures take the click, so the list is
                    // given the keyboard here or Return and arrows go nowhere.
                    .simultaneousGesture(TapGesture().onEnded {
                        library.history = entry.id
                        listFocused = true
                    })
                    .contextMenu {
                        Button("Load") { model.askToLoad(entry) }
                        Button(entry.isPinned ? "Unpin" : "Pin") { model.togglePin(entry) }
                        Divider()
                        Button("Copy Address") { copy(entry.url) }
                        Button("Delete", role: .destructive) { remove(entry) }
                    }
            }
            .listStyle(.inset)
            .focused($listFocused)
            .scrollContentBackground(.hidden)
            // Arrow keys already move `selection` for free via the List's own
            // selection binding; Return loads the row, as a double-click does,
            // and Delete removes it.
            .onKeyPress(keys: [.return]) { press in
                // ⌘Return is Send (A53); only a plain Return loads the row.
                guard !press.modifiers.contains(.command) else { return .ignored }
                guard let selection = library.history, let entry = model.history.first(where: { $0.id == selection }) else {
                    return .ignored
                }
                DispatchQueue.main.async {
                    guard library.history == selection else { return }
                    model.askToLoad(entry)
                }
                return .handled
            }
            .onDeleteCommand {
                guard let selection = library.history, let entry = model.history.first(where: { $0.id == selection }) else { return }
                remove(entry)
            }
        }
    }

    private func remove(_ entry: HTTPHistoryEntry) {
        if library.history == entry.id { library.history = nil }
        model.deleteHistory(entry)
    }

    private func copy(_ text: String) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
    }
}

/// The method's column in the library's lists: as wide as OPTIONS, the longest
/// of the usual ones, so none is cut off. A longer custom method is drawn a
/// little smaller.
struct HTTPMethodLabel: View {
    let method: String
    let color: Color

    var body: some View {
        Text("OPTIONS")
            .hidden()
            .accessibilityHidden(true)
            .fixedSize()
            .overlay(alignment: .leading) {
                Text(method)
                    .foregroundStyle(color)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            .font(.system(size: 10, weight: .semibold, design: .monospaced))
    }
}

/// Two lines, so the part of an address that tells it from its neighbours is
/// read whole at the library's width (item 14). Everything shown comes from the
/// redacted address.
private struct HTTPHistoryRow: View {
    let entry: HTTPHistoryEntry
    /// Worked out against the other rows, so no two addresses read alike.
    let label: PanelFit.AddressLabel?
    let theme: Theme

    var body: some View {
        let redacted = HTTPRedaction.redactedURL(entry.url)
        let label = label ?? PanelFit.addressLabel(redacted: redacted)
        let when = entry.sentAt.formatted(date: .abbreviated, time: .standard)
        HStack(alignment: .firstTextBaseline, spacing: PanelMetrics.compact) {
            // A slot whether or not it is pinned, so every path starts level.
            ZStack {
                if entry.isPinned {
                    Image(systemName: "pin.fill")
                        .font(.system(size: 9))
                        .foregroundStyle(theme.textSecondary)
                        .accessibilityLabel("Pinned")
                }
            }
            .frame(width: 10)
            HTTPMethodLabel(method: entry.method, color: theme.textSecondary)
            VStack(alignment: .leading, spacing: 1) {
                Text(label.path)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(theme.textPrimary)
                    .lineLimit(1)
                    .truncationMode(.head)
                HStack(spacing: PanelMetrics.iconGap) {
                    Text(label.host)
                        .lineLimit(1)
                        .truncationMode(.middle)
                    Text("· \(HTTPHistoryList.ageLabel(for: entry.sentAt))")
                        .lineLimit(1)
                        .fixedSize()
                }
                .font(.system(size: 10))
                .foregroundStyle(theme.textSecondary)
            }
            Spacer(minLength: 0)
            statusBadge
        }
        .padding(.vertical, 2)
        .help("\(entry.method) \(redacted)\n\(when)")
        .accessibilityElement(children: .ignore)
        .accessibilityLabel([
            entry.isPinned ? "Pinned" : nil, entry.method, redacted,
            entry.statusCode.map { "status \($0)" } ?? (entry.errorDescription != nil ? "failed" : nil), when,
        ].compactMap { $0 }.joined(separator: ", "))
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
                .foregroundStyle(Color.ink(.caution))
        }
    }
}
