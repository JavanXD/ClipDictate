import SwiftUI

struct MenuBarRootView: View {
    @EnvironmentObject private var appModel: AppModel
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Image(systemName: "mic")
                Text("ClipDictate")
                    .font(.headline)
                Spacer()
            }

            // Debug-only manual triggers until global hotkey is implemented.
            HStack(spacing: 8) {
                Button("Start (debug)") {
                    Task { await appModel.handleManualPressedForDebug() }
                }
                .buttonStyle(.borderedProminent)

                Button("Stop (debug)") {
                    Task { await appModel.handleManualReleasedForDebug() }
                }
                .buttonStyle(.bordered)
            }

            if let job = appModel.lastJob {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Last job:")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                    Text(job.first80Chars)
                        .font(.body)
                        .lineLimit(3)
                }
            }

            Divider()

            Button("Settings") {
                openWindow(id: "settings")
            }
            .buttonStyle(.bordered)

            Button("History") {
                openWindow(id: "history")
            }
            .buttonStyle(.bordered)
        }
        .padding(12)
        .frame(width: 420)
    }
}

private extension AppWorkflowState {
    var description: String {
        switch self {
        case .idle: return "Idle"
        case .recording: return "Recording"
        case .transcribing: return "Transcribing"
        case .postProcessing: return "Cleaning up"
        case .copied: return "Copied"
        case .error(let err): return "Error: \(err.userFacingMessage)"
        }
    }
}

