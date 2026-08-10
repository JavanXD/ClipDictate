import XCTest
import CoreGraphics
@testable import ClipDictate

final class HotkeyShortcutTests: XCTestCase {
    func testPresetRoundTripLabels() {
        let control = HotkeyShortcut.fromPreset(.controlSpaceHold)
        XCTAssertEqual(control.keyCode, 49)
        XCTAssertTrue(control.modifiers.contains(.maskControl))
        XCTAssertTrue(control.userLabel().contains("Control"))
        XCTAssertTrue(control.userLabel().contains("Space"))
    }

    func testSettingStringParseRoundTrip() {
        let original = HotkeyShortcut(keyCode: 49, modifiers: [.maskAlternate, .maskShift])
        let parsed = HotkeyShortcut.parse(from: original.settingString())
        XCTAssertEqual(parsed.keyCode, original.keyCode)
        XCTAssertEqual(parsed.modifiers, original.modifiers)
    }

    func testPresetStringParse() {
        let parsed = HotkeyShortcut.parse(from: HotkeyShortcut.Preset.optionSpaceHold.rawValue)
        XCTAssertEqual(parsed, HotkeyShortcut.fromPreset(.optionSpaceHold))
    }

    func testInvalidWithoutModifiers() {
        let bare = HotkeyShortcut(keyCode: 49, modifiers: [])
        XCTAssertFalse(bare.isValidForGlobalCapture)
        XCTAssertNotNil(bare.conflictWarning())
    }

    func testSpotlightConflictWarning() {
        let spotlight = HotkeyShortcut(keyCode: 49, modifiers: .maskCommand)
        XCTAssertEqual(
            spotlight.conflictWarning(),
            "Conflicts with Spotlight (Command + Space)."
        )
    }

    func testControlSpaceSoftWarning() {
        let controlSpace = HotkeyShortcut.fromPreset(.controlSpaceHold)
        XCTAssertNotNil(controlSpace.conflictWarning())
        XCTAssertTrue(controlSpace.isValidForGlobalCapture)
    }
}
