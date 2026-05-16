import AppKit
import ApplicationServices
import CoreGraphics

// Many Chromium-derived browsers (Helium for one) do not expose the
// PiP playback controls through AX; the only buttons in the subtree
// are the macOS traffic-light close/min/zoom decorations. The next
// most reliable channel is to synthesize the standard HTML5 video
// shortcut keys (J/K/L) and post them directly to the browser's
// process, where the renderer routes them to the focused PiP video.
//
// PID-targeted CGEvent posts deliver events to the target process
// without taking focus away from whatever app the user is currently
// using, so the typing experience in the source app is undisturbed.
@MainActor
enum MediaControls {

    static func skipBack(in target: AXUIElement) -> Bool {
        postKey(target: target, keycode: KeyCode.j, tag: "skipBack")
    }

    static func skipForward(in target: AXUIElement) -> Bool {
        postKey(target: target, keycode: KeyCode.l, tag: "skipForward")
    }

    static func togglePlay(in target: AXUIElement) -> Bool {
        postKey(target: target, keycode: KeyCode.k, tag: "togglePlay")
    }

    private enum KeyCode {
        static let j: CGKeyCode = 38
        static let k: CGKeyCode = 40
        static let l: CGKeyCode = 37
        static let space: CGKeyCode = 49
    }

    private static func postKey(target: AXUIElement, keycode: CGKeyCode, tag: String) -> Bool {
        var pid: pid_t = 0
        let pidStatus = AXUIElementGetPid(target, &pid)
        guard pidStatus == .success, pid > 0 else {
            DetectLog.line("MediaControls.\(tag): could not read target pid (status=\(pidStatus.rawValue))")
            return false
        }

        // Bring the PiP forward without stealing keyboard focus from
        // the user's current app. AXRaise reorders the window stack
        // for the target process so its renderer puts the key event
        // into the right page.
        _ = AXUIElementPerformAction(target, kAXRaiseAction as CFString)

        let source = CGEventSource(stateID: .hidSystemState)
        guard let down = CGEvent(keyboardEventSource: source, virtualKey: keycode, keyDown: true),
              let up = CGEvent(keyboardEventSource: source, virtualKey: keycode, keyDown: false) else {
            DetectLog.line("MediaControls.\(tag): CGEvent creation failed")
            return false
        }
        down.postToPid(pid)
        up.postToPid(pid)
        DetectLog.line("MediaControls.\(tag): posted keycode=\(keycode) to pid=\(pid)")
        return true
    }
}
