import Foundation

/// Transcription backend used by the workflow (real OpenAI client or test doubles).
protocol TranscriptionClient {
    func transcribe(
        audioURL: URL,
        job: TranscriptJob,
        settings: AppSettings
    ) async throws -> OpenAITranscriptionClient.TranscriptionOutcome
}

extension OpenAITranscriptionClient: TranscriptionClient {}
