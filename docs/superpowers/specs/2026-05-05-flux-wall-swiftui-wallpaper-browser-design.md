# Flux Wall SwiftUI Wallpaper Browser Design

## Goal

Replace the current AppKit control center with a simpler SwiftUI wallpaper browser while preserving the existing desktop video wallpaper engine. SwiftUI owns discovery, preview, favorites, and settings interactions. `FluxWallCore` remains responsible for applying a selected local MP4 as the actual desktop wallpaper.

## Product Model

The app has three primary surfaces:

- `Home`: browse wallpaper recommendations from the local Wallspace cache.
- `Library`: show only wallpapers the user has favorited.
- `Settings`: show source/cache status and app startup controls.

There is no Lock page in this version.

`WallpaperDetailView` is a shared detail and preview surface used by both Home and Library. Opening a detail page never applies the wallpaper by itself. The wallpaper is applied only when the user clicks `Set as Wallpaper`.

## Local Data Source

For this version, Flux Wall uses `/Users/sh/Library/Caches/Wallspace` as a local stand-in for the future remote service.

Expected cache layout:

- `api_cache.json`: cached API responses with wallpaper metadata.
- `images/posters`: cached poster images used for Home and Library cards.
- `images/thumbnails`: optional smaller cached images.
- `videos/preview`: cached lower-resolution preview videos.
- `videos/previewhd`: cached higher-resolution preview videos.

Home reads the cached `get-home-page` response from `api_cache.json` and uses its `hero_carousel`, `trending`, and `editors_pick` sections. If the API cache is unavailable or malformed, the app falls back to locally discovered MP4 files so the control center remains usable.

## Wallpaper Data Model

SwiftUI uses a lightweight `WallpaperItem` model:

- `id`: string form of the wallpaper key.
- `title`
- `creator`
- `downloads`
- `likes`
- `resolutionWidth`
- `resolutionHeight`
- `fileSize`
- `durationSeconds`
- `isPro`
- `posterURL`
- `previewURL`
- `previewHDURL`

The cache metadata key maps directly to video files such as `videos/previewhd/{key}.mp4` and `videos/preview/{key}.mp4`.

Poster images may not always be named by wallpaper key in the current cache. The poster resolver therefore uses this order:

1. Exact keyed poster or thumbnail if available.
2. Stable fallback poster chosen from the cached poster image pool.
3. Generated fallback artwork if no cached image can be loaded.

This keeps the UI aligned with Wallspace's image-first browsing behavior without blocking on incomplete local cache metadata.

## Home

Home is a discovery surface. It shows:

- A featured carousel from `hero_carousel`.
- Secondary sections from `trending` and `editors_pick`.
- Poster-image cards, not first-frame video thumbnails.
- Favorite buttons on cards.

The active featured carousel item automatically loops its preview video when a cached preview file is available. Non-active cards display only their poster images. Clicking any wallpaper opens `WallpaperDetailView`.

Favoriting a Home card immediately adds it to Library and persists that favorite locally.

## Library

Library is the user's saved collection, not the full local MP4 list. It shows only favorited wallpaper keys.

Library displays:

- A title and saved count.
- Saved wallpaper cards/list rows using poster images.
- Basic metadata such as resolution, file size, duration, and pro status when available.
- An empty state when there are no saved wallpapers.

Clicking a saved wallpaper opens the shared detail page.

Favorites persist across app launches using `UserDefaults`. The stored value is a list of wallpaper ids. The visible Library data is reconstructed by joining those ids with the current catalog from the local Wallspace cache.

## Wallpaper Detail

`WallpaperDetailView` is shared by Home and Library.

It shows:

- A large looping video preview when a local preview file exists.
- The poster image while preview media is unavailable.
- Back navigation.
- Title and metadata.
- Favorite toggle.
- `Set as Wallpaper` primary action.

Preview preparation is modeled as `prepareForPreview(item)`. In the local-cache version this resolves an existing local MP4. In the future remote version, the same method will download the remote video into the cache and then return the local file URL.

Clicking `Set as Wallpaper` only succeeds when a local MP4 preview or HD file exists. It calls `FluxWallRuntime.selectVideo(_:)` with that local file URL and leaves the existing `WallpaperEngine` behavior unchanged.

## Settings

Settings remains compact:

- Current source path: `/Users/sh/Library/Caches/Wallspace`.
- Video cache counts.
- Poster cache counts.
- Start on Login toggle backed by `FluxWallRuntime`.
- Rescan/reload controls.
- Last runtime error, if any.

## Architecture

`FluxWallApp` keeps the status item and app lifecycle in AppKit. The control window becomes an `NSWindowController` hosting SwiftUI through `NSHostingController`.

New app-side units:

- `FluxWallControlWindowController`: creates the window and hosts SwiftUI.
- `FluxWallControlRootView`: top-level SwiftUI shell with Home, Library, and Settings navigation.
- `WallpaperCatalogStore`: observable store that loads cached metadata, resolves images/videos, and exposes home sections.
- `FavoriteWallpaperStore`: persists favorite ids through `UserDefaults`.
- `WallpaperPreviewPlayerView`: SwiftUI bridge for an `AVPlayerLayer` preview.
- `WallpaperDetailView`: shared preview and action surface.

`FluxWallCore` stays focused on wallpaper application, playback control, video scanning, and login-item state. The SwiftUI browser can call existing runtime methods, but it does not move wallpaper window logic into the UI layer.

## State Flow

1. App launches and starts `FluxWallRuntime` as it does today.
2. The SwiftUI control window loads `WallpaperCatalogStore`.
3. Home reads local cached sections from `api_cache.json`.
4. Active Home carousel item resolves a preview video and loops it in the UI only.
5. User favorites an item; `FavoriteWallpaperStore` persists the id.
6. Library shows favorited items by joining favorite ids with the catalog.
7. User opens detail from Home or Library.
8. Detail resolves or prepares the preview file and loops it.
9. User clicks `Set as Wallpaper`; runtime applies the selected local MP4 to the desktop wallpaper engine.

## Error Handling

- Missing `api_cache.json`: fall back to local MP4 discovery.
- Missing poster: use a stable cached poster fallback, then generated artwork.
- Missing preview video: show poster and disable `Set as Wallpaper` until a local file is available.
- Malformed cached response: skip the bad section and keep any valid sections.
- Favorite id missing from the current catalog: keep the id persisted, but hide it until metadata is available again.

## Testing

Add focused tests for data and state behavior:

- Decode the Wallspace-style cached home response from base64 `api_cache.json` entries.
- Build home sections from cached metadata.
- Resolve preview video candidates in `previewhd` before `preview`.
- Persist and reload favorites.
- Ensure Library includes only favorited ids.

Existing `FluxWallCore` tests continue to cover wallpaper engine behavior. SwiftUI visual behavior should be manually verified by running the app and checking Home, Library, detail preview, favorite persistence, and `Set as Wallpaper`.

## Out Of Scope

- Real remote API calls.
- Real video downloading from the network.
- Premium purchase flow.
- Playlist creation.
- Lock-screen wallpaper integration.
- Replacing the desktop wallpaper engine.
