import SwiftUI
import AppKit

struct HistoryView: View {
    @EnvironmentObject private var appModel: AppModel

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("History")
                    .font(.subheadline)
                Spacer()
                Button("Clear") {
                    appModel.historyStore.clear()
                }
                .buttonStyle(.borderless)
            }

            if appModel.historyStore.jobs.isEmpty {
                Text("No transcripts yet.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            } else {
                ScrollView {
                    VStack(alignment: .leading, spacing: 10) {
                        ForEach(appModel.historyStore.jobs) { job in
                            HistoryRow(job: job)
                        }
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .onAppear {
            ActivationPolicyManager.setDockVisible(true)
        }
        .onDisappear {
            ActivationPolicyManager.setDockVisible(false)
        }
        .background(
            WindowFocusModifier(
                restorationIdentifier: "clipdictate.history.window",
                level: .normal
            )
            .allowsHitTesting(false)
        )
    }
}

private struct HistoryRow: View {
    let job: TranscriptJob
    @EnvironmentObject private var appModel: AppModel

    var body: some View {
        let trimmedRaw = (job.rawTranscript ?? "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedCleaned = (job.cleanedTranscript ?? "")
            .trimmingCharacters(in: .whitespacesAndNewlines)

        let hasRaw = !trimmedRaw.isEmpty
        let hasCleaned = !trimmedCleaned.isEmpty

        let transcriptPreview = hasCleaned ? trimmedCleaned : trimmedRaw
        let displayText: String = {
            guard !transcriptPreview.isEmpty else {
                return job.errorMessage ?? "No transcript captured"
            }
            if transcriptPreview.count <= 80 { return transcriptPreview }
            return String(transcriptPreview.prefix(80)) + "…"
        }()

        let durationText: String? = {
            guard let duration = job.audioDuration, duration > 0 else { return nil }
            let totalSeconds = Int(duration.rounded())
            let minutes = totalSeconds / 60
            let seconds = totalSeconds % 60
            if minutes > 0 {
                return "\(minutes)m \(seconds)s"
            } else {
                return "\(seconds)s"
            }
        }()

        let canRetryCleanup = appModel.settingsStore.settings.cleanupEnabled
            && job.status == .error
            && hasRaw
            && !hasCleaned

        VStack(alignment: .leading, spacing: 8) {
            Text(displayText)
                .lineLimit(2)
                .font(.body)
                .foregroundStyle(transcriptPreview.isEmpty ? .red : .primary)

            Text(metaText(durationText: durationText))
                .font(.footnote)
                .foregroundStyle(.secondary)

            HStack(spacing: 8) {
                if hasRaw {
                    Button {
                        appModel.copyJob(job, preferCleaned: false)
                    } label: {
                        Image(systemName: "doc.on.clipboard")
                            .font(.system(size: 13))
                    }
                    .buttonStyle(.borderless)
                    .help("Copy raw transcript")
                }

                if hasCleaned {
                    Button {
                        appModel.copyJob(job, preferCleaned: true)
                    } label: {
                        Image(systemName: "doc.on.doc")
                            .font(.system(size: 13))
                    }
                    .buttonStyle(.borderless)
                    .help("Copy cleaned transcript")
                }

                if canRetryCleanup {
                    Button("Retry cleanup") {
                        Task { await appModel.retryCleanup(for: job) }
                    }
                    .buttonStyle(.borderless)
                    .help("Re-run cleanup for this transcript")
                }

                Spacer()

                Button("Delete") {
                    appModel.deleteHistoryJob(job.id)
                }
                .buttonStyle(.bordered)
            }
            .font(.footnote)
        }
        .padding(10)
        .background(.regularMaterial)
        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func metaText(durationText: String?) -> String {
        if let durationText {
            return job.createdAt.formatted(date: .abbreviated, time: .shortened) + " · " + durationText
        } else {
            return job.createdAt.formatted(date: .abbreviated, time: .shortened)
        }
    }
}

