import Foundation

enum TranscriptJobStatus: String, Codable, Equatable {
    case idle
    case transcribing
    case postProcessing
    case copied
    case error
}

struct TranscriptJob: Codable, Equatable, Identifiable {
    var id: UUID = UUID()
    var createdAt: Date = Date()

    var audioDuration: TimeInterval?

    /// "auto" or fixed language code like "en" / "de".
    var sourceLanguage: String?

    var rawTranscript: String?
    var cleanedTranscript: String?

    var status: TranscriptJobStatus = .idle
    var errorMessage: String?

    var modelUsed: String?

    /// Instruction the user spoke after the trigger phrase (`.triggerPhrase` mode only).
    var spokenInstruction: String?
    /// Dictated content with the trigger phrase and instruction removed.
    var instructionContent: String?
    /// Reason the verbatim guard discarded model output and the raw transcript was copied.
    var verbatimGuardRejection: String?

    init(
        audioDuration: TimeInterval?,
        sourceLanguage: String?,
        status: TranscriptJobStatus,
        modelUsed: String?,
        rawTranscript: String?,
        cleanedTranscript: String?,
        errorMessage: String?
    ) {
        self.audioDuration = audioDuration
        self.sourceLanguage = sourceLanguage
        self.status = status
        self.modelUsed = modelUsed
        self.rawTranscript = rawTranscript
        self.cleanedTranscript = cleanedTranscript
        self.errorMessage = errorMessage
    }

    var first80Chars: String {
        let text = cleanedTranscript ?? rawTranscript ?? ""
        if text.count <= 80 { return text }
        return String(text.prefix(80)) + "…"
    }
}

