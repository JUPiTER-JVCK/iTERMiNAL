import SwiftUI
import AppKit

@main
struct ITerminalApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @StateObject private var settings = AppSettings.shared
    /// Not watched here: nothing in `body` reads the store, and every view that
    /// does is given it as an environment object and watches it itself. Watched,
    /// each change to it — many while a panel or the sidebar opens or closes —
    /// rebuilt every scene, the menu bar item's included.
    private let store = WorkspaceStore.shared

    /// Passes on only a change. With the item off, SwiftUI can write `false`
    /// back; `@Published` announces every write, equal or not, so the scenes
    /// are rebuilt, it writes again, and the main thread never gets free.
    private var menuBarItemInserted: Binding<Bool> {
        Binding(
            get: { settings.showMenuBarItem },
            set: { if settings.showMenuBarItem != $0 { settings.showMenuBarItem = $0 } }
        )
    }

    var body: some Scene {
        // A single Window scene: terminal views are live AppKit views owned
        // by their sessions and cannot appear in two windows at once.
        Window("iTERMiNAL", id: "main") {
            MainWindowView()
                .environmentObject(settings)
                .environmentObject(store)
                .preferredColorScheme(settings.preferredColorScheme)
                // What every view draws its chrome in; see `EnvironmentValues.appThemeID`.
                .environment(\.appThemeID, settings.appThemeID)
                // Without this the accent setting governed almost nothing:
                // every stock control — toggles, sliders, pickers, list
                // selection — falls back to the *system* accent unless the
                // hierarchy is tinted.
                .tint(settings.accentColor)
                // Nil for System, which leaves every font as it was drawn.
                .fontDesign(settings.uiFontDesign.design)
                // The root of this window goes only when the window closes:
                // what the menu bar item's "Keep running with no window" acts on.
                .onAppear { MenuBarPresence.mainWindowAppeared() }
                .onDisappear { MenuBarPresence.mainWindowClosed() }
                // Keeps this window's `openWindow` for Shortcuts actions, which
                // run outside any view and may need to open it again.
                .background(WindowOpenerCapture())
        }
        // Hides the title and makes the bar transparent. It does not remove
        // the title-bar-height safe area SwiftUI still insets content below —
        // `MainWindowView.framelessWindow()` does that, and the same call in
        // SettingsRootView does it for the settings window, which this scene
        // modifier cannot reach.
        //
        // `.windowToolbarStyle` is gone with no replacement: this window has no
        // toolbar for it to style.
        .windowStyle(.hiddenTitleBar)
        .commands { AppCommands(shortcutOverrides: settings.shortcutOverrides) }

        // One window per remote desktop; the value is the session's id. Nothing
        // opens one on its own: they are opened from a service, through the main
        // window, and a window restored from a last launch says it has ended.
        WindowGroup("Remote Desktop", for: UUID.self) { $sessionID in
            RemoteDesktopWindow(sessionID: sessionID)
                .preferredColorScheme(settings.preferredColorScheme)
                .environment(\.appThemeID, settings.appThemeID)
        }
        .defaultSize(width: 1024, height: 720)
        // Opened only by `openWindow(value:)`, so it claims no external events —
        // and a folder sent to the app from Finder or the Dock is one, which
        // `AppDelegate.application(_:open:)` answers by opening tabs.
        .handlesExternalEvents(matching: [])

        // A pane in a window of its own; the value is the pane's id. Opened by
        // the main window when a pane's pop-out button is pressed, and closed —
        // returning the pane to its tab — by closing it. See `PoppedPanes`.
        WindowGroup("Pane", for: PoppedPaneID.self) { $pane in
            PoppedPaneWindow(value: pane)
                .environmentObject(settings)
                .environmentObject(store)
                .preferredColorScheme(settings.preferredColorScheme)
                .environment(\.appThemeID, settings.appThemeID)
                .tint(settings.accentColor)
                .fontDesign(settings.uiFontDesign.design)
        }
        .defaultSize(width: 820, height: 520)
        // No system title bar: `PopOutFrame` draws the same bar the main window has.
        .windowStyle(.hiddenTitleBar)
        // As for Remote Desktop: only `openWindow(value:)` opens one.
        .handlesExternalEvents(matching: [])

        // A side panel in a window of its own; the value is the panel's raw
        // value. Opened by the main window when a panel's pop-out button is
        // pressed, and closed — returning the panel to the region — by closing
        // it. See `PoppedPanels`.
        WindowGroup("Panel", for: PoppedPanelID.self) { $panel in
            PoppedPanelWindow(value: panel)
                .environmentObject(settings)
                .environmentObject(store)
                .preferredColorScheme(settings.preferredColorScheme)
                .environment(\.appThemeID, settings.appThemeID)
                .tint(settings.accentColor)
                .fontDesign(settings.uiFontDesign.design)
        }
        .defaultSize(width: 820, height: 520)
        .windowStyle(.hiddenTitleBar)
        .handlesExternalEvents(matching: [])

        // The menu bar item, while Settings → General → Show in menu bar is on.
        MenuBarExtra(isInserted: menuBarItemInserted) {
            MenuBarPanelHost()
                .environmentObject(settings)
                .environmentObject(store)
                .environment(\.appThemeID, settings.appThemeID)
                .tint(settings.accentColor)
        } label: {
            MenuBarLabel()
        }
        .menuBarExtraStyle(.window)

        Settings {
            SettingsRootView()
                .environmentObject(settings)
                .environmentObject(store)
                .preferredColorScheme(settings.preferredColorScheme)
                .environment(\.appThemeID, settings.appThemeID)
                .tint(settings.accentColor)
                .fontDesign(settings.uiFontDesign.design)
        }
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        // The command tables take a moment to read the first time, and whatever asks
        // first waits for them: Command Studio, or Tab in the composer. Read them now,
        // off the main thread.
        DispatchQueue.global(qos: .utility).async {
            CommandSpecs.warmUp()
            _ = CommandCenterCurated.library
        }
        // NSApp exists by now, which it does not when AppSettings is first
        // constructed — so the stored choice is applied here rather than in
        // the initialiser that loads it.
        AppSettings.shared.applyAppearance()
        // After the line above, so the first icon already reflects a Light or
        // Dark choice rather than flashing the system's.
        DockIcon.shared.start()
        // The scripting API only listens when the user has enabled it.
        APIAccess.shared.startOrStop()
        // Forwards a person marked "start when iTERMiNAL opens".
        NetworkHealth.shared.startIfEnabled()
        SavedTunnelRunner.shared.startAutomatic(settings: AppSettings.shared)
        // The Automations panel's scheduled rules run from launch.
        AutomationEngine.shared.start()
        // The Services menu's "New iTERMiNAL Tab at Folder".
        FinderIntegration.shared.register()
        // Not in any shipped build: only the Screenshots workflow defines this.
        #if SCREENSHOTS
        ScreenshotMode.startIfRequested()
        #endif
    }

    // A folder dropped on the Dock icon, chosen under Open With in Finder, or
    // given to `open -a iTERMiNAL`. Each gets a tab; a file gets its folder.
    func application(_ application: NSApplication, open urls: [URL]) {
        FinderIntegration.shared.open(urls: urls)
    }

    // Secure keyboard input is held only while this is the active app.
    func applicationDidBecomeActive(_ notification: Notification) {
        SecureKeyboardEntry.shared.refresh(enabled: AppSettings.shared.secureKeyboardEntry)
    }

    func applicationDidResignActive(_ notification: Notification) {
        // Switching away is as good a moment as any to write notes down.
        WorkspaceStore.shared.flushNotes()
        SecureKeyboardEntry.shared.refresh(enabled: AppSettings.shared.secureKeyboardEntry)
    }

    /// A quit with changes in the #HEX panel that are not saved asks first; with none, it does nothing at all.
    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        let bytes = WorkspaceStore.shared.panelBytes
        // A save cut off by a quit leaves the file as it was, but also leaves its half-written copy beside it.
        if bytes.isSaving {
            let waiting = NSAlert()
            waiting.messageText = "\(bytes.fileName) is still being saved"
            waiting.informativeText = "Quit again once the #HEX panel has finished saving it."
            waiting.runModal()
            return .terminateCancel
        }
        guard bytes.isDirty else { return .terminateNow }
        let alert = NSAlert()
        alert.messageText = "Save the changes to \(bytes.fileName)?"
        alert.informativeText = "The #HEX panel has changes that are not in the file yet. If you quit without saving them, they are lost."
        alert.addButton(withTitle: "Save")
        alert.addButton(withTitle: "Don't Save")
        alert.addButton(withTitle: "Cancel")
        switch alert.runModal() {
        case .alertFirstButtonReturn:
            guard let why = bytes.saveNow() else { return .terminateNow }
            let failed = NSAlert()
            failed.messageText = "The changes were not saved"
            failed.informativeText = why
            failed.runModal()
            return .terminateCancel
        case .alertSecondButtonReturn:
            return .terminateNow
        default:
            return .terminateCancel
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        SecureKeyboardEntry.shared.release()
        LocalAPIServer.shared.stop()
        // A child `ssh -N` is not stopped by its parent exiting.
        SavedTunnelRunner.shared.stopAll()
        // Notes save on a debounce, so the last thing typed is exactly what a
        // quit would otherwise drop.
        WorkspaceStore.shared.flushNotes()
        WorkspaceStore.shared.flushChats()
        // Before the shells are stopped: the composer's has output to keep.
        WorkspaceStore.shared.finishComposerLog()
        WorkspaceStore.shared.saveNow()
        WorkspaceStore.shared.terminateAllSessions()
    }
}

