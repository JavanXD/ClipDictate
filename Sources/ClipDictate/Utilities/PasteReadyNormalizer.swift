import Foundation

/// Light clipboard polish: trim, collapse whitespace, and normalize spacing around punctuation.
enum PasteReadyNormalizer {
    static func normalize(_ text: String) -> String {
        var result = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !result.isEmpty else { return result }

        // Collapse runs of spaces/tabs per line; preserve intentional newlines.
        let lines = result.components(separatedBy: .newlines).map { line in
            line
                .split(whereSeparator: { $0 == " " || $0 == "\t" })
                .joined(separator: " ")
                .trimmingCharacters(in: .whitespaces)
        }
        result = lines.joined(separator: "\n")

        // Ensure a single space after common sentence punctuation when followed by a letter.
        let pattern = #"([.!?,:;])([A-Za-zÀ-öø-ÿ])"#
        if let regex = try? NSRegularExpression(pattern: pattern) {
            let range = NSRange(result.startIndex..., in: result)
            result = regex.stringByReplacingMatches(
                in: result,
                options: [],
                range: range,
                withTemplate: "$1 $2"
            )
        }

        return result.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
