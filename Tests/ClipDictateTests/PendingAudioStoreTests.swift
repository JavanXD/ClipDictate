import Foundation
import XCTest
@testable import ClipDictate

final class PendingAudioStoreTests: XCTestCase {
    private var tempDir: URL!

    override func setUp() async throws {
        tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("clipdictate-pending-audio-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
    }

    override func tearDown() async throws {
        if let tempDir {
            try? FileManager.default.removeItem(at: tempDir)
        }
    }

    func testPromoteMoveAndResolve() throws {
        let store = PendingAudioStore(directory: tempDir)
        let jobID = UUID()
        let tempURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("clipdictate-promote-\(UUID().uuidString).m4a")
        try Data(repeating: 0x42, count: 128).write(to: tempURL)

        let fileName = try store.promote(tempURL: tempURL, jobID: jobID)
        XCTAssertEqual(fileName, "\(jobID.uuidString).m4a")
        XCTAssertFalse(FileManager.default.fileExists(atPath: tempURL.path))
        XCTAssertNotNil(store.resolve(fileName: fileName))
    }

    func testPruneRemovesOrphans() throws {
        let store = PendingAudioStore(directory: tempDir)
        let keepID = UUID()
        let dropID = UUID()

        let keepTemp = FileManager.default.temporaryDirectory
            .appendingPathComponent("clipdictate-keep-\(UUID().uuidString).m4a")
        let dropTemp = FileManager.default.temporaryDirectory
            .appendingPathComponent("clipdictate-drop-\(UUID().uuidString).m4a")
        try Data(repeating: 0x1, count: 32).write(to: keepTemp)
        try Data(repeating: 0x2, count: 32).write(to: dropTemp)

        let keepName = try store.promote(tempURL: keepTemp, jobID: keepID)
        let dropName = try store.promote(tempURL: dropTemp, jobID: dropID)

        store.prune(keepingFileNames: [keepName])
        XCTAssertNotNil(store.resolve(fileName: keepName))
        XCTAssertNil(store.resolve(fileName: dropName))
    }

    func testDeleteRemovesFile() throws {
        let store = PendingAudioStore(directory: tempDir)
        let tempURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("clipdictate-delete-\(UUID().uuidString).wav")
        try Data(repeating: 0x3, count: 32).write(to: tempURL)
        let fileName = try store.promote(tempURL: tempURL, jobID: UUID())
        store.delete(fileName: fileName)
        XCTAssertNil(store.resolve(fileName: fileName))
    }
}
