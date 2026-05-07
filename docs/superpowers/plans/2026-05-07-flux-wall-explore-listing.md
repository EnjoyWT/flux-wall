# Flux Wall Explore Listing Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Make `Explore` mirror Wallspace's latest/categories/popular modules, with chevron/category navigation into paginated list pages backed by the live Wallspace listing endpoints.

**Architecture:** Keep `WallspaceExplorePageService` responsible for the top-level `Explore` preview modules, and add a dedicated paginated listing model that uses the live `next_page` / `has_more` contract. On the app side, replace the current selected-category-in-place flow with a list destination state plus a listing store that can load first page, append more pages, and recover from load-more failures without dropping already loaded items.

**Tech Stack:** Swift 6.1, SwiftUI, Foundation, Combine, XCTest.

---

### Task 1: Fix core Explore models and add paginated listing tests

**Files:**
- Modify: `Sources/FluxWallCore/WallspaceExplorePage.swift`
- Modify: `Tests/FluxWallTests/WallspaceExplorePageServiceTests.swift`

- [ ] **Step 1: Write the failing tests**

Add tests that lock in the current upstream Explore contract:

```swift
func testLoadsExploreModulesInLatestCategoriesPopularShape() async throws {
    let service = WallspaceExplorePageService(
        categoriesLoader: FakeWallspaceCategoriesLoader(
            response: WallspaceCategoriesResponse(categories: [
                WallspaceCategory(id: 1, name: "Nature", wallpaperKey: 123, isActive: true),
                WallspaceCategory(id: 3, name: "Anime", wallpaperKey: 456, isActive: true),
                WallspaceCategory(id: 9, name: "Sci-fi", wallpaperKey: 999, isActive: false)
            ])
        ),
        wallpaperLoader: FakeWallspaceWallpaperListingLoader(
            modeResponses: [
                "recent": wallpapersResponse([wallpaperRecord(key: 101, title: "Latest Hero")]),
                "download": wallpapersResponse([wallpaperRecord(key: 202, title: "Popular Hero")])
            ],
            categoryResponses: [:]
        ),
        mediaBaseURL: URL(string: "https://media.example.test/wallpaper")!,
        cacheRoot: try makeCacheRoot()
    )

    let page = try await service.load(forceRefresh: true)

    XCTAssertEqual(page.latest.items.map(\.id), ["101"])
    XCTAssertEqual(page.categories.map(\.name), ["Nature", "Anime"])
    XCTAssertEqual(page.popular.items.map(\.id), ["202"])
}

func testDecodesLivePaginationFields() throws {
    let data = """
    {
      "wallpapers": [],
      "pagination": {
        "page": 1,
        "limit": 8,
        "next_page": 2,
        "has_more": true,
        "mode": "recent",
        "type": null
      }
    }
    """.data(using: .utf8)!

    let response = try JSONDecoder().decode(WallspaceWallpaperFeedResponse.self, from: data)

    XCTAssertEqual(response.pagination?.nextPage, 2)
    XCTAssertEqual(response.pagination?.hasMore, true)
    XCTAssertEqual(response.pagination?.mode, "recent")
}
```

- [ ] **Step 2: Run test to verify it fails**

Run: `swift test --filter WallspaceExplorePageServiceTests`

Expected: FAIL because the existing tests still assert the removed `discover` section and do not yet cover the live pagination fields cleanly.

- [ ] **Step 3: Write minimal implementation**

Update `WallspaceExplorePage` and `WallspaceExplorePageService` so the top-level Explore payload is only:

```swift
public struct WallspaceExplorePage: Equatable, Sendable {
    public let latest: WallspaceWallpaperSection
    public let popular: WallspaceWallpaperSection
    public let categories: [WallspaceCategory]
}
```

Keep the preview requests aligned with Wallspace:

```swift
async let latest = wallpaperLoader.fetchWallpapers(mode: "recent", limit: 8, page: 1, type: nil, forceRefresh: forceRefresh)
async let popular = wallpaperLoader.fetchWallpapers(mode: "download", limit: 8, page: 1, type: nil, forceRefresh: forceRefresh)
```

Retain the live `WallspacePagination` fields:

```swift
case nextPage = "next_page"
case hasMore = "has_more"
case mode
case type
case sortBy = "sort_by"
```

- [ ] **Step 4: Run test to verify it passes**

Run: `swift test --filter WallspaceExplorePageServiceTests`

Expected: PASS

### Task 2: Add a dedicated paginated Explore listing store

**Files:**
- Modify: `Sources/FluxWallApp/FluxWallControlRootView.swift`
- Create: `Tests/FluxWallTests/ExploreListingStoreTests.swift`

- [ ] **Step 1: Write the failing tests**

Add app-side state tests for a single listing store that supports latest, popular, and category targets:

```swift
func testInitialLoadStoresItemsAndNextPage() async throws {
    let service = FakeExploreListingLoader(
        modeResponses: [
            "recent:1": wallpapersResponse(
                [wallpaperRecord(key: 101, title: "One")],
                pagination: WallspacePagination(page: 1, limit: 8, nextPage: 2, hasMore: true, mode: "recent")
            )
        ],
        categoryResponses: [:]
    )
    let store = ExploreListingStore(service: service)

    store.showLatest()
    try await waitUntil { store.items.map(\.id) == ["101"] }

    XCTAssertEqual(store.nextPage, 2)
    XCTAssertEqual(store.hasMore, true)
}

func testLoadMoreAppendsItemsAndKeepsExistingItemsOnFailure() async throws {
    let service = FakeExploreListingLoader(
        modeResponses: [
            "recent:1": wallpapersResponse(
                [wallpaperRecord(key: 101, title: "One")],
                pagination: WallspacePagination(page: 1, limit: 8, nextPage: 2, hasMore: true, mode: "recent")
            )
        ],
        categoryResponses: [:],
        failingModePages: ["recent:2"]
    )
    let store = ExploreListingStore(service: service)

    store.showLatest()
    try await waitUntil { store.items.map(\.id) == ["101"] }
    await store.loadMoreIfNeeded(currentItemID: "101")

    XCTAssertEqual(store.items.map(\.id), ["101"])
    XCTAssertNotNil(store.loadMoreError)
}
```

