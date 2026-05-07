import SwiftUI
import AppKit
import ApplicationServices
import ServiceManagement

// AppDelegate owns the long-lived AppState and any AppKit resources
// (settings window, future detector, overlay, hotkey listener) that
// outlive any single SwiftUI view. SettingsLink / Settings scene are
// avoided because they are unreliable inside MenuBarExtra on macOS 14+.
@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, HotkeyDelegate {

    let state = AppState()
    private let detector = WindowDetector()
    private let overlay = OverlayWindow()
    private lazy var hotkeyListener = HotkeyListener(delegate: self)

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

    func invokeArrow(_ dir: ArrowDirection, shift: Bool) {
        // Wired in move-mode and resize-mode branches.
    }
}
