import Foundation
import AVFoundation

/// Audio capture using AVAudioRecorder for robust local file generation.
///
/// Output policy (V1):
/// - Mono channel
/// - Prefer AAC `.m4a` at 24 kHz / 64 kbps for small uploads
/// - Fall back to 44.1 kHz AAC, then 24 kHz PCM WAV if a profile is rejected
@MainActor
final class AVAudioEngineCaptureService: AudioCaptureService {
    private(set) var lastDurationSeconds: TimeInterval = 0
    var onInputLevel: ((Float) -> Void)?

    private var recorder: AVAudioRecorder?
    private var captureURL: URL?
    private var startTime: Date?
    private var permissionGrantedCache: Bool?
    private var meteringTask: Task<Void, Never>?
    private var smoothedLevel: Float = 0

    func startCapture() async throws {
        try await ensureMicrophonePermission()
        discardCapture()

        startTime = Date()
        lastDurationSeconds = 0
        smoothedLevel = 0

        struct Profile {
            let ext: String
            let settings: [String: Any]
        }

        let profiles: [Profile] = [
            .init(ext: "m4a", settings: [
                AVFormatIDKey: kAudioFormatMPEG4AAC,
                AVSampleRateKey: 24_000,
                AVNumberOfChannelsKey: 1,
                AVEncoderBitRateKey: 64_000,
                AVEncoderAudioQualityKey: AVAudioQuality.medium.rawValue
            ]),
            .init(ext: "m4a", settings: [
                AVFormatIDKey: kAudioFormatMPEG4AAC,
                AVSampleRateKey: 44_100,
                AVNumberOfChannelsKey: 1,
                AVEncoderBitRateKey: 64_000,
                AVEncoderAudioQualityKey: AVAudioQuality.medium.rawValue
            ]),
            .init(ext: "wav", settings: [
                AVFormatIDKey: kAudioFormatLinearPCM,
                AVSampleRateKey: 24_000,
                AVNumberOfChannelsKey: 1,
                AVLinearPCMBitDepthKey: 16,
                AVLinearPCMIsFloatKey: false,
                AVLinearPCMIsBigEndianKey: false,
                AVLinearPCMIsNonInterleaved: false
            ])
        ]

        var lastError: Error?
        for profile in profiles {
            let url = FileManager.default.temporaryDirectory
                .appendingPathComponent("clipdictate-\(UUID().uuidString).\(profile.ext)")
            do {
                captureURL = url
                self.recorder = try Self.makeAndStartRecorder(url: url, settings: profile.settings)
                AppLogger.info("audio_recorder_started ext=\(profile.ext)")
                startMetering()
                return
            } catch {
                if DiskSpace.isOutOfSpace(error) {
                    lastError = AppError.insufficientDiskSpace
                    try? FileManager.default.removeItem(at: url)
                    captureURL = nil
                    recorder = nil
                    break
                }
                lastError = error
                try? FileManager.default.removeItem(at: url)
                captureURL = nil
                recorder = nil
            }
        }

        startTime = nil
        if let lastError {
            throw DiskSpace.mapCaptureError(lastError)
        }
        throw AppError.transcriptionFailed(message: "Failed to start microphone recording.")
    }

    func stopCaptureAndGetTempFile() async throws -> URL {
        stopMetering()
        var resolvedRecorder = recorder
        if resolvedRecorder == nil {
            for _ in 0..<6 {
                try? await Task.sleep(nanoseconds: 30_000_000)
                if Task.isCancelled {
                    discardCapture()
                    throw CancellationError()
                }
                if let ready = recorder {
                    resolvedRecorder = ready
                    break
                }
            }
        }

        guard let recorder = resolvedRecorder else {
            discardCapture()
            throw AppError.recordingTooShort
        }

        guard let url = captureURL else {
            recorder.stop()
            self.recorder = nil
            startTime = nil
            throw AppError.recordingTooShort
        }

        recorder.stop()

        let fileBasedDuration = Self.measuredAudioDuration(url: url)
        lastDurationSeconds = fileBasedDuration
        let fileByteSize = Self.fileSizeBytes(url: url)

        self.recorder = nil
        self.captureURL = nil
        self.startTime = nil

        guard fileBasedDuration >= 0.25, fileByteSize >= 1024 else {
            try? FileManager.default.removeItem(at: url)
            throw AppError.recordingTooShort
        }

        AppLogger.info("audio_captured duration_s=\(String(format: "%.3f", fileBasedDuration)) bytes=\(fileByteSize)")
        return url
    }

