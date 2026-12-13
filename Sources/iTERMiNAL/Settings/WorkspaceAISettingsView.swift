import SwiftUI

struct WorkspaceAISettingsView: View {
    @EnvironmentObject private var settings: AppSettings
    let workspace: Workspace

    private enum Mode: String, CaseIterable, Identifiable {
        case inherited = "App default"
        case override = "Workspace provider"
        case local = "Local-only AI"
        var id: Self { self }
    }

    @State private var mode: Mode = .inherited
    @State private var baseURL = ""
    @State private var model = ""
    @State private var status: String?

    private var saved: AssistantWorkspacePolicy? { try? settings.assistantWorkspacePolicy(for: workspace.id) }
    private var savedMode: Mode {
        guard let saved else { return .inherited }
        return saved.localOnly ? .local : .override
    }
    private var draft: AssistantWorkspacePolicy {
        AssistantWorkspacePolicy(baseURL: baseURL, model: model, localOnly: mode == .local)
    }
    private var changed: Bool {
        if mode == .inherited { return savedMode != .inherited }
        return saved != draft
    }

    var body: some View {
        Group {
            sections
        }
        .onAppear { load() }
        .onChange(of: mode) { _, mode in
            status = nil
            if mode == .local, (try? AssistantEndpoint(baseURL))?.isLoopbackLiteral != true {
                baseURL = "http://127.0.0.1:11434/v1"
                model = ""
            }
        }
    }

