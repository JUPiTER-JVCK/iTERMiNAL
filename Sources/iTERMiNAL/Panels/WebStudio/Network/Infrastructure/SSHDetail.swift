import SwiftUI

struct SSHDetail: View {
    @Binding var selection: UUID?
    @EnvironmentObject private var settings: AppSettings

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                VStack(alignment: .leading, spacing: 9) {
                    Picker("Saved SSH host", selection: $selection) {
                        Text("Choose a host").tag(nil as UUID?)
                        ForEach(settings.sshConnections) { Text(InfrastructureText.name($0)).tag(Optional($0.id)) }
                    }
                    if let connection = settings.sshConnections.first(where: { $0.id == selection }) {
                        ConnectionTestRow(connection: connection).id(connection)
                    } else {
                        Text("Select a saved host to run an explicit SSH file-access test.")
                            .font(.callout).foregroundStyle(.secondary)
                    }
                    ConnectionsSettingsButton()
                }
                .font(.callout)
                .textSelection(.enabled)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(12)
        }
    }
}
