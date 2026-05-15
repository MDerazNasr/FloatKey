import SwiftUI
import AppKit

// Tab 3 per spec section 5.2. Drag-reorderable browser priority list.
// The topmost installed browser is the detection target when the user
// presses the detect hotkey. The catalog of supported browsers is the
// fixed set from spec section 4.2; only their order is user-editable.
struct BrowsersTab: View {

    @StateObject private var vm = BrowsersTabViewModel()

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Drag to reorder. The topmost installed browser is the detection target when the detect hotkey is pressed.")
                .font(.callout)
                .foregroundStyle(.secondary)
                .padding(.horizontal, 20)
                .padding(.top, 14)
                .padding(.bottom, 10)

            List {
                ForEach(vm.ordered, id: \.self) { bundleID in
                    BrowserRow(bundleID: bundleID)
                }
                .onMove(perform: vm.move)
            }
            .listStyle(.inset)
            .scrollContentBackground(.hidden)
        }
    }
}

@MainActor
final class BrowsersTabViewModel: ObservableObject {

    @Published var ordered: [String]

    init() {
        let stored = UserDefaults.standard.array(forKey: Settings.Keys.browserPriority) as? [String]
        self.ordered = stored ?? Settings.Defaults.browserPriority
    }

    func move(from offsets: IndexSet, to destination: Int) {
        ordered.move(fromOffsets: offsets, toOffset: destination)
        UserDefaults.standard.set(ordered, forKey: Settings.Keys.browserPriority)
    }
}

private struct BrowserRow: View {
    let bundleID: String

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "line.3.horizontal")
                .foregroundStyle(.tertiary)

            VStack(alignment: .leading, spacing: 2) {
                Text(displayName)
                    .fontWeight(.medium)
                Text(bundleID)
                    .font(.system(.caption, design: .monospaced))
                    .foregroundStyle(.secondary)
            }

            Spacer()

            installedBadge
        }
        .padding(.vertical, 4)
    }

    @ViewBuilder
    private var installedBadge: some View {
        if isInstalled {
            Label("installed", systemImage: "checkmark.circle.fill")
                .labelStyle(.titleAndIcon)
                .font(.caption)
                .foregroundStyle(.green)
        } else {
            Label("not installed", systemImage: "circle.dashed")
                .labelStyle(.titleAndIcon)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }

    private var displayName: String {
        BrowserCatalog.name(for: bundleID)
    }

    private var isInstalled: Bool {
        NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) != nil
    }
}

// Bundle-ID-to-display-name lookup. Lives here for now; will move to
// Model/ when WindowDetector also needs it.
enum BrowserCatalog {
    static func name(for bundleID: String) -> String {
        switch bundleID {
        case "company.thebrowser.Browser": return "Arc"
        case "com.google.Chrome": return "Chrome"
        case "com.apple.Safari": return "Safari"
        case "org.mozilla.firefox": return "Firefox"
        case "com.brave.Browser": return "Brave"
        case "com.microsoft.edgemac": return "Edge"
        case "net.imput.helium": return "Helium"
        default: return bundleID
        }
    }
}

#Preview {
    BrowsersTab()
        .frame(width: 520, height: 420)
}
