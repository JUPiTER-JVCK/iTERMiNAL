import SwiftUI

/// The spacing, target and depth values the panels share. Sizes are points.
///
/// The frame's own measurements (rail, bars, sidebar guide) stay in
/// `WindowChrome`; these are for what goes inside a pane.
enum PanelMetrics {
    // Rhythm
    static let inset: CGFloat = 12
    static let compact: CGFloat = 8
    static let iconGap: CGFloat = 4
    static let section: CGFloat = 16
    static let roomy: CGFloat = 24
    /// The content width from which a standalone page takes `roomy` edges.
    static let roomyFrom: CGFloat = 640

    // Targets
    static let textButtonHeight: CGFloat = 26
    static let prominentHeight: CGFloat = 28
    static let iconTarget: CGFloat = 24
    static let denseTarget: CGFloat = 22
    /// The buttons at the right of a panel's header, their icons, and the room
    /// after the last one so it sits inside the pane's rounded corner.
    static let headerTarget: CGFloat = 26
    static let headerGlyph: CGFloat = 13
    static let headerTrailing: CGFloat = 12
    static let focusWidth: CGFloat = 2
    static let focusGap: CGFloat = 1

    // Exclusive choice
    static let choiceTrackHeight: CGFloat = 26
    static let choiceTrackRadius: CGFloat = 8
    static let choiceInset: CGFloat = 2
    static let choiceFaceHeight: CGFloat = 22
    static let choiceFaceRadius: CGFloat = 6
    static let choiceGap: CGFloat = 2
    static let choiceMarker = CGSize(width: 2, height: 10)
    static let choiceMarkerInset: CGFloat = 3
}

/// How far each kind of surface sits above what is under it. One shadow owner
/// per layer: a control embedded in a surface casts none.
struct Elevation {
    let radius: CGFloat
    let y: CGFloat

    static let pane = Elevation(radius: 5, y: 2)
    static let composer = Elevation(radius: 14, y: 4)
    static let suggestions = Elevation(radius: 16, y: 6)
    static let floatingSidebar = Elevation(radius: 18, y: 6)
    static let composerExpanded = Elevation(radius: 22, y: 8)
}

private struct PanelEdges: ViewModifier {
    @State private var width: CGFloat = 0

    func body(content: Content) -> some View {
        content
            .padding(.horizontal, width >= PanelMetrics.roomyFrom ? PanelMetrics.roomy : PanelMetrics.inset)
            .frame(maxWidth: .infinity, alignment: .leading)
            .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
    }
}

extension View {
    /// A page's outer edges: 12 in a docked panel, 24 once it has the room of a
    /// page of its own. Applied once, by whatever owns the edge (item 27).
    func panelEdges() -> some View { modifier(PanelEdges()) }
}

/// Keep the same editors mounted when a split is smaller than its controls.
/// Only the dimensions that run out of room can scroll.
private struct PanelViewport: ViewModifier {
    let minimum: CGSize

    func body(content: Content) -> some View {
        GeometryReader { proxy in
            let size = proxy.size
            let horizontal: Axis.Set = size.width < minimum.width ? .horizontal : []
            let vertical: Axis.Set = size.height < minimum.height ? .vertical : []
            ScrollView(horizontal.union(vertical)) {
                content.frame(width: max(size.width, minimum.width),
                              height: max(size.height, minimum.height), alignment: .topLeading)
            }
            .frame(width: size.width, height: size.height, alignment: .topLeading)
        }
    }
}

extension View {
    func panelViewport(width: CGFloat, height: CGFloat) -> some View {
        modifier(PanelViewport(minimum: CGSize(width: width, height: height)))
    }
}
