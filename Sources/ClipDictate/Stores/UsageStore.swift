import Foundation
import SwiftUI

@MainActor
final class UsageStore: ObservableObject {
    private let fileURL: URL
    private let encoder: JSONEncoder
    private let decoder: JSONDecoder

    @Published private(set) var ledger: UsageLedger

    init(fileURL: URL? = nil) {
        let resolvedURL: URL
        if let fileURL {
            resolvedURL = fileURL
        } else {
            let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
            let dir = appSupport.appendingPathComponent("ClipDictate", isDirectory: true)
            resolvedURL = dir.appendingPathComponent("usage-ledger.json", isDirectory: false)
        }
        self.fileURL = resolvedURL

        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        self.encoder = encoder

        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        self.decoder = decoder

        self.ledger = UsageStore.loadLedger(from: resolvedURL, decoder: decoder)
        self.ledger.ensureCurrentMonth()
    }

    func record(_ usage: RecordedAPIUsage) {
        ledger.record(usage.makeEvent())
        save()
    }

    func record(_ event: UsageEvent) {
        ledger.record(event)
        save()
    }

    func reset() {
        ledger.reset()
        save()
    }

    /// Test / preview helper: replace ledger without touching disk path conventions.
    func replaceLedger(_ newLedger: UsageLedger) {
        ledger = newLedger
        ledger.ensureCurrentMonth()
        save()
    }

    private func save() {
        do {
            let dir = fileURL.deletingLastPathComponent()
            try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            let data = try encoder.encode(ledger)
            try data.write(to: fileURL, options: [.atomic])
        } catch {
            AppLogger.error("usage_ledger_save_failed")
        }
    }

    private static func loadLedger(from url: URL, decoder: JSONDecoder) -> UsageLedger {
        do {
            let data = try Data(contentsOf: url)
            var ledger = try decoder.decode(UsageLedger.self, from: data)
            ledger.ensureCurrentMonth()
            return ledger
        } catch {
            return UsageLedger()
        }
    }
}
