import SwiftUI

/// Host Lookup: the IP lookup tool, with a shortcut to the last HTTP connection.
/// Nothing here starts a lookup or request; the lookup runs only from its own buttons.
struct HostLookupDetail: View {
    @ObservedObject var lookup: IPLookupModel
    let lastResponse: HTTPResponseSummary?
    let showLastConnection: () -> Void
    let inspectAddress: (String) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 10) {
                Button("View Last HTTP Connection", action: showLastConnection)
                    .disabled(lastResponse == nil)
                    .help("Opens Requests › Response › Connection")
                Text(caption)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, PanelMetrics.inset)
            .padding(.vertical, PanelMetrics.compact)
            FadedDivider()
            IPLookupView(model: lookup, inspectAddress: inspectAddress)
        }
    }

    private var caption: String {
        guard let lastResponse else { return "No HTTP response in this pane yet." }
        let when = lastResponse.startedAt.formatted(date: .abbreviated, time: .standard)
        return "HTTP response · \(when)"
    }
}
