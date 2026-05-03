import AppKit
import Foundation

@MainActor
public final class DeskMotionAppDelegate: NSObject, NSApplicationDelegate {
    private let engine = WallpaperEngine()
    private var statusItem: NSStatusItem?
    private var videos: [URL] = []
    private var selectedVideo: URL?
    private var isPaused = false

    public override init() {
        super.init()
    }

    public func applicationDidFinishLaunching(_ notification: Notification) {
        configureStatusItem()
        reloadVideos(startIfPossible: true)
    }

    public func applicationWillTerminate(_ notification: Notification) {
        engine.stop()
    }

    private func configureStatusItem() {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        if let button = item.button {
            if let image = NSImage(systemSymbolName: "play.rectangle", accessibilityDescription: "DeskMotion") {
                image.isTemplate = true
                button.image = image
            } else {
                button.title = "DM"
            }
        }

        statusItem = item
        rebuildMenu()
    }

    private func reloadVideos(startIfPossible: Bool) {
        videos = VideoLibrary.videoFiles()

        if videos.isEmpty {
            selectedVideo = nil
            engine.stop()
            rebuildMenu()
            return
        }

        let result = VideoSelectionPolicy.reconcile(
            videos: videos,
            currentSelection: selectedVideo,
            forceStart: startIfPossible
        )
        selectedVideo = result.selection
        if result.shouldStart, let selectedVideo {
            engine.start(videoURL: selectedVideo)
        }

        isPaused = false
        rebuildMenu()
    }

    private func rebuildMenu() {
        let menu = NSMenu()

        let title = NSMenuItem(title: "DeskMotion", action: nil, keyEquivalent: "")
        title.isEnabled = false
        menu.addItem(title)
        menu.addItem(.separator())

        if videos.isEmpty {
            let empty = NSMenuItem(title: "No MP4 files found", action: nil, keyEquivalent: "")
            empty.isEnabled = false
            menu.addItem(empty)
        } else {
            for video in videos {
                let item = NSMenuItem(
                    title: VideoMenuTitle.title(for: video),
                    action: #selector(selectVideo(_:)),
                    keyEquivalent: ""
                )
                item.target = self
                item.representedObject = video
                item.state = video == selectedVideo ? .on : .off
                menu.addItem(item)
            }
        }

        menu.addItem(.separator())

        let pauseTitle = isPaused ? "Resume" : "Pause"
        let pauseItem = NSMenuItem(title: pauseTitle, action: #selector(togglePause), keyEquivalent: "")
        pauseItem.target = self
        pauseItem.isEnabled = selectedVideo != nil
        menu.addItem(pauseItem)

        let reloadScreens = NSMenuItem(title: "Reload Screens", action: #selector(reloadScreens), keyEquivalent: "")
        reloadScreens.target = self
        reloadScreens.isEnabled = selectedVideo != nil
        menu.addItem(reloadScreens)

        let rescan = NSMenuItem(title: "Rescan Videos", action: #selector(rescanVideos), keyEquivalent: "")
        rescan.target = self
        menu.addItem(rescan)

        let reveal = NSMenuItem(title: "Reveal Wallspace Cache", action: #selector(revealCache), keyEquivalent: "")
        reveal.target = self
        menu.addItem(reveal)

        menu.addItem(.separator())

        let quit = NSMenuItem(title: "Quit DeskMotion", action: #selector(quit), keyEquivalent: "q")
        quit.target = self
        menu.addItem(quit)

        statusItem?.menu = menu
    }

    @objc private func selectVideo(_ sender: NSMenuItem) {
        guard let url = sender.representedObject as? URL else {
            return
        }

        selectedVideo = url
        isPaused = false
        engine.setVideo(url)
        rebuildMenu()
    }

    @objc private func togglePause() {
        if isPaused {
            engine.resume()
            isPaused = false
        } else {
            engine.pause()
            isPaused = true
        }
        rebuildMenu()
    }

    @objc private func reloadScreens() {
        engine.reloadScreens()
    }

    @objc private func rescanVideos() {
        reloadVideos(startIfPossible: selectedVideo == nil)
    }

    @objc private func revealCache() {
        NSWorkspace.shared.open(VideoLibrary.defaultWallspaceCache)
    }

    @objc private func quit() {
        engine.stop()
        NSApplication.shared.terminate(nil)
    }
}
