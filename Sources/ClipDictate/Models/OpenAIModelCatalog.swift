import Foundation

/// Curated OpenAI transcription defaults, successors, and request-shape helpers.
///
/// ClipDictate is file STT (record → upload → `/audio/transcriptions`), not TTS and not
/// Realtime live transcription. Keep this catalog updated when OpenAI announces
/// deprecations: https://developers.openai.com/api/docs/deprecations
///
/// Recommended file model: `gpt-transcribe`
/// (see https://developers.openai.com/api/docs/guides/speech-to-text).
enum OpenAIModelCatalog {
    /// Preferred default for new installs and for migrating deprecated OpenAI IDs.
    static let recommendedFileTranscriptionModel = "gpt-transcribe"

    /// Built-in OpenAI picker order. Live `/v1/models` still wins when listed.
    static let preferredTranscriptionModels: [String] = [
        "gpt-transcribe",
        "gpt-4o-mini-transcribe",
        "gpt-4o-transcribe",
        "whisper-1"
    ]

    /// Safe OpenAI-only remaps for persisted UserDefaults model IDs.
    ///
    /// Keys are deprecated / legacy IDs; values are successors for the same file-STT workflow.
    /// Do not use for Groq / Cloudflare / Custom — those keep their own catalogs.
    private static let transcriptionSuccessors: [String: String] = [
        // Shutting down 2026-02-26 → gpt-transcribe (file) or gpt-live-transcribe (realtime).
        "gpt-4o-mini-transcribe": recommendedFileTranscriptionModel,
        "gpt-4o-transcribe": recommendedFileTranscriptionModel,
        "gpt-4o-transcribe-diarize": recommendedFileTranscriptionModel,
        // Dated snapshots (Jan 20, 2027 family) → file default.
        "gpt-4o-mini-transcribe-2025-03-20": recommendedFileTranscriptionModel,
        "gpt-4o-mini-transcribe-2025-12-15": recommendedFileTranscriptionModel
    ]

    /// Applies a known OpenAI transcription successor when the saved ID is deprecated.
    /// Returns `nil` when no remap applies (including non-OpenAI providers).
    static func migratedTranscriptionModel(
        saved: String,
        providerID: SpeechProviderID
    ) -> String? {
        guard providerID == .openai else { return nil }
        let key = saved.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard let successor = transcriptionSuccessors[key], successor != saved else { return nil }
        return successor
    }

    /// Picks a usable model: keep saved if listed; else successor if listed; else first available / preferred.
    static func resolveTranscriptionModel(
        saved: String,
        available: [String],
        providerID: SpeechProviderID
    ) -> String {
        let trimmed = saved.trimmingCharacters(in: .whitespacesAndNewlines)
        if available.isEmpty {
            return migratedTranscriptionModel(saved: trimmed, providerID: providerID)
                ?? trimmed
        }

        let availableSet = Set(available)
        if availableSet.contains(trimmed) {
            return trimmed
        }

        if let successor = migratedTranscriptionModel(saved: trimmed, providerID: providerID),
           availableSet.contains(successor) {
            return successor
        }

        // Prefer curated order among what the account actually lists.
        for preferred in preferredTranscriptionModels where availableSet.contains(preferred) {
            return preferred
        }

        return available[0]
    }

    /// `gpt-transcribe` (and live family) use `languages` instead of singular `language`.
    static func usesLanguagesArray(model: String) -> Bool {
        let name = model.lowercased()
        return name == "gpt-transcribe"
            || name.hasPrefix("gpt-transcribe-")
            || name == "gpt-live-transcribe"
            || name.hasPrefix("gpt-live-transcribe-")
    }

    /// Multipart language hint fields for `/audio/transcriptions`.
    static func languageFormFields(
        model: String,
        languageMode: LanguageMode,
        fixedLanguage: FixedLanguage
    ) -> [(String, String)] {
        guard languageMode == .fixed else { return [] }
        let code = fixedLanguage.rawValue
        if usesLanguagesArray(model: model) {
            return [("languages", code)]
        }
        return [("language", code)]
    }
}
