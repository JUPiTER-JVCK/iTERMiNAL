import SwiftUI
import AppKit

/// Lets the response's toolbar ask the text view below it to open its find bar.
/// The view hands itself over when it is made.
final class ResponseTextController: ObservableObject {
    fileprivate weak var textView: ResponseNSTextView?

    func showFind() {
        textView?.showFindBar()
    }
}

/// A response body: read-only, selectable, with the system's own find bar, either
/// wrapping long lines to the pane or scrolling sideways.
///
/// An `NSTextView` and not a SwiftUI `Text`, which was the whole body as one view:
/// a response is up to 200,000 characters, and a `Text` that long is slow to
/// select, cannot be searched, and stretches the pane when a line is longer than
/// it. The Files pane's preview is built the same way, for the same reasons.
struct ResponseTextView: NSViewRepresentable {
    let text: String
    /// Wrap long lines to the width of the pane; off, scroll sideways instead.
    let wrap: Bool
    let textColor: NSColor
    let controller: ResponseTextController

    static let font = NSFont.monospacedSystemFont(ofSize: 12, weight: .regular)

    /// What was last handed to the view, so a SwiftUI update that changes nothing
    /// does not set, and so lay out, 200,000 characters again.
    final class Coordinator {
        var text: String?
        var wrap: Bool?
        var textColor: NSColor?
    }

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeNSView(context: Context) -> NSScrollView {
        // A TextKit 1 stack, built by hand, as the Files preview's is: the find
        // bar and the layout both read the layout manager, and asking a TextKit 2
        // view for it switches it over in the middle of its life.
        let storage = NSTextStorage()
        let layout = NSLayoutManager()
        storage.addLayoutManager(layout)
        // A placeholder width until the scroll view has one, so the text is not
        // first laid out one character to a line.
        let container = NSTextContainer(size: NSSize(width: 400, height: Self.unbounded))
        layout.addTextContainer(container)

        let view = ResponseNSTextView(frame: NSRect(x: 0, y: 0, width: 400, height: 0), textContainer: container)
        view.isEditable = false
        view.isSelectable = true
        view.isRichText = false
        view.drawsBackground = false
        view.font = Self.font
        view.textColor = textColor
        view.textContainerInset = NSSize(width: 4, height: 4)
        view.minSize = .zero
        view.maxSize = NSSize(width: Self.unbounded, height: Self.unbounded)
        view.isVerticallyResizable = true
        view.usesFindBar = true
        view.isIncrementalSearchingEnabled = true

        let scroll = NSScrollView()
        scroll.drawsBackground = false
        scroll.borderType = .noBorder
        scroll.hasVerticalScroller = true
        scroll.documentView = view

        Self.applyWrap(wrap, to: scroll, view: view)
        view.string = text
        controller.textView = view
        context.coordinator.text = text
        context.coordinator.wrap = wrap
        context.coordinator.textColor = textColor
        return scroll
    }

    func updateNSView(_ scroll: NSScrollView, context: Context) {
        guard let view = scroll.documentView as? ResponseNSTextView else { return }
        let coordinator = context.coordinator
        controller.textView = view

        if coordinator.textColor != textColor {
            coordinator.textColor = textColor
            view.textColor = textColor
        }
        if coordinator.wrap != wrap {
            coordinator.wrap = wrap
            Self.applyWrap(wrap, to: scroll, view: view)
        }
        if coordinator.text != text {
            coordinator.text = text
            view.string = text
            // A different response starts at its top and its left edge.
            view.scroll(.zero)
        }
    }

    /// Stands in for "no limit" along an axis. AppKit's own documentation uses
    /// `FLT_MAX` here; a `Double` maximum can overflow once the insets are added.
    private static let unbounded = CGFloat(Float.greatestFiniteMagnitude)

    /// Wrapping tracks the scroll view's width; not wrapping lets the text run as
    /// wide as its longest line and turns on the horizontal scroller.
    private static func applyWrap(_ wrap: Bool, to scroll: NSScrollView, view: NSTextView) {
        guard let container = view.textContainer else { return }
        scroll.hasHorizontalScroller = !wrap
        view.isHorizontallyResizable = !wrap
        view.autoresizingMask = wrap ? [.width] : []
        container.widthTracksTextView = wrap
        if wrap {
            let width = scroll.contentSize.width
            // Zero before the view has been laid out: the container follows the
            // view's width from then on, so there is nothing to set yet.
            if width > 0 {
                view.setFrameSize(NSSize(width: width, height: view.frame.height))
                container.containerSize = NSSize(width: width, height: unbounded)
            }
        } else {
            container.containerSize = NSSize(width: unbounded, height: unbounded)
        }
        // No `sizeToFit()`: it lays out everything at once. Changing the
        // container's size invalidates the layout, and the view resizes itself as
        // the lines are laid out.
        view.needsDisplay = true
    }
}

/// The text view, which answers ⌘F itself while it has the keyboard. The window's
/// menu has no Find item for it to ride on, and the key would otherwise do nothing.
final class ResponseNSTextView: NSTextView {
    func showFindBar() {
        window?.makeFirstResponder(self)
        let item = NSMenuItem()
        item.tag = Int(NSFindPanelAction.showFindPanel.rawValue)
        performFindPanelAction(item)
    }

    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        // Only when this view is the one being typed into: every response view in
        // the window is asked, and the first to say yes would take the key.
        if window?.firstResponder === self,
           event.modifierFlags.intersection(.deviceIndependentFlagsMask) == .command,
           event.charactersIgnoringModifiers?.lowercased() == "f" {
            showFindBar()
            return true
        }
        return super.performKeyEquivalent(with: event)
    }
}
