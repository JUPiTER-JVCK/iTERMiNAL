import SwiftUI
import AppKit
import ServiceManagement

/// All user preferences, persisted to UserDefaults and published for live UI
/// updates. Every property applies immediately except the ones the settings
/// UI labels "applies to new terminals" (cursor style, scrollback), which are
/// read when a terminal session is created.
///
/// Secrets are never stored here — the local API token and assistant API key
/// live in the keychain (see `KeychainStore`), and SSH authentication is
/// delegated to the system ssh-agent and key files rather than stored by this
/// app.
final class AppSettings: ObservableObject {
    static let shared = AppSettings()

    enum ThemeChoice: String, CaseIterable, Identifiable {
        case system, light, dark
        var id: String { rawValue }
        var label: String {
            switch self {
            case .system: return "System"
            case .light: return "Light"
            case .dark: return "Dark"
            }
        }
    }

    private let defaults = UserDefaults.standard

    @Published var shortcutOverrides: [String: String] {
        didSet {
            guard shortcutOverrides != oldValue else { return }
            defaults.set(shortcutOverrides, forKey: ShortcutCatalog.overridesKey)
            let previous = oldValue
            AppMenuShortcuts.refresh(previous: previous, current: shortcutOverrides)
        }
    }

    // MARK: General
    @Published var launchAtLogin: Bool {
        didSet {
            defaults.set(launchAtLogin, forKey: "launchAtLogin")
            applyLaunchAtLogin()
        }
    }
    @Published var restoreSession: Bool { didSet { defaults.set(restoreSession, forKey: "restoreSession") } }
    /// The menu bar item: what is running and what wants attention, one click
    /// away. Off by default.
    @Published var showMenuBarItem: Bool {
        didSet {
            defaults.set(showMenuBarItem, forKey: "showMenuBarItem")
            if !showMenuBarItem && menuBarKeepsRunning { menuBarKeepsRunning = false }
        }
    }
    /// With the menu bar item on: once the main window is closed, the Dock icon
    /// goes too, while shells and tunnels keep running. Off by default, since a
    /// process with no Dock icon is easy to forget.
    @Published var menuBarKeepsRunning: Bool { didSet { defaults.set(menuBarKeepsRunning, forKey: "menuBarKeepsRunning") } }
    @Published var shellPath: String { didSet { defaults.set(shellPath, forKey: "shellPath") } }
    @Published var loginShell: Bool { didSet { defaults.set(loginShell, forKey: "loginShell") } }
    @Published var defaultDirectory: String { didSet { defaults.set(defaultDirectory, forKey: "defaultDirectory") } }
    /// An `EditorChoice` raw value: what "Edit in Terminal" opens a file in.
    /// Kept as the string so a name this build does not know is read as
    /// automatic and not lost.
    @Published var editorChoiceTag: String { didSet { defaults.set(editorChoiceTag, forKey: "editorChoiceTag") } }
    /// The command for `EditorChoice.custom`; the file is added at its end.
    @Published var editorCustomCommand: String { didSet { defaults.set(editorCustomCommand, forKey: "editorCustomCommand") } }

    // MARK: Appearance
    @Published var theme: ThemeChoice {
        didSet {
            defaults.set(theme.rawValue, forKey: "theme")
            applyAppearance()
        }
    }
    /// The app theme (`AppThemes`): what the chrome looks like in light and in
    /// dark. Which of the two is showing is still `theme`'s to say.
    @Published var appThemeID: String { didSet { defaults.set(appThemeID, forKey: "appThemeID") } }
    @Published var interfaceDensity: InterfaceDensity {
        didSet { defaults.set(interfaceDensity.rawValue, forKey: "interfaceDensity") }
    }
    @Published var accentID: String { didSet { defaults.set(accentID, forKey: "accentID") } }
    @Published var backgroundOpacity: Double { didSet { defaults.set(backgroundOpacity, forKey: "backgroundOpacity") } }
    /// The reference app draws a flat sidebar; macOS vibrancy is offered as
    /// an opt-in for people who prefer the native translucent look.
    @Published var sidebarTranslucent: Bool { didSet { defaults.set(sidebarTranslucent, forKey: "sidebarTranslucent") } }
    /// The app's own CPU and memory from `ProcessMetrics`, in the sidebar
    /// footer or, when that panel is closed or floating, in the bottom strip.
    ///
    /// Off also stops the sampling — someone who does not want the numbers does
    /// not want a timer taking them either.
    @Published var showAppMetrics: Bool { didSet { defaults.set(showAppMetrics, forKey: "showAppMetrics") } }
    /// The strip along the window's bottom right reports the machine's CPU,
    /// memory, GPU and network.
    ///
    /// Off also stops the sampling — someone who does not want the numbers does
    /// not want a timer taking them either.
    @Published var showSystemMetrics: Bool { didSet { defaults.set(showSystemMetrics, forKey: "showSystemMetrics") } }

    // MARK: Workspace frame
    /// What the top bar, the rail and the workspaces panel are tinted with,
    /// and how much. A tint mixed into the theme's chrome color rather than a
    /// color of its own — see `FrameTintSource`.
    @Published var frameTintSource: FrameTintSource { didSet { defaults.set(frameTintSource.rawValue, forKey: "frameTintSource") } }
    @Published var frameTintStrength: Double { didSet { defaults.set(frameTintStrength, forKey: "frameTintStrength") } }
    /// "#RRGGBB", for the Custom tint.
    @Published var frameCustomHex: String { didSet { defaults.set(frameCustomHex, forKey: "frameCustomHex") } }
    /// The content card's corner radius, and how far it stays from the
    /// window's right and bottom edges — the thickness of the frame there.
    @Published var frameCornerRadius: Double { didSet { defaults.set(frameCornerRadius, forKey: "frameCornerRadius") } }
    @Published var frameGap: Double { didSet { defaults.set(frameGap, forKey: "frameGap") } }
    /// The hairline around the content card.
    @Published var frameShowsBorder: Bool { didSet { defaults.set(frameShowsBorder, forKey: "frameShowsBorder") } }
    /// The interface's typeface. The terminal keeps its own font setting.
    @Published var uiFontDesign: FrameFontDesign { didSet { defaults.set(uiFontDesign.rawValue, forKey: "uiFontDesign") } }

    /// The Custom tint as a number, falling back to the default when the
    /// stored text is not a color.
    var frameCustomValue: UInt32 {
        FrameStyle.parseHex(frameCustomHex) ?? FrameStyle.defaultCustomHex
    }

    /// The color the frame is tinted with, or nil when it isn't.
    var frameTintHex: UInt32? {
        FrameStyle.tintHex(
            source: frameTintSource,
            accentHex: resolvedAccentHex,
            customHex: frameCustomValue
        )
    }

    /// The flat color of the top bar, rail and workspaces panel: the theme's
    /// chrome color, untouched when there is no tint.
    func frameColor(for scheme: ColorScheme) -> Color {
        guard frameTintHex != nil else { return Theme.current(for: scheme, themeID: appThemeID).sidebar }
        return Color(p3: FrameStyle.frameHex(
            base: Theme.sidebarHex(for: scheme, themeID: appThemeID),
            source: frameTintSource,
            accentHex: resolvedAccentHex,
            customHex: frameCustomValue,
            strength: frameTintStrength
        ))
    }

    /// Puts the frame back to how it looked before any of this was
    /// adjustable. The translucent switch is part of the frame's look, so it
    /// goes too; the interface font is not — that is a separate choice.
    func resetFrame() {
        sidebarTranslucent = false
        frameTintSource = .none
        frameTintStrength = FrameStyle.defaultStrength
        frameCustomHex = FrameStyle.hexString(FrameStyle.defaultCustomHex)
        frameCornerRadius = FrameStyle.defaultRadius
        frameGap = FrameStyle.defaultGap
        frameShowsBorder = true
    }

