import Foundation

/// Shared OpenAI HTTP helpers: safe retries and request-id logging.
///
/// Safe to retry:
/// - HTTP 429, 500, 502, 503, 504
/// - transient URLErrors (timeout, connection lost, DNS, offline)
///
/// Not retried:
/// - 401 / 400 / other client errors
/// - successful responses
enum OpenAIHTTP {
    static let maxAttempts = 3

    /// Test seam: when set, replaces exponential backoff sleeps (nanoseconds per attempt).
    static var testBackoffNanoseconds: UInt64?

    static func isRetriable(statusCode: Int) -> Bool {
        switch statusCode {
        case 429, 500, 502, 503, 504:
            return true
        default:
            return false
        }
    }

    static func isRetriable(error: Error) -> Bool {
        guard let urlError = error as? URLError else { return false }
        switch urlError.code {
        case .timedOut,
             .networkConnectionLost,
             .notConnectedToInternet,
             .cannotConnectToHost,
             .dnsLookupFailed,
             .cannotFindHost,
             .internationalRoamingOff,
             .callIsActive,
             .dataNotAllowed:
            return true
        default:
            return false
        }
    }

    static func requestID(from response: HTTPURLResponse) -> String? {
        response.value(forHTTPHeaderField: "x-request-id")
            ?? response.value(forHTTPHeaderField: "X-Request-ID")
    }

    /// Performs `session.data(for:)` with bounded retries for safe transient failures.
    static func data(
        for request: URLRequest,
        session: URLSession,
        logPrefix: String
    ) async throws -> (Data, HTTPURLResponse) {
        var lastError: Error?

        for attempt in 1...maxAttempts {
            try Task.checkCancellation()

            do {
                let (data, response) = try await session.data(for: request)
                guard let http = response as? HTTPURLResponse else {
                    throw AppError.transcriptionFailed(message: "Invalid server response")
                }

                let rid = requestID(from: http) ?? "none"
                AppLogger.info(
                    "\(logPrefix)_response status=\(http.statusCode) request_id=\(rid) attempt=\(attempt) response_bytes=\(data.count)"
                )

                if isRetriable(statusCode: http.statusCode), attempt < maxAttempts {
                    // Billing/quota 429s must not be retried — they look like rate limits.
                    if http.statusCode == 429,
                       !OpenAIAPIError.isRetriableRateLimit(data: data, response: http) {
                        return (data, http)
                    }
                    AppLogger.info("\(logPrefix)_retry status=\(http.statusCode) attempt=\(attempt)")
                    try await backoff(attempt: attempt)
                    continue
                }

                return (data, http)
            } catch is CancellationError {
                throw CancellationError()
            } catch let appError as AppError {
                throw appError
            } catch {
                if (error as? URLError)?.code == .cancelled {
                    throw CancellationError()
                }
                lastError = error
                let timedOut = (error as? URLError)?.code == .timedOut

                if isRetriable(error: error), attempt < maxAttempts {
                    AppLogger.error("\(logPrefix)_network_error attempt=\(attempt) retriable=1")
                    try await backoff(attempt: attempt)
                    continue
                }

                AppLogger.error("\(logPrefix)_network_error attempt=\(attempt) retriable=0")
                if timedOut {
                    throw AppError.timeout
                }
                throw AppError.networkFailure(underlying: error)
            }
        }

        throw AppError.networkFailure(underlying: lastError)
    }

    private static func backoff(attempt: Int) async throws {
        if let override = testBackoffNanoseconds {
            try await Task.sleep(nanoseconds: override)
            return
        }
        // ~0.4s, 0.8s
        let nanos = UInt64(pow(2.0, Double(attempt - 1)) * 400_000_000)
        try await Task.sleep(nanoseconds: nanos)
    }
}
