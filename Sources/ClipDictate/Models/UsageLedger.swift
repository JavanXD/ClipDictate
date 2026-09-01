import Foundation

enum UsageCallKind: String, Codable, Equatable {
    case transcription
    case cleanup
}

struct UsageEvent: Codable, Equatable, Identifiable {
    var id: UUID
    var createdAt: Date
    var kind: UsageCallKind
    var model: String
    var audioSeconds: Double?
    var promptTokens: Int?
    var completionTokens: Int?
    var estimatedCostUSD: Double
    var costSource: OpenAIUsagePricing.CostSource

    init(
        id: UUID = UUID(),
        createdAt: Date = Date(),
        kind: UsageCallKind,
        model: String,
        audioSeconds: Double? = nil,
        promptTokens: Int? = nil,
        completionTokens: Int? = nil,
        estimatedCostUSD: Double,
        costSource: OpenAIUsagePricing.CostSource
    ) {
        self.id = id
        self.createdAt = createdAt
        self.kind = kind
        self.model = model
        self.audioSeconds = audioSeconds
        self.promptTokens = promptTokens
        self.completionTokens = completionTokens
        self.estimatedCostUSD = estimatedCostUSD
        self.costSource = costSource
    }
}

struct UsageTotals: Codable, Equatable {
    var successfulTranscriptions: Int = 0
    var transcriptionCalls: Int = 0
    var cleanupCalls: Int = 0
    var audioSeconds: Double = 0
    var estimatedCostUSD: Double = 0
    var promptTokens: Int = 0
    var completionTokens: Int = 0

    mutating func apply(_ event: UsageEvent) {
        switch event.kind {
        case .transcription:
            transcriptionCalls += 1
            successfulTranscriptions += 1
            if let seconds = event.audioSeconds {
                audioSeconds += max(0, seconds)
            }
        case .cleanup:
            cleanupCalls += 1
        }
        estimatedCostUSD += max(0, event.estimatedCostUSD)
        if let prompt = event.promptTokens {
            promptTokens += max(0, prompt)
        }
        if let completion = event.completionTokens {
            completionTokens += max(0, completion)
        }
    }

    var audioMinutes: Double {
        audioSeconds / 60.0
    }
}

struct UsageLedger: Codable, Equatable {
    static let currentVersion = 1
    static let maxRecentEvents = 100

    var version: Int = currentVersion
    var resetAt: Date?
    var firstEventAt: Date?
    var monthsWithUsage: Int = 0
    var monthKey: String
    var thisMonth: UsageTotals = .init()
    var allTime: UsageTotals = .init()
    var recentEvents: [UsageEvent] = []

    init(
        version: Int = currentVersion,
        resetAt: Date? = nil,
        firstEventAt: Date? = nil,
        monthsWithUsage: Int = 0,
        monthKey: String = UsageLedger.calendarMonthKey(for: Date()),
        thisMonth: UsageTotals = .init(),
        allTime: UsageTotals = .init(),
        recentEvents: [UsageEvent] = []
    ) {
        self.version = version
        self.resetAt = resetAt
        self.firstEventAt = firstEventAt
        self.monthsWithUsage = monthsWithUsage
        self.monthKey = monthKey
        self.thisMonth = thisMonth
        self.allTime = allTime
        self.recentEvents = recentEvents
    }

    static func calendarMonthKey(for date: Date, calendar: Calendar = .current) -> String {
        let comps = calendar.dateComponents([.year, .month], from: date)
        let year = comps.year ?? 0
        let month = comps.month ?? 0
        return String(format: "%04d-%02d", year, month)
    }

    mutating func ensureCurrentMonth(now: Date = Date(), calendar: Calendar = .current) {
        let key = Self.calendarMonthKey(for: now, calendar: calendar)
        if key != monthKey {
            monthKey = key
            thisMonth = .init()
        }
    }

    mutating func record(_ event: UsageEvent, calendar: Calendar = .current) {
        ensureCurrentMonth(now: event.createdAt, calendar: calendar)

        let key = Self.calendarMonthKey(for: event.createdAt, calendar: calendar)
        let isFirstEventEver = firstEventAt == nil
        let isFirstInMonth = thisMonth.transcriptionCalls == 0
            && thisMonth.cleanupCalls == 0
            && key == monthKey

        if isFirstEventEver {
            firstEventAt = event.createdAt
        }
        if isFirstInMonth {
            monthsWithUsage += 1
        }

        thisMonth.apply(event)
        allTime.apply(event)
        recentEvents.insert(event, at: 0)
        if recentEvents.count > Self.maxRecentEvents {
            recentEvents = Array(recentEvents.prefix(Self.maxRecentEvents))
        }
    }

    mutating func reset(at date: Date = Date()) {
        resetAt = date
        firstEventAt = nil
        monthsWithUsage = 0
        monthKey = Self.calendarMonthKey(for: date)
        thisMonth = .init()
        allTime = .init()
        recentEvents = []
    }

    var thisMonthSavingsUSD: Double {
        OpenAIUsagePricing.estimatedSavingsUSD(clipDictateCostUSD: thisMonth.estimatedCostUSD)
    }

    var allTimeSavingsUSD: Double {
        OpenAIUsagePricing.estimatedAllTimeSavingsUSD(
            monthsWithUsage: monthsWithUsage,
            clipDictateCostUSD: allTime.estimatedCostUSD
        )
    }
}

/// Result metadata returned by OpenAI clients for the local usage ledger.
struct RecordedAPIUsage: Equatable {
    var kind: UsageCallKind
    var model: String
    var audioSeconds: Double?
    var promptTokens: Int?
    var completionTokens: Int?
    var estimatedCostUSD: Double
    var costSource: OpenAIUsagePricing.CostSource

    func makeEvent(at date: Date = Date()) -> UsageEvent {
        UsageEvent(
            createdAt: date,
            kind: kind,
            model: model,
            audioSeconds: audioSeconds,
            promptTokens: promptTokens,
            completionTokens: completionTokens,
            estimatedCostUSD: estimatedCostUSD,
            costSource: costSource
        )
    }
}
