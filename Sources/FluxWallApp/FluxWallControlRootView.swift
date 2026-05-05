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
        ZStack {
            FluxWallBackground()

            if let detailItem {
                WallpaperDetailView(
                    item: detailItem,
                    runtime: runtime,
                    favoritesStore: favoritesStore,
                    onBack: { self.detailItem = nil },
                    onRuntimeAction: onRuntimeAction
                )
                .transition(.opacity)
            } else {
                HStack(spacing: 0) {
                    sidebar

                    Divider()
                        .overlay(Color.white.opacity(0.08))

                    content
                }
            }
        }
        .foregroundStyle(.white)
        .frame(minWidth: FluxWallVisualDesign.minimumWindowSize.width, minHeight: FluxWallVisualDesign.minimumWindowSize.height)
    }

    private var sidebar: some View {
        VStack(alignment: .leading, spacing: 18) {
            sidebarBrand

            ForEach(FluxWallBrowserSection.allCases) { item in
                SidebarNavigationButton(
                    item: item,
                    isSelected: section == item,
                    action: { section = item }
                )
            }

            Spacer()

            SidebarStatusCard(
                selectedVideoTitle: runtime.selectedVideoTitle,
                previewHDCount: catalogStore.stats.previewHD
            )
        }
        .padding(22)
        .frame(width: 244)
    }

    private var sidebarBrand: some View {
        HStack(spacing: 12) {
            Image(systemName: "sparkles.rectangle.stack.fill")
                .font(.system(size: 24, weight: .bold))
                .foregroundStyle(.white)
                .frame(width: 42, height: 42)
                .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 8, style: .continuous))

            VStack(alignment: .leading, spacing: 2) {
                Text("Flux Wall")
                    .font(.system(size: 22, weight: .bold))
                Text(runtime.playbackState.label)
                    .font(.caption)
                    .foregroundStyle(.white.opacity(0.58))
            }
        }
        .padding(.bottom, 12)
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
        case .home: "Home"
        case .library: "Library"
        case .settings: "Settings"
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

    var body: some View {
        Button(action: action) {
            Label(item.title, systemImage: item.symbol)
                .font(.system(size: 15, weight: .semibold))
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 13)
                .padding(.vertical, 11)
                .background {
                    if isSelected {
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .fill(.regularMaterial)
                    }
                }
                .overlay {
                    if isSelected {
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .stroke(.white.opacity(0.12), lineWidth: 1)
                    }
                }
        }
        .buttonStyle(.plain)
        .foregroundStyle(isSelected ? .white : .white.opacity(0.64))
    }
}

private struct SidebarStatusCard: View {
    let selectedVideoTitle: String
    let previewHDCount: Int

    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            Text("Current Wallpaper")
                .font(.caption)
                .foregroundStyle(.white.opacity(0.48))
            Text(selectedVideoTitle)
                .font(.system(size: 14, weight: .semibold))
                .lineLimit(2)
                .minimumScaleFactor(0.8)
            Text("\(previewHDCount) HD previews cached")
                .font(.caption)
                .foregroundStyle(.white.opacity(0.52))
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
    }
}

private struct HomeWallpaperView: View {
    let catalog: WallspaceWallpaperCatalog?
    @ObservedObject var favoritesStore: FavoriteWallpaperStore
    let openDetail: (WallspaceWallpaperItem) -> Void

    @State private var featuredIndex = 0
    private let carouselTimer = Timer.publish(every: 9, on: .main, in: .common).autoconnect()

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 28) {
                header

                if let item = featuredItem {
                    FeaturedWallpaperPanel(
                        item: item,
                        isFavorite: favoritesStore.contains(item.id),
                        toggleFavorite: { favoritesStore.toggle(item.id) },
                        openDetail: { openDetail(item) }
                    )
                } else {
                    EmptyCatalogView(title: "No wallpaper cache found", message: "Wallspace cache data will appear here after it exists locally.")
                }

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
            .padding(32)
        }
        .onReceive(carouselTimer) { _ in
            let count = catalog?.heroCarousel.items.count ?? 0
            guard count > 1 else {
                return
            }
            featuredIndex = (featuredIndex + 1) % count
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 5) {
            Text("Explore")
                .font(.system(size: 34, weight: .bold))
            Text("Wallspace motion collection")
                .font(.system(size: 15, weight: .medium))
                .foregroundStyle(.white.opacity(0.58))
        }
    }

    private var featuredItem: WallspaceWallpaperItem? {
        guard let items = catalog?.heroCarousel.items, !items.isEmpty else {
            return nil
        }
        return items[items.indices.contains(featuredIndex) ? featuredIndex : items.startIndex]
    }
}

private struct FeaturedWallpaperPanel: View {
    let item: WallspaceWallpaperItem
    let isFavorite: Bool
    let toggleFavorite: () -> Void
    let openDetail: () -> Void

