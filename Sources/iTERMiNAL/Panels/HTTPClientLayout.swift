import SwiftUI

/// The request above its response (item 12).
///
/// Which of three shapes it takes comes from the height (`PanelFit.stack`). The
/// builder and the response stay mounted through all of them, so the draft, the
/// caret, the chosen tab and the scroll survive a resize.
struct HTTPRequestStack: View {
    @ObservedObject var model: HTTPClientModel
    /// Opens the pane's Compare Responses sheet: the one the More menu opens.
    let compareResponses: () -> Void
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.appThemeID) private var appThemeID

    private enum Side { case request, response }

    /// Which one is showing when only one fits.
    @State private var side = Side.request
    /// Edit was pressed on the summary line.
    @State private var wantsEditor = false
    @State private var editedSinceSend = false
    /// Something came back while the request was being edited.
    @State private var unseenResult = false
    /// The response held when the request went out; a cancelled one brings no other.
    @State private var responseBefore: Date?
    @FocusState private var builderFocused: Bool
    @State private var natural: CGFloat = PanelFit.builderMinimum
    @State private var dragStart: CGFloat?

    private static let switcherHeight: CGFloat = 38

    /// The response's controls and at least three rows under them.
    private var responseNeeds: Double {
        if model.lastError != nil { return 120 }
        guard model.lastResponse != nil else { return 80 }
        switch model.responseTab {
        case .extract: return 270
        case .body: return 220
        // The search row, the note on how headers arrive (two or three lines
        // when narrow) and three header lines of at least 30 pt (reviewer M2).
        case .headers: return 270
        case .connection: return 200
        }
    }

    private var answered: Bool {
        guard let response = model.lastResponse, model.lastError == nil, !model.isSending else { return false }
        return (200..<300).contains(response.statusCode) && HTTPMethod.bodylessByConvention.contains(model.method)
            && !editedSinceSend
    }

    var body: some View {
        let theme = Theme.current(for: colorScheme, themeID: appThemeID)
        GeometryReader { proxy in
            let fit = PanelFit.stack(
                height: Double(proxy.size.height), responseNeeds: responseNeeds,
                dragged: model.requestHeight.map(Double.init), natural: Double(natural),
                hasResponse: model.lastResponse != nil || model.lastError != nil, answered: answered)
            let summary = fit == .summary && !wantsEditor
            let tabs = fit == .tabs || (fit == .summary && wantsEditor)
            let builderShown = !summary && (!tabs || side == .request)
            let responseShown = !tabs || side == .response
            let request: CGFloat? = { if case .split(let h) = fit { return CGFloat(h) }; return nil }()

            VStack(spacing: 0) {
                if tabs { switcher(theme: theme) }
                if summary { summaryRow(theme: theme) }

                HTTPRequestBuilderView(model: model, naturalHeight: { natural = $0 })
                    .focused($builderFocused)
                    .frame(height: builderShown ? request : 0)
                    .frame(maxHeight: builderShown && request == nil ? .infinity : nil)
                    .clipped()
                    .opacity(builderShown ? 1 : 0)
                    .disabled(!builderShown)
                    .accessibilityHidden(!builderShown)

                if let request { handle(height: request, total: proxy.size.height, theme: theme) }

                HTTPResponseView(model: model, compareResponses: compareResponses)
                    .frame(minHeight: 0, maxHeight: responseShown ? .infinity : 0)
                    .clipped()
                    .opacity(responseShown ? 1 : 0)
                    .disabled(!responseShown)
                    .accessibilityHidden(!responseShown)
            }
            .frame(width: proxy.size.width, height: proxy.size.height, alignment: .top)
            // The switcher takes its own room; nothing else is subtracted twice.
            .onChange(of: model.isSending) { _, sending in
                if sending {
                    editedSinceSend = false
                    unseenResult = false
                    responseBefore = model.lastResponse?.startedAt
                    return
                }
                // Cancelled: nothing came back, so nothing is announced.
                guard model.lastError != nil || model.lastResponse?.startedAt != responseBefore else { return }
                // Someone typing in the request keeps it, and the keyboard with it.
                if tabs, editedSinceSend || builderFocused {
                    unseenResult = true
                } else {
                    side = .response
                    wantsEditor = false
                }
            }
            .onChange(of: side) { _, now in if now == .response { unseenResult = false } }
            // Too short for both from here on: the one in use stays.
            .onChange(of: fit == .tabs) { _, one in
                if one { side = builderFocused ? .request : side }
            }
        }
        // A response already here when the pane appears is what to show.
        .onAppear { if model.lastResponse != nil { side = .response } }
        // Choosing a tab of the response is reading it, though the tab chosen
        // may need more height than is left beside the request.
        .onChange(of: model.responseTab) { _, _ in side = .response }
        .onChange(of: model.method) { _, _ in editedSinceSend = true }
        .onChange(of: model.urlText) { _, _ in editedSinceSend = true }
        .onChange(of: model.headerFields) { _, _ in editedSinceSend = true }
        .onChange(of: model.bodyText) { _, _ in editedSinceSend = true }
    }

    private func switcher(theme: Theme) -> some View {
        VStack(spacing: 0) {
            HStack(spacing: PanelMetrics.compact) {
                PanelChoice(title: "Request view",
                            options: [PanelChoiceOption(value: Side.request, label: "Edit request", short: "Edit"),
                                      PanelChoiceOption(value: Side.response, label: "Response")],
                            selection: $side)
                Spacer(minLength: 0)
                if unseenResult || (model.lastError != nil && side == .request) {
                    Button(model.lastError == nil ? "Response ready" : "Request failed") { side = .response }
                        .buttonStyle(PanelActionStyle(height: PanelMetrics.iconTarget, fontSize: 11))
                } else if let response = model.lastResponse, side == .request {
                    Text("\(response.statusCode)")
                        .font(.system(size: 11, weight: .semibold, design: .monospaced))
                        .foregroundStyle(theme.textSecondary)
                        .accessibilityLabel("Last status \(response.statusCode)")
                }
            }
            .padding(.horizontal, PanelMetrics.inset)
            .frame(height: Self.switcherHeight - 1)
            FadedDivider()
        }
    }

    private func summaryRow(theme: Theme) -> some View {
        let count = model.headerFields.filter { $0.isEnabled && !$0.name.isEmpty }.count
        let headers = count == 1 ? "1 header" : "\(count) headers"
        return VStack(spacing: 0) {
            HStack(spacing: PanelMetrics.compact) {
                Text("Request · \(model.method.rawValue) · \(headers)")
                    .font(.system(size: 11))
                    .foregroundStyle(theme.textSecondary)
                    .lineLimit(1)
                Spacer(minLength: 0)
                Button("Edit") {
                    side = .request
                    wantsEditor = true
                }
                .buttonStyle(PanelActionStyle(height: PanelMetrics.denseTarget, fontSize: 11))
                .accessibilityLabel("Edit request")
            }
            .padding(.horizontal, PanelMetrics.inset)
            .frame(height: CGFloat(PanelFit.summaryHeight - 1))
            FadedDivider()
        }
    }

    private func handle(height: CGFloat, total: CGFloat, theme: Theme) -> some View {
        Rectangle()
            .fill(theme.divider)
            .frame(height: CGFloat(PanelFit.divider))
            .overlay {
                SeamGrabArea(
                    horizontal: false, help: "Drag to resize the request. Double-click to reset.",
                    onHover: { _ in },
                    onChange: { travel in
                        let start = dragStart ?? height
                        dragStart = start
                        model.requestHeight = min(max(start + travel, PanelFit.builderMinimum),
                                                  total - CGFloat(responseNeeds + PanelFit.divider))
                    },
                    onEnd: { _ in dragStart = nil },
                    onReset: { model.requestHeight = nil })
                    .frame(height: 8)
            }
            .zIndex(1)
    }
}

