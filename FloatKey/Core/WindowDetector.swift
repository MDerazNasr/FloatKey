import Foundation
import AppKit
import ApplicationServices

// CandidateWindow snapshots the AX attributes we read once during
// detection so the filter / picker can be tested as pure functions
// without touching AXUIElement during unit tests.
struct CandidateWindow {
    let element: AXUIElement
    let size: CGSize
    let subrole: String?

    // Spec section 4.1: keep windows that are not AXStandardWindow OR
    // are smaller than 500x400. The OR is mandatory because Arc's
    // mini-player has a non-standard subrole AND can be wider than 500
    // depending on the user, while Safari's PiP is standard but small.
    static func passesFilter(_ candidate: CandidateWindow) -> Bool {
        let isNotStandard = candidate.subrole != (kAXStandardWindowSubrole as String)
        let isSmall = candidate.size.width < 500 && candidate.size.height < 400
        return isNotStandard || isSmall
    }

    static func smallestByArea(_ candidates: [CandidateWindow]) -> CandidateWindow? {
        candidates
            .filter(passesFilter)
            .min { lhs, rhs in
                (lhs.size.width * lhs.size.height) < (rhs.size.width * rhs.size.height)
            }
    }
}

// WindowDetector returns the AXUIElement of the floating mini-player,
// if any, of the topmost installed browser in the user's priority list.
// Caller is responsible for activation policy and overlay drawing; this
// type only does the AX dance.
@MainActor
final class WindowDetector {

    enum DetectError: Error {
        case noBrowserRunning
        case axQueryFailed
        case noFloatingWindow
    }

    func detect() -> Result<AXUIElement, DetectError> {
        guard AXIsProcessTrusted() else {
            NSLog("FloatKey/detect: AXIsProcessTrusted=false, grant Accessibility and relaunch")
            return .failure(.axQueryFailed)
        }
        NSLog("FloatKey/detect: AXIsProcessTrusted=true, proceeding")

        guard let pid = supportedBrowserPID() else {
            NSLog("FloatKey/detect: no supported browser running. Frontmost=\(NSWorkspace.shared.frontmostApplication?.bundleIdentifier ?? "<nil>")")
            return .failure(.noBrowserRunning)
        }
        let bid = NSRunningApplication(processIdentifier: pid)?.bundleIdentifier ?? "<unknown>"
        NSLog("FloatKey/detect: targeting pid=\(pid) bundle=\(bid)")
        return findFloatingWindow(in: pid)
    }

    // Picks the running browser PID by walking the user's priority
    // list. The frontmost browser wins if it is supported; otherwise
    // we fall back to the topmost-priority running supported app so
    // pressing detect from any context still finds a target.
    private func supportedBrowserPID() -> pid_t? {
        let priority = (UserDefaults.standard.array(forKey: Settings.Keys.browserPriority) as? [String])
            ?? Settings.Defaults.browserPriority

        if let front = NSWorkspace.shared.frontmostApplication,
           let bid = front.bundleIdentifier,
           priority.contains(bid) {
            return front.processIdentifier
        }

        let running = NSWorkspace.shared.runningApplications
        for bid in priority {
            if let app = running.first(where: { $0.bundleIdentifier == bid }) {
                return app.processIdentifier
            }
        }
        return nil
    }

