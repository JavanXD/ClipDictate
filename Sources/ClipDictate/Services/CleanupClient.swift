import Foundation

/// Optional post-transcription cleanup backend (real OpenAI client or test doubles).
protocol CleanupClient {
    func cleanup(
        job: TranscriptJob,
        settings: AppSettings
    ) async throws -> TranscriptCleanupService.CleanupOutcome
}

extension TranscriptCleanupService: CleanupClient {}
