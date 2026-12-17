import XCTest
@testable import ClipDictate

/// Guards the Cloudflare endpoint placeholder copy.
final class SecurityPostureTests: XCTestCase {
    func testCloudflarePlaceholderDoesNotMentionWorkersDev() {
        let evaluation = OpenAICompatibleEndpoint.evaluate(providerID: .cloudflare, customURL: "")
        let message = evaluation.errorMessage ?? ""
        XCTAssertFalse(message.localizedCaseInsensitiveContains("workers.dev"))
        XCTAssertTrue(message.contains("speech.example.com"))
    }
}