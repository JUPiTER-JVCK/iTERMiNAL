import SwiftUI

// The Studio's Build pane: the check's findings, then a card for each step of the line, with its
// program, arguments and flags, and the controls that add steps and redirects.

/// A one-line text field that hands back what was typed as it is typed, and follows the command
/// when something else changes it. An empty field changes nothing.
struct BuilderField: View {
    let value: String
    let placeholder: String
    let theme: Theme
    let commit: (String) -> Void
    @State private var draft = ""

    var body: some View {
        TextField(placeholder, text: $draft)
            .textFieldStyle(.plain)
            .font(.system(size: 12, design: .monospaced))
            .autocorrectionDisabled()
            .padding(.horizontal, 8)
            .frame(height: 24)
            .background(RoundedRectangle(cornerRadius: 6, style: .continuous).fill(theme.background))
            .overlay(RoundedRectangle(cornerRadius: 6, style: .continuous).strokeBorder(theme.surfaceBorder))
            .onAppear { draft = value }
            .onChange(of: value) { _, new in
                if new != draft.trimmingCharacters(in: .whitespaces) { draft = new }
            }
            .onChange(of: draft) { _, new in
                let t = new.trimmingCharacters(in: .whitespaces)
                if !t.isEmpty && t != value { commit(t) }
            }
    }
}

/// Builds a command from parts: choose the program and subcommand, switch flags on from a list, edit
/// each value and argument in its own field, join steps with pipes and conditions, and see the line
/// checked as it grows. It edits the same text as the field above it, so either can be used.
struct CommandBuilder: View {
    @ObservedObject var model: WorkbenchModel
    let theme: Theme
    let accent: Color

    private var x: CommandExplainer.Explanation { model.explanation }
    private var stages: [CommandExplainer.Stage] { x.stages.filter { $0.commandWord != nil } }

