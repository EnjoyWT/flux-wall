import XCTest
@testable import FluxWallCore

@MainActor
final class FavoriteWallpaperStoreTests: XCTestCase {
    func testTogglePersistsFavoriteIDsInInsertionOrder() {
        let defaults = makeDefaults()
        let store = FavoriteWallpaperStore(defaults: defaults, key: "favorites")

        store.toggle("111")
        store.toggle("222")

        XCTAssertEqual(store.favoriteIDs, ["111", "222"])

        let reloaded = FavoriteWallpaperStore(defaults: defaults, key: "favorites")
        XCTAssertEqual(reloaded.favoriteIDs, ["111", "222"])

        reloaded.toggle("111")
        XCTAssertEqual(reloaded.favoriteIDs, ["222"])
        XCTAssertEqual(defaults.stringArray(forKey: "favorites"), ["222"])
    }

    func testFavoriteItemsAreFilteredFromCatalogInFavoriteOrder() {
        let defaults = makeDefaults()
        let store = FavoriteWallpaperStore(defaults: defaults, key: "favorites")
        store.toggle("second")
        store.toggle("missing")
        store.toggle("first")
        let catalog = WallspaceWallpaperCatalog(
            cacheRoot: URL(fileURLWithPath: "/tmp/cache"),
            heroCarousel: WallspaceWallpaperSection(
                title: "Featured",
                items: [
                    WallspaceWallpaperItem(id: "first", title: "First"),
                    WallspaceWallpaperItem(id: "second", title: "Second")
                ]
            ),
            trending: WallspaceWallpaperSection(title: "Trending", items: []),
            editorsPick: WallspaceWallpaperSection(title: "Editors", items: []),
            custom: WallspaceWallpaperSection(title: "Custom", items: [])
        )

        let items = store.favoriteItems(from: catalog)

        XCTAssertEqual(items.map(\.id), ["second", "first"])
    }

    private func makeDefaults() -> UserDefaults {
        let suiteName = "FavoriteWallpaperStoreTests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defaults.removePersistentDomain(forName: suiteName)
        addTeardownBlock {
            defaults.removePersistentDomain(forName: suiteName)
        }
        return defaults
    }
}
