import XCTest
@testable import ClipDictate

final class LocalDevAPIKeySourceTests: XCTestCase {
    func testExtractsSkProjectKeyFromNoisyFile() {
        let text = """
        # personal note
        openai key = sk-proj-ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789_extra
        trailing junk
        """
        let key = LocalDevAPIKeySource.extractKey(from: text)
        XCTAssertEqual(key, "sk-proj-ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789_extra")
    }

    func testExtractReturnsNilWhenMissing() {
        XCTAssertNil(LocalDevAPIKeySource.extractKey(from: "no secret here"))
        XCTAssertNil(LocalDevAPIKeySource.extractKey(from: "   "))
    }
}
