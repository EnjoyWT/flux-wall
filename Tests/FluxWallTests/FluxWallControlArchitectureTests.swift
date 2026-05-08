import XCTest

final class FluxWallControlArchitectureTests: XCTestCase {
    func testRootViewInjectsExploreStoreInsteadOfOwningStateObject() throws {
        let source = try String(contentsOf: rootViewSourceURL(), encoding: .utf8)

        XCTAssertTrue(source.contains("@ObservedObject var exploreStore: ExplorePageStore"))
        XCTAssertFalse(source.contains("@StateObject private var exploreStore"))
    }

    func testRootViewKeepsModuleViewsMountedInsteadOfSwitchingContent() throws {
        let source = try String(contentsOf: rootViewSourceURL(), encoding: .utf8)

        XCTAssertFalse(source.contains("switch section"))
        XCTAssertTrue(source.contains("PersistentModuleView("))
        XCTAssertTrue(source.contains("isVisible: section == .home"))
        XCTAssertTrue(source.contains("isVisible: section == .explore"))
        XCTAssertTrue(source.contains("isVisible: section == .library"))
    }

    func testWindowControllerUsesLoadIfNeededWhenShowingWindow() throws {
        let source = try String(contentsOf: windowControllerSourceURL(), encoding: .utf8)

        XCTAssertTrue(source.contains("catalogStore.loadIfNeeded()"))
        XCTAssertFalse(source.contains("catalogStore.reload()"))
    }

    func testDockIconIsOnlyVisibleWhileControlWindowIsOpen() throws {
        let appDelegateSource = try String(contentsOf: appDelegateSourceURL(), encoding: .utf8)
        let windowControllerSource = try String(contentsOf: windowControllerSourceURL(), encoding: .utf8)

        XCTAssertTrue(appDelegateSource.contains("NSApp.setActivationPolicy(.regular)"))
        XCTAssertTrue(appDelegateSource.contains("NSApp.setActivationPolicy(.accessory)"))
        XCTAssertTrue(appDelegateSource.contains("applicationShouldHandleReopen"))
        XCTAssertTrue(appDelegateSource.contains("applicationShouldTerminateAfterLastWindowClosed"))
        XCTAssertTrue(windowControllerSource.contains("onClose: @escaping () -> Void"))
        XCTAssertTrue(windowControllerSource.contains("windowWillClose"))
    }

    private func rootViewSourceURL() -> URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent("Sources/FluxWallApp/FluxWallControlRootView.swift")
    }

    private func windowControllerSourceURL() -> URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent("Sources/FluxWallApp/FluxWallControlWindowController.swift")
    }

    private func appDelegateSourceURL() -> URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent("Sources/FluxWallApp/FluxWallAppDelegate.swift")
    }
}
