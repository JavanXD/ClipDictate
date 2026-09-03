import AppKit
import XCTest
@testable import ClipDictate

/// A misspelled SF Symbol renders as nothing — SwiftUI does not warn, and the card just loses
/// its icon (`mic.badge.waveform` instead of `waveform.badge.mic` shipped that way). This
/// scans the view sources so new icons are covered without maintaining a list here.
///
/// Only proves the names resolve on the machine running the tests; it does not check the
/// macOS 14 availability floor.
final class SystemSymbolNameTests: XCTestCase {
    func testEverySystemImageNameInSourcesResolves() throws {
        let sourceFiles = try appSourceFiles()
        XCTAssertFalse(sourceFiles.isEmpty, "no app sources found next to \(#filePath)")

        var checked = 0
        for file in sourceFiles {
            let source = try String(contentsOf: file, encoding: .utf8)
            for name in Self.symbolNames(in: source) {
                checked += 1
                XCTAssertNotNil(
                    NSImage(systemSymbolName: name, accessibilityDescription: nil),
                    "\(file.lastPathComponent): \"\(name)\" is not an SF Symbol"
                )
            }
        }

        XCTAssertGreaterThan(checked, 10, "symbol scanner matched suspiciously few names")
    }

    /// Matches `systemImage:`, `systemName:`, and `systemSymbolName:` string literals.
    private static func symbolNames(in source: String) -> Set<String> {
        let pattern = #"system(?:Image|Name|SymbolName):\s*"([^"]+)""#
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return [] }

        let range = NSRange(source.startIndex..<source.endIndex, in: source)
        var names: Set<String> = []
        regex.enumerateMatches(in: source, range: range) { match, _, _ in
            guard let match,
                  let captured = Range(match.range(at: 1), in: source)
            else { return }
            names.insert(String(source[captured]))
        }
        return names
    }

    private func appSourceFiles() throws -> [URL] {
        // …/Tests/ClipDictateTests/ThisFile.swift → …/Sources/ClipDictate
        let sources = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent("Sources/ClipDictate", isDirectory: true)

        guard let walker = FileManager.default.enumerator(at: sources, includingPropertiesForKeys: nil) else {
            return []
        }
        return walker.compactMap { $0 as? URL }.filter { $0.pathExtension == "swift" }
    }
}
