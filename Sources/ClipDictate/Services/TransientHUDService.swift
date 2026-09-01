import Foundation
import AppKit

/// Non-activating, transient HUD for recording/transcribing/copy feedback.
@MainActor
final class TransientHUDService: HUDService {
    private let showEnabled: () -> Bool
    private let playSoundsEnabled: () -> Bool

    private var panel: NSPanel?
    private var iconView: NSImageView?
    private var titleField: NSTextField?
    private var detailField: NSTextField?
    private var hintField: NSTextField?
    private var elapsedField: NSTextField?
    private var textStack: NSStackView?
    private var levelMeterView: RecordingLevelMeterView?
    private var levelMeterWidthConstraint: NSLayoutConstraint?
    private var elapsedWidthConstraint: NSLayoutConstraint?
    private var stackElapsedSpacingConstraint: NSLayoutConstraint?
    private var elapsedMeterSpacingConstraint: NSLayoutConstraint?
    private var dismissWorkItem: DispatchWorkItem?
    private var isShowingRecording = false

    private let minWidth: CGFloat = 200
    private let copiedMinWidth: CGFloat = 280
    private let horizontalPadding: CGFloat = 14
    private let iconSize: CGFloat = 16
    private let iconTextSpacing: CGFloat = 8
    private let accessorySpacing: CGFloat = 8
    private let textMeterSpacing: CGFloat = 10
    private let meterWidth: CGFloat = 36
    private let elapsedWidth: CGFloat = 36
    private let screenPadding: CGFloat = 16

    init(showEnabled: @escaping () -> Bool, playSoundsEnabled: @escaping () -> Bool) {
        self.showEnabled = showEnabled
        self.playSoundsEnabled = playSoundsEnabled
    }

    func showRecording() {
        isShowingRecording = true
        applyChrome(iconSystemName: "mic.fill", iconTintColor: .systemRed)
        titleField?.stringValue = "Recording…"
        titleField?.textColor = .systemRed
        titleField?.font = .systemFont(ofSize: 13, weight: .semibold)
        setCopiedDetailsVisible(false)
        setElapsedVisible(true)
        elapsedField?.stringValue = HUDRecordingElapsed.label(seconds: 0)
        setLevelMeterVisible(true)
        levelMeterView?.level = 0
        present(dismissAfter: nil)
    }

    func updateRecordingLevel(_ level: Float) {
        guard isShowingRecording, showEnabled() else { return }
        levelMeterView?.level = max(0, min(1, level))
    }

    func updateRecordingCaption(_ message: String) {
        guard isShowingRecording, showEnabled() else { return }
        titleField?.stringValue = message
        present(dismissAfter: nil)
    }

    func updateRecordingElapsed(_ seconds: TimeInterval) {
        guard isShowingRecording, showEnabled() else { return }
        elapsedField?.stringValue = HUDRecordingElapsed.label(seconds: seconds)
    }

    func showProcessing(_ message: String) {
        isShowingRecording = false
        applyChrome(iconSystemName: "arrow.triangle.2.circlepath", iconTintColor: nil)
        titleField?.stringValue = message
        titleField?.textColor = .secondaryLabelColor
        titleField?.font = .systemFont(ofSize: 13, weight: .semibold)
        setCopiedDetailsVisible(false)
        setElapsedVisible(false)
        setLevelMeterVisible(false)
        present(dismissAfter: nil)
    }

    func showCopied(snippet: String) {
        isShowingRecording = false
        playSoundIfEnabled(named: NSSound.Name("Glass"))
        applyChrome(iconSystemName: "doc.on.clipboard", iconTintColor: .systemGreen)

        titleField?.stringValue = HUDCopiedSnippet.statusTitle
        titleField?.textColor = .systemGreen
        titleField?.font = .systemFont(ofSize: 13, weight: .semibold)

        let quoted = HUDCopiedSnippet.quotedSnippet(from: snippet)
        detailField?.stringValue = quoted
        detailField?.isHidden = quoted.isEmpty
        hintField?.stringValue = HUDCopiedSnippet.pasteHint
        hintField?.isHidden = false
        hintField?.textColor = .tertiaryLabelColor

        setElapsedVisible(false)
        setLevelMeterVisible(false)
        present(dismissAfter: 2.2)
    }

