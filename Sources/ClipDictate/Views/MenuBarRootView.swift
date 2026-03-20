import SwiftUI
import AppKit

struct MenuBarRootView: View {
    @EnvironmentObject private var appModel: AppModel
    @Environment(\.openWindow) private var openWindow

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

            if let job = appModel.lastJob {
                let fullTranscript = (job.cleanedTranscript ?? job.rawTranscript ?? "")
                    .trimmingCharacters(in: .whitespacesAndNewlines)
                VStack(alignment: .leading, spacing: 4) {
                    Text("Last job:")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                    HStack(alignment: .top) {
                        if !fullTranscript.isEmpty {
                            Button {
                                appModel.copyJob(job, preferCleaned: true)
                            } label: {
                                Text(fullTranscript)
                                    .font(.body)
                                    .lineLimit(nil)
                                    .multilineTextAlignment(.leading)
                            }
                            .buttonStyle(.plain)
                        } else {
                            Text((job.errorMessage ?? "Not enough transcript captured. Try recording a bit longer.").loc)
                                .font(.footnote)
                                .foregroundStyle(.red)
                                .lineLimit(nil)
                                .multilineTextAlignment(.leading)
                        }

                        if !fullTranscript.isEmpty {
                            Button {
                                appModel.copyJob(job, preferCleaned: false)
                            } label: {
                                Image(systemName: "doc.on.doc")
                                    .font(.system(size: 13))
                            }
                            .buttonStyle(.borderless)
                            .help("Copy raw transcript")
                        }
                    }
                }
            }

            HStack(spacing: 8) {
                Button("Settings") {
                    let settingsID = NSUserInterfaceItemIdentifier("clipdictate.settings.window")
                    let windows = NSApp.windows
                    if let existing = windows.first(where: { $0.identifier == settingsID }) {
                        existing.level = .floating
                        existing.orderFrontRegardless()
                        NSApp.activate(ignoringOtherApps: true)
                    } else {
                        openWindow(id: "settings")
                    }
                }
                .buttonStyle(.bordered)
                .frame(maxWidth: .infinity)

                Button("History") {
                    let historyID = NSUserInterfaceItemIdentifier("clipdictate.history.window")
                    let windows = NSApp.windows
                    if let existing = windows.first(where: { $0.identifier == historyID }) {
                        existing.level = .normal
                        existing.orderFrontRegardless()
                        NSApp.activate(ignoringOtherApps: true)
                    } else {
                        openWindow(id: "history")
                    }
                }
                .buttonStyle(.bordered)
                .frame(maxWidth: .infinity)
                
                Button("Quit") {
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
        let isError = uiPhase == .error
        let title = (isRecording ? "Recording" : (isError ? "Error" : "Ready")).loc
        let subtitle: String = {
            if isRecording { return "Release to transcribe".loc }
            if isError { return appModel.state.description }
            return ("Hold ".loc + hotkeyInstructionText())
        }()

        RoundedRectangle(cornerRadius: 12, style: .continuous)
            .fill(isRecording ? Color.red.opacity(0.20) : Color.secondary.opacity(0.10))
            .overlay(
                HStack(spacing: 10) {
                    Image(systemName: isRecording ? "mic.fill" : "mic")
                        .foregroundStyle(isRecording ? .red : .secondary)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(title)
                            .font(.subheadline)
                            .fontWeight(.semibold)
                            .foregroundStyle(isRecording ? .red : .primary)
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
                    .stroke(isRecording ? Color.red.opacity(0.65) : Color.secondary.opacity(0.2), lineWidth: 1)
            )
            .onTapGesture {
                // Manual recording is integrated into the main recording pill:
                // - tap "Ready" to start
                // - tap "Recording" to stop + transcribe
                if isRecording {
                    Task { await appModel.handleManualReleasedForDebug() }
                } else if uiPhase == .idle {
                    Task { await appModel.handleManualPressedForDebug() }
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

    func hotkeyInstructionText() -> String {
        let raw = appModel.settingsStore.settings.pushToTalkShortcut.lowercased()
        if raw.contains("control+space") {
            return "Control + Space (hold)".loc
        }
        if raw.contains("option+space") {
            return "Option + Space (hold)".loc
        }
        return appModel.settingsStore.settings.pushToTalkShortcut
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

