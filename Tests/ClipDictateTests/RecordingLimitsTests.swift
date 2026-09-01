import XCTest
@testable import ClipDictate

final class RecordingLimitsTests: XCTestCase {
    func testMaxDurationIsTwoMinutesNotThirtySeconds() {
        XCTAssertEqual(RecordingLimits.maxDurationSeconds, 120)
        XCTAssertEqual(RecordingLimits.warningLeadSeconds, 15)
        XCTAssertEqual(RecordingLimits.countdownLeadSeconds, 3)
        XCTAssertGreaterThan(RecordingLimits.maxDurationSeconds, 30)
        XCTAssertLessThan(RecordingLimits.warningLeadSeconds, RecordingLimits.maxDurationSeconds)
        XCTAssertLessThan(RecordingLimits.countdownLeadSeconds, RecordingLimits.warningLeadSeconds)
    }

    func testApproachingLimitMessageMentionsMinutes() {
        XCTAssertTrue(RecordingLimits.approachingLimitHUDMessage.contains("2"))
        XCTAssertTrue(RecordingLimits.approachingLimitHUDMessage.lowercased().contains("min"))
    }

    func testCountdownMessagesAreClear() {
        XCTAssertEqual(RecordingLimits.countdownHUDMessage(secondsRemaining: 3), "3…")
        XCTAssertEqual(RecordingLimits.countdownHUDMessage(secondsRemaining: 2), "2…")
        XCTAssertEqual(RecordingLimits.countdownHUDMessage(secondsRemaining: 1), "1…")
    }

    func testDefaultPushToTalkIsGlobeFn() {
        XCTAssertEqual(
            AppSettings.default.pushToTalkShortcut,
            HotkeyShortcut.Preset.globeFnHold.rawValue
        )
    }

    func testUploadSizeGate() {
        XCTAssertEqual(OpenAITranscriptionClient.uploadError(forByteSize: 0)?.code, AppError.recordingTooShort.code)
        XCTAssertEqual(OpenAITranscriptionClient.uploadError(forByteSize: 512)?.code, AppError.recordingTooShort.code)
        XCTAssertNil(OpenAITranscriptionClient.uploadError(forByteSize: 1024))
        XCTAssertNil(OpenAITranscriptionClient.uploadError(forByteSize: 960_000)) // ~2 min AAC
        XCTAssertEqual(
            OpenAITranscriptionClient.uploadError(forByteSize: RecordingLimits.maxUploadBytes + 1)?.code,
            AppError.recordingTooLong.code
        )
    }
}
