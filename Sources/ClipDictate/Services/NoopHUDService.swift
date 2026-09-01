import Foundation

/// Placeholder HUD. Real implementation will use a non-activating panel for transient feedback.
final class NoopHUDService: HUDService {
    func showRecording() {}
    func updateRecordingLevel(_ level: Float) {}
    func updateRecordingCaption(_ message: String) {}
    func showProcessing(_ message: String) {}
    func showCopied() {}
    func showError(_ message: String) {}
    func hide() {}
}

