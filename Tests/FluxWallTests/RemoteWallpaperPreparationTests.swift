import XCTest
@testable import FluxWallCore

final class RemoteWallpaperPreparationTests: XCTestCase {
    func testProgressiveURLSessionDownloadReturnsReadableFileAfterCompletion() async throws {
        let cacheRoot = try makeCacheRoot()
        let sourceURL = cacheRoot.appendingPathComponent("source-video.mp4")
        try Data("progressive-video".utf8).write(to: sourceURL)
        let progressRecorder = ProgressRecorder()

        let (downloadedURL, _) = try await URLSession.shared.download(from: sourceURL) { progress in
            Task {
                await progressRecorder.record(progress)
            }
        }
        addTeardownBlock {
            try? FileManager.default.removeItem(at: downloadedURL)
        }

        XCTAssertTrue(FileManager.default.fileExists(atPath: downloadedURL.path))
        XCTAssertEqual(try Data(contentsOf: downloadedURL), Data("progressive-video".utf8))
        let didReportCompletion = await progressRecorder.contains(1)
        XCTAssertTrue(didReportCompletion)
    }

    func testPreparationPrefersMasterURLBeforePreviewURLInSource() throws {
        let source = try String(contentsOf: remoteWallpaperPreparationSourceURL(), encoding: .utf8)

        XCTAssertTrue(source.contains("item.masterURL ?? item.previewURL"))
    }

