import AppKit
import SwiftUI

/// Sole menu-bar presence: AppKit `NSStatusItem` with an unmistakable text label.
///
/// Why the mic was missing (checklist):
/// 1. SwiftUI `MenuBarExtra` vanished when activation policy flipped accessory↔regular
///    (Settings used to call `setDockVisible(true)` / `--show-settings` at install).
/// 2. Closing the last window could quit the process (`applicationShouldTerminateAfterLastWindowClosed`).
/// 3. Image-only items are easy to miss / collapse into the menu-bar overflow.
/// 4. **macOS Control Center prefs** (`NSStatusItem Visible Item-N = 0`) hide unnamed
///    status items after menu-bar customization / Sequoia–Tahoe migration.
/// 5. Autosaved “dragged out” visibility prefs can keep an item permanently hidden.
///
/// This controller: stable autosave name, force-visible every launch, text+icon, no policy flips.
@MainActor
final class MenuBarStatusItemController: NSObject {
    private static let autosaveName = "ClipDictate"
    private static let visibleDefaultsKey = "NSStatusItem Visible ClipDictate"
    private static let positionDefaultsKey = "NSStatusItem Preferred Position ClipDictate"

    private var statusItem: NSStatusItem?
    private var popover: NSPopover?
    private var eventMonitor: Any?
    private weak var appModel: AppModel?

    func install(appModel: AppModel) {
        self.appModel = appModel
        clearStaleVisibilityPrefs()
        forceVisibilityPreference()
        recreate()
        // Button can be nil for one run-loop tick on some macOS versions.
        DispatchQueue.main.async { [weak self] in
            self?.ensureVisible()
            self?.logStatus()
        }
        AppLogger.info(
            "menubar_status_item installed visible=\(statusItem?.isVisible == true) button=\(statusItem?.button != nil) title=\(statusItem?.button?.title ?? "") length=\(statusItem?.length ?? -1)"
        )
    }

    func ensureVisible() {
        forceVisibilityPreference()
        if statusItem?.button == nil {
            recreate()
        }
        statusItem?.autosaveName = Self.autosaveName
        statusItem?.isVisible = true
        // Keep a concrete length so a crowded / notch menu bar does not collapse us to zero.
        statusItem?.length = 88
        applyAppearance(isRecording: isRecording)
        logStatus()
    }

    func updateRecording(_ isRecording: Bool) {
        applyAppearance(isRecording: isRecording)
    }

    private var isRecording: Bool {
        guard let appModel else { return false }
        if case .recording = appModel.state {
            return true
        }
        return false
    }

    private func clearStaleVisibilityPrefs() {
        let defaults = UserDefaults.standard
        for key in defaults.dictionaryRepresentation().keys {
            // Old experiments / unnamed Item-N slots in *our* domain.
            if key.hasPrefix("NSStatusItem Visible"), key != Self.visibleDefaultsKey {
                defaults.removeObject(forKey: key)
            }
            if key.hasPrefix("NSStatusItem Preferred Position"),
               !key.contains(Self.autosaveName) {
                defaults.removeObject(forKey: key)
            }
        }
    }

    private func forceVisibilityPreference() {
        let defaults = UserDefaults.standard
        defaults.set(true, forKey: Self.visibleDefaultsKey)
        // Prefer a position near the right status cluster (lower = further right on many macOS versions).
        if defaults.object(forKey: Self.positionDefaultsKey) == nil {
            defaults.set(40, forKey: Self.positionDefaultsKey)
        }

        // Control Center owns many “Visible Item-N” flags on Sequoia/Tahoe.
        if let cc = UserDefaults(suiteName: "com.apple.controlcenter") {
            cc.set(true, forKey: Self.visibleDefaultsKey)
            if cc.object(forKey: Self.positionDefaultsKey) == nil {
                cc.set(40, forKey: Self.positionDefaultsKey)
            }
            // Older launches may have landed in generic Item-N slots (all currently = 0 / hidden).
            for i in 0...9 {
                let key = "NSStatusItem Visible Item-\(i)"
                if cc.object(forKey: key) as? Bool == false || cc.object(forKey: key) as? Int == 0 {
                    // Do not flip every Item-N — that unhides unrelated apps.
                    // Only ensure our named key is on (above).
                    _ = key
                }
            }
            cc.synchronize()
        }
        defaults.synchronize()
    }

    private func writeDiagnostic(_ message: String) {
        AppLogger.info(message)
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first?
            .appendingPathComponent("ClipDictate", isDirectory: true)
        guard let dir else { return }
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let url = dir.appendingPathComponent("menubar-diagnostic.log")
        let line = "\(ISO8601DateFormatter().string(from: Date())) \(message)\n"
        if let data = line.data(using: .utf8) {
            if FileManager.default.fileExists(atPath: url.path) {
                if let handle = try? FileHandle(forWritingTo: url) {
                    defer { try? handle.close() }
                    _ = try? handle.seekToEnd()
                    try? handle.write(contentsOf: data)
                }
            } else {
                try? data.write(to: url)
            }
        }
    }

