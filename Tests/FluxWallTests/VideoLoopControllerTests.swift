import AVFoundation
import XCTest
@testable import FluxWallCore

@MainActor
final class VideoLoopControllerTests: XCTestCase {
    func testConfiguresLayerAndMutedLoopingPlayer() {
        let first = URL(fileURLWithPath: "/tmp/first.mp4")
        let second = URL(fileURLWithPath: "/tmp/second.mp4")

        let controller = VideoLoopController(videoURL: first)

        XCTAssertEqual(controller.layer.videoGravity, .resizeAspectFill)
        XCTAssertTrue(controller.player.isMuted)
        XCTAssertEqual(controller.currentVideoURL, first)

        controller.replaceVideo(with: second)

        XCTAssertEqual(controller.currentVideoURL, second)
        XCTAssertTrue(controller.player.isMuted)
    }

    func testTracksRequestedPlaybackStateSeparatelyFromPlayerRate() {
        let controller = VideoLoopController(videoURL: URL(fileURLWithPath: "/tmp/first.mp4"))

        XCTAssertFalse(controller.isPlaybackRequested)

        controller.play()
        XCTAssertTrue(controller.isPlaybackRequested)

        controller.pause()
        XCTAssertFalse(controller.isPlaybackRequested)
    }

    func testInstallsPreEndBoundaryObserverAfterLoadingLocalVideoDuration() async throws {
        guard let videoURL = VideoLibrary.videoFiles().first else {
            throw XCTSkip("Wallspace previewhd cache is not available on this machine")
        }

        let controller = VideoLoopController(videoURL: videoURL)

        for _ in 0..<20 {
            if controller.hasPreEndBoundaryObserver {
                return
            }
            try await Task.sleep(nanoseconds: 100_000_000)
        }

        XCTAssertTrue(controller.hasPreEndBoundaryObserver)
    }
}
