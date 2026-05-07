import XCTest
@testable import FluxWallApp

final class HeroCarouselPresentationTests: XCTestCase {
    func testPreviewIndicesKeepCurrentAndAdjacentSlidesWarm() {
        XCTAssertEqual(HeroCarouselPresentation.previewIndices(currentIndex: 2, itemCount: 5), Set([1, 2, 3]))
        XCTAssertEqual(HeroCarouselPresentation.previewIndices(currentIndex: 0, itemCount: 4), Set([0, 1, 3]))
        XCTAssertEqual(HeroCarouselPresentation.previewIndices(currentIndex: 0, itemCount: 1), Set([0]))
    }

    func testThumbnailOverlayClearsForSelectedOrHoveredCards() {
        XCTAssertEqual(HeroCarouselPresentation.thumbnailOverlayOpacity(isSelected: false, isHovered: false), 0.34, accuracy: 0.001)
        XCTAssertEqual(HeroCarouselPresentation.thumbnailOverlayOpacity(isSelected: true, isHovered: false), 0, accuracy: 0.001)
        XCTAssertEqual(HeroCarouselPresentation.thumbnailOverlayOpacity(isSelected: false, isHovered: true), 0, accuracy: 0.001)
    }

    func testHomeHeroUsesLocalScrollGeometryWithoutHorizontalZoom() throws {
        let source = try String(contentsOf: fluxWallControlRootViewSourceURL(), encoding: .utf8)

        XCTAssertTrue(source.contains(".coordinateSpace(name: Self.scrollCoordinateSpaceName)"))
        XCTAssertTrue(source.contains("geo.frame(in: .named(Self.scrollCoordinateSpaceName)).minY"))
        XCTAssertTrue(source.contains("let containerScale = overscroll > 0 ? 1 + (overscroll / 1200) : 1.0"))
        XCTAssertTrue(source.contains(".scaleEffect(containerScale, anchor: .top)"))
        XCTAssertFalse(source.contains("geo.frame(in: .global).minY"))
    }

    func testHeroSlideUsesDedicatedOverlayContentContainer() throws {
        let source = try String(contentsOf: fluxWallControlRootViewSourceURL(), encoding: .utf8)

        XCTAssertTrue(source.contains("HeroCarouselOverlayContent {"))
        XCTAssertTrue(source.contains(".frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)"))
        XCTAssertTrue(source.contains(".padding(.horizontal, 60)"))
        XCTAssertFalse(source.contains(".padding(.leading, 60)"))
    }

    func testHeroAppliesDedicatedBackgroundImageScale() throws {
        let source = try String(contentsOf: fluxWallControlRootViewSourceURL(), encoding: .utf8)

        XCTAssertTrue(source.contains("heroBackgroundScale(isSelected: isSelected, overscroll: overscroll)"))
        XCTAssertTrue(source.contains(".scaleEffect(heroImageScale)"))
        XCTAssertFalse(source.contains(".scaleEffect(x: heroImageScale"))
    }

    private func fluxWallControlRootViewSourceURL() -> URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent("Sources/FluxWallApp/FluxWallControlRootView.swift")
    }
}
