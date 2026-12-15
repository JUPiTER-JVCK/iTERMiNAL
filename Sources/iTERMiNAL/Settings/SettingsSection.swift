import SwiftUI

enum SettingsSection: String, CaseIterable, Identifiable {
    case general, appearance, terminal, composer
    case browser, commandCenter, files, http
    case connections, security, ai, backup, shortcuts, advanced

    var id: String { rawValue }

    var title: String {
        switch self {
        case .general: return "General"
        case .appearance: return "Appearance"
        case .composer: return "Composer"
        case .terminal: return "Terminal"
        // A panel's page goes by the panel's own name and icon, so the two
        // cannot drift apart.
        case .browser: return RailItem.browser.title
        case .commandCenter: return RailItem.commandCenter.title
        case .files: return RailItem.files.title
        case .http: return RailItem.http.title
        case .connections: return "Connections"
        case .security: return "Security"
        case .ai: return "AI"
        case .backup: return "Backup"
        case .shortcuts: return "Shortcuts"
        case .advanced: return "Advanced"
        }
    }

    /// One line under the page title saying what this section is for. The
    /// rail's search matches it as well as the title, so it names what the
    /// page holds.
    var subtitle: String {
        switch self {
        case .general: return "How iTERMiNAL starts up, which shell it runs, profiles, and your editor."
        case .appearance: return "Theme, accent, Spaces density, and the chrome around your terminals."
        case .composer: return "The floating command box: size, fill, and which shell it runs."
        case .terminal: return "Colors, font, cursor, scrollback, and rendering."
        case .browser: return "The browser panel's homepage."
        case .commandCenter: return "Search mode, the draft, Ask AI, and the rail button for Command Studio."
        case .files: return "What the file browser shows, and the folder it opens on."
        case .http: return "Requests, Site Explorer, Network and its IP lookup, and downloads for Web Studio."
        case .connections: return "Saved SSH hosts, SSH keys, tunnels, network alerts, and the machines on your network."
        case .security: return "The local scripting API, Secure Keyboard Entry, and what this app does with your data."
        case .ai: return "The OpenAI-compatible assistant behind @ai, Explain / Fix it, and Ask."
        case .backup: return "Where your setup is stored, and snapshots that move it."
        case .shortcuts: return "Every keyboard shortcut in the app."
        case .advanced: return "Resetting preferences, version info, and the tools bundled with the app."
        }
    }

    /// Names the rail's search also answers to without showing them: what a
    /// section used to be called, so an old habit still finds the page.
    var searchKeywords: [String] {
        switch self {
        case .http: return CommandPaletteView.webStudioAliases
        default: return []
        }
    }

    /// Whether the rail's search finds this section for what was typed.
    func matches(_ query: String) -> Bool {
        title.localizedCaseInsensitiveContains(query)
            || subtitle.localizedCaseInsensitiveContains(query)
            || searchKeywords.contains { $0.localizedCaseInsensitiveContains(query) }
    }

    var icon: String {
        switch self {
        case .general: return "gearshape"
        case .appearance: return "paintbrush"
        case .composer: return "text.cursor"
        case .terminal: return "terminal"
        case .browser: return RailItem.browser.icon
        case .commandCenter: return RailItem.commandCenter.icon
        case .files: return RailItem.files.icon
        case .http: return RailItem.http.icon
        case .connections: return "network"
        case .security: return "lock.shield"
        case .ai: return "sparkles"
        case .backup: return "externaldrive"
        case .shortcuts: return "keyboard"
        case .advanced: return "wrench.and.screwdriver"
        }
    }

    /// Nav-rail grouping, mirroring how the reference app clusters its own
    /// settings rather than presenting one flat list.
    enum Group: String, CaseIterable, Identifiable {
        case workspace = "Workspace"
        /// One page per panel that has settings of its own. A panel with
        /// none (Notes, Bytes, Tasks and the rest) has no page, rather than
        /// an empty one.
        case panels = "Panels"
        case system = "System"

        var id: String { rawValue }

        var sections: [SettingsSection] {
            switch self {
            case .workspace: return [.general, .appearance, .terminal, .composer]
            case .panels: return [.browser, .commandCenter, .files, .http]
            case .system: return [.connections, .security, .ai, .backup, .shortcuts, .advanced]
            }
        }
    }
}
