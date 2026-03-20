import Foundation
import CoreGraphics
import ApplicationServices

/// Global press-and-hold hotkey implemented via a CGEventTap.
/// Triggers:
/// - `onPressed` on keyDown of the shortcut key + modifiers
/// - `onReleased` on keyUp
final class PressHoldGlobalHotkeyService: HotkeyService {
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

        let eventsOfInterest =
            (1 << CGEventType.keyDown.rawValue) |
            (1 << CGEventType.keyUp.rawValue)

        let refcon = Unmanaged.passUnretained(self).toOpaque()
        let callback: CGEventTapCallBack = { _, type, event, userInfo in
            let service = Unmanaged<PressHoldGlobalHotkeyService>.fromOpaque(userInfo!).takeUnretainedValue()
            service.handle(eventType: type, event: event)
            return Unmanaged.passUnretained(event)
        }

        // kCGHIDEventTap requires Input Monitoring permission on modern macOS.
        let tap = CGEvent.tapCreate(
            tap: .cgSessionEventTap,
            place: .headInsertEventTap,
            options: .defaultTap,
            eventsOfInterest: CGEventMask(eventsOfInterest),
            callback: callback,
            userInfo: refcon
        )

        guard let tap else {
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

        // Ensure the event tap is driven even though we were called from SwiftUI.
        // This is a best-effort; Xcode/SwiftUI runloops typically are fine.
        _ = runLoop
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

    private func handle(eventType: CGEventType, event: CGEvent) {
        callbackQueue.async { [weak self] in
            guard let self else { return }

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
                if !self.isHeld {
                    self.isHeld = true
                    self.onPressed?()
                }
            case .keyUp:
                if self.isHeld {
                    self.isHeld = false
                    self.onReleased?()
                }
            default:
                break
            }
        }
    }
}

