import Foundation

@MainActor
protocol HUDService: AnyObject {
    func showRecording()
    /// Live mic level while recording (`0...1`). No-op unless recording HUD is visible.
    func updateRecordingLevel(_ level: Float)
    /// Update recording HUD copy (e.g. approaching max duration). No-op unless recording HUD is visible.
    func updateRecordingCaption(_ message: String)
    /// Live elapsed time while recording. No-op unless recording HUD is visible.
    func updateRecordingElapsed(_ seconds: TimeInterval)
    func showProcessing(_ message: String)
    /// Success toast. `snippet` is the clipboard text (HUD shows a short prefix).
    func showCopied(snippet: String)
    func showError(_ message: String)
    /// Immediately hide any visible HUD (used on teardown / cancelled workflows).
    func hide()
}

