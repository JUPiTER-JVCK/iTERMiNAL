import SwiftUI

struct StudioValidation: View {
    @ObservedObject var model: WorkbenchModel
    let theme: Theme
    let accent: Color
    let session: TerminalSession?
    @State private var selectedRange: Range<Int>?
    @State private var replacement = ""
    @FocusState private var editingSource: Bool

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 10) {
                    if model.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                        Text("Type a command to check its structure, options, and requirements.")
                            .foregroundStyle(theme.textSecondary)
                    } else {
                        CommandTokenLine(model: model, theme: theme, accent: accent, selectedRange: selectedRange)
                            .id("validation-source")
                        if let range = selectedRange {
                            TextField("Replacement text", text: $replacement)
                                .textFieldStyle(.roundedBorder)
                                .font(.system(.body, design: .monospaced))
                                .focused($editingSource)
                                .onAppear { editingSource = true }
                                .onSubmit { apply(range) }
                            HStack {
                                Button("Apply Edit") { apply(range) }
                                Button("Cancel") { selectedRange = nil }
                            }
                        }
                        StudioRiskBanner(model: model, theme: theme)
                        StudioChecks(model: model, theme: theme, showsHostEnvironment: false) { issue in
                            guard let range = issue.sourceRange else { return }
                            let source = model.text as NSString
                            guard !range.isEmpty, range.lowerBound >= 0, range.upperBound <= source.length else { return }
                            replacement = issue.replacement ?? source.substring(with: NSRange(range))
                            selectedRange = range
                            proxy.scrollTo("validation-source", anchor: .top)
                        }
                        HStack {
                            Button("Session Prerequisites") { proxy.scrollTo("validation-prerequisites", anchor: .top) }
                            Button("Target Comparison") { proxy.scrollTo("validation-comparison", anchor: .top) }
                        }
                        StudioPrerequisites(stages: model.explanation.stages, session: session, theme: theme)
                            .id("validation-prerequisites")
                        StudioComparison(stages: model.explanation.stages, theme: theme)
                            .id("validation-comparison")
                    }
                }
                .padding(16)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .onChange(of: model.text) { _, _ in selectedRange = nil }
    }

    private func apply(_ range: Range<Int>) {
        model.replace(range, with: replacement)
        selectedRange = nil
    }
}

// What the Studio has found about the line: the risk reading with its reasons, and the checks sorted
// by what each is about. Read from the text and from what is on disk; nothing is run.

/// The risk reading in full: the word for it, why, and what was not assessed.
struct StudioRiskBanner: View {
    @ObservedObject var model: WorkbenchModel
    let theme: Theme

    var body: some View {
        if let words = model.draft.riskBadge {
            let risk = model.draft.risk
            let tint: Color = risk.level == .destructive ? .ink(.danger) : (risk.level == .careful ? .ink(.caution) : theme.textSecondary)
            let unread = model.draft.uncheckedParts
            let effects = model.draft.effects
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 6) {
                    Image(systemName: risk.level == .normal ? "info.circle" : "exclamationmark.triangle.fill")
                        .accessibilityHidden(true)
                    Text(words)
                }
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(tint)
                if !effects.summary.isEmpty {
                    line(effects.summary, tint)
                    let steps = model.explanation.stages.enumerated().map {
                        (range: $0.element.range, name: $0.element.command ?? "step", whole: model.draft.readsWhole(step: $0.offset))
                    }
                    ForEach(CommandDraft.findingLines(effects.findings, steps: steps), id: \.self) { words in
                        line(words, theme.textPrimary)
                    }
                    if let reason = effects.coverageReason { line(reason, theme.textSecondary) }
                }
                let additionalReasons = risk.reasons.filter { reason in
                    !effects.findings.contains { $0.reason == reason.text }
                }
                ForEach(Array(additionalReasons.enumerated()), id: \.offset) { _, reason in
                    line(reason.text, theme.textPrimary)
                }
                if !unread.isEmpty {
                    line("Not assessed: \(unread.joined(separator: ", ")). Nothing is known about what that does.", theme.textPrimary)
                }
                Text("Read from the text of the command. It is not a promise about what running it will do.")
                    .font(.system(size: 10)).foregroundStyle(theme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(risk.level == .normal ? theme.surface : tint.opacity(0.12)))
            .accessibilityElement(children: .combine)
        }
    }

    private func line(_ words: String, _ tint: Color) -> some View {
        Text(words).font(.system(size: 12)).foregroundStyle(tint).fixedSize(horizontal: false, vertical: true)
    }
}

