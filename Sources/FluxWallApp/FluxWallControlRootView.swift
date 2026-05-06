import AppKit
import FluxWallCore
import SwiftUI

@MainActor
final class WallpaperCatalogStore: ObservableObject {
    struct CacheStats: Equatable {
        var posters = 0
        var previews = 0
        var previewHD = 0
    }

    @Published private(set) var catalog: WallspaceWallpaperCatalog?
    @Published private(set) var stats = CacheStats()
    @Published private(set) var lastLoadError: String?

    private let loader: WallspaceCacheCatalogLoader

    init(loader: WallspaceCacheCatalogLoader = WallspaceCacheCatalogLoader()) {
        self.loader = loader
        reload()
    }

    func reload() {
        do {
            catalog = try loader.load()
            lastLoadError = nil
        } catch {
            lastLoadError = error.localizedDescription
        }

        let cacheStats = loader.cacheStats()
        stats = CacheStats(
            posters: cacheStats.posters,
            previews: cacheStats.previews,
            previewHD: cacheStats.previewHD
        )
    }
}

struct FluxWallControlRootView: View {
    @ObservedObject var runtime: FluxWallRuntime
    @ObservedObject var catalogStore: WallpaperCatalogStore
    @ObservedObject var favoritesStore: FavoriteWallpaperStore

    let onRuntimeAction: () -> Void

    @State private var section: FluxWallBrowserSection = .home
    @State private var detailItem: WallspaceWallpaperItem?

    var body: some View {
        ZStack(alignment: .top) {
            FluxWallBackground()

            if let detailItem {
                WallpaperDetailView(
                    item: detailItem,
                    runtime: runtime,
                    favoritesStore: favoritesStore,
                    onBack: { 
                        withAnimation(.spring(response: 0.4, dampingFraction: 0.8)) {
                            self.detailItem = nil 
                        }
                    },
                    onRuntimeAction: onRuntimeAction
                )
                .transition(.asymmetric(insertion: .move(edge: .trailing).combined(with: .opacity), removal: .move(edge: .trailing).combined(with: .opacity)))
                .zIndex(10)
            } else {
                content
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                
                topNavigationBar
                    .zIndex(5)
            }
        }
        .foregroundStyle(.white)
        .frame(minWidth: FluxWallVisualDesign.minimumWindowSize.width, minHeight: FluxWallVisualDesign.minimumWindowSize.height)
    }

    private var topNavigationBar: some View {
        HStack(spacing: 32) {
            HStack(spacing: 12) {
                Image(systemName: "sparkles.rectangle.stack.fill")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(.white)
                    .frame(width: 26, height: 26)
                    .background {
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .fill(LinearGradient(colors: [.blue, .purple], startPoint: .topLeading, endPoint: .bottomTrailing))
                    }
                
                Text("Flux Wall")
                    .font(.system(size: 16, weight: .bold))
            }
            .padding(.trailing, 10)

            HStack(spacing: 4) {
                ForEach(FluxWallBrowserSection.allCases) { item in
                    TopNavigationButton(
                        item: item,
                        isSelected: section == item,
                        action: { 
                            withAnimation(.spring(response: 0.3, dampingFraction: 0.7)) {
                                section = item 
                            }
                        }
                    )
                }
            }
            
            Spacer()
            
            // Status Info
            HStack(spacing: 20) {
                VStack(alignment: .trailing, spacing: 0) {
                    Text(runtime.selectedVideoTitle)
                        .font(.system(size: 10, weight: .semibold))
                    Text(runtime.playbackState.label)
                        .font(.system(size: 8))
                        .foregroundStyle(.white.opacity(0.5))
                }
                
                Image(systemName: "person.circle.fill")
                    .font(.system(size: 20))
                    .foregroundStyle(.white.opacity(0.8))
            }
        }
        .padding(.horizontal, 20)
        .frame(height: 20)
        .background {
            LinearGradient(colors: [.black.opacity(0.2), .clear], startPoint: .top, endPoint: .bottom)
                .ignoresSafeArea()
        }
    }

