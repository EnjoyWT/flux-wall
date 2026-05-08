import AppKit
import XCTest
@testable import FluxWallApp

final class AppIconAssetTests: XCTestCase {
    func testAppIconCanvasesHaveTransparentCorners() throws {
        for path in [
            "Resources/AppIcon/FluxWall-master.png",
            "Sources/FluxWallApp/Resources/AppIcon.png"
        ] {
            let bitmap = try loadBitmap(path)
            let transparentSamples = [
                (0, 0),
                (16, 16),
                (32, 32),
                (51, 51),
                (bitmap.pixelsWide - 1, bitmap.pixelsHigh - 1)
            ]

            for (x, y) in transparentSamples {
                XCTAssertLessThanOrEqual(
                    alpha(atX: x, y: y, in: bitmap),
                    0.01,
                    "\(path) should not paint background pixels at (\(x), \(y))"
                )
            }

            XCTAssertGreaterThan(
                alpha(atX: bitmap.pixelsWide / 2, y: bitmap.pixelsHigh / 2, in: bitmap),
                0.99,
                "\(path) should keep opaque icon artwork in the center"
            )
        }
    }

    @MainActor
    func testStatusBarIconIsTemplateBrandArtwork() {
        let image = FluxWallStatusBarIcon.makeImage()

        XCTAssertTrue(image.isTemplate)
        XCTAssertEqual(image.size.width, 18)
        XCTAssertEqual(image.size.height, 18)
        XCTAssertNotNil(image.tiffRepresentation)
    }

    func testStatusBarUsesFluxWallIconInsteadOfPlaceholderSymbol() throws {
        let source = try String(
            contentsOf: repoRootURL().appendingPathComponent("Sources/FluxWallApp/FluxWallAppDelegate.swift"),
            encoding: .utf8
        )

        XCTAssertTrue(source.contains("NSStatusItem.squareLength"))
        XCTAssertTrue(source.contains("FluxWallStatusBarIcon.makeImage()"))
        XCTAssertFalse(source.contains("play.rectangle"))
    }

    private func loadBitmap(_ relativePath: String) throws -> NSBitmapImageRep {
        let url = repoRootURL().appendingPathComponent(relativePath)
        let data = try Data(contentsOf: url)
        let image = try XCTUnwrap(NSImage(data: data))
        let tiff = try XCTUnwrap(image.tiffRepresentation)
        return try XCTUnwrap(NSBitmapImageRep(data: tiff))
    }

    private func alpha(atX x: Int, y: Int, in bitmap: NSBitmapImageRep) -> CGFloat {
        bitmap.colorAt(x: x, y: y)?.alphaComponent ?? 0
    }

    private func repoRootURL() -> URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
    }
}
