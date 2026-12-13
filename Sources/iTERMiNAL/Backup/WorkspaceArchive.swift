import AppKit
import Foundation

/// A portable snapshot of workspaces plus preferences.
///
/// Secrets are deliberately absent: the local API token stays in the keychain
/// and never leaves this Mac, and SSH connections carry no password because
/// the app never has one (authentication is delegated to ssh-agent and key
/// files). Machine-specific settings such as launch-at-login are also skipped.
struct WorkspaceArchive: Codable {
    static let currentVersion = 2

    var version: Int
    var exportedAt: Date
    var state: AppStateSnapshot
    var preferences: PreferencesArchive
    /// Explicit policies only. An empty map means every workspace inherits.
    /// A missing map is a legacy archive whose policy intent is unknown.
    var assistantPolicies: [String: AssistantWorkspacePolicy]? = nil
}

struct PreferencesArchive: Codable {
    var theme: String
    /// The app theme (`AppThemes`). Optional so archives written before
    /// themes existed still decode, and leave the current theme as it is.
    var appThemeID: String?
    var accentID: String
    var backgroundOpacity: Double
    var shellPath: String
    var loginShell: Bool
    var defaultDirectory: String
    var terminalFontName: String
    var terminalFontSize: Double
    var cursorStyleTag: String
    var scrollbackLines: Int
    var shortcutOverrides: [String: String]?
    var terminalThemeID: String
    var useGPURendering: Bool
    var browserHomepage: String
    var showHiddenFiles: Bool
    var followTerminalDirectory: Bool
    var composerEnabled: Bool
    /// Composer look and geometry. Optional so archives written before these
    /// existed still decode.
    ///
    /// `composerShell` is deliberately absent: it is an absolute path to a
    /// binary on one machine, and carrying it to another would either point at
    /// nothing or — worse — at a different program with the same name.
    var composerWidth: Double?
    var composerOpacity: Double?
    var composerVibrancy: Bool?
    var composerTranscriptHeight: Double?
    /// Travels for the same reason the assistant's context switches do: a
    /// second Mac should not start reading shell history that the first was
    /// told not to.
    var composerSuggestFromShellHistory: Bool?
    /// Assistant provider configuration. Optional for the same reason as the
    /// composer fields above — older archives predate them.
    ///
    /// Endpoint-scoped API keys remain in Keychain. Context switches travel
    /// with the archive so that restored workspaces keep their disclosure settings.
    var assistantBaseURL: String?
    var assistantModel: String?
    var assistantIncludeCwd: Bool?
    var assistantIncludeRecentOutput: Bool?
    var assistantIncludeGitBranch: Bool?
    var assistantIncludeWorkspace: Bool?
    var assistantOfferErrorHelp: Bool?
    /// HTTP client request behavior. Optional for the same reason as the
    /// composer/assistant fields above — older archives predate them.
    var httpRequestTimeout: Double?
    var httpFollowRedirects: Bool?
    var httpMaxResponseBytes: Int?
    var httpRecordDiscoveredLinks: Bool?
    /// The largest file a download takes. The folder they go in is a path on
    /// one Mac, so it is not carried.
    var httpMaxDownloadMB: Int?
    var httpImagePreviews: Bool?
    var httpCrawlPages: Int?
    var httpCrawlDepth: Int?
    var httpCrawlDelay: Double?
    /// Coloured command output. Optional: archives written before it existed
    /// still decode, and leave the setting as it is.
    var colorizeOutput: Bool?
    var colorizeListings: Bool?
    var colorizeManPages: Bool?
    var colorizeMoreFileTypes: Bool?
    /// The window frame's look and the interface typeface. Appearance
    /// preferences like `theme` and `accentID`, so they travel; optional
    /// because older archives predate them.
    var sidebarTranslucent: Bool?
    var frameTintSource: String?
    var frameTintStrength: Double?
    var frameCustomHex: String?
    var frameCornerRadius: Double?
    var frameGap: Double?
    var frameShowsBorder: Bool?
    var interfaceDensity: String?
    var uiFontDesign: String?
    var connections: [SSHConnection]

