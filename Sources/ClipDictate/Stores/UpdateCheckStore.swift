import Foundation
import Combine

/// Observable update-check state for Settings + a quiet menu-bar hint.
@MainActor
final class UpdateCheckStore: ObservableObject {
    private let defaults: UserDefaults
    private let service: UpdateCheckService
    private static let hintKey = "updateCheck.availableHint.v1"
    private static let lastCheckedKey = "updateCheck.lastCheckedAt.v1"
    private static let dismissedMarketingKey = "updateCheck.dismissedMarketing.v1"

    @Published private(set) var result: UpdateCheckResult = .idle
    @Published private(set) var availableUpdate: AvailableUpdate?
    @Published private(set) var lastStatusMessage: String?
    @Published private(set) var lastFailure: String?
    @Published private(set) var lastCheckedAt: Date?
    @Published private(set) var isChecking: Bool = false
    @Published private(set) var dismissedMarketingVersion: String?

    struct AvailableUpdate: Equatable {
        var version: AppVersion
        var releaseName: String
        var releaseURL: URL
        var dmgURL: URL?
        var dmgAssetName: String?
    }

    init(
        defaults: UserDefaults = .standard,
        service: UpdateCheckService = .init()
    ) {
        self.defaults = defaults
        self.service = service
        self.lastCheckedAt = defaults.object(forKey: Self.lastCheckedKey) as? Date
        self.dismissedMarketingVersion = defaults.string(forKey: Self.dismissedMarketingKey)
        restorePersistedHint()
        if case .idle = result {
            lastStatusMessage = nil
        }
    }

    var hasUndismissedUpdate: Bool {
        guard let availableUpdate else { return false }
        return dismissedMarketingVersion != availableUpdate.version.marketing
    }

    func setChecking() {
        isChecking = true
        result = .checking
        lastFailure = nil
        lastStatusMessage = UpdateCheckResult.checking.statusLine
    }

    func checkNow(installed: AppVersion) async {
        guard !isChecking else { return }
        setChecking()
        let outcome = await service.checkForUpdates(installed: installed)
        apply(outcome)
    }

    func apply(_ outcome: UpdateCheckResult) {
        isChecking = false
        result = outcome
        let now = Date()
        lastCheckedAt = now
        defaults.set(now, forKey: Self.lastCheckedKey)
        lastStatusMessage = outcome.statusLine

        switch outcome {
        case .updateAvailable(let info):
            availableUpdate = AvailableUpdate(
                version: info.latest,
                releaseName: info.releaseName,
                releaseURL: info.releaseURL,
                dmgURL: info.downloadURL,
                dmgAssetName: info.downloadAssetName
            )
            lastFailure = nil
            persistHint(from: info)
            if dismissedMarketingVersion != info.latest.marketing {
                dismissedMarketingVersion = nil
                defaults.removeObject(forKey: Self.dismissedMarketingKey)
            }
        case .upToDate:
            availableUpdate = nil
            lastFailure = nil
            defaults.removeObject(forKey: Self.hintKey)
            dismissedMarketingVersion = nil
            defaults.removeObject(forKey: Self.dismissedMarketingKey)
        case .noReleases:
            lastFailure = outcome.statusLine
        case .failed(let message):
            lastFailure = message.isEmpty ? outcome.statusLine : message
        case .idle, .checking:
            break
        }
    }

    func dismissBadge() {
        dismissHint()
    }

    func dismissHint() {
        guard let availableUpdate else { return }
        dismissedMarketingVersion = availableUpdate.version.marketing
        defaults.set(availableUpdate.version.marketing, forKey: Self.dismissedMarketingKey)
    }

    private func persistHint(from info: UpdateCheckResult.UpdateAvailable) {
        let hint = PersistedUpdateHint(
            latestMarketing: info.latest.marketing,
            latestBuild: info.latest.build,
            releaseURL: info.releaseURL.absoluteString,
            checkedAt: Date()
        )
        if let data = try? JSONEncoder().encode(hint) {
            defaults.set(data, forKey: Self.hintKey)
        }
    }

    private func restorePersistedHint() {
        guard let data = defaults.data(forKey: Self.hintKey),
              let hint = try? JSONDecoder().decode(PersistedUpdateHint.self, from: data) else {
            return
        }
        let installed = AppVersion.fromBundle()
        guard installed < hint.latestVersion,
              let url = URL(string: hint.releaseURL) else {
            defaults.removeObject(forKey: Self.hintKey)
            return
        }
        availableUpdate = AvailableUpdate(
            version: hint.latestVersion,
            releaseName: hint.latestVersion.marketing,
            releaseURL: url,
            dmgURL: nil,
            dmgAssetName: nil
        )
        result = .updateAvailable(
            .init(
                installed: installed,
                latest: hint.latestVersion,
                releaseName: hint.latestVersion.marketing,
                releaseURL: url,
                downloadURL: nil,
                downloadAssetName: nil
            )
        )
        lastStatusMessage = result.statusLine
    }
}
