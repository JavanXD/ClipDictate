import XCTest
@testable import ClipDictate

final class TranscriptionPromptPolicyTests: XCTestCase {
    func testChatStyleTranscriptionModelsGetTheVerbatimPrompt() {
        for model in ["gpt-transcribe", "gpt-4o-transcribe", "gpt-4o-mini-transcribe", "GPT-4O-MINI-TRANSCRIBE"] {
            XCTAssertTrue(
                TranscriptionPromptPolicy.followsTextPrompts(model: model),
                "\(model) acts on prompt as an instruction"
            )
        }
    }

    func testWhisperModelsGetNoPrompt() {
        // Whisper treats `prompt` as preceding context and can echo it into the transcript.
        for model in ["whisper-1", "@cf/openai/whisper-large-v3-turbo", "faster-whisper", "distil-whisper"] {
            XCTAssertFalse(
                TranscriptionPromptPolicy.followsTextPrompts(model: model),
                "\(model) must not receive a prompt"
            )
        }
    }

    func testUnknownSelfHostedModelsGetNoPrompt() {
        XCTAssertFalse(TranscriptionPromptPolicy.followsTextPrompts(model: "local-model"))
        XCTAssertFalse(TranscriptionPromptPolicy.followsTextPrompts(model: "nemo-parakeet"))
    }

    func testPromptIsSentInBothInstructionModes() {
        // Trigger-phrase mode needs verbatim text too, otherwise the model executes the
        // instruction before the app can route it.
        var settings = AppSettings.default
        settings.transcriptionModel = "gpt-4o-mini-transcribe"

        settings.spokenInstructionMode = .verbatim
        XCTAssertNotNil(TranscriptionPromptPolicy.prompt(for: settings))

        settings.spokenInstructionMode = .triggerPhrase
        XCTAssertNotNil(TranscriptionPromptPolicy.prompt(for: settings))
    }

    func testPromptTellsTheModelNotToActOnSpeech() {
        let prompt = TranscriptionPromptPolicy.verbatimPrompt

        XCTAssertTrue(prompt.contains("verbatim"))
        XCTAssertTrue(prompt.contains("Never carry them out"))
    }

    func testWhisperSettingsProduceNoPrompt() {
        var settings = AppSettings.default
        settings.transcriptionModel = "whisper-1"

        XCTAssertNil(TranscriptionPromptPolicy.prompt(for: settings))
    }
}
