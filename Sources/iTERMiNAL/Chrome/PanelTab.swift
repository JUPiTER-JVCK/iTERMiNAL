import SwiftUI

/// A tab in any strip: a button that selects it and, beside it, one that closes
/// it. Two buttons side by side, never one inside the other or under a tap
/// gesture, so each is reached, pressed and named on its own (item 16).
struct PanelTab: View {
    let title: String
    var icon: String? = nil
    let isSelected: Bool
    /// 22 pt in the densest strips.
    var closeSize: CGFloat = PanelMetrics.iconTarget
    /// What the close button's tip says, where "Close <title>" is not enough.
    var closeHelp: String? = nil
    /// The widest the title may be before it is cut in the middle.
    var titleLimit: CGFloat? = nil
    var help: String = ""
    let select: () -> Void
    /// Nil for a tab that is not closed from here.
    var close: (() -> Void)? = nil

    @State private var hovering = false
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.appThemeID) private var appThemeID

    var body: some View {
        let theme = Theme.current(for: colorScheme, themeID: appThemeID)
        HStack(spacing: 0) {
            Button(action: select) {
                HStack(spacing: 6) {
                    if let icon {
                        Image(systemName: icon)
                            .font(.system(size: 11))
                            .foregroundStyle(theme.textSecondary)
                    }
                    CappedWidth(width: titleLimit ?? .greatestFiniteMagnitude) {
                        Text(title)
                            .font(.system(size: 12))
                            .foregroundStyle(isSelected ? theme.textPrimary : theme.textSecondary)
                            .lineLimit(1)
                            .truncationMode(.middle)
                    }
                }
                .padding(.leading, 9)
                .padding(.trailing, close == nil ? 9 : 2)
                .frame(height: PanelMetrics.textButtonHeight)
                .contentShape(Rectangle())
            }
            .buttonStyle(PanelPressStyle())
            .help(help)
            .accessibilityLabel(title)
            .accessibilityAddTraits(isSelected ? .isSelected : [])
            if let close {
                Button(action: close) {
                    Image(systemName: "xmark")
                        .font(.system(size: 9, weight: .semibold))
                }
                .buttonStyle(PanelIconStyle(size: closeSize, radius: 5))
                .focusEffectDisabled()
                .padding(.trailing, 1)
                .help(closeHelp ?? "Close \(title)")
                .accessibilityLabel("Close \(title)")
            }
        }
        .background(
            RoundedRectangle(cornerRadius: 7, style: .continuous)
                .fill(isSelected ? theme.surface : theme.surface.opacity(hovering ? 0.5 : 0))
        )
        .animation(Motion.hover, value: hovering)
        .onHover { hovering = $0 }
    }
}

/// Offers its content no more than `width`, even inside a horizontal scroll
/// view, which offers no width at all and would let a long name run on.
struct CappedWidth: Layout {
    let width: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let offered = ProposedViewSize(width: min(proposal.width ?? width, width), height: proposal.height)
        return subviews.first?.sizeThatFits(offered) ?? .zero
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        subviews.first?.place(at: bounds.origin, proposal: ProposedViewSize(bounds.size))
    }
}

/// A strip of tabs that keeps the selected one in view. The tabs must be
/// identified by the same value, which a `ForEach` over them does.
struct SelectedTabScroll<ID: Hashable, Tabs: View>: View {
    let selected: ID?
    @ViewBuilder let tabs: Tabs

    var body: some View {
        ScrollViewReader { reader in
            ScrollView(.horizontal, showsIndicators: false) { tabs }
                // Recheck the selected tab after the scroll view has its real
                // width, including when the panel narrows around a long title.
                .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { _ in
                    reveal(in: reader)
                }
                .onChange(of: selected) { _, _ in reveal(in: reader) }
        }
    }

    private func reveal(in reader: ScrollViewProxy) {
        guard let selected else { return }
        // A tab just made is laid out on the next pass, not this one.
        DispatchQueue.main.async { reader.scrollTo(selected, anchor: .center) }
    }
}
