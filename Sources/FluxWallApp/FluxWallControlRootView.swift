import AppKit
import FluxWallCore
import SwiftUI
import UniformTypeIdentifiers
import Kingfisher

@MainActor
final class WallpaperCatalogStore: ObservableObject {
    struct CacheStats: Equatable {
        var posters = 0
        var previews = 0
        var previewHD = 0
    }

    enum WallpaperTransferPhase: Equatable {
        case downloading
        case applying
    }

    @Published private(set) var catalog: WallspaceWallpaperCatalog?
    @Published private(set) var isLoading = false
    @Published private(set) var stats = CacheStats()
    @Published private(set) var lastLoadError: String?
    @Published private(set) var lastApplyError: String?
    @Published private(set) var applyingWallpaperIDs: Set<String> = []
    @Published private(set) var wallpaperDownloadProgress: [String: Double] = [:]
    @Published private(set) var wallpaperTransferPhase: [String: WallpaperTransferPhase] = [:]

    private let remoteLoader: any WallspaceCatalogLoading
    private let cacheInspector: WallspaceCacheCatalogLoader
    private let mediaPrefetcher: any WallspaceMediaPrefetching
    let wallpaperPreparationService: any WallpaperPreparing
    private var loadTask: Task<Void, Never>?
    private var wallpaperApplyTasks: [String: Task<Void, Never>] = [:]

    init(
        remoteLoader: any WallspaceCatalogLoading = WallspaceRemoteCatalogLoader(),
        cacheInspector: WallspaceCacheCatalogLoader = WallspaceCacheCatalogLoader(),
        mediaPrefetcher: any WallspaceMediaPrefetching = WallspaceMediaPrefetchService(),
        wallpaperPreparationService: any WallpaperPreparing = RemoteWallpaperPreparationService()
    ) {
        self.remoteLoader = remoteLoader
        self.cacheInspector = cacheInspector
        self.mediaPrefetcher = mediaPrefetcher
        self.wallpaperPreparationService = wallpaperPreparationService
    }

    func loadIfNeeded() {
        guard catalog == nil else {
            return
        }

        reload()
    }

    func reload(force: Bool = false) {
        guard loadTask == nil else {
            return
        }

        loadTask = Task {
            await loadCatalog(force: force)
        }
    }

    func importVideo(from url: URL) {
        do {
            _ = try CustomVideoManager.shared.importVideo(from: url)
            reload()
        } catch {
            lastLoadError = "Failed to import video: \(error.localizedDescription)"
        }
    }

    func startApplyingWallpaper(item: WallspaceWallpaperItem, runtime: FluxWallRuntime, onRuntimeAction: @escaping () -> Void) {
        guard wallpaperApplyTasks[item.id] == nil else {
            return
        }

        let task = Task { [weak self] in
            guard let self else {
                return
            }
            await self.applyWallpaper(item: item, runtime: runtime, onRuntimeAction: onRuntimeAction)
        }
        wallpaperApplyTasks[item.id] = task
    }

    func cancelWallpaperDownload(for itemID: String) {
        wallpaperApplyTasks[itemID]?.cancel()
    }

    func isDownloadingWallpaper(_ itemID: String) -> Bool {
        wallpaperTransferPhase[itemID] == .downloading
    }

    func isApplyingWallpaper(_ itemID: String) -> Bool {
        wallpaperTransferPhase[itemID] == .applying
    }

    private func applyWallpaper(item: WallspaceWallpaperItem, runtime: FluxWallRuntime, onRuntimeAction: @escaping () -> Void) async {
        guard !applyingWallpaperIDs.contains(item.id) else {
            return
        }

        applyingWallpaperIDs.insert(item.id)
        wallpaperTransferPhase[item.id] = .downloading
        wallpaperDownloadProgress[item.id] = 0
        lastApplyError = nil
        defer {
            applyingWallpaperIDs.remove(item.id)
            wallpaperTransferPhase[item.id] = nil
            wallpaperDownloadProgress[item.id] = nil
            wallpaperApplyTasks[item.id] = nil
            refreshStats()
        }

        do {
            let localURL = try await wallpaperPreparationService.prepareVideo(for: item) { [weak self] progress in
                Task { @MainActor [weak self] in
                    self?.wallpaperDownloadProgress[item.id] = progress
                }
            }
            try Task.checkCancellation()
            wallpaperTransferPhase[item.id] = .applying
            runtime.selectVideo(localURL)
            onRuntimeAction()
        } catch {
            if isCancellation(error) {
                lastApplyError = nil
                return
            }

            lastApplyError = "Failed to set wallpaper: \(error.localizedDescription)"
        }
    }

    private func isCancellation(_ error: Error) -> Bool {
        if error is CancellationError {
            lastApplyError = nil
            return true
        }

        let nsError = error as NSError
        if nsError.domain == NSURLErrorDomain && nsError.code == NSURLErrorCancelled {
            return true
        }

        if let urlError = error as? URLError, urlError.code == .cancelled {
            return true
        }

        return false
    }

    func prefetchDetailAssets(for item: WallspaceWallpaperItem) async -> Bool {
        await mediaPrefetcher.prefetchPoster(for: item)
        if cacheInspector.hasLocalPreviewHD(for: item) {
            refreshStats()
            return true
        }

        await mediaPrefetcher.prefetchPreviewHD(for: item)
        refreshStats()
        return cacheInspector.hasLocalPreviewHD(for: item)
    }

    private func loadCatalog(force: Bool) async {
        isLoading = true
        defer {
            isLoading = false
            refreshStats()
            loadTask = nil
        }

        do {
            let loadedCatalog = try await remoteLoader.load(forceRefresh: force)
            if let firstHero = loadedCatalog.heroCarousel.items.first {
                await mediaPrefetcher.prefetchPoster(for: firstHero)
            }
            catalog = loadedCatalog
            lastLoadError = nil

            Task {
                if let firstHero = loadedCatalog.heroCarousel.items.first {
                    await mediaPrefetcher.prefetchPreviewHD(for: firstHero)
                    await MainActor.run {
                        refreshStats()
                    }
                }

                await mediaPrefetcher.prefetchCatalogHomeAssets(for: loadedCatalog)
                await MainActor.run {
                    refreshStats()
                }
            }
        } catch {
            catalog = nil
            lastLoadError = error.localizedDescription
        }
    }

    private func refreshStats() {
        let cacheStats = cacheInspector.cacheStats()
        stats = CacheStats(
            posters: cacheStats.posters,
            previews: cacheStats.previews,
            previewHD: cacheStats.previewHD
        )
    }
}

@MainActor
final class ExplorePageStore: ObservableObject {
    @Published private(set) var page: WallspaceExplorePage?
    @Published private(set) var selectedCategory: WallspaceCategory?
    @Published private(set) var selectedCategorySection: WallspaceWallpaperSection?
    @Published private(set) var isLoading = false
    @Published private(set) var isCategoryLoading = false
    @Published private(set) var loadError: String?

    private let service: any WallspaceExplorePageLoading
    private let mediaPrefetcher: any WallspaceMediaPrefetching
    private var loadTask: Task<Void, Never>?
    private var categoryTask: Task<Void, Never>?

    init(
        service: any WallspaceExplorePageLoading = WallspaceExplorePageService(),
        mediaPrefetcher: any WallspaceMediaPrefetching = WallspaceMediaPrefetchService()
    ) {
        self.service = service
        self.mediaPrefetcher = mediaPrefetcher
    }

    func loadIfNeeded() {
        guard page == nil else {
            return
        }

        reload()
    }

    func reload(force: Bool = false) {
        guard loadTask == nil else {
            return
        }

        loadTask = Task {
            isLoading = true
            defer {
                isLoading = false
                loadTask = nil
            }

            do {
                let loadedPage = try await service.load(forceRefresh: force)
                page = loadedPage
                loadError = nil
                Task {
                    await mediaPrefetcher.prefetchPosters(for: loadedPage.latest.items + loadedPage.popular.items)
                }
            } catch {
                if page == nil {
                    loadError = error.localizedDescription
                }
            }
        }
    }

    func retry(force: Bool = false) {
        if selectedCategory == nil {
            reload(force: force)
        } else {
            reloadSelectedCategory(force: force)
        }
    }

