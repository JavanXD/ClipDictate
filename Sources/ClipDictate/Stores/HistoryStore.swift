import Foundation
import SwiftUI

final class HistoryStore: ObservableObject {
    private let fileURL: URL
    private let encoder = JSONEncoder()
    private let decoder = JSONDecoder()

    @Published private(set) var jobs: [TranscriptJob] = []

    init() {
        let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        let dir = appSupport.appendingPathComponent("ClipDictate", isDirectory: true)
        self.fileURL = dir.appendingPathComponent("history.json", isDirectory: false)

        load()
    }

    func append(job: TranscriptJob, keepLast: Int) {
        jobs.insert(job, at: 0)
        if jobs.count > keepLast {
            jobs = Array(jobs.prefix(keepLast))
        }
        save()
    }

    func clear() {
        jobs = []
        save()
    }

    func delete(jobID: UUID) {
        jobs.removeAll { $0.id == jobID }
        save()
    }

    private func load() {
        do {
            let data = try Data(contentsOf: fileURL)
            jobs = try decoder.decode([TranscriptJob].self, from: data)
        } catch {
            jobs = []
        }
    }

    private func save() {
        do {
            let dir = fileURL.deletingLastPathComponent()
            try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            let data = try encoder.encode(jobs)
            try data.write(to: fileURL, options: [.atomic])
        } catch {
            // History failure shouldn't break transcription; ignore.
        }
    }
}

