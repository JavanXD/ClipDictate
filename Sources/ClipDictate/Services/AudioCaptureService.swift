import Foundation

protocol AudioCaptureService: AnyObject {
    var lastDurationSeconds: TimeInterval { get }

    func startCapture() async throws
    func stopCaptureAndGetTempFile() async throws -> URL
}

