import AppKit
import Combine
import FluxWallCore

@MainActor
final class FluxWallAppDelegate: NSObject, NSApplicationDelegate {
    private let runtime: FluxWallRuntime
    private var statusItem: NSStatusItem?
    private var controlWindowController: FluxWallControlWindowController?
    private var stateCancellable: AnyCancellable?

    init(runtime: FluxWallRuntime) {
        self.runtime = runtime
        super.init()
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        configureStatusItem()
        runtime.start()
        rebuildMenu()
        showControlCenter()
        stateCancellable = runtime.objectWillChange.sink { [weak self] _ in
            DispatchQueue.main.async {
                self?.rebuildMenu()
            }
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        runtime.stop()
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if !flag {
            showControlCenter()
            return false
        }

        return true
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        false
    }

    private func configureStatusItem() {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        if let button = item.button {
            button.image = FluxWallStatusBarIcon.makeImage()
            button.imagePosition = .imageOnly
            button.imageScaling = .scaleProportionallyDown
        }

        statusItem = item
        rebuildMenu()
    }

    private func rebuildMenu() {
        let menu = NSMenu()

        let title = NSMenuItem(title: "Flux Wall", action: nil, keyEquivalent: "")
        title.isEnabled = false
        menu.addItem(title)

        let status = NSMenuItem(title: runtime.statusSummary, action: nil, keyEquivalent: "")
        status.isEnabled = false
        menu.addItem(status)
        menu.addItem(.separator())

        let open = NSMenuItem(title: "Open Control Center", action: #selector(openControlCenter), keyEquivalent: "o")
        open.target = self
        menu.addItem(open)

        menu.addItem(.separator())

        if runtime.videos.isEmpty {
            let empty = NSMenuItem(title: "No MP4 files found", action: nil, keyEquivalent: "")
            empty.isEnabled = false
            menu.addItem(empty)
        } else {
            for video in runtime.videos.prefix(12) {
                let item = NSMenuItem(
                    title: VideoMenuTitle.title(for: video),
                    action: #selector(selectVideo(_:)),
                    keyEquivalent: ""
                )
                item.target = self
                item.representedObject = video
                item.state = video == runtime.selectedVideo ? .on : .off
                menu.addItem(item)
            }
        }

        menu.addItem(.separator())

        let playbackTitle = runtime.playbackState == .playing ? "Pause" : "Play"
        let playback = NSMenuItem(title: playbackTitle, action: #selector(togglePlayback), keyEquivalent: " ")
        playback.target = self
        playback.isEnabled = runtime.canControlPlayback
        menu.addItem(playback)

        let reload = NSMenuItem(title: "Reload Screens", action: #selector(reloadScreens), keyEquivalent: "")
        reload.target = self
        reload.isEnabled = runtime.canControlPlayback
        menu.addItem(reload)

        let rescan = NSMenuItem(title: "Rescan Videos", action: #selector(rescanVideos), keyEquivalent: "r")
        rescan.target = self
        menu.addItem(rescan)

        let reveal = NSMenuItem(title: "Reveal Cache", action: #selector(revealCache), keyEquivalent: "")
        reveal.target = self
        menu.addItem(reveal)

        menu.addItem(.separator())

        let login = NSMenuItem(title: "Start on Login", action: #selector(toggleStartAtLogin), keyEquivalent: "")
        login.target = self
        login.state = runtime.isStartAtLoginEnabled ? .on : .off
        menu.addItem(login)

        menu.addItem(.separator())

        let quit = NSMenuItem(title: "Quit Flux Wall", action: #selector(quit), keyEquivalent: "q")
        quit.target = self
        menu.addItem(quit)

        statusItem?.menu = menu
    }

    @objc private func openControlCenter() {
        showControlCenter()
    }

    @objc private func selectVideo(_ sender: NSMenuItem) {
        guard let video = sender.representedObject as? URL else {
            return
        }

        runtime.selectVideo(video)
        controlWindowController?.refresh()
        rebuildMenu()
    }

    @objc private func togglePlayback() {
        runtime.togglePlayback()
        controlWindowController?.refresh()
        rebuildMenu()
    }

    @objc private func reloadScreens() {
        runtime.reloadScreens()
    }

    @objc private func rescanVideos() {
        runtime.rescanVideos(startIfPossible: runtime.selectedVideo == nil)
        controlWindowController?.refresh()
        rebuildMenu()
    }

    @objc private func revealCache() {
        runtime.revealVideoDirectory()
    }

    @objc private func toggleStartAtLogin() {
        runtime.setStartAtLogin(!runtime.isStartAtLoginEnabled)
        controlWindowController?.refresh()
        rebuildMenu()
    }

    @objc private func quit() {
        runtime.stop()
        NSApplication.shared.terminate(nil)
    }

    private func showControlCenter() {
        if controlWindowController == nil {
            controlWindowController = FluxWallControlWindowController(
                runtime: runtime,
                onRuntimeAction: { [weak self] in
                    self?.rebuildMenu()
                },
                onClose: { [weak self] in
                    self?.hideDockIcon()
                }
            )
        }

        NSApp.setActivationPolicy(.regular)
        controlWindowController?.showWindow(nil)
        controlWindowController?.window?.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    private func hideDockIcon() {
        NSApp.setActivationPolicy(.accessory)
    }
}

@MainActor
enum FluxWallStatusBarIcon {
    static func makeImage() -> NSImage {
        let size = NSSize(width: 18, height: 18)
        let image = NSImage(size: size, flipped: false) { rect in
            NSColor.black.setFill()

            let scale = min(rect.width, rect.height) / 18
            sparkPath(
                center: CGPoint(x: rect.minX + 7.1 * scale, y: rect.minY + 8.6 * scale),
                outerRadius: 6.0 * scale,
                innerRadius: 2.15 * scale
            )
            .fill()

            sparkPath(
                center: CGPoint(x: rect.minX + 13.4 * scale, y: rect.minY + 10.8 * scale),
                outerRadius: 3.35 * scale,
                innerRadius: 1.2 * scale
            )
            .fill()

            return true
        }

        image.isTemplate = true
        return image
    }

    private static func sparkPath(center: CGPoint, outerRadius: CGFloat, innerRadius: CGFloat) -> NSBezierPath {
        let path = NSBezierPath()

        for index in 0 ..< 8 {
            let radius = index.isMultiple(of: 2) ? outerRadius : innerRadius
            let angle = -.pi / 2 + CGFloat(index) * .pi / 4
            let point = CGPoint(
                x: center.x + cos(angle) * radius,
                y: center.y + sin(angle) * radius
            )

            if index == 0 {
                path.move(to: point)
            } else {
                path.line(to: point)
            }
        }

        path.close()
        return path
    }
}