    @ViewBuilder
    private var content: some View {
        switch section {
        case .home:
            HomeWallpaperView(
                catalog: catalogStore.catalog,
                favoritesStore: favoritesStore,
                openDetail: { detailItem = $0 }
            )
        case .library:
            LibraryWallpaperView(
                catalog: catalogStore.catalog,
                favoritesStore: favoritesStore,
                openDetail: { detailItem = $0 }
            )
        case .settings:
            SettingsWallpaperView(
                runtime: runtime,
                catalog: catalogStore.catalog,
                stats: catalogStore.stats,
                lastLoadError: catalogStore.lastLoadError,
                onReloadCatalog: catalogStore.reload,
                onRuntimeAction: onRuntimeAction
            )
        }
    }
}

private enum FluxWallBrowserSection: String, CaseIterable, Identifiable {
    case home
    case library
    case settings

    var id: String { rawValue }

    var title: String {
        switch self {
        case .home: "首页"
        case .library: "库"
        case .settings: "设置"
        }
    }

    var symbol: String {
        switch self {
        case .home: "play.rectangle.on.rectangle.fill"
        case .library: "heart.rectangle.fill"
        case .settings: "slider.horizontal.3"
        }
    }
}

private struct SidebarNavigationButton: View {
    let item: FluxWallBrowserSection
    let isSelected: Bool
    let action: () -> Void

    @State private var isHovered = false

    var body: some View {
        Button(action: action) {
            Label(item.title, systemImage: item.symbol)
                .font(.system(size: 14, weight: isSelected ? .semibold : .medium))
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 12)
                .padding(.vertical, 10)
                .background {
                    if isSelected {
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .fill(.white.opacity(0.12))
                    } else if isHovered {
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .fill(.white.opacity(0.06))
                    }
                }
                .overlay {
                    if isSelected {
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .stroke(.white.opacity(0.1), lineWidth: 0.5)
                    }
                }
        }
        .buttonStyle(.plain)
        .foregroundStyle(isSelected ? .white : .white.opacity(0.6))
        .onHover { isHovered = $0 }
    }
}

private struct SidebarStatusCard: View {
    let selectedVideoTitle: String
    let previewHDCount: Int

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("CURRENT WALLPAPER")
                .font(.system(size: 10, weight: .bold))
                .foregroundStyle(.white.opacity(0.4))
                .tracking(0.5)

            VStack(alignment: .leading, spacing: 4) {
                Text(selectedVideoTitle)
                    .font(.system(size: 13, weight: .semibold))
                    .lineLimit(2)
                
                HStack(spacing: 4) {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.system(size: 10))
                    Text("\(previewHDCount) HD previews cached")
                        .font(.system(size: 11))
                }
                .foregroundStyle(.white.opacity(0.5))
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background {
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(.white.opacity(0.05))
                .overlay {
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .stroke(.white.opacity(0.08), lineWidth: 1)
                }
        }
    }
}

private struct TopNavigationButton: View {
    let item: FluxWallBrowserSection
    let isSelected: Bool
    let action: () -> Void

    @State private var isHovered = false

    var body: some View {
        Button(action: action) {
            Text(item.title)
                .font(.system(size: 15, weight: isSelected ? .bold : .medium))
                .padding(.horizontal, 16)
                .padding(.vertical, 8)
                .background {
                    if isSelected {
                        Capsule()
                            .fill(.white.opacity(0.15))
                    } else if isHovered {
                        Capsule()
                            .fill(.white.opacity(0.08))
                    }
                }
        }
        .buttonStyle(.plain)
        .foregroundStyle(isSelected ? .white : .white.opacity(0.6))
        .onHover { isHovered = $0 }
    }
}

private struct HomeWallpaperView: View {
    let catalog: WallspaceWallpaperCatalog?
    @ObservedObject var favoritesStore: FavoriteWallpaperStore
    let openDetail: (WallspaceWallpaperItem) -> Void

    @State private var featuredIndex = 0
    private let carouselTimer = Timer.publish(every: 10, on: .main, in: .common).autoconnect()

