import Foundation
import AppKit

/// Non-activating, transient HUD for recording/transcribing/copy feedback.
@MainActor
final class TransientHUDService: HUDService {
    private let showEnabled: () -> Bool

    private var panel: NSPanel?
    private var messageField: NSTextField?
    private var dismissWorkItem: DispatchWorkItem?

    init(showEnabled: @escaping () -> Bool) {
        self.showEnabled = showEnabled
    }

    func showRecording() {
        show(message: "Recording…", dismissAfter: nil)
    }

    func showProcessing(_ message: String) {
        show(message: message, dismissAfter: nil)
    }

    func showCopied() {
        show(message: "Copied", dismissAfter: 1.0)
    }

    func showError(_ message: String) {
        show(message: message, dismissAfter: 2.5)
    }

    private func ensurePanel() {
        guard panel == nil else { return }

        let width: CGFloat = 240
        let height: CGFloat = 46

        let p = NSPanel(
            contentRect: NSRect(x: 0, y: 0, width: width, height: height),
            styleMask: [.nonactivatingPanel, .borderless],
            backing: .buffered,
            defer: false
        )
        p.isFloatingPanel = true
        p.level = .statusBar
        p.ignoresMouseEvents = true
        p.hidesOnDeactivate = false
        p.collectionBehavior = [.canJoinAllSpaces, .transient]
        p.backgroundColor = .clear
        p.hasShadow = false

        let effectView = NSVisualEffectView(frame: p.contentView?.bounds ?? .zero)
        effectView.autoresizingMask = [.width, .height]
        effectView.material = .popover
        effectView.blendingMode = .behindWindow
        effectView.state = .active
        effectView.wantsLayer = true
        effectView.layer?.cornerRadius = 12
        effectView.layer?.masksToBounds = true

        let label = NSTextField(labelWithString: "")
        label.alignment = .center
        label.font = .systemFont(ofSize: 13, weight: .semibold)
        label.textColor = NSColor.secondaryLabelColor
        label.backgroundColor = .clear
        label.translatesAutoresizingMaskIntoConstraints = false

        if let content = p.contentView {
            content.subviews.forEach { $0.removeFromSuperview() }
            content.addSubview(effectView)
            content.addSubview(label)

            NSLayoutConstraint.activate([
                label.centerXAnchor.constraint(equalTo: content.centerXAnchor),
                label.centerYAnchor.constraint(equalTo: content.centerYAnchor)
            ])
        }

        panel = p
        messageField = label
    }

    private func show(message: String, dismissAfter: Double?) {
        guard showEnabled() else { return }

        ensurePanel()
        messageField?.stringValue = message

        positionPanel()

        panel?.orderFrontRegardless()

        dismissWorkItem?.cancel()
        dismissWorkItem = nil

        if let dismissAfter {
            let work = DispatchWorkItem { [weak self] in
                guard let self else { return }
                self.panel?.orderOut(nil)
            }
            dismissWorkItem = work
            DispatchQueue.main.asyncAfter(deadline: .now() + dismissAfter, execute: work)
        }
    }

    private func positionPanel() {
        guard let panel else { return }
        guard let screen = NSScreen.main else { return }

        let visible = screen.visibleFrame
        let padding: CGFloat = 16

        let width = panel.frame.width
        let height = panel.frame.height

        let x = visible.maxX - width - padding
        let y = visible.maxY - height - 8 - padding
        panel.setFrame(NSRect(x: x, y: y, width: width, height: height), display: true)
    }
}

