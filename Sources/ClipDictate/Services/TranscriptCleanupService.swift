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

        // A spoken instruction only becomes an instruction when the user opted in; otherwise
        // the whole transcript stays data to be cleaned.
        let intent: CleanupPromptBuilder.Intent
        let content: String
        if settings.spokenInstructionMode.allowsSpokenInstructions,
           let instruction = job.spokenInstruction?.trimmingCharacters(in: .whitespacesAndNewlines),
           !instruction.isEmpty {
            intent = .executeSpokenInstruction(instruction)
            content = job.instructionContent ?? raw
        } else {
            intent = .cleanup
            content = raw
        }

        let prompt = try CleanupPromptBuilder.build(
            content: content,
            intent: intent,
            settings: settings,
            fenceToken: CleanupPromptBuilder.newFenceToken()
        )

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

        // Cleanup output tracks the input length; an instruction can produce much more text
        // than was spoken, so it gets a higher floor.
        let tokenBudget = intent.isSpokenInstruction
            ? min(4_096, max(1_024, content.count + 512))
            : max(512, min(4_096, (content.count / 2) + 256))

        let body = Body(
            model: settings.cleanupModel,
            temperature: intent.isSpokenInstruction ? 0.4 : 0.2,
            max_tokens: tokenBudget,
            messages: [
                .init(role: "system", content: prompt.system),
                .init(role: "user", content: prompt.user)
            ]
        )

        request.httpBody = try JSONEncoder().encode(body)
        let mode = intent.isSpokenInstruction ? "spoken_instruction" : "cleanup"
        AppLogger.info("cleanup_request model=\(settings.cleanupModel) mode=\(mode) content_chars=\(content.count)")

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

