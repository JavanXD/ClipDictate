import XCTest
@testable import ClipDictate

final class UpdateCheckServiceTests: XCTestCase {
    override func tearDown() {
        UpdateCheckMockURLProtocol.requestHandler = nil
        UpdateCheckMockURLProtocol.requestCount = 0
        UpdateCheckMockURLProtocol.lastRequest = nil
        super.tearDown()
    }

    // MARK: - Version compare

    func testMarketingVersionOrdering() {
        let a = AppVersion(marketing: "0.1.10", build: 10)
        let b = AppVersion(marketing: "0.1.11", build: 11)
        let c = AppVersion(marketing: "0.2.0", build: 20)
        XCTAssertTrue(a < b)
        XCTAssertTrue(b < c)
        XCTAssertTrue(a.isOlderThan(c))
        XCTAssertFalse(b.isOlderThan(a))
    }

    func testSameMarketingBuildOrdering() {
        let older = AppVersion(marketing: "0.1.11", build: 11)
        let newer = AppVersion(marketing: "0.1.11", build: 12)
        XCTAssertTrue(older < newer)
        XCTAssertFalse(newer < older)
    }

    func testTagOnlyLatestDoesNotBeatSameMarketingWithBuild() {
        // GitHub tags have no build; same marketing must not look like an update.
        let installed = AppVersion(marketing: "0.1.11", build: 11)
        let tagged = AppVersion(marketing: "0.1.11", build: nil)
        XCTAssertFalse(installed.isOlderThan(tagged))
        XCTAssertFalse(tagged.isOlderThan(installed))
    }

    func testParseReleaseTagStripsVPrefix() {
        XCTAssertEqual(AppVersion.parse("v0.1.11")?.marketing, "0.1.11")
        XCTAssertEqual(AppVersion.parse("0.1.11")?.marketing, "0.1.11")
        XCTAssertEqual(AppVersion.parse("0.1.11 (11)")?.build, 11)
        XCTAssertNil(AppVersion.parse(""))
        XCTAssertNil(AppVersion.parse("not-a-version"))
    }

    // MARK: - JSON parsing

    func testParseReleasePayloadAndPreferDMG() {
        let json = """
        {
          "tag_name": "v0.1.12",
          "html_url": "https://github.com/JavanXD/ClipDictate/releases/tag/v0.1.12",
          "name": "0.1.12",
          "assets": [
            {
              "name": "notes.txt",
              "browser_download_url": "https://example.com/notes.txt"
            },
            {
              "name": "ClipDictate-0.1.12.dmg",
              "browser_download_url": "https://example.com/ClipDictate-0.1.12.dmg"
            }
          ]
        }
        """.data(using: .utf8)!

        let service = UpdateCheckService(session: makeSession())
        let installed = AppVersion(marketing: "0.1.11", build: 11)
        let result = service.interpretReleasePayload(data: json, installed: installed)

        guard case .updateAvailable(let info) = result else {
            return XCTFail("expected updateAvailable, got \(result)")
        }
        XCTAssertEqual(info.latest.marketing, "0.1.12")
        XCTAssertEqual(info.downloadURL?.absoluteString, "https://example.com/ClipDictate-0.1.12.dmg")
        XCTAssertEqual(info.downloadAssetName, "ClipDictate-0.1.12.dmg")
    }

    // MARK: - HTTP / mock session

    func testCheckLatestUpdateAvailable() async {
        UpdateCheckMockURLProtocol.requestHandler = { request in
            XCTAssertTrue(request.url?.absoluteString.contains("/releases/latest") == true)
            XCTAssertNil(request.value(forHTTPHeaderField: "Authorization"))
            let body = """
            {
              "tag_name": "v0.2.0",
              "html_url": "https://github.com/JavanXD/ClipDictate/releases/tag/v0.2.0",
              "name": "0.2.0",
              "assets": [
                {
                  "name": "ClipDictate-0.2.0.dmg",
                  "browser_download_url": "https://example.com/ClipDictate-0.2.0.dmg"
                }
              ]
            }
            """.data(using: .utf8)!
            let response = HTTPURLResponse(
                url: request.url!,
                statusCode: 200,
                httpVersion: "HTTP/1.1",
                headerFields: nil
            )!
            return (response, body)
        }

        let service = UpdateCheckService(session: makeSession())
        let installed = AppVersion(marketing: "0.1.11", build: 11)
        let result = await service.checkForUpdates(installed: installed)

        guard case .updateAvailable(let info) = result else {
            return XCTFail("expected updateAvailable, got \(result)")
        }
        XCTAssertEqual(info.installed, installed)
        XCTAssertEqual(info.latest.marketing, "0.2.0")
        XCTAssertEqual(info.releaseURL.absoluteString, "https://github.com/JavanXD/ClipDictate/releases/tag/v0.2.0")
        XCTAssertEqual(info.downloadURL?.absoluteString, "https://example.com/ClipDictate-0.2.0.dmg")
    }

