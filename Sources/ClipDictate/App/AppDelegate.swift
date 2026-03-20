import AppKit
import SwiftUI

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        // Menu bar utility style: no dock icon by default.
        ActivationPolicyManager.setDockVisible(false)
    }
}

