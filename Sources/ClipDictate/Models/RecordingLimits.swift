import Foundation

/// Practical caps for press-and-hold capture and OpenAI upload.
enum RecordingLimits {
    /// Auto-release and transcribe after this duration. Audio is kept (not dropped).
    static let maxDurationSeconds: TimeInterval = 120
    /// Soft HUD warning this many seconds before the hard stop.
    static let warningLeadSeconds: TimeInterval = 15
    /// Final intentional countdown seconds shown in the HUD (3…2…1) before auto-stop.
    static let countdownLeadSeconds: TimeInterval = 3
    /// OpenAI `/audio/transcriptions` documented max file size (25 MB).
    static let maxUploadBytes: Int64 = 25 * 1024 * 1024

    static var approachingLimitHUDMessage: String {
        let minutes = max(1, Int(maxDurationSeconds) / 60)
        return "Release soon (\(minutes) min max)"
    }

    static func countdownHUDMessage(secondsRemaining: Int) -> String {
        "\(max(1, secondsRemaining))…"
    }
}
