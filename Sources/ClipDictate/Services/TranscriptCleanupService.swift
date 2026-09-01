import Foundation

final class TranscriptCleanupService {
    private let session: URLSession

    init(session: URLSession? = nil) {
        if let session {
            self.session = session
        } else {
            let config = URLSessionConfiguration.default
            config.timeoutIntervalForRequest = 45
            config.timeoutIntervalForResource = 90
            self.session = URLSession(configuration: config)
        }
    }

    struct CleanupOutcome {
        var job: TranscriptJob
        var usage: RecordedAPIUsage
    }

    func cleanup(job: TranscriptJob, settings: AppSettings) async throws -> CleanupOutcome {
        guard let raw = job.rawTranscript, !raw.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            AppLogger.error("cleanup_input_error code=missing_raw_transcript")
            throw AppError.transcriptionFailed(message: "Missing raw transcript for cleanup")
        }

        let endpoint = OpenAICompatibleEndpoint.url(base: try settings.requireAPIBaseURL(), "chat", "completions")
        var request = URLRequest(url: endpoint)
        request.httpMethod = "POST"
        try OpenAICompatibleAuth.apply(to: &request, settings: settings)
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")

        let languageHint: String = {
            switch settings.languageMode {
            case .auto:
                return "the user's language"
            case .fixed:
                switch settings.fixedLanguage {
                case .english:
                    return "English"
                case .german:
                    return "German"
                case .french:
                    return "French"
                case .spanish:
                    return "Spanish"
                case .italian:
                    return "Italian"
                case .portuguese:
                    return "Portuguese"
                case .dutch:
                    return "Dutch"
                case .polish:
                    return "Polish"
                case .turkish:
                    return "Turkish"
                case .japanese:
                    return "Japanese"
                case .korean:
                    return "Korean"
                case .chinese:
                    return "Chinese"
                }
            }
        }()

        let commonSafety = """
        Preserve meaning, formatting intent, and technical terms.
        Do not invent content or add facts.
        Return only the cleaned text.
        """

        let presetSystemInstruction: String = {
            switch settings.cleanupPreset {
            case .minimal:
                return """
                You clean up speech-to-text dictation for clipboard use.
                The transcript language is \(languageHint).
                Remove obvious speech disfluencies, repeated words, and accidental fragments.
                \(commonSafety)
                """
            case .emailMessage:
                return """
                You clean up speech-to-text dictation for email/message use.
                The transcript language is \(languageHint).
                Remove disfluencies and repetitions, fix obvious grammar and punctuation.
                Preserve meaning, intent, technical terms, and names.
                Do not invent content.
                Return only the cleaned text.
                """
            case .custom:
                let custom = settings.cleanupCustomInstructions.trimmingCharacters(in: .whitespacesAndNewlines)
                if custom.isEmpty {
                    return "" // handled below with a specific error
                }
                return """
                You clean up speech-to-text dictation for clipboard use.
                The transcript language is \(languageHint).
                \(custom)
                \(commonSafety)
                """
            }
        }()

        if settings.cleanupPreset == .custom && presetSystemInstruction.isEmpty {
            AppLogger.error("cleanup_input_error code=missing_custom_instructions")
            throw AppError.cleanupFailed(message: "Custom cleanup selected, but no custom instructions were provided.")
        }

        struct Message: Encodable {
            let role: String
            let content: String
        }
        struct Body: Encodable {
            let model: String
            let temperature: Double
            let max_tokens: Int
            let messages: [Message]
        }

        let body = Body(
            model: settings.cleanupModel,
            temperature: 0.2,
            // Scale with input so long dictations are not silently truncated to empty/partial cleanup.
            max_tokens: max(512, min(4_096, (raw.count / 2) + 256)),
            messages: [
                .init(role: "system", content: presetSystemInstruction),
                .init(role: "user", content: "Raw transcript:\n\(raw)")
            ]
        )

        request.httpBody = try JSONEncoder().encode(body)
        AppLogger.info("cleanup_request model=\(settings.cleanupModel) raw_chars=\(raw.count)")

        let (data, http) = try await OpenAIHTTP.data(
            for: request,
            session: session,
            logPrefix: "cleanup"
        )

        switch http.statusCode {
        case 200...299:
            break
        case 401, 403, 404, 429:
            throw OpenAIAPIError.mapToAppError(
                statusCode: http.statusCode,
                data: data,
                response: http,
                fallback: .cleanupFailed(message: "Cleanup failed")
            )
        default:
            throw OpenAIAPIError.mapToAppError(
                statusCode: http.statusCode,
                data: data,
                response: http,
                fallback: .cleanupFailed(message: "Cleanup failed (HTTP \(http.statusCode))")
            )
        }

        struct Response: Decodable {
            struct Choice: Decodable {
                struct Message: Decodable {
                    let content: String
                }
                let message: Message
            }

            struct Usage: Decodable {
                let prompt_tokens: Int?
                let completion_tokens: Int?
                let total_tokens: Int?
            }

            let choices: [Choice]
            let usage: Usage?
        }

        let decoded: Response
        do {
            decoded = try JSONDecoder().decode(Response.self, from: data)
        } catch {
            AppLogger.error("cleanup_parse_error code=parse_failed")
            throw AppError.cleanupFailed(message: "Could not parse cleanup response")
        }

        let cleaned = decoded.choices.first?.message.content.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        if cleaned.isEmpty {
            AppLogger.error("cleanup_response_error code=empty_cleaned_text")
            throw AppError.cleanupFailed(message: "Cleanup returned empty text")
        }

        var updated = job
        updated.cleanedTranscript = cleaned
        updated.status = .postProcessing
        updated.errorMessage = nil

        let usage: RecordedAPIUsage
        if settings.usesOpenAIUsageEstimates {
            let estimate = OpenAIUsagePricing.estimateCleanupCostUSD(
                model: settings.cleanupModel,
                promptTokens: decoded.usage?.prompt_tokens,
                completionTokens: decoded.usage?.completion_tokens,
                totalTokens: decoded.usage?.total_tokens,
                rawCharacterCount: raw.count
            )
            usage = RecordedAPIUsage(
                kind: .cleanup,
                model: settings.cleanupModel,
                audioSeconds: nil,
                promptTokens: estimate.promptTokens,
                completionTokens: estimate.completionTokens,
                estimatedCostUSD: estimate.usd,
                costSource: estimate.source
            )
        } else {
            usage = RecordedAPIUsage(
                kind: .cleanup,
                model: settings.cleanupModel,
                audioSeconds: nil,
                promptTokens: decoded.usage?.prompt_tokens,
                completionTokens: decoded.usage?.completion_tokens,
                estimatedCostUSD: 0,
                costSource: .duration
            )
        }

        return CleanupOutcome(job: updated, usage: usage)
    }
}

