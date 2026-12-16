import SwiftUI

/// IP Calculator: the address tool from the byte tools, unchanged.
struct IPCalculatorDetail: View {
    @ObservedObject var model: ByteToolsModel
    @EnvironmentObject private var settings: AppSettings
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.appThemeID) private var appThemeID

    var body: some View {
        let theme = Theme.current(for: colorScheme, themeID: appThemeID)
        ScrollView {
            IPAddressToolView(model: model,
                              ui: BTStyle(theme: theme, accent: settings.accentColor, input: theme.surface))
                .padding(12)
        }
        .background(theme.background)
        .accessibilityLabel("IP Calculator")
    }
}
