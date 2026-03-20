import Foundation

enum AppError: Error {
    case microphoneDenied(underlying: Error?)
    case networkFailure(underlying: Error?)
    case invalidAPIKey
    case rateLimited(underlying: Error?)
    case timeout
    case emptyTranscript
    case transcriptionFailed(message: String)
    case cleanupFailed(message: String)
    case recordingTooShort
    case inputMonitoringDenied
    case hotkeySetupFailed(message: String)
    case unknown(underlying: Error)

    var userFacingMessage: String {
        switch self {
        case .microphoneDenied:
            return "Microphone permission denied"
        case .invalidAPIKey:
            return "Invalid API key"
        case .rateLimited:
            return "Rate limited (try again)"
        case .timeout:
            return "Request timed out"
        case .emptyTranscript:
            return "No transcript captured"
        case .recordingTooShort:
            return "Recording too short"
        case .networkFailure:
            return "Network error"
        case .inputMonitoringDenied:
            return "Input Monitoring permission required for the shortcut"
        case .transcriptionFailed(let message):
            return message
        case .cleanupFailed(let message):
            return message
        case .hotkeySetupFailed(let message):
            return message
        case .unknown:
            return "Unexpected error"
        }
    }
}

