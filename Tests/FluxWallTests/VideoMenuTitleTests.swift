import XCTest
@testable import FluxWallCore

final class VideoMenuTitleTests: XCTestCase {
    func testUsesFileNameWithoutExtensionForMenuTitle() {
        let url = URL(fileURLWithPath: "/tmp/river-loop.mp4")

        XCTAssertEqual(VideoMenuTitle.title(for: url), "river-loop")
    }

    func testFormatsNumericCacheNamesAsMotionTitles() {
        let url = URL(fileURLWithPath: "/tmp/112059233545580.mp4")

        XCTAssertEqual(VideoMenuTitle.title(for: url), "Motion 580")
    }
}