    func discardCapture() {
        stopMetering()
        let url = captureURL
        if let recorder {
            recorder.stop()
        }
        self.recorder = nil
        captureURL = nil
        startTime = nil
        lastDurationSeconds = 0
        smoothedLevel = 0
        if let url {
            try? FileManager.default.removeItem(at: url)
        }
    }

    private func startMetering() {
        stopMetering()
        meteringTask = Task { @MainActor [weak self] in
            while !Task.isCancelled {
                guard let self, let recorder = self.recorder else { break }
                recorder.updateMeters()
                let power = recorder.averagePower(forChannel: 0)
                let raw = Self.normalizedLevel(fromDecibels: power)
                // Faster attack, slower release so quiet speech still reads as “active”.
                if raw > self.smoothedLevel {
                    self.smoothedLevel = self.smoothedLevel * 0.35 + raw * 0.65
                } else {
                    self.smoothedLevel = self.smoothedLevel * 0.82 + raw * 0.18
                }
                self.onInputLevel?(self.smoothedLevel)
                do {
                    try await Task.sleep(nanoseconds: 50_000_000) // 20 Hz
                } catch {
                    break
                }
            }
            self?.onInputLevel?(0)
        }
    }

    private func stopMetering() {
        meteringTask?.cancel()
        meteringTask = nil
        smoothedLevel = 0
        onInputLevel?(0)
    }

    /// Maps typical mic dBFS (~-50…0) into a 0…1 UI level.
    private static func normalizedLevel(fromDecibels power: Float) -> Float {
        let minDb: Float = -50
        let maxDb: Float = 0
        let clamped = min(max(power, minDb), maxDb)
        return (clamped - minDb) / (maxDb - minDb)
    }

    private func ensureMicrophonePermission() async throws {
        if permissionGrantedCache == true {
            return
        }

        let permission = AVAudioApplication.shared.recordPermission
        switch permission {
        case .granted:
            permissionGrantedCache = true
            return
        case .denied:
            permissionGrantedCache = false
            throw AppError.microphoneDenied(underlying: nil)
        case .undetermined:
            let granted = await withCheckedContinuation { (continuation: CheckedContinuation<Bool, Never>) in
                AVAudioApplication.requestRecordPermission { allowed in
                    continuation.resume(returning: allowed)
                }
            }
            permissionGrantedCache = granted
            if granted {
                return
            } else {
                throw AppError.microphoneDenied(underlying: nil)
            }
        @unknown default:
            throw AppError.microphoneDenied(underlying: nil)
        }
    }

    private static func measuredAudioDuration(url: URL) -> TimeInterval {
        guard let file = try? AVAudioFile(forReading: url) else { return 0 }
        let frames = file.length
        let sampleRate = file.processingFormat.sampleRate
        guard frames > 0, sampleRate > 0 else { return 0 }
        return TimeInterval(Double(frames) / sampleRate)
    }

    private static func fileSizeBytes(url: URL) -> Int64 {
        guard let attrs = try? FileManager.default.attributesOfItem(atPath: url.path),
              let size = attrs[.size] as? NSNumber else {
            return 0
        }
        return size.int64Value
    }

    private static func makeAndStartRecorder(url: URL, settings: [String: Any]) throws -> AVAudioRecorder {
        let recorder: AVAudioRecorder
        do {
            recorder = try AVAudioRecorder(url: url, settings: settings)
        } catch {
            throw DiskSpace.mapCaptureError(error)
        }
        recorder.isMeteringEnabled = true
        recorder.prepareToRecord()
        guard recorder.record() else {
            // `record()` returns false for several hardware/format failures; check disk too.
            if DiskSpace.currentLevel() == .critical {
                throw AppError.insufficientDiskSpace
            }
            throw AppError.transcriptionFailed(message: "Failed to start microphone recording.")
        }
        return recorder
    }
}
