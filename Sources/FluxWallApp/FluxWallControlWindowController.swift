import AppKit
import FluxWallCore
import SwiftUI

@MainActor
final class FluxWallControlWindowController: NSWindowController {
    private let catalogStore: WallpaperCatalogStore
    private let exploreStore: ExplorePageStore
    private let favoritesStore: FavoriteWallpaperStore
    private let onClose: () -> Void

    init(runtime: FluxWallRuntime, onRuntimeAction: @escaping () -> Void, onClose: @escaping () -> Void) {
        catalogStore = WallpaperCatalogStore()
        exploreStore = ExplorePageStore()
        favoritesStore = FavoriteWallpaperStore()
        self.onClose = onClose

        let window = NSWindow(
            contentRect: NSRect(origin: .zero, size: FluxWallVisualDesign.windowSize),
            styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        window.title = "Flux Wall"
        window.titlebarAppearsTransparent = true
        window.titleVisibility = .hidden
        window.isReleasedWhenClosed = false
        window.minSize = FluxWallVisualDesign.minimumWindowSize
        window.backgroundColor = .black

        super.init(window: window)

        window.delegate = self
        window.contentViewController = NSHostingController(
            rootView: FluxWallControlRootView(
                runtime: runtime,
                catalogStore: catalogStore,
                exploreStore: exploreStore,
                favoritesStore: favoritesStore,
                onRuntimeAction: onRuntimeAction
            )
        )
    }

    required init?(coder: NSCoder) {
        nil
    }

    override func showWindow(_ sender: Any?) {
        super.showWindow(sender)
        refresh()
    }

    func refresh() {
        catalogStore.loadIfNeeded()
    }
}

extension FluxWallControlWindowController: NSWindowDelegate {
    func windowWillClose(_ notification: Notification) {
        onClose()
    }
}
