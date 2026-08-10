import Foundation
import CryptoKit
import IOKit

/// Prompt-free secret storage for personal local builds.
///
/// macOS Keychain repeatedly asks for access when the app is ad-hoc signed / reinstalled.
/// Secrets are AES-GCM encrypted under a key derived from this Mac’s platform UUID + an app salt,
/// and stored only under Application Support (mode 0600).
enum SecureSecretStore {
    private static let appSalt = "de.javan.ClipDictate.secret.v1"

    static func containsSecret(account: String) -> Bool {
        guard let url = fileURL(for: account) else { return false }
        return FileManager.default.fileExists(atPath: url.path)
    }

    static func getSecret(account: String) -> String? {
        guard let url = fileURL(for: account),
              let data = try? Data(contentsOf: url),
              let plain = try? decrypt(data) else {
            return nil
        }
        let text = String(data: plain, encoding: .utf8)?
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard let text, !text.isEmpty else { return nil }
        return text
    }

    static func setSecret(_ secret: String, account: String) throws {
        let trimmed = secret.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            throw StoreError.emptySecret
        }
        guard let url = fileURL(for: account) else {
            throw StoreError.unwritable
        }
        try FileManager.default.createDirectory(
            at: url.deletingLastPathComponent(),
            withIntermediateDirectories: true,
            attributes: [.posixPermissions: 0o700]
        )
        let sealed = try encrypt(Data(trimmed.utf8))
        try sealed.write(to: url, options: [.atomic])
        try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: url.path)
    }

    static func removeSecret(account: String) throws {
        guard let url = fileURL(for: account) else { return }
        if FileManager.default.fileExists(atPath: url.path) {
            try FileManager.default.removeItem(at: url)
        }
    }

    // MARK: - Crypto

    private static func encrypt(_ plain: Data) throws -> Data {
        let box = try AES.GCM.seal(plain, using: deviceKey())
        guard let combined = box.combined else { throw StoreError.cryptoFailed }
        return combined
    }

    private static func decrypt(_ data: Data) throws -> Data {
        let box = try AES.GCM.SealedBox(combined: data)
        return try AES.GCM.open(box, using: deviceKey())
    }

    private static func deviceKey() -> SymmetricKey {
        var material = Data(appSalt.utf8)
        material.append(Data(platformIdentifier().utf8))
        let digest = SHA256.hash(data: material)
        return SymmetricKey(data: Data(digest))
    }

    private static func platformIdentifier() -> String {
        if let uuid = ioPlatformUUID(), !uuid.isEmpty {
            return uuid
        }
        return fallbackDeviceID()
    }

    private static func ioPlatformUUID() -> String? {
        let matching = IOServiceMatching("IOPlatformExpertDevice")
        let service = IOServiceGetMatchingService(kIOMainPortDefault, matching)
        guard service != 0 else { return nil }
        defer { IOObjectRelease(service) }

        guard let cf = IORegistryEntryCreateCFProperty(
            service,
            "IOPlatformUUID" as CFString,
            kCFAllocatorDefault,
            0
        )?.takeRetainedValue() else {
            return nil
        }
        return (cf as? String)?.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Stable per-install id if platform UUID is unavailable.
    private static func fallbackDeviceID() -> String {
        guard let dir = secretsDirectoryURL() else {
            return "unknown-device"
        }
        let url = dir.appendingPathComponent(".device-id")
        if let existing = try? String(contentsOf: url, encoding: .utf8),
           !existing.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return existing.trimmingCharacters(in: .whitespacesAndNewlines)
        }
        let id = UUID().uuidString
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        try? id.write(to: url, atomically: true, encoding: .utf8)
        try? FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: url.path)
        return id
    }

    private static func secretsDirectoryURL() -> URL? {
        guard let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first else {
            return nil
        }
        return base
            .appendingPathComponent("ClipDictate", isDirectory: true)
            .appendingPathComponent("secrets", isDirectory: true)
    }

    private static func fileURL(for account: String) -> URL? {
        let safe = account
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: ":", with: "_")
        return secretsDirectoryURL()?.appendingPathComponent("\(safe).box")
    }

    enum StoreError: Error {
        case emptySecret
        case unwritable
        case cryptoFailed
    }
}
