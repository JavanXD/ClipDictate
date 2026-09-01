import Foundation

/// Compact HUD copy for a successful clipboard write. Never log the snippet.
enum HUDCopiedSnippet {
    static let maxCharacters = 40
    static let statusTitle = "Copied to clipboard"
    static let pasteHint = "Paste with ⌘V"

    static func snippet(from text: String) -> String {
        let collapsed = text
            .split(whereSeparator: { $0.isWhitespace || $0.isNewline })
            .joined(separator: " ")
        guard !collapsed.isEmpty else { return "" }
        if collapsed.count <= maxCharacters { return collapsed }
        let end = collapsed.index(collapsed.startIndex, offsetBy: maxCharacters)
        return String(collapsed[..<end]).trimmingCharacters(in: .whitespacesAndNewlines) + "…"
    }

    /// Typographic quotes mark the snippet as the clipboard contents, not status copy.
    static func quotedSnippet(from text: String) -> String {
        let snippet = snippet(from: text)
        guard !snippet.isEmpty else { return "" }
        return "“\(snippet)”"
    }
}

enum HUDRecordingElapsed {
    static func label(seconds: TimeInterval) -> String {
        let total = max(0, Int(seconds))
        return String(format: "%d:%02d", total / 60, total % 60)
    }
}