    init(settings: AppSettings) {
        theme = settings.theme.rawValue
        appThemeID = settings.appThemeID
        accentID = settings.accentID
        backgroundOpacity = settings.backgroundOpacity
        shellPath = settings.shellPath
        loginShell = settings.loginShell
        defaultDirectory = settings.defaultDirectory
        terminalFontName = settings.terminalFontName
        terminalFontSize = settings.terminalFontSize
        cursorStyleTag = settings.cursorStyleTag
        scrollbackLines = settings.scrollbackLines
        shortcutOverrides = settings.shortcutOverrides
        terminalThemeID = settings.terminalThemeID
        useGPURendering = settings.useGPURendering
        browserHomepage = settings.browserHomepage
        showHiddenFiles = settings.showHiddenFiles
        followTerminalDirectory = settings.followTerminalDirectory
        composerEnabled = settings.composerEnabled
        composerWidth = settings.composerWidth
        composerOpacity = settings.composerOpacity
        composerVibrancy = settings.composerVibrancy
        composerTranscriptHeight = settings.composerTranscriptHeight
        composerSuggestFromShellHistory = settings.composerSuggestFromShellHistory
        assistantBaseURL = settings.assistantBaseURL
        assistantModel = settings.assistantModel
        assistantIncludeCwd = settings.assistantIncludeCwd
        assistantIncludeRecentOutput = settings.assistantIncludeRecentOutput
        assistantIncludeGitBranch = settings.assistantIncludeGitBranch
        assistantIncludeWorkspace = settings.assistantIncludeWorkspace
        assistantOfferErrorHelp = settings.assistantOfferErrorHelp
        httpRequestTimeout = settings.httpRequestTimeout
        httpFollowRedirects = settings.httpFollowRedirects
        httpMaxResponseBytes = settings.httpMaxResponseBytes
        httpRecordDiscoveredLinks = settings.httpRecordDiscoveredLinks
        httpMaxDownloadMB = settings.httpMaxDownloadMB
        httpImagePreviews = settings.httpImagePreviews
        httpCrawlPages = settings.httpCrawlPages
        httpCrawlDepth = settings.httpCrawlDepth
        httpCrawlDelay = settings.httpCrawlDelay
        colorizeOutput = settings.colorizeOutput
        colorizeListings = settings.colorizeListings
        colorizeManPages = settings.colorizeManPages
        colorizeMoreFileTypes = settings.colorizeMoreFileTypes
        sidebarTranslucent = settings.sidebarTranslucent
        frameTintSource = settings.frameTintSource.rawValue
        frameTintStrength = settings.frameTintStrength
        frameCustomHex = settings.frameCustomHex
        frameCornerRadius = settings.frameCornerRadius
        frameGap = settings.frameGap
        frameShowsBorder = settings.frameShowsBorder
        interfaceDensity = settings.interfaceDensity.rawValue
        uiFontDesign = settings.uiFontDesign.rawValue
        // Whether scripts may run commands on a host is this Mac's decision and
        // stays here: an archive says false for every host.
        connections = settings.sshConnections.map { connection in
            var copy = connection
            copy.allowScriptedCommands = false
            return copy
        }
    }

