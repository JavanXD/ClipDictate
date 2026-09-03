import XCTest
@testable import ClipDictate

final class SpeechProviderTests: XCTestCase {
    func testDefaultSettingsStayOnOpenAI() {
        let settings = AppSettings.default
        XCTAssertEqual(settings.speechProviderID, .openai)
        XCTAssertEqual(settings.apiKeyReference, SpeechProvider.openai.apiKeyReference)
        XCTAssertEqual(settings.resolvedAPIBaseURL, SpeechProvider.openai.defaultBaseURL)
        XCTAssertTrue(settings.usesOpenAIUsageEstimates)
    }

    func testGroqUsesSeparateKeySlotAndBaseURL() {
        var settings = AppSettings.default
        settings.speechProviderID = .groq
        settings.apiKeyReference = SpeechProvider.groq.apiKeyReference
        XCTAssertEqual(settings.resolvedAPIBaseURL.absoluteString, "https://api.groq.com/openai/v1")
        XCTAssertNotEqual(settings.apiKeyReference, SpeechProvider.openai.apiKeyReference)
        XCTAssertFalse(settings.usesOpenAIUsageEstimates)
    }

    func testCloudflareUsesSeparateKeySlotAndRequiresWorkerURL() {
        var settings = AppSettings.default
        settings.speechProviderID = .cloudflare
        settings.apiKeyReference = SpeechProvider.cloudflare.apiKeyReference
        settings.apiBaseURL = ""
        XCTAssertTrue(SpeechProvider.cloudflare.usesConfigurableBaseURL)
        XCTAssertNotEqual(settings.apiKeyReference, SpeechProvider.openai.apiKeyReference)
        XCTAssertFalse(settings.usesOpenAIUsageEstimates)
        XCTAssertFalse(settings.customEndpointEvaluation.isUsable)
        XCTAssertNotNil(settings.customEndpointEvaluation.errorMessage)

        settings.apiBaseURL = "https://clipdictate-speech.example.workers.dev"
        XCTAssertTrue(settings.customEndpointEvaluation.isUsable)
        XCTAssertEqual(
            settings.customEndpointEvaluation.url?.absoluteString,
            "https://clipdictate-speech.example.workers.dev/v1"
        )
        XCTAssertEqual(SpeechProvider.cloudflare.defaultTranscriptionModel, "whisper-1")
        XCTAssertEqual(
            SpeechProvider.cloudflare.defaultCleanupModel,
            "@cf/zai-org/glm-4.7-flash"
        )
        XCTAssertThrowsError(
            try OpenAICompatibleEndpoint.requireBaseURL(providerID: .cloudflare, customURL: "")
        )
    }

    func testCustomNormalizesHostToV1() {
        XCTAssertEqual(
            OpenAICompatibleEndpoint.normalize("127.0.0.1:8080")?.absoluteString,
            "http://127.0.0.1:8080/v1"
        )
        XCTAssertEqual(
            OpenAICompatibleEndpoint.normalize("http://127.0.0.1:8000/v1/")?.absoluteString,
            "http://127.0.0.1:8000/v1"
        )
        XCTAssertEqual(
            OpenAICompatibleEndpoint.resolveBaseURL(providerID: .custom, customURL: "").absoluteString,
            SpeechProvider.custom.defaultBaseURL.absoluteString
        )
    }

    func testCustomRejectsNonHTTPSchemes() {
        let file = OpenAICompatibleEndpoint.evaluate(providerID: .custom, customURL: "file:///tmp/secret")
        XCTAssertFalse(file.isUsable)
        XCTAssertNil(file.url)
        XCTAssertNotNil(file.errorMessage)

        let js = OpenAICompatibleEndpoint.evaluate(providerID: .custom, customURL: "javascript:alert(1)")
        XCTAssertFalse(js.isUsable)
        XCTAssertNil(js.url)

        let data = OpenAICompatibleEndpoint.evaluate(providerID: .custom, customURL: "data:text/plain,hi")
        XCTAssertFalse(data.isUsable)

        XCTAssertEqual(
            OpenAICompatibleEndpoint.resolveBaseURL(providerID: .custom, customURL: "file:///tmp").absoluteString,
            SpeechProvider.custom.defaultBaseURL.absoluteString
        )

        XCTAssertThrowsError(
            try OpenAICompatibleEndpoint.requireBaseURL(providerID: .custom, customURL: "file:///tmp")
        )
    }

    func testCustomWarnsOnPublicHTTPButAllowsHTTPS() {
        let publicHTTP = OpenAICompatibleEndpoint.evaluate(
            providerID: .custom,
            customURL: "http://example.com"
        )
        XCTAssertTrue(publicHTTP.isUsable)
        XCTAssertEqual(publicHTTP.url?.absoluteString, "http://example.com/v1")
        XCTAssertNotNil(publicHTTP.warningMessage)

        let lan = OpenAICompatibleEndpoint.evaluate(
            providerID: .custom,
            customURL: "http://192.168.1.20:8080"
        )
        XCTAssertTrue(lan.isUsable)
        XCTAssertNil(lan.warningMessage)

        let https = OpenAICompatibleEndpoint.evaluate(
            providerID: .custom,
            customURL: "https://speech.example.com"
        )
        XCTAssertTrue(https.isUsable)
        XCTAssertNil(https.warningMessage)
        XCTAssertEqual(https.url?.absoluteString, "https://speech.example.com/v1")
    }

