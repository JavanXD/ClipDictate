import Foundation
import AppKit

enum ClipboardWriteError: Error {
    case writeFailed
}

final class SystemClipboardService: ClipboardService {
    func copyPlainTextToSystemClipboard(_ text: String) throws {
        let pasteboard = NSPasteboard.general

        pasteboard.clearContents()
        if pasteboard.writeObjects([text as NSString]) {
            return
        }

        // Fallback if the multi-item write path fails (ownership races, etc.).
        pasteboard.clearContents()
        guard pasteboard.setString(text, forType: .string) else {
            throw ClipboardWriteError.writeFailed
        }
    }
}
