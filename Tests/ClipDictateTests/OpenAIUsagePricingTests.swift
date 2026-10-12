import XCTest
@testable import ClipDictate

final class OpenAIUsagePricingTests: XCTestCase {
    func testMiniTranscriptionUsesScenarioARate() {
        let estimate = OpenAIUsagePricing.estimateTranscriptionCostUSD(
            model: "gpt-4o-mini-transcribe",
            audioSeconds: 60
        )
        XCTAssertEqual(estimate.usd, 0.003, accuracy: 0.000_000_1)
        XCTAssertEqual(estimate.source, .duration)
    }

    func testFullTranscriptionUsesScenarioBRate() {
        let estimate = OpenAIUsagePricing.estimateTranscriptionCostUSD(
            model: "gpt-4o-transcribe",
            audioSeconds: 120
        )
        XCTAssertEqual(estimate.usd, 0.012, accuracy: 0.000_000_1)
        XCTAssertEqual(estimate.source, .duration)
    }

    func testWhisperMatchesFullRate() {
        let perMinute = OpenAIUsagePricing.transcriptionUSDPerMinute(model: "whisper-1")
        XCTAssertEqual(perMinute, 0.006, accuracy: 0.000_000_1)
    }

    func testGPTTranscribeUsesDurationListPrice() {
        let estimate = OpenAIUsagePricing.estimateTranscriptionCostUSD(
            model: "gpt-transcribe",
            audioSeconds: 60,
            promptTokens: 1_000_000,
            completionTokens: 0
        )
        XCTAssertEqual(estimate.usd, 0.0045, accuracy: 0.000_000_1)
        XCTAssertEqual(estimate.source, .duration)
    }

    func testTranscriptionPrefersTokenUsageWhenPresent() {
        let estimate = OpenAIUsagePricing.estimateTranscriptionCostUSD(
            model: "gpt-4o-mini-transcribe",
            audioSeconds: 60,
            promptTokens: 1_000_000,
            completionTokens: 0
        )
        XCTAssertEqual(estimate.usd, 1.25, accuracy: 0.000_1)
        XCTAssertEqual(estimate.source, .tokens)
    }

    func testCleanupUsesReportedTokens() {
        let estimate = OpenAIUsagePricing.estimateCleanupCostUSD(
            model: "gpt-4o-mini",
            promptTokens: 1_000_000,
            completionTokens: 1_000_000,
            rawCharacterCount: 100
        )
        XCTAssertEqual(estimate.usd, 0.15 + 0.60, accuracy: 0.000_1)
        XCTAssertEqual(estimate.source, .tokens)
        XCTAssertEqual(estimate.promptTokens, 1_000_000)
        XCTAssertEqual(estimate.completionTokens, 1_000_000)
    }

    func testCleanupGpt4oUsesHigherTierRates() {
        let estimate = OpenAIUsagePricing.estimateCleanupCostUSD(
            model: "gpt-4o",
            promptTokens: 1_000_000,
            completionTokens: 1_000_000,
            rawCharacterCount: 100
        )
        XCTAssertEqual(estimate.usd, 2.50 + 10.00, accuracy: 0.000_1)
        XCTAssertEqual(estimate.source, .tokens)
    }

    func testChatTokenRatesMatchOpenAIListPrices() {
        let mini = OpenAIUsagePricing.chatTokenRates(model: "gpt-4o-mini")
        XCTAssertEqual(mini.inputPerMillion, 0.15, accuracy: 0.000_001)
        XCTAssertEqual(mini.outputPerMillion, 0.60, accuracy: 0.000_001)

        let full = OpenAIUsagePricing.chatTokenRates(model: "gpt-4o")
        XCTAssertEqual(full.inputPerMillion, 2.50, accuracy: 0.000_001)
        XCTAssertEqual(full.outputPerMillion, 10.00, accuracy: 0.000_001)
    }

    func testCleanupDerivesCompletionFromTotalTokens() {
        let resolved = OpenAIUsagePricing.resolveCleanupTokenCounts(
            promptTokens: 300,
            completionTokens: nil,
            totalTokens: 500,
            rawCharacterCount: 400
        )
        XCTAssertEqual(resolved.promptTokens, 300)
        XCTAssertEqual(resolved.completionTokens, 200)
        XCTAssertEqual(resolved.source, .tokens)

        let estimate = OpenAIUsagePricing.estimateCleanupCostUSD(
            model: "gpt-4o-mini",
            promptTokens: 300,
            completionTokens: nil,
            totalTokens: 500,
            rawCharacterCount: 400
        )
        XCTAssertEqual(estimate.source, .tokens)
        XCTAssertEqual(estimate.promptTokens, 300)
        XCTAssertEqual(estimate.completionTokens, 200)
    }

    func testCleanupDerivesPromptFromTotalTokens() {
        let resolved = OpenAIUsagePricing.resolveCleanupTokenCounts(
            promptTokens: nil,
            completionTokens: 120,
            totalTokens: 420,
            rawCharacterCount: 400
        )
        XCTAssertEqual(resolved.promptTokens, 300)
        XCTAssertEqual(resolved.completionTokens, 120)
        XCTAssertEqual(resolved.source, .tokens)
    }

    func testCleanupFallsBackToCharacters() {
        let estimate = OpenAIUsagePricing.estimateCleanupCostUSD(
            model: "gpt-4o-mini",
            promptTokens: nil,
            completionTokens: nil,
            rawCharacterCount: 400
        )
        XCTAssertEqual(estimate.source, .characterFallback)
        XCTAssertGreaterThan(estimate.usd, 0)
        XCTAssertEqual(estimate.promptTokens, 100 + 180)
        XCTAssertEqual(estimate.completionTokens, 100)
    }

