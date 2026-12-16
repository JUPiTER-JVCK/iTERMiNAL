import SwiftUI

/// The URL's query items as rows. The URL text is the only copy: every row is
/// read from `model.urlText` and every edit is written straight back to it, so
/// a raw edit of the URL always wins and there is nothing to reconcile.
///
/// A row that is switched off is taken out of the URL and kept here, in this
/// view, until the row is switched back on. It is never saved: not in the
/// draft, the history, a collection or a `.http` file.
struct HTTPParamsEditorView: View {
    @ObservedObject var model: HTTPClientModel
    let theme: Theme
    @State private var switchedOff: [OffRow] = []
    /// One identity per sent row, in order, so a row keeps its field and focus when
    /// another row is removed. Rows are still read from the URL; these only name them.
    /// A hand edit of the URL that changes the number of rows renames them all.
    @State private var rowIDs: [UUID] = []

    /// A row that is not being sent, shown where it was.
    private struct OffRow: Identifiable {
        let id = UUID()
        /// Exactly as it was in the URL, so switching it back on loses nothing.
        var row: HTTPQueryItems.Row
        /// The sent row it follows; nil when it came first. If that row is gone, it shows last.
        var after: UUID?
    }

    private var items: HTTPQueryItems { HTTPQueryItems(parsing: model.urlText) }

    var body: some View {
        let items = items
        let ids = rowIDs.count == items.rows.count ? rowIDs : items.rows.map { _ in UUID() }
        VStack(alignment: .leading, spacing: 4) {
            Text("Parameters")
                .accessibilityLabel("Query Parameters")
                .accessibilityAddTraits(.isHeader)
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(theme.textSecondary)
                .padding(.horizontal, PanelMetrics.inset)
                .padding(.top, 8)

            ForEach(switchedOff.filter { $0.after == nil }) { off in offRow(off) }
            ForEach(Array(zip(ids, items.rows.indices)), id: \.0) { rowID, index in
                sentRow(index: index, row: items.rows[index])
                ForEach(switchedOff.filter { $0.after == rowID }) { off in offRow(off) }
            }
            ForEach(switchedOff.filter { off in off.after.map { !ids.contains($0) } ?? false }) { off in offRow(off) }

            Button {
                syncIDs()
                edit({ $0.append() }, ids: { $0.append(UUID()) })
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: "plus.circle")
                    Text("Add Parameter")
                }
                .font(.system(size: 11))
                .frame(minHeight: PanelMetrics.iconTarget)
                .contentShape(Rectangle())
            }
            .buttonStyle(PanelPressStyle())
            .foregroundStyle(theme.textSecondary)
            .padding(.horizontal, PanelMetrics.inset)
            .padding(.vertical, 4)

