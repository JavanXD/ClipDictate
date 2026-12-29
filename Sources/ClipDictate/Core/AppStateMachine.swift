import Foundation
import SwiftUI
import Combine
import AppKit

/// Central state machine for the dictation workflow.
enum AppWorkflowState {
    case idle
    case recording
    case transcribing
    case postProcessing
    case copied
    case error(AppError)
}

@MainActor
final class AppModel: ObservableObject {
    @Published private(set) var state: AppWorkflowState = .idle
    @Published private(set) var lastJob: TranscriptJob?
    @Published private(set) var availableTranscriptionModels: [String] = []
    @Published private(set) var availableCleanupModels: [String] = []
    @Published private(set) var modelAvailabilityState: ModelAvailabilityState = .idle
    @Published private(set) var apiKeyHealth: APIKeyHealth = .idle
    @Published private(set) var inputMonitoringState: InputMonitoringState = .unknown
    @Published private(set) var isTestingMicrophone = false
    /// Jobs with a Retry (transcription or cleanup) queued or running; drives row spinners.
    @Published private(set) var retryingJobIDs: Set<UUID> = []
    @Published private(set) var microphoneFallbackName: String?

    let settingsStore: SettingsStore
    let historyStore: HistoryStore
    let usageStore: UsageStore
    let updateCheckStore: UpdateCheckStore
    let pendingAudioStore: PendingAudioStore

    private let hotkeyService: HotkeyService
    private let audioCaptureService: AudioCaptureService
    private let transcriptionClient: TranscriptionClient
    private let cleanupService: CleanupClient
    private let correctionService: TranscriptCorrectionService
    private let openAIModelsClient: OpenAIModelsClient
    private let clipboardService: ClipboardService
    private let hudService: HUDService
    private var hasStartedHotkey = false
    private var stateResetTask: Task<Void, Never>?
    private var recordingAutoStopTask: Task<Void, Never>?
    private var recordingElapsedTask: Task<Void, Never>?
    private var recordingStartedAt: Date?
    @Published private(set) var recordingElapsedSeconds: TimeInterval = 0
    private var modelRefreshTask: Task<Void, Never>?
    private var updateCheckTask: Task<Void, Never>?
    private var modelRefreshGeneration: UInt64 = 0
    /// Monotonic session id so press/release/permission races cannot act on stale capture.
    private var captureSessionID: UInt64 = 0
    /// True while `startCapture` is awaiting mic permission / recorder start.
    private var isStartingCapture = false
    /// If release arrives during start, finish that session as soon as capture is ready.
    private var pendingReleaseSessionID: UInt64?
    private let maxRecordingDurationSeconds: TimeInterval = RecordingLimits.maxDurationSeconds
    /// Soft cap on takes waiting in / running through the FIFO pipeline.
    private static let maxPipelineJobs = 5
    private var pipelineQueue: [PipelineQueueItem] = []
    private var pipelineDrainTask: Task<Void, Never>?
    private var isProcessingPipelineHead = false
    private var cancellables: Set<AnyCancellable> = []
    private var didRegisterLifecycleObservers = false
    /// Test seam: overrides live volume free-space classification when set.
    var diskSpaceLevelOverride: DiskSpace.Level?

    private struct PipelineQueueItem {
        let audioURL: URL
        let seedJob: TranscriptJob
        let deletePendingAudioOnCancel: Bool
    }

    enum ModelAvailabilityState: Equatable {
        case idle
        case loading
        case ready
        case error(String)
    }

    enum InputMonitoringState: Equatable {
        case unknown
        case granted
        case denied
    }

    /// Queued + in-flight pipeline jobs (excludes a take that is still being recorded).
    var pipelineJobCount: Int {
        pipelineQueue.count + (isProcessingPipelineHead ? 1 : 0)
    }

    /// True while recording or any pipeline work is outstanding (Settings / hotkey restart).
    var isWorkflowBusy: Bool {
        if isTestingMicrophone { return true }
        if pipelineJobCount > 0 { return true }
        switch state {
        case .recording, .transcribing, .postProcessing:
            return true
        case .idle, .copied, .error:
            return false
        }
    }

    private var isRecordingNow: Bool {
        if case .recording = state { return true }
        return false
    }

    init(
        settingsStore: SettingsStore? = nil,
        historyStore: HistoryStore? = nil,
        usageStore: UsageStore? = nil,
        updateCheckStore: UpdateCheckStore? = nil,
        pendingAudioStore: PendingAudioStore? = nil,
        hotkeyService: HotkeyService? = nil,
        audioCaptureService: AudioCaptureService? = nil,
        transcriptionClient: TranscriptionClient = OpenAITranscriptionClient(),
        cleanupService: CleanupClient = TranscriptCleanupService(),
        correctionService: TranscriptCorrectionService = .init(),
        openAIModelsClient: OpenAIModelsClient = .init(),
        clipboardService: ClipboardService = SystemClipboardService(),
        hudService: HUDService? = nil
    ) {
        let resolvedSettingsStore = settingsStore ?? .init()
        let resolvedHistoryStore = historyStore ?? .init()
        let resolvedUsageStore = usageStore ?? .init()
        let resolvedUpdateCheckStore = updateCheckStore ?? .init()
        let resolvedPendingAudioStore = pendingAudioStore ?? .init()
        self.settingsStore = resolvedSettingsStore
        self.historyStore = resolvedHistoryStore
        self.usageStore = resolvedUsageStore
        self.updateCheckStore = resolvedUpdateCheckStore
        self.pendingAudioStore = resolvedPendingAudioStore
        self.hotkeyService = hotkeyService ?? PressHoldGlobalHotkeyService()
        self.audioCaptureService = audioCaptureService ?? AVAudioEngineCaptureService(
            inputDeviceUID: { resolvedSettingsStore.settings.microphoneDeviceUID }
        )
        self.transcriptionClient = transcriptionClient
        self.cleanupService = cleanupService
        self.correctionService = correctionService
        self.openAIModelsClient = openAIModelsClient
        self.clipboardService = clipboardService
        self.hudService = hudService ?? TransientHUDService(
            showEnabled: { resolvedSettingsStore.settings.showHUD },
            playSoundsEnabled: { resolvedSettingsStore.settings.playSounds }
        )

        self.audioCaptureService.onInputLevel = { [weak self] level in
            self?.hudService.updateRecordingLevel(level)
        }
        self.audioCaptureService.onMicrophoneFallback = { [weak self] device in
            guard let self else { return }
            self.settingsStore.update { $0.microphoneDeviceUID = device.uid }
            self.microphoneFallbackName = device.name
            if self.isRecordingNow {
                self.hudService.updateRecordingCaption("Microphone fallback: ".loc + device.name)
            }
        }
        self.audioCaptureService.onCaptureError = { [weak self] error in
            guard let self, self.isRecordingNow, !self.isStartingCapture else { return }
            let duration = self.audioCaptureService.lastDurationSeconds
            self.captureSessionID &+= 1
            self.pendingReleaseSessionID = nil
            self.cancelRecordingAutoStop()
            self.audioCaptureService.discardCapture()
            self.state = .error(error)
            self.appendErrorJob(error, duration: duration)
            self.hudService.showError(error.hudMessage)
            self.scheduleResetToIdle(after: 3.0)
            AppLogger.error("state=error source=microphone_monitor code=\(error.code)")
        }

        // Forward nested store updates so views bound to AppModel refresh immediately.
        resolvedSettingsStore.objectWillChange
            .sink { [weak self] _ in self?.objectWillChange.send() }
            .store(in: &cancellables)

        resolvedHistoryStore.objectWillChange
            .sink { [weak self] _ in self?.objectWillChange.send() }
            .store(in: &cancellables)

        resolvedUsageStore.objectWillChange
            .sink { [weak self] _ in self?.objectWillChange.send() }
            .store(in: &cancellables)

        resolvedUpdateCheckStore.objectWillChange
            .sink { [weak self] _ in self?.objectWillChange.send() }
            .store(in: &cancellables)

        pruneOrphanPendingAudio()

        // Ensure global hotkey listening starts even if the popover isn't opened.
        DispatchQueue.main.async { [weak self] in
            self?.start()
        }
    }

