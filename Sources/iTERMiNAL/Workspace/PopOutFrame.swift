import SwiftUI
import AppKit

// The frame of a pop-out window — a pane or a side panel in a window of its own.
//
// These windows used to be an ordinary titled window with a SwiftUI toolbar: a
// system title bar in its own colour, with the pin and return buttons in it as
// full-size toolbar buttons, much larger than anything else in the app. This
// replaces that with what the main window does — a frameless window, the three
// traffic lights floating over the same bar the main window has — so the bar and the
// content below it are one surface rather than a title bar stuck on a window.

/// The least a pop-out window can be resized to.
private let popOutMinimumSize = CGSize(width: 320, height: 200)

/// A pop-out window's content under its title bar.
///
/// Owns what every pop-out window shares: the "keep in front" choice, putting
/// the content back when the window closes, and the window's own look.
struct PopOutFrame<Content: View>: View {
    let title: String
    let icon: String
    /// Puts the content back where it came from. Called by the bar's return
    /// button and when the window closes — the red button, ⌘W.
    let bringBack: () -> Void
    /// The least the content itself needs, under the bar. The window never goes
    /// below this plus the bar, nor below `popOutMinimumSize`. Web Studio passes
    /// its dock minimum, so it is never smaller popped out than docked (Phase 8, A52).
    let contentMinimum: CGSize?
    let content: Content

    /// Remembered between pop-outs: someone who keeps one in front wants the
    /// next one to stay there too. Shared by panes and panels.
    @AppStorage("popOutKeepInFront") private var keepInFront = false
    @State private var window: NSWindow?
    @State private var isFullScreen = false
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.appThemeID) private var appThemeID

    init(
        title: String,
        icon: String,
        bringBack: @escaping () -> Void,
        contentMinimum: CGSize? = nil,
        @ViewBuilder content: () -> Content
    ) {
        self.title = title
        self.icon = icon
        self.bringBack = bringBack
        self.contentMinimum = contentMinimum
        self.content = content()
    }

    var body: some View {
        let theme = Theme.current(for: colorScheme, themeID: appThemeID)
        VStack(spacing: 0) {
            PopOutTitleBar(
                title: title,
                icon: icon,
                keepInFront: $keepInFront,
                clearsTrafficLights: !isFullScreen,
                bringBack: bringBack
            )
            .zIndex(1)
            // The content is laid out *inside* the room left under the bar, not
            // beside it. A panel that wants more height than the window has
            // (a tool, a long form) would otherwise make the stack overflow,
            // centred, and slide the bar — and the return button in it — up out
            // of the window.
            //
            // Top-aligned so any overflow runs off the bottom, and the bar is
            // raised above it: `clipped()` hides what overflows but does not
            // stop it taking clicks, so content running up over the bar would
            // leave its buttons showing and dead.
            Color.clear
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .overlay(alignment: .top) { content }
                .clipped()
        }
        .frame(minWidth: minimum.width, minHeight: minimum.height)
        .background(theme.background)
        // Frameless, and the window itself the same colour as the content: any
        // sliver the content does not reach — a live resize, the corners — is
        // part of the same surface, not the system's grey.
        .framelessWindow()
        .background(WindowBackgroundPainter(color: theme.background))
        .background(PopOutWindowReader { window = $0 })
        // Still the window's name, in the Window menu and Mission Control, even
        // though the bar draws its own.
        .navigationTitle(title)
        .onChange(of: keepInFront) { _, _ in applyLevel() }
        .onChange(of: window) { _, _ in
            applyLevel()
            if let window { PopOutWindowMinimum.enforce(minimum, on: window) }
        }
        // Closing the window puts what it holds back.
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.willCloseNotification)) { note in
            if let closing = note.object as? NSWindow, closing === window { bringBack() }
        }
        // The traffic lights are gone in full screen, so the bar need not leave
        // room for them.
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.didEnterFullScreenNotification)) { note in
            if let entered = note.object as? NSWindow, entered === window { isFullScreen = true }
        }
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.didExitFullScreenNotification)) { note in
            if let left = note.object as? NSWindow, left === window { isFullScreen = false }
        }
    }

    private var minimum: CGSize {
        guard let contentMinimum else { return popOutMinimumSize }
        return CGSize(width: max(popOutMinimumSize.width, contentMinimum.width),
                      height: max(popOutMinimumSize.height, contentMinimum.height + WindowChrome.topBarHeight))
    }

    /// Above ordinary windows while it is on; the same as any other when off.
    private func applyLevel() {
        window?.level = keepInFront ? .floating : .normal
    }
}

