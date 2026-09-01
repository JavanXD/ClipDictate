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

    func testMaintainerSecretsPathUnderProjectsDotSecrets() {
        let url = LocalDevAPIKeySource.maintainerSecretsFileURL
        XCTAssertTrue(url.path.hasSuffix("/Projects/.secrets/clipdictate-openai.txt"))
    }

    func testCandidateURLsListRepoRelativeBeforeMaintainerSecrets() {
        let urls = LocalDevAPIKeySource.candidateFileURLs
        let maintainer = LocalDevAPIKeySource.maintainerSecretsFileURL.standardizedFileURL.path
        guard let maintainerIndex = urls.firstIndex(where: { $0.standardizedFileURL.path == maintainer }) else {
            return XCTFail("maintainer secrets path missing from candidates")
        }
        let repoSuffix = LocalDevAPIKeySource.repoRelativeSecretPath
        if let repoIndex = urls.firstIndex(where: { $0.path.hasSuffix(repoSuffix) }) {
            XCTAssertLessThan(repoIndex, maintainerIndex)
        }
    }
}
