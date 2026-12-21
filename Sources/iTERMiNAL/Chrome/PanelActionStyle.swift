import SwiftUI

/// What a control is doing right now, resolved once so every style agrees on
/// which of hover, press and disabled wins (item 18).
enum ControlPhase {
    case idle, hovered, pressed, disabled

    static func resolve(enabled: Bool, pressed: Bool, hovered: Bool) -> ControlPhase {
        if !enabled { return .disabled }
        if pressed { return .pressed }
        return hovered ? .hovered : .idle
    }
}

/// The neutral utility button: a face and a rim in the theme's own colours.
///
/// Hover animates; press shows at once, from the button's real pressed state,
/// and dragging out of the button clears it.
struct PanelActionStyle: ButtonStyle {
    var height = PanelMetrics.textButtonHeight
    var horizontalPadding: CGFloat = 10
    var fontSize: CGFloat = 12
    var radius: CGFloat = 7
    /// Working, not unavailable: it takes no presses but keeps its full ink.
    var busy = false
    /// The one thing to do next, filled with the accent.
    var prominent = false

    func makeBody(configuration: Configuration) -> some View {
        Face(style: self, configuration: configuration)
    }

    private struct Face: View {
        let style: PanelActionStyle
        let configuration: ButtonStyleConfiguration

        @State private var hovering = false
        @Environment(\.isEnabled) private var isEnabled
        @Environment(\.isFocused) private var isFocused
        @Environment(\.colorSchemeContrast) private var contrast
        @ObservedObject private var keyboard = KeyboardNavigation.shared
        @Environment(\.colorScheme) private var colorScheme
        @Environment(\.appThemeID) private var appThemeID
        @ObservedObject private var settings = AppSettings.shared

        var body: some View {
            let palette = AppThemes.theme(id: appThemeID).palette(dark: colorScheme == .dark)
            let ink = PanelInk(palette: palette)
            let phase = ControlPhase.resolve(enabled: isEnabled, pressed: configuration.isPressed, hovered: hovering)
            let shape = RoundedRectangle(cornerRadius: style.radius, style: .continuous)
            let accent = PanelInk.accentFaces(accent: settings.resolvedAccentHex)
            let disabled = phase == .disabled && !style.busy
            let prominent = style.prominent && !disabled
            let fill = prominent
                ? (phase == .pressed ? accent.pressed : phase == .hovered ? accent.hovered : accent.rest)
                : (phase == .pressed ? ink.pressedFace : phase == .hovered ? ink.hoverFace : palette.surface)
            let rim = phase == .hovered || phase == .pressed ? palette.textSecondary : ink.actionStroke
            let label = disabled ? palette.textSecondary : palette.textPrimary
            configuration.label
                .font(.system(size: style.fontSize, weight: .medium))
                .foregroundStyle(prominent ? Color(hex: accent.ink) : Color(p3: label))
                .lineLimit(1)
                .padding(.horizontal, style.horizontalPadding)
                .frame(minHeight: style.height)
                .background(shape.fill(prominent ? Color(hex: fill) : Color(p3: fill)).animation(Motion.hover, value: hovering))
                .overlay {
                    if isFocused && keyboard.active && isEnabled {
                        // On a prominent button the accent is also the fill.
                        // Use the same contrasting ink as its title.
                        shape.strokeBorder(
                            prominent ? Color(hex: accent.ink)
                                : Color(p3: PanelInk.focusRing(accent: settings.resolvedAccentHex, palette: palette)),
                            lineWidth: PanelMetrics.focusWidth)
                            .allowsHitTesting(false)
                    } else {
                        shape.strokeBorder(Color(p3: rim).opacity(disabled && contrast != .increased ? 0.45 : 1))
                            .allowsHitTesting(false)
                    }
                }
                .contentShape(Rectangle())
                .onHover { hovering = $0 }
        }
    }
}

/// Press feedback for a control that draws its own face.
struct PanelPressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.opacity(configuration.isPressed ? 0.8 : 1)
    }
}

