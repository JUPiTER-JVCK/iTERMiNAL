import SwiftUI
import AppKit

// The Studio's Build form: one step's arguments and flags, drawn from `CommandDraft.Form`. What the
// controls are comes from the table; every edit splices the command line.

/// The arguments a tool names, each with its role.
struct StudioArguments: View {
    @ObservedObject var model: WorkbenchModel
    let theme: Theme
    let form: CommandDraft.Form
    @Environment(\.studioDepth) private var depth

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            ForEach(form.arguments) { field in
                VStack(alignment: .leading, spacing: 3) {
                    Text(field.label)
                        .font(.system(size: 11)).foregroundStyle(theme.textSecondary)
                    HStack(alignment: .top, spacing: 6) {
                        StudioValue(model: model, theme: theme, field: field)
                        if field.isOn {
                            Button { model.set(field, to: "", expand: false) } label: {
                                Image(systemName: "xmark").font(.system(size: 9, weight: .bold)).foregroundStyle(theme.textSecondary)
                                    .frame(width: 20, height: 24).contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .help("Take this argument out")
                            .accessibilityLabel("Remove: \(field.label)")
                        }
                    }
                    if model.editorFocus == .argument(field.id) {
                        argumentHelp(field)
                    }
                }
            }
        }
    }

    private func argumentHelp(_ field: CommandDraft.Field) -> some View {
        let examples = field.kind.map { CommandDraft.suggestions(kind: $0, name: field.label) } ?? []
        let example = examples.first.map { "Example value: \($0)." } ?? ""
        let caveat: String
        switch field.kind {
        case .glob: caveat = "Quote the pattern so the program receives it intact."
        case .regex: caveat = "Supported pattern syntax depends on the tool and its flags."
        case .folder, .file: caveat = "Relative paths start from the terminal’s current directory."
        default: caveat = "Spaces stay within this argument when the builder quotes it."
        }
        return VStack(alignment: .leading, spacing: 3) {
            Text(field.label)
            if depth != .concise, !example.isEmpty { Text(example).fontDesign(.monospaced) }
            Text(caveat)
        }
        .font(.caption)
        .foregroundStyle(theme.textSecondary)
        .fixedSize(horizontal: false, vertical: true)
    }
}

/// A step's flags, in the table's sections.
struct StudioOptions: View {
    @ObservedObject var model: WorkbenchModel
    let theme: Theme
    let form: CommandDraft.Form

    /// The sections opened or closed by hand; the rest follow whether anything in them is on,
    /// and start closed where there is little room.
    @State private var opened: [String: Bool] = [:]
    @Environment(\.studioCompact) private var compact
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            ForEach(form.groups, id: \.self) { group in
                let fields = form.options.filter { $0.group == group }
                let on = fields.filter(\.isOn).count
                DisclosureGroup(isExpanded: Binding(
                    get: { opened[group] ?? (!compact && on > 0) },
                    set: { opened[group] = $0 }
                )) {
                    LazyVStack(alignment: .leading, spacing: 6) {
                        ForEach(fields) { field in row(field) }
                    }
                    .padding(.top, 4)
                    // A disclosure group centres what is narrower than it.
                    .frame(maxWidth: .infinity, alignment: .leading)
                } label: {
                    // The whole row opens the section; the arrow alone is a small target.
                    Button {
                        withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.15)) {
                            opened[group] = !(opened[group] ?? (!compact && on > 0))
                        }
                    } label: {
                        HStack(spacing: 6) {
                            Text(group).font(.system(size: 12, weight: .semibold)).foregroundStyle(theme.textPrimary)
                            if on > 0 { Text("\(on) on").font(.system(size: 11)).foregroundStyle(theme.textSecondary) }
                        }
                        .padding(.vertical, 3)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private func row(_ field: CommandDraft.Field) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            if case .flag(_, 0) = field.source {
                Toggle(isOn: Binding(get: { field.isOn }, set: { _ in model.toggle(field) })) {
                    (compact ? AnyLayout(VStackLayout(alignment: .leading, spacing: 1))
                             : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: 8))) {
                        Text(field.label)
                            .font(.system(size: 12, weight: .medium, design: .monospaced))
                            .foregroundStyle(theme.textPrimary)
                        Text(field.detail)
                            .font(.system(size: 11)).foregroundStyle(theme.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                        if field.risk > .normal {
                            Text(field.risk == .destructive ? "Destructive" : "Careful")
                                .font(.system(size: 10, weight: .semibold))
                                .foregroundStyle(field.risk == .destructive ? Color.red : Color.orange)
                        }
                    }
                }
                .toggleStyle(StudioCheckboxStyle(theme: theme))
                .disabled(field.disabledReason != nil)
                if let reason = field.disabledReason {
                    Text(reason).font(.system(size: 10)).foregroundStyle(Color.orange).padding(.leading, 20)
                }
            }
            if field.isOn, field.kind != nil {
                StudioValue(model: model, theme: theme, field: field)
                    .padding(.leading, 20)
                    .transition(reduceMotion ? .identity : .opacity)
            }
        }
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.15), value: field.isOn)
    }
}

/// The control for one value, chosen by its kind.
struct StudioValue: View {
    @ObservedObject var model: WorkbenchModel
    let theme: Theme
    let field: CommandDraft.Field

    private var kind: ValueKind { field.kind ?? .text }