    /// Refreshes cached model availability based on the user's current API key.
    /// This keeps the model pickers relevant per-account.
    @MainActor
    func refreshModelAvailabilityIfPossible() {
        modelRefreshTask?.cancel()
        modelRefreshTask = Task { await refreshModelAvailabilityIfPossibleAsync() }
    }

    /// Verifies the API key (auth + billing probe) and updates model lists.
    /// - Returns: `true` only when the key can perform paid API usage.
    @MainActor
    func verifyAPIKeyAndLoadModels() async -> Bool {
        await refreshModelAvailabilityIfPossibleAsync()
        return apiKeyHealth.isUsableForDictation
    }

    /// Installed marketing + build from the running bundle.
    var installedAppVersion: AppVersion {
        AppVersion.fromBundle()
    }

    /// Asks public GitHub Releases for a newer version (unauthenticated).
    @MainActor
    func checkForUpdates() async {
        updateCheckTask?.cancel()
        let installed = installedAppVersion
        updateCheckTask = Task { @MainActor in
            await updateCheckStore.checkNow(installed: installed)
        }
        await updateCheckTask?.value
    }

    @MainActor
    func dismissUpdateHint() {
        updateCheckStore.dismissBadge()
    }

    func testMicrophone() async throws -> Bool {
        guard !isWorkflowBusy else {
            throw AppError.transcriptionFailed(message: "Microphone testing is unavailable while dictation is in progress.")
        }

        let sessionID = captureSessionID
        isTestingMicrophone = true
        microphoneFallbackName = nil
        defer {
            audioCaptureService.discardCapture()
            isTestingMicrophone = false
        }

        try await audioCaptureService.startCapture()
        var peakLevel: Float = 0
        var remainingChecks = 25
        var fallbackName = microphoneFallbackName
        while remainingChecks > 0 {
            try await Task.sleep(nanoseconds: 100_000_000)
            guard sessionID == captureSessionID else { throw CancellationError() }
            if fallbackName != microphoneFallbackName {
                fallbackName = microphoneFallbackName
                remainingChecks = 25
                peakLevel = 0
            }
            peakLevel = max(peakLevel, audioCaptureService.currentInputLevel)
            remainingChecks -= 1
        }

        do {
            let url = try await audioCaptureService.stopCaptureAndGetTempFile()
            try? FileManager.default.removeItem(at: url)
        } catch let error as AppError {
            guard case .microphoneNoInput = error else { throw error }
            selectBuiltInMicrophoneFallback()
            return false
        }

        let detectedInput = peakLevel > 0
        if !detectedInput { selectBuiltInMicrophoneFallback() }
        return detectedInput
    }

    private func selectBuiltInMicrophoneFallback() {
        guard let builtInUID = MicrophoneInputDeviceCatalog.builtInDeviceUID() else { return }
        settingsStore.update { $0.microphoneDeviceUID = builtInUID }
    }

    private func refreshModelAvailabilityIfPossibleAsync() async {
        modelRefreshGeneration &+= 1
        let generation = modelRefreshGeneration

        let settings = settingsStore.settings
        let provider = settings.speechProvider
        let apiKeyReference = settings.apiKeyReference
        let hasKey = APIKeyResolver.hasStoredKey(reference: apiKeyReference)

        guard !apiKeyReference.isEmpty else {
            guard generation == modelRefreshGeneration else { return }
            availableTranscriptionModels = []
            availableCleanupModels = []
            modelAvailabilityState = .idle
            apiKeyHealth = .missing
            return
        }

        if !hasKey && !provider.allowsMissingAPIKey {
            guard generation == modelRefreshGeneration else { return }
            availableTranscriptionModels = []
            availableCleanupModels = []
            modelAvailabilityState = .idle
            apiKeyHealth = .missing
            return
        }

        modelAvailabilityState = .loading
        apiKeyHealth = .checking

        let health = await openAIModelsClient.checkAccountHealth(settings: settings)
        guard generation == modelRefreshGeneration, !Task.isCancelled else { return }

        apiKeyHealth = health

        switch health.kind {
        case .ready(let ready):
            availableTranscriptionModels = ready.transcriptionModels
            availableCleanupModels = ready.cleanupModels
            modelAvailabilityState = .ready

            if settings.speechProvider.usesConfigurableBaseURL {
                let typed = settings.apiBaseURL.trimmingCharacters(in: .whitespacesAndNewlines)
                if !typed.isEmpty,
                   let normalized = settings.customEndpointEvaluation.url?.absoluteString,
                   typed != normalized {
                    settingsStore.update { $0.apiBaseURL = normalized }
                }
            }

            if !availableTranscriptionModels.isEmpty {
                let resolved = OpenAIModelCatalog.resolveTranscriptionModel(
                    saved: settingsStore.settings.transcriptionModel,
                    available: availableTranscriptionModels,
                    providerID: settings.speechProviderID
                )
                if resolved != settingsStore.settings.transcriptionModel {
                    AppLogger.info(
                        "transcription_model_resolved from=\(settingsStore.settings.transcriptionModel) to=\(resolved)"
                    )
                    settingsStore.update { $0.transcriptionModel = resolved }
                }
            }

            if !availableCleanupModels.isEmpty,
               !availableCleanupModels.contains(settingsStore.settings.cleanupModel),
               let first = availableCleanupModels.first {
                settingsStore.update { $0.cleanupModel = first }
            }

        case .invalidKey(let detail), .noCredits(let detail), .error(let detail):
            availableTranscriptionModels = provider.transcriptionModels
            availableCleanupModels = provider.cleanupModels
            modelAvailabilityState = .error(detail)

        case .idle, .checking, .missing:
            availableTranscriptionModels = []
            availableCleanupModels = []
            modelAvailabilityState = .idle
        }
    }

