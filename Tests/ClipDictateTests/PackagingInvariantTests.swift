import XCTest
@testable import ClipDictate

final class PackagingInvariantTests: XCTestCase {
    /// Ensures the tracked packaging plist keeps menu-bar + icon invariants that
    /// previously regressed (blank Finder icon / missing agent mode).
    func testPackagingInfoPlistInvariants() throws {
        let root = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent() // Tests/ClipDictateTests
            .deletingLastPathComponent() // Tests
            .deletingLastPathComponent() // repo root
        let plistURL = root.appendingPathComponent("Packaging/Info.plist")
        let data = try Data(contentsOf: plistURL)
        let plist = try XCTUnwrap(
            PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any]
        )

        XCTAssertEqual(plist["CFBundleIdentifier"] as? String, "de.javan.ClipDictate")
        XCTAssertEqual(plist["CFBundleExecutable"] as? String, "ClipDictate")
        XCTAssertEqual(plist["CFBundleIconFile"] as? String, "AppIcon")
        XCTAssertEqual(plist["LSUIElement"] as? Bool, true)
        XCTAssertNotNil(plist["NSMicrophoneUsageDescription"] as? String)

        let icns = root.appendingPathComponent("Packaging/AppIcon.icns")
        XCTAssertTrue(FileManager.default.fileExists(atPath: icns.path), "AppIcon.icns missing")
    }
}
