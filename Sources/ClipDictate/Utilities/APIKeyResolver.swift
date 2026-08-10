import Foundation

enum APIKeyResolver {
    private static var cache: [String: String] = [:]
    private static let lock = NSLock()

    static func resolve(reference: String) throws -> String {
        // 1) Debug / CI convenience env (never commit secrets).
        if let envKey = ProcessInfo.processInfo.environment["CLIPDICTATE_OPENAI_API_KEY"],
           !envKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return envKey
        }

        lock.lock()
        if let cached = cache[reference],
           !cached.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            lock.unlock()
            return cached
        }
        lock.unlock()

        // 2) Encrypted Application Support store — no Keychain prompts.
        if let apiKey = SecureSecretStore.getSecret(account: reference),
           !apiKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            lock.lock()
            cache[reference] = apiKey
            lock.unlock()
            return apiKey
        }

        // 3) Local-dev files (personal machine / _not_share / seeded App Support file).
        if let found = LocalDevAPIKeySource.firstAvailableKey() {
            lock.lock()
            cache[reference] = found.key
            lock.unlock()
            return found.key
        }

        throw AppError.invalidAPIKey
    }

    static func hasStoredKey(reference: String) -> Bool {
        if let envKey = ProcessInfo.processInfo.environment["CLIPDICTATE_OPENAI_API_KEY"],
           !envKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return true
        }
        if SecureSecretStore.containsSecret(account: reference) {
            return true
        }
        return LocalDevAPIKeySource.firstAvailableKey() != nil
    }

    static func invalidate(reference: String) {
        lock.lock()
        cache[reference] = nil
        lock.unlock()
    }

    /// Primes the in-memory cache for this app session after the user saves a key.
    static func prime(reference: String, apiKey: String) {
        let trimmed = apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        lock.lock()
        cache[reference] = trimmed
        lock.unlock()
    }
}
