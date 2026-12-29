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

extension FixedLanguage {
    /// English name used inside model prompts.
    var promptName: String {
        switch self {
        case .english: return "English"
        case .german: return "German"
        case .french: return "French"
        case .spanish: return "Spanish"
        case .italian: return "Italian"
        case .portuguese: return "Portuguese"
        case .dutch: return "Dutch"
        case .polish: return "Polish"
        case .turkish: return "Turkish"
        case .japanese: return "Japanese"
        case .korean: return "Korean"
        case .chinese: return "Chinese"
        }
    }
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
    /// Core Audio device UID; empty uses the current macOS default input.
    var microphoneDeviceUID: String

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

    // Prompt-injection handling: whether spoken commands may be executed.
    var spokenInstructionMode: SpokenInstructionMode
    /// Phrase that marks the start of an instruction in `.triggerPhrase` mode.
    var instructionTriggerPhrase: String
    /// Discard post-processing output that no longer resembles what was said.
    var verbatimGuardEnabled: Bool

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
            microphoneDeviceUID: "",
            transcriptionModel: OpenAIModelCatalog.recommendedFileTranscriptionModel,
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
            spokenInstructionMode: .verbatim,
            instructionTriggerPhrase: SpokenInstructionParser.defaultTriggerPhrase,
            verbatimGuardEnabled: true,
            cleanupCustomInstructions: ""
        )
    }

    /// Language name handed to cleanup prompts.
    var languagePromptHint: String {
        switch languageMode {
        case .auto:
            return "the user's language"
        case .fixed:
            return fixedLanguage.promptName
        }
    }
}

