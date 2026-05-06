import SwiftUI

@main
struct FloatKeyApp: App {
    var body: some Scene {
        MenuBarExtra("FloatKey", systemImage: "square.dashed") {
            Text("FloatKey scaffold")
            Divider()
            Button("Settings...") {
                openSettingsWindow()
            }
            .keyboardShortcut(",")
            Divider()
            Button("Quit") { NSApp.terminate(nil) }
                .keyboardShortcut("q")
        }
        .menuBarExtraStyle(.menu)

        // Fully qualified to avoid collision with our own Settings enum
        // (Model/Settings.swift). SwiftUI.Settings declares the scene
        // that backs the standard macOS settings window.
        SwiftUI.Settings {
            SettingsView()
        }
    }

    // LSUIElement apps are not active by default, so the Settings
    // window opens behind everything unless we activate first. The
    // showSettingsWindow: selector is the macOS 13+ entry point that
    // SwiftUI's Settings scene responds to.
    private func openSettingsWindow() {
        NSApp.activate(ignoringOtherApps: true)
        NSApp.sendAction(Selector(("showSettingsWindow:")), to: nil, from: nil)
    }
}
