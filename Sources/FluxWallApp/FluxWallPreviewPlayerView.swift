import AppKit
import AVFoundation
import SwiftUI

struct FluxWallPreviewPlayerView: NSViewRepresentable {
    let url: URL

    func makeCoordinator() -> Coordinator {
        Coordinator()
    }

    func makeNSView(context: Context) -> PlayerContainerView {
        let view = PlayerContainerView()
        context.coordinator.attach(to: view)
        return view
    }

    func updateNSView(_ nsView: PlayerContainerView, context: Context) {
        context.coordinator.play(url: url, in: nsView)
    }

    static func dismantleNSView(_ nsView: PlayerContainerView, coordinator: Coordinator) {
        coordinator.stop()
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
        private let player = AVPlayer()
        private var currentURL: URL?
        private var endObserver: NSObjectProtocol?

        func attach(to view: PlayerContainerView) {
            view.playerLayer.player = player
            player.isMuted = true
            player.actionAtItemEnd = .none
        }

        func play(url: URL, in view: PlayerContainerView) {
            if currentURL != url {
                currentURL = url
                removeEndObserver()
                let item = AVPlayerItem(url: url)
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
            player.play()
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
