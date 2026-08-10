import XCTest
@testable import ClipDictate

final class PasteReadyNormalizerTests: XCTestCase {
    func testTrimsAndCollapsesSpaces() {
        XCTAssertEqual(
            PasteReadyNormalizer.normalize("  hello   world  "),
            "hello world"
        )
    }

    func testPreservesNewlinesWhileCollapsingPerLine() {
        XCTAssertEqual(
            PasteReadyNormalizer.normalize("one   two\n\nthree\tfour"),
            "one two\n\nthree four"
        )
    }

    func testInsertsSpaceAfterPunctuation() {
        XCTAssertEqual(
            PasteReadyNormalizer.normalize("Hello.World"),
            "Hello. World"
        )
        XCTAssertEqual(
            PasteReadyNormalizer.normalize("Wait,what?Now"),
            "Wait, what? Now"
        )
    }

    func testEmptyInput() {
        XCTAssertEqual(PasteReadyNormalizer.normalize("   \n\t  "), "")
    }
}
