import AppKit
import QuartzCore
import ApplicationServices

// CADisplayLink-driven motion ticker. Spec section 3.1 / gotcha 1:
// Timer fires off the main run loop and produces visible jitter; the
// display link fires in sync with the screen refresh rate and avoids it.
//
// The engine itself does not know about MOVE vs RESIZE; callers feed it
// a per-tick handler that does the AX write. Keeping the loop generic
// means the same engine drives both move-mode and resize-mode without
// duplicating the timing/easing logic.
@MainActor
final class MotionEngine {

    private weak var delegate: MotionEngineDelegate?
    private var displayLink: CADisplayLink?

    private var direction: CGVector = .zero
    private var elapsed: TimeInterval = 0
    private var lastTickTime: CFTimeInterval = 0

    // Time over which the easing ramps from 0 to 1. After rampDuration
    // the engine is at full speed (and, for spring, has settled).
    private let rampDuration: TimeInterval = 0.4

    init(delegate: MotionEngineDelegate) {
        self.delegate = delegate
    }

    func start(direction: CGVector) {
        guard !direction.isZero else { return }
        self.direction = direction
        self.elapsed = 0
        self.lastTickTime = CACurrentMediaTime()
        startDisplayLink()
    }

    func stop() {
        displayLink?.invalidate()
        displayLink = nil
        direction = .zero
        elapsed = 0
    }

    private func startDisplayLink() {
        if displayLink != nil { return }
        // macOS routes display-link creation through NSScreen so the
        // tick rate matches the screen the user is interacting with.
        // Falls back to the first screen when no main screen is set.
        let screen = NSScreen.main ?? NSScreen.screens.first
        guard let link = screen?.displayLink(target: self, selector: #selector(tick(_:))) else { return }
        link.add(to: .main, forMode: .common)
        displayLink = link
    }

    @objc private func tick(_ link: CADisplayLink) {
        let now = CACurrentMediaTime()
        let dt = max(0, now - lastTickTime)
        lastTickTime = now
        elapsed += dt

        guard let delegate = delegate else { return }

        let curve = delegate.fluidityCurve
        let raw = elapsed / rampDuration
        let eased = curve.apply(raw)

        let baseStep = Double(delegate.baseStep)
        let maxAccel = Double(delegate.holdAcceleration)
        // After the ramp completes, hold steady at maxAccel rather than
        // continuing to scale up: eased is clamped at 1 for non-spring
        // curves; for spring it can overshoot briefly which is the
        // intended "elastic" feel.
        let speedMultiplier = max(0, eased)
        let stepMagnitude = baseStep * speedMultiplier * maxAccel * dt * 60.0

        let dx = direction.dx * stepMagnitude
        let dy = direction.dy * stepMagnitude
        delegate.applyDelta(CGVector(dx: dx, dy: dy))
    }
}

// Delegate keeps MotionEngine free of AppState and AX details so it
// can be stepped manually in tests by feeding fake delegates.
@MainActor
protocol MotionEngineDelegate: AnyObject {
    var fluidityCurve: FluidityCurve { get }
    var baseStep: Int { get }
    var holdAcceleration: Int { get }
    func applyDelta(_ delta: CGVector)
}

extension FluidityCurve {
    func apply(_ t: Double) -> Double {
        switch self {
        case .linear: return Easing.linear(t)
        case .easeInOutCubic: return Easing.easeInOutCubic(t)
        case .spring: return SpringPhysics.underdamped(t)
        }
    }
}

extension CGVector {
    var isZero: Bool { dx == 0 && dy == 0 }
}

// Clamping helpers used by move-mode and resize-mode to keep windows on
// the owning screen. Spec gotcha 7: spring overshoot must be clamped to
// the screen's visibleFrame after every tick. Pure functions so they
// stay testable without @MainActor isolation.
enum ScreenClamp {

    static func clamp(point: CGPoint, size: CGSize, to visibleFrame: CGRect) -> CGPoint {
        let maxX = visibleFrame.maxX - size.width
        let maxY = visibleFrame.maxY - size.height
        return CGPoint(
            x: max(visibleFrame.minX, min(maxX, point.x)),
            y: max(visibleFrame.minY, min(maxY, point.y))
        )
    }

    static func clamp(size: CGSize, min minSize: CGSize, max maxSize: CGSize) -> CGSize {
        CGSize(
            width: max(minSize.width, min(maxSize.width, size.width)),
            height: max(minSize.height, min(maxSize.height, size.height))
        )
    }

    // AX coordinates put origin at top-left, so the AX visibleFrame
    // for a screen is constructed from NSScreen's frame and the
    // bottom-anchored visibleFrame inset.
    static func axVisibleFrame(for screen: NSScreen) -> CGRect {
        let total = screen.frame
        let visible = screen.visibleFrame
        let inset = visible.minY - total.minY
        return CGRect(
            x: visible.origin.x,
            y: total.height - visible.height - inset,
            width: visible.width,
            height: visible.height
        )
    }
}