    private func recreate() {
        if let statusItem {
            NSStatusBar.system.removeStatusItem(statusItem)
            self.statusItem = nil
        }

        forceVisibilityPreference()

        let item = NSStatusBar.system.statusItem(withLength: 88)
        item.autosaveName = Self.autosaveName
        item.isVisible = true
        // Keep removalAllowed so the system treats this like a normal third-party extra
        // (empty behavior has been observed to keep items stuck in the hidden overflow).
        if #available(macOS 13.0, *) {
            item.behavior = .removalAllowed
        }

        if let button = item.button {
            button.target = self
            button.action = #selector(clicked(_:))
            button.sendAction(on: [.leftMouseUp, .rightMouseUp])
            button.toolTip = "ClipDictate — click for controls"
            button.font = .menuBarFont(ofSize: 12)
            button.setButtonType(.momentaryChange)
        } else {
            AppLogger.error("menubar_status_item button=nil after create")
        }

        statusItem = item
        ensurePopover()
        refreshPopover()
        applyAppearance(isRecording: false)
        writeDiagnostic(
            "recreate done visible=\(item.isVisible) length=\(item.length) autosave=\(item.autosaveName ?? "nil") button=\(item.button != nil)"
        )
    }

    private func ensurePopover() {
        guard popover == nil else { return }
        let pop = NSPopover()
        pop.behavior = .transient
        pop.animates = true
        popover = pop
    }

    private func refreshPopover() {
        guard let appModel, let popover else { return }
        let root = MenuBarRootView()
            .environmentObject(appModel)
            .frame(width: 420)
        popover.contentViewController = NSHostingController(rootView: root)
    }

    private func applyAppearance(isRecording: Bool) {
        guard let button = statusItem?.button else { return }

        let symbol = isRecording ? "mic.fill" : "mic.fill"
        if let image = NSImage(systemSymbolName: symbol, accessibilityDescription: "ClipDictate") {
            let configured = image.withSymbolConfiguration(.init(pointSize: 13, weight: .semibold)) ?? image
            configured.isTemplate = true
            button.image = configured
        } else {
            button.image = nil
        }

        // Text label: unmistakable even when SF Symbols / tint fail, and harder to hide in overflow.
        button.title = isRecording ? " Rec" : " Dictate"
        button.imagePosition = .imageLeft
        button.contentTintColor = isRecording ? .systemRed : nil
        button.appearsDisabled = false
        statusItem?.isVisible = true
        statusItem?.length = 88
    }

    private func logStatus() {
        let item = statusItem
        let button = item?.button
        let windowFrame = button?.window?.frame ?? .zero
        let bounds = button?.bounds ?? .zero
        var screenFrame = bounds
        if let button, let window = button.window {
            screenFrame = window.convertToScreen(button.convert(bounds, to: nil))
        }
        writeDiagnostic(
            "probe visible=\(item?.isVisible == true) title=\(button?.title ?? "") bounds=\(NSStringFromRect(bounds)) window=\(NSStringFromRect(windowFrame)) screenFrame=\(NSStringFromRect(screenFrame)) screen=\(button?.window?.screen?.localizedName ?? "nil") activation=\(NSApp.activationPolicy().rawValue)"
        )
    }

    @objc private func clicked(_ sender: Any?) {
        if NSApp.currentEvent?.type == .rightMouseUp {
            showContextMenu()
        } else {
            togglePopover()
        }
    }

    private func togglePopover() {
        guard let button = statusItem?.button, let popover else { return }
        if popover.isShown {
            popover.performClose(nil)
            stopMonitor()
            return
        }
        refreshPopover()
        NSApp.activate(ignoringOtherApps: true)
        popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
        startMonitor()
    }

    private func showContextMenu() {
        let menu = NSMenu()
        let openItem = NSMenuItem(title: "Open ClipDictate", action: #selector(openPanel), keyEquivalent: "")
        openItem.target = self
        menu.addItem(openItem)
        let settings = NSMenuItem(title: "Settings…", action: #selector(openSettings), keyEquivalent: ",")
        settings.target = self
        menu.addItem(settings)
        menu.addItem(.separator())
        let quit = NSMenuItem(title: "Quit ClipDictate", action: #selector(quit), keyEquivalent: "")
        quit.target = self
        menu.addItem(quit)

        statusItem?.menu = menu
        statusItem?.button?.performClick(nil)
        DispatchQueue.main.async { [weak self] in
            self?.statusItem?.menu = nil
        }
    }

    @objc private func openPanel() { togglePopover() }
    @objc private func openSettings() { AppDelegate.shared?.presentSettings() }
    @objc private func quit() {
        appModel?.prepareForTeardown(hideHUD: true)
        NSApp.terminate(nil)
    }

    private func startMonitor() {
        stopMonitor()
        eventMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in
            Task { @MainActor in
                guard let self, let popover = self.popover, popover.isShown else { return }
                popover.performClose(nil)
                self.stopMonitor()
            }
        }
    }

    private func stopMonitor() {
        if let eventMonitor {
            NSEvent.removeMonitor(eventMonitor)
            self.eventMonitor = nil
        }
    }
}
