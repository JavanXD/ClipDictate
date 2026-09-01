import Foundation

/// Menu-bar popover size and on-screen placement (status item is often flush right).
enum MenuBarPopoverLayout {
    static let width: CGFloat = 440
    static let screenMargin: CGFloat = 10

    /// Expand the status-item positioning rect so a popover of `popoverWidth`
    /// centered on that rect stays inside `visible`.
    static func positioningRect(
        buttonBounds: CGRect,
        buttonInScreen: CGRect,
        visible: CGRect,
        popoverWidth: CGFloat = width,
        margin: CGFloat = screenMargin
    ) -> CGRect {
        var rect = buttonBounds
        let usableMinX = visible.minX + margin
        let usableMaxX = visible.maxX - margin
        let half = popoverWidth / 2

        let overflowRight = (buttonInScreen.midX + half) - usableMaxX
        if overflowRight > 0 {
            // Keep the button’s right edge; move the rect’s center left by `overflowRight`.
            rect.origin.x -= overflowRight * 2
            rect.size.width += overflowRight * 2
        }

        let overflowLeft = usableMinX - (buttonInScreen.midX - half)
        if overflowLeft > 0 {
            rect.size.width += overflowLeft * 2
        }

        return rect
    }

    static func clampFrame(
        _ frame: CGRect,
        to visible: CGRect,
        margin: CGFloat = screenMargin
    ) -> CGRect {
        let bounds = visible.insetBy(dx: margin, dy: margin)
        var frame = frame

        if frame.width > bounds.width {
            frame.size.width = bounds.width
            frame.origin.x = bounds.minX
        } else {
            if frame.maxX > bounds.maxX {
                frame.origin.x = bounds.maxX - frame.width
            }
            if frame.minX < bounds.minX {
                frame.origin.x = bounds.minX
            }
        }

        if frame.height > bounds.height {
            frame.size.height = bounds.height
            frame.origin.y = bounds.minY
        } else {
            if frame.maxY > bounds.maxY {
                frame.origin.y = bounds.maxY - frame.height
            }
            if frame.minY < bounds.minY {
                frame.origin.y = bounds.minY
            }
        }

        return frame
    }
}
