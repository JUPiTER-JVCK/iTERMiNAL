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

struct StudioHistory: View {
    @ObservedObject var session: TerminalSession
    let theme: Theme

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 10) {
                Text(session.title.isEmpty ? "Focused terminal" : session.title)
                    .font(.headline).accessibilityAddTraits(.isHeader)
                if session.commandBlocks.isEmpty {
                    Text(session.reportsCommandHistory
                         ? "Completed commands from this shell will appear here."
                         : "Command history is available for a local zsh session started with Shell Integration enabled.")
                        .foregroundStyle(theme.textSecondary)
                } else {
                    Text("First line of each command, with its result and duration.")
                        .foregroundStyle(theme.textSecondary)
                    ForEach(session.commandBlocks) { block in
                        VStack(alignment: .leading, spacing: 4) {
                            Text(block.preview)
                                .font(.system(.body, design: .monospaced))
                            HStack(spacing: 8) {
                                Text(block.exitCode.map { "Exit \($0)" } ?? "Exit status unavailable")
                                Text(ShellIntegration.durationText(block.seconds))
                                Text(block.finishedAt, style: .time)
                            }
                            .font(.caption)
                            .foregroundStyle(theme.textSecondary)
                        }
                        .padding(8)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(theme.surface, in: RoundedRectangle(cornerRadius: 6))
                        .accessibilityElement(children: .combine)
                    }
                }
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .foregroundStyle(theme.textPrimary)
        }
    }
}
