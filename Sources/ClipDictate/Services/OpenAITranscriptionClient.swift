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
        guard let apiKey = KeychainService.shared.getSecret(account: settings.apiKeyReference),
              !apiKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        else {
            throw AppError.invalidAPIKey
        }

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
        case 401:
            throw AppError.invalidAPIKey
        case 429:
            throw AppError.rateLimited(underlying: nil)
        default:
            let message = String(data: data, encoding: .utf8) ?? "Transcription failed"
            throw AppError.transcriptionFailed(message: message)
        }

        struct Response: Decodable {
            let text: String
        }

        let decoded: Response
        do {
            decoded = try JSONDecoder().decode(Response.self, from: data)
        } catch {
            throw AppError.transcriptionFailed(message: "Could not parse transcription response")
        }

        let rawText = decoded.text.trimmingCharacters(in: .whitespacesAndNewlines)
        if rawText.isEmpty {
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
}

