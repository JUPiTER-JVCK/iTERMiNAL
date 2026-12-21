import SwiftUI
import AppKit
import ObjectiveC

/// Frameless window chrome: the app's own surfaces run to the top edge and the
/// system title bar is reduced to the three traffic-light buttons floating over
/// them.
///
/// `.windowStyle(.hiddenTitleBar)` gets part of the way — it hides the title and
/// makes the bar transparent — but the window still keeps a title-bar-height
/// safe area that SwiftUI insets content below, so the result is a blank strip
/// above the sidebar and the top strip. These constants and the configurator
/// below remove that strip and put the responsibility for clearing the traffic
/// lights on the views that sit under them.
enum WindowChrome {
    /// Height of the region the traffic lights occupy, measured from the top of
    /// the content view. Anything a view puts in this band is drawn under
    /// floating buttons, so views inset past it instead.
    static let titleBarHeight: CGFloat = 28

    /// Width to keep clear on the leading edge for the three buttons, with
    /// breathing room after the last one.
    static let trafficLightWidth: CGFloat = 84

    /// Height of the window's one top bar. The traffic lights float over its
    /// leading end and everything else in it clears them sideways — padding
    /// down past them would leave an empty strip above the bar's own content.
    static let topBarHeight: CGFloat = 44

    /// Where a settings window's first line — the search field in its rail, the
    /// page's title beside it — starts, below the traffic lights. One value for
    /// both so they sit level.
    static let settingsContentTop: CGFloat = titleBarHeight + 10

    /// Width of the icon rail down the left edge, under the top bar.
    static let railWidth: CGFloat = 56

    /// The rail's 40pt icons centred in it leave this much either side — the
    /// margin the rest of the frame matches.
    static let railIconInset: CGFloat = 8

    /// Where text and icons start in the workspaces panel: rows sit 8pt in
    /// from its edge with 9pt inside them, and section headings, the panel's
    /// title and its search field line up on the same edge.
    static let sidebarContentInset: CGFloat = 17

    /// The strip along the card's bottom — the workspaces panel's footer and
    /// the detail column's status strip, which sit side by side and share it.
    static let bottomStripHeight: CGFloat = 28

    /// Width of the workspaces panel, docked beside the content or floating
    /// over it.
    static let panelWidth: CGFloat = 284

    /// The least the rail keeps clear below its last icon. The content card
    /// can be set flush to the window edge (Appearance → Workspace frame), but
    /// the dock button above it should not sit on the edge with it.
    static let railBottomInset: CGFloat = 6

    /// Applies the frameless configuration to a window.
    ///
    /// Safe to call repeatedly: every step is idempotent, which matters because
    /// `updateNSView` runs on every layout pass and a window is not attached
    /// yet when the view is first made.
    static func apply(to window: NSWindow?) {
        guard let window else { return }
        window.styleMask.insert(.fullSizeContentView)
        window.titlebarAppearsTransparent = true
        window.titleVisibility = .hidden
        // The hairline under the title bar is the last visible trace of it.
        window.titlebarSeparatorStyle = .none
        // Deliberately off. With no title bar to grab, the app's own chrome has
        // to be draggable — but that is `WindowDragArea`'s job, on the top bar,
        // the rail and the settings headers, not the whole window's. Turned on,
        // every SwiftUI `DragGesture` in the app moved the window along with
        // itself: SwiftUI's hosting view reports "background" for them, so
        // dragging the composer card, or a panel's resize seam, dragged the
        // entire application instead.
        window.isMovableByWindowBackground = false
        TrafficLightPositioner.install(on: window)
    }
}

/// Centres the three traffic lights in the top bar and gives them the same
/// margin from the left edge as from the top.
///
/// The system draws them for a 28pt title bar, so in the 44pt bar they sat
/// above its middle line, level with nothing. The title bar container is made
/// as tall as the bar and the buttons are centred in it. AppKit puts them back
/// whenever it lays the title bar out — a resize, full screen, the window
/// becoming key — so the placement is repeated on each of those.
private final class TrafficLightPositioner {
    private static var key = 0

    static func install(on window: NSWindow) {
        if objc_getAssociatedObject(window, &key) == nil {
            let positioner = TrafficLightPositioner(window: window)
            objc_setAssociatedObject(window, &key, positioner, .OBJC_ASSOCIATION_RETAIN)
        }
        (objc_getAssociatedObject(window, &key) as? TrafficLightPositioner)?.place()
    }

    private weak var window: NSWindow?
    private var observers: [NSObjectProtocol] = []
    private var transparency: NSKeyValueObservation?

    private init(window: NSWindow) {
        self.window = window
        // SwiftUI puts the opaque system title bar back when a window changes
        // between light and dark, over the top of the content, and none of the
        // notifications below say so.
        transparency = window.observe(\.titlebarAppearsTransparent) { [weak self] window, _ in
            guard !window.titlebarAppearsTransparent else { return }
            DispatchQueue.main.async {
                WindowChrome.apply(to: window)
                // As below: the title bar is laid out after this.
                DispatchQueue.main.async { self?.place() }
            }
        }
        let center = NotificationCenter.default
        let names: [Notification.Name] = [
            NSWindow.didResizeNotification,
            NSWindow.didEndLiveResizeNotification,
            NSWindow.didBecomeKeyNotification,
            NSWindow.didExitFullScreenNotification,
            NSWindow.didChangeScreenNotification,
        ]
        for name in names {
            observers.append(center.addObserver(forName: name, object: window, queue: .main) { [weak self] _ in
                self?.place()
                // AppKit lays the title bar out after these arrive.
                DispatchQueue.main.async { self?.place() }
            })
        }
    }