    // MARK: Terminal
    @Published var terminalFontName: String { didSet { defaults.set(terminalFontName, forKey: "terminalFontName") } }
    @Published var terminalFontSize: Double { didSet { defaults.set(terminalFontSize, forKey: "terminalFontSize") } }
    @Published var cursorStyleTag: String { didSet { defaults.set(cursorStyleTag, forKey: "cursorStyleTag") } }
    @Published var scrollbackLines: Int { didSet { defaults.set(scrollbackLines, forKey: "scrollbackLines") } }
    @Published var terminalThemeID: String { didSet { defaults.set(terminalThemeID, forKey: "terminalThemeID") } }
    /// `TerminalType` raw values for `TERM` in local shells and in remote
    /// sessions. Strings, so a name from a newer build reads as the default.
    @Published var localTerminalTypeTag: String { didSet { defaults.set(localTerminalTypeTag, forKey: "localTerminalTypeTag") } }
    @Published var remoteTerminalTypeTag: String { didSet { defaults.set(remoteTerminalTypeTag, forKey: "remoteTerminalTypeTag") } }
    /// Themes imported from Ghostty theme files.
    @Published var importedThemes: [ImportedTerminalTheme] {
        didSet {
            if let data = try? JSONEncoder().encode(importedThemes) {
                defaults.set(data, forKey: "importedThemes")
            }
        }
    }
    /// Off by default: the globe in the status bar and the scans behind it
    /// exist only for someone who asked for them.
    /// Whether a new ssh tab keeps its connection open for the file browser and
    /// the port scan to use, so a host that wants a password needs signing in
    /// to once, in a tab, and nothing else. See `SSHControlSocket`.
    /// "#RRGGBB" overrides for the terminal cursor, the text under it and the
    /// selection. Empty keeps what the theme gives.
    @Published var cursorColorHex: String { didSet { defaults.set(cursorColorHex, forKey: "cursorColorHex") } }
    @Published var cursorTextColorHex: String { didSet { defaults.set(cursorTextColorHex, forKey: "cursorTextColorHex") } }
    @Published var selectionColorHex: String { didSet { defaults.set(selectionColorHex, forKey: "selectionColorHex") } }
    /// Whether bold text in the eight dark ANSI colours is drawn in the bright ones.
    @Published var boldAsBright: Bool { didSet { defaults.set(boldAsBright, forKey: "boldAsBright") } }
    /// Whether Option sends Escape plus the key (Meta), as shells and editors
    /// expect, or types the character the keyboard layout gives it.
    @Published var optionAsMeta: Bool { didSet { defaults.set(optionAsMeta, forKey: "optionAsMeta") } }
    /// macOS secure keyboard input while this app is the active one. The
    /// setting is applied the moment it changes, so a menu item, the settings
    /// page and a reset all agree.
    @Published var secureKeyboardEntry: Bool {
        didSet {
            defaults.set(secureKeyboardEntry, forKey: "secureKeyboardEntry")
            SecureKeyboardEntry.shared.refresh(enabled: secureKeyboardEntry)
        }
    }
    /// Starts new zsh tabs on this Mac with hooks that report each command's
    /// start, first line and exit status. Off: nothing about a shell's startup
    /// is touched.
    @Published var shellIntegration: Bool { didSet { defaults.set(shellIntegration, forKey: "shellIntegration") } }
    /// Says so when a command that ran for `longCommandSeconds` ends in a tab
    /// nobody is looking at. Needs shell integration.
    @Published var notifyLongCommands: Bool { didSet { defaults.set(notifyLongCommands, forKey: "notifyLongCommands") } }
    /// How long counts as long, in seconds: 5 to 3600.
    @Published var longCommandSeconds: Int { didSet { defaults.set(longCommandSeconds, forKey: "longCommandSeconds") } }
    /// Multiplier on the terminal's line height. See `VisualRange`.
    @Published var terminalLineSpacing: Double { didSet { defaults.set(terminalLineSpacing, forKey: "terminalLineSpacing") } }
    /// The accent when `accentID` is "custom", as "#RRGGBB".
    @Published var customAccentHex: String { didSet { defaults.set(customAccentHex, forKey: "customAccentHex") } }
    /// Multiplier on every animation's pace. See `Motion`.
    @Published var animationSpeed: Double {
        didSet {
            defaults.set(animationSpeed, forKey: "animationSpeed")
            Motion.speed = animationSpeed
        }
    }
    @Published var shareSignInWithFiles: Bool { didSet { defaults.set(shareSignInWithFiles, forKey: "shareSignInWithFiles") } }
    /// Starts a dropped `ssh` session again by itself, within the limits in
    /// `AutoReconnect`. Off: a dropped session waits for Reconnect.
    @Published var autoReconnect: Bool { didSet { defaults.set(autoReconnect, forKey: "autoReconnect") } }
    /// Gives an ssh terminal tab a keep-alive, a connect timeout and a second
    /// try at connecting where `~/.ssh/config` and the host set none. See
    /// `SSHDefaults`. Off: ssh runs with only what was set.
    @Published var fillInConnectionDefaults: Bool {
        didSet { defaults.set(fillInConnectionDefaults, forKey: "fillInConnectionDefaults") }
    }
    /// Forwards kept in Settings and run in the background. See `SavedTunnel`.
    @Published var savedTunnels: [SavedTunnel] {
        didSet {
            if let data = try? JSONEncoder().encode(savedTunnels) {
                defaults.set(data, forKey: "savedTunnels")
            }
        }
    }
    /// Which service, if any, Web Studio's Network › Host Lookup page asks about a public
    /// address (`GeoProvider`'s raw value). Disabled until one is chosen: the
    /// choice is the person's consent to send addresses to that service.
    @Published var ipLookupProviderTag: String { didSet { defaults.set(ipLookupProviderTag, forKey: "ipLookupProviderTag") } }
    /// The `.mmdb` file the Local MMDB provider reads. A path only; the file
    /// is never copied.
    @Published var ipLookupMMDBPath: String { didSet { defaults.set(ipLookupMMDBPath, forKey: "ipLookupMMDBPath") } }
    /// A second `.mmdb` file read with the first — GeoLite2 ships City and
    /// ASN as separate databases. A path only, like the first.
    @Published var ipLookupASNMMDBPath: String { didSet { defaults.set(ipLookupASNMMDBPath, forKey: "ipLookupASNMMDBPath") } }

