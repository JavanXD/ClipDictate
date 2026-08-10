import Foundation

/// Lists available models for the currently configured API key and checks billing health.
final class OpenAIModelsClient {
    private let apiBaseURL = URL(string: "https://api.openai.com/v1")!
    private let session: URLSession

    private static let transcriptionCandidates = [
        "gpt-4o-mini-transcribe",
        "gpt-4o-transcribe",
        "whisper-1"
    ]
    private static let cleanupCandidates = [
        "gpt-4o-mini",
        "gpt-4o"
    ]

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

    func listModels(apiKey: String) async throws -> [String] {
        let endpoint = apiBaseURL.appendingPathComponent("models")
        var request = URLRequest(url: endpoint)
        request.httpMethod = "GET"
        request.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")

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

    /// Auth + billing-aware health check for Settings.
    ///
    /// `/v1/models` alone can succeed with $0 credit; a tiny chat completion surfaces
    /// `credit_balance_exhausted` / `insufficient_quota`.
    func checkAccountHealth(apiKey: String) async -> APIKeyHealth {
        let suffix = Self.keySuffix(apiKey)

        let modelIDs: [String]
        do {
            modelIDs = try await listModels(apiKey: apiKey)
        } catch let appError as AppError {
            return mapHealth(from: appError, preferInvalidKey: true)
        } catch {
            return APIKeyHealth(kind: .error(detail: "Could not reach OpenAI to list models."))
        }

        let transcription = Self.transcriptionCandidates.filter { modelIDs.contains($0) }
        let cleanup = Self.cleanupCandidates.filter { modelIDs.contains($0) }

        do {
            try await probePaidUsage(apiKey: apiKey, preferredModel: cleanup.first ?? "gpt-4o-mini")
        } catch let appError as AppError {
            return mapHealth(from: appError, preferInvalidKey: false, keySuffix: suffix)
        } catch {
            return APIKeyHealth(kind: .error(detail: "OpenAI usage probe failed."))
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

    private func probePaidUsage(apiKey: String, preferredModel: String) async throws {
        let endpoint = apiBaseURL.appendingPathComponent("chat/completions")
        var request = URLRequest(url: endpoint)
        request.httpMethod = "POST"
        request.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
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
