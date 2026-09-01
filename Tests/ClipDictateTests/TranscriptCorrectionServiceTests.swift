import XCTest
@testable import ClipDictate

final class TranscriptCorrectionServiceTests: XCTestCase {
    private let service = TranscriptCorrectionService()

    func testReplacesLiteralSubstringCaseInsensitiveByDefault() {
        let rules = [
            TranscriptCorrection(from: "clipdictate", to: "ClipDictate", wholeWord: false, matchCase: false)
        ]
        let result = service.applyCorrections(to: "I use Clipdictate daily", rules: rules)
        XCTAssertEqual(result, "I use ClipDictate daily")
    }

    func testWholeWordDoesNotReplacePartialMatches() {
        let rules = [
            TranscriptCorrection(from: "cat", to: "dog", wholeWord: true, matchCase: false)
        ]
        XCTAssertEqual(service.applyCorrections(to: "catalog cat", rules: rules), "catalog dog")
    }

    func testMatchCaseRespectsCasing() {
        let rules = [
            TranscriptCorrection(from: "API", to: "Application Programming Interface", wholeWord: true, matchCase: true)
        ]
        XCTAssertEqual(
            service.applyCorrections(to: "api and API", rules: rules),
            "api and Application Programming Interface"
        )
    }

    func testSkipsEmptyFromRulesAndAppliesInOrder() {
        let rules = [
            TranscriptCorrection(from: "  ", to: "x", wholeWord: false, matchCase: false),
            TranscriptCorrection(from: "foo", to: "bar", wholeWord: false, matchCase: false),
            TranscriptCorrection(from: "bar", to: "baz", wholeWord: false, matchCase: false)
        ]
        XCTAssertEqual(service.applyCorrections(to: "foo", rules: rules), "baz")
    }

    func testEscapesRegexMetacharactersInFrom() {
        let rules = [
            TranscriptCorrection(from: "a+b", to: "sum", wholeWord: false, matchCase: false)
        ]
        XCTAssertEqual(service.applyCorrections(to: "use a+b here", rules: rules), "use sum here")
    }
}
