import SwiftUI

enum StudioLesson: String, CaseIterable {
    case grep = "Find errors in a log"
    case find = "Count matching files"
}

struct StudioLearn: View {
    @ObservedObject var model: WorkbenchModel
    @State private var lesson = StudioLesson.grep
    private var answer: Binding<String> {
        Binding(get: { model.lessonAnswers[lesson, default: ""] },
                set: { model.lessonAnswers[lesson] = $0; showResult = false })
    }
    let theme: Theme
    @State private var showResult = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                Picker("Lesson", selection: $lesson) {
                    ForEach(StudioLesson.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                }
                Text(lesson == .grep
                     ? "Use grep to print every ERROR line in the sample server.log."
                     : "Use find and wc -l to count the .txt files under the sample folder.")
                Text("This lesson uses simulated output.").foregroundStyle(theme.textSecondary)
                if lesson == .find {
                    Button("Load Example") { answer.wrappedValue = CommandSimulator.findCountExample }
                    Text(CommandSimulator.findCountCaveat).foregroundStyle(theme.textSecondary)
                }
                TextField("Lesson command", text: answer)
                    .textFieldStyle(.roundedBorder)
                    .font(.system(.body, design: .monospaced))
                    .onSubmit { showResult = canCheck }
                Button("Check Answer") { showResult = true }
                    .disabled(!canCheck)
                if showResult {
                    let result = lesson == .grep
                        ? CommandSimulator.checkLogLesson(answer.wrappedValue)
                        : CommandSimulator.checkFindCountLesson(answer.wrappedValue)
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
        .onChange(of: lesson) { _, _ in showResult = false }
    }

    private var canCheck: Bool { !answer.wrappedValue.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
}

struct StudioHistory: View {
    @ObservedObject var session: TerminalSession
    let theme: Theme
    @State private var query = ""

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
                    TextField("Filter commands in this session", text: $query)
                        .textFieldStyle(.roundedBorder)
                    let blocks = session.commandBlocks.filter {
                        query.isEmpty || $0.preview.localizedCaseInsensitiveContains(query)
                    }
                    if blocks.isEmpty {
                        Text("No commands match.").foregroundStyle(theme.textSecondary)
                    }
                    ForEach(blocks) { block in
                        VStack(alignment: .leading, spacing: 4) {
                            Text(block.preview)
                                .font(.system(.body, design: .monospaced))
                            HStack(spacing: 8) {
                                Text(block.exitCode.map { "Exit \($0)" } ?? "Exit status unavailable")
                                Text(block.seconds.map(ShellIntegration.durationText) ?? "Duration unavailable")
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
