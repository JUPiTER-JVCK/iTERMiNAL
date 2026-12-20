import Foundation

/// The colours a control takes in each of its states, worked out from a theme's
/// palette.
///
/// Numbers only, like `ColorMath` and `AppThemes`, so every theme can be held to
/// its contrast floor by the input-logic check.
struct PanelInk: Equatable {
    /// The track an exclusive choice sits on.
    let track: UInt32
    /// The face of the chosen option. Its step from the track is deliberately
    /// gentle, so the chosen option also carries a mark and a heavier weight.
    let selectedFace: UInt32
    /// The chosen face while held: back toward the track, so its text stays
    /// readable as it gives.
    let selectedPressedFace: UInt32
    /// A pointed-at option or utility button.
    let hoverFace: UInt32
    /// A held utility button: deeper toward the primary ink.
    let pressedFace: UInt32
    /// The rim of a utility button, strong enough to be seen as a boundary.
    let actionStroke: UInt32

    /// What a boundary or a focus ring has to reach against the ground.
    static let markContrast = 3.0

    /// Keep disabled icons legible on every theme, especially light surfaces.
    static let disabledOpacity = 0.80

    init(palette: AppThemePalette) {
        track = palette.surface
        selectedFace = ColorMath.mix(palette.surface, palette.textPrimary, 0.20)
        selectedPressedFace = ColorMath.mix(palette.surface, palette.textPrimary, 0.16)
        hoverFace = palette.surfaceHover
        pressedFace = ColorMath.mix(palette.surfaceHover, palette.textPrimary, 0.10)
        actionStroke = Self.strengthened(
            from: ColorMath.mix(palette.surfaceHover, palette.textSecondary, 0.40),
            toward: palette.textSecondary,
            against: [palette.background, palette.floatingSurface, palette.surface, palette.sidebar])
    }

    /// `start` moved toward `end` until it reaches the mark floor on every ground.
    static func strengthened(from start: UInt32, toward end: UInt32, against grounds: [UInt32]) -> UInt32 {
        for step in 0...20 {
            let candidate = ColorMath.mix(start, end, Double(step) / 20)
            if grounds.allSatisfy({ ColorMath.contrast(candidate, $0) >= markContrast }) { return candidate }
        }
        return end
    }

    /// The hues that tell the parts of a command, its risk and a failure apart.
    enum Tone: CaseIterable {
        case command, flag, assign, redirect, quoted, good, caution, danger
    }

    /// The system's hue, shaded toward black on a light theme or white on a
    /// dark one until it reads on every surface text is drawn on, its own
    /// faint wash behind a risk banner included.
    static func tone(_ tone: Tone, palette: AppThemePalette, dark: Bool) -> UInt32 {
        let base: UInt32
        switch tone {
        case .command, .good: base = dark ? 0x32D74B : 0x28CD41
        case .flag: base = dark ? 0x6AC4DC : 0x59ADC4
        case .assign: base = dark ? 0xBF5AF2 : 0xAF52DE
        case .redirect: base = dark ? 0x0A84FF : 0x007AFF
        case .quoted: base = dark ? 0xAC8E68 : 0xA2845E
        case .caution: base = dark ? 0xFF9F0A : 0xFF9500
        case .danger: base = dark ? 0xFF453A : 0xFF3B30
        }
        let target: UInt32 = dark ? 0xFFFFFF : 0x000000
        for step in 0...20 {
            let candidate = ColorMath.mix(base, target, Double(step) / 20)
            let grounds = palette.grounds + [ColorMath.mix(palette.background, candidate, 0.12),
                                             ColorMath.mix(palette.sidebar, candidate, 0.12)]
            if grounds.allSatisfy({ ColorMath.contrast(candidate, $0) >= 4.5 }) { return candidate }
        }
        return target
    }

    /// An accent-filled action's faces and the ink that reads on all three.
    /// Hover and press move away from the ink, so contrast only grows.
    static func accentFaces(accent: UInt32) -> (rest: UInt32, hovered: UInt32, pressed: UInt32, ink: UInt32) {
        let ink = ink(on: accent)
        let away: UInt32 = ink == 0xFFFFFF ? 0x000000 : 0xFFFFFF
        return (accent, ColorMath.mix(accent, away, 0.10), ColorMath.mix(accent, away, 0.22), ink)
    }

    /// Black or white, whichever reads better on `fill`: for counts and labels
    /// that sit directly on an accent the person chose.
    static func ink(on fill: UInt32) -> UInt32 {
        ColorMath.contrast(0x000000, fill) >= ColorMath.contrast(0xFFFFFF, fill) ? 0x000000 : 0xFFFFFF
    }

    /// The accent where it stands out enough from the ground, and the primary
    /// ink where it does not.
    static func focusRing(accent: UInt32, palette: AppThemePalette) -> UInt32 {
        let grounds = [palette.background, palette.surface]
        return grounds.allSatisfy({ ColorMath.contrast(accent, $0) >= markContrast }) ? accent : palette.textPrimary
    }
}
