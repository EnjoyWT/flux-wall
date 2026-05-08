import Foundation

public enum FluxWallPlaybackSpeed: Double, CaseIterable, Hashable, Sendable {
    case x0_5 = 0.5
    case x1 = 1.0
    case x1_5 = 1.5
    case x2 = 2.0

    public var label: String {
        switch self {
        case .x0_5:
            "0.5x"
        case .x1:
            "1x"
        case .x1_5:
            "1.5x"
        case .x2:
            "2x"
        }
    }

    static func fromStoredValue(_ value: Double) -> FluxWallPlaybackSpeed {
        FluxWallPlaybackSpeed.allCases.first(where: { $0.rawValue == value }) ?? .x1
    }
}

public struct FluxWallSettings: Equatable, Sendable {
    public var playbackSpeed: FluxWallPlaybackSpeed
    public var autoPauseInLowPowerMode: Bool
    public var autoPauseOnLowBattery: Bool
    public var selectedVideoURL: URL?

    public init(
        playbackSpeed: FluxWallPlaybackSpeed = .x1,
        autoPauseInLowPowerMode: Bool = false,
        autoPauseOnLowBattery: Bool = false,
        selectedVideoURL: URL? = nil
    ) {
        self.playbackSpeed = playbackSpeed
        self.autoPauseInLowPowerMode = autoPauseInLowPowerMode
        self.autoPauseOnLowBattery = autoPauseOnLowBattery
        self.selectedVideoURL = selectedVideoURL
    }
}

@MainActor
public final class FluxWallSettingsStore {
    public static let playbackSpeedKey = "local.fluxwall.playbackSpeed"
    public static let autoPauseInLowPowerModeKey = "local.fluxwall.autoPauseInLowPowerMode"
    public static let autoPauseOnLowBatteryKey = "local.fluxwall.autoPauseOnLowBattery"
    public static let selectedVideoURLKey = "local.fluxwall.selectedVideoURL"

    private let defaults: UserDefaults

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    public func load() -> FluxWallSettings {
        let videoURL: URL?
        if let urlString = defaults.string(forKey: Self.selectedVideoURLKey),
           let url = URL(string: urlString) {
            videoURL = url.standardizedFileURL
        } else {
            videoURL = nil
        }

        return FluxWallSettings(
            playbackSpeed: FluxWallPlaybackSpeed.fromStoredValue(
                defaults.object(forKey: Self.playbackSpeedKey) as? Double ?? FluxWallPlaybackSpeed.x1.rawValue
            ),
            autoPauseInLowPowerMode: defaults.bool(forKey: Self.autoPauseInLowPowerModeKey),
            autoPauseOnLowBattery: defaults.bool(forKey: Self.autoPauseOnLowBatteryKey),
            selectedVideoURL: videoURL
        )
    }

    public func setPlaybackSpeed(_ speed: FluxWallPlaybackSpeed) {
        defaults.set(speed.rawValue, forKey: Self.playbackSpeedKey)
    }

    public func setAutoPauseInLowPowerMode(_ enabled: Bool) {
        defaults.set(enabled, forKey: Self.autoPauseInLowPowerModeKey)
    }

    public func setAutoPauseOnLowBattery(_ enabled: Bool) {
        defaults.set(enabled, forKey: Self.autoPauseOnLowBatteryKey)
    }

    public func setSelectedVideoURL(_ url: URL?) {
        guard let url else {
            defaults.removeObject(forKey: Self.selectedVideoURLKey)
            return
        }

        defaults.set(url.absoluteString, forKey: Self.selectedVideoURLKey)
    }
}
