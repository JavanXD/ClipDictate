import Foundation

final class OpenAITranscriptionClient {
    private let apiBaseURL = URL(string: "https://api.openai.com/v1")!
    private let session: URLSession

    init(session: URLSession? = nil) {
        if let session {
            self.session = session
        } else {
            let config = URLSessionConfiguration.default
            config.timeoutIntervalForRequest = 60
            config.timeoutIntervalForResource = 120
            self.session = URLSession(configuration: config)
        }
    }

    func transcribe(audioURL: URL, job: TranscriptJob, settings: AppSettings) async throws -> TranscriptJob {
        let apiKey = try APIKeyResolver.resolve(reference: settings.apiKeyReference)
        try Self.validateAudioFileForUpload(audioURL)

        // Multipart upload to /audio/transcriptions.
        let endpoint = apiBaseURL.appendingPathComponent("audio/transcriptions")
        var request = URLRequest(url: endpoint)
        request.httpMethod = "POST"
        request.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")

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

        let audioData = try Data(contentsOf: audioURL)
        let mimeType = Self.mimeType(for: audioURL)
        AppLogger.info("transcription_request model=\(model) audio_bytes=\(audioData.count) mime=\(mimeType)")

        let body = Self.buildMultipartBody(
            boundary: boundary,
            fields: [
                ("model", model),
                languageParam.map { ("language", $0) }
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
            let text: String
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
        return updated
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

    private static func validateAudioFileForUpload(_ url: URL) throws {
        let attrs = try? FileManager.default.attributesOfItem(atPath: url.path)
        let byteSize = (attrs?[.size] as? NSNumber)?.int64Value ?? 0
        guard byteSize >= 1024 else {
            throw AppError.recordingTooShort
        }
    }
}
