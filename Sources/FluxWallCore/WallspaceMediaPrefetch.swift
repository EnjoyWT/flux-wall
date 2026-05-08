import Foundation

public protocol WallspaceMediaPrefetching: Sendable {
    func prefetchPoster(for item: WallspaceWallpaperItem) async
    func prefetchPreview(for item: WallspaceWallpaperItem) async
    func prefetchPreviewHD(for item: WallspaceWallpaperItem) async
    func prefetchPosters(for items: [WallspaceWallpaperItem]) async
    func prefetchCatalogHomeAssets(for catalog: WallspaceWallpaperCatalog) async
}

public extension WallspaceWallpaperItem {
    func resolvedPosterURL(
        cacheRoot: URL = FluxWallCachePaths.root,
        fileManager: FileManager = .default
    ) -> URL? {
        if let candidate = localPosterURL(cacheRoot: cacheRoot, fileManager: fileManager) {
            return candidate
        }

        if let posterURL, posterURL.isFileURL, fileManager.fileExists(atPath: posterURL.path) {
            return posterURL.standardizedFileURL
        }

        return posterURL
    }

    func resolvedPlayablePreviewURL(
        preferHD: Bool,
        cacheRoot: URL = FluxWallCachePaths.root,
        fileManager: FileManager = .default
    ) -> URL? {
        let directories = preferHD
            ? [FluxWallCachePaths.previewHDDirectory, FluxWallCachePaths.previewDirectory]
            : [FluxWallCachePaths.previewDirectory, FluxWallCachePaths.previewHDDirectory]

        for directory in directories {
            let candidate = cacheRoot
                .appendingPathComponent(directory.lastPathComponent, isDirectory: true)
                .appendingPathComponent("\(id).mp4")
            if fileManager.fileExists(atPath: candidate.path) {
                return candidate.standardizedFileURL
            }
        }

        let remotePreference = preferHD ? (previewHDURL ?? previewURL) : (previewURL ?? previewHDURL)
        if let remotePreference, remotePreference.isFileURL, fileManager.fileExists(atPath: remotePreference.path) {
            return remotePreference.standardizedFileURL
        }

        return nil
    }

    func resolvedMasterURL(
        cacheRoot: URL = FluxWallCachePaths.root,
        fileManager: FileManager = .default
    ) -> URL? {
        let candidate = cacheRoot.appendingPathComponent("Wallpapers/\(id).mp4")
        if fileManager.fileExists(atPath: candidate.path) {
            return candidate.standardizedFileURL
        }

        if let masterURL, masterURL.isFileURL, fileManager.fileExists(atPath: masterURL.path) {
            return masterURL.standardizedFileURL
        }

        return masterURL
    }

    private func localPosterURL(
        cacheRoot: URL,
        fileManager: FileManager
    ) -> URL? {
        let directories = [
            cacheRoot.appendingPathComponent("images/posters", isDirectory: true),
            cacheRoot.appendingPathComponent("images/thumbnails", isDirectory: true)
        ]
        let extensions = ["webp", "png", "jpg", "jpeg"]

        for directory in directories {
            for ext in extensions {
                let candidate = directory.appendingPathComponent("\(id).\(ext)")
                if fileManager.fileExists(atPath: candidate.path) {
                    return candidate.standardizedFileURL
                }
            }
        }

        return nil
    }
}

public actor WallspaceMediaPrefetchService: WallspaceMediaPrefetching {
    private let session: WallspaceHTTPSession
    private let cacheRoot: URL
    private let fileManager: FileManager
    private var activeDownloads: Set<String> = []

    public init(
        session: WallspaceHTTPSession = URLSession.shared,
        cacheRoot: URL = FluxWallCachePaths.root,
        fileManager: FileManager = .default
    ) {
        self.session = session
        self.cacheRoot = cacheRoot
        self.fileManager = fileManager
    }

    public func prefetchPoster(for item: WallspaceWallpaperItem) async {
        await cacheRemoteAsset(
            sourceURL: item.posterURL,
            destinationURL: cacheRoot.appendingPathComponent("images/posters/\(item.id).webp"),
            key: "poster:\(item.id)"
        )
    }

    public func prefetchPreview(for item: WallspaceWallpaperItem) async {
        await cacheRemoteAsset(
            sourceURL: item.previewURL,
            destinationURL: cacheRoot.appendingPathComponent("videos/preview/\(item.id).mp4"),
            key: "preview:\(item.id)"
        )
    }

    public func prefetchPreviewHD(for item: WallspaceWallpaperItem) async {
        guard let url = item.previewHDURL else {
            print("⚠️ No Preview HD URL for \(item.id)")
            return 
        }
        print("🚀 Starting download for Preview HD: \(item.id)")
        await cacheRemoteAsset(
            sourceURL: url,
            destinationURL: cacheRoot.appendingPathComponent("videos/previewhd/\(item.id).mp4"),
            key: "previewhd:\(item.id)"
        )
    }

    public func prefetchPosters(for items: [WallspaceWallpaperItem]) async {
        for item in items {
            await prefetchPoster(for: item)
        }
    }

    public func prefetchCatalogHomeAssets(for catalog: WallspaceWallpaperCatalog) async {
        for item in catalog.heroCarousel.items {
            await prefetchPoster(for: item)
            await prefetchPreview(for: item)
            await prefetchPreviewHD(for: item)
        }

        await prefetchPosters(for: catalog.editorsPick.items)
        await prefetchPosters(for: catalog.trending.items)
    }

    private func cacheRemoteAsset(
        sourceURL: URL?,
        destinationURL: URL,
        key: String
    ) async {
        guard let sourceURL else {
            return
        }
        guard !sourceURL.isFileURL else {
            return
        }
        guard !fileManager.fileExists(atPath: destinationURL.path) else {
            return
        }
        guard activeDownloads.insert(key).inserted else {
            return
        }
        defer {
            activeDownloads.remove(key)
        }

        do {
            try fileManager.createDirectory(
                at: destinationURL.deletingLastPathComponent(),
                withIntermediateDirectories: true
            )

            let (temporaryURL, response) = try await session.download(from: sourceURL)
            if let httpResponse = response as? HTTPURLResponse,
               !(200 ..< 300).contains(httpResponse.statusCode) {
                return
            }

            print("✅ Successfully cached asset for \(key) to \(destinationURL.lastPathComponent)")
            if fileManager.fileExists(atPath: destinationURL.path) {
                try fileManager.removeItem(at: destinationURL)
            }
            try fileManager.copyItem(at: temporaryURL, to: destinationURL)
        } catch {
            print("❌ Failed to cache asset for \(key): \(error)")
            return
        }
    }
}
