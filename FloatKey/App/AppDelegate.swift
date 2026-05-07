import SwiftUI
import AppKit
import ApplicationServices
import ServiceManagement

// AppDelegate owns the long-lived AppState and any AppKit resources
// (settings window, future detector, overlay, hotkey listener) that
// outlive any single SwiftUI view. SettingsLink / Settings scene are
// avoided because they are unreliable inside MenuBarExtra on macOS 14+.
@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {

    let state = AppState()

    private var settingsWindow: NSWindow?

    func applicationDidFinishLaunching(_ notification: Notification) {
        registerDefaults()
        promptForAccessibilityIfNeeded()
        applyLaunchAtLogin(enabled: UserDefaults.standard.bool(forKey: Settings.Keys.launchAtLogin))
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
        // WindowDetector lands on the next branch and replaces this
        // stub. For now a system beep gives audible confirmation that
        // the menu item routed correctly.
        NSSound.beep()
        NSLog("FloatKey: detectWindow invoked, no detector wired yet.")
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
}
