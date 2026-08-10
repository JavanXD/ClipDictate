import AppKit
import Foundation

/// Activation policy helper.
///
/// ClipDictate stays `.accessory` for its whole lifetime. Flipping to `.regular`
/// (e.g. to show Settings) is a known way to make menu-bar extras / status items
/// disappear on modern macOS — so this API is intentionally a no-op for `.regular`.
enum ActivationPolicyManager {
    @MainActor
    static func setDockVisible(_ visible: Bool) {
        // Keep accessory always. Callers may still activate the app for windows.
        if NSApp.activationPolicy() != .accessory {
            NSApp.setActivationPolicy(.accessory)
            AppLogger.info("activation_policy forced=accessory requested_dock_visible=\(visible)")
        }
    }
}
