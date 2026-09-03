import Foundation

/// API key status for Settings (and verification).
///
/// Listing models alone is not enough: OpenAI can accept a key while the account
/// has no credit left. A tiny paid probe catches that.
struct APIKeyHealth: Equatable {
    enum Kind: Equatable {
        case idle
        case checking
        case missing
        case invalidKey(detail: String)
        case noCredits(detail: String)
        case ready(Ready)
        case error(detail: String)
    }

    struct Ready: Equatable {
        var keySuffix: String
        var transcriptionModels: [String]
        var cleanupModels: [String]
    }

    var kind: Kind

    static let idle = APIKeyHealth(kind: .idle)
    static let checking = APIKeyHealth(kind: .checking)
    static let missing = APIKeyHealth(kind: .missing)

    var isUsableForDictation: Bool {
        if case .ready = kind { return true }
        return false
    }

    var title: String {
        switch kind {
        case .idle:
            return "Not checked yet"
        case .checking:
            return "Checking…"
        case .missing:
            return "No key saved"
        case .invalidKey:
            return "Key not accepted"
        case .noCredits:
            return "Out of credit"
        case .ready:
            return "Looks good"
        case .error:
            return "Couldn’t check"
        }
    }

    var detail: String {
        detail(for: .openai)
    }

    func detail(for provider: SpeechProvider) -> String {
        switch kind {
        case .idle:
            if provider.id == .cloudflare {
                return "Add your Worker address and secret, then click Check."
            }
            if provider.id == .custom {
                return "Enter the server address, then click Check."
            }
            return "Save a key, then click Check key."
        case .checking:
            switch provider.id {
            case .custom:
                return "Checking the server…"
            case .cloudflare:
                return "Checking the Worker…"
            case .groq:
                return "Checking with Groq…"
            case .openai:
                return "Checking with OpenAI…"
            }
        case .missing:
            if provider.id == .custom {
                return "A key is optional for most local servers. Click Check to test the address."
            }
            if provider.id == .cloudflare {
                return "Paste the Worker secret you set with wrangler, then click Save."
            }
            if provider.id == .groq {
                return "Paste your Groq API key above, then click Save."
            }
            return "Paste your OpenAI API key above, then click Save."
        case .invalidKey(let detail):
            return simplifyOpenAIDetail(detail) ?? "This key was rejected. Get a new one at platform.openai.com → API keys."
        case .noCredits(let detail):
            return simplifyOpenAIDetail(detail)
                ?? "No API credit left. Add credit under Billing. A ChatGPT plan does not cover this."
        case .error(let detail):
            return simplifyOpenAIDetail(detail) ?? "Something went wrong. Try again in a moment."
        case .ready(let ready):
            var lines: [String] = []
            if ready.keySuffix.isEmpty {
                lines.append(provider.usesConfigurableBaseURL ? "The server is reachable." : "The API is reachable.")
            } else {
                lines.append("Your key works (ends in …\(ready.keySuffix)).")
            }
            if !ready.transcriptionModels.isEmpty {
                lines.append("Dictation: \(ready.transcriptionModels.joined(separator: ", ")).")
            }
            if !ready.cleanupModels.isEmpty {
                lines.append("Cleanup: \(ready.cleanupModels.joined(separator: ", ")).")
            } else if provider.usesConfigurableBaseURL {
                lines.append("Cleanup needs POST /chat/completions (no chat models listed).")
            }
            if provider.supportsBillingProbe && !ready.keySuffix.isEmpty {
                lines.append("To see remaining balance, open Billing in your browser.")
            }
            return lines.joined(separator: " ")
        }
    }

    var systemImage: String {
        switch kind {
        case .idle, .missing:
            return "key.slash"
        case .checking:
            return "ellipsis.circle"
        case .invalidKey, .noCredits, .error:
            return "exclamationmark.triangle.fill"
        case .ready:
            return "checkmark.circle.fill"
        }
    }

    var isCompleteForSetupChecklist: Bool {
        isUsableForDictation
    }

    /// Prefer OpenAI’s own short message when it’s already plain English.
    private func simplifyOpenAIDetail(_ raw: String) -> String? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        // Drop noisy machine prefixes we may have added earlier.
        var text = trimmed
        for prefix in [
            "OpenAI quota/billing blocked this request (HTTP 429). ",
            "OpenAI quota/billing blocked this request (HTTP 403). ",
            "OpenAI API key missing or rejected (HTTP 401). "
        ] {
            if text.hasPrefix(prefix) {
                text = String(text.dropFirst(prefix.count))
            }
        }
        // Drop trailing [error_code] tags for normal users.
        if let bracket = text.range(of: #"\s*\[[a-z0-9_\-]+\]\s*$"#, options: .regularExpression) {
            text.removeSubrange(bracket)
        }
        text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        return text.isEmpty ? nil : text
    }
}
