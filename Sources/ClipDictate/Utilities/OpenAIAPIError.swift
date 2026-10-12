import Foundation

/// Parses OpenAI JSON error bodies so we don't collapse everything into "Rate limited".
///
/// OpenAI often returns HTTP 429 for both true rate limits **and** billing/quota problems
/// (`insufficient_quota`). A wrong/expired key is usually 401. Model access issues are often 403/404.
enum OpenAIAPIError {
    struct Details: Equatable {
        var statusCode: Int
        var message: String?
        var type: String?
        var code: String?
        var requestID: String?

        var summaryForLog: String {
            let parts = [
                "status=\(statusCode)",
                code.map { "code=\($0)" },
                type.map { "type=\($0)" },
                requestID.map { "request_id=\($0)" }
            ].compactMap { $0 }
            return parts.joined(separator: " ")
        }
    }

    static func parse(statusCode: Int, data: Data, response: HTTPURLResponse? = nil) -> Details {
        var details = Details(
            statusCode: statusCode,
            message: nil,
            type: nil,
            code: nil,
            requestID: response.flatMap(OpenAIHTTP.requestID(from:))
        )

        struct Envelope: Decodable {
            struct ErrorBody: Decodable {
                let message: String?
                let type: String?
                let code: StringOrNumber?
            }
            let error: ErrorBody?
        }

        /// OpenAI sometimes sends `code` as a string, sometimes as a number.
        enum StringOrNumber: Decodable, Equatable {
            case string(String)
            case number(Int)

            init(from decoder: Decoder) throws {
                let container = try decoder.singleValueContainer()
                if let s = try? container.decode(String.self) {
                    self = .string(s)
                } else if let n = try? container.decode(Int.self) {
                    self = .number(n)
                } else {
                    self = .string((try? container.decode(Double.self)).map { String(Int($0)) } ?? "unknown")
                }
            }

            var stringValue: String {
                switch self {
                case .string(let s): return s
                case .number(let n): return String(n)
                }
            }
        }

        if let envelope = try? JSONDecoder().decode(Envelope.self, from: data),
           let error = envelope.error {
            details.message = error.message?.trimmingCharacters(in: .whitespacesAndNewlines)
            details.type = error.type
            details.code = error.code?.stringValue
        } else if let raw = String(data: data, encoding: .utf8)?
            .trimmingCharacters(in: .whitespacesAndNewlines),
                  !raw.isEmpty {
            details.message = String(raw.prefix(240))
        }

        return details
    }

    /// Maps HTTP failure → `AppError` with specific, history-friendly copy.
    static func mapToAppError(
        statusCode: Int,
        data: Data,
        response: HTTPURLResponse? = nil,
        fallback: AppError
    ) -> AppError {
        let details = parse(statusCode: statusCode, data: data, response: response)
        AppLogger.error("openai_api_error \(details.summaryForLog)")

        let code = (details.code ?? "").lowercased()
        let type = (details.type ?? "").lowercased()
        let message = details.message ?? ""
        let combined = "\(code) \(type) \(message)".lowercased()

        if isModelNotFound(code: code, type: type, message: message) {
            return .modelUnavailable(detail: friendlyModelMessage(details))
        }

        switch statusCode {
        case 401:
            return .invalidAPIKey
        case 403:
            if combined.contains("insufficient_quota") || combined.contains("billing") {
                return .insufficientQuota(detail: friendlyQuotaMessage(details))
            }
            return .transcriptionFailed(message: friendlyAccessMessage(details))
        case 404:
            return .modelUnavailable(detail: friendlyModelMessage(details))
        case 429:
            if isInsufficientQuota(code: code, type: type, message: message) {
                return .insufficientQuota(detail: friendlyQuotaMessage(details))
            }
            return .rateLimited(detail: friendlyRateLimitMessage(details))
        default:
            if isInsufficientQuota(code: code, type: type, message: message) {
                return .insufficientQuota(detail: friendlyQuotaMessage(details))
            }
            if let message = details.message, !message.isEmpty {
                switch fallback {
                case .cleanupFailed:
                    return .cleanupFailed(message: message)
                default:
                    return .transcriptionFailed(message: message)
                }
            }
            return fallback
        }
    }

    static func isModelNotFound(code: String, type: String, message: String) -> Bool {
        let hay = "\(code) \(type) \(message)".lowercased()
        return code == "model_not_found"
            || hay.contains("model_not_found")
            || hay.contains("does not exist")
            || hay.contains("model not found")
            || (hay.contains("invalid model") && hay.contains("model"))
    }

    static func isInsufficientQuota(code: String, type: String, message: String) -> Bool {
        let hay = "\(code) \(type) \(message)".lowercased()
        return hay.contains("insufficient_quota")
            || hay.contains("exceeded your current quota")
            || hay.contains("billing")
            || hay.contains("quota")
    }

    /// True when a 429 is worth retrying (true rate limit), not a billing/quota hard stop.
    static func isRetriableRateLimit(data: Data, response: HTTPURLResponse?) -> Bool {
        let details = parse(statusCode: 429, data: data, response: response)
        return !isInsufficientQuota(
            code: details.code ?? "",
            type: details.type ?? "",
            message: details.message ?? ""
        )
    }

    private static func friendlyQuotaMessage(_ details: Details) -> String {
        if let message = details.message?.trimmingCharacters(in: .whitespacesAndNewlines), !message.isEmpty {
            return message
        }
        return "No OpenAI API credit left. Add credit at platform.openai.com → Billing."
    }

    private static func friendlyRateLimitMessage(_ details: Details) -> String {
        if let message = details.message?.trimmingCharacters(in: .whitespacesAndNewlines), !message.isEmpty {
            return message
        }
        return "OpenAI is busy right now. Wait a moment and try again."
    }

    private static func friendlyAccessMessage(_ details: Details) -> String {
        if let message = details.message?.trimmingCharacters(in: .whitespacesAndNewlines), !message.isEmpty {
            return message
        }
        return "OpenAI denied access to this model. Try another model in Settings."
    }

    private static func friendlyModelMessage(_ details: Details) -> String {
        let base: String
        if let message = details.message?.trimmingCharacters(in: .whitespacesAndNewlines), !message.isEmpty {
            base = message
        } else {
            base = "That model isn’t available anymore."
        }
        if base.localizedCaseInsensitiveContains("settings") {
            return base
        }
        return "\(base) Pick another model in Settings."
    }
}
