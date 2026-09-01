import Foundation
import CoreGraphics
import ApplicationServices

/// Global press-and-hold hotkey implemented via a CGEventTap.
/// Triggers:
/// - `onPressed` on keyDown of the shortcut key + modifiers
/// - `onReleased` on keyUp
/// - Globe / Fn (`kVK_Function`, keycode 63) via `flagsChanged` + `maskSecondaryFn`
///
/// Uses `.listenOnly` so macOS associates the app with **Input Monitoring**
/// (not Accessibility). Explicitly requests listen-event access so the app
/// appears in System Settings → Privacy & Security → Input Monitoring.
final class PressHoldGlobalHotkeyService: HotkeyService {
    enum FunctionKeyHoldTransition: Equatable {
        case press
        case release
        case ignore
    }

    /// Globe/Fn does not emit keyDown/keyUp; it toggles `maskSecondaryFn` on flagsChanged.
    /// Do not re-fire press while the flag stays set.
    static func functionKeyHoldTransition(currentlyHeld: Bool, secondaryFnDown: Bool) -> FunctionKeyHoldTransition {
        if secondaryFnDown {
            return currentlyHeld ? .ignore : .press
        }
        return currentlyHeld ? .release : .ignore
    }

    private var eventTap: CFMachPort?
    private var runLoopSource: CFRunLoopSource?
    private var runLoop: CFRunLoop = CFRunLoopGetCurrent()

    private var expectedShortcut: HotkeyShortcut = .init(keyCode: 49, modifiers: .maskControl)
    private var onPressed: (() -> Void)?
    private var onReleased: (() -> Void)?
    private var onError: ((AppError) -> Void)?

    private var isHeld = false
    private let callbackQueue = DispatchQueue(label: "ClipDictate.HotkeyCallback")

    func startListening(
        shortcut: HotkeyShortcut,
        onPressed: @escaping () -> Void,
        onReleased: @escaping () -> Void,
        onError: @escaping (AppError) -> Void
    ) {
        stopListening()

        self.expectedShortcut = shortcut
        self.onPressed = onPressed
        self.onReleased = onReleased
        self.onError = onError

        // Register with TCC / show the system prompt when possible.
        // Without this, ad-hoc local builds often never appear in the Input Monitoring list.
        let granted = Permissions.requestInputMonitoringAccess()
        if !granted {
            AppLogger.info("input_monitoring_preflight granted=0")
        }

        // Include flagsChanged so Globe/Fn (keycode 63) can be used as a hold shortcut.
        // Include tap-disable notifications so we can re-enable after system timeout.
        let eventsOfInterest =
            (1 << CGEventType.keyDown.rawValue) |
            (1 << CGEventType.keyUp.rawValue) |
            (1 << CGEventType.flagsChanged.rawValue) |
            (1 << CGEventType.tapDisabledByTimeout.rawValue) |
            (1 << CGEventType.tapDisabledByUserInput.rawValue)

        let refcon = Unmanaged.passUnretained(self).toOpaque()
        let callback: CGEventTapCallBack = { _, type, event, userInfo in
            guard let userInfo else {
                return Unmanaged.passUnretained(event)
            }
            let service = Unmanaged<PressHoldGlobalHotkeyService>.fromOpaque(userInfo).takeUnretainedValue()
            service.handle(eventType: type, event: event)
            return Unmanaged.passUnretained(event)
        }

        // listenOnly → Input Monitoring. defaultTap often maps to Accessibility instead.
        let tap = CGEvent.tapCreate(
            tap: .cgSessionEventTap,
            place: .headInsertEventTap,
            options: .listenOnly,
            eventsOfInterest: CGEventMask(eventsOfInterest),
            callback: callback,
            userInfo: refcon
        )

        guard let tap else {
            AppLogger.error("hotkey_tap_create_failed")
            onError(.inputMonitoringDenied)
            return
        }

        eventTap = tap

        runLoop = CFRunLoopGetCurrent()
        let source = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, tap, 0)
        runLoopSource = source
        if let source {
            CFRunLoopAddSource(runLoop, source, .commonModes)
        }

        CGEvent.tapEnable(tap: tap, enable: true)
        AppLogger.info("hotkey_tap_enabled listen_only=1")
    }

    func stopListening() {
        if let tap = eventTap {
            CGEvent.tapEnable(tap: tap, enable: false)
        }
        if let source = runLoopSource {
            CFRunLoopRemoveSource(runLoop, source, .commonModes)
        }
        eventTap = nil
        runLoopSource = nil
        isHeld = false
        onPressed = nil
        onReleased = nil
        onError = nil
    }

    /// Clears sticky hold state (e.g. after sleep/wake when keyUp was missed).
    func resetHoldState() {
        callbackQueue.async { [weak self] in
            self?.isHeld = false
        }
    }

    private func handle(eventType: CGEventType, event: CGEvent) {
        // System may disable the tap under load; re-enable and clear sticky hold.
        if eventType == .tapDisabledByTimeout || eventType == .tapDisabledByUserInput {
            callbackQueue.async { [weak self] in
                guard let self else { return }
                if let tap = self.eventTap {
                    CGEvent.tapEnable(tap: tap, enable: true)
                }
                // Drop sticky hold — we likely missed the matching keyUp while disabled.
                self.isHeld = false
                AppLogger.info("hotkey_tap_reenabled reason=\(eventType == .tapDisabledByTimeout ? "timeout" : "user_input")")
            }
            return
        }

        callbackQueue.async { [weak self] in
            guard let self else { return }

            if self.expectedShortcut.isFunctionKey {
                self.handleFunctionKey(eventType: eventType, event: event)
                return
            }

            let keyCode = CGKeyCode(event.getIntegerValueField(.keyboardEventKeycode))

            guard keyCode == self.expectedShortcut.keyCode else {
                return
            }

            switch eventType {
            case .keyDown:
                let flags = event.flags
                guard flags.contains(self.expectedShortcut.modifiers) else {
                    return
                }
                self.notePressedIfNeeded()
            case .keyUp:
                self.noteReleasedIfNeeded()
            default:
                break
            }
        }
    }

    private func handleFunctionKey(eventType: CGEventType, event: CGEvent) {
        switch eventType {
        case .flagsChanged:
            let fnDown = event.flags.contains(.maskSecondaryFn)
            switch Self.functionKeyHoldTransition(currentlyHeld: isHeld, secondaryFnDown: fnDown) {
            case .press:
                notePressedIfNeeded()
            case .release:
                noteReleasedIfNeeded()
            case .ignore:
                break
            }
        case .keyDown:
            let keyCode = CGKeyCode(event.getIntegerValueField(.keyboardEventKeycode))
            guard keyCode == HotkeyShortcut.functionKeyCode else { return }
            notePressedIfNeeded()
        case .keyUp:
            let keyCode = CGKeyCode(event.getIntegerValueField(.keyboardEventKeycode))
            guard keyCode == HotkeyShortcut.functionKeyCode else { return }
            noteReleasedIfNeeded()
        default:
            break
        }
    }

    private func notePressedIfNeeded() {
        guard !isHeld else { return }
        isHeld = true
        // Hop to main promptly so recording HUD starts within the press budget.
        DispatchQueue.main.async { [weak self] in
            self?.onPressed?()
        }
    }

    private func noteReleasedIfNeeded() {
        guard isHeld else { return }
        isHeld = false
        DispatchQueue.main.async { [weak self] in
            self?.onReleased?()
        }
    }
}