    func start() {
        registerLifecycleObserversIfNeeded()
        syncLaunchAtLoginFromSystem()

        guard !hasStartedHotkey else { return }
        hasStartedHotkey = true

        let shortcut = HotkeyShortcut.parse(from: settingsStore.settings.pushToTalkShortcut)
        refreshInputMonitoringState()
        hotkeyService.startListening(
            shortcut: shortcut,
            onPressed: { [weak self] in
                Task { @MainActor in
                    await self?.handlePressed()
                }
            },
            onReleased: { [weak self] in
                Task { @MainActor in
                    await self?.handleReleased()
                }
            },
            onError: { [weak self] error in
                Task { @MainActor in
                    if case .inputMonitoringDenied = error {
                        self?.inputMonitoringState = .denied
                    }
                    self?.state = .error(error)
                    self?.hudService.showError(error.hudMessage)
                    self?.maybePromptOpenSettings(for: error)
                }
            }
        )

        // Tap create succeeded → treat as granted unless TCC later disables it.
        if inputMonitoringState != .denied {
            inputMonitoringState = Permissions.hasInputMonitoringAccess() ? .granted : .denied
        }
    }

    /// Re-check Input Monitoring TCC and update Settings UI status.
    func refreshInputMonitoringState() {
        inputMonitoringState = Permissions.hasInputMonitoringAccess() ? .granted : .denied
    }

    func stop() {
        prepareForTeardown(hideHUD: true)
    }

    /// Cancels in-flight capture/network work and returns UI to a safe idle state.
    func prepareForTeardown(hideHUD: Bool = true) {
        hotkeyService.stopListening()
        hasStartedHotkey = false
        cancelInFlightWork(reason: "teardown", hideHUD: hideHUD)
        switch state {
        case .recording, .transcribing, .postProcessing, .copied, .error:
            state = .idle
            AppLogger.info("state=idle source=teardown")
        case .idle:
            break
        }
    }

    /// Dev/UI convenience: resets workflow to idle without touching history.
    func resetToIdle() {
        state = .idle
    }

    func restartHotkeyFromCurrentSettings() {
        guard !isWorkflowBusy else {
            AppLogger.info("hotkey_restart_skipped reason=workflow_busy")
            return
        }
        hotkeyService.stopListening()
        hasStartedHotkey = false
        start()
    }

    func copyJob(_ job: TranscriptJob, preferCleaned: Bool) {
        let candidates = preferCleaned
            ? [job.cleanedTranscript, job.rawTranscript, job.errorMessage]
            : [job.rawTranscript, job.errorMessage]
        guard let text = candidates.compactMap({ $0?.trimmingCharacters(in: .whitespacesAndNewlines) })
            .first(where: { !$0.isEmpty }) else { return }

        do {
            try copyToClipboard(text)
            hudService.showCopied(snippet: text)
        } catch {
            hudService.showError("Clipboard copy failed".loc)
        }
    }

    func deleteHistoryJob(_ jobID: UUID) {
        if let job = historyStore.jobs.first(where: { $0.id == jobID }) {
            pendingAudioStore.delete(fileName: job.pendingAudioFileName)
        }
        historyStore.delete(jobID: jobID)
    }

    func clearHistory() {
        for job in historyStore.jobs {
            pendingAudioStore.delete(fileName: job.pendingAudioFileName)
        }
        historyStore.clear()
    }

    func revealPendingAudio(for job: TranscriptJob) {
        pendingAudioStore.revealInFinder(fileName: job.pendingAudioFileName)
    }

    /// Re-uploads saved audio for a job that failed before a transcript existed.
    func retryTranscription(for job: TranscriptJob) async {
        if case .recording = state { return }
        guard !retryingJobIDs.contains(job.id) else { return }
        guard pipelineJobCount < Self.maxPipelineJobs else {
            hudService.showError("Busy — try Retry again in a moment".loc)
            return
        }

        guard job.canRetryTranscription,
              let audioURL = pendingAudioStore.resolve(fileName: job.pendingAudioFileName)
        else {
            AppLogger.error("retry_transcription_missing_audio")
            hudService.showError("Recording no longer available".loc)
            return
        }

        stateResetTask?.cancel()
        stateResetTask = nil

        if !isRecordingNow {
            state = .transcribing
            hudService.showProcessing("Transcribing…")
            AppLogger.info("state=transcribing source=retry_transcription")
        }

        // Retry is not tied to a capture session; bump so any stale press/release is ignored
        // while we are not mid-hold.
        if !isRecordingNow {
            captureSessionID &+= 1
        }
        retryingJobIDs.insert(job.id)
        enqueuePipelineJob(
            audioURL: audioURL,
            seedJob: job,
            deletePendingAudioOnCancel: false
        )
    }

    /// Settings → Preview HUD (success toast, not an error).
    func previewHUD() {
        hudService.showCopied(snippet: "Preview of copied text")
    }

    // MARK: - Workflow events

    /// Tap-to-record from the menu bar pill (press).
    func handleManualPressed() async {
        await handlePressed()
    }

    /// Tap-to-record from the menu bar pill (release / stop).
    func handleManualReleased() async {
        await handleReleased()
    }

