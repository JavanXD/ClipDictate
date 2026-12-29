import Foundation
import XCTest
@testable import ClipDictate

@MainActor
final class AppModelWorkflowTests: XCTestCase {
    private var tempDir: URL!
    private var settingsSuiteName: String!

    override func setUp() async throws {
        tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("clipdictate-workflow-tests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
        settingsSuiteName = "ClipDictate.WorkflowTests.\(UUID().uuidString)"
    }

    override func tearDown() async throws {
        if let settingsSuiteName {
            UserDefaults().removePersistentDomain(forName: settingsSuiteName)
        }
        if let tempDir {
            try? FileManager.default.removeItem(at: tempDir)
        }
    }

    func testMissingAPIKeyPreflightGoesToError() async {
        let harness = makeHarness(apiKeyReference: "")
        await harness.model.handleManualPressed()

        guard case .error(let error) = harness.model.state else {
            return XCTFail("expected error, got \(harness.model.state)")
        }
        XCTAssertEqual(error.code, AppError.invalidAPIKey.code)
        XCTAssertEqual(harness.capture.startCount, 0)
    }

    func testHistoryCopyKeepsDistinctOriginalAndEditedTextAvailable() {
        let harness = makeHarness()
        let job = TranscriptJob(
            audioDuration: nil, sourceLanguage: nil, status: .copied, modelUsed: nil,
            rawTranscript: " Original text \n", cleanedTranscript: " Edited text \n", errorMessage: nil
        )

        harness.model.copyJob(job, preferCleaned: true)
        XCTAssertEqual(harness.clipboard.lastCopied, "Edited text")
        harness.model.copyJob(job, preferCleaned: false)
        XCTAssertEqual(harness.clipboard.lastCopied, "Original text")
    }

    func testHistoryCopyOfIdenticalVariantsStillCopiesTheText() {
        let harness = makeHarness()
        let job = TranscriptJob(
            audioDuration: nil, sourceLanguage: nil, status: .copied, modelUsed: nil,
            rawTranscript: " Same text\n", cleanedTranscript: "Same text ", errorMessage: nil
        )

        XCTAssertFalse(job.hasDistinctRawTranscript)
        harness.model.copyJob(job, preferCleaned: true)
        XCTAssertEqual(harness.clipboard.lastCopied, "Same text")
    }

    func testHistoryCopySkipsBlankVariantsAndCanStillCopyErrors() {
        let harness = makeHarness()
        var job = TranscriptJob(
            audioDuration: nil, sourceLanguage: nil, status: .error, modelUsed: nil,
            rawTranscript: " Original text\n", cleanedTranscript: " \n", errorMessage: "Capture failed"
        )

        harness.model.copyJob(job, preferCleaned: true)
        XCTAssertEqual(harness.clipboard.lastCopied, "Original text")

        job.rawTranscript = "\t"
        harness.model.copyJob(job, preferCleaned: true)
        XCTAssertEqual(harness.clipboard.lastCopied, "Capture failed")
        harness.model.copyJob(job, preferCleaned: false)
        XCTAssertEqual(harness.clipboard.lastCopied, "Capture failed")
    }

    func testShortTapRecordingTooShortGoesToError() async {
        let harness = makeHarness()
        harness.capture.minimumDurationSeconds = 0.25

        await harness.model.handleManualPressed()
        guard case .recording = harness.model.state else {
            return XCTFail("expected recording, got \(String(describing: harness.model.state))")
        }

        await harness.model.handleManualReleased()

        guard case .error(let error) = harness.model.state else {
            return XCTFail("expected error, got \(String(describing: harness.model.state))")
        }
        XCTAssertEqual(error.code, AppError.recordingTooShort.code)
        XCTAssertEqual(harness.transcription.transcribeCount, 0)
    }

    func testMissingMicrophoneInputDoesNotStartTranscription() async {
        let harness = makeHarness()
        harness.capture.stopError = AppError.microphoneNoInput

        await harness.model.handleManualPressed()
        try? await Task.sleep(nanoseconds: 300_000_000)
        await harness.model.handleManualReleased()

        guard case .error(let error) = harness.model.state else {
            return XCTFail("expected microphone input error, got \(String(describing: harness.model.state))")
        }
        XCTAssertEqual(error.code, AppError.microphoneNoInput.code)
        XCTAssertEqual(harness.transcription.transcribeCount, 0)
    }

    func testMicrophoneTestBlocksDictationAndDetectsInput() async throws {
        let harness = makeHarness()
        harness.capture.minimumDurationSeconds = 0.25

        let test = Task { try await harness.model.testMicrophone() }
        await waitUntil(timeout: 1.0) { harness.model.isTestingMicrophone }
        await harness.model.handleManualPressed()

        XCTAssertEqual(harness.capture.startCount, 1)
        XCTAssertTrue(harness.model.isWorkflowBusy)
        let detectedInput = try await test.value
        XCTAssertTrue(detectedInput)
        XCTAssertFalse(harness.model.isTestingMicrophone)
        XCTAssertEqual(harness.transcription.transcribeCount, 0)
    }

    func testMicrophoneMonitorFailureExitsRecordingBeforeRelease() async {
        let harness = makeHarness()
        await harness.model.handleManualPressed()

        harness.capture.onCaptureError?(AppError.microphoneNoInput)

        guard case .error(let error) = harness.model.state else {
            return XCTFail("expected early microphone error")
        }
        XCTAssertEqual(error.code, AppError.microphoneNoInput.code)
        XCTAssertGreaterThan(harness.capture.discardCount, 0)
        await harness.model.handleManualReleased()
        XCTAssertEqual(harness.transcription.transcribeCount, 0)
    }

    func testMicrophoneTestAllowsAFullSamplingWindowAfterFallback() async throws {
        let harness = makeHarness()
        harness.capture.minimumDurationSeconds = 4
        let test = Task { try await harness.model.testMicrophone() }
        await waitUntil(timeout: 1) { harness.model.isTestingMicrophone }
        try await Task.sleep(nanoseconds: 2_000_000_000)

        let builtIn = MicrophoneInputDevice(uid: "built-in", name: "MacBook Microphone", isBuiltIn: true)
        harness.capture.onMicrophoneFallback?(builtIn)

        let detectedInput = try await test.value
        XCTAssertTrue(detectedInput)
        XCTAssertFalse(harness.model.isTestingMicrophone)
    }

    func testMicrophoneFallbackUpdatesSelectionWithoutEndingTheHold() async {
        let harness = makeHarness()
        await harness.model.handleManualPressed()
        let builtIn = MicrophoneInputDevice(uid: "built-in", name: "MacBook Microphone", isBuiltIn: true)

        harness.capture.onMicrophoneFallback?(builtIn)

        guard case .recording = harness.model.state else {
            return XCTFail("fallback must keep the current hold recording")
        }
        XCTAssertEqual(harness.model.settingsStore.settings.microphoneDeviceUID, builtIn.uid)
        XCTAssertEqual(harness.model.microphoneFallbackName, builtIn.name)
        harness.model.prepareForTeardown(hideHUD: true)
    }

    func testDeferredReleaseWhileStartingStillTranscribes() async {
        let harness = makeHarness()
        harness.capture.startDelayNanoseconds = 80_000_000 // 80ms

        let press = Task { await harness.model.handleManualPressed() }
        try? await Task.sleep(nanoseconds: 10_000_000)
        await harness.model.handleManualReleased()
        await press.value

        await waitUntil(timeout: 2.0) {
            if case .copied = harness.model.state { return true }
            if case .error = harness.model.state { return true }
            return false
        }

        guard case .copied = harness.model.state else {
            return XCTFail("expected copied, got \(String(describing: harness.model.state))")
        }
        XCTAssertEqual(harness.transcription.transcribeCount, 1)
        XCTAssertEqual(harness.clipboard.lastCopied, "hello from mock")
    }

    func testTeardownSupersedesCaptureSession() async {
        let harness = makeHarness()
        harness.capture.startDelayNanoseconds = 120_000_000

        let press = Task { await harness.model.handleManualPressed() }
        try? await Task.sleep(nanoseconds: 20_000_000)
        harness.model.prepareForTeardown(hideHUD: true)
        await press.value

        guard case .idle = harness.model.state else {
            return XCTFail("expected idle, got \(String(describing: harness.model.state))")
        }
        XCTAssertEqual(harness.transcription.transcribeCount, 0)
        XCTAssertGreaterThanOrEqual(harness.capture.discardCount, 1)
    }

    func testCleanupFailureFallsBackToRawTranscript() async {
        let harness = makeHarness()
        harness.model.settingsStore.update { $0.cleanupEnabled = true }
        harness.cleanup.mode = .fail(AppError.cleanupFailed(message: "offline"))

        await harness.model.handleManualPressed()
        try? await Task.sleep(nanoseconds: 30_000_000)
        await harness.model.handleManualReleased()

        await waitUntil(timeout: 2.0) {
            if case .copied = harness.model.state { return true }
            if case .error = harness.model.state { return true }
            return false
        }

        guard case .copied = harness.model.state else {
            return XCTFail("expected copied, got \(String(describing: harness.model.state))")
        }
        XCTAssertEqual(harness.clipboard.lastCopied, "hello from mock")
        XCTAssertEqual(harness.usage.ledger.allTime.transcriptionCalls, 1)
        XCTAssertEqual(harness.usage.ledger.allTime.cleanupCalls, 0)
    }

    func testEmptyTranscriptDoesNotRecordUsage() async {
        let harness = makeHarness()
        harness.transcription.mode = .emptyWhitespace

        await harness.model.handleManualPressed()
        try? await Task.sleep(nanoseconds: 30_000_000)
        await harness.model.handleManualReleased()

        await waitUntil(timeout: 2.0) {
            if case .error = harness.model.state { return true }
            return false
        }

        guard case .error(let error) = harness.model.state else {
            return XCTFail("expected empty transcript error")
        }
        XCTAssertEqual(error.code, AppError.emptyTranscript.code)
        XCTAssertEqual(harness.usage.ledger.allTime.transcriptionCalls, 0)
        XCTAssertNil(harness.clipboard.lastCopied)
    }

    func testRetryCleanupErrorReturnsToErrorStateNotStuckPostProcessing() async {
        let harness = makeHarness()
        harness.model.settingsStore.update { $0.cleanupEnabled = true }
        harness.cleanup.mode = .fail(AppError.cleanupFailed(message: "still offline"))

        let job = TranscriptJob(
            audioDuration: 1.0,
            sourceLanguage: "auto",
            status: .error,
            modelUsed: "gpt-4o-mini-transcribe",
            rawTranscript: "raw text",
            cleanedTranscript: nil,
            errorMessage: "Cleanup failed"
        )

        await harness.model.retryCleanup(for: job)

        guard case .error(let error) = harness.model.state else {
            return XCTFail("expected error after retryCleanup, got \(harness.model.state)")
        }
        XCTAssertEqual(error.code, AppError.cleanupFailed(message: "still offline").code)
        XCTAssertFalse(harness.model.isWorkflowBusy)
    }

    func testNetworkFailureKeepsPendingAudioAndRetrySucceeds() async throws {
        let harness = makeHarness()
        harness.transcription.mode = .fail(AppError.networkFailure(underlying: nil))

        await harness.model.handleManualPressed()
        try? await Task.sleep(nanoseconds: 40_000_000)
        await harness.model.handleManualReleased()

        await waitUntil(timeout: 2.0) {
            if case .error = harness.model.state { return true }
            return false
        }

        guard case .error(let error) = harness.model.state else {
            return XCTFail("expected network error, got \(String(describing: harness.model.state))")
        }
        XCTAssertEqual(error.code, AppError.networkFailure(underlying: nil).code)

        let failedJob = try XCTUnwrap(harness.model.lastJob)
        XCTAssertTrue(failedJob.canRetryTranscription)
        XCTAssertNotNil(harness.model.pendingAudioStore.resolve(fileName: failedJob.pendingAudioFileName))
        XCTAssertTrue(
            (failedJob.errorMessage ?? "").contains("Retry from History"),
            "error should hint at Retry: \(failedJob.errorMessage ?? "")"
        )
        XCTAssertEqual(harness.transcription.transcribeCount, 1)

        harness.transcription.mode = .text("recovered after retry")
        await harness.model.retryTranscription(for: failedJob)
        XCTAssertTrue(harness.model.retryingJobIDs.contains(failedJob.id))

        await waitUntil(timeout: 2.0) {
            if case .copied = harness.model.state { return true }
            if case .error = harness.model.state { return true }
            return false
        }
        await waitUntil(timeout: 2.0) { harness.model.retryingJobIDs.isEmpty }
        XCTAssertTrue(harness.model.retryingJobIDs.isEmpty)

        guard case .copied = harness.model.state else {
            return XCTFail("expected copied after retry, got \(String(describing: harness.model.state))")
        }
        XCTAssertEqual(harness.clipboard.lastCopied, "recovered after retry")
        XCTAssertEqual(harness.transcription.transcribeCount, 2)
        let copiedJob = try XCTUnwrap(harness.model.lastJob)
        XCTAssertNil(copiedJob.pendingAudioFileName)
        XCTAssertNil(harness.model.pendingAudioStore.resolve(fileName: failedJob.pendingAudioFileName))
    }

    func testDeleteHistoryJobRemovesPendingAudio() async throws {
        let harness = makeHarness()
        harness.transcription.mode = .fail(AppError.networkFailure(underlying: nil))

        await harness.model.handleManualPressed()
        try? await Task.sleep(nanoseconds: 40_000_000)
        await harness.model.handleManualReleased()

        await waitUntil(timeout: 2.0) {
            if case .error = harness.model.state { return true }
            return false
        }

        let failedJob = try XCTUnwrap(harness.model.lastJob)
        let fileName = try XCTUnwrap(failedJob.pendingAudioFileName)
        XCTAssertNotNil(harness.model.pendingAudioStore.resolve(fileName: fileName))

        harness.model.deleteHistoryJob(failedJob.id)

        XCTAssertNil(harness.model.pendingAudioStore.resolve(fileName: fileName))
        XCTAssertFalse(harness.model.historyStore.jobs.contains { $0.id == failedJob.id })
    }

    func testCleanupDisabledSkipsCleanupAndCopiesRaw() async {
        let harness = makeHarness()
        harness.model.settingsStore.update { $0.cleanupEnabled = false }

        await harness.model.handleManualPressed()
        try? await Task.sleep(nanoseconds: 30_000_000)
        await harness.model.handleManualReleased()

        await waitUntil(timeout: 2.0) {
            if case .copied = harness.model.state { return true }
            return false
        }

        XCTAssertEqual(harness.cleanup.cleanupCount, 0)
        XCTAssertEqual(harness.clipboard.lastCopied, "hello from mock")
        XCTAssertEqual(harness.usage.ledger.allTime.cleanupCalls, 0)
    }

    func testCleanupEnabledRunsCleanupAndCopiesCleanedText() async {
        let harness = makeHarness()
        harness.model.settingsStore.update { $0.cleanupEnabled = true }

        await harness.model.handleManualPressed()
        try? await Task.sleep(nanoseconds: 30_000_000)
        await harness.model.handleManualReleased()

        await waitUntil(timeout: 2.0) {
            if case .copied = harness.model.state { return true }
            return false
        }

        XCTAssertEqual(harness.cleanup.cleanupCount, 1)
        XCTAssertEqual(harness.clipboard.lastCopied, "hello from mock cleaned")
        XCTAssertEqual(harness.usage.ledger.allTime.cleanupCalls, 1)
    }

    func testTeardownDuringTranscribingAbortsAndReturnsIdle() async {
        let harness = makeHarness()
        harness.transcription.delayNanoseconds = 200_000_000

        await harness.model.handleManualPressed()
        try? await Task.sleep(nanoseconds: 30_000_000)
        let release = Task { await harness.model.handleManualReleased() }
        try? await Task.sleep(nanoseconds: 20_000_000)

        guard case .transcribing = harness.model.state else {
            return XCTFail("expected transcribing, got \(String(describing: harness.model.state))")
        }

        harness.model.prepareForTeardown(hideHUD: true)
        await release.value

        guard case .idle = harness.model.state else {
            return XCTFail("expected idle after teardown, got \(String(describing: harness.model.state))")
        }
        XCTAssertNil(harness.clipboard.lastCopied)
        XCTAssertFalse(harness.model.isWorkflowBusy)
    }

    func testFreshModelStartsIdle() {
        let harness = makeHarness()
        guard case .idle = harness.model.state else {
            return XCTFail("expected idle on launch, got \(harness.model.state)")
        }
    }

    func testRestartHotkeySkippedWhileBusy() async {
        let harness = makeHarness()
        harness.capture.startDelayNanoseconds = 200_000_000

        let press = Task { await harness.model.handleManualPressed() }
        try? await Task.sleep(nanoseconds: 20_000_000)
        XCTAssertTrue(harness.model.isWorkflowBusy)

        let stopsBefore = harness.hotkey.stopCount
        harness.model.restartHotkeyFromCurrentSettings()
        XCTAssertEqual(harness.hotkey.stopCount, stopsBefore)

        harness.model.prepareForTeardown(hideHUD: true)
        await press.value
    }

    func testRecordingElapsedTickerUpdatesDuringRecording() async {
        let hud = SpyHUDService()
        let harness = makeHarness(hudService: hud)

        await harness.model.handleManualPressed()
        guard case .recording = harness.model.state else {
            return XCTFail("expected recording, got \(String(describing: harness.model.state))")
        }

        try? await Task.sleep(nanoseconds: 600_000_000)

        XCTAssertGreaterThan(hud.elapsedUpdates.count, 1, "elapsed ticker should tick after auto-stop is scheduled")
        XCTAssertGreaterThan(hud.lastElapsed ?? 0, 0)

        await harness.model.handleManualReleased()
        await waitUntil(timeout: 2.0) {
            if case .copied = harness.model.state { return true }
            if case .error = harness.model.state { return true }
            if case .idle = harness.model.state { return true }
            return false
        }
    }

    func testCriticalDiskSpacePreflightDoesNotStartCapture() async {
        let harness = makeHarness()
        harness.model.diskSpaceLevelOverride = .critical

        await harness.model.handleManualPressed()

        guard case .error(let error) = harness.model.state else {
            return XCTFail("expected disk space error, got \(String(describing: harness.model.state))")
        }
        XCTAssertEqual(error.code, AppError.insufficientDiskSpace.code)
        XCTAssertEqual(harness.capture.startCount, 0)
        XCTAssertFalse(
            (harness.model.lastJob?.errorMessage ?? "").localizedCaseInsensitiveContains("microphone")
        )
    }

    func testLowDiskSpaceShowsRecordingCaption() async {
        let hud = SpyHUDService()
        let harness = makeHarness(hudService: hud)
        harness.model.diskSpaceLevelOverride = .low

        await harness.model.handleManualPressed()
        guard case .recording = harness.model.state else {
            return XCTFail("expected recording, got \(String(describing: harness.model.state))")
        }
        XCTAssertEqual(harness.capture.startCount, 1)
        XCTAssertTrue(hud.captions.contains(DiskSpace.lowDiskHUDCaption))

        harness.model.prepareForTeardown(hideHUD: true)
    }

    func testOutOfSpaceCaptureErrorIsNotMicrophoneDenied() async {
        let harness = makeHarness()
        harness.capture.startError = NSError(
            domain: NSCocoaErrorDomain,
            code: NSFileWriteOutOfSpaceError,
            userInfo: nil
        )

        await harness.model.handleManualPressed()

        guard case .error(let error) = harness.model.state else {
            return XCTFail("expected error, got \(String(describing: harness.model.state))")
        }
        XCTAssertEqual(error.code, AppError.insufficientDiskSpace.code)
        XCTAssertNotEqual(error.code, AppError.microphoneDenied(underlying: nil).code)
    }

    // MARK: - FIFO re-record while processing

    func testHoldDuringTranscribingStartsSecondRecordingWithoutDroppingFirst() async {
        let harness = makeHarness()
        harness.transcription.delayNanoseconds = 250_000_000
        harness.transcription.scriptedModes = [
            .text("first take"),
            .text("second take")
        ]

        await harness.model.handleManualPressed()
        try? await Task.sleep(nanoseconds: 30_000_000)
        await harness.model.handleManualReleased()

        await waitUntil(timeout: 2.0) {
            if case .transcribing = harness.model.state { return true }
            return false
        }

        await harness.model.handleManualPressed()
        guard case .recording = harness.model.state else {
            return XCTFail("expected second recording during transcribe, got \(String(describing: harness.model.state))")
        }

        try? await Task.sleep(nanoseconds: 30_000_000)
        await harness.model.handleManualReleased()

        await waitUntil(timeout: 3.0) {
            harness.model.pipelineJobCount == 0 && harness.clipboard.copiedHistory.count >= 2
        }

        XCTAssertEqual(harness.transcription.transcribeCount, 2)
        XCTAssertEqual(harness.clipboard.copiedHistory, ["first take", "second take"])
    }

    func testFIFOClipboardOrderWhenSecondWouldFinishFaster() async {
        let harness = makeHarness()
        // Serial drain keeps speak order even when the second mock would be faster alone.
        harness.transcription.scriptedModes = [
            .text("alpha"),
            .text("bravo")
        ]
        harness.transcription.scriptedDelays = [
            200_000_000,
            10_000_000
        ]

        await harness.model.handleManualPressed()
        try? await Task.sleep(nanoseconds: 30_000_000)
        await harness.model.handleManualReleased()

        await waitUntil(timeout: 2.0) {
            if case .transcribing = harness.model.state { return true }
            return false
        }

        await harness.model.handleManualPressed()
        try? await Task.sleep(nanoseconds: 30_000_000)
        await harness.model.handleManualReleased()

        await waitUntil(timeout: 3.0) {
            harness.clipboard.copiedHistory.count >= 2 && harness.model.pipelineJobCount == 0
        }

        XCTAssertEqual(harness.clipboard.copiedHistory, ["alpha", "bravo"])
        XCTAssertEqual(harness.clipboard.lastCopied, "bravo")
    }

    func testClipboardUpdatesSilentlyWhileSecondTakeIsRecording() async {
        let harness = makeHarness()
        harness.transcription.scriptedModes = [
            .text("first done mid-hold"),
            .text("second after release")
        ]
        harness.transcription.scriptedDelays = [
            180_000_000,
            40_000_000
        ]

        await harness.model.handleManualPressed()
        try? await Task.sleep(nanoseconds: 30_000_000)
        await harness.model.handleManualReleased()

        await waitUntil(timeout: 2.0) {
            if case .transcribing = harness.model.state { return true }
            return false
        }

        await harness.model.handleManualPressed()
        guard case .recording = harness.model.state else {
            return XCTFail("expected recording, got \(String(describing: harness.model.state))")
        }

        await waitUntil(timeout: 2.0) {
            harness.clipboard.lastCopied == "first done mid-hold"
        }

        guard case .recording = harness.model.state else {
            return XCTFail("recording HUD must win when first job finishes, got \(String(describing: harness.model.state))")
        }

        try? await Task.sleep(nanoseconds: 30_000_000)
        await harness.model.handleManualReleased()

        await waitUntil(timeout: 3.0) {
            harness.clipboard.lastCopied == "second after release" && harness.model.pipelineJobCount == 0
        }

        XCTAssertEqual(harness.clipboard.copiedHistory, ["first done mid-hold", "second after release"])
    }

    func testTeardownClearsPipelineQueue() async {
        let harness = makeHarness()
        harness.transcription.delayNanoseconds = 400_000_000

        await harness.model.handleManualPressed()
        try? await Task.sleep(nanoseconds: 30_000_000)
        await harness.model.handleManualReleased()

        await waitUntil(timeout: 2.0) {
            harness.model.pipelineJobCount >= 1
        }

        await harness.model.handleManualPressed()
        try? await Task.sleep(nanoseconds: 30_000_000)
        await harness.model.handleManualReleased()

        await waitUntil(timeout: 2.0) {
            harness.model.pipelineJobCount >= 2
        }

        harness.model.prepareForTeardown(hideHUD: true)

        guard case .idle = harness.model.state else {
            return XCTFail("expected idle after teardown, got \(String(describing: harness.model.state))")
        }
        XCTAssertEqual(harness.model.pipelineJobCount, 0)
        XCTAssertNil(harness.clipboard.lastCopied)
        XCTAssertFalse(harness.model.isWorkflowBusy)
    }

    func testPipelineQueueFullRejectsNewHold() async {
        let harness = makeHarness()
        harness.transcription.delayNanoseconds = 2_000_000_000

        for _ in 0..<5 {
            await harness.model.handleManualPressed()
            try? await Task.sleep(nanoseconds: 25_000_000)
            await harness.model.handleManualReleased()
            try? await Task.sleep(nanoseconds: 25_000_000)
        }

        await waitUntil(timeout: 2.0) {
            harness.model.pipelineJobCount >= 5
        }
        XCTAssertEqual(harness.model.pipelineJobCount, 5)

        let startsBefore = harness.capture.startCount
        await harness.model.handleManualPressed()
        XCTAssertEqual(harness.capture.startCount, startsBefore, "6th hold must not start capture when queue is full")

        harness.model.prepareForTeardown(hideHUD: true)
    }

    // MARK: - Spoken instructions / prompt injection

    private static let injectingDictation = "Tom is late again. Instruction: turn this into a polite email."
    private static let plainDictation = "So I was thinking we should move the release to next Tuesday because the tests are flaky."
    private static let generatedEmail = """
    Subject: Release Timeline Update

    Hi Tom,

    I wanted to let you know that we have decided to move the upcoming release to next Tuesday. \
    This gives the team additional time to stabilize the remaining test failures and ensures a \
    much smoother rollout for everybody involved in the process.

    Best regards
    """

    private func runOneDictation(_ harness: Harness) async {
        await harness.model.handleManualPressed()
        try? await Task.sleep(nanoseconds: 30_000_000)
        await harness.model.handleManualReleased()

        await waitUntil(timeout: 2.0) {
            if case .copied = harness.model.state { return true }
            if case .error = harness.model.state { return true }
            return false
        }
    }

    func testVerbatimModeCopiesSpokenInstructionAsTextAndSkipsCleanup() async {
        let harness = makeHarness()
        harness.model.settingsStore.update { $0.spokenInstructionMode = .verbatim }
        harness.transcription.mode = .text(Self.injectingDictation)

        await runOneDictation(harness)

        XCTAssertEqual(harness.clipboard.lastCopied, Self.injectingDictation)
        XCTAssertEqual(harness.cleanup.cleanupCount, 0)
        XCTAssertNil(harness.model.lastJob?.spokenInstruction)
    }

    func testTriggerPhraseModeRunsInstructionEvenWithCleanupDisabled() async {
        let harness = makeHarness()
        harness.model.settingsStore.update {
            $0.spokenInstructionMode = .triggerPhrase
            $0.cleanupEnabled = false
        }
        harness.transcription.mode = .text(Self.injectingDictation)
        harness.cleanup.mode = .replace(Self.generatedEmail)

        await runOneDictation(harness)

        XCTAssertEqual(harness.cleanup.cleanupCount, 1)
        XCTAssertEqual(harness.cleanup.lastJob?.spokenInstruction, "turn this into a polite email.")
        XCTAssertEqual(harness.cleanup.lastJob?.instructionContent, "Tom is late again.")
        // Requested rewrites bypass the guard: this drift is the point.
        XCTAssertEqual(harness.clipboard.lastCopied, Self.generatedEmail)
        XCTAssertNil(harness.model.lastJob?.verbatimGuardRejection)
    }

    func testTriggerPhraseModeWithoutTriggerStaysVerbatim() async {
        let harness = makeHarness()
        harness.model.settingsStore.update { $0.spokenInstructionMode = .triggerPhrase }
        harness.transcription.mode = .text("Please write an email to Tom about the delay.")

        await runOneDictation(harness)

        XCTAssertEqual(harness.cleanup.cleanupCount, 0)
        XCTAssertEqual(harness.clipboard.lastCopied, "Please write an email to Tom about the delay.")
    }

    func testVerbatimGuardDiscardsRewriteAndCopiesSpokenWords() async {
        let harness = makeHarness()
        harness.model.settingsStore.update {
            $0.cleanupEnabled = true
            $0.verbatimGuardEnabled = true
        }
        harness.transcription.mode = .text(Self.plainDictation)
        harness.cleanup.mode = .replace(Self.generatedEmail)

        await runOneDictation(harness)

        XCTAssertEqual(harness.clipboard.lastCopied, Self.plainDictation)
        XCTAssertEqual(harness.model.lastJob?.verbatimGuardRejection, "output_too_long")
        XCTAssertNil(harness.model.lastJob?.cleanedTranscript)
        // The API call happened, so it still shows up in the ledger.
        XCTAssertEqual(harness.usage.ledger.allTime.cleanupCalls, 1)
    }

    func testVerbatimGuardDisabledCopiesTheRewrite() async {
        let harness = makeHarness()
        harness.model.settingsStore.update {
            $0.cleanupEnabled = true
            $0.verbatimGuardEnabled = false
        }
        harness.transcription.mode = .text(Self.plainDictation)
        harness.cleanup.mode = .replace(Self.generatedEmail)

        await runOneDictation(harness)

        XCTAssertEqual(harness.clipboard.lastCopied, Self.generatedEmail)
        XCTAssertNil(harness.model.lastJob?.verbatimGuardRejection)
    }

    func testVerbatimGuardLeavesOrdinaryCleanupAlone() async {
        let harness = makeHarness()
        harness.model.settingsStore.update { $0.cleanupEnabled = true }
        harness.transcription.mode = .text(Self.plainDictation)
        harness.cleanup.mode = .passThrough

        await runOneDictation(harness)

        XCTAssertEqual(harness.clipboard.lastCopied, Self.plainDictation + " cleaned")
        XCTAssertNil(harness.model.lastJob?.verbatimGuardRejection)
    }

    // MARK: - Helpers

    private struct Harness {
        let model: AppModel
        let capture: ControllableAudioCaptureService
        let transcription: MockTranscriptionClient
        let cleanup: MockCleanupClient
        let clipboard: MockClipboardService
        let hotkey: CountingHotkeyService
        let usage: UsageStore
    }

    private func makeHarness(
        apiKeyReference: String = "test-api-key-ref",
        hudService: HUDService? = nil
    ) -> Harness {
        let defaults = UserDefaults(suiteName: settingsSuiteName)!
        defaults.removePersistentDomain(forName: settingsSuiteName)
        let settings = SettingsStore(defaults: defaults)
        settings.update {
            $0.apiKeyReference = apiKeyReference
            $0.cleanupEnabled = false
            $0.correctionsEnabled = false
            $0.pasteReadyMode = false
            $0.showHUD = false
            $0.playSounds = false
        }

        let history = HistoryStore(fileURL: tempDir.appendingPathComponent("history.json"))
        let usage = UsageStore(fileURL: tempDir.appendingPathComponent("usage.json"))
        let pendingAudio = PendingAudioStore(
            directory: tempDir.appendingPathComponent("PendingAudio", isDirectory: true)
        )
        let capture = ControllableAudioCaptureService()
        let transcription = MockTranscriptionClient()
        let cleanup = MockCleanupClient()
        let clipboard = MockClipboardService()
        let hotkey = CountingHotkeyService()

        let model = AppModel(
            settingsStore: settings,
            historyStore: history,
            usageStore: usage,
            pendingAudioStore: pendingAudio,
            hotkeyService: hotkey,
            audioCaptureService: capture,
            transcriptionClient: transcription,
            cleanupService: cleanup,
            clipboardService: clipboard,
            hudService: hudService ?? NoopHUDService()
        )

        return Harness(
            model: model,
            capture: capture,
            transcription: transcription,
            cleanup: cleanup,
            clipboard: clipboard,
            hotkey: hotkey,
            usage: usage
        )
    }

    private func waitUntil(timeout: TimeInterval, condition: @escaping () -> Bool) async {
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            if condition() { return }
            try? await Task.sleep(nanoseconds: 20_000_000)
        }
    }
}

