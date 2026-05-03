import AppKit
import AVFoundation
import Combine
import FluxWallCore

@MainActor
final class FluxWallControlWindowController: NSWindowController {
    private enum Section: Int, CaseIterable {
        case home
        case library
        case lockScreen
        case settings

        var title: String {
            switch self {
            case .home: "Home"
            case .library: "Library"
            case .lockScreen: "Lock"
            case .settings: "Settings"
            }
        }

        var symbol: String {
            switch self {
            case .home: "sparkles"
            case .library: "rectangle.stack.fill"
            case .lockScreen: "lock.display"
            case .settings: "gearshape.fill"
            }
        }
    }

    private let runtime: FluxWallRuntime
    private let onRuntimeAction: () -> Void
    private let contentContainer = NSView()
    private lazy var artworkStore = FluxWallArtworkStore(onUpdate: { [weak self] in
        self?.refresh()
    })
    private var selectedSection: Section = .home
    private var navButtons: [NSButton] = []
    private var stateCancellable: AnyCancellable?

    init(runtime: FluxWallRuntime, onRuntimeAction: @escaping () -> Void) {
        self.runtime = runtime
        self.onRuntimeAction = onRuntimeAction

        let window = NSWindow(
            contentRect: NSRect(origin: .zero, size: FluxWallVisualDesign.windowSize),
            styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        window.title = "Flux Wall"
        window.titlebarAppearsTransparent = true
        window.titleVisibility = .hidden
        window.isReleasedWhenClosed = false
        window.minSize = FluxWallVisualDesign.minimumWindowSize
        window.backgroundColor = .black

        super.init(window: window)
        window.delegate = self
        buildWindow()
        refresh()

        stateCancellable = runtime.objectWillChange.sink { [weak self] _ in
            DispatchQueue.main.async {
                self?.refresh()
            }
        }
    }

    required init?(coder: NSCoder) {
        nil
    }

    override func showWindow(_ sender: Any?) {
        super.showWindow(sender)
        refresh()
    }

    func refresh() {
        renderContent()
    }

    private func buildWindow() {
        guard let contentView = window?.contentView else {
            return
        }

        contentView.wantsLayer = true
        contentView.layer?.backgroundColor = NSColor.black.cgColor
        contentContainer.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(contentContainer)
        contentContainer.pinEdges(to: contentView)
    }

    private func renderContent() {
        contentContainer.subviews.forEach { $0.removeFromSuperview() }
        navButtons.removeAll()

        let background = FluxWallHeroBackgroundView()
        background.configure(image: artworkStore.artwork(for: runtime.selectedVideo))
        background.translatesAutoresizingMaskIntoConstraints = false
        contentContainer.addSubview(background)
        background.pinEdges(to: contentContainer)

        let scrim = NSView()
        scrim.wantsLayer = true
        scrim.layer?.backgroundColor = NSColor.black.withAlphaComponent(0.04).cgColor
        scrim.translatesAutoresizingMaskIntoConstraints = false
        contentContainer.addSubview(scrim)
        scrim.pinEdges(to: contentContainer)

        let topBar = makeTopBar()
        contentContainer.addSubview(topBar)
        NSLayoutConstraint.activate([
            topBar.topAnchor.constraint(equalTo: contentContainer.topAnchor, constant: 30),
            topBar.leadingAnchor.constraint(equalTo: contentContainer.leadingAnchor, constant: 46),
            topBar.trailingAnchor.constraint(equalTo: contentContainer.trailingAnchor, constant: -46),
            topBar.heightAnchor.constraint(equalToConstant: FluxWallVisualDesign.topNavigationHeight)
        ])

        switch selectedSection {
        case .home:
            addHomeOverlay()
        case .library:
            addLibraryOverlay()
        case .lockScreen:
            addLockOverlay()
        case .settings:
            addSettingsOverlay()
        }
    }

    private func makeTopBar() -> NSView {
        let root = NSView()
        root.translatesAutoresizingMaskIntoConstraints = false

        let brand = makeBrand()
        root.addSubview(brand)
        NSLayoutConstraint.activate([
            brand.leadingAnchor.constraint(equalTo: root.leadingAnchor),
            brand.centerYAnchor.constraint(equalTo: root.centerYAnchor)
        ])

        let nav = makeNavigationPill()
        root.addSubview(nav)
        NSLayoutConstraint.activate([
            nav.centerXAnchor.constraint(equalTo: root.centerXAnchor),
            nav.centerYAnchor.constraint(equalTo: root.centerYAnchor),
            nav.heightAnchor.constraint(equalToConstant: FluxWallVisualDesign.topNavigationHeight)
        ])

        let actions = NSStackView()
        actions.orientation = .horizontal
        actions.spacing = 14
        actions.translatesAutoresizingMaskIntoConstraints = false
        actions.addArrangedSubview(makeCircleButton(symbol: "arrow.clockwise", action: #selector(rescanVideos)))
        actions.addArrangedSubview(makeCircleButton(symbol: "plus", action: #selector(revealCache)))
        actions.addArrangedSubview(makeCircleButton(symbol: "gearshape.fill", action: #selector(openSettings)))
        root.addSubview(actions)
        NSLayoutConstraint.activate([
            actions.trailingAnchor.constraint(equalTo: root.trailingAnchor),
            actions.centerYAnchor.constraint(equalTo: root.centerYAnchor)
        ])

        return root
    }

    private func makeBrand() -> NSView {
        let stack = NSStackView()
        stack.orientation = .horizontal
        stack.spacing = 12
        stack.alignment = .centerY
        stack.translatesAutoresizingMaskIntoConstraints = false

        let iconBox = NSView()
        iconBox.wantsLayer = true
        iconBox.layer?.backgroundColor = NSColor.black.withAlphaComponent(0.72).cgColor
        iconBox.layer?.cornerRadius = 14
        iconBox.translatesAutoresizingMaskIntoConstraints = false
        iconBox.widthAnchor.constraint(equalToConstant: 50).isActive = true
        iconBox.heightAnchor.constraint(equalToConstant: 50).isActive = true

        let icon = NSImageView(image: NSImage(systemSymbolName: "sparkles", accessibilityDescription: nil) ?? NSImage())
        icon.symbolConfiguration = .init(pointSize: 22, weight: .black)
        icon.contentTintColor = .white
        icon.translatesAutoresizingMaskIntoConstraints = false
        iconBox.addSubview(icon)
        NSLayoutConstraint.activate([
            icon.centerXAnchor.constraint(equalTo: iconBox.centerXAnchor),
            icon.centerYAnchor.constraint(equalTo: iconBox.centerYAnchor)
        ])

        let title = NSTextField(labelWithString: "Flux Wall")
        title.font = .systemFont(ofSize: 25, weight: .black)
        title.textColor = .white
        title.shadow = NSShadow.softText

        stack.addArrangedSubview(iconBox)
        stack.addArrangedSubview(title)
        return stack
    }

    private func makeNavigationPill() -> NSView {
        let visual = NSVisualEffectView()
        visual.material = .hudWindow
        visual.blendingMode = .withinWindow
        visual.state = .active
        visual.wantsLayer = true
        visual.layer?.cornerRadius = FluxWallVisualDesign.topNavigationHeight / 2
        visual.layer?.cornerCurve = .continuous
        visual.translatesAutoresizingMaskIntoConstraints = false

        let stack = NSStackView()
        stack.orientation = .horizontal
        stack.spacing = 10
        stack.edgeInsets = NSEdgeInsets(top: 7, left: 8, bottom: 7, right: 8)
        stack.translatesAutoresizingMaskIntoConstraints = false
        visual.addSubview(stack)
        stack.pinEdges(to: visual)

        for section in Section.allCases {
            let button = makeNavButton(section)
            navButtons.append(button)
            stack.addArrangedSubview(button)
        }

        return visual
    }

    private func makeNavButton(_ section: Section) -> NSButton {
        let button = NSButton(title: section.title, target: self, action: #selector(selectSection(_:)))
        button.tag = section.rawValue
        button.isBordered = false
        button.font = .systemFont(ofSize: 16, weight: .bold)
        button.contentTintColor = section == selectedSection ? .black : .white
        button.wantsLayer = true
        button.layer?.backgroundColor = section == selectedSection
            ? NSColor.white.withAlphaComponent(0.94).cgColor
            : NSColor.clear.cgColor
        button.layer?.cornerRadius = 21
        button.translatesAutoresizingMaskIntoConstraints = false
        button.widthAnchor.constraint(greaterThanOrEqualToConstant: section == .settings ? 104 : 86).isActive = true
        button.heightAnchor.constraint(equalToConstant: 44).isActive = true
        return button
    }

    private func makeCircleButton(symbol: String, action: Selector) -> NSButton {
        let button = NSButton(image: NSImage(systemSymbolName: symbol, accessibilityDescription: nil) ?? NSImage(), target: self, action: action)
        button.isBordered = false
        button.imagePosition = .imageOnly
        button.contentTintColor = .white
        button.symbolConfiguration = .init(pointSize: 20, weight: .bold)
        button.wantsLayer = true
        button.layer?.backgroundColor = NSColor.black.withAlphaComponent(0.34).cgColor
        button.layer?.cornerRadius = FluxWallVisualDesign.circleControlSize / 2
        button.layer?.borderColor = NSColor.white.withAlphaComponent(0.12).cgColor
        button.layer?.borderWidth = 1
        button.translatesAutoresizingMaskIntoConstraints = false
        button.widthAnchor.constraint(equalToConstant: FluxWallVisualDesign.circleControlSize).isActive = true
        button.heightAnchor.constraint(equalToConstant: FluxWallVisualDesign.circleControlSize).isActive = true
        return button
    }

    private func addHomeOverlay() {
        let hero = NSStackView()
        hero.orientation = .vertical
        hero.alignment = .leading
        hero.spacing = 12
        hero.translatesAutoresizingMaskIntoConstraints = false
        contentContainer.addSubview(hero)

        hero.addArrangedSubview(makeHeroKicker("FEATURED"))
        hero.addArrangedSubview(makeHeroTitle(runtime.selectedVideoTitle))

        let meta = "\(runtime.playbackState.label)   \(runtime.videos.count) local videos   Low CPU desktop layer"
        hero.addArrangedSubview(makeHeroMeta(meta))

        let actions = NSStackView()
        actions.orientation = .horizontal
        actions.spacing = 14
        actions.addArrangedSubview(makeHeroButton(
            title: runtime.playbackState == .playing ? "Pause Wallpaper" : "Start Wallpaper",
            symbol: runtime.playbackState == .playing ? "pause.fill" : "play.fill",
            action: #selector(togglePlayback)
        ))
        actions.addArrangedSubview(makeFavoriteButton())
        hero.addArrangedSubview(actions)

        NSLayoutConstraint.activate([
            hero.leadingAnchor.constraint(equalTo: contentContainer.leadingAnchor, constant: 64),
            hero.bottomAnchor.constraint(equalTo: contentContainer.bottomAnchor, constant: -222),
            hero.widthAnchor.constraint(equalToConstant: 540)
        ])

        let carousel = makeCarousel()
        contentContainer.addSubview(carousel)
        NSLayoutConstraint.activate([
            carousel.leadingAnchor.constraint(equalTo: contentContainer.leadingAnchor, constant: 58),
            carousel.trailingAnchor.constraint(equalTo: contentContainer.trailingAnchor, constant: -58),
            carousel.bottomAnchor.constraint(equalTo: contentContainer.bottomAnchor, constant: -46),
            carousel.heightAnchor.constraint(equalToConstant: 126)
        ])
    }

    private func addLibraryOverlay() {
        let panel = makeGlassPanel()
        contentContainer.addSubview(panel)
        NSLayoutConstraint.activate([
            panel.leadingAnchor.constraint(equalTo: contentContainer.leadingAnchor, constant: 62),
            panel.trailingAnchor.constraint(equalTo: contentContainer.trailingAnchor, constant: -62),
            panel.topAnchor.constraint(equalTo: contentContainer.topAnchor, constant: 122),
            panel.bottomAnchor.constraint(equalTo: contentContainer.bottomAnchor, constant: -58)
        ])

        let stack = makeVerticalStack(spacing: 18)
        panel.addSubview(stack)
        stack.pinEdges(to: panel, inset: 26)
        stack.addArrangedSubview(makePanelTitle("Library", subtitle: runtime.videoDirectory.path))

        let scroll = NSScrollView()
        scroll.drawsBackground = false
        scroll.hasVerticalScroller = true
        let grid = NSStackView()
        grid.orientation = .vertical
        grid.spacing = 14
        grid.translatesAutoresizingMaskIntoConstraints = false
        scroll.documentView = grid
        grid.widthAnchor.constraint(equalTo: scroll.contentView.widthAnchor).isActive = true
        stack.addArrangedSubview(scroll)

        if runtime.videos.isEmpty {
            grid.addArrangedSubview(makeEmptyState())
        } else {
            var row: NSStackView?
            for (index, video) in runtime.videos.enumerated() {
                if index % 3 == 0 {
                    row = NSStackView()
                    row?.orientation = .horizontal
                    row?.spacing = 14
                    row?.distribution = .fillEqually
                    grid.addArrangedSubview(row!)
                }
                row?.addArrangedSubview(makeLibraryTile(video, index: index))
            }
        }
    }

    private func addLockOverlay() {
        let panel = makeSideGlassPanel()
        contentContainer.addSubview(panel)
        NSLayoutConstraint.activate([
            panel.trailingAnchor.constraint(equalTo: contentContainer.trailingAnchor, constant: -58),
            panel.topAnchor.constraint(equalTo: contentContainer.topAnchor, constant: 140),
            panel.bottomAnchor.constraint(equalTo: contentContainer.bottomAnchor, constant: -70),
            panel.widthAnchor.constraint(equalToConstant: 430)
        ])

        let stack = makeVerticalStack(spacing: 18)
        panel.addSubview(stack)
        stack.pinEdges(to: panel, inset: 26)
        stack.addArrangedSubview(makePanelTitle("Lock Screen", subtitle: "Immediate password background"))
        stack.addArrangedSubview(makeInfoRow("Desktop wallpaper", "Active", symbol: "display"))
        stack.addArrangedSubview(makeInfoRow("ScreenSaverEngine", "Not this path", symbol: "rectangle.on.rectangle.slash"))
        stack.addArrangedSubview(makeInfoRow("Private wallpaper store", "Research required", symbol: "lock.shield"))
        stack.addArrangedSubview(makeHeroButton(title: "Open Wallpaper Settings", symbol: "gearshape", action: #selector(openWallpaperSettings)))
        stack.addArrangedSubview(NSView())
    }

    private func addSettingsOverlay() {
        let panel = makeSideGlassPanel()
        contentContainer.addSubview(panel)
        NSLayoutConstraint.activate([
            panel.trailingAnchor.constraint(equalTo: contentContainer.trailingAnchor, constant: -58),
            panel.topAnchor.constraint(equalTo: contentContainer.topAnchor, constant: 140),
            panel.bottomAnchor.constraint(equalTo: contentContainer.bottomAnchor, constant: -70),
            panel.widthAnchor.constraint(equalToConstant: 430)
        ])

        let stack = makeVerticalStack(spacing: 18)
        panel.addSubview(stack)
        stack.pinEdges(to: panel, inset: 26)
        stack.addArrangedSubview(makePanelTitle("Settings", subtitle: "Startup and source controls"))

        let login = NSButton(checkboxWithTitle: "Start on Login", target: self, action: #selector(toggleStartAtLogin))
        login.state = runtime.isStartAtLoginEnabled ? .on : .off
        login.font = .systemFont(ofSize: 17, weight: .bold)
        login.contentTintColor = .white
        stack.addArrangedSubview(login)

        stack.addArrangedSubview(makeInfoRow("Login item", runtime.loginItemStatus.label, symbol: "power"))
        stack.addArrangedSubview(makeInfoRow("Video source", "\(runtime.videos.count) files", symbol: "folder"))
        stack.addArrangedSubview(makePathLabel(runtime.videoDirectory.path))
        stack.addArrangedSubview(makeHeroButton(title: "Rescan Videos", symbol: "arrow.clockwise", action: #selector(rescanVideos)))
        stack.addArrangedSubview(makeHeroButton(title: "Reveal Cache", symbol: "folder", action: #selector(revealCache)))
        if let message = runtime.lastErrorMessage {
            stack.addArrangedSubview(makePathLabel(message))
        }
        stack.addArrangedSubview(NSView())
    }

    private func makeCarousel() -> NSView {
        let visual = NSView()
        visual.wantsLayer = true
        visual.layer?.backgroundColor = NSColor.black.withAlphaComponent(0.34).cgColor
        visual.layer?.cornerRadius = 28
        visual.layer?.cornerCurve = .continuous
        visual.layer?.borderColor = NSColor.white.withAlphaComponent(0.08).cgColor
        visual.layer?.borderWidth = 1
        visual.translatesAutoresizingMaskIntoConstraints = false

        let scroll = NSScrollView()
        scroll.drawsBackground = false
        scroll.hasHorizontalScroller = false
        scroll.hasVerticalScroller = false
        scroll.translatesAutoresizingMaskIntoConstraints = false
        visual.addSubview(scroll)
        scroll.pinEdges(to: visual, inset: 16)

        let stack = NSStackView()
        stack.orientation = .horizontal
        stack.alignment = .centerY
        stack.spacing = 18
        stack.translatesAutoresizingMaskIntoConstraints = false
        scroll.documentView = stack
        stack.heightAnchor.constraint(equalTo: scroll.contentView.heightAnchor).isActive = true

        let videos = runtime.videos.isEmpty ? [runtime.selectedVideo].compactMap { $0 } : runtime.videos
        for (index, video) in videos.prefix(8).enumerated() {
            stack.addArrangedSubview(makeThumbnail(video, index: index))
        }

        return visual
    }

    private func makeThumbnail(_ video: URL, index: Int) -> NSButton {
        let button = FluxWallArtworkButton(target: self, action: #selector(selectVideoFromButton(_:)))
        button.tag = index
        button.artwork = artworkStore.artwork(for: video)
        button.isSelectedArtwork = video == runtime.selectedVideo
        button.cornerRadius = FluxWallVisualDesign.thumbnailCornerRadius
        button.translatesAutoresizingMaskIntoConstraints = false
        button.widthAnchor.constraint(equalToConstant: 210).isActive = true
        button.heightAnchor.constraint(equalToConstant: 94).isActive = true
        return button
    }

    private func makeLibraryTile(_ video: URL, index: Int) -> NSView {
        let tile = FluxWallArtworkButton(target: self, action: #selector(selectVideoFromButton(_:)))
        tile.tag = index
        tile.artwork = artworkStore.artwork(for: video)
        tile.isSelectedArtwork = video == runtime.selectedVideo
        tile.cornerRadius = 22
        tile.translatesAutoresizingMaskIntoConstraints = false
        tile.heightAnchor.constraint(equalToConstant: 150).isActive = true
        return tile
    }

    private func makeHeroKicker(_ text: String) -> NSTextField {
        let label = NSTextField(labelWithString: text)
        let attributes: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 17, weight: .heavy),
            .foregroundColor: NSColor.white.withAlphaComponent(0.72),
            .kern: 6
        ]
        label.attributedStringValue = NSAttributedString(string: text, attributes: attributes)
        label.shadow = NSShadow.softText
        return label
    }

    private func makeHeroTitle(_ text: String) -> NSTextField {
        let label = NSTextField(labelWithString: text)
        label.font = .systemFont(ofSize: 54, weight: .black)
        label.textColor = .white
        label.maximumNumberOfLines = 2
        label.lineBreakMode = .byTruncatingMiddle
        label.shadow = NSShadow.softText
        return label
    }

    private func makeHeroMeta(_ text: String) -> NSTextField {
        let label = NSTextField(labelWithString: text)
        label.font = .systemFont(ofSize: 18, weight: .bold)
        label.textColor = .white.withAlphaComponent(0.76)
        label.shadow = NSShadow.softText
        return label
    }

    private func makeHeroButton(title: String, symbol: String, action: Selector) -> NSButton {
        let button = NSButton(title: title, target: self, action: action)
        button.image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)
        button.imagePosition = .imageTrailing
        button.imageHugsTitle = true
        button.isBordered = false
        button.font = .systemFont(ofSize: 17, weight: .bold)
        button.contentTintColor = .black
        button.wantsLayer = true
        button.layer?.backgroundColor = NSColor.white.withAlphaComponent(0.82).cgColor
        button.layer?.cornerRadius = 26
        button.translatesAutoresizingMaskIntoConstraints = false
        button.widthAnchor.constraint(greaterThanOrEqualToConstant: 198).isActive = true
        button.heightAnchor.constraint(equalToConstant: 54).isActive = true
        return button
    }

    private func makeFavoriteButton() -> NSButton {
        let button = NSButton(image: NSImage(systemSymbolName: "heart", accessibilityDescription: nil) ?? NSImage(), target: nil, action: nil)
        button.isBordered = false
        button.contentTintColor = .white
        button.symbolConfiguration = .init(pointSize: 26, weight: .bold)
        button.wantsLayer = true
        button.layer?.backgroundColor = NSColor.white.withAlphaComponent(0.12).cgColor
        button.layer?.cornerRadius = 27
        button.translatesAutoresizingMaskIntoConstraints = false
        button.widthAnchor.constraint(equalToConstant: 54).isActive = true
        button.heightAnchor.constraint(equalToConstant: 54).isActive = true
        return button
    }

    private func makeGlassPanel() -> NSVisualEffectView {
        let view = NSVisualEffectView()
        view.material = .hudWindow
        view.blendingMode = .withinWindow
        view.state = .active
        view.wantsLayer = true
        view.layer?.cornerRadius = 28
        view.layer?.cornerCurve = .continuous
        view.translatesAutoresizingMaskIntoConstraints = false
        return view
    }

    private func makeSideGlassPanel() -> NSVisualEffectView {
        makeGlassPanel()
    }

    private func makePanelTitle(_ title: String, subtitle: String) -> NSView {
        let stack = makeVerticalStack(spacing: 6)
        let titleLabel = NSTextField(labelWithString: title)
        titleLabel.font = .systemFont(ofSize: 28, weight: .black)
        titleLabel.textColor = .white
        stack.addArrangedSubview(titleLabel)
        stack.addArrangedSubview(makePathLabel(subtitle))
        return stack
    }

    private func makeInfoRow(_ title: String, _ value: String, symbol: String) -> NSView {
        let row = NSStackView()
        row.orientation = .horizontal
        row.spacing = 12
        row.alignment = .centerY

        let icon = NSImageView(image: NSImage(systemSymbolName: symbol, accessibilityDescription: nil) ?? NSImage())
        icon.symbolConfiguration = .init(pointSize: 17, weight: .bold)
        icon.contentTintColor = .white
        icon.translatesAutoresizingMaskIntoConstraints = false
        icon.widthAnchor.constraint(equalToConstant: 30).isActive = true

        let labels = makeVerticalStack(spacing: 3)
        let titleLabel = NSTextField(labelWithString: title)
        titleLabel.font = .systemFont(ofSize: 12, weight: .bold)
        titleLabel.textColor = .white.withAlphaComponent(0.58)
        let valueLabel = NSTextField(labelWithString: value)
        valueLabel.font = .systemFont(ofSize: 15, weight: .bold)
        valueLabel.textColor = .white
        labels.addArrangedSubview(titleLabel)
        labels.addArrangedSubview(valueLabel)

        row.addArrangedSubview(icon)
        row.addArrangedSubview(labels)
        return row
    }

    private func makePathLabel(_ text: String) -> NSTextField {
        let label = NSTextField(labelWithString: text)
        label.font = .systemFont(ofSize: 13, weight: .medium)
        label.textColor = .white.withAlphaComponent(0.62)
        label.maximumNumberOfLines = 3
        label.lineBreakMode = .byTruncatingMiddle
        return label
    }

    private func makeEmptyState() -> NSView {
        let label = NSTextField(labelWithString: "No MP4 files found in the Wallspace cache")
        label.font = .systemFont(ofSize: 18, weight: .bold)
        label.textColor = .white.withAlphaComponent(0.72)
        return label
    }

    private func makeVerticalStack(spacing: CGFloat) -> NSStackView {
        let stack = NSStackView()
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = spacing
        return stack
    }

    @objc private func selectSection(_ sender: NSButton) {
        selectedSection = Section(rawValue: sender.tag) ?? .home
        refresh()
    }

    @objc private func togglePlayback() {
        runtime.togglePlayback()
        onRuntimeAction()
        refresh()
    }

    @objc private func rescanVideos() {
        artworkStore.removeAll()
        runtime.rescanVideos(startIfPossible: runtime.selectedVideo == nil)
        onRuntimeAction()
        refresh()
    }

    @objc private func revealCache() {
        runtime.revealVideoDirectory()
    }

    @objc private func toggleStartAtLogin() {
        runtime.setStartAtLogin(!runtime.isStartAtLoginEnabled)
        onRuntimeAction()
        refresh()
    }

    @objc private func openSettings() {
        selectedSection = .settings
        refresh()
    }

    @objc private func selectVideoFromButton(_ sender: NSButton) {
        guard runtime.videos.indices.contains(sender.tag) else {
            return
        }

        runtime.selectVideo(runtime.videos[sender.tag])
        onRuntimeAction()
        refresh()
    }

    @objc private func openWallpaperSettings() {
        guard let url = URL(string: "x-apple.systempreferences:com.apple.Wallpaper-Settings.extension") else {
            return
        }

        NSWorkspace.shared.open(url)
    }
}

extension FluxWallControlWindowController: NSWindowDelegate {
    func windowWillClose(_ notification: Notification) {
        contentContainer.subviews.forEach { $0.removeFromSuperview() }
    }
}

@MainActor
private final class FluxWallHeroBackgroundView: NSView {
    private var image: NSImage?

    func configure(image: NSImage?) {
        self.image = image
        needsDisplay = true
    }

    override func draw(_ dirtyRect: NSRect) {
        super.draw(dirtyRect)
        NSColor.black.setFill()
        bounds.fill()

        if let image {
            image.drawAspectFill(in: bounds, fraction: 1.0)
        }

        let bottom = NSGradient(colors: [
            NSColor.black.withAlphaComponent(0.48),
            NSColor.black.withAlphaComponent(0.05),
            NSColor.black.withAlphaComponent(0.28)
        ])
        bottom?.draw(in: bounds, angle: 90)

        NSColor.black.withAlphaComponent(0.06).setFill()
        bounds.fill(using: .sourceOver)
    }
}

@MainActor
private final class FluxWallArtworkButton: NSButton {
    var artwork: NSImage? {
        didSet { needsDisplay = true }
    }
    var isSelectedArtwork = false {
        didSet { needsDisplay = true }
    }
    var cornerRadius: CGFloat = 18 {
        didSet { needsDisplay = true }
    }

    convenience init(target: AnyObject?, action: Selector?) {
        self.init(frame: .zero)
        self.target = target
        self.action = action
        isBordered = false
        title = ""
        setButtonType(.momentaryChange)
    }

    override func draw(_ dirtyRect: NSRect) {
        let path = NSBezierPath(roundedRect: bounds, xRadius: cornerRadius, yRadius: cornerRadius)
        path.addClip()

        NSColor.black.withAlphaComponent(0.35).setFill()
        bounds.fill()

        if let artwork {
            artwork.drawAspectFill(in: bounds, fraction: isHighlighted ? 0.76 : 1.0)
        } else {
            NSColor.black.withAlphaComponent(0.55).setFill()
            bounds.fill()
            let symbol = NSImage(systemSymbolName: "film", accessibilityDescription: nil)
            symbol?.draw(in: bounds.insetBy(dx: bounds.width * 0.34, dy: bounds.height * 0.26), from: .zero, operation: .sourceOver, fraction: 0.55)
        }

        if isHighlighted {
            NSColor.white.withAlphaComponent(0.10).setFill()
            bounds.fill(using: .sourceOver)
        }

        if isSelectedArtwork {
            NSColor.white.withAlphaComponent(0.92).setStroke()
            path.lineWidth = 3
            path.stroke()
        }
    }
}

@MainActor
private final class FluxWallArtworkStore {
    private var images: [URL: NSImage] = [:]
    private var pending: Set<URL> = []
    private var generation = 0
    private let workQueue = DispatchQueue(label: "local.fluxwall.artwork", qos: .utility)
    private let onUpdate: () -> Void

    init(onUpdate: @escaping () -> Void) {
        self.onUpdate = onUpdate
    }

    func artwork(for url: URL?) -> NSImage? {
        guard let url else {
            return nil
        }

        if let image = images[url] {
            return image
        }

        let image = FluxWallFallbackArtwork.image(for: url)
        images[url] = image
        loadArtwork(for: url)
        return image
    }

    func removeAll() {
        images.removeAll()
        pending.removeAll()
        generation += 1
    }

    private func loadArtwork(for url: URL) {
        guard !pending.contains(url) else {
            return
        }

        pending.insert(url)
        let generation = generation
        workQueue.async { [weak self] in
            let cgImage = FluxWallArtworkExtractor.copyUsableImage(for: url)
            DispatchQueue.main.async {
                guard let self, self.generation == generation else {
                    return
                }

                if let cgImage {
                    self.images[url] = NSImage(cgImage: cgImage, size: .zero)
                }

                self.pending.remove(url)
                self.onUpdate()
            }
        }
    }
}

private enum FluxWallArtworkExtractor {
    static func copyUsableImage(for url: URL) -> CGImage? {
        let asset = AVURLAsset(url: url)
        let generator = AVAssetImageGenerator(asset: asset)
        generator.appliesPreferredTrackTransform = true
        generator.maximumSize = FluxWallVisualDesign.artworkMaximumSize

        for seconds in [1.0, 2.5, 4.0] {
            let time = CMTime(seconds: seconds, preferredTimescale: 600)
            let semaphore = DispatchSemaphore(value: 0)
            let box = FluxWallGeneratedImageBox()
            generator.generateCGImageAsynchronously(for: time) { image, _, _ in
                box.set(image)
                semaphore.signal()
            }
            _ = semaphore.wait(timeout: .now() + 2)

            if let cgImage = box.image, !FluxWallImageSampler.isMostlyDark(cgImage) {
                return cgImage
            }
        }

        return nil
    }
}

private final class FluxWallGeneratedImageBox: @unchecked Sendable {
    private let lock = NSLock()
    private var storedImage: CGImage?

    var image: CGImage? {
        lock.lock()
        defer { lock.unlock() }
        return storedImage
    }

    func set(_ image: CGImage?) {
        lock.lock()
        storedImage = image
        lock.unlock()
    }
}

private enum FluxWallImageSampler {
    static func isMostlyDark(_ image: CGImage) -> Bool {
        let width = 24
        let height = 14
        let bytesPerPixel = 4
        var pixels = [UInt8](repeating: 0, count: width * height * bytesPerPixel)

        guard let context = CGContext(
            data: &pixels,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: width * bytesPerPixel,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else {
            return false
        }

        context.interpolationQuality = .low
        context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))

        var brightness: Double = 0
        for index in stride(from: 0, to: pixels.count, by: bytesPerPixel) {
            let red = Double(pixels[index]) / 255.0
            let green = Double(pixels[index + 1]) / 255.0
            let blue = Double(pixels[index + 2]) / 255.0
            brightness += (red * 0.299) + (green * 0.587) + (blue * 0.114)
        }

        return brightness / Double(width * height) < 0.08
    }
}

@MainActor
private enum FluxWallFallbackArtwork {
    static func image(for url: URL) -> NSImage {
        let size = NSSize(width: 1600, height: 900)
        let image = NSImage(size: size)
        let palette = palette(for: url.lastPathComponent)

        image.lockFocus()
        let rect = NSRect(origin: .zero, size: size)
        NSGradient(colors: [palette.base, palette.deep])?.draw(in: rect, angle: 24)

        for index in 0..<7 {
            let offset = CGFloat(index) * 215 - 260
            let path = NSBezierPath()
            path.move(to: NSPoint(x: offset, y: -80))
            path.line(to: NSPoint(x: offset + 380, y: -80))
            path.line(to: NSPoint(x: offset + 780, y: size.height + 90))
            path.line(to: NSPoint(x: offset + 380, y: size.height + 90))
            path.close()
            (index.isMultiple(of: 2) ? palette.accent : palette.hot)
                .withAlphaComponent(index.isMultiple(of: 2) ? 0.36 : 0.22)
                .setFill()
            path.fill()
        }

        NSColor.black.withAlphaComponent(0.18).setFill()
        rect.fill(using: .sourceOver)
        image.unlockFocus()
        return image
    }

    private static func palette(for seed: String) -> (base: NSColor, deep: NSColor, accent: NSColor, hot: NSColor) {
        let value = abs(seed.hashValue)
        let palettes: [(NSColor, NSColor, NSColor, NSColor)] = [
            (.systemPink, .black, .systemOrange, .systemPurple),
            (.systemTeal, .black, .systemMint, .systemBlue),
            (.systemIndigo, .black, .systemPink, .systemCyan),
            (.systemGreen, .black, .systemYellow, .systemTeal)
        ]
        return palettes[value % palettes.count]
    }
}

private extension NSShadow {
    static var softText: NSShadow {
        let shadow = NSShadow()
        shadow.shadowColor = NSColor.black.withAlphaComponent(0.48)
        shadow.shadowOffset = NSSize(width: 0, height: -2)
        shadow.shadowBlurRadius = 12
        return shadow
    }
}

private extension NSView {
    func pinEdges(to view: NSView, inset: CGFloat = 0) {
        translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: inset),
            trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -inset),
            topAnchor.constraint(equalTo: view.topAnchor, constant: inset),
            bottomAnchor.constraint(equalTo: view.bottomAnchor, constant: -inset)
        ])
    }
}

private extension NSImage {
    func drawAspectFill(in destination: NSRect, fraction: CGFloat) {
        let sourceSize = size
        guard sourceSize.width > 0, sourceSize.height > 0, destination.width > 0, destination.height > 0 else {
            return
        }

        let sourceRatio = sourceSize.width / sourceSize.height
        let destinationRatio = destination.width / destination.height
        let crop: NSRect

        if sourceRatio > destinationRatio {
            let width = sourceSize.height * destinationRatio
            crop = NSRect(
                x: (sourceSize.width - width) / 2,
                y: 0,
                width: width,
                height: sourceSize.height
            )
        } else {
            let height = sourceSize.width / destinationRatio
            crop = NSRect(
                x: 0,
                y: (sourceSize.height - height) / 2,
                width: sourceSize.width,
                height: height
            )
        }

        draw(in: destination, from: crop, operation: .sourceOver, fraction: fraction, respectFlipped: true, hints: [.interpolation: NSImageInterpolation.high])
    }
}
