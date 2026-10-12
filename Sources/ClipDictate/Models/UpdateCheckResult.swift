import Foundation

/// Outcome of a GitHub Releases update check (public releases only).
enum UpdateCheckResult: Equatable, Sendable {
    case idle
    case checking
    case upToDate(installed: AppVersion, latest: AppVersion)
    case updateAvailable(UpdateAvailable)
    case noReleases
    case failed(message: String)

    struct UpdateAvailable: Equatable, Sendable {
        var installed: AppVersion
        var latest: AppVersion
        var releaseName: String
        var releaseURL: URL
        var downloadURL: URL?
        var downloadAssetName: String?
    }

    /// One-line status for Settings / store.
    var statusLine: String {
        switch self {
        case .idle:
            return "Not checked yet"
        case .checking:
            return "Checking…"
        case .upToDate:
            return "You’re up to date"
        case .updateAvailable(let info):
            return "Update available: \(info.latest.displayString)"
        case .noReleases:
            return "No release found"
        case .failed(let message):
            return message.isEmpty ? "Couldn’t check for updates" : message
        }
    }

    var title: String { statusLine }

    var detail: String { statusLine }

    var isUpdateAvailable: Bool {
        if case .updateAvailable = self { return true }
        return false
    }
}

extension UpdateCheckResult {
    var message: String {
        switch self {
        case .failed(let message):
            return message.isEmpty ? statusLine : message
        default:
            return statusLine
        }
    }
}

/// Lightweight persistence so the menu bar can hint after a prior Settings check.
struct PersistedUpdateHint: Equatable, Codable, Sendable {
    var latestMarketing: String
    var latestBuild: Int?
    var releaseURL: String
    var checkedAt: Date

    var latestVersion: AppVersion {
        AppVersion(marketing: latestMarketing, build: latestBuild)
    }
}
