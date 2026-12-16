import SwiftUI

/// The Network list's column. When it folds into a menu is `PanelFit.networkMenu`.
enum NetworkNavigatorLayout {
    /// The list's width when it stands beside the page.
    static let columnWidth: CGFloat = 176
}

/// The Network tools as one grouped list: one selection, each tool its own page.
struct NetworkNavigator: View {
    @Binding var selection: NetworkDestination

    var body: some View {
        List(selection: Binding<NetworkDestination?>(get: { selection },
                                                    set: { if let new = $0, new != selection { selection = new } })) {
            ForEach(NetworkDestination.Group.allCases, id: \.self) { group in
                Section(group.title) {
                    ForEach(NetworkDestination.destinations(in: group), id: \.self) { destination in
                        Text(destination.title)
                            .tag(destination)
                    }
                }
            }
        }
        .listStyle(.sidebar)
        .accessibilityLabel("Network tools")
    }
}

/// The same list as a menu, for a narrow pane. It names the page on show.
struct NetworkNavigatorMenu: View {
    @Binding var selection: NetworkDestination

    var body: some View {
        Menu {
            Picker("Network tool", selection: $selection) {
                ForEach(NetworkDestination.Group.allCases, id: \.self) { group in
                    Section(group.title) {
                        ForEach(NetworkDestination.destinations(in: group), id: \.self) { destination in
                            Text(destination.title).tag(destination)
                        }
                    }
                }
            }
            .pickerStyle(.inline)
        } label: {
            Text("\(selection.group.title) › \(selection.title)")
        }
        .fixedSize()
        .accessibilityLabel("Network tool")
        .accessibilityValue("\(selection.title), \(selection.group.title)")
    }
}
