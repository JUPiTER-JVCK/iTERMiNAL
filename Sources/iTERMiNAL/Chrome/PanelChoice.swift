import SwiftUI

/// One option of an exclusive choice.
struct PanelChoiceOption<Value: Hashable>: Identifiable {
    let value: Value
    let label: String
    /// An approved shorter form, used only when the full labels do not fit.
    var short: String?
    var enabled = true

    var id: Value { value }
}

/// A choice between peers where exactly one is on (item 08).
///
/// The chosen option has a filled face, a small leading mark and a heavier
/// label; a ring means keyboard focus and nothing else. When the strip does not
/// fit, it tightens its padding, then uses the short labels, then smaller type,
/// and finally becomes a named menu. It never wraps.
struct PanelChoice<Value: Hashable>: View {
    let title: String
    let options: [PanelChoiceOption<Value>]
    /// Written only when a different value is chosen.
    @Binding var selection: Value
    /// Whether a menu fallback shows the group's name beside its value.
    var menuShowsTitle = false

    @FocusState private var focused: Bool
    /// Which form is on screen, so the keyboard can follow from one to the other.
    @State private var asMenu = false
    @State private var held = false

    var body: some View {
        ViewThatFits(in: .horizontal) {
            strip(size: 12, padding: 10, short: false)
            strip(size: 12, padding: 8, short: true)
            strip(size: 11, padding: 8, short: true)
            menu.onAppear { swapped(toMenu: true) }
        }
        // Held a moment longer than the focus itself, which goes with the form
        // that a resize takes away before the other one can ask for it.
        .onChange(of: focused) { _, now in
            if now { held = true } else { DispatchQueue.main.async { if !focused { held = false } } }
        }
    }

    private func swapped(toMenu: Bool) {
        guard asMenu != toMenu else { return }
        asMenu = toMenu
        if held { DispatchQueue.main.async { focused = true } }
    }

    private func choose(_ value: Value) {
        if value != selection { selection = value }
    }

    private func strip(size: CGFloat, padding: CGFloat, short: Bool) -> some View {
        ChoiceStrip(title: title, options: options, selection: selection, size: size,
                    padding: padding, short: short, isFocused: focused, choose: choose)
            .focused($focused)
            .fixedSize()
            .onAppear { swapped(toMenu: false) }
    }

    private var menu: some View {
        let current = options.first { $0.value == selection }?.label ?? "Choose…"
        // The name goes above its value when the two do not fit side by side.
        return ViewThatFits(in: .horizontal) {
            HStack(spacing: PanelMetrics.compact) { menuParts(current: current) }
            VStack(alignment: .leading, spacing: PanelMetrics.iconGap) { menuParts(current: current) }
        }
    }

    @ViewBuilder
    private func menuParts(current: String) -> some View {
        if menuShowsTitle {
            Text(title).font(.system(size: 12, weight: .medium)).fixedSize()
        }
        Menu {
            Picker(title, selection: Binding(get: { selection }, set: choose)) {
                ForEach(options) { option in
                    Text(option.label).tag(option.value).disabled(!option.enabled)
                }
            }
            .pickerStyle(.inline)
            .labelsHidden()
        } label: {
            HStack(spacing: PanelMetrics.iconGap) {
                Text(current).lineLimit(1)
                Image(systemName: "chevron.down").font(.system(size: 9, weight: .semibold))
                    .accessibilityHidden(true)
            }
        }
        // Its own style: a page's button style would otherwise strip the chevron.
        .menuStyle(.button)
        .buttonStyle(PanelActionStyle(height: PanelMetrics.iconTarget, horizontalPadding: 8))
        .menuIndicator(.hidden)
        .fixedSize()
        .focused($focused)
        .accessibilityLabel(title)
        .accessibilityValue(current)
    }
}

