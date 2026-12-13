import SwiftUI
import AppKit

/// The Studio's one row that is always there: the live command, what is known about its risk, and
/// Copy, Insert and Expand. Insert only fills the composer; nothing here runs a command.
struct StudioCommandBar: View {
    @ObservedObject var model: WorkbenchModel
    let theme: Theme
    @Binding var collapsed: Bool
    /// Too narrow for the word beside the arrow.
    var narrow = false
    var showsLayoutControls = true
    let onInsert: (String) -> Void

    @State private var copied = false
    @FocusState private var commandFocused: Bool

    private var isEmpty: Bool { model.text.trimmingCharacters(in: .whitespaces).isEmpty }

    var body: some View {
        HStack(spacing: 10) {
            if showsLayoutControls { collapseButton }
            // Between the label and the field, so it clears what is typed. Its room is kept when
            // there is nothing to clear, so the field does not move as you type.
            Button {
                model.text = ""
            } label: {
                Image(systemName: "xmark.circle.fill")
                    .font(.system(size: 13))
                    .foregroundStyle(theme.textSecondary)
                    .frame(width: 18, height: 24)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .opacity(isEmpty ? 0 : 1)
            .disabled(isEmpty)
            .help("Clear the command")
            .accessibilityLabel("Clear command")
            TextField("Type a command, or press Build on any example", text: $model.text)
                .textFieldStyle(.plain)
                .focused($commandFocused)
                .onAppear { commandFocused = model.editorFocus == .command }
                .onChange(of: model.editorFocusRequest) { _, _ in
                    if model.editorFocus == .command { commandFocused = true }
                }
                .onChange(of: commandFocused) { _, focused in
                    if focused { model.editorFocus = .command }
                }
                .onKeyPress(characters: CharacterSet(charactersIn: "zZ")) { press in
                    guard press.modifiers == .command || press.modifiers == [.command, .shift] else { return .ignored }
                    if press.modifiers.contains(.shift) { model.draftUndo.redo() }
                    else { model.draftUndo.undo() }
                    return .handled
                }
                .font(.system(size: 13, weight: .medium, design: .monospaced))
                .autocorrectionDisabled()
                .onSubmit { onInsert(model.text) }
                // The field takes Escape for itself, so the dock never hears it from here.
                .onKeyPress(.escape) {
                    guard showsLayoutControls, model.expanded else { return .ignored }
                    model.expanded = false
                    return .handled
                }
                .accessibilityLabel("Command")
                .padding(.horizontal, 10)
                .frame(height: 28)
                .background(RoundedRectangle(cornerRadius: 7, style: .continuous).fill(theme.background))
                .overlay(RoundedRectangle(cornerRadius: 7, style: .continuous).strokeBorder(theme.surfaceBorder))
            // Closed, the pane headers that carry these are out of sight.
            if showsLayoutControls, collapsed, !isEmpty {
                VStack(alignment: .leading, spacing: 2) {
                    StudioRisk(model: model, theme: theme)
                    StudioCheck(model: model, theme: theme)
                }
                .font(.system(size: 11, weight: .medium))
                .fixedSize()
            }
            actions
        }
        .controlSize(.regular)
        .padding(.horizontal, 16)
        .padding(.top, 2)
        .padding(.bottom, 10)
    }

    private var collapseButton: some View {
        Button {
            collapsed.toggle()
            if collapsed { model.expanded = false }
        } label: {
            HStack(spacing: 6) {
                Image(systemName: collapsed ? "chevron.right" : "chevron.down")
                    .font(.system(size: 9, weight: .semibold))
                    .frame(width: 10)
                if !narrow { Text("Workbench").font(.system(size: 12, weight: .semibold)) }
            }
            .foregroundStyle(theme.textPrimary)
            .frame(width: narrow ? 18 : 100, height: 24, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(collapsed ? "Open the workbench" : "Close the workbench")
        .accessibilityLabel("Workbench")
        .accessibilityValue(collapsed ? "closed" : "open")
    }

    /// Copy, Insert and Expand, drawn as the window bar's buttons are.
    private var actions: some View {
        HStack(spacing: 2) {
            Menu {
                Button("Undo Draft Edit") { model.draftUndo.undo() }
                    .disabled(!model.draftUndo.canUndo)
                Button("Redo Draft Edit") { model.draftUndo.redo() }
                    .disabled(!model.draftUndo.canRedo)
            } label: {
                Image(systemName: "arrow.uturn.backward")
                    .accessibilityLabel("Draft undo and redo")
            }
            .menuStyle(.borderlessButton)
            .fixedSize()
            BarIconButton(icon: copied ? "checkmark" : "doc.on.doc",
                          help: copied ? "Copied" : "Copy this command",
                          isActive: copied) {
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(model.text, forType: .string)
                copied = true
                DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { copied = false }
            }
            BarIconButton(icon: "text.insert",
                          help: "Insert into the composer's input. It is not run.",
                          isActive: false) { onInsert(model.text) }
                .disabled(isEmpty)
            if showsLayoutControls {
                BarIconButton(icon: model.expanded ? "arrow.down.right.and.arrow.up.left" : "arrow.up.left.and.arrow.down.right",
                              help: model.expanded ? "Shrink the workbench back to the bottom of the page" : "Fill the page with the workbench",
                              isActive: model.expanded) {
                    if !model.expanded { collapsed = false }
                    model.expanded.toggle()
                }
            }
        }
    }
}

/// The draft's reading of the risk, in a word or two. The reasons are in the Blueprint, and here on hover.
struct StudioRisk: View {
    @ObservedObject var model: WorkbenchModel
    let theme: Theme

    var body: some View {
        if let words = model.draft.riskBadge {
            let level = model.draft.risk.level
            let tint: Color = level == .destructive ? .red : (level == .careful ? .orange : theme.textSecondary)
            let reasons = model.draft.risk.reasons.map(\.text)
            let effects = model.draft.effects
            let labels = effects.summary.isEmpty ? words : effects.summary
            Text(labels)
                .foregroundStyle(tint)
                .lineLimit(1)
                .help(reasons.isEmpty ? "Read from the text of the command. It is not a promise that the command is harmless." : reasons.joined(separator: "\n"))
                .accessibilityLabel("Command risk. \(words). \(effects.summary)")
        }
    }
}

/// Whether anything in the line needs a look. A count; the builder lists what each one is.
struct StudioCheck: View {
    @ObservedObject var model: WorkbenchModel
    let theme: Theme

    var body: some View {
        if !model.text.trimmingCharacters(in: .whitespaces).isEmpty {
            let issues = model.issues
            if issues.isEmpty {
                let read = model.draft.uncheckedParts.isEmpty
                label(model.draft.nothingFoundWords, read ? "checkmark.circle.fill" : "questionmark.circle",
                      read ? Color(nsColor: .systemGreen) : theme.textSecondary)
            } else {
                let danger = issues.contains { $0.level == .danger }
                label(issues.count == 1 ? "1 thing to check" : "\(issues.count) things to check",
                      danger ? "xmark.octagon.fill" : "exclamationmark.triangle.fill",
                      danger ? .red : (issues.contains { $0.level == .warn } ? .orange : theme.textSecondary))
                    .help(issues.map(\.text).joined(separator: "\n"))
            }
        }
    }

    private func label(_ words: String, _ symbol: String, _ tint: Color) -> some View {
        HStack(spacing: 4) {
            Image(systemName: symbol)
            Text(words).lineLimit(1)
        }
        .foregroundStyle(tint)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(words)
    }
}

/// The page's text buttons: the theme's surface and text, where the system would tint them with
/// the accent colour.
struct StudioButtonStyle: ButtonStyle {
    let theme: Theme

    func makeBody(configuration: Configuration) -> some View {
        Face(theme: theme, configuration: configuration)
    }

    private struct Face: View {
        let theme: Theme
        let configuration: ButtonStyleConfiguration

        @State private var hovering = false
        @Environment(\.isEnabled) private var isEnabled
        @Environment(\.controlSize) private var controlSize

        var body: some View {
            let small = controlSize == .small || controlSize == .mini
            configuration.label
                .font(.system(size: small ? 11 : 12, weight: .medium))
                .foregroundStyle(theme.textPrimary)
                .lineLimit(1)
                .padding(.horizontal, small ? 8 : 10)
                .frame(minHeight: small ? 22 : 26)
                .background(RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill(theme.surface.opacity(configuration.isPressed || hovering ? 1 : 0.6)))
                .overlay(RoundedRectangle(cornerRadius: 6, style: .continuous).strokeBorder(theme.surfaceBorder))
                .opacity(isEnabled ? 1 : 0.45)
                .contentShape(Rectangle())
                .onHover { hovering = $0 }
        }
    }
}

/// A segmented choice in the theme's own colours; the system's fills with the accent colour.
struct StudioSegments<Value: Hashable>: View {
    let title: String
    let options: [(value: Value, label: String)]
    @Binding var selection: Value
    let theme: Theme

    var body: some View {
        HStack(spacing: 2) {
            ForEach(options, id: \.value) { option in
                let on = option.value == selection
                Button { selection = option.value } label: {
                    Text(option.label)
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(on ? theme.textPrimary : theme.textSecondary)
                        .lineLimit(1)
                        .padding(.horizontal, 9)
                        .frame(minHeight: 18)
                        .background(RoundedRectangle(cornerRadius: 5, style: .continuous).fill(on ? theme.surface : .clear))
                        .overlay(RoundedRectangle(cornerRadius: 5, style: .continuous)
                            .strokeBorder(on ? theme.textSecondary.opacity(0.55) : .clear))
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(on ? .isSelected : [])
            }
        }
        .padding(2)
        .background(RoundedRectangle(cornerRadius: 7, style: .continuous).fill(theme.surface.opacity(0.45)))
        .overlay(RoundedRectangle(cornerRadius: 7, style: .continuous).strokeBorder(theme.surfaceBorder))
        .fixedSize()
        // The buttons themselves are read, so that each is found where it is drawn.
        .accessibilityElement(children: .contain)
        .accessibilityLabel(title)
    }
}
