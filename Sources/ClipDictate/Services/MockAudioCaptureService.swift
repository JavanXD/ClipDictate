import Foundation

/// Audio capture placeholder. When hooked up to AVFoundation, it will record mono audio to a temp file.
final class MockAudioCaptureService: AudioCaptureService {
    private var startTime: Date?
    private(set) var lastDurationSeconds: TimeInterval = 0

    func startCapture() async throws {
        startTime = Date()
    }

    func stopCaptureAndGetTempFile() async throws -> URL {
        guard let startTime else {
            throw AppError.unknown(underlying: NSError(domain: "MockAudioCaptureService", code: 1))
        }

        let duration = Date().timeIntervalSince(startTime)
        lastDurationSeconds = duration

        // Reject accidental taps.
        guard duration >= 0.25 else {
            throw AppError.recordingTooShort
        }

        let tmpDir = FileManager.default.temporaryDirectory
        let url = tmpDir.appendingPathComponent("clipdictate-\(UUID().uuidString).m4a")

        // V1: temp file only needs to exist for the OpenAI multipart upload.
        // Real capture will write actual audio bytes.
        try Data().write(to: url, options: [.atomic])
        return url
    }
}

