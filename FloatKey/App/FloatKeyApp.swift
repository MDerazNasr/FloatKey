import SwiftUI

@main
struct FloatKeyApp: App {

    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate

    var body: some Scene {
        MenuBarExtra {
            MenuBarView(appState: appDelegate.state, appDelegate: appDelegate)
        } label: {
            MenuBarLabel(appState: appDelegate.state)
        }
        .menuBarExtraStyle(.menu)
    }
}
