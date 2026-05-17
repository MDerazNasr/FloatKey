import AppKit
import CoreGraphics
import ApplicationServices

// Global keyboard listener via CGEventTapCreate. Spec gotcha 6: this
// silently fails without Accessibility permission, so callers must
// gate start() on AXIsProcessTrusted() and surface a prompt otherwise.
//
// Routing rules:
// - The user's persisted detect hotkey (default ⌘⇧F) is honored at any
//   time (idle or active) and is consumed.
// - The mode keys (M, S, Tab, R, ESC, arrows, shift+arrows) are honored
//   only while AppState.isActive and are consumed. While idle they
//   fall through so normal typing is undisturbed.
// - Anything else passes through unchanged.
@MainActor
final class HotkeyListener {

    private weak var delegate: HotkeyDelegate?
    private var tap: CFMachPort?
    private var runLoopSource: CFRunLoopSource?

    init(delegate: HotkeyDelegate) {
        self.delegate = delegate
    }

    var isInstalled: Bool { tap != nil }

    @discardableResult
    func start() -> Bool {
        if tap != nil { return true }
        guard AXIsProcessTrusted() else {
            DetectLog.line("HotkeyListener.start: AXIsProcessTrusted=false, deferring")
            return false
        }

        let mask = CGEventMask((1 << CGEventType.keyDown.rawValue) | (1 << CGEventType.keyUp.rawValue))
        let userInfo = Unmanaged.passUnretained(self).toOpaque()

        guard let tap = CGEvent.tapCreate(
            tap: .cgSessionEventTap,
            place: .headInsertEventTap,
            options: .defaultTap,
            eventsOfInterest: mask,
            callback: HotkeyListener.tapCallback,
            userInfo: userInfo
        ) else {
            DetectLog.line("HotkeyListener.start: CGEvent.tapCreate returned nil")
            return false
        }

        let source = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, tap, 0)
        CFRunLoopAddSource(CFRunLoopGetCurrent(), source, .commonModes)
        CGEvent.tapEnable(tap: tap, enable: true)

        self.tap = tap
        self.runLoopSource = source
        DetectLog.line("HotkeyListener.start: tap installed")
        return true
    }

    func stop() {
        if let tap = tap {
            CGEvent.tapEnable(tap: tap, enable: false)
        }
        if let source = runLoopSource {
            CFRunLoopRemoveSource(CFRunLoopGetCurrent(), source, .commonModes)
        }
        tap = nil
        runLoopSource = nil
    }

    deinit {
        // Run loop sources hold a strong reference to the tap; explicit
        // teardown matters if a future caller swaps listeners at runtime.
        if let tap = tap {
            CGEvent.tapEnable(tap: tap, enable: false)
        }
    }

    // C callback shim. Forwards to handle(event:type:) on self.
    private static let tapCallback: CGEventTapCallBack = { _, type, event, userInfo in
        guard let userInfo = userInfo else { return Unmanaged.passUnretained(event) }
        let listener = Unmanaged<HotkeyListener>.fromOpaque(userInfo).takeUnretainedValue()
        return listener.handle(event: event, type: type)
    }

    private func handle(event: CGEvent, type: CGEventType) -> Unmanaged<CGEvent>? {
        // Tap-disabled events fire when macOS thinks our tap is taking
        // too long; re-enable so we keep listening.
        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
            if let tap = tap { CGEvent.tapEnable(tap: tap, enable: true) }
            return Unmanaged.passUnretained(event)
        }

        guard type == .keyDown || type == .keyUp else { return Unmanaged.passUnretained(event) }
        guard let delegate = delegate else { return Unmanaged.passUnretained(event) }
        guard delegate.isEnabled else { return Unmanaged.passUnretained(event) }

        let keycode = event.getIntegerValueField(.keyboardEventKeycode)

        // KeyUp matters only for arrows, to stop continuous motion
        // when the user releases. Other keyUps pass through.
        if type == .keyUp {
            if delegate.isActive, (123...126).contains(keycode) {
                let dir = ArrowDirection.from(keycode: keycode)
                DispatchQueue.main.async { [weak delegate] in delegate?.invokeArrowUp(dir) }
                return nil
            }
            return Unmanaged.passUnretained(event)
        }

        let detect = UserDefaults.standard.string(forKey: Settings.Keys.detectHotkey)
            ?? Settings.Defaults.detectHotkey

        if HotkeyMatch.matches(event: event, hotkey: detect) {
            DispatchQueue.main.async { [weak delegate] in delegate?.invokeDetect() }
            return nil
        }

        // Mode keys. Only fire when we are in an active mode so normal
        // typing in other apps is not disturbed.
        if delegate.isActive {
            switch keycode {
            case 53: // ESC
                DispatchQueue.main.async { [weak delegate] in delegate?.invokeExit() }
                return nil
            case 46: // M
                DispatchQueue.main.async { [weak delegate] in delegate?.invokeEnterMove() }
                return nil
            case 1: // S
                DispatchQueue.main.async { [weak delegate] in delegate?.invokeEnterResize() }
                return nil
            case 48: // Tab
                DispatchQueue.main.async { [weak delegate] in delegate?.invokeToggleResizeSubmode() }
                return nil
            case 15: // R
                DispatchQueue.main.async { [weak delegate] in delegate?.invokeResetSize() }
                return nil
            case 38: // J - back 10s
                DispatchQueue.main.async { [weak delegate] in delegate?.invokeMediaBack() }
                return nil
            case 40: // K - play/pause
                DispatchQueue.main.async { [weak delegate] in delegate?.invokeMediaPlayPause() }
                return nil
            case 37: // L - forward 10s
                DispatchQueue.main.async { [weak delegate] in delegate?.invokeMediaForward() }
                return nil
            case 4: // H - toggle minimize/restore
                DispatchQueue.main.async { [weak delegate] in delegate?.invokeToggleMinimize() }
                return nil
            case 123, 124, 125, 126:
                let dir = ArrowDirection.from(keycode: keycode)
                let shift = event.flags.contains(.maskShift)
                let isAutorepeat = event.getIntegerValueField(.keyboardEventAutorepeat) != 0
                DispatchQueue.main.async { [weak delegate] in
                    delegate?.invokeArrow(dir, shift: shift, autorepeat: isAutorepeat)
                }
                return nil
            default:
                break
            }
        }

        return Unmanaged.passUnretained(event)
    }
}

