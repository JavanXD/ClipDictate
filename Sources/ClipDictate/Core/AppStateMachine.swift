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

    let settingsStore: SettingsStore
    let historyStore: HistoryStore

    private let hotkeyService: HotkeyService
    private let audioCaptureService: AudioCaptureService
    private let transcriptionClient: OpenAITranscriptionClient
    private let cleanupService: TranscriptCleanupService
    private let clipboardService: ClipboardService
    private let hudService: HUDService
    private var hasStartedHotkey = false

    init(
        settingsStore: SettingsStore? = nil,
        historyStore: HistoryStore? = nil,
        hotkeyService: HotkeyService? = nil,
        audioCaptureService: AudioCaptureService? = nil,
        transcriptionClient: OpenAITranscriptionClient = .init(),
        cleanupService: TranscriptCleanupService = .init(),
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
        self.clipboardService = clipboardService
        self.hudService = hudService ?? TransientHUDService(showEnabled: { resolvedSettingsStore.settings.showHUD })

        // Ensure global hotkey listening starts even if the popover isn't opened.
        DispatchQueue.main.async { [weak self] in
            self?.start()
        }
    }

    func start() {
        guard !hasStartedHotkey else { return }
        hasStartedHotkey = true

        // Real global hotkey wiring comes in Phase 2.
        // This scaffold exposes a manual trigger in the menu for now.
        let shortcut = HotkeyShortcut.parse(from: settingsStore.settings.pushToTalkShortcut)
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
                    self?.state = .error(error)
                    self?.hudService.showError(error.userFacingMessage)
                }
            }
        )
    }

    func stop() {
        hotkeyService.stopListening()
        hasStartedHotkey = false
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
            hudService.showError("Clipboard copy failed")
        }
    }

    func deleteHistoryJob(_ jobID: UUID) {
        historyStore.delete(jobID: jobID)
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
        state = .recording
        hudService.showRecording()

        do {
            try await audioCaptureService.startCapture()
        } catch {
            state = .error(.microphoneDenied(underlying: error))
            hudService.showError("Microphone permission denied")
        }
    }

    private func handleReleased() async {
        guard case .recording = state else { return }
        state = .transcribing

        do {
            let audioURL = try await audioCaptureService.stopCaptureAndGetTempFile()
            defer { try? FileManager.default.removeItem(at: audioURL) }
            hudService.showProcessing("Transcribing…")

            var job = TranscriptJob(
                audioDuration: audioCaptureService.lastDurationSeconds,
                sourceLanguage: settingsStore.settings.languageMode == .fixed ? settingsStore.settings.fixedLanguage.rawValue : "auto",
                status: TranscriptJobStatus.transcribing,
                modelUsed: settingsStore.settings.transcriptionModel,
                rawTranscript: nil,
                cleanedTranscript: nil,
                errorMessage: nil
            )
            lastJob = job

            job = try await transcriptionClient.transcribe(audioURL: audioURL, job: job, settings: settingsStore.settings)

            if settingsStore.settings.cleanupEnabled {
                state = .postProcessing
                hudService.showProcessing("Cleaning up…")
                job = try await cleanupService.cleanup(job: job, settings: settingsStore.settings)
            }

            // Only clipboard write after successful final result generation.
            let finalString = job.cleanedTranscript ?? job.rawTranscript ?? ""
            guard !finalString.trimmingCharacters(in: CharacterSet.whitespacesAndNewlines).isEmpty else {
                throw AppError.emptyTranscript
            }

            try clipboardService.copyPlainTextToSystemClipboard(finalString)
            hudService.showCopied()

            job.status = TranscriptJobStatus.copied
            historyStore.append(job: job, keepLast: settingsStore.settings.historyLength)

            lastJob = job
            state = .copied

            // Transient HUD auto-dismiss happens in the HUD service.
        } catch let appError as AppError {
            state = .error(appError)
            hudService.showError(appError.userFacingMessage)
        } catch {
            state = .error(.unknown(underlying: error))
            hudService.showError("Unexpected error")
        }
    }
}

