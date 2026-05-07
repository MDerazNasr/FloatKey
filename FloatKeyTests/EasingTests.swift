import XCTest
@testable import FloatKey

final class EasingTests: XCTestCase {

    func testLinearAtBoundaries() {
        XCTAssertEqual(Easing.linear(0), 0, accuracy: 1e-9)
        XCTAssertEqual(Easing.linear(0.5), 0.5, accuracy: 1e-9)
        XCTAssertEqual(Easing.linear(1), 1, accuracy: 1e-9)
    }

    func testLinearClampsOutOfRange() {
        XCTAssertEqual(Easing.linear(-1), 0)
        XCTAssertEqual(Easing.linear(2), 1)
    }

    func testEaseInOutCubicAtBoundaries() {
        XCTAssertEqual(Easing.easeInOutCubic(0), 0, accuracy: 1e-9)
        XCTAssertEqual(Easing.easeInOutCubic(1), 1, accuracy: 1e-9)
    }

    func testEaseInOutCubicMidpointEqualsHalf() {
        XCTAssertEqual(Easing.easeInOutCubic(0.5), 0.5, accuracy: 1e-9)
    }

    func testEaseInOutCubicIsMonotonicAndSmooth() {
        var prev = -1.0
        for i in 0...100 {
            let t = Double(i) / 100.0
            let y = Easing.easeInOutCubic(t)
            XCTAssertGreaterThanOrEqual(y, prev, "easeInOutCubic must be monotonic")
            prev = y
        }
    }

    func testSpringStartsAtZero() {
        XCTAssertEqual(SpringPhysics.underdamped(0), 0, accuracy: 1e-9)
    }

    func testSpringOvershootsThenSettles() {
        // First peak is near t=1; the curve must rise above 1 there and
        // converge back below 1.05 by t=2.5.
        let peak = SpringPhysics.underdamped(1.0)
        XCTAssertGreaterThan(peak, 1.0, "spring is supposed to overshoot, found \(peak)")

        let later = SpringPhysics.underdamped(2.5)
        XCTAssertLessThan(abs(later - 1.0), 0.05, "spring should be settling by t=2.5, was \(later)")
    }

    func testFluidityCurveBucketsApply() {
        let linear = FluidityCurve.linear.apply(0.5)
        let cubic = FluidityCurve.easeInOutCubic.apply(0.5)
        let spring = FluidityCurve.spring.apply(0.5)
        XCTAssertEqual(linear, 0.5, accuracy: 1e-9)
        XCTAssertEqual(cubic, 0.5, accuracy: 1e-9)
        XCTAssertGreaterThan(spring, 0)
    }

    func testScreenClampPositionInsideStays() {
        let visible = CGRect(x: 0, y: 0, width: 1000, height: 800)
        let clamped = ScreenClamp.clamp(point: CGPoint(x: 100, y: 100), size: CGSize(width: 200, height: 100), to: visible)
        XCTAssertEqual(clamped, CGPoint(x: 100, y: 100))
    }

    func testScreenClampPositionOutsideTopLeft() {
        let visible = CGRect(x: 0, y: 0, width: 1000, height: 800)
        let clamped = ScreenClamp.clamp(point: CGPoint(x: -50, y: -100), size: CGSize(width: 200, height: 100), to: visible)
        XCTAssertEqual(clamped, CGPoint(x: 0, y: 0))
    }

    func testScreenClampPositionOutsideBottomRight() {
        let visible = CGRect(x: 0, y: 0, width: 1000, height: 800)
        let clamped = ScreenClamp.clamp(point: CGPoint(x: 9999, y: 9999), size: CGSize(width: 200, height: 100), to: visible)
        XCTAssertEqual(clamped, CGPoint(x: 800, y: 700))
    }

    func testScreenClampSize() {
        let minS = CGSize(width: 160, height: 90)
        let maxS = CGSize(width: 1000, height: 800)
        XCTAssertEqual(
            ScreenClamp.clamp(size: CGSize(width: 100, height: 50), min: minS, max: maxS),
            CGSize(width: 160, height: 90)
        )
        XCTAssertEqual(
            ScreenClamp.clamp(size: CGSize(width: 5000, height: 5000), min: minS, max: maxS),
            CGSize(width: 1000, height: 800)
        )
    }
}