    func testCustomStripsURLCredentialsAndWarns() {
        let evaluation = OpenAICompatibleEndpoint.evaluate(
            providerID: .custom,
            customURL: "http://user:secret@127.0.0.1:8000"
        )
        XCTAssertTrue(evaluation.isUsable)
        XCTAssertEqual(evaluation.url?.absoluteString, "http://127.0.0.1:8000/v1")
        XCTAssertNil(evaluation.url?.user)
        XCTAssertNil(evaluation.url?.password)
        XCTAssertNotNil(evaluation.warningMessage)
        XCTAssertFalse((evaluation.url?.absoluteString ?? "").contains("secret"))
    }

    func testGroqIgnoresCustomURLField() {
        XCTAssertEqual(
            OpenAICompatibleEndpoint.resolveBaseURL(
                providerID: .groq,
                customURL: "https://clipdictate-speech.example.workers.dev"
            ),
            SpeechProvider.groq.defaultBaseURL
        )
    }

    func testOpenAIIgnoresCustomURLField() {
        XCTAssertEqual(
            OpenAICompatibleEndpoint.resolveBaseURL(
                providerID: .openai,
                customURL: "http://127.0.0.1:9/v1"
            ),
            SpeechProvider.openai.defaultBaseURL
        )
        XCTAssertEqual(
            OpenAICompatibleEndpoint.evaluate(
                providerID: .openai,
                customURL: "file:///tmp"
            ).url,
            SpeechProvider.openai.defaultBaseURL
        )
    }

    func testCustomDefaultsAreUsableWithoutTypingLocalModel() {
        XCTAssertEqual(SpeechProvider.custom.transcriptionModels, ["whisper-1"])
        XCTAssertTrue(SpeechProvider.custom.cleanupModels.isEmpty)
        XCTAssertEqual(SpeechProvider.custom.defaultTranscriptionModel, "whisper-1")
        XCTAssertEqual(SpeechProvider.custom.defaultCleanupModel, "")
    }

    func testMatchModelsPrefersCatalogHits() {
        let listed = ["whisper-large-v3-turbo", "llama-3.1-8b-instant", "other"]
        XCTAssertEqual(
            OpenAIModelsClient.matchModels(
                listed: listed,
                preferred: SpeechProvider.groq.transcriptionModels,
                keywords: ["whisper"]
            ),
            ["whisper-large-v3-turbo"]
        )
    }

    func testMatchModelsFallsBackToCatalogWhenListIsUnrelated() {
        XCTAssertEqual(
            OpenAIModelsClient.matchModels(
                listed: ["totally-unknown"],
                preferred: SpeechProvider.openai.transcriptionModels,
                keywords: ["whisper", "transcribe"]
            ),
            SpeechProvider.openai.transcriptionModels
        )
    }

    func testMatchModelsEmptyPreferredDoesNotInventLocalModel() {
        XCTAssertEqual(
            OpenAIModelsClient.matchModels(
                listed: ["totally-unknown"],
                preferred: [],
                keywords: ["gpt", "llama"],
                fallbackToPreferred: false
            ),
            []
        )
    }

    func testResolveCleanupModelsUsesFallbackWhenCustomHasNoModelsRoute() {
        let models = OpenAIModelsClient.resolveCleanupModels(
            listed: [],
            provider: .custom,
            modelsListingSucceeded: false
        )
        XCTAssertEqual(models, [SpeechProvider.customFallbackCleanupModel])
    }

    func testResolveCleanupModelsFindsChatModelsFromCustomListing() {
        let listed = ["whisper-1", "llama-3.1-8b-instant", "embeddings-only"]
        let models = OpenAIModelsClient.resolveCleanupModels(
            listed: listed,
            provider: .custom,
            modelsListingSucceeded: true
        )
        XCTAssertEqual(models, ["llama-3.1-8b-instant"])
    }

    func testResolveCleanupModelsEmptyWhenCustomListsNoChatModels() {
        let models = OpenAIModelsClient.resolveCleanupModels(
            listed: ["whisper-1", "whisper-large-v3"],
            provider: .custom,
            modelsListingSucceeded: true
        )
        XCTAssertTrue(models.isEmpty)
    }

    func testResolveCleanupModelsGroqUsesCatalogFallback() {
        let models = OpenAIModelsClient.resolveCleanupModels(
            listed: ["totally-unknown"],
            provider: .groq,
            modelsListingSucceeded: true
        )
        XCTAssertEqual(models, SpeechProvider.groq.cleanupModels)
    }

    func testCustomReadyDetailMentionsChatCompletionsWhenNoCleanupModels() {
        let health = APIKeyHealth(
            kind: .ready(
                .init(
                    keySuffix: "",
                    transcriptionModels: ["whisper-1"],
                    cleanupModels: []
                )
            )
        )
        let detail = health.detail(for: .custom)
        XCTAssertTrue(detail.localizedCaseInsensitiveContains("chat/completions"))
    }

    @MainActor
    func testSettingsStoreRoundTripsProvider() {
        let suite = "clipdictate.tests.speech-provider.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defaults.removePersistentDomain(forName: suite)
        let store = SettingsStore(defaults: defaults)
        store.update {
            $0.speechProviderID = .custom
            $0.apiBaseURL = "http://127.0.0.1:9000/v1"
            $0.apiKeyReference = SpeechProvider.custom.apiKeyReference
        }
        let reloaded = SettingsStore(defaults: defaults)
        XCTAssertEqual(reloaded.settings.speechProviderID, .custom)
        XCTAssertEqual(reloaded.settings.apiBaseURL, "http://127.0.0.1:9000/v1")
        XCTAssertEqual(reloaded.settings.apiKeyReference, "custom_api_key")
        defaults.removePersistentDomain(forName: suite)
    }
}
