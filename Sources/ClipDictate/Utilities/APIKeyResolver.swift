import Foundation

enum APIKeyResolver {
    private static var cache: [String: String] = [:]
    private static let lock = NSLock()

    static func resolve(reference: String) throws -> String {
        // 1) Debug / CI convenience env — OpenAI slot only (never send this key to Groq/custom).
        if reference == SpeechProvider.openai.apiKeyReference,
           let envKey = ProcessInfo.processInfo.environment["CLIPDICTATE_OPENAI_API_KEY"],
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

        // 3) Local-dev files (personal machine / seeded App Support file) — OpenAI slot only.
        if reference == SpeechProvider.openai.apiKeyReference,
           let found = LocalDevAPIKeySource.firstAvailableKey() {
            lock.lock()
            cache[reference] = found.key
            lock.unlock()
            return found.key
        }

        throw AppError.invalidAPIKey
    }

    static func hasStoredKey(reference: String) -> Bool {
        if reference == SpeechProvider.openai.apiKeyReference,
           let envKey = ProcessInfo.processInfo.environment["CLIPDICTATE_OPENAI_API_KEY"],
           !envKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return true
        }
        if SecureSecretStore.containsSecret(account: reference) {
            return true
        }
        if reference == SpeechProvider.openai.apiKeyReference {
            return LocalDevAPIKeySource.firstAvailableKey() != nil
        }
        return false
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