    var body: some View {
        ZStack(alignment: .bottomLeading) {
            PreviewOrPosterView(item: item)

            LinearGradient(
                colors: [.black.opacity(0.72), .black.opacity(0.05)],
                startPoint: .bottom,
                endPoint: .center
            )

            HStack(alignment: .bottom) {
                VStack(alignment: .leading, spacing: 10) {
                    Text("Featured")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(.white.opacity(0.68))
                    Text(item.title)
                        .font(.system(size: 34, weight: .bold))
                        .lineLimit(2)
                        .minimumScaleFactor(0.72)
                    MetadataLine(item: item)
                }

                Spacer()

                HStack(spacing: 10) {
                    IconButton(systemName: isFavorite ? "heart.fill" : "heart", active: isFavorite, action: toggleFavorite)
                    Button(action: openDetail) {
                        Label("Preview", systemImage: "play.fill")
                            .font(.system(size: 15, weight: .bold))
                            .padding(.horizontal, 18)
                            .frame(height: 42)
                    }
                    .buttonStyle(.plain)
                    .background(.white, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                    .foregroundStyle(.black)
                }
            }
            .padding(24)
        }
        .frame(height: 360)
        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .stroke(.white.opacity(0.14), lineWidth: 1)
        }
    }
}

private struct WallpaperSectionRow: View {
    let section: WallspaceWallpaperSection
    @ObservedObject var favoritesStore: FavoriteWallpaperStore
    let openDetail: (WallspaceWallpaperItem) -> Void

    var body: some View {
        if !section.items.isEmpty {
            VStack(alignment: .leading, spacing: 14) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(section.title)
                        .font(.system(size: 24, weight: .bold))
                    if let subtitle = section.subtitle {
                        Text(subtitle)
                            .font(.system(size: 14, weight: .medium))
                            .foregroundStyle(.white.opacity(0.52))
                    }
                }

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 14) {
                        ForEach(section.items) { item in
                            WallpaperCard(
                                item: item,
                                isFavorite: favoritesStore.contains(item.id),
                                toggleFavorite: { favoritesStore.toggle(item.id) },
                                openDetail: { openDetail(item) }
                            )
                            .frame(width: 240)
                        }
                    }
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
        GridItem(.adaptive(minimum: 220, maximum: 280), spacing: 16)
    ]

    var body: some View {
        let items = catalog.map { favoritesStore.favoriteItems(from: $0) } ?? []

        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                VStack(alignment: .leading, spacing: 5) {
                    Text("Saved Wallpapers")
                        .font(.system(size: 34, weight: .bold))
                    Text("Your collection of \(items.count) saved wallpapers")
                        .font(.system(size: 15, weight: .medium))
                        .foregroundStyle(.white.opacity(0.58))
                }

                if items.isEmpty {
                    EmptyCatalogView(
                        title: "No saved wallpapers yet",
                        message: "Saved wallpapers will appear here."
                    )
                    .frame(maxWidth: 540)
                } else {
                    LazyVGrid(columns: columns, alignment: .leading, spacing: 16) {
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
            .padding(32)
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
        VStack(spacing: 0) {
            ZStack(alignment: .top) {
                PreviewOrPosterView(item: item)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)

                LinearGradient(
                    colors: [.black.opacity(0.58), .clear, .black.opacity(0.58)],
                    startPoint: .top,
                    endPoint: .bottom
                )

                detailBar
                    .padding(.horizontal, 40)
                    .padding(.top, 34)
            }
        }
        .ignoresSafeArea()
        .background(Color.black)
    }

    private var detailBar: some View {
        HStack(spacing: 16) {
            IconButton(systemName: "chevron.left", action: onBack)

            VStack(alignment: .leading, spacing: 6) {
                Text(item.title)
                    .font(.system(size: 25, weight: .bold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.72)
                MetadataLine(item: item)
            }

            Spacer()

            IconButton(systemName: favoritesStore.contains(item.id) ? "heart.fill" : "heart", active: favoritesStore.contains(item.id)) {
                favoritesStore.toggle(item.id)
            }

            Button {
                guard let url = item.previewURL else {
                    return
                }
                runtime.selectVideo(url)
                onRuntimeAction()
            } label: {
                Label("Set as Wallpaper", systemImage: "desktopcomputer")
                    .font(.system(size: 15, weight: .bold))
                    .padding(.horizontal, 20)
                    .frame(height: 44)
            }
            .buttonStyle(.plain)
            .background(item.previewURL == nil ? .gray.opacity(0.35) : .white, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            .foregroundStyle(item.previewURL == nil ? .white.opacity(0.5) : .black)
            .disabled(item.previewURL == nil)
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 14)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .stroke(.white.opacity(0.16), lineWidth: 1)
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
            VStack(alignment: .leading, spacing: 24) {
                VStack(alignment: .leading, spacing: 5) {
                    Text("Settings")
                        .font(.system(size: 34, weight: .bold))
                    Text("Cache and startup")
                        .font(.system(size: 15, weight: .medium))
                        .foregroundStyle(.white.opacity(0.58))
                }

                SettingGroup(title: "Source") {
                    SettingRow(label: "Wallspace Cache", value: catalog?.cacheRoot.path ?? WallspaceCacheCatalogLoader.defaultCacheRoot.path)
                    SettingRow(label: "Posters", value: "\(stats.posters)")
                    SettingRow(label: "Preview Videos", value: "\(stats.previews)")
                    SettingRow(label: "HD Preview Videos", value: "\(stats.previewHD)")
                    if let lastLoadError {
                        SettingRow(label: "Last Error", value: lastLoadError)
                    }
                }

                SettingGroup(title: "Controls") {
                    Toggle("Start on Login", isOn: Binding(
                        get: { runtime.isStartAtLoginEnabled },
                        set: { enabled in
                            runtime.setStartAtLogin(enabled)
                            onRuntimeAction()
                        }
                    ))
                    .toggleStyle(.switch)

                    HStack(spacing: 12) {
                        ActionButton(title: "Reload Catalog", systemName: "arrow.clockwise", action: onReloadCatalog)
                        ActionButton(title: "Reload Screens", systemName: "display.2", action: {
                            runtime.reloadScreens()
                            onRuntimeAction()
                        })
                        ActionButton(title: "Reveal Video Cache", systemName: "folder", action: runtime.revealVideoDirectory)
                    }
                }
            }
            .padding(32)
            .frame(maxWidth: 820, alignment: .leading)
        }
    }
}

private struct WallpaperCard: View {
    let item: WallspaceWallpaperItem
    let isFavorite: Bool
    let toggleFavorite: () -> Void
    let openDetail: () -> Void

    var body: some View {
        Button(action: openDetail) {
            VStack(alignment: .leading, spacing: 10) {
                ZStack(alignment: .topTrailing) {
                    PosterImageView(url: item.posterURL)
                        .aspectRatio(16.0 / 9.0, contentMode: .fit)
                        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))

                    IconButton(systemName: isFavorite ? "heart.fill" : "heart", active: isFavorite, action: toggleFavorite)
                        .padding(8)
                }

                VStack(alignment: .leading, spacing: 6) {
                    Text(item.title)
                        .font(.system(size: 15, weight: .bold))
                        .lineLimit(2)
                        .minimumScaleFactor(0.8)
                    MetadataLine(item: item)
                }
                .padding(.horizontal, 2)
            }
            .padding(10)
            .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .stroke(.white.opacity(0.09), lineWidth: 1)
            }
        }
        .buttonStyle(.plain)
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
        VStack(alignment: .leading, spacing: 16) {
            Text(title)
                .font(.system(size: 18, weight: .bold))
            VStack(alignment: .leading, spacing: 12) {
                content
            }
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .stroke(.white.opacity(0.1), lineWidth: 1)
        }
    }
}