    var ipLookupProvider: GeoProvider {
        get { GeoProvider(rawValue: ipLookupProviderTag) ?? .disabled }
        set { ipLookupProviderTag = newValue.rawValue }
    }
    @Published var showStatusBar: Bool { didSet { defaults.set(showStatusBar, forKey: "showStatusBar") } }
    /// The strip above the status bar with the keys of the program in front of
    /// the focused terminal. Off also stops each terminal working out what that
    /// program is.
    @Published var showQuickReference: Bool { didSet { defaults.set(showQuickReference, forKey: "showQuickReference") } }
    /// Whether the quick reference shows the shell's own keys at a prompt.
    /// Off leaves the line empty there — it stays, so the terminal keeps its
    /// size — for people who know them already.
    @Published var showQuickReferenceShellKeys: Bool {
        didSet { defaults.set(showQuickReferenceShellKeys, forKey: "showQuickReferenceShellKeys") }
    }
    @Published var showRemotePorts: Bool { didSet { defaults.set(showRemotePorts, forKey: "showRemotePorts") } }
    /// The globe in the status bar's corner that opens the Connect list, and the
    /// button beside it that shows and hides the composer. Both on unless turned
    /// off under Appearance → Status.
    @Published var showConnectButton: Bool { didSet { defaults.set(showConnectButton, forKey: "showConnectButton") } }
    @Published var showComposerButton: Bool { didSet { defaults.set(showComposerButton, forKey: "showComposerButton") } }
    /// How a focused split pane is marked, and in what colour.
    @Published var splitFocusStyleTag: String { didSet { defaults.set(splitFocusStyleTag, forKey: "splitFocusStyleTag") } }
    @Published var splitFocusColorTag: String { didSet { defaults.set(splitFocusColorTag, forKey: "splitFocusColorTag") } }
    /// Space around the text inside a terminal. Off uses the built-in padding.
    @Published var customTerminalPadding: Bool { didSet { defaults.set(customTerminalPadding, forKey: "customTerminalPadding") } }
    @Published var terminalPaddingHorizontal: Double { didSet { defaults.set(terminalPaddingHorizontal, forKey: "terminalPaddingHorizontal") } }
    @Published var terminalPaddingVertical: Double { didSet { defaults.set(terminalPaddingVertical, forKey: "terminalPaddingVertical") } }
    @Published var useGPURendering: Bool { didSet { defaults.set(useGPURendering, forKey: "useGPURendering") } }
    /// Colour for what ordinary commands print — see `OutputColors`. On by
    /// default: a shell that prints `ls` in one colour is the surprising one.
    @Published var colorizeOutput: Bool { didSet { defaults.set(colorizeOutput, forKey: "colorizeOutput") } }
    @Published var colorizeListings: Bool { didSet { defaults.set(colorizeListings, forKey: "colorizeListings") } }
    @Published var colorizeManPages: Bool { didSet { defaults.set(colorizeManPages, forKey: "colorizeManPages") } }
    @Published var colorizeMoreFileTypes: Bool { didSet { defaults.set(colorizeMoreFileTypes, forKey: "colorizeMoreFileTypes") } }

    // MARK: Panels
    @Published var browserHomepage: String { didSet { defaults.set(browserHomepage, forKey: "browserHomepage") } }
    @Published var showHiddenFiles: Bool { didSet { defaults.set(showHiddenFiles, forKey: "showHiddenFiles") } }
    @Published var followTerminalDirectory: Bool { didSet { defaults.set(followTerminalDirectory, forKey: "followTerminalDirectory") } }
    @Published var composerEnabled: Bool { didSet { defaults.set(composerEnabled, forKey: "composerEnabled") } }
    /// The city whose weather Home shows. Empty — the default — means no weather
    /// and no request: nothing is asked of any service until one is typed.
    @Published var homeWeatherCity: String { didSet { defaults.set(homeWeatherCity, forKey: "homeWeatherCity") } }
    /// `WeatherUnits.rawValue`. Starts as Fahrenheit for a US region, Celsius elsewhere.
    @Published var homeWeatherUnits: String { didSet { defaults.set(homeWeatherUnits, forKey: "homeWeatherUnits") } }
    /// Panel geometry, persisted so a resized layout survives relaunch.
    @Published var rightPanelWidth: Double { didSet { defaults.set(rightPanelWidth, forKey: "rightPanelWidth") } }
    @Published var bottomDockHeight: Double { didSet { defaults.set(bottomDockHeight, forKey: "bottomDockHeight") } }

    /// Where the floating composer sits, relative to its default position,
    /// and whether it is collapsed to a pill.
    @Published var composerOffsetX: Double { didSet { defaults.set(composerOffsetX, forKey: "composerOffsetX") } }
    @Published var composerOffsetY: Double { didSet { defaults.set(composerOffsetY, forKey: "composerOffsetY") } }
    @Published var composerCollapsed: Bool { didSet { defaults.set(composerCollapsed, forKey: "composerCollapsed") } }
    @Published var composerTranscriptHeight: Double { didSet { defaults.set(composerTranscriptHeight, forKey: "composerTranscriptHeight") } }
    /// Shell the composer's own session runs. Empty means "same as everything
    /// else"; a path here changes only the composer, so trying something in
    /// bash doesn't change what every new tab opens as.
    @Published var composerShell: String { didSet { defaults.set(composerShell, forKey: "composerShell") } }
    /// Which terminal a composer command runs in. Defaults to the focused one,
    /// so the composer types where its own context chips say it is typing.
    @Published var composerTarget: ComposerTarget { didSet { defaults.set(composerTarget.rawValue, forKey: "composerTarget") } }
    /// Composer card geometry and fill. Width was hardcoded at 820pt in the
    /// layout; it lives here so it can be changed without a rebuild.
    @Published var composerWidth: Double { didSet { defaults.set(composerWidth, forKey: "composerWidth") } }
    @Published var composerOpacity: Double { didSet { defaults.set(composerOpacity, forKey: "composerOpacity") } }
    /// Off by default: the card is meant to read as sitting above the
    /// terminal, and vibrancy pulls the desktop through it instead.
    @Published var composerVibrancy: Bool { didSet { defaults.set(composerVibrancy, forKey: "composerVibrancy") } }
    /// Whether the composer reads the shell's own history file (`~/.zsh_history`
    /// or `~/.bash_history`) to suggest and search commands. What the composer
    /// itself has run is always used. On by default, as the landing screen
    /// already reads the same file; it is read here, held in memory, and never
    /// saved, exported or sent anywhere.
    /// Saved commands and snippets (see `Skill`). They are text for the
    /// composer's input and nothing more. Kept on this Mac.
    @Published var skills: [Skill] {
        didSet { persistSkills() }
    }
    /// The Automations panel's rules (see `AutomationRule`). Kept on this Mac,
    /// like skills, and not in exported snapshots: a rule can name a saved host
    /// or a skill that another Mac does not have.
    @Published var automationRules: [AutomationRule] {
        didSet { persistAutomationRules() }
    }

    @Published var composerSuggestFromShellHistory: Bool {
        didSet { defaults.set(composerSuggestFromShellHistory, forKey: "composerSuggestFromShellHistory") }
    }
    /// Typing an opening bracket or quote in the composer also types its closer.
    /// Off by default: it changes what a key does.
    @Published var composerAutoClose: Bool {
        didSet { defaults.set(composerAutoClose, forKey: "composerAutoClose") }
    }
    /// A line above the composer's input naming the dangers in what is typed,
    /// and a quote or bracket left open. Advice only; it never stops a command.
    @Published var composerShowNotes: Bool {
        didSet { defaults.set(composerShowNotes, forKey: "composerShowNotes") }
    }

    /// Keep a record of what is done in the composer, to look back at. On by
    /// default — it is what the History view shows — but this is the one place
    /// the composer's input is written to disk, so it can be switched off.
    @Published var composerKeepHistory: Bool {
        didSet { defaults.set(composerKeepHistory, forKey: "composerKeepHistory") }
    }
    /// How long a session is kept after it ends, in days. 0 keeps them until
    /// they are deleted.
    @Published var composerHistoryDays: Int {
        didSet { defaults.set(composerHistoryDays, forKey: "composerHistoryDays") }
    }

    // MARK: Sidebar section state
    @Published var pinnedExpanded: Bool { didSet { defaults.set(pinnedExpanded, forKey: "pinnedExpanded") } }
    @Published var projectsExpanded: Bool { didSet { defaults.set(projectsExpanded, forKey: "projectsExpanded") } }
    @Published var recentsExpanded: Bool { didSet { defaults.set(recentsExpanded, forKey: "recentsExpanded") } }
    @Published var notesExpanded: Bool { didSet { defaults.set(notesExpanded, forKey: "notesExpanded") } }

