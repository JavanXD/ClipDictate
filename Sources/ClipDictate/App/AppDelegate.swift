import AppKit
import SwiftUI
import Combine

/// Application lifecycle for the menu-bar utility.
///
/// Owns the shared `AppModel` and the AppKit status item (mic).
/// Important: do **not** flip `NSApp` activation policy for Settings — that is a
/// common reason menu-bar icons disappear on modern macOS.
@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private(set) static weak var shared: AppDelegate?

    private var openSettingsObserver: NSObjectProtocol?
    private var hostingSettingsWindow: NSWindow?
    private var storedAppModel: AppModel?
    private var statusItemController: MenuBarStatusItemController?
    private var recordingCancellable: AnyCancellable?
    private var isPresentingSettings = false
    private var pendingLaunchSettingsWorkItem: DispatchWorkItem?
    private static let hasShownWelcomeKey = "clipdictate.hasShownWelcome"
    private static let settingsWindowID = NSUserInterfaceItemIdentifier("clipdictate.settings")

    var appModel: AppModel {
        if let storedAppModel {
            return storedAppModel
        }
        let model = AppModel()
        storedAppModel = model
        observeRecording(model)
        return model
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        Self.shared = self
        terminateOlderInstancesIfNeeded()
        NSWindow.allowsAutomaticWindowTabbing = false

        // Stay accessory for the whole lifetime. LSUIElement=true in Info.plist.
        // Do not call setActivationPolicy(.regular) later — it can hide status items.
        forceAccessoryPolicy()

        // Personal local-dev: seed OpenAI key from ~/Projects/_not_share (or App Support
        // local-dev file) so Settings does not keep asking after reinstalls.
        _ = LocalDevAPIKeySource.seedIntoSecureStoreIfNeeded(
            reference: appModel.settingsStore.settings.apiKeyReference
        )

        installMenuBarStatusItem()

        // Close any SwiftUI WindowGroup window that may auto-open on launch
        // (History scene is suppressed via defaultLaunchBehavior when available).
        DispatchQueue.main.async { [weak self] in
            self?.closeAutoOpenedUtilityWindows()
            self?.forceAccessoryPolicy()
            self?.statusItemController?.ensureVisible()
        }

        openSettingsObserver = NotificationCenter.default.addObserver(
            forName: .clipDictateOpenSettings,
            object: nil,
            queue: .main
        ) { _ in
            Task { @MainActor in
                AppDelegate.shared?.presentSettings()
            }
        }

        let args = ProcessInfo.processInfo.arguments
        let forceShow = args.contains("--show-settings") || args.contains("--show-ui")
        let firstLaunch = UserDefaults.standard.bool(forKey: Self.hasShownWelcomeKey) == false
        if forceShow || firstLaunch {
            UserDefaults.standard.set(true, forKey: Self.hasShownWelcomeKey)
            schedulePresentSettingsOnce(after: 0.5)
        }

        // Re-assert visibility after launch UI settles (Control Center can re-apply hide flags).
        for delay in [0.2, 1.0, 3.0] as [TimeInterval] {
            DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak self] in
                self?.forceAccessoryPolicy()
                self?.statusItemController?.ensureVisible()
            }
        }

        AppLogger.info("app_launched status_item=1 activation=\(String(describing: NSApp.activationPolicy().rawValue))")
    }

    func applicationDidBecomeActive(_ notification: Notification) {
        forceAccessoryPolicy()
        statusItemController?.ensureVisible()
    }

    /// Without this, closing Settings can terminate the process and remove the mic.
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        false
    }

    func applicationWillTerminate(_ notification: Notification) {
        pendingLaunchSettingsWorkItem?.cancel()
        if let openSettingsObserver {
            NotificationCenter.default.removeObserver(openSettingsObserver)
        }
        recordingCancellable?.cancel()
    }

    private func installMenuBarStatusItem() {
        let model = appModel
        if statusItemController == nil {
            statusItemController = MenuBarStatusItemController()
        }
        statusItemController?.install(appModel: model)
        statusItemController?.ensureVisible()
    }

    private func observeRecording(_ model: AppModel) {
        recordingCancellable?.cancel()
        recordingCancellable = model.$state
            .receive(on: DispatchQueue.main)
            .sink { [weak self] state in
                let recording = if case .recording = state { true } else { false }
                self?.statusItemController?.updateRecording(recording)
            }
    }

    private func schedulePresentSettingsOnce(after delay: TimeInterval) {
        pendingLaunchSettingsWorkItem?.cancel()
        let work = DispatchWorkItem { [weak self] in
            self?.presentSettings()
        }
        pendingLaunchSettingsWorkItem = work
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: work)
    }

    private func forceAccessoryPolicy() {
        if NSApp.activationPolicy() != .accessory {
            NSApp.setActivationPolicy(.accessory)
            AppLogger.info("activation_policy restored=accessory")
        }
    }

    private func closeAutoOpenedUtilityWindows() {
        for window in NSApp.windows where !isSettingsWindow(window) {
            guard window.styleMask.contains(.titled), window.contentView != nil else { continue }
            let title = window.title.lowercased()
            if title.contains("history") || title.isEmpty || title == "clipdictate" {
                window.close()
            }
        }
    }

    func presentSettings() {
        // Keep accessory policy. Activating is enough to show a settings window.
        forceAccessoryPolicy()
        NSApp.activate(ignoringOtherApps: true)
        statusItemController?.ensureVisible()

        if let existing = findSettingsWindow() {
            hostingSettingsWindow = existing
            bringSettingsToFront(existing)
            closeDuplicateSettingsWindows(keeping: existing)
            return
        }

        guard !isPresentingSettings else { return }
        isPresentingSettings = true
        defer { isPresentingSettings = false }

        if let existing = findSettingsWindow() {
            hostingSettingsWindow = existing
            bringSettingsToFront(existing)
            closeDuplicateSettingsWindows(keeping: existing)
            return
        }

        let root = SettingsView()
            .environmentObject(appModel)
            .frame(minWidth: 520, minHeight: 720)
        let hosting = NSHostingController(rootView: root)
        let window = NSWindow(contentViewController: hosting)
        window.title = "ClipDictate Settings"
        window.identifier = Self.settingsWindowID
        window.styleMask = [.titled, .closable, .resizable, .miniaturizable]
        window.setContentSize(NSSize(width: 560, height: 760))
        window.isReleasedWhenClosed = false
        window.center()
        window.collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary]
        hostingSettingsWindow = window
        bringSettingsToFront(window)
        closeDuplicateSettingsWindows(keeping: window)
        forceAccessoryPolicy()
        statusItemController?.ensureVisible()

        NotificationCenter.default.addObserver(
            forName: NSWindow.willCloseNotification,
            object: window,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                guard let self else { return }
                if self.hostingSettingsWindow === window {
                    self.hostingSettingsWindow = nil
                }
                self.statusItemController?.ensureVisible()
            }
        }
    }

    func presentHistory() {
        NSApp.activate(ignoringOtherApps: true)
        statusItemController?.ensureVisible()

        if let existing = NSApp.windows.first(where: { $0.title.localizedCaseInsensitiveContains("history") && $0.isVisible }) {
            existing.makeKeyAndOrderFront(nil)
            return
        }

        let root = HistoryView()
            .environmentObject(appModel)
            .frame(minWidth: 900, minHeight: 720)
        let hosting = NSHostingController(rootView: root)
        let window = NSWindow(contentViewController: hosting)
        window.title = "ClipDictate History"
        window.styleMask = [.titled, .closable, .resizable, .miniaturizable]
        window.setContentSize(NSSize(width: 900, height: 720))
        window.isReleasedWhenClosed = false
        window.center()
        window.collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary]
        window.makeKeyAndOrderFront(nil)
    }

    private func bringSettingsToFront(_ window: NSWindow) {
        window.makeKeyAndOrderFront(nil)
        window.orderFrontRegardless()
    }

    private func findSettingsWindow() -> NSWindow? {
        if let hostingSettingsWindow, isSettingsWindow(hostingSettingsWindow) {
            return hostingSettingsWindow
        }
        return NSApp.windows.first { isSettingsWindow($0) && $0.isVisible }
            ?? NSApp.windows.first { isSettingsWindow($0) }
    }

    private func isSettingsWindow(_ window: NSWindow) -> Bool {
        if window.identifier == Self.settingsWindowID { return true }
        let id = window.identifier?.rawValue.lowercased() ?? ""
        let title = window.title.lowercased()
        return id.contains("settings") || title.contains("settings")
    }

    private func closeDuplicateSettingsWindows(keeping keep: NSWindow) {
        for window in NSApp.windows where isSettingsWindow(window) && window !== keep {
            window.close()
        }
    }

    private func terminateOlderInstancesIfNeeded() {
        let myPID = ProcessInfo.processInfo.processIdentifier
        let myBundleID = Bundle.main.bundleIdentifier
        let myExecutableURL = Bundle.main.executableURL?.standardizedFileURL

        let candidates = NSWorkspace.shared.runningApplications.filter { app in
            guard app.processIdentifier != myPID else { return false }

            if let myBundleID, !myBundleID.isEmpty, app.bundleIdentifier == myBundleID {
                return true
            }

            if let myExecutableURL,
               let appExecutableURL = app.executableURL?.standardizedFileURL,
               appExecutableURL == myExecutableURL {
                return true
            }

            return false
        }

        for app in candidates {
            _ = app.terminate()
        }
    }
}
