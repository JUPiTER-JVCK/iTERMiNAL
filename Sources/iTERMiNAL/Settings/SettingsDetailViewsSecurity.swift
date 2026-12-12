import SwiftUI
import AppKit

/// The local scripting API's controls, plus a plain statement of what the app
/// does and doesn't do with the user's data.
struct SecuritySettingsView: View {
    @EnvironmentObject private var settings: AppSettings
    @ObservedObject private var access = APIAccess.shared
    @ObservedObject private var workspaces = WorkspaceStore.shared
    @State private var grantLabel = ""
    @State private var grantWorkspace: UUID?
    @State private var grantCommands: Set<String> = []
    @State private var grantHours = 24
    @State private var activityQuery = ""
    @State private var activityDecision = "All"
    @State private var grantMessage: String?
    @State private var installMessage: String?
    @State private var tokenMessage: String?

    var body: some View {
        Form {
            Section("Local scripting API") {
                Toggle("Enable local API", isOn: $settings.localAPIEnabled)
                    .disabled(settings.apiEmergencyStopped)
                if settings.apiEmergencyStopped {
                    Text(access.stopReport ?? "Emergency stop is active. API and automation rules are paused.")
                    Button("Resume API and Automations") { access.resumeAfterStop() }
                } else {
                    Button("Emergency Stop", role: .destructive) { access.emergencyStop() }
                    Text("Closes API clients and pauses automation rules. Operations already dispatched can continue.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                if let status = access.status {
                    Text(status).font(.subheadline).foregroundStyle(.secondary)
                }
                Text("Lets scripts, the iterminalctl command, and AI agents drive this app over a Unix socket. It can type into live shells, so it stays off until you turn it on.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)

                if settings.localAPIEnabled {
                    Toggle("Allow sending input to terminals", isOn: $settings.apiAllowTerminalInput)
                    Toggle("Allow controlling the browser pane", isOn: $settings.apiAllowBrowserControl)
                    Toggle("Allow full access with the shared token", isOn: $settings.apiAllowSharedControl)
                    Toggle("Write shared token file for older clients", isOn: $settings.apiWriteTokenMirror)
                    Text("Client credentials live in Keychain. The shared token can check app status by default. Full shared access grants all commands subject to the terminal, browser and host switches. The optional token file is readable by processes running as your macOS user.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)

                    LabeledContent("Socket") {
                        Text(LocalAPIServer.shared.socketPath)
                            .font(.system(size: 11, design: .monospaced))
                            .textSelection(.enabled)
                            .lineLimit(1)
                            .truncationMode(.head)
                    }

                    HStack {
                        Button("Copy Token") {
                            // A nil token means the keychain refused or the
                            // RNG failed; say so rather than copying nothing.
                            guard let token = access.sharedToken() else {
                                tokenMessage = "The shared token is unavailable. Check Keychain access."
                                return
                            }
                            NSPasteboard.general.clearContents()
                            NSPasteboard.general.setString(token, forType: .string)
                            tokenMessage = "Token copied to the clipboard."
                        }
                        Button("Regenerate Token") {
                            tokenMessage = access.regenerateShared()
                                ? "New shared token saved. Clients using the previous shared token were disconnected."
                                : "Couldn't save a new token in Keychain."
                        }
                    }

                    if let tokenMessage {
                        Text(tokenMessage)
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                }
            }

            if settings.localAPIEnabled {
                Section("Command line tool") {
                    Button("Install iterminalctl…") { installCLI() }
                    if let installMessage {
                        Text(installMessage)
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    } else {
                        Text("Copies the bundled iterminalctl into ~/.local/bin.")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                }
            }

            if settings.localAPIEnabled {
                clientSettings
            }

            Section("API activity") {
                Text("The last 500 outcomes for this app session. Entries contain time, client label, command name and decision.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                TextField("Search activity", text: $activityQuery)
                Picker("Decision", selection: $activityDecision) {
                    ForEach(["All", "Allowed", "Failed", "Denied", "Unauthorized", "Malformed"], id: \.self) { Text($0) }
                }
                let entries = access.activity.reversed().filter {
                    $0.matches(activityQuery) && (activityDecision == "All" || $0.decision == activityDecision)
                }
                if entries.isEmpty {
                    Text("No matching activity.").foregroundStyle(.secondary)
                }
                ForEach(entries) { entry in
                    LabeledContent("\(entry.command) · \(entry.decision)") {
                        Text("\(entry.client) · \(entry.time.formatted(date: .omitted, time: .standard))")
                    }
                }
                Button("Clear Activity") { access.clearActivity() }.disabled(access.activity.isEmpty)
            }

            Section("Keyboard") {
                Toggle("Secure Keyboard Entry", isOn: $settings.secureKeyboardEntry)
                Text("While iTERMiNAL is the active app, macOS keeps other apps from reading what you type in it — the protection a password field gets. It is released when you switch to another app and when you quit. While it is on, tools that watch the keyboard, such as text expanders and some window-management and accessibility utilities, cannot see keystrokes made here.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }

            Section("How your data is handled") {
                Text("""
                • The API socket is created with owner-only permissions inside a private folder, and every request must present a token kept in your keychain.
                • Keychain holds client credentials. The optional shared token file supports older clients.
                • SSH authentication is delegated to the system; this app cannot prompt for or store a password.
                • App Transport Security stays enabled; only the embedded web view may load plain HTTP, so you can preview a local dev server.
                • A terminal can't run inside the macOS sandbox — it exists to launch your programs — so capabilities are narrowed individually instead.
                """)
                .font(.subheadline)
                .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
    }

    private var clientSettings: some View {
        Section("Client grants") {
            Text("Select the commands this client needs. A workspace grant limits which iTERMiNAL resources the API can address. Programs running inside a granted terminal retain their normal macOS permissions.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
            TextField("Client label", text: $grantLabel)
            Picker("Workspace", selection: $grantWorkspace) {
                Text("All workspaces").tag(UUID?.none)
                ForEach(workspaces.workspaces) { workspace in
                    Text(workspace.name).tag(Optional(workspace.id))
                }
            }
            .onChange(of: grantWorkspace) { _, value in
                if value != nil { grantCommands.subtract(APIAccessPolicy.globalOnly) }
            }
            Picker("Expires in", selection: $grantHours) {
                Text("1 hour").tag(1)
                Text("24 hours").tag(24)
                Text("7 days").tag(168)
                Text("30 days").tag(720)
            }
            Menu(grantCommands.isEmpty ? "Select allowed commands" : "\(grantCommands.count) commands selected") {
                ForEach(APIRouter.commands, id: \.self) { command in
                    Toggle(command, isOn: Binding(
                        get: { grantCommands.contains(command) },
                        set: { enabled in
                            if enabled { grantCommands.insert(command) } else { grantCommands.remove(command) }
                        }
                    ))
                    .disabled(grantWorkspace != nil && APIAccessPolicy.globalOnly.contains(command))
                }
            }
            Text("A subscription can include activity such as terminal titles, directories and browser URLs in its scope.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
            Button("Create Client Grant") {
                guard let grant = access.issue(label: grantLabel, commands: grantCommands,
                                               workspace: grantWorkspace, lifetime: Double(grantHours) * 3600) else {
                    grantMessage = "Could not create a grant. Check the label, selected commands, grant limit and Keychain access."
                    return
                }
                grantMessage = "Client created. Use --client \(grant.id.uuidString) with iterminalctl."
                grantLabel = ""
                grantCommands.removeAll()
            }
            .disabled(settings.apiEmergencyStopped || grantLabel.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || grantCommands.isEmpty)
            if let grantMessage { Text(grantMessage).textSelection(.enabled) }

            ForEach(access.grants) { grant in
                VStack(alignment: .leading, spacing: 4) {
                    Text(grant.label).font(.headline)
                    Text(grant.commands.sorted().joined(separator: ", "))
                        .foregroundStyle(.secondary)
                    let scope = grant.workspace.flatMap { id in workspaces.workspaces.first { $0.id == id }?.name }
                    let active = access.clients.values.filter { $0.identity == .client(grant.id) }
                    Text("\(scope ?? (grant.workspace == nil ? "All workspaces" : "Workspace unavailable")) · Expires \(grant.expiresAt.formatted())")
                    Text("\(active.count) active connection(s)" + (active.map(\.lastUse).max().map { " · Last use " + $0.formatted() } ?? ""))
                        .foregroundStyle(.secondary)
                    HStack {
                        Button("Copy Client ID") { copy(grant.id.uuidString) }
                        Button("Copy Client Token") {
                            if let token = KeychainStore.get(KeychainStore.apiClientAccount(grant.id)) {
                                copy(token)
                            } else {
                                grantMessage = "macOS did not provide the client credential from Keychain."
                            }
                        }
                        Button("Revoke", role: .destructive) { access.revoke(grant.id) }
                    }
                }
            }

            let shared = access.clients.values.filter { $0.identity == .shared }
            LabeledContent("Shared token", value: "\(shared.count) active connection(s)" +
                           (shared.map(\.lastUse).max().map { " · Last use " + $0.formatted() } ?? ""))
            if !shared.isEmpty {
                Text(access.commands(for: .shared).sorted().joined(separator: ", "))
                    .foregroundStyle(.secondary)
            }
        }
    }

    private func copy(_ value: String) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(value, forType: .string)
    }

    private func installCLI() {
        guard let source = Bundle.main.url(forResource: "iterminalctl", withExtension: nil) else {
            installMessage = "The bundled tool wasn't found in the app bundle."
            return
        }
        let destinationDirectory = URL(fileURLWithPath: NSHomeDirectory())
            .appendingPathComponent(".local/bin", isDirectory: true)
        let destination = destinationDirectory.appendingPathComponent("iterminalctl")
        do {
            try FileManager.default.createDirectory(at: destinationDirectory, withIntermediateDirectories: true)
            if FileManager.default.fileExists(atPath: destination.path) {
                try FileManager.default.removeItem(at: destination)
            }
            try FileManager.default.copyItem(at: source, to: destination)
            try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: destination.path)
            installMessage = "Installed to \(destination.path). Add ~/.local/bin to your PATH if it isn't already."
        } catch {
            installMessage = "Install failed: \(error.localizedDescription)"
        }
    }
}
