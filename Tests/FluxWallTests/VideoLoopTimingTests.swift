import AVFoundation
import XCTest
@testable import FluxWallCore

final class VideoLoopTimingTests: XCTestCase {
    func testBoundaryTimeSeeksBeforeEndToAvoidEndState() {
        let duration = CMTime(seconds: 6.0, preferredTimescale: 600)

        let boundary = VideoLoopTiming.boundaryTime(for: duration)

        XCTAssertEqual(boundary.seconds, 5.92, accuracy: 0.001)
    }

    func testBoundaryTimeDoesNotGoNegativeForVeryShortClips() {
        let duration = CMTime(seconds: 0.05, preferredTimescale: 600)

        let boundary = VideoLoopTiming.boundaryTime(for: duration)

        XCTAssertEqual(boundary.seconds, 0.0, accuracy: 0.001)
    }
}
