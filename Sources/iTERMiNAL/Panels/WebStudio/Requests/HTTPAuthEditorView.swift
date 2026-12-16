import SwiftUI

/// The Authorization section of the request editor.
///
/// It has no field for a credential. It chooses a scheme and **picks** secret
/// variables of the pane's collection by name; their values are made, kept in the
/// Keychain and given their hosts in the environment editor. Nothing here sends a
/// request, reads the Keychain or changes a header row: the header is generated
/// when a request is prepared (`HTTPAuth.prepare`).
struct HTTPAuthEditorView: View {
    @ObservedObject var model: HTTPClientModel
    @ObservedObject private var collections = HTTPCollections.shared
    let theme: Theme

    private var environment: String? {
        model.collectionID.flatMap { collections.environment(for: $0) }
    }

    /// Variables the environment marks secret: the only ones offered for a
    /// credential, because only they have a host list.
    private var secretNames: [String] {
        guard let id = model.collectionID, let environment else { return [] }
        return (collections.secrets[id]?[environment] ?? [:]).keys.sorted()
    }

    /// Every variable of the environment, for a user name, which need not be secret.
    private var variableNames: [String] {
        guard let id = model.collectionID, let environment, let collection = collections.collection(id) else { return secretNames }
        let plain = Array((collection.environments?.values(for: environment) ?? [:]).keys)
        return Array(Set(plain + secretNames)).sorted()
    }

    private var conflicts: [HTTPAuth.Conflict] {
        model.auth.conflicts(headers: model.headerFields, url: model.urlText)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Authorization")
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(theme.textSecondary)
                .accessibilityAddTraits(.isHeader)

            Picker("Authorization scheme", selection: $model.auth.kind) {
                ForEach(HTTPAuth.Kind.allCases) { Text($0.title).tag($0) }
            }
            .labelsHidden()
            .fixedSize()
            .accessibilityLabel("Authorization scheme")
            .help("Adds a header when the request is sent. No credential is typed or stored here.")

            if model.auth.isActive {
                if model.collectionID == nil {
                    note("Authorization reads a secret variable from a collection's environment. Choose a collection in the toolbar; nothing is added until then.", symbol: "info.circle")
                } else if environment == nil || secretNames.isEmpty {
                    note(environment == nil
                         ? "Choose an environment in the toolbar."
                         : "This environment has no secret variables yet. Add one in the toolbar's environment menu ▸ Edit Environments…, mark it secret and give it the hosts it may go to.",
                         symbol: "info.circle")
                }
                fields
                if let reason = model.auth.incompleteReason {
                    note(reason, symbol: "exclamationmark.circle")
                } else {
                    Text(model.auth.summary)
                        .font(.system(size: 11, design: .monospaced))
                        .foregroundStyle(theme.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                        .textSelection(.enabled)
                        .accessibilityLabel(model.auth.summary)
                }
                hosts
                ForEach(Array(conflicts.enumerated()), id: \.offset) { _, conflict in
                    conflictRow(conflict)
                }
            }
        }
        .padding(.horizontal, PanelMetrics.inset)
        .padding(.vertical, 8)
    }

    @ViewBuilder private var fields: some View {
        switch model.auth.kind {
        case .none:
            EmptyView()
        case .basic:
            variablePicker("User name variable", selection: $model.auth.username, names: variableNames)
            variablePicker("Password variable (secret)", selection: $model.auth.secret, names: secretNames)
        case .bearer:
            variablePicker("Token variable (secret)", selection: $model.auth.secret, names: secretNames)
        case .apiKey:
            HStack(spacing: 6) {
                Text("Header")
                    .font(.system(size: 11))
                    .foregroundStyle(theme.textSecondary)
                TextField("X-API-Key", text: $model.auth.headerName)
                    .textFieldStyle(.plain)
                    .font(.system(size: 12, design: .monospaced))
                    .accessibilityLabel("API key header name")
            }
            variablePicker("Key variable (secret)", selection: $model.auth.secret, names: secretNames)
        }
    }

    private func variablePicker(_ title: String, selection: Binding<String>, names: [String]) -> some View {
        // A name that is saved but no longer in the environment stays listed, marked, so it is
        // seen rather than silently dropped.
        let missing = !selection.wrappedValue.isEmpty && !names.contains(selection.wrappedValue)
        return HStack(spacing: 6) {
            Text(title)
                .font(.system(size: 11))
                .foregroundStyle(theme.textSecondary)
            Picker(title, selection: selection) {
                Text("Choose…").tag("")
                if missing { Text("\(selection.wrappedValue) (not in this environment)").tag(selection.wrappedValue) }
                ForEach(names, id: \.self) { Text($0).tag($0) }
            }
            .labelsHidden()
            .fixedSize()
            .accessibilityLabel(title)
        }
    }

    /// Where each chosen secret may go, so the restriction is visible before a send.
    @ViewBuilder private var hosts: some View {
        if let id = model.collectionID, let environment {
            let chosen = [model.auth.secret].filter { !$0.isEmpty }
            ForEach(chosen, id: \.self) { name in
                if let allowed = collections.secretHosts(id, environment, name) {
                    Text(allowed.isEmpty
                         ? "{{\(name)}} has no host yet. Add one in the environment, or this request is refused."
                         : "{{\(name)}} is sent only to \(allowed.joined(separator: ", ")). Redirects to another host, scheme or port are not followed.")
                        .font(.system(size: 11))
                        .foregroundStyle(theme.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                } else {
                    note("{{\(name)}} is not a secret in this environment, so it can't be used here.", symbol: "exclamationmark.triangle")
                }
            }
        }
    }

    private func conflictRow(_ conflict: HTTPAuth.Conflict) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            note("This request already has \(conflict). It is not changed, and nothing is sent until you remove it or choose No Auth.",
                 symbol: "exclamationmark.triangle")
            Button("Use No Auth") { model.auth = HTTPAuth() }
                .controlSize(.small)
                .accessibilityLabel("Use No Auth to resolve the conflict")
        }
    }

    private func note(_ text: String, symbol: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 4) {
            Image(systemName: symbol).accessibilityHidden(true)
            Text(text).fixedSize(horizontal: false, vertical: true)
        }
        .font(.system(size: 11))
        .foregroundStyle(theme.textSecondary)
        .accessibilityElement(children: .combine)
    }
}
