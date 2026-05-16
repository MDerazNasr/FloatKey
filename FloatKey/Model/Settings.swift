import Foundation

// Keys, defaults, and valid ranges live in one place so SettingsView's
// @AppStorage strings and any non-view consumer cannot drift apart.
enum Settings {

    enum Keys {
        static let speed = "settings.speed"
        static let fluidity = "settings.fluidity"
        static let holdAcceleration = "settings.holdAcceleration"
        static let resizeStep = "settings.resizeStep"
        static let launchAtLogin = "settings.launchAtLogin"
        static let showHUDOnDetect = "settings.showHUDOnDetect"
        static let detectHotkey = "settings.detectHotkey"
        static let browserPriority = "settings.browserPriority"
        static let enabled = "settings.enabled"
        static let showDockIcon = "settings.showDockIcon"
    }

    enum Defaults {
        static let speed: Int = 8
        static let fluidity: Int = 70
        static let holdAcceleration: Int = 3
        static let resizeStep: Int = 6
        static let launchAtLogin: Bool = true
        static let showHUDOnDetect: Bool = true
        static let detectHotkey: String = "cmd+shift+f"
        static let browserPriority: [String] = [
            "company.thebrowser.Browser",
            "com.google.Chrome",
            "com.apple.Safari",
            "org.mozilla.firefox",
            "com.brave.Browser",
            "com.microsoft.edgemac",
            "net.imput.helium"
        ]
        static let enabled: Bool = true
        static let showDockIcon: Bool = true
    }

    enum Ranges {
        static let speed: ClosedRange<Int> = 1...40
        static let fluidity: ClosedRange<Int> = 0...100
        static let holdAcceleration: ClosedRange<Int> = 1...10
        static let resizeStep: ClosedRange<Int> = 1...30
    }

    static func clampSpeed(_ v: Int) -> Int { clampInt(v, to: Ranges.speed) }
    static func clampFluidity(_ v: Int) -> Int { clampInt(v, to: Ranges.fluidity) }
    static func clampHoldAcceleration(_ v: Int) -> Int { clampInt(v, to: Ranges.holdAcceleration) }
    static func clampResizeStep(_ v: Int) -> Int { clampInt(v, to: Ranges.resizeStep) }

    private static func clampInt(_ v: Int, to range: ClosedRange<Int>) -> Int {
        min(max(v, range.lowerBound), range.upperBound)
    }
}

// Easing curve buckets are a property of the fluidity slider and live
// here so MotionEngine and SettingsView agree on the boundaries.
enum FluidityCurve {
    case linear
    case easeInOutCubic
    case spring

    static func from(fluidity: Int) -> FluidityCurve {
        let clamped = Settings.clampFluidity(fluidity)
        if clamped <= 33 { return .linear }
        if clamped <= 66 { return .easeInOutCubic }
        return .spring
    }
}
