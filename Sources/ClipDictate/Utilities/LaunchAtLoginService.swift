import Foundation
import ServiceManagement

/// Wraps `SMAppService` for optional launch-at-login.
/// Requires a proper app bundle; `swift run` builds may fail to register.
enum LaunchAtLoginService {
    static var isEnabled: Bool {
        SMAppService.mainApp.status == .enabled
    }

    static var statusDescription: String {
        switch SMAppService.mainApp.status {
        case .enabled:
            return "Enabled"
        case .notRegistered:
            return "Off"
        case .requiresApproval:
            return "Needs approval in System Settings → General → Login Items"
        case .notFound:
            return "Unavailable — open the installed ClipDictate.app"
        @unknown default:
            return "Unknown"
        }
    }

    static func setEnabled(_ enabled: Bool) throws {
        if enabled {
            try SMAppService.mainApp.register()
        } else {
            try SMAppService.mainApp.unregister()
        }
    }
}