    private func handlePressed() async {
        guard !isTestingMicrophone else { return }
        // Mic is exclusive, but transcription/cleanup run on a FIFO queue — allow a new
        // hold as soon as the previous take has been released.
        if case .recording = state { return }

        if pipelineJobCount >= Self.maxPipelineJobs {
            let appError = AppError.pipelineQueueFull
            // Don't interrupt an in-flight processing HUD with a sticky error state when
            // the pipeline is already busy; flash the HUD and stay pressable once a slot frees.
            AppLogger.error("state=error source=recording_preflight code=\(appError.code)")
            hudService.showError(appError.hudMessage)
            if case .idle = state {
                state = .error(appError)
                scheduleResetToIdle(after: 2.0)
            } else if case .copied = state {
                state = .error(appError)
                scheduleResetToIdle(after: 2.0)
            } else if case .error = state {
                state = .error(appError)
                scheduleResetToIdle(after: 2.0)
            }
            return
        }

        // Preflight: don't start mic if no API key is configured.
        let settings = settingsStore.settings
        let apiKeyReference = settings.apiKeyReference.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !apiKeyReference.isEmpty else {
            let appError = AppError.invalidAPIKey
            state = .error(appError)
            AppLogger.error("state=error source=recording_preflight code=\(appError.code)")
            hudService.showError(appError.hudMessage)
            scheduleResetToIdle(after: 3.0)
            maybePromptOpenSettings(for: appError)
            return
        }

        if settings.speechProvider.usesConfigurableBaseURL,
           let message = settings.customEndpointEvaluation.errorMessage {
            let appError = AppError.transcriptionFailed(message: message)
            state = .error(appError)
            AppLogger.error("state=error source=recording_preflight code=\(appError.code)")
            hudService.showError("Fix server address")
            scheduleResetToIdle(after: 3.0)
            NotificationCenter.default.post(name: .clipDictateOpenSettings, object: nil)
            return
        }

        let diskLevel = diskSpaceLevelOverride ?? DiskSpace.currentLevel()
        if diskLevel == .critical {
            let appError = AppError.insufficientDiskSpace
            state = .error(appError)
            AppLogger.error("state=error source=recording_preflight code=\(appError.code)")
            hudService.showError(appError.hudMessage)
            appendErrorJob(appError, duration: nil)
            scheduleResetToIdle(after: 3.0)
            return
        }

        stateResetTask?.cancel()
        stateResetTask = nil
        cancelRecordingAutoStop()

        captureSessionID &+= 1
        let sessionID = captureSessionID
        pendingReleaseSessionID = nil
        isStartingCapture = true
        microphoneFallbackName = nil
        state = .recording
        AppLogger.info("state=recording session=\(sessionID)")
        hudService.showRecording()

        do {
            try await audioCaptureService.startCapture()

            // Session superseded (teardown / newer press) while awaiting permission.
            guard sessionID == captureSessionID else {
                audioCaptureService.discardCapture()
                isStartingCapture = false
                return
            }

            isStartingCapture = false

            // Release arrived during permission/start — finish that session now.
            if pendingReleaseSessionID == sessionID {
                pendingReleaseSessionID = nil
                await beginTranscribeFromRecording(sessionID: sessionID, source: "recording_released_deferred")
                return
            }

            startRecordingElapsedTicker(sessionID: sessionID)
            scheduleRecordingAutoStop()
            if diskLevel == .low {
                hudService.updateRecordingCaption(DiskSpace.lowDiskHUDCaption)
                AppLogger.info("recording_disk_space level=low")
            }
        } catch is CancellationError {
            guard sessionID == captureSessionID else { return }
            isStartingCapture = false
            audioCaptureService.discardCapture()
            state = .idle
            hudService.hide()
            AppLogger.info("state=idle source=recording_start_cancelled")
        } catch let appError as AppError {
            guard sessionID == captureSessionID else { return }
            isStartingCapture = false
            pendingReleaseSessionID = nil
            audioCaptureService.discardCapture()
            state = .error(appError)
            AppLogger.error("state=error source=recording_start code=\(appError.code)")
            hudService.showError(appError.hudMessage)
            appendErrorJob(appError, duration: nil)
            cancelRecordingAutoStop()
            scheduleResetToIdle(after: 3.0)
            maybePromptOpenSettings(for: appError)
        } catch {
            guard sessionID == captureSessionID else { return }
            isStartingCapture = false
            pendingReleaseSessionID = nil
            audioCaptureService.discardCapture()
            let appError = DiskSpace.mapCaptureError(error)
            state = .error(appError)
            AppLogger.error("state=error source=recording_start code=\(appError.code)")
            hudService.showError(appError.hudMessage)
            appendErrorJob(appError, duration: nil)
            cancelRecordingAutoStop()
            scheduleResetToIdle(after: 3.0)
            maybePromptOpenSettings(for: appError)
        }
    }

    private func handleReleased() async {
        guard case .recording = state else { return }

        let sessionID = captureSessionID
        if isStartingCapture {
            // Capture still starting (often mic permission dialog). Defer stop until ready.
            pendingReleaseSessionID = sessionID
            AppLogger.info("recording_release_deferred session=\(sessionID)")
            return
        }

        await beginTranscribeFromRecording(sessionID: sessionID, source: "recording_released")
    }

    private func handleRecordingTimeout() async {
        guard case .recording = state else { return }
        guard !isStartingCapture else { return }
        await beginTranscribeFromRecording(sessionID: captureSessionID, source: "recording_timeout")
    }

    private func beginTranscribeFromRecording(sessionID: UInt64, source: String) async {
        guard sessionID == captureSessionID else { return }
        guard case .recording = state else { return }

        cancelRecordingAutoStop()
        // Leave `.recording` immediately so the next hold can start while this take uploads.
        state = .transcribing
        AppLogger.info("state=transcribing source=\(source) session=\(sessionID)")
        hudService.showProcessing("Transcribing…")

        await stopCaptureAndEnqueue(sessionID: sessionID)
    }

    private func scheduleRecordingAutoStop() {
        cancelRecordingAutoStopTask()

        let seconds = maxRecordingDurationSeconds
        guard seconds > 0 else { return }
        let softWarnAt = seconds - RecordingLimits.warningLeadSeconds
        let countdownStartAt = seconds - RecordingLimits.countdownLeadSeconds
        let sessionID = captureSessionID

        recordingAutoStopTask = Task { [weak self] in
            do {
                // Soft warning (~15s before max), then wait until the final countdown.
                if softWarnAt > 0, softWarnAt < countdownStartAt {
                    try await Task.sleep(nanoseconds: UInt64(softWarnAt * 1_000_000_000))
                    guard !Task.isCancelled else { return }
                    await self?.showRecordingLimitWarningIfCurrent(sessionID: sessionID)
                    let untilCountdown = countdownStartAt - softWarnAt
                    if untilCountdown > 0 {
                        try await Task.sleep(nanoseconds: UInt64(untilCountdown * 1_000_000_000))
                    }
                } else if countdownStartAt > 0 {
                    try await Task.sleep(nanoseconds: UInt64(countdownStartAt * 1_000_000_000))
                }

                // Intentional 3…2…1 so auto-stop does not feel like a crash.
                let ticks = max(1, Int(RecordingLimits.countdownLeadSeconds.rounded(.down)))
                for remaining in stride(from: ticks, through: 1, by: -1) {
                    guard !Task.isCancelled else { return }
                    await self?.showRecordingCountdownIfCurrent(
                        sessionID: sessionID,
                        secondsRemaining: remaining
                    )
                    try await Task.sleep(nanoseconds: 1_000_000_000)
                }
            } catch {
                return
            }
            guard !Task.isCancelled else { return }
            await self?.handleRecordingTimeoutIfCurrent(sessionID: sessionID)
        }
    }

