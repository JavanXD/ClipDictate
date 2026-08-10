import XCTest
@testable import ClipDictate

final class OpenAIHTTPTests: XCTestCase {
    func testRetriableStatusCodes() {
        for code in [429, 500, 502, 503, 504] {
            XCTAssertTrue(OpenAIHTTP.isRetriable(statusCode: code), "expected \(code) retriable")
        }
        for code in [200, 400, 401, 403, 404] {
            XCTAssertFalse(OpenAIHTTP.isRetriable(statusCode: code), "expected \(code) not retriable")
        }
    }

    func testRetriableURLErrors() {
        XCTAssertTrue(OpenAIHTTP.isRetriable(error: URLError(.timedOut)))
        XCTAssertTrue(OpenAIHTTP.isRetriable(error: URLError(.notConnectedToInternet)))
        XCTAssertFalse(OpenAIHTTP.isRetriable(error: URLError(.badURL)))
        XCTAssertFalse(OpenAIHTTP.isRetriable(error: NSError(domain: "x", code: 1)))
    }

    func testRequestIDHeader() {
        let url = URL(string: "https://example.com")!
        let response = HTTPURLResponse(
            url: url,
            statusCode: 200,
            httpVersion: "HTTP/1.1",
            headerFields: ["x-request-id": "req_abc"]
        )!
        XCTAssertEqual(OpenAIHTTP.requestID(from: response), "req_abc")
    }
}
