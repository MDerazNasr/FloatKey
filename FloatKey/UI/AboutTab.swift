import SwiftUI
import AppKit
import ApplicationServices

// Tab 4 per spec section 5.2. App identity, version, repo link, and
// the live AX permission status with a deep link into System Settings.
// AX status is polled while the tab is visible because macOS does not
// post a notification when the user toggles the permission in System
// Settings.
struct AboutTab: View {

    @State private var hasAXPermission: Bool = AXIsProcessTrusted()

    private let pollInterval: TimeInterval = 2.0
    private let pollTimer = Timer.publish(every: 2.0, on: .main, in: .common).autoconnect()

    var body: some View {
        VStack(alignment: .leading, spacing: 24) {

            VStack(alignment: .leading, spacing: 6) {
                Text(appName)
                    .font(.title)
                    .fontWeight(.semibold)
                Text("Version \(versionString) (build \(buildString))")
                    .foregroundStyle(.secondary)
                Text(bundleID)
                    .font(.system(.caption, design: .monospaced))
                    .foregroundStyle(.tertiary)
            }

            Divider()

            VStack(alignment: .leading, spacing: 8) {
                Text("Accessibility permission")
                    .font(.headline)
                axStatusRow
                Text("FloatKey needs Accessibility access to read window positions and write new ones via the AXUIElement API. Without this, ⌘⇧F detection silently fails.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }

            Divider()

            HStack {
                Link("GitHub repository", destination: URL(string: "https://github.com/")!)
                Spacer()
            }

            Spacer()
        }
        .padding(24)
        .onReceive(pollTimer) { _ in
            hasAXPermission = AXIsProcessTrusted()
        }
    }

    @ViewBuilder
    private var axStatusRow: some View {
        HStack(spacing: 12) {
            if hasAXPermission {
                Label("granted", systemImage: "checkmark.circle.fill")
                    .foregroundStyle(.green)
            } else {
                Label("not granted", systemImage: "exclamationmark.triangle.fill")
                    .foregroundStyle(.orange)
                Button("Open System Settings") {
                    openAccessibilitySettings()
                }
            }
        }
    }

    private func openAccessibilitySettings() {
        let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")!
        NSWorkspace.shared.open(url)
    }

    private var appName: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleName") as? String ?? "FloatKey"
    }

    private var versionString: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "?"
    }

    private var buildString: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "?"
    }

    private var bundleID: String {
        Bundle.main.bundleIdentifier ?? "?"
    }
}

#Preview {
    AboutTab()
        .frame(width: 520, height: 420)
}
