import XCTest
@testable import FluxWallCore

@MainActor
final class FluxWallRuntimeTests: XCTestCase {
    func testStartSelectsFirstVideoAndStartsWallpaperEngine() throws {
        let directory = try makeVideoDirectory(names: ["b.mp4", "a.mp4"])
        let engine = FakeWallpaperController()
        let login = FakeLoginItemService(status: .disabled)
        let runtime = FluxWallRuntime(
            videoDirectory: directory,
            wallpaperController: engine,
            loginItemService: login
        )

        runtime.start()

        XCTAssertEqual(runtime.videos.map(\.lastPathComponent), ["a.mp4", "b.mp4"])
        XCTAssertEqual(runtime.selectedVideo?.lastPathComponent, "a.mp4")
        XCTAssertEqual(runtime.playbackState, .playing)
        XCTAssertEqual(engine.startedVideos.map(\.lastPathComponent), ["a.mp4"])
    }

    func testTogglePauseAndResumeDriveWallpaperEngine() throws {
        let directory = try makeVideoDirectory(names: ["clip.mp4"])
        let engine = FakeWallpaperController()
        let runtime = FluxWallRuntime(
            videoDirectory: directory,
            wallpaperController: engine,
            loginItemService: FakeLoginItemService(status: .disabled)
        )

        runtime.start()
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
            loginItemService: FakeLoginItemService(status: .disabled)
        )

        runtime.start()
        runtime.selectVideo(preparedVideo)

        XCTAssertEqual(runtime.selectedVideo, preparedVideo)
        XCTAssertEqual(runtime.playbackState, .playing)
        XCTAssertEqual(engine.replacedVideos, [preparedVideo])
    }

    func testSetStartAtLoginUsesInjectedLoginService() throws {
        let login = FakeLoginItemService(status: .disabled)
        let runtime = FluxWallRuntime(
            videoDirectory: FileManager.default.temporaryDirectory,
            wallpaperController: FakeWallpaperController(),
            loginItemService: login
        )

        runtime.setStartAtLogin(true)
        runtime.setStartAtLogin(false)

        XCTAssertEqual(login.setEnabledValues, [true, false])
        XCTAssertEqual(runtime.loginItemStatus, .disabled)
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
