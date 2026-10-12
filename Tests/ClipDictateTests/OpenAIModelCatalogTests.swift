import XCTest
@testable import ClipDictate

final class OpenAIModelCatalogTests: XCTestCase {
    func testRecommendedDefaultIsFileTranscriptionModel() {
        XCTAssertEqual(
            OpenAIModelCatalog.recommendedFileTranscriptionModel,
            "gpt-transcribe"
        )
        XCTAssertEqual(
            AppSettings.default.transcriptionModel,
            "gpt-transcribe"
        )
        XCTAssertEqual(
            SpeechProvider.openai.defaultTranscriptionModel,
            "gpt-transcribe"
        )
    }

    func testMigratesDeprecatedOpenAIAliases() {
        XCTAssertEqual(
            OpenAIModelCatalog.migratedTranscriptionModel(
                saved: "gpt-4o-mini-transcribe",
                providerID: .openai
            ),
            "gpt-transcribe"
        )
        XCTAssertEqual(
            OpenAIModelCatalog.migratedTranscriptionModel(
                saved: "gpt-4o-transcribe",
                providerID: .openai
            ),
            "gpt-transcribe"
        )
        XCTAssertEqual(
            OpenAIModelCatalog.migratedTranscriptionModel(
                saved: "gpt-4o-mini-transcribe-2025-03-20",
                providerID: .openai
            ),
            "gpt-transcribe"
        )
    }

    func testDoesNotMigrateNonOpenAIProviders() {
        XCTAssertNil(
            OpenAIModelCatalog.migratedTranscriptionModel(
                saved: "gpt-4o-mini-transcribe",
                providerID: .groq
            )
        )
        XCTAssertNil(
            OpenAIModelCatalog.migratedTranscriptionModel(
                saved: "whisper-1",
                providerID: .cloudflare
            )
        )
    }

    func testDoesNotAutoMigrateOpenAIWhisper() {
        // whisper-1 remains selectable until OpenAI removes it from /models;
        // health-check resolution then falls through to gpt-transcribe.
        XCTAssertNil(
            OpenAIModelCatalog.migratedTranscriptionModel(
                saved: "whisper-1",
                providerID: .openai
            )
        )
    }

    func testResolveKeepsSavedWhenListed() {
        let resolved = OpenAIModelCatalog.resolveTranscriptionModel(
            saved: "gpt-4o-mini-transcribe",
            available: ["gpt-transcribe", "gpt-4o-mini-transcribe", "whisper-1"],
            providerID: .openai
        )
        XCTAssertEqual(resolved, "gpt-4o-mini-transcribe")
    }

    func testResolveUsesSuccessorWhenSavedMissing() {
        let resolved = OpenAIModelCatalog.resolveTranscriptionModel(
            saved: "gpt-4o-mini-transcribe",
            available: ["gpt-transcribe", "whisper-1"],
            providerID: .openai
        )
        XCTAssertEqual(resolved, "gpt-transcribe")
    }

    func testResolveFallsBackToPreferredWhenNoSuccessorListed() {
        let resolved = OpenAIModelCatalog.resolveTranscriptionModel(
            saved: "legacy-custom-id",
            available: ["whisper-1", "gpt-transcribe"],
            providerID: .openai
        )
        XCTAssertEqual(resolved, "gpt-transcribe")
    }

    func testLanguageFieldsUseLanguagesArrayForGPTTranscribe() {
        let fields = OpenAIModelCatalog.languageFormFields(
            model: "gpt-transcribe",
            languageMode: .fixed,
            fixedLanguage: .german
        )
        XCTAssertEqual(fields.count, 1)
        XCTAssertEqual(fields.first?.0, "languages")
        XCTAssertEqual(fields.first?.1, "de")
    }

    func testLanguageFieldsUseSingularLanguageForLegacyModels() {
        let fields = OpenAIModelCatalog.languageFormFields(
            model: "gpt-4o-mini-transcribe",
            languageMode: .fixed,
            fixedLanguage: .english
        )
        XCTAssertEqual(fields.count, 1)
        XCTAssertEqual(fields.first?.0, "language")
        XCTAssertEqual(fields.first?.1, "en")
    }

    func testAutoLanguageSendsNoFields() {
        let fields = OpenAIModelCatalog.languageFormFields(
            model: "gpt-transcribe",
            languageMode: .auto,
            fixedLanguage: .english
        )
        XCTAssertTrue(fields.isEmpty)
    }

    func testSettingsStoreMigratesDeprecatedOpenAIModelOnce() {
        let suite = "ClipDictate.OpenAIModelCatalogTests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer {
            defaults.removePersistentDomain(forName: suite)
        }

        defaults.set(SpeechProviderID.openai.rawValue, forKey: "speechProviderID")
        defaults.set("gpt-4o-mini-transcribe", forKey: "transcriptionModel")

        let store = SettingsStore(defaults: defaults)
        XCTAssertEqual(store.settings.transcriptionModel, "gpt-transcribe")
        XCTAssertEqual(defaults.string(forKey: "transcriptionModel"), "gpt-transcribe")
        XCTAssertTrue(defaults.bool(forKey: "openaiTranscriptionMigration_v1"))

        // Second launch must not remigrate an intentional legacy pick after the one-shot.
        defaults.set("gpt-4o-mini-transcribe", forKey: "transcriptionModel")
        let store2 = SettingsStore(defaults: defaults)
        XCTAssertEqual(store2.settings.transcriptionModel, "gpt-4o-mini-transcribe")
    }
}
