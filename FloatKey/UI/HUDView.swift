import SwiftUI
import AppKit

// Spec section 5.3: a transient panel that appears near the detected
// window, shows a state hint, and dismisses itself after 3 seconds or
// on the next mode entry. Non-activating so showing the HUD does not
// steal focus from the browser.
struct HUDContent: View {
    let text: String

    var body: some View {
        Text(text)
            .font(.system(size: 13, weight: .medium))
            .foregroundStyle(.white)
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
            .background(
                RoundedRectangle(cornerRadius: 10)
                    .fill(Color.black.opacity(0.78))
            )
            .fixedSize()
    }
}

@MainActor
final class HUDController {

    private var panel: NSPanel?
    private var hostingController: NSHostingController<HUDContent>?
    private var dismissTask: Task<Void, Never>?

    private let defaultDuration: TimeInterval = 3.0

    func show(text: String, near axRect: CGRect?, duration: TimeInterval? = nil) {
        let host = hostingController ?? NSHostingController(rootView: HUDContent(text: text))
        host.rootView = HUDContent(text: text)
        host.view.layer?.backgroundColor = NSColor.clear.cgColor

        let panel = panel ?? buildPanel()
        if self.panel == nil {
            panel.contentViewController = host
            self.panel = panel
            self.hostingController = host
        } else {
            panel.contentViewController = host
        }

        host.view.layoutSubtreeIfNeeded()
        let panelSize = host.view.fittingSize.width > 0 ? host.view.fittingSize : NSSize(width: 320, height: 36)
        panel.setContentSize(panelSize)

        let frame = anchorFrame(for: panelSize, near: axRect)
        panel.setFrame(frame, display: true)
        panel.orderFrontRegardless()

        scheduleDismiss(after: duration ?? defaultDuration)
    }

    func hide() {
        dismissTask?.cancel()
        dismissTask = nil
        panel?.orderOut(nil)
    }

    private func anchorFrame(for size: NSSize, near axRect: CGRect?) -> NSRect {
        guard let primary = NSScreen.screens.first else {
            return NSRect(origin: .zero, size: size)
        }

        // No detected window yet (e.g. "no floating window detected"):
        // center on the primary screen so the message is visible.
        guard let axRect = axRect else {
            return NSRect(
                x: primary.frame.midX - size.width / 2,
                y: primary.frame.midY - size.height / 2,
                width: size.width,
                height: size.height
            )
        }

        let appkitX = axRect.origin.x
        let appkitY = primary.frame.height - axRect.origin.y - axRect.height
        let hudX = appkitX + axRect.width / 2.0 - size.width / 2.0
        let hudY = appkitY - size.height - 12
        return NSRect(x: hudX, y: hudY, width: size.width, height: size.height)
    }

    private func scheduleDismiss(after seconds: TimeInterval) {
        dismissTask?.cancel()
        dismissTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(seconds))
            guard !Task.isCancelled else { return }
            await MainActor.run { self?.panel?.orderOut(nil) }
        }
    }

    private func buildPanel() -> NSPanel {
        let p = NSPanel(
            contentRect: NSRect(x: 0, y: 0, width: 320, height: 36),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        p.level = .floating
        p.isOpaque = false
        p.backgroundColor = .clear
        p.hasShadow = false
        p.isFloatingPanel = true
        p.becomesKeyOnlyIfNeeded = true
        p.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle]
        p.ignoresMouseEvents = true
        return p
    }
}

// Hint strings live here so MotionEngine, AppDelegate, and the HUD
// share one set of phrasings without copy-pasting through the file
// tree.
enum HUDText {
    static let detect = "FloatKey  ·  M move  ·  S resize/control  ·  J/K/L media  ·  H minimize"
    static let none = "no floating window detected"
    static let move = "MOVE  ·  arrows to move  ·  J/K/L media  ·  H minimize  ·  S resize/control  ·  ESC exit"
    static let resize = "RESIZE/CONTROL  ·  arrows drag the corner  ·  J back · K play/pause · L forward  ·  H minimize  ·  M move  ·  ESC exit"
}
