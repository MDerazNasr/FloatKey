import AppKit
import ApplicationServices

// Drives the PiP's own play/pause and seek buttons via AX. Synthesizing
// keystrokes to the browser would require the PiP to be focused first
// and would depend on JS handlers respecting the key; pressing the
// real AXButton through AXUIElementPerformAction is browser-agnostic
// and works whether or not the PiP currently has focus.
@MainActor
enum MediaControls {

    // Substring hints, lowercase, for the AX title/description of each
    // control button. Chromium uses verbose labels like "Skip backward
    // ten seconds"; Safari uses "Rewind". Adding more candidates is
    // cheap as new browsers land.
    private static let backHints = ["back ten", "skip backward", "rewind", "back 10"]
    private static let forwardHints = ["forward ten", "skip forward", "fast forward", "forward 10"]
    private static let playPauseHints = ["play", "pause"]

    static func skipBack(in target: AXUIElement) -> Bool {
        press(in: target, matchingAny: backHints, tag: "skipBack")
    }

    static func skipForward(in target: AXUIElement) -> Bool {
        press(in: target, matchingAny: forwardHints, tag: "skipForward")
    }

    static func togglePlay(in target: AXUIElement) -> Bool {
        press(in: target, matchingAny: playPauseHints, tag: "togglePlay")
    }

    private static func press(in element: AXUIElement, matchingAny hints: [String], tag: String) -> Bool {
        guard let button = findButton(in: element, matchingAny: hints) else {
            DetectLog.line("MediaControls.\(tag): no AX button matched \(hints)")
            return false
        }
        let status = AXUIElementPerformAction(button, kAXPressAction as CFString)
        DetectLog.line("MediaControls.\(tag): pressed button status=\(status.rawValue)")
        return status == .success
    }

    // Depth-first traversal that ranks matches by hint priority. Stops
    // at a reasonable depth so very deep AX trees do not stall the
    // hotkey thread.
    private static func findButton(in element: AXUIElement, matchingAny hints: [String], depth: Int = 0) -> AXUIElement? {
        if depth > 8 { return nil }

        var childrenRef: CFTypeRef?
        AXUIElementCopyAttributeValue(element, kAXChildrenAttribute as CFString, &childrenRef)
        guard let children = childrenRef as? [AXUIElement] else { return nil }

        for child in children {
            if matchesButton(child, hints: hints) {
                return child
            }
        }
        for child in children {
            if let found = findButton(in: child, matchingAny: hints, depth: depth + 1) {
                return found
            }
        }
        return nil
    }

    private static func matchesButton(_ element: AXUIElement, hints: [String]) -> Bool {
        guard let role = stringAttr(element, kAXRoleAttribute), role == (kAXButtonRole as String) else {
            return false
        }
        let label = [
            stringAttr(element, kAXTitleAttribute),
            stringAttr(element, kAXDescriptionAttribute),
            stringAttr(element, kAXHelpAttribute),
            stringAttr(element, kAXValueAttribute)
        ].compactMap { $0 }.joined(separator: " ").lowercased()
        return hints.contains { label.contains($0) }
    }

    private static func stringAttr(_ element: AXUIElement, _ attr: String) -> String? {
        var ref: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, attr as CFString, &ref) == .success else { return nil }
        return ref as? String
    }
}
