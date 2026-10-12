import Foundation

/// Lists available models for the currently configured API and checks billing health.
final class OpenAIModelsClient {
    private let session: URLSession

    init(session: URLSession? = nil) {
        if let session {
            self.session = session
        } else {
            let config = URLSessionConfiguration.default
            config.timeoutIntervalForRequest = 20
            config.timeoutIntervalForResource = 30
            self.session = URLSession(configuration: config)
        }
    }

    func listModels(settings: AppSettings) async throws -> [String] {
        let endpoint = OpenAICompatibleEndpoint.url(base: try settings.requireAPIBaseURL(), "models")
        var request = URLRequest(url: endpoint)
        request.httpMethod = "GET"
        try OpenAICompatibleAuth.apply(to: &request, settings: settings)

        let (data, response): (Data, URLResponse)
        do {
            (data, response) = try await session.data(for: request)
        } catch {
            if (error as? URLError)?.code == .timedOut {
                throw AppError.timeout
            }
            throw AppError.networkFailure(underlying: error)
        }

        guard let http = response as? HTTPURLResponse else {
            throw AppError.transcriptionFailed(message: "Invalid server response")
        }

        switch http.statusCode {
        case 200...299:
            break
        default:
            throw OpenAIAPIError.mapToAppError(
                statusCode: http.statusCode,
                data: data,
                response: http,
                fallback: .transcriptionFailed(message: "Model listing failed (HTTP \(http.statusCode))")
            )
        }

        struct Response: Decodable {
            struct Model: Decodable {
                let id: String
            }
            let data: [Model]
        }

        let decoded: Response
        do {
            decoded = try JSONDecoder().decode(Response.self, from: data)
        } catch {
            throw AppError.transcriptionFailed(message: "Could not parse model list")
        }

        return decoded.data.map { $0.id }
    }

    /// Auth + (optional) billing-aware health check for Settings.
    ///
    /// `/v1/models` alone can succeed with $0 credit on OpenAI; a tiny chat completion
    /// surfaces `credit_balance_exhausted` / `insufficient_quota`. Local servers skip that probe.
    func checkAccountHealth(settings: AppSettings) async -> APIKeyHealth {
        let provider = settings.speechProvider
        let evaluation = settings.customEndpointEvaluation
        if let errorMessage = evaluation.errorMessage {
            return APIKeyHealth(kind: .error(detail: errorMessage))
        }

        let apiKey = try? APIKeyResolver.resolve(reference: settings.apiKeyReference)
        let suffix = apiKey.map { Self.keySuffix($0) } ?? ""

        let modelIDs: [String]
        let modelsListingSucceeded: Bool
        do {
            modelIDs = try await listModels(settings: settings)
            modelsListingSucceeded = true
        } catch let appError as AppError {
            if provider.allowsMissingAPIKey, case .networkFailure = appError {
                return APIKeyHealth(kind: .error(detail: appError.userFacingMessage))
            }
            // Many local servers have no `/models` route. Keep dictation + optional cleanup defaults.
            if provider.allowsMissingAPIKey {
                return APIKeyHealth(
                    kind: .ready(
                        .init(
                            keySuffix: suffix,
                            transcriptionModels: provider.transcriptionModels,
                            cleanupModels: Self.fallbackCleanupModels(for: provider)
                        )
                    )
                )
            }
            return mapHealth(from: appError, preferInvalidKey: true)
        } catch {
            return APIKeyHealth(kind: .error(detail: "Could not reach the API to list models."))
        }

        let preferredTranscription = provider.id == .openai
            ? OpenAIModelCatalog.preferredTranscriptionModels
            : provider.transcriptionModels
        let transcription = Self.matchModels(
            listed: modelIDs,
            preferred: preferredTranscription,
            keywords: ["transcribe", "whisper"]
        )
        let cleanup = Self.resolveCleanupModels(
            listed: modelIDs,
            provider: provider,
            modelsListingSucceeded: modelsListingSucceeded
        )

        if provider.supportsBillingProbe {
            do {
                try await probePaidUsage(
                    settings: settings,
                    preferredModel: cleanup.first ?? provider.defaultCleanupModel
                )
            } catch let appError as AppError {
                return mapHealth(from: appError, preferInvalidKey: false, keySuffix: suffix.isEmpty ? nil : suffix)
            } catch {
                return APIKeyHealth(kind: .error(detail: "API usage probe failed."))
            }
        }

        return APIKeyHealth(
            kind: .ready(
                .init(
                    keySuffix: suffix,
                    transcriptionModels: transcription,
                    cleanupModels: cleanup
                )
            )
        )
    }

