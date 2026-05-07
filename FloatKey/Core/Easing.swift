import Foundation

// Pure 0..1 -> 0..1 easing curves used by the motion engine. Inputs
// outside [0, 1] are clamped (linear, cubic) or carried through (spring,
// where the curve intentionally overshoots 1.0 before settling).
enum Easing {

    static func linear(_ t: Double) -> Double {
        max(0, min(1, t))
    }

    static func easeInOutCubic(_ t: Double) -> Double {
        let t = max(0, min(1, t))
        if t < 0.5 {
            return 4 * t * t * t
        } else {
            let s = -2 * t + 2
            return 1 - (s * s * s) / 2
        }
    }
}
