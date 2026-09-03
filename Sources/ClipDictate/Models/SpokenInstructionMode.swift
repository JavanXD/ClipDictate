import Foundation

/// How ClipDictate treats commands that show up in dictated speech.
///
/// Anything coming out of the microphone is untrusted input. Instruction-following
/// transcription models (`gpt-4o-transcribe` and friends) and cleanup models will happily
/// act on "write an email to Tom about the delay" instead of transcribing those words, so
/// the clipboard ends up holding a generated email rather than the dictation.
enum SpokenInstructionMode: String, Codable, CaseIterable, Equatable {
    /// Default. Everything spoken is content; commands stay text and are never executed.
    case verbatim
    /// Opt-in. Speech after the trigger phrase runs as an instruction; the rest stays content.
    case triggerPhrase
}

extension SpokenInstructionMode {
    var displayName: String {
        switch self {
        case .verbatim:
            return "Transcribe only (recommended)"
        case .triggerPhrase:
            return "Run instructions after a trigger phrase"
        }
    }

    /// True when a post-processing pass is allowed to act on what was said.
    var allowsSpokenInstructions: Bool {
        self == .triggerPhrase
    }
}