/// The bar along a pop-out window's top: the traffic lights float over its
/// leading end, then what the window holds, and at the trailing end two
/// buttons. Dragging anywhere else on it moves the window.
///
/// Built from the same pieces as the main window's `TopBar` — its height, its
/// surface, its `BarIconButton`, its title type and spacing — so the two read
/// as one bar and cannot drift apart.
private struct PopOutTitleBar: View {
    let title: String
    let icon: String
    @Binding var keepInFront: Bool
    let clearsTrafficLights: Bool
    let bringBack: () -> Void

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.appThemeID) private var appThemeID

    var body: some View {
        let theme = Theme.current(for: colorScheme, themeID: appThemeID)
        HStack(spacing: 10) {
            // Hit-testing off so the drag area behind it takes the click.
            HStack(spacing: 6) {
                Image(systemName: icon)
                    .font(.system(size: 12))
                    .foregroundStyle(theme.textSecondary)
                Text(title)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(theme.textPrimary)
                    .lineLimit(1)
                    .truncationMode(.tail)
            }
            .allowsHitTesting(false)
            .accessibilityElement(children: .combine)

            Spacer(minLength: 12)

            BarIconButton(
                icon: keepInFront ? "pin.fill" : "pin",
                help: keepInFront
                    ? "Let other windows cover this one"
                    : "Keep this window in front of other windows",
                isActive: keepInFront
            ) {
                keepInFront.toggle()
            }

            BarIconButton(
                // The pop-out button's arrow.up.right.square, turned back in.
                icon: "arrow.down.left.square",
                help: "Put this back in the main window",
                isActive: false,
                action: bringBack
            )
        }
        // Clear the traffic lights sideways, as the main window's bar does. In
        // full screen they are gone, and the bar starts where the rail's
        // icons do.
        .padding(.leading, clearsTrafficLights ? WindowChrome.trafficLightWidth : WindowChrome.railIconInset)
        .padding(.trailing, WindowChrome.railIconInset)
        .frame(height: WindowChrome.topBarHeight)
        .background(FrameSurface())
        .background(WindowDragArea())
    }
}

/// Hands back the window a view is in, once it has one.
struct PopOutWindowReader: NSViewRepresentable {
    let onWindow: (NSWindow?) -> Void

    func makeNSView(context: Context) -> NSView {
        let view = Reader()
        view.onWindow = onWindow
        return view
    }

    func updateNSView(_ nsView: NSView, context: Context) {
        (nsView as? Reader)?.onWindow = onWindow
    }

    private final class Reader: NSView {
        var onWindow: (NSWindow?) -> Void = { _ in }

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            let found = window
            // Not now: this is mid-layout, and the callback sets view state.
            DispatchQueue.main.async { [onWindow] in onWindow(found) }
        }
    }
}

/// The window, not only the SwiftUI frame, keeps a pop-out's minimum (review R1
/// F1): the panes' and panels' windows are shared scenes, so a new window may be
/// handed a smaller remembered size. The minimum is set on the window, and a
/// window already smaller grows to it.
enum PopOutWindowMinimum {
    static func enforce(_ minimum: CGSize, on window: NSWindow) {
        window.contentMinSize = NSSize(width: minimum.width, height: minimum.height)
        let content = window.contentRect(forFrameRect: window.frame).size
        guard content.width < minimum.width || content.height < minimum.height else { return }
        window.setContentSize(NSSize(width: max(content.width, minimum.width),
                                     height: max(content.height, minimum.height)))
    }
}
