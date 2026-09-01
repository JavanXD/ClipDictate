import XCTest
@testable import ClipDictate

final class HUDCopiedSnippetTests: XCTestCase {
    func testEmptySnippetIsBlank() {
        XCTAssertEqual(HUDCopiedSnippet.snippet(from: ""), "")
        XCTAssertEqual(HUDCopiedSnippet.snippet(from: "   \n"), "")
        XCTAssertEqual(HUDCopiedSnippet.quotedSnippet(from: ""), "")
    }

    func testQuotedSnippetMarksClipboardText() {
        XCTAssertEqual(HUDCopiedSnippet.quotedSnippet(from: "Hello there"), "“Hello there”")
    }

    func testCollapsesNewlinesAndExtraSpaces() {
        XCTAssertEqual(
            HUDCopiedSnippet.snippet(from: "  Hello\nthere   world  "),
            "Hello there world"
        )
    }

    func testTruncatesLongTextWithEllipsis() {
        let long = String(repeating: "a", count: HUDCopiedSnippet.maxCharacters + 10)
        let snippet = HUDCopiedSnippet.snippet(from: long)
        XCTAssertEqual(snippet.count, HUDCopiedSnippet.maxCharacters + 1) // + ellipsis
        XCTAssertTrue(snippet.hasSuffix("…"))
        XCTAssertEqual(snippet, String(repeating: "a", count: HUDCopiedSnippet.maxCharacters) + "…")
    }

    func testExactLimitHasNoEllipsis() {
        let exact = String(repeating: "b", count: HUDCopiedSnippet.maxCharacters)
        XCTAssertEqual(HUDCopiedSnippet.snippet(from: exact), exact)
    }

    func testStatusCopyIsNotTheSnippet() {
        XCTAssertEqual(HUDCopiedSnippet.statusTitle, "Copied to clipboard")
        XCTAssertEqual(HUDCopiedSnippet.pasteHint, "Paste with ⌘V")
        XCTAssertFalse(HUDCopiedSnippet.statusTitle.contains("“"))
    }
}

final class HUDRecordingElapsedTests: XCTestCase {
    func testFormatsMinutesAndSeconds() {
        XCTAssertEqual(HUDRecordingElapsed.label(seconds: 0), "0:00")
        XCTAssertEqual(HUDRecordingElapsed.label(seconds: 8.9), "0:08")
        XCTAssertEqual(HUDRecordingElapsed.label(seconds: 65), "1:05")
        XCTAssertEqual(HUDRecordingElapsed.label(seconds: 120), "2:00")
    }
}
