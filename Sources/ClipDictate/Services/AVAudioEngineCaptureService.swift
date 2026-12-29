import AVFoundation
import Foundation

/// Uses an explicit capture device, without an engine tap tied to a changing hardware format.
@MainActor
final class AVAudioEngineCaptureService: AudioCaptureService {
    private(set) var lastDurationSeconds: TimeInterval = 0
    private(set) var currentInputLevel: Float = 0
    var onInputLevel: ((Float) -> Void)?
    var onMicrophoneFallback: ((MicrophoneInputDevice) -> Void)?
    var onCaptureError: ((AppError) -> Void)?

    private let inputDeviceUID: () -> String
    private let devices: () -> [MicrophoneInputDevice]
    private let defaultInputDeviceUID: () -> String?
    private let makeSession: (URL, String) -> MicrophoneRecordingSession
    private let requestPermission: () async throws -> Void
    private var recording: MicrophoneRecordingSession?
    private var captureURL: URL?
    private var monitorTask: Task<Void, Never>?
    private var generation: UInt64 = 0
    private var terminalError: AppError?
    private var didFallback = false
    private var activeDevice: MicrophoneInputDevice?
    private(set) var activeInputDeviceName: String?

    init(
        inputDeviceUID: @escaping () -> String = { "" },
        devices: @escaping () -> [MicrophoneInputDevice] = MicrophoneInputDeviceCatalog.availableDevices,
        defaultInputDeviceUID: @escaping () -> String? = MicrophoneInputDeviceCatalog.defaultInputDeviceUID,
        makeSession: @escaping (URL, String) -> MicrophoneRecordingSession = {
            AVCaptureMicrophoneRecordingSession(url: $0, deviceUID: $1)
        },
        requestPermission: @escaping () async throws -> Void = {
            try await AVAudioEngineCaptureService.ensureMicrophonePermission()
        }
    ) {
        self.inputDeviceUID = inputDeviceUID
        self.devices = devices
        self.defaultInputDeviceUID = defaultInputDeviceUID
        self.makeSession = makeSession
        self.requestPermission = requestPermission
    }

    func startCapture() async throws {
        discardCapture()
        let sessionGeneration = generation
        try await requestPermission()
        try checkGeneration(sessionGeneration)

        let available = devices()
        let requestedUID = inputDeviceUID()
        let preferredUID = requestedUID.isEmpty ? defaultInputDeviceUID() : requestedUID
        var candidates = available.filter { $0.uid == preferredUID }
        if let builtIn = available.first(where: \.isBuiltIn), !candidates.contains(builtIn) {
            candidates.append(builtIn)
        }
        guard !candidates.isEmpty else { throw AppError.microphoneNoInput }

        var lastError: Error = AppError.microphoneNoInput
        for device in candidates {
            do {
                try await start(device: device, generation: sessionGeneration)
                let fallback = device.uid != preferredUID
                didFallback = fallback
                if fallback { reportFallback(device) }
                startMonitoring(generation: sessionGeneration)
                return
            } catch {
                try checkGeneration(sessionGeneration)
                stopRecordingAndRemoveFile()
                if error is CancellationError { throw error }
                let appError = DiskSpace.mapCaptureError(error)
                if case .insufficientDiskSpace = appError { throw appError }
                AppLogger.error("microphone_start_failed built_in=\(device.isBuiltIn) error=\(String(describing: error))")
                lastError = error
            }
        }
        throw DiskSpace.mapCaptureError(lastError)
    }

    func stopCaptureAndGetTempFile() async throws -> URL {
        generation &+= 1
        monitorTask?.cancel()
        monitorTask = nil
        recording?.stop()
        let status = recording?.status ?? MicrophoneRecordingStatus()
        recording = nil
        currentInputLevel = 0
        onInputLevel?(0)
        lastDurationSeconds = Double(status.frameCount) / 24_000
        guard let url = captureURL else { throw terminalError ?? AppError.recordingTooShort }
        captureURL = nil
        if let error = terminalError ?? status.error.map(DiskSpace.mapCaptureError) {
            try? FileManager.default.removeItem(at: url)
            throw error
        }
        guard lastDurationSeconds >= 0.25 else {
            try? FileManager.default.removeItem(at: url)
            throw AppError.recordingTooShort
        }
        guard status.hasSignal else {
            try? FileManager.default.removeItem(at: url)
            throw AppError.microphoneNoInput
        }
        AppLogger.info("audio_captured duration_s=\(String(format: "%.3f", lastDurationSeconds)) format=wav")
        return url
    }

