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
    private lazy var hotkeyListener = HotkeyListener(delegate: self)
    private lazy var motionEngine = MotionEngine(delegate: self)
    private var heldArrow: ArrowDirection?

    // Held for the lifetime of a detect/move/resize session. Cleared
    // when the session ends (ESC or window-closed) so a stale reference
    // is never written to.
    private(set) var targetWindow: AXUIElement?

    private var settingsWindow: NSWindow?

    func applicationDidFinishLaunching(_ notification: Notification) {
        registerDefaults()
        promptForAccessibilityIfNeeded()
        applyLaunchAtLogin(enabled: UserDefaults.standard.bool(forKey: Settings.Keys.launchAtLogin))
        hotkeyListener.start()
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
        switch detector.detect() {
        case .success(let window):
            targetWindow = window
            state.enterDetect()
            if let frame = AXWindowIO.frame(window) {
                overlay.show(around: frame, color: OverlayPalette.detect)
            }
            NSLog("FloatKey: detected floating window")
        case .failure(let err):
            targetWindow = nil
            state.exitToIdle()
            overlay.hide()
            NSSound.beep()
            NSLog("FloatKey: detect failed: \(err)")
        }
    }

    func clearTarget() {
        targetWindow = nil
        state.exitToIdle()
        overlay.hide()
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
            Settings.Keys.enabled: Settings.Defaults.enabled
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
        }
    }

    func invokeEnterResize() {
        state.enterResize()
        if case .resize = state.mode {
            overlay.updateColor(OverlayPalette.resize)
        }
    }

    func invokeToggleResizeSubmode() {
        state.toggleResizeSubmode()
    }

    func invokeResetSize() {
        // Wired in resize-mode branch.
    }

    func invokeArrow(_ dir: ArrowDirection, shift: Bool, autorepeat: Bool) {
        guard let target = targetWindow, AXWindowIO.isAlive(target) else {
            clearTarget()
            return
        }

        switch state.mode {
        case .move:
            if autorepeat {
                startContinuousMove(dir: dir)
            } else {
                singleStepMove(target: target, dir: dir)
            }
        case .resize:
            // Branch 10 wires resize arrow handling.
            break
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