    var body: some View {
        GeometryReader { outerGeo in
            ScrollView {
                VStack(spacing: 0) {
                    // Apple TV Style Hero Carousel (9/10 height) with Scale Effect
                    if let items = catalog?.heroCarousel.items, !items.isEmpty {
                        GeometryReader { geo in
                            let scrollOffset = geo.frame(in: .global).minY
                            let scale = scrollOffset > 0 ? 1 + (scrollOffset / 1000) : 1.0
                            
                            ZStack(alignment: .bottom) {
                                HeroCarouselView(
                                    items: items,
                                    currentIndex: $featuredIndex,
                                    favoritesStore: favoritesStore,
                                    openDetail: openDetail
                                )
                                .scaleEffect(scale)
                                .offset(y: scrollOffset > 0 ? -scrollOffset : 0)
                                
                                // Bottom thumbnails index - positioned at the edge
                                CarouselThumbnails(
                                    items: items,
                                    currentIndex: $featuredIndex
                                )
                                .offset(y: 40) // Move down to the edge
                                .zIndex(2)
                            }
                            .frame(width: geo.size.width, height: geo.size.height)
                        }
                        .frame(height: outerGeo.size.height * 0.9)
                        .zIndex(1) // 确保轮播图在底层
                    }

                    VStack(spacing: 80) {
                        // 增加一个大的间距，防止重叠
                        Spacer()
                            .frame(height: 60)
                        
                        if let catalog {
                            WallpaperSectionRow(
                                section: catalog.trending,
                                favoritesStore: favoritesStore,
                                openDetail: openDetail
                            )
                            WallpaperSectionRow(
                                section: catalog.editorsPick,
                                favoritesStore: favoritesStore,
                                openDetail: openDetail
                            )
                        }
                    }
                    .padding(.bottom, 100)
                }
            }
            .ignoresSafeArea()
        }
        .onReceive(carouselTimer) { _ in
            let count = catalog?.heroCarousel.items.count ?? 0
            guard count > 1 else { return }
            withAnimation(.spring(response: 0.8, dampingFraction: 0.8)) {
                featuredIndex = (featuredIndex + 1) % count
            }
        }
    }
}

private struct HeroCarouselView: View {
    let items: [WallspaceWallpaperItem]
    @Binding var currentIndex: Int
    @ObservedObject var favoritesStore: FavoriteWallpaperStore
    let openDetail: (WallspaceWallpaperItem) -> Void

    var body: some View {
        ZStack {
            ForEach(items.indices, id: \.self) { index in
                if index == currentIndex {
                    let item = items[index]
                    ZStack(alignment: .bottomLeading) {
                        PreviewOrPosterView(item: item)
                            .transition(.opacity.combined(with: .scale(scale: 1.02)))
                        
                        LinearGradient(
                            colors: [.black.opacity(0.4), .clear],
                            startPoint: .bottom,
                            endPoint: .center
                        )

                        // Float Controls on the left
                        HStack(spacing: 16) {
                            Button(action: { openDetail(item) }) {
                                HStack(spacing: 10) {
                                    Image(systemName: "play.fill")
                                    Text("查看详情")
                                }
                                .font(.system(size: 15, weight: .bold))
                                .padding(.horizontal, 24)
                                .frame(height: 46)
                                .background(.clear)
                                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                                .overlay {
                                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                                        .stroke(.white.opacity(0.3), lineWidth: 2)
                                }
                            }
                            .buttonStyle(.plain)

                            let isFavorite = favoritesStore.contains(item.id)
                            IconButton(
                                systemName: isFavorite ? "heart.fill" : "heart",
                                active: isFavorite,
                                action: { favoritesStore.toggle(item.id) }
                            )
                        }
                        .padding(.leading, 60)
                        .padding(.bottom, 80)
                    }
                    .zIndex(1)
                }
            }
        }
    }
}

private struct CarouselThumbnails: View {
    let items: [WallspaceWallpaperItem]
    @Binding var currentIndex: Int

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 16) {
                ForEach(items.indices, id: \.self) { index in
                    ThumbnailCard(
                        item: items[index],
                        isSelected: index == currentIndex,
                        action: {
                            withAnimation(.spring(response: 0.5, dampingFraction: 0.8)) {
                                currentIndex = index
                            }
                        }
                    )
                }
            }
            .padding(.horizontal, 60)
            .padding(.vertical, 20)
        }
    }
}

private struct ThumbnailCard: View {
    let item: WallspaceWallpaperItem
    let isSelected: Bool
    let action: () -> Void
    
    @State private var isHovered = false
    
