import SwiftUI

// Dropdown content for the FloatKey menu bar item. Layout follows
// spec section 5.1: master enable toggle, manual detect trigger,
// settings, quit. The detect item disables when the master toggle
// is off so the affordance matches the live state.
struct MenuBarView: View {

    @ObservedObject var appState: AppState
    let appDelegate: AppDelegate

    var body: some View {
        Toggle("Enabled", isOn: $appState.isEnabled)

        Button("Detect window") {
            appDelegate.detectWindow()
        }
        .keyboardShortcut("d", modifiers: [.command, .shift])
        .disabled(!appState.isEnabled)

        Divider()

        Button("Settings...") {
            appDelegate.showSettings()
        }
        .keyboardShortcut(",")

        Divider()

        Button("Quit FloatKey") {
            NSApp.terminate(nil)
        }
        .keyboardShortcut("q")
    }
}

// Spec section 5.1 icon states. Color tints follow the spec hex codes.
// Pulse animation for detect mode is left for a polish pass; the tint
// already gives a clear visual difference between modes.
struct MenuBarLabel: View {

    @ObservedObject var appState: AppState

    var body: some View {
        icon
            .opacity(appState.isEnabled ? 1.0 : 0.3)
    }

    @ViewBuilder
    private var icon: some View {
        switch appState.mode {
        case .idle:
            Text("FK")
                .font(.system(size: 13, weight: .bold, design: .rounded))
        case .detect:
            Image(systemName: "viewfinder")
                .foregroundStyle(detectTint)
        case .move:
            Image(systemName: "arrow.up.and.down.and.arrow.left.and.right")
                .foregroundStyle(moveTint)
        case .resize:
            Image(systemName: "arrow.up.left.and.arrow.down.right")
                .foregroundStyle(resizeTint)
        }
    }

    private var detectTint: Color {
        Color(red: 0x1D / 255.0, green: 0x4E / 255.0, blue: 0xD8 / 255.0)
    }

    private var moveTint: Color {
        Color(red: 0x00 / 255.0, green: 0x87 / 255.0, blue: 0x5A / 255.0)
    }

    private var resizeTint: Color {
        Color(red: 0xB4 / 255.0, green: 0x53 / 255.0, blue: 0x09 / 255.0)
    }
}
