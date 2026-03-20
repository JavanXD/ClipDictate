import SwiftUI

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
                .frame(maxHeight: 220)
            }
        }
        .padding(12)
        .background(.thinMaterial)
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .onAppear {
            ActivationPolicyManager.setDockVisible(true)
        }
        .onDisappear {
            ActivationPolicyManager.setDockVisible(false)
        }
    }
}

private struct HistoryRow: View {
    let job: TranscriptJob
    @EnvironmentObject private var appModel: AppModel

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(job.first80Chars)
                .lineLimit(3)
                .font(.body)

            HStack(spacing: 8) {
                Button("Copy raw") {
                    appModel.copyJob(job, preferCleaned: false)
                }
                .buttonStyle(.bordered)

                Button("Copy cleaned") {
                    appModel.copyJob(job, preferCleaned: true)
                }
                .buttonStyle(.bordered)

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
    }
}

