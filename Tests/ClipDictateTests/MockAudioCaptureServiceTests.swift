import XCTest
@testable import ClipDictate

@MainActor
final class MockAudioCaptureServiceTests: XCTestCase {
    func testShortTapThrowsRecordingTooShort() async throws {
        let capture = MockAudioCaptureService()
        try await capture.startCapture()
        // Immediately stop — below 250ms threshold.
        do {
            _ = try await capture.stopCaptureAndGetTempFile()
            XCTFail("expected recordingTooShort")
        } catch let error as AppError {
            XCTAssertEqual(error.code, AppError.recordingTooShort.code)
        }
    }

    func testLongEnoughCaptureReturnsTempFile() async throws {
        let capture = MockAudioCaptureService()
        try await capture.startCapture()
        try await Task.sleep(nanoseconds: 300_000_000)
        let url = try await capture.stopCaptureAndGetTempFile()
        XCTAssertTrue(FileManager.default.fileExists(atPath: url.path))
        XCTAssertGreaterThanOrEqual(capture.lastDurationSeconds, 0.25)
        try? FileManager.default.removeItem(at: url)
    }

    func testDiscardClearsSession() async throws {
        let capture = MockAudioCaptureService()
        try await capture.startCapture()
        capture.discardCapture()
        do {
            _ = try await capture.stopCaptureAndGetTempFile()
            XCTFail("expected error after discard")
        } catch {
            // expected
        }
    }
}
