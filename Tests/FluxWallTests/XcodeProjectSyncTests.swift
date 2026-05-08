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

    func testGeneratedAppSupportsMacOSSonoma14() throws {
        let projectRoot = projectRootURL()
        let packageSource = try String(contentsOf: projectRoot.appendingPathComponent("Package.swift"), encoding: .utf8)
        let projectYAML = try String(contentsOf: projectRoot.appendingPathComponent("project.yml"), encoding: .utf8)
        let projectSource = try String(contentsOf: projectFileURL(), encoding: .utf8)
        let packageAppScript = try String(contentsOf: projectRoot.appendingPathComponent("Scripts/package_app.sh"), encoding: .utf8)
        let packageSaverScript = try String(contentsOf: projectRoot.appendingPathComponent("Scripts/package_saver.sh"), encoding: .utf8)
        let appInfo = try infoPlist(at: projectRoot.appendingPathComponent("Xcode/FluxWall-Info.plist"))
        let coreInfo = try infoPlist(at: projectRoot.appendingPathComponent("Xcode/FluxWallCore-Info.plist"))

        XCTAssertTrue(packageSource.contains(".macOS(.v14)"))
        XCTAssertTrue(projectYAML.contains("macOS: \"14.0\""))
        XCTAssertTrue(projectYAML.contains("MACOSX_DEPLOYMENT_TARGET: \"14.0\""))
        XCTAssertTrue(projectYAML.contains("LSMinimumSystemVersion: \"14.0\""))
        XCTAssertTrue(projectSource.contains("MACOSX_DEPLOYMENT_TARGET = 14.0;"))
        XCTAssertEqual(appInfo["LSMinimumSystemVersion"] as? String, "14.0")
        XCTAssertEqual(coreInfo["LSMinimumSystemVersion"] as? String, "14.0")
        XCTAssertTrue(packageAppScript.contains("<string>14.0</string>"))
        XCTAssertTrue(packageSaverScript.contains("-mmacosx-version-min=14.0"))
        XCTAssertTrue(packageSaverScript.contains("<string>14.0</string>"))
    }

    private func projectFileURL() -> URL {
        projectRootURL().appendingPathComponent("FluxWall.xcodeproj/project.pbxproj")
    }

    private func infoPlistURL() -> URL {
        projectRootURL().appendingPathComponent("Xcode/FluxWall-Info.plist")
    }

    private func projectRootURL() -> URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
    }

    private func infoPlist(at url: URL) throws -> [String: Any] {
        let data = try Data(contentsOf: url)
        return try XCTUnwrap(
            PropertyListSerialization.propertyList(from: data, options: [], format: nil) as? [String: Any]
        )
    }
}