    func selectCategory(_ category: WallspaceCategory?) {
        selectedCategory = category
        selectedCategorySection = nil
        loadError = nil

        guard category != nil else {
            return
        }

        reloadSelectedCategory(force: false)
    }

    private func reloadSelectedCategory(force: Bool) {
        guard let category = selectedCategory else {
            return
        }
        guard categoryTask == nil else {
            return
        }

        categoryTask = Task {
            isCategoryLoading = true
            defer {
                isCategoryLoading = false
                categoryTask = nil
            }

            do {
                let section = try await service.loadCategory(id: category.id, name: category.name, forceRefresh: force)
                if selectedCategory?.id == category.id {
                    selectedCategorySection = section
                }
                Task {
                    await mediaPrefetcher.prefetchPosters(for: section.items)
                }
            } catch {
                loadError = error.localizedDescription
            }
        }
    }
}

@MainActor
final class ExploreListingStore: ObservableObject {
    @Published private(set) var target: WallspaceExploreListingTarget?
    @Published private(set) var title = ""
    @Published private(set) var subtitle: String?
    @Published private(set) var items: [WallspaceWallpaperItem] = []
    @Published private(set) var nextPage: Int?
    @Published private(set) var hasMore = false
    @Published private(set) var isInitialLoading = false
    @Published private(set) var isLoadingMore = false
    @Published private(set) var initialLoadError: String?
    @Published private(set) var loadMoreError: String?

    private let loader: any WallspaceExploreListingLoading
    private let mediaPrefetcher: any WallspaceMediaPrefetching
    private var activeGeneration = 0
    private var initialTask: Task<Void, Never>?
    private var loadMoreTask: Task<Void, Never>?
    private var lastFailedPage: Int?

    init(
        loader: any WallspaceExploreListingLoading = WallspaceExplorePageService(),
        mediaPrefetcher: any WallspaceMediaPrefetching = WallspaceMediaPrefetchService()
    ) {
        self.loader = loader
        self.mediaPrefetcher = mediaPrefetcher
    }

    func show(_ target: WallspaceExploreListingTarget) {
        activeGeneration += 1
        initialTask?.cancel()
        loadMoreTask?.cancel()

        self.target = target
        title = target.title
        subtitle = target.subtitle
        items = []
        nextPage = nil
        hasMore = false
        initialLoadError = nil
        loadMoreError = nil
        lastFailedPage = nil

        let generation = activeGeneration
        initialTask = Task {
            await loadInitial(target: target, generation: generation)
        }
    }

    func close() {
        activeGeneration += 1
        initialTask?.cancel()
        loadMoreTask?.cancel()
        target = nil
        title = ""
        subtitle = nil
        items = []
        nextPage = nil
        hasMore = false
        isInitialLoading = false
        isLoadingMore = false
        initialLoadError = nil
        loadMoreError = nil
        lastFailedPage = nil
    }

    func refresh() {
        guard let target else {
            return
        }
        show(target)
    }

    func loadMoreIfNeeded(currentItemID: String) async {
        guard hasMore,
              !isInitialLoading,
              !isLoadingMore,
              currentItemID == items.last?.id,
              let target,
              let page = nextPage
        else {
            return
        }

        let generation = activeGeneration
        await loadMore(target: target, page: page, generation: generation)
    }

    func retryLoadMore() async {
        guard let target, let page = lastFailedPage, !isLoadingMore else {
            return
        }

        let generation = activeGeneration
        await loadMore(target: target, page: page, generation: generation)
    }

    private func loadInitial(target: WallspaceExploreListingTarget, generation: Int) async {
        isInitialLoading = true
        defer {
            if generation == activeGeneration {
                isInitialLoading = false
                initialTask = nil
            }
        }

        do {
            let page = try await loader.loadPage(for: target, page: 1, forceRefresh: false)
            guard generation == activeGeneration, self.target == target else {
                return
            }

            title = page.title
            subtitle = page.subtitle
            items = page.items
            nextPage = page.pagination?.nextPage
            hasMore = page.pagination?.hasMore ?? false
            initialLoadError = nil
            loadMoreError = nil
            lastFailedPage = nil
            Task {
                await mediaPrefetcher.prefetchPosters(for: page.items)
            }
        } catch {
            guard generation == activeGeneration, self.target == target else {
                return
            }
            items = []
            nextPage = nil
            hasMore = false
            initialLoadError = error.localizedDescription
        }
    }

    private func loadMore(target: WallspaceExploreListingTarget, page: Int, generation: Int) async {
        isLoadingMore = true
        loadMoreError = nil
        defer {
            if generation == activeGeneration {
                isLoadingMore = false
                loadMoreTask = nil
            }
        }

        do {
            let result = try await loader.loadPage(for: target, page: page, forceRefresh: false)
            guard generation == activeGeneration, self.target == target else {
                return
            }

            items = merge(existing: items, with: result.items)
            title = result.title
            subtitle = result.subtitle
            nextPage = result.pagination?.nextPage
            hasMore = result.pagination?.hasMore ?? false
            loadMoreError = nil
            lastFailedPage = nil
            Task {
                await mediaPrefetcher.prefetchPosters(for: result.items)
            }
        } catch {
            guard generation == activeGeneration, self.target == target else {
                return
            }
            loadMoreError = error.localizedDescription
            lastFailedPage = page
        }
    }

    private func merge(existing: [WallspaceWallpaperItem], with incoming: [WallspaceWallpaperItem]) -> [WallspaceWallpaperItem] {
        var seen = Set(existing.map(\.id))
        var merged = existing

        for item in incoming where seen.insert(item.id).inserted {
            merged.append(item)
        }

        return merged
    }
}

struct FluxWallControlRootView: View {
    @ObservedObject var runtime: FluxWallRuntime
    @ObservedObject var catalogStore: WallpaperCatalogStore
    @ObservedObject var exploreStore: ExplorePageStore
    @ObservedObject var favoritesStore: FavoriteWallpaperStore

    let onRuntimeAction: () -> Void

    @State private var section: FluxWallBrowserSection = .home
    @State private var detailItem: WallspaceWallpaperItem?
    @StateObject private var exploreListingStore = ExploreListingStore()

    var body: some View {
        ZStack(alignment: .top) {
            FluxWallBackground()

            content
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                .disabled(detailItem != nil || exploreListingStore.target != nil)

            topNavigationBar
                .zIndex(5)
                .opacity(detailItem == nil && exploreListingStore.target == nil ? 1 : 0)
                .allowsHitTesting(detailItem == nil && exploreListingStore.target == nil)

            if exploreListingStore.target != nil {
                ExploreListingPage(
                    store: exploreListingStore,
                    favoritesStore: favoritesStore,
                    openDetail: { detailItem = $0 }
                )
                .background(Color(white: 0.12))
                .transition(.asymmetric(
                    insertion: .move(edge: .trailing),
                    removal: .move(edge: .trailing).combined(with: .opacity)
                ))
                .zIndex(9)
            }

            if let item = detailItem {
                WallpaperDetailView(
                    item: item,
                    runtime: runtime,
                    catalogStore: catalogStore,
                    favoritesStore: favoritesStore,
                    onBack: {
                        withAnimation(.spring(response: 0.35, dampingFraction: 0.85)) {
                            self.detailItem = nil
                        }
                    },
                    onRuntimeAction: onRuntimeAction
                )
                .background(Color(white: 0.12))
                .transition(.asymmetric(
                    insertion: .move(edge: .trailing),
                    removal: .move(edge: .trailing).combined(with: .opacity)
                ))
                .zIndex(10)
            }
        }
        .foregroundStyle(.white)
        .frame(minWidth: FluxWallVisualDesign.minimumWindowSize.width, minHeight: FluxWallVisualDesign.minimumWindowSize.height)
        .onAppear {
            catalogStore.loadIfNeeded()
        }
        .onChange(of: section) { _, newSection in
            if newSection == .explore {
                exploreStore.loadIfNeeded()
            } else {
                exploreListingStore.close()
            }
        }
    }

