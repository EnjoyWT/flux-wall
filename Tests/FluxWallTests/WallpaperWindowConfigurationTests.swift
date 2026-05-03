import AppKit
import CoreGraphics
import XCTest
@testable import FluxWallCore

final class WallpaperWindowConfigurationTests: XCTestCase {
    func testUsesDesktopLevelWithStableSpaceBehaviors() {
        XCTAssertEqual(
            WallpaperWindowConfiguration.windowLevel.rawValue,
            Int(CGWindowLevelForKey(.desktopWindow)) + 1
        )
        XCTAssertTrue(WallpaperWindowConfiguration.collectionBehavior.contains(.canJoinAllSpaces))
        XCTAssertTrue(WallpaperWindowConfiguration.collectionBehavior.contains(.stationary))
        XCTAssertTrue(WallpaperWindowConfiguration.collectionBehavior.contains(.ignoresCycle))
        XCTAssertTrue(WallpaperWindowConfiguration.collectionBehavior.contains(.fullScreenAuxiliary))
    }
}