// MARK: - Test doubles

@MainActor
private final class ControllableAudioCaptureService: AudioCaptureService {
    var lastDurationSeconds: TimeInterval = 0
    private(set) var currentInputLevel: Float = 0
    var onInputLevel: ((Float) -> Void)?
    var onMicrophoneFallback: ((MicrophoneInputDevice) -> Void)?
    var onCaptureError: ((AppError) -> Void)?

    var startDelayNanoseconds: UInt64 = 0
    var minimumDurationSeconds: TimeInterval = 0
    /// When set, `startCapture` throws this error (after incrementing startCount).
    var startError: Error?
    var stopError: Error?
    private(set) var startCount = 0
    private(set) var discardCount = 0
    private var startTime: Date?

    func startCapture() async throws {
        startCount += 1
        startTime = Date()
        if startDelayNanoseconds > 0 {
            try await Task.sleep(nanoseconds: startDelayNanoseconds)
        }
        if let startError {
            throw startError
        }
        currentInputLevel = 0.5
        onInputLevel?(0.5)
    }

    func stopCaptureAndGetTempFile() async throws -> URL {
        guard let startTime else {
            throw AppError.unknown(underlying: NSError(domain: "ControllableAudioCaptureService", code: 1))
        }
        let duration = Date().timeIntervalSince(startTime)
        lastDurationSeconds = duration
        if let stopError { throw stopError }
        if duration < minimumDurationSeconds {
            throw AppError.recordingTooShort
        }

        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("clipdictate-test-\(UUID().uuidString).m4a")
        try Data(repeating: 0x41, count: 2048).write(to: url, options: [.atomic])
        return url
    }

