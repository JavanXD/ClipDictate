import Foundation

enum AppError: Error {
    case microphoneDenied(underlying: Error?)
    case microphoneNoInput
    case networkFailure(underlying: Error?)
    case invalidAPIKey
    /// True rate limit (RPM/TPM). Carries OpenAI detail for History.
    case rateLimited(detail: String?)
    /// Billing/quota exhausted — OpenAI often returns this as HTTP 429 too.
    case insufficientQuota(detail: String?)
    case timeout
    case emptyTranscript
    case transcriptionFailed(message: String)
    /// Selected model is gone / renamed (404 or `model_not_found`). Recover in Settings.
    case modelUnavailable(detail: String?)
    case cleanupFailed(message: String)
    case recordingTooShort
    case recordingTooLong
    /// Temp / Application Support volume is too full to record safely.
    case insufficientDiskSpace
    /// Soft cap on in-flight takes (queue + active pipeline head).
    case pipelineQueueFull
    case inputMonitoringDenied
    case hotkeySetupFailed(message: String)
    case unknown(underlying: Error)

    var userFacingMessage: String {
        switch self {
        case .microphoneDenied:
            return "Microphone access is required. Open ClipDictate Settings and enable Microphone permission.".loc
        case .microphoneNoInput:
            return "No audio input was detected. ClipDictate selected the built-in microphone when available; please try again.".loc
        case .invalidAPIKey:
            return "This API key was rejected. Paste a valid key in Settings.".loc
        case .rateLimited(let detail):
            return detail ?? "OpenAI is busy right now. Wait a moment and try again.".loc
        case .insufficientQuota(let detail):
            return detail ?? "No OpenAI API credit left. Add credit under Billing (a ChatGPT plan won’t cover this).".loc
        case .timeout:
            return "Request timed out".loc
        case .emptyTranscript:
            return "No transcript captured".loc
        case .recordingTooShort:
            return "Recording too short".loc
        case .recordingTooLong:
            return "This recording is too long for OpenAI’s 25 MB upload limit. Try a shorter take.".loc
        case .insufficientDiskSpace:
            return "Not enough free disk space to record. Free some storage and try again.".loc
        case .pipelineQueueFull:
            return "Too many takes still processing. Wait for one to finish, then try again.".loc
        case .networkFailure:
            return "Network error. Check your connection and try again.".loc
        case .inputMonitoringDenied:
            return "Input Monitoring is required for the shortcut. Open Settings and turn it on.".loc
        case .transcriptionFailed(let message):
            return message
        case .modelUnavailable(let detail):
            return detail ?? "That model is no longer available. Pick another transcription model in Settings.".loc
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
        case .microphoneNoInput:
            return "No microphone input".loc
        case .invalidAPIKey:
            return "API key not accepted".loc
        case .rateLimited:
            return "Busy — try again".loc
        case .insufficientQuota:
            return "Out of credit".loc
        case .timeout:
            return "Request timed out".loc
        case .emptyTranscript:
            return "No transcript captured".loc
        case .recordingTooShort:
            return "Recording too short".loc
        case .recordingTooLong:
            return "Recording too long".loc
        case .insufficientDiskSpace:
            return "Disk almost full".loc
        case .pipelineQueueFull:
            return "Still processing — wait".loc
        case .networkFailure:
            return "Network error".loc
        case .inputMonitoringDenied:
            return "Input Monitoring required".loc
        case .transcriptionFailed:
            return "Transcription failed".loc
        case .modelUnavailable:
            return "Model unavailable".loc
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
        case .microphoneNoInput: return "microphone_no_input"
        case .networkFailure: return "network_failure"
        case .invalidAPIKey: return "invalid_api_key"
        case .rateLimited: return "rate_limited"
        case .insufficientQuota: return "insufficient_quota"
        case .timeout: return "timeout"
        case .emptyTranscript: return "empty_transcript"
        case .transcriptionFailed: return "transcription_failed"
        case .modelUnavailable: return "model_unavailable"
        case .cleanupFailed: return "cleanup_failed"
        case .recordingTooShort: return "recording_too_short"
        case .recordingTooLong: return "recording_too_long"
        case .insufficientDiskSpace: return "insufficient_disk_space"
        case .pipelineQueueFull: return "pipeline_queue_full"
        case .inputMonitoringDenied: return "input_monitoring_denied"
        case .hotkeySetupFailed: return "hotkey_setup_failed"
        case .unknown: return "unknown"
        }
    }
}
