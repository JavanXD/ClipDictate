import Foundation
import AppKit

/// Non-activating, transient HUD for recording/transcribing/copy feedback.
@MainActor
final class TransientHUDService: HUDService {
    private let showEnabled: () -> Bool
    private let playSoundsEnabled: () -> Bool

    private var panel: NSPanel?
    private var iconView: NSImageView?
    private var messageField: NSTextField?
    private var levelMeterView: RecordingLevelMeterView?
    private var levelMeterWidthConstraint: NSLayoutConstraint?
    private var textMeterSpacingConstraint: NSLayoutConstraint?
    private var dismissWorkItem: DispatchWorkItem?
    private var isShowingRecording = false

    private let minWidth: CGFloat = 200
    private let horizontalPadding: CGFloat = 14
    private let iconSize: CGFloat = 16
    private let iconTextSpacing: CGFloat = 8
    private let textMeterSpacing: CGFloat = 10
    private let meterWidth: CGFloat = 36
    private let screenPadding: CGFloat = 16

    init(showEnabled: @escaping () -> Bool, playSoundsEnabled: @escaping () -> Bool) {
        self.showEnabled = showEnabled
        self.playSoundsEnabled = playSoundsEnabled
    }

    func showRecording() {
        isShowingRecording = true
        show(message: "Recording…", iconSystemName: "mic.fill", iconTintColor: .systemRed, dismissAfter: nil)
        setLevelMeterVisible(true)
        levelMeterView?.level = 0
        if showEnabled() {
            resizeAndPositionPanel(for: "Recording…")
        }
    }

    func updateRecordingLevel(_ level: Float) {
        guard isShowingRecording, showEnabled() else { return }
        levelMeterView?.level = max(0, min(1, level))
    }

    func updateRecordingCaption(_ message: String) {
        guard isShowingRecording, showEnabled() else { return }
        messageField?.stringValue = message
        resizeAndPositionPanel(for: message)
    }

    func showProcessing(_ message: String) {
        isShowingRecording = false
        setLevelMeterVisible(false)
        show(message: message, iconSystemName: "arrow.triangle.2.circlepath", iconTintColor: nil, dismissAfter: nil)
    }

    func showCopied() {
        isShowingRecording = false
        setLevelMeterVisible(false)
        playSoundIfEnabled(named: NSSound.Name("Glass"))
        show(message: "Copied", iconSystemName: "checkmark.circle.fill", iconTintColor: .systemGreen, dismissAfter: 1.0)
    }

    func showError(_ message: String) {
        isShowingRecording = false
        setLevelMeterVisible(false)
        playSoundIfEnabled(named: NSSound.Name("Basso"))
        show(message: message, iconSystemName: "exclamationmark.circle.fill", iconTintColor: .systemRed, dismissAfter: 2.5)
    }

    func hide() {
        isShowingRecording = false
        setLevelMeterVisible(false)
        dismissWorkItem?.cancel()
        dismissWorkItem = nil
        panel?.orderOut(nil)
    }

    private func playSoundIfEnabled(named name: NSSound.Name) {
        guard playSoundsEnabled() else { return }
        NSSound(named: name)?.play()
    }

    private func ensurePanel() {
        guard panel == nil else { return }

        let width: CGFloat = minWidth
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

        let iconView = NSImageView(frame: .zero)
        iconView.translatesAutoresizingMaskIntoConstraints = false
        iconView.imageScaling = .scaleProportionallyUpOrDown
        iconView.symbolConfiguration = NSImage.SymbolConfiguration(pointSize: 14, weight: .semibold)
        iconView.contentTintColor = NSColor.secondaryLabelColor
        iconView.image = nil

        let label = NSTextField(labelWithString: "")
        label.translatesAutoresizingMaskIntoConstraints = false
        label.alignment = .left
        label.font = .systemFont(ofSize: 13, weight: .semibold)
        label.textColor = NSColor.secondaryLabelColor
        label.lineBreakMode = .byTruncatingTail
        label.maximumNumberOfLines = 2
        label.backgroundColor = .clear
        label.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)

        let meter = RecordingLevelMeterView(frame: .zero)
        meter.translatesAutoresizingMaskIntoConstraints = false
        meter.isHidden = true

        if let content = p.contentView {
            content.subviews.forEach { $0.removeFromSuperview() }
            content.addSubview(effectView)
            content.addSubview(iconView)
            content.addSubview(label)
            content.addSubview(meter)

            let meterWidthConstraint = meter.widthAnchor.constraint(equalToConstant: 0)
            let spacingConstraint = label.trailingAnchor.constraint(equalTo: meter.leadingAnchor, constant: 0)

            NSLayoutConstraint.activate([
                iconView.leadingAnchor.constraint(equalTo: content.leadingAnchor, constant: horizontalPadding),
                iconView.centerYAnchor.constraint(equalTo: content.centerYAnchor),
                iconView.widthAnchor.constraint(equalToConstant: iconSize),
                iconView.heightAnchor.constraint(equalToConstant: iconSize),

                label.leadingAnchor.constraint(equalTo: iconView.trailingAnchor, constant: iconTextSpacing),
                spacingConstraint,
                label.centerYAnchor.constraint(equalTo: content.centerYAnchor),
                label.topAnchor.constraint(greaterThanOrEqualTo: content.topAnchor, constant: 10),
                label.bottomAnchor.constraint(lessThanOrEqualTo: content.bottomAnchor, constant: -10),

                meter.trailingAnchor.constraint(equalTo: content.trailingAnchor, constant: -horizontalPadding),
                meter.centerYAnchor.constraint(equalTo: content.centerYAnchor),
                meter.heightAnchor.constraint(equalToConstant: 18),
                meterWidthConstraint
            ])

            self.levelMeterWidthConstraint = meterWidthConstraint
            self.textMeterSpacingConstraint = spacingConstraint
        }

