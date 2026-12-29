import Foundation

@MainActor
protocol AudioCaptureService: AnyObject {
    var lastDurationSeconds: TimeInterval { get }
    var currentInputLevel: Float { get }

    /// Normalized mic input level `0...1` while capturing (MainActor). Cleared/stopped on stop/discard.
    var onInputLevel: ((Float) -> Void)? { get set }
    var onMicrophoneFallback: ((MicrophoneInputDevice) -> Void)? { get set }
    var onCaptureError: ((AppError) -> Void)? { get set }

    func startCapture() async throws
    func stopCaptureAndGetTempFile() async throws -> URL
    /// Stops capture and deletes any temp file without returning audio (sleep/cancel).
    func discardCapture()
}