    private var topNavigationBar: some View {
        HStack(spacing: 32) {
            HStack(spacing: 0) {
                Text("Flux Wall")
                    .font(.system(size: 18, weight: .bold))
                    .foregroundStyle(.white)
            }
            .padding(.leading, 45)
            .padding(.trailing, 10)

            HStack(spacing: 4) {
                ForEach(FluxWallBrowserSection.topNavigationItems) { item in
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

            HStack(spacing: 10) {
//                ToolbarIconButton(systemName: "square.grid.2x2", active: section == .library) {
//                    withAnimation(.spring(response: 0.3, dampingFraction: 0.7)) {
//                        section = .library
//                    }
//                }
//
//                ToolbarIconButton(systemName: "magnifyingglass") {}
//
//                Button(action: {}) {
//                    Text("PRO")
//                        .font(.system(size: 11, weight: .bold))
//                        .padding(.horizontal, 11)
//                        .frame(height: 32)
//                        .background(
//                            Capsule(style: .continuous)
//                                .fill(Color(red: 0.94, green: 0.78, blue: 0.29).opacity(0.16))
//                        )
//                        .overlay {
//                            Capsule(style: .continuous)
//                                .stroke(Color(red: 0.94, green: 0.78, blue: 0.29).opacity(0.45), lineWidth: 1)
//                        }
//                }
//                .buttonStyle(.plain)
//                .foregroundStyle(Color(red: 0.98, green: 0.88, blue: 0.56))
//
//                ToolbarIconButton(systemName: "plus") {
//                    presentImportPanel()
//                }

                ToolbarIconButton(systemName: "gearshape", active: section == .settings) {
                    withAnimation(.spring(response: 0.3, dampingFraction: 0.7)) {
                        section = .settings
                    }
                }
            }
            .padding(.trailing, 45)
        }
        .frame(height: 50)
        .background(Color.clear)
    }

    private var content: some View {
        ZStack {
            PersistentModuleView(isVisible: section == .home) {
                HomeWallpaperView(
                    catalog: catalogStore.catalog,
                    isLoading: catalogStore.isLoading,
                    loadError: catalogStore.lastLoadError,
                    retry: { catalogStore.reload(force: true) },
                    favoritesStore: favoritesStore,
                    openDetail: { detailItem = $0 }
                )
            }

            PersistentModuleView(isVisible: section == .explore) {
                ExploreWallpaperView(
                    page: exploreStore.page,
                    isLoading: exploreStore.isLoading,
                    loadError: exploreStore.loadError,
                    retry: { exploreStore.retry(force: true) },
                    listingStore: exploreListingStore,
                    favoritesStore: favoritesStore,
                    openDetail: { detailItem = $0 }
                )
                .padding(.top, 60)
            }

            PersistentModuleView(isVisible: section == .library) {
                LibraryWallpaperView(
                    catalog: catalogStore.catalog,
                    catalogStore: catalogStore,
                    favoritesStore: favoritesStore,
                    openDetail: { detailItem = $0 }
                )
                .padding(.top, 60)
            }

            PersistentModuleView(isVisible: section == .settings) {
                SettingsWallpaperView(
                    runtime: runtime,
                    onRuntimeAction: onRuntimeAction
                )
                .padding(.top, 60)
            }
        }
    }

    private func presentImportPanel() {
        let panel = NSOpenPanel()
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        panel.allowedContentTypes = [.movie, .video, .quickTimeMovie, .mpeg4Movie]
        if panel.runModal() == .OK, let url = panel.url {
            catalogStore.importVideo(from: url)
        }
    }
}

private struct PersistentModuleView<Content: View>: View {
    let isVisible: Bool
    @ViewBuilder let content: Content

    var body: some View {
        content
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .opacity(isVisible ? 1 : 0)
            .allowsHitTesting(isVisible)
            .accessibilityHidden(!isVisible)
            .zIndex(isVisible ? 1 : 0)
    }
}

enum HeroCarouselPresentation {
    static func previewIndices(currentIndex: Int, itemCount: Int) -> Set<Int> {
        guard itemCount > 0 else {
            return []
        }

        let normalizedIndex = ((currentIndex % itemCount) + itemCount) % itemCount
        guard itemCount > 1 else {
            return [normalizedIndex]
        }

        return [
            normalizedIndex,
            (normalizedIndex + itemCount - 1) % itemCount,
            (normalizedIndex + 1) % itemCount
        ]
    }

    static func thumbnailOverlayOpacity(isSelected: Bool, isHovered: Bool) -> Double {
        isSelected || isHovered ? 0 : 0.34
    }

    static func heroBackgroundScale(isSelected: Bool, overscroll: CGFloat) -> CGFloat {
        let baseScale: CGFloat = isSelected ? 1.04 : 1.0
        guard overscroll > 0 else {
            return baseScale
        }

        return min(baseScale + (overscroll / 1400), 1.14)
    }
}

private enum FluxWallBrowserSection: String, CaseIterable, Identifiable {
    case home
    case explore
    case library
    case settings

    var id: String { rawValue }

    static var topNavigationItems: [Self] {
        [.home, .explore, .library]
    }

    var title: String {
        switch self {
        case .home: "Home"
        case .explore: "Explore"
        case .library: "Library"
        case .settings: "Settings"
        }
    }

    var symbol: String {
        switch self {
        case .home: "play.rectangle.on.rectangle.fill"
        case .explore: "square.stack.3d.forward.dottedline"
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

private struct ToolbarIconButton: View {
    let systemName: String
    var active = false
    let action: () -> Void

    @State private var isHovered = false

    var body: some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: 13, weight: .bold))
                .frame(width: 32, height: 32)
                .background {
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(.white.opacity(active ? 0.16 : (isHovered ? 0.10 : 0.06)))
                }
                .overlay {
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .stroke(.white.opacity(active ? 0.14 : 0.08), lineWidth: 1)
                }
        }
        .buttonStyle(.plain)
        .foregroundStyle(active ? .white : .white.opacity(0.82))
        .onHover { isHovered = $0 }
    }
}

private struct HomeWallpaperView: View {
    private static let scrollCoordinateSpaceName = "home-wallpaper-scroll"

    let catalog: WallspaceWallpaperCatalog?
    let isLoading: Bool
    let loadError: String?
    let retry: () -> Void
    @ObservedObject var favoritesStore: FavoriteWallpaperStore
    let openDetail: (WallspaceWallpaperItem) -> Void

    @State private var featuredIndex = 0
    private let carouselTimer = Timer.publish(every: 10, on: .main, in: .common).autoconnect()
    
    var body: some View {
        GeometryReader { outerGeo in
            let containerWidth = outerGeo.size.width
            let itemWidth = max(200, (containerWidth - 120) / 3.4) // 60*2 padding, 3.4 items visible
            
            Group {
                if isLoading && catalog == nil {
                    loadingState
                } else if let loadError, catalog == nil {
                    CatalogErrorState(title: "Failed to load Home", message: loadError, retry: retry)
                } else {
                    ScrollView {
                        VStack(spacing: 0) {
                            if let items = catalog?.heroCarousel.items, !items.isEmpty {
                                GeometryReader { geo in
                                    let minY = geo.frame(in: .named(Self.scrollCoordinateSpaceName)).minY
                                    let overscroll = max(0, minY)
                                    let containerScale = overscroll > 0 ? 1 + (overscroll / 1200) : 1.0

                                    ZStack(alignment: .bottom) {
                                        HeroCarouselView(
                                            items: items,
                                            currentIndex: $featuredIndex,
                                            overscroll: overscroll,
                                            favoritesStore: favoritesStore,
                                            openDetail: openDetail
                                        )
                                        .scaleEffect(containerScale, anchor: .top)
                                        .offset(y: -overscroll)

                                        CarouselThumbnails(
                                            items: items,
                                            currentIndex: $featuredIndex
                                        )
                                        .offset(y: 0)
                                        .zIndex(2)
                                    }
                                    .frame(width: geo.size.width, height: geo.size.height)
                                }
                                .frame(height: outerGeo.size.height * 0.9)
                                .zIndex(1)
                            }

                            VStack(spacing: 48) {
                                if let catalog {
                                    WallpaperSectionRow(
                                        section: catalog.editorsPick,
                                        favoritesStore: favoritesStore,
                                        openDetail: openDetail,
                                        itemWidth: itemWidth
                                    )
                                    .padding(.top, 48)

                                    WallpaperSectionRow(
                                        section: catalog.trending,
                                        favoritesStore: favoritesStore,
                                        openDetail: openDetail,
                                        itemWidth: itemWidth
                                    )
                                }
                            }
                            .padding(.bottom, 100)
                            .onAppear {
                                print("🏠 Home Container Width: \(containerWidth), Calculated Item Width: \(itemWidth)")
                            }
                        }
                    }
                    .coordinateSpace(name: Self.scrollCoordinateSpaceName)
                }
            }
            .ignoresSafeArea()
        }
        .onReceive(carouselTimer) { _ in
            let count = catalog?.heroCarousel.items.count ?? 0
            guard count > 1 else { return }
            withAnimation(.easeInOut(duration: 0.26)) {
                featuredIndex = (featuredIndex + 1) % count
            }
        }
        .onChange(of: catalog?.heroCarousel.items.count ?? 0) { _, count in
            guard count > 0 else {
                featuredIndex = 0
                return
            }

            if featuredIndex >= count {
                featuredIndex = 0
            }
        }
    }