    private func showRecordingLimitWarningIfCurrent(sessionID: UInt64) async {
        guard sessionID == captureSessionID else { return }
        guard case .recording = state else { return }
        hudService.updateRecordingCaption(RecordingLimits.approachingLimitHUDMessage)
        AppLogger.info("recording_limit_warning session=\(sessionID)")
    }

    private func showRecordingCountdownIfCurrent(sessionID: UInt64, secondsRemaining: Int) async {
        guard sessionID == captureSessionID else { return }
        guard case .recording = state else { return }
        hudService.updateRecordingCaption(RecordingLimits.countdownHUDMessage(secondsRemaining: secondsRemaining))
        AppLogger.info("recording_limit_countdown remaining=\(secondsRemaining) session=\(sessionID)")
    }

    private func handleRecordingTimeoutIfCurrent(sessionID: UInt64) async {
        guard sessionID == captureSessionID else { return }
        await handleRecordingTimeout()
    }

    private func cancelRecordingAutoStopTask() {
        recordingAutoStopTask?.cancel()
        recordingAutoStopTask = nil
    }

    private func cancelRecordingAutoStop() {
        cancelRecordingAutoStopTask()
        cancelRecordingElapsedTicker()
    }

    private func startRecordingElapsedTicker(sessionID: UInt64) {
        recordingElapsedTask?.cancel()
        recordingStartedAt = Date()
        recordingElapsedSeconds = 0
        hudService.updateRecordingElapsed(0)
        recordingElapsedTask = Task { [weak self] in
            while !Task.isCancelled {
                do {
                    try await Task.sleep(nanoseconds: 250_000_000)
                } catch {
                    return
                }
                guard !Task.isCancelled else { return }
                self?.tickRecordingElapsedIfCurrent(sessionID: sessionID)
            }
        }
    }

    private func tickRecordingElapsedIfCurrent(sessionID: UInt64) {
        guard sessionID == captureSessionID else { return }
        guard case .recording = state, let start = recordingStartedAt else { return }
        let elapsed = Date().timeIntervalSince(start)
        recordingElapsedSeconds = elapsed
        hudService.updateRecordingElapsed(elapsed)
    }

    private func cancelRecordingElapsedTicker() {
        recordingElapsedTask?.cancel()
        recordingElapsedTask = nil
        recordingStartedAt = nil
        recordingElapsedSeconds = 0
    }

    /// Stops the mic, promotes audio to pending storage, and enqueues FIFO transcription.
    /// Does not await the pipeline — a new hold can start immediately after this returns.
    private func stopCaptureAndEnqueue(sessionID: UInt64) async {
        do {
            try Task.checkCancellation()
            guard sessionID == captureSessionID else { return }

            let tempURL = try await audioCaptureService.stopCaptureAndGetTempFile()

            try Task.checkCancellation()
            guard sessionID == captureSessionID else {
                try? FileManager.default.removeItem(at: tempURL)
                return
            }

            let durationString = String(format: "%.3f", audioCaptureService.lastDurationSeconds)
            AppLogger.info("audio_captured duration_s=\(durationString)")

            var seedJob = TranscriptJob(
                audioDuration: audioCaptureService.lastDurationSeconds,
                sourceLanguage: settingsStore.settings.languageMode == .fixed ? settingsStore.settings.fixedLanguage.rawValue : "auto",
                status: TranscriptJobStatus.transcribing,
                modelUsed: settingsStore.settings.transcriptionModel,
                rawTranscript: nil,
                cleanedTranscript: nil,
                errorMessage: nil
            )

            do {
                let fileName = try pendingAudioStore.promote(tempURL: tempURL, jobID: seedJob.id)
                seedJob.pendingAudioFileName = fileName
            } catch {
                try? FileManager.default.removeItem(at: tempURL)
                throw DiskSpace.mapCaptureError(error)
            }

            guard let audioURL = pendingAudioStore.resolve(fileName: seedJob.pendingAudioFileName) else {
                throw AppError.transcriptionFailed(message: "Recording file is missing.")
            }

            // User may already be holding again; recording HUD wins over processing.
            if !isRecordingNow {
                state = .transcribing
                hudService.showProcessing("Transcribing…")
            }

            enqueuePipelineJob(
                audioURL: audioURL,
                seedJob: seedJob,
                deletePendingAudioOnCancel: true
            )
        } catch is CancellationError {
            AppLogger.info("transcribe_flow_cancelled session=\(sessionID) phase=capture")
            audioCaptureService.discardCapture()
            if sessionID == captureSessionID, !isRecordingNow {
                switch state {
                case .transcribing, .postProcessing:
                    state = .idle
                    hudService.hide()
                default:
                    break
                }
            }
        } catch let appError as AppError {
            guard sessionID == captureSessionID else { return }
            if case .microphoneNoInput = appError {
                selectBuiltInMicrophoneFallback()
            }
            recordFailedJob(nil, error: appError, duration: audioCaptureService.lastDurationSeconds)
            if isRecordingNow {
                AppLogger.error("capture_error_while_recording code=\(appError.code)")
                return
            }
            state = .error(appError)
            AppLogger.error("state=error source=transcribe_flow phase=capture code=\(appError.code)")
            hudService.showError(appError.hudMessage)
            scheduleResetToIdle(after: 3.0)
            maybePromptOpenSettings(for: appError)
        } catch {
            guard sessionID == captureSessionID else { return }
            let appError = AppError.unknown(underlying: error)
            recordFailedJob(nil, error: appError, duration: audioCaptureService.lastDurationSeconds)
            if isRecordingNow {
                AppLogger.error("capture_error_while_recording code=\(appError.code)")
                return
            }
            state = .error(appError)
            AppLogger.error("state=error source=transcribe_flow phase=capture code=\(appError.code)")
            hudService.showError(appError.hudMessage)
            scheduleResetToIdle(after: 3.0)
        }
    }

    private func enqueuePipelineJob(
        audioURL: URL,
        seedJob: TranscriptJob,
        deletePendingAudioOnCancel: Bool
    ) {
        pipelineQueue.append(
            PipelineQueueItem(
                audioURL: audioURL,
                seedJob: seedJob,
                deletePendingAudioOnCancel: deletePendingAudioOnCancel
            )
        )
        AppLogger.info("pipeline_enqueued depth=\(pipelineJobCount)")
        startPipelineDrainIfNeeded()
    }

