import Foundation

protocol HotkeyService: AnyObject {
    /// Begin listening for press/release of the given user-configurable shortcut.
    func startListening(
        shortcut: HotkeyShortcut,
        onPressed: @escaping () -> Void,
        onReleased: @escaping () -> Void,
        onError: @escaping (AppError) -> Void
    )
    /// Disable listening and tear down the event tap / observers.
    func stopListening()
    /// Clears sticky press-hold state after sleep/wake or tap disable.
    func resetHoldState()
}

