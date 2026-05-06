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
                    HStack(spacing: 8) {
                        keyCap(prettyDetect)
                        Button("Remap...") {}
                            .disabled(true)
                            .help("Available once HotkeyListener lands")
                    }
                }
                LabeledContent("Open settings window") { keyCap("⌘,") }
                LabeledContent("Quit FloatKey") { keyCap("⌘Q") }
            }

            Section("Detect mode") {
                LabeledContent("Enter Move mode") { keyCap("M") }
                LabeledContent("Enter Resize mode") { keyCap("S") }
                LabeledContent("Exit to IDLE") { keyCap("ESC") }
            }

            Section("Move mode") {
                LabeledContent("Single step nudge") { keyCap("↑ ↓ ← →") }
                LabeledContent("Continuous with easing") { keyCap("hold ↑ ↓ ← →") }
                LabeledContent("Switch to Resize") { keyCap("S") }
                LabeledContent("Exit to IDLE") { keyCap("ESC") }
            }

            Section("Resize mode") {
                LabeledContent("Toggle Edges / Scale") { keyCap("Tab") }
                LabeledContent("Reset to last snapped size") { keyCap("R") }
                LabeledContent("Invert edge / uniform scale") { keyCap("⇧ + arrow") }
                LabeledContent("Switch to Move") { keyCap("M") }
                LabeledContent("Exit to IDLE") { keyCap("ESC") }
            }
        }
        .formStyle(.grouped)
        .scrollContentBackground(.hidden)
    }

    // Convert the persisted plain-text hotkey identifier ("cmd+shift+f")
    // into a glyph string the user actually recognizes.
    private var prettyDetect: String {
        prettyHotkey(detectHotkey)
    }

    private func prettyHotkey(_ raw: String) -> String {
        let parts = raw.lowercased().split(separator: "+").map(String.init)
        var glyphs: [String] = []
        for p in parts {
            switch p {
            case "cmd", "command": glyphs.append("⌘")
            case "shift": glyphs.append("⇧")
            case "opt", "option", "alt": glyphs.append("⌥")
            case "ctrl", "control": glyphs.append("⌃")
            default: glyphs.append(p.uppercased())
            }
        }
        return glyphs.joined()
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
