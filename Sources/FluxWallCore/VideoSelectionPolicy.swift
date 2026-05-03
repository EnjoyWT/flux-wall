import Foundation

public struct VideoSelectionResult: Equatable {
    public let selection: URL?
    public let shouldStart: Bool
}

public enum VideoSelectionPolicy {
    public static func reconcile(
        videos: [URL],
        currentSelection: URL?,
        forceStart: Bool
    ) -> VideoSelectionResult {
        guard !videos.isEmpty else {
            return VideoSelectionResult(selection: nil, shouldStart: false)
        }

        if let currentSelection, videos.contains(currentSelection) {
            return VideoSelectionResult(selection: currentSelection, shouldStart: forceStart)
        }

        return VideoSelectionResult(selection: videos[0], shouldStart: true)
    }
}