    var body: some View {
        Button(action: action) {
            PosterImageView(url: item.posterURL)
                .frame(width: 140, height: 79)
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                .overlay {
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .stroke(.white.opacity(isSelected ? 0.6 : (isHovered ? 0.9 : 0)), lineWidth: isSelected || isHovered ? 2.5 : 0)
                }
                .scaleEffect(isSelected || isHovered ? 1.05 : 1.0)
                .shadow(color: .black.opacity(isSelected || isHovered ? 0.4 : 0), radius: 10, y: 5)
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
        .animation(.spring(response: 0.3, dampingFraction: 0.7), value: isHovered)
        .animation(.spring(response: 0.4, dampingFraction: 0.8), value: isSelected)
    }
}

private struct CategorySection: View {
    let categories = ["Nature", "Abstract", "Urban", "Space", "Minimal", "Anime", "Scenery"]
    
    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            Text("Categories")
                .font(.system(size: 28, weight: .bold))
                .padding(.horizontal, 60)
            
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 20) {
                    ForEach(categories, id: \.self) { category in
                        Button(action: {}) {
                            Text(category)
                                .font(.system(size: 16, weight: .semibold))
                                .frame(width: 160, height: 90)
                                .background {
                                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                                        .fill(.white.opacity(0.05))
                                        .overlay {
                                            RoundedRectangle(cornerRadius: 16, style: .continuous)
                                                .stroke(.white.opacity(0.1), lineWidth: 1)
                                        }
                                }
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 60)
            }
        }
    }
}

private struct WallpaperSectionRow: View {
    let section: WallspaceWallpaperSection
    @ObservedObject var favoritesStore: FavoriteWallpaperStore
    let openDetail: (WallspaceWallpaperItem) -> Void

    var body: some View {
        if !section.items.isEmpty {
            VStack(alignment: .leading, spacing: 24) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(section.title)
                        .font(.system(size: 28, weight: .bold))
                        .padding(.horizontal, 60)
                    if let subtitle = section.subtitle {
                        Text(subtitle)
                            .font(.system(size: 16, weight: .medium))
                            .foregroundStyle(.white.opacity(0.4))
                            .padding(.horizontal, 60)
                    }
                }

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: FluxWallVisualDesign.wallpaperSectionCardSpacing) {
                        ForEach(section.items) { item in
                            WallpaperCard(
                                item: item,
                                isFavorite: favoritesStore.contains(item.id),
                                toggleFavorite: { favoritesStore.toggle(item.id) },
                                openDetail: { openDetail(item) },
                                cardSize: FluxWallVisualDesign.wallpaperSectionCardSize
                            )
                        }
                    }
                    .padding(.horizontal, 60)
                }
            }
        }
    }
}

private struct LibraryWallpaperView: View {
    let catalog: WallspaceWallpaperCatalog?
    @ObservedObject var favoritesStore: FavoriteWallpaperStore
    let openDetail: (WallspaceWallpaperItem) -> Void

    private let columns = [
        GridItem(.adaptive(minimum: 260, maximum: 300), spacing: 20)
    ]

    var body: some View {
        let items = catalog.map { favoritesStore.favoriteItems(from: $0) } ?? []

        ScrollView {
            VStack(alignment: .leading, spacing: 32) {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Saved Wallpapers")
                        .font(.system(size: 40, weight: .bold))
                    Text("Your collection of \(items.count) saved wallpapers")
                        .font(.system(size: 16, weight: .medium))
                        .foregroundStyle(.white.opacity(0.5))
                }

                if items.isEmpty {
                    EmptyCatalogView(
                        title: "No saved wallpapers yet",
                        message: "Saved wallpapers will appear here."
                    )
                    .frame(maxWidth: 540)
                    .padding(.top, 20)
                } else {
                    LazyVGrid(columns: columns, alignment: .leading, spacing: 24) {
                        ForEach(items) { item in
                            WallpaperCard(
                                item: item,
                                isFavorite: true,
                                toggleFavorite: { favoritesStore.toggle(item.id) },
                                openDetail: { openDetail(item) }
                            )
                        }
                    }
                }
            }
            .padding(FluxWallVisualDesign.padding)
        }
    }
}

