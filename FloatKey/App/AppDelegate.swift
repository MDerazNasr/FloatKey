import SwiftUI
import AppKit

// AppDelegate owns the settings window because SwiftUI.Settings +
// SettingsLink inside MenuBarExtra has been unreliable on macOS 14+
// (clicks dismiss the menu but the window never appears). AppKit
// NSWindow gives full control over activation order and lifecycle.
@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {

    private var settingsWindow: NSWindow?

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

    private func activate() {
        if #available(macOS 14.0, *) {
            NSApp.activate()
        } else {
            NSApp.activate(ignoringOtherApps: true)
        }
    }
}
