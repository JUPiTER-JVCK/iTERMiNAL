import SwiftUI

/// The Network list's column. When it folds into a menu is `PanelFit.networkMenu`.
enum NetworkNavigatorLayout {
    /// The list's width when it stands beside the page.
    static let columnWidth: CGFloat = 176
}

/// The Network tools as one grouped list: one selection, each tool its own page.
struct NetworkNavigator: View {
    @Binding var selection: NetworkDestination

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.appThemeID) private var appThemeID
    @EnvironmentObject private var settings: AppSettings

    var body: some View {
        let theme = Theme.current(for: colorScheme, themeID: appThemeID)
        List(selection: Binding<NetworkDestination?>(get: { selection },
                                                    set: { if let new = $0, new != selection { selection = new } })) {
            ForEach(NetworkDestination.Group.allCases, id: \.self) { group in
                Section {
                    ForEach(NetworkDestination.destinations(in: group), id: \.self) { destination in
                        Text(destination.title)
                            .font(.system(size: 13, weight: selection == destination ? .semibold : .regular))
                            .foregroundStyle(theme.textPrimary)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .overlay(alignment: .trailing) {
                                if selection == destination {
                                    Capsule().fill(settings.accentColor)
                                        .frame(width: 3, height: 13)
                                        .accessibilityHidden(true)
                                }
                            }
                            .tag(destination)
                    }
                } header: {
                    Text(group.title)
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(theme.textSecondary)
                }
            }
        }
        .listStyle(.sidebar)
        .scrollContentBackground(.hidden)
        .tint(settings.accentColor)
        .accessibilityLabel("Network tools")
    }
}

/// The same list as a menu, for a narrow pane. It names the page on show.
struct NetworkNavigatorMenu: View {
    @Binding var selection: NetworkDestination
    var compact = false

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
            Text(compact ? selection.title : "\(selection.group.title) › \(selection.title)")
                .lineLimit(1)
        }
        .accessibilityLabel("Network tool")
        .accessibilityValue("\(selection.title), \(selection.group.title)")
    }
}
