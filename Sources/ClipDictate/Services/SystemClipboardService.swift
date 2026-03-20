import Foundation
import AppKit

final class SystemClipboardService: ClipboardService {
    func copyPlainTextToSystemClipboard(_ text: String) throws {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
    }
}

