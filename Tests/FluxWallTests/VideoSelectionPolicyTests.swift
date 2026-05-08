import XCTest
@testable import FluxWallCore

final class VideoSelectionPolicyTests: XCTestCase {
    func testDoesNotSelectFirstVideoWhenThereIsNoCurrentSelection() {
        let first = URL(fileURLWithPath: "/tmp/first.mp4")

        let result = VideoSelectionPolicy.reconcile(
            videos: [first],
            currentSelection: nil,
            forceStart: true
        )

        XCTAssertNil(result.selection)
        XCTAssertFalse(result.shouldStart)
    }

    func testClearsMissingSelectionInsteadOfFallingBackToFirstVideo() {
        let first = URL(fileURLWithPath: "/tmp/first.mp4")
        let missing = URL(fileURLWithPath: "/tmp/missing.mp4")

        let result = VideoSelectionPolicy.reconcile(
            videos: [first],
            currentSelection: missing,
            forceStart: false
        )

        XCTAssertNil(result.selection)
        XCTAssertFalse(result.shouldStart)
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
