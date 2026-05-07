import SwiftUI
import AppKit

// Captures a key combination for the detect hotkey. Writes through the
// supplied Binding (which is @AppStorage in the call site) so the new
// value is persisted immediately. Branch 6 (HotkeyListener) reads the
// same UserDefaults key when it registers the global CGEvent tap, so
// this recorder is sufficient on its own to remap detect.
struct HotkeyRecorder: View {

    @Binding var hotkey: String
    let defaultValue: String

    @State private var isRecording = false
    @State private var monitor: Any?

    var body: some View {
        HStack(spacing: 8) {
            if isRecording {
                Text("press a combination · ESC cancels")
                    .font(.callout)
                    .foregroundStyle(.orange)
                Button("Cancel") { stopRecording() }
            } else {
                keyCap(prettyHotkey(hotkey))
                Button("Remap...") { startRecording() }
                Button("Reset") {
                    hotkey = defaultValue
                }
                .disabled(hotkey == defaultValue)
            }
        }
        .onDisappear { stopRecording() }
    }

    private func startRecording() {
        guard !isRecording else { return }
        isRecording = true
        monitor = NSEvent.addLocalMonitorForEvents(matching: [.keyDown]) { event in
            // ESC cancels the recording without saving.
            if event.keyCode == 53 {
                stopRecording()
                return nil
            }

            let mods = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
            // Reject combos with no modifier so single-letter keys cannot
            // shadow normal typing once the global hotkey is wired up.
            guard mods.contains(.command) || mods.contains(.option) || mods.contains(.control) else {
                NSSound.beep()
                return nil
            }

            var parts: [String] = []
            if mods.contains(.command) { parts.append("cmd") }
            if mods.contains(.shift) { parts.append("shift") }
            if mods.contains(.option) { parts.append("opt") }
            if mods.contains(.control) { parts.append("ctrl") }
            if let chars = event.charactersIgnoringModifiers?.lowercased(),
               let first = chars.first {
                parts.append(String(first))
            }

            hotkey = parts.joined(separator: "+")
            stopRecording()
            return nil
        }
    }

    private func stopRecording() {
        if let m = monitor {
            NSEvent.removeMonitor(m)
            monitor = nil
        }
        isRecording = false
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

// Free function so ShortcutsTab can render existing rows without
// instantiating a recorder. Keeps both views in sync on the format.
func prettyHotkey(_ raw: String) -> String {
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
