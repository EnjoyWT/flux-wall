import AppKit
import Foundation

@MainActor
public final class WallpaperEngine: NSObject {
    private struct ScreenEntry {
        let window: WallpaperWindow
        let controller: VideoLoopController
    }

    private var entries: [String: ScreenEntry] = [:]
    private var currentVideoURL: URL?
    private var isPaused = false
    private var playbackRate: Float = 1.0

    public override init() {
        super.init()
        installObservers()
    }

    deinit {
        NotificationCenter.default.removeObserver(self)
        NSWorkspace.shared.notificationCenter.removeObserver(self)
    }

    public func start(videoURL: URL) {
        currentVideoURL = videoURL
        isPaused = false
        reconcileScreens()
        resume()
    }

    public func setVideo(_ videoURL: URL) {
        guard currentVideoURL != nil else {
            start(videoURL: videoURL)
            return
        }

        currentVideoURL = videoURL
        for entry in entries.values {
            entry.controller.replaceVideo(with: videoURL)
            entry.controller.setPlaybackRate(playbackRate)
            if !isPaused {
                entry.controller.play()
            }
        }
    }

    public func setPlaybackRate(_ rate: Float) {
        playbackRate = rate
        for entry in entries.values {
            entry.controller.setPlaybackRate(rate)
        }
    }

    public func pause() {
        isPaused = true
        for entry in entries.values {
            entry.controller.pause()
        }
    }

    public func resume() {
        isPaused = false
        for entry in entries.values {
            entry.controller.play()
            entry.window.orderFrontRegardless()
        }
    }

    public func reloadScreens() {
        reconcileScreens()
        if isPaused {
            pause()
        } else {
            resume()
        }
    }

    public func stop() {
        for entry in entries.values {
            entry.controller.stop()
            entry.window.close()
        }
        entries.removeAll()
        currentVideoURL = nil
    }

    private func reconcileScreens() {
        guard let currentVideoURL else {
            return
        }

        let screens = NSScreen.screens
        guard !screens.isEmpty else {
            for entry in entries.values {
                entry.controller.stop()
                entry.window.close()
            }
            entries.removeAll()
            return
        }

        let liveKeys = Set(screens.map(screenKey(for:)))
        for key in entries.keys where !liveKeys.contains(key) {
            entries[key]?.controller.stop()
            entries[key]?.window.close()
            entries.removeValue(forKey: key)
        }

        for screen in screens {
            let key = screenKey(for: screen)
            if let entry = entries[key] {
                entry.window.updateFrame(for: screen)
                entry.window.orderFrontRegardless()
                continue
            }

            let controller = VideoLoopController(videoURL: currentVideoURL)
            controller.setPlaybackRate(playbackRate)
            let window = WallpaperWindow(screen: screen, playerLayer: controller.layer)
            entries[key] = ScreenEntry(window: window, controller: controller)
            window.orderFrontRegardless()

            if !isPaused {
                controller.play()
            }
        }
    }

    private func installObservers() {
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(handleScreenEnvironmentChanged),
            name: NSApplication.didChangeScreenParametersNotification,
            object: nil
        )

        NSWorkspace.shared.notificationCenter.addObserver(
            self,
            selector: #selector(handleScreenEnvironmentChanged),
            name: NSWorkspace.activeSpaceDidChangeNotification,
            object: nil
        )

        NSWorkspace.shared.notificationCenter.addObserver(
            self,
            selector: #selector(handleScreenEnvironmentChanged),
            name: NSWorkspace.screensDidWakeNotification,
            object: nil
        )
    }

    @objc private func handleScreenEnvironmentChanged() {
        reloadScreens()
    }

    private func screenKey(for screen: NSScreen) -> String {
        if let number = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber {
            return "display-\(number.uint32Value)-\(Int(screen.frame.width))x\(Int(screen.frame.height))"
        }

        return "\(screen.localizedName)-\(screen.frame.debugDescription)"
    }
}
