import Foundation

/// Audio capture placeholder. When hooked up to AVFoundation, it will record mono audio to a temp file.
@MainActor
final class MockAudioCaptureService: AudioCaptureService {
    private var startTime: Date?
    private(set) var lastDurationSeconds: TimeInterval = 0
    private(set) var currentInputLevel: Float = 0
    var onInputLevel: ((Float) -> Void)?
    var onMicrophoneFallback: ((MicrophoneInputDevice) -> Void)?
    var onCaptureError: ((AppError) -> Void)?

    func startCapture() async throws {
        startTime = Date()
        currentInputLevel = 0
        onInputLevel?(0)
    }

    func stopCaptureAndGetTempFile() async throws -> URL {
        guard let startTime else {
            throw AppError.unknown(underlying: NSError(domain: "MockAudioCaptureService", code: 1))
        }

        let duration = Date().timeIntervalSince(startTime)
        lastDurationSeconds = duration
        onInputLevel?(0)
        currentInputLevel = 0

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

    func discardCapture() {
        startTime = nil
        lastDurationSeconds = 0
        currentInputLevel = 0
        onInputLevel?(0)
    }
}