    private func findFloatingWindow(in pid: pid_t) -> Result<AXUIElement, DetectError> {
        let app = AXUIElementCreateApplication(pid)
        var windowsRef: CFTypeRef?
        let status = AXUIElementCopyAttributeValue(app, kAXWindowsAttribute as CFString, &windowsRef)
        NSLog("FloatKey/detect: pid=\(pid) AX kAXWindowsAttribute status=\(status.rawValue)")

        guard status == .success, let raw = windowsRef as? [AXUIElement] else {
            return .failure(.axQueryFailed)
        }

        NSLog("FloatKey/detect: pid=\(pid) returned \(raw.count) window(s)")

        let candidates: [CandidateWindow] = raw.compactMap { win in
            guard let size = readSize(win) else {
                NSLog("FloatKey/detect: skipped window without readable size")
                return nil
            }
            let subrole = readSubrole(win)
            let title = readTitle(win) ?? "<no title>"
            let pass = CandidateWindow.passesFilter(CandidateWindow(element: win, size: size, subrole: subrole))
            NSLog("FloatKey/detect: candidate title=\(title) size=\(Int(size.width))x\(Int(size.height)) subrole=\(subrole ?? "<nil>") passes=\(pass)")
            return CandidateWindow(element: win, size: size, subrole: subrole)
        }

        guard let pick = CandidateWindow.smallestByArea(candidates) else {
            NSLog("FloatKey/detect: no candidate passed the filter")
            return .failure(.noFloatingWindow)
        }
        NSLog("FloatKey/detect: picked window size=\(Int(pick.size.width))x\(Int(pick.size.height)) subrole=\(pick.subrole ?? "<nil>")")
        return .success(pick.element)
    }

    private func readTitle(_ window: AXUIElement) -> String? {
        var ref: CFTypeRef?
        guard AXUIElementCopyAttributeValue(window, kAXTitleAttribute as CFString, &ref) == .success else { return nil }
        return ref as? String
    }

    private func readSize(_ window: AXUIElement) -> CGSize? {
        var ref: CFTypeRef?
        guard AXUIElementCopyAttributeValue(window, kAXSizeAttribute as CFString, &ref) == .success,
              let value = ref,
              CFGetTypeID(value) == AXValueGetTypeID() else { return nil }
        var size = CGSize.zero
        AXValueGetValue(value as! AXValue, .cgSize, &size)
        return size
    }

    private func readSubrole(_ window: AXUIElement) -> String? {
        var ref: CFTypeRef?
        guard AXUIElementCopyAttributeValue(window, kAXSubroleAttribute as CFString, &ref) == .success else { return nil }
        return ref as? String
    }
}

// AX helpers used by downstream branches (move-mode, resize-mode) to
// read and write window position and size. Defined here so detection
// and motion share one set of error-aware AX wrappers.
@MainActor
enum AXWindowIO {

    static func position(_ window: AXUIElement) -> CGPoint? {
        var ref: CFTypeRef?
        guard AXUIElementCopyAttributeValue(window, kAXPositionAttribute as CFString, &ref) == .success,
              let value = ref,
              CFGetTypeID(value) == AXValueGetTypeID() else { return nil }
        var p = CGPoint.zero
        AXValueGetValue(value as! AXValue, .cgPoint, &p)
        return p
    }

    static func size(_ window: AXUIElement) -> CGSize? {
        var ref: CFTypeRef?
        guard AXUIElementCopyAttributeValue(window, kAXSizeAttribute as CFString, &ref) == .success,
              let value = ref,
              CFGetTypeID(value) == AXValueGetTypeID() else { return nil }
        var s = CGSize.zero
        AXValueGetValue(value as! AXValue, .cgSize, &s)
        return s
    }

    static func frame(_ window: AXUIElement) -> CGRect? {
        guard let p = position(window), let s = size(window) else { return nil }
        return CGRect(origin: p, size: s)
    }

    @discardableResult
    static func setPosition(_ window: AXUIElement, _ p: CGPoint) -> AXError {
        var p = p
        guard let value = AXValueCreate(.cgPoint, &p) else { return .failure }
        return AXUIElementSetAttributeValue(window, kAXPositionAttribute as CFString, value)
    }

    @discardableResult
    static func setSize(_ window: AXUIElement, _ s: CGSize) -> AXError {
        var s = s
        guard let value = AXValueCreate(.cgSize, &s) else { return .failure }
        return AXUIElementSetAttributeValue(window, kAXSizeAttribute as CFString, value)
    }

    // Returns true when the window reference is still alive. Spec
    // section 9 mandates checking kAXErrorInvalidUIElement on every AX
    // call inside the motion loop because the window can close mid-session.
    static func isAlive(_ window: AXUIElement) -> Bool {
        var ref: CFTypeRef?
        let result = AXUIElementCopyAttributeValue(window, kAXRoleAttribute as CFString, &ref)
        return result == .success
    }
}
