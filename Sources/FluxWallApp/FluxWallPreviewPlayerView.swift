import AppKit
import AVFoundation
import SwiftUI

struct FluxWallPreviewPlayerView: NSViewRepresentable {
    struct DisplayReadyGate {
        private var itemReady = false
        private var layerReady = false

        mutating func reset() {
            itemReady = false
            layerReady = false
        }

        mutating func markItemReady() -> Bool {
            itemReady = true
            return itemReady && layerReady
        }

        mutating func markLayerReady() -> Bool {
            layerReady = true
            return itemReady && layerReady
        }
    }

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
        context.coordinator.onReady = onReady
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
        private var displayObserver: NSKeyValueObservation?
        private var readyGate = DisplayReadyGate()
        private var didNotifyReady = false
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
                displayObserver?.invalidate()
                readyGate.reset()
                didNotifyReady = false
                
                let asset: AVURLAsset
                if let cached = Self.assetCache[url] {
                    asset = cached
                } else {
                    asset = AVURLAsset(url: url)
                    Self.assetCache[url] = asset
                }
                
                let item = AVPlayerItem(asset: asset)
                item.preferredForwardBufferDuration = 1
                
                statusObserver = item.observe(\.status, options: [.new]) { [weak self] item, _ in
                    if item.status == .readyToPlay {
                        Task { @MainActor in
                            self?.notifyIfReady(itemReady: true, layerReady: false)
                        }
                    }
                }

                displayObserver = view.playerLayer.observe(\.isReadyForDisplay, options: [.new]) { [weak self] layer, _ in
                    guard layer.isReadyForDisplay else {
                        return
                    }
                    Task { @MainActor in
                        self?.notifyIfReady(itemReady: false, layerReady: true)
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
            statusObserver?.invalidate()
            displayObserver?.invalidate()
            removeEndObserver()
            currentURL = nil
        }

        private func removeEndObserver() {
            if let endObserver {
                NotificationCenter.default.removeObserver(endObserver)
                self.endObserver = nil
            }
        }

        private func notifyIfReady(itemReady: Bool, layerReady: Bool) {
            guard !didNotifyReady else {
                return
            }

            let isReady: Bool
            if itemReady {
                isReady = readyGate.markItemReady()
            } else if layerReady {
                isReady = readyGate.markLayerReady()
            } else {
                isReady = false
            }

            guard isReady else {
                return
            }

            didNotifyReady = true
            onReady?()
        }
    }
}