    private static let starters = ["ls", "grep", "find", "git", "tar", "curl", "sed", "awk", "chmod", "ssh"]
    static let connectors: [(op: String, words: String)] = [
        ("|", "feeds the next step"),
        ("&&", "next step only if this worked"),
        ("||", "next step only if this failed"),
        (";", "then the next, whatever happened"),
        ("&", "runs in the background"),
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            validation
            if stages.isEmpty {
                starter
            } else {
                let list = stages
                let forms = model.forms
                ForEach(list, id: \.index) { st in
                    if st.index != list.first?.index { connector(before: st) }
                    stageCard(st, forms: forms, number: list.count > 1 ? (list.firstIndex { $0.index == st.index } ?? 0) + 1 : nil)
                }
                footerControls
            }
        }
    }

    // MARK: Command validation

    @ViewBuilder
    private var validation: some View {
        // A line with nothing to report says so in the command bar.
        let issues = model.text.trimmingCharacters(in: .whitespaces).isEmpty ? [] : model.issues
        if !issues.isEmpty {
            VStack(alignment: .leading, spacing: 4) {
                ForEach(Array(issues.enumerated()), id: \.offset) { _, issue in
                    let tint: Color = issue.level == .danger ? .red : (issue.level == .warn ? .orange : theme.textSecondary)
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        Image(systemName: issue.level == .danger ? "xmark.octagon.fill" : "exclamationmark.triangle.fill")
                            .font(.system(size: 10)).foregroundStyle(tint)
                        Text(issue.text).font(.system(size: 12)).foregroundStyle(theme.textPrimary)
                            .fixedSize(horizontal: false, vertical: true)
                        Spacer(minLength: 0)
                    }
                }
            }
            .padding(.horizontal, 10).padding(.vertical, 6)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(theme.surface))
        }
    }

    // MARK: Starting

    private var starter: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Start with a program")
                .font(.system(size: 12)).foregroundStyle(theme.textSecondary)
            // As many to a row as fit.
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 52), spacing: 6, alignment: .leading)], alignment: .leading, spacing: 6) {
                ForEach(Self.starters, id: \.self) { name in
                    Button(name) { model.start(name) }
                        .controlSize(.small)
                        .fixedSize()
                }
            }
            Text("Or pick any program from the list on the left and press a flag to add it.")
                .font(.system(size: 11)).foregroundStyle(theme.textSecondary)
        }
    }

    // MARK: One step

    private func stageCard(_ st: CommandExplainer.Stage, forms: [CommandDraft.Form], number: Int?) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                if let number { wbNumberBadge(number, theme: theme) }
                BuilderField(value: st.commandWord?.value ?? "", placeholder: "program", theme: theme) { model.rename(st, to: $0) }
                    .frame(width: 120)
                subcommandMenu(st)
                Spacer(minLength: 0)
                Button { model.removeStage(st) } label: {
                    Image(systemName: "trash").font(.system(size: 11)).foregroundStyle(theme.textSecondary)
                }
                .buttonStyle(.plain)
                .help(number == nil ? "Clear the command" : "Remove this step")
                .accessibilityLabel(number == nil ? "Clear the command" : "Remove this step")
            }
            let form = forms.first { $0.stage == st.index }
            if let form, form.coversArguments {
                StudioArguments(model: model, theme: theme, form: form)
            } else {
                wordFields(st)
            }
            Button { model.addArgument(to: st) } label: { Label("Add argument", systemImage: "plus") }
                .controlSize(.small)
                .help("Add a file, folder, pattern or other argument to this step")
            if let form {
                StudioOptions(model: model, theme: theme, form: form)
            }
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(theme.background))
        .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(theme.surfaceBorder))
    }

    /// The plain arguments as numbered words, for a program whose arguments the table does not name.
    private func wordFields(_ st: CommandExplainer.Stage) -> some View {
            ForEach(Array(st.positional.enumerated()), id: \.offset) { i, word in
                HStack(spacing: 8) {
                    Text("argument \(i + 1)")
                        .font(.system(size: 11)).foregroundStyle(theme.textSecondary)
                        .frame(width: 84, alignment: .leading)
                    BuilderField(value: word.value, placeholder: "value", theme: theme) {
                        model.replace(word.start..<word.end, with: WorkbenchModel.quote($0))
                    }
                    Button { model.cut(word.start..<word.end) } label: {
                        Image(systemName: "xmark").font(.system(size: 9, weight: .bold)).foregroundStyle(theme.textSecondary)
                            .frame(width: 20, height: 20).contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .help("Remove this argument")
                    .accessibilityLabel("Remove argument \(i + 1)")
                }
            }
    }

    // MARK: Subcommands

    @ViewBuilder
    private func subcommandMenu(_ st: CommandExplainer.Stage) -> some View {
        if let spec = st.spec, spec.hasSubcommands, let program = st.command {
            Menu {
                ForEach(spec.subcommands, id: \.display) { sub in
                    Button(sub.names[0]) { model.useSubcommand(program: program, subcommand: sub.names[0]) }
                }
            } label: {
                Text(st.subcommand?.names[0] ?? "subcommand")
            }
            .menuStyle(.button)
            .fixedSize()
            .help("Choose what \(program) should do")
        }
    }

    // MARK: Conditions between steps

    @ViewBuilder
    private func connector(before st: CommandExplainer.Stage) -> some View {
        let k = st.index - 1
        if k >= 0, k < x.links.count {
            let op = x.links[k].op
            Menu {
                ForEach(Self.connectors, id: \.op) { c in
                    Button("\(c.op)   \(c.words)") { model.setLink(k, to: c.op) }
                }
            } label: {
                HStack(spacing: 6) {
                    Text(op).font(.system(size: 12, weight: .semibold, design: .monospaced)).foregroundStyle(Color(nsColor: .systemBlue))
                    Text(Self.connectors.first { $0.op == op }?.words ?? "")
                        .font(.system(size: 11)).foregroundStyle(theme.textSecondary)
                }
            }
            .menuStyle(.button)
            .fixedSize()
            .padding(.leading, 10)
            .help("Change how this step is joined to the one before")
        }
    }

    private var footerControls: some View {
        HStack(spacing: 8) {
            Menu {
                ForEach(Self.connectors, id: \.op) { c in
                    Button("\(c.op)   \(c.words)") { model.addStage(joinedBy: c.op) }
                }
            } label: {
                Label("Add step", systemImage: "plus.circle")
            }
            .menuStyle(.button)
            .fixedSize()
            .help("Join another program on, as a pipe or a condition")
            Menu {
                Button(">   write to a file, replacing it") { model.addRedirect(">") }
                Button(">>  add to the end of a file") { model.addRedirect(">>") }
                Button("2>&1  send errors the same way") { model.addRedirect("2>&1") }
            } label: {
                Label("Redirect", systemImage: "arrow.right.doc.on.clipboard")
            }
            .menuStyle(.button)
            .fixedSize()
            .help("Send the output to a file")
            Spacer(minLength: 0)
        }
    }
}
