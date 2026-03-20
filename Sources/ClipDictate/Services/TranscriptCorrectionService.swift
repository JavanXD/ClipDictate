import Foundation

final class TranscriptCorrectionService {
    func applyCorrections(to input: String, rules: [TranscriptCorrection]) -> String {
        var output = input

        for rule in rules {
            let from = rule.from.trimmingCharacters(in: .whitespacesAndNewlines)
            let to = rule.to

            guard !from.isEmpty else { continue }

            // Escape user input so it behaves like a literal replacement target.
            let escaped = NSRegularExpression.escapedPattern(for: from)
            let pattern = rule.wholeWord ? "\\b\(escaped)\\b" : escaped
            let options: NSRegularExpression.Options = rule.matchCase ? [] : [.caseInsensitive]

            guard let regex = try? NSRegularExpression(pattern: pattern, options: options) else {
                continue
            }

            let fullRange = NSRange(output.startIndex..<output.endIndex, in: output)
            output = regex.stringByReplacingMatches(in: output, range: fullRange, withTemplate: to)
        }

        return output
    }
}

