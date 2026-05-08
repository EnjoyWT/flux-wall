# Flux Wall True HD Detail Preview Design

## Goal

Make the wallpaper detail page enforce a strict HD-only preview policy.

If `/Users/sh/Library/Caches/FluxWall/videos/previewhd/{id}.mp4` exists, detail should play that local HD file only.

If the local HD file does not exist, detail should:

- show the poster image immediately
- show a loading overlay while HD is downloading
- keep the loading overlay visible until the HD player is actually ready to display
- never fall back to `videos/preview`, `videos/{id}.mp4`, or any remote preview URL

If the HD download fails, detail should remain on the poster image, show an inline error state, and offer a `Retry` action.

## Current Problems

The current implementation only partially matches the intended behavior:

- detail starts a HD prefetch when `previewhd` is missing
- the prefetcher now stores HD videos in `videos/previewhd`, which is correct
- detail still enables preview playback after a failed HD fetch
- the preview resolver can still fall back to non-HD local preview files
- there is no user-visible inline retry state for HD download failure
- the loading overlay is dismissed on `AVPlayerItem.status == .readyToPlay`, which is earlier than confirmed display readiness

## Product Behavior

### Entry

When the user opens `WallpaperDetailView`:

1. Resolve local poster image as usual.
2. Check only `item.localPreviewHDURL`.
3. If local HD exists, prepare the HD player immediately.
4. If local HD does not exist, start a HD download and show the loading overlay above the poster.

### Success

On successful HD download:

1. Re-resolve `item.localPreviewHDURL`.
2. Mount the player with that local file only.
3. Keep the loading overlay visible until the player signals first-frame display readiness.
4. Hide the overlay and transition to looping HD playback.

### Failure

If HD download fails or the file still does not exist after the prefetch attempt:

- keep showing the poster image
- replace the loading state with an inline error overlay
- show a concise error message such as `HD preview download failed`
- show a `Retry` button in the same overlay

`Retry` restarts the HD download flow and returns the UI to the loading state.

There is no automatic downgrade to standard preview.

## View State Model

Replace the current detail booleans with a single preview state owned by `WallpaperDetailView`.

Recommended shape:

```swift
private enum DetailPreviewState: Equatable {
    case poster
    case loadingHD
    case playingHD(URL)
    case failed(message: String)
}
```

This state drives all visual behavior:

- `poster`: poster only, no overlay
- `loadingHD`: poster plus loading overlay
- `playingHD(url)`: HD player mounted for the given local file; loading may remain visible until player display readiness callback arrives
- `failed(message)`: poster plus error overlay and retry button

An additional small flag is acceptable only if needed to distinguish `playingHD but still covered by loading overlay` from `playingHD and visible`, but the implementation should keep the public view logic centered on the single state machine above rather than multiple loosely coupled booleans.

## Playback Rules

The detail page must stop using the generic preview fallback resolver for primary playback.

Current helper behavior is still valid for non-detail surfaces such as cards or other preview contexts, but detail must use a strict local HD source.

Rules:

- detail playback source must be `item.localPreviewHDURL` only
- detail must not use `resolvedPlayablePreviewURL(preferHD: true)` for playback selection
- detail must not pass a remote URL into `FluxWallPreviewPlayerView`
- detail must not fall back to `preview`, `videosRoot`, or poster-plus-standard-preview combinations

The poster remains the only visual fallback.

## Download Flow

`WallpaperCatalogStore.prefetchDetailAssets(for:)` is the current integration point and can remain the entry for this feature.

For this design, detail needs a result-aware HD preparation flow:

- success: local HD file exists after the prefetch attempt
- failure: local HD file still does not exist, or download throws/fails

The implementation may satisfy this in either of two ways:

1. return a boolean or result enum from `prefetchDetailAssets(for:)`
2. keep `prefetchDetailAssets(for:)` as-is and let detail re-check `item.localPreviewHDURL` after awaiting it

Option 1 is preferred because it makes the detail state transition explicit and testable.

Poster prefetch can remain opportunistic, but the critical path for detail is the HD video fetch result.

## Display Readiness

The loading overlay should no longer be dismissed from `AVPlayerItem.status == .readyToPlay` alone.

Preferred rule:

- keep observing readiness until the underlying `AVPlayerLayer` reports `isReadyForDisplay == true`

This is closer to the user-visible requirement that every visible frame on detail is already HD.

If the player bridge needs both signals, use them in this order:

1. item becomes playable
2. layer becomes ready for display
3. then fire the callback that dismisses the loading overlay

The callback exposed to detail should represent display readiness, not decode readiness.

## UI Structure

`WallpaperDetailView` should render three layered surfaces:

1. background poster or HD player
2. transient overlay state (`loadingHD` or `failed`)
3. persistent detail chrome such as back button, metadata, and actions

Loading overlay:

- progress indicator
- `Preparing high-quality preview...`

Failure overlay:

- error text
- `Retry` button

The failure overlay should visually match the existing detail overlay language and remain centered near the top third of the page, not at the bottom action bar.

## Testing

Add tests that protect behavior, not just source strings.

Minimum coverage:

1. detail never resolves standard preview when HD is unavailable
2. failed HD preparation leaves detail on poster state
3. failed HD preparation exposes retry state
4. retry re-enters loading and re-attempts HD prefetch
5. successful HD preparation waits for display-ready callback before dismissing loading
6. HD prefetch still stores files in `videos/previewhd/{id}.mp4`

If current view tests remain string-based, add focused unit coverage around the new state transitions so the strict HD policy is not enforced only by source-text assertions.

## Scope

In scope:

- detail-page-only HD gating
- inline failure state with retry
- stricter player readiness callback
- tests for the new detail state flow

Out of scope:

- changing card or carousel preview behavior
- adding a global toast system
- changing wallpaper application flow
- changing the generic preview resolver for non-detail surfaces unless required for code clarity
