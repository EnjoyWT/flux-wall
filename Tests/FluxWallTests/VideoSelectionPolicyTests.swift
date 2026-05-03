import XCTest
@testable import FluxWallCore

final class VideoSelectionPolicyTests: XCTestCase {
    func testStartsFirstVideoWhenCurrentSelectionDisappears() {
        let first = URL(fileURLWithPath: "/tmp/first.mp4")
        let missing = URL(fileURLWithPath: "/tmp/missing.mp4")

        let result = VideoSelectionPolicy.reconcile(
            videos: [first],
            currentSelection: missing,
            forceStart: false
        )

        XCTAssertEqual(result.selection, first)
        XCTAssertTrue(result.shouldStart)
    }

    func testKeepsValidSelectionWithoutRestartWhenNotForced() {
        let first = URL(fileURLWithPath: "/tmp/first.mp4")

        let result = VideoSelectionPolicy.reconcile(
            videos: [first],
            currentSelection: first,
            forceStart: false
        )

        XCTAssertEqual(result.selection, first)
        XCTAssertFalse(result.shouldStart)
    }
}
