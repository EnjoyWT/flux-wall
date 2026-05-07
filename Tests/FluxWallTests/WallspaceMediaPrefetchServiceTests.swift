import Foundation
import XCTest
@testable import FluxWallCore

final class WallspaceMediaPrefetchServiceTests: XCTestCase {
    func testPrefetchPosterStoresWallpaperKeyAsWebPInImagesPosters() async throws {
        let cacheRoot = try makeCacheRoot()
        let downloadFile = cacheRoot.appendingPathComponent("poster-source.webp")
        try Data("poster".utf8).write(to: downloadFile)

        let session = StubHTTPSession(downloads: [
            "https://media.example.test/wallpaper/258458491693704/poster.webp": (downloadFile, 200)
        ])
        let service = WallspaceMediaPrefetchService(session: session, cacheRoot: cacheRoot)
        let item = WallspaceWallpaperItem(
            id: "258458491693704",
            title: "Poster",
            posterURL: URL(string: "https://media.example.test/wallpaper/258458491693704/poster.webp")
        )

        await service.prefetchPoster(for: item)

        let cachedPoster = cacheRoot.appendingPathComponent("images/posters/258458491693704.webp")
        XCTAssertEqual(try Data(contentsOf: cachedPoster), Data("poster".utf8))
        let downloadedURLs = await session.recordedDownloadedURLs()
        XCTAssertEqual(downloadedURLs, ["https://media.example.test/wallpaper/258458491693704/poster.webp"])
    }

    func testPrefetchPreviewAssetsStorePreviewAndPreviewHDSeparately() async throws {
        let cacheRoot = try makeCacheRoot()
        let previewFile = cacheRoot.appendingPathComponent("preview-source.mp4")
        let previewHDFile = cacheRoot.appendingPathComponent("previewhd-source.mp4")
        try Data("preview".utf8).write(to: previewFile)
        try Data("previewhd".utf8).write(to: previewHDFile)

        let session = StubHTTPSession(downloads: [
            "https://media.example.test/wallpaper/444/preview.mp4": (previewFile, 200),
            "https://media.example.test/wallpaper/444/previewhd.mp4": (previewHDFile, 200)
        ])
        let service = WallspaceMediaPrefetchService(session: session, cacheRoot: cacheRoot)
        let item = WallspaceWallpaperItem(
            id: "444",
            title: "Motion",
            previewURL: URL(string: "https://media.example.test/wallpaper/444/preview.mp4"),
            previewHDURL: URL(string: "https://media.example.test/wallpaper/444/previewhd.mp4")
        )

        await service.prefetchPreview(for: item)
        await service.prefetchPreviewHD(for: item)

        XCTAssertEqual(try Data(contentsOf: cacheRoot.appendingPathComponent("videos/preview/444.mp4")), Data("preview".utf8))
        XCTAssertEqual(try Data(contentsOf: cacheRoot.appendingPathComponent("videos/previewhd/444.mp4")), Data("previewhd".utf8))
        let downloadedURLs = await session.recordedDownloadedURLs()
        XCTAssertEqual(
            downloadedURLs,
            [
                "https://media.example.test/wallpaper/444/preview.mp4",
                "https://media.example.test/wallpaper/444/previewhd.mp4"
            ]
        )
    }

    private func makeCacheRoot() throws -> URL {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        addTeardownBlock {
            try? FileManager.default.removeItem(at: url)
        }
        return url
    }
}

private actor StubHTTPSession: WallspaceHTTPSession {
    private let downloads: [String: (URL, Int)]
    private var downloadedURLs: [String] = []

    init(downloads: [String: (URL, Int)]) {
        self.downloads = downloads
    }

    func data(for request: URLRequest) async throws -> (Data, URLResponse) {
        throw NSError(domain: "StubHTTPSession", code: 1)
    }

    func download(from url: URL) async throws -> (URL, URLResponse) {
        downloadedURLs.append(url.absoluteString)
        guard let entry = downloads[url.absoluteString] else {
            throw NSError(domain: "StubHTTPSession", code: 404)
        }
        return (
            entry.0,
            HTTPURLResponse(url: url, statusCode: entry.1, httpVersion: nil, headerFields: nil)!
        )
    }

    func download(from url: URL, progress: (@Sendable (Double) -> Void)?) async throws -> (URL, URLResponse) {
        progress?(1)
        return try await download(from: url)
    }

    func recordedDownloadedURLs() -> [String] {
        downloadedURLs
    }
}
