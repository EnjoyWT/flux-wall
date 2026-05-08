import XCTest

final class XcodeProjectSyncTests: XCTestCase {
    func testXcodeProjectIncludesWallspaceMediaPrefetchSource() throws {
        let source = try String(contentsOf: projectFileURL(), encoding: .utf8)

        XCTAssertTrue(source.contains("WallspaceMediaPrefetch.swift"))
    }

    func testXcodeProjectIncludesFluxWallCardSource() throws {
        let source = try String(contentsOf: projectFileURL(), encoding: .utf8)

        XCTAssertTrue(source.contains("FluxWallCard.swift"))
    }

    private func projectFileURL() -> URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent("FluxWall.xcodeproj/project.pbxproj")
    }
}
