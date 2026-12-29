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

    /// Relative file name under `PendingAudioStore` while transcription has not succeeded yet.
    var pendingAudioFileName: String?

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
        errorMessage: String?,
        pendingAudioFileName: String? = nil
    ) {
        self.audioDuration = audioDuration
        self.sourceLanguage = sourceLanguage
        self.status = status
        self.modelUsed = modelUsed
        self.rawTranscript = rawTranscript
        self.cleanedTranscript = cleanedTranscript
        self.errorMessage = errorMessage
        self.pendingAudioFileName = pendingAudioFileName
    }

    /// True when this failed job still has audio that can be re-uploaded.
    var canRetryTranscription: Bool {
        status == .error
            && pendingAudioFileName != nil
            && (rawTranscript?.trimmingCharacters(in: .whitespacesAndNewlines) ?? "").isEmpty
    }

    var hasDistinctRawTranscript: Bool {
        let raw = rawTranscript?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let cleaned = cleanedTranscript?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return !raw.isEmpty && !cleaned.isEmpty && raw != cleaned
    }

    var first80Chars: String {
        let text = cleanedTranscript ?? rawTranscript ?? ""
        if text.count <= 80 { return text }
        return String(text.prefix(80)) + "…"
    }
}