    func testSavingsNeverNegative() {
        XCTAssertEqual(OpenAIUsagePricing.estimatedSavingsUSD(clipDictateCostUSD: 20), 0)
        XCTAssertEqual(
            OpenAIUsagePricing.estimatedSavingsUSD(clipDictateCostUSD: 3),
            12,
            accuracy: 0.000_1
        )
        XCTAssertEqual(
            OpenAIUsagePricing.estimatedAllTimeSavingsUSD(monthsWithUsage: 2, clipDictateCostUSD: 1),
            29,
            accuracy: 0.000_1
        )
    }

    func testAlternativeAssumptionsMatchPublicListPrice() {
        XCTAssertEqual(OpenAIUsagePricing.alternativeName, "a typical dictation subscription")
        XCTAssertEqual(OpenAIUsagePricing.alternativeMonthlyUSD, 15, accuracy: 0.001)
    }
}

final class UsageLedgerTests: XCTestCase {
    func testRecordAggregatesAndRoundTrip() throws {
        var ledger = UsageLedger(monthKey: "2026-09")
        let event = UsageEvent(
            createdAt: date(2026, 9, 1, 12),
            kind: .transcription,
            model: "gpt-4o-mini-transcribe",
            audioSeconds: 30,
            estimatedCostUSD: 0.0015,
            costSource: .duration
        )
        ledger.record(event, calendar: utcCalendar)

        XCTAssertEqual(ledger.monthsWithUsage, 1)
        XCTAssertEqual(ledger.thisMonth.successfulTranscriptions, 1)
        XCTAssertEqual(ledger.thisMonth.audioSeconds, 30, accuracy: 0.001)
        XCTAssertEqual(ledger.allTime.estimatedCostUSD, 0.0015, accuracy: 0.000_000_1)
        XCTAssertEqual(ledger.recentEvents.count, 1)

        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601

        let data = try encoder.encode(ledger)
        let decoded = try decoder.decode(UsageLedger.self, from: data)
        XCTAssertEqual(decoded, ledger)
    }

    func testMonthRolloverResetsThisMonthOnly() {
        var ledger = UsageLedger(monthKey: "2026-08")
        ledger.record(
            UsageEvent(
                createdAt: date(2026, 8, 31, 10),
                kind: .transcription,
                model: "gpt-4o-mini-transcribe",
                audioSeconds: 60,
                estimatedCostUSD: 0.003,
                costSource: .duration
            ),
            calendar: utcCalendar
        )
        ledger.record(
            UsageEvent(
                createdAt: date(2026, 9, 1, 10),
                kind: .cleanup,
                model: "gpt-4o-mini",
                promptTokens: 100,
                completionTokens: 50,
                estimatedCostUSD: 0.0001,
                costSource: .tokens
            ),
            calendar: utcCalendar
        )

        XCTAssertEqual(ledger.monthKey, "2026-09")
        XCTAssertEqual(ledger.thisMonth.transcriptionCalls, 0)
        XCTAssertEqual(ledger.thisMonth.cleanupCalls, 1)
        XCTAssertEqual(ledger.allTime.transcriptionCalls, 1)
        XCTAssertEqual(ledger.allTime.cleanupCalls, 1)
        XCTAssertEqual(ledger.monthsWithUsage, 2)
        XCTAssertEqual(ledger.thisMonthSavingsUSD, 15 - 0.0001, accuracy: 0.000_01)
    }

    func testResetClearsTotals() {
        var ledger = UsageLedger()
        ledger.record(
            UsageEvent(
                kind: .transcription,
                model: "whisper-1",
                audioSeconds: 10,
                estimatedCostUSD: 0.001,
                costSource: .duration
            )
        )
        ledger.reset(at: date(2026, 9, 1, 0))
        XCTAssertEqual(ledger.monthsWithUsage, 0)
        XCTAssertNil(ledger.firstEventAt)
        XCTAssertEqual(ledger.allTime.transcriptionCalls, 0)
        XCTAssertTrue(ledger.recentEvents.isEmpty)
        XCTAssertNotNil(ledger.resetAt)
    }

    @MainActor
    func testUsageStorePersistsToDisk() throws {
        let temp = FileManager.default.temporaryDirectory
            .appendingPathComponent("ClipDictate-usage-\(UUID().uuidString).json")
        defer { try? FileManager.default.removeItem(at: temp) }

        let store = UsageStore(fileURL: temp)
        store.record(
            RecordedAPIUsage(
                kind: .transcription,
                model: "gpt-4o-mini-transcribe",
                audioSeconds: 45,
                promptTokens: nil,
                completionTokens: nil,
                estimatedCostUSD: 0.00225,
                costSource: .duration
            )
        )

        let reloaded = UsageStore(fileURL: temp)
        XCTAssertEqual(reloaded.ledger.allTime.transcriptionCalls, 1)
        XCTAssertEqual(reloaded.ledger.allTime.audioSeconds, 45, accuracy: 0.001)
        XCTAssertEqual(reloaded.ledger.allTime.estimatedCostUSD, 0.00225, accuracy: 0.000_000_1)
    }

    private var utcCalendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        return calendar
    }

    private func date(_ year: Int, _ month: Int, _ day: Int, _ hour: Int) -> Date {
        var comps = DateComponents()
        comps.year = year
        comps.month = month
        comps.day = day
        comps.hour = hour
        return utcCalendar.date(from: comps)!
    }
}
