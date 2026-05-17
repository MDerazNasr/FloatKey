import SwiftUI

// Tab 2 per spec section 5.2 / section 8. Detect is the only
// remappable shortcut; mode keys (M, S, Tab, ESC) are fixed and shown
// read-only. Actual rebind UI lands with HotkeyListener since the
// recorder needs a CGEvent tap to capture keystrokes safely.
struct ShortcutsTab: View {

    @AppStorage(Settings.Keys.detectHotkey) private var detectHotkey: String = Settings.Defaults.detectHotkey

    var body: some View {
        Form {
            Section("Global") {
                LabeledContent("Detect floating window") {
                    HotkeyRecorder(
                        hotkey: $detectHotkey,
                        defaultValue: Settings.Defaults.detectHotkey
                    )
                }
                LabeledContent("Open settings window") { keyCap("⌘,") }
                LabeledContent("Quit FloatKey") { keyCap("⌘Q") }
            }

            Section("Detect mode") {
                LabeledContent("Enter Move mode") { keyCap("M") }
                LabeledContent("Enter Resize / Control mode") { keyCap("S") }
                LabeledContent("Minimize / restore the floating window") { keyCap("H") }
                LabeledContent("Skip back 10 seconds") { keyCap("J") }
                LabeledContent("Play / pause") { keyCap("K") }
                LabeledContent("Skip forward 10 seconds") { keyCap("L") }
                LabeledContent("Exit to IDLE") { keyCap("ESC") }
            }

            Section("Move mode") {
                LabeledContent("Single step nudge") { keyCap("↑ ↓ ← →") }
                LabeledContent("Continuous with easing") { keyCap("hold ↑ ↓ ← →") }
                LabeledContent("Skip back 10 seconds") { keyCap("J") }
                LabeledContent("Play / pause") { keyCap("K") }
                LabeledContent("Skip forward 10 seconds") { keyCap("L") }
                LabeledContent("Minimize / restore the floating window") { keyCap("H") }
                LabeledContent("Switch to Resize / Control") { keyCap("S") }
                LabeledContent("Exit to IDLE") { keyCap("ESC") }
            }

            Section("Resize / Control mode") {
                LabeledContent("Drag the far corner") { keyCap("↑ ↓ ← →") }
                LabeledContent("Skip back 10 seconds") { keyCap("J") }
                LabeledContent("Play / pause") { keyCap("K") }
                LabeledContent("Skip forward 10 seconds") { keyCap("L") }
                LabeledContent("Minimize / restore the floating window") { keyCap("H") }
                LabeledContent("Reset to last snapped size") { keyCap("R") }
                LabeledContent("Switch to Move") { keyCap("M") }
                LabeledContent("Exit to IDLE") { keyCap("ESC") }
            }
        }
        .formStyle(.grouped)
        .scrollContentBackground(.hidden)
    }

    private func keyCap(_ text: String) -> some View {
        Text(text)
            .font(.system(.body, design: .monospaced))
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(
                RoundedRectangle(cornerRadius: 5)
                    .fill(Color(nsColor: .quaternaryLabelColor).opacity(0.6))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 5)
                    .stroke(Color(nsColor: .separatorColor), lineWidth: 0.5)
            )
    }
}

#Preview {
    ShortcutsTab()
        .frame(width: 520, height: 420)
}
