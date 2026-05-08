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

    func testCarouselThumbnailCardUsesPosterImageView() throws {
        let source = try String(contentsOf: fluxWallControlRootViewSourceURL(), encoding: .utf8)

        XCTAssertTrue(source.contains("PosterImageView(url: item.posterURL)"))
    }

    func testHeroAndDetailUseHighQualityPreviewAndWallpaperButtonUsesMasterURL() throws {
        let source = try String(contentsOf: fluxWallControlRootViewSourceURL(), encoding: .utf8)

        XCTAssertTrue(source.contains("previewURL: item.previewHDURL"))
        XCTAssertTrue(source.contains(".foregroundStyle(item.masterURL == nil ? .white.opacity(0.3) : .white.opacity(0.9))"))
        XCTAssertTrue(source.contains(".disabled(item.masterURL == nil || catalogStore.applyingWallpaperIDs.contains(item.id))"))
    }

    func testPreviewPlaybackWaitsForLocalCacheInsteadOfUsingRemoteVideoURLDirectly() throws {
        let source = try String(contentsOf: fluxWallControlRootViewSourceURL(), encoding: .utf8)

        XCTAssertTrue(source.contains("item.resolvedPlayablePreviewURL(preferHD: prefersHDPreview)"))
        XCTAssertFalse(source.contains("if shouldUsePreview, let url = previewURL ?? item.previewURL"))
    }

    func testDetailViewShowsPosterUntilStrictHDPlaybackStateIsReady() throws {
        let source = try wallpaperDetailViewSource()

        XCTAssertTrue(source.contains("switch previewController.state"))
        XCTAssertTrue(source.contains("case .playingHD(let url):"))
        XCTAssertTrue(source.contains("case .idle, .loading, .failed:"))
        XCTAssertTrue(source.contains("PosterImageView(url: item.resolvedPosterURL())"))
    }

    func testDetailViewUsesStateObjectPreviewControllerAndRetryOverlay() throws {
        let source = try wallpaperDetailViewSource()

        XCTAssertTrue(source.contains("@StateObject private var previewController: WallpaperDetailPreviewController"))
        XCTAssertTrue(source.contains("_previewController = StateObject("))
        XCTAssertTrue(source.contains("prepareHD: { await catalogStore.prefetchDetailAssets(for: item) }"))
        XCTAssertTrue(source.contains("if previewController.isLoadingOverlayVisible"))
        XCTAssertTrue(source.contains("else if case .failed(let message) = previewController.state"))
        XCTAssertTrue(source.contains("Text(message)"))
        XCTAssertTrue(source.contains("Text(\"Retry\")"))
        XCTAssertTrue(source.contains("await previewController.retry()"))
    }

    func testDetailViewAvoidsGenericPreviewFallbackForHDPlayback() throws {
        let source = try wallpaperDetailViewSource()

        XCTAssertTrue(source.contains("case .playingHD(let url):"))
        XCTAssertTrue(source.contains("let playbackToken = previewController.activePlaybackRequestToken"))
        XCTAssertTrue(source.contains("FluxWallPreviewPlayerView(url: url, isPlaying: true)"))
        XCTAssertTrue(source.contains("if let playbackToken {"))
        XCTAssertTrue(source.contains("previewController.markDisplayReady(for: playbackToken)"))
        XCTAssertFalse(source.contains("if let token = previewController.activePlaybackRequestToken"))
        XCTAssertFalse(source.contains("item.resolvedPlayablePreviewURL(preferHD: true)"))
        XCTAssertFalse(source.contains("shouldUsePreview:"))
    }

    func testDetailLoadingOverlayUsesTopAlignedFrameInsteadOfSpacerDrivenLayout() throws {
        let source = try String(contentsOf: fluxWallControlRootViewSourceURL(), encoding: .utf8)

        XCTAssertTrue(source.contains(".frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)"))
        XCTAssertTrue(source.contains(".padding(.top, 96)"))
        XCTAssertFalse(source.contains("Spacer()\n                            .frame(height: 100)"))
    }

    func testDetailActionStatesCoverRemoveDownloadProgressAndCancel() throws {
        let source = try String(contentsOf: fluxWallControlRootViewSourceURL(), encoding: .utf8)

        XCTAssertTrue(source.contains("runtime.currentWallpaperItemID == item.id"))
        XCTAssertTrue(source.contains("Text(\"Remove Wallpaper\")"))
        XCTAssertTrue(source.contains("Text(\"Downloading \\(Int(progress * 100))%\")"))
        XCTAssertTrue(source.contains("Text(\"Cancel Download\")"))
    }

    func testPosterFallbackFillsDetailViewportWhilePreviewHDIsUnavailable() throws {
        let source = try String(contentsOf: fluxWallControlRootViewSourceURL(), encoding: .utf8)

        XCTAssertTrue(source.contains("PosterImageView(url: item.resolvedPosterURL())"))
        XCTAssertTrue(source.contains(".frame(maxWidth: .infinity, maxHeight: .infinity)"))
    }

    func testWallpaperCardFillsAvailableGridColumnWidth() throws {
        let source = try String(contentsOf: fluxWallControlRootViewSourceURL(), encoding: .utf8)

        XCTAssertTrue(source.contains("card\n                    .frame(maxWidth: .infinity)\n                    .aspectRatio(16.0 / 9.0, contentMode: .fit)"))
    }

    func testCategoryCardFillsAvailableGridColumnWidth() throws {
        let source = try String(contentsOf: fluxWallControlRootViewSourceURL(), encoding: .utf8)

        XCTAssertTrue(source.contains(".frame(maxWidth: .infinity)\n        .buttonStyle(.plain)\n        .onHover"))
    }

    func testWallpaperCardUsesPreviewPrefetchCacheFlowInsteadOfWallpaperPreparationService() throws {
        let source = try String(contentsOf: fluxWallCardSourceURL(), encoding: .utf8)

        XCTAssertTrue(source.contains("WallspaceMediaPrefetchService()"))
        XCTAssertTrue(source.contains("await mediaPrefetcher.prefetchPreview(for: item)"))
        XCTAssertTrue(source.contains("item.resolvedPlayablePreviewURL(preferHD: false)"))
        XCTAssertFalse(source.contains("prepareVideo(for: item)"))
    }

    private func fluxWallControlRootViewSourceURL() -> URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent("Sources/FluxWallApp/FluxWallControlRootView.swift")
    }

    private func wallpaperDetailViewSource() throws -> String {
        let source = try String(contentsOf: fluxWallControlRootViewSourceURL(), encoding: .utf8)
        let detailRange = try XCTUnwrap(source.range(of: "private struct WallpaperDetailView: View {"))
        let settingsRange = try XCTUnwrap(source.range(of: "private struct SettingsWallpaperView: View {"))
        return String(source[detailRange.lowerBound..<settingsRange.lowerBound])
    }

    private func fluxWallCardSourceURL() -> URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent("Sources/FluxWallApp/FluxWallCard.swift")
    }
}
