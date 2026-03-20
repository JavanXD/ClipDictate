import Foundation

enum APIKeyResolver {
    private static var cache: [String: String] = [:]
    private static let lock = NSLock()

    static func resolve(reference: String) throws -> String {
        // Debug convenience: set CLIPDICTATE_OPENAI_API_KEY in your environment.
        // Never commit secrets to source control.
        if let envKey = ProcessInfo.processInfo.environment["CLIPDICTATE_OPENAI_API_KEY"],
           !envKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return envKey
        }

        // Avoid repeated Keychain reads (which can trigger repeated access prompts).
        lock.lock()
        if let cached = cache[reference],
           !cached.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            lock.unlock()
            return cached
        }
        lock.unlock()

        guard let apiKey = KeychainService.shared.getSecret(account: reference),
              !apiKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw AppError.invalidAPIKey
        }

        lock.lock()
        cache[reference] = apiKey
        lock.unlock()

        return apiKey
    }

    static func invalidate(reference: String) {
        lock.lock()
        cache[reference] = nil
        lock.unlock()
    }
}

