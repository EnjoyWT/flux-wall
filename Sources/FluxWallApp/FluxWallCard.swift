import SwiftUI
import FluxWallCore
import Kingfisher

@MainActor
final class WallpaperCardStore: ObservableObject {
    @Published var localVideoURL: URL?
    private let item: WallspaceWallpaperItem
    private let mediaPrefetcher: any WallspaceMediaPrefetching

    init(
        item: WallspaceWallpaperItem,
        mediaPrefetcher: any WallspaceMediaPrefetching = WallspaceMediaPrefetchService()
    ) {
        self.item = item
        self.mediaPrefetcher = mediaPrefetcher
        checkLocalCache()
    }

    func checkLocalCache() {
        // 优先检查 HD 预览，其次是普通预览
        if let url = item.resolvedPlayablePreviewURL(preferHD: false) {
            self.localVideoURL = url
        } else {
            // 如果本地没有，则静默下载
            Task { [item, mediaPrefetcher] in
                // 只缓存列表所需的普通 preview，完成后再从本地缓存取回。
                await mediaPrefetcher.prefetchPreview(for: item)
                let localURL = item.resolvedPlayablePreviewURL(preferHD: false)
                await MainActor.run {
                    self.localVideoURL = localURL
                }
            }
        }
    }
}

public struct FluxWallCard: View {
    let item: WallspaceWallpaperItem
    let isFavorite: Bool
    let toggleFavorite: () -> Void
    let openDetail: () -> Void
    var cardSize: CGSize?

    @StateObject private var store: WallpaperCardStore
    @State private var isHovered = false

    public init(
        item: WallspaceWallpaperItem,
        isFavorite: Bool,
        toggleFavorite: @escaping () -> Void,
        openDetail: @escaping () -> Void,
        cardSize: CGSize? = nil
    ) {
        self.item = item
        self.isFavorite = isFavorite
        self.toggleFavorite = toggleFavorite
        self.openDetail = openDetail
        self.cardSize = cardSize
        self._store = StateObject(wrappedValue: WallpaperCardStore(item: item))
        
        if let size = cardSize {
            print("📦 FluxWallCard created for '\(item.title)' with size: \(Int(size.width))x\(Int(size.height))")
        }
    }

    public var body: some View {
        Button(action: openDetail) {
            ZStack(alignment: .bottomLeading) {
                // 1. 背景层：视频预览或 Poster 图片
                GeometryReader { geo in
                    Group {
                        if isHovered, let videoURL = store.localVideoURL {
                            FluxWallPreviewPlayerView(url: videoURL, isPlaying: true)
                                .transition(.opacity.combined(with: .scale(scale: 1.02)))
                        } else {
                            PosterImageView(url: item.posterURL)
                                .transition(.opacity)
                        }
                    }
                    .frame(width: geo.size.width, height: geo.size.height)
                    .clipped()
                }
                .aspectRatio(16.0 / 9.0, contentMode: .fill)
                .clipShape(RoundedRectangle(cornerRadius: FluxWallVisualDesign.thumbnailCornerRadius, style: .continuous))
                .overlay {
                    // 悬停时的发光边框
                    RoundedRectangle(cornerRadius: FluxWallVisualDesign.thumbnailCornerRadius, style: .continuous)
                        .stroke(.white.opacity(isHovered ? 0.2 : 0.08), lineWidth: 1)
                }

                // 2. 标题层：仅在悬停时显示
                LinearGradient(
                    colors: [.black.opacity(0.6), .clear],
                    startPoint: .bottom,
                    endPoint: .center
                )
                .clipShape(RoundedRectangle(cornerRadius: FluxWallVisualDesign.thumbnailCornerRadius, style: .continuous))
                .opacity(isHovered ? 1.0 : 0)

                VStack(alignment: .leading, spacing: 2) {
                    Text(item.title)
                        .font(.system(size: 14, weight: .bold))
                        .lineLimit(1)
                        .foregroundStyle(.white)
                        .opacity(isHovered ? 1.0 : 0)
                }
                .padding(16)

                // 3. 收藏按钮：右上角
                VStack {
                    HStack {
                        Spacer()
                        IconButton(systemName: isFavorite ? "heart.fill" : "heart", active: isFavorite, action: toggleFavorite)
                            .scaleEffect(0.8)
                            .opacity(isHovered || isFavorite ? 1 : 0)
                    }
                    Spacer()
                }
                .padding(8)
            }
            .scaleEffect(isHovered ? 1.04 : 1.0)
            .shadow(color: .black.opacity(isHovered ? 0.4 : 0.2), radius: isHovered ? 20 : 10, y: isHovered ? 10 : 5)
        }
        .buttonStyle(.plain)
        .frame(width: cardSize?.width, height: cardSize?.height)
        .aspectRatio(16.0 / 9.0, contentMode: .fit)
        .contentShape(RoundedRectangle(cornerRadius: FluxWallVisualDesign.thumbnailCornerRadius, style: .continuous))
        .onHover { isHovered = $0 }
        .animation(.spring(response: 0.4, dampingFraction: 0.75), value: isHovered)
    }
}

// 复用原本的图片加载逻辑
public struct PosterImageView: View {
    public let url: URL?
    public init(url: URL?) {
        self.url = url
    }
    public var body: some View {
        ZStack {
            if let displayURL {
                KFImage(displayURL)
                    .resizable()
                    .placeholder {
                        Rectangle()
                            .fill(Color(white: 0.15))
                        Image(systemName: "photo")
                            .foregroundStyle(.white.opacity(0.2))
                    }
                    .fade(duration: 0.25)
                    .scaledToFill()
            } else {
                Rectangle()
                    .fill(Color(white: 0.15))
                Image(systemName: "photo")
                    .foregroundStyle(.white.opacity(0.2))
            }
        }
    }

    private var displayURL: URL? {
        guard let url else { return nil }
        // 如果是文件 URL，直接返回。Kingfisher 会在后台线程读取它。
        if url.isFileURL { return url }
        
        // 尝试匹配本地缓存的 poster 路径
        let itemID = url.deletingLastPathComponent().lastPathComponent
        let cachedPoster = FluxWallCachePaths.postersRoot.appendingPathComponent("\(itemID).webp")
        if FileManager.default.fileExists(atPath: cachedPoster.path) {
            return cachedPoster.standardizedFileURL
        }
        
        return url
    }
}

private struct IconButton: View {
    let systemName: String
    var active = false
    let action: () -> Void
    @State private var isHovered = false
    var body: some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: 16, weight: .bold))
                .frame(width: 38, height: 38)
                .background {
                    Circle().fill(.white.opacity(isHovered ? 0.2 : 0.15))
                }
        }
        .buttonStyle(.plain)
        .foregroundStyle(active ? Color.red : .white)
        .onHover { isHovered = $0 }
    }
}
