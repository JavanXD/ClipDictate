import Foundation

/// Lists available models for the currently configured API key.
/// Used to keep the Settings model pickers relevant per-account.
final class OpenAIModelsClient {
    private let apiBaseURL = URL(string: "https://api.openai.com/v1")!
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
        case 401:
            throw AppError.invalidAPIKey
        case 429:
            throw AppError.rateLimited(underlying: nil)
        default:
            let message = String(data: data, encoding: .utf8) ?? "Model listing failed"
            throw AppError.transcriptionFailed(message: message)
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
}

