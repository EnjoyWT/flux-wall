import AppKit
import AVFoundation
import SwiftUI

struct FluxWallPreviewPlayerView: NSViewRepresentable {
    let url: URL
    var isPlaying = true
    var onReady: (() -> Void)? = nil // 增加就绪回调

    func makeCoordinator() -> Coordinator {
        Coordinator(onReady: onReady)
    }

    func makeNSView(context: Context) -> PlayerContainerView {
        let view = PlayerContainerView()
        context.coordinator.attach(to: view)
        return view
    }

    func updateNSView(_ nsView: PlayerContainerView, context: Context) {
        context.coordinator.play(url: url, isPlaying: isPlaying, in: nsView)
    }

    static func dismantleNSView(_ nsView: PlayerContainerView, coordinator: Coordinator) {
        // 只暂停，不销毁播放项，这样返回时能秒开
        coordinator.pause()
    }

    @MainActor
    final class PlayerContainerView: NSView {
        let playerLayer = AVPlayerLayer()

        override init(frame frameRect: NSRect) {
            super.init(frame: frameRect)
            wantsLayer = true
            layer = CALayer()
            layer?.backgroundColor = NSColor.black.cgColor
            playerLayer.videoGravity = .resizeAspectFill
            layer?.addSublayer(playerLayer)
        }

        required init?(coder: NSCoder) {
            nil
        }

        override func layout() {
            super.layout()
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            playerLayer.frame = bounds
            CATransaction.commit()
        }
    }

    @MainActor
    final class Coordinator {
        static var assetCache: [URL: AVURLAsset] = [:]
        private let player = AVPlayer()
        private var currentURL: URL?
        private var endObserver: NSObjectProtocol?
        private var statusObserver: NSKeyValueObservation?
        var onReady: (() -> Void)?

        init(onReady: (() -> Void)? = nil) {
            self.onReady = onReady
        }

        func attach(to view: PlayerContainerView) {
            view.playerLayer.player = player
            player.isMuted = true
            player.actionAtItemEnd = .none
            player.automaticallyWaitsToMinimizeStalling = false
        }

        func play(url: URL, isPlaying: Bool, in view: PlayerContainerView) {
            if currentURL != url {
                currentURL = url
                removeEndObserver()
                statusObserver?.invalidate()
                
                let asset: AVURLAsset
                if let cached = Self.assetCache[url] {
                    asset = cached
                } else {
                    asset = AVURLAsset(url: url)
                    Self.assetCache[url] = asset
                }
                
                let item = AVPlayerItem(asset: asset)
                item.preferredForwardBufferDuration = 1
                
                // 监听就绪状态
                statusObserver = item.observe(\.status, options: [.new]) { [weak self] item, _ in
                    if item.status == .readyToPlay {
                        Task { @MainActor in
                            self?.onReady?()
                        }
                    }
                }
                
                player.replaceCurrentItem(with: item)
                
                endObserver = NotificationCenter.default.addObserver(
                    forName: .AVPlayerItemDidPlayToEndTime,
                    object: item,
                    queue: .main
                ) { [weak player] _ in
                    player?.seek(to: .zero)
                    player?.play()
                }
            }

            if view.playerLayer.player == nil {
                view.playerLayer.player = player
            }

            if isPlaying {
                player.playImmediately(atRate: 1)
            } else {
                player.pause()
            }
        }

        func pause() {
            player.pause()
        }

        func stop() {
            player.pause()
            player.replaceCurrentItem(with: nil)
            removeEndObserver()
            currentURL = nil
        }

        private func removeEndObserver() {
            if let endObserver {
                NotificationCenter.default.removeObserver(endObserver)
                self.endObserver = nil
            }
        }
    }
}
