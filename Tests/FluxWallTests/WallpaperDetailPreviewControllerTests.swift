import XCTest
@testable import FluxWallApp

@MainActor
final class WallpaperDetailPreviewControllerTests: XCTestCase {
    func testLoadFailureSetsFailedStateAndHidesLoadingOverlay() async {
        var prepareCallCount = 0
        let controller = WallpaperDetailPreviewController(
            resolveLocalHDURL: { nil },
            prepareHD: {
                prepareCallCount += 1
                return false
            }
        )

        await controller.loadPreview()

        XCTAssertEqual(prepareCallCount, 1)
        XCTAssertEqual(controller.state, .failed("HD preview download failed"))
        XCTAssertFalse(controller.isLoadingOverlayVisible)
    }

    func testLoadSuccessKeepsLoadingOverlayVisibleUntilDisplayIsReady() async throws {
        let expectedURL = URL(fileURLWithPath: "/tmp/preview-hd.mp4")
        var resolvedURL: URL?
        let controller = WallpaperDetailPreviewController(
            resolveLocalHDURL: { resolvedURL },
            prepareHD: {
                resolvedURL = expectedURL
                return true
            }
        )

        await controller.loadPreview()

        XCTAssertEqual(controller.state, .playingHD(expectedURL))
        XCTAssertTrue(controller.isLoadingOverlayVisible)

        controller.markDisplayReady(for: try XCTUnwrap(controller.activePlaybackRequestToken))

        XCTAssertFalse(controller.isLoadingOverlayVisible)
    }

    func testLoadWithCachedHDSetsPlayingStateAndKeepsLoadingOverlayVisibleUntilDisplayIsReady() async throws {
        let expectedURL = URL(fileURLWithPath: "/tmp/cached-preview-hd.mp4")
        var prepareCallCount = 0
        let controller = WallpaperDetailPreviewController(
            resolveLocalHDURL: { expectedURL },
            prepareHD: {
                prepareCallCount += 1
                return true
            }
        )

        await controller.loadPreview()

        XCTAssertEqual(prepareCallCount, 0)
        XCTAssertEqual(controller.state, .playingHD(expectedURL))
        XCTAssertTrue(controller.isLoadingOverlayVisible)

        controller.markDisplayReady(for: try XCTUnwrap(controller.activePlaybackRequestToken))

        XCTAssertFalse(controller.isLoadingOverlayVisible)
    }

    func testRetrySucceedsAfterInitialFailure() async {
        let expectedURL = URL(fileURLWithPath: "/tmp/retry-preview-hd.mp4")
        var resolvedURL: URL?
        var prepareCallCount = 0
        let controller = WallpaperDetailPreviewController(
            resolveLocalHDURL: { resolvedURL },
            prepareHD: {
                prepareCallCount += 1
                if prepareCallCount == 2 {
                    resolvedURL = expectedURL
                    return true
                }
                return false
            }
        )

        await controller.loadPreview()

        XCTAssertEqual(controller.state, .failed("HD preview download failed"))
        XCTAssertFalse(controller.isLoadingOverlayVisible)

        await controller.retry()

        XCTAssertEqual(prepareCallCount, 2)
        XCTAssertEqual(controller.state, .playingHD(expectedURL))
    }

    func testOlderOverlappingLoadCompletionDoesNotOverrideNewerSuccess() async throws {
        let expectedURL = URL(fileURLWithPath: "/tmp/overlap-preview-hd.mp4")
        let preparation = ControllablePreparation()
        var resolvedURL: URL?
        let controller = WallpaperDetailPreviewController(
            resolveLocalHDURL: { resolvedURL },
            prepareHD: {
                await preparation.prepare()
            }
        )

        let firstLoad = Task {
            await controller.loadPreview()
        }
        try await waitUntil { await preparation.callCount == 1 }

        let secondLoad = Task {
            await controller.retry()
        }
        try await waitUntil { await preparation.callCount == 2 }

        resolvedURL = expectedURL
        await preparation.resumeCall(at: 1, with: true)
        await secondLoad.value

        XCTAssertEqual(controller.state, .playingHD(expectedURL))
        XCTAssertTrue(controller.isLoadingOverlayVisible)

        resolvedURL = nil
        await preparation.resumeCall(at: 0, with: false)
        await firstLoad.value

        XCTAssertEqual(controller.state, .playingHD(expectedURL))
        XCTAssertTrue(controller.isLoadingOverlayVisible)
    }

    func testOlderDisplayReadyCallbackDoesNotHideOverlayForNewerPreviewRequest() async throws {
        let firstURL = URL(fileURLWithPath: "/tmp/first-preview-hd.mp4")
        let secondURL = URL(fileURLWithPath: "/tmp/second-preview-hd.mp4")
        var resolvedURL = firstURL
        let controller = WallpaperDetailPreviewController(
            resolveLocalHDURL: { resolvedURL },
            prepareHD: {
                XCTFail("prepareHD should not be called for cached previews")
                return false
            }
        )

        await controller.loadPreview()
        let firstToken = try XCTUnwrap(controller.activePlaybackRequestToken)

        resolvedURL = secondURL
        await controller.retry()
        let secondToken = try XCTUnwrap(controller.activePlaybackRequestToken)

        XCTAssertNotEqual(firstToken, secondToken)
        XCTAssertEqual(controller.state, .playingHD(secondURL))
        XCTAssertTrue(controller.isLoadingOverlayVisible)

        controller.markDisplayReady(for: firstToken)

        XCTAssertTrue(controller.isLoadingOverlayVisible)

        controller.markDisplayReady(for: secondToken)

        XCTAssertFalse(controller.isLoadingOverlayVisible)
    }

    private func waitUntil(
        timeoutMS: UInt64 = 500,
        file: StaticString = #filePath,
        line: UInt = #line,
        condition: @escaping () async -> Bool
    ) async throws {
        let iterations = Int(timeoutMS / 10)
        for _ in 0 ..< iterations {
            if await condition() {
                return
            }
            try await Task.sleep(for: .milliseconds(10))
        }
        XCTFail("Condition not met within timeout", file: file, line: line)
    }
}

private actor ControllablePreparation {
    private var continuations: [CheckedContinuation<Bool, Never>] = []
    private(set) var callCount = 0

    func prepare() async -> Bool {
        callCount += 1
        return await withCheckedContinuation { continuation in
            continuations.append(continuation)
        }
    }

    func resumeCall(at index: Int, with result: Bool) {
        continuations[index].resume(returning: result)
    }
}
