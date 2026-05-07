import Foundation

// Underdamped spring solution rising from 0 to 1 with overshoot.
// Damping ratio defaults to 0.6 per spec section 3.2; angular
// frequency is tuned so the first peak lands near t = 1.0, which
// makes the visible animation interval [0, 1] match the engine's
// ramp window.
enum SpringPhysics {

    static let defaultDampingRatio: Double = 0.6
    static let omega: Double = 5.0 * .pi / 4.0

    static func underdamped(_ t: Double, dampingRatio zeta: Double = defaultDampingRatio) -> Double {
        let t = max(0, t)
        let wn = omega
        let wd = wn * sqrt(max(0.0, 1.0 - zeta * zeta))
        let envelope = exp(-zeta * wn * t)
        let oscillation = cos(wd * t) + (zeta * wn / wd) * sin(wd * t)
        return 1 - envelope * oscillation
    }
}
