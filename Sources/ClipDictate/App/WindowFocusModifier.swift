import SwiftUI
import AppKit

/// Ensures a macOS window is brought to front (without creating duplicates).
/// We use `restorationIdentifier` so the menu bar can locate the window later.
struct WindowFocusModifier: NSViewRepresentable {
    let restorationIdentifier: NSUserInterfaceItemIdentifier
    let level: NSWindow.Level

    init(restorationIdentifier: String, level: NSWindow.Level = .floating) {
        self.restorationIdentifier = NSUserInterfaceItemIdentifier(restorationIdentifier)
        self.level = level
    }

    func makeNSView(context: Context) -> NSView {
        let v = NSView(frame: .zero)
        DispatchQueue.main.async { [weak v] in
            guard let v else { return }
            focus(v)
        }
        return v
    }

    func updateNSView(_ nsView: NSView, context: Context) {
        DispatchQueue.main.async { [weak nsView] in
            guard let nsView else { return }
            focus(nsView)
        }
    }

    static func dismantleNSView(_ nsView: NSView, coordinator: ()) {
        guard let w = nsView.window else { return }
        if w.identifier == NSUserInterfaceItemIdentifier("clipdictate.settings.window") {
            w.level = .normal
        }
    }

    private func focus(_ nsView: NSView) {
        guard let w = nsView.window else { return }
        w.identifier = restorationIdentifier
        w.level = level
        w.orderFrontRegardless()
        NSApp.activate(ignoringOtherApps: false)
    }
}

