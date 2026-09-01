import SwiftUI
import AppKit

struct MenuBarRootView: View {
    @EnvironmentObject private var appModel: AppModel

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Image(systemName: uiPhase == .recording ? "mic.fill" : "mic")
                    .foregroundStyle(uiPhase == .recording ? Color.red : Color.secondary)
                Text("ClipDictate")
                    .font(.headline)
                Spacer()
            }

            pressedIndicator
                .animation(.easeInOut(duration: 0.12), value: uiPhase)

            HStack(spacing: 8) {
                if isBusyPhase {
                    ProgressView()
                        .controlSize(.small)
                }
                Text(statusLineText)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }

            VStack(alignment: .leading, spacing: 4) {
                Text("Last job:")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)

                if case .transcribing = appModel.state {
                    HStack(spacing: 8) {
                        ProgressView()
                            .controlSize(.small)
                        Text("Transcribing…")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                } else if case .postProcessing = appModel.state {
                    HStack(spacing: 8) {
                        ProgressView()
                            .controlSize(.small)
                        Text("Cleaning up…")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                } else if let job = appModel.lastJob {
                    let fullTranscript = (job.cleanedTranscript ?? job.rawTranscript ?? "")
                        .trimmingCharacters(in: .whitespacesAndNewlines)
                    HStack(alignment: .top) {
                        if !fullTranscript.isEmpty {
                            Text(fullTranscript)
                                .font(.body)
                                .lineLimit(nil)
                                .multilineTextAlignment(.leading)
                                .textSelection(.enabled)
                        } else {
                            Text((job.errorMessage ?? "Not enough transcript captured. Try recording a bit longer.").loc)
                                .font(.footnote)
                                .foregroundStyle(.red)
                                .lineLimit(nil)
                                .multilineTextAlignment(.leading)
                                .textSelection(.enabled)
                        }

                        VStack(spacing: 6) {
                            if !fullTranscript.isEmpty {
                                let trimmedRaw = (job.rawTranscript ?? "")
                                    .trimmingCharacters(in: .whitespacesAndNewlines)
                                let trimmedCleaned = (job.cleanedTranscript ?? "")
                                    .trimmingCharacters(in: .whitespacesAndNewlines)
                                let hasDistinctCleaned = !trimmedCleaned.isEmpty && trimmedCleaned != trimmedRaw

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
                            } else {
                                let errorText = (job.errorMessage ?? "")
                                    .trimmingCharacters(in: .whitespacesAndNewlines)
                                if !errorText.isEmpty {
                                    Button {
                                        appModel.copyJob(job, preferCleaned: false)
                                    } label: {
                                        Image(systemName: "doc.on.clipboard")
                                            .font(.system(size: 13))
                                    }
                                    .buttonStyle(.borderless)
                                    .help("Copy error message")
                                }
                            }
                        }
                    }
                } else {
                    Text("No jobs yet.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }

            HStack(spacing: 8) {
                Button("Settings") {
                    OpenSettingsRouter.openSettings()
                }
                .buttonStyle(.bordered)
                .frame(maxWidth: .infinity)
                .disabled(isBusyPhase)
                .opacity(isBusyPhase ? 0.7 : 1.0)

                Button("History") {
                    AppDelegate.shared?.presentHistory()
                }
                .buttonStyle(.bordered)
                .frame(maxWidth: .infinity)
                .disabled(isBusyPhase)
                .opacity(isBusyPhase ? 0.7 : 1.0)
                
                Button("Quit") {
                    appModel.prepareForTeardown(hideHUD: true)
                    NSApp.terminate(nil)
                }
                .buttonStyle(.bordered)
                .frame(maxWidth: .infinity)
                .help("Quit the app")
            }
        }
        .padding(12)
        .frame(width: 420)
    }

    @ViewBuilder
    private var pressedIndicator: some View {
        let isRecording = uiPhase == .recording
        let isCopied = uiPhase == .copied
        let title: String = switch uiPhase {
        case .idle: "Ready".loc
        case .recording: "Recording".loc
        case .transcribing: "Transcribing".loc
        case .postProcessing: "Cleaning up".loc
        case .copied: "Copied".loc
        case .error: "Error".loc
        }
        let subtitle: String = {
            if isRecording { return "Release to transcribe".loc }
            if uiPhase == .transcribing { return "Please wait while audio is processed.".loc }
            if uiPhase == .postProcessing { return "Please wait while text cleanup runs.".loc }
            if uiPhase == .copied { return HUDCopiedSnippet.pasteHint.loc }
            if uiPhase == .error { return appModel.state.description }
            return ("Hold ".loc + hotkeyInstructionText())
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
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                    Spacer()
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 10)
            )
            .frame(height: 62)
            .scaleEffect(isRecording ? 0.98 : 1.0)
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .stroke(strokeColor, lineWidth: 1)
            )
            .onTapGesture {
                // Ignore non-left-click interactions (e.g. right-click/context click).
                if let event = NSApp.currentEvent, event.type == .rightMouseUp || event.type == .rightMouseDown {
                    return
                }

                // Manual recording is integrated into the main recording pill:
                // - tap "Ready" to start
                // - tap "Recording" to stop + transcribe
                if isRecording {
                    Task { await appModel.handleManualReleased() }
                } else if uiPhase == .idle || uiPhase == .copied || uiPhase == .error {
                    Task { await appModel.handleManualPressed() }
                }
            }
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

    var statusLineText: String {
        switch uiPhase {
        case .idle: return "Ready".loc
        case .recording: return "Recording in progress".loc
        case .transcribing: return "Transcribing audio…".loc
        case .postProcessing: return "Applying cleanup…".loc
        case .copied: return "Copied to clipboard".loc
        case .error: return "Something went wrong".loc
        }
    }

    func hotkeyInstructionText() -> String {
        let label = HotkeyShortcut.parse(from: appModel.settingsStore.settings.pushToTalkShortcut).userLabel()
        let suffix = " \(HotkeyShortcut.holdSuffix)"
        if label.hasSuffix(suffix) {
            return String(label.dropLast(suffix.count))
        }
        return label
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

