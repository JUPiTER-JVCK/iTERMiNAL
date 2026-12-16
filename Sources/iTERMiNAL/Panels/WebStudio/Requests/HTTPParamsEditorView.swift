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

    /// A row that is not being sent, shown where it was.
    private struct OffRow: Identifiable {
        let id = UUID()
        /// Exactly as it was in the URL, so switching it back on loses nothing.
        var row: HTTPQueryItems.Row
        /// How many sent rows came before it.
        var anchor: Int
    }

    private var items: HTTPQueryItems { HTTPQueryItems(parsing: model.urlText) }

    var body: some View {
        let items = items
        VStack(alignment: .leading, spacing: 4) {
            Text("Parameters")
                .accessibilityLabel("Query Parameters")
                .accessibilityAddTraits(.isHeader)
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(theme.textSecondary)
                .padding(.horizontal, PanelMetrics.inset)
                .padding(.top, 8)

            ForEach(Array(items.rows.indices), id: \.self) { index in
                ForEach(switchedOff.filter { $0.anchor == index }) { off in offRow(off) }
                sentRow(index: index, row: items.rows[index])
            }
            ForEach(switchedOff.filter { $0.anchor >= items.rows.count }) { off in offRow(off) }

            Button {
                edit { $0.append() }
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
                edit { $0.remove(at: index) }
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
    private func edit(_ change: (inout HTTPQueryItems) -> Void) {
        var next = items
        change(&next)
        let text = next.text
        if text != model.urlText { model.urlText = text }
    }

    private func switchOff(_ index: Int) {
        let rows = items.rows
        guard rows.indices.contains(index) else { return }
        let row = rows[index]
        switchedOff.append(OffRow(row: row, anchor: index))
        edit { $0.remove(at: index) }
    }

    private func switchOn(_ off: OffRow) {
        let at = min(off.anchor, items.rows.count)
        switchedOff.removeAll { $0.id == off.id }
        edit { $0.insert(off.row, at: at) }
    }
}