/// The library where there is no room to set it beside the request: over it,
/// from the leading edge, until it is dismissed (item 02).
struct HTTPLibraryDrawer: View {
    @ObservedObject var model: HTTPClientModel
    let width: CGFloat
    let close: () -> Void

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.appThemeID) private var appThemeID
    @FocusState private var focused: Bool

    var body: some View {
        let theme = Theme.current(for: colorScheme, themeID: appThemeID)
        ZStack(alignment: .leading) {
            Color.black.opacity(0.2)
                .contentShape(Rectangle())
                .onTapGesture(perform: close)
                .accessibilityHidden(true)
            VStack(spacing: 0) {
                HStack {
                    Text("Library")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(theme.textPrimary)
                        .accessibilityAddTraits(.isHeader)
                        // Takes the keyboard whatever the system's Keyboard
                        // navigation setting, so Escape is heard here.
                        .focusable(true, interactions: .edit)
                        .focused($focused)
                        .focusEffectDisabled()
                    Spacer()
                    Button("Back to request", action: close)
                        .buttonStyle(PanelActionStyle(height: PanelMetrics.iconTarget, fontSize: 11))
                }
                .padding(.horizontal, PanelMetrics.inset)
                .padding(.vertical, PanelMetrics.compact)
                HTTPSidebarView(model: model)
            }
            .frame(width: width)
            .background(theme.background)
            .shadow(color: theme.elevatedShadow, radius: Elevation.floatingSidebar.radius, x: 4)
            .focusSection()
        }
        .onExitCommand(perform: close)
        .onAppear { focused = true }
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(.isModal)
    }
}

/// The library's selections and filters, one set a pane. Here rather than in the
/// lists, which are taken down when another is shown or the library moves.
final class HTTPLibraryState: ObservableObject {
    /// Where a request is, by its name too, so an edited file cannot leave the
    /// selection pointing at a neighbour.
    struct RequestKey: Hashable {
        let file: URL
        let index: Int
        let name: String
    }

    @Published var history: UUID?
    @Published var historyQuery = ""
    @Published var visit: UUID?
    @Published var visitQuery = ""
    @Published var request: RequestKey?
    @Published var requestQuery = ""
    @Published var collapsed: Set<String> = []
}
