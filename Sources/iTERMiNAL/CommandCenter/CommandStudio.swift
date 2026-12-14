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
    /// No room for a body under this row: it offers the whole page instead.
    var folded = false
    /// Room for the risk and check readings beside the command.
    var roomy = true
    let onInsert: (String) -> Void

    @State private var copied = false
    @FocusState private var commandFocused: Bool

    private var isEmpty: Bool { model.text.trimmingCharacters(in: .whitespaces).isEmpty }

    /// Under 720 the readings have no room beside the command without cutting it.
    private var readingsBelow: Bool { showsLayoutControls && !roomy && (collapsed || folded) && !isEmpty }
    /// Narrow and open: the command takes a row of its own, under the controls.
    private var stacked: Bool { showsLayoutControls && narrow && !collapsed && !folded }

    var body: some View {
        VStack(alignment: .leading, spacing: PanelMetrics.iconGap) {
            // One field in every arrangement: the caret, the selection and the
            // keyboard stay where they are when the bar takes a second row.
            CommandBarLayout(stacked: stacked) {
                HStack(spacing: 0) { leading }
                HStack(spacing: 10) { commandParts }
                HStack(spacing: 0) {
                    if showsLayoutControls, roomy, collapsed || folded, !isEmpty {
                        VStack(alignment: .leading, spacing: 2) { readings }
                            .font(.system(size: 11, weight: .medium))
                            .fixedSize()
                    }
                }
                actions
            }
            if readingsBelow {
                HStack(spacing: 10) { readings }
                    .font(.system(size: 11, weight: .medium))
                    .lineLimit(1)
            }
        }
        .controlSize(.regular)
        .padding(.horizontal, 16)
        .padding(.top, 2)
        .padding(.bottom, 10)
    }

    @ViewBuilder
    private var leading: some View {
        if showsLayoutControls, folded {
            Button(narrow ? "Expand" : "Expand draft") { expand() }
                .buttonStyle(PanelActionStyle(height: PanelMetrics.iconTarget, horizontalPadding: 8))
                .fixedSize()
                .accessibilityLabel("Expand draft")
                .help("Fill the page with the draft")
        } else if showsLayoutControls {
            collapseButton
        }
    }

    @ViewBuilder
    private var readings: some View {
        StudioRisk(model: model, theme: theme)
        StudioCheck(model: model, theme: theme)
    }

    /// The clear button and the field, drawn as one bar.
    private var commandParts: some View {
        HStack(spacing: 0) {
            // At the bar's leading edge. Its room is kept when there is nothing to
            // clear, so what you type does not move.
            Button {
                model.text = ""
            } label: {
                Image(systemName: "xmark.circle.fill")
                    .font(.system(size: 13))
                    .foregroundStyle(theme.textSecondary)
                    .frame(width: PanelMetrics.iconTarget, height: PanelMetrics.iconTarget)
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
                .padding(.leading, PanelMetrics.iconGap)
                .padding(.trailing, 10)
        }
        .padding(.leading, PanelMetrics.choiceInset)
        .frame(height: PanelMetrics.prominentHeight)
        .background(RoundedRectangle(cornerRadius: 7, style: .continuous).fill(theme.background))
        .overlay(RoundedRectangle(cornerRadius: 7, style: .continuous).strokeBorder(theme.surfaceBorder))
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
                if !narrow || stacked { Text("Draft").font(.system(size: 12, weight: .semibold)) }
            }
            .foregroundStyle(theme.textPrimary)
            .frame(width: stacked ? 60 : narrow ? PanelMetrics.iconTarget : 100,
                   height: PanelMetrics.iconTarget, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(collapsed ? "Open the draft" : "Close the draft")
        .accessibilityLabel("Draft")
        .accessibilityValue(collapsed ? "closed" : "open")
    }

    private func expand() {
        collapsed = false
        model.expanded = true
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
                    .frame(width: PanelMetrics.iconTarget, height: PanelMetrics.iconTarget)
                    .contentShape(Rectangle())
                    .accessibilityLabel("Draft undo and redo")
            }
            .menuStyle(.button)
            .buttonStyle(PanelPressStyle())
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
            if showsLayoutControls, !folded {
                BarIconButton(icon: model.expanded ? "arrow.down.right.and.arrow.up.left" : "arrow.up.left.and.arrow.down.right",
                              help: model.expanded ? "Shrink the draft back to the bottom of the page" : "Fill the page with the draft",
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
            let tint: Color = level == .destructive ? .ink(.danger) : (level == .careful ? .ink(.caution) : theme.textSecondary)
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
                let read = model.draft.nothingFoundWords == "No issues found"
                label(model.draft.nothingFoundWords, read ? "checkmark.circle.fill" : "questionmark.circle",
                      read ? .ink(.good) : theme.textSecondary)
            } else {
                let danger = issues.contains { $0.level == .danger }
                label(issues.count == 1 ? "1 thing to check" : "\(issues.count) things to check",
                      danger ? "xmark.octagon.fill" : "exclamationmark.triangle.fill",
                      danger ? .ink(.danger) : (issues.contains { $0.level == .warn } ? .ink(.caution) : theme.textSecondary))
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
        @Environment(\.colorScheme) private var colorScheme
        @Environment(\.appThemeID) private var appThemeID

        private var fill: Color {
            let ink = PanelInk(palette: AppThemes.theme(id: appThemeID).palette(dark: colorScheme == .dark))
            switch ControlPhase.resolve(enabled: isEnabled, pressed: configuration.isPressed, hovered: hovering) {
            case .pressed: return Color(p3: ink.pressedFace)
            case .hovered: return Color(p3: ink.hoverFace)
            case .idle, .disabled: return theme.surface.opacity(0.6)
            }
        }

        var body: some View {
            let small = controlSize == .small || controlSize == .mini
            configuration.label
                .font(.system(size: small ? 11 : 12, weight: .medium))
                .foregroundStyle(theme.textPrimary)
                .lineLimit(1)
                .padding(.horizontal, small ? 8 : 10)
                .frame(minHeight: small ? 22 : 26)
                .background(RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill(fill)
                    .animation(Motion.hover, value: hovering))
                .overlay(RoundedRectangle(cornerRadius: 6, style: .continuous).strokeBorder(theme.surfaceBorder))
                .opacity(isEnabled ? 1 : 0.45)
                .contentShape(Rectangle())
                .onHover { hovering = $0 }
        }
    }
}

/// The command bar's four parts: what leads, the command, the readings and the
/// actions, in one row, or with the command on a row of its own under the rest.
private struct CommandBarLayout: Layout {
    let stacked: Bool
    private let gap: CGFloat = 10
    private let rowGap = PanelMetrics.iconGap

    private func plan(_ width: CGFloat, _ parts: Subviews) -> (sizes: [CGSize], command: CGSize) {
        let sizes = parts.map { $0.sizeThatFits(.unspecified) }
        let others = [0, 2, 3].map { sizes[$0].width }.filter { $0 > 0 }
        let room = stacked ? width : max(0, width - others.reduce(0, +) - gap * CGFloat(others.count))
        return (sizes, parts[1].sizeThatFits(ProposedViewSize(width: room, height: nil)))
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.replacingUnspecifiedDimensions(by: CGSize(width: 480, height: 0)).width
        let (sizes, command) = plan(width, subviews)
        let row = [0, 2, 3].map { sizes[$0].height }.max() ?? 0
        return CGSize(width: width, height: stacked ? row + rowGap + command.height : max(row, command.height))
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let (sizes, command) = plan(bounds.width, subviews)
        let row = [0, 2, 3].map { sizes[$0].height }.max() ?? 0
        let middle = bounds.minY + (stacked ? row : max(row, command.height)) / 2
        func place(_ index: Int, _ x: CGFloat) {
            subviews[index].place(at: CGPoint(x: x, y: middle), anchor: .leading, proposal: ProposedViewSize(sizes[index]))
        }
        place(0, bounds.minX)
        place(3, bounds.maxX - sizes[3].width)
        place(2, bounds.maxX - sizes[3].width - gap - sizes[2].width)
        if stacked {
            subviews[1].place(at: CGPoint(x: bounds.minX, y: bounds.minY + row + rowGap), proposal: ProposedViewSize(command))
        } else {
            subviews[1].place(at: CGPoint(x: bounds.minX + (sizes[0].width > 0 ? sizes[0].width + gap : 0), y: middle),
                              anchor: .leading, proposal: ProposedViewSize(command))
        }
    }
}
