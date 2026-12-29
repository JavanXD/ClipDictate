import XCTest
@testable import ClipDictate

@MainActor
final class SettingsStoreTests: XCTestCase {
    func testMicrophoneDeviceUIDPersists() {
        let suiteName = "SettingsStoreTests-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let store = SettingsStore(defaults: defaults)
        store.update { $0.microphoneDeviceUID = "external-microphone-uid" }

        XCTAssertEqual(
            SettingsStore(defaults: defaults).settings.microphoneDeviceUID,
            "external-microphone-uid"
        )
    }

    func testMissingMicrophoneDeviceUIDUsesSystemDefault() {
        let suiteName = "SettingsStoreTests-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }

        XCTAssertEqual(SettingsStore(defaults: defaults).settings.microphoneDeviceUID, "")
    }
}
