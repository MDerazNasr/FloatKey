import Foundation
import AppKit
import ApplicationServices

// Diagnostic log written to a fixed path so it works regardless of
// launch method. NSLog and unified-log subsystems get filtered on
// macOS 26 in ways we cannot easily configure from a sandbox-disabled
// LSUIElement build, so a plain append-only file is the most reliable
// channel for "tell me what AX returned" diagnosis.
enum DetectLog {
    static let path = "/tmp/floatkey-detect.log"

    static func line(_ message: String) {
        let stamp = ISO8601DateFormatter().string(from: Date())
        let text = "\(stamp) \(message)\n"
        guard let data = text.data(using: .utf8) else { return }

        let url = URL(fileURLWithPath: path)
        if FileManager.default.fileExists(atPath: path) {
            if let handle = try? FileHandle(forWritingTo: url) {
                _ = try? handle.seekToEnd()
                try? handle.write(contentsOf: data)
                try? handle.close()
            }
        } else {
            try? data.write(to: url)
        }
    }
}

// CandidateWindow snapshots the AX attributes we read once during
// detection so the filter / picker can be tested as pure functions
// without touching AXUIElement during unit tests.
struct CandidateWindow {
    let element: AXUIElement
    let size: CGSize
    let subrole: String?
    let title: String?

    // Title substrings used by Chromium / WebKit PiP windows. Helium's
    // PiP for instance is a 604x340 AXStandardWindow titled "Picture
    // in Picture" — neither the subrole nor the size predicate catches
    // it, so a title fallback is required.
    static let pipTitleHints: [String] = [
        "picture in picture",
        "picture-in-picture",
        "mini player",
        "miniplayer"
    ]

    // Spec section 4.1, extended:
    // 1. Non-standard subrole (Arc's mini-player) -> pass.
    // 2. Size smaller than 800x600 -> pass.
    // 3. Title contains a PiP hint -> pass regardless of subrole/size.
    static func passesFilter(_ candidate: CandidateWindow) -> Bool {
        let isNotStandard = candidate.subrole != (kAXStandardWindowSubrole as String)
        let isSmall = candidate.size.width < 800 && candidate.size.height < 600
        let hasPiPTitle: Bool = {
            guard let lower = candidate.title?.lowercased() else { return false }
            return pipTitleHints.contains { lower.contains($0) }
        }()
        return isNotStandard || isSmall || hasPiPTitle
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
            DetectLog.line("FloatKey/detect: AXIsProcessTrusted=false, grant Accessibility and relaunch")
            return .failure(.axQueryFailed)
        }

        let candidatePIDs = orderedBrowserPIDs()
        if candidatePIDs.isEmpty {
            DetectLog.line("FloatKey/detect: no supported browser running. Frontmost=\(NSWorkspace.shared.frontmostApplication?.bundleIdentifier ?? "<nil>")")
            return .failure(.noBrowserRunning)
        }

        DetectLog.line("FloatKey/detect: will try pids in order \(candidatePIDs.map { "\($0.0)/\($0.1)" }.joined(separator: ", "))")

        var lastError: DetectError = .noFloatingWindow
        for (pid, bid) in candidatePIDs {
            DetectLog.line("FloatKey/detect: trying pid=\(pid) bundle=\(bid)")
            switch findFloatingWindow(in: pid) {
            case .success(let window):
                DetectLog.line("FloatKey/detect: picked from pid=\(pid) bundle=\(bid)")
                return .success(window)
            case .failure(let err):
                lastError = err
            }
        }
        DetectLog.line("FloatKey/detect: every candidate browser yielded no floating window")
        return .failure(lastError)
    }

    // Yields (pid, bundleID) pairs ranked so that the frontmost
    // supported browser is first, then everything else in the user's
    // priority order. Trying multiple candidates fixes intermittent
    // detect failures when more than one supported browser is running
    // but the PiP only lives in one of them.
    private func orderedBrowserPIDs() -> [(pid_t, String)] {
        let priority = (UserDefaults.standard.array(forKey: Settings.Keys.browserPriority) as? [String])
            ?? Settings.Defaults.browserPriority
        let prioritySet = Set(priority)
        let running = NSWorkspace.shared.runningApplications

        var result: [(pid_t, String)] = []
        var seen = Set<pid_t>()

        if let front = NSWorkspace.shared.frontmostApplication,
           let bid = front.bundleIdentifier,
           prioritySet.contains(bid) {
            result.append((front.processIdentifier, bid))
            seen.insert(front.processIdentifier)
        }

        for bid in priority {
            for app in running where app.bundleIdentifier == bid {
                if !seen.contains(app.processIdentifier) {
                    result.append((app.processIdentifier, bid))
                    seen.insert(app.processIdentifier)
                }
            }
        }
        return result
    }

    private func findFloatingWindow(in pid: pid_t) -> Result<AXUIElement, DetectError> {
        let app = AXUIElementCreateApplication(pid)
        var windowsRef: CFTypeRef?
        let status = AXUIElementCopyAttributeValue(app, kAXWindowsAttribute as CFString, &windowsRef)
        DetectLog.line("FloatKey/detect: pid=\(pid) AX kAXWindowsAttribute status=\(status.rawValue)")

        guard status == .success, let raw = windowsRef as? [AXUIElement] else {
            return .failure(.axQueryFailed)
        }

        DetectLog.line("FloatKey/detect: pid=\(pid) returned \(raw.count) window(s)")

        let candidates: [CandidateWindow] = raw.compactMap { win in
            guard let size = readSize(win) else {
                DetectLog.line("FloatKey/detect: skipped window without readable size")
                return nil
            }
            let subrole = readSubrole(win)
            let title = readTitle(win)
            let candidate = CandidateWindow(element: win, size: size, subrole: subrole, title: title)
            let pass = CandidateWindow.passesFilter(candidate)
            DetectLog.line("FloatKey/detect: candidate title=\(title ?? "<no title>") size=\(Int(size.width))x\(Int(size.height)) subrole=\(subrole ?? "<nil>") passes=\(pass)")
            return candidate
        }

        guard let pick = CandidateWindow.smallestByArea(candidates) else {
            DetectLog.line("FloatKey/detect: no candidate passed the filter")
            return .failure(.noFloatingWindow)
        }
        DetectLog.line("FloatKey/detect: picked window size=\(Int(pick.size.width))x\(Int(pick.size.height)) subrole=\(pick.subrole ?? "<nil>")")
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

    static func isMinimized(_ window: AXUIElement) -> Bool {
        var ref: CFTypeRef?
        guard AXUIElementCopyAttributeValue(window, kAXMinimizedAttribute as CFString, &ref) == .success,
              let value = ref as? Bool else { return false }
        return value
    }

    @discardableResult
    static func setMinimized(_ window: AXUIElement, _ minimized: Bool) -> AXError {
        AXUIElementSetAttributeValue(window, kAXMinimizedAttribute as CFString, minimized as CFTypeRef)
    }
}
