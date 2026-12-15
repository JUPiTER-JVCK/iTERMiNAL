import SwiftUI

// Phase 3 stub: replaced by its worker. The initializer is the contract with NetworkShellView.
struct LocalSnapshotDetail: View {
    @ObservedObject var model: NetworkInspectorModel
    let destination: NetworkDestination
    @Binding var neighborTable: NeighborTable

    var body: some View { Text(destination.title) }
}
