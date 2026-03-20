import SwiftUI

@main
struct ClipDictateApp: App {
    @StateObject private var appModel = AppModel()
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate

    private var isRecording: Bool {
        if case .recording = appModel.state { return true }
        return false
    }

    var body: some Scene {
        // Menu bar entry point.
        // When recording, switch to `mic.fill` so the status bar icon reflects activity.
        MenuBarExtra(
            "ClipDictate",
            systemImage: isRecording ? "mic.fill" : "mic"
        ) {
            MenuBarRootView()
                .environmentObject(appModel)
        }
        .menuBarExtraStyle(.window)

        WindowGroup(id: "settings") {
            SettingsView()
                .environmentObject(appModel)
                .frame(minWidth: 520, maxWidth: .infinity, minHeight: 720, maxHeight: .infinity)
        }

        WindowGroup(id: "history") {
            HistoryView()
                .environmentObject(appModel)
                .frame(minWidth: 900, maxWidth: .infinity, minHeight: 720, maxHeight: .infinity)
        }
    }
}

