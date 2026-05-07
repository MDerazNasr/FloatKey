import SwiftUI
import AppKit
import ApplicationServices

// macOS caches AX trust state per binary signature, so a granted
// permission may not become visible to the running process until it
// relaunches. AboutTab polls AXIsProcessTrusted while visible (catches
// the cases where TCC does push the new state) and offers a manual
// Refresh + a Quit button so the user can force the issue.
struct AboutTab: View {

    @StateObject private var ax = AXPermissionWatcher()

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

            VStack(alignment: .leading, spacing: 10) {
                Text("Accessibility permission")
                    .font(.headline)

                axStatusRow

                Text("FloatKey needs Accessibility access to read window positions and write new ones via AXUIElement. Without this, the detect hotkey silently fails.")
                    .font(.callout)
                    .foregroundStyle(.secondary)

                Text("macOS ties this permission to the binary's code signature, so a fresh build often shows up as a different app. After granting access in System Settings, click Refresh; if the status doesn't update, Quit and relaunch the app.")
                    .font(.caption)
                    .foregroundStyle(.tertiary)
                    .padding(.top, 4)

                if let path = binaryPath {
                    Text("Running: \(path)")
                        .font(.system(.caption2, design: .monospaced))
                        .foregroundStyle(.tertiary)
                        .textSelection(.enabled)
                        .lineLimit(2)
                        .truncationMode(.middle)
                }
            }

            Divider()

            HStack {
                Link("GitHub repository", destination: URL(string: "https://github.com/")!)
                Spacer()
            }

            Spacer()
        }
        .padding(24)
        .onAppear { ax.start() }
        .onDisappear { ax.stop() }
    }

    @ViewBuilder
    private var axStatusRow: some View {
        HStack(spacing: 12) {
            if ax.isTrusted {
                Label("granted", systemImage: "checkmark.circle.fill")
                    .foregroundStyle(.green)
            } else {
                Label("not granted", systemImage: "exclamationmark.triangle.fill")
                    .foregroundStyle(.orange)
            }

            Spacer()

            Button("Refresh") { ax.refresh() }

            if !ax.isTrusted {
                Button("Open System Settings") {
                    openAccessibilitySettings()
                }
            }

            Button("Quit FloatKey") {
                NSApp.terminate(nil)
            }
            .help("Quit and relaunch to force macOS to re-check Accessibility for this binary.")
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

    private var binaryPath: String? {
        Bundle.main.bundlePath
    }
}

@MainActor
final class AXPermissionWatcher: ObservableObject {

    @Published var isTrusted: Bool = AXIsProcessTrusted()

    private var pollTask: Task<Void, Never>?

    func start() {
        refresh()
        pollTask?.cancel()
        pollTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(1))
                self?.refresh()
            }
        }
    }

    func stop() {
        pollTask?.cancel()
        pollTask = nil
    }

    func refresh() {
        isTrusted = AXIsProcessTrusted()
    }
}

#Preview {
    AboutTab()
        .frame(width: 520, height: 420)
}