struct AppCommands: Commands {
    let shortcutOverrides: [String: String]

    /// Observed so the composer item's title follows its state. A Commands
    /// body is only re-evaluated for state it actually observes; reading the
    /// singleton directly would freeze the title at whatever it said when the
    /// menu was first built.
    @ObservedObject private var settings = AppSettings.shared

    var body: some Commands {
        CommandGroup(replacing: .newItem) {
            Button("New Terminal Tab") {
                WorkspaceStore.shared.openTab()
            }
            .keyboardShortcut(settings.menuShortcut("tab.new"))
            .id(shortcutOverrides["tab.new"])

            Button("New Space") {
                WorkspaceStore.shared.newWorkspace()
            }
            .keyboardShortcut(settings.menuShortcut("workspace.new"))
            .id(shortcutOverrides["workspace.new"])
        }

        CommandGroup(after: .toolbar) {
            Button("Command Palette") {
                WorkspaceStore.shared.showCommandPalette = true
            }
            .keyboardShortcut(settings.menuShortcut("palette.open"))
            .id(shortcutOverrides["palette.open"])

            // Replaces `SidebarCommands()`, which drove the split view this
            // window no longer has. Same shortcut, so it stays where it was.
            Button(settings.railPanelOpen ? "Hide Sidebar" : "Show Sidebar") {
                withAnimation(Motion.panel) { settings.railPanelOpen.toggle() }
            }
            .keyboardShortcut(settings.menuShortcut("sidebar.toggle"))
            .id(shortcutOverrides["sidebar.toggle"])

            // The same switch as Settings → Appearance → Status → Quick
            // reference.
            Toggle("Quick Reference", isOn: $settings.showQuickReference)
        }

        // Replaces "iTERMiNAL Help", which has no help book behind it and only
        // ever showed an error.
        CommandGroup(replacing: .help) {
            Button("Keyboard Shortcuts") {
                WorkspaceStore.shared.showShortcuts()
            }
            .keyboardShortcut(settings.menuShortcut("shortcuts.open"))
            .id(shortcutOverrides["shortcuts.open"])

            // The quick reference's full list, for what is in front of the
            // focused terminal: the same as clicking its name.
            Button("Keys for the Program in Front") {
                WorkspaceStore.shared.showQuickReferenceKeys()
            }
            .keyboardShortcut(settings.menuShortcut("quickReference.keys"))
            .id(shortcutOverrides["quickReference.keys"])
        }

        CommandMenu("Terminal") {
            // Bound to the same 9...24 range the Appearance slider uses, so
            // the two can't disagree about what a legal size is.
            Button("Bigger Text") {
                settings.terminalFontSize = min(24, settings.terminalFontSize + 1)
            }
            .keyboardShortcut(settings.menuShortcut("font.bigger"))
            .id(shortcutOverrides["font.bigger"])
            .disabled(settings.terminalFontSize >= 24)

            Button("Smaller Text") {
                settings.terminalFontSize = max(9, settings.terminalFontSize - 1)
            }
            .keyboardShortcut(settings.menuShortcut("font.smaller"))
            .id(shortcutOverrides["font.smaller"])
            .disabled(settings.terminalFontSize <= 9)

            Button("Actual Size") {
                settings.terminalFontSize = 13
            }
            .keyboardShortcut(settings.menuShortcut("font.reset"))
            .id(shortcutOverrides["font.reset"])

            Divider()

            Toggle("Secure Keyboard Entry", isOn: $settings.secureKeyboardEntry)

            Button("Terminal Session History…") {
                if let session = WorkspaceStore.shared.focusedSession, !session.kind.isTool {
                    TerminalHistoryWindow.show(session)
                }
            }

            Divider()

            Button("Split Right") {
                WorkspaceStore.shared.splitFocusedPane(.horizontal, kind: .terminal)
            }
            .keyboardShortcut(settings.menuShortcut("split.right"))
            .id(shortcutOverrides["split.right"])

            Button("Split Down") {
                WorkspaceStore.shared.splitFocusedPane(.vertical, kind: .terminal)
            }
            .keyboardShortcut(settings.menuShortcut("split.down"))
            .id(shortcutOverrides["split.down"])

            Button("Split with Browser") {
                WorkspaceStore.shared.splitFocusedPane(.horizontal, kind: .browser)
            }
            .keyboardShortcut(settings.menuShortcut("split.browser"))
            .id(shortcutOverrides["split.browser"])

            Button("Split with Files") {
                WorkspaceStore.shared.splitFocusedPane(.horizontal, kind: .files)
            }

            Button("Split with \(RailItem.http.title)") {
                WorkspaceStore.shared.splitFocusedPane(.horizontal, kind: .http)
            }

            Button("Open Pane in New Window") {
                WorkspaceStore.shared.popOutFocusedPane()
            }

            Divider()

            Button("Close Pane") {
                WorkspaceStore.shared.closeFocusedPane()
            }
            .keyboardShortcut(settings.menuShortcut("pane.close"))
            .id(shortcutOverrides["pane.close"])

            // Not ⌥⌘W: File > Close All holds that, and an item that asks for a
            // key the standard menus already have is given none — this one had
            // no shortcut at all until it moved.
            Button("Close Tab") {
                WorkspaceStore.shared.closeSelectedTab()
            }
            .keyboardShortcut(settings.menuShortcut("tab.close"))
            .id(shortcutOverrides["tab.close"])
        }

        CommandMenu("Panels") {
            Button("Toggle Terminal Dock") {
                WorkspaceStore.shared.toggleBottomDock()
            }
            .keyboardShortcut(settings.menuShortcut("dock.toggle"))
            .id(shortcutOverrides["dock.toggle"])

            Divider()

            Button("Toggle Browser Panel") {
                WorkspaceStore.shared.togglePanel(.browser)
            }
            .keyboardShortcut(settings.menuShortcut("panel.browser"))
            .id(shortcutOverrides["panel.browser"])

            Button("Toggle Files Panel") {
                WorkspaceStore.shared.togglePanel(.files)
            }
            .keyboardShortcut(settings.menuShortcut("panel.files"))
            .id(shortcutOverrides["panel.files"])

            Button("Toggle Notes Panel") {
                WorkspaceStore.shared.togglePanel(.notes)
            }
            .keyboardShortcut(settings.menuShortcut("panel.notes"))
            .id(shortcutOverrides["panel.notes"])

            Button("Toggle \(RailItem.http.title) Panel") {
                WorkspaceStore.shared.togglePanel(.http)
            }
            .keyboardShortcut(settings.menuShortcut("panel.http"))
            .id(shortcutOverrides["panel.http"])

            Button("Toggle \(RailItem.bytes.title) Panel") {
                WorkspaceStore.shared.togglePanel(.bytes)
            }
            .keyboardShortcut(settings.menuShortcut("panel.bytes"))
            .id(shortcutOverrides["panel.bytes"])

            Button("Toggle \(RailItem.byteTools.title) Panel") {
                WorkspaceStore.shared.togglePanel(.byteTools)
            }
            .keyboardShortcut(settings.menuShortcut("panel.byteTools"))
            .id(shortcutOverrides["panel.byteTools"])

            Divider()

            // Opening either starts it; closing it ends the process.
            Button("Toggle superfile") {
                WorkspaceStore.shared.togglePanel(.superfile)
            }
            .keyboardShortcut(settings.menuShortcut("tool.superfile"))
            .id(shortcutOverrides["tool.superfile"])

            Button("Toggle btop") {
                WorkspaceStore.shared.togglePanel(.btop)
            }
            .keyboardShortcut(settings.menuShortcut("tool.btop"))
            .id(shortcutOverrides["tool.btop"])

            // The same two across the whole content area: the panels menu's
            // "full view". Shift is the only difference from the toggles above.
            Button("superfile in Full View") {
                WorkspaceStore.shared.openPanelExpanded(.superfile)
            }
            .keyboardShortcut(settings.menuShortcut("tool.superfile.full"))
            .id(shortcutOverrides["tool.superfile.full"])

            Button("btop in Full View") {
                WorkspaceStore.shared.openPanelExpanded(.btop)
            }
            .keyboardShortcut(settings.menuShortcut("tool.btop.full"))
            .id(shortcutOverrides["tool.btop.full"])

            Divider()

            Button("Focus Composer") {
                WorkspaceStore.shared.focusComposer()
            }
            .keyboardShortcut(settings.menuShortcut("composer.focus"))
            .id(shortcutOverrides["composer.focus"])

            Button(settings.composerCollapsed ? "Expand Composer" : "Minimise Composer") {
                withAnimation(Motion.panel) {
                    settings.composerCollapsed.toggle()
                }
            }
            .keyboardShortcut(settings.menuShortcut("composer.collapse"))
            .id(shortcutOverrides["composer.collapse"])

            Divider()

            // About what the composer's terminal last printed. Both ask first
            // when output sharing is off, and neither runs anything.
            Button("Explain Last Output") {
                WorkspaceStore.shared.requestComposerHelp(.explain)
            }
            .keyboardShortcut(settings.menuShortcut("composer.explain"))
            .id(shortcutOverrides["composer.explain"])

            Button("Suggest a Fix") {
                WorkspaceStore.shared.requestComposerHelp(.fix)
            }
            .keyboardShortcut(settings.menuShortcut("composer.fix"))
            .id(shortcutOverrides["composer.fix"])

            Divider()

            Button("Task Manager") {
                WorkspaceStore.shared.togglePanel(.tasks)
            }
            .keyboardShortcut(settings.menuShortcut("tasks.open"))
            .id(shortcutOverrides["tasks.open"])
        }
    }
}