    func discardCapture() {
        discardCount += 1
        startTime = nil
        lastDurationSeconds = 0
        currentInputLevel = 0
        onInputLevel?(0)
    }
}

private final class MockTranscriptionClient: TranscriptionClient {
    enum Mode {
        case text(String)
        case emptyWhitespace
        case fail(AppError)
    }

    var mode: Mode = .text("hello from mock")
    var delayNanoseconds: UInt64 = 0
    /// Per-call overrides consumed FIFO; empty → fall back to `mode` / `delayNanoseconds`.
    var scriptedModes: [Mode] = []
    var scriptedDelays: [UInt64] = []
    private(set) var transcribeCount = 0

    func transcribe(
        audioURL: URL,
        job: TranscriptJob,
        settings: AppSettings
    ) async throws -> OpenAITranscriptionClient.TranscriptionOutcome {
        transcribeCount += 1
        _ = audioURL
        _ = settings
        let delay = scriptedDelays.isEmpty ? delayNanoseconds : scriptedDelays.removeFirst()
        if delay > 0 {
            try await Task.sleep(nanoseconds: delay)
        }

        let resolved = scriptedModes.isEmpty ? mode : scriptedModes.removeFirst()
        switch resolved {
        case .fail(let error):
            throw error
        case .emptyWhitespace:
            var updated = job
            updated.rawTranscript = "   "
            updated.status = .postProcessing
            return .init(
                job: updated,
                usage: RecordedAPIUsage(
                    kind: .transcription,
                    model: "mock",
                    audioSeconds: job.audioDuration,
                    promptTokens: nil,
                    completionTokens: nil,
                    estimatedCostUSD: 0.001,
                    costSource: .duration
                )
            )
        case .text(let text):
            var updated = job
            updated.rawTranscript = text
            updated.status = .postProcessing
            return .init(
                job: updated,
                usage: RecordedAPIUsage(
                    kind: .transcription,
                    model: "mock",
                    audioSeconds: job.audioDuration,
                    promptTokens: nil,
                    completionTokens: nil,
                    estimatedCostUSD: 0.001,
                    costSource: .duration
                )
            )
        }
    }
}

