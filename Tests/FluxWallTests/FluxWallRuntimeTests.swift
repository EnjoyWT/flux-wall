import XCTest
@testable import FluxWallCore

@MainActor
final class FluxWallRuntimeTests: XCTestCase {
    func testInitializesPlaybackPreferencesFromDefaults() {
        let defaults = UserDefaults(suiteName: #function)!
        defaults.removePersistentDomain(forName: #function)
        defaults.set(1.5, forKey: FluxWallSettingsStore.playbackSpeedKey)
        defaults.set(true, forKey: FluxWallSettingsStore.autoPauseInLowPowerModeKey)
        defaults.set(true, forKey: FluxWallSettingsStore.autoPauseOnLowBatteryKey)

        let runtime = FluxWallRuntime(
            videoDirectory: FileManager.default.temporaryDirectory,
            wallpaperController: FakeWallpaperController(),
            loginItemService: FakeLoginItemService(status: .disabled),
            settingsStore: FluxWallSettingsStore(defaults: defaults),
            powerMonitor: FakePowerStateMonitor()
        )

        XCTAssertEqual(runtime.playbackSpeed, .x1_5)
        XCTAssertTrue(runtime.autoPauseInLowPowerMode)
        XCTAssertTrue(runtime.autoPauseOnLowBattery)
    }

    func testInitializesSelectedVideoFromDefaults() throws {
        let defaults = UserDefaults(suiteName: #function)!
        defaults.removePersistentDomain(forName: #function)
        let directory = try makeVideoDirectory(names: ["a.mp4", "selected.mp4"])
        let selectedVideo = directory.appendingPathComponent("selected.mp4").standardizedFileURL
        defaults.set(selectedVideo.absoluteString, forKey: FluxWallSettingsStore.selectedVideoURLKey)

        let runtime = FluxWallRuntime(
            videoDirectory: directory,
            wallpaperController: FakeWallpaperController(),
            loginItemService: FakeLoginItemService(status: .disabled),
            settingsStore: FluxWallSettingsStore(defaults: defaults),
            powerMonitor: FakePowerStateMonitor()
        )

        runtime.start()

        XCTAssertEqual(runtime.selectedVideo, selectedVideo)
        XCTAssertEqual(runtime.playbackState, .playing)
    }

    func testStartDoesNotSelectFirstVideoWithoutExplicitSelection() throws {
        let directory = try makeVideoDirectory(names: ["b.mp4", "a.mp4"])
        let engine = FakeWallpaperController()
        let login = FakeLoginItemService(status: .disabled)
        let defaults = UserDefaults(suiteName: #function)!
        defaults.removePersistentDomain(forName: #function)
        let runtime = FluxWallRuntime(
            videoDirectory: directory,
            wallpaperController: engine,
            loginItemService: login,
            settingsStore: FluxWallSettingsStore(defaults: defaults),
            powerMonitor: FakePowerStateMonitor()
        )

        runtime.start()

        XCTAssertTrue(runtime.videos.isEmpty)
        XCTAssertNil(runtime.selectedVideo)
        XCTAssertEqual(runtime.playbackState, .idle)
        XCTAssertTrue(engine.startedVideos.isEmpty)
        XCTAssertNil(defaults.string(forKey: FluxWallSettingsStore.selectedVideoURLKey))
    }

    func testStartClearsSavedSelectionWhenFileIsMissing() throws {
        let defaults = UserDefaults(suiteName: #function)!
        defaults.removePersistentDomain(forName: #function)
        let directory = try makeVideoDirectory(names: ["cached.mp4"])
        let missingVideo = directory.appendingPathComponent("missing.mp4").standardizedFileURL
        defaults.set(missingVideo.absoluteString, forKey: FluxWallSettingsStore.selectedVideoURLKey)
        let engine = FakeWallpaperController()
        let runtime = FluxWallRuntime(
            videoDirectory: directory,
            wallpaperController: engine,
            loginItemService: FakeLoginItemService(status: .disabled),
            settingsStore: FluxWallSettingsStore(defaults: defaults),
            powerMonitor: FakePowerStateMonitor()
        )

        runtime.start()

        XCTAssertNil(runtime.selectedVideo)
        XCTAssertEqual(runtime.playbackState, .idle)
        XCTAssertTrue(engine.startedVideos.isEmpty)
        XCTAssertNil(defaults.string(forKey: FluxWallSettingsStore.selectedVideoURLKey))
    }

    func testStartRestoresSavedWallpaperURLOutsideScannedLibrary() throws {
        let defaults = UserDefaults(suiteName: #function)!
        defaults.removePersistentDomain(forName: #function)
        let directory = try makeVideoDirectory(names: ["cached.mp4"])
        let wallpaperURL = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
            .appendingPathComponent("Wallpapers/777.mp4")
            .standardizedFileURL
        try FileManager.default.createDirectory(at: wallpaperURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data().write(to: wallpaperURL)
        defaults.set(wallpaperURL.absoluteString, forKey: FluxWallSettingsStore.selectedVideoURLKey)
        addTeardownBlock {
            try? FileManager.default.removeItem(at: wallpaperURL.deletingLastPathComponent().deletingLastPathComponent())
        }

        let engine = FakeWallpaperController()
        let runtime = FluxWallRuntime(
            videoDirectory: directory,
            wallpaperController: engine,
            loginItemService: FakeLoginItemService(status: .disabled),
            settingsStore: FluxWallSettingsStore(defaults: defaults),
            powerMonitor: FakePowerStateMonitor()
        )

        runtime.start()

        XCTAssertEqual(runtime.selectedVideo, wallpaperURL)
        XCTAssertEqual(runtime.playbackState, .playing)
        XCTAssertEqual(engine.startedVideos, [wallpaperURL])
    }

    func testStartRestoresSavedCustomVideoURLWhenFileExists() throws {
        let defaults = UserDefaults(suiteName: #function)!
        defaults.removePersistentDomain(forName: #function)
        let directory = try makeVideoDirectory(names: ["cached.mp4"])
        let customVideoURL = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
            .appendingPathComponent("CustomVideos/custom.mp4")
            .standardizedFileURL
        try FileManager.default.createDirectory(at: customVideoURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data().write(to: customVideoURL)
        defaults.set(customVideoURL.absoluteString, forKey: FluxWallSettingsStore.selectedVideoURLKey)
        addTeardownBlock {
            try? FileManager.default.removeItem(at: customVideoURL.deletingLastPathComponent().deletingLastPathComponent())
        }

        let engine = FakeWallpaperController()
        let runtime = FluxWallRuntime(
            videoDirectory: directory,
            wallpaperController: engine,
            loginItemService: FakeLoginItemService(status: .disabled),
            settingsStore: FluxWallSettingsStore(defaults: defaults),
            powerMonitor: FakePowerStateMonitor()
        )

        runtime.start()

        XCTAssertEqual(runtime.selectedVideo, customVideoURL)
        XCTAssertEqual(runtime.playbackState, .playing)
        XCTAssertEqual(engine.startedVideos, [customVideoURL])
    }

    func testTogglePauseAndResumeDriveWallpaperEngine() throws {
        let directory = try makeVideoDirectory(names: ["clip.mp4"])
        let engine = FakeWallpaperController()
        let runtime = FluxWallRuntime(
            videoDirectory: directory,
            wallpaperController: engine,
            loginItemService: FakeLoginItemService(status: .disabled),
            settingsStore: FluxWallSettingsStore(defaults: UserDefaults(suiteName: #function)!),
            powerMonitor: FakePowerStateMonitor()
        )

        runtime.start()
        runtime.selectVideo(directory.appendingPathComponent("clip.mp4").standardizedFileURL)
        runtime.togglePlayback()
        runtime.togglePlayback()

        XCTAssertEqual(runtime.playbackState, .playing)
        XCTAssertEqual(engine.pauseCount, 1)
        XCTAssertEqual(engine.resumeCount, 1)
    }

    func testSelectVideoCanApplyPreparedLocalVideoOutsideScannedLibrary() throws {
        let directory = try makeVideoDirectory(names: ["library.mp4"])
        let preparedDirectory = try makeVideoDirectory(names: ["prepared.mp4"])
        let preparedVideo = preparedDirectory.appendingPathComponent("prepared.mp4")
        let engine = FakeWallpaperController()
        let runtime = FluxWallRuntime(
            videoDirectory: directory,
            wallpaperController: engine,
            loginItemService: FakeLoginItemService(status: .disabled),
            settingsStore: FluxWallSettingsStore(defaults: UserDefaults(suiteName: #function)!),
            powerMonitor: FakePowerStateMonitor()
        )

        runtime.start()
        runtime.selectVideo(preparedVideo)

        XCTAssertEqual(runtime.selectedVideo, preparedVideo)
        XCTAssertEqual(runtime.playbackState, .playing)
        XCTAssertEqual(engine.startedVideos, [preparedVideo])
        XCTAssertTrue(engine.replacedVideos.isEmpty)
    }

    func testSetStartAtLoginUsesInjectedLoginService() throws {
        let login = FakeLoginItemService(status: .disabled)
        let runtime = FluxWallRuntime(
            videoDirectory: FileManager.default.temporaryDirectory,
            wallpaperController: FakeWallpaperController(),
            loginItemService: login,
            settingsStore: FluxWallSettingsStore(defaults: UserDefaults(suiteName: #function)!),
            powerMonitor: FakePowerStateMonitor()
        )

        runtime.setStartAtLogin(true)
        runtime.setStartAtLogin(false)

        XCTAssertEqual(login.setEnabledValues, [true, false])
        XCTAssertEqual(runtime.loginItemStatus, .disabled)
    }

    func testSetPlaybackSpeedPersistsAndUpdatesWallpaperEngine() throws {
        let defaults = UserDefaults(suiteName: #function)!
        defaults.removePersistentDomain(forName: #function)
        let directory = try makeVideoDirectory(names: ["clip.mp4"])
        let engine = FakeWallpaperController()
        let runtime = FluxWallRuntime(
            videoDirectory: directory,
            wallpaperController: engine,
            loginItemService: FakeLoginItemService(status: .disabled),
            settingsStore: FluxWallSettingsStore(defaults: defaults),
            powerMonitor: FakePowerStateMonitor()
        )

        runtime.start()
        runtime.selectVideo(directory.appendingPathComponent("clip.mp4").standardizedFileURL)
        runtime.setPlaybackSpeed(.x2)

        XCTAssertEqual(runtime.playbackSpeed, .x2)
        XCTAssertEqual(defaults.double(forKey: FluxWallSettingsStore.playbackSpeedKey), 2.0)
        XCTAssertEqual(engine.playbackRates, [2.0])
    }

    func testAutoPauseInLowPowerModePausesAndResumesPlayback() throws {
        let directory = try makeVideoDirectory(names: ["clip.mp4"])
        let engine = FakeWallpaperController()
        let powerMonitor = FakePowerStateMonitor()
        let runtime = FluxWallRuntime(
            videoDirectory: directory,
            wallpaperController: engine,
            loginItemService: FakeLoginItemService(status: .disabled),
            settingsStore: FluxWallSettingsStore(defaults: UserDefaults(suiteName: #function)!),
            powerMonitor: powerMonitor
        )

        runtime.start()
        runtime.selectVideo(directory.appendingPathComponent("clip.mp4").standardizedFileURL)
        runtime.setAutoPauseInLowPowerMode(true)
        powerMonitor.push(PowerState(isLowPowerModeEnabled: true, batteryLevel: 63))

        XCTAssertEqual(runtime.playbackState, .paused)
        XCTAssertEqual(engine.pauseCount, 1)

        powerMonitor.push(PowerState(isLowPowerModeEnabled: false, batteryLevel: 63))

        XCTAssertEqual(runtime.playbackState, .playing)
        XCTAssertEqual(engine.resumeCount, 1)
    }

    func testAutoPauseBelowBatteryThresholdPausesAndResumesPlayback() throws {
        let directory = try makeVideoDirectory(names: ["clip.mp4"])
        let engine = FakeWallpaperController()
        let powerMonitor = FakePowerStateMonitor()
        let runtime = FluxWallRuntime(
            videoDirectory: directory,
            wallpaperController: engine,
            loginItemService: FakeLoginItemService(status: .disabled),
            settingsStore: FluxWallSettingsStore(defaults: UserDefaults(suiteName: #function)!),
            powerMonitor: powerMonitor
        )

        runtime.start()
        runtime.selectVideo(directory.appendingPathComponent("clip.mp4").standardizedFileURL)
        runtime.setAutoPauseOnLowBattery(true)
        powerMonitor.push(PowerState(isLowPowerModeEnabled: false, batteryLevel: 18))

        XCTAssertEqual(runtime.playbackState, .paused)
        XCTAssertEqual(engine.pauseCount, 1)

        powerMonitor.push(PowerState(isLowPowerModeEnabled: false, batteryLevel: 38))

        XCTAssertEqual(runtime.playbackState, .playing)
        XCTAssertEqual(engine.resumeCount, 1)
    }

    func testManualPauseDoesNotAutoResumeWhenBatteryRecovers() throws {
        let directory = try makeVideoDirectory(names: ["clip.mp4"])
        let engine = FakeWallpaperController()
        let powerMonitor = FakePowerStateMonitor(initialState: PowerState(isLowPowerModeEnabled: false, batteryLevel: 18))
        let runtime = FluxWallRuntime(
            videoDirectory: directory,
            wallpaperController: engine,
            loginItemService: FakeLoginItemService(status: .disabled),
            settingsStore: FluxWallSettingsStore(defaults: UserDefaults(suiteName: #function)!),
            powerMonitor: powerMonitor
        )

        runtime.start()
        runtime.selectVideo(directory.appendingPathComponent("clip.mp4").standardizedFileURL)
        runtime.setAutoPauseOnLowBattery(true)
        runtime.togglePlayback()

        XCTAssertEqual(runtime.playbackState, .paused)

        powerMonitor.push(PowerState(isLowPowerModeEnabled: false, batteryLevel: 40))

        XCTAssertEqual(runtime.playbackState, .paused)
        XCTAssertEqual(engine.resumeCount, 0)
    }

    func testCurrentWallpaperItemIDUsesWallpapersDirectoryNaming() throws {
        let directory = try makeVideoDirectory(names: ["clip.mp4"])
        let wallpaperURL = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
            .appendingPathComponent("Wallpapers/444.mp4")
        try FileManager.default.createDirectory(at: wallpaperURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data().write(to: wallpaperURL)
        addTeardownBlock {
            try? FileManager.default.removeItem(at: wallpaperURL.deletingLastPathComponent().deletingLastPathComponent())
        }

        let runtime = FluxWallRuntime(
            videoDirectory: directory,
            wallpaperController: FakeWallpaperController(),
            loginItemService: FakeLoginItemService(status: .disabled),
            settingsStore: FluxWallSettingsStore(defaults: UserDefaults(suiteName: #function)!),
            powerMonitor: FakePowerStateMonitor()
        )

        runtime.start()
        runtime.selectVideo(wallpaperURL)

        XCTAssertEqual(runtime.currentWallpaperItemID, "444")
    }

    func testRemoveWallpaperClearsSelectionAndStopsEngine() throws {
        let directory = try makeVideoDirectory(names: ["clip.mp4"])
        let wallpaperURL = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
            .appendingPathComponent("Wallpapers/555.mp4")
        try FileManager.default.createDirectory(at: wallpaperURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data().write(to: wallpaperURL)
        addTeardownBlock {
            try? FileManager.default.removeItem(at: wallpaperURL.deletingLastPathComponent().deletingLastPathComponent())
        }

        let engine = FakeWallpaperController()
        let runtime = FluxWallRuntime(
            videoDirectory: directory,
            wallpaperController: engine,
            loginItemService: FakeLoginItemService(status: .disabled),
            settingsStore: FluxWallSettingsStore(defaults: UserDefaults(suiteName: #function)!),
            powerMonitor: FakePowerStateMonitor()
        )

        runtime.start()
        runtime.selectVideo(wallpaperURL)
        runtime.removeWallpaper()

        XCTAssertNil(runtime.selectedVideo)
        XCTAssertNil(runtime.currentWallpaperItemID)
        XCTAssertEqual(engine.stopCount, 1)
        XCTAssertEqual(runtime.playbackState, .idle)
    }

    private func makeVideoDirectory(names: [String]) throws -> URL {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        for name in names {
            try Data().write(to: directory.appendingPathComponent(name))
        }
        addTeardownBlock {
            try? FileManager.default.removeItem(at: directory)
        }
        return directory
    }
}

@MainActor
private final class FakeWallpaperController: WallpaperControlling {
    private(set) var startedVideos: [URL] = []
    private(set) var replacedVideos: [URL] = []
    private(set) var playbackRates: [Float] = []
    private(set) var pauseCount = 0
    private(set) var resumeCount = 0
    private(set) var reloadCount = 0
    private(set) var stopCount = 0

    func start(videoURL: URL) {
        startedVideos.append(videoURL)
    }

    func setVideo(_ videoURL: URL) {
        replacedVideos.append(videoURL)
    }

    func pause() {
        pauseCount += 1
    }

    func resume() {
        resumeCount += 1
    }

    func setPlaybackRate(_ rate: Float) {
        playbackRates.append(rate)
    }

    func reloadScreens() {
        reloadCount += 1
    }

    func stop() {
        stopCount += 1
    }
}

private final class FakeLoginItemService: LoginItemServicing {
    private(set) var setEnabledValues: [Bool] = []
    var status: LoginItemStatus

    init(status: LoginItemStatus) {
        self.status = status
    }

    func setEnabled(_ enabled: Bool) throws {
        setEnabledValues.append(enabled)
        status = enabled ? .enabled : .disabled
    }
}

@MainActor
private final class FakePowerStateMonitor: PowerStateMonitoring {
    var currentState: PowerState
    var onChange: ((PowerState) -> Void)?

    init(initialState: PowerState = PowerState(isLowPowerModeEnabled: false, batteryLevel: nil)) {
        self.currentState = initialState
    }

    func push(_ state: PowerState) {
        currentState = state
        onChange?(state)
    }
}
