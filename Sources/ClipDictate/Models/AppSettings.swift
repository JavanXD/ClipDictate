import Foundation

enum LanguageMode: String, Codable, CaseIterable {
    case auto
    case fixed
}

enum FixedLanguage: String, Codable, CaseIterable {
    case english = "en"
    case german = "de"
}

struct AppSettings: Codable, Equatable {
    // Keychain indirection (the actual secret is stored in Keychain).
    var apiKeyReference: String

    // Shortcut is stored as a human-readable string for V1 simplicity.
    // Example: "control+space (hold)"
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

    // App UX.
    var launchAtLogin: Bool
    var playSounds: Bool
    var showHUD: Bool

    // History.
    var historyLength: Int

    // Cleanup preset.
    var cleanupPreset: CleanupPreset

    enum CleanupPreset: String, Codable, Equatable, CaseIterable {
        case minimal
        case emailMessage
    }
}

extension AppSettings {
    static var `default`: AppSettings {
        .init(
            apiKeyReference: "openai_api_key",
            pushToTalkShortcut: "control+space (hold)",
            transcriptionModel: "gpt-4o-mini-transcribe",
            cleanupEnabled: false,
            cleanupModel: "gpt-4o-mini",
            languageMode: .auto,
            fixedLanguage: .english,
            clipboardAutoCopy: true,
            launchAtLogin: false,
            playSounds: false,
            showHUD: true,
            historyLength: 20,
            cleanupPreset: .minimal
        )
    }
}

