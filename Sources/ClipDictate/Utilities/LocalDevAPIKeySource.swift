import Foundation

/// Local-dev OpenAI key files (outside git / encrypted store).
///
/// Standard clone path: `Secrets/openai_api_key.txt` (from `Secrets/openai_api_key.txt.example`).
/// Optional maintainer fallback: `~/Projects/.secrets/clipdictate-openai.txt` (see `AGENTS.md`).
///
/// Resolution order (see also `APIKeyResolver`):
/// 1. `CLIPDICTATE_OPENAI_API_KEY` env (OpenAI slot only)
/// 2. SecureSecretStore (encrypted Application Support)
/// 3. Local-dev files below
///
/// On launch, `seedIntoSecureStoreIfNeeded` copies the first readable local-dev key
/// into SecureSecretStore so Settings shows “saved” and reinstalls keep working.
enum LocalDevAPIKeySource {
    static let maintainerSecretsFileName = "clipdictate-openai.txt"
    static let repoRelativeSecretPath = "Secrets/openai_api_key.txt"

    /// Maintainer-only optional store: `~/Projects/.secrets/clipdictate-openai.txt`
    static var maintainerSecretsFileURL: URL {
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Projects", isDirectory: true)
            .appendingPathComponent(".secrets", isDirectory: true)
            .appendingPathComponent(maintainerSecretsFileName, isDirectory: false)
    }

    /// Back-compat alias for tests and maintainer tooling.
    static var canonicalSecretsFileURL: URL { maintainerSecretsFileURL }

    static var candidateFileURLs: [URL] {
        var urls: [URL] = []
        var seen = Set<String>()

        func append(_ url: URL) {
            let path = url.standardizedFileURL.path
            guard !seen.contains(path) else { return }
            seen.insert(path)
            urls.append(url)
        }

        if let envPath = ProcessInfo.processInfo.environment["CLIPDICTATE_API_KEY_FILE"]?
            .trimmingCharacters(in: .whitespacesAndNewlines),
           !envPath.isEmpty {
            append(URL(fileURLWithPath: envPath, isDirectory: false))
        }

        for root in repoRootCandidates() {
            append(root.appendingPathComponent(repoRelativeSecretPath, isDirectory: false))
        }

        if let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first {
            append(
                support
                    .appendingPathComponent("ClipDictate", isDirectory: true)
                    .appendingPathComponent("local-dev-openai-api-key", isDirectory: false)
            )
        }

        append(maintainerSecretsFileURL)

        return urls
    }

    /// Best-effort package roots for local development installs.
    private static func repoRootCandidates() -> [URL] {
        var roots: [URL] = []
        let fm = FileManager.default

        if let envRoot = ProcessInfo.processInfo.environment["CLIPDICTATE_REPO_ROOT"]?
            .trimmingCharacters(in: .whitespacesAndNewlines),
           !envRoot.isEmpty {
            roots.append(URL(fileURLWithPath: envRoot, isDirectory: true))
        }

        // CWD when launched via `swift run` / scripts from the repo.
        roots.append(URL(fileURLWithPath: fm.currentDirectoryPath, isDirectory: true))

        // Walk up from the running executable (helps some SPM layouts).
        if let exe = Bundle.main.executableURL {
            var dir = exe.deletingLastPathComponent()
            for _ in 0..<8 {
                roots.append(dir)
                let parent = dir.deletingLastPathComponent()
                if parent.path == dir.path { break }
                dir = parent
            }
        }

        return roots
    }

    /// Extracts an OpenAI-style secret from free-form file text.
    static func extractKey(from text: String) -> String? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }

        if let match = trimmed.range(of: #"sk-[A-Za-z0-9_\-]{20,}"#, options: .regularExpression) {
            return String(trimmed[match])
        }
        return nil
    }

    static func firstAvailableKey() -> (key: String, sourceDescription: String)? {
        for url in candidateFileURLs {
            guard let raw = try? String(contentsOf: url, encoding: .utf8),
                  let key = extractKey(from: raw) else {
                continue
            }
            return (key, url.lastPathComponent)
        }
        return nil
    }

    /// Copies a local-dev key into SecureSecretStore when the store is empty (or force).
    @discardableResult
    static func seedIntoSecureStoreIfNeeded(
        reference: String = "openai_api_key",
        force: Bool = false
    ) -> Bool {
        if !force, SecureSecretStore.containsSecret(account: reference) {
            return false
        }
        guard let found = firstAvailableKey() else {
            AppLogger.info("local_dev_api_key none_found")
            return false
        }
        do {
            try SecureSecretStore.setSecret(found.key, account: reference)
            APIKeyResolver.invalidate(reference: reference)
            APIKeyResolver.prime(reference: reference, apiKey: found.key)
            AppLogger.info("local_dev_api_key seeded from_file=1")
            return true
        } catch {
            AppLogger.error("local_dev_api_key seed_failed")
            return false
        }
    }
}
