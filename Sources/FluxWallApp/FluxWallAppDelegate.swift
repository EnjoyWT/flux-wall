import AppKit
import Combine
import Darwin
import FluxWallCore
import Kingfisher

protocol FluxWallMemoryReporting {
    func residentMemoryBytes() -> UInt64?
}

struct ProcessResidentMemoryReporter: FluxWallMemoryReporting {
    func residentMemoryBytes() -> UInt64? {
        // Use ps command to get the most accurate RSS (Resident Set Size) 
        // that aligns with Activity Monitor's "Memory" column.
        let task = Process()
        task.launchPath = "/bin/ps"
        // -ax: all processes, -o rss,comm: output only RSS (in KB) and command path
        task.arguments = ["-ax", "-o", "rss,comm"]
        
        let pipe = Pipe()
        task.standardOutput = pipe
        
        do {
            try task.run()
            let data = pipe.fileHandleForReading.readDataToEndOfFile()
            if let output = String(data: data, encoding: .utf8) {
                let lines = output.components(separatedBy: .newlines)
                var totalKBytes: UInt64 = 0
                var foundAny = false
                
                // Filter: if the process path contains our app name
                for line in lines {
                    let trimmed = line.trimmingCharacters(in: .whitespaces)
                    guard !trimmed.isEmpty else { continue }
                    
                    let parts = trimmed.components(separatedBy: .whitespaces).filter { !$0.isEmpty }
                    guard parts.count >= 2 else { continue }
                    
                    let rssStr = parts[0]
                    let path = parts.dropFirst().joined(separator: " ")
                    
                    if path.contains("FluxWall.app") || path.contains("/FluxWall") {
                        if let kb = UInt64(rssStr) {
                            totalKBytes += kb
                            foundAny = true
                        }
                    }
                }
                
                if foundAny {
                    return totalKBytes * 1024 // Convert KB to Bytes
                }
            }
        } catch {
            print("Failed to run ps: \(error)")
        }
        
        // Fallback to basic API if ps fails
        return getRusageMemory(getpid())
    }

    private func getRusageMemory(_ pid: pid_t) -> UInt64? {
        var info = rusage_info_v4()
        let result = withUnsafeMutablePointer(to: &info) { pointer in
            let rawPointer = UnsafeMutableRawPointer(pointer)
            return proc_pid_rusage(
                pid,
                RUSAGE_INFO_V4,
                rawPointer.assumingMemoryBound(to: rusage_info_t?.self)
            )
        }

        if result == 0 {
            return max(info.ri_phys_footprint, info.ri_resident_size)
        }
        return nil
    }
}

enum FluxWallMemoryMenuTitle {
    static func title(forResidentBytes bytes: UInt64?) -> String {
        guard let bytes else {
            return "Memory: unavailable"
        }

        let megabytes = Int((Double(bytes) / 1_048_576.0).rounded())
        return "Memory: \(megabytes) MB"
    }
}

@MainActor
final class FluxWallAppDelegate: NSObject, NSApplicationDelegate {
    private let runtime: FluxWallRuntime
    private let memoryReporter: FluxWallMemoryReporting
    private var statusItem: NSStatusItem?
    private var controlWindowController: FluxWallControlWindowController?
    private var stateCancellable: AnyCancellable?
    private var memoryUpdateTimer: AnyCancellable?

    init(runtime: FluxWallRuntime, memoryReporter: FluxWallMemoryReporting = ProcessResidentMemoryReporter()) {
        self.runtime = runtime
        self.memoryReporter = memoryReporter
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

        // Add a timer to refresh memory usage every 2 seconds
        memoryUpdateTimer = Timer.publish(every: 2.0, on: .main, in: .common)
            .autoconnect()
            .sink { [weak self] _ in
                self?.rebuildMenu()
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
        statusItem?.menu = makeStatusMenu()
    }

    func makeStatusMenu() -> NSMenu {
        let menu = NSMenu()

        let title = NSMenuItem(title: "Flux Wall", action: nil, keyEquivalent: "")
        title.isEnabled = false
        menu.addItem(title)

        if runtime.selectedVideo != nil {
            let status = NSMenuItem(title: runtime.statusSummary, action: nil, keyEquivalent: "")
            status.isEnabled = false
            menu.addItem(status)
        }

        let memory = NSMenuItem(
            title: FluxWallMemoryMenuTitle.title(forResidentBytes: memoryReporter.residentMemoryBytes()),
            action: nil,
            keyEquivalent: ""
        )
        memory.isEnabled = false
        menu.addItem(memory)
        menu.addItem(.separator())

        let open = NSMenuItem(title: "Open Control Center", action: #selector(openControlCenter), keyEquivalent: "o")
        open.target = self
        menu.addItem(open)

        if !runtime.videos.isEmpty {
            menu.addItem(.separator())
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

        return menu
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
                    self?.controlWindowController = nil
                    ImageCache.default.clearMemoryCache()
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
