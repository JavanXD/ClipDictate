import SwiftUI
import AppKit
import CoreGraphics

/// Captures the next key combination the user presses in the Settings window.
/// Used to let users define a custom push-to-talk shortcut.
struct ShortcutCaptureView: NSViewRepresentable {
    let onCapture: (HotkeyShortcut) -> Void
    let onCancel: () -> Void

    func makeNSView(context: Context) -> NSView {
        let view = KeyCaptureNSView()
        view.onCapture = onCapture
        view.onCancel = onCancel
        DispatchQueue.main.async {
            view.window?.makeFirstResponder(view)
        }
        return view
    }

    func updateNSView(_ nsView: NSView, context: Context) {
        // no-op
    }

    final class KeyCaptureNSView: NSView {
        var onCapture: ((HotkeyShortcut) -> Void)?
        var onCancel: (() -> Void)?

        override var acceptsFirstResponder: Bool { true }

        override func keyDown(with event: NSEvent) {
            // Escape cancels shortcut capture.
            if event.keyCode == 53 {
                onCancel?()
                return
            }

            // Ignore modifier keys themselves so `Control + Space` captures `Space`, not `Control`.
            // These key codes correspond to Command/Shift/Option/Control on macOS (best-effort).
            let ignoredModifierKeyCodes: Set<UInt16> = [55, 56, 58, 59, 60]
            if ignoredModifierKeyCodes.contains(event.keyCode) {
                return
            }

            let keyCode = CGKeyCode(event.keyCode)
            let flags = event.modifierFlags

            var cgMods: CGEventFlags = []
            if flags.contains(.control) { cgMods.insert(.maskControl) }
            if flags.contains(.option) { cgMods.insert(.maskAlternate) }
            if flags.contains(.shift) { cgMods.insert(.maskShift) }
            if flags.contains(.command) { cgMods.insert(.maskCommand) }

            let shortcut = HotkeyShortcut(keyCode: keyCode, modifiers: cgMods)
            guard shortcut.isValidForGlobalCapture else {
                // Keep capturing until a usable combo is pressed (or Esc cancels).
                return
            }
            onCapture?(shortcut)
        }
    }
}

