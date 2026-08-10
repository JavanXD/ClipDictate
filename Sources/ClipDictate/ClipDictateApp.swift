import SwiftUI
import AppKit

/// ClipDictate entry point.
///
/// Menu-bar mic + “Dictate” is owned by AppKit `MenuBarStatusItemController` (AppDelegate).
/// History opens via `AppDelegate.presentHistory()` from the status-item popover.
@main
struct ClipDictateApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate

    var body: some Scene {
        // SwiftUI requires ≥1 scene. AppDelegate closes auto-opened History on launch.
        WindowGroup(id: "history") {
            HistoryView()
                .environmentObject(appDelegate.appModel)
                .frame(minWidth: 900, maxWidth: .infinity, minHeight: 720, maxHeight: .infinity)
        }
        .commandsRemoved()
    }
}

@MainActor
enum OpenSettingsRouter {
    static func openSettings() {
        AppDelegate.shared?.presentSettings()
    }
}
