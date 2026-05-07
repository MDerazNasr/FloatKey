import SwiftUI

@main
struct FloatKeyApp: App {
    var body: some Scene {
        MenuBarExtra("FloatKey", systemImage: "square.dashed") {
            Text("FloatKey scaffold")
            Divider()
            settingsMenuItem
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

    // SettingsLink is the canonical opener on macOS 14+ and works in
    // LSUIElement apps where the responder-chain selector path can fail
    // (no app main menu means showSettingsWindow: has no target). The
    // older selector remains as a macOS 13 fallback.
    @ViewBuilder
    private var settingsMenuItem: some View {
        if #available(macOS 14.0, *) {
            SettingsLink {
                Text("Settings...")
            }
            .keyboardShortcut(",")
        } else {
            Button("Settings...") {
                NSApp.activate(ignoringOtherApps: true)
                NSApp.sendAction(Selector(("showSettingsWindow:")), to: nil, from: nil)
            }
            .keyboardShortcut(",")
        }
    }
}
