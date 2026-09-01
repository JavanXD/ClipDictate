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

    func testFnGlobeValidWithoutModifiers() {
        let fn = HotkeyShortcut(keyCode: HotkeyShortcut.functionKeyCode, modifiers: [])
        XCTAssertEqual(fn.keyCode, 63)
        XCTAssertTrue(fn.isValidForGlobalCapture)
        XCTAssertTrue(fn.isFunctionKey)
        let label = fn.userLabel()
        XCTAssertTrue(label.contains("Fn") || label.contains("Globe"), "label was \(label)")
        XCTAssertNotNil(fn.conflictWarning())
        XCTAssertTrue(fn.conflictWarning()?.contains("Do Nothing") == true)
    }

    func testFnGlobeSettingStringRoundTrip() {
        let original = HotkeyShortcut(keyCode: 63, modifiers: [])
        let parsed = HotkeyShortcut.parse(from: original.settingString())
        XCTAssertEqual(parsed.keyCode, original.keyCode)
        XCTAssertEqual(parsed.modifiers, original.modifiers)
        XCTAssertTrue(parsed.isValidForGlobalCapture)
    }

    func testFnGlobePreset() {
        let fromPreset = HotkeyShortcut.fromPreset(.globeFnHold)
        XCTAssertEqual(fromPreset.keyCode, 63)
        XCTAssertTrue(fromPreset.modifiers.isEmpty)
        XCTAssertEqual(
            HotkeyShortcut.parse(from: HotkeyShortcut.Preset.globeFnHold.rawValue),
            fromPreset
        )
        XCTAssertTrue(fromPreset.userLabel().contains("Globe") || fromPreset.userLabel().contains("Fn"))
        XCTAssertEqual(fromPreset.compactUserLabel(), "Globe / Fn")
        XCTAssertTrue(fromPreset.userLabel().contains(HotkeyShortcut.holdSuffix))
    }

    func testSpaceWithoutModifiersStillInvalid() {
        let space = HotkeyShortcut(keyCode: 49, modifiers: [])
        XCTAssertFalse(space.isValidForGlobalCapture)
    }

    func testFunctionKeyHoldDoesNotRefireWhileHeld() {
        XCTAssertEqual(
            PressHoldGlobalHotkeyService.functionKeyHoldTransition(currentlyHeld: false, secondaryFnDown: true),
            .press
        )
        XCTAssertEqual(
            PressHoldGlobalHotkeyService.functionKeyHoldTransition(currentlyHeld: true, secondaryFnDown: true),
            .ignore
        )
        XCTAssertEqual(
            PressHoldGlobalHotkeyService.functionKeyHoldTransition(currentlyHeld: true, secondaryFnDown: false),
            .release
        )
        XCTAssertEqual(
            PressHoldGlobalHotkeyService.functionKeyHoldTransition(currentlyHeld: false, secondaryFnDown: false),
            .ignore
        )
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
