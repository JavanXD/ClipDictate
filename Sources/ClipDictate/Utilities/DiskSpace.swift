import Foundation

/// Free-space checks for recording (temp capture) and PendingAudio (Application Support).
enum DiskSpace {
    /// Soft warn while recording is still allowed.
    static let lowFreeBytes: Int64 = 1_000_000_000 // 1 GB
    /// Refuse to start recording below this.
    static let criticalFreeBytes: Int64 = 200_000_000 // 200 MB

    enum Level: Equatable {
        case ok
        case low
        case critical
    }

    static let lowDiskHUDCaption = "Low disk space"

    /// Minimum free bytes across temp and Application Support volumes.
    static func availableFreeBytes(
        fileManager: FileManager = .default,
        temporaryDirectory: URL = FileManager.default.temporaryDirectory,
        applicationSupportDirectory: URL? = nil
    ) -> Int64? {
        let appSupport = applicationSupportDirectory ?? defaultApplicationSupportDirectory(fileManager: fileManager)
        let paths = [temporaryDirectory, appSupport]
        var freeValues: [Int64] = []
        for url in paths {
            if let free = freeBytes(at: url, fileManager: fileManager) {
                freeValues.append(free)
            }
        }
        return freeValues.min()
    }

    static func level(freeBytes: Int64) -> Level {
        if freeBytes < criticalFreeBytes { return .critical }
        if freeBytes < lowFreeBytes { return .low }
        return .ok
    }

    static func currentLevel(
        fileManager: FileManager = .default,
        temporaryDirectory: URL = FileManager.default.temporaryDirectory,
        applicationSupportDirectory: URL? = nil
    ) -> Level {
        guard let free = availableFreeBytes(
            fileManager: fileManager,
            temporaryDirectory: temporaryDirectory,
            applicationSupportDirectory: applicationSupportDirectory
        ) else {
            // Unknown capacity — do not block recording.
            return .ok
        }
        return level(freeBytes: free)
    }

    /// Cocoa / POSIX out-of-space (and volume-full) write failures.
    static func isOutOfSpace(_ error: Error) -> Bool {
        let nsError = error as NSError
        if nsError.domain == NSCocoaErrorDomain,
           nsError.code == NSFileWriteOutOfSpaceError {
            return true
        }
        if nsError.domain == NSPOSIXErrorDomain, nsError.code == Int(ENOSPC) {
            return true
        }
        if let underlying = nsError.userInfo[NSUnderlyingErrorKey] as? Error {
            return isOutOfSpace(underlying)
        }
        return false
    }

    static func mapCaptureError(_ error: Error) -> AppError {
        if let appError = error as? AppError {
            return appError
        }
        if isOutOfSpace(error) {
            return .insufficientDiskSpace
        }
        return .unknown(underlying: error)
    }

    private static func freeBytes(at url: URL, fileManager: FileManager) -> Int64? {
        do {
            let values = try url.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey])
            if let capacity = values.volumeAvailableCapacityForImportantUsage, capacity > 0 {
                return capacity
            }
        } catch {
            // Fall through to attributes API.
        }

        do {
            let attrs = try fileManager.attributesOfFileSystem(forPath: url.path)
            if let free = attrs[.systemFreeSize] as? NSNumber {
                return free.int64Value
            }
        } catch {
            return nil
        }
        return nil
    }

    private static func defaultApplicationSupportDirectory(fileManager: FileManager) -> URL {
        let appSupport = fileManager.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        return appSupport.appendingPathComponent("ClipDictate", isDirectory: true)
    }
}