        panel = p
        self.iconView = iconView
        messageField = label
        levelMeterView = meter
    }

    private func setLevelMeterVisible(_ visible: Bool) {
        levelMeterView?.isHidden = !visible
        levelMeterWidthConstraint?.constant = visible ? meterWidth : 0
        textMeterSpacingConstraint?.constant = visible ? -textMeterSpacing : 0
        if !visible {
            levelMeterView?.level = 0
        }
    }

    private func show(message: String, iconSystemName: String?, iconTintColor: NSColor?, dismissAfter: Double?) {
        guard showEnabled() else { return }

        ensurePanel()
        messageField?.stringValue = message
        messageField?.textColor = iconTintColor ?? .secondaryLabelColor

        if let iconSystemName {
            iconView?.image = NSImage(systemSymbolName: iconSystemName, accessibilityDescription: nil)
            if let iconTintColor {
                iconView?.contentTintColor = iconTintColor
            } else {
                iconView?.contentTintColor = .secondaryLabelColor
            }
        } else {
            iconView?.image = nil
        }

        resizeAndPositionPanel(for: message)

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

    private func resizeAndPositionPanel(for message: String) {
        guard let panel, let screen = preferredScreen() else { return }

        let visible = screen.visibleFrame
        let maxWidth = max(minWidth, min(420, visible.width - (screenPadding * 2)))
        let meterSpace = (levelMeterView?.isHidden == false) ? (textMeterSpacing + meterWidth) : 0

        let font = messageField?.font ?? .systemFont(ofSize: 13, weight: .semibold)
        let textMaxWidth = maxWidth - horizontalPadding * 2 - iconSize - iconTextSpacing - meterSpace
        let textRect = (message as NSString).boundingRect(
            with: NSSize(width: textMaxWidth, height: 80),
            options: [.usesLineFragmentOrigin, .usesFontLeading],
            attributes: [.font: font]
        )

        let contentWidth = ceil(textRect.width) + horizontalPadding * 2 + iconSize + iconTextSpacing + meterSpace
        let width = min(maxWidth, max(minWidth, contentWidth))
        let height: CGFloat = textRect.height > 22 ? 58 : 46

        // Top-center keeps long toasts fully on-screen (top-right was clipping).
        let x = visible.midX - width / 2
        let y = visible.maxY - height - 8 - screenPadding
        let clampedX = min(max(x, visible.minX + screenPadding), visible.maxX - width - screenPadding)
        let clampedY = min(max(y, visible.minY + screenPadding), visible.maxY - height - screenPadding)

        panel.setFrame(NSRect(x: clampedX, y: clampedY, width: width, height: height), display: true)
    }

    private func preferredScreen() -> NSScreen? {
        let mouse = NSEvent.mouseLocation
        return NSScreen.screens.first { NSMouseInRect(mouse, $0.frame, false) } ?? NSScreen.main
    }
}

/// Compact 5-bar mic level meter for the recording HUD.
private final class RecordingLevelMeterView: NSView {
    var level: Float = 0 {
        didSet {
            let clamped = max(0, min(1, level))
            if abs(clamped - oldValue) > 0.01 {
                needsDisplay = true
            }
        }
    }

    private let barCount = 5

    override var isFlipped: Bool { true }

    override func draw(_ dirtyRect: NSRect) {
        guard let context = NSGraphicsContext.current?.cgContext else { return }

        let barWidth: CGFloat = 4
        let spacing: CGFloat = 3
        let totalWidth = CGFloat(barCount) * barWidth + CGFloat(barCount - 1) * spacing
        let originX = (bounds.width - totalWidth) / 2
        let maxHeight = bounds.height

        let activeBars = Int(round(CGFloat(level) * CGFloat(barCount)))

        for index in 0..<barCount {
            let heightFraction = CGFloat(index + 1) / CGFloat(barCount)
            let barHeight = max(3, maxHeight * (0.35 + 0.65 * heightFraction))
            let x = originX + CGFloat(index) * (barWidth + spacing)
            let y = (maxHeight - barHeight) / 2
            let rect = CGRect(x: x, y: y, width: barWidth, height: barHeight)
            let path = CGPath(roundedRect: rect, cornerWidth: 1.5, cornerHeight: 1.5, transform: nil)

            let isLit = index < activeBars
            let color: NSColor
            if isLit {
                color = index >= 4 ? .systemOrange : .systemRed
            } else {
                color = NSColor.secondaryLabelColor.withAlphaComponent(0.28)
            }

            context.setFillColor(color.cgColor)
            context.addPath(path)
            context.fillPath()
        }
    }
}
