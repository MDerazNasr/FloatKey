import SwiftUI

// Tab 1 per spec section 5.2. Sliders read and write through
// @AppStorage so values persist across launches without an explicit
// save action; the keys and ranges come from Model/Settings.swift so
// the UI cannot drift from the canonical schema.
struct ControlsTab: View {

    @AppStorage(Settings.Keys.speed) private var speed: Int = Settings.Defaults.speed
    @AppStorage(Settings.Keys.fluidity) private var fluidity: Int = Settings.Defaults.fluidity
    @AppStorage(Settings.Keys.holdAcceleration) private var holdAcceleration: Int = Settings.Defaults.holdAcceleration
    @AppStorage(Settings.Keys.resizeStep) private var resizeStep: Int = Settings.Defaults.resizeStep
    @AppStorage(Settings.Keys.launchAtLogin) private var launchAtLogin: Bool = Settings.Defaults.launchAtLogin
    @AppStorage(Settings.Keys.showHUDOnDetect) private var showHUDOnDetect: Bool = Settings.Defaults.showHUDOnDetect
    @AppStorage(Settings.Keys.showDockIcon) private var showDockIcon: Bool = Settings.Defaults.showDockIcon

    var body: some View {
        Form {
            Section("Motion") {
                sliderRow(
                    title: "Speed",
                    caption: "movement step",
                    value: $speed,
                    range: Settings.Ranges.speed,
                    suffix: " px"
                )
                sliderRow(
                    title: "Fluidity",
                    caption: "easing curve",
                    value: $fluidity,
                    range: Settings.Ranges.fluidity,
                    suffix: "%"
                )
                sliderRow(
                    title: "Hold acceleration",
                    caption: "max hold speed",
                    value: $holdAcceleration,
                    range: Settings.Ranges.holdAcceleration,
                    suffix: "x"
                )
                sliderRow(
                    title: "Resize step",
                    caption: "resize step",
                    value: $resizeStep,
                    range: Settings.Ranges.resizeStep,
                    suffix: " px"
                )
            }

            Section("App") {
                Toggle("Show Dock icon", isOn: $showDockIcon)
                Toggle("Launch at login", isOn: $launchAtLogin)
                Toggle("Show HUD on detect", isOn: $showHUDOnDetect)
            }
        }
        .formStyle(.grouped)
        .scrollContentBackground(.hidden)
    }

    private func sliderRow(
        title: String,
        caption: String,
        value: Binding<Int>,
        range: ClosedRange<Int>,
        suffix: String
    ) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(title)
                Spacer()
                Text("\(value.wrappedValue)\(suffix)")
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
            }
            Slider(
                value: Binding(
                    get: { Double(value.wrappedValue) },
                    set: { value.wrappedValue = Int($0.rounded()) }
                ),
                in: Double(range.lowerBound)...Double(range.upperBound),
                step: 1
            )
            Text(caption)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .padding(.vertical, 2)
    }
}

#Preview {
    ControlsTab()
        .frame(width: 520, height: 420)
}