/// The strip itself: one keyboard stop, moved through with the arrows.
private struct ChoiceStrip<Value: Hashable>: View {
    let title: String
    let options: [PanelChoiceOption<Value>]
    let selection: Value
    let size: CGFloat
    let padding: CGFloat
    let short: Bool
    /// Told, not read: the strip makes itself focusable further down than its own environment.
    let isFocused: Bool
    let choose: (Value) -> Void

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.appThemeID) private var appThemeID
    @Environment(\.layoutDirection) private var layoutDirection
    // Not from the environment: sheets and the settings window reach this too.
    @ObservedObject private var settings = AppSettings.shared

    var body: some View {
        let palette = AppThemes.theme(id: appThemeID).palette(dark: colorScheme == .dark)
        let track = RoundedRectangle(cornerRadius: PanelMetrics.choiceTrackRadius, style: .continuous)
        HStack(spacing: PanelMetrics.choiceGap) {
            ForEach(options) { option in
                Button { choose(option.value) } label: {
                    Label(option: option, size: size, short: short, selected: option.value == selection)
                }
                .buttonStyle(Face(selected: option.value == selection, palette: palette, padding: padding))
                .focusable(false)
                .disabled(!option.enabled)
                .accessibilityLabel(option.label)
                .accessibilityAddTraits(option.value == selection ? .isSelected : [])
            }
        }
        .padding(PanelMetrics.choiceInset)
        .frame(height: PanelMetrics.choiceTrackHeight)
        .background(track.fill(Color(p3: PanelInk(palette: palette).track)))
        .overlay {
            if isFocused {
                RoundedRectangle(cornerRadius: PanelMetrics.choiceTrackRadius + 3, style: .continuous)
                    .strokeBorder(Color(p3: PanelInk.focusRing(accent: settings.resolvedAccentHex,
                                                               palette: palette)),
                                  lineWidth: PanelMetrics.focusWidth)
                    .padding(-(PanelMetrics.focusWidth + PanelMetrics.focusGap))
                    .allowsHitTesting(false)
            }
        }
        // Keyboard only, as a system segmented control: a click chooses without
        // taking focus from the editor or terminal that has it.
        .focusable(true, interactions: .activate)
        .focusEffectDisabled()
        .onKeyPress(.leftArrow) { step(layoutDirection == .rightToLeft ? 1 : -1) }
        .onKeyPress(.rightArrow) { step(layoutDirection == .rightToLeft ? -1 : 1) }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(title)
        .accessibilityValue(options.first { $0.value == selection }?.label ?? "")
    }

    private func step(_ by: Int) -> KeyPress.Result {
        let enabled = options.filter(\.enabled)
        guard let at = enabled.firstIndex(where: { $0.value == selection }) else {
            // Nothing chosen yet: the arrows still have to be able to choose.
            guard let first = by > 0 ? enabled.first : enabled.last else { return .ignored }
            DispatchQueue.main.async { choose(first.value) }
            return .handled
        }
        let next = at + by
        if enabled.indices.contains(next) {
            // A binding can publish a model change. Let the key event finish first.
            DispatchQueue.main.async { choose(enabled[next].value) }
        }
        return .handled
    }

    /// Sized for the heavier weight whether or not it is chosen, so no option
    /// moves when the choice does.
    private struct Label: View {
        let option: PanelChoiceOption<Value>
        let size: CGFloat
        let short: Bool
        let selected: Bool

        var body: some View {
            let text = short ? option.short ?? option.label : option.label
            ZStack {
                Text(text).fontWeight(.semibold).hidden().accessibilityHidden(true)
                Text(text).fontWeight(selected ? .semibold : .medium)
            }
            .font(.system(size: size))
            .lineLimit(1)
        }
    }

    private struct Face: ButtonStyle {
        let selected: Bool
        let palette: AppThemePalette
        let padding: CGFloat

        func makeBody(configuration: Configuration) -> some View {
            FaceView(style: self, configuration: configuration)
        }

        private struct FaceView: View {
            let style: Face
            let configuration: ButtonStyleConfiguration

            @State private var hovering = false
            @Environment(\.colorSchemeContrast) private var contrast
            @Environment(\.isEnabled) private var isEnabled

            var body: some View {
                let ink = PanelInk(palette: style.palette)
                let phase = ControlPhase.resolve(enabled: isEnabled, pressed: configuration.isPressed,
                                                 hovered: hovering)
                let fill: UInt32? = style.selected
                    ? (phase == .pressed ? ink.selectedPressedFace : ink.selectedFace)
                    : phase == .hovered ? ink.hoverFace : phase == .pressed ? ink.pressedFace : nil
                let primary = style.selected || phase == .hovered || phase == .pressed
                let shape = RoundedRectangle(cornerRadius: PanelMetrics.choiceFaceRadius, style: .continuous)
                configuration.label
                    .foregroundStyle(Color(p3: primary ? style.palette.textPrimary : style.palette.textSecondary))
                    .padding(.horizontal, style.padding)
                    .frame(height: PanelMetrics.choiceFaceHeight)
                    .background(shape.fill(fill.map { Color(p3: $0) } ?? .clear)
                        .animation(Motion.hover, value: hovering))
                    .overlay(alignment: .leading) {
                        if style.selected {
                            Capsule()
                                .fill(Color(p3: style.palette.textPrimary))
                                .frame(width: PanelMetrics.choiceMarker.width, height: PanelMetrics.choiceMarker.height)
                                .padding(.leading, PanelMetrics.choiceMarkerInset)
                        }
                    }
                    .opacity(phase == .disabled ? (contrast == .increased ? 1 : PanelInk.disabledOpacity) : 1)
                    .contentShape(Rectangle())
                    .onHover { hovering = $0 }
            }
        }
    }
}
