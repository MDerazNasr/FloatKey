import SwiftUI

// Top-level settings window. Spec section 5.2 fixes four tabs in this
// order: Controls, Shortcuts, Browsers, About. Each tab is a separate
// file so this view stays a thin shell and individual tabs can grow
// without bumping into the 500-line ceiling.
struct SettingsView: View {
    var body: some View {
        TabView {
            ControlsTab()
                .tabItem { Label("Controls", systemImage: "slider.horizontal.3") }

            ShortcutsTab()
                .tabItem { Label("Shortcuts", systemImage: "keyboard") }

            BrowsersTab()
                .tabItem { Label("Browsers", systemImage: "safari") }

            AboutTab()
                .tabItem { Label("About", systemImage: "info.circle") }
        }
        .frame(width: 520, height: 420)
    }
}

#Preview {
    SettingsView()
}
