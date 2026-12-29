import Foundation
import XCTest
@testable import ClipDictate

final class HistoryStoreTests: XCTestCase {
    private var tempDir: URL!
    private var fileURL: URL!

    override func setUp() {
        super.setUp()
        tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("clipdictate-history-tests-\(UUID().uuidString)", isDirectory: true)
        try? FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
        fileURL = tempDir.appendingPathComponent("history.json")
    }

    override func tearDown() {
        if let tempDir {
            try? FileManager.default.removeItem(at: tempDir)
        }
        super.tearDown()
    }

    func testAppendAndKeepLastTrimsOldest() {
        let store = HistoryStore(fileURL: fileURL)
        for index in 0..<5 {
            store.append(job: makeJob(label: "\(index)"), keepLast: 3)
        }
        XCTAssertEqual(store.jobs.count, 3)
        XCTAssertEqual(store.jobs.map(\.rawTranscript), ["4", "3", "2"])
    }

    func testUpsertUpdatesExistingJobByID() {
        let store = HistoryStore(fileURL: fileURL)
        var job = makeJob(label: "raw")
        store.append(job: job, keepLast: 20)

        job.rawTranscript = "updated"
        job.status = .copied
        let didUpdate = store.upsert(job: job, keepLast: 20)

        XCTAssertTrue(didUpdate)
        XCTAssertEqual(store.jobs.count, 1)
        XCTAssertEqual(store.jobs[0].rawTranscript, "updated")
        XCTAssertEqual(store.jobs[0].status, .copied)
    }

    func testUpsertAppendsWhenJobMissing() {
        let store = HistoryStore(fileURL: fileURL)
        let job = makeJob(label: "new")
        let didUpdate = store.upsert(job: job, keepLast: 20)

        XCTAssertFalse(didUpdate)
        XCTAssertEqual(store.jobs.count, 1)
        XCTAssertEqual(store.jobs[0].id, job.id)
    }

    func testDeleteRemovesJob() {
        let store = HistoryStore(fileURL: fileURL)
        let first = makeJob(label: "first")
        let second = makeJob(label: "second")
        store.append(job: first, keepLast: 20)
        store.append(job: second, keepLast: 20)

        store.delete(jobID: second.id)

        XCTAssertEqual(store.jobs.map(\.rawTranscript), ["first"])
    }

    func testClearRemovesAllJobs() {
        let store = HistoryStore(fileURL: fileURL)
        store.append(job: makeJob(label: "one"), keepLast: 20)
        store.clear()
        XCTAssertTrue(store.jobs.isEmpty)
    }

    func testPersistsAcrossReload() {
        let id = UUID()
        do {
            let store = HistoryStore(fileURL: fileURL)
            var job = makeJob(label: "persisted")
            job.id = id
            store.append(job: job, keepLast: 20)
        }

        let reloaded = HistoryStore(fileURL: fileURL)
        XCTAssertEqual(reloaded.jobs.count, 1)
        XCTAssertEqual(reloaded.jobs[0].id, id)
        XCTAssertEqual(reloaded.jobs[0].rawTranscript, "persisted")
    }

    func testLoadIgnoresCorruptFile() {
        try? Data("not json".utf8).write(to: fileURL)
        let store = HistoryStore(fileURL: fileURL)
        XCTAssertTrue(store.jobs.isEmpty)
    }

    func testOriginalCopyOptionRequiresDifferentNonemptyCopyResults() {
        let cases: [(raw: String?, cleaned: String?, expected: Bool)] = [
            ("Same text", "Same text", false),
            (" \nSame text\t", "Same text\n", false),
            ("Original text", "Edited text", true),
            ("Text", nil, false),
            (nil, "Text", false),
            ("Text", " \n", false),
            (" \n", "Text", false),
            (nil, nil, false)
        ]
        for (index, testCase) in cases.enumerated() {
            var job = makeJob(label: "")
            job.rawTranscript = testCase.raw
            job.cleanedTranscript = testCase.cleaned
            XCTAssertEqual(job.hasDistinctRawTranscript, testCase.expected, "case \(index)")
        }
    }

    private func makeJob(label: String) -> TranscriptJob {
        TranscriptJob(
            audioDuration: 1.0,
            sourceLanguage: "auto",
            status: .transcribing,
            modelUsed: "mock",
            rawTranscript: label,
            cleanedTranscript: nil,
            errorMessage: nil
        )
    }
}
