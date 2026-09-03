import Foundation

/// Resolves the OpenAI-style `/v1` root used by transcription, cleanup, and model listing.
enum OpenAICompatibleEndpoint {
    struct Evaluation: Equatable {
        var url: URL? = nil
        /// Hard-block: not http(s), or unusable host.
        var errorMessage: String? = nil
        /// Soft warning (public HTTP). Check and save still proceed.
        var warningMessage: String? = nil

        var isUsable: Bool { url != nil && errorMessage == nil }
    }

    static func evaluate(providerID: SpeechProviderID, customURL: String) -> Evaluation {
        let provider = SpeechProvider.named(providerID)
        if !provider.usesConfigurableBaseURL {
            return Evaluation(url: provider.defaultBaseURL)
        }

        let trimmed = customURL.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty {
            if providerID == .cloudflare {
                return Evaluation(
                    errorMessage: "Add your Worker address, for example https://clipdictate-speech.your-subdomain.workers.dev"
                )
            }
            return Evaluation(url: provider.defaultBaseURL)
        }
        return evaluateCustom(trimmed)
    }

    static func resolveBaseURL(providerID: SpeechProviderID, customURL: String) -> URL {
        let evaluation = evaluate(providerID: providerID, customURL: customURL)
        if let url = evaluation.url, evaluation.isUsable {
            return url
        }
        return SpeechProvider.named(providerID).defaultBaseURL
    }

    /// Request-time URL. Rejects `file://`, `javascript:`, and other non-http(s) schemes.
    static func requireBaseURL(providerID: SpeechProviderID, customURL: String) throws -> URL {
        let evaluation = evaluate(providerID: providerID, customURL: customURL)
        guard let url = evaluation.url, evaluation.isUsable else {
            throw AppError.transcriptionFailed(
                message: evaluation.errorMessage ?? "This server address isn’t valid. Use http:// or https:// in Settings."
            )
        }
        return url
    }

    /// Accepts `host:port`, `http://host:port`, or a full `…/v1` root.
    static func normalize(_ string: String) -> URL? {
        evaluateCustom(string).url
    }

    static func url(base: URL, _ components: String...) -> URL {
        components.reduce(base) { $0.appendingPathComponent($1) }
    }

    private static func evaluateCustom(_ string: String) -> Evaluation {
        var raw = string.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !raw.isEmpty else {
            return Evaluation(errorMessage: "Add a server address, for example 127.0.0.1:8000.")
        }

        let lowered = raw.lowercased()
        if lowered.hasPrefix("javascript:") || lowered.hasPrefix("data:") || lowered.hasPrefix("file:")
            || lowered.hasPrefix("about:") || lowered.hasPrefix("blob:") {
            return Evaluation(errorMessage: "Use an http:// or https:// address. Other types aren’t allowed.")
        }

        while raw.hasSuffix("/") {
            raw.removeLast()
        }
        if !raw.contains("://") {
            raw = "http://\(raw)"
        }

        guard var url = URL(string: raw), let scheme = url.scheme?.lowercased() else {
            return Evaluation(errorMessage: "This server address isn’t valid. Try host:port, like 127.0.0.1:8000.")
        }

        guard scheme == "http" || scheme == "https" else {
            return Evaluation(errorMessage: "Use an http:// or https:// address. Other types aren’t allowed.")
        }

        guard let host = url.host, !host.isEmpty else {
            return Evaluation(errorMessage: "Add a host, for example 127.0.0.1:8000.")
        }

        let hadCredentials = url.user != nil || url.password != nil
        if hadCredentials, var stripped = URLComponents(url: url, resolvingAgainstBaseURL: false) {
            stripped.user = nil
            stripped.password = nil
            if let clean = stripped.url {
                url = clean
            }
        }

        let path = url.path
        if path.isEmpty || path == "/" {
            url.appendPathComponent("v1")
        }

        var warning: String?
        if hadCredentials {
            warning = "Don’t put a password in the address. Use the API key field below."
        }
        if scheme == "http" && !isPrivateOrLocalHost(host) {
            let publicHTTP = "This address is on the public internet over HTTP (not encrypted). Prefer HTTPS, or a server on this Mac / your local network."
            if let existing = warning {
                warning = existing + " " + publicHTTP
            } else {
                warning = publicHTTP
            }
        }

        return Evaluation(url: url, warningMessage: warning)
    }

    /// Localhost, .local, and RFC 1918 / link-local IPv4. Public hostnames over HTTP get a warning.
    static func isPrivateOrLocalHost(_ host: String) -> Bool {
        let h = host.lowercased().trimmingCharacters(in: CharacterSet(charactersIn: "[]"))
        if h == "localhost" || h == "127.0.0.1" || h == "::1" || h == "0.0.0.0" {
            return true
        }
        if h.hasSuffix(".localhost") || h.hasSuffix(".local") {
            return true
        }
        if h.contains(":") && (h.hasPrefix("fe80:") || h.hasPrefix("fc") || h.hasPrefix("fd")) {
            return true
        }

        let parts = h.split(separator: ".").compactMap { UInt8($0) }
        guard parts.count == 4, h.split(separator: ".").count == 4 else {
            return false
        }
        if parts[0] == 10 { return true }
        if parts[0] == 127 { return true }
        if parts[0] == 192 && parts[1] == 168 { return true }
        if parts[0] == 172 && (16...31).contains(parts[1]) { return true }
        if parts[0] == 169 && parts[1] == 254 { return true }
        return false
    }
}

enum OpenAICompatibleAuth {
    /// Sets `Authorization: Bearer` when a key exists. Custom/local servers may omit it.
    static func apply(to request: inout URLRequest, settings: AppSettings) throws {
        let provider = settings.speechProvider
        if APIKeyResolver.hasStoredKey(reference: settings.apiKeyReference) {
            let key = try APIKeyResolver.resolve(reference: settings.apiKeyReference)
            request.setValue("Bearer \(key)", forHTTPHeaderField: "Authorization")
            return
        }
        if provider.allowsMissingAPIKey {
            return
        }
        throw AppError.invalidAPIKey
    }
}
