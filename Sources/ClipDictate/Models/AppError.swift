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
            return "Microphone access is required. Open ClipDictate Settings and enable Microphone permission.".loc
        case .invalidAPIKey:
            return "No valid OpenAI API key found. Open ClipDictate Settings and paste your API key.".loc
        case .rateLimited:
            return "Rate limited (try again)".loc
        case .timeout:
            return "Request timed out".loc
        case .emptyTranscript:
            return "No transcript captured".loc
        case .recordingTooShort:
            return "Recording too short".loc
        case .networkFailure:
            return "Network error. Check your connection and try again.".loc
        case .inputMonitoringDenied:
            return "Input Monitoring is required for the press-and-hold shortcut. Open ClipDictate Settings and enable Input Monitoring.".loc
        case .transcriptionFailed(let message):
            return message
        case .cleanupFailed(let message):
            return message
        case .hotkeySetupFailed(let message):
            return message
        case .unknown:
            return "Unexpected error".loc
        }
    }
}