    // MARK: Left rail
    /// `RailItem` raw values pinned to the rail, in order. Read through
    /// `pinnedRailItems`, which drops anything stale.
    @Published var railPinnedItems: [String] { didSet { defaults.set(railPinnedItems, forKey: "railPinnedItems") } }
    /// Whether the workspaces panel is showing beside the rail at all.
    @Published var railPanelOpen: Bool { didSet { defaults.set(railPanelOpen, forKey: "railPanelOpen") } }
    /// Docked beside the content (true), or floating over it until dismissed
    /// (false).
    @Published var railPanelPinned: Bool { didSet { defaults.set(railPanelPinned, forKey: "railPanelPinned") } }

    var pinnedRailItems: [RailItem] { RailPins.decode(railPinnedItems) }

    func toggleRailPin(_ item: RailItem) {
        railPinnedItems = RailPins.encode(RailPins.toggled(item, in: pinnedRailItems))
    }

    // MARK: Security / automation
    /// The local socket API is powerful (it can type into live shells), so it
    /// is opt-in and off until the user turns it on.
    @Published var localAPIEnabled: Bool {
        didSet {
            defaults.set(localAPIEnabled, forKey: "localAPIEnabled")
            APIAccess.shared.startOrStop()
        }
    }
    @Published var apiWriteTokenMirror: Bool {
        didSet {
            defaults.set(apiWriteTokenMirror, forKey: "apiWriteTokenMirror")
            APIAccess.shared.updateMirror()
        }
    }
    @Published var apiAllowSharedControl: Bool {
        didSet {
            defaults.set(apiAllowSharedControl, forKey: "apiAllowSharedControl")
            APIAccess.shared.sharedScopeChanged()
        }
    }
    @Published var apiEmergencyStopped: Bool {
        didSet {
            defaults.set(apiEmergencyStopped, forKey: "apiEmergencyStopped")
            APIAccess.shared.startOrStop()
            AutomationEngine.shared.applyEmergencyStop()
        }
    }
    @Published var apiAllowBrowserControl: Bool { didSet { defaults.set(apiAllowBrowserControl, forKey: "apiAllowBrowserControl") } }
    @Published var apiAllowTerminalInput: Bool { didSet { defaults.set(apiAllowTerminalInput, forKey: "apiAllowTerminalInput") } }

    // MARK: Assistant
    /// OpenAI-compatible API root (no trailing `/chat/completions` required).
    /// The default endpoint and model for workspaces without an override.
    @Published var assistantBaseURL: String { didSet { defaults.set(assistantBaseURL, forKey: "assistantBaseURL") } }
    @Published var assistantModel: String { didSet { defaults.set(assistantModel, forKey: "assistantModel") } }
    @Published private var assistantWorkspacePolicies: [String: Data] {
        didSet { defaults.set(assistantWorkspacePolicies, forKey: "assistantWorkspacePolicies") }
    }
    @Published var assistantLastUsage: [UUID: AssistantCompletion.Usage] = [:]

    func assistantWorkspacePolicy(for workspaceID: UUID) throws -> AssistantWorkspacePolicy? {
        guard let data = assistantWorkspacePolicies[workspaceID.uuidString] else { return nil }
        return try JSONDecoder().decode(AssistantWorkspacePolicy.self, from: data)
    }

    func setAssistantWorkspacePolicy(_ policy: AssistantWorkspacePolicy?, for workspaceID: UUID) throws {
        assistantWorkspacePolicies[workspaceID.uuidString] = try policy.map { try JSONEncoder().encode($0) }
    }
    func withImportedAssistantPolicies(
        _ archived: [String: AssistantWorkspacePolicy]?, workspaceIDs: [UUID], apply: () throws -> Void
    ) throws {
        let previous = assistantWorkspacePolicies
        var updated = previous
        let encoder = JSONEncoder()
        for id in workspaceIDs {
            let existing = try assistantWorkspacePolicy(for: id)
            let policy = AssistantWorkspacePolicy.afterImport(
                archived: archived?[id.uuidString], existing: existing, legacyArchive: archived == nil
            )
            updated[id.uuidString] = try policy.map { try encoder.encode($0) }
        }
        assistantWorkspacePolicies = updated
        do {
            try apply()
        } catch {
            assistantWorkspacePolicies = previous
            throw error
        }
    }

    @Published var assistantIncludeCwd: Bool { didSet { defaults.set(assistantIncludeCwd, forKey: "assistantIncludeCwd") } }
    /// Off by default, unlike the other context switches. This one uploads the
    /// visible screen to a third party, and the screen may be showing the
    /// output of `cat .env` or `aws configure list`. The sanitiser strips
    /// escape sequences and masks values that look like keys, tokens and
    /// passwords — best effort, it cannot know every secret — so sending it is
    /// the user's call to make, not a default they discover afterwards.
    /// Explain and Fix it ask before sending when this is off.
    @Published var assistantIncludeRecentOutput: Bool { didSet { defaults.set(assistantIncludeRecentOutput, forKey: "assistantIncludeRecentOutput") } }
    @Published var assistantIncludeGitBranch: Bool { didSet { defaults.set(assistantIncludeGitBranch, forKey: "assistantIncludeGitBranch") } }
    /// Workspace names routinely name a client or an internal project, so this
    /// gets a switch like everything else that leaves the machine rather than
    /// riding along unconditionally.
    @Published var assistantIncludeWorkspace: Bool { didSet { defaults.set(assistantIncludeWorkspace, forKey: "assistantIncludeWorkspace") } }
    /// Whether a command run from the composer that prints something that reads
    /// like an error gets an "Explain / Fix it" offer. Reading the screen to
    /// decide happens on this Mac; nothing is sent until one of the buttons is
    /// pressed. On by default, and only ever shown when an assistant is set up.
    @Published var assistantOfferErrorHelp: Bool { didSet { defaults.set(assistantOfferErrorHelp, forKey: "assistantOfferErrorHelp") } }

    // MARK: HTTP client
    /// Seconds before a request gives up. Applies to Web Studio's
    /// own requests only — unrelated to the assistant's or Proxmox's clients.
    @Published var httpRequestTimeout: Double { didSet { defaults.set(httpRequestTimeout, forKey: "httpRequestTimeout") } }
    @Published var httpFollowRedirects: Bool { didSet { defaults.set(httpFollowRedirects, forKey: "httpFollowRedirects") } }
    /// The real download-abort cap: a response is cancelled once it has sent
    /// this many bytes, so a huge or runaway body is never fully buffered.
    /// Separate from (and upstream of) the response viewer's own, fixed,
    /// cosmetic rendering limit.
    @Published var httpMaxResponseBytes: Int { didSet { defaults.set(httpMaxResponseBytes, forKey: "httpMaxResponseBytes") } }
    /// Whether the site explorer reads links out of pages that were fetched —
    /// the page typed into `open`, a `get`, or a send from the request view —
    /// and adds the ones on the site being mapped. Reads bytes already in
    /// hand; it never fetches a link. Off leaves the map to robots.txt and the
    /// sitemaps it declares.
    @Published var httpRecordDiscoveredLinks: Bool { didSet { defaults.set(httpRecordDiscoveredLinks, forKey: "httpRecordDiscoveredLinks") } }
    /// Where files saved from a page go, when it is not the default
    /// (Downloads/iTERMiNAL). A path on this Mac, so it is left out of exported
    /// snapshots.
    @Published var httpDownloadFolder: String { didSet { defaults.set(httpDownloadFolder, forKey: "httpDownloadFolder") } }
    /// The largest single file a download will take, in megabytes. A file is
    /// stopped the moment it passes this, before the rest arrives.
    @Published var httpMaxDownloadMB: Int { didSet { defaults.set(httpMaxDownloadMB, forKey: "httpMaxDownloadMB") } }
    /// Whether Extract's Images list shows a small picture beside each address.
    /// Each is fetched from the site that hosts it, so it starts off.
    @Published var httpImagePreviews: Bool { didSet { defaults.set(httpImagePreviews, forKey: "httpImagePreviews") } }
    /// What the crawl sheet starts from: how many pages, how deep, and how long
    /// to wait between requests. Each is brought inside the crawl's ceilings
    /// (`CrawlLimits`) whatever is stored here.
    @Published var httpCrawlPages: Int { didSet { defaults.set(httpCrawlPages, forKey: "httpCrawlPages") } }
    @Published var httpCrawlDepth: Int { didSet { defaults.set(httpCrawlDepth, forKey: "httpCrawlDepth") } }
    @Published var httpCrawlDelay: Double { didSet { defaults.set(httpCrawlDelay, forKey: "httpCrawlDelay") } }

