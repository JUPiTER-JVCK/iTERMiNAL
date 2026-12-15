import SwiftUI

/// Port Reference: a static catalog lookup. Nothing is scanned or checked.
struct PortReferenceDetail: View {
    @State private var query = ""

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 8) {
                TextField("Find a port or service", text: $query)
                Text("Common assignments are inferred from the port number. Several services can use the same port. This is a reference, not a scan: nothing is checked on this Mac or the network.")
                    .font(.caption).foregroundStyle(.secondary)
                let entries = PortCatalog.reference(matching: query)
                if entries.isEmpty { Text("No catalog entries match.").foregroundStyle(.secondary) }
                ForEach(entries) { entry in
                    VStack(alignment: .leading, spacing: 2) {
                        Text("\(entry.port) · \(entry.service.name)").font(.subheadline.bold())
                        Text(entry.service.summary).font(.callout)
                        Text(PortCatalog.range(of: entry.port)).font(.caption).foregroundStyle(.secondary)
                    }
                    Divider()
                }
            }
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}