    func apply(to settings: AppSettings) {
        settings.theme = AppSettings.ThemeChoice(rawValue: theme) ?? .system
        if let appThemeID { settings.appThemeID = appThemeID }
        settings.accentID = accentID
        settings.backgroundOpacity = backgroundOpacity
        // Both of these are absolute paths, and the Mac this archive came from
        // is not necessarily this one: /opt/homebrew/bin/fish does not exist on
        // an Intel Mac, and a home-relative project directory may not either.
        //
        // `composerShell` is excluded from the archive outright for this exact
        // reason. These two are kept, because an Export carried to a similar
        // machine should bring the user's shell with it — but only adopted
        // when the path actually resolves here. Otherwise the setting silently
        // reads as something this Mac cannot honour, and `resolvedShell` drops
        // to /bin/zsh with nothing explaining why.
        if shellPath.isEmpty || FileManager.default.isExecutableFile(atPath: shellPath) {
            settings.shellPath = shellPath
        }
        settings.loginShell = loginShell
        if defaultDirectory.isEmpty {
            settings.defaultDirectory = defaultDirectory
        } else {
            var isDirectory: ObjCBool = false
            let expanded = (defaultDirectory as NSString).expandingTildeInPath
            if FileManager.default.fileExists(atPath: expanded, isDirectory: &isDirectory),
               isDirectory.boolValue {
                settings.defaultDirectory = defaultDirectory
            }
        }
        settings.terminalFontName = terminalFontName
        settings.terminalFontSize = terminalFontSize
        settings.cursorStyleTag = cursorStyleTag
        settings.scrollbackLines = scrollbackLines
        if let shortcutOverrides {
            settings.shortcutOverrides = ShortcutCatalog.validatedOverrides(shortcutOverrides)
        }
        settings.terminalThemeID = terminalThemeID
        settings.useGPURendering = useGPURendering
        settings.browserHomepage = browserHomepage
        settings.showHiddenFiles = showHiddenFiles
        settings.followTerminalDirectory = followTerminalDirectory
        settings.composerEnabled = composerEnabled
        // Only overwrite when the archive carried a value: an older export
        // should leave the current settings alone rather than reset them.
        if let composerWidth { settings.composerWidth = composerWidth }
        if let composerOpacity { settings.composerOpacity = composerOpacity }
        if let composerVibrancy { settings.composerVibrancy = composerVibrancy }
        if let composerSuggestFromShellHistory {
            settings.composerSuggestFromShellHistory = composerSuggestFromShellHistory
        }
        if let composerTranscriptHeight {
            settings.composerTranscriptHeight = composerTranscriptHeight
        }
        if let assistantBaseURL { settings.assistantBaseURL = assistantBaseURL }
        if let assistantModel { settings.assistantModel = assistantModel }
        if let assistantIncludeCwd { settings.assistantIncludeCwd = assistantIncludeCwd }
        if let assistantIncludeRecentOutput {
            settings.assistantIncludeRecentOutput = assistantIncludeRecentOutput
        }
        if let assistantIncludeGitBranch {
            settings.assistantIncludeGitBranch = assistantIncludeGitBranch
        }
        if let assistantOfferErrorHelp { settings.assistantOfferErrorHelp = assistantOfferErrorHelp }
        if let assistantIncludeWorkspace {
            settings.assistantIncludeWorkspace = assistantIncludeWorkspace
        }
        if let httpRequestTimeout { settings.httpRequestTimeout = httpRequestTimeout }
        if let httpFollowRedirects { settings.httpFollowRedirects = httpFollowRedirects }
        if let httpMaxResponseBytes { settings.httpMaxResponseBytes = httpMaxResponseBytes }
        if let httpRecordDiscoveredLinks { settings.httpRecordDiscoveredLinks = httpRecordDiscoveredLinks }
        if let httpMaxDownloadMB, [25, 100, 250, 1000].contains(httpMaxDownloadMB) { settings.httpMaxDownloadMB = httpMaxDownloadMB }
        if let httpImagePreviews { settings.httpImagePreviews = httpImagePreviews }
        if let httpCrawlPages, CrawlLimits.pageChoices.contains(httpCrawlPages) { settings.httpCrawlPages = httpCrawlPages }
        if let httpCrawlDepth, CrawlLimits.depthChoices.contains(httpCrawlDepth) { settings.httpCrawlDepth = httpCrawlDepth }
        if let httpCrawlDelay, CrawlLimits.delayChoices.contains(httpCrawlDelay) { settings.httpCrawlDelay = httpCrawlDelay }
        if let colorizeOutput { settings.colorizeOutput = colorizeOutput }
        if let colorizeListings { settings.colorizeListings = colorizeListings }
        if let colorizeManPages { settings.colorizeManPages = colorizeManPages }
        if let colorizeMoreFileTypes { settings.colorizeMoreFileTypes = colorizeMoreFileTypes }
        // An archive is a file someone could have edited, so a value is only
        // adopted when it is one the settings screen could have produced:
        // a known name, a color that parses, a number inside its range.
        if let sidebarTranslucent { settings.sidebarTranslucent = sidebarTranslucent }
        if let frameTintSource, let source = FrameTintSource(rawValue: frameTintSource) {
            settings.frameTintSource = source
        }
        if let frameTintStrength {
            settings.frameTintStrength = FrameStyle.clamp(frameTintStrength, to: FrameStyle.strengthRange)
        }
        if let frameCustomHex, let value = FrameStyle.parseHex(frameCustomHex) {
            settings.frameCustomHex = FrameStyle.hexString(value)
        }
        if let frameCornerRadius {
            settings.frameCornerRadius = FrameStyle.clamp(frameCornerRadius, to: FrameStyle.radiusRange)
        }
        if let frameGap { settings.frameGap = FrameStyle.clamp(frameGap, to: FrameStyle.gapRange) }
        if let frameShowsBorder { settings.frameShowsBorder = frameShowsBorder }
        if let interfaceDensity, let density = InterfaceDensity(rawValue: interfaceDensity) {
            settings.interfaceDensity = density
        }
        if let uiFontDesign, let design = FrameFontDesign(rawValue: uiFontDesign) {
            settings.uiFontDesign = design
        }
        // And a snapshot cannot turn it on, whatever it says -- not even for a
        // host with the id of one that was allowed here, since the address
        // that id now points at is the snapshot's to choose. Importing turns it
        // off for every host; it is a checkbox per host to turn back on.
        //
        // For the same reason every host asks before it first connects
        // (`confirmBeforeConnecting`). The layout imported with it is restored
        // with its terminal tabs, which dial their hosts as soon as they appear,
        // and what a host is set to run — a custom command, ssh's extra
        // arguments — is the snapshot's to choose as well.
        settings.sshConnections = connections.map { connection in
            var copy = connection
            copy.allowScriptedCommands = false
            copy.confirmBeforeConnecting = true
            return copy
        }
    }
}