    func showError(_ message: String) {
        isShowingRecording = false
        playSoundIfEnabled(named: NSSound.Name("Basso"))
        applyChrome(iconSystemName: "exclamationmark.circle.fill", iconTintColor: .systemRed)
        titleField?.stringValue = message
        titleField?.textColor = .systemRed
        titleField?.font = .systemFont(ofSize: 13, weight: .semibold)
        setCopiedDetailsVisible(false)
        setElapsedVisible(false)
        setLevelMeterVisible(false)
        present(dismissAfter: 2.5)
    }

    func hide() {
        isShowingRecording = false
        setLevelMeterVisible(false)
        setElapsedVisible(false)
        setCopiedDetailsVisible(false)
        dismissWorkItem?.cancel()
        dismissWorkItem = nil
        panel?.orderOut(nil)
    }

    private func playSoundIfEnabled(named name: NSSound.Name) {
        guard playSoundsEnabled() else { return }
        NSSound(named: name)?.play()
    }

    private static func italicSystemFont(ofSize size: CGFloat) -> NSFont {
        let base = NSFont.systemFont(ofSize: size, weight: .regular)
        return NSFontManager.shared.convert(base, toHaveTrait: .italicFontMask)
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

        let title = Self.makeLabel(font: .systemFont(ofSize: 13, weight: .semibold), color: .secondaryLabelColor, lines: 2)
        let detail = Self.makeLabel(font: Self.italicSystemFont(ofSize: 12), color: .labelColor, lines: 1)
        detail.isHidden = true
        let hint = Self.makeLabel(font: .systemFont(ofSize: 11, weight: .medium), color: .tertiaryLabelColor, lines: 1)
        hint.isHidden = true

        let stack = NSStackView(views: [title, detail, hint])
        stack.translatesAutoresizingMaskIntoConstraints = false
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 1
        stack.setHuggingPriority(.defaultHigh, for: .vertical)

        let elapsed = Self.makeLabel(
            font: .monospacedDigitSystemFont(ofSize: 11, weight: .medium),
            color: .secondaryLabelColor,
            lines: 1
        )
        elapsed.alignment = .right
        elapsed.isHidden = true

        let meter = RecordingLevelMeterView(frame: .zero)
        meter.translatesAutoresizingMaskIntoConstraints = false
        meter.isHidden = true

        if let content = p.contentView {
            content.subviews.forEach { $0.removeFromSuperview() }
            content.addSubview(effectView)
            content.addSubview(iconView)
            content.addSubview(stack)
            content.addSubview(elapsed)
            content.addSubview(meter)

            let meterWidthConstraint = meter.widthAnchor.constraint(equalToConstant: 0)
            let elapsedWidthConstraint = elapsed.widthAnchor.constraint(equalToConstant: 0)
            let stackElapsedSpacing = stack.trailingAnchor.constraint(equalTo: elapsed.leadingAnchor, constant: 0)
            let elapsedMeterSpacing = elapsed.trailingAnchor.constraint(equalTo: meter.leadingAnchor, constant: 0)

            NSLayoutConstraint.activate([
                iconView.leadingAnchor.constraint(equalTo: content.leadingAnchor, constant: horizontalPadding),
                iconView.centerYAnchor.constraint(equalTo: content.centerYAnchor),
                iconView.widthAnchor.constraint(equalToConstant: iconSize),
                iconView.heightAnchor.constraint(equalToConstant: iconSize),

                stack.leadingAnchor.constraint(equalTo: iconView.trailingAnchor, constant: iconTextSpacing),
                stackElapsedSpacing,
                stack.centerYAnchor.constraint(equalTo: content.centerYAnchor),
                stack.topAnchor.constraint(greaterThanOrEqualTo: content.topAnchor, constant: 8),
                stack.bottomAnchor.constraint(lessThanOrEqualTo: content.bottomAnchor, constant: -8),

                elapsed.centerYAnchor.constraint(equalTo: content.centerYAnchor),
                elapsedWidthConstraint,
                elapsedMeterSpacing,

                meter.trailingAnchor.constraint(equalTo: content.trailingAnchor, constant: -horizontalPadding),
                meter.centerYAnchor.constraint(equalTo: content.centerYAnchor),
                meter.heightAnchor.constraint(equalToConstant: 18),
                meterWidthConstraint
            ])

            self.levelMeterWidthConstraint = meterWidthConstraint
            self.elapsedWidthConstraint = elapsedWidthConstraint
            self.stackElapsedSpacingConstraint = stackElapsedSpacing
            self.elapsedMeterSpacingConstraint = elapsedMeterSpacing
        }

        panel = p
        self.iconView = iconView
        titleField = title
        detailField = detail
        hintField = hint
        elapsedField = elapsed
        textStack = stack
        levelMeterView = meter
    }

