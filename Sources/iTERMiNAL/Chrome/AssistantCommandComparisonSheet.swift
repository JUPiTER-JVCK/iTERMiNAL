import SwiftUI

struct AssistantCommandComparisonSheet: View {
    @Environment(\.dismiss) private var dismiss
    let change: AssistantCommandComparison
    let canApply: Bool
    let apply: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Review Suggested Command").font(.headline)
            HStack(alignment: .top, spacing: 12) {
                command("Original draft", change.before, highlight: .red)
                command("Proposed draft", change.after, highlight: .green)
            }
            if !change.addedWarnings.isEmpty {
                warnings("New advisory warnings", change.addedWarnings)
            }
            if !change.removedWarnings.isEmpty {
                warnings("Removed advisory warnings", change.removedWarnings)
            }
            if !canApply {
                Text("The original draft or its destination is no longer active. Ask again from the current draft.")
                    .foregroundStyle(.secondary)
            }
            HStack {
                Spacer()
                Button("Close") { dismiss() }.keyboardShortcut(.cancelAction)
                Button("Insert into Draft", action: apply).disabled(!canApply)
            }
        }
        .padding(20)
        .frame(minWidth: 590, idealWidth: 690)
    }

    private func command(_ label: String, _ text: AssistantCommandComparison.CommandText, highlight: Color) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(label).font(.subheadline.bold())
            ScrollView {
                Text(highlighted(text, color: highlight))
                    .font(.system(.body, design: .monospaced))
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(8)
            }
            .frame(minHeight: 75, maxHeight: 180)
            .background(.quaternary.opacity(0.4), in: RoundedRectangle(cornerRadius: 6))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func highlighted(_ text: AssistantCommandComparison.CommandText, color: Color) -> AttributedString {
        if text.prefix.isEmpty && text.change.isEmpty && text.suffix.isEmpty {
            return AttributedString("(Empty)")
        }
        var change = AttributedString(text.change)
        change.backgroundColor = color.opacity(0.23)
        return AttributedString(text.prefix) + change + AttributedString(text.suffix)
    }

    private func warnings(_ title: String, _ items: [String]) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.subheadline.bold())
            ForEach(items, id: \.self) { Text(verbatim: $0) }
        }
    }
}