    private var loadingState: some View {
        VStack(spacing: 16) {
            ProgressView()
                .controlSize(.large)
            Text("Loading wallpapers...")
                .font(.system(size: 16, weight: .semibold))
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

private struct CatalogErrorState: View {
    let title: String
    let message: String
    let retry: () -> Void

    var body: some View {
        VStack(spacing: 16) {
            Image(systemName: "wifi.exclamationmark")
                .font(.system(size: 28, weight: .semibold))
                .foregroundStyle(.white.opacity(0.75))

            VStack(spacing: 6) {
                Text(title)
                    .font(.system(size: 20, weight: .bold))
                Text(message)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(.white.opacity(0.55))
                    .multilineTextAlignment(.center)
            }

            Button(action: retry) {
                Text("Retry")
                    .font(.system(size: 12, weight: .bold))
                    .padding(.horizontal, 20)
                    .frame(height: 38)
                    .background(
                        Capsule(style: .continuous)
                            .fill(.white.opacity(0.12))
                    )
                    .overlay {
                        Capsule(style: .continuous)
                            .stroke(.white.opacity(0.15), lineWidth: 1)
                    }
            }
            .buttonStyle(.plain)
            .foregroundStyle(.white.opacity(0.9))
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(48)
    }
}

private struct HeroCarouselView: View {
    let items: [WallspaceWallpaperItem]
    @Binding var currentIndex: Int
    let overscroll: CGFloat
    @ObservedObject var favoritesStore: FavoriteWallpaperStore
    let openDetail: (WallspaceWallpaperItem) -> Void

    var body: some View {
        let preloadedIndices = HeroCarouselPresentation.previewIndices(
            currentIndex: currentIndex,
            itemCount: items.count
        )

        ZStack {
            ForEach(items.indices, id: \.self) { index in
                let item = items[index]
                HeroCarouselSlide(
                    item: item,
                    isSelected: index == currentIndex,
                    overscroll: overscroll,
                    shouldUsePreview: preloadedIndices.contains(index),
                    isFavorite: favoritesStore.contains(item.id),
                    toggleFavorite: { favoritesStore.toggle(item.id) },
                    openDetail: { openDetail(item) }
                )
                .opacity(index == currentIndex ? 1 : 0)
                .zIndex(index == currentIndex ? 1 : 0)
                .allowsHitTesting(index == currentIndex)
            }
        }
        .animation(.easeInOut(duration: 0.26), value: currentIndex)
    }
}

private struct HeroCarouselSlide: View {
    let item: WallspaceWallpaperItem
    let isSelected: Bool
    let overscroll: CGFloat
    let shouldUsePreview: Bool
    let isFavorite: Bool
    let toggleFavorite: () -> Void
    let openDetail: () -> Void

    @State private var isViewHovered = false
    @StateObject private var slideStore: HeroSlideStore

    init(
        item: WallspaceWallpaperItem,
        isSelected: Bool,
        overscroll: CGFloat,
        shouldUsePreview: Bool,
        isFavorite: Bool,
        toggleFavorite: @escaping () -> Void,
        openDetail: @escaping () -> Void
    ) {
        self.item = item
        self.isSelected = isSelected
        self.overscroll = overscroll
        self.shouldUsePreview = shouldUsePreview
        self.isFavorite = isFavorite
        self.toggleFavorite = toggleFavorite
        self.openDetail = openDetail
        self._slideStore = StateObject(wrappedValue: HeroSlideStore(item: item))
    }

    var body: some View {
        let heroImageScale = HeroCarouselPresentation.heroBackgroundScale(isSelected: isSelected, overscroll: overscroll)

        ZStack(alignment: .bottomLeading) {
            // 背景层：高清优先，普通次之，海报保底
            Group {
                if (isSelected && shouldUsePreview) || slideStore.isHDReady, let videoURL = slideStore.activeVideoURL {
                    FluxWallPreviewPlayerView(url: videoURL, isPlaying: isSelected)
                        .id(videoURL)
                } else {
                    PosterImageView(url: item.resolvedPosterURL())
                }
            }
            .scaleEffect(heroImageScale)
            .frame(minWidth: 0, maxWidth: .infinity, minHeight: 0, maxHeight: .infinity)
            .layoutPriority(-1)
            .clipped()

            // 彻底移除全屏/大范围渐变蒙层，保持原色

            HeroCarouselOverlayContent {
                VStack(alignment: .leading, spacing: 20) {
                    VStack(alignment: .leading, spacing: 32) { // 增加整体大间距
                        VStack(alignment: .leading, spacing: 4) { // 标题和Featured靠拢
                            Text("FEATURED")
                                .font(.system(size: 9, weight: .black))
                                .tracking(2.0)
                                .foregroundStyle(.white.opacity(0.45))

                            Text(item.title)
                                .font(.system(size: 24, weight: .bold))
                                .lineLimit(2)
                                .frame(maxWidth: 440, alignment: .leading)
                                .foregroundStyle(.white.opacity(0.95))
                        }

                        HeroCarouselMetadataRow(item: item)
                            .padding(.top, -12) // 调整元数据位置，让它贴近标题区

                        HStack(spacing: 14) {
                            Button(action: openDetail) {
                                HStack(spacing: 6) {
                                    Text("View Wallpaper")
                                    Image(systemName: "arrow.up.right")
                                        .font(.system(size: 9))
                                }
                                .font(.system(size: 12, weight: .bold))
                                .padding(.horizontal, 20)
                                .frame(height: 38)
                                .background(
                                    Capsule(style: .continuous)
                                        .fill(isViewHovered ? .white : .white.opacity(0.8))
                                )
                                .foregroundStyle(.black)
                            }
                            .buttonStyle(.plain)
                            .onHover { isViewHovered = $0 }

                            IconButton(
                                systemName: isFavorite ? "heart.fill" : "heart",
                                active: isFavorite,
                                action: toggleFavorite
                            )
                            .font(.system(size: 13))
                            .frame(width: 38, height: 38)
                            .background(.white.opacity(0.08), in: Circle())
                            .overlay {
                                Circle()
                                    .stroke(.white.opacity(0.1), lineWidth: 1)
                            }
                        }
                    }
                }
            }
        }
    }
}

private struct HeroCarouselMetadataRow: View {
    let item: WallspaceWallpaperItem

    var body: some View {
        HStack(spacing: 18) {
            Text(item.heroCategoryText)
            Text(item.resolutionText)
            Text(item.fileSizeText)
        }
        .font(.system(size: 12, weight: .medium))
        .foregroundStyle(.white.opacity(0.45))
        .lineLimit(1)
        .minimumScaleFactor(0.85)
    }
}

private struct HeroCarouselOverlayContent<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        content
            .padding(.horizontal, 60)
            .padding(.bottom, 120)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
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
                        .fill(.black.opacity(HeroCarouselPresentation.thumbnailOverlayOpacity(isSelected: isSelected, isHovered: isHovered)))
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .stroke(.white.opacity(isSelected ? 0.6 : (isHovered ? 0.9 : 0)), lineWidth: isSelected || isHovered ? 2 : 0)
                }
                .scaleEffect(isSelected || isHovered ? 1.05 : 1.0)
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
        .animation(.spring(response: 0.3, dampingFraction: 0.7), value: isHovered)
        .animation(.spring(response: 0.4, dampingFraction: 0.8), value: isSelected)
    }
}

private struct ExploreWallpaperView: View {
    let page: WallspaceExplorePage?
    let isLoading: Bool
    let loadError: String?
    let retry: () -> Void
    @ObservedObject var listingStore: ExploreListingStore
    @ObservedObject var favoritesStore: FavoriteWallpaperStore
    let openDetail: (WallspaceWallpaperItem) -> Void

