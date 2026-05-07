import Foundation
import Combine

enum ResizeSubmode: Equatable {
    case edges
    case scale
}

enum Mode: Equatable {
    case idle
    case detect
    case move
    case resize(ResizeSubmode)
}

// State machine for the spec's IDLE / DETECT / MOVE / RESIZE graph.
// Transition methods are no-ops when the spec forbids the edge so
// callers can fire keystrokes without first checking the current mode.
@MainActor
final class AppState: ObservableObject {

    @Published private(set) var mode: Mode = .idle

    @Published var isEnabled: Bool {
        didSet { UserDefaults.standard.set(isEnabled, forKey: Settings.Keys.enabled) }
    }

    init() {
        let defaults = UserDefaults.standard
        if defaults.object(forKey: Settings.Keys.enabled) == nil {
            self.isEnabled = Settings.Defaults.enabled
        } else {
            self.isEnabled = defaults.bool(forKey: Settings.Keys.enabled)
        }
    }

    func enterDetect() {
        // Caller is expected to verify a window was actually found
        // before invoking this. AppState does not know about windows.
        guard isEnabled else { return }
        mode = .detect
    }

    func enterMove() {
        switch mode {
        case .idle:
            return
        case .detect, .move, .resize:
            mode = .move
        }
    }

    func enterResize() {
        switch mode {
        case .idle:
            return
        case .detect, .move:
            mode = .resize(.edges)
        case .resize:
            return
        }
    }

    func toggleResizeSubmode() {
        guard case .resize(let sub) = mode else { return }
        mode = .resize(sub == .edges ? .scale : .edges)
    }

    // ESC and silent invalidation (window closed mid-session) both
    // collapse to IDLE; the spec does not distinguish their effect on
    // state, only on the surrounding side effects (HUD vs no HUD).
    func exitToIdle() {
        mode = .idle
    }

    var isActive: Bool {
        mode != .idle
    }
}
