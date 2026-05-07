import XCTest
@testable import FluxWallApp
@testable import FluxWallCore

@MainActor
final class ExploreListingStoreTests: XCTestCase {
    func testShowTargetLoadsInitialPageAndPaginationState() async throws {
        let loader = FakeExploreListingLoader(pages: [
            pageKey(.latest, 1): .success(
                WallspaceExploreListingPage(
                    title: "Latest Wallpapers",
                    subtitle: "Fresh drops from the latest community uploads",
                    items: [wallpaperItem(id: "101", title: "One")],
                    pagination: WallspacePagination(page: 1, limit: 8, nextPage: 2, hasMore: true, mode: "recent")
                )
            )
        ])
        let store = ExploreListingStore(loader: loader)

        store.show(.latest)
        try await waitUntil { store.items.map(\.id) == ["101"] }

        XCTAssertEqual(store.title, "Latest Wallpapers")
        XCTAssertEqual(store.items.map(\.id), ["101"])
        XCTAssertEqual(store.nextPage, 2)
        XCTAssertEqual(store.hasMore, true)
        XCTAssertNil(store.initialLoadError)
    }

    func testLoadMoreAppendsItems() async throws {
        let loader = FakeExploreListingLoader(pages: [
            pageKey(.latest, 1): .success(
                WallspaceExploreListingPage(
                    title: "Latest Wallpapers",
                    subtitle: nil,
                    items: [wallpaperItem(id: "101", title: "One")],
                    pagination: WallspacePagination(page: 1, limit: 8, nextPage: 2, hasMore: true, mode: "recent")
                )
            ),
            pageKey(.latest, 2): .success(
                WallspaceExploreListingPage(
                    title: "Latest Wallpapers",
                    subtitle: nil,
                    items: [wallpaperItem(id: "202", title: "Two")],
                    pagination: WallspacePagination(page: 2, limit: 8, nextPage: nil, hasMore: false, mode: "recent")
                )
            )
        ])
        let store = ExploreListingStore(loader: loader)

        store.show(.latest)
        try await waitUntil { store.items.map(\.id) == ["101"] }
        await store.loadMoreIfNeeded(currentItemID: "101")

        XCTAssertEqual(store.items.map(\.id), ["101", "202"])
        XCTAssertEqual(store.hasMore, false)
        XCTAssertNil(store.loadMoreError)
    }

    func testLoadMoreFailureKeepsExistingItemsAndRetrySucceeds() async throws {
        let loader = FakeExploreListingLoader(pages: [
            pageKey(.latest, 1): .success(
                WallspaceExploreListingPage(
                    title: "Latest Wallpapers",
                    subtitle: nil,
                    items: [wallpaperItem(id: "101", title: "One")],
                    pagination: WallspacePagination(page: 1, limit: 8, nextPage: 2, hasMore: true, mode: "recent")
                )
            ),
            pageKey(.latest, 2): .failure(FakeError.network)
        ])
        let store = ExploreListingStore(loader: loader)

        store.show(.latest)
        try await waitUntil { store.items.map(\.id) == ["101"] }
        await store.loadMoreIfNeeded(currentItemID: "101")

        XCTAssertEqual(store.items.map(\.id), ["101"])
        XCTAssertNotNil(store.loadMoreError)

        loader.pages[pageKey(.latest, 2)] = .success(
            WallspaceExploreListingPage(
                title: "Latest Wallpapers",
                subtitle: nil,
                items: [wallpaperItem(id: "202", title: "Two")],
                pagination: WallspacePagination(page: 2, limit: 8, nextPage: nil, hasMore: false, mode: "recent")
            )
        )

        await store.retryLoadMore()

        XCTAssertEqual(store.items.map(\.id), ["101", "202"])
        XCTAssertNil(store.loadMoreError)
    }

    func testSwitchingTargetsResetsItemsAndUsesLatestResultOnly() async throws {
        let loader = FakeExploreListingLoader(pages: [
            pageKey(.latest, 1): .success(
                WallspaceExploreListingPage(
                    title: "Latest Wallpapers",
                    subtitle: nil,
                    items: [wallpaperItem(id: "101", title: "Latest One")],
                    pagination: WallspacePagination(page: 1, limit: 8, nextPage: 2, hasMore: true, mode: "recent")
                )
            ),
            pageKey(.popular, 1): .success(
                WallspaceExploreListingPage(
                    title: "Most Popular Wallpapers",
                    subtitle: nil,
                    items: [wallpaperItem(id: "202", title: "Popular One")],
                    pagination: WallspacePagination(page: 1, limit: 8, nextPage: nil, hasMore: false, mode: "download")
                )
            )
        ])
        let store = ExploreListingStore(loader: loader)

        store.show(.latest)
        try await waitUntil { store.items.map(\.id) == ["101"] }
        store.show(.popular)
        try await waitUntil { store.items.map(\.id) == ["202"] }

        XCTAssertEqual(store.target, .popular)
        XCTAssertEqual(store.items.map(\.id), ["202"])
        XCTAssertEqual(store.title, "Most Popular Wallpapers")
    }

    private func waitUntil(
        timeoutMS: UInt64 = 500,
        file: StaticString = #filePath,
        line: UInt = #line,
        condition: @escaping @MainActor () -> Bool
    ) async throws {
        let iterations = Int(timeoutMS / 10)
        for _ in 0 ..< iterations {
            if condition() {
                return
            }
            try await Task.sleep(for: .milliseconds(10))
        }
        XCTFail("Condition not met within timeout", file: file, line: line)
    }

    private func wallpaperItem(id: String, title: String) -> WallspaceWallpaperItem {
        WallspaceWallpaperItem(id: id, title: title)
    }

    private func pageKey(_ target: WallspaceExploreListingTarget, _ page: Int) -> String {
        "\(target.cacheKey):\(page)"
    }
}

@MainActor
private final class FakeExploreListingLoader: WallspaceExploreListingLoading {
    var pages: [String: Result<WallspaceExploreListingPage, Error>]

    init(pages: [String: Result<WallspaceExploreListingPage, Error>]) {
        self.pages = pages
    }

    func loadPage(for target: WallspaceExploreListingTarget, page: Int, forceRefresh: Bool) async throws -> WallspaceExploreListingPage {
        let key = "\(target.cacheKey):\(page)"
        guard let result = pages[key] else {
            return WallspaceExploreListingPage(title: "Empty", subtitle: nil, items: [], pagination: nil)
        }
        return try result.get()
    }
}

private enum FakeError: LocalizedError {
    case network

    var errorDescription: String? {
        switch self {
        case .network:
            "network"
        }
    }
}
