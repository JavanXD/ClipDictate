import Foundation

/// Checks GitHub Releases for a newer ClipDictate version.
///
/// Unauthenticated `GET …/releases/latest` only — designed for public releases.
/// No PAT / token path (do not bake secrets into the app or Settings).
struct UpdateCheckService: Sendable {
    static let githubOwner = "JavanXD"
    static let githubRepo = "ClipDictate"
    static let releasesPageURL = URL(string: "https://github.com/JavanXD/ClipDictate/releases")!

    private let session: URLSession
    private let owner: String
    private let repo: String
    private let latestReleaseURL: URL

    init(
        session: URLSession? = nil,
        owner: String = UpdateCheckService.githubOwner,
        repo: String = UpdateCheckService.githubRepo
    ) {
        if let session {
            self.session = session
        } else {
            let config = URLSessionConfiguration.ephemeral
            config.timeoutIntervalForRequest = 15
            config.timeoutIntervalForResource = 20
            self.session = URLSession(configuration: config)
        }
        self.owner = owner
        self.repo = repo
        self.latestReleaseURL = URL(
            string: "https://api.github.com/repos/\(owner)/\(repo)/releases/latest"
        )!
    }

    func checkForUpdates(installed: AppVersion) async -> UpdateCheckResult {
        var request = URLRequest(url: latestReleaseURL)
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        request.setValue("ClipDictate-UpdateCheck", forHTTPHeaderField: "User-Agent")
        request.setValue("2022-11-28", forHTTPHeaderField: "X-GitHub-Api-Version")

        do {
            let (data, response) = try await session.data(for: request)
            guard let http = response as? HTTPURLResponse else {
                return .failed(message: "Couldn’t check for updates")
            }

            AppLogger.info("update_check status=\(http.statusCode) bytes=\(data.count)")

            switch http.statusCode {
            case 200:
                return interpretReleasePayload(data: data, installed: installed)
            case 401, 403:
                return .failed(message: "Couldn’t check for updates")
            case 404:
                return .noReleases
            case 429:
                return .failed(message: "Couldn’t check for updates")
            default:
                return .failed(message: "Couldn’t check for updates")
            }
        } catch is CancellationError {
            return .failed(message: "Couldn’t check for updates")
        } catch {
            if let urlError = error as? URLError, urlError.code == .cancelled {
                return .failed(message: "Couldn’t check for updates")
            }
            AppLogger.error("update_check_network_error")
            return .failed(message: "Couldn’t check for updates")
        }
    }

    // MARK: - Parsing

    func interpretReleasePayload(data: Data, installed: AppVersion) -> UpdateCheckResult {
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        let release: GitHubLatestRelease
        do {
            release = try decoder.decode(GitHubLatestRelease.self, from: data)
        } catch {
            AppLogger.error("update_check_parse_error")
            return .failed(message: "Couldn’t check for updates")
        }

        guard let latest = AppVersion.parse(release.tagName) ?? AppVersion.parse(release.name ?? "") else {
            return .failed(message: "Couldn’t check for updates")
        }

        guard let htmlURL = URL(string: release.htmlUrl) else {
            return .failed(message: "Couldn’t check for updates")
        }

        let dmg = Self.preferredDMGAsset(in: release.assets)

        if installed.isOlderThan(latest) {
            return .updateAvailable(
                .init(
                    installed: installed,
                    latest: latest,
                    releaseName: release.name ?? release.tagName,
                    releaseURL: htmlURL,
                    downloadURL: dmg.flatMap { URL(string: $0.browserDownloadUrl) },
                    downloadAssetName: dmg?.name
                )
            )
        }

        return .upToDate(installed: installed, latest: latest)
    }

    static func preferredDMGAsset(in assets: [GitHubReleaseAsset]) -> GitHubReleaseAsset? {
        let dmgs = assets.filter { $0.name.lowercased().hasSuffix(".dmg") }
        if let clip = dmgs.first(where: { $0.name.lowercased().hasPrefix("clipdictate") }) {
            return clip
        }
        return dmgs.first
    }
}

struct GitHubLatestRelease: Decodable, Equatable, Sendable {
    var tagName: String
    var name: String?
    var htmlUrl: String
    var assets: [GitHubReleaseAsset]
}

struct GitHubReleaseAsset: Decodable, Equatable, Sendable {
    var name: String
    var browserDownloadUrl: String
}
