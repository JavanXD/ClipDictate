import Foundation

/// Placeholder hotkey service used while global shortcuts are pending.
final class MockHotkeyService: HotkeyService {
    private var onPressed: (() -> Void)?
    private var onReleased: (() -> Void)?
    private var onError: ((AppError) -> Void)?

    func startListening(
        shortcut: HotkeyShortcut,
        onPressed: @escaping () -> Void,
        onReleased: @escaping () -> Void,
        onError: @escaping (AppError) -> Void
    ) {
        self.onPressed = onPressed
        self.onReleased = onReleased
        self.onError = onError
    }

    func stopListening() {
        onPressed = nil
        onReleased = nil
        onError = nil
    }

    func resetHoldState() {}

    func simulatePressed() {
        onPressed?()
    }

    func simulateReleased() {
        onReleased?()
    }

    func simulateError(_ error: AppError) {
        onError?(error)
    }
}

