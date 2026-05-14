import Foundation
import Combine

enum Mode: Equatable {
    case idle
    case detect
    case move
    case resize
}

// State machine for the spec's IDLE / DETECT / MOVE / RESIZE graph.
// Resize is now a single mode: edges and scale collapsed into one
// "drag the bottom-right corner" behavior per user feedback.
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
        case .detect, .move, .resize:
            mode = .resize
        }
    }

    func exitToIdle() {
        mode = .idle
    }

    var isActive: Bool {
        mode != .idle
    }
}
