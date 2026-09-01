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

    /// Label used for “saved vs a subscription” framing in Settings.
    /// ~$15/mo is a typical consumer dictation-app list price (2026), not a specific vendor.
    static let alternativeName = "a typical dictation subscription"
    static let alternativeMonthlyUSD: Double = 15.0

    // MARK: - Transcription (per audio minute)

    /// USD per minute of audio. Matches `docs/usage-estimates.md`.
    static func transcriptionUSDPerMinute(model: String) -> Double {
        let normalized = model.lowercased()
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
            let usd =
                Double(promptTokens) / 1_000_000.0 * tokenRate.inputPerMillion
                + Double(completionTokens) / 1_000_000.0 * tokenRate.outputPerMillion
            return (usd, .tokens)
        }

        let minutes = max(0, audioSeconds) / 60.0
        let usd = minutes * transcriptionUSDPerMinute(model: model)
        return (usd, .duration)
    }

    // MARK: - Cleanup (chat completions)

    /// Approximate USD per 1M tokens for cleanup chat models.
    static func chatTokenRates(model: String) -> (inputPerMillion: Double, outputPerMillion: Double) {
        let normalized = model.lowercased()
        if normalized.contains("mini") {
            // gpt-4o-mini-class list pricing (approx).
            return (0.15, 0.60)
        }
        // gpt-4o and unknown cleanup models → higher tier.
        return (2.50, 10.00)
    }

    /// Token rates when transcription responses report token usage (gpt-4o*-transcribe).
    private static func transcriptionTokenRates(model: String) -> (inputPerMillion: Double, outputPerMillion: Double)? {
        let normalized = model.lowercased()
        guard normalized.contains("transcribe") else { return nil }
        if normalized.contains("mini") {
            return (1.25, 5.00)
        }
        return (2.50, 10.00)
    }

    static func estimateCleanupCostUSD(
        model: String,
        promptTokens: Int?,
        completionTokens: Int?,
        rawCharacterCount: Int
    ) -> (usd: Double, source: CostSource, promptTokens: Int, completionTokens: Int) {
        if let promptTokens, let completionTokens {
            let rates = chatTokenRates(model: model)
            let usd =
                Double(promptTokens) / 1_000_000.0 * rates.inputPerMillion
                + Double(completionTokens) / 1_000_000.0 * rates.outputPerMillion
            return (usd, .tokens, promptTokens, completionTokens)
        }

        // ~4 characters per token; add a small fixed overhead for the system prompt.
        let estimatedPrompt = max(64, (rawCharacterCount / 4) + 180)
        let estimatedCompletion = max(32, rawCharacterCount / 4)
        let rates = chatTokenRates(model: model)
        let usd =
            Double(estimatedPrompt) / 1_000_000.0 * rates.inputPerMillion
            + Double(estimatedCompletion) / 1_000_000.0 * rates.outputPerMillion
        return (usd, .characterFallback, estimatedPrompt, estimatedCompletion)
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
}