    private func startPipelineDrainIfNeeded() {
        guard pipelineDrainTask == nil else { return }
        pipelineDrainTask = Task { @MainActor [weak self] in
            await self?.drainPipelineQueue()
        }
    }

    private func drainPipelineQueue() async {
        while !Task.isCancelled {
            guard !pipelineQueue.isEmpty else { break }
            let item = pipelineQueue.removeFirst()
            isProcessingPipelineHead = true

            if !isRecordingNow {
                state = .transcribing
                hudService.showProcessing("Transcribing…")
                AppLogger.info("state=transcribing source=pipeline_drain")
            }

            await runTranscriptionPipeline(
                sessionID: 0,
                requireSessionMatch: false,
                audioURL: item.audioURL,
                seedJob: item.seedJob,
                deletePendingAudioOnCancel: item.deletePendingAudioOnCancel
            )

            isProcessingPipelineHead = false
            retryingJobIDs.remove(item.seedJob.id)
        }
        pipelineDrainTask = nil
    }

    /// Shared upload → cleanup → clipboard path for a fresh capture or Retry transcription.
    private func runTranscriptionPipeline(
        sessionID: UInt64,
        requireSessionMatch: Bool,
        audioURL: URL,
        seedJob: TranscriptJob,
        deletePendingAudioOnCancel: Bool
    ) async {
        var job: TranscriptJob? = seedJob
        var workingJob = seedJob
        workingJob.status = .transcribing
        workingJob.errorMessage = nil
        workingJob.cleanedTranscript = nil
        workingJob.verbatimGuardRejection = nil
        workingJob.spokenInstruction = nil
        workingJob.instructionContent = nil
        workingJob.rawTranscript = nil
        workingJob.modelUsed = settingsStore.settings.transcriptionModel
        job = workingJob

        do {
            try Task.checkCancellation()
            if requireSessionMatch {
                guard sessionID == captureSessionID else { return }
            }

            let transcription = try await transcriptionClient.transcribe(
                audioURL: audioURL,
                job: workingJob,
                settings: settingsStore.settings
            )
            workingJob = transcription.job
            // Keep the pending audio reference across the API response.
            workingJob.pendingAudioFileName = seedJob.pendingAudioFileName
            try Task.checkCancellation()
            if requireSessionMatch {
                guard sessionID == captureSessionID else { return }
            }
            job = workingJob

            workingJob = Self.routeSpokenInstruction(in: workingJob, settings: settingsStore.settings)
            job = workingJob

            let pendingTranscriptionUsage = transcription.usage
            var pendingCleanupUsage: RecordedAPIUsage?

            let runsSpokenInstruction = workingJob.spokenInstruction != nil
            if runsSpokenInstruction || settingsStore.settings.cleanupEnabled {
                if !isRecordingNow {
                    state = .postProcessing
                    let source = runsSpokenInstruction ? "spoken_instruction" : "cleanup_enabled"
                    AppLogger.info("state=postProcessing source=\(source)")
                    hudService.showProcessing(runsSpokenInstruction ? "Following instruction…" : "Cleaning up…")
                }
                do {
                    let cleanup = try await cleanupService.cleanup(job: workingJob, settings: settingsStore.settings)
                    workingJob = cleanup.job
                    workingJob.pendingAudioFileName = seedJob.pendingAudioFileName
                    pendingCleanupUsage = cleanup.usage
                    try Task.checkCancellation()
                    if requireSessionMatch {
                        guard sessionID == captureSessionID else { return }
                    }
                    workingJob = discardingInjectedRewrite(workingJob)
                    job = workingJob
                } catch is CancellationError {
                    throw CancellationError()
                } catch {
                    AppLogger.error("cleanup_fallback source=transcribe_flow reason=\((error as? AppError)?.code ?? "unknown")")
                    workingJob.cleanedTranscript = nil
                    workingJob.errorMessage = nil
                    job = workingJob
                }
            }

            if settingsStore.settings.correctionsEnabled,
               !settingsStore.settings.corrections.isEmpty,
               let rawOrClean = (workingJob.cleanedTranscript ?? workingJob.rawTranscript) {
                let input = rawOrClean
                let corrected = correctionService.applyCorrections(to: input, rules: settingsStore.settings.corrections)
                if !corrected.trimmingCharacters(in: CharacterSet.whitespacesAndNewlines).isEmpty,
                   corrected != input {
                    if !isRecordingNow {
                        state = .postProcessing
                    }
                    workingJob.cleanedTranscript = corrected
                    job = workingJob
                }
            }

            let trimmedFinalString = Self.preferredClipboardText(from: workingJob)
            guard !trimmedFinalString.isEmpty else {
                workingJob.errorMessage = Self.userFacingErrorMessage(
                    for: .emptyTranscript,
                    hasPendingAudio: workingJob.pendingAudioFileName != nil
                )
                workingJob.status = .error
                job = workingJob
                lastJob = workingJob
                throw AppError.emptyTranscript
            }

            usageStore.record(pendingTranscriptionUsage)
            if let pendingCleanupUsage {
                usageStore.record(pendingCleanupUsage)
            }

            try copyToClipboard(trimmedFinalString)

            let pendingName = workingJob.pendingAudioFileName
            workingJob.status = .copied
            workingJob.errorMessage = nil
            workingJob.pendingAudioFileName = nil
            pendingAudioStore.delete(fileName: pendingName)
            _ = historyStore.upsert(job: workingJob, keepLast: settingsStore.settings.historyLength)
            pruneOrphanPendingAudio()

            lastJob = workingJob
            job = workingJob

            if isRecordingNow {
                // Clipboard still updates in speak order; keep the recording HUD.
                AppLogger.info("clipboard_updated_while_recording job_status=copied")
            } else {
                hudService.showCopied(snippet: trimmedFinalString)
                state = .copied
                AppLogger.info("state=copied job_status=\(workingJob.status.rawValue)")
                if pipelineQueue.isEmpty {
                    scheduleResetToIdle(after: 1.2)
                }
            }
        } catch is CancellationError {
            AppLogger.info("transcribe_flow_cancelled session=\(sessionID)")
            audioCaptureService.discardCapture()
            if deletePendingAudioOnCancel {
                pendingAudioStore.delete(fileName: seedJob.pendingAudioFileName)
            } else if var existing = job {
                // Keep audio for a manual Retry after an interrupted retry attempt.
                existing.status = .error
                existing.errorMessage = Self.userFacingErrorMessage(
                    for: .transcriptionFailed(message: "Transcription interrupted."),
                    hasPendingAudio: true
                )
                existing.pendingAudioFileName = seedJob.pendingAudioFileName
                lastJob = existing
                _ = historyStore.upsert(job: existing, keepLast: settingsStore.settings.historyLength)
            }
            if (!requireSessionMatch || sessionID == captureSessionID), !isRecordingNow {
                switch state {
                case .transcribing, .postProcessing:
                    state = .idle
                    hudService.hide()
                default:
                    break
                }
            }
        } catch let appError as AppError {
            if requireSessionMatch, sessionID != captureSessionID { return }
            recordFailedJob(job ?? seedJob, error: appError, duration: seedJob.audioDuration)
            if isRecordingNow {
                AppLogger.error("pipeline_error_while_recording code=\(appError.code)")
            } else {
                state = .error(appError)
                AppLogger.error("state=error source=transcribe_flow code=\(appError.code)")
                hudService.showError(appError.hudMessage)
                if pipelineQueue.isEmpty {
                    scheduleResetToIdle(after: 3.0)
                }
                maybePromptOpenSettings(for: appError)
            }
        } catch {
            if requireSessionMatch, sessionID != captureSessionID { return }
            let appError = AppError.unknown(underlying: error)
            recordFailedJob(job ?? seedJob, error: appError, duration: seedJob.audioDuration)
            if isRecordingNow {
                AppLogger.error("pipeline_error_while_recording code=\(appError.code)")
            } else {
                state = .error(appError)
                AppLogger.error("state=error source=transcribe_flow code=\(appError.code)")
                hudService.showError(appError.hudMessage)
                if pipelineQueue.isEmpty {
                    scheduleResetToIdle(after: 3.0)
                }
            }
        }
    }

