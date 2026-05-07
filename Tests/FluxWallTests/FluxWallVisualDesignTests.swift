import XCTest
@testable import FluxWallCore

final class FluxWallVisualDesignTests: XCTestCase {
    func testImmersiveWindowUsesHeroScaleLayout() {
        XCTAssertEqual(FluxWallVisualDesign.windowSize.width, 1400, accuracy: 0.001)
        XCTAssertEqual(FluxWallVisualDesign.windowSize.height, 946, accuracy: 0.001)
        XCTAssertEqual(FluxWallVisualDesign.heroAspectRatio, 16.0 / 9.0, accuracy: 0.001)
    }

    func testControlsUseFloatingPillGeometry() {
        XCTAssertEqual(FluxWallVisualDesign.topNavigationHeight, 58)
        XCTAssertEqual(FluxWallVisualDesign.circleControlSize, 58)
        XCTAssertEqual(FluxWallVisualDesign.thumbnailCornerRadius, 18)
    }

    func testArtworkCacheUsesBoundedPreviewSize() {
        XCTAssertLessThanOrEqual(FluxWallVisualDesign.artworkMaximumSize.width, 1280)
        XCTAssertLessThanOrEqual(FluxWallVisualDesign.artworkMaximumSize.height, 720)
    }

    func testWallpaperSectionCardsUseStableVisualBounds() {
        XCTAssertEqual(FluxWallVisualDesign.wallpaperSectionCardSize.width, 360)
        XCTAssertEqual(FluxWallVisualDesign.wallpaperSectionCardSize.height, 202.5, accuracy: 0.001)
        XCTAssertGreaterThanOrEqual(FluxWallVisualDesign.wallpaperSectionCardSpacing, 40)
    }
}
