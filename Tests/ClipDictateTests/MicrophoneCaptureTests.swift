import AVFoundation
import XCTest
@testable import ClipDictate

@MainActor
final class MicrophoneCaptureTests: XCTestCase {
    private let bluetooth = MicrophoneInputDevice(uid: "bluetooth", name: "Headphones", isBuiltIn: false)
    private let builtIn = MicrophoneInputDevice(uid: "built-in", name: "MacBook Microphone", isBuiltIn: true)

    func testInputWithoutFramesFallsBackBeforeStartReturns() async throws {
        var sessions: [TestRecordingSession] = []
        let capture = makeCapture { url, uid in
            let session = TestRecordingSession(url: url, emitsFrames: uid != "bluetooth")
            sessions.append(session)
            return session
        }
        var fallbackUID: String?
        capture.onMicrophoneFallback = { fallbackUID = $0.uid }
        defer { capture.discardCapture() }

        try await capture.startCapture()

        XCTAssertEqual(sessions.count, 2)
        XCTAssertTrue(sessions[0].stopped)
        XCTAssertEqual(fallbackUID, builtIn.uid)
        let url = try await capture.stopCaptureAndGetTempFile()
        defer { try? FileManager.default.removeItem(at: url) }
        let file = try AVAudioFile(forReading: url)
        XCTAssertGreaterThan(file.length, 0)
        XCTAssertEqual(file.processingFormat.sampleRate, 24_000)
    }

    func testSilentBluetoothSwitchesWhileTheSameHoldIsActive() async throws {
        let fallback = expectation(description: "switches without releasing the hotkey")
        var sessions: [TestRecordingSession] = []
        let capture = makeCapture { url, uid in
            let session = TestRecordingSession(url: url, amplitude: uid == "bluetooth" ? 0 : 8_000)
            sessions.append(session)
            return session
        }
        capture.onMicrophoneFallback = { _ in fallback.fulfill() }
        defer { capture.discardCapture() }

        try await capture.startCapture()
        await fulfillment(of: [fallback], timeout: 4)

        XCTAssertEqual(sessions.count, 2)
        XCTAssertTrue(sessions[0].stopped)
        XCTAssertEqual(capture.activeInputDeviceName, builtIn.name)
        let url = try await capture.stopCaptureAndGetTempFile()
        defer { try? FileManager.default.removeItem(at: url) }
        XCTAssertGreaterThan(capture.lastDurationSeconds, 0.25)
    }

    func testShortSilentTapIsNotMisreportedAsBrokenMicrophone() async throws {
        let capture = makeCapture { url, _ in
            TestRecordingSession(url: url, amplitude: 0, framesPerBuffer: 240)
        }
        defer { capture.discardCapture() }
        try await capture.startCapture()

        do {
            _ = try await capture.stopCaptureAndGetTempFile()
            XCTFail("expected short-tap rejection")
        } catch let error as AppError {
            XCTAssertEqual(error.code, AppError.recordingTooShort.code)
        }
    }

    func testSilentBuiltInReportsFailureBeforeTheHotkeyIsReleased() async throws {
        let failure = expectation(description: "silent input is reported during recording")
        let capture = AVAudioEngineCaptureService(
            devices: { [self.builtIn] },
            defaultInputDeviceUID: { self.builtIn.uid },
            makeSession: { url, _ in TestRecordingSession(url: url, amplitude: 0) },
            requestPermission: {}
        )
        capture.onCaptureError = { error in
            XCTAssertEqual(error.code, AppError.microphoneNoInput.code)
            failure.fulfill()
        }
        defer { capture.discardCapture() }

        try await capture.startCapture()
        await fulfillment(of: [failure], timeout: 4)
    }

    func testDiskFailureDoesNotTryAnotherMicrophone() async throws {
        var attempts = 0
        let capture = makeCapture { url, _ in
            attempts += 1
            let session = TestRecordingSession(url: url)
            session.startError = AppError.insufficientDiskSpace
            return session
        }
        defer { capture.discardCapture() }
        do {
            try await capture.startCapture()
            XCTFail("expected disk error")
        } catch let error as AppError {
            XCTAssertEqual(error.code, AppError.insufficientDiskSpace.code)
        }
        XCTAssertEqual(attempts, 1)
    }

