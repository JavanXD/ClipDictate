import Foundation
import AppKit

/// Keeps dictation audio under Application Support until transcription succeeds,
/// so a network failure can still Retry or Reveal the take.
final class PendingAudioStore {
    private let directory: URL
    private let fileManager: FileManager

    init(directory: URL? = nil, fileManager: FileManager = .default) {
        self.fileManager = fileManager
        if let directory {
            self.directory = directory
        } else {
            let appSupport = fileManager.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
            self.directory = appSupport
                .appendingPathComponent("ClipDictate", isDirectory: true)
                .appendingPathComponent("PendingAudio", isDirectory: true)
        }
        try? fileManager.createDirectory(at: self.directory, withIntermediateDirectories: true)
    }

    /// Moves (or copies if move fails) a temp capture into the pending directory as `<jobID>.<ext>`.
    /// Returns the relative file name to store on `TranscriptJob`.
    func promote(tempURL: URL, jobID: UUID) throws -> String {
        try fileManager.createDirectory(at: directory, withIntermediateDirectories: true)
        let ext = tempURL.pathExtension.isEmpty ? "m4a" : tempURL.pathExtension
        let fileName = "\(jobID.uuidString).\(ext)"
        let destination = directory.appendingPathComponent(fileName, isDirectory: false)

        if fileManager.fileExists(atPath: destination.path) {
            try fileManager.removeItem(at: destination)
        }

        do {
            try fileManager.moveItem(at: tempURL, to: destination)
        } catch {
            try fileManager.copyItem(at: tempURL, to: destination)
            try? fileManager.removeItem(at: tempURL)
        }

        return fileName
    }

    func resolve(fileName: String?) -> URL? {
        guard let fileName, !fileName.isEmpty else { return nil }
        let url = directory.appendingPathComponent(fileName, isDirectory: false)
        guard fileManager.fileExists(atPath: url.path) else { return nil }
        return url
    }

    func delete(fileName: String?) {
        guard let url = resolve(fileName: fileName) else {
            // Still try a direct path if resolve failed because the file was already gone.
            guard let fileName, !fileName.isEmpty else { return }
            let url = directory.appendingPathComponent(fileName, isDirectory: false)
            try? fileManager.removeItem(at: url)
            return
        }
        try? fileManager.removeItem(at: url)
    }

    /// Removes pending files whose names are not referenced by current history jobs.
    func prune(keepingFileNames: Set<String>) {
        guard let contents = try? fileManager.contentsOfDirectory(
            at: directory,
            includingPropertiesForKeys: nil,
            options: [.skipsHiddenFiles]
        ) else { return }

        for url in contents {
            let name = url.lastPathComponent
            if !keepingFileNames.contains(name) {
                try? fileManager.removeItem(at: url)
            }
        }
    }

    func revealInFinder(fileName: String?) {
        guard let url = resolve(fileName: fileName) else { return }
        NSWorkspace.shared.activateFileViewerSelecting([url])
    }
}
