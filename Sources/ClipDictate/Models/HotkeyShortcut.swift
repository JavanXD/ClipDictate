import Foundation
import CoreGraphics

/// Minimal model for a global press-and-hold shortcut.
/// Stored in settings as a string; mapped here to keyboard keycode + modifier mask.
struct HotkeyShortcut: Equatable {
    enum Preset: String, Codable, CaseIterable {
        case controlSpaceHold = "control+space (hold)"
        case optionSpaceHold = "option+space (hold)"
        case globeFnHold = "globe+fn (hold)"
    }

    /// `kVK_Function` — Globe / Fn on modern Mac keyboards.
    static let functionKeyCode: CGKeyCode = 63

    let keyCode: CGKeyCode
    let modifiers: CGEventFlags

    static let holdSuffix = "(hold)"

    var isFunctionKey: Bool { keyCode == Self.functionKeyCode }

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
        case .globeFnHold:
            // Globe/Fn is a modifier-only key; no Control/Option/Command/Shift required.
            return .init(keyCode: Self.functionKeyCode, modifiers: [])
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
        if isFunctionKey {
            return "Globe / Fn \(Self.holdSuffix)"
        }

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

    /// Shortcut without the “(hold)” suffix — for keycaps and short HUD/Settings labels.
    func compactUserLabel() -> String {
        let label = userLabel()
        let suffix = " \(Self.holdSuffix)"
        if label.hasSuffix(suffix) {
            return String(label.dropLast(suffix.count))
        }
        return label
    }

    /// Whether this shortcut is missing modifiers (likely to conflict with typing).
    /// Globe/Fn is valid alone because it is not a typing key.
    var isValidForGlobalCapture: Bool {
        if keyCode == 53 { return false } // Escape alone is reserved for cancel
        if isFunctionKey { return true }
        return !modifiers.isEmpty
    }

    /// Warning if the shortcut overlaps common macOS / launcher shortcuts.
    func conflictWarning() -> String? {
        guard isValidForGlobalCapture else {
            return "Add at least one modifier (Control, Option, Command, or Shift)."
        }

        if isFunctionKey {
            return "macOS may also use Globe / Fn for Input Source, Emoji, or Dictation. In System Settings → Keyboard, set “Press Globe key to” to Do Nothing. Also disable the system Dictation shortcut if it steals the key."
        }

        let space: CGKeyCode = 49
        let tab: CGKeyCode = 48

        if keyCode == space, modifiers == .maskCommand {
            return "Conflicts with Spotlight (Command + Space)."
        }
        if keyCode == tab, modifiers == .maskCommand {
            return "Conflicts with the app switcher (Command + Tab)."
        }
        if keyCode == space, modifiers == .maskControl {
            return "May conflict with Input Source switching (Control + Space) on some Macs."
        }
        if keyCode == space, modifiers == [.maskControl, .maskShift] {
            return "May conflict with Input Source switching (Control + Shift + Space)."
        }
        if keyCode == space, modifiers == .maskAlternate {
            return "May conflict with third-party launchers that use Option + Space."
        }
        if modifiers.contains(.maskCommand), modifiers.contains(.maskAlternate), keyCode == space {
            return "May conflict with system or accessibility shortcuts using Command + Option + Space."
        }
        return nil
    }
}