    // MARK: Connections (SSH/SFTP)
    @Published var sshConnections: [SSHConnection] {
        didSet { persistConnections() }
    }

    /// Saved Proxmox VE endpoints. Like `sshConnections` these carry no
    /// secret — the API token's secret half lives in the Keychain, keyed by
    /// each host's `keychainAccount`.
    @Published var proxmoxHosts: [ProxmoxHost] {
        didSet { persistProxmoxHosts() }
    }

    /// Saved screen-sharing and remote-desktop endpoints. No secret either:
    /// the client the system opens is what authenticates, and this app never
    /// sees the password.
    @Published var remoteServices: [RemoteService] {
        didSet { persistRemoteServices() }
    }

    // MARK: Profiles

    /// Named ways to start a local shell (see `TerminalProfile`). Kept on this
    /// Mac: they are not in an exported archive, and a reset leaves them alone,
    /// like the saved connections.
    @Published var profiles: [TerminalProfile] {
        didSet { persistProfiles() }
    }

    /// The profile a new terminal tab opens with, as a UUID string; empty for
    /// none, which is the settings in General.
    @Published var defaultProfileID: String {
        didSet { defaults.set(defaultProfileID, forKey: "defaultProfileID") }
    }

    private init() {
        let savedShortcuts = defaults.dictionary(forKey: ShortcutCatalog.overridesKey) as? [String: String] ?? [:]
        let validShortcuts = ShortcutCatalog.validatedOverrides(savedShortcuts)
        shortcutOverrides = validShortcuts
        if validShortcuts != savedShortcuts { defaults.set(validShortcuts, forKey: ShortcutCatalog.overridesKey) }
        launchAtLogin = defaults.bool(forKey: "launchAtLogin")
        restoreSession = defaults.object(forKey: "restoreSession") as? Bool ?? true
        showMenuBarItem = defaults.bool(forKey: "showMenuBarItem")
        menuBarKeepsRunning = defaults.bool(forKey: "menuBarKeepsRunning")
        shellPath = defaults.string(forKey: "shellPath") ?? ""
        loginShell = defaults.object(forKey: "loginShell") as? Bool ?? true
        editorChoiceTag = defaults.string(forKey: "editorChoiceTag") ?? EditorChoice.automatic.rawValue
        editorCustomCommand = defaults.string(forKey: "editorCustomCommand") ?? ""
        defaultDirectory = defaults.string(forKey: "defaultDirectory") ?? ""

        theme = ThemeChoice(rawValue: defaults.string(forKey: "theme") ?? "") ?? .system
        appThemeID = defaults.string(forKey: "appThemeID") ?? AppThemes.defaultID
        interfaceDensity = InterfaceDensity(rawValue: defaults.string(forKey: "interfaceDensity") ?? "") ?? .regular
        accentID = defaults.string(forKey: "accentID") ?? Accents.defaultID
        backgroundOpacity = defaults.object(forKey: "backgroundOpacity") as? Double ?? 1.0
        sidebarTranslucent = defaults.bool(forKey: "sidebarTranslucent")
        showAppMetrics = defaults.object(forKey: "showAppMetrics") as? Bool ?? true
        showSystemMetrics = defaults.object(forKey: "showSystemMetrics") as? Bool ?? true

        frameTintSource = FrameTintSource(rawValue: defaults.string(forKey: "frameTintSource") ?? "") ?? .none
        frameTintStrength = FrameStyle.clamp(
            defaults.object(forKey: "frameTintStrength") as? Double ?? FrameStyle.defaultStrength,
            to: FrameStyle.strengthRange
        )
        frameCustomHex = defaults.string(forKey: "frameCustomHex") ?? FrameStyle.hexString(FrameStyle.defaultCustomHex)
        frameCornerRadius = FrameStyle.clamp(
            defaults.object(forKey: "frameCornerRadius") as? Double ?? FrameStyle.defaultRadius,
            to: FrameStyle.radiusRange
        )
        frameGap = FrameStyle.clamp(
            defaults.object(forKey: "frameGap") as? Double ?? FrameStyle.defaultGap,
            to: FrameStyle.gapRange
        )
        frameShowsBorder = defaults.object(forKey: "frameShowsBorder") as? Bool ?? true
        uiFontDesign = FrameFontDesign(rawValue: defaults.string(forKey: "uiFontDesign") ?? "") ?? .system

        terminalFontName = defaults.string(forKey: "terminalFontName") ?? ""
        terminalFontSize = defaults.object(forKey: "terminalFontSize") as? Double ?? 13
        cursorStyleTag = defaults.string(forKey: "cursorStyleTag") ?? "steadyBlock"
        scrollbackLines = defaults.object(forKey: "scrollbackLines") as? Int ?? 10_000
        terminalThemeID = defaults.string(forKey: "terminalThemeID") ?? "auto"
        localTerminalTypeTag = defaults.string(forKey: "localTerminalTypeTag") ?? TerminalType.default.rawValue
        remoteTerminalTypeTag = defaults.string(forKey: "remoteTerminalTypeTag") ?? TerminalType.default.rawValue
        if let data = defaults.data(forKey: "importedThemes"),
           let decoded = try? JSONDecoder().decode([ImportedTerminalTheme].self, from: data) {
            importedThemes = decoded
        } else {
            importedThemes = []
        }
        showStatusBar = defaults.object(forKey: "showStatusBar") as? Bool ?? true
        showQuickReference = defaults.object(forKey: "showQuickReference") as? Bool ?? true
        showQuickReferenceShellKeys = defaults.object(forKey: "showQuickReferenceShellKeys") as? Bool ?? true
        showRemotePorts = defaults.bool(forKey: "showRemotePorts")
        showConnectButton = defaults.object(forKey: "showConnectButton") as? Bool ?? true
        showComposerButton = defaults.object(forKey: "showComposerButton") as? Bool ?? true
        if let data = defaults.data(forKey: "savedTunnels"),
           let decoded = try? JSONDecoder().decode([SavedTunnel].self, from: data) {
            savedTunnels = decoded
        } else {
            savedTunnels = []
        }
        ipLookupProviderTag = defaults.string(forKey: "ipLookupProviderTag") ?? GeoProvider.disabled.rawValue
        ipLookupMMDBPath = defaults.string(forKey: "ipLookupMMDBPath") ?? ""
        ipLookupASNMMDBPath = defaults.string(forKey: "ipLookupASNMMDBPath") ?? ""
        shareSignInWithFiles = defaults.object(forKey: "shareSignInWithFiles") as? Bool ?? true
        autoReconnect = defaults.object(forKey: "autoReconnect") as? Bool ?? false
        fillInConnectionDefaults = defaults.object(forKey: "fillInConnectionDefaults") as? Bool ?? true
        cursorColorHex = defaults.string(forKey: "cursorColorHex") ?? ""
        cursorTextColorHex = defaults.string(forKey: "cursorTextColorHex") ?? ""
        selectionColorHex = defaults.string(forKey: "selectionColorHex") ?? ""
        boldAsBright = defaults.object(forKey: "boldAsBright") as? Bool ?? true
        optionAsMeta = defaults.object(forKey: "optionAsMeta") as? Bool ?? true
        secureKeyboardEntry = defaults.object(forKey: "secureKeyboardEntry") as? Bool ?? false
        shellIntegration = defaults.object(forKey: "shellIntegration") as? Bool ?? false
        notifyLongCommands = defaults.object(forKey: "notifyLongCommands") as? Bool ?? false
        longCommandSeconds = min(max(defaults.object(forKey: "longCommandSeconds") as? Int ?? 30, 5), 3600)
        terminalLineSpacing = VisualRange.clamp(
            defaults.object(forKey: "terminalLineSpacing") as? Double ?? 1, to: VisualRange.lineSpacing)
        customAccentHex = defaults.string(forKey: "customAccentHex") ?? FrameStyle.hexString(0x10A37F)
        let storedSpeed = VisualRange.clamp(
            defaults.object(forKey: "animationSpeed") as? Double ?? 1, to: VisualRange.animationSpeed)
        animationSpeed = storedSpeed
        // `didSet` does not run in an initialiser.
        Motion.speed = storedSpeed
        splitFocusStyleTag = defaults.string(forKey: "splitFocusStyleTag") ?? SplitFocusStyle.standard.rawValue
        splitFocusColorTag = defaults.string(forKey: "splitFocusColorTag") ?? SplitFocusColor.accent.rawValue
        customTerminalPadding = defaults.bool(forKey: "customTerminalPadding")
        terminalPaddingHorizontal = TerminalPadding.clamp(
            defaults.object(forKey: "terminalPaddingHorizontal") as? Double ?? TerminalPadding.defaultHorizontal)
        terminalPaddingVertical = TerminalPadding.clamp(
            defaults.object(forKey: "terminalPaddingVertical") as? Double ?? TerminalPadding.defaultVertical)
        useGPURendering = defaults.bool(forKey: "useGPURendering")
        colorizeOutput = defaults.object(forKey: "colorizeOutput") as? Bool ?? true
        colorizeListings = defaults.object(forKey: "colorizeListings") as? Bool ?? true
        colorizeManPages = defaults.object(forKey: "colorizeManPages") as? Bool ?? true
        colorizeMoreFileTypes = defaults.object(forKey: "colorizeMoreFileTypes") as? Bool ?? false

        browserHomepage = defaults.string(forKey: "browserHomepage") ?? "https://www.google.com"
        showHiddenFiles = defaults.bool(forKey: "showHiddenFiles")
        followTerminalDirectory = defaults.object(forKey: "followTerminalDirectory") as? Bool ?? true
        composerEnabled = defaults.object(forKey: "composerEnabled") as? Bool ?? true
        homeWeatherCity = defaults.string(forKey: "homeWeatherCity") ?? ""
        homeWeatherUnits = defaults.string(forKey: "homeWeatherUnits")
            ?? (Locale.current.measurementSystem == .us ? WeatherUnits.imperial : WeatherUnits.metric).rawValue
        rightPanelWidth = defaults.object(forKey: "rightPanelWidth") as? Double ?? 420
        bottomDockHeight = defaults.object(forKey: "bottomDockHeight") as? Double ?? 260
        composerOffsetX = defaults.object(forKey: "composerOffsetX") as? Double ?? 0
        composerOffsetY = defaults.object(forKey: "composerOffsetY") as? Double ?? 0
        composerCollapsed = defaults.bool(forKey: "composerCollapsed")
        composerTranscriptHeight = defaults.object(forKey: "composerTranscriptHeight") as? Double ?? 200
        composerShell = defaults.string(forKey: "composerShell") ?? ""
        composerTarget = ComposerTarget(rawValue: defaults.string(forKey: "composerTarget") ?? "") ?? .activeTerminal
        composerWidth = defaults.object(forKey: "composerWidth") as? Double ?? 820
        composerOpacity = defaults.object(forKey: "composerOpacity") as? Double ?? 1.0
        composerVibrancy = defaults.bool(forKey: "composerVibrancy")
        composerSuggestFromShellHistory = defaults.object(forKey: "composerSuggestFromShellHistory") as? Bool ?? true
        if let data = defaults.data(forKey: "skills"),
           let decoded = try? JSONDecoder().decode([Skill].self, from: data) {
            skills = decoded
        } else {
            skills = []
        }
        // One rule at a time, so a rule that cannot be read does not cost the rest.
        automationRules = defaults.data(forKey: "automationRules").map(AutomationRule.decodeList) ?? []
        composerAutoClose = defaults.object(forKey: "composerAutoClose") as? Bool ?? false
        composerShowNotes = defaults.object(forKey: "composerShowNotes") as? Bool ?? true
        composerKeepHistory = defaults.object(forKey: "composerKeepHistory") as? Bool ?? true
        composerHistoryDays = defaults.object(forKey: "composerHistoryDays") as? Int ?? 30

        pinnedExpanded = defaults.object(forKey: "pinnedExpanded") as? Bool ?? true
        projectsExpanded = defaults.object(forKey: "projectsExpanded") as? Bool ?? true
        recentsExpanded = defaults.object(forKey: "recentsExpanded") as? Bool ?? false
        notesExpanded = defaults.object(forKey: "notesExpanded") as? Bool ?? true

        // A rail saved before it had buttons for the panels gets them once —
        // otherwise someone who already had a rail would never see them — and
        // can unpin them afterwards. A first launch has them from the defaults.
        let storedPins = defaults.stringArray(forKey: "railPinnedItems")
        var pins = storedPins ?? RailPins.encode(RailItem.defaultPinned)
        if !defaults.bool(forKey: "railPanelButtonsAdded") {
            if storedPins != nil { pins = RailPins.addingPanelButtons(to: pins) }
            defaults.set(true, forKey: "railPanelButtonsAdded")
        }
        railPinnedItems = pins
        // Open and docked by default, so a first launch looks like the sidebar
        // it replaced rather than hiding the tab list.
        railPanelOpen = defaults.object(forKey: "railPanelOpen") as? Bool ?? true
        railPanelPinned = defaults.object(forKey: "railPanelPinned") as? Bool ?? true

        localAPIEnabled = defaults.bool(forKey: "localAPIEnabled")
        apiWriteTokenMirror = defaults.bool(forKey: "apiWriteTokenMirror")
        apiAllowSharedControl = defaults.bool(forKey: "apiAllowSharedControl")
        apiEmergencyStopped = defaults.bool(forKey: "apiEmergencyStopped")
        apiAllowBrowserControl = defaults.bool(forKey: "apiAllowBrowserControl")
        apiAllowTerminalInput = defaults.bool(forKey: "apiAllowTerminalInput")

        assistantBaseURL = defaults.string(forKey: "assistantBaseURL") ?? "https://api.openai.com/v1"
        assistantModel = defaults.string(forKey: "assistantModel") ?? "gpt-4o-mini"
        assistantWorkspacePolicies = defaults.dictionary(forKey: "assistantWorkspacePolicies") as? [String: Data] ?? [:]
        assistantIncludeCwd = defaults.object(forKey: "assistantIncludeCwd") as? Bool ?? true
        assistantIncludeRecentOutput = defaults.object(forKey: "assistantIncludeRecentOutput") as? Bool ?? false
        assistantIncludeGitBranch = defaults.object(forKey: "assistantIncludeGitBranch") as? Bool ?? true
        assistantIncludeWorkspace = defaults.object(forKey: "assistantIncludeWorkspace") as? Bool ?? true
        assistantOfferErrorHelp = defaults.object(forKey: "assistantOfferErrorHelp") as? Bool ?? true
        httpRequestTimeout = defaults.object(forKey: "httpRequestTimeout") as? Double ?? 30
        httpFollowRedirects = defaults.object(forKey: "httpFollowRedirects") as? Bool ?? true
        httpMaxResponseBytes = defaults.object(forKey: "httpMaxResponseBytes") as? Int ?? 10_000_000
        httpRecordDiscoveredLinks = defaults.object(forKey: "httpRecordDiscoveredLinks") as? Bool ?? true
        httpDownloadFolder = defaults.string(forKey: "httpDownloadFolder") ?? ""
        httpMaxDownloadMB = defaults.object(forKey: "httpMaxDownloadMB") as? Int ?? 250
        httpImagePreviews = defaults.object(forKey: "httpImagePreviews") as? Bool ?? false
        httpCrawlPages = defaults.object(forKey: "httpCrawlPages") as? Int ?? 25
        httpCrawlDepth = defaults.object(forKey: "httpCrawlDepth") as? Int ?? 2
        httpCrawlDelay = defaults.object(forKey: "httpCrawlDelay") as? Double ?? 1

        if let data = defaults.data(forKey: "sshConnections"),
           let decoded = try? JSONDecoder().decode([SSHConnection].self, from: data) {
            sshConnections = decoded
        } else {
            sshConnections = []
        }

        if let data = defaults.data(forKey: "proxmoxHosts"),
           let decoded = try? JSONDecoder().decode([ProxmoxHost].self, from: data) {
            proxmoxHosts = decoded
        } else {
            proxmoxHosts = []
        }

        if let data = defaults.data(forKey: "remoteServices"),
           let decoded = try? JSONDecoder().decode([RemoteService].self, from: data) {
            remoteServices = decoded
        } else {
            remoteServices = []
        }

        if let data = defaults.data(forKey: "terminalProfiles"),
           let decoded = try? JSONDecoder().decode([TerminalProfile].self, from: data) {
            profiles = decoded
        } else {
            profiles = []
        }
        defaultProfileID = defaults.string(forKey: "defaultProfileID") ?? ""

        // `didSet` doesn't fire during init, so reconcile the login item with
        // the stored preference on every launch.
        applyLaunchAtLogin()
    }

