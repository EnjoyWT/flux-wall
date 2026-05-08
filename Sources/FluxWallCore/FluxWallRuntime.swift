import AppKit
import Combine
import Foundation

public enum WallpaperPlaybackState: Equatable {
    case idle
    case playing
    case paused
    case unavailable

    public var label: String {
        switch self {
        case .idle:
            "Ready"
        case .playing:
            "Playing"
        case .paused:
            "Paused"
        case .unavailable:
            "No videos"
        }
    }
}

@MainActor
public final class FluxWallRuntime: ObservableObject {
    private static let lowBatteryThreshold = 20

    public static let shared = FluxWallRuntime()

    @Published public private(set) var videos: [URL] = []
    @Published public private(set) var selectedVideo: URL?
    @Published public private(set) var playbackState: WallpaperPlaybackState = .idle
    @Published public private(set) var loginItemStatus: LoginItemStatus
    @Published public private(set) var lastErrorMessage: String?
    @Published public private(set) var playbackSpeed: FluxWallPlaybackSpeed
    @Published public private(set) var autoPauseInLowPowerMode: Bool
    @Published public private(set) var autoPauseOnLowBattery: Bool
    @Published public private(set) var currentPowerState: PowerState

    public let videoDirectory: URL

    private let wallpaperController: WallpaperControlling
    private let loginItemService: LoginItemServicing
    private let settingsStore: FluxWallSettingsStore
    private let powerMonitor: PowerStateMonitoring

    private var powerState: PowerState
    private var wantsPlayback = false
    private var hasPlaybackSession = false
    private var appliedVideo: URL?
    private var appliedPlaybackSpeed: FluxWallPlaybackSpeed?

    public init(
        videoDirectory: URL? = nil,
        wallpaperController: WallpaperControlling = WallpaperEngine(),
        loginItemService: LoginItemServicing = SMAppLoginItemService(),
        settingsStore: FluxWallSettingsStore = FluxWallSettingsStore(),
        powerMonitor: PowerStateMonitoring = SystemPowerStateMonitor()
    ) {
        let settings = settingsStore.load()
        self.videoDirectory = videoDirectory ?? VideoLibrary.defaultVideoDirectory()
        self.wallpaperController = wallpaperController
        self.loginItemService = loginItemService
        self.settingsStore = settingsStore
        self.powerMonitor = powerMonitor
        self.loginItemStatus = loginItemService.status
        self.playbackSpeed = settings.playbackSpeed
        self.autoPauseInLowPowerMode = settings.autoPauseInLowPowerMode
        self.autoPauseOnLowBattery = settings.autoPauseOnLowBattery
        self.selectedVideo = settings.selectedVideoURL
        self.powerState = powerMonitor.currentState
        self.currentPowerState = powerMonitor.currentState
        self.powerMonitor.onChange = { [weak self] state in
            self?.handlePowerStateChange(state)
        }
    }

    public var selectedVideoTitle: String {
        guard let selectedVideo else {
            return "No video selected"
        }

        return VideoMenuTitle.title(for: selectedVideo)
    }

    public var currentWallpaperItemID: String? {
        guard let selectedVideo,
              selectedVideo.isFileURL,
              selectedVideo.deletingLastPathComponent().lastPathComponent == "Wallpapers"
        else {
            return nil
        }

        return selectedVideo.deletingPathExtension().lastPathComponent
    }

    public var isStartAtLoginEnabled: Bool {
        loginItemStatus.isEnabled
    }

    public var canControlPlayback: Bool {
        selectedVideo != nil && playbackState != .unavailable
    }

    public var statusSummary: String {
        if selectedVideo == nil {
            return "No compatible videos found"
        }

        return "\(playbackState.label) · \(selectedVideoTitle)"
    }

    public func start() {
        restoreSavedVideoIfAvailable()
    }

    public func rescanVideos(startIfPossible: Bool = false) {
        videos = VideoLibrary.videoFiles(in: videoDirectory)

        let result: VideoSelectionResult
        if let currentSelection = selectedVideo, isPreparedLocalVideo(currentSelection) {
            result = VideoSelectionResult(selection: currentSelection, shouldStart: startIfPossible)
        } else {
            result = VideoSelectionPolicy.reconcile(
                videos: videos,
                currentSelection: selectedVideo,
                forceStart: startIfPossible
            )
        }

        if selectedVideo != result.selection {
            selectedVideo = result.selection
            settingsStore.setSelectedVideoURL(result.selection)
        }

        guard selectedVideo != nil else {
            wantsPlayback = false
            hasPlaybackSession = false
            appliedVideo = nil
            appliedPlaybackSpeed = nil
            wallpaperController.stop()
            playbackState = videos.isEmpty ? .unavailable : .idle
            return
        }

        if result.shouldStart {
            wantsPlayback = true
        }

        if playbackState == .unavailable {
            playbackState = .idle
        }

        applyPlaybackPreferences()
    }

    public func selectVideo(_ video: URL) {
        let standardizedVideo = video.standardizedFileURL
        guard videos.contains(standardizedVideo) || isPreparedLocalVideo(standardizedVideo) else {
            return
        }

        selectedVideo = standardizedVideo
        settingsStore.setSelectedVideoURL(standardizedVideo)
        wantsPlayback = true
        applyPlaybackPreferences()
    }

