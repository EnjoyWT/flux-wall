import Foundation

@MainActor
public protocol WallpaperControlling: AnyObject {
    func start(videoURL: URL)
    func setVideo(_ videoURL: URL)
    func pause()
    func resume()
    func reloadScreens()
    func stop()
}

extension WallpaperEngine: WallpaperControlling {}