private struct WallpaperDetailView: View {
    let item: WallspaceWallpaperItem
    @ObservedObject var runtime: FluxWallRuntime
    @ObservedObject var favoritesStore: FavoriteWallpaperStore
    let onBack: () -> Void
    let onRuntimeAction: () -> Void

    var body: some View {
        ZStack(alignment: .topLeading) {
            PreviewOrPosterView(item: item)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .ignoresSafeArea()

            LinearGradient(
                colors: [.black.opacity(0.6), .clear, .black.opacity(0.6)],
                startPoint: .top,
                endPoint: .bottom
            )
            .ignoresSafeArea()

            VStack {
                detailBar
                    .padding(FluxWallVisualDesign.padding)
                
                Spacer()
                
                HStack(alignment: .bottom) {
                    VStack(alignment: .leading, spacing: 8) {
                        Text(item.title)
                            .font(.system(size: 48, weight: .bold))
                        MetadataLine(item: item)
                    }
                    
                    Spacer()
                }
                .padding(FluxWallVisualDesign.padding )
            }
        }
    }

    private var detailBar: some View {
        HStack(spacing: 24) {
            IconButton(systemName: "chevron.left", action: onBack)
                .offset(y: -10)

            Spacer()

            IconButton(systemName: favoritesStore.contains(item.id) ? "heart.fill" : "heart", active: favoritesStore.contains(item.id)) {
                favoritesStore.toggle(item.id)
            }
            .offset(y: -10)

            Button {
                guard let url = item.previewURL else {
                    return
                }
                runtime.selectVideo(url)
                onRuntimeAction()
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: "desktopcomputer")
                    Text("Set as Wallpaper")
                }
                .font(.system(size: 15, weight: .bold))
                .padding(.horizontal, 24)
                .frame(height: 44)
            }
            .buttonStyle(.plain)
            .background(item.previewURL == nil ? .gray.opacity(0.3) : .white, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .foregroundStyle(item.previewURL == nil ? .white.opacity(0.5) : .black)
            .disabled(item.previewURL == nil)
            .offset(y: -10)
            .padding(.trailing, 10)
        }
    }
}

private struct SettingsWallpaperView: View {
    @ObservedObject var runtime: FluxWallRuntime
    let catalog: WallspaceWallpaperCatalog?
    let stats: WallpaperCatalogStore.CacheStats
    let lastLoadError: String?
    let onReloadCatalog: () -> Void
    let onRuntimeAction: () -> Void

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 32) {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Settings")
                        .font(.system(size: 40, weight: .bold))
                    Text("Cache and startup configuration")
                        .font(.system(size: 16, weight: .medium))
                        .foregroundStyle(.white.opacity(0.5))
                }

                VStack(spacing: 24) {
                    SettingGroup(title: "Source") {
                        SettingRow(label: "Wallspace Cache Path", value: catalog?.cacheRoot.path ?? WallspaceCacheCatalogLoader.defaultCacheRoot.path)
                        
                        HStack(spacing: 40) {
                            SmallStatRow(label: "Posters", value: "\(stats.posters)")
                            SmallStatRow(label: "Previews", value: "\(stats.previews)")
                            SmallStatRow(label: "HD Previews", value: "\(stats.previewHD)")
                        }
                        .padding(.top, 4)
                        
                        if let lastLoadError {
                            SettingRow(label: "Last Error", value: lastLoadError)
                                .foregroundStyle(.red.opacity(0.8))
                        }
                    }

                    SettingGroup(title: "Controls") {
                        Toggle(isOn: Binding(
                            get: { runtime.isStartAtLoginEnabled },
                            set: { enabled in
                                runtime.setStartAtLogin(enabled)
                                onRuntimeAction()
                            }
                        )) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Start on Login")
                                    .font(.system(size: 15, weight: .semibold))
                                Text("Launch Flux Wall automatically when you sign in.")
                                    .font(.system(size: 13))
                                    .foregroundStyle(.white.opacity(0.5))
                            }
                        }
                        .toggleStyle(.switch)
                        .padding(.vertical, 4)

                        Divider()
                            .opacity(0.1)

                        HStack(spacing: 12) {
                            ActionButton(title: "Reload Catalog", systemName: "arrow.clockwise", action: onReloadCatalog)
                            ActionButton(title: "Reload Screens", systemName: "display.2", action: {
                                runtime.reloadScreens()
                                onRuntimeAction()
                            })
                            ActionButton(title: "Reveal Cache", systemName: "folder", action: runtime.revealVideoDirectory)
                        }
                        .padding(.top, 8)
                    }
                }
            }
            .padding(FluxWallVisualDesign.padding)
            .frame(maxWidth: 860, alignment: .leading)
        }
    }
}

