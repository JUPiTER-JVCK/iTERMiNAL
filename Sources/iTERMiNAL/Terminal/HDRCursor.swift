import AppKit
import SwiftTerm

/// Draws the focused terminal's block cursor brighter than SDR white, on a
/// display that can show it. Everywhere else SwiftTerm draws the cursor, as it
/// always has.
///
/// It never blinks, pulses or fades: the glow is a steady fill that is drawn
/// when it appears, moves or changes colour, and is otherwise left alone.
///
/// How: SwiftTerm's caret is an internal view that paints an opaque block and
/// the character under it. This puts an `HDRGlowView` at the bottom of the
/// terminal's subviews, which is under that caret view, on the caret's frame,
/// and makes the caret's own fill clear. The block is then the glow, and the
/// character is still SwiftTerm's, drawn on top of it — so the text under the
/// cursor stays readable in an editor.
///
/// The glow and the clear caret change in the same Core Animation transaction
/// (`HDRGlowView` presents with it), so no frame has a cursor of neither or
/// both. The glow is positioned on `rangeChanged`, which SwiftTerm calls after
/// it has moved its caret, for a pure cursor move as much as for output.
///
/// It steps aside, and the cursor is SwiftTerm's own again, whenever any of
/// these is not so:
///
///  - the display can show HDR (an SDR display never gets the glow);
///  - this terminal has the keyboard in the key window (an unfocused pane keeps
///    SwiftTerm's hollow outline);
///  - the style is a steady block (a blinking one is SwiftTerm's to blink);
///  - the cursor is shown, and the view is scrolled to the bottom;
///  - SwiftTerm's Metal renderer is not drawing this terminal, which draws its
///    own cursor on the GPU;
///  - no program has set the cursor colour of its own (OSC 12). One that has
///    keeps its colour, and the glow stays off until the app sets the colour
///    again, rather than fighting it for the cursor;
///  - the glow could actually be drawn. If it cannot, the caret is never made
///    clear, so the cursor is never lost.
///
/// Off for everyone with `defaults write com.jupiterjvck.iterminal
/// hdrCursorGlow -bool NO`, and always off in the screenshot build, whose
/// `cacheDisplay` cannot see a Metal layer.
final class HDRCursor {
    /// How far above SDR white the cursor is drawn, where the display allows.
    static let peak = 2.0

    private weak var view: InstrumentedTerminalView?
    private let glow = HDRGlowView(frame: .zero)
    private var enabled: Bool

    /// The cursor colour the app asked for. The glow is this, brightened; and
    /// it is what SwiftTerm's caret is given back whenever the glow stands down.
    private var color: NSColor?
    private var style: CursorStyle?
    private var cursorHidden = false
    /// Whether this has made SwiftTerm's caret clear and put the glow in its
    /// place.
    private var isGlowing = false
    /// A program has set the cursor colour of its own; see above.
    private var suppressed = false

    private var screenCanShowHDR = false
    private var screenChecked = false
    private weak var observedWindow: NSWindow?
    private var observers: [NSObjectProtocol] = []

    init(view: InstrumentedTerminalView) {
        self.view = view
        enabled = UserDefaults.standard.object(forKey: "hdrCursorGlow") as? Bool ?? true
        #if SCREENSHOTS
        enabled = false
        #endif
        glow.peak = Self.peak
        glow.cornerRadius = 2
        glow.isHidden = true
    }

    deinit {
        for token in observers { NotificationCenter.default.removeObserver(token) }
    }

    // MARK: What the terminal view reports

    /// The cursor colour from the theme or the person's override. The one
    /// place the app's colour reaches SwiftTerm's caret, so that this knows it.
    func setColor(_ new: NSColor) {
        color = new
        suppressed = false
        // SwiftTerm's caret opaque again, in the new colour; `refresh()` makes
        // it clear again in this same turn if the glow is to show.
        view?.caretColor = new
        isGlowing = false
        refresh()
    }

    func cursorStyleChanged(_ new: CursorStyle) {
        onMain { [weak self] in
            self?.style = new
            self?.refresh()
        }
    }

    /// SwiftTerm hid or showed its cursor (DECTCEM). Hiding stands down at
    /// once; showing waits for the `rangeChanged` that follows, which is after
    /// the caret has been put where it belongs.
    func cursorHiddenChanged(_ hidden: Bool) {
        onMain { [weak self] in
            self?.cursorHidden = hidden
            if hidden { self?.refresh() }
        }
    }

    /// Re-decides, and puts the glow where the caret is. Cheap enough to call
    /// after every repaint: the checks come first and nothing is drawn unless
    /// something changed.
    func refresh() {
        guard Thread.isMainThread else {
            DispatchQueue.main.async { [weak self] in self?.refresh() }
            return
        }
        guard let view else { return }
        observe(view.window)
        updateScreenIfNeeded(view.window)
        if let color, canGlow(view) {
            engage(view, color)
        } else {
            disengage(view)
        }
    }