private struct SettingRow: View {
    let label: String
    let value: String

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(label)
                .font(.caption)
                .foregroundStyle(.white.opacity(0.48))
            Text(value)
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(.white.opacity(0.82))
                .lineLimit(3)
                .truncationMode(.middle)
        }
    }
}

private struct ActionButton: View {
    let title: String
    let systemName: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Label(title, systemImage: systemName)
                .font(.system(size: 14, weight: .bold))
                .padding(.horizontal, 13)
                .frame(height: 38)
        }
        .buttonStyle(.plain)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .stroke(.white.opacity(0.12), lineWidth: 1)
        }
    }
}

private struct IconButton: View {
    let systemName: String
    var active = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: 17, weight: .bold))
                .frame(width: 38, height: 38)
        }
        .buttonStyle(.plain)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
        .foregroundStyle(active ? Color(red: 1.0, green: 0.25, blue: 0.22) : .white)
        .overlay {
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .stroke(.white.opacity(0.12), lineWidth: 1)
        }
    }
}

private struct EmptyCatalogView: View {
    let title: String
    let message: String

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Image(systemName: "rectangle.stack.badge.plus")
                .font(.system(size: 30, weight: .bold))
                .foregroundStyle(.white.opacity(0.55))
            Text(title)
                .font(.system(size: 22, weight: .bold))
            Text(message)
                .font(.system(size: 14, weight: .medium))
                .foregroundStyle(.white.opacity(0.58))
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(22)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .stroke(.white.opacity(0.1), lineWidth: 1)
        }
    }
}

private struct FluxWallBackground: View {
    var body: some View {
        ZStack {
            Color(red: 0.055, green: 0.065, blue: 0.068)
            Rectangle()
                .fill(.linearGradient(
                    colors: [
                        Color(red: 0.10, green: 0.14, blue: 0.13).opacity(0.82),
                        Color(red: 0.07, green: 0.07, blue: 0.09).opacity(0.96),
                        Color(red: 0.12, green: 0.08, blue: 0.075).opacity(0.74)
                    ],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                ))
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