    var body: some View {
        if isLoading && page == nil {
            ProgressView()
                .controlSize(.large)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if let loadError, page == nil {
            CatalogErrorState(title: "Failed to load Explore", message: loadError, retry: retry)
        } else if let page {
            ScrollView {
                VStack(alignment: .leading, spacing: 44) {
                    ExplorePreviewSection(
                        section: page.latest,
                        action: {
                            withAnimation(.spring(response: 0.35, dampingFraction: 0.85)) {
                                listingStore.show(.latest)
                            }
                        },
                        favoritesStore: favoritesStore,
                        openDetail: openDetail
                    )

                    ExploreCategoriesSection(
                        categories: page.categories,
                        openCategory: { category in
                            withAnimation(.spring(response: 0.35, dampingFraction: 0.85)) {
                                listingStore.show(.category(id: category.id, name: category.name))
                            }
                        }
                    )

                    ExplorePreviewSection(
                        section: page.popular,
                        action: {
                            withAnimation(.spring(response: 0.35, dampingFraction: 0.85)) {
                                listingStore.show(.popular)
                            }
                        },
                        favoritesStore: favoritesStore,
                        openDetail: openDetail
                    )
                }
                .padding(.horizontal, 60)
                .padding(.top, 18)
                .padding(.bottom, 100)
            }
        }
    }
}

private struct ExplorePreviewSection: View {
    let section: WallspaceWallpaperSection
    let action: () -> Void
    @ObservedObject var favoritesStore: FavoriteWallpaperStore
    let openDetail: (WallspaceWallpaperItem) -> Void

    private let columns = [
        GridItem(.flexible(), spacing: 18),
        GridItem(.flexible(), spacing: 18),
        GridItem(.flexible(), spacing: 18)
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            ExploreSectionHeader(title: section.title, subtitle: section.subtitle, action: action)

            LazyVGrid(columns: columns, alignment: .leading, spacing: 20) {
                ForEach(section.items) { item in
                    FluxWallCard(
                        item: item,
                        isFavorite: favoritesStore.contains(item.id),
                        toggleFavorite: { favoritesStore.toggle(item.id) },
                        openDetail: { openDetail(item) }
                    )
                }
            }
        }
    }
}

private struct ExploreCategoriesSection: View {
    let categories: [WallspaceCategory]
    let openCategory: (WallspaceCategory) -> Void

    private let columns = [
        GridItem(.flexible(), spacing: 18),
        GridItem(.flexible(), spacing: 18),
        GridItem(.flexible(), spacing: 18)
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            VStack(alignment: .leading, spacing: 6) {
                Text("Categories")
                    .font(.system(size: 22, weight: .bold))
                Text("Browse wallpapers by category")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(.white.opacity(0.4))
            }

            LazyVGrid(columns: columns, alignment: .leading, spacing: 20) {
                ForEach(categories) { category in
                    ExploreCategoryGridCard(category: category) {
                        openCategory(category)
                    }
                }
            }
        }
    }
}

private struct ExploreSectionHeader: View {
    let title: String
    let subtitle: String?
    let action: () -> Void

    var body: some View {
        HStack(alignment: .top, spacing: 16) {
            VStack(alignment: .leading, spacing: 6) {
                Text(title)
                    .font(.system(size: 22, weight: .bold))
                if let subtitle {
                    Text(subtitle)
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(.white.opacity(0.4))
                }
            }

            Spacer()

            Button(action: action) {
                Image(systemName: "chevron.right")
                    .font(.system(size: 20, weight: .bold))
                    .foregroundStyle(.white.opacity(0.9))
                    .frame(width: 28, height: 28)
            }
            .buttonStyle(.plain)
        }
    }
}

private struct ExploreCategoryGridCard: View {
    let category: WallspaceCategory
    let action: () -> Void

    @State private var isHovered = false

    var body: some View {
        Button(action: action) {
            ZStack(alignment: .bottomLeading) {
                PosterImageView(url: categoryPosterURL)
                    .frame(maxWidth: .infinity)
                    .aspectRatio(16 / 9, contentMode: .fit)
                    .clipShape(RoundedRectangle(cornerRadius: FluxWallVisualDesign.thumbnailCornerRadius, style: .continuous))

                RoundedRectangle(cornerRadius: FluxWallVisualDesign.thumbnailCornerRadius, style: .continuous)
                    .fill(.black.opacity(isHovered ? 0.05 : 0.1)) // 极大降低常驻蒙层感

                Text(category.name)
                    .font(.system(size: 18, weight: .black))
                    .foregroundStyle(.white)
                    .padding(18)
                    .shadow(color: .black.opacity(0.8), radius: 4, x: 0, y: 2) // 用文字阴影代替全图蒙层
            }
            .overlay {
                RoundedRectangle(cornerRadius: FluxWallVisualDesign.thumbnailCornerRadius, style: .continuous)
                    .stroke(.white.opacity(isHovered ? 0.18 : 0.08), lineWidth: 1)
            }
            .scaleEffect(isHovered ? 1.02 : 1)
        }
        .frame(maxWidth: .infinity)
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
        .animation(.spring(response: 0.3, dampingFraction: 0.75), value: isHovered)
    }

    private var categoryPosterURL: URL? {
        guard let wallpaperKey = category.wallpaperKey else {
            return nil
        }

        return WallspaceAPIConfiguration.live.mediaBaseURL
            .appendingPathComponent(String(wallpaperKey), isDirectory: true)
            .appendingPathComponent("poster.webp")
    }
}

private struct ExploreListingPage: View {
    @ObservedObject var store: ExploreListingStore
    @ObservedObject var favoritesStore: FavoriteWallpaperStore
    let openDetail: (WallspaceWallpaperItem) -> Void

    private let columns = [
        GridItem(.flexible(), spacing: 18),
        GridItem(.flexible(), spacing: 18),
        GridItem(.flexible(), spacing: 18)
    ]

    var body: some View {
        if store.isInitialLoading && store.items.isEmpty {
            ProgressView()
                .controlSize(.large)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if let error = store.initialLoadError, store.items.isEmpty {
            CatalogErrorState(title: "Failed to load \(store.title)", message: error, retry: { store.refresh() })
        } else {
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    ExploreListingHeader(
                        title: store.title,
                        subtitle: store.subtitle,
                        onBack: {
                            withAnimation(.spring(response: 0.35, dampingFraction: 0.85)) {
                                store.close()
                            }
                        }
                    )

                    LazyVGrid(columns: columns, alignment: .leading, spacing: 20) {
                        ForEach(store.items) { item in
                            FluxWallCard(
                                item: item,
                                isFavorite: favoritesStore.contains(item.id),
                                toggleFavorite: { favoritesStore.toggle(item.id) },
                                openDetail: { openDetail(item) }
                            )
                            .id(item.id)
                            .onAppear {
                                Task {
                                    await store.loadMoreIfNeeded(currentItemID: item.id)
                                }
                            }
                        }
                    }

                    ExploreListingFooter(store: store)
                }
                .padding(.horizontal, 60)
                .padding(.top, 18)
                .padding(.bottom, 100)
            }
        }
    }
}

private struct ExploreListingHeader: View {
    let title: String
    let subtitle: String?
    let onBack: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                IconButton(systemName: "chevron.left", action: onBack)
                    .offset(y: -10)

                Spacer()
            }

            VStack(alignment: .leading, spacing: 6) {
                Text(title)
                    .font(.system(size: 22, weight: .bold))
                if let subtitle {
                    Text(subtitle)
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(.white.opacity(0.4))
                }
            }
        }
    }
}

private struct ExploreListingFooter: View {
    @ObservedObject var store: ExploreListingStore

