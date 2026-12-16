import SwiftUI

/// Interfaces, Routing Table, Neighbors and Sockets: one read-only snapshot each,
/// read only when Refresh is pressed.
struct LocalSnapshotDetail: View {
    @ObservedObject var model: NetworkInspectorModel
    let destination: NetworkDestination
    @Binding var neighborTable: NeighborTable

    private var category: LocalNetworkSnapshot? {
        LocalNetworkSnapshot(destination, neighbors: neighborTable)
    }

    var body: some View {
        if let category {
            ScrollView {
                content(category)
                    .padding(12)
            }
        } else {
            EmptyView()
        }
    }

    private func content(_ category: LocalNetworkSnapshot) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            if let path = model.path {
                Text(NetworkInspectorModel.pathDetail(path))
                Text("macOS network path · \(path.at.formatted(date: .abbreviated, time: .standard))")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            } else {
                Text("Network path unknown · waiting for macOS")
            }
            // ARP and NDP are two representations of one page.
            if destination == .neighbors {
                PanelChoice(
                    title: "Neighbor table",
                    options: NeighborTable.allCases.map { PanelChoiceOption(value: $0, label: $0.title) },
                    selection: $neighborTable
                )
            }
            refreshButton(category)
            Text(category.source).font(.headline).accessibilityAddTraits(.isHeader)
            Text(category.note).font(.caption).foregroundStyle(.secondary)
            if destination == .sockets {
                Text("Sockets this account can see, by process. Not a packet capture.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            if let reading = model.snapshots[category] {
                HStack {
                    TimelineView(.periodic(from: .now, by: 30)) { clock in
                        let status = reading.status(at: clock.date, pathObservedAt: model.path?.at)
                        Label(status.rawValue, systemImage: status == .current ? "checkmark.circle" : "exclamationmark.circle")
                            .foregroundStyle(status == .current ? Color.secondary : Color.ink(.caution))
                    }
                    Text(reading.at, format: .dateTime.month().day().hour().minute())
                    Text(reading.at, style: .relative)
                }
                .font(.caption)
                .foregroundStyle(.secondary)
                if let problem = reading.problem {
                    Text(problem).foregroundStyle(Color.ink(.caution))
                }
                if !reading.output.isEmpty {
                    ScrollView(.horizontal) {
                        Text(reading.output)
                            .font(.system(size: 11, design: .monospaced))
                            .fixedSize()
                            .textSelection(.enabled)
                    }
                } else if reading.problem == nil {
                    Text("No entries visible in this snapshot.")
                }
            } else {
                Text("Refresh to read the local snapshot.")
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// Stays the same size while it reads: only the symbol gives way to a
    /// spinner (item 04).
    private func refreshButton(_ category: LocalNetworkSnapshot) -> some View {
        let busy = model.refreshing.contains(category)
        return Button { model.refresh(category) } label: {
            HStack(spacing: 5) {
                ZStack {
                    if busy {
                        ProgressView().controlSize(.mini)
                    } else {
                        Image(systemName: "arrow.clockwise").font(.system(size: 12, weight: .medium))
                    }
                }
                .frame(width: 14, height: 14)
                Text("Refresh").fixedSize()
            }
        }
        .buttonStyle(PanelActionStyle(busy: busy))
        .disabled(busy)
        .accessibilityLabel(busy ? "Refreshing \(category.title)" : "Refresh \(category.title)")
        .accessibilityHint("Reads local system information once.")
    }
}
