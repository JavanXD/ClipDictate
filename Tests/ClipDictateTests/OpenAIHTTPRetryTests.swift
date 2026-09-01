import XCTest
@testable import ClipDictate

final class OpenAIHTTPRetryTests: XCTestCase {
    override func setUp() {
        super.setUp()
        OpenAIHTTP.testBackoffNanoseconds = 1_000_000 // 1ms
        MockURLProtocol.requestHandler = nil
        MockURLProtocol.requestCount = 0
    }

    override func tearDown() {
        OpenAIHTTP.testBackoffNanoseconds = nil
        MockURLProtocol.requestHandler = nil
        MockURLProtocol.requestCount = 0
        super.tearDown()
    }

    func testRetriesRetriableStatusThenSucceeds() async throws {
        MockURLProtocol.requestHandler = { _ in
            let count = MockURLProtocol.requestCount
            if count < 2 {
                return (
                    HTTPURLResponse(
                        url: URL(string: "https://api.openai.com/v1/ping")!,
                        statusCode: 503,
                        httpVersion: "HTTP/1.1",
                        headerFields: ["x-request-id": "req_retry"]
                    )!,
                    Data("busy".utf8)
                )
            }
            return (
                HTTPURLResponse(
                    url: URL(string: "https://api.openai.com/v1/ping")!,
                    statusCode: 200,
                    httpVersion: "HTTP/1.1",
                    headerFields: ["x-request-id": "req_ok"]
                )!,
                Data("ok".utf8)
            )
        }

        let (data, http) = try await OpenAIHTTP.data(
            for: URLRequest(url: URL(string: "https://api.openai.com/v1/ping")!),
            session: makeSession(),
            logPrefix: "test"
        )

        XCTAssertEqual(http.statusCode, 200)
        XCTAssertEqual(String(data: data, encoding: .utf8), "ok")
        XCTAssertEqual(MockURLProtocol.requestCount, 2)
    }

    func testDoesNotRetryInsufficientQuota429() async throws {
        let body = Data(#"{"error":{"message":"You exceeded your current quota","type":"insufficient_quota","code":"insufficient_quota"}}"#.utf8)
        MockURLProtocol.requestHandler = { _ in
            (
                HTTPURLResponse(
                    url: URL(string: "https://api.openai.com/v1/ping")!,
                    statusCode: 429,
                    httpVersion: "HTTP/1.1",
                    headerFields: nil
                )!,
                body
            )
        }

        let (data, http) = try await OpenAIHTTP.data(
            for: URLRequest(url: URL(string: "https://api.openai.com/v1/ping")!),
            session: makeSession(),
            logPrefix: "test"
        )

        XCTAssertEqual(http.statusCode, 429)
        XCTAssertEqual(data, body)
        XCTAssertEqual(MockURLProtocol.requestCount, 1)
    }

    func testRetriesTransientURLErrorThenSucceeds() async throws {
        MockURLProtocol.requestHandler = { _ in
            if MockURLProtocol.requestCount < 2 {
                throw URLError(.timedOut)
            }
            return (
                HTTPURLResponse(
                    url: URL(string: "https://api.openai.com/v1/ping")!,
                    statusCode: 200,
                    httpVersion: "HTTP/1.1",
                    headerFields: nil
                )!,
                Data("recovered".utf8)
            )
        }

        let (data, http) = try await OpenAIHTTP.data(
            for: URLRequest(url: URL(string: "https://api.openai.com/v1/ping")!),
            session: makeSession(),
            logPrefix: "test"
        )

        XCTAssertEqual(http.statusCode, 200)
        XCTAssertEqual(String(data: data, encoding: .utf8), "recovered")
        XCTAssertEqual(MockURLProtocol.requestCount, 2)
    }

    func testExhaustedRetriesMapsTimeout() async {
        MockURLProtocol.requestHandler = { _ in
            throw URLError(.timedOut)
        }

        do {
            _ = try await OpenAIHTTP.data(
                for: URLRequest(url: URL(string: "https://api.openai.com/v1/ping")!),
                session: makeSession(),
                logPrefix: "test"
            )
            XCTFail("expected timeout")
        } catch let error as AppError {
            XCTAssertEqual(error.code, AppError.timeout.code)
        } catch {
            XCTFail("unexpected \(error)")
        }
        XCTAssertEqual(MockURLProtocol.requestCount, OpenAIHTTP.maxAttempts)
    }

    private func makeSession() -> URLSession {
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [MockURLProtocol.self]
        return URLSession(configuration: config)
    }
}

private final class MockURLProtocol: URLProtocol {
    nonisolated(unsafe) static var requestHandler: ((URLRequest) throws -> (HTTPURLResponse, Data))?
    nonisolated(unsafe) static var requestCount = 0

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        Self.requestCount += 1
        guard let handler = Self.requestHandler else {
            client?.urlProtocol(self, didFailWithError: URLError(.unknown))
            return
        }

        do {
            let (response, data) = try handler(request)
            client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
            client?.urlProtocol(self, didLoad: data)
            client?.urlProtocolDidFinishLoading(self)
        } catch {
            client?.urlProtocol(self, didFailWithError: error)
        }
    }

    override func stopLoading() {}
}
