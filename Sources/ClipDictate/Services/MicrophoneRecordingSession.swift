import AVFoundation
import CoreMedia
import Foundation

struct MicrophoneRecordingStatus {
    var frameCount: Int64 = 0
    var peakAmplitude: Float = 0
    var inputLevel: Float = 0
    var error: Error?

    var hasSignal: Bool { peakAmplitude > 0.0001 }
}

protocol MicrophoneRecordingSession: AnyObject {
    var status: MicrophoneRecordingStatus { get }
    func start() async throws
    func stop()
}

/// Session and sample queues are separate so stopRunning can drain capture callbacks safely.
final class AVCaptureMicrophoneRecordingSession: NSObject, MicrophoneRecordingSession,
    AVCaptureAudioDataOutputSampleBufferDelegate, @unchecked Sendable {
    private let deviceUID: String
    private let session = AVCaptureSession()
    private let sessionQueue = DispatchQueue(label: "ClipDictate.AudioSession")
    private let sampleQueue = DispatchQueue(label: "ClipDictate.AudioSamples")
    private let writer: MicrophonePCMFileWriter
    private var runtimeErrorObserver: NSObjectProtocol?

    init(url: URL, deviceUID: String) {
        self.deviceUID = deviceUID
        self.writer = MicrophonePCMFileWriter(url: url)
        super.init()
    }

    var status: MicrophoneRecordingStatus { writer.status }

    func start() async throws {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            sessionQueue.async {
                do {
                    guard let device = AVCaptureDevice(uniqueID: self.deviceUID) else {
                        throw AppError.transcriptionFailed(message: "The selected microphone is unavailable.".loc)
                    }
                    let input = try AVCaptureDeviceInput(device: device)
                    let output = AVCaptureAudioDataOutput()
                    output.audioSettings = MicrophonePCMFileWriter.settings
                    output.setSampleBufferDelegate(self, queue: self.sampleQueue)

                    self.session.beginConfiguration()
                    guard self.session.canAddInput(input) else {
                        self.session.commitConfiguration()
                        throw AppError.transcriptionFailed(message: "The selected microphone is unavailable.".loc)
                    }
                    self.session.addInput(input)
                    guard self.session.canAddOutput(output) else {
                        self.session.commitConfiguration()
                        throw AppError.transcriptionFailed(message: "Could not prepare microphone audio.".loc)
                    }
                    self.session.addOutput(output)
                    self.session.commitConfiguration()

                    let writer = self.writer
                    self.runtimeErrorObserver = NotificationCenter.default.addObserver(
                        forName: .AVCaptureSessionRuntimeError,
                        object: self.session,
                        queue: nil
                    ) { notification in
                        let error = notification.userInfo?[AVCaptureSessionErrorKey] as? Error
                            ?? AppError.transcriptionFailed(message: "Microphone recording stopped unexpectedly.".loc)
                        writer.recordError(error)
                    }
                    self.session.startRunning()
                    guard self.session.isRunning else {
                        throw self.writer.status.error ?? AppError.microphoneNoInput
                    }
                    continuation.resume()
                } catch {
                    continuation.resume(throwing: error)
                }
            }
        }
    }

    func stop() {
        sessionQueue.sync {
            session.stopRunning()
            if let runtimeErrorObserver {
                NotificationCenter.default.removeObserver(runtimeErrorObserver)
                self.runtimeErrorObserver = nil
            }
        }
        sampleQueue.sync { writer.close() }
    }

    func captureOutput(
        _ output: AVCaptureOutput,
        didOutput sampleBuffer: CMSampleBuffer,
        from connection: AVCaptureConnection
    ) {
        guard let description = CMSampleBufferGetFormatDescription(sampleBuffer) else {
            writer.recordError(AppError.transcriptionFailed(message: "Could not read microphone audio.".loc))
            return
        }
        let frameCount = CMSampleBufferGetNumSamples(sampleBuffer)
        let format = AVAudioFormat(cmAudioFormatDescription: description)
        guard frameCount > 0, frameCount <= Int(Int32.max),
              let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(frameCount)) else {
            writer.recordError(AppError.transcriptionFailed(message: "Could not read microphone audio.".loc))
            return
        }
        buffer.frameLength = AVAudioFrameCount(frameCount)
        let result = CMSampleBufferCopyPCMDataIntoAudioBufferList(
            sampleBuffer,
            at: 0,
            frameCount: Int32(frameCount),
            into: buffer.mutableAudioBufferList
        )
        guard result == noErr else {
            writer.recordError(NSError(domain: NSOSStatusErrorDomain, code: Int(result)))
            return
        }
        writer.append(buffer)
    }
}

/// The capture output resamples device-native audio before delivering fixed-format PCM.
final class MicrophonePCMFileWriter: @unchecked Sendable {
    static let settings: [String: Any] = [
        AVFormatIDKey: kAudioFormatLinearPCM,
        AVSampleRateKey: 24_000,
        AVNumberOfChannelsKey: 1,
        AVLinearPCMBitDepthKey: 16,
        AVLinearPCMIsFloatKey: false,
        AVLinearPCMIsBigEndianKey: false,
        AVLinearPCMIsNonInterleaved: false
    ]

    private let url: URL
    private let lock = NSLock()
    private var file: AVAudioFile?
    private var snapshot = MicrophoneRecordingStatus()
    private var closed = false

    init(url: URL) { self.url = url }

    var status: MicrophoneRecordingStatus {
        lock.lock()
        defer { lock.unlock() }
        return snapshot
    }

    func append(_ buffer: AVAudioPCMBuffer) {
        lock.lock()
        defer { lock.unlock() }
        guard !closed, snapshot.error == nil, buffer.frameLength > 0 else { return }
        guard buffer.format.sampleRate == 24_000, buffer.format.channelCount == 1,
              buffer.format.commonFormat == .pcmFormatInt16,
              let samples = buffer.int16ChannelData?[0] else {
            snapshot.error = AppError.transcriptionFailed(message: "The microphone returned an unsupported audio format.".loc)
            return
        }
        do {
            if file == nil {
                file = try AVAudioFile(
                    forWriting: url,
                    settings: Self.settings,
                    commonFormat: .pcmFormatInt16,
                    interleaved: buffer.format.isInterleaved
                )
            }
            try file?.write(from: buffer)
            var peak: Float = 0
            for frame in 0..<Int(buffer.frameLength) {
                peak = max(peak, abs(Float(samples[frame])) / 32_768)
            }
            snapshot.frameCount += Int64(buffer.frameLength)
            snapshot.peakAmplitude = max(snapshot.peakAmplitude, peak)
            snapshot.inputLevel = peak > 0 ? min(max((20 * log10(peak) + 80) / 80, 0), 1) : 0
        } catch {
            snapshot.error = DiskSpace.mapCaptureError(error)
        }
    }

    func recordError(_ error: Error) {
        lock.lock()
        defer { lock.unlock() }
        if snapshot.error == nil { snapshot.error = error }
    }

    func close() {
        lock.lock()
        defer { lock.unlock() }
        closed = true
        file = nil
    }
}
