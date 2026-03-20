import Foundation

struct TranscriptCorrection: Codable, Equatable, Identifiable {
    var id: UUID = UUID()
    var from: String
    var to: String

    /// If true, only whole-word matches are replaced.
    var wholeWord: Bool

    /// If false, matching is case-insensitive.
    var matchCase: Bool

    init(
        id: UUID = UUID(),
        from: String,
        to: String,
        wholeWord: Bool = true,
        matchCase: Bool = false
    ) {
        self.id = id
        self.from = from
        self.to = to
        self.wholeWord = wholeWord
        self.matchCase = matchCase
    }
}