private struct SmallStatRow: View {
    let label: String
    let value: String
    
    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label)
                .font(.system(size: 11, weight: .bold))
                .foregroundStyle(.white.opacity(0.4))
            Text(value)
                .font(.system(size: 18, weight: .semibold))
        }
    }
}

private struct WallpaperCard: View {
    let item: WallspaceWallpaperItem
    let isFavorite: Bool
    let toggleFavorite: () -> Void
    let openDetail: () -> Void
    var cardSize: CGSize?

    @State private var isHovered = false

    var body: some View {
        let card = Button(action: openDetail) {
            ZStack(alignment: .bottomLeading) {
                // Main Thumbnail
                PosterImageView(url: item.posterURL)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .aspectRatio(16.0 / 9.0, contentMode: .fill)
                    .clipShape(RoundedRectangle(cornerRadius: FluxWallVisualDesign.thumbnailCornerRadius, style: .continuous))
                    .overlay {
                        // Glossy border on hover
                        RoundedRectangle(cornerRadius: FluxWallVisualDesign.thumbnailCornerRadius, style: .continuous)
                            .stroke(.white.opacity(isHovered ? 0.2 : 0), lineWidth: 1)
                    }
                
                // Content Gradient for text readability - only show on hover
                LinearGradient(
                    colors: [.black.opacity(0.6), .clear],
                    startPoint: .bottom,
                    endPoint: .center
                )
                .clipShape(RoundedRectangle(cornerRadius: FluxWallVisualDesign.thumbnailCornerRadius, style: .continuous))
                .opacity(isHovered ? 1.0 : 0)

                // Left Bottom Info - Only show title on hover
                VStack(alignment: .leading, spacing: 2) {
                    Text(item.title)
                        .font(.system(size: 15, weight: .bold))
                        .lineLimit(1)
                        .opacity(isHovered ? 1.0 : 0)
                }
                .padding(16)

                // Favorite Button (Top Right)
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

        Group {
            if let cardSize {
                card
                    .frame(width: cardSize.width, height: cardSize.height)
            } else {
                card
                    .aspectRatio(FluxWallVisualDesign.heroAspectRatio, contentMode: .fit)
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: FluxWallVisualDesign.thumbnailCornerRadius, style: .continuous))
        .contentShape(RoundedRectangle(cornerRadius: FluxWallVisualDesign.thumbnailCornerRadius, style: .continuous))
        .onHover { isHovered = $0 }
        .animation(.spring(response: 0.4, dampingFraction: 0.75), value: isHovered)
    }
}

private struct PreviewOrPosterView: View {
    let item: WallspaceWallpaperItem

    var body: some View {
        if let url = item.previewURL {
            FluxWallPreviewPlayerView(url: url)
                .overlay {
                    Color.black.opacity(0.08)
                }
        } else {
            PosterImageView(url: item.posterURL)
        }
    }
}

private struct PosterImageView: View {
    let url: URL?

    var body: some View {
        ZStack {
            if let image {
                Image(nsImage: image)
                    .resizable()
                    .scaledToFill()
            } else {
                Rectangle()
                    .fill(Color(red: 0.12, green: 0.13, blue: 0.14))
                Image(systemName: "photo.on.rectangle")
                    .font(.system(size: 30, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.38))
            }
        }
        .clipped()
    }

    private var image: NSImage? {
        guard let url else {
            return nil
        }
        return NSImage(contentsOf: url)
    }
}

private struct MetadataLine: View {
    let item: WallspaceWallpaperItem

    var body: some View {
        HStack(spacing: 12) {
            Label(item.resolutionText, systemImage: "rectangle")
            Label(item.fileSizeText, systemImage: "doc")
            Label(item.durationText, systemImage: "clock")
            if item.isPro {
                Text("PRO")
                    .font(.system(size: 11, weight: .bold))
                    .padding(.horizontal, 7)
                    .padding(.vertical, 3)
                    .overlay {
                        Capsule()
                            .stroke(Color.yellow.opacity(0.75), lineWidth: 1)
                    }
            }
        }
        .font(.system(size: 13, weight: .semibold))
        .foregroundStyle(.white.opacity(0.7))
        .lineLimit(1)
        .minimumScaleFactor(0.75)
    }
}

private struct SettingGroup<Content: View>: View {
    let title: String
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            Text(title.uppercased())
                .font(.system(size: 11, weight: .bold))
                .foregroundStyle(.white.opacity(0.4))
                .tracking(1.0)
                .padding(.leading, 4)

            VStack(alignment: .leading, spacing: 16) {
                content
            }
            .padding(20)
            .background {
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .fill(.white.opacity(0.04))
                    .overlay {
                        RoundedRectangle(cornerRadius: 20, style: .continuous)
                            .stroke(.white.opacity(0.08), lineWidth: 1)
                    }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

private struct SettingRow: View {
    let label: String
    let value: String

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(label)
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(.white.opacity(0.5))
            Text(value)
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(.white.opacity(0.9))
                .lineLimit(2)
        }
    }
}

private struct ActionButton: View {
    let title: String
    let systemName: String
    let action: () -> Void

    @State private var isHovered = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                Image(systemName: systemName)
                Text(title)
            }
            .font(.system(size: 13, weight: .bold))
            .padding(.horizontal, 16)
            .frame(height: 38)
            .background {
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(.white.opacity(isHovered ? 0.12 : 0.08))
            }
            .overlay {
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .stroke(.white.opacity(0.1), lineWidth: 1)
            }
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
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
                .frame(width: 44, height: 44)
                .background {
                    Circle()
                        .fill(.white.opacity(isHovered ? 0.15 : 0.1))
                }
                .overlay {
                    Circle()
                        .stroke(.white.opacity(0.1), lineWidth: 1)
                }
        }
        .buttonStyle(.plain)
        .foregroundStyle(active ? Color(red: 1.0, green: 0.25, blue: 0.22) : .white)
        .onHover { isHovered = $0 }
    }
}

