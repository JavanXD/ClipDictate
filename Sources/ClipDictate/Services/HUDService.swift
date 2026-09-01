import Foundation

@MainActor
protocol HUDService: AnyObject {
    func showRecording()
    /// Live mic level while recording (`0...1`). No-op unless recording HUD is visible.
    func updateRecordingLevel(_ level: Float)
    /// Update recording HUD copy (e.g. approaching max duration). No-op unless recording HUD is visible.
    func updateRecordingCaption(_ message: String)
    func showProcessing(_ message: String)
    func showCopied()
    func showError(_ message: String)
    /// Immediately hide any visible HUD (used on teardown / cancelled workflows).
    func hide()
}

