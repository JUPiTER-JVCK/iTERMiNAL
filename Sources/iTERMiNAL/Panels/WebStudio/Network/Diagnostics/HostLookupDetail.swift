import SwiftUI

// Phase 3 stub: replaced by its worker. The initializer is the contract with NetworkShellView.
struct HostLookupDetail: View {
    @ObservedObject var lookup: IPLookupModel
    let lastResponse: HTTPResponseSummary?
    let showLastConnection: () -> Void
    let inspectAddress: (String) -> Void

    var body: some View { Text("Host Lookup") }
}
