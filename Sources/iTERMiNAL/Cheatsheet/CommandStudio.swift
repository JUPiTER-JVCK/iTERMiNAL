import SwiftUI
import AppKit

/// The Studio's one row that is always there: the live command, what is known about its risk, and
/// Copy, Insert and Expand. Insert only fills the composer; nothing here runs a command.
struct StudioCommandBar: View {
    @ObservedObject var model: WorkbenchModel
    let theme: Theme
    @Binding var collapsed: Bool
    let onInsert: (String) -> Void

    @State private var copied = false

    private var isEmpty: Bool { model.text.trimmingCharacters(in: .whitespaces).isEmpty }

    var body: some View {
        HStack(spacing: 10) {
            Button {
                collapsed.toggle()
                if collapsed { model.expanded = false }
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: collapsed ? "chevron.right" : "chevron.down")
                        .font(.system(size: 9, weight: .semibold))
                        .frame(width: 10)
                    Text("Workbench").font(.system(size: 12, weight: .semibold))
                }
                .foregroundStyle(theme.textPrimary)
                .frame(width: 100, alignment: .leading)
            }
            .buttonStyle(.plain)
            .help(collapsed ? "Open the workbench" : "Close the workbench")
            TextField("Type a command, or press Build on any example", text: $model.text)
                .textFieldStyle(.plain)
                .font(.system(size: 13, weight: .medium, design: .monospaced))
                .autocorrectionDisabled()
                .onSubmit { onInsert(model.text) }
                .padding(.horizontal, 10)
                .frame(height: 28)
                .background(RoundedRectangle(cornerRadius: 7, style: .continuous).fill(theme.background))
                .overlay(RoundedRectangle(cornerRadius: 7, style: .continuous).strokeBorder(theme.surfaceBorder))
            riskBadge
            Button(copied ? "Copied" : "Copy") {
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(model.text, forType: .string)
                copied = true
                DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { copied = false }
            }
            .frame(width: 64)
            .help("Copy this command")
            Button("Insert") { onInsert(model.text) }
                .frame(width: 64)
                .help("Put this in the composer's input. It is not run.")
                .disabled(isEmpty)
            Button {
                if !model.expanded { collapsed = false }
                model.expanded.toggle()
            } label: {
                Image(systemName: model.expanded ? "arrow.down.right.and.arrow.up.left" : "arrow.up.left.and.arrow.down.right")
            }
            .help(model.expanded ? "Shrink the workbench back to the bottom of the page" : "Fill the page with the workbench")
            .accessibilityLabel(model.expanded ? "Shrink the workbench" : "Expand the workbench")
        }
        .controlSize(.regular)
        .padding(.horizontal, 16)
        .padding(.top, 2)
        .padding(.bottom, 10)
    }

    /// The draft's reading of the risk. The reasons are in the Blueprint, and here on hover.
    @ViewBuilder
    private var riskBadge: some View {
        if let words = model.draft.riskBadge {
            let level = model.draft.risk.level
            let tint: Color = level == .destructive ? .red : (level == .careful ? .orange : theme.textSecondary)
            let reasons = model.draft.risk.reasons.map(\.text)
            Text(words)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(tint)
                .lineLimit(1)
                .fixedSize()
                .padding(.horizontal, 8)
                .frame(height: 22)
                .background(Capsule().fill(tint.opacity(0.12)))
                .overlay(Capsule().strokeBorder(tint.opacity(0.5)))
                .help(reasons.isEmpty ? "Read from the text of the command. It is not a promise that the command is harmless." : reasons.joined(separator: "\n"))
                .accessibilityLabel("Risk: \(words)")
        }
    }
}