    func testCheckLatestUpToDate() async {
        UpdateCheckMockURLProtocol.requestHandler = { request in
            let body = """
            {
              "tag_name": "v0.1.11",
              "html_url": "https://github.com/JavanXD/ClipDictate/releases/tag/v0.1.11",
              "name": "0.1.11",
              "assets": []
            }
            """.data(using: .utf8)!
            let response = HTTPURLResponse(
                url: request.url!,
                statusCode: 200,
                httpVersion: "HTTP/1.1",
                headerFields: nil
            )!
            return (response, body)
        }

        let service = UpdateCheckService(session: makeSession())
        let result = await service.checkForUpdates(
            installed: AppVersion(marketing: "0.1.11", build: 11)
        )
        guard case .upToDate = result else {
            return XCTFail("expected upToDate, got \(result)")
        }
    }

    func testUnauthorizedOrMissingReleaseIsQuiet() async {
        for code in [401, 403] {
            UpdateCheckMockURLProtocol.requestHandler = { request in
                XCTAssertNil(request.value(forHTTPHeaderField: "Authorization"))
                let response = HTTPURLResponse(
                    url: request.url!,
                    statusCode: code,
                    httpVersion: "HTTP/1.1",
                    headerFields: nil
                )!
                return (response, Data())
            }
            let service = UpdateCheckService(session: makeSession())
            let result = await service.checkForUpdates(
                installed: AppVersion(marketing: "0.1.11", build: 11)
            )
            guard case .failed(let message) = result else {
                return XCTFail("expected failed for \(code), got \(result)")
            }
            XCTAssertEqual(message, "Couldn’t check for updates")
            XCTAssertFalse(message.localizedCaseInsensitiveContains("private"))
            XCTAssertFalse(message.localizedCaseInsensitiveContains("token"))
            XCTAssertFalse(message.localizedCaseInsensitiveContains("PAT"))
        }

        UpdateCheckMockURLProtocol.requestHandler = { request in
            XCTAssertNil(request.value(forHTTPHeaderField: "Authorization"))
            let response = HTTPURLResponse(
                url: request.url!,
                statusCode: 404,
                httpVersion: "HTTP/1.1",
                headerFields: nil
            )!
            return (response, Data())
        }
        let service = UpdateCheckService(session: makeSession())
        let result = await service.checkForUpdates(
            installed: AppVersion(marketing: "0.1.11", build: 11)
        )
        guard case .noReleases = result else {
            return XCTFail("expected noReleases for 404, got \(result)")
        }
        XCTAssertEqual(result.statusLine, "No release found")
    }

    func testCheckNeverSendsAuthorization() async {
        UpdateCheckMockURLProtocol.requestHandler = { request in
            XCTAssertNil(request.value(forHTTPHeaderField: "Authorization"))
            let body = """
            {
              "tag_name": "v0.1.11",
              "html_url": "https://github.com/JavanXD/ClipDictate/releases/tag/v0.1.11",
              "name": "0.1.11",
              "assets": []
            }
            """.data(using: .utf8)!
            let response = HTTPURLResponse(
                url: request.url!,
                statusCode: 200,
                httpVersion: "HTTP/1.1",
                headerFields: nil
            )!
            return (response, body)
        }

        let service = UpdateCheckService(session: makeSession())
        let result = await service.checkForUpdates(
            installed: AppVersion(marketing: "0.1.11", build: 11)
        )
        guard case .upToDate = result else {
            return XCTFail("expected upToDate, got \(result)")
        }
        XCTAssertEqual(UpdateCheckMockURLProtocol.requestCount, 1)
        XCTAssertNil(UpdateCheckMockURLProtocol.lastRequest?.value(forHTTPHeaderField: "Authorization"))
    }

    private func makeSession() -> URLSession {
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [UpdateCheckMockURLProtocol.self]
        return URLSession(configuration: config)
    }
}

private final class UpdateCheckMockURLProtocol: URLProtocol {
    nonisolated(unsafe) static var requestHandler: ((URLRequest) throws -> (HTTPURLResponse, Data))?
    nonisolated(unsafe) static var requestCount = 0
    nonisolated(unsafe) static var lastRequest: URLRequest?

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        Self.requestCount += 1
        Self.lastRequest = request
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
