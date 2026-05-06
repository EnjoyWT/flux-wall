import AVFoundation
import Foundation

public enum VideoLoopTiming {
    private static let loopLeadSeconds = 0.08

    public static func boundaryTime(for duration: CMTime) -> CMTime {
        guard duration.isNumeric else {
            return .zero
        }

        let seconds = max(0, duration.seconds - loopLeadSeconds)
        return CMTime(seconds: seconds, preferredTimescale: 600)
    }
}

@MainActor
public final class VideoLoopController {
    let player: AVPlayer
    public let layer: AVPlayerLayer
    public private(set) var currentVideoURL: URL

    private var boundaryObserver: Any?
    private var endObserver: NSObjectProtocol?
    private var durationLoadTask: Task<Void, Never>?
    private(set) var isPlaybackRequested = false
    private var playbackRate: Float = 1.0

    var hasPreEndBoundaryObserver: Bool {
        boundaryObserver != nil
    }

    public init(videoURL: URL) {
        self.currentVideoURL = videoURL
        self.player = AVPlayer()
        self.player.actionAtItemEnd = .none
        self.player.isMuted = true
        self.layer = AVPlayerLayer(player: player)
        self.layer.videoGravity = .resizeAspectFill
        replaceVideo(with: videoURL)
    }

    public func play() {
        isPlaybackRequested = true
        player.playImmediately(atRate: playbackRate)
    }

    public func pause() {
        isPlaybackRequested = false
        player.pause()
    }

    public func stop() {
        isPlaybackRequested = false
        player.pause()
        removeLoopObservers()
        player.replaceCurrentItem(with: nil)
    }

    public func replaceVideo(with videoURL: URL) {
        currentVideoURL = videoURL
        player.pause()
        removeLoopObservers()

        let asset = AVURLAsset(url: videoURL)
        let item = AVPlayerItem(asset: asset)
        player.replaceCurrentItem(with: item)
        player.isMuted = true
        installEndObserver(for: item)
        installBoundaryObserverWhenDurationLoads(for: asset, item: item, videoURL: videoURL)
    }

    public func setPlaybackRate(_ rate: Float) {
        playbackRate = rate
        guard isPlaybackRequested else {
            return
        }

        player.playImmediately(atRate: rate)
    }

    private func installBoundaryObserverWhenDurationLoads(
        for asset: AVURLAsset,
        item: AVPlayerItem,
        videoURL: URL
    ) {
        durationLoadTask = Task { [weak self] in
            let duration = (try? await asset.load(.duration)) ?? .zero
            guard !Task.isCancelled else {
                return
            }

            await MainActor.run {
                guard let self,
                      self.currentVideoURL == videoURL,
                      self.player.currentItem === item
                else {
                    return
                }

                self.installBoundaryObserver(for: duration)
            }
        }
    }

    private func installBoundaryObserver(for duration: CMTime) {
        if duration.isNumeric && duration > .zero {
            let boundary = VideoLoopTiming.boundaryTime(for: duration)
            boundaryObserver = player.addBoundaryTimeObserver(
                forTimes: [NSValue(time: boundary)],
                queue: .main
            ) { [weak self] in
                Task { @MainActor in
                    self?.loopToStart()
                }
            }
        }
    }

    private func installEndObserver(for item: AVPlayerItem) {
        endObserver = NotificationCenter.default.addObserver(
            forName: .AVPlayerItemDidPlayToEndTime,
            object: item,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                self?.loopToStart()
            }
        }
    }

    private func loopToStart() {
        let shouldContinuePlaying = isPlaybackRequested
        player.seek(to: .zero, toleranceBefore: .zero, toleranceAfter: .zero) { [weak self] _ in
            guard shouldContinuePlaying else {
                return
            }

            Task { @MainActor in
                self?.player.playImmediately(atRate: self?.playbackRate ?? 1.0)
            }
        }
    }

    private func removeLoopObservers() {
        durationLoadTask?.cancel()
        durationLoadTask = nil

        if let boundaryObserver {
            player.removeTimeObserver(boundaryObserver)
            self.boundaryObserver = nil
        }

        if let endObserver {
            NotificationCenter.default.removeObserver(endObserver)
            self.endObserver = nil
        }
    }
}