    @ViewBuilder
    private var sections: some View {
        Section("AI in \(workspace.name)") {
            LabeledContent("Active policy", value: savedMode.rawValue)
            if saved?.requiresEndpointApproval == true {
                Text("AI is paused for this imported workspace. Review its policy and approve the endpoint to continue.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
            Picker("Workspace policy", selection: $mode) {
                ForEach(Mode.allCases) { Text($0.rawValue).tag($0) }
            }
            if mode != .inherited {
                TextField("Workspace base URL", text: $baseURL)
                TextField("Workspace model", text: $model)
            }
            if mode == .local {
                Text("Approve a loopback address at 127.0.0.1 or [::1]. This limits iTERMiNAL’s AI connections. A local server can forward requests, and SSH, HTTP and shell processes still work.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
            Button(mode == .local ? "Approve Local Endpoint" : "Save Workspace Policy") { save() }
                .disabled(!changed)
            if let status { Text(status).font(.callout).foregroundStyle(.secondary) }
            if let usage = settings.assistantLastUsage[workspace.id] {
                if let input = usage.inputTokens {
                    LabeledContent("Last request input tokens", value: input.formatted())
                }
                if let output = usage.outputTokens {
                    LabeledContent("Last request output tokens", value: output.formatted())
                }
            }
        }

        if let saved,
           let endpoint = try? saved.access().route.endpoint {
            if endpoint.isLoopback {
                Section("Workspace models") {
                    AssistantModelPicker(workspaceID: workspace.id, endpoint: endpoint) { name in
                        guard var current = try? settings.assistantWorkspacePolicy(for: workspace.id),
                              current == saved, !changed else { return }
                        current.model = name
                        do {
                            try settings.setAssistantWorkspacePolicy(current, for: workspace.id)
                            model = name
                        } catch {
                            status = error.localizedDescription
                        }
                    }
                    .id(saved)
                    .disabled(changed)
                }
            }
            AssistantCredentialFields(title: "Workspace API key", endpoint: endpoint)
                .id(endpoint.baseURL)
        }
    }

    private func load() {
        mode = savedMode
        baseURL = saved?.baseURL ?? settings.assistantBaseURL
        model = saved?.model ?? settings.assistantModel
        if mode == .local, baseURL.isEmpty {
            baseURL = "http://127.0.0.1:11434/v1"
        }
    }

    private func save() {
        do {
            if mode == .inherited {
                try settings.setAssistantWorkspacePolicy(nil, for: workspace.id)
            } else {
                let route = try draft.access().route
                let approved = AssistantWorkspacePolicy(
                    baseURL: route.endpoint.baseURL.absoluteString, model: route.model, localOnly: mode == .local
                )
                try settings.setAssistantWorkspacePolicy(approved, for: workspace.id)
            }
            load()
            status = "Workspace policy saved."
        } catch {
            status = error.localizedDescription
        }
    }
}

struct AssistantModelPicker: View {
    @EnvironmentObject private var store: WorkspaceStore
    let workspaceID: UUID
    let endpoint: AssistantEndpoint
    let choose: (String) -> Void
    @State private var models: [String] = []
    @State private var note: String?
    @State private var loading = false

    var body: some View {
        HStack {
            Button("List Models") { load() }.disabled(loading)
            if !models.isEmpty {
                Menu("Choose…") {
                    ForEach(models, id: \.self) { name in Button(name) { choose(name) } }
                }
                .fixedSize()
            }
        }
        if let note { Text(note).font(.callout).foregroundStyle(.secondary) }
    }

    private func load() {
        loading = true
        note = nil
        models = []
        let service = AssistantServiceProvider.service(for: workspaceID, in: store)
        Task {
            defer { loading = false }
            do {
                models = try await service.listModels(at: endpoint)
                if models.isEmpty { note = "The endpoint listed no models." }
            } catch {
                note = error.localizedDescription
            }
        }
    }
}

struct AssistantCredentialFields: View {
    let title: String
    let endpoint: AssistantEndpoint
    @State private var draft = ""
    @State private var note: String?
    @State private var hasSavedKey = false
    @State private var hasLegacyKey = false
    @State private var confirmsMigration = false

    private var legacyAccount: String {
        AssistantDestination.keyAccount(forBaseURL: endpoint.baseURL.absoluteString)
    }

    var body: some View {
        Section(title) {
            LabeledContent("Endpoint", value: endpoint.baseURL.absoluteString)
            SecureField("API key", text: $draft)
            HStack {
                Button("Save Key") { save(draft) }
                    .disabled(draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                Button("Clear Key", role: .destructive) { clear() }
                    .disabled(!hasSavedKey)
                if !hasSavedKey && hasLegacyKey {
                    Button("Use Previously Saved Key…") { confirmsMigration = true }
                }
            }
            Text(note ?? (hasSavedKey ? "Key saved for this endpoint." : "Keys are stored in Keychain and scoped to this endpoint."))
                .font(.callout)
                .foregroundStyle(.secondary)
            if !hasSavedKey && !endpoint.isLoopback {
                Text("After upgrading, save a key here or confirm the previously saved key belongs to this endpoint.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
        }
        .onAppear { refresh() }
        .confirmationDialog("Use the previously saved key for this endpoint?", isPresented: $confirmsMigration, titleVisibility: .visible) {
            Button("Use Key") {
                guard let legacy = KeychainStore.get(legacyAccount) else {
                    note = "The previous key could not be read."
                    return
                }
                save(legacy)
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Confirm that the key belongs to \(endpoint.baseURL.absoluteString).")
        }
    }

    private func refresh() {
        hasSavedKey = KeychainStore.get(endpoint.credentialAccount, allowInteraction: false)?.isEmpty == false
        hasLegacyKey = KeychainStore.get(legacyAccount, allowInteraction: false)?.isEmpty == false
    }

    private func save(_ value: String) {
        let key = value.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !key.isEmpty else { return }
        if KeychainStore.set(key, for: endpoint.credentialAccount) {
            draft = ""
            note = "Key saved for this endpoint."
        } else {
            note = "Couldn’t save the key to Keychain."
        }
        refresh()
    }

    private func clear() {
        let deleted = KeychainStore.delete(endpoint.credentialAccount)
        draft = ""
        note = deleted ? "Key cleared for this endpoint." : "Couldn’t remove the key from Keychain."
        refresh()
    }
}
