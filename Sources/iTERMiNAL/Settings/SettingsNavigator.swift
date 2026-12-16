import Foundation

/// Opens the Settings window on a particular page.
///
/// The Settings scene builds its view itself and takes no arguments, so a
/// request has to wait where the view will find it: when the window is not open
/// yet, the view reads it as it appears; when it is, the notification moves it.
/// Whoever asks still opens the window — this only says which page.
enum SettingsNavigator {
    static let didRequest = Notification.Name("iTERMiNAL.SettingsSectionRequested")

    private(set) static var pending: SettingsSection?
    /// A place on the page to bring into view, when the page has one by that name.
    private(set) static var pendingAnchor: SettingsAnchor?

    /// Every request replaces the last one, its anchor included, so an anchor never
    /// outlives the request it came with.
    static func request(_ section: SettingsSection, anchor: SettingsAnchor? = nil) {
        pending = section
        pendingAnchor = anchor
        NotificationCenter.default.post(name: didRequest, object: nil)
    }

    /// The place asked for, once — taken by the page that has it.
    static func takeAnchor() -> SettingsAnchor? {
        defer { pendingAnchor = nil }
        return pendingAnchor
    }

    /// The page asked for, once. Taking it clears it, so a window opened later
    /// by hand does not jump somewhere.
    static func take() -> SettingsSection? {
        defer { pending = nil }
        return pending
    }
}

/// Places inside a Settings page that something elsewhere can point at.
enum SettingsAnchor: Hashable {
    /// Connections › Network Alerts, below the hosts and tunnels lists (A36).
    case networkAlerts
}
