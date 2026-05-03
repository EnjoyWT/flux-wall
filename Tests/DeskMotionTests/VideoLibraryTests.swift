import XCTest
@testable import DeskMotion

final class VideoLibraryTests: XCTestCase {
    func testFindsMP4FilesSortedByName() throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        let nested = root.appendingPathComponent("nested", isDirectory: true)
        try FileManager.default.createDirectory(at: nested, withIntermediateDirectories: true)
        try Data().write(to: nested.appendingPathComponent("b.mp4"))
        try Data().write(to: root.appendingPathComponent("a.MP4"))
        try Data().write(to: root.appendingPathComponent("poster.webp"))
        defer { try? FileManager.default.removeItem(at: root) }

        let videos = VideoLibrary.videoFiles(in: root)

        XCTAssertEqual(videos.map(\.lastPathComponent), ["a.MP4", "b.mp4"])
    }

    func testUsesEnvironmentVideoDirectoryOverride() {
        let path = "/tmp/deskmotion-videos"

        let directory = VideoLibrary.defaultVideoDirectory(
            environment: ["DESKMOTION_VIDEO_DIR": path]
        )

        XCTAssertEqual(directory.path, path)
    }
}
