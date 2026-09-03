import Foundation

/// Splits a transcript into dictated content and an explicitly marked spoken instruction.
///
/// Only used when the user opted into `SpokenInstructionMode.triggerPhrase`. Matching
/// ignores case, diacritics, and punctuation because speech-to-text spells the trigger
/// differently every time ("Instruction:", "instruction,", "INSTRUCTION").
enum SpokenInstructionParser {
    static let defaultTriggerPhrase = "instruction"

    struct Parsed: Equatable {
        /// Dictated text with the trigger phrase and everything after it removed.
        var content: String
        /// Instruction spoken after the trigger phrase, or `nil` when no trigger was found.
        var instruction: String?
    }

    /// Returns the whole transcript as content whenever the trigger is missing or the
    /// instruction would be empty — a failed match must never drop spoken words.
    static func parse(transcript: String, triggerPhrase: String) -> Parsed {
        let unsplit = Parsed(content: transcript, instruction: nil)

        let triggerTokens = tokenize(triggerPhrase).map(\.token)
        guard !triggerTokens.isEmpty else { return unsplit }

        let spoken = tokenize(transcript)
        guard spoken.count >= triggerTokens.count else { return unsplit }

        guard let match = firstMatch(in: spoken.map(\.token), of: triggerTokens) else {
            return unsplit
        }

        let contentEnd = spoken[match].range.lowerBound
        let instructionStart = spoken[match + triggerTokens.count - 1].range.upperBound

        let instruction = trimmingLeadingNoise(String(transcript[instructionStart...]))
        guard !instruction.isEmpty else { return unsplit }

        return Parsed(
            content: String(transcript[..<contentEnd]).trimmingCharacters(in: .whitespacesAndNewlines),
            instruction: instruction
        )
    }

    /// First occurrence wins, so "draft … instruction: translate it" keeps the draft as content.
    private static func firstMatch(in tokens: [String], of pattern: [String]) -> Int? {
        guard tokens.count >= pattern.count else { return nil }
        for start in 0...(tokens.count - pattern.count) {
            if Array(tokens[start..<(start + pattern.count)]) == pattern {
                return start
            }
        }
        return nil
    }

    /// Drops the separator between trigger and instruction ("instruction: …") without
    /// touching the instruction's own trailing punctuation.
    private static func trimmingLeadingNoise(_ text: String) -> String {
        let head = text.drop { $0.isWhitespace || $0.isPunctuation || $0.isSymbol }
        return String(head).trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func tokenize(_ text: String) -> [(token: String, range: Range<String.Index>)] {
        var tokens: [(String, Range<String.Index>)] = []
        var current = ""
        var start: String.Index?
        var index = text.startIndex

        while index < text.endIndex {
            let character = text[index]
            if character.isLetter || character.isNumber {
                if start == nil { start = index }
                current.append(character)
            } else if let begin = start {
                tokens.append((fold(current), begin..<index))
                current = ""
                start = nil
            }
            index = text.index(after: index)
        }

        if let begin = start {
            tokens.append((fold(current), begin..<text.endIndex))
        }
        return tokens
    }

    private static func fold(_ text: String) -> String {
        text.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: nil)
    }
}