    var body: some View {
        VStack(spacing: 12) {
            if store.isLoadingMore {
                ProgressView()
                    .controlSize(.regular)
            } else if let loadMoreError = store.loadMoreError {
                Text(loadMoreError)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(.white.opacity(0.58))

                Button(action: {
                    Task {
                        await store.retryLoadMore()
                    }
                }) {
                    Text("Load More")
                        .font(.system(size: 12, weight: .bold))
                        .padding(.horizontal, 20)
                        .frame(height: 38)
                        .background(
                            Capsule(style: .continuous)
                                .fill(.white.opacity(0.12))
                        )
                        .overlay {
                            Capsule(style: .continuous)
                                .stroke(.white.opacity(0.15), lineWidth: 1)
                        }
                }
                .buttonStyle(.plain)
                .foregroundStyle(.white.opacity(0.9))
            } else if !store.hasMore, !store.items.isEmpty {
                Text("No more wallpapers")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(.white.opacity(0.35))
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 12)
    }
}

private struct WallpaperSectionRow: View {
    let section: WallspaceWallpaperSection
    @ObservedObject var favoritesStore: FavoriteWallpaperStore
    let openDetail: (WallspaceWallpaperItem) -> Void
    var showAddButton: Bool = false
    var onAdd: (() -> Void)? = nil
    var itemWidth: CGFloat = FluxWallVisualDesign.wallpaperSectionCardSize.width

    var body: some View {
        let cardSize = CGSize(width: itemWidth, height: itemWidth / (16/9))
        
        VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 2) {
                Text(section.title)
                    .font(.system(size: 22, weight: .bold))
                    .padding(.horizontal, 60)
                if let subtitle = section.subtitle {
                    Text(subtitle)
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(.white.opacity(0.4))
                        .padding(.horizontal, 60)
                }
            }

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: FluxWallVisualDesign.wallpaperSectionCardSpacing) {
                    if showAddButton {
                        AddVideoButton(action: onAdd ?? {}, itemWidth: itemWidth)
                    }

                    ForEach(section.items) { item in
                        FluxWallCard(
                            item: item,
                            isFavorite: favoritesStore.contains(item.id),
                            toggleFavorite: { favoritesStore.toggle(item.id) },
                            openDetail: { openDetail(item) },
                            cardSize: cardSize
                        )
                    }
                }
                .padding(.horizontal, 60)
            }
        }
    }
}

private struct AddVideoButton: View {
    let action: () -> Void
    var itemWidth: CGFloat = FluxWallVisualDesign.wallpaperSectionCardSize.width
    @State private var isHovered = false

    var body: some View {
        Button(action: action) {
            VStack(spacing: 12) {
                Image(systemName: "plus.circle.fill")
                    .font(.system(size: 32))
                Text("添加视频")
                    .font(.system(size: 14, weight: .bold))
            }
            .frame(width: itemWidth, height: itemWidth / (16/9))
            .background {
                RoundedRectangle(cornerRadius: FluxWallVisualDesign.thumbnailCornerRadius, style: .continuous)
                    .fill(.white.opacity(isHovered ? 0.12 : 0.06))
                    .overlay {
                        RoundedRectangle(cornerRadius: FluxWallVisualDesign.thumbnailCornerRadius, style: .continuous)
                            .strokeBorder(.white.opacity(0.1), style: StrokeStyle(lineWidth: 2, dash: [6]))
                    }
            }
            .foregroundStyle(.white.opacity(isHovered ? 0.9 : 0.6))
            .scaleEffect(isHovered ? 1.02 : 1.0)
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
        .animation(.spring(response: 0.3, dampingFraction: 0.7), value: isHovered)
    }
}

private struct CustomEmptySection: View {
    let onAdd: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Custom Videos")
                .font(.system(size: 22, weight: .bold))
                .padding(.horizontal, 60)

            AddVideoButton(action: onAdd, itemWidth: 280)
                .padding(.horizontal, 60)
        }
    }
}

private struct LibraryWallpaperView: View {
    let catalog: WallspaceWallpaperCatalog?
    @ObservedObject var catalogStore: WallpaperCatalogStore
    @ObservedObject var favoritesStore: FavoriteWallpaperStore
    let openDetail: (WallspaceWallpaperItem) -> Void

    private let columns = [
        GridItem(.adaptive(minimum: 200, maximum: 280), spacing: 20)
    ]

    var body: some View {
        let items = catalog.map { favoritesStore.favoriteItems(from: $0) } ?? []

        ScrollView {
            VStack(alignment: .leading, spacing: 48) {
                // Custom Videos Section
                VStack(alignment: .leading, spacing: 16) {
                    Text("Custom Videos")
                        .font(.system(size: 24, weight: .bold))

                    if let catalog {
                        if !catalog.custom.items.isEmpty {
                            ScrollView(.horizontal, showsIndicators: false) {
                                HStack(spacing: FluxWallVisualDesign.wallpaperSectionCardSpacing) {
                                    AddVideoButton(action: {
                                        let panel = NSOpenPanel()
                                        panel.allowsMultipleSelection = false
                                        panel.canChooseDirectories = false
                                        panel.allowedContentTypes = [.movie, .video, .quickTimeMovie, .mpeg4Movie]
                                        if panel.runModal() == .OK, let url = panel.url {
                                            catalogStore.importVideo(from: url)
                                        }
                                    }, itemWidth: 280)

                                    ForEach(catalog.custom.items) { item in
                                        FluxWallCard(
                                            item: item,
                                            isFavorite: favoritesStore.contains(item.id),
                                            toggleFavorite: { favoritesStore.toggle(item.id) },
                                            openDetail: { openDetail(item) },
                                            cardSize: FluxWallVisualDesign.wallpaperSectionCardSize
                                        )
                                    }
                                }
                            }
                        } else {
                            AddVideoButton(action: {
                                let panel = NSOpenPanel()
                                panel.allowsMultipleSelection = false
                                panel.canChooseDirectories = false
                                panel.allowedContentTypes = [.movie, .video, .quickTimeMovie, .mpeg4Movie]
                                if panel.runModal() == .OK, let url = panel.url {
                                    catalogStore.importVideo(from: url)
                                }
                            }, itemWidth: 280)
                        }
                    }
                }

                // Favorites Section
                VStack(alignment: .leading, spacing: 24) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Saved Wallpapers")
                            .font(.system(size: 24, weight: .bold))
                        Text("Your collection of \(items.count) saved wallpapers")
                            .font(.system(size: 13, weight: .medium))
                            .foregroundStyle(.white.opacity(0.5))
                    }

                    if items.isEmpty {
                        EmptyCatalogView(
                            title: "No saved wallpapers yet",
                            message: "Saved wallpapers will appear here."
                        )
                        .frame(maxWidth: 540)
                    } else {
                        LazyVGrid(columns: columns, alignment: .leading, spacing: 24) {
                            ForEach(items) { item in
                                FluxWallCard(
                                    item: item,
                                    isFavorite: true,
                                    toggleFavorite: { favoritesStore.toggle(item.id) },
                                    openDetail: { openDetail(item) }
                                )
                            }
                        }
                    }
                }
            }
            .padding(FluxWallVisualDesign.padding)
            .padding(.top, 40)
        }
    }
}

private struct WallpaperDetailView: View {
    let item: WallspaceWallpaperItem
    @ObservedObject var runtime: FluxWallRuntime
    @ObservedObject var catalogStore: WallpaperCatalogStore
    @ObservedObject var favoritesStore: FavoriteWallpaperStore
    let onBack: () -> Void
    let onRuntimeAction: () -> Void

    @StateObject private var previewController: WallpaperDetailPreviewController
    @State private var isApplyHovered = false

    init(
        item: WallspaceWallpaperItem,
        runtime: FluxWallRuntime,
        catalogStore: WallpaperCatalogStore,
        favoritesStore: FavoriteWallpaperStore,
        onBack: @escaping () -> Void,
        onRuntimeAction: @escaping () -> Void
    ) {
        self.item = item
        self.runtime = runtime
        self.catalogStore = catalogStore
        self.favoritesStore = favoritesStore
        self.onBack = onBack
        self.onRuntimeAction = onRuntimeAction
        _previewController = StateObject(
            wrappedValue: WallpaperDetailPreviewController(
                resolveLocalHDURL: { item.localPreviewHDURL },
                prepareHD: { await catalogStore.prefetchDetailAssets(for: item) }
            )
        )
    }