    private func persistSkills() {
        if let data = try? JSONEncoder().encode(skills) {
            defaults.set(data, forKey: "skills")
        }
    }

    private func persistAutomationRules() {
        if let data = try? JSONEncoder().encode(automationRules) {
            defaults.set(data, forKey: "automationRules")
        }
    }

    private func persistConnections() {
        if let data = try? JSONEncoder().encode(sshConnections) {
            defaults.set(data, forKey: "sshConnections")
        }
    }

    /// The certificate the user pinned for a saved Proxmox host, if any.
    ///
    /// Matched on host and port together, so pinning `pve.lan:8006` says
    /// nothing about anything else running on that machine.
    func pinnedFingerprint(forHost host: String, port: Int) -> String? {
        proxmoxHosts.first {
            $0.host.caseInsensitiveCompare(host) == .orderedSame
                && $0.port == port
                && $0.isPinned
        }?.pinnedFingerprint
    }

    private func persistProfiles() {
        if let data = try? JSONEncoder().encode(profiles) {
            defaults.set(data, forKey: "terminalProfiles")
        }
    }

    /// The profile with this id, if it is still here.
    func profile(withID id: UUID?) -> TerminalProfile? {
        guard let id else { return nil }
        return profiles.first { $0.id == id }
    }

    /// The profile new terminal tabs open with, if one is chosen and still here.
    var defaultProfile: TerminalProfile? {
        profile(withID: UUID(uuidString: defaultProfileID))
    }