    private func recordFailedJob(_ job: TranscriptJob?, error: AppError, duration: TimeInterval?) {
        let hasPending: Bool
        if let job {
            hasPending = job.pendingAudioFileName != nil
                && pendingAudioStore.resolve(fileName: job.pendingAudioFileName) != nil
        } else {
            hasPending = false
        }
        let message = Self.userFacingErrorMessage(for: error, hasPendingAudio: hasPending)

        if var existingJob = job {
            existingJob.status = .error
            existingJob.errorMessage = message
            lastJob = existingJob
            _ = historyStore.upsert(job: existingJob, keepLast: settingsStore.settings.historyLength)
            pruneOrphanPendingAudio()
        } else {
            appendErrorJob(error, duration: duration, messageOverride: message)
        }
    }

    private static func userFacingErrorMessage(for error: AppError, hasPendingAudio: Bool) -> String {
        let base = error.userFacingMessage
        guard hasPendingAudio else { return base }
        switch error {
        case .networkFailure, .timeout, .transcriptionFailed, .emptyTranscript, .rateLimited, .unknown:
            return base + " Retry from History."
        default:
            return base
        }
    }

    private func pruneOrphanPendingAudio() {
        let keep = Set(historyStore.jobs.compactMap(\.pendingAudioFileName))
        pendingAudioStore.prune(keepingFileNames: keep)
    }

    /// Re-runs only the cleanup step for an existing history job.
    /// Used when cleanup fails after transcription succeeded.
    func retryCleanup(for job: TranscriptJob) async {
        if case .recording = state { return }
        guard !retryingJobIDs.contains(job.id) else { return }
        // Avoid fighting the FIFO audio pipeline for HUD / clipboard ownership.
        guard pipelineJobCount == 0 else {
            hudService.showError("Busy — try Retry again in a moment".loc)
            return
        }
        switch state {
        case .idle, .copied, .error:
            break
        case .recording, .transcribing, .postProcessing:
            hudService.showError("Busy — try Retry again in a moment".loc)
            return
        }
        let retriesSpokenInstruction = job.spokenInstruction != nil
        guard settingsStore.settings.cleanupEnabled || retriesSpokenInstruction else { return }

        guard let raw = job.rawTranscript,
              !raw.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        else { return }

        stateResetTask?.cancel()
        stateResetTask = nil

        retryingJobIDs.insert(job.id)
        defer { retryingJobIDs.remove(job.id) }
        state = .postProcessing
        hudService.showProcessing(retriesSpokenInstruction ? "Following instruction…" : "Cleaning up…")

        var workingJob = job
        workingJob.status = .postProcessing
        workingJob.cleanedTranscript = nil
        workingJob.verbatimGuardRejection = nil
        workingJob.errorMessage = nil

        do {
            let cleanup = try await cleanupService.cleanup(job: workingJob, settings: settingsStore.settings)
            workingJob = discardingInjectedRewrite(cleanup.job)
            usageStore.record(cleanup.usage)

            // Local deterministic corrections ("memory") after cleanup.
            if settingsStore.settings.correctionsEnabled,
               !settingsStore.settings.corrections.isEmpty,
               let rawOrClean = (workingJob.cleanedTranscript ?? workingJob.rawTranscript) {
                let input = rawOrClean
                let corrected = correctionService.applyCorrections(to: input, rules: settingsStore.settings.corrections)
                if !corrected.trimmingCharacters(in: CharacterSet.whitespacesAndNewlines).isEmpty,
                   corrected != input {
                    workingJob.cleanedTranscript = corrected
                }
            }

            let trimmedFinalString = Self.preferredClipboardText(from: workingJob)
            guard !trimmedFinalString.isEmpty else {
                workingJob.status = .error
                workingJob.errorMessage = AppError.emptyTranscript.userFacingMessage
                lastJob = workingJob
                throw AppError.emptyTranscript
            }

            try copyToClipboard(trimmedFinalString)
            hudService.showCopied(snippet: trimmedFinalString)

            workingJob.status = .copied
            workingJob.errorMessage = nil
            _ = historyStore.upsert(job: workingJob, keepLast: settingsStore.settings.historyLength)
            lastJob = workingJob
            state = .copied
            AppLogger.info("state=copied source=retry_cleanup")
            scheduleResetToIdle(after: 1.2)
        } catch let appError as AppError {
            // Critical: leave `.postProcessing` so hotkey / UI are not stuck forever.
            workingJob.status = .error
            workingJob.errorMessage = appError.userFacingMessage
            lastJob = workingJob
            _ = historyStore.upsert(job: workingJob, keepLast: settingsStore.settings.historyLength)
            state = .error(appError)
            AppLogger.error("state=error source=retry_cleanup code=\(appError.code)")

            hudService.showError(appError.hudMessage)
            scheduleResetToIdle(after: 3.0)
            maybePromptOpenSettings(for: appError)
        } catch {
            state = .error(.unknown(underlying: error))
            hudService.showError("Unexpected error".loc)
            scheduleResetToIdle(after: 3.0)
        }
    }

