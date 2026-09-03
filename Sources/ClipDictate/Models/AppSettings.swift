import Foundation

enum LanguageMode: String, Codable, CaseIterable {
    case auto
    case fixed
}

enum FixedLanguage: String, Codable, CaseIterable {
    case english = "en"
    case german = "de"
    case french = "fr"
    case spanish = "es"
    case italian = "it"
    case portuguese = "pt"
    case dutch = "nl"
    case polish = "pl"
    case turkish = "tr"
    case japanese = "ja"
    case korean = "ko"
    case chinese = "zh"
}

struct AppSettings: Codable, Equatable {
    // Secret indirection (actual API key lives in SecureSecretStore / Application Support).
    var apiKeyReference: String

    /// OpenAI (default), Groq, Cloudflare Worker, or a custom server URL.
    var speechProviderID: SpeechProviderID
    /// Used when the provider has a configurable base URL (Custom / Cloudflare).
    /// Custom: empty → `http://127.0.0.1:8000/v1`. Cloudflare: empty is an error until set.
    var apiBaseURL: String

    // Shortcut is stored as a human-readable string.
    // Example: "globe+fn (hold)"
    var pushToTalkShortcut: String

    // OpenAI transcription model selection.
    var transcriptionModel: String

    // Optional cleanup pass.
    var cleanupEnabled: Bool
    var cleanupModel: String

    // Language hinting.
    var languageMode: LanguageMode
    var fixedLanguage: FixedLanguage

    // Clipboard behavior.
    var clipboardAutoCopy: Bool
    /// Trim + light punctuation normalization before clipboard write.
    var pasteReadyMode: Bool

    // App UX.
    var autoMode: Bool
    var launchAtLogin: Bool
    var playSounds: Bool
    var showHUD: Bool

    // History.
    var historyLength: Int

    // Cleanup preset.
    var cleanupPreset: CleanupPreset

    // Local "memory" corrections (deterministic replacements).
    var correctionsEnabled: Bool
    var corrections: [TranscriptCorrection]

    enum CleanupPreset: String, Codable, Equatable, CaseIterable {
        case minimal
        case emailMessage
        case custom
    }

    // When `cleanupPreset == .custom`, this text is appended to the cleanup prompt.
    var cleanupCustomInstructions: String
}

extension AppSettings {
    static var `default`: AppSettings {
        .init(
            apiKeyReference: "openai_api_key",
            speechProviderID: .openai,
            apiBaseURL: "",
            pushToTalkShortcut: HotkeyShortcut.Preset.globeFnHold.rawValue,
            transcriptionModel: "gpt-4o-mini-transcribe",
            cleanupEnabled: false,
            cleanupModel: "gpt-4o-mini",
            languageMode: .auto,
            fixedLanguage: .english,
            clipboardAutoCopy: true,
            pasteReadyMode: false,
            autoMode: true,
            launchAtLogin: false,
            playSounds: false,
            showHUD: true,
            historyLength: 20,
            cleanupPreset: .minimal,
            correctionsEnabled: false,
            corrections: [],
            cleanupCustomInstructions: ""
        )
    }
}