            Text("Rows are the URL's query. Switched-off rows are not saved, and are dropped when you leave this tab.")
                .font(.system(size: 10))
                .foregroundStyle(theme.textSecondary)
                .padding(.horizontal, PanelMetrics.inset)
                .padding(.bottom, 6)
        }
        // A different request in the same pane starts with no switched-off rows.
        .id(model.id)
        // Naming rows and moving things around sends nothing.
        .onAppear { syncIDs() }
        .onChange(of: model.urlText) { _, _ in syncIDs() }
    }

    // MARK: Rows

    private func sentRow(index: Int, row: HTTPQueryItems.Row) -> some View {
        HStack(spacing: 6) {
            Toggle("Send", isOn: Binding(get: { true }, set: { _ in switchOff(index) }))
                .toggleStyle(.checkbox)
                .labelsHidden()
                .help("Sent with the request. Switch off to keep the row without sending it.")
            TextField("Name", text: Binding(
                get: { HTTPQueryItems.display(row.name) },
                set: { text in edit { $0.setName(text, at: index) } }))
                .textFieldStyle(.plain)
                .font(.system(size: 12, design: .monospaced))
                .frame(maxWidth: .infinity)
                .accessibilityLabel("Parameter \(index + 1) name")
            Text("=").foregroundStyle(theme.textSecondary).accessibilityHidden(true)
            TextField("Value", text: Binding(
                get: { HTTPQueryItems.display(row.value) },
                set: { text in edit { $0.setValue(text, at: index) } }))
                .textFieldStyle(.plain)
                .font(.system(size: 12, design: .monospaced))
                .frame(maxWidth: .infinity)
                .accessibilityLabel("Parameter \(index + 1) value")
            Button {
                removeRow(at: index)
            } label: {
                Image(systemName: "minus.circle")
            }
            .buttonStyle(PanelIconStyle())
            .focusEffectDisabled()
            .accessibilityLabel("Remove parameter \(index + 1)")
        }
        .padding(.horizontal, PanelMetrics.inset)
        .padding(.vertical, 3)
    }

    private func offRow(_ off: OffRow) -> some View {
        HStack(spacing: 6) {
            Toggle("Send", isOn: Binding(get: { false }, set: { _ in switchOn(off) }))
                .toggleStyle(.checkbox)
                .labelsHidden()
                .help("Not sent. Switch on to put it back in the URL.")
            Text(off.row.name.isEmpty ? "(no name)" : HTTPQueryItems.display(off.row.name))
                .font(.system(size: 12, design: .monospaced))
                .frame(maxWidth: .infinity, alignment: .leading)
            Text("=").foregroundStyle(theme.textSecondary)
            Text(HTTPQueryItems.display(off.row.value))
                .font(.system(size: 12, design: .monospaced))
                .frame(maxWidth: .infinity, alignment: .leading)
            Button {
                switchedOff.removeAll { $0.id == off.id }
            } label: {
                Image(systemName: "minus.circle")
            }
            .buttonStyle(PanelIconStyle())
            .focusEffectDisabled()
            .accessibilityLabel("Remove switched-off parameter")
        }
        .opacity(0.5)
        .accessibilityElement(children: .contain)
        .accessibilityValue("Not sent")
        .padding(.horizontal, PanelMetrics.inset)
        .padding(.vertical, 3)
    }

    // MARK: Writing back

    /// Applies one change to the URL's rows and writes the URL text back. The
    /// only thing this does to the model is set `urlText`; it sends nothing.
    /// `ids` keeps the row identities in step when the change adds or removes a row.
    private func edit(_ change: (inout HTTPQueryItems) -> Void, ids update: (inout [UUID]) -> Void = { _ in }) {
        var next = items
        change(&next)
        update(&rowIDs)
        let text = next.text
        if text != model.urlText { model.urlText = text }
    }

    /// Gives the rows fresh identities when the URL no longer has as many rows as
    /// there are identities, which only a hand edit of the URL can cause.
    private func syncIDs() {
        let count = items.rows.count
        if rowIDs.count != count { rowIDs = (0..<count).map { _ in UUID() } }
    }

    /// Switched-off rows that followed `removed` now follow `previous` instead.
    private func reanchor(from removed: UUID, to previous: UUID?) {
        for index in switchedOff.indices where switchedOff[index].after == removed {
            switchedOff[index].after = previous
        }
    }

    private func removeRow(at index: Int) {
        syncIDs()
        guard rowIDs.indices.contains(index) else { return }
        reanchor(from: rowIDs[index], to: index > 0 ? rowIDs[index - 1] : nil)
        edit({ $0.remove(at: index) }, ids: { $0.remove(at: index) })
    }

    private func switchOff(_ index: Int) {
        syncIDs()
        let rows = items.rows
        guard rows.indices.contains(index), rowIDs.indices.contains(index) else { return }
        let removed = rowIDs[index]
        let previous = index > 0 ? rowIDs[index - 1] : nil
        // The row goes before any switched-off row that followed it.
        let place = switchedOff.firstIndex { $0.after == removed } ?? switchedOff.count
        reanchor(from: removed, to: previous)
        switchedOff.insert(OffRow(row: rows[index], after: previous), at: place)
        edit({ $0.remove(at: index) }, ids: { $0.remove(at: index) })
    }

    private func switchOn(_ off: OffRow) {
        syncIDs()
        let at = off.after.map { id in rowIDs.firstIndex(of: id).map { $0 + 1 } ?? rowIDs.count } ?? 0
        switchedOff.removeAll { $0.id == off.id }
        edit({ $0.insert(off.row, at: at) }, ids: { $0.insert(UUID(), at: at) })
    }
}
