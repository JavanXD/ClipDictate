import SwiftUI
import AppKit
import AVFoundation

struct MenuBarRootView: View {
    @EnvironmentObject private var appModel: AppModel

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            header

            if let setupMessage {
                Button {
                    OpenSettingsRouter.openSettings()
                } label: {
                    Label(setupMessage, systemImage: "exclamationmark.triangle.fill")
                        .font(.footnote)
                        .foregroundStyle(.orange)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(8)
                        .background(Color.orange.opacity(0.12))
                        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                }
                .buttonStyle(.plain)
                .disabled(isBusyPhase)
                .help("Open Settings to finish setup")
            }

            if let updateBanner = updateAvailableBanner {
                Button {
                    OpenSettingsRouter.openSettings()
                } label: {
                    Label(updateBanner, systemImage: "arrow.down.circle")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(8)
                        .background(Color.primary.opacity(0.05))
                        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                }
                .buttonStyle(.plain)
                .disabled(isBusyPhase)
                .help("Open Settings → Updates")
            }

            pressedIndicator
                .animation(.easeInOut(duration: 0.12), value: uiPhase)

            lastCopySection

            HStack(spacing: 8) {
                Button {
                    OpenSettingsRouter.openSettings()
                } label: {
                    Label("Settings", systemImage: "gearshape")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
                .disabled(isBusyPhase)
                .opacity(isBusyPhase ? 0.7 : 1.0)

                Button {
                    AppDelegate.shared?.presentHistory()
                } label: {
                    Label("History", systemImage: "clock")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
                .disabled(isBusyPhase)
                .opacity(isBusyPhase ? 0.7 : 1.0)

                Button {
                    appModel.prepareForTeardown(hideHUD: true)
                    NSApp.terminate(nil)
                } label: {
                    Label("Quit", systemImage: "power")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
                .help("Quit the app")
            }
        }
        .padding(12)
        .frame(width: MenuBarPopoverLayout.width)
    }

    private var header: some View {
        HStack(alignment: .center, spacing: 10) {
            Image(systemName: uiPhase == .recording ? "mic.fill" : "mic")
                .foregroundStyle(uiPhase == .recording ? Color.red : Color.secondary)
            VStack(alignment: .leading, spacing: 1) {
                Text("ClipDictate")
                    .font(.headline)
                if let usage = usageSummaryText {
                    Text(usage)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
            }
            Spacer(minLength: 0)
            ShortcutKeycap(label: currentShortcut.compactUserLabel())
        }
    }

    private var updateAvailableBanner: String? {
        guard appModel.updateCheckStore.hasUndismissedUpdate,
              let update = appModel.updateCheckStore.availableUpdate else {
            return nil
        }
        return "Update \(update.version.marketing) available"
    }

    private var setupMessage: String? {
        var gaps: [String] = []
        if AVAudioApplication.shared.recordPermission != .granted {
            gaps.append("Microphone")
        }
        if appModel.inputMonitoringState != .granted {
            gaps.append("Input Monitoring")
        }
        let settings = appModel.settingsStore.settings
        if settings.speechProvider.usesConfigurableBaseURL,
           !settings.customEndpointEvaluation.isUsable {
            gaps.append("Server address")
        }
        switch appModel.apiKeyHealth.kind {
        case .missing, .invalidKey, .noCredits:
            if !settings.speechProvider.allowsMissingAPIKey {
                gaps.append("API key")
            }
        case .idle, .checking, .error:
            if !settings.speechProvider.allowsMissingAPIKey,
               !APIKeyResolver.hasStoredKey(reference: settings.apiKeyReference) {
                gaps.append("API key")
            }
        case .ready:
            break
        }
        guard !gaps.isEmpty else { return nil }
        return "Finish setup: " + gaps.joined(separator: ", ")
    }

    private var usageSummaryText: String? {
        let totals = appModel.usageStore.ledger.thisMonth
        guard totals.transcriptionCalls > 0 || totals.cleanupCalls > 0 else { return nil }
        let minutes = totals.audioMinutes
        let minutesText: String = {
            if minutes < 1 { return "\(Int((minutes * 60).rounded()))s" }
            if minutes < 10 { return String(format: "%.1f min", minutes) }
            return String(format: "%.0f min", minutes.rounded())
        }()
        let spend = totals.estimatedCostUSD
        let spendText = spend < 0.01 && spend > 0
            ? String(format: "$%.4f", spend)
            : String(format: "$%.2f", spend)
        return "This month \(minutesText) · ~\(spendText)"
    }

    private var currentShortcut: HotkeyShortcut {
        HotkeyShortcut.parse(from: appModel.settingsStore.settings.pushToTalkShortcut)
    }

    @ViewBuilder
    private var lastCopySection: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text("Last copy")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                Spacer(minLength: 0)
                if uiPhase == .copied {
                    Text(HUDCopiedSnippet.pasteHint)
                        .font(.caption.weight(.medium))
                        .foregroundStyle(.green)
                }
            }

            if let job = appModel.lastJob {
                lastJobRow(job)
            } else {
                Text("Hold \(currentShortcut.compactUserLabel()) to dictate. Text lands on the clipboard.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    @ViewBuilder
    private func lastJobRow(_ job: TranscriptJob) -> some View {
        let trimmedRaw = (job.rawTranscript ?? "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedCleaned = (job.cleanedTranscript ?? "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let fullTranscript = trimmedCleaned.isEmpty ? trimmedRaw : trimmedCleaned
        let hasDistinctCleaned = !trimmedCleaned.isEmpty && trimmedCleaned != trimmedRaw

        HStack(alignment: .top, spacing: 10) {
            VStack(alignment: .leading, spacing: 4) {
                if !fullTranscript.isEmpty {
                    Text(fullTranscript)
                        .font(.body)
                        .italic()
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                } else {
                    Text((job.errorMessage ?? "Not enough transcript captured. Try recording a bit longer.").loc)
                        .font(.footnote)
                        .foregroundStyle(.red)
                        .textSelection(.enabled)
                }
                if let duration = durationText(job.audioDuration) {
                    Text(duration)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
            }

            VStack(spacing: 6) {
                if !fullTranscript.isEmpty {
                    Button {
                        appModel.copyJob(job, preferCleaned: true)
                    } label: {
                        Image(systemName: "doc.on.clipboard")
                            .font(.system(size: 13))
                    }
                    .buttonStyle(.borderless)
                    .help(hasDistinctCleaned ? "Copy cleaned transcript" : "Copy transcript")

                    if hasDistinctCleaned {
                        Button {
                            appModel.copyJob(job, preferCleaned: false)
                        } label: {
                            Image(systemName: "doc.on.doc")
                                .font(.system(size: 13))
                        }
                        .buttonStyle(.borderless)
                        .help("Copy raw transcript")
                    }
                } else if let errorText = job.errorMessage?.trimmingCharacters(in: .whitespacesAndNewlines),
                          !errorText.isEmpty {
                    Button {
                        appModel.copyJob(job, preferCleaned: false)
                    } label: {
                        Image(systemName: "doc.on.clipboard")
                            .font(.system(size: 13))
                    }
                    .buttonStyle(.borderless)
                    .help("Copy error message")

                    if job.canRetryTranscription,
                       appModel.pendingAudioStore.resolve(fileName: job.pendingAudioFileName) != nil {
                        Button("Retry") {
                            Task { await appModel.retryTranscription(for: job) }
                        }
                        .buttonStyle(.borderless)
                        .help("Re-upload this recording for transcription")

                        Button {
                            appModel.revealPendingAudio(for: job)
                        } label: {
                            Image(systemName: "folder")
                                .font(.system(size: 13))
                        }
                        .buttonStyle(.borderless)
                        .help("Reveal recording in Finder")
                    }
                }
            }
        }
        .padding(8)
        .background(uiPhase == .copied ? Color.green.opacity(0.08) : Color.primary.opacity(0.04))
        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        .animation(.easeInOut(duration: 0.18), value: uiPhase)
    }

    private func durationText(_ duration: TimeInterval?) -> String? {
        guard let duration, duration > 0 else { return nil }
        let totalSeconds = Int(duration.rounded())
        let minutes = totalSeconds / 60
        let seconds = totalSeconds % 60
        if minutes > 0 {
            return "\(minutes)m \(seconds)s"
        }
        return "\(seconds)s"
    }

    @ViewBuilder
    private var pressedIndicator: some View {
        let isRecording = uiPhase == .recording
        let isCopied = uiPhase == .copied
        let title: String = switch uiPhase {
        case .idle: "Hold to dictate".loc
        case .recording: "Recording".loc
        case .transcribing: "Transcribing".loc
        case .postProcessing: "Cleaning up".loc
        case .copied: HUDCopiedSnippet.statusTitle.loc
        case .error: "Error".loc
        }
        let subtitle: String = {
            if isRecording { return "Release to transcribe".loc }
            if uiPhase == .transcribing { return "Please wait while audio is processed.".loc }
            if uiPhase == .postProcessing { return "Please wait while text cleanup runs.".loc }
            if isCopied {
                if let job = appModel.lastJob {
                    let text = (job.cleanedTranscript ?? job.rawTranscript ?? "")
                        .trimmingCharacters(in: .whitespacesAndNewlines)
                    let quoted = HUDCopiedSnippet.quotedSnippet(from: text)
                    if !quoted.isEmpty { return quoted }
                }
                return HUDCopiedSnippet.pasteHint.loc
            }
            if uiPhase == .error { return appModel.state.description }
            return "Release copies to the clipboard · paste with ⌘V"
        }()
        let titleColor: Color = {
            if isRecording { return .red }
            if isCopied { return Color.green.opacity(0.95) }
            return .primary
        }()
        let fillColor: Color = {
            if isRecording { return Color.red.opacity(0.20) }
            if isCopied { return Color.green.opacity(0.14) }
            return Color.secondary.opacity(0.10)
        }()
        let strokeColor: Color = {
            if isRecording { return Color.red.opacity(0.65) }
            if isCopied { return Color.green.opacity(0.45) }
            return Color.secondary.opacity(0.2)
        }()

        RoundedRectangle(cornerRadius: 12, style: .continuous)
            .fill(fillColor)
            .overlay(
                HStack(spacing: 10) {
                    Image(systemName: isRecording ? "mic.fill" : (isCopied ? "doc.on.clipboard" : "mic"))
                        .foregroundStyle(isRecording ? Color.red : (isCopied ? Color.green.opacity(0.95) : Color.secondary))
                    VStack(alignment: .leading, spacing: 2) {
                        Text(title)
                            .font(.subheadline)
                            .fontWeight(.semibold)
                            .foregroundStyle(titleColor)
                        Text(subtitle)
                            .font(.footnote)
                            .italic(isCopied)
                            .foregroundStyle(isCopied ? Color.primary.opacity(0.85) : Color.secondary)
                            .lineLimit(2)
                    }
                    Spacer(minLength: 0)
                    if isRecording {
                        Text(HUDRecordingElapsed.label(seconds: appModel.recordingElapsedSeconds))
                            .font(.system(.subheadline, design: .monospaced).weight(.medium))
                            .foregroundStyle(.red)
                    } else if isCopied {
                        Text("⌘V")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.green)
                    } else if uiPhase == .idle {
                        ShortcutKeycap(label: currentShortcut.compactUserLabel())
                    }
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 10)
            )
            .frame(minHeight: 62)
            .scaleEffect(isRecording ? 0.98 : 1.0)
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .stroke(strokeColor, lineWidth: 1)
            )
            .onTapGesture {
                if let event = NSApp.currentEvent, event.type == .rightMouseUp || event.type == .rightMouseDown {
                    return
                }
                if isRecording {
                    Task { await appModel.handleManualReleased() }
                } else if uiPhase == .idle || uiPhase == .copied || uiPhase == .error {
                    Task { await appModel.handleManualPressed() }
                }
            }
            .help(isRecording ? "Tap to stop and transcribe" : "Tap to record")
    }
}

private extension MenuBarRootView {
    enum Phase: Int {
        case idle = 0
        case recording = 1
        case transcribing = 2
        case postProcessing = 3
        case copied = 4
        case error = 5
    }

    var uiPhase: Phase {
        switch appModel.state {
        case .idle: return .idle
        case .recording: return .recording
        case .transcribing: return .transcribing
        case .postProcessing: return .postProcessing
        case .copied: return .copied
        case .error: return .error
        }
    }

    var isBusyPhase: Bool {
        switch uiPhase {
        case .recording, .transcribing, .postProcessing:
            return true
        case .idle, .copied, .error:
            return false
        }
    }
}

private extension AppWorkflowState {
    var description: String {
        switch self {
        case .idle: return "Idle".loc
        case .recording: return "Recording".loc
        case .transcribing: return "Transcribing".loc
        case .postProcessing: return "Cleaning up".loc
        case .copied: return "Copied".loc
        case .error(let err): return ("Error: ".loc + err.userFacingMessage)
        }
    }
}