    var body: some View {
        ZStack(alignment: .topLeading) {
            Color(white: 0.12)
                .ignoresSafeArea()

            detailBackground
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .clipped()
                .ignoresSafeArea()
                // Keep transient preview states on the media layer; poster stays mounted until the HD player is display-ready.
                .overlay {
                    if previewController.isLoadingOverlayVisible {
                        WallpaperDetailLoadingOverlay()
                    } else if case .failed(let message) = previewController.state {
                        WallpaperDetailRetryOverlay(message: message) {
                            Task {
                                await previewController.retry()
                            }
                        }
                    }
                }

            VStack {
                detailBar
                    .frame(maxWidth: .infinity)
                    .padding(FluxWallVisualDesign.padding)

                Spacer()

                HStack(alignment: .bottom) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(item.title)
                            .font(.system(size: 32, weight: .bold))
                        MetadataLine(item: item)
                        if let lastApplyError = catalogStore.lastApplyError {
                            Text(lastApplyError)
                                .font(.system(size: 12, weight: .medium))
                                .foregroundStyle(.white.opacity(0.72))
                                .padding(.top, 4)
                        }
                    }

                    Spacer()
                }
                .frame(maxWidth: .infinity)
                .padding(FluxWallVisualDesign.padding)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .task(id: item.id) {
            await previewController.loadPreview()
        }
    }

    @ViewBuilder
    private var detailBackground: some View {
        GeometryReader { geo in
            ZStack {
                if case .playingHD(let url) = previewController.state {
                    let playbackToken = previewController.activePlaybackRequestToken
                    FluxWallPreviewPlayerView(url: url, isPlaying: true) {
                        if let playbackToken {
                            previewController.markDisplayReady(for: playbackToken)
                        }
                    }
                    .frame(width: geo.size.width, height: geo.size.height)
                    .layoutPriority(-1)
                    .clipped()
                }

                PosterImageView(url: item.resolvedPosterURL())
                    .frame(width: geo.size.width, height: geo.size.height)
                    .opacity(isPosterSurfaceVisible ? 1 : 0)
            }
            .frame(width: geo.size.width, height: geo.size.height)
            .clipped()
        }
    }

    private var isPosterSurfaceVisible: Bool {
        if case .playingHD = previewController.state {
            return previewController.isLoadingOverlayVisible
        }
        return true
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

            if runtime.currentWallpaperItemID == item.id {
                Button {
                    runtime.removeWallpaper()
                    onRuntimeAction()
                } label: {
                    Text("Remove Wallpaper")
                        .font(.system(size: 12, weight: .bold))
                        .padding(.horizontal, 20)
                        .frame(height: 38)
                }
                .buttonStyle(.plain)
                .background(
                    Capsule(style: .continuous)
                        .fill(.white.opacity(0.12))
                )
                .overlay {
                    Capsule(style: .continuous)
                        .stroke(.white.opacity(0.15), lineWidth: 1)
                }
                .foregroundStyle(.white.opacity(0.9))
                .offset(y: -10)
                .padding(.trailing, 10)
            } else if catalogStore.isDownloadingWallpaper(item.id) {
                HStack(spacing: 10) {
                    VStack(alignment: .trailing, spacing: 6) {
                        let progress = catalogStore.wallpaperDownloadProgress[item.id] ?? 0

                        Text("Downloading \(Int(progress * 100))%")
                            .font(.system(size: 12, weight: .bold))
                            .foregroundStyle(.white.opacity(0.9))

                        ProgressView(value: progress)
                            .frame(width: 120)
                            .tint(.white.opacity(0.92))
                    }

                    Button {
                        catalogStore.cancelWallpaperDownload(for: item.id)
                    } label: {
                        Text("Cancel Download")
                            .font(.system(size: 12, weight: .bold))
                            .padding(.horizontal, 16)
                            .frame(height: 38)
                    }
                    .buttonStyle(.plain)
                    .background(
                        Capsule(style: .continuous)
                            .fill(.white.opacity(0.08))
                    )
                    .overlay {
                        Capsule(style: .continuous)
                            .stroke(.white.opacity(0.12), lineWidth: 1)
                    }
                    .foregroundStyle(.white.opacity(0.82))
                }
                .offset(y: -10)
                .padding(.trailing, 10)
            } else {
                Button {
                    catalogStore.startApplyingWallpaper(
                        item: item,
                        runtime: runtime,
                        onRuntimeAction: onRuntimeAction
                    )
                } label: {
                    Text(catalogStore.isApplyingWallpaper(item.id) ? "Applying..." : "Set as Wallpaper")
                        .font(.system(size: 12, weight: .bold))
                        .padding(.horizontal, 20)
                        .frame(height: 38)
                }
                .buttonStyle(.plain)
                .background(
                    Capsule(style: .continuous)
                        .fill(item.masterURL == nil ? .white.opacity(0.3) : (isApplyHovered ? .white : .white.opacity(0.9)))
                )
                .foregroundStyle(.black)
                .onHover { isApplyHovered = $0 }
                .disabled(item.masterURL == nil || catalogStore.applyingWallpaperIDs.contains(item.id))
                .offset(y: -10)
                .padding(.trailing, 10)
            }
        }
    }
}

private struct WallpaperDetailLoadingOverlay: View {
    var body: some View {
        VStack(spacing: 14) {
            ProgressView()
                .controlSize(.small)

            Text("Preparing high-quality preview...")
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(.white.opacity(0.8))
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .background(Color.white.opacity(0.05))
                .clipShape(Capsule())
                .overlay(
                    Capsule()
                        .stroke(Color.white.opacity(0.2), lineWidth: 1)
                )
                .tracking(0.5)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .padding(.top, 96)
        .transition(.opacity)
    }
}

private struct WallpaperDetailRetryOverlay: View {
    let message: String
    let retry: () -> Void

    var body: some View {
        VStack(spacing: 12) {
            Text(message)
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(.white.opacity(0.82))

            Button(action: retry) {
                Text("Retry")
                    .font(.system(size: 11, weight: .bold))
                    .padding(.horizontal, 12)
                    .frame(height: 28)
            }
            .buttonStyle(.plain)
            .background(
                Capsule(style: .continuous)
                    .fill(.white.opacity(0.14))
            )
            .overlay {
                Capsule(style: .continuous)
                    .stroke(.white.opacity(0.18), lineWidth: 1)
            }
            .foregroundStyle(.white.opacity(0.92))
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .padding(.top, 96)
    }
}

private struct SettingsWallpaperView: View {
    @ObservedObject var runtime: FluxWallRuntime
    let onRuntimeAction: () -> Void

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Settings")
                        .font(.system(size: 22, weight: .bold))
                    Text("Startup, playback, and power behavior for your desktop wallpaper.")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(.white.opacity(0.5))
                }

                HStack(spacing: 8) {
                    SettingsBadge(text: runtime.playbackSpeed.label, tone: Color(red: 0.23, green: 0.61, blue: 0.98))
                    SettingsBadge(
                        text: runtime.currentPowerState.isLowPowerModeEnabled ? "Low Power On" : "Low Power Off",
                        tone: Color(red: 0.40, green: 0.83, blue: 0.52)
                    )
                    SettingsBadge(
                        text: batteryBadgeText,
                        tone: Color(red: 0.98, green: 0.73, blue: 0.24)
                    )
                }

