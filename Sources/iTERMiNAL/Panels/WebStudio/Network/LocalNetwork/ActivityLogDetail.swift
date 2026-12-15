import SwiftUI

/// The connectivity Activity Log. Recording is opt-in and in memory only.
struct ActivityLogDetail: View {
    @ObservedObject var model: NetworkInspectorModel

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 8) {
                Toggle("Keep connectivity history", isOn: Binding(get: { model.recording }, set: model.setRecording))
                Text("Up to 100 observations in memory for this Web Studio pane. Turning recording off creates a gap.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                if !model.history.isEmpty {
                    Button("Clear Activity Log") { model.clearHistory() }
                        .help("Clears only this pane's Activity Log")
                    ForEach(model.history.reversed()) { observation in
                        VStack(alignment: .leading, spacing: 2) {
                            Text(observation.detail)
                            Text("\(observation.source) · \(observation.at.formatted(date: .abbreviated, time: .standard))")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(12)
        }
    }
}
