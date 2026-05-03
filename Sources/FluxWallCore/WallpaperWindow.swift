import AppKit
import CoreGraphics
import QuartzCore

public enum WallpaperWindowConfiguration {
    public static let windowLevel = NSWindow.Level(
        rawValue: Int(CGWindowLevelForKey(.desktopWindow)) + 1
    )

    public static let collectionBehavior: NSWindow.CollectionBehavior = [
        .canJoinAllSpaces,
        .stationary,
        .ignoresCycle,
        .fullScreenAuxiliary
    ]
}

public enum WallpaperWindowGeometry {
    public static func contentViewFrame(for screenFrame: NSRect) -> NSRect {
        NSRect(origin: .zero, size: screenFrame.size)
    }
}

@MainActor
final class WallpaperWindow: NSWindow {
    private let playerLayer: CALayer

    init(screen: NSScreen, playerLayer: CALayer) {
        self.playerLayer = playerLayer
        super.init(
            contentRect: screen.frame,
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )

        configureWindow()
        configureContent(for: screen)
        updateFrame(for: screen)
    }

    func updateFrame(for screen: NSScreen) {
        setFrame(screen.frame, display: true)
        playerLayer.frame = contentView?.bounds ?? .zero
        playerLayer.contentsScale = screen.backingScaleFactor
    }

    private func configureWindow() {
        level = WallpaperWindowConfiguration.windowLevel
        collectionBehavior = WallpaperWindowConfiguration.collectionBehavior
        ignoresMouseEvents = true
        acceptsMouseMovedEvents = false
        hasShadow = false
        isOpaque = true
        backgroundColor = .black
        isReleasedWhenClosed = false
        titleVisibility = .hidden
        titlebarAppearsTransparent = true
    }

    private func configureContent(for screen: NSScreen) {
        let view = NSView(frame: WallpaperWindowGeometry.contentViewFrame(for: screen.frame))
        view.wantsLayer = true
        view.layer?.backgroundColor = NSColor.black.cgColor

        playerLayer.frame = view.bounds
        playerLayer.autoresizingMask = [.layerWidthSizable, .layerHeightSizable]
        playerLayer.contentsScale = screen.backingScaleFactor
        view.layer?.addSublayer(playerLayer)

        contentView = view
    }
}
