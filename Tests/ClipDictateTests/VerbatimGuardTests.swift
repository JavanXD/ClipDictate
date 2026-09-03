import XCTest
@testable import ClipDictate

final class VerbatimGuardTests: XCTestCase {
    private let dictation = "So I was thinking, um, we should probably move the release to next Tuesday because the tests are still flaky."

    func testAllowsNormalCleanup() {
        let cleaned = "So I was thinking we should move the release to next Tuesday because the tests are still flaky."

        XCTAssertEqual(
            VerbatimGuard.evaluate(raw: dictation, candidate: cleaned, tolerance: .cleanupOnly),
            .allowed
        )
    }

    func testRejectsGeneratedEmailFromSpokenInstruction() {
        let spoken = "Write an email to Tom telling him the release moves to next Tuesday."
        let generated = """
        Subject: Release Timeline Update

        Hi Tom,

        I wanted to let you know that we have decided to move the upcoming release to next \
        Tuesday. This gives the team additional time to stabilize the remaining test failures \
        and ensures a smoother rollout for everyone involved.

        Please let me know if this timing causes any issues on your side.

        Best regards
        """

        XCTAssertEqual(
            VerbatimGuard.evaluate(raw: spoken, candidate: generated, tolerance: .cleanupOnly),
            .rejected(reason: "output_too_long")
        )
    }

    func testRejectsAnswerThatDropsTheDictation() {
        let summary = "Release moved."

        XCTAssertEqual(
            VerbatimGuard.evaluate(raw: dictation, candidate: summary, tolerance: .cleanupOnly),
            .rejected(reason: "output_too_short")
        )
    }

    func testRejectsSameLengthRewriteThatKeepsNoneOfTheWords() {
        let rewritten = "Kindly confirm whether tomorrow suits everyone; otherwise nothing further remains outstanding today."

        XCTAssertEqual(
            VerbatimGuard.evaluate(raw: dictation, candidate: rewritten, tolerance: .cleanupOnly),
            .rejected(reason: "words_not_preserved")
        )
    }

    func testRejectsEmptyOutput() {
        XCTAssertEqual(
            VerbatimGuard.evaluate(raw: dictation, candidate: "   ", tolerance: .cleanupOnly),
            .rejected(reason: "empty_output")
        )
    }

    func testOperatorTransformAllowsTranslation() {
        let german = "Also ich dachte, wir sollten das Release auf nächsten Dienstag verschieben, weil die Tests noch instabil sind."
        let english = "I was thinking we should move the release to next Tuesday because the tests are still flaky."

        XCTAssertEqual(
            VerbatimGuard.evaluate(raw: german, candidate: english, tolerance: .operatorTransform),
            .allowed
        )
    }

    func testOperatorTransformStillRejectsGeneratedContent() {
        let spoken = "Schreibe eine E-Mail an Tom wegen der Verschiebung."
        let generated = String(repeating: "This is a long generated email body. ", count: 12)

        XCTAssertEqual(
            VerbatimGuard.evaluate(raw: spoken, candidate: generated, tolerance: .operatorTransform),
            .rejected(reason: "output_too_long")
        )
    }

    func testVeryShortDictationIsNotJudged() {
        // Ratios over a few characters are noise, so short clips must not trip the guard.
        XCTAssertEqual(
            VerbatimGuard.evaluate(raw: "hello from mock", candidate: "hello from mock cleaned", tolerance: .cleanupOnly),
            .allowed
        )
    }

    func testExplanationCoversKnownReasons() {
        for reason in ["empty_output", "output_too_short", "output_too_long", "words_not_preserved"] {
            XCTAssertFalse(VerbatimGuard.explanation(for: reason).isEmpty)
        }
        XCTAssertFalse(VerbatimGuard.explanation(for: "something_new").isEmpty)
    }
}