/// The checks in three lists: how the line is put together, which flags go together, and what the
/// line runs that can be seen on this Mac.
struct StudioChecks: View {
    @ObservedObject var model: WorkbenchModel
    let theme: Theme
    var showsHostEnvironment = true
    var editSource: ((CommandExplainer.Issue) -> Void)? = nil

    var body: some View {
        if !model.text.trimmingCharacters(in: .whitespaces).isEmpty {
            let checks = CommandDraft.checks(for: model.explanation, presence: showsHostEnvironment ? Self.presence : { _ in .notChecked })
            VStack(alignment: .leading, spacing: 10) {
                issues("Structure", checks.structural, outcome: model.draft.structureOutcome)
                issues("Compatibility", checks.compatibility, outcome: model.draft.compatibilityOutcome)
                if showsHostEnvironment, !checks.environment.isEmpty { environment(checks.environment) }
            }
            .padding(10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(theme.background))
            .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(theme.surfaceBorder))
        }
    }

    /// Looks a program up without running it.
    private static func presence(_ name: String) -> CommandDraft.Presence {
        if CommandResolver.isBuiltin(name) { return .builtIn }
        return CommandResolver.shared.isKnown(name, workingDirectory: nil) ? .found : .notChecked
    }

    private func title(_ words: String) -> some View {
        Text(words.uppercased()).font(.system(size: 10, weight: .semibold)).tracking(0.6)
            .foregroundStyle(theme.textSecondary)
            .accessibilityAddTraits(.isHeader)
    }

    private func issues(_ name: String, _ found: [CommandExplainer.Issue],
                        outcome: CommandDraft.CheckOutcome) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            title(name)
            switch outcome {
            case .noIssues:
                if found.isEmpty { row("checkmark.circle", .ink(.good), "No issues found") }
            case .partial(let reason):
                row("questionmark.circle", theme.textSecondary, "Partially checked. \(reason)")
            case .notChecked(let reason):
                row("questionmark.circle", theme.textSecondary, "Not checked. \(reason)")
            }
            ForEach(Array(found.enumerated()), id: \.offset) { _, issue in
                let tint: Color = issue.level == .danger ? .ink(.danger) : (issue.level == .warn ? .ink(.caution) : theme.textSecondary)
                HStack(alignment: .top, spacing: 6) {
                    row(issue.level == .danger ? "xmark.octagon.fill" : (issue.level == .warn ? "exclamationmark.triangle.fill" : "info.circle"),
                        tint, issue.text, said: issue.level == .danger ? "Error: " : (issue.level == .warn ? "Warning: " : ""))
                    if let editSource, let range = issue.sourceRange, !range.isEmpty {
                        Button("Edit Source") { editSource(issue) }
                            .controlSize(.small)
                            .accessibilityLabel("Edit source for \(issue.text)")
                    }
                }
            }
        }
    }

    private func environment(_ programs: [CommandDraft.Program]) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            title("Environment")
            ForEach(programs) { program in
                let known = program.presence != .notChecked
                row(known ? "checkmark.circle" : "questionmark.circle",
                    known ? .ink(.good) : theme.textSecondary,
                    "\(program.name): \(program.words)")
            }
            if programs.contains(where: { $0.presence == .notChecked }) {
                Text("An alias or a function in your shell cannot be seen from here.")
                    .font(.system(size: 10)).foregroundStyle(theme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    /// `said` is what the symbol shows, for a screen reader.
    private func row(_ symbol: String, _ tint: Color, _ words: String, said: String = "") -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            Image(systemName: symbol).font(.system(size: 10)).foregroundStyle(tint)
            Text(words).font(.system(size: 12)).foregroundStyle(theme.textPrimary)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(said + words)
    }
}
