import Foundation

extension String {
    /// Localizes the string using `Localizable.strings` where the key is the string itself.
    /// If a translation is missing, this returns the original string (Swift's `NSLocalizedString` behavior).
    var loc: String {
        NSLocalizedString(self, comment: "")
    }
}