/// Whether the person is moving by keyboard. A focus ring is drawn only then, so
/// the control a window happens to focus as it opens is not ringed (item 18).
final class KeyboardNavigation: ObservableObject {
    static let shared = KeyboardNavigation()
    @Published private(set) var active = false

    private init() {
        NSEvent.addLocalMonitorForEvents(matching: [.keyDown, .leftMouseDown, .rightMouseDown]) { [weak self] event in
            guard let self else { return event }
            // 48 is Tab.
            let next = event.type == .keyDown ? (self.active || event.keyCode == 48) : false
            if next != self.active { self.active = next }
            return event
        }
    }
}

extension View {
    /// For the content of a popover menu. macOS focuses the first control as a
    /// popover opens and rings it, though nobody chose it; this holds the ring
    /// back until Tab is pressed. Focus itself is left where it is.
    func focusRingOnlyByKeyboard() -> some View {
        modifier(KeyboardOnlyFocusRing())
    }
}

private struct KeyboardOnlyFocusRing: ViewModifier {
    @ObservedObject private var keyboard = KeyboardNavigation.shared

    func body(content: Content) -> some View {
        content.focusEffectDisabled(!keyboard.active)
    }
}

/// A square icon action: nothing at rest, a face under the pointer, a deeper one
/// while held, and a ring for keyboard focus.
struct PanelIconStyle: ButtonStyle {
    var size = PanelMetrics.iconTarget
    var radius: CGFloat = 6
    var isActive = false
    /// A button that closes something: its icon turns red under the pointer.
    var closes = false

    /// The style of a button in a panel's header.
    static func header(isActive: Bool = false, closes: Bool = false) -> PanelIconStyle {
        PanelIconStyle(size: PanelMetrics.headerTarget, isActive: isActive, closes: closes)
    }

    func makeBody(configuration: Configuration) -> some View {
        Face(style: self, configuration: configuration)
    }

    private struct Face: View {
        let style: PanelIconStyle
        let configuration: ButtonStyleConfiguration

        @State private var hovering = false
        @Environment(\.colorSchemeContrast) private var contrast
        @Environment(\.isEnabled) private var isEnabled
        @Environment(\.isFocused) private var isFocused
        @Environment(\.colorScheme) private var colorScheme
        @Environment(\.appThemeID) private var appThemeID
        @ObservedObject private var keyboard = KeyboardNavigation.shared
        @ObservedObject private var settings = AppSettings.shared

        var body: some View {
            let palette = AppThemes.theme(id: appThemeID).palette(dark: colorScheme == .dark)
            let ink = PanelInk(palette: palette)
            let phase = ControlPhase.resolve(enabled: isEnabled, pressed: configuration.isPressed, hovered: hovering)
            let shape = RoundedRectangle(cornerRadius: style.radius, style: .continuous)
            let fill = phase == .pressed ? Color(p3: ink.pressedFace)
                : phase == .hovered ? Color(p3: ink.hoverFace) : Color.clear
            let primary = style.isActive || phase == .hovered || phase == .pressed
            let warns = style.closes && (phase == .hovered || phase == .pressed)
            configuration.label
                .foregroundStyle(warns ? Color.ink(.danger) : Color(p3: primary ? palette.textPrimary : palette.textSecondary))
                .frame(width: style.size, height: style.size)
                .background(shape.fill(fill).animation(Motion.hover, value: hovering))
                .overlay {
                    if isFocused && keyboard.active && isEnabled {
                        shape.strokeBorder(
                            Color(p3: PanelInk.focusRing(accent: settings.resolvedAccentHex, palette: palette)),
                            lineWidth: PanelMetrics.focusWidth)
                    }
                }
                .opacity(phase == .disabled ? (contrast == .increased ? 1 : PanelInk.disabledOpacity) : 1)
                .contentShape(Rectangle())
                .onHover { hovering = $0 }
        }
    }
}
