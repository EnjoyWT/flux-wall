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

    func testXcodeAppTargetUsesFluxWallIconResource() throws {
        let projectSource = try String(contentsOf: projectFileURL(), encoding: .utf8)
        let infoData = try Data(contentsOf: infoPlistURL())
        let infoPlist = try XCTUnwrap(
            PropertyListSerialization.propertyList(from: infoData, options: [], format: nil) as? [String: Any]
        )

        XCTAssertEqual(infoPlist["CFBundleIconFile"] as? String, "FluxWall")
        XCTAssertTrue(projectSource.contains("FluxWall.icns in Resources"))
        XCTAssertTrue(projectSource.contains("path = ../../../Resources/AppIcon/FluxWall.icns"))
        XCTAssertFalse(projectSource.contains("ASSETCATALOG_COMPILER_APPICON_NAME"))
    }

    private func projectFileURL() -> URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent("FluxWall.xcodeproj/project.pbxproj")
    }

    private func infoPlistURL() -> URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent("Xcode/FluxWall-Info.plist")
    }
}
