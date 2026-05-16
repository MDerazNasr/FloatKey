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
        if press(in: target, matchingAny: backHints, tag: "skipBack") { return true }
        return pressByPosition(in: target, role: .skipBack, tag: "skipBack")
    }

    static func skipForward(in target: AXUIElement) -> Bool {
        if press(in: target, matchingAny: forwardHints, tag: "skipForward") { return true }
        return pressByPosition(in: target, role: .skipForward, tag: "skipForward")
    }

    static func togglePlay(in target: AXUIElement) -> Bool {
        if press(in: target, matchingAny: playPauseHints, tag: "togglePlay") { return true }
        return pressByPosition(in: target, role: .playPause, tag: "togglePlay")
    }

    private enum ControlRole { case skipBack, playPause, skipForward }

    // Positional fallback for browsers (Helium) whose PiP buttons have
    // no AX title/description. Sort all AXButtons in the PiP subtree
    // by x then by y to get a stable horizontal control strip, then
    // pick by role assuming the Chromium-standard layout
    // [back, play/pause, forward].
    private static func pressByPosition(in element: AXUIElement, role: ControlRole, tag: String) -> Bool {
        let buttons = collectButtons(in: element)
            .sorted { lhs, rhs in
                if abs(lhs.frame.midY - rhs.frame.midY) > 8 { return lhs.frame.midY < rhs.frame.midY }
                return lhs.frame.midX < rhs.frame.midX
            }

        guard !buttons.isEmpty else {
            DetectLog.line("MediaControls.\(tag): positional fallback found no buttons")
            return false
        }

        // Keep only buttons living on the bottom-most row, which is
        // where Chromium PiPs put the playback controls.
        let bottomY = buttons.last!.frame.midY
        let row = buttons.filter { abs($0.frame.midY - bottomY) < 8 }
            .sorted { $0.frame.midX < $1.frame.midX }

        let pick: ButtonInfo?
        switch role {
        case .skipBack:    pick = row.first
        case .skipForward: pick = row.last
        case .playPause:
            if row.count >= 3 { pick = row[row.count / 2] }
            else if row.count == 2 { pick = row[1] }
            else { pick = row.first }
        }

        guard let button = pick else {
            DetectLog.line("MediaControls.\(tag): positional fallback could not assign \(role)")
            return false
        }
        let status = AXUIElementPerformAction(button.element, kAXPressAction as CFString)
        DetectLog.line("MediaControls.\(tag): positional fallback pressed button at \(rectDesc(button)) status=\(status.rawValue)")
        return status == .success
    }

    private struct ButtonInfo { let element: AXUIElement; let frame: CGRect }

    private static func collectButtons(in element: AXUIElement, depth: Int = 0, acc: inout [ButtonInfo]) {
        if depth > 12 { return }
        var childrenRef: CFTypeRef?
        AXUIElementCopyAttributeValue(element, kAXChildrenAttribute as CFString, &childrenRef)
        guard let children = childrenRef as? [AXUIElement] else { return }
        for child in children {
            if stringAttr(child, kAXRoleAttribute) == (kAXButtonRole as String),
               let p = readPoint(child, attr: kAXPositionAttribute),
               let s = readSize(child) {
                acc.append(ButtonInfo(element: child, frame: CGRect(origin: p, size: s)))
            }
            collectButtons(in: child, depth: depth + 1, acc: &acc)
        }
    }

    private static func collectButtons(in element: AXUIElement) -> [ButtonInfo] {
        var acc: [ButtonInfo] = []
        collectButtons(in: element, depth: 0, acc: &acc)
        return acc
    }

    private static func readPoint(_ element: AXUIElement, attr: String) -> CGPoint? {
        var ref: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, attr as CFString, &ref) == .success,
              let value = ref, CFGetTypeID(value) == AXValueGetTypeID() else { return nil }
        var p = CGPoint.zero
        AXValueGetValue(value as! AXValue, .cgPoint, &p)
        return p
    }

    private static func readSize(_ element: AXUIElement) -> CGSize? {
        var ref: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, kAXSizeAttribute as CFString, &ref) == .success,
              let value = ref, CFGetTypeID(value) == AXValueGetTypeID() else { return nil }
        var s = CGSize.zero
        AXValueGetValue(value as! AXValue, .cgSize, &s)
        return s
    }

    private static func rectDesc(_ b: ButtonInfo) -> String {
        "(\(Int(b.frame.origin.x)),\(Int(b.frame.origin.y)) \(Int(b.frame.width))x\(Int(b.frame.height)))"
    }

    private static func press(in element: AXUIElement, matchingAny hints: [String], tag: String) -> Bool {
        guard let button = findButton(in: element, matchingAny: hints) else {
            DetectLog.line("MediaControls.\(tag): no AX button matched \(hints). Dumping all buttons in subtree:")
            dumpButtons(in: element, depth: 0)
            return false
        }
        let status = AXUIElementPerformAction(button, kAXPressAction as CFString)
        DetectLog.line("MediaControls.\(tag): pressed button status=\(status.rawValue)")
        return status == .success
    }

    // Emits every AXButton in the subtree with its labels and frame,
    // so we can see what the real PiP exposes and extend the hint
    // lists or pick by position.
    private static func dumpButtons(in element: AXUIElement, depth: Int) {
        if depth > 12 { return }
        var childrenRef: CFTypeRef?
        AXUIElementCopyAttributeValue(element, kAXChildrenAttribute as CFString, &childrenRef)
        guard let children = childrenRef as? [AXUIElement] else { return }
        for child in children {
            if stringAttr(child, kAXRoleAttribute) == (kAXButtonRole as String) {
                let title = stringAttr(child, kAXTitleAttribute) ?? ""
                let desc = stringAttr(child, kAXDescriptionAttribute) ?? ""
                let help = stringAttr(child, kAXHelpAttribute) ?? ""
                let value = stringAttr(child, kAXValueAttribute) ?? ""
                let subrole = stringAttr(child, kAXSubroleAttribute) ?? ""
                let roleDesc = stringAttr(child, kAXRoleDescriptionAttribute) ?? ""
                let identifier = stringAttr(child, kAXIdentifierAttribute) ?? ""
                let pos = readPoint(child, attr: kAXPositionAttribute) ?? .zero
                let size = readSize(child) ?? .zero
                DetectLog.line("  button pos=(\(Int(pos.x)),\(Int(pos.y))) size=\(Int(size.width))x\(Int(size.height)) title=[\(title)] desc=[\(desc)] help=[\(help)] value=[\(value)] subrole=[\(subrole)] roleDesc=[\(roleDesc)] id=[\(identifier)]")
            }
            dumpButtons(in: child, depth: depth + 1)
        }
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