    // MARK: Deciding

    private func canGlow(_ view: InstrumentedTerminalView) -> Bool {
        guard enabled, !suppressed, screenCanShowHDR, !cursorHidden,
              (style ?? view.getTerminal().options.cursorStyle) == .steadyBlock,
              view.window != nil, view.hasFocus,
              !view.isUsingMetalRenderer, view.isScrolledToBottom else { return false }
        let frame = view.caretFrame
        return frame.width > 0 && frame.height > 0
    }

    // MARK: Showing and standing down

    private func engage(_ view: InstrumentedTerminalView, _ color: NSColor) {
        // Whose colour is SwiftTerm's caret in? Ours, unless something else —
        // a program's OSC 12 — has written its own over it. That one is left
        // alone, and the glow stays off.
        let current = view.caretColor
        let foreign = isGlowing ? current.alphaComponent > 0.01 : !Self.same(current, color)
        if foreign {
            suppressed = true
            isGlowing = false
            hide()
            return
        }

        CATransaction.begin()
        CATransaction.setDisableActions(true)
        defer { CATransaction.commit() }

        let frame = view.backingAlignedRect(view.caretFrame, options: .alignAllEdgesNearest)
        if glow.superview !== view {
            // The bottom of the stack: SwiftTerm's caret view stays above it
            // and draws the character on top of the glow.
            view.addSubview(glow, positioned: .below, relativeTo: nil)
        }
        let wasHidden = glow.isHidden
        let resized = glow.frame.size != frame.size
        let recoloured = glow.setColor(color)
        if glow.frame != frame { glow.frame = frame }
        glow.isHidden = false

        // Drawn only when what it shows has changed; a move needs no redraw.
        if wasHidden || resized || recoloured {
            guard glow.refresh() else {
                // Could not be drawn. Leave, or give back, the normal cursor:
                // never one that is clear with nothing in its place.
                standDown(view)
                return
            }
        }
        if !isGlowing || current.alphaComponent > 0.01 {
            view.caretColor = .clear
        }
        isGlowing = true
    }

    private func disengage(_ view: InstrumentedTerminalView) {
        guard isGlowing || !glow.isHidden else { return }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        standDown(view)
        CATransaction.commit()
    }

    /// Gives SwiftTerm's caret its colour back and hides the glow.
    private func standDown(_ view: InstrumentedTerminalView) {
        if isGlowing, let color { view.caretColor = color }
        isGlowing = false
        glow.isHidden = true
    }

    private func hide() {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        glow.isHidden = true
        CATransaction.commit()
    }

    // MARK: Window and display

    /// Watches the window the terminal is in for the changes that decide the
    /// glow: gaining or losing key status, and moving to another display.
    private func observe(_ window: NSWindow?) {
        guard window !== observedWindow else { return }
        for token in observers { NotificationCenter.default.removeObserver(token) }
        observers = []
        observedWindow = window
        screenChecked = false
        guard let window else {
            screenCanShowHDR = false
            return
        }
        let center = NotificationCenter.default
        let changed: (Notification) -> Void = { [weak self] _ in self?.displayChanged() }
        observers = [
            center.addObserver(forName: NSWindow.didBecomeKeyNotification, object: window, queue: .main, using: changed),
            center.addObserver(forName: NSWindow.didResignKeyNotification, object: window, queue: .main, using: changed),
            center.addObserver(forName: NSWindow.didChangeScreenNotification, object: window, queue: .main, using: changed),
            center.addObserver(forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main, using: changed),
        ]
    }

    private func displayChanged() {
        screenChecked = false
        refresh()
    }

    /// Whether the display can show HDR at all, asked once per window and per
    /// display change rather than on every repaint. A window with no screen yet
    /// is asked again.
    private func updateScreenIfNeeded(_ window: NSWindow?) {
        guard !screenChecked, let window, window.screen != nil else { return }
        screenCanShowHDR = HDRGlowView.headroom(on: window) > 1
        screenChecked = true
    }

    // MARK: Helpers

    private func onMain(_ work: @escaping () -> Void) {
        if Thread.isMainThread {
            work()
        } else {
            DispatchQueue.main.async(execute: work)
        }
    }

    /// Whether two colours are the same to the eye, in sRGB.
    private static func same(_ a: NSColor, _ b: NSColor) -> Bool {
        guard let x = a.usingColorSpace(.sRGB), let y = b.usingColorSpace(.sRGB) else { return false }
        return abs(x.redComponent - y.redComponent) < 0.01
            && abs(x.greenComponent - y.greenComponent) < 0.01
            && abs(x.blueComponent - y.blueComponent) < 0.01
            && abs(x.alphaComponent - y.alphaComponent) < 0.01
    }
}