    func testDiscardDuringStartCannotResumeOrFallback() async throws {
        var sessions: [TestRecordingSession] = []
        let capture = makeCapture { url, _ in
            let session = TestRecordingSession(url: url)
            session.startDelay = 100_000_000
            sessions.append(session)
            return session
        }
        let start = Task { try await capture.startCapture() }
        try await Task.sleep(nanoseconds: 20_000_000)
        capture.discardCapture()
        do {
            try await start.value
            XCTFail("expected superseded start to cancel")
        } catch is CancellationError {
            // Superseded capture must not start another device.
        }
        XCTAssertEqual(sessions.count, 1)
        XCTAssertTrue(sessions[0].stopped)
    }

    private func makeCapture(
        makeSession: @escaping (URL, String) -> MicrophoneRecordingSession
    ) -> AVAudioEngineCaptureService {
        AVAudioEngineCaptureService(
            devices: { [self.bluetooth, self.builtIn] },
            defaultInputDeviceUID: { self.bluetooth.uid },
            makeSession: makeSession,
            requestPermission: {}
        )
    }
}

final class MicrophonePCMFileWriterTests: XCTestCase {
    func testQuietSpeechRoundTripsAsMono24kPCM() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("\(UUID().uuidString).wav")
        defer { try? FileManager.default.removeItem(at: url) }
        let writer = MicrophonePCMFileWriter(url: url)
        writer.append(try pcmBuffer(amplitude: 4, frames: 24_000))
        writer.close()

        XCTAssertNil(writer.status.error)
        XCTAssertTrue(writer.status.hasSignal)
        XCTAssertGreaterThan(writer.status.inputLevel, 0)
        let file = try AVAudioFile(forReading: url)
        XCTAssertEqual(file.length, 24_000)
        XCTAssertEqual(file.processingFormat.channelCount, 1)
        XCTAssertEqual(file.processingFormat.sampleRate, 24_000)
        let decoded = try XCTUnwrap(AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: 24_000))
        try file.read(into: decoded)
        XCTAssertEqual(try XCTUnwrap(decoded.floatChannelData)[0][0], Float(4) / 32_768, accuracy: 0.00001)
    }

    func testUnexpectedNative16kOr48kBuffersReturnErrorsRatherThanInstallingAnInvalidTap() throws {
        for sampleRate: Double in [16_000, 48_000] {
            let url = FileManager.default.temporaryDirectory.appendingPathComponent("\(UUID().uuidString).wav")
            defer { try? FileManager.default.removeItem(at: url) }
            let writer = MicrophonePCMFileWriter(url: url)
            writer.append(try pcmBuffer(amplitude: 1_000, frames: 1_024, sampleRate: sampleRate))
            writer.close()
            XCTAssertNotNil(writer.status.error)
            XCTAssertEqual(writer.status.frameCount, 0)
        }
    }
}

private final class TestRecordingSession: MicrophoneRecordingSession {
    private let writer: MicrophonePCMFileWriter
    private let emitsFrames: Bool
    private let amplitude: Int16
    private let framesPerBuffer: AVAudioFrameCount
    var startError: Error?
    var startDelay: UInt64 = 0
    private(set) var stopped = false

    init(url: URL, emitsFrames: Bool = true, amplitude: Int16 = 8_000, framesPerBuffer: AVAudioFrameCount = 12_000) {
        self.writer = MicrophonePCMFileWriter(url: url)
        self.emitsFrames = emitsFrames
        self.amplitude = amplitude
        self.framesPerBuffer = framesPerBuffer
    }

    var status: MicrophoneRecordingStatus {
        if emitsFrames, !stopped {
            do {
                writer.append(try pcmBuffer(amplitude: amplitude, frames: framesPerBuffer))
            } catch {
                writer.recordError(error)
            }
        }
        return writer.status
    }

    func start() async throws {
        if startDelay > 0 { try await Task.sleep(nanoseconds: startDelay) }
        if let startError { throw startError }
    }

    func stop() {
        stopped = true
        writer.close()
    }
}

private func pcmBuffer(amplitude: Int16, frames: AVAudioFrameCount, sampleRate: Double = 24_000) throws -> AVAudioPCMBuffer {
    let format = try XCTUnwrap(AVAudioFormat(commonFormat: .pcmFormatInt16, sampleRate: sampleRate, channels: 1, interleaved: true))
    let buffer = try XCTUnwrap(AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frames))
    buffer.frameLength = frames
    let samples = try XCTUnwrap(buffer.int16ChannelData)[0]
    for frame in 0..<Int(frames) { samples[frame] = amplitude }
    return buffer
}