    /// Pulls an explicitly marked instruction out of the transcript so it is handled
    /// deliberately instead of leaking into the clipboard as already-executed output.
    /// `rawTranscript` keeps the full verbatim text as the audit trail and fallback.
    private static func routeSpokenInstruction(in job: TranscriptJob, settings: AppSettings) -> TranscriptJob {
        guard settings.spokenInstructionMode.allowsSpokenInstructions,
              let raw = job.rawTranscript
        else { return job }

        let parsed = SpokenInstructionParser.parse(
            transcript: raw,
            triggerPhrase: settings.instructionTriggerPhrase
        )
        guard let instruction = parsed.instruction else { return job }

        var routed = job
        routed.spokenInstruction = instruction
        routed.instructionContent = parsed.content
        AppLogger.info("spoken_instruction_detected instruction_chars=\(instruction.count) content_chars=\(parsed.content.count)")
        return routed
    }

    /// Drops post-processing output that stopped resembling what was said, so a spoken
    /// "write an email about…" cannot silently replace the dictation on the clipboard.
    private func discardingInjectedRewrite(_ job: TranscriptJob) -> TranscriptJob {
        guard settingsStore.settings.verbatimGuardEnabled else { return job }
        // In instruction mode the rewrite is exactly what the user asked for.
        guard job.spokenInstruction == nil else { return job }
        guard let raw = job.rawTranscript, let candidate = job.cleanedTranscript else { return job }

        let tolerance: VerbatimGuard.Tolerance = settingsStore.settings.cleanupPreset == .custom
            ? .operatorTransform
            : .cleanupOnly

        guard case .rejected(let reason) = VerbatimGuard.evaluate(
            raw: raw,
            candidate: candidate,
            tolerance: tolerance
        ) else { return job }

        AppLogger.error("verbatim_guard_rejected reason=\(reason) preset=\(settingsStore.settings.cleanupPreset.rawValue)")
        var guarded = job
        guarded.cleanedTranscript = nil
        guarded.verbatimGuardRejection = reason
        return guarded
    }

    private func copyToClipboard(_ text: String) throws {
        let output: String
        if settingsStore.settings.pasteReadyMode {
            output = PasteReadyNormalizer.normalize(text)
        } else {
            output = text
        }
        try clipboardService.copyPlainTextToSystemClipboard(output)
    }

    /// Non-empty cleaned transcript wins; otherwise fall back to raw (never shadow with blank cleaned).
    private static func preferredClipboardText(from job: TranscriptJob) -> String {
        let cleaned = job.cleanedTranscript?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        if !cleaned.isEmpty { return cleaned }
        return job.rawTranscript?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
    }

    private func maybePromptOpenSettings(for error: AppError) {
        switch error {
        case .invalidAPIKey, .insufficientQuota, .modelUnavailable:
            NotificationCenter.default.post(name: .clipDictateOpenSettings, object: nil)
        case .inputMonitoringDenied:
            NotificationCenter.default.post(name: .clipDictateOpenSettings, object: nil)
            Permissions.requestInputMonitoringAccess()
            Permissions.openInputMonitoringSettings()
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) {
                Permissions.revealApplicationBundle()
            }
        case .microphoneDenied:
            NotificationCenter.default.post(name: .clipDictateOpenSettings, object: nil)
            Permissions.openMicrophoneSettings()
        default:
            break
        }
    }

    private func registerLifecycleObserversIfNeeded() {
        guard !didRegisterLifecycleObservers else { return }
        didRegisterLifecycleObservers = true

        let workspace = NSWorkspace.shared.notificationCenter
        workspace.addObserver(
            forName: NSWorkspace.willSleepNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                self?.handleSystemSleep()
            }
        }
        workspace.addObserver(
            forName: NSWorkspace.didWakeNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                self?.handleSystemWake()
            }
        }
        NotificationCenter.default.addObserver(
            forName: NSApplication.willTerminateNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                self?.prepareForTeardown(hideHUD: true)
            }
        }
    }

    private func handleSystemSleep() {
        AppLogger.info("lifecycle=will_sleep state_cancel")
        prepareForTeardown(hideHUD: true)
    }

    private func handleSystemWake() {
        AppLogger.info("lifecycle=did_wake restart_hotkey")
        // Ensure we are not stuck in a busy UI state after sleep cancelled mid-flight.
        prepareForTeardown(hideHUD: true)
        hotkeyService.resetHoldState()
        restartHotkeyFromCurrentSettings()
    }

    private func cancelInFlightWork(reason: String, hideHUD: Bool = true) {
        AppLogger.info("workflow_cancel reason=\(reason)")
        cancelRecordingAutoStop()
        stateResetTask?.cancel()
        stateResetTask = nil
        pipelineDrainTask?.cancel()
        pipelineDrainTask = nil
        for item in pipelineQueue {
            pendingAudioStore.delete(fileName: item.seedJob.pendingAudioFileName)
        }
        pipelineQueue.removeAll()
        retryingJobIDs.removeAll()
        isProcessingPipelineHead = false
        modelRefreshTask?.cancel()
        updateCheckTask?.cancel()
        updateCheckTask = nil
        pendingReleaseSessionID = nil
        isStartingCapture = false
        captureSessionID &+= 1
        audioCaptureService.discardCapture()
        hotkeyService.resetHoldState()
        if hideHUD {
            hudService.hide()
        }
    }

    private func syncLaunchAtLoginFromSystem() {
        let systemEnabled = LaunchAtLoginService.isEnabled
        if settingsStore.settings.launchAtLogin != systemEnabled {
            settingsStore.update { $0.launchAtLogin = systemEnabled }
        }
    }

    private func scheduleResetToIdle(after seconds: Double) {
        stateResetTask?.cancel()
        stateResetTask = Task { @MainActor in
            let nanos = UInt64(seconds * 1_000_000_000)
            do {
                try await Task.sleep(nanoseconds: nanos)
            } catch {
                return
            }
            guard !Task.isCancelled else { return }
            // Only reset if we haven't moved to another state since scheduling.
            switch state {
            case .copied, .error:
                state = .idle
            default:
                break
            }
        }
    }

    private func appendErrorJob(_ appError: AppError, duration: TimeInterval?, messageOverride: String? = nil) {
        let errorJob = TranscriptJob(
            audioDuration: duration,
            sourceLanguage: settingsStore.settings.languageMode == .fixed ? settingsStore.settings.fixedLanguage.rawValue : "auto",
            status: .error,
            modelUsed: settingsStore.settings.transcriptionModel,
            rawTranscript: nil,
            cleanedTranscript: nil,
            errorMessage: messageOverride ?? appError.userFacingMessage
        )
        historyStore.append(job: errorJob, keepLast: settingsStore.settings.historyLength)
        pruneOrphanPendingAudio()
        lastJob = errorJob
    }
}