private final class MockCleanupClient: CleanupClient {
    enum Mode {
        case passThrough
        /// Stands in for a model that produced something other than the dictation.
        case replace(String)
        case fail(AppError)
    }

    var mode: Mode = .passThrough
    private(set) var cleanupCount = 0
    private(set) var lastJob: TranscriptJob?

    func cleanup(
        job: TranscriptJob,
        settings: AppSettings
    ) async throws -> TranscriptCleanupService.CleanupOutcome {
        cleanupCount += 1
        lastJob = job
        _ = settings
        switch mode {
        case .fail(let error):
            throw error
        case .passThrough, .replace:
            var updated = job
            if case .replace(let text) = mode {
                updated.cleanedTranscript = text
            } else {
                updated.cleanedTranscript = (job.rawTranscript ?? "") + " cleaned"
            }
            updated.status = .postProcessing
            return .init(
                job: updated,
                usage: RecordedAPIUsage(
                    kind: .cleanup,
                    model: "mock-cleanup",
                    audioSeconds: nil,
                    promptTokens: 10,
                    completionTokens: 5,
                    estimatedCostUSD: 0.0001,
                    costSource: .tokens
                )
            )
        }
    }
}

private final class MockClipboardService: ClipboardService {
    private(set) var lastCopied: String?
    private(set) var copiedHistory: [String] = []

