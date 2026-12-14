import SwiftUI

struct HTTPResponseComparisonView: View {
    @ObservedObject var model: HTTPClientModel
    @Environment(\.dismiss) private var dismiss
    @State private var differencesOnly = false

    var body: some View {
        let comparison = model.responseComparison
        VStack(alignment: .leading, spacing: 10) {
            Text("Compare HTTP Responses").font(.headline)
            Text("Save each response to a side after sending it. Snapshots stay in this pane for the session.")
                .foregroundStyle(.secondary)
            HStack(alignment: .top, spacing: 16) {
                side(.left, snapshot: comparison.left)
                side(.right, snapshot: comparison.right)
            }
            Divider()
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    Text(comparison.bodySummary).font(.headline)
                    HStack(alignment: .top, spacing: 16) {
                        bodyPreview(comparison.left)
                        bodyPreview(comparison.right)
                    }
                    Divider()
                    Toggle("Only show differing headers", isOn: $differencesOnly)
                    Text("Header values reflect what URLSession returned. Repeated fields may arrive combined.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    if comparison.left?.headersIncomplete == true || comparison.right?.headersIncomplete == true {
                        Text("Some headers exceed the snapshot limit. Missing values may be outside the preview.")
                            .font(.caption).foregroundStyle(Color.ink(.caution))
                    }
                    ForEach(comparison.headers.filter { !differencesOnly || $0.differs }) { header in
                        VStack(alignment: .leading, spacing: 4) {
                            Text(header.id).font(.caption.bold())
                            HStack(alignment: .top, spacing: 16) {
                                headerValues(header.left, snapshot: comparison.left)
                                headerValues(header.right, snapshot: comparison.right)
                            }
                        }
                    }
                }
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            HStack {
                Spacer()
                Button("Done") { dismiss() }.keyboardShortcut(.cancelAction)
            }
        }
        .padding(16)
        .frame(width: 680, height: 520)
    }

    private func side(_ side: HTTPResponseComparison.Side, snapshot: HTTPResponseComparison.Snapshot?) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(side.rawValue).font(.headline)
            if let snapshot {
                Text("HTTP \(snapshot.status) · \(snapshot.at.formatted(date: .abbreviated, time: .standard))")
                    .font(.caption)
            } else {
                Text("No response selected").font(.caption).foregroundStyle(.secondary)
            }
            HStack {
                Button("Use Last Response") { model.setComparisonResponse(side, useLast: true) }
                    .disabled(model.lastResponse == nil || model.isSending)
                if snapshot != nil {
                    Button("Clear") { model.setComparisonResponse(side, useLast: false) }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func headerValues(_ values: [String], snapshot: HTTPResponseComparison.Snapshot?) -> some View {
        let missing = snapshot == nil ? "Response unavailable" : "Absent from snapshot"
        return Text(values.isEmpty ? missing : values.joined(separator: "\n"))
            .foregroundStyle(values.isEmpty ? .secondary : .primary)
            .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func bodyPreview(_ snapshot: HTTPResponseComparison.Snapshot?) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            if let snapshot {
                Text(snapshot.bodyTruncated
                    ? "\(snapshot.preview.count.formatted()) of \(snapshot.bodySize.formatted()) bytes retained"
                    : "\(snapshot.bodySize.formatted()) bytes")
                    .font(.caption).foregroundStyle(.secondary)
                if snapshot.bodySize == 0 {
                    Text("Empty body").foregroundStyle(.secondary)
                } else if let body = snapshot.bodyText {
                    Text(body).font(.system(.caption, design: .monospaced)).lineLimit(16)
                    if body.count > 512 || body.split(separator: "\n").count > 16 {
                        DisclosureGroup("Full retained text") {
                            Text(body).font(.system(.caption, design: .monospaced))
                        }
                    }
                } else {
                    Text("Binary or non-UTF-8 body · first \(min(32, snapshot.preview.count)) bytes").font(.caption)
                    Text(snapshot.preview.prefix(32).map { String(format: "%02X", $0) }.joined(separator: " "))
                        .font(.system(.caption, design: .monospaced))
                }
            } else {
                Text("Response unavailable").foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
