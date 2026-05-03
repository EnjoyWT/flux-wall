import XCTest
@testable import FluxWallCore

final class VideoMenuTitleTests: XCTestCase {
    func testUsesFileNameWithoutExtensionForMenuTitle() {
        let url = URL(fileURLWithPath: "/tmp/488658547965491.mp4")

        XCTAssertEqual(VideoMenuTitle.title(for: url), "488658547965491")
    }
}
