import SwiftUI

/// The calculator and the tools it sends to share this pane's fields.
struct IPCalculatorDetail: View {
    @ObservedObject var model: ByteToolsModel
    @EnvironmentObject private var settings: AppSettings
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.appThemeID) private var appThemeID

    var body: some View {
        let theme = Theme.current(for: colorScheme, themeID: appThemeID)
        let tool = model.selected ?? .ipAddress
        VStack(spacing: 0) {
            if tool != .ipAddress {
                HStack(spacing: PanelMetrics.compact) {
                    Button(action: model.goHome) {
                        Label("IP Calculator", systemImage: "chevron.left")
                    }
                    .buttonStyle(PanelActionStyle())
                    .accessibilityLabel("Back to IP Calculator")
                    Text(tool.title)
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(theme.textPrimary)
                        .accessibilityAddTraits(.isHeader)
                    Spacer(minLength: 0)
                }
                .padding(.horizontal, PanelMetrics.inset)
                .padding(.vertical, PanelMetrics.compact)
                FadedDivider()
            }
            ScrollView {
                ByteToolBody(tool: tool, model: model,
                             ui: BTStyle(theme: theme, accent: settings.accentColor, input: theme.surface))
                    .padding(PanelMetrics.inset)
            }
            .id(tool)
            .accessibilityLabel(tool == .ipAddress ? "IP Calculator" : tool.title)
        }
        .background(theme.background)
    }
}
