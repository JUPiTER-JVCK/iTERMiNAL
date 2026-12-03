import AppKit
import Metal
import QuartzCore

/// A steady block of one colour that can be brighter than SDR white, for the
/// terminal's block cursor (see `HDRCursor`).
///
/// - Brighter than SDR white only on a display with EDR headroom: an XDR
///   MacBook Pro or Studio Display XDR, a Pro Display XDR, an HDR monitor with
///   HDR on. On any other display `HDRCursor` never shows it, and the
///   terminal's own cursor is drawn as before.
/// - It works only inside the app's own windows. The Dock and Finder are drawn
///   by macOS and cannot show HDR.
/// - It never animates. It is drawn when it is shown, resized, recoloured, or
///   when the display changes, and otherwise left alone.
/// - No shaders: it clears a half-float Metal drawable to one colour.
///
/// Adapted from the HDRGlowView in the 18·B icon package.
final class HDRGlowView: NSView {
    private static let device = MTLCreateSystemDefaultDevice()
    private static let queue = device?.makeCommandQueue()
    private static let linearSpace: NSColorSpace? =
        CGColorSpace(name: CGColorSpace.extendedLinearSRGB).flatMap { NSColorSpace(cgColorSpace: $0) }

    /// Whether there is a GPU to draw with at all.
    static var isAvailable: Bool { queue != nil }

    /// How far above SDR white `window`'s display can show, at most — 1 when it
    /// cannot show HDR, or there is no window.
    ///
    /// The display's potential, not the headroom it has opened up right now:
    /// macOS opens headroom only once something on screen asks for it, and a
    /// glow drawn at the lower figure would never ask.
    static func headroom(on window: NSWindow?) -> Double {
        guard isAvailable, let screen = window?.screen else { return 1 }
        return max(Double(screen.maximumPotentialExtendedDynamicRangeColorComponentValue), 1)
    }

    /// Brightness as a multiple of SDR white, capped at what the display can
    /// show. 1.6 to 2.5 reads as a glow; much more is glaring beside text.
    var peak: Double = 2.0
    /// Opacity of the fill; 1 for a cursor.
    var opacity: Double = 1.0
    /// Corner radius in points.
    var cornerRadius: CGFloat = 2 { didSet { metalLayer?.cornerRadius = cornerRadius } }

    /// The colour, linear extended sRGB, which is what the layer is in.
    private var linear: (r: Double, g: Double, b: Double) = (1, 1, 1)
    private var screenObserver: NSObjectProtocol?

    private var metalLayer: CAMetalLayer? { layer as? CAMetalLayer }

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        wantsLayer = true
    }

    deinit {
        if let screenObserver { NotificationCenter.default.removeObserver(screenObserver) }
    }

    /// Never takes a click: the terminal underneath does, as it does for its
    /// own cursor.
    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    override func makeBackingLayer() -> CALayer {
        let l = CAMetalLayer()
        l.device = Self.device
        l.pixelFormat = .rgba16Float                      // half-float: values above 1.0
        l.colorspace = CGColorSpace(name: CGColorSpace.extendedLinearSRGB)
        l.wantsExtendedDynamicRangeContent = true         // the EDR opt-in
        l.isOpaque = false
        l.framebufferOnly = true
        // New contents arrive in the same Core Animation transaction as the
        // change that goes with them — the terminal's own cursor being made
        // clear, or moved — so there is never a frame with neither, or both.
        l.presentsWithTransaction = true
        l.cornerRadius = cornerRadius
        l.masksToBounds = true
        return l
    }

    /// Sets the colour from any `NSColor`. Returns whether it changed; the next
    /// `refresh()` draws it.
    @discardableResult
    func setColor(_ color: NSColor) -> Bool {
        guard let space = Self.linearSpace, let c = color.usingColorSpace(space) else { return false }
        let new = (r: Double(c.redComponent), g: Double(c.greenComponent), b: Double(c.blueComponent))
        guard new != linear else { return false }
        linear = new
        return true
    }

    /// Sizes the drawable to the view and draws. Returns whether something was
    /// drawn: false before it is in a window, with no GPU, or if no drawable
    /// could be had. Its caller keeps the normal cursor on false.
    @discardableResult
    func refresh() -> Bool {
        updateDrawableSize()
        return render()
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        if let screenObserver { NotificationCenter.default.removeObserver(screenObserver) }
        screenObserver = nil
        guard window != nil else { return }
        // The headroom a display offers changes with its brightness and when
        // the window moves to another display; draw again when it does.
        screenObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification,
            object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { _ = self?.refresh() }
        }
    }

    override func viewDidChangeBackingProperties() {
        super.viewDidChangeBackingProperties()
        refresh()
    }

    override func layout() {
        super.layout()
        refresh()
    }

    private func updateDrawableSize() {
        guard let metalLayer else { return }
        let scale = window?.backingScaleFactor ?? 2
        let size = CGSize(width: max((bounds.width * scale).rounded(), 1),
                          height: max((bounds.height * scale).rounded(), 1))
        if metalLayer.contentsScale != scale { metalLayer.contentsScale = scale }
        if metalLayer.drawableSize != size { metalLayer.drawableSize = size }
    }

    private func render() -> Bool {
        guard let metalLayer, let queue = Self.queue, window != nil,
              bounds.width > 0, bounds.height > 0,
              let drawable = metalLayer.nextDrawable() else { return false }

        let k = min(peak, Self.headroom(on: window))
        let a = opacity

        // The layer expects premultiplied alpha, so scale the colour by the
        // opacity too.
        let pass = MTLRenderPassDescriptor()
        pass.colorAttachments[0].texture = drawable.texture
        pass.colorAttachments[0].loadAction = .clear
        pass.colorAttachments[0].storeAction = .store
        pass.colorAttachments[0].clearColor = MTLClearColor(
            red: linear.r * k * a, green: linear.g * k * a, blue: linear.b * k * a, alpha: a)

        guard let buffer = queue.makeCommandBuffer(),
              let encoder = buffer.makeRenderCommandEncoder(descriptor: pass) else { return false }
        encoder.endEncoding()
        // `presentsWithTransaction` wants the drawable presented from here,
        // once the work is scheduled, rather than by the command buffer.
        buffer.commit()
        buffer.waitUntilScheduled()
        drawable.present()
        return true
    }
}
