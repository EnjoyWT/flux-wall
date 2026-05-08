import XCTest
@testable import FluxWallApp

final class FluxWallPreviewPlayerReadinessTests: XCTestCase {
    func testDisplayReadyGateRequiresBothItemAndLayerReadiness() {
        var gate = FluxWallPreviewPlayerView.DisplayReadyGate()

        XCTAssertFalse(gate.markItemReady())
        XCTAssertTrue(gate.markLayerReady())
    }

    func testPreviewPlayerObservesLayerDisplayReadinessInSource() throws {
        let source = try String(contentsOf: previewPlayerSourceURL(), encoding: .utf8)

        XCTAssertTrue(source.contains("observe(\\.isReadyForDisplay"))
        XCTAssertTrue(source.contains("DisplayReadyGate"))
    }

    private func previewPlayerSourceURL() -> URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent("Sources/FluxWallApp/FluxWallPreviewPlayerView.swift")
    }
}
