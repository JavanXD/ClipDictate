import Foundation
import AppKit
import CoreGraphics
import IOKit.hid

/// Helpers for Microphone / Input Monitoring TCC prompts and System Settings deep links.
enum Permissions {
    /// True when Input Monitoring (listen-event) is already granted.
    static func hasInputMonitoringAccess() -> Bool {
        if CGPreflightListenEventAccess() {
            return true
        }
        // Fallback used on some macOS builds where CGPreflight is stale.
        return IOHIDCheckAccess(kIOHIDRequestTypeListenEvent) == kIOHIDAccessTypeGranted
    }

    /// Asks macOS to register this app under Input Monitoring and show the system prompt when possible.
    /// - Returns: `true` if access is already granted (or just granted).
    @discardableResult
    static func requestInputMonitoringAccess() -> Bool {
        if hasInputMonitoringAccess() {
            return true
        }
        // Prefer the CG API; also poke IOHID so the app shows up in the list.
        _ = CGRequestListenEventAccess()
        _ = IOHIDRequestAccess(kIOHIDRequestTypeListenEvent)
        return hasInputMonitoringAccess()
    }

    static func openInputMonitoringSettings() {
        openPrivacyPane(anchor: "Privacy_ListenEvent")
    }

    static func openMicrophoneSettings() {
        openPrivacyPane(anchor: "Privacy_Microphone")
    }

    /// Keyboard pane — Globe / Fn “Press Globe key to” lives here.
    static func openKeyboardSettings() {
        let candidates = [
            "x-apple.systempreferences:com.apple.Keyboard-Settings.extension",
            "x-apple.systempreferences:com.apple.preference.keyboard"
        ]
        for raw in candidates {
            if let url = URL(string: raw), NSWorkspace.shared.open(url) {
                return
            }
        }
    }

    /// Reveal the installed `.app` so the user can add it via the Privacy list “+” button.
    static func revealApplicationBundle() {
        let candidates: [URL] = [
            Bundle.main.bundleURL,
            URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent("Applications/ClipDictate.app"),
            URL(fileURLWithPath: "/Applications/ClipDictate.app")
        ]
        for url in candidates where FileManager.default.fileExists(atPath: url.path) {
            NSWorkspace.shared.activateFileViewerSelecting([url.standardizedFileURL])
            return
        }
    }

    private static func openPrivacyPane(anchor: String) {
        // Prefer modern System Settings deep link; fall back to legacy preference URL.
        let candidates = [
            "x-apple.systempreferences:com.apple.preference.security?\(anchor)",
            "x-apple.systempreferences:com.apple.settings.PrivacySecurity.extension?\(anchor)"
        ]
        for raw in candidates {
            if let url = URL(string: raw), NSWorkspace.shared.open(url) {
                return
            }
        }
    }
}