    public func removeWallpaper() {
        wallpaperController.stop()
        wantsPlayback = false
        hasPlaybackSession = false
        appliedVideo = nil
        appliedPlaybackSpeed = nil
        selectedVideo = nil
        settingsStore.setSelectedVideoURL(nil)
        playbackState = .idle
    }

    private func isPreparedLocalVideo(_ video: URL) -> Bool {
        let ext = video.pathExtension.lowercased()
        return video.isFileURL &&
            (ext == "mp4" || ext == "mov") &&
            FileManager.default.fileExists(atPath: video.path)
    }

    private func restoreSavedVideoIfAvailable() {
        videos = []

        guard let selectedVideo else {
            playbackState = .idle
            return
        }

        guard isPreparedLocalVideo(selectedVideo) else {
            self.selectedVideo = nil
            settingsStore.setSelectedVideoURL(nil)
            wallpaperController.stop()
            wantsPlayback = false
            hasPlaybackSession = false
            appliedVideo = nil
            appliedPlaybackSpeed = nil
            playbackState = .idle
            return
        }

        wantsPlayback = true
        applyPlaybackPreferences()
    }

    public func togglePlayback() {
        switch playbackState {
        case .playing:
            wantsPlayback = false
            applyPlaybackPreferences()
        case .paused:
            wantsPlayback.toggle()
            applyPlaybackPreferences()
        case .idle, .unavailable:
            guard let selectedVideo else {
                return
            }
            self.selectedVideo = selectedVideo
            wantsPlayback = true
            applyPlaybackPreferences()
        }
    }

    public func reloadScreens() {
        wallpaperController.reloadScreens()
    }

    public func revealVideoDirectory() {
        NSWorkspace.shared.open(videoDirectory)
    }

    public func refreshLoginItemStatus() {
        loginItemStatus = loginItemService.status
    }

    public func setStartAtLogin(_ enabled: Bool) {
        do {
            try loginItemService.setEnabled(enabled)
            loginItemStatus = loginItemService.status
            lastErrorMessage = nil
        } catch {
            loginItemStatus = loginItemService.status
            lastErrorMessage = error.localizedDescription
        }
    }

    public func setPlaybackSpeed(_ speed: FluxWallPlaybackSpeed) {
        playbackSpeed = speed
        settingsStore.setPlaybackSpeed(speed)
        if hasPlaybackSession || speed != .x1 {
            wallpaperController.setPlaybackRate(Float(speed.rawValue))
        }
        appliedPlaybackSpeed = speed
    }

    public func setAutoPauseInLowPowerMode(_ enabled: Bool) {
        autoPauseInLowPowerMode = enabled
        settingsStore.setAutoPauseInLowPowerMode(enabled)
        applyPlaybackPreferences()
    }

    public func setAutoPauseOnLowBattery(_ enabled: Bool) {
        autoPauseOnLowBattery = enabled
        settingsStore.setAutoPauseOnLowBattery(enabled)
        applyPlaybackPreferences()
    }

    public func stop() {
        wallpaperController.stop()
        wantsPlayback = false
        hasPlaybackSession = false
        appliedVideo = nil
        appliedPlaybackSpeed = nil
        playbackState = videos.isEmpty ? .unavailable : .idle
    }

    private func handlePowerStateChange(_ state: PowerState) {
        powerState = state
        currentPowerState = state
        applyPlaybackPreferences()
    }

    private func applyPlaybackPreferences() {
        guard let selectedVideo else {
            return
        }

        applyPlaybackRateIfNeeded()

        let shouldPausePlayback = shouldAutoPause(for: powerState) || !wantsPlayback
        var startedSession = false

        if !hasPlaybackSession {
            wallpaperController.start(videoURL: selectedVideo)
            hasPlaybackSession = true
            appliedVideo = selectedVideo
            startedSession = true
        } else if appliedVideo != selectedVideo {
            wallpaperController.setVideo(selectedVideo)
            appliedVideo = selectedVideo
        }

        if shouldPausePlayback {
            if playbackState != .paused || startedSession {
                wallpaperController.pause()
            }
            playbackState = .paused
            return
        }

        if playbackState != .playing && !startedSession {
            wallpaperController.resume()
        }
        playbackState = .playing
    }

    private func shouldAutoPause(for state: PowerState) -> Bool {
        if autoPauseInLowPowerMode && state.isLowPowerModeEnabled {
            return true
        }

        if autoPauseOnLowBattery, let batteryLevel = state.batteryLevel, batteryLevel < Self.lowBatteryThreshold {
            return true
        }

        return false
    }

    private func applyPlaybackRateIfNeeded() {
        if playbackSpeed == .x1, !hasPlaybackSession, appliedPlaybackSpeed == nil {
            appliedPlaybackSpeed = playbackSpeed
            return
        }

        guard appliedPlaybackSpeed != playbackSpeed else {
            return
        }

        wallpaperController.setPlaybackRate(Float(playbackSpeed.rawValue))
        appliedPlaybackSpeed = playbackSpeed
    }
}