    private func persistProxmoxHosts() {
        if let data = try? JSONEncoder().encode(proxmoxHosts) {
            defaults.set(data, forKey: "proxmoxHosts")
        }
    }

    private func persistRemoteServices() {
        if let data = try? JSONEncoder().encode(remoteServices) {
            defaults.set(data, forKey: "remoteServices")
        }
    }

    // MARK: Derived values

    var preferredColorScheme: ColorScheme? {
        switch theme {
        case .system: return nil
        case .light: return .light
        case .dark: return .dark
        }
    }

    /// Forces the whole process's appearance, which `preferredColorScheme`
    /// alone does not.
    ///
    /// Two things went wrong before this existed. SwiftUI does not reliably
    /// un-force a window when the modifier goes back to nil, so returning to
    /// System after picking Light or Dark left the window stuck — cycling the
    /// three settings was the reliable way to see it. And the modifier only
    /// governs SwiftUI's own views: the terminal is an AppKit view, and the
    /// menu bar and titlebar are the system's, so all three kept following the
    /// system while the chrome around them did not.
    ///
    /// Setting `NSApp.appearance` covers every one of those, and nil genuinely
    /// means "follow the system" here.
    func applyAppearance() {
        let appearance: NSAppearance?
        switch theme {
        case .system: appearance = nil
        case .light: appearance = NSAppearance(named: .aqua)
        case .dark: appearance = NSAppearance(named: .darkAqua)
        }
        NSApp?.appearance = appearance
    }

    /// The accent as 0xRRGGBB: one of the named ones, or the person's own.
    var resolvedAccentHex: UInt32 {
        if accentID == "custom", let own = FrameStyle.parseHex(customAccentHex) { return own }
        return Accents.hex(for: accentID)
    }

    var accentColor: Color { Color(hex: resolvedAccentHex) }

    /// A colour override as a colour, or nil when none is set (or it is damaged).
    func colorOverride(_ hex: String) -> NSColor? {
        guard let value = FrameStyle.parseHex(hex) else { return nil }
        return NSColor(hex: value)
    }

    /// Whether the app is showing its dark appearance right now — the colour
    /// scheme SwiftUI hands its views, readable where there is no view.
    /// `applyAppearance` sets the app's appearance from `theme`, so this
    /// follows the setting and, on System, the Mac.
    var isDarkAppearance: Bool {
        let appearance = NSApp?.effectiveAppearance ?? NSAppearance.currentDrawing()
        return appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
    }

    /// The font every terminal draws with, backed by the bundled Nerd Font
    /// symbols for the icons it has no glyphs for — see `SymbolsFont`.
    var editorChoice: EditorChoice {
        EditorChoice(rawValue: editorChoiceTag) ?? .automatic
    }

    func resolvedTerminalFont() -> NSFont {
        resolvedTerminalFont(name: terminalFontName, size: terminalFontSize)
    }

    /// The font for a given family and size: a terminal drawn with a profile's
    /// own choice asks for it here.
    func resolvedTerminalFont(name: String, size points: Double) -> NSFont {
        // Fonts the person imported are registered the first time this is
        // asked, before the name below is looked up.
        _ = ImportedFonts.shared
        let size = CGFloat(points)
        var font = NSFont.monospacedSystemFont(ofSize: size, weight: .regular)
        if !name.isEmpty, let chosen = NSFont(name: name, size: size) {
            font = chosen
        }
        return SymbolsFont.withFallback(font)
    }

