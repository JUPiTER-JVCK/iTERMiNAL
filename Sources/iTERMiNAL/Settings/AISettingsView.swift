import SwiftUI

/// Settings → AI: OpenAI-compatible endpoint, model, keychain-backed API key,
/// and which bits of terminal context travel with a prompt.
struct AISettingsView: View {
    @EnvironmentObject private var settings: AppSettings

    @EnvironmentObject private var store: WorkspaceStore

    @State private var providerPreset: AssistantProvider = .openai

    var body: some View {
        Form {
            Section("App default provider") {
                // The setter, not an onChange, does the work: only a pick made
                // here rewrites the address and model. Syncing the picker to a
                // URL that was loaded or edited must not touch either.
                Picker("Preset", selection: Binding(
                    get: { providerPreset },
                    set: { choose($0) }
                )) {
                    ForEach(AssistantProvider.allCases) { preset in
                        Text(preset.label).tag(preset)
                    }
                }

                TextField("Base URL", text: $settings.assistantBaseURL)
                    .disabled(providerPreset != .custom && providerPreset.baseURL != nil)
                    .onChange(of: settings.assistantBaseURL) { _, newValue in
                        // Keep the preset in sync when the URL was edited
                        // elsewhere or loaded from preferences.
                        providerPreset = AssistantProvider.matching(baseURL: newValue)
                    }

                TextField("Model", text: $settings.assistantModel)

                if let workspace = store.currentWorkspace,
                   (try? settings.assistantWorkspacePolicy(for: workspace.id)) == nil,
                   let endpoint = try? AssistantEndpoint(settings.assistantBaseURL),
                   LocalModels.listURL(baseURL: settings.assistantBaseURL) != nil {
                    AssistantModelPicker(workspaceID: workspace.id, endpoint: endpoint) { name in
                        guard store.currentWorkspace?.id == workspace.id,
                              (try? settings.assistantWorkspacePolicy(for: workspace.id)) == nil,
                              (try? AssistantEndpoint(settings.assistantBaseURL)) == endpoint else { return }
                        settings.assistantModel = name
                    }
                    .id(endpoint.baseURL.absoluteString + workspace.id.uuidString)
                }
                Text("OpenAI-compatible chat completions at `{base}/chat/completions`. Point the base URL at Ollama or any compatible proxy for local models.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)

                if providerPreset == .claude {
                    Text("Claude is reached through Anthropic's OpenAI-compatible endpoint, with an API key from the Claude Console — a Claude.ai account login is not used. Anthropic describes that endpoint as meant for testing and comparison rather than long-term use.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                    if let keysPage = providerPreset.keysPage {
                        Link("Get an API key in the Claude Console", destination: keysPage)
                            .font(.caption)
                    }
                }
            }

            if let endpoint = try? AssistantEndpoint(settings.assistantBaseURL) {
                AssistantCredentialFields(title: "App default API key", endpoint: endpoint)
                    .id(endpoint.baseURL)
            }
            if let workspace = store.currentWorkspace {
                WorkspaceAISettingsView(workspace: workspace)
                    .id(workspace.id)
            }

            Section("Context") {
                Toggle("Include working directory", isOn: $settings.assistantIncludeCwd)
                Toggle("Include git branch", isOn: $settings.assistantIncludeGitBranch)
                Toggle("Include space name", isOn: $settings.assistantIncludeWorkspace)
                Toggle("Include recent terminal output", isOn: $settings.assistantIncludeRecentOutput)
                Text("Only the fields switched on above are sent with a prompt, and full scrollback never is — only what is on screen, trimmed to the last 6,000 characters. Explain and Fix it ask first when this is off.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                if settings.assistantIncludeRecentOutput {
                    Text("Control sequences are stripped and values that look like API keys, tokens, passwords, private keys and URL credentials are masked before output is sent. That is best effort: a secret in a form it doesn't recognise — an env dump with an unusual name, say — still goes.")
                        .font(.caption)
                        .foregroundStyle(.orange)
                }
            }

            Section("Error help") {
                Toggle("Offer Explain / Fix it after a command prints an error", isOn: $settings.assistantOfferErrorHelp)
                Text("When a command you run from the composer prints something that reads like an error, a row offers Explain and Fix it. Spotting it happens on this Mac, from the terminal's text; nothing is sent until you press one. From the offer, the command and only the new text that appeared after it are sent; from the Terminal menu, what is on screen and the command last sent from the composer if it is still there. If \"Include recent terminal output\" is off, you're asked each time and shown what would go. A suggested command is only ever put in the input for you to review.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }

            Section("Asking from the HTTP client and Command Studio") {
                Text("In the HTTP client's Extract tab, Ask… sends the text of the page you have in hand, its address and title, and what you asked for, to the same endpoint — after a sheet that says where it goes and can show every character. Keys and passwords are masked first (best effort, and nothing else is, so don't send a private page), the text is cut at 12,000 characters, and the answer comes back as a table of text that is only ever shown: nothing in it is run, opened or fetched.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)

                Text("In Command Studio, Ask AI sends what you typed in its search field and the 40 commands Command Studio found closest, one line each, to the same endpoint — after a sheet that says where it goes and can show every character. Keys and passwords in what you typed are masked first, nothing from your terminal is included, and the assistant is asked to choose among those commands, not to write one: its answer is only ever shown, and nothing in it is run.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }

            Section("Privacy") {
                Text("Review each outgoing AI request before sending. The review shows the workspace’s resolved provider, model, endpoint and sanitized messages. Suggested commands are inserted only when you choose to insert them.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
        .onAppear {
            providerPreset = AssistantProvider.matching(baseURL: settings.assistantBaseURL)
        }
    }

    /// Selecting a preset sets the app defaults for workspaces that inherit them.
    private func choose(_ provider: AssistantProvider) {
        providerPreset = provider
        if let url = provider.baseURL {
            settings.assistantBaseURL = url
        }
        if let model = provider.model(afterSwitchingFrom: settings.assistantModel) {
            settings.assistantModel = model
        }
    }
}
