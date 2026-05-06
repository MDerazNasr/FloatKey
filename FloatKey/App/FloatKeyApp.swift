import SwiftUI

@main
struct FloatKeyApp: App {
    var body: some Scene {
        MenuBarExtra("FloatKey", systemImage: "square.dashed") {
            Text("FloatKey scaffold")
            Divider()
            Button("Quit") { NSApp.terminate(nil) }
                .keyboardShortcut("q")
        }
        .menuBarExtraStyle(.menu)
    }
}
