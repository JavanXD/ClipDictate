import XCTest
@testable import ClipDictate

final class MenuBarPopoverLayoutTests: XCTestCase {
    func testPositioningRectUnchangedWhenThereIsRoom() {
        let button = CGRect(x: 0, y: 0, width: 88, height: 22)
        let buttonInScreen = CGRect(x: 700, y: 900, width: 88, height: 22)
        let visible = CGRect(x: 0, y: 0, width: 1470, height: 916)
        let rect = MenuBarPopoverLayout.positioningRect(
            buttonBounds: button,
            buttonInScreen: buttonInScreen,
            visible: visible
        )
        XCTAssertEqual(rect, button)
    }

    func testPositioningRectShiftsLeftWhenFlushWithRightEdge() {
        let button = CGRect(x: 0, y: 0, width: 88, height: 22)
        let buttonInScreen = CGRect(x: 1380, y: 900, width: 88, height: 22)
        let visible = CGRect(x: 0, y: 0, width: 1470, height: 916)
        let rect = MenuBarPopoverLayout.positioningRect(
            buttonBounds: button,
            buttonInScreen: buttonInScreen,
            visible: visible,
            popoverWidth: 440,
            margin: 10
        )
        let overflow = (buttonInScreen.midX + 220) - (visible.maxX - 10)
        XCTAssertGreaterThan(overflow, 0)
        XCTAssertEqual(rect.midX, button.midX - overflow, accuracy: 0.01)
        XCTAssertEqual(rect.maxX, button.maxX, accuracy: 0.01)
    }

    func testClampMovesOffscreenPopoverOntoVisibleFrame() {
        let visible = CGRect(x: 0, y: 0, width: 1470, height: 916)
        let frame = CGRect(x: 1200, y: 500, width: 440, height: 280)
        let clamped = MenuBarPopoverLayout.clampFrame(frame, to: visible, margin: 10)
        XCTAssertLessThanOrEqual(clamped.maxX, visible.maxX - 10)
        XCTAssertGreaterThanOrEqual(clamped.minX, visible.minX + 10)
        XCTAssertEqual(clamped.width, 440)
    }

    func testClampLeavesOnscreenFrameInPlace() {
        let visible = CGRect(x: 0, y: 0, width: 1470, height: 916)
        let frame = CGRect(x: 200, y: 200, width: 440, height: 280)
        let clamped = MenuBarPopoverLayout.clampFrame(frame, to: visible, margin: 10)
        XCTAssertEqual(clamped, frame)
    }
}