private struct EmptyCatalogView: View {
    let title: String
    let message: String

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Image(systemName: "rectangle.stack.badge.plus")
                .font(.system(size: 32, weight: .bold))
                .foregroundStyle(.white.opacity(0.3))
            
            VStack(alignment: .leading, spacing: 4) {
                Text(title)
                    .font(.system(size: 20, weight: .bold))
                Text(message)
                    .font(.system(size: 14, weight: .medium))
                    .foregroundStyle(.white.opacity(0.4))
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(24)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background {
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .fill(.white.opacity(0.04))
                .overlay {
                    RoundedRectangle(cornerRadius: 24, style: .continuous)
                        .stroke(.white.opacity(0.08), lineWidth: 1)
                }
        }
    }
}

private struct FluxWallBackground: View {
    var body: some View {
        ZStack {
            Color.black
            
            Group {
                Circle()
                    .fill(Color.blue.opacity(0.15))
                    .frame(width: 600, height: 600)
                    .blur(radius: 100)
                    .offset(x: -200, y: -200)
                
                Circle()
                    .fill(Color.purple.opacity(0.15))
                    .frame(width: 600, height: 600)
                    .blur(radius: 100)
                    .offset(x: 300, y: 300)
                
                Circle()
                    .fill(Color.indigo.opacity(0.1))
                    .frame(width: 500, height: 500)
                    .blur(radius: 80)
                    .offset(x: 100, y: -100)
            }
        }
        .ignoresSafeArea()
    }
}

private extension WallspaceWallpaperItem {
    var resolutionText: String {
        guard let resolutionWidth, let resolutionHeight else {
            return "Unknown"
        }
        return "\(resolutionWidth)x\(resolutionHeight)"
    }

    var fileSizeText: String {
        guard let fileSize else {
            return "Local"
        }
        return ByteCountFormatter.string(fromByteCount: Int64(fileSize), countStyle: .file)
    }

    var durationText: String {
        guard let durationSeconds else {
            return "--"
        }
        return "\(durationSeconds)s"
    }
}
