import Foundation
import AVFoundation
import AppKit

public final class CustomVideoManager {
    @MainActor
    public static let shared = CustomVideoManager()
    
    public let customVideosDirectory: URL
    public let thumbnailsDirectory: URL
    
    private let fileManager: FileManager
    
    public init(fileManager: FileManager = .default) {
        self.fileManager = fileManager
        
        let appSupport = fileManager.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
            .appendingPathComponent("FluxWall", isDirectory: true)
        
        self.customVideosDirectory = appSupport.appendingPathComponent("CustomVideos", isDirectory: true)
        self.thumbnailsDirectory = appSupport.appendingPathComponent("Thumbnails", isDirectory: true)
        
        try? fileManager.createDirectory(at: customVideosDirectory, withIntermediateDirectories: true)
        try? fileManager.createDirectory(at: thumbnailsDirectory, withIntermediateDirectories: true)
    }
    
    public func importVideo(from sourceURL: URL) throws -> URL {
        let destinationURL = customVideosDirectory.appendingPathComponent(sourceURL.lastPathComponent)
        
        if fileManager.fileExists(atPath: destinationURL.path) {
            try fileManager.removeItem(at: destinationURL)
        }
        
        try fileManager.copyItem(at: sourceURL, to: destinationURL)
        
        // Generate thumbnail
        _ = try generateThumbnail(for: destinationURL)
        
        return destinationURL
    }
    
    public func loadCustomVideos() -> [WallspaceWallpaperItem] {
        let files = (try? fileManager.contentsOfDirectory(at: customVideosDirectory, includingPropertiesForKeys: nil)) ?? []
        return files
            .filter { $0.pathExtension.lowercased() == "mp4" || $0.pathExtension.lowercased() == "mov" }
            .map { url in
                let id = "custom_\(url.lastPathComponent)"
                let title = url.deletingPathExtension().lastPathComponent
                let thumbnailURL = thumbnailsDirectory.appendingPathComponent("\(title).jpg")
                
                if !fileManager.fileExists(atPath: thumbnailURL.path) {
                    _ = try? generateThumbnail(for: url)
                }
                
                return WallspaceWallpaperItem(
                    id: id,
                    title: title,
                    posterURL: thumbnailURL,
                    previewURL: url,
                    previewHDURL: url,
                    masterURL: url
                )
            }
    }
    
    public func generateThumbnail(for videoURL: URL) throws -> URL {
        let asset = AVAsset(url: videoURL)
        let generator = AVAssetImageGenerator(asset: asset)
        generator.appliesPreferredTrackTransform = true
        generator.requestedTimeToleranceBefore = .zero
        generator.requestedTimeToleranceAfter = .zero
        
        let time = CMTime(seconds: 0, preferredTimescale: 600)
        let imageRef = try generator.copyCGImage(at: time, actualTime: nil)
        let image = NSImage(cgImage: imageRef, size: .zero)
        
        let thumbnailURL = thumbnailsDirectory.appendingPathComponent("\(videoURL.deletingPathExtension().lastPathComponent).jpg")
        
        if let data = image.tiffRepresentation,
           let bitmap = NSBitmapImageRep(data: data),
           let jpegData = bitmap.representation(using: .jpeg, properties: [:]) {
            try jpegData.write(to: thumbnailURL)
        }
        
        return thumbnailURL
    }
}
