import XCTest

final class FluxWallControlLayoutTests: XCTestCase {
    func testTopNavigationUsesHomeExploreLibraryTabs() throws {
        let source = try String(contentsOf: fluxWallControlRootViewSourceURL(), encoding: .utf8)

        XCTAssertTrue(source.contains("case explore"))
        XCTAssertTrue(source.contains("case .home: \"Home\""))
        XCTAssertTrue(source.contains("case .explore: \"Explore\""))
        XCTAssertTrue(source.contains("case .library: \"Library\""))
        XCTAssertTrue(source.contains("ForEach(FluxWallBrowserSection.topNavigationItems)"))
    }

    func testHomePlacesEditorsPickBeforeLatestCollection() throws {
        let source = try String(contentsOf: fluxWallControlRootViewSourceURL(), encoding: .utf8)
        let editorsPickRange = try XCTUnwrap(source.range(of: "section: catalog.editorsPick"))
        let trendingRange = try XCTUnwrap(source.range(of: "section: catalog.trending"))

        XCTAssertLessThan(editorsPickRange.lowerBound, trendingRange.lowerBound)
    }

    func testHeroOverlayUsesWallspaceStyleCopy() throws {
        let source = try String(contentsOf: fluxWallControlRootViewSourceURL(), encoding: .utf8)

        XCTAssertTrue(source.contains("Text(\"FEATURED\")"))
        XCTAssertTrue(source.contains("Text(\"View Wallpaper\")"))
        XCTAssertTrue(source.contains("Image(systemName: \"arrow.up.right\")"))
        XCTAssertTrue(source.contains("HeroCarouselMetadataRow(item: item)"))
        XCTAssertFalse(source.contains("Text(\"By \\(creator)\")"))
    }

    func testExploreListingBackButtonMatchesDetailStyle() throws {
        let source = try String(contentsOf: fluxWallControlRootViewSourceURL(), encoding: .utf8)

        XCTAssertTrue(source.contains("IconButton(systemName: \"chevron.left\", action: onBack)"))
        XCTAssertFalse(source.contains("Text(\"Back to Explore\")"))
    }

    func testCarouselThumbnailCardUsesVideoThumbnailView() throws {
        let source = try String(contentsOf: fluxWallControlRootViewSourceURL(), encoding: .utf8)

        XCTAssertTrue(source.contains("VideoThumbnailView(item: item)"))
    }

    private func fluxWallControlRootViewSourceURL() -> URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent("Sources/FluxWallApp/FluxWallControlRootView.swift")
    }
}