    func discardCapture() {
        generation &+= 1
        monitorTask?.cancel()
        monitorTask = nil
        stopRecordingAndRemoveFile()
        terminalError = nil
        didFallback = false
        activeDevice = nil
        activeInputDeviceName = nil
        lastDurationSeconds = 0
        currentInputLevel = 0
        onInputLevel?(0)
    }

    private func start(device: MicrophoneInputDevice, generation: UInt64) async throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("clipdictate-\(UUID().uuidString).wav")
        let candidate = makeSession(url, device.uid)
        captureURL = url
        recording = candidate
        try await candidate.start()
        try checkGeneration(generation)
        // startRunning alone does not establish that the device actually delivers audio.
        for _ in 0..<24 {
            let status = candidate.status
            if let error = status.error { throw error }
            if status.frameCount > 0 {
                activeDevice = device
                activeInputDeviceName = device.name
                AppLogger.info("microphone_capture_started built_in=\(device.isBuiltIn)")
                return
            }
            try await Task.sleep(nanoseconds: 50_000_000)
            try checkGeneration(generation)
        }
        throw AppError.microphoneNoInput
    }

    private func startMonitoring(generation: UInt64) {
        monitorTask = Task { @MainActor [weak self] in
            var checksWithoutSignal = 0
            var stalledChecks = 0
            var lastFrameCount: Int64 = 0
            while !Task.isCancelled {
                do {
                    try await Task.sleep(nanoseconds: 100_000_000)
                    guard let self else { return }
                    try self.checkGeneration(generation)
                    guard let recording = self.recording else { return }
                    let status = recording.status
                    self.currentInputLevel = status.inputLevel
                    self.onInputLevel?(status.inputLevel)
                    stalledChecks = status.frameCount == lastFrameCount ? stalledChecks + 1 : 0
                    lastFrameCount = status.frameCount
                    checksWithoutSignal = status.hasSignal ? 0 : checksWithoutSignal + 1
                    guard status.error != nil || stalledChecks >= 10 || checksWithoutSignal >= 20 else { continue }

                    if !status.hasSignal, !self.didFallback, self.activeDevice?.isBuiltIn != true,
                       let builtIn = self.devices().first(where: \.isBuiltIn),
                       status.error.map({ DiskSpace.mapCaptureError($0).code }) != AppError.insufficientDiskSpace.code {
                        self.didFallback = true
                        self.stopRecordingAndRemoveFile()
                        try await self.start(device: builtIn, generation: generation)
                        self.reportFallback(builtIn)
                        checksWithoutSignal = 0
                        stalledChecks = 0
                        lastFrameCount = 0
                    } else {
                        let error = status.error.map(DiskSpace.mapCaptureError) ?? AppError.microphoneNoInput
                        self.terminalError = error
                        self.onCaptureError?(error)
                        return
                    }
                } catch is CancellationError {
                    return
                } catch {
                    guard let self, self.generation == generation else { return }
                    let appError = DiskSpace.mapCaptureError(error)
                    self.terminalError = appError
                    self.onCaptureError?(appError)
                    return
                }
            }
        }
    }

    private func reportFallback(_ device: MicrophoneInputDevice) {
        AppLogger.info("microphone_fallback built_in=\(device.isBuiltIn)")
        onMicrophoneFallback?(device)
    }

    private func stopRecordingAndRemoveFile() {
        recording?.stop()
        recording = nil
        if let captureURL { try? FileManager.default.removeItem(at: captureURL) }
        captureURL = nil
    }

    private func checkGeneration(_ expected: UInt64) throws {
        guard expected == generation, !Task.isCancelled else { throw CancellationError() }
    }

    private static func ensureMicrophonePermission() async throws {
        switch AVAudioApplication.shared.recordPermission {
        case .granted:
            return
        case .undetermined:
            let granted = await withCheckedContinuation { continuation in
                AVAudioApplication.requestRecordPermission { continuation.resume(returning: $0) }
            }
            guard granted else { throw AppError.microphoneDenied(underlying: nil) }
        default:
            throw AppError.microphoneDenied(underlying: nil)
        }
    }
}