    /// What the line gives, with a value still to be filled in shown as empty.
    private var value: String {
        let v = field.value ?? ""
        return CommandExplainer.isPlaceholder(v) ? "" : v
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            control
            if !isPicked, CommandExplainer.canExpand(value) {
                Toggle("Let the shell expand it", isOn: Binding(
                    get: { field.isExpanded },
                    set: { model.set(field, to: value, expand: $0) }
                ))
                .toggleStyle(StudioCheckboxStyle(theme: theme))
                .font(.system(size: 11))
                .help(field.isExpanded
                    ? "The shell replaces wildcards, variables and ~ before the program sees this."
                    : "The program receives this exactly as written.")
            }
            if let problem = field.problem {
                Text(problem).font(.system(size: 11)).foregroundStyle(Color.red)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    /// The value is picked or counted, so there is nothing for the shell to expand.
    private var isPicked: Bool {
        switch kind {
        case .number, .signedNumber, .choice: return true
        default: return false
        }
    }

    @ViewBuilder
    private var control: some View {
        switch kind {
        case .choice(let choices): choice(choices)
        case .number, .signedNumber:
            HStack(spacing: 4) {
                text("number").frame(width: 110)
                step(-1, "minus")
                step(1, "plus")
            }
        case .file, .folder:
            HStack(spacing: 6) {
                text(kind == .folder ? "folder" : "file or path")
                Button("Choose…") { choosePath() }.controlSize(.small)
            }
        case .glob: text("pattern, such as *.txt")
        case .regex: text("regular expression")
        case .text: text("value")
        }
    }

    private func text(_ placeholder: String) -> some View {
        let focus = Binding(
            get: { model.editorFocus == .argument(field.id) },
            set: { focused in
                if focused {
                    model.editorFocus = .argument(field.id)
                    model.selectedTokenRange = field.argumentRange
                }
            }
        )
        return BuilderField(value: value, placeholder: placeholder, theme: theme,
                            focus: focus, focusRequest: model.editorFocusRequest) {
            model.set(field, to: $0, expand: field.isExpanded)
        }
        .accessibilityLabel(field.label)
    }

    private func step(_ delta: Int, _ symbol: String) -> some View {
        let next = CommandDraft.stepped(value, by: delta, kind: kind)
        return Button { if let next { model.set(field, to: next, expand: false) } } label: {
            Image(systemName: symbol).frame(width: 12, height: 12)
        }
        .controlSize(.small)
        .disabled(next == nil)
        .accessibilityLabel(delta > 0 ? "One more" : "One fewer")
    }

    @ViewBuilder
    private func choice(_ choices: [ValueKind.Choice]) -> some View {
        let picked = Binding(get: { value }, set: { model.set(field, to: $0, expand: false) })
        if choices.count <= 4 {
            StudioSegments(title: field.label,
                           options: choices.map { (value: $0.value, label: $0.label) },
                           selection: picked,
                           theme: theme)
        } else {
            Menu {
                ForEach(choices, id: \.value) { c in
                    Button("\(c.value)   \(c.label)") { picked.wrappedValue = c.value }
                }
            } label: {
                Text(value.isEmpty ? "choose" : choices.first { $0.value == value }.map { "\($0.value)   \($0.label)" } ?? value)
                    .font(.system(size: 12, design: .monospaced))
            }
            .menuStyle(.button)
            .fixedSize()
        }
    }

    /// Asks for a path and writes it into the line. Nothing is opened or read.
    private func choosePath() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = kind == .file
        panel.allowsMultipleSelection = false
        panel.message = field.label
        if panel.runModal() == .OK, let url = panel.url {
            model.set(field, to: url.path, expand: false)
        }
    }
}

/// A checkbox in the theme's own colours; the system's fills with the accent colour.
struct StudioCheckboxStyle: ToggleStyle {
    let theme: Theme

    func makeBody(configuration: Configuration) -> some View {
        Face(theme: theme, configuration: configuration)
    }

    private struct Face: View {
        let theme: Theme
        let configuration: ToggleStyleConfiguration

        @Environment(\.isEnabled) private var isEnabled

        var body: some View {
            Button { configuration.isOn.toggle() } label: {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    box.alignmentGuide(.firstTextBaseline) { $0[.bottom] - 3 }
                    configuration.label
                }
                .opacity(isEnabled ? 1 : 0.45)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityRepresentation {
                Toggle(isOn: configuration.$isOn) { configuration.label }
            }
        }

        private var box: some View {
            RoundedRectangle(cornerRadius: 4, style: .continuous)
                .fill(theme.surface.opacity(configuration.isOn ? 1 : 0.5))
                .overlay(RoundedRectangle(cornerRadius: 4, style: .continuous)
                    .strokeBorder(theme.textSecondary.opacity(configuration.isOn ? 1 : 0.55)))
                .overlay {
                    if configuration.isOn {
                        Image(systemName: "checkmark").font(.system(size: 9, weight: .bold))
                            .foregroundStyle(theme.textPrimary)
                    }
                }
                .frame(width: 14, height: 14)
        }
    }
}

private struct StudioCompactKey: EnvironmentKey {
    static let defaultValue = false
}

extension EnvironmentValues {
    /// The workbench has room for one pane, so the form stacks what it would set side by side.
    var studioCompact: Bool {
        get { self[StudioCompactKey.self] }
        set { self[StudioCompactKey.self] = newValue }
    }
}