    private static func makeLabel(font: NSFont, color: NSColor, lines: Int) -> NSTextField {
        let label = NSTextField(labelWithString: "")
        label.translatesAutoresizingMaskIntoConstraints = false
        label.alignment = .left
        label.font = font
        label.textColor = color
        label.usesSingleLineMode = lines == 1
        label.lineBreakMode = .byTruncatingTail
        label.maximumNumberOfLines = lines
        label.cell?.wraps = lines > 1
        label.backgroundColor = .clear
        label.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        return label
    }

    private func applyChrome(iconSystemName: String?, iconTintColor: NSColor?) {
        ensurePanel()
        if let iconSystemName {
            iconView?.image = NSImage(systemSymbolName: iconSystemName, accessibilityDescription: nil)
            iconView?.contentTintColor = iconTintColor ?? .secondaryLabelColor
        } else {
            iconView?.image = nil
        }
    }

    private func setCopiedDetailsVisible(_ visible: Bool) {
        detailField?.isHidden = !visible
        hintField?.isHidden = !visible
        if !visible {
            detailField?.stringValue = ""
            hintField?.stringValue = ""
        }
    }

    private func setElapsedVisible(_ visible: Bool) {
        elapsedField?.isHidden = !visible
        elapsedWidthConstraint?.constant = visible ? elapsedWidth : 0
        stackElapsedSpacingConstraint?.constant = visible ? -accessorySpacing : 0
        if !visible {
            elapsedField?.stringValue = ""
        }
    }

    private func setLevelMeterVisible(_ visible: Bool) {
        levelMeterView?.isHidden = !visible
        levelMeterWidthConstraint?.constant = visible ? meterWidth : 0
        elapsedMeterSpacingConstraint?.constant = visible ? -textMeterSpacing : 0
        if !visible {
            levelMeterView?.level = 0
        }
    }

    private func present(dismissAfter: Double?) {
        guard showEnabled() else { return }
        ensurePanel()
        resizeAndPositionPanel()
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

    private func resizeAndPositionPanel() {
        guard let panel, let screen = preferredScreen() else { return }

        let visible = screen.visibleFrame
        let isCopied = hintField?.isHidden == false
        let floorWidth = isCopied ? copiedMinWidth : minWidth
        let maxWidth = max(floorWidth, min(420, visible.width - (screenPadding * 2)))

        let elapsedSpace = (elapsedField?.isHidden == false) ? (accessorySpacing + elapsedWidth) : 0
        let meterSpace = (levelMeterView?.isHidden == false) ? (textMeterSpacing + meterWidth) : 0
        let textMaxWidth = maxWidth - horizontalPadding * 2 - iconSize - iconTextSpacing - elapsedSpace - meterSpace

        titleField?.preferredMaxLayoutWidth = textMaxWidth
        detailField?.preferredMaxLayoutWidth = textMaxWidth
        hintField?.preferredMaxLayoutWidth = textMaxWidth

        let title = titleField?.stringValue ?? ""
        let detail = detailField?.isHidden == false ? (detailField?.stringValue ?? "") : ""
        let hint = hintField?.isHidden == false ? (hintField?.stringValue ?? "") : ""

        let titleFont = titleField?.font ?? .systemFont(ofSize: 13, weight: .semibold)
        let detailFont = detailField?.font ?? Self.italicSystemFont(ofSize: 12)
        let hintFont = hintField?.font ?? .systemFont(ofSize: 11, weight: .medium)

        func width(of string: String, font: NSFont) -> CGFloat {
            guard !string.isEmpty else { return 0 }
            return ceil((string as NSString).size(withAttributes: [.font: font]).width)
        }

        let textWidth = max(
            width(of: title, font: titleFont),
            width(of: detail, font: detailFont),
            width(of: hint, font: hintFont)
        )
        let cappedTextWidth = min(textMaxWidth, textWidth)

        let contentWidth = cappedTextWidth + horizontalPadding * 2 + iconSize + iconTextSpacing + elapsedSpace + meterSpace
        let width = min(maxWidth, max(floorWidth, contentWidth))

        var lines = 1
        if !detail.isEmpty { lines += 1 }
        if !hint.isEmpty { lines += 1 }
        let height: CGFloat = switch lines {
        case 1: 46
        case 2: 64
        default: 80
        }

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
