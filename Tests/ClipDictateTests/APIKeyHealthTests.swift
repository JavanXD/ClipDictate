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

    func testKeySuffix() {
        XCTAssertEqual(OpenAIModelsClient.keySuffix("sk-abcRqsA"), "RqsA")
    }
}
