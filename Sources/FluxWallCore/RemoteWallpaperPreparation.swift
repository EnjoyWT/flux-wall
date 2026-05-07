import Foundation

public protocol WallpaperPreparing: Sendable {
    func prepareVideo(
        for item: WallspaceWallpaperItem,
        onProgress: (@Sendable (Double) -> Void)?
    ) async throws -> URL
}

public final class RemoteWallpaperPreparationService: @unchecked Sendable {
    private let session: WallspaceHTTPSession
    private let cacheRoot: URL
    private let fileManager: FileManager

    public init(
        session: WallspaceHTTPSession = URLSession.shared,
        cacheRoot: URL = WallspaceCacheCatalogLoader.defaultCacheRoot,
        fileManager: FileManager = .default
    ) {
        self.session = session
        self.cacheRoot = cacheRoot
        self.fileManager = fileManager
    }

    public func prepareVideo(for item: WallspaceWallpaperItem) async throws -> URL {
        try await prepareVideo(for: item, onProgress: nil)
    }

    public func prepareVideo(
        for item: WallspaceWallpaperItem,
        onProgress: (@Sendable (Double) -> Void)?
    ) async throws -> URL {
        guard let previewURL = item.masterURL ?? item.previewURL else {
            throw WallspaceAPIError.missingPreviewURL
        }

        if previewURL.isFileURL, fileManager.fileExists(atPath: previewURL.path) {
            return previewURL.standardizedFileURL
        }

        if let existingURL = existingLocalVideoURL(for: item.id, requiresMasterWallpaper: item.masterURL != nil) {
            return existingURL
        }

        let destinationDirectory = cacheRoot.appendingPathComponent("Wallpapers", isDirectory: true)
        try fileManager.createDirectory(at: destinationDirectory, withIntermediateDirectories: true)

        let destinationURL = destinationDirectory
            .appendingPathComponent(item.id)
            .appendingPathExtension("mp4")

        let (temporaryURL, response) = try await session.download(from: previewURL, progress: onProgress)
        if let httpResponse = response as? HTTPURLResponse,
           !(200 ..< 300).contains(httpResponse.statusCode) {
            throw WallspaceAPIError.badStatusCode(httpResponse.statusCode)
        }

        if fileManager.fileExists(atPath: destinationURL.path) {
            try fileManager.removeItem(at: destinationURL)
        }
        try fileManager.copyItem(at: temporaryURL, to: destinationURL)
        onProgress?(1)
        return destinationURL.standardizedFileURL
    }

    private func existingLocalVideoURL(for id: String, requiresMasterWallpaper: Bool) -> URL? {
        let candidates: [URL]
        if requiresMasterWallpaper {
            candidates = [
                cacheRoot.appendingPathComponent("Wallpapers/\(id).mp4")
            ]
        } else {
            candidates = [
                cacheRoot.appendingPathComponent("Wallpapers/\(id).mp4"),
                cacheRoot.appendingPathComponent("videos/previewhd/\(id).mp4"),
                cacheRoot.appendingPathComponent("videos/preview/\(id).mp4"),
                cacheRoot.appendingPathComponent("videos/\(id).mp4")
            ]
        }
        return candidates.first { fileManager.fileExists(atPath: $0.path) }?.standardizedFileURL
    }
}

extension RemoteWallpaperPreparationService: WallpaperPreparing {}