    private func probePaidUsage(settings: AppSettings, preferredModel: String) async throws {
        let endpoint = OpenAICompatibleEndpoint.url(base: try settings.requireAPIBaseURL(), "chat", "completions")
        var request = URLRequest(url: endpoint)
        request.httpMethod = "POST"
        try OpenAICompatibleAuth.apply(to: &request, settings: settings)
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")

        struct Message: Encodable {
            let role: String
            let content: String
        }
        struct Body: Encodable {
            let model: String
            let max_tokens: Int
            let messages: [Message]
        }

        request.httpBody = try JSONEncoder().encode(
            Body(
                model: preferredModel,
                max_tokens: 1,
                messages: [.init(role: "user", content: "ok")]
            )
        )

        let (data, response): (Data, URLResponse)
        do {
            (data, response) = try await session.data(for: request)
        } catch {
            if (error as? URLError)?.code == .timedOut {
                throw AppError.timeout
            }
            throw AppError.networkFailure(underlying: error)
        }

        guard let http = response as? HTTPURLResponse else {
            throw AppError.transcriptionFailed(message: "Invalid server response")
        }

        guard (200...299).contains(http.statusCode) else {
            throw OpenAIAPIError.mapToAppError(
                statusCode: http.statusCode,
                data: data,
                response: http,
                fallback: .transcriptionFailed(message: "Usage probe failed (HTTP \(http.statusCode))")
            )
        }
    }

    static let cleanupModelKeywords = ["gpt", "llama", "qwen", "mistral", "gemma", "claude", "deepseek", "glm"]

    /// Prefer catalog IDs that the server actually lists; otherwise keyword matches; otherwise catalog defaults.
    static func matchModels(
        listed: [String],
        preferred: [String],
        keywords: [String],
        fallbackToPreferred: Bool = true
    ) -> [String] {
        let listedSet = Set(listed)
        let known = preferred.filter { listedSet.contains($0) }
        if !known.isEmpty { return known }

        let guessed = listed.filter { id in
            let lower = id.lowercased()
            return keywords.contains { lower.contains($0) }
        }
        if !guessed.isEmpty {
            return Array(guessed.prefix(12))
        }
        return fallbackToPreferred ? preferred : []
    }

    /// Resolves chat models for cleanup. Custom servers use `/models` when available; otherwise a single fallback id.
    static func resolveCleanupModels(
        listed modelIDs: [String],
        provider: SpeechProvider,
        modelsListingSucceeded: Bool
    ) -> [String] {
        if provider.id == .custom {
            if !modelsListingSucceeded {
                return fallbackCleanupModels(for: provider)
            }
            return matchModels(
                listed: modelIDs,
                preferred: SpeechProvider.knownChatModelCatalog,
                keywords: cleanupModelKeywords,
                fallbackToPreferred: false
            )
        }
        return matchModels(
            listed: modelIDs,
            preferred: provider.cleanupModels,
            keywords: cleanupModelKeywords
        )
    }

    static func fallbackCleanupModels(for provider: SpeechProvider) -> [String] {
        guard provider.id == .custom else { return provider.cleanupModels }
        return [SpeechProvider.customFallbackCleanupModel]
    }

    private func mapHealth(
        from error: AppError,
        preferInvalidKey: Bool,
        keySuffix: String? = nil
    ) -> APIKeyHealth {
        switch error {
        case .invalidAPIKey:
            return APIKeyHealth(kind: .invalidKey(detail: error.userFacingMessage))
        case .insufficientQuota(let detail):
            var text = detail ?? error.userFacingMessage
            if let keySuffix {
                text += " (key …\(keySuffix))"
            }
            return APIKeyHealth(kind: .noCredits(detail: text))
        case .rateLimited(let detail):
            return APIKeyHealth(kind: .error(detail: detail ?? error.userFacingMessage))
        default:
            if preferInvalidKey {
                return APIKeyHealth(kind: .invalidKey(detail: error.userFacingMessage))
            }
            return APIKeyHealth(kind: .error(detail: error.userFacingMessage))
        }
    }

    static func keySuffix(_ apiKey: String) -> String {
        let trimmed = apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.count >= 4 else { return "????" }
        return String(trimmed.suffix(4))
    }
}
