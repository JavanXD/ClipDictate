import Foundation
import SwiftUI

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
        self.hudService = hudService ?? TransientHUDService(showEnabled: { resolvedSettingsStore.settings.showHUD })

        // Ensure global hotkey listening starts even if the popover isn't opened.
        DispatchQueue.main.async { [weak self] in
            self?.start()
        }
    }

    /// Refreshes cached model availability based on the user's current API key.
    /// This keeps the model pickers relevant per-account.
    @MainActor
    func refreshModelAvailabilityIfPossible() {
        Task { await refreshModelAvailabilityIfPossibleAsync() }
    }

    /// Verifies the API key by calling `/v1/models` and updates `available*Models`.
    /// - Returns: `true` if the key is accepted by OpenAI.
    @MainActor
    func verifyAPIKeyAndLoadModels() async -> Bool {
        await refreshModelAvailabilityIfPossibleAsync()
        if case .ready = modelAvailabilityState {
            return true
        }
        return false
    }

    private func refreshModelAvailabilityIfPossibleAsync() async {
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
        guard !apiKeyReference.isEmpty else { return }

        modelAvailabilityState = .loading

        do {
            let apiKey = try APIKeyResolver.resolve(reference: apiKeyReference)
            let ids = try await openAIModelsClient.listModels(apiKey: apiKey)

            availableTranscriptionModels = candidatesTranscription.filter { ids.contains($0) }
            availableCleanupModels = candidatesCleanup.filter { ids.contains($0) }

            // Auto-repair selections if current ones aren't available.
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

            modelAvailabilityState = .ready
        } catch let appError as AppError {
            modelAvailabilityState = .error(appError.userFacingMessage)
        } catch {
            modelAvailabilityState = .error("Could not load available models.")
        }
    }

    func start() {
        guard !hasStartedHotkey else { return }
        hasStartedHotkey = true

        // Real global hotkey wiring comes in Phase 2.
        // This scaffold exposes a manual trigger in the menu for now.
        let shortcut = HotkeyShortcut.parse(from: settingsStore.settings.pushToTalkShortcut)
        inputMonitoringState = .unknown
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
                    self?.hudService.showError(error.userFacingMessage)
                }
            }
        )

        // If setup did not synchronously report a denial, treat it as available.
        if inputMonitoringState == .unknown {
            inputMonitoringState = .granted
        }
    }

    func stop() {
        hotkeyService.stopListening()
        hasStartedHotkey = false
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
        let text = preferCleaned ? (job.cleanedTranscript ?? job.rawTranscript) : job.rawTranscript
        guard let text,
              !text.trimmingCharacters(in: CharacterSet.whitespacesAndNewlines).isEmpty
        else { return }

        do {
            try clipboardService.copyPlainTextToSystemClipboard(text)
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
        guard case .idle = state else { return }
        // Prevent starting a recording when no API key can be resolved.
        guard hasResolvableAPIKey() else {
            let error = AppError.invalidAPIKey
            state = .error(error)
            hudService.showError(error.userFacingMessage)
            scheduleResetToIdle(after: 3.0)
            return
        }

        state = .recording
        hudService.showRecording()

        do {
            try await audioCaptureService.startCapture()
        } catch let appError as AppError {
            state = .error(appError)
            hudService.showError(appError.userFacingMessage)
            scheduleResetToIdle(after: 3.0)
        } catch {
            let appError = AppError.microphoneDenied(underlying: error)
            state = .error(appError)
            hudService.showError(appError.userFacingMessage)
            scheduleResetToIdle(after: 3.0)
        }
    }

    private func hasResolvableAPIKey() -> Bool {
        do {
            let key = try APIKeyResolver.resolve(reference: settingsStore.settings.apiKeyReference)
            return !key.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        } catch {
            return false
        }
    }

    private func handleReleased() async {
        guard case .recording = state else { return }
        state = .transcribing

        var job: TranscriptJob?

        do {
            let audioURL = try await audioCaptureService.stopCaptureAndGetTempFile()
            defer { try? FileManager.default.removeItem(at: audioURL) }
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
            lastJob = workingJob

            workingJob = try await transcriptionClient.transcribe(audioURL: audioURL, job: workingJob, settings: settingsStore.settings)
            job = workingJob

            if settingsStore.settings.cleanupEnabled {
                state = .postProcessing
                hudService.showProcessing("Cleaning up…")
                workingJob = try await cleanupService.cleanup(job: workingJob, settings: settingsStore.settings)
                job = workingJob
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

            try clipboardService.copyPlainTextToSystemClipboard(trimmedFinalString)
            hudService.showCopied()

            workingJob.status = .copied
            workingJob.errorMessage = nil
            historyStore.append(job: workingJob, keepLast: settingsStore.settings.historyLength)

            lastJob = workingJob
            job = workingJob
            state = .copied
            scheduleResetToIdle(after: 1.2)

            // Transient HUD auto-dismiss happens in the HUD service.
        } catch let appError as AppError {
            state = .error(appError)

            if var existingJob = job {
                existingJob.status = .error
                existingJob.errorMessage = appError.userFacingMessage
                lastJob = existingJob

                // If we already have raw transcription, keep it in history so the user can copy raw
                // (and retry cleanup if enabled).
                if existingJob.rawTranscript != nil {
                    _ = historyStore.upsert(job: existingJob, keepLast: settingsStore.settings.historyLength)
                }
            }

            hudService.showError(appError.userFacingMessage)
            scheduleResetToIdle(after: 3.0)
        } catch {
            state = .error(.unknown(underlying: error))
            hudService.showError("Unexpected error".loc)
            scheduleResetToIdle(after: 3.0)
        }
    }

    /// Re-runs only the cleanup step for an existing history job.
    /// Used when cleanup fails after transcription succeeded.
    func retryCleanup(for job: TranscriptJob) async {
        guard case .idle = state else { return }
        guard settingsStore.settings.cleanupEnabled else { return }

        guard let raw = job.rawTranscript,
              !raw.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        else { return }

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

            try clipboardService.copyPlainTextToSystemClipboard(trimmedFinalString)
            hudService.showCopied()

            workingJob.status = .copied
            workingJob.errorMessage = nil
            _ = historyStore.upsert(job: workingJob, keepLast: settingsStore.settings.historyLength)
            lastJob = workingJob
            state = .copied
            scheduleResetToIdle(after: 1.2)
        } catch let appError as AppError {
            workingJob.status = .error
            workingJob.errorMessage = appError.userFacingMessage
            lastJob = workingJob
            _ = historyStore.upsert(job: workingJob, keepLast: settingsStore.settings.historyLength)

            hudService.showError(appError.userFacingMessage)
            scheduleResetToIdle(after: 3.0)
        } catch {
            state = .error(.unknown(underlying: error))
            hudService.showError("Unexpected error".loc)
            scheduleResetToIdle(after: 3.0)
        }
    }

    private func scheduleResetToIdle(after seconds: Double) {
        stateResetTask?.cancel()
        stateResetTask = Task { @MainActor in
            let nanos = UInt64(seconds * 1_000_000_000)
            try? await Task.sleep(nanoseconds: nanos)
            guard Task.isCancelled == false else { return }
            // Only reset if we haven't moved to another state since scheduling.
            switch state {
            case .copied, .error:
                state = .idle
            default:
                break
            }
        }
    }
}