// Delegate is the surface AppDelegate exposes to the hotkey tap. Kept
// minimal and tied to high-level intents (not raw key events) so the
// listener can be unit-tested by feeding intents directly.
@MainActor
protocol HotkeyDelegate: AnyObject {
    var isEnabled: Bool { get }
    var isActive: Bool { get }

    func invokeDetect()
    func invokeExit()
    func invokeEnterMove()
    func invokeEnterResize()
    func invokeToggleResizeSubmode()
    func invokeResetSize()
    func invokeArrow(_ dir: ArrowDirection, shift: Bool, autorepeat: Bool)
    func invokeArrowUp(_ dir: ArrowDirection)
    func invokeMediaBack()
    func invokeMediaForward()
    func invokeMediaPlayPause()
    func invokeToggleMinimize()
}

enum ArrowDirection {
    case up, down, left, right

    static func from(keycode: Int64) -> ArrowDirection {
        switch keycode {
        case 123: return .left
        case 124: return .right
        case 125: return .down
        case 126: return .up
        default: return .up
        }
    }

    // AX coordinates put +y downward, so "up" on the keyboard means
    // decreasing y in window-position space. The vector is unit-length
    // so callers can scale it by the speed setting.
    var axUnitVector: CGVector {
        switch self {
        case .up: return CGVector(dx: 0, dy: -1)
        case .down: return CGVector(dx: 0, dy: 1)
        case .left: return CGVector(dx: -1, dy: 0)
        case .right: return CGVector(dx: 1, dy: 0)
        }
    }
}

// Pure matching helper. Pulled out so unit tests can verify the
// hotkey-string-to-event compare without spinning up a CGEvent tap.
enum HotkeyMatch {

    static func matches(event: CGEvent, hotkey: String) -> Bool {
        let parts = hotkey.lowercased().split(separator: "+").map(String.init)
        guard let lastKey = parts.last else { return false }
        let modParts = parts.dropLast()

        var required: CGEventFlags = []
        if modParts.contains("cmd") || modParts.contains("command") { required.insert(.maskCommand) }
        if modParts.contains("shift") { required.insert(.maskShift) }
        if modParts.contains("opt") || modParts.contains("option") || modParts.contains("alt") { required.insert(.maskAlternate) }
        if modParts.contains("ctrl") || modParts.contains("control") { required.insert(.maskControl) }

        let actual = event.flags.intersection([.maskCommand, .maskShift, .maskAlternate, .maskControl])
        guard actual == required else { return false }

        guard let nsEvent = NSEvent(cgEvent: event),
              let chars = nsEvent.charactersIgnoringModifiers?.lowercased(),
              !chars.isEmpty else { return false }
        return chars == lastKey
    }
}
