import AppKit

/// Keeps the app's icon matched to the Mac's light or dark appearance.
///
/// From macOS 26 the system does it, so there is nothing to do here. The app's
/// icon is an Icon Composer file (`Resources/AppIcon.icon`, built by Xcode 26)
/// with a light and a dark picture, and the Dock, Finder, Launchpad and the app
/// switcher each show the one that matches the Mac. Giving the Dock a picture
/// of our own would only stop that, so on macOS 26 and later this class leaves
/// the icon alone.
///
/// Before macOS 26 an app has just one icon in its bundle, and it is the light
/// one. So while the app runs the Dock is given the light or the dark picture
/// (the `DockIconLight` and `DockIconDark` image sets) to match the app's own
/// appearance. Finder, Launchpad and the app switcher read the bundle and show
/// the light icon either way.
///
/// The app's appearance follows `NSApp.effectiveAppearance`, which already
/// folds in the Light / Dark / System choice in Settings (see
/// `AppSettings.applyAppearance`): on System it is the Mac's appearance, and on
/// Light or Dark it is that.
final class DockIcon {
    static let shared = DockIcon()

    private var observation: NSKeyValueObservation?

    private init() {}

    /// Applies the icon for the current appearance, then again on each change.
    func start() {
        if #available(macOS 26, *) { return }
        guard observation == nil else { return }
        observation = NSApp.observe(\.effectiveAppearance, options: [.initial, .new]) { _, _ in
            DockIcon.shared.refresh()
        }
    }

    /// Puts the Dock icon right for the appearance now.
    func refresh() {
        if #available(macOS 26, *) { return }
        guard let app = NSApp else { return }
        let dark = app.effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
        // A missing image set gives nil, which leaves the icon from the bundle
        // in place, so a damaged catalog degrades to the light icon.
        app.applicationIconImage = NSImage(named: dark ? "DockIconDark" : "DockIconLight")
    }
}
