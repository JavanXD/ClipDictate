import Foundation

enum AppError: Error {
    case microphoneDenied(underlying: Error?)
    case networkFailure(underlying: Error?)
    case invalidAPIKey
    /// True rate limit (RPM/TPM). Carries OpenAI detail for History.
    case rateLimited(detail: String?)
    /// Billing/quota exhausted — OpenAI often returns this as HTTP 429 too.
    case insufficientQuota(detail: String?)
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
            return "OpenAI API key missing or rejected (HTTP 401). Check Secrets/openai_api_key.txt or paste a valid key in Settings.".loc
        case .rateLimited(let detail):
            return detail ?? "OpenAI rate limit (HTTP 429). Wait a moment and try again.".loc
        case .insufficientQuota(let detail):
            return detail ?? "OpenAI quota/billing blocked this request. Add credit at platform.openai.com (not a ChatGPT Plus subscription).".loc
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

    /// Short toast copy for the floating HUD (must fit on-screen).
    var hudMessage: String {
        switch self {
        case .microphoneDenied:
            return "Microphone access required".loc
        case .invalidAPIKey:
            return "API key missing or invalid".loc
        case .rateLimited:
            return "Rate limited — try again".loc
        case .insufficientQuota:
            return "OpenAI quota / billing".loc
        case .timeout:
            return "Request timed out".loc
        case .emptyTranscript:
            return "No transcript captured".loc
        case .recordingTooShort:
            return "Recording too short".loc
        case .networkFailure:
            return "Network error".loc
        case .inputMonitoringDenied:
            return "Input Monitoring required".loc
        case .transcriptionFailed:
            return "Transcription failed".loc
        case .cleanupFailed:
            return "Cleanup failed".loc
        case .hotkeySetupFailed:
            return "Hotkey setup failed".loc
        case .unknown:
            return "Unexpected error".loc
        }
    }

    var code: String {
        switch self {
        case .microphoneDenied: return "microphone_denied"
        case .networkFailure: return "network_failure"
        case .invalidAPIKey: return "invalid_api_key"
        case .rateLimited: return "rate_limited"
        case .insufficientQuota: return "insufficient_quota"
        case .timeout: return "timeout"
        case .emptyTranscript: return "empty_transcript"
        case .transcriptionFailed: return "transcription_failed"
        case .cleanupFailed: return "cleanup_failed"
        case .recordingTooShort: return "recording_too_short"
        case .inputMonitoringDenied: return "input_monitoring_denied"
        case .hotkeySetupFailed: return "hotkey_setup_failed"
        case .unknown: return "unknown"
        }
    }
}
