import Foundation
import CoreGraphics

/// Minimal model for a global press-and-hold shortcut.
/// Stored in settings as a string; mapped here to keyboard keycode + modifier mask.
struct HotkeyShortcut: Equatable {
    enum Preset: String, Codable, CaseIterable {
        case controlSpaceHold = "control+space (hold)"
        case optionSpaceHold = "option+space (hold)"
    }

    let keyCode: CGKeyCode
    let modifiers: CGEventFlags

    static func fromPreset(_ preset: Preset) -> HotkeyShortcut {
        // Space key has keyCode 49 on macOS.
        let space: CGKeyCode = 49
        switch preset {
        case .controlSpaceHold:
            return .init(keyCode: space, modifiers: .maskControl)
        case .optionSpaceHold:
            return .init(keyCode: space, modifiers: .maskAlternate)
        }
    }

    static func parse(from string: String) -> HotkeyShortcut {
        let preset = Preset(rawValue: string) ?? .controlSpaceHold
        return fromPreset(preset)
    }
}

