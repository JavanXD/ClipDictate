import Foundation

/// Placeholder HUD. Real implementation will use a non-activating panel for transient feedback.
final class NoopHUDService: HUDService {
    func showRecording() {}
    func showProcessing(_ message: String) {}
    func showCopied() {}
    func showError(_ message: String) {}
}

