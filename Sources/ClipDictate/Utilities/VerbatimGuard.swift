import Foundation

/// Rejects post-processing output that looks like the model *executed* the dictation
/// instead of tidying it.
///
/// This is the backstop for prompt injection through the microphone. A hardened cleanup
/// prompt raises the bar but cannot be proven safe, so the output is also checked against
/// what was actually said. When it no longer resembles the transcript, the raw transcript
/// goes to the clipboard instead.
enum VerbatimGuard {
    enum Decision: Equatable {
        case allowed
        case rejected(reason: String)
    }

    /// How far output may drift from the raw transcript before it is discarded.
    enum Tolerance {
        /// Presets that only tidy the same text in the same language.
        case cleanupOnly
        /// Operator-typed custom instructions (translation, tone) legitimately rewrite words.
        case operatorTransform

        var lengthBounds: ClosedRange<Double> {
            switch self {
            case .cleanupOnly:
                return 0.5...1.6
            case .operatorTransform:
                return 0.35...2.2
            }
        }

        /// Minimum share of spoken words that must survive. `nil` skips the check.
        var minimumWordRetention: Double? {
            switch self {
            case .cleanupOnly:
                return 0.5
            case .operatorTransform:
                return nil
            }
        }
    }

    /// Words shorter than this are filler and grammar glue that cleanup may drop freely.
    private static let significantWordLength = 4

    static func evaluate(raw: String, candidate: String, tolerance: Tolerance) -> Decision {
        let spoken = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        let produced = candidate.trimmingCharacters(in: .whitespacesAndNewlines)

        guard !produced.isEmpty else { return .rejected(reason: "empty_output") }

        // Ratios over a handful of characters are noise, not signal.
        guard spoken.count >= 24 else { return .allowed }

        let ratio = Double(produced.count) / Double(spoken.count)
        let bounds = tolerance.lengthBounds
        if ratio < bounds.lowerBound { return .rejected(reason: "output_too_short") }
        if ratio > bounds.upperBound { return .rejected(reason: "output_too_long") }

        if let minimumRetention = tolerance.minimumWordRetention {
            let spokenWords = significantWords(spoken)
            // Too few distinctive words to measure retention against.
            guard spokenWords.count >= 5 else { return .allowed }

            let kept = spokenWords.intersection(significantWords(produced)).count
            let retention = Double(kept) / Double(spokenWords.count)
            if retention < minimumRetention { return .rejected(reason: "words_not_preserved") }
        }

        return .allowed
    }

    /// Human-readable reason shown in History next to a guarded transcript.
    static func explanation(for reason: String) -> String {
        switch reason {
        case "empty_output":
            return "AI returned nothing — copied your words instead."
        case "output_too_short":
            return "AI dropped most of your words — copied your words instead."
        case "output_too_long":
            return "AI wrote new content instead of your words — copied your words instead."
        case "words_not_preserved":
            return "AI replaced your wording — copied your words instead."
        default:
            return "AI output was discarded — copied your words instead."
        }
    }

    private static func significantWords(_ text: String) -> Set<String> {
        var words: Set<String> = []
        var current = ""

        func flush() {
            if current.count >= significantWordLength {
                words.insert(current.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: nil))
            }
            current = ""
        }

        for character in text {
            if character.isLetter || character.isNumber {
                current.append(character)
            } else {
                flush()
            }
        }
        flush()

        return words
    }
}
