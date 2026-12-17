import XCTest
@testable import ClipDictate

/// Guards security-hardening UX copy (Phase 2: decouple app UI from workers.dev hostname examples).
final class SecurityPostureTests: XCTestCase {
    func testCloudflarePlaceholderDoesNotMentionWorkersDev() {
        let evaluation = OpenAICompatibleEndpoint.evaluate(providerID: .cloudflare, customURL: "")
        let message = evaluation.errorMessage ?? ""
        XCTAssertFalse(message.localizedCaseInsensitiveContains("workers.dev"))
        XCTAssertTrue(message.contains("speech.example.com"))
    }
}