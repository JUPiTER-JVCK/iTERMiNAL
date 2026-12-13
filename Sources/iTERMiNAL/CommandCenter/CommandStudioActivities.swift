import SwiftUI

struct StudioLearn: View {
    @Binding var answer: String
    let theme: Theme
    @State private var showResult = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                Text("Find errors in a log").font(.headline).accessibilityAddTraits(.isHeader)
                Text("Use grep to print every ERROR line in the sample server.log. The lesson uses simulated output.")
                TextField("Lesson command", text: $answer)
                    .textFieldStyle(.roundedBorder)
                    .font(.system(.body, design: .monospaced))
                    .onSubmit { showResult = canCheck }
                Button("Check Answer") { showResult = true }
                    .disabled(!canCheck)
                if showResult {
                    let result = CommandSimulator.checkLogLesson(answer)
                    Label(result.feedback, systemImage: result.passed ? "checkmark.circle" : "info.circle")
                    if !result.output.isEmpty {
                        Text(result.output.joined(separator: "\n"))
                            .font(.system(.body, design: .monospaced))
                            .textSelection(.enabled)
                    }
                }
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .foregroundStyle(theme.textPrimary)
        }
        .onChange(of: answer) { _, _ in showResult = false }
    }

    private var canCheck: Bool { !answer.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
}
