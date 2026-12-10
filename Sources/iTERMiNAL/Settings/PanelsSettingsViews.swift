import SwiftUI

// The Panels group of the settings rail: a page for each panel that has
// settings of its own. The HTTP client's page is HTTPClientSettingsView.swift.

/// Settings → Browser.
struct BrowserSettingsView: View {
    @EnvironmentObject private var settings: AppSettings

    var body: some View {
        Form {
            Section("Homepage") {
                TextField("Homepage", text: $settings.browserHomepage)
                Text("Where the Home button goes, and the page a new browser split opens on. A new tab in the Browser panel starts empty instead.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
    }
}

/// Settings → Command Center.
struct CommandCenterSettingsView: View {
    @EnvironmentObject private var settings: AppSettings
    @ObservedObject private var commandCenter = CommandCenterStore.shared
    @AppStorage(WorkbenchModel.collapsedKey) private var workbenchCollapsed = false

    var body: some View {
        Form {
            Section("Search") {
                Picker("Read what I type as", selection: $commandCenter.mode) {
                    ForEach(CommandCenterSearchMode.allCases) { mode in
                        Text(mode.title).tag(mode)
                    }
                }
                .pickerStyle(.segmented)
                Text("Letters matches the characters in order, so \"gitcm\" finds git commit -m. Words searches by meaning, so \"undo my last commit\" works. Auto chooses from what you typed. The control beside the panel's search field changes this same setting.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            Section("Workbench") {
                Toggle("Show the Workbench", isOn: Binding(
                    get: { !workbenchCollapsed },
                    set: { workbenchCollapsed = !$0 }
                ))
                Text("The area under a program's page where you build a command and see it explained piece by piece. Sending a command to it opens it again.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            Section("Rail") {
                Toggle("Pin Command Center to the rail", isOn: Binding(
                    get: { settings.pinnedRailItems.contains(.commandCenter) },
                    set: { pinned in
                        if pinned != settings.pinnedRailItems.contains(.commandCenter) {
                            settings.toggleRailPin(.commandCenter)
                        }
                    }
                ))
                Text("Unpinned, it is still in the rail's ··· menu, the panels menu and the command palette.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            Section("Ask AI") {
                Text("Ask AI uses the assistant set up under AI. It shows you what will be sent before anything goes.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                Button("Open AI Settings") { SettingsNavigator.request(.ai) }
            }
        }
        .formStyle(.grouped)
    }
}

/// Settings → Files.
struct FilesSettingsView: View {
    @EnvironmentObject private var settings: AppSettings

    var body: some View {
        Form {
            Section("Listing") {
                Toggle("Show hidden files", isOn: $settings.showHiddenFiles)
            }
            Section("Folder") {
                Toggle("Open on the focused terminal's folder", isOn: $settings.followTerminalDirectory)
                // `WorkspaceStore.openPanel` is the one place this is read: on
                // opening, not as the terminal moves.
                Text("Opening the Files panel takes it to the folder the focused terminal is in. It stays where it is after that, and while it is browsing a saved host.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            Section("Elsewhere") {
                Text("Edit in Terminal, on a file's right-click menu, opens it in the editor chosen under General. The hosts the file browser can open over SFTP, and whether it shares a terminal tab's sign-in, are under Connections.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
    }
}
