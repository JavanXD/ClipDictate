import Foundation
import SwiftUI
import Combine
import AppKit

/// Central state machine for the V1 workflow.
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

    let settingsStore: SettingsStore
    let historyStore: HistoryStore

    private let hotkeyService: HotkeyService
    private let audioCaptureService: AudioCaptureService
    private let transcriptionClient: OpenAITranscriptionClient
    private let cleanupService: TranscriptCleanupService
    private let correctionService: TranscriptCorrectionService
    private let openAIModelsClient: OpenAIModelsClient
    private let clipboardService: ClipboardService
    private let hudService: HUDService
    private var hasStartedHotkey = false
    private var stateResetTask: Task<Void, Never>?
    private var recordingAutoStopTask: Task<Void, Never>?
    private var workflowTask: Task<Void, Never>?
    private var modelRefreshTask: Task<Void, Never>?
    private var modelRefreshGeneration: UInt64 = 0
    /// Monotonic session id so press/release/permission races cannot act on stale capture.
    private var captureSessionID: UInt64 = 0
    /// True while `startCapture` is awaiting mic permission / recorder start.
    private var isStartingCapture = false
    /// If release arrives during start, finish that session as soon as capture is ready.
    private var pendingReleaseSessionID: UInt64?
    private let maxRecordingDurationSeconds: TimeInterval = 30
    private var cancellables: Set<AnyCancellable> = []
    private var didRegisterLifecycleObservers = false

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

    init(
        settingsStore: SettingsStore? = nil,
        historyStore: HistoryStore? = nil,
        hotkeyService: HotkeyService? = nil,
        audioCaptureService: AudioCaptureService? = nil,
        transcriptionClient: OpenAITranscriptionClient = .init(),
        cleanupService: TranscriptCleanupService = .init(),
        correctionService: TranscriptCorrectionService = .init(),
        openAIModelsClient: OpenAIModelsClient = .init(),
        clipboardService: ClipboardService = SystemClipboardService(),
        hudService: HUDService? = nil
    ) {
        let resolvedSettingsStore = settingsStore ?? .init()
        let resolvedHistoryStore = historyStore ?? .init()
        self.settingsStore = resolvedSettingsStore
        self.historyStore = resolvedHistoryStore
        self.hotkeyService = hotkeyService ?? PressHoldGlobalHotkeyService()
        self.audioCaptureService = audioCaptureService ?? AVAudioEngineCaptureService()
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

        // Forward nested store updates so views bound to AppModel refresh immediately.
        resolvedSettingsStore.objectWillChange
            .sink { [weak self] _ in self?.objectWillChange.send() }
            .store(in: &cancellables)

        resolvedHistoryStore.objectWillChange
            .sink { [weak self] _ in self?.objectWillChange.send() }
            .store(in: &cancellables)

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

    private func refreshModelAvailabilityIfPossibleAsync() async {
        modelRefreshGeneration &+= 1
        let generation = modelRefreshGeneration

        let candidatesTranscription = [
            "gpt-4o-mini-transcribe",
            "gpt-4o-transcribe",
            "whisper-1"
        ]
        let candidatesCleanup = [
            "gpt-4o-mini",
            "gpt-4o"
        ]

        let apiKeyReference = settingsStore.settings.apiKeyReference
        guard !apiKeyReference.isEmpty else {
            guard generation == modelRefreshGeneration else { return }
            availableTranscriptionModels = []
            availableCleanupModels = []
            modelAvailabilityState = .idle
            apiKeyHealth = .missing
            return
        }

        guard APIKeyResolver.hasStoredKey(reference: apiKeyReference) else {
            guard generation == modelRefreshGeneration else { return }
            availableTranscriptionModels = []
            availableCleanupModels = []
            modelAvailabilityState = .idle
            apiKeyHealth = .missing
            return
        }

        modelAvailabilityState = .loading
        apiKeyHealth = .checking

        do {
            let apiKey = try APIKeyResolver.resolve(reference: apiKeyReference)
            let health = await openAIModelsClient.checkAccountHealth(apiKey: apiKey)
            guard generation == modelRefreshGeneration, !Task.isCancelled else { return }

            apiKeyHealth = health

            switch health.kind {
            case .ready(let ready):
                availableTranscriptionModels = ready.transcriptionModels
                availableCleanupModels = ready.cleanupModels
                modelAvailabilityState = .ready

                if !availableTranscriptionModels.isEmpty,
                   !availableTranscriptionModels.contains(settingsStore.settings.transcriptionModel),
                   let first = availableTranscriptionModels.first {
                    settingsStore.update { $0.transcriptionModel = first }
                }

                if !availableCleanupModels.isEmpty,
                   !availableCleanupModels.contains(settingsStore.settings.cleanupModel),
                   let first = availableCleanupModels.first {
                    settingsStore.update { $0.cleanupModel = first }
                }

            case .invalidKey(let detail), .noCredits(let detail), .error(let detail):
                availableTranscriptionModels = candidatesTranscription
                availableCleanupModels = candidatesCleanup
                modelAvailabilityState = .error(detail)

            case .idle, .checking, .missing:
                availableTranscriptionModels = []
                availableCleanupModels = []
                modelAvailabilityState = .idle
            }
        } catch let appError as AppError {
            guard generation == modelRefreshGeneration, !Task.isCancelled else { return }
            availableTranscriptionModels = []
            availableCleanupModels = []
            modelAvailabilityState = .error(appError.userFacingMessage)
            switch appError {
            case .invalidAPIKey:
                apiKeyHealth = APIKeyHealth(kind: .invalidKey(detail: appError.userFacingMessage))
            case .insufficientQuota(let detail):
                apiKeyHealth = APIKeyHealth(kind: .noCredits(detail: detail ?? appError.userFacingMessage))
            default:
                apiKeyHealth = APIKeyHealth(kind: .error(detail: appError.userFacingMessage))
            }
        } catch {
            guard generation == modelRefreshGeneration, !Task.isCancelled else { return }
            availableTranscriptionModels = []
            availableCleanupModels = []
            modelAvailabilityState = .error("Could not load available models.")
            apiKeyHealth = APIKeyHealth(kind: .error(detail: "Could not verify OpenAI account."))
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
        hotkeyService.stopListening()
        hasStartedHotkey = false
        start()
    }

    func copyJob(_ job: TranscriptJob, preferCleaned: Bool) {
        let candidate: String?
        if preferCleaned {
            candidate = job.cleanedTranscript ?? job.rawTranscript ?? job.errorMessage
        } else {
            candidate = job.rawTranscript ?? job.errorMessage
        }

        guard let text = candidate?.trimmingCharacters(in: .whitespacesAndNewlines),
              !text.isEmpty
        else { return }

        do {
            try copyToClipboard(text)
            hudService.showCopied()
        } catch {
            hudService.showError("Clipboard copy failed".loc)
        }
    }

    func deleteHistoryJob(_ jobID: UUID) {
        historyStore.delete(jobID: jobID)
    }

    /// Small helper for Settings to confirm HUD visibility while debugging UX.
    func previewHUD() {
        hudService.showError("HUD preview".loc)
    }

    // MARK: - Workflow events

    func handleManualPressedForDebug() async {
        await handlePressed()
    }

    func handleManualReleasedForDebug() async {
        await handleReleased()
    }

    private func handlePressed() async {
        // Allow immediate re-start after transient states like `.error` / `.copied`
        // even while HUD is still visible.
        switch state {
        case .recording, .transcribing, .postProcessing:
            return
        case .idle, .copied, .error:
            break
        }

        // Preflight: don't start mic if no API key is configured.
        let apiKeyReference = settingsStore.settings.apiKeyReference.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !apiKeyReference.isEmpty else {
            let appError = AppError.invalidAPIKey
            state = .error(appError)
            AppLogger.error("state=error source=recording_preflight code=\(appError.code)")
            hudService.showError(appError.hudMessage)
            scheduleResetToIdle(after: 3.0)
            maybePromptOpenSettings(for: appError)
            return
        }

        stateResetTask?.cancel()
        stateResetTask = nil
        cancelRecordingAutoStop()

        captureSessionID &+= 1
        let sessionID = captureSessionID
        pendingReleaseSessionID = nil
        isStartingCapture = true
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

            scheduleRecordingAutoStop()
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
            let appError = AppError.microphoneDenied(underlying: error)
            state = .error(appError)
            AppLogger.error("state=error source=recording_start code=\(appError.code)")
            hudService.showError(appError.hudMessage)
            appendErrorJob(appError, duration: nil)
            cancelRecordingAutoStop()
            scheduleResetToIdle(after: 3.0)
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
        state = .transcribing
        AppLogger.info("state=transcribing source=\(source) session=\(sessionID)")

        workflowTask?.cancel()
        let task = Task { @MainActor [weak self] in
            guard let self else { return }
            await self.stopCaptureAndTranscribe(sessionID: sessionID)
        }
        workflowTask = task
        await task.value
    }

    private func scheduleRecordingAutoStop() {
        cancelRecordingAutoStop()

        let seconds = maxRecordingDurationSeconds
        guard seconds > 0 else { return }
        let nanos = UInt64(seconds * 1_000_000_000)
        let sessionID = captureSessionID

        recordingAutoStopTask = Task { [weak self] in
            do {
                try await Task.sleep(nanoseconds: nanos)
            } catch {
                return
            }
            guard !Task.isCancelled else { return }
            await self?.handleRecordingTimeoutIfCurrent(sessionID: sessionID)
        }
    }

    private func handleRecordingTimeoutIfCurrent(sessionID: UInt64) async {
        guard sessionID == captureSessionID else { return }
        await handleRecordingTimeout()
    }

    private func cancelRecordingAutoStop() {
        recordingAutoStopTask?.cancel()
        recordingAutoStopTask = nil
    }

    private func stopCaptureAndTranscribe(sessionID: UInt64) async {
        var job: TranscriptJob?

        do {
            try Task.checkCancellation()
            guard sessionID == captureSessionID else { return }

            let audioURL = try await audioCaptureService.stopCaptureAndGetTempFile()
            defer { try? FileManager.default.removeItem(at: audioURL) }

            try Task.checkCancellation()
            guard sessionID == captureSessionID else { return }

            let durationString = String(format: "%.3f", audioCaptureService.lastDurationSeconds)
            AppLogger.info("audio_captured duration_s=\(durationString)")
            hudService.showProcessing("Transcribing…")

            var workingJob = TranscriptJob(
                audioDuration: audioCaptureService.lastDurationSeconds,
                sourceLanguage: settingsStore.settings.languageMode == .fixed ? settingsStore.settings.fixedLanguage.rawValue : "auto",
                status: TranscriptJobStatus.transcribing,
                modelUsed: settingsStore.settings.transcriptionModel,
                rawTranscript: nil,
                cleanedTranscript: nil,
                errorMessage: nil
            )
            job = workingJob

            workingJob = try await transcriptionClient.transcribe(audioURL: audioURL, job: workingJob, settings: settingsStore.settings)
            try Task.checkCancellation()
            guard sessionID == captureSessionID else { return }
            job = workingJob

            if settingsStore.settings.cleanupEnabled {
                state = .postProcessing
                AppLogger.info("state=postProcessing source=cleanup_enabled")
                hudService.showProcessing("Cleaning up…")
                do {
                    workingJob = try await cleanupService.cleanup(job: workingJob, settings: settingsStore.settings)
                    try Task.checkCancellation()
                    guard sessionID == captureSessionID else { return }
                    job = workingJob
                } catch is CancellationError {
                    throw CancellationError()
                } catch {
                    // Cleanup is optional relative to the raw transcript — fall back so the user still gets text.
                    AppLogger.error("cleanup_fallback source=transcribe_flow reason=\((error as? AppError)?.code ?? "unknown")")
                    workingJob.cleanedTranscript = nil
                    workingJob.errorMessage = nil
                    job = workingJob
                }
            }

            // Local deterministic corrections ("memory").
            if settingsStore.settings.correctionsEnabled,
               !settingsStore.settings.corrections.isEmpty,
               let rawOrClean = (workingJob.cleanedTranscript ?? workingJob.rawTranscript) {
                let input = rawOrClean
                let corrected = correctionService.applyCorrections(to: input, rules: settingsStore.settings.corrections)
                if !corrected.trimmingCharacters(in: CharacterSet.whitespacesAndNewlines).isEmpty,
                   corrected != input {
                    state = .postProcessing
                    workingJob.cleanedTranscript = corrected
                    job = workingJob
                }
            }

            // Only clipboard write after successful final result generation.
            let finalString = workingJob.cleanedTranscript ?? workingJob.rawTranscript ?? ""
            let trimmedFinalString = finalString.trimmingCharacters(in: CharacterSet.whitespacesAndNewlines)
            guard !trimmedFinalString.isEmpty else {
                workingJob.errorMessage = AppError.emptyTranscript.userFacingMessage
                workingJob.status = .error
                job = workingJob
                lastJob = workingJob
                throw AppError.emptyTranscript
            }

            try copyToClipboard(trimmedFinalString)
            hudService.showCopied()

            workingJob.status = .copied
            workingJob.errorMessage = nil
            historyStore.append(job: workingJob, keepLast: settingsStore.settings.historyLength)
            AppLogger.info("state=copied job_status=\(workingJob.status.rawValue)")

            lastJob = workingJob
            job = workingJob
            state = .copied
            scheduleResetToIdle(after: 1.2)

            // Transient HUD auto-dismiss happens in the HUD service.
        } catch is CancellationError {
            AppLogger.info("transcribe_flow_cancelled session=\(sessionID)")
            audioCaptureService.discardCapture()
            if sessionID == captureSessionID {
                switch state {
                case .transcribing, .postProcessing, .recording:
                    state = .idle
                    hudService.hide()
                default:
                    break
                }
            }
        } catch let appError as AppError {
            guard sessionID == captureSessionID else { return }
            state = .error(appError)
            AppLogger.error("state=error source=transcribe_flow code=\(appError.code)")

            if var existingJob = job {
                existingJob.status = .error
                existingJob.errorMessage = appError.userFacingMessage
                lastJob = existingJob
                _ = historyStore.upsert(job: existingJob, keepLast: settingsStore.settings.historyLength)
            } else {
                appendErrorJob(appError, duration: audioCaptureService.lastDurationSeconds)
            }

            hudService.showError(appError.hudMessage)
            scheduleResetToIdle(after: 3.0)
            maybePromptOpenSettings(for: appError)
        } catch {
            guard sessionID == captureSessionID else { return }
            let appError = AppError.unknown(underlying: error)
            state = .error(appError)
            AppLogger.error("state=error source=transcribe_flow code=\(appError.code)")
            appendErrorJob(appError, duration: audioCaptureService.lastDurationSeconds)
            hudService.showError(appError.hudMessage)
            scheduleResetToIdle(after: 3.0)
        }
    }

    /// Re-runs only the cleanup step for an existing history job.
    /// Used when cleanup fails after transcription succeeded.
    func retryCleanup(for job: TranscriptJob) async {
        switch state {
        case .idle, .copied, .error:
            break
        case .recording, .transcribing, .postProcessing:
            return
        }
        guard settingsStore.settings.cleanupEnabled else { return }

        guard let raw = job.rawTranscript,
              !raw.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        else { return }

        stateResetTask?.cancel()
        stateResetTask = nil

        state = .postProcessing
        hudService.showProcessing("Cleaning up…")

        var workingJob = job
        workingJob.status = .postProcessing
        workingJob.cleanedTranscript = nil
        workingJob.errorMessage = nil

        do {
            workingJob = try await cleanupService.cleanup(job: workingJob, settings: settingsStore.settings)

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

            let finalString = workingJob.cleanedTranscript ?? workingJob.rawTranscript ?? ""
            let trimmedFinalString = finalString.trimmingCharacters(in: CharacterSet.whitespacesAndNewlines)
            guard !trimmedFinalString.isEmpty else {
                workingJob.status = .error
                workingJob.errorMessage = AppError.emptyTranscript.userFacingMessage
                lastJob = workingJob
                throw AppError.emptyTranscript
            }

            try copyToClipboard(trimmedFinalString)
            hudService.showCopied()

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

    private func copyToClipboard(_ text: String) throws {
        let output: String
        if settingsStore.settings.pasteReadyMode {
            output = PasteReadyNormalizer.normalize(text)
        } else {
            output = text
        }
        try clipboardService.copyPlainTextToSystemClipboard(output)
    }

    private func maybePromptOpenSettings(for error: AppError) {
        switch error {
        case .invalidAPIKey, .insufficientQuota:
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
        workflowTask?.cancel()
        workflowTask = nil
        modelRefreshTask?.cancel()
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

    private func appendErrorJob(_ appError: AppError, duration: TimeInterval?) {
        let errorJob = TranscriptJob(
            audioDuration: duration,
            sourceLanguage: settingsStore.settings.languageMode == .fixed ? settingsStore.settings.fixedLanguage.rawValue : "auto",
            status: .error,
            modelUsed: settingsStore.settings.transcriptionModel,
            rawTranscript: nil,
            cleanedTranscript: nil,
            errorMessage: appError.userFacingMessage
        )
        historyStore.append(job: errorJob, keepLast: settingsStore.settings.historyLength)
        lastJob = errorJob
    }
}