                VStack(spacing: 16) {
                    SettingsFeatureCard(
                        title: "Launch at Login",
                        subtitle: "Open Flux Wall as soon as you sign in, so the wallpaper engine is ready without a manual launch.",
                        symbol: "power.circle.fill",
                        accent: Color(red: 0.99, green: 0.66, blue: 0.18)
                    ) {
                        Toggle("", isOn: Binding(
                            get: { runtime.isStartAtLoginEnabled },
                            set: { enabled in
                                runtime.setStartAtLogin(enabled)
                                onRuntimeAction()
                            }
                        ))
                        .labelsHidden()
                        .toggleStyle(.switch)
                        .controlSize(.small)
                    } footer: {
                        Text(runtime.isStartAtLoginEnabled ? "Flux Wall will launch at the next login." : "Flux Wall stays out of startup items until you enable it.")
                            .font(.system(size: 10, weight: .medium))
                            .foregroundStyle(.white.opacity(0.55))
                    }

                    SettingsFeatureCard(
                        title: "Playback Speed",
                        subtitle: "Choose how quickly the active wallpaper loops. Changes apply immediately to the desktop playback engine.",
                        symbol: "gauge.with.dots.needle.50percent",
                        accent: Color(red: 0.35, green: 0.80, blue: 0.98)
                    ) {
                        HStack(spacing: 6) {
                            ForEach(FluxWallPlaybackSpeed.allCases, id: \.self) { speed in
                                PlaybackSpeedButton(
                                    label: speed.label,
                                    isSelected: runtime.playbackSpeed == speed
                                ) {
                                    runtime.setPlaybackSpeed(speed)
                                    onRuntimeAction()
                                }
                            }
                        }
                    } footer: {
                        Text("Current speed: \(runtime.playbackSpeed.label).")
                            .font(.system(size: 10, weight: .medium))
                            .foregroundStyle(.white.opacity(0.55))
                    }

                    SettingsFeatureCard(
                        title: "Auto-pause in Low Power Mode",
                        subtitle: "Pause wallpaper playback whenever macOS enters Low Power Mode, then continue automatically when the system leaves it.",
                        symbol: "bolt.slash.circle.fill",
                        accent: Color(red: 0.38, green: 0.86, blue: 0.54)
                    ) {
                        Toggle("", isOn: Binding(
                            get: { runtime.autoPauseInLowPowerMode },
                            set: { enabled in
                                runtime.setAutoPauseInLowPowerMode(enabled)
                                onRuntimeAction()
                            }
                        ))
                        .labelsHidden()
                        .toggleStyle(.switch)
                        .controlSize(.small)
                    } footer: {
                        Text(lowPowerFooterText)
                            .font(.system(size: 10, weight: .medium))
                            .foregroundStyle(.white.opacity(0.55))
                    }

                    SettingsFeatureCard(
                        title: "Auto-pause below 20% battery",
                        subtitle: "Protect battery life by pausing the wallpaper when charge drops under 20%, then resume once the battery recovers.",
                        symbol: "battery.25percent",
                        accent: Color(red: 0.99, green: 0.81, blue: 0.19)
                    ) {
                        Toggle("", isOn: Binding(
                            get: { runtime.autoPauseOnLowBattery },
                            set: { enabled in
                                runtime.setAutoPauseOnLowBattery(enabled)
                                onRuntimeAction()
                            }
                        ))
                        .labelsHidden()
                        .toggleStyle(.switch)
                        .controlSize(.small)
                    } footer: {
                        Text(lowBatteryFooterText)
                            .font(.system(size: 10, weight: .medium))
                            .foregroundStyle(.white.opacity(0.55))
                    }
                }
            }
            .padding(20)
            .frame(maxWidth: 780, alignment: .leading)
        }
    }

    private var batteryBadgeText: String {
        if let batteryLevel = runtime.currentPowerState.batteryLevel {
            return "Battery \(batteryLevel)%"
        }

        return "No Battery Data"
    }

    private var lowPowerFooterText: String {
        if runtime.currentPowerState.isLowPowerModeEnabled {
            return runtime.autoPauseInLowPowerMode
                ? "Low Power Mode is active now, so playback will stay paused until the system exits that state."
                : "Low Power Mode is active now, but playback will continue because this guardrail is off."
        }

        return "Low Power Mode is currently off."
    }

    private var lowBatteryFooterText: String {
        guard let batteryLevel = runtime.currentPowerState.batteryLevel else {
            return "Battery percentage is unavailable on this Mac, so this rule only takes effect on hardware that reports battery charge."
        }

        if batteryLevel < 20 {
            return runtime.autoPauseOnLowBattery
                ? "Battery is currently at \(batteryLevel)%, so playback stays paused until charge rises back above the threshold."
                : "Battery is currently at \(batteryLevel)%, but playback will continue because this rule is off."
        }

        return "Battery is currently at \(batteryLevel)%."
    }
}

private struct SettingsFeatureCard<Control: View, Footer: View>: View {
    let title: String
    let subtitle: String
    let symbol: String
    let accent: Color
    @ViewBuilder let control: Control
    @ViewBuilder let footer: Footer

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .top, spacing: 10) {
                ZStack {
                    Circle()
                        .fill(accent.opacity(0.22))
                        .frame(width: 30, height: 30)
                    Image(systemName: symbol)
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(accent)
                }

                VStack(alignment: .leading, spacing: 3) {
                    Text(title)
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(.white)
                    Text(subtitle)
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(.white.opacity(0.62))
                        .fixedSize(horizontal: false, vertical: true)
                }

                Spacer(minLength: 12)

                control
            }

            footer
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background {
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [
                            accent.opacity(0.18),
                            .white.opacity(0.05),
                            .black.opacity(0.22)
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
                .overlay {
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .stroke(.white.opacity(0.10), lineWidth: 1)
                }
        }
    }
}

private struct PlaybackSpeedButton: View {
    let label: String
    let isSelected: Bool
    let action: () -> Void

    @State private var isHovered = false

    var body: some View {
        Button(action: action) {
            Text(label)
                .font(.system(size: 10, weight: .bold))
                .padding(.horizontal, 8)
                .frame(height: 22)
                .background {
                    Capsule()
                        .fill(isSelected ? .white : .white.opacity(isHovered ? 0.12 : 0.07))
                }
                .overlay {
                    Capsule()
                        .stroke(.white.opacity(isSelected ? 0 : 0.12), lineWidth: 1)
                }
                .foregroundStyle(isSelected ? .black : .white)
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
    }
}

private struct SettingsBadge: View {
    let text: String
    let tone: Color

    var body: some View {
        Text(text)
            .font(.system(size: 9, weight: .bold))
            .padding(.horizontal, 6)
            .frame(height: 18)
            .background {
                Capsule()
                    .fill(tone.opacity(0.18))
                    .overlay {
                        Capsule()
                            .stroke(tone.opacity(0.32), lineWidth: 1)
                    }
            }
            .foregroundStyle(.white.opacity(0.9))
    }
}

private struct PreviewOrPosterView: View {
    let item: WallspaceWallpaperItem
    var previewURL: URL? = nil
    var prefersHDPreview = false
    var shouldUsePreview = true
    var isPlaying = true
    var onReady: (() -> Void)? = nil

    var body: some View {
        if shouldUsePreview, let url = item.resolvedPlayablePreviewURL(preferHD: prefersHDPreview) {
            FluxWallPreviewPlayerView(url: url, isPlaying: isPlaying, onReady: onReady)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            PosterImageView(url: item.resolvedPosterURL())
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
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
        .font(.system(size: 11, weight: .semibold))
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
            Color(white: 0.1)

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

@MainActor
final class HeroSlideStore: ObservableObject {
    @Published var activeVideoURL: URL?
    @Published var isHDReady = false
    
    private let item: WallspaceWallpaperItem
    private let mediaPrefetcher: any WallspaceMediaPrefetching

    init(
        item: WallspaceWallpaperItem,
        mediaPrefetcher: any WallspaceMediaPrefetching = WallspaceMediaPrefetchService()
    ) {
        self.item = item
        self.mediaPrefetcher = mediaPrefetcher
        prepareResources()
    }

    func prepareResources() {
        let hdURL = item.resolvedPlayablePreviewURL(preferHD: true)
        let sdURL = item.resolvedPlayablePreviewURL(preferHD: false)
        
        if hdURL != nil {
            self.activeVideoURL = hdURL
            self.isHDReady = true
        } else {
            self.activeVideoURL = sdURL
            
            Task { [item, mediaPrefetcher] in
                await mediaPrefetcher.prefetchPreviewHD(for: item)
                let updatedHD = item.resolvedPlayablePreviewURL(preferHD: true)
                
                await MainActor.run {
                    if let url = updatedHD {
                        withAnimation {
                            self.activeVideoURL = url
                            self.isHDReady = true
                        }
                    }
                }
            }
        }
    }
}

private extension WallspaceWallpaperItem {
    var heroCategoryText: String {
        if let categoryID, let categoryName = Self.wallspaceCategoryNames[categoryID] {
            return categoryName
        }
        if let creator, !creator.isEmpty {
            return creator
        }
        return "Featured"
    }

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

    private static let wallspaceCategoryNames: [Int: String] = [
        1: "Nature",
        2: "Space",
        3: "Anime",
        4: "Cars",
        5: "City",
        7: "Video Games",
        9: "Sci-fi",
        14: "Fantasy",
        15: "Cats"
    ]
}
