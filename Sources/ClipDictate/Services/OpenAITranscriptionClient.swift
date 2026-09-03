import Foundation

final class OpenAITranscriptionClient {
    private let session: URLSession

    init(session: URLSession? = nil) {
        if let session {
            self.session = session
        } else {
            let config = URLSessionConfiguration.default
            config.timeoutIntervalForRequest = 90
            config.timeoutIntervalForResource = 180
            self.session = URLSession(configuration: config)
        }
    }

    struct TranscriptionOutcome {
        var job: TranscriptJob
        var usage: RecordedAPIUsage
    }

    func transcribe(audioURL: URL, job: TranscriptJob, settings: AppSettings) async throws -> TranscriptionOutcome {
        try Self.validateAudioFileForUpload(audioURL)

        // Multipart upload to /audio/transcriptions (OpenAI-compatible).
        let endpoint = OpenAICompatibleEndpoint.url(base: try settings.requireAPIBaseURL(), "audio", "transcriptions")
        var request = URLRequest(url: endpoint)
        request.httpMethod = "POST"
        try OpenAICompatibleAuth.apply(to: &request, settings: settings)

        let boundary = "Boundary-\(UUID().uuidString)"
        request.setValue("multipart/form-data; boundary=\(boundary)", forHTTPHeaderField: "Content-Type")

        let model = settings.transcriptionModel
        let languageParam: String? = {
            switch settings.languageMode {
            case .auto:
                return nil
            case .fixed:
                return settings.fixedLanguage.rawValue
            }
        }()

        // Chat-style transcription models will otherwise act on commands in the audio
        // ("write an email about…") and return generated text instead of the dictation.
        let verbatimPrompt = TranscriptionPromptPolicy.prompt(for: settings)

        let audioData = try Data(contentsOf: audioURL)
        let mimeType = Self.mimeType(for: audioURL)
        AppLogger.info("transcription_request model=\(model) audio_bytes=\(audioData.count) mime=\(mimeType) verbatim_prompt=\(verbatimPrompt != nil)")

        let body = Self.buildMultipartBody(
            boundary: boundary,
            fields: [
                ("model", model),
                languageParam.map { ("language", $0) },
                verbatimPrompt.map { ("prompt", $0) }
            ].compactMap { $0 },
            fileFieldName: "file",
            fileName: audioURL.lastPathComponent,
            mimeType: mimeType,
            fileData: audioData
        )

        request.httpBody = body

        let (data, http) = try await OpenAIHTTP.data(
            for: request,
            session: session,
            logPrefix: "transcription"
        )

        switch http.statusCode {
        case 200...299:
            break
        case 401, 403, 404, 429:
            throw OpenAIAPIError.mapToAppError(
                statusCode: http.statusCode,
                data: data,
                response: http,
                fallback: .transcriptionFailed(message: "Transcription failed")
            )
        default:
            throw OpenAIAPIError.mapToAppError(
                statusCode: http.statusCode,
                data: data,
                response: http,
                fallback: .transcriptionFailed(message: "Transcription failed (HTTP \(http.statusCode))")
            )
        }

        struct Response: Decodable {
            struct Usage: Decodable {
                let type: String?
                let input_tokens: Int?
                let output_tokens: Int?
                let input_token_details: InputTokenDetails?

                struct InputTokenDetails: Decodable {
                    let audio_tokens: Int?
                    let text_tokens: Int?
                }
            }

            let text: String
            let usage: Usage?
        }

        let decoded: Response
        do {
            decoded = try JSONDecoder().decode(Response.self, from: data)
        } catch {
            AppLogger.error("transcription_parse_error code=parse_failed")
            throw AppError.transcriptionFailed(message: "Could not parse transcription response")
        }

        let rawText = decoded.text.trimmingCharacters(in: .whitespacesAndNewlines)
        if rawText.isEmpty {
            AppLogger.error("transcription_response_error code=empty_transcript")
            throw AppError.emptyTranscript
        }

        var updated = job
        updated.rawTranscript = rawText
        updated.status = .postProcessing
        updated.errorMessage = nil

        let audioSeconds = max(0, job.audioDuration ?? 0)
        let promptTokens = decoded.usage?.input_tokens
        let completionTokens = decoded.usage?.output_tokens
        let estimate: (usd: Double, source: OpenAIUsagePricing.CostSource)
        if settings.usesOpenAIUsageEstimates {
            estimate = OpenAIUsagePricing.estimateTranscriptionCostUSD(
                model: model,
                audioSeconds: audioSeconds,
                promptTokens: promptTokens,
                completionTokens: completionTokens
            )
        } else {
            estimate = (0, .duration)
        }

        let usage = RecordedAPIUsage(
            kind: .transcription,
            model: model,
            audioSeconds: audioSeconds > 0 ? audioSeconds : nil,
            promptTokens: promptTokens,
            completionTokens: completionTokens,
            estimatedCostUSD: estimate.usd,
            costSource: estimate.source
        )

        return TranscriptionOutcome(job: updated, usage: usage)
    }

    private static func mimeType(for url: URL) -> String {
        switch url.pathExtension.lowercased() {
        case "m4a": return "audio/mp4"
        case "wav": return "audio/wav"
        case "mp3": return "audio/mpeg"
        default: return "application/octet-stream"
        }
    }

    private static func buildMultipartBody(
        boundary: String,
        fields: [(String, String)],
        fileFieldName: String,
        fileName: String,
        mimeType: String,
        fileData: Data
    ) -> Data {
        var body = Data()

        for (name, value) in fields {
            body.append("--\(boundary)\r\n".data(using: .utf8)!)
            body.append("Content-Disposition: form-data; name=\"\(name)\"\r\n\r\n".data(using: .utf8)!)
            body.append("\(value)\r\n".data(using: .utf8)!)
        }

        body.append("--\(boundary)\r\n".data(using: .utf8)!)
        body.append("Content-Disposition: form-data; name=\"\(fileFieldName)\"; filename=\"\(fileName)\"\r\n".data(using: .utf8)!)
        body.append("Content-Type: \(mimeType)\r\n\r\n".data(using: .utf8)!)
        body.append(fileData)
        body.append("\r\n".data(using: .utf8)!)

        body.append("--\(boundary)--\r\n".data(using: .utf8)!)
        return body
    }

    static func validateAudioFileForUpload(_ url: URL) throws {
        let attrs = try? FileManager.default.attributesOfItem(atPath: url.path)
        let byteSize = (attrs?[.size] as? NSNumber)?.int64Value ?? 0
        if let error = uploadError(forByteSize: byteSize) {
            throw error
        }
    }

    static func uploadError(forByteSize byteSize: Int64) -> AppError? {
        if byteSize < 1024 { return .recordingTooShort }
        if byteSize > RecordingLimits.maxUploadBytes { return .recordingTooLong }
        return nil
    }
}
