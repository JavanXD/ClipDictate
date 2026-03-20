import Foundation

protocol ClipboardService {
    func copyPlainTextToSystemClipboard(_ text: String) throws
}

