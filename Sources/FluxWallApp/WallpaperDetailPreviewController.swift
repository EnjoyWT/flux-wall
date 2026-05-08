import Foundation
import SwiftUI

@MainActor
final class WallpaperDetailPreviewController: ObservableObject {
    struct PlaybackRequestToken: Equatable {
        fileprivate let requestID: Int
    }

    enum PreviewState: Equatable {
        case idle
        case loading
        case playingHD(URL)
        case failed(String)
    }

    @Published private(set) var state: PreviewState = .idle
    @Published private(set) var isLoadingOverlayVisible = false
    private(set) var activePlaybackRequestToken: PlaybackRequestToken?

    private let resolveLocalHDURL: () -> URL?
    private let prepareHD: () async -> Bool
    private var currentRequestID = 0

    init(
        resolveLocalHDURL: @escaping () -> URL?,
        prepareHD: @escaping () async -> Bool
    ) {
        self.resolveLocalHDURL = resolveLocalHDURL
        self.prepareHD = prepareHD
    }

    func loadPreview() async {
        currentRequestID += 1
        let requestID = currentRequestID
        activePlaybackRequestToken = nil

        if let localHDURL = resolveLocalHDURL() {
            state = .playingHD(localHDURL)
            isLoadingOverlayVisible = true
            activePlaybackRequestToken = PlaybackRequestToken(requestID: requestID)
            return
        }

        state = .loading
        isLoadingOverlayVisible = true

        let didPrepareHD = await prepareHD()

        guard requestID == currentRequestID else {
            return
        }

        guard didPrepareHD, let localHDURL = resolveLocalHDURL() else {
            state = .failed("HD preview download failed")
            isLoadingOverlayVisible = false
            activePlaybackRequestToken = nil
            return
        }

        state = .playingHD(localHDURL)
        activePlaybackRequestToken = PlaybackRequestToken(requestID: requestID)
    }

    func retry() async {
        await loadPreview()
    }

    func markDisplayReady(for token: PlaybackRequestToken) {
        guard token == activePlaybackRequestToken, case .playingHD = state else {
            return
        }

        isLoadingOverlayVisible = false
    }
}
