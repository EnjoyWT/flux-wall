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
    public static let shared = FluxWallRuntime()

    @Published public private(set) var videos: [URL] = []
    @Published public private(set) var selectedVideo: URL?
    @Published public private(set) var playbackState: WallpaperPlaybackState = .idle
    @Published public private(set) var loginItemStatus: LoginItemStatus
    @Published public private(set) var lastErrorMessage: String?

    public let videoDirectory: URL

    private let wallpaperController: WallpaperControlling
    private let loginItemService: LoginItemServicing

    public init(
        videoDirectory: URL? = nil,
        wallpaperController: WallpaperControlling = WallpaperEngine(),
        loginItemService: LoginItemServicing = SMAppLoginItemService()
    ) {
        self.videoDirectory = videoDirectory ?? VideoLibrary.defaultVideoDirectory()
        self.wallpaperController = wallpaperController
        self.loginItemService = loginItemService
        self.loginItemStatus = loginItemService.status
    }

    public var selectedVideoTitle: String {
        guard let selectedVideo else {
            return "No video selected"
        }

        return VideoMenuTitle.title(for: selectedVideo)
    }

    public var isStartAtLoginEnabled: Bool {
        loginItemStatus.isEnabled
    }

    public var canControlPlayback: Bool {
        selectedVideo != nil && playbackState != .unavailable
    }

    public var statusSummary: String {
        if videos.isEmpty {
            return "No compatible videos found"
        }

        return "\(playbackState.label) · \(selectedVideoTitle)"
    }

    public func start() {
        rescanVideos(startIfPossible: false)
    }

    public func rescanVideos(startIfPossible: Bool = false) {
        videos = VideoLibrary.videoFiles(in: videoDirectory)

        guard !videos.isEmpty else {
            selectedVideo = nil
            playbackState = .unavailable
            wallpaperController.stop()
            return
        }

        let result = VideoSelectionPolicy.reconcile(
            videos: videos,
            currentSelection: selectedVideo,
            forceStart: startIfPossible
        )
        selectedVideo = result.selection

        if result.shouldStart, let selectedVideo {
            wallpaperController.start(videoURL: selectedVideo)
            playbackState = .playing
        } else if playbackState == .unavailable {
            playbackState = .idle
        }
    }

    public func selectVideo(_ video: URL) {
        guard videos.contains(video) || isPreparedLocalVideo(video) else {
            return
        }

        selectedVideo = video
        if playbackState == .idle || playbackState == .unavailable {
            wallpaperController.start(videoURL: video)
        } else {
            wallpaperController.setVideo(video)
        }
        playbackState = .playing
    }

    private func isPreparedLocalVideo(_ video: URL) -> Bool {
        video.isFileURL &&
            video.pathExtension.lowercased() == "mp4" &&
            FileManager.default.fileExists(atPath: video.path)
    }

    public func togglePlayback() {
        switch playbackState {
        case .playing:
            wallpaperController.pause()
            playbackState = .paused
        case .paused:
            wallpaperController.resume()
            playbackState = .playing
        case .idle, .unavailable:
            guard let selectedVideo else {
                return
            }
            wallpaperController.start(videoURL: selectedVideo)
            playbackState = .playing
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

    public func stop() {
        wallpaperController.stop()
        playbackState = videos.isEmpty ? .unavailable : .idle
    }
}
