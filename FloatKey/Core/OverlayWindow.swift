import AppKit
import ApplicationServices

// 2px highlight around the detected window. The level must be
// floating+1 (spec gotcha 2): plain .floating sits behind the video
// window in some browsers and the user sees nothing.
//
// Coordinate conversion: AX returns frames in screen-top-left origin
// (y grows downward). AppKit windows are screen-bottom-left (y grows
// upward). The flip happens in axRectToScreen(_:on:) below.
@MainActor
final class OverlayWindow {

    private var window: NSWindow?
    private var contentView: OverlayContentView?

    func show(around axRect: CGRect, color: NSColor) {
        let window = window ?? buildWindow()
        let view = contentView ?? OverlayContentView(frame: .zero)
        if self.window == nil {
            window.contentView = view
            self.window = window
            self.contentView = view
        }

        let screenRect = axRectToScreen(axRect)
        window.setFrame(screenRect, display: false)
        view.frame = NSRect(origin: .zero, size: screenRect.size)
        view.color = color
        view.needsDisplay = true
        window.orderFrontRegardless()
    }

    func updateFrame(_ axRect: CGRect) {
        guard let window = window, let view = contentView else { return }
        let screenRect = axRectToScreen(axRect)
        window.setFrame(screenRect, display: false)
        view.frame = NSRect(origin: .zero, size: screenRect.size)
        view.needsDisplay = true
    }

    func updateColor(_ color: NSColor) {
        contentView?.color = color
    }

    func hide() {
        window?.orderOut(nil)
    }

    private func buildWindow() -> NSWindow {
        let w = NSWindow(
            contentRect: .zero,
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )
        w.level = NSWindow.Level(rawValue: NSWindow.Level.floating.rawValue + 1)
        w.isOpaque = false
        w.backgroundColor = .clear
        w.hasShadow = false
        w.ignoresMouseEvents = true
        w.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle, .fullScreenAuxiliary]
        return w
    }

    // AX uses the primary screen's top-left as origin and y grows
    // downward across the union of all displays. AppKit window frames
    // use the primary screen's bottom-left origin with y growing up.
    // For a window living on the primary display the conversion is a
    // simple flip against primary.frame.height.
    private func axRectToScreen(_ axRect: CGRect) -> NSRect {
        guard let primary = NSScreen.screens.first else { return axRect }
        let flippedY = primary.frame.height - axRect.origin.y - axRect.height
        return NSRect(
            x: axRect.origin.x,
            y: flippedY,
            width: axRect.width,
            height: axRect.height
        )
    }
}

// Spec section 5.1 colors. Defined here so the overlay and any future
// HUD share one palette without repeating hex literals.
enum OverlayPalette {
    static let detect = NSColor(srgbRed: 0x1D / 255.0, green: 0x4E / 255.0, blue: 0xD8 / 255.0, alpha: 1.0)
    static let move = NSColor(srgbRed: 0x00 / 255.0, green: 0x87 / 255.0, blue: 0x5A / 255.0, alpha: 1.0)
    static let resize = NSColor(srgbRed: 0xB4 / 255.0, green: 0x53 / 255.0, blue: 0x09 / 255.0, alpha: 1.0)
}

final class OverlayContentView: NSView {

    var color: NSColor = OverlayPalette.detect {
        didSet { needsDisplay = true }
    }

    var lineWidth: CGFloat = 2.0

    override var isFlipped: Bool { false }

    override func draw(_ dirtyRect: NSRect) {
        super.draw(dirtyRect)
        let inset = lineWidth / 2.0
        let path = NSBezierPath(rect: bounds.insetBy(dx: inset, dy: inset))
        path.lineWidth = lineWidth
        color.setStroke()
        path.stroke()
    }
}