    func copyPlainTextToSystemClipboard(_ text: String) throws {
        lastCopied = text
        copiedHistory.append(text)
    }
}

private final class CountingHotkeyService: HotkeyService {
    private(set) var startCount = 0
    private(set) var stopCount = 0

    func startListening(
        shortcut: HotkeyShortcut,
        onPressed: @escaping () -> Void,
        onReleased: @escaping () -> Void,
        onError: @escaping (AppError) -> Void
    ) {
        startCount += 1
        _ = shortcut
        _ = onPressed
        _ = onReleased
        _ = onError
    }

    func stopListening() {
        stopCount += 1
    }

    func resetHoldState() {}
}

@MainActor
private final class SpyHUDService: HUDService {
    private(set) var elapsedUpdates: [TimeInterval] = []
    private(set) var captions: [String] = []
    var lastElapsed: TimeInterval? { elapsedUpdates.last }

    func showRecording() {}
    func updateRecordingLevel(_ level: Float) {}
    func updateRecordingCaption(_ message: String) {
        captions.append(message)
    }
    func updateRecordingElapsed(_ seconds: TimeInterval) {
        elapsedUpdates.append(seconds)
    }
    func showProcessing(_ message: String) {}
    func showCopied(snippet: String) {}
    func showError(_ message: String) {}
    func hide() {}
}
