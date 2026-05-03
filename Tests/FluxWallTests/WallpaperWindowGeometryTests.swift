import AppKit
import XCTest
@testable import FluxWallCore

final class WallpaperWindowGeometryTests: XCTestCase {
    func testContentViewFrameUsesLocalWindowCoordinates() {
        let screenFrame = NSRect(x: -1920, y: 120, width: 1920, height: 1080)

        XCTAssertEqual(
            WallpaperWindowGeometry.contentViewFrame(for: screenFrame),
            NSRect(x: 0, y: 0, width: 1920, height: 1080)
        )
    }
}
