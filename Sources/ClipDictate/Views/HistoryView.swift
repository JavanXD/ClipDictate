import SwiftUI
import AppKit

struct HistoryView: View {
    @EnvironmentObject private var appModel: AppModel

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                if hasUsageSummary {
                    Text(usageSummaryText)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                }
                Spacer(minLength: 0)
                Button("Clear") {
                    appModel.clearHistory()
                }
                .buttonStyle(.bordered)
                .disabled(appModel.historyStore.jobs.isEmpty)
                .help("Delete all saved transcripts")
            }

            if appModel.historyStore.jobs.isEmpty {
                Text("No transcripts yet.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
            } else {
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 10) {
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
    }

    private var hasUsageSummary: Bool {
        let totals = appModel.usageStore.ledger.thisMonth
        return totals.transcriptionCalls > 0 || totals.cleanupCalls > 0
    }

    private var usageSummaryText: String {
        let ledger = appModel.usageStore.ledger
        let minutes = ledger.thisMonth.audioMinutes
        let spend = ledger.thisMonth.estimatedCostUSD
        let minutesText: String = {
            if minutes < 1 {
                return "\(Int((minutes * 60).rounded()))s"
            }
            if minutes < 10 {
                return String(format: "%.1f min", minutes)
            }
            return String(format: "%.0f min", minutes.rounded())
        }()
        let spendText = spend < 0.01 && spend > 0
            ? String(format: "$%.4f", spend)
            : String(format: "$%.2f", spend)
        return "This month: \(minutesText) · ~\(spendText) est."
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
            return transcriptPreview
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

        let canRetryCleanup = (appModel.settingsStore.settings.cleanupEnabled || job.spokenInstruction != nil)
            && job.status == .error
            && hasRaw
            && !hasCleaned
        let canRetryTranscription = job.canRetryTranscription
            && appModel.pendingAudioStore.resolve(fileName: job.pendingAudioFileName) != nil
        let canRevealAudio = job.pendingAudioFileName != nil
            && appModel.pendingAudioStore.resolve(fileName: job.pendingAudioFileName) != nil

        let trimmedError = (job.errorMessage ?? "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let canCopyAnything = hasRaw || hasCleaned || !trimmedError.isEmpty

        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .top, spacing: 10) {
                Text(displayText)
                    .lineLimit(2)
                    .truncationMode(.tail)
                    .font(.body)
                    .foregroundStyle(transcriptPreview.isEmpty ? .red : .primary)
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)

                HStack(spacing: 6) {
                    if canCopyAnything {
                        Button {
                            appModel.copyJob(job, preferCleaned: true)
                        } label: {
                            Image(systemName: "doc.on.clipboard")
                                .font(.system(size: 13))
                        }
                        .buttonStyle(.borderless)
                        .help(copyHelpText(hasRaw: hasRaw, hasCleaned: hasCleaned))

                        .contextMenu {
                            if job.hasDistinctRawTranscript {
                                Button("Copy raw transcript") {
                                    appModel.copyJob(job, preferCleaned: false)
                                }
                            }
                        }
                    }

                    if canRetryTranscription {
                        RetryIconButton(isRetrying: appModel.retryingJobIDs.contains(job.id), help: "Re-upload this recording for transcription") {
                            Task { await appModel.retryTranscription(for: job) }
                        }
                    } else if canRetryCleanup {
                        RetryIconButton(isRetrying: appModel.retryingJobIDs.contains(job.id), help: "Re-run cleanup for this transcript") {
                            Task { await appModel.retryCleanup(for: job) }
                        }
                    }

                    if canRevealAudio {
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
                .font(.footnote)
            }

            if let rejection = job.verbatimGuardRejection {
                Label(VerbatimGuard.explanation(for: rejection), systemImage: "hand.raised.fill")
                    .font(.footnote)
                    .foregroundStyle(.orange)
                    .fixedSize(horizontal: false, vertical: true)
            }

            if let instruction = job.spokenInstruction {
                Label("Instruction: \(instruction)", systemImage: "wand.and.stars")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.tail)
            }

            HStack(alignment: .center, spacing: 8) {
                Text(metaText(durationText: durationText))
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)

                Spacer(minLength: 0)

                Button {
                    appModel.deleteHistoryJob(job.id)
                } label: {
                    Image(systemName: "trash")
                        .font(.system(size: 12))
                }
                .buttonStyle(.borderless)
                .foregroundStyle(.secondary)
                .help("Delete this transcript")
            }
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

    private func copyHelpText(hasRaw: Bool, hasCleaned: Bool) -> String {
        if job.hasDistinctRawTranscript { return "Copy cleaned transcript (right-click to copy original)" }
        if hasCleaned { return "Copy cleaned transcript" }
        if hasRaw { return "Copy transcript" }
        return "Copy error message"
    }
}

/// Icon-only Retry that swaps to a spinner and disables itself while the retry runs.
struct RetryIconButton: View {
    let isRetrying: Bool
    let help: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            if isRetrying {
                ProgressView()
                    .controlSize(.small)
                    .frame(width: 13, height: 13)
            } else {
                Image(systemName: "arrow.clockwise")
                    .font(.system(size: 13))
            }
        }
        .buttonStyle(.borderless)
        .disabled(isRetrying)
        .help(isRetrying ? "Retrying…" : help)
    }
}
