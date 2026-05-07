# Flux Wall Wallspace Explore Listing Design

## Goal

Add a Wallspace-style `Explore` surface that mirrors the upstream module structure and opens dedicated paginated list pages for full browsing.

This version must support:

- `Latest Wallpapers` in `Explore` with 8 items.
- `Categories` in `Explore` as category cards.
- `Most Popular Wallpapers` in `Explore` with 8 items.
- Tapping the chevron on `Latest Wallpapers` or `Most Popular Wallpapers` to open a dedicated list page.
- Tapping a category card to open a dedicated category list page.
- Pagination with automatic load-on-scroll and a bottom `Load More` retry path when automatic loading fails.

## Product Model

The `Explore` browsing experience has two layers:

- `Preview surfaces`: fixed-size modules in `Explore`.
- `Listing surfaces`: dedicated full-list pages for latest, popular, and category browsing.

`Explore` remains a browse surface. It does not expand a module in place. Full browsing always happens in a separate list page.

`Home` is out of scope for this change and should not be restructured as part of this work.

The three list targets are:

- `latest`
- `popular`
- `category(id: Int, name: String)`

`WallpaperDetailView` remains the shared detail surface for all wallpaper cards. Opening detail does not change in this design.

## API Reuse

This feature should reuse the live Wallspace endpoints directly instead of inventing a Flux Wall-specific listing API.

Required endpoint mapping:

- Explore latest module: `get-wallpapers?mode=recent&limit=8&page=1`
- Explore categories module: `get-categories`
- Explore popular module: `get-wallpapers?mode=download&limit=8&page=1`
- Latest list page: `get-wallpapers?mode=recent&limit=8&page={n}`
- Popular list page: `get-wallpapers?mode=download&limit=8&page={n}`
- Category list page: `get-wallpapers-by-category?category={id}&limit=8&page={n}&sort_by=latest`

`get-home-page` is not used for this feature. This work should copy the upstream `Explore` behavior directly from the listing and category endpoints.

## Pagination Contract

Flux Wall should follow the live Wallspace pagination contract exactly.

The listing endpoints currently return fields like:

- `page`
- `limit`
- `next_page`
- `has_more`
- `mode`
- `type`
- `sort_by`

The implementation must use `next_page` and `has_more` as the authoritative pagination controls.

It must not rely on `total_pages` or `total` to decide whether more data exists.

## UI Behavior

### Explore

`Explore` shows three modules in this order:

1. `Latest Wallpapers`
2. `Categories`
3. `Most Popular Wallpapers`

`Latest Wallpapers`:

- Loads 8 recent wallpapers.
- Shows a title, subtitle, and a right-side chevron button.
- Clicking the title area or chevron opens the latest list page.

`Categories`:

- Loads the category list.
- Shows category poster cards using `wallpaper_key` as the preview poster source.
- Clicking a category card opens that category list page.

`Most Popular Wallpapers`:

- Loads 8 popular wallpapers.
- Shows a title, subtitle, and a right-side chevron button.
- Clicking the title area or chevron opens the popular list page.

`Explore` preview modules never paginate in place.

### Listing Page

Each listing page shows:

- Back navigation.
- A page title.
- Optional subtitle.
- A wallpaper grid.
- A bottom loading or retry area.

List page titles:

- `Latest Wallpapers`
- `Most Popular Wallpapers`
- Category name for category pages

The listing page owns its own state and always performs its own first-page request after navigation. It does not inherit the `Explore` preview data as its first page.

This intentionally trades one extra request for a simpler state model and cleaner testability.

## Loading Behavior

Each listing page uses the same pagination behavior:

1. Load page 1 when the page opens.
2. When the user scrolls near the end and `has_more == true`, automatically request the next page.
3. If the automatic next-page request fails, keep the already loaded items and show an inline error with `Load More`.
4. When the user taps `Load More`, retry the failed page.
5. When `has_more == false`, show an end-of-list footer and stop loading more pages.

Repeated scroll events must not start duplicate next-page requests.

## State Model

`Explore` preview modules and list pages should not share mutable pagination state.

Recommended split:

- A preview-loading surface for Explore.
- A dedicated paginated listing state object for full lists.

The paginated list state should track:

- `items`
- `nextPage`
- `hasMore`
- `isInitialLoading`
- `isLoadingMore`
- `initialLoadError`
- `loadMoreError`

It should expose operations equivalent to:

- `loadInitial(target)`
- `loadNextPageIfNeeded(currentItem)`
- `retryLoadMore()`
- `refresh()`

Changing from one list target to another must reset listing state cleanly.

## Core Data Types

`WallspacePagination` in `FluxWallCore` needs to match the live API more closely.

It should at minimum add:

- `nextPage`
- `hasMore`
- `mode`
- `type`
- `sortBy`

`WallspaceWallpaperSection` should remain a static preview-section model.

Do not overload `WallspaceWallpaperSection` with pagination state. A separate listing-specific state type should represent the full paginated page state.

This keeps the meaning of existing section models stable:

- `section` = a fixed preview module
- `listing` = a paginated list experience

## Architecture

Recommended responsibilities:

- `WallspaceAPIService`: keep request construction and response decoding for preview and listing endpoints.
- Explore preview service/store: load `latest`, `popular`, and `categories` preview modules.
- Paginated list store: manage page-by-page loading for a single list target.
- List page view: render one list target using the shared paginated store behavior.
- Existing detail flow: unchanged.

The app routing layer should add a list-destination state that can represent:

- latest list
- popular list
- category list

That destination should sit beside the existing section navigation rather than replacing it.

## Error Handling

Explore preview and listing failures should be separated.

Explore preview errors:

- If latest preview fails, show the latest module error state without breaking popular or categories.
- If popular preview fails, show the popular module error state without breaking latest or categories.
- If categories fail, show a categories error state without blocking the other modules.

Listing errors:

- If page 1 fails, show a full-page initial-load error with retry.
- If a later page fails, keep the existing items visible and show a bottom retry affordance.
- If a target changes while a request is in flight, stale results must not overwrite the new target state.

## Testing

Add tests before implementation changes.

Core tests should cover:

- Decoding live pagination fields including `next_page` and `has_more`.
- Loading the first page for `latest`.
- Loading the first page for `popular`.
- Loading the first page for a category target.
- Appending page 2 items onto existing page 1 items.
- Refusing duplicate concurrent next-page loads.
- Stopping requests when `has_more == false`.
- Preserving already loaded items when a later page fails.
- Retrying the failed later page successfully.

App-side state tests should cover:

- Initial loading state transitions.
- Load-more state transitions.
- Target switching without stale overwrite.
- Distinct handling of `initialLoadError` and `loadMoreError`.

Existing preview tests should be updated so they no longer assume old section sizes or old static-listing behavior where that behavior is being replaced.

## Out Of Scope

- Home page redesign.
- Search.
- Tabbed multi-list browser in a single page.
- In-place Explore expansion.
- Premium purchase flow.
- Account sync.
- Changes to wallpaper application behavior.
