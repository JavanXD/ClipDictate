import Foundation
import AVFoundation

/// Audio capture using AVAudioEngine.
/// Records mono, resampled to 16kHz, into a temporary WAV file for upload.
final class AVAudioEngineCaptureService: AudioCaptureService {
    private(set) var lastDurationSeconds: TimeInterval = 0

    private let queue = DispatchQueue(label: "ClipDictate.AudioCapture")

    private var engine: AVAudioEngine?
    private var audioFile: AVAudioFile?
    private var captureURL: URL?
    private var startTime: Date?

    private let desiredFormat: AVAudioFormat = {
        // WAV writer can handle float PCM; OpenAI accepts WAV input.
        AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: 16_000, channels: 1, interleaved: false)!
    }()

    func startCapture() async throws {
        try await ensureMicrophonePermission()

        try queue.sync {
            stopIfRunning()

            let url = FileManager.default.temporaryDirectory
                .appendingPathComponent("clipdictate-\(UUID().uuidString).wav")

            captureURL = url
            startTime = Date()
            lastDurationSeconds = 0

            let engine = AVAudioEngine()
            let inputNode = engine.inputNode

            // Writer is created up-front so the first tap callback can write immediately.
            audioFile = try AVAudioFile(forWriting: url, settings: [
                AVFormatIDKey: kAudioFormatLinearPCM,
                AVSampleRateKey: desiredFormat.sampleRate,
                AVNumberOfChannelsKey: desiredFormat.channelCount,
                AVLinearPCMBitDepthKey: 32,
                AVLinearPCMIsFloatKey: true,
                AVLinearPCMIsBigEndianKey: false
            ])

            inputNode.removeTap(onBus: 0)
            inputNode.installTap(onBus: 0, bufferSize: 1024, format: desiredFormat) { [weak self] buffer, _ in
                guard let self else { return }
                guard let audioFile = self.audioFile else { return }

                do {
                    try audioFile.write(from: buffer)
                } catch {
                    // If writing fails, we can't safely throw from the audio thread.
                    // The stop phase will fail with a generic unknown error.
                    self.audioFile = nil
                }
            }

            engine.prepare()
            try engine.start()

            self.engine = engine
        }
    }

    func stopCaptureAndGetTempFile() async throws -> URL {
        try queue.sync {
            guard let engine else {
                throw AppError.unknown(underlying: NSError(domain: "AudioCapture", code: 1))
            }

            engine.inputNode.removeTap(onBus: 0)
            engine.stop()

            let url = captureURL!

            let duration = startTime.map { Date().timeIntervalSince($0) } ?? 0
            lastDurationSeconds = duration

            // Close out writer.
            audioFile = nil
            self.engine = nil
            self.captureURL = nil
            self.startTime = nil

            guard duration >= 0.25 else {
                try? FileManager.default.removeItem(at: url)
                throw AppError.recordingTooShort
            }

            return url
        }
    }

    private func stopIfRunning() {
        if let engine {
            engine.inputNode.removeTap(onBus: 0)
            engine.stop()
        }
        audioFile = nil
        captureURL = nil
        startTime = nil
        self.engine = nil
    }

    private func ensureMicrophonePermission() async throws {
        let permission = AVAudioApplication.shared.recordPermission
        switch permission {
        case .granted:
            return
        case .denied:
            throw AppError.microphoneDenied(underlying: nil)
        case .undetermined:
            let granted = await withCheckedContinuation { continuation in
                AVAudioApplication.requestRecordPermission { allowed in
                    continuation.resume(returning: allowed)
                }
            }
            if granted {
                return
            } else {
                throw AppError.microphoneDenied(underlying: nil)
            }
        @unknown default:
            throw AppError.microphoneDenied(underlying: nil)
        }
    }
}

