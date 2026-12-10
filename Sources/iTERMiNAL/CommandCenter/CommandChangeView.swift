import SwiftUI

/// What a command would change, drawn as two trees: before and after. Side by side when
/// there is room, one above the other when there is not.
struct CommandChangeView: View {
    let change: CommandSimulator.Change
    let theme: Theme

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .top, spacing: 12) {
                    side("Before", change.before)
                    Image(systemName: "arrow.right")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(theme.textSecondary)
                        .padding(.top, 20)
                        .accessibilityHidden(true)
                    side("After", change.after)
                    Spacer(minLength: 0)
                }
                VStack(alignment: .leading, spacing: 12) {
                    side("Before", change.before)
                    side("After", change.after)
                }
            }
            Text(change.summary)
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(theme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, 10).padding(.vertical, 8)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func side(_ title: String, _ rows: [CommandSimulator.Change.Row]) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(title.uppercased())
                .font(.system(size: 10, weight: .semibold)).tracking(0.6)
                .foregroundStyle(theme.textSecondary)
                .accessibilityAddTraits(.isHeader)
            Text(change.title)
                .font(.system(size: 11.5, weight: .semibold, design: .monospaced))
                .foregroundStyle(theme.textSecondary)
                .padding(.top, 2)
            ForEach(Array(rows.enumerated()), id: \.offset) { _, row in line(row) }
            if rows.isEmpty {
                Text("(empty)").font(.system(size: 11.5)).italic().foregroundStyle(theme.textSecondary)
            }
        }
        .frame(minWidth: 190, alignment: .leading)
    }

    private func line(_ row: CommandSimulator.Change.Row) -> some View {
        HStack(spacing: 0) {
            Text(row.branch).foregroundStyle(theme.textSecondary)
            Text(row.name.isEmpty ? " " : row.name)
                .foregroundStyle(row.mark == .same ? theme.textPrimary : color(row.mark))
                .strikethrough(row.mark == .removed)
                .padding(.horizontal, row.mark == .same ? 0 : 3)
                .background(row.mark == .same ? Color.clear : color(row.mark).opacity(0.14))
            if row.mark != .same {
                Text("  \(symbol(row.mark)) \(row.note ?? "")")
                    .font(.system(size: 10.5))
                    .foregroundStyle(color(row.mark))
            }
        }
        .font(.system(size: 11.5, design: .monospaced))
        .fixedSize()
        // Colour and a line through are all that show it, so it is said as well.
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(row.name + (row.mark == .same ? "" : ", " + (row.note ?? spoken(row.mark))))
    }

    private func color(_ mark: CommandSimulator.Change.Row.Mark) -> Color {
        switch mark {
        case .same: return theme.textPrimary
        case .removed: return Color(nsColor: .systemRed)
        case .added: return Color(nsColor: .systemGreen)
        case .changed: return Color(nsColor: .systemOrange)
        }
    }

    private func symbol(_ mark: CommandSimulator.Change.Row.Mark) -> String {
        switch mark {
        case .same: return ""
        case .removed: return "✕"
        case .added: return "+"
        case .changed: return "•"
        }
    }

    private func spoken(_ mark: CommandSimulator.Change.Row.Mark) -> String {
        switch mark {
        case .same: return ""
        case .removed: return "removed"
        case .added: return "added"
        case .changed: return "changed"
        }
    }
}
