import Foundation

/// Approximate OpenAI list prices for local usage estimates.
///
/// Keep in sync with `docs/usage-estimates.md`.
/// Estimates are **not** a substitute for the OpenAI billing dashboard.
enum OpenAIUsagePricing {
    enum CostSource: String, Codable, Equatable {
        case duration
        case tokens
        case characterFallback
    }

    /// OpenAI API pricing page used to verify cleanup chat rates.
    /// Retrieved 2026-09-01 — re-check when OpenAI changes list prices.
    static let pricingSourceURL = "https://platform.openai.com/docs/pricing"

    /// Label used for “saved vs a subscription” framing in Settings.
    /// ~$15/mo is a typical consumer dictation-app list price (2026), not a specific vendor.
    static let alternativeName = "a typical dictation subscription"
    static let alternativeMonthlyUSD: Double = 15.0

    // MARK: - Transcription (per audio minute)

    /// USD per minute of audio. Matches `docs/usage-estimates.md`.
    static func transcriptionUSDPerMinute(model: String) -> Double {
        let normalized = model.lowercased()
        if isGPTTranscribeFamily(normalized) {
            // OpenAI list price for `gpt-transcribe` (duration-billed).
            return 0.0045
        }
        if normalized.contains("mini") {
            return 0.003
        }
        // gpt-4o-transcribe, whisper-1, and unknown transcription models → higher tier.
        return 0.006
    }

    static func estimateTranscriptionCostUSD(
        model: String,
        audioSeconds: TimeInterval,
        promptTokens: Int? = nil,
        completionTokens: Int? = nil
    ) -> (usd: Double, source: CostSource) {
        if let promptTokens, let completionTokens,
           let tokenRate = transcriptionTokenRates(model: model) {
            let usd = tokenCostUSD(
                promptTokens: promptTokens,
                completionTokens: completionTokens,
                rates: tokenRate
            )
            return (usd, .tokens)
        }

        let minutes = max(0, audioSeconds) / 60.0
        let usd = minutes * transcriptionUSDPerMinute(model: model)
        return (usd, .duration)
    }

    // MARK: - Cleanup (chat completions)

    /// USD per 1M tokens for cleanup chat models shipped in ClipDictate defaults.
    ///
    /// Verified against OpenAI list prices (2026-09-01):
    /// - `gpt-4o-mini`: $0.15 input / $0.60 output
    /// - `gpt-4o`: $2.50 input / $10.00 output
    ///
    /// Unknown models fall back to the `gpt-4o` tier so estimates err high rather than low.
    static func chatTokenRates(model: String) -> (inputPerMillion: Double, outputPerMillion: Double) {
        switch normalizedCleanupModelID(model) {
        case .gpt4oMini:
            return (0.15, 0.60)
        case .gpt4o:
            return (2.50, 10.00)
        case .unknownMiniClass:
            // Other *-mini chat models (not in AppSettings defaults today).
            return (0.15, 0.60)
        case .unknown:
            return (2.50, 10.00)
        }
    }

    /// Token rates when transcription responses report token usage (gpt-4o*-transcribe).
    /// `gpt-transcribe` is duration-priced only — ignore any token usage fields for estimates.
    private static func transcriptionTokenRates(model: String) -> (inputPerMillion: Double, outputPerMillion: Double)? {
        let normalized = model.lowercased()
        guard normalized.contains("transcribe") else { return nil }
        if isGPTTranscribeFamily(normalized) {
            return nil
        }
        if normalized.contains("mini") {
            return (1.25, 5.00)
        }
        return (2.50, 10.00)
    }

    private static func isGPTTranscribeFamily(_ normalized: String) -> Bool {
        normalized == "gpt-transcribe"
            || normalized.hasPrefix("gpt-transcribe-")
            || normalized == "gpt-live-transcribe"
            || normalized.hasPrefix("gpt-live-transcribe-")
    }

    static func estimateCleanupCostUSD(
        model: String,
        promptTokens: Int?,
        completionTokens: Int?,
        totalTokens: Int? = nil,
        rawCharacterCount: Int
    ) -> (usd: Double, source: CostSource, promptTokens: Int, completionTokens: Int) {
        let resolved = resolveCleanupTokenCounts(
            promptTokens: promptTokens,
            completionTokens: completionTokens,
            totalTokens: totalTokens,
            rawCharacterCount: rawCharacterCount
        )
        let rates = chatTokenRates(model: model)
        let usd = tokenCostUSD(
            promptTokens: resolved.promptTokens,
            completionTokens: resolved.completionTokens,
            rates: rates
        )
        return (usd, resolved.source, resolved.promptTokens, resolved.completionTokens)
    }

    /// Prefer API-reported token counts; derive missing side from `total_tokens` when possible.
    static func resolveCleanupTokenCounts(
        promptTokens: Int?,
        completionTokens: Int?,
        totalTokens: Int?,
        rawCharacterCount: Int
    ) -> (promptTokens: Int, completionTokens: Int, source: CostSource) {
        let prompt = promptTokens.map { max(0, $0) }
        let completion = completionTokens.map { max(0, $0) }
        let total = totalTokens.map { max(0, $0) }

        if let prompt, let completion {
            return (prompt, completion, .tokens)
        }

        if let prompt, let total, total >= prompt {
            return (prompt, total - prompt, .tokens)
        }

        if let completion, let total, total >= completion {
            return (total - completion, completion, .tokens)
        }

        // ~4 characters per token; add a small fixed overhead for the system prompt.
        let estimatedPrompt = max(64, (rawCharacterCount / 4) + 180)
        let estimatedCompletion = max(32, rawCharacterCount / 4)
        return (estimatedPrompt, estimatedCompletion, .characterFallback)
    }

    // MARK: - Savings

    /// Monthly framing: typical subscription price minus estimated ClipDictate API spend.
    static func estimatedSavingsUSD(clipDictateCostUSD: Double, alternativeMonthlyUSD: Double = alternativeMonthlyUSD) -> Double {
        max(0, alternativeMonthlyUSD - max(0, clipDictateCostUSD))
    }

    /// All-time framing: each calendar month that had usage is counted as one subscription month avoided.
    static func estimatedAllTimeSavingsUSD(
        monthsWithUsage: Int,
        clipDictateCostUSD: Double,
        alternativeMonthlyUSD: Double = alternativeMonthlyUSD
    ) -> Double {
        let alternativeTotal = Double(max(0, monthsWithUsage)) * alternativeMonthlyUSD
        return max(0, alternativeTotal - max(0, clipDictateCostUSD))
    }

    // MARK: - Private

    private enum CleanupModelID {
        case gpt4oMini
        case gpt4o
        case unknownMiniClass
        case unknown
    }

    private static func normalizedCleanupModelID(_ model: String) -> CleanupModelID {
        let normalized = model.lowercased()
        if normalized.hasPrefix("gpt-4o-mini") || normalized == "gpt-4o-mini" {
            return .gpt4oMini
        }
        if normalized.hasPrefix("gpt-4o") || normalized == "gpt-4o" {
            return .gpt4o
        }
        if normalized.contains("mini") {
            return .unknownMiniClass
        }
        return .unknown
    }

    private static func tokenCostUSD(
        promptTokens: Int,
        completionTokens: Int,
        rates: (inputPerMillion: Double, outputPerMillion: Double)
    ) -> Double {
        Double(promptTokens) / 1_000_000.0 * rates.inputPerMillion
            + Double(completionTokens) / 1_000_000.0 * rates.outputPerMillion
    }
}
