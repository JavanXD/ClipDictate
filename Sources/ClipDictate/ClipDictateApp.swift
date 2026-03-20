import SwiftUI

@main
struct ClipDictateApp: App {
    @StateObject private var appModel = AppModel()
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate

    var body: some Scene {
        // Menu bar entry point (no dock icon by default; dock hiding handled in Xcode build settings).
        MenuBarExtra("ClipDictate", systemImage: "mic") {
            MenuBarRootView()
                .environmentObject(appModel)
        }
        .menuBarExtraStyle(.window)

        WindowGroup(id: "settings") {
            SettingsView()
                .environmentObject(appModel)
                .frame(width: 520, height: 720)
        }

        WindowGroup(id: "history") {
            HistoryView()
                .environmentObject(appModel)
                .frame(width: 520, height: 520)
        }
    }
}

