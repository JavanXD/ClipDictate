import Foundation

@MainActor
protocol HUDService: AnyObject {
    func showRecording()
    /// Live mic level while recording (`0...1`). No-op unless recording HUD is visible.
    func updateRecordingLevel(_ level: Float)
    func showProcessing(_ message: String)
    func showCopied()
    func showError(_ message: String)
    /// Immediately hide any visible HUD (used on teardown / cancelled workflows).
    func hide()
}

