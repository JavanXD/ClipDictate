import Foundation

/// Cloud or local backend that speaks the OpenAI `/v1` audio + chat API.
///
/// ClipDictate ships **OpenAI** as the default. Groq, Cloudflare, and a custom
/// base URL share the same HTTP adapter (`POST /audio/transcriptions`,
/// `POST /chat/completions`).
enum SpeechProviderID: String, Codable, CaseIterable, Identifiable {
    case openai
    case groq
    case cloudflare
    case custom

    var id: String { rawValue }
}

struct SpeechProvider: Equatable, Identifiable {
    var id: SpeechProviderID
    var displayName: String
    var defaultBaseURL: URL
    var apiKeyReference: String
    var keyPlaceholder: String
    var transcriptionModels: [String]
    var cleanupModels: [String]
    /// Local Whisper servers often ignore Authorization.
    var allowsMissingAPIKey: Bool
    /// Tiny paid chat probe (OpenAI billing). Skip for local servers.
    var supportsBillingProbe: Bool
    var helpURL: URL?
    var shortHelp: String

    var defaultTranscriptionModel: String { transcriptionModels.first ?? "whisper-1" }
    var defaultCleanupModel: String { cleanupModels.first ?? "" }

    /// Custom server and Cloudflare Worker use `AppSettings.apiBaseURL`.
    var usesConfigurableBaseURL: Bool {
        switch id {
        case .custom, .cloudflare:
            return true
        case .openai, .groq:
            return false
        }
    }

    static let openai = SpeechProvider(
        id: .openai,
        displayName: "OpenAI",
        defaultBaseURL: URL(string: "https://api.openai.com/v1")!,
        apiKeyReference: "openai_api_key",
        keyPlaceholder: "sk-…",
        transcriptionModels: [
            "gpt-4o-mini-transcribe",
            "gpt-4o-transcribe",
            "whisper-1"
        ],
        cleanupModels: [
            "gpt-4o-mini",
            "gpt-4o"
        ],
        allowsMissingAPIKey: false,
        supportsBillingProbe: true,
        helpURL: URL(string: "https://platform.openai.com/api-keys"),
        shortHelp: "Default. Needs API billing credit — a ChatGPT plan does not cover this."
    )

    static let groq = SpeechProvider(
        id: .groq,
        displayName: "Groq",
        defaultBaseURL: URL(string: "https://api.groq.com/openai/v1")!,
        apiKeyReference: "groq_api_key",
        keyPlaceholder: "gsk-…",
        transcriptionModels: [
            "whisper-large-v3-turbo",
            "whisper-large-v3"
        ],
        cleanupModels: [
            "llama-3.1-8b-instant",
            "llama-3.3-70b-versatile"
        ],
        allowsMissingAPIKey: false,
        supportsBillingProbe: false,
        helpURL: URL(string: "https://console.groq.com/keys"),
        shortHelp: "Fast Whisper over the OpenAI-compatible API. Key is stored separately from OpenAI."
    )

    static let cloudflare = SpeechProvider(
        id: .cloudflare,
        displayName: "Cloudflare",
        defaultBaseURL: URL(string: "https://example.invalid/v1")!,
        apiKeyReference: "cloudflare_api_key",
        keyPlaceholder: "Worker secret",
        transcriptionModels: [
            "whisper-1",
            "@cf/openai/whisper-large-v3-turbo"
        ],
        cleanupModels: [
            "@cf/zai-org/glm-4.7-flash",
            "@cf/meta/llama-3.1-8b-instruct-fast"
        ],
        allowsMissingAPIKey: false,
        supportsBillingProbe: false,
        helpURL: URL(string: "https://github.com/JavanXD/ClipDictate/tree/main/examples/cloudflare-speech-worker"),
        shortHelp: "Your Cloudflare Worker. Deploy the example, then paste its HTTPS address and secret. Whisper plus optional cleanup on Workers AI."
    )

    static let custom = SpeechProvider(
        id: .custom,
        displayName: "Custom server",
        defaultBaseURL: URL(string: "http://127.0.0.1:8000/v1")!,
        apiKeyReference: "custom_api_key",
        keyPlaceholder: "optional for most local servers",
        transcriptionModels: [
            "whisper-1"
        ],
        cleanupModels: [],
        allowsMissingAPIKey: true,
        supportsBillingProbe: false,
        helpURL: nil,
        shortHelp: "Your own OpenAI-compatible server. Needs POST /audio/transcriptions; cleanup optional via POST /chat/completions on the same address."
    )

    /// When a custom server has no `/models` route, cleanup still uses this default chat model id.
    static let customFallbackCleanupModel = "gpt-4o-mini"

    /// Chat models from built-in providers; used to match `/models` listings on custom servers.
    static var knownChatModelCatalog: [String] {
        openai.cleanupModels + groq.cleanupModels + cloudflare.cleanupModels
    }

    static let all: [SpeechProvider] = [.openai, .groq, .cloudflare, .custom]

    static func named(_ id: SpeechProviderID) -> SpeechProvider {
        switch id {
        case .openai: return .openai
        case .groq: return .groq
        case .cloudflare: return .cloudflare
        case .custom: return .custom
        }
    }
}

extension AppSettings {
    var speechProvider: SpeechProvider {
        SpeechProvider.named(speechProviderID)
    }

    var resolvedAPIBaseURL: URL {
        OpenAICompatibleEndpoint.resolveBaseURL(
            providerID: speechProviderID,
            customURL: apiBaseURL
        )
    }

    var customEndpointEvaluation: OpenAICompatibleEndpoint.Evaluation {
        OpenAICompatibleEndpoint.evaluate(
            providerID: speechProviderID,
            customURL: apiBaseURL
        )
    }

    func requireAPIBaseURL() throws -> URL {
        try OpenAICompatibleEndpoint.requireBaseURL(
            providerID: speechProviderID,
            customURL: apiBaseURL
        )
    }

    var usesOpenAIUsageEstimates: Bool {
        speechProviderID == .openai
    }
}
