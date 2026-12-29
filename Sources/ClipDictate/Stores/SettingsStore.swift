import Foundation
import SwiftUI

final class SettingsStore: ObservableObject {
    private let defaults: UserDefaults
    @Published private(set) var settings: AppSettings

    private let apiKeyReferenceKey = "apiKeyReference"
    private let speechProviderIDKey = "speechProviderID"
    private let apiBaseURLKey = "apiBaseURL"
    private let pushToTalkShortcutKey = "pushToTalkShortcut"
    private let microphoneDeviceUIDKey = "microphoneDeviceUID"
    private let transcriptionModelKey = "transcriptionModel"
    private let cleanupEnabledKey = "cleanupEnabled"
    private let cleanupModelKey = "cleanupModel"
    private let languageModeKey = "languageMode"
    private let fixedLanguageKey = "fixedLanguage"
    private let clipboardAutoCopyKey = "clipboardAutoCopy"
    private let pasteReadyModeKey = "pasteReadyMode"
    private let autoModeKey = "autoMode"
    private let launchAtLoginKey = "launchAtLogin"
    private let playSoundsKey = "playSounds"
    private let showHUDKey = "showHUD"
    private let historyLengthKey = "historyLength"
    private let cleanupPresetKey = "cleanupPreset"
    private static let cleanupCustomInstructionsKey = "cleanupCustomInstructions"
    private static let correctionsEnabledKey = "correctionsEnabled"
    private static let correctionsKey = "corrections"
    private static let spokenInstructionModeKey = "spokenInstructionMode"
    private static let instructionTriggerPhraseKey = "instructionTriggerPhrase"
    private static let verbatimGuardEnabledKey = "verbatimGuardEnabled"
    /// One-shot remap of deprecated OpenAI transcription IDs (see `OpenAIModelCatalog`).
    private static let openaiTranscriptionMigrationV1Key = "openaiTranscriptionMigration_v1"

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        self.settings = Self.load(defaults: defaults)
        applyOpenAITranscriptionMigrationIfNeeded()
    }

    @MainActor
    func update(_ transform: (inout AppSettings) -> Void) {
        var updated = settings
        transform(&updated)
        settings = updated
        persist()
    }

    /// Migrates persisted OpenAI transcription models that OpenAI has scheduled for shutdown.
    /// Runs once per install so an intentional temporary stay on a still-listed legacy ID is possible.
    private func applyOpenAITranscriptionMigrationIfNeeded() {
        guard defaults.object(forKey: Self.openaiTranscriptionMigrationV1Key) == nil else { return }
        defaults.set(true, forKey: Self.openaiTranscriptionMigrationV1Key)

        guard settings.speechProviderID == .openai,
              let migrated = OpenAIModelCatalog.migratedTranscriptionModel(
                saved: settings.transcriptionModel,
                providerID: .openai
              ) else {
            return
        }

        AppLogger.info(
            "openai_model_migration from=\(settings.transcriptionModel) to=\(migrated)"
        )
        var updated = settings
        updated.transcriptionModel = migrated
        settings = updated
        persist()
    }

    private func persist() {
        defaults.set(settings.apiKeyReference, forKey: apiKeyReferenceKey)
        defaults.set(settings.speechProviderID.rawValue, forKey: speechProviderIDKey)
        defaults.set(settings.apiBaseURL, forKey: apiBaseURLKey)
        defaults.set(settings.pushToTalkShortcut, forKey: pushToTalkShortcutKey)
        defaults.set(settings.microphoneDeviceUID, forKey: microphoneDeviceUIDKey)
        defaults.set(settings.transcriptionModel, forKey: transcriptionModelKey)
        defaults.set(settings.cleanupEnabled, forKey: cleanupEnabledKey)
        defaults.set(settings.cleanupModel, forKey: cleanupModelKey)
        defaults.set(settings.languageMode.rawValue, forKey: languageModeKey)
        defaults.set(settings.fixedLanguage.rawValue, forKey: fixedLanguageKey)
        defaults.set(settings.clipboardAutoCopy, forKey: clipboardAutoCopyKey)
        defaults.set(settings.pasteReadyMode, forKey: pasteReadyModeKey)
        defaults.set(settings.autoMode, forKey: autoModeKey)
        defaults.set(settings.launchAtLogin, forKey: launchAtLoginKey)
        defaults.set(settings.playSounds, forKey: playSoundsKey)
        defaults.set(settings.showHUD, forKey: showHUDKey)
        defaults.set(settings.historyLength, forKey: historyLengthKey)
        defaults.set(settings.cleanupPreset.rawValue, forKey: cleanupPresetKey)
        defaults.set(settings.cleanupCustomInstructions, forKey: Self.cleanupCustomInstructionsKey)

        defaults.set(settings.spokenInstructionMode.rawValue, forKey: Self.spokenInstructionModeKey)
        defaults.set(settings.instructionTriggerPhrase, forKey: Self.instructionTriggerPhraseKey)
        defaults.set(settings.verbatimGuardEnabled, forKey: Self.verbatimGuardEnabledKey)

        defaults.set(settings.correctionsEnabled, forKey: Self.correctionsEnabledKey)
        if let encoded = try? JSONEncoder().encode(settings.corrections) {
            defaults.set(encoded, forKey: Self.correctionsKey)
        } else {
            defaults.removeObject(forKey: Self.correctionsKey)
        }
    }

    private static func load(defaults: UserDefaults) -> AppSettings {
        let d = AppSettings.default

        let apiKeyReference = defaults.string(forKey: "apiKeyReference") ?? d.apiKeyReference
        let speechProviderRaw = defaults.string(forKey: "speechProviderID") ?? d.speechProviderID.rawValue
        let speechProviderID = SpeechProviderID(rawValue: speechProviderRaw) ?? d.speechProviderID
        let apiBaseURL = defaults.string(forKey: "apiBaseURL") ?? d.apiBaseURL
        let pushToTalkShortcut = defaults.string(forKey: "pushToTalkShortcut") ?? d.pushToTalkShortcut
        let microphoneDeviceUID = defaults.string(forKey: "microphoneDeviceUID") ?? d.microphoneDeviceUID
        let transcriptionModel = defaults.string(forKey: "transcriptionModel") ?? d.transcriptionModel
        let cleanupEnabled = defaults.object(forKey: "cleanupEnabled") as? Bool ?? d.cleanupEnabled
        let cleanupModel = defaults.string(forKey: "cleanupModel") ?? d.cleanupModel

        let languageModeRaw = defaults.string(forKey: "languageMode") ?? d.languageMode.rawValue
        let languageMode = LanguageMode(rawValue: languageModeRaw) ?? d.languageMode

        let fixedLangRaw = defaults.string(forKey: "fixedLanguage") ?? d.fixedLanguage.rawValue
        let fixedLanguage = FixedLanguage(rawValue: fixedLangRaw) ?? d.fixedLanguage

        let clipboardAutoCopy = defaults.object(forKey: "clipboardAutoCopy") as? Bool ?? d.clipboardAutoCopy
        let pasteReadyMode = defaults.object(forKey: "pasteReadyMode") as? Bool ?? d.pasteReadyMode
        let autoMode = defaults.object(forKey: "autoMode") as? Bool ?? d.autoMode
        let launchAtLogin = defaults.object(forKey: "launchAtLogin") as? Bool ?? d.launchAtLogin
        let playSounds = defaults.object(forKey: "playSounds") as? Bool ?? d.playSounds
        let showHUD = defaults.object(forKey: "showHUD") as? Bool ?? d.showHUD

        let historyLength = defaults.object(forKey: "historyLength") as? Int ?? d.historyLength

        let cleanupPresetRaw = defaults.string(forKey: "cleanupPreset") ?? d.cleanupPreset.rawValue
        let cleanupPreset = AppSettings.CleanupPreset(rawValue: cleanupPresetRaw) ?? d.cleanupPreset
        let cleanupCustomInstructions = defaults.string(forKey: Self.cleanupCustomInstructionsKey) ?? d.cleanupCustomInstructions

        // Unknown / missing mode falls back to `.verbatim`: never execute speech by accident.
        let spokenInstructionModeRaw = defaults.string(forKey: Self.spokenInstructionModeKey) ?? d.spokenInstructionMode.rawValue
        let spokenInstructionMode = SpokenInstructionMode(rawValue: spokenInstructionModeRaw) ?? d.spokenInstructionMode
        let storedTriggerPhrase = defaults.string(forKey: Self.instructionTriggerPhraseKey) ?? d.instructionTriggerPhrase
        let instructionTriggerPhrase = storedTriggerPhrase.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? d.instructionTriggerPhrase
            : storedTriggerPhrase
        let verbatimGuardEnabled = defaults.object(forKey: Self.verbatimGuardEnabledKey) as? Bool ?? d.verbatimGuardEnabled

        let correctionsEnabled = defaults.object(forKey: Self.correctionsEnabledKey) as? Bool ?? d.correctionsEnabled
        var corrections = d.corrections
        if let data = defaults.data(forKey: Self.correctionsKey),
           let decoded = try? JSONDecoder().decode([TranscriptCorrection].self, from: data) {
            corrections = decoded
        }

        return .init(
            apiKeyReference: apiKeyReference,
            speechProviderID: speechProviderID,
            apiBaseURL: apiBaseURL,
            pushToTalkShortcut: pushToTalkShortcut,
            microphoneDeviceUID: microphoneDeviceUID,
            transcriptionModel: transcriptionModel,
            cleanupEnabled: cleanupEnabled,
            cleanupModel: cleanupModel,
            languageMode: languageMode,
            fixedLanguage: fixedLanguage,
            clipboardAutoCopy: clipboardAutoCopy,
            pasteReadyMode: pasteReadyMode,
            autoMode: autoMode,
            launchAtLogin: launchAtLogin,
            playSounds: playSounds,
            showHUD: showHUD,
            historyLength: historyLength,
            cleanupPreset: cleanupPreset,
            correctionsEnabled: correctionsEnabled,
            corrections: corrections,
            spokenInstructionMode: spokenInstructionMode,
            instructionTriggerPhrase: instructionTriggerPhrase,
            verbatimGuardEnabled: verbatimGuardEnabled,
            cleanupCustomInstructions: cleanupCustomInstructions
        )
    }
}

