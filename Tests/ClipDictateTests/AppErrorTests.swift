import XCTest
@testable import ClipDictate

final class AppErrorTests: XCTestCase {
    func testCodesAreStable() {
        XCTAssertEqual(AppError.recordingTooShort.code, "recording_too_short")
        XCTAssertEqual(AppError.microphoneNoInput.code, "microphone_no_input")
        XCTAssertEqual(AppError.recordingTooLong.code, "recording_too_long")
        XCTAssertEqual(AppError.invalidAPIKey.code, "invalid_api_key")
        XCTAssertEqual(AppError.insufficientQuota(detail: nil).code, "insufficient_quota")
        XCTAssertEqual(AppError.rateLimited(detail: nil).code, "rate_limited")
        XCTAssertEqual(AppError.inputMonitoringDenied.code, "input_monitoring_denied")
        XCTAssertEqual(AppError.emptyTranscript.code, "empty_transcript")
        XCTAssertEqual(AppError.modelUnavailable(detail: nil).code, "model_unavailable")
        XCTAssertEqual(AppError.insufficientDiskSpace.code, "insufficient_disk_space")
    }

    func testHUDMessagesStayShort() {
        let cases: [AppError] = [
            .recordingTooShort,
            .recordingTooLong,
            .insufficientDiskSpace,
            .invalidAPIKey,
            .microphoneDenied(underlying: nil),
            .microphoneNoInput,
            .networkFailure(underlying: nil),
            .inputMonitoringDenied,
            .rateLimited(detail: String(repeating: "x", count: 200)),
            .insufficientQuota(detail: String(repeating: "y", count: 200)),
            .transcriptionFailed(message: "long detail that should not appear in HUD"),
            .modelUnavailable(detail: String(repeating: "z", count: 200)),
        ]
        for error in cases {
            XCTAssertLessThanOrEqual(
                error.hudMessage.count,
                48,
                "HUD message too long for \(error.code): \(error.hudMessage)"
            )
        }
    }

    func testUserFacingMentionsSettingsForPermissions() {
        XCTAssertTrue(AppError.invalidAPIKey.userFacingMessage.localizedCaseInsensitiveContains("settings")
            || AppError.invalidAPIKey.userFacingMessage.localizedCaseInsensitiveContains("key"))
        XCTAssertTrue(AppError.microphoneDenied(underlying: nil).userFacingMessage.localizedCaseInsensitiveContains("settings"))
        XCTAssertTrue(AppError.inputMonitoringDenied.userFacingMessage.localizedCaseInsensitiveContains("settings"))
    }

    func testDiskSpaceMessageDoesNotBlameMicrophone() {
        let message = AppError.insufficientDiskSpace.userFacingMessage.lowercased()
        XCTAssertTrue(message.contains("disk") || message.contains("storage"))
        XCTAssertFalse(message.contains("microphone"))
        XCTAssertEqual(AppError.insufficientDiskSpace.hudMessage, "Disk almost full")
    }

    func testQuotaMessageMentionsBillingNotChatGPTPlus() {
        let message = AppError.insufficientQuota(detail: nil).userFacingMessage
        XCTAssertTrue(message.localizedCaseInsensitiveContains("billing") || message.localizedCaseInsensitiveContains("quota"))
        XCTAssertTrue(message.localizedCaseInsensitiveContains("chatgpt plus") == false
            || message.localizedCaseInsensitiveContains("not a chatgpt"))
    }
}
