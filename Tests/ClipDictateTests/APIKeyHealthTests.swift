import XCTest
@testable import ClipDictate

final class APIKeyHealthTests: XCTestCase {
    func testReadyDetailIsPlainLanguage() {
        let health = APIKeyHealth(
            kind: .ready(
                .init(
                    keySuffix: "RqsA",
                    transcriptionModels: ["gpt-4o-mini-transcribe"],
                    cleanupModels: ["gpt-4o-mini"]
                )
            )
        )
        XCTAssertEqual(health.title, "Looks good")
        XCTAssertTrue(health.isUsableForDictation)
        XCTAssertTrue(health.detail.contains("RqsA"))
        XCTAssertTrue(health.detail.localizedCaseInsensitiveContains("billing"))
        XCTAssertFalse(health.detail.localizedCaseInsensitiveContains("http"))
    }

    func testNoCreditsNotUsable() {
        let health = APIKeyHealth(kind: .noCredits(detail: "You have no credits remaining."))
        XCTAssertEqual(health.title, "Out of credit")
        XCTAssertFalse(health.isUsableForDictation)
        XCTAssertEqual(health.detail, "You have no credits remaining.")
    }

    func testReadyDetailOmitsBillingForCustom() {
        let health = APIKeyHealth(
            kind: .ready(
                .init(
                    keySuffix: "abcd",
                    transcriptionModels: ["whisper-1"],
                    cleanupModels: []
                )
            )
        )
        let detail = health.detail(for: .custom)
        XCTAssertTrue(detail.contains("whisper-1"))
        XCTAssertFalse(detail.localizedCaseInsensitiveContains("billing"))
        XCTAssertFalse(detail.localizedCaseInsensitiveContains("local-model"))
    }

    func testIdleDetailForCustomAsksToCheckServer() {
        let detail = APIKeyHealth.idle.detail(for: .custom)
        XCTAssertTrue(detail.localizedCaseInsensitiveContains("check"))
        XCTAssertFalse(detail.localizedCaseInsensitiveContains("openai"))
    }

    func testIdleDetailForCloudflareAsksForWorker() {
        let detail = APIKeyHealth.idle.detail(for: .cloudflare)
        XCTAssertTrue(detail.localizedCaseInsensitiveContains("worker"))
        XCTAssertFalse(detail.localizedCaseInsensitiveContains("openai"))
    }

    func testKeySuffix() {
        XCTAssertEqual(OpenAIModelsClient.keySuffix("sk-abcRqsA"), "RqsA")
    }
}