    deinit { observers.forEach(NotificationCenter.default.removeObserver) }

    private func place() {
        guard let window, !window.styleMask.contains(.fullScreen),
              let close = window.standardWindowButton(.closeButton),
              let mini = window.standardWindowButton(.miniaturizeButton),
              let zoom = window.standardWindowButton(.zoomButton),
              let titlebar = close.superview,
              let container = titlebar.superview
        else { return }

        let barHeight = WindowChrome.topBarHeight
        if let parent = container.superview {
            container.frame = NSRect(
                x: container.frame.minX,
                y: parent.bounds.height - barHeight,
                width: container.frame.width,
                height: barHeight
            )
        }
        titlebar.frame = NSRect(x: titlebar.frame.minX, y: 0, width: titlebar.frame.width, height: barHeight)

        let buttons = [close, mini, zoom]
        // Keep the system's own spacing between the buttons.
        let step = mini.frame.minX - close.frame.minX
        // As far from the left edge as the buttons are from the top.
        let margin = (barHeight - close.frame.height) / 2
        for (index, button) in buttons.enumerated() {
            button.setFrameOrigin(NSPoint(
                x: margin + CGFloat(index) * step,
                y: (barHeight - button.frame.height) / 2
            ))
        }
    }
}

/// A transparent region that drags the window, standing in for the title bar
/// that is no longer there.
///
/// The only thing that moves the window by dragging: the window is not
/// movable by its background (see `WindowChrome.apply`), because that also
/// moved it under every SwiftUI drag handle. Driving the drag loop from
/// `mouseDown` here puts the movable part exactly where this view is, and
/// nowhere else.
///
/// Used as a `.background`, behind content that has hit-testing switched off.
struct WindowDragArea: NSViewRepresentable {
    func makeNSView(context: Context) -> NSView { DragView() }

    func updateNSView(_ nsView: NSView, context: Context) {}

    private final class DragView: NSView {
        override var mouseDownCanMoveWindow: Bool { true }

        override func mouseDown(with event: NSEvent) {
            guard let window else {
                super.mouseDown(with: event)
                return
            }
            guard event.clickCount < 2 else {
                performDoubleClickAction(on: window)
                return
            }
            window.performDrag(with: event)
        }

        /// System Settings → Desktop & Dock lets the user say what a
        /// double-click on a title bar does. A custom title bar that always
        /// zoomed would ignore that choice.
        private func performDoubleClickAction(on window: NSWindow) {
            switch UserDefaults.standard.string(forKey: "AppleActionOnDoubleClick") {
            case "None": break
            case "Minimize": window.performMiniaturize(nil)
            default: window.performZoom(nil)
            }
        }
    }
}

/// Configures the window hosting this view, and paints nothing.
///
/// Used as a `.background`, so it never affects layout.
private struct WindowChromeConfigurator: NSViewRepresentable {
    func makeNSView(context: Context) -> NSView {
        let view = NSView(frame: .zero)
        // `window` is nil until the view is in the hierarchy; the next runloop
        // turn is the first moment there is anything to configure.
        DispatchQueue.main.async { WindowChrome.apply(to: view.window) }
        return view
    }

    func updateNSView(_ nsView: NSView, context: Context) {
        DispatchQueue.main.async { WindowChrome.apply(to: nsView.window) }
    }
}

/// Paints the hosting window's own background, which is what shows wherever
/// the content does not reach.
///
/// The Settings scene's window keeps a system title bar and a content area
/// sized by the view's fixed frame, so a band of the window's default grey
/// showed above the content and below it. Painting the window the same colour
/// as the content makes those bands part of it, in either appearance. Only the
/// settings window uses this: the main window leaves its background alone
/// because the translucent terminal depends on it.
struct WindowBackgroundPainter: NSViewRepresentable {
    let color: Color

    func makeNSView(context: Context) -> NSView {
        let view = NSView(frame: .zero)
        DispatchQueue.main.async { paint(view.window) }
        return view
    }

    func updateNSView(_ nsView: NSView, context: Context) {
        DispatchQueue.main.async { paint(nsView.window) }
    }

    private func paint(_ window: NSWindow?) {
        guard let window else { return }
        let next = NSColor(color)
        if window.backgroundColor != next { window.backgroundColor = next }
    }
}

extension FrameFontDesign {
    /// The SwiftUI design this choice stands for. Nil for System, which leaves
    /// the text as it was drawn rather than forcing a design on it.
    var design: Font.Design? {
        switch self {
        case .system: return nil
        case .rounded: return .rounded
        case .serif: return .serif
        case .monospaced: return .monospaced
        }
    }
}

extension View {
    /// Makes the hosting window frameless and lets this view draw into the
    /// title bar band.
    ///
    /// Views that would land under the traffic lights are responsible for
    /// insetting themselves — see `WindowChrome.titleBarHeight` and
    /// `trafficLightWidth`.
    func framelessWindow() -> some View {
        background(WindowChromeConfigurator())
            .ignoresSafeArea(.container, edges: .top)
    }
}
