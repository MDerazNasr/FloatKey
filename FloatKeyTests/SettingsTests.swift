import XCTest
@testable import FloatKey

final class SettingsTests: XCTestCase {

    func testDefaultsMatchSpec() {
        XCTAssertEqual(Settings.Defaults.speed, 8)
        XCTAssertEqual(Settings.Defaults.fluidity, 70)
        XCTAssertEqual(Settings.Defaults.holdAcceleration, 3)
        XCTAssertEqual(Settings.Defaults.resizeStep, 6)
        XCTAssertTrue(Settings.Defaults.launchAtLogin)
        XCTAssertTrue(Settings.Defaults.showHUDOnDetect)
    }

    func testRangesMatchSpec() {
        XCTAssertEqual(Settings.Ranges.speed, 1...40)
        XCTAssertEqual(Settings.Ranges.fluidity, 0...100)
        XCTAssertEqual(Settings.Ranges.holdAcceleration, 1...10)
        XCTAssertEqual(Settings.Ranges.resizeStep, 1...30)
    }

    func testKeysAreUnique() {
        let keys = [
            Settings.Keys.speed,
            Settings.Keys.fluidity,
            Settings.Keys.holdAcceleration,
            Settings.Keys.resizeStep,
            Settings.Keys.launchAtLogin,
            Settings.Keys.showHUDOnDetect,
            Settings.Keys.detectHotkey,
            Settings.Keys.browserPriority
        ]
        XCTAssertEqual(Set(keys).count, keys.count, "duplicate key strings would silently overwrite each other in UserDefaults")
    }

    func testBrowserPriorityIncludesAllSupportedBundleIDs() {
        let expected = [
            "company.thebrowser.Browser",
            "com.google.Chrome",
            "com.apple.Safari",
            "org.mozilla.firefox",
            "com.brave.Browser",
            "com.microsoft.edgemac",
            "net.imput.helium"
        ]
        XCTAssertEqual(Settings.Defaults.browserPriority, expected)
    }

    func testClampSpeed() {
        XCTAssertEqual(Settings.clampSpeed(-5), 1)
        XCTAssertEqual(Settings.clampSpeed(0), 1)
        XCTAssertEqual(Settings.clampSpeed(1), 1)
        XCTAssertEqual(Settings.clampSpeed(20), 20)
        XCTAssertEqual(Settings.clampSpeed(40), 40)
        XCTAssertEqual(Settings.clampSpeed(41), 40)
        XCTAssertEqual(Settings.clampSpeed(9999), 40)
    }

    func testClampFluidity() {
        XCTAssertEqual(Settings.clampFluidity(-1), 0)
        XCTAssertEqual(Settings.clampFluidity(0), 0)
        XCTAssertEqual(Settings.clampFluidity(50), 50)
        XCTAssertEqual(Settings.clampFluidity(100), 100)
        XCTAssertEqual(Settings.clampFluidity(101), 100)
    }

    func testClampHoldAcceleration() {
        XCTAssertEqual(Settings.clampHoldAcceleration(0), 1)
        XCTAssertEqual(Settings.clampHoldAcceleration(1), 1)
        XCTAssertEqual(Settings.clampHoldAcceleration(10), 10)
        XCTAssertEqual(Settings.clampHoldAcceleration(11), 10)
    }

    func testClampResizeStep() {
        XCTAssertEqual(Settings.clampResizeStep(0), 1)
        XCTAssertEqual(Settings.clampResizeStep(1), 1)
        XCTAssertEqual(Settings.clampResizeStep(30), 30)
        XCTAssertEqual(Settings.clampResizeStep(31), 30)
    }

    func testFluidityCurveBuckets() {
        XCTAssertEqual(FluidityCurve.from(fluidity: 0), .linear)
        XCTAssertEqual(FluidityCurve.from(fluidity: 33), .linear)
        XCTAssertEqual(FluidityCurve.from(fluidity: 34), .easeInOutCubic)
        XCTAssertEqual(FluidityCurve.from(fluidity: 50), .easeInOutCubic)
        XCTAssertEqual(FluidityCurve.from(fluidity: 66), .easeInOutCubic)
        XCTAssertEqual(FluidityCurve.from(fluidity: 67), .spring)
        XCTAssertEqual(FluidityCurve.from(fluidity: 100), .spring)
    }

    func testFluidityCurveClampsOutOfRange() {
        XCTAssertEqual(FluidityCurve.from(fluidity: -50), .linear)
        XCTAssertEqual(FluidityCurve.from(fluidity: 999), .spring)
    }
}
