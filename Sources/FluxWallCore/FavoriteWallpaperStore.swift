import Combine
import Foundation

@MainActor
public final class FavoriteWallpaperStore: ObservableObject {
    public static let defaultKey = "local.fluxwall.favoriteWallpapers"

    @Published public private(set) var favoriteIDs: [String]

    private let defaults: UserDefaults
    private let key: String

    public init(defaults: UserDefaults = .standard, key: String = FavoriteWallpaperStore.defaultKey) {
        self.defaults = defaults
        self.key = key
        self.favoriteIDs = defaults.stringArray(forKey: key) ?? []
    }

    public func contains(_ id: String) -> Bool {
        favoriteIDs.contains(id)
    }

    public func toggle(_ id: String) {
        if let index = favoriteIDs.firstIndex(of: id) {
            favoriteIDs.remove(at: index)
        } else {
            favoriteIDs.append(id)
        }
        persist()
    }

    public func favoriteItems(from catalog: WallspaceWallpaperCatalog) -> [WallspaceWallpaperItem] {
        favoriteIDs.compactMap { catalog.item(id: $0) }
    }

    private func persist() {
        defaults.set(favoriteIDs, forKey: key)
    }
}