    func testReturnsExistingPreparedVideoWithoutDownloading() async throws {
        let cacheRoot = try makeCacheRoot()
        let preparedURL = cacheRoot
            .appendingPathComponent("Wallpapers", isDirectory: true)
            .appendingPathComponent("111.mp4")
        try FileManager.default.createDirectory(at: preparedURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data("existing".utf8).write(to: preparedURL)

        let session = FakeWallspaceHTTPSession()
        let service = RemoteWallpaperPreparationService(session: session, cacheRoot: cacheRoot)
        let item = WallspaceWallpaperItem(
            id: "111",
            title: "Existing Wallpaper",
            previewURL: URL(string: "https://media.example.test/wallpaper/111/previewhd.mp4")
        )

        let localURL = try await service.prepareVideo(for: item)

        XCTAssertEqual(localURL.standardizedFileURL, preparedURL.standardizedFileURL)
        XCTAssertTrue(session.downloadedURLs.isEmpty)
    }

    func testDownloadsWallpaperVideoIntoWallpapersCache() async throws {
        let cacheRoot = try makeCacheRoot()
        let downloadFile = cacheRoot.appendingPathComponent("temp-download.mp4")
        try Data("remote-video".utf8).write(to: downloadFile)

        let session = FakeWallspaceHTTPSession(downloadFileURL: downloadFile)
        let service = RemoteWallpaperPreparationService(session: session, cacheRoot: cacheRoot)
        let item = WallspaceWallpaperItem(
            id: "222",
            title: "Remote Wallpaper",
            previewURL: URL(string: "https://media.example.test/wallpaper/222/previewhd.mp4")
        )

        let localURL = try await service.prepareVideo(for: item)

        XCTAssertEqual(session.downloadedURLs.map(\.absoluteString), ["https://media.example.test/wallpaper/222/previewhd.mp4"])
        XCTAssertEqual(localURL.lastPathComponent, "222.mp4")
        XCTAssertEqual(localURL.deletingLastPathComponent().lastPathComponent, "Wallpapers")
        XCTAssertTrue(FileManager.default.fileExists(atPath: localURL.path))
        XCTAssertEqual(try Data(contentsOf: localURL), Data("remote-video".utf8))
    }

    func testDownloadsMasterURLInsteadOfPreviewURLWhenBothExist() async throws {
        let cacheRoot = try makeCacheRoot()
        let downloadFile = cacheRoot.appendingPathComponent("temp-master-download.mp4")
        try Data("master-video".utf8).write(to: downloadFile)

        let session = FakeWallspaceHTTPSession(downloadFileURL: downloadFile)
        let service = RemoteWallpaperPreparationService(session: session, cacheRoot: cacheRoot)
        let item = WallspaceWallpaperItem(
            id: "333",
            title: "Master Wallpaper",
            previewURL: URL(string: "https://media.example.test/wallpaper/333/previewhd.mp4"),
            masterURL: URL(string: "https://media.example.test/wallpaper/333/master.mp4")
        )

        let localURL = try await service.prepareVideo(for: item)

        XCTAssertEqual(session.downloadedURLs.map(\.absoluteString), ["https://media.example.test/wallpaper/333/master.mp4"])
        XCTAssertEqual(localURL.deletingLastPathComponent().lastPathComponent, "Wallpapers")
        XCTAssertEqual(try Data(contentsOf: localURL), Data("master-video".utf8))
    }

    func testDoesNotReusePreviewHDCacheWhenMasterWallpaperIsRequired() async throws {
        let cacheRoot = try makeCacheRoot()
        let previewHDURL = cacheRoot.appendingPathComponent("videos/previewhd/444.mp4")
        try FileManager.default.createDirectory(at: previewHDURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data("previewhd-video".utf8).write(to: previewHDURL)

        let downloadFile = cacheRoot.appendingPathComponent("temp-master-download-444.mp4")
        try Data("master-video".utf8).write(to: downloadFile)

        let session = FakeWallspaceHTTPSession(downloadFileURL: downloadFile)
        let service = RemoteWallpaperPreparationService(session: session, cacheRoot: cacheRoot)
        let item = WallspaceWallpaperItem(
            id: "444",
            title: "Master Required",
            previewURL: URL(string: "https://media.example.test/wallpaper/444/previewhd.mp4"),
            masterURL: URL(string: "https://media.example.test/wallpaper/444/master.mp4")
        )

        let localURL = try await service.prepareVideo(for: item)

        XCTAssertEqual(session.downloadedURLs.map(\.absoluteString), ["https://media.example.test/wallpaper/444/master.mp4"])
        XCTAssertEqual(localURL.deletingLastPathComponent().lastPathComponent, "Wallpapers")
        XCTAssertEqual(try Data(contentsOf: localURL), Data("master-video".utf8))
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

    private func remoteWallpaperPreparationSourceURL() -> URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent("Sources/FluxWallCore/RemoteWallpaperPreparation.swift")
    }
}

private actor ProgressRecorder {
    private var values: [Double] = []

    func record(_ value: Double) {
        values.append(value)
    }

    func contains(_ value: Double) -> Bool {
        values.contains(value)
    }
}

private final class FakeWallspaceHTTPSession: WallspaceHTTPSession, @unchecked Sendable {
    private(set) var requests: [URLRequest] = []
    private(set) var downloadedURLs: [URL] = []

    let responseData: Data
    let response: URLResponse
    let downloadFileURL: URL?

    init(
        responseData: Data = Data(),
        response: URLResponse = HTTPURLResponse(
            url: URL(string: "https://api.example.test")!,
            statusCode: 200,
            httpVersion: nil,
            headerFields: nil
        )!,
        downloadFileURL: URL? = nil
    ) {
        self.responseData = responseData
        self.response = response
        self.downloadFileURL = downloadFileURL
    }

    func data(for request: URLRequest) async throws -> (Data, URLResponse) {
        requests.append(request)
        return (responseData, response)
    }

    func download(from url: URL) async throws -> (URL, URLResponse) {
        downloadedURLs.append(url)
        let fileURL = try XCTUnwrap(downloadFileURL)
        return (fileURL, response)
    }

    func download(from url: URL, progress: (@Sendable (Double) -> Void)?) async throws -> (URL, URLResponse) {
        progress?(1)
        return try await download(from: url)
    }
}
