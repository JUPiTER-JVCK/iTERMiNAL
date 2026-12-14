import SwiftUI

extension Color {
    private static let inks = NSCache<NSString, NSColor>()

    /// A hue that reads as small text on every surface of the chosen theme, in
    /// whichever of light and dark the window is in (items 11 and 22).
    static func ink(_ tone: PanelInk.Tone) -> Color {
        let theme = AppThemes.theme(id: AppSettings.shared.appThemeID)
        // Lists ask for these once a row, so each is worked out once.
        let key = "\(theme.id).\(tone)" as NSString
        if let known = inks.object(forKey: key) { return Color(nsColor: known) }
        let light = NSColor(p3: PanelInk.tone(tone, palette: theme.palette(dark: false), dark: false))
        let dark = NSColor(p3: PanelInk.tone(tone, palette: theme.palette(dark: true), dark: true))
        let color = NSColor(name: nil) { appearance in
            appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? dark : light
        }
        inks.setObject(color, forKey: key)
        return Color(nsColor: color)
    }
}
