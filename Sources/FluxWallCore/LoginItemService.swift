import Foundation
import ServiceManagement

public enum LoginItemStatus: Equatable {
    case disabled
    case enabled
    case requiresApproval
    case notFound
    case unknown

    public var isEnabled: Bool {
        self == .enabled
    }

    public var label: String {
        switch self {
        case .disabled:
            "Off"
        case .enabled:
            "On"
        case .requiresApproval:
            "Needs approval"
        case .notFound:
            "Unavailable"
        case .unknown:
            "Unknown"
        }
    }
}

public protocol LoginItemServicing: AnyObject {
    var status: LoginItemStatus { get }
    func setEnabled(_ enabled: Bool) throws
}

public final class SMAppLoginItemService: LoginItemServicing {
    public init() {}

    public var status: LoginItemStatus {
        LoginItemStatus(SMAppService.mainApp.status)
    }

    public func setEnabled(_ enabled: Bool) throws {
        if enabled {
            if SMAppService.mainApp.status != .enabled {
                try SMAppService.mainApp.register()
            }
        } else if SMAppService.mainApp.status == .enabled {
            try SMAppService.mainApp.unregister()
        }
    }
}

private extension LoginItemStatus {
    init(_ status: SMAppService.Status) {
        switch status {
        case .notRegistered:
            self = .disabled
        case .enabled:
            self = .enabled
        case .requiresApproval:
            self = .requiresApproval
        case .notFound:
            self = .notFound
        @unknown default:
            self = .unknown
        }
    }
}
