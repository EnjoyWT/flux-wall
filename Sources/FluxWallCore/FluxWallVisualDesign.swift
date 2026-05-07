import Foundation

public enum FluxWallVisualDesign {
    public static let windowSize = CGSize(width: 1400, height: 946)
    public static let minimumWindowSize = CGSize(width: 1060, height: 700)
    public static let heroAspectRatio: CGFloat = 16.0 / 9.0
    public static let topNavigationHeight: CGFloat = 58
    public static let sidebarWidth: CGFloat = 0
    public static let circleControlSize: CGFloat = 58
    public static let wallpaperSectionCardSize = CGSize(
        width: 280,
        height: 280 / heroAspectRatio
    )
    public static let wallpaperSectionCardSpacing: CGFloat = 18
    
    // Corner Radii
    public static let cardCornerRadius: CGFloat = 24
    public static let thumbnailCornerRadius: CGFloat = 18
    public static let heroCornerRadius: CGFloat = 36
    public static let controlCornerRadius: CGFloat = 16
    
    // Spacing
    public static let padding: CGFloat = 40
    public static let sectionSpacing: CGFloat = 48
    
    public static let artworkMaximumSize = CGSize(width: 1280, height: 720)
}