- [ ] **Step 2: Run test to verify it fails**

Run: `swift test --filter ExploreListingStoreTests`

Expected: FAIL because `ExploreListingStore` and the supporting list-target state do not exist yet.

- [ ] **Step 3: Write minimal implementation**

Add app-side listing state near the existing Explore app stores:

```swift
enum ExploreListTarget: Equatable {
    case latest
    case popular
    case category(WallspaceCategory)
}

@MainActor
final class ExploreListingStore: ObservableObject {
    @Published private(set) var target: ExploreListTarget?
    @Published private(set) var items: [WallspaceWallpaperItem] = []
    @Published private(set) var nextPage: Int?
    @Published private(set) var hasMore = false
    @Published private(set) var isInitialLoading = false
    @Published private(set) var isLoadingMore = false
    @Published private(set) var initialLoadError: String?
    @Published private(set) var loadMoreError: String?
}
```

Implement:

```swift
func showLatest()
func showPopular()
func showCategory(_ category: WallspaceCategory)
func close()
func refresh()
func loadMoreIfNeeded(currentItemID: String) async
func retryLoadMore() async
```

`loadMoreIfNeeded(currentItemID:)` should only request more when:

```swift
guard hasMore, !isLoadingMore, !isInitialLoading, currentItemID == items.last?.id else { return }
```

- [ ] **Step 4: Run test to verify it passes**

Run: `swift test --filter ExploreListingStoreTests`

Expected: PASS

### Task 3: Replace the current in-place category flow with Explore list-page routing

**Files:**
- Modify: `Sources/FluxWallApp/FluxWallControlRootView.swift`

- [ ] **Step 1: Write the failing test**

Extend `ExploreListingStoreTests` with a target-switch test:

```swift
func testSwitchingTargetsResetsItemsBeforeNewResultArrives() async throws {
    let service = FakeExploreListingLoader(
        modeResponses: [
            "recent:1": wallpapersResponse(
                [wallpaperRecord(key: 101, title: "Latest One")],
                pagination: WallspacePagination(page: 1, limit: 8, nextPage: 2, hasMore: true, mode: "recent")
            ),
            "download:1": wallpapersResponse(
                [wallpaperRecord(key: 202, title: "Popular One")],
                pagination: WallspacePagination(page: 1, limit: 8, nextPage: nil, hasMore: false, mode: "download")
            )
        ],
        categoryResponses: [:]
    )
    let store = ExploreListingStore(service: service)

    store.showLatest()
    try await waitUntil { store.items.map(\.id) == ["101"] }
    store.showPopular()

    XCTAssertTrue(store.items.isEmpty || store.items.map(\.id) == ["202"])
}
```

- [ ] **Step 2: Run test to verify it fails**

Run: `swift test --filter ExploreListingStoreTests`

Expected: FAIL until the routing and reset behavior are implemented.

- [ ] **Step 3: Write minimal implementation**

Update the app shell to route Explore into either preview mode or listing mode:

```swift
@StateObject private var exploreListingStore = ExploreListingStore()
```

Pass it into `ExploreWallpaperView`:

```swift
ExploreWallpaperView(
    page: exploreStore.page,
    isLoading: exploreStore.isLoading,
    loadError: exploreStore.loadError,
    retry: { exploreStore.retry(force: true) },
    listingStore: exploreListingStore,
    favoritesStore: favoritesStore,
    openDetail: { detailItem = $0 }
)
```

In `ExploreWallpaperView`, replace the selected-category strip flow with:

```swift
WallpaperSectionRow(
    section: page.latest,
    favoritesStore: favoritesStore,
    openDetail: openDetail,
    action: { listingStore.showLatest() }
)

ExploreCategoryCard(
    category: category,
    action: { listingStore.showCategory(category) }
)

WallpaperSectionRow(
    section: page.popular,
    favoritesStore: favoritesStore,
    openDetail: openDetail,
    action: { listingStore.showPopular() }
)
```

When `listingStore.target != nil`, show a dedicated list page with:

```swift
ExploreListingPage(
    store: listingStore,
    favoritesStore: favoritesStore,
    openDetail: openDetail
)
```

The list page should show a back button, title, grid, bottom loading state, and a `Load More` retry button.

- [ ] **Step 4: Run tests and build**

Run: `swift test --filter ExploreListingStoreTests && swift build`

Expected: PASS and build succeeds.

### Task 4: Full verification on the latest workspace state

**Files:**
- Modify as needed: `Sources/FluxWallApp/FluxWallControlRootView.swift`
- Modify as needed: `Sources/FluxWallCore/WallspaceExplorePage.swift`

- [ ] **Step 1: Run focused tests**

Run: `swift test --filter 'WallspaceExplorePageServiceTests|ExploreListingStoreTests'`

Expected: PASS

- [ ] **Step 2: Run full test suite**

Run: `swift test`

Expected: PASS

- [ ] **Step 3: Run build verification**

Run: `swift build`

Expected: PASS

- [ ] **Step 4: Review scoped diff**

Run: `git diff --stat` and `git diff --check`

Expected: only Explore-related changes plus the plan/spec docs already in progress, and no whitespace errors.
