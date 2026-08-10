import XCTest
@testable import ClipDictate

final class OpenAIAPIErrorTests: XCTestCase {
    func testMapsInsufficientQuota429() throws {
        let json = """
        {"error":{"message":"You exceeded your current quota, please check your plan and billing details.","type":"insufficient_quota","code":"insufficient_quota"}}
        """.data(using: .utf8)!

        let error = OpenAIAPIError.mapToAppError(
            statusCode: 429,
            data: json,
            fallback: .transcriptionFailed(message: "x")
        )

        guard case .insufficientQuota(let detail) = error else {
            return XCTFail("expected insufficientQuota, got \(error)")
        }
        XCTAssertEqual(error.code, "insufficient_quota")
        XCTAssertTrue(detail?.localizedCaseInsensitiveContains("quota") == true)
        XCTAssertFalse(error.userFacingMessage.localizedCaseInsensitiveContains("rate limited (try again)"))
    }

    func testMapsTrueRateLimit429() throws {
        let json = """
        {"error":{"message":"Rate limit reached for gpt-4o-mini-transcribe","type":"tokens","code":"rate_limit_exceeded"}}
        """.data(using: .utf8)!

        let error = OpenAIAPIError.mapToAppError(
            statusCode: 429,
            data: json,
            fallback: .transcriptionFailed(message: "x")
        )

        guard case .rateLimited(let detail) = error else {
            return XCTFail("expected rateLimited, got \(error)")
        }
        XCTAssertTrue(detail?.localizedCaseInsensitiveContains("rate limit") == true)
        XCTAssertTrue(detail?.contains("[rate_limit_exceeded]") == true)
    }

    func testMaps401ToInvalidAPIKey() {
        let json = """
        {"error":{"message":"Incorrect API key provided","type":"invalid_request_error","code":"invalid_api_key"}}
        """.data(using: .utf8)!
        let error = OpenAIAPIError.mapToAppError(
            statusCode: 401,
            data: json,
            fallback: .transcriptionFailed(message: "x")
        )
        XCTAssertEqual(error.code, "invalid_api_key")
    }

    func testQuota429IsNotRetriable() {
        let json = """
        {"error":{"message":"You exceeded your current quota","type":"insufficient_quota","code":"insufficient_quota"}}
        """.data(using: .utf8)!
        XCTAssertFalse(OpenAIAPIError.isRetriableRateLimit(data: json, response: nil))
    }

    func testRateLimit429IsRetriable() {
        let json = """
        {"error":{"message":"Rate limit reached","type":"tokens","code":"rate_limit_exceeded"}}
        """.data(using: .utf8)!
        XCTAssertTrue(OpenAIAPIError.isRetriableRateLimit(data: json, response: nil))
    }
}