    /// What to add to a new shell's environment to colour its output, or nil
    /// when that is off.
    var outputColors: OutputColors? {
        guard colorizeOutput, colorizeListings || colorizeManPages else { return nil }
        return OutputColors(listings: colorizeListings, manPages: colorizeManPages, moreFileTypes: colorizeMoreFileTypes)
    }

    var localTerminalType: TerminalType { TerminalType.resolve(localTerminalTypeTag) }
    var remoteTerminalType: TerminalType { TerminalType.resolve(remoteTerminalTypeTag) }

    var splitFocusStyle: SplitFocusStyle { SplitFocusStyle(rawValue: splitFocusStyleTag) ?? .standard }
    var splitFocusColor: SplitFocusColor { SplitFocusColor(rawValue: splitFocusColorTag) ?? .accent }

    func resolvedTerminalTheme(darkMode: Bool) -> TerminalTheme {
        resolvedTerminalTheme(id: terminalThemeID, darkMode: darkMode)
    }

    /// "auto" — "Match app theme" in the pickers — is the scheme the app theme pairs
    /// with this appearance; any other id is that scheme.
    func resolvedTerminalTheme(id: String, darkMode: Bool) -> TerminalTheme {
        if id == "auto" || id.isEmpty {
            let paired = AppThemes.theme(id: appThemeID).palette(dark: darkMode).terminalSchemeID
            return TerminalTheme.theme(id: paired, darkMode: darkMode)
        }
        return TerminalTheme.theme(id: id, darkMode: darkMode)
    }

    /// The shell binary, launch args, and argv[0] override for new sessions.
    ///
    /// `override` lets one session run a different shell from the rest — the
    /// composer offers this, so you can try something in bash without changing
    /// what every other terminal opens as.
    func resolvedShell(override: String? = nil) -> (path: String, args: [String], execName: String?) {
        var path = (override ?? shellPath).trimmingCharacters(in: .whitespaces)
        if path.isEmpty {
            path = ProcessInfo.processInfo.environment["SHELL"] ?? "/bin/zsh"
        }
        if !FileManager.default.isExecutableFile(atPath: path) {
            path = "/bin/zsh"
        }
        let name = (path as NSString).lastPathComponent
        // A leading "-" in argv[0] is the Unix convention for a login shell.
        return (path, [], loginShell ? "-" + name : nil)
    }

    var resolvedInitialDirectory: String {
        let dir = (defaultDirectory as NSString).expandingTildeInPath
        var isDirectory: ObjCBool = false
        if !dir.isEmpty,
           FileManager.default.fileExists(atPath: dir, isDirectory: &isDirectory),
           isDirectory.boolValue {
            return dir
        }
        return NSHomeDirectory()
    }

    func connection(withID id: String) -> SSHConnection? {
        sshConnections.first { $0.id.uuidString == id || $0.name == id }
    }

    /// Clears `confirmBeforeConnecting` for one host, once someone on this Mac
    /// has chosen to connect to it (`ImportedHostPrompt`). Saved at once, like
    /// any other change to a host.
    func confirmConnection(_ id: UUID) {
        guard let index = sshConnections.firstIndex(where: { $0.id == id }),
              sshConnections[index].confirmBeforeConnecting else { return }
        sshConnections[index].confirmBeforeConnecting = false
    }

    private func applyLaunchAtLogin() {
        // Only touch the login item when it actually disagrees with the
        // preference, so launching the app isn't doing pointless work.
        let isRegistered = SMAppService.mainApp.status == .enabled
        guard isRegistered != launchAtLogin else { return }
        do {
            if launchAtLogin {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
        } catch {
            NSLog("Launch-at-login update failed: \(error.localizedDescription)")
        }
    }

    func resetToDefaults() {
        shortcutOverrides = [:]
        launchAtLogin = false
        restoreSession = true
        showMenuBarItem = false
        menuBarKeepsRunning = false
        shellPath = ""
        loginShell = true
        defaultProfileID = ""
        editorChoiceTag = EditorChoice.automatic.rawValue
        editorCustomCommand = ""
        defaultDirectory = ""
        theme = .system
        appThemeID = AppThemes.defaultID
        accentID = Accents.defaultID
        interfaceDensity = .regular
        backgroundOpacity = 1.0
        resetFrame()
        uiFontDesign = .system
        railPinnedItems = RailPins.encode(RailItem.defaultPinned)
        railPanelOpen = true
        railPanelPinned = true
        showAppMetrics = true
        showSystemMetrics = true
        terminalFontName = ""
        terminalFontSize = 13
        cursorStyleTag = "steadyBlock"
        scrollbackLines = 10_000
        terminalThemeID = "auto"
        localTerminalTypeTag = TerminalType.default.rawValue
        remoteTerminalTypeTag = TerminalType.default.rawValue
        showStatusBar = true
        showQuickReference = true
        showQuickReferenceShellKeys = true
        showRemotePorts = false
        showConnectButton = true
        showComposerButton = true
        ipLookupProviderTag = GeoProvider.disabled.rawValue
        ipLookupMMDBPath = ""
        ipLookupASNMMDBPath = ""
        shareSignInWithFiles = true
        autoReconnect = false
        fillInConnectionDefaults = true
        cursorColorHex = ""
        cursorTextColorHex = ""
        selectionColorHex = ""
        boldAsBright = true
        optionAsMeta = true
        secureKeyboardEntry = false
        shellIntegration = false
        notifyLongCommands = false
        longCommandSeconds = 30
        terminalLineSpacing = 1
        animationSpeed = 1
        splitFocusStyleTag = SplitFocusStyle.standard.rawValue
        splitFocusColorTag = SplitFocusColor.accent.rawValue
        customTerminalPadding = false
        terminalPaddingHorizontal = TerminalPadding.defaultHorizontal
        terminalPaddingVertical = TerminalPadding.defaultVertical
        useGPURendering = false
        colorizeOutput = true
        colorizeListings = true
        colorizeManPages = true
        colorizeMoreFileTypes = false
        browserHomepage = "https://www.google.com"
        showHiddenFiles = false
        followTerminalDirectory = true
        composerEnabled = true
        homeWeatherCity = ""
        homeWeatherUnits = (Locale.current.measurementSystem == .us ? WeatherUnits.imperial : WeatherUnits.metric).rawValue
        rightPanelWidth = 420
        bottomDockHeight = 260
        composerOffsetX = 0
        composerOffsetY = 0
        composerCollapsed = false
        composerTranscriptHeight = 200
        composerShell = ""
        composerTarget = .activeTerminal
        composerWidth = 820
        composerOpacity = 1.0
        composerVibrancy = false
        composerSuggestFromShellHistory = true
        composerAutoClose = false
        composerShowNotes = true
        composerKeepHistory = true
        composerHistoryDays = 30

        assistantBaseURL = "https://api.openai.com/v1"
        assistantModel = "gpt-4o-mini"
        assistantIncludeCwd = true
        assistantIncludeRecentOutput = false
        assistantIncludeGitBranch = true
        assistantIncludeWorkspace = true
        assistantOfferErrorHelp = true
        httpRequestTimeout = 30
        httpFollowRedirects = true
        httpMaxResponseBytes = 10_000_000
        httpRecordDiscoveredLinks = true
        httpDownloadFolder = ""
        httpMaxDownloadMB = 250
        httpImagePreviews = false
        httpCrawlPages = 25
        httpCrawlDepth = 2
        httpCrawlDelay = 1
        localAPIEnabled = false
        apiWriteTokenMirror = false
        apiAllowSharedControl = false
        apiAllowBrowserControl = false
        apiAllowTerminalInput = false
    }
}
