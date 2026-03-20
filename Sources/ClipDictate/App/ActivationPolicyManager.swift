import AppKit
import Foundation

enum ActivationPolicyManager {
    @MainActor
    static func setDockVisible(_ visible: Bool) {
        let policy: NSApplication.ActivationPolicy = visible ? .regular : .accessory
        NSApp.setActivationPolicy(policy)
    }
}

