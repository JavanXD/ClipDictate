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

    func testCanonicalSecretsPathUnderProjectsDotSecrets() {
        let url = LocalDevAPIKeySource.canonicalSecretsFileURL
        XCTAssertTrue(url.path.hasSuffix("/Projects/.secrets/clipdictate-openai.txt"))
    }

    func testCandidateURLsListCanonicalBeforeRepoRelative() {
        let urls = LocalDevAPIKeySource.candidateFileURLs
        let canonical = LocalDevAPIKeySource.canonicalSecretsFileURL.standardizedFileURL.path
        guard let canonicalIndex = urls.firstIndex(where: { $0.standardizedFileURL.path == canonical }) else {
            return XCTFail("canonical secrets path missing from candidates")
        }
        let repoSuffix = LocalDevAPIKeySource.repoRelativeSecretPath
        if let repoIndex = urls.firstIndex(where: { $0.path.hasSuffix(repoSuffix) }) {
            XCTAssertLessThan(canonicalIndex, repoIndex)
        }
    }
}