enum ArchiveError: LocalizedError {
    case unsupportedVersion(Int)

    var errorDescription: String? {
        switch self {
        case .unsupportedVersion(let version):
            return "This snapshot was written by a newer version of iTERMiNAL (format \(version))."
        }
    }
}

enum WorkspaceArchiveIO {
    static let fileExtension = "iterminal"

    /// Prompts for a destination and writes the snapshot.
    static func promptExport(store: WorkspaceStore, settings: AppSettings) {
        let panel = NSSavePanel()
        panel.nameFieldStringValue = "iTERMiNAL-workspaces.\(fileExtension)"
        panel.prompt = "Export"
        panel.message = "Spaces and preferences. Secrets are not included."
        guard panel.runModal() == .OK, let url = panel.url else { return }

        do {
            let snapshot = store.currentSnapshot()
            var policies: [String: AssistantWorkspacePolicy] = [:]
            for workspace in snapshot.workspaces {
                policies[workspace.id.uuidString] = try settings.assistantWorkspacePolicy(for: workspace.id)
            }
            let archive = WorkspaceArchive(
                version: WorkspaceArchive.currentVersion,
                exportedAt: Date(),
                state: snapshot,
                preferences: PreferencesArchive(settings: settings),
                assistantPolicies: policies
            )
            try ArchiveCodec.encode(archive).write(to: url, options: .atomic)
        } catch {
            presentError(error)
        }
    }

    /// Prompts for a snapshot and restores it, replacing current workspaces.
    static func promptImport(store: WorkspaceStore, settings: AppSettings) {
        let panel = NSOpenPanel()
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = false
        panel.prompt = "Import"
        guard panel.runModal() == .OK, let url = panel.url else { return }

        do {
            let archive = try ArchiveCodec.decode(Data(contentsOf: url))
            try settings.withImportedAssistantPolicies(
                archive.assistantPolicies, workspaceIDs: archive.state.workspaces.map(\.id)
            ) {
                try store.prepareSnapshotImport(archive.state)
                archive.preferences.apply(to: settings)
                store.applySnapshot(archive.state)
            }
        } catch {
            presentError(error)
        }
    }

    private static func presentError(_ error: Error) {
        let alert = NSAlert()
        alert.messageText = "Snapshot failed"
        alert.informativeText = error.localizedDescription
        alert.alertStyle = .warning
        alert.runModal()
    }
}
