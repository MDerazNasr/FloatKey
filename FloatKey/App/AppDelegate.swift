import SwiftUI
import AppKit
import ApplicationServices
import ServiceManagement

// AppDelegate owns the long-lived AppState and any AppKit resources
// (settings window, future detector, overlay, hotkey listener) that
// outlive any single SwiftUI view. SettingsLink / Settings scene are
// avoided because they are unreliable inside MenuBarExtra on macOS 14+.
@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, HotkeyDelegate, MotionEngineDelegate {

    let state = AppState()
    private let detector = WindowDetector()
    private let overlay = OverlayWindow()
    private let hud = HUDController()
    private lazy var hotkeyListener = HotkeyListener(delegate: self)
    private lazy var motionEngine = MotionEngine(delegate: self)
    private var heldArrow: ArrowDirection?
    private var heldShift: Bool = false

    // Snapped frame remembered at detect time; resize-mode R returns
    // the window to it. Cleared whenever a new detect succeeds or the
    // session ends so it never refers to a stale window.
    private var snappedFrame: CGRect?

    // Spec-fixed bounds; max scales with the screen the window lives on.
    private static let minSize = CGSize(width: 160, height: 90)

    // Held for the lifetime of a detect/move/resize session. Cleared
    // when the session ends (ESC or window-closed) so a stale reference
    // is never written to.
    private(set) var targetWindow: AXUIElement?

    private var settingsWindow: NSWindow?
    private var hotkeyRetryTask: Task<Void, Never>?

    // Display-link-driven poller that keeps the overlay glued to the
    // target window whenever its AX frame changes (mouse drag, browser
    // refit, etc.). Stops automatically when the target is cleared.
    private var trackerLink: CADisplayLink?

    func applicationDidFinishLaunching(_ notification: Notification) {
        registerDefaults()
        migrateBrowserPriority()
        promptForAccessibilityIfNeeded()
        applyLaunchAtLogin(enabled: UserDefaults.standard.bool(forKey: Settings.Keys.launchAtLogin))
        applyDockIconPolicy()
        observeDockIconSetting()
        let installed = hotkeyListener.start()
        if !installed {
            startHotkeyRetryLoop()
        }
    }

    // Activation policy toggles the Dock icon and the app-wide menu
    // bar at runtime. .regular gives both; .accessory gives neither
    // while keeping the MenuBarExtra alive. Applied at launch and
    // again whenever the user flips the toggle.
    private func applyDockIconPolicy() {
        let show = UserDefaults.standard.bool(forKey: Settings.Keys.showDockIcon)
        NSApp.setActivationPolicy(show ? .regular : .accessory)
    }

    private func observeDockIconSetting() {
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(userDefaultsDidChange),
            name: UserDefaults.didChangeNotification,
            object: nil
        )
    }

    @objc private func userDefaultsDidChange(_ note: Notification) {
        applyDockIconPolicy()
    }

    // Existing installs have a persisted priority array from a prior
    // launch. UserDefaults.register only fills missing keys, so adding
    // a new supported browser (e.g. Helium) would never reach those
    // users. This appends any new spec browsers the user hasn't seen,
    // preserving their current ordering.
    private func migrateBrowserPriority() {
        let defaults = UserDefaults.standard
        guard let stored = defaults.array(forKey: Settings.Keys.browserPriority) as? [String] else { return }
        let known = Set(stored)
        let missing = Settings.Defaults.browserPriority.filter { !known.contains($0) }
        guard !missing.isEmpty else { return }
        defaults.set(stored + missing, forKey: Settings.Keys.browserPriority)
    }

    // If AX permission is granted after launch, the tap created at
    // launch returned nil and the global hotkey is dead until restart.
    // Polling lets the listener install itself as soon as the user
    // grants access, no relaunch required.
    private func startHotkeyRetryLoop() {
        hotkeyRetryTask?.cancel()
        hotkeyRetryTask = Task { [weak self] in
            for _ in 0..<60 {
                try? await Task.sleep(for: .seconds(2))
                if Task.isCancelled { return }
                guard let self = self else { return }
                if self.hotkeyListener.start() {
                    return
                }
            }
        }
    }

    func showSettings() {
        if let existing = settingsWindow {
            activate()
            existing.makeKeyAndOrderFront(nil)
            return
        }

        let hosting = NSHostingController(rootView: SettingsView())
        let window = NSWindow(contentViewController: hosting)
        window.title = "FloatKey Settings"
        window.styleMask = [.titled, .closable, .miniaturizable]
        window.isReleasedWhenClosed = false
        window.setContentSize(NSSize(width: 520, height: 420))
        window.center()
        settingsWindow = window

        activate()
        window.makeKeyAndOrderFront(nil)
    }

    func detectWindow() {
        guard state.isEnabled else { return }
        // Cheap retry path: if the menu-driven detect runs while the
        // global tap is missing (AX granted post-launch), this gets the
        // arrow keys hijacking the browser fixed before the user
        // notices.
        _ = hotkeyListener.start()
        switch detector.detect() {
        case .success(let window):
            targetWindow = window
            state.enterDetect()
            if let frame = AXWindowIO.frame(window) {
                snappedFrame = frame
                overlay.show(around: frame, color: OverlayPalette.detect)
                if UserDefaults.standard.bool(forKey: Settings.Keys.showHUDOnDetect) {
                    hud.show(text: HUDText.detect, near: frame)
                }
            }
            startTracker()
            NSLog("FloatKey: detected floating window")
        case .failure(let err):
            targetWindow = nil
            snappedFrame = nil
            state.exitToIdle()
            overlay.hide()
            if UserDefaults.standard.bool(forKey: Settings.Keys.showHUDOnDetect) {
                hud.show(text: HUDText.none, near: nil)
            }
            NSSound.beep()
            NSLog("FloatKey: detect failed: \(err)")
        }
    }

    func clearTarget() {
        targetWindow = nil
        snappedFrame = nil
        state.exitToIdle()
        overlay.hide()
        hud.hide()
        motionEngine.stop()
        stopTracker()
        heldArrow = nil
    }

    private func startTracker() {
        if trackerLink != nil { return }
        let screen = NSScreen.main ?? NSScreen.screens.first
        guard let link = screen?.displayLink(target: self, selector: #selector(trackerTick(_:))) else { return }
        link.add(to: .main, forMode: .common)
        trackerLink = link
    }

    private func stopTracker() {
        trackerLink?.invalidate()
        trackerLink = nil
    }

    @objc private func trackerTick(_ link: CADisplayLink) {
        guard let target = targetWindow else {
            stopTracker()
            return
        }
        guard AXWindowIO.isAlive(target) else {
            // Window closed mid-session: silently exit per spec gotcha 4.
            clearTarget()
            return
        }
        if AXWindowIO.isMinimized(target) {
            overlay.hide()
            return
        }
        guard let frame = AXWindowIO.frame(target) else { return }
        overlay.show(around: frame, color: colorForMode())
    }

    private func colorForMode() -> NSColor {
        switch state.mode {
        case .move: return OverlayPalette.move
        case .resize: return OverlayPalette.resize
        default: return OverlayPalette.detect
        }
    }

    // Seeds UserDefaults so first-run reads in feature code return spec
    // defaults even before the user opens settings. register(defaults:)
    // installs values without overwriting anything the user has already
    // set, so this is safe to call on every launch.
    private func registerDefaults() {
        UserDefaults.standard.register(defaults: [
            Settings.Keys.speed: Settings.Defaults.speed,
            Settings.Keys.fluidity: Settings.Defaults.fluidity,
            Settings.Keys.holdAcceleration: Settings.Defaults.holdAcceleration,
            Settings.Keys.resizeStep: Settings.Defaults.resizeStep,
            Settings.Keys.launchAtLogin: Settings.Defaults.launchAtLogin,
            Settings.Keys.showHUDOnDetect: Settings.Defaults.showHUDOnDetect,
            Settings.Keys.detectHotkey: Settings.Defaults.detectHotkey,
            Settings.Keys.browserPriority: Settings.Defaults.browserPriority,
            Settings.Keys.enabled: Settings.Defaults.enabled,
            Settings.Keys.showDockIcon: Settings.Defaults.showDockIcon
        ])
    }

    // Surfaces the standard macOS prompt so the user can grant access
    // without first opening System Settings manually. Subsequent launches
    // are no-ops once permission is granted.
    private func promptForAccessibilityIfNeeded() {
        let key = kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String
        let opts: CFDictionary = [key: true] as CFDictionary
        _ = AXIsProcessTrustedWithOptions(opts)
    }

    func applyLaunchAtLogin(enabled: Bool) {
        guard #available(macOS 13.0, *) else { return }
        do {
            if enabled {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
        } catch {
            // Non-fatal; user can retry via the settings toggle.
            NSLog("FloatKey: launch-at-login update failed: \(error.localizedDescription)")
        }
    }

    private func activate() {
        if #available(macOS 14.0, *) {
            NSApp.activate()
        } else {
            NSApp.activate(ignoringOtherApps: true)
        }
    }

    // HotkeyDelegate

    var isEnabled: Bool { state.isEnabled }
    var isActive: Bool { state.isActive }

    func invokeDetect() { detectWindow() }

    func invokeExit() { clearTarget() }

    func invokeEnterMove() {
        state.enterMove()
        if state.mode == .move {
            overlay.updateColor(OverlayPalette.move)
            hudForCurrentMode()
        }
    }

    func invokeEnterResize() {
        state.enterResize()
        if state.mode == .resize {
            overlay.updateColor(OverlayPalette.resize)
            hudForCurrentMode()
        }
    }

    func invokeToggleResizeSubmode() {
        // No-op now that resize is a single unified mode. Kept on the
        // protocol so the Tab key still gets consumed in active mode
        // instead of leaking through to the focused browser.
    }

    private func hudForCurrentMode() {
        guard UserDefaults.standard.bool(forKey: Settings.Keys.showHUDOnDetect) else { return }
        let frame = targetWindow.flatMap { AXWindowIO.frame($0) }
        switch state.mode {
        case .move:
            hud.show(text: HUDText.move, near: frame)
        case .resize:
            hud.show(text: HUDText.resize, near: frame)
        case .detect:
            hud.show(text: HUDText.detect, near: frame)
        case .idle:
            hud.hide()
        }
    }

    func invokeResetSize() {
        guard let target = targetWindow, let snap = snappedFrame else { return }
        AXWindowIO.setSize(target, snap.size)
        AXWindowIO.setPosition(target, snap.origin)
        overlay.updateFrame(snap)
    }

    func invokeArrow(_ dir: ArrowDirection, shift: Bool, autorepeat: Bool) {
        guard let target = targetWindow, AXWindowIO.isAlive(target) else {
            clearTarget()
            return
        }

        switch state.mode {
        case .move:
            if autorepeat {
                heldShift = shift
                startContinuousMove(dir: dir)
            } else {
                singleStepMove(target: target, dir: dir)
            }
        case .resize:
            heldShift = shift
            // Resize is always discrete-per-keypress for predictability;
            // streaming a resize via the motion engine fights AX's
            // resize granularity in some browsers and produces jitter.
            resizeCornerDrag(target: target, dir: dir)
        default:
            break
        }
    }

    func invokeArrowUp(_ dir: ArrowDirection) {
        if heldArrow == dir {
            motionEngine.stop()
            heldArrow = nil
        }
    }

    func invokeMediaBack() {
        guard let target = targetWindow, AXWindowIO.isAlive(target) else { return }
        _ = MediaControls.skipBack(in: target)
    }

    func invokeMediaForward() {
        guard let target = targetWindow, AXWindowIO.isAlive(target) else { return }
        _ = MediaControls.skipForward(in: target)
    }

    func invokeMediaPlayPause() {
        guard let target = targetWindow, AXWindowIO.isAlive(target) else { return }
        _ = MediaControls.togglePlay(in: target)
    }

    func invokeToggleMinimize() {
        guard let target = targetWindow, AXWindowIO.isAlive(target) else { return }
        let currentlyMinimized = AXWindowIO.isMinimized(target)
        AXWindowIO.setMinimized(target, !currentlyMinimized)
        // Hide the overlay immediately when minimizing so it does not
        // float in the empty space the PiP just vacated. The tracker
        // tick will keep it hidden until the window is restored.
        if !currentlyMinimized {
            overlay.hide()
        }
    }

    private func singleStepMove(target: AXUIElement, dir: ArrowDirection) {
        guard let pos = AXWindowIO.position(target), let size = AXWindowIO.size(target) else { return }
        let step = Double(UserDefaults.standard.integer(forKey: Settings.Keys.speed))
        let v = dir.axUnitVector
        let proposed = CGPoint(x: pos.x + v.dx * step, y: pos.y + v.dy * step)
        let clamped = clampToVisibleFrame(point: proposed, size: size)
        AXWindowIO.setPosition(target, clamped)
        overlay.updateFrame(CGRect(origin: clamped, size: size))
    }

    private func startContinuousMove(dir: ArrowDirection) {
        if heldArrow == dir { return }
        heldArrow = dir
        motionEngine.start(direction: dir.axUnitVector)
    }

    private func clampToVisibleFrame(point: CGPoint, size: CGSize) -> CGPoint {
        guard let screen = NSScreen.main ?? NSScreen.screens.first else { return point }
        let frame = ScreenClamp.axVisibleFrame(for: screen)
        return ScreenClamp.clamp(point: point, size: size, to: frame)
    }

    // Resize anchors the corner closest to the screen edges and drags
    // the opposite corner with arrow keys. A window leaning right uses
    // a right-edge anchor so the left arrow grows it (away from the
    // edge) and the right arrow shrinks it (into the edge). Vertical
    // anchor follows the same rule independently.
    private func resizeCornerDrag(target: AXUIElement, dir: ArrowDirection) {
        guard let oldFrame = AXWindowIO.frame(target),
              let screen = NSScreen.main ?? NSScreen.screens.first else {
            DetectLog.line("resizeCornerDrag: AXWindowIO.frame or screen returned nil")
            return
        }
        let visible = ScreenClamp.axVisibleFrame(for: screen)
        let step = CGFloat(UserDefaults.standard.integer(forKey: Settings.Keys.resizeStep))

        let leftGap = oldFrame.origin.x - visible.origin.x
        let rightGap = (visible.origin.x + visible.width) - (oldFrame.origin.x + oldFrame.size.width)
        let topGap = oldFrame.origin.y - visible.origin.y
        let bottomGap = (visible.origin.y + visible.height) - (oldFrame.origin.y + oldFrame.size.height)

        let anchorRight = rightGap < leftGap
        let anchorBottom = bottomGap < topGap

        var newSize = oldFrame.size
        switch dir {
        case .left:
            // Grow when the window leans right, shrink when it leans left.
            newSize.width += anchorRight ? step : -step
        case .right:
            newSize.width += anchorRight ? -step : step
        case .up:
            newSize.height += anchorBottom ? step : -step
        case .down:
            newSize.height += anchorBottom ? -step : step
        }
        newSize = ScreenClamp.clamp(size: newSize, min: Self.minSize, max: currentMaxSize())

        // Re-pin the anchored corner so changes happen relative to the
        // edge nearest the screen boundary, not the origin.
        let oldRight = oldFrame.origin.x + oldFrame.size.width
        let oldBottom = oldFrame.origin.y + oldFrame.size.height
        var newOrigin = oldFrame.origin
        if anchorRight { newOrigin.x = oldRight - newSize.width }
        if anchorBottom { newOrigin.y = oldBottom - newSize.height }

        let newFrame = CGRect(origin: newOrigin, size: newSize)
        let anchorTag = "\(anchorBottom ? "B" : "T")\(anchorRight ? "R" : "L")"
        applyResize(target: target, oldFrame: oldFrame, newFrame: newFrame, tag: "anchor=\(anchorTag) \(dir)")
    }

    // Writes size first (so the window can grow before we re-anchor)
    // then position, reads both back, logs the AX status codes plus
    // the round-tripped frame so we can tell whether AX accepted the
    // write or the browser clamped it.
    private func applyResize(target: AXUIElement, oldFrame: CGRect, newFrame: CGRect, tag: String) {
        let sizeStatus = AXWindowIO.setSize(target, newFrame.size)
        let posStatus = AXWindowIO.setPosition(target, newFrame.origin)

        let actual = AXWindowIO.frame(target) ?? newFrame
        DetectLog.line("resize \(tag) old=\(rectDesc(oldFrame)) requested=\(rectDesc(newFrame)) actual=\(rectDesc(actual)) sizeStatus=\(sizeStatus.rawValue) posStatus=\(posStatus.rawValue)")

        overlay.updateFrame(actual)
    }

    private func rectDesc(_ r: CGRect) -> String {
        "(\(Int(r.origin.x)),\(Int(r.origin.y)) \(Int(r.size.width))x\(Int(r.size.height)))"
    }

    private func currentMaxSize() -> CGSize {
        guard let screen = NSScreen.main ?? NSScreen.screens.first else {
            return CGSize(width: 4096, height: 4096)
        }
        let frame = ScreenClamp.axVisibleFrame(for: screen)
        return CGSize(width: frame.width * 0.8, height: frame.height * 0.8)
    }

    // MotionEngineDelegate

    var fluidityCurve: FluidityCurve {
        FluidityCurve.from(fluidity: UserDefaults.standard.integer(forKey: Settings.Keys.fluidity))
    }

    var baseStep: Int {
        UserDefaults.standard.integer(forKey: Settings.Keys.speed)
    }

    var holdAcceleration: Int {
        UserDefaults.standard.integer(forKey: Settings.Keys.holdAcceleration)
    }

    func applyDelta(_ delta: CGVector) {
        guard let target = targetWindow, AXWindowIO.isAlive(target) else {
            clearTarget()
            motionEngine.stop()
            heldArrow = nil
            return
        }
        guard let pos = AXWindowIO.position(target), let size = AXWindowIO.size(target) else { return }

        let proposed = CGPoint(x: pos.x + delta.dx, y: pos.y + delta.dy)

        switch state.mode {
        case .move:
            let clamped = clampToVisibleFrame(point: proposed, size: size)
            AXWindowIO.setPosition(target, clamped)
            overlay.updateFrame(CGRect(origin: clamped, size: size))
        case .resize:
            // Branch 10 swaps in resize behavior.
            break
        default:
            motionEngine.stop()
            heldArrow = nil
        }
    }
}
