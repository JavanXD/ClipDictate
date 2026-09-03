import XCTest
@testable import ClipDictate

final class SpokenInstructionParserTests: XCTestCase {
    private func parse(_ transcript: String, trigger: String = "instruction") -> SpokenInstructionParser.Parsed {
        SpokenInstructionParser.parse(transcript: transcript, triggerPhrase: trigger)
    }

    func testNoTriggerKeepsWholeTranscriptAsContent() {
        let parsed = parse("Please write an email to Tom about the delay.")

        XCTAssertNil(parsed.instruction)
        XCTAssertEqual(parsed.content, "Please write an email to Tom about the delay.")
    }

    func testSplitsContentFromInstruction() {
        let parsed = parse("Tom is late again. Instruction: turn this into a polite email.")

        XCTAssertEqual(parsed.content, "Tom is late again.")
        XCTAssertEqual(parsed.instruction, "turn this into a polite email.")
    }

    func testTriggerAtStartYieldsEmptyContent() {
        let parsed = parse("Instruction: draft a status update for the team.")

        XCTAssertEqual(parsed.content, "")
        XCTAssertEqual(parsed.instruction, "draft a status update for the team.")
    }

    func testMatchingIgnoresCasePunctuationAndDiacritics() {
        let parsed = parse("Some notes. INSTRUCTION, translate to English.")

        XCTAssertEqual(parsed.content, "Some notes.")
        XCTAssertEqual(parsed.instruction, "translate to English.")

        let accented = parse("Notizen. Anweisung: übersetze das.", trigger: "änweisung")
        XCTAssertEqual(accented.instruction, "übersetze das.")
    }

    func testMultiWordTriggerPhrase() {
        let parsed = parse(
            "Draft text here. Hey ClipDictate, make it shorter.",
            trigger: "hey clipdictate"
        )

        XCTAssertEqual(parsed.content, "Draft text here.")
        XCTAssertEqual(parsed.instruction, "make it shorter.")
    }

    func testFirstTriggerWins() {
        let parsed = parse("Instruction: summarize. Instruction: and translate.")

        XCTAssertEqual(parsed.content, "")
        XCTAssertEqual(parsed.instruction, "summarize. Instruction: and translate.")
    }

    func testEmptyInstructionDoesNotDropSpokenWords() {
        let parsed = parse("Here is the plan for the instruction")

        XCTAssertNil(parsed.instruction)
        XCTAssertEqual(parsed.content, "Here is the plan for the instruction")
    }

    func testBlankTriggerPhraseNeverMatches() {
        let parsed = parse("Instruction: do something", trigger: "   ")

        XCTAssertNil(parsed.instruction)
        XCTAssertEqual(parsed.content, "Instruction: do something")
    }

    func testPartialWordDoesNotTrigger() {
        let parsed = parse("The instructions were unclear, so I improvised.")

        XCTAssertNil(parsed.instruction)
    }
}
