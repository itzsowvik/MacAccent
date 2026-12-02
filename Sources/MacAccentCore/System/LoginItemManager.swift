import Foundation
import ServiceManagement

/// Manages launching MacAccent automatically at login via `SMAppService.mainApp`.
public final class LoginItemManager: Sendable {
    public enum Status: Equatable, Sendable {
        case enabled
        case disabled
        case requiresApproval
        case unavailableUnbundled

        public var description: String {
            switch self {
            case .enabled:
                return "Enabled"
            case .disabled:
                return "Off"
            case .requiresApproval:
                return "Needs approval in System Settings → Login Items"
            case .unavailableUnbundled:
                return "Available when launched from MacAccent.app"
            }
        }
    }

    public init() {}

    public var isRunningFromAppBundle: Bool {
        Bundle.main.bundleURL.pathExtension == "app"
    }

    public func status() -> Status {
        guard isRunningFromAppBundle else {
            return .unavailableUnbundled
        }
        switch SMAppService.mainApp.status {
        case .enabled:
            return .enabled
        case .requiresApproval:
            return .requiresApproval
        case .notRegistered, .notFound:
            return .disabled
        @unknown default:
            return .disabled
        }
    }

    public func setEnabled(_ enabled: Bool) throws {
        guard isRunningFromAppBundle else {
            return
        }
        if enabled {
            if SMAppService.mainApp.status != .enabled {
                try SMAppService.mainApp.register()
            }
        } else {
            if SMAppService.mainApp.status == .enabled || SMAppService.mainApp.status == .requiresApproval {
                try SMAppService.mainApp.unregister()
            }
        }
    }
}
