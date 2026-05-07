import Foundation

public enum FluxWallCachePaths {
    public static let root = URL(fileURLWithPath: NSHomeDirectory())
        .appendingPathComponent("Library/Caches/FluxWall", isDirectory: true)

    public static let imagesRoot = root.appendingPathComponent("images", isDirectory: true)
    public static let postersRoot = imagesRoot.appendingPathComponent("posters", isDirectory: true)
    public static let wallpapersRoot = root.appendingPathComponent("Wallpapers", isDirectory: true)
    public static let videosRoot = root.appendingPathComponent("videos", isDirectory: true)
    public static let previewDirectory = videosRoot.appendingPathComponent("preview", isDirectory: true)
    public static let previewHDDirectory = videosRoot.appendingPathComponent("previewhd", isDirectory: true)
}

public enum VideoLibrary {
    public static let defaultFluxWallCache = FluxWallCachePaths.previewHDDirectory

    public static func defaultVideoDirectory(
        environment: [String: String] = ProcessInfo.processInfo.environment
    ) -> URL {
        guard let override = environment["FLUXWALL_VIDEO_DIR"],
              !override.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        else {
            return defaultFluxWallCache
        }

        return URL(
            fileURLWithPath: NSString(string: override).expandingTildeInPath,
            isDirectory: true
        )
    }

    public static func videoFiles(in directory: URL? = nil) -> [URL] {
        let directory = directory ?? defaultVideoDirectory()
        guard directory.isFileURL else {
            return []
        }

        let resourceKeys: Set<URLResourceKey> = [.isRegularFileKey, .isHiddenKey]
        guard let enumerator = FileManager.default.enumerator(
            at: directory,
            includingPropertiesForKeys: Array(resourceKeys),
            options: [.skipsHiddenFiles, .skipsPackageDescendants]
        ) else {
            return []
        }

        return enumerator
            .compactMap { ($0 as? URL)?.standardizedFileURL }
            .filter { url in
                guard url.pathExtension.lowercased() == "mp4" else {
                    return false
                }

                let values = try? url.resourceValues(forKeys: resourceKeys)
                return values?.isRegularFile == true && values?.isHidden != true
            }
            .sorted { lhs, rhs in
                lhs.lastPathComponent.localizedStandardCompare(rhs.lastPathComponent) == .orderedAscending
            }
    }
}
