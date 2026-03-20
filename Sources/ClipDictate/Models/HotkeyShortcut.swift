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

    static let holdSuffix = "(hold)"

    /// Encodes shortcut to a setting string so we can restore it later.
    /// Format: `kc:<keyCode>;m:<modMask> (hold)`
    func settingString() -> String {
        "kc:\(keyCode);m:\(modifiers.rawValue) \(Self.holdSuffix)"
    }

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
        let normalized = string.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if normalized.hasPrefix("kc:"),
           let semi = normalized.split(separator: ";").first,
           let mPart = normalized.split(separator: ";").dropFirst().first {
            // Very small parser: kc:<n>;m:<mask> ...
            let kcStr = semi.replacingOccurrences(of: "kc:", with: "")
            let modsStr = mPart.replacingOccurrences(of: "m:", with: "").replacingOccurrences(of: " (hold)", with: "")
            if let kc = Int(kcStr), let modsRaw = UInt64(modsStr) {
                return .init(keyCode: CGKeyCode(kc), modifiers: CGEventFlags(rawValue: modsRaw))
            }
        }

        // Backwards-compat for preset strings.
        let preset = Preset(rawValue: string) ?? .controlSpaceHold
        return fromPreset(preset)
    }

    /// Best-effort user-friendly label.
    func userLabel() -> String {
        let modsText: String = {
            var parts: [String] = []
            if modifiers.contains(.maskControl) { parts.append("Control") }
            if modifiers.contains(.maskAlternate) { parts.append("Option") }
            if modifiers.contains(.maskCommand) { parts.append("Command") }
            if modifiers.contains(.maskShift) { parts.append("Shift") }
            return parts.joined(separator: " + ")
        }()

        let keyText: String = switch keyCode {
        case 49: "Space"
        case 36: "Return"
        case 53: "Escape"
        default: "Key \(keyCode)"
        }

        let prefix = modsText.isEmpty ? "" : (modsText + " + ")
        return prefix + "\(keyText) \(Self.holdSuffix)"
    }
}

