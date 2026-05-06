import Foundation
import IOKit.ps

public struct PowerState: Equatable, Sendable {
    public var isLowPowerModeEnabled: Bool
    public var batteryLevel: Int?

    public init(isLowPowerModeEnabled: Bool, batteryLevel: Int?) {
        self.isLowPowerModeEnabled = isLowPowerModeEnabled
        self.batteryLevel = batteryLevel
    }
}

@MainActor
public protocol PowerStateMonitoring: AnyObject {
    var currentState: PowerState { get }
    var onChange: ((PowerState) -> Void)? { get set }
}

@MainActor
public final class SystemPowerStateMonitor: PowerStateMonitoring {
    public private(set) var currentState: PowerState
    public var onChange: ((PowerState) -> Void)?

    nonisolated(unsafe) private var lowPowerObserver: NSObjectProtocol?
    nonisolated(unsafe) private var powerSourceRunLoopSource: CFRunLoopSource?

    public init(notificationCenter: NotificationCenter = .default) {
        currentState = Self.readCurrentState()

        lowPowerObserver = notificationCenter.addObserver(
            forName: NSNotification.Name.NSProcessInfoPowerStateDidChange,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                self?.refresh()
            }
        }

        if let unmanagedSource = IOPSNotificationCreateRunLoopSource({ context in
            guard let context else {
                return
            }

            let monitor = Unmanaged<SystemPowerStateMonitor>
                .fromOpaque(context)
                .takeUnretainedValue()
            Task { @MainActor in
                monitor.refresh()
            }
        }, Unmanaged.passUnretained(self).toOpaque()) {
            let runLoopSource = unmanagedSource.takeRetainedValue()
            powerSourceRunLoopSource = runLoopSource
            CFRunLoopAddSource(CFRunLoopGetMain(), runLoopSource, .defaultMode)
        }
    }

    deinit {
        if let lowPowerObserver {
            NotificationCenter.default.removeObserver(lowPowerObserver)
        }

        if let powerSourceRunLoopSource {
            CFRunLoopRemoveSource(CFRunLoopGetMain(), powerSourceRunLoopSource, .defaultMode)
        }
    }

    private func refresh() {
        let updatedState = Self.readCurrentState()
        guard updatedState != currentState else {
            return
        }

        currentState = updatedState
        onChange?(updatedState)
    }

    private static func readCurrentState() -> PowerState {
        PowerState(
            isLowPowerModeEnabled: ProcessInfo.processInfo.isLowPowerModeEnabled,
            batteryLevel: readBatteryLevel()
        )
    }

    private static func readBatteryLevel() -> Int? {
        guard let info = IOPSCopyPowerSourcesInfo()?.takeRetainedValue() else {
            return nil
        }

        let sources = IOPSCopyPowerSourcesList(info)?.takeRetainedValue() as? [CFTypeRef] ?? []
        for source in sources {
            guard
                let description = IOPSGetPowerSourceDescription(info, source)?.takeUnretainedValue() as? [String: Any],
                let type = description[kIOPSTypeKey as String] as? String,
                type == kIOPSInternalBatteryType as String,
                let currentCapacity = description[kIOPSCurrentCapacityKey as String] as? Int,
                let maxCapacity = description[kIOPSMaxCapacityKey as String] as? Int,
                maxCapacity > 0
            else {
                continue
            }

            return Int((Double(currentCapacity) / Double(maxCapacity) * 100).rounded())
        }

        return nil
    }
}
