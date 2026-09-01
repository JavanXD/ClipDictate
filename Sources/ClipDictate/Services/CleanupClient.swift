import Foundation

/// Optional post-transcription cleanup backend (OpenAI-compatible chat adapter or test doubles).
protocol CleanupClient {
    func cleanup(
        job: TranscriptJob,
        settings: AppSettings
    ) async throws -> TranscriptCleanupService.CleanupOutcome
}

extension TranscriptCleanupService: CleanupClient {}
