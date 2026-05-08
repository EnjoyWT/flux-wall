import XCTest
@testable import FluxWallApp
@testable import FluxWallCore

@MainActor
final class FluxWallStatusMenuTests: XCTestCase {
    func testStatusMenuShowsMemoryUsageAndOmitsEmptyVideoMessages() throws {
        let defaults = UserDefaults(suiteName: #function)!
        defaults.removePersistentDomain(forName: #function)
        let runtime = FluxWallRuntime(
            videoDirectory: try makeEmptyDirectory(),
            wallpaperController: MenuFakeWallpaperController(),
            loginItemService: MenuFakeLoginItemService(status: .disabled),
            settingsStore: FluxWallSettingsStore(defaults: defaults),
            powerMonitor: MenuFakePowerStateMonitor()
        )
        runtime.start()
        let delegate = FluxWallAppDelegate(
            runtime: runtime,
            memoryReporter: MenuFixedMemoryReporter(bytes: 123_456_789)
        )

        let titles = delegate.makeStatusMenu().items.map(\.title)

        XCTAssertTrue(titles.contains("Memory: 118 MB"))
        XCTAssertFalse(titles.contains("No compatible videos found"))
        XCTAssertFalse(titles.contains("No MP4 files found"))
    }

    func testMemoryMenuTitleFormatsUnavailableMemory() {
        XCTAssertEqual(FluxWallMemoryMenuTitle.title(forResidentBytes: nil), "Memory: unavailable")
    }

    func testProcessMemoryReporterUsesProcessRusagePhysicalFootprintMetric() throws {
        let source = try String(contentsOf: appDelegateSourceURL(), encoding: .utf8)

        XCTAssertTrue(source.contains("proc_pid_rusage"))
        XCTAssertTrue(source.contains("RUSAGE_INFO_V4"))
        XCTAssertTrue(source.contains("ri_phys_footprint"))
        XCTAssertFalse(source.contains("task_info("))
        XCTAssertFalse(source.contains("mach_task_basic_info()"))
    }

    private func makeEmptyDirectory() throws -> URL {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        addTeardownBlock {
            try? FileManager.default.removeItem(at: directory)
        }
        return directory
    }

    private func appDelegateSourceURL() -> URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent("Sources/FluxWallApp/FluxWallAppDelegate.swift")
    }
}

private struct MenuFixedMemoryReporter: FluxWallMemoryReporting {
    let bytes: UInt64?

    func residentMemoryBytes() -> UInt64? {
        bytes
    }
}

@MainActor
private final class MenuFakeWallpaperController: WallpaperControlling {
    func start(videoURL: URL) {}
    func setVideo(_ videoURL: URL) {}
    func setPlaybackRate(_ rate: Float) {}
    func pause() {}
    func resume() {}
    func reloadScreens() {}
    func stop() {}
}

private final class MenuFakeLoginItemService: LoginItemServicing {
    var status: LoginItemStatus

    init(status: LoginItemStatus) {
        self.status = status
    }

    func setEnabled(_ enabled: Bool) throws {
        status = enabled ? .enabled : .disabled
    }
}

private final class MenuFakePowerStateMonitor: PowerStateMonitoring {
    var currentState = PowerState(isLowPowerModeEnabled: false, batteryLevel: nil)
    var onChange: ((PowerState) -> Void)?
}
