import AppKit
import AVFoundation
import Combine
import FluxWallCore

@MainActor
final class FluxWallControlWindowController: NSWindowController {
    private enum Section: Int, CaseIterable {
        case dashboard
        case library
        case lockScreen
        case settings

        var title: String {
            switch self {
            case .dashboard: "Dashboard"
            case .library: "Library"
            case .lockScreen: "Lock Screen"
            case .settings: "Settings"
            }
        }

        var symbol: String {
            switch self {
            case .dashboard: "gauge.with.dots.needle.67percent"
            case .library: "rectangle.stack"
            case .lockScreen: "lock.display"
            case .settings: "switch.2"
            }
        }
    }

    private let runtime: FluxWallRuntime
    private let onRuntimeAction: () -> Void
    private let sidebarStack = NSStackView()
    private let contentContainer = NSView()
    private var selectedSection: Section = .dashboard
    private var buttons: [NSButton] = []
    private var stateCancellable: AnyCancellable?

    init(runtime: FluxWallRuntime, onRuntimeAction: @escaping () -> Void) {
        self.runtime = runtime
        self.onRuntimeAction = onRuntimeAction

        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 980, height: 680),
            styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        window.title = "Flux Wall"
        window.titlebarAppearsTransparent = true
        window.titleVisibility = .hidden
        window.isReleasedWhenClosed = false
        window.minSize = NSSize(width: 900, height: 620)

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
        renderSidebarSelection()
        renderContent()
    }

    private func buildWindow() {
        guard let contentView = window?.contentView else {
            return
        }

        contentView.wantsLayer = true
        contentView.layer?.backgroundColor = NSColor.windowBackgroundColor.cgColor

        let root = NSStackView()
        root.orientation = .horizontal
        root.spacing = 0
        root.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(root)
        root.pinEdges(to: contentView)

        let sidebar = NSView()
        sidebar.wantsLayer = true
        sidebar.layer?.backgroundColor = NSColor.controlBackgroundColor.cgColor
        sidebar.translatesAutoresizingMaskIntoConstraints = false
        sidebar.widthAnchor.constraint(equalToConstant: 220).isActive = true

        sidebarStack.orientation = .vertical
        sidebarStack.alignment = .width
        sidebarStack.spacing = 8
        sidebarStack.edgeInsets = NSEdgeInsets(top: 24, left: 14, bottom: 16, right: 14)
        sidebarStack.translatesAutoresizingMaskIntoConstraints = false
        sidebar.addSubview(sidebarStack)
        sidebarStack.pinEdges(to: sidebar)

        let brand = makeBrandView()
        sidebarStack.addArrangedSubview(brand)
        sidebarStack.setCustomSpacing(18, after: brand)

        for section in Section.allCases {
            let button = makeSidebarButton(for: section)
            buttons.append(button)
            sidebarStack.addArrangedSubview(button)
        }

        sidebarStack.addArrangedSubview(NSView())

        contentContainer.translatesAutoresizingMaskIntoConstraints = false

        root.addArrangedSubview(sidebar)
        root.addArrangedSubview(contentContainer)
    }

    private func makeBrandView() -> NSView {
        let row = NSStackView()
        row.orientation = .horizontal
        row.spacing = 10
        row.alignment = .centerY

        let icon = NSImageView(image: NSImage(systemSymbolName: "play.rectangle.fill", accessibilityDescription: nil) ?? NSImage())
        icon.symbolConfiguration = .init(pointSize: 24, weight: .semibold)
        icon.contentTintColor = .controlAccentColor
        icon.translatesAutoresizingMaskIntoConstraints = false
        icon.widthAnchor.constraint(equalToConstant: 30).isActive = true
        icon.heightAnchor.constraint(equalToConstant: 30).isActive = true

        let title = NSTextField(labelWithString: "Flux Wall")
        title.font = .systemFont(ofSize: 17, weight: .semibold)

        row.addArrangedSubview(icon)
        row.addArrangedSubview(title)
        return row
    }

    private func makeSidebarButton(for section: Section) -> NSButton {
        let button = NSButton(title: section.title, target: self, action: #selector(selectSection(_:)))
        button.tag = section.rawValue
        button.image = NSImage(systemSymbolName: section.symbol, accessibilityDescription: nil)
        button.imagePosition = .imageLeading
        button.alignment = .left
        button.isBordered = false
        button.bezelStyle = .regularSquare
        button.font = .systemFont(ofSize: 13, weight: .medium)
        button.contentTintColor = .labelColor
        button.translatesAutoresizingMaskIntoConstraints = false
        button.heightAnchor.constraint(equalToConstant: 34).isActive = true
        return button
    }

    @objc private func selectSection(_ sender: NSButton) {
        selectedSection = Section(rawValue: sender.tag) ?? .dashboard
        refresh()
    }

    private func renderSidebarSelection() {
        for button in buttons {
            button.contentTintColor = button.tag == selectedSection.rawValue ? .controlAccentColor : .labelColor
        }
    }

    private func renderContent() {
        contentContainer.subviews.forEach { $0.removeFromSuperview() }

        let view: NSView = switch selectedSection {
        case .dashboard:
            makeDashboardView()
        case .library:
            makeLibraryView()
        case .lockScreen:
            makeLockScreenView()
        case .settings:
            makeSettingsView()
        }

        view.translatesAutoresizingMaskIntoConstraints = false
        contentContainer.addSubview(view)
        view.pinEdges(to: contentContainer)
    }

    private func makeDashboardView() -> NSView {
        let stack = makePageStack(title: "Dashboard", subtitle: runtime.statusSummary)
        let metrics = NSStackView()
        metrics.orientation = .horizontal
        metrics.spacing = 12
        metrics.distribution = .fillEqually
        metrics.addArrangedSubview(makeMetric(title: "Wallpaper", value: runtime.playbackState.label, symbol: "display"))
        metrics.addArrangedSubview(makeMetric(title: "Source", value: "\(runtime.videos.count) videos", symbol: "film.stack"))
        metrics.addArrangedSubview(makeMetric(title: "Login", value: runtime.loginItemStatus.label, symbol: "power"))
        stack.addArrangedSubview(metrics)

        let main = NSStackView()
        main.orientation = .horizontal
        main.spacing = 16
        main.alignment = .top

        let preview = FluxWallPreviewView()
        preview.configure(videoURL: runtime.selectedVideo)
        preview.translatesAutoresizingMaskIntoConstraints = false
        preview.heightAnchor.constraint(equalToConstant: 300).isActive = true
        preview.widthAnchor.constraint(greaterThanOrEqualToConstant: 460).isActive = true

        let detail = makePanel()
        let detailStack = makeVerticalStack(spacing: 12)
        detail.addSubview(detailStack)
        detailStack.pinEdges(to: detail, inset: 18)
        detailStack.addArrangedSubview(makeLabel(runtime.selectedVideoTitle, size: 22, weight: .semibold))
        detailStack.addArrangedSubview(makeSecondaryLabel(runtime.videoDirectory.path))

        let controls = NSStackView()
        controls.orientation = .horizontal
        controls.spacing = 10
        controls.addArrangedSubview(makeButton(title: runtime.playbackState == .playing ? "Pause" : "Play", symbol: runtime.playbackState == .playing ? "pause.fill" : "play.fill", action: #selector(togglePlayback)))
        controls.addArrangedSubview(makeButton(title: "Reload", symbol: "arrow.triangle.2.circlepath", action: #selector(reloadScreens)))
        detailStack.addArrangedSubview(controls)

        let utilities = NSStackView()
        utilities.orientation = .horizontal
        utilities.spacing = 10
        utilities.addArrangedSubview(makeButton(title: "Rescan", symbol: "arrow.clockwise", action: #selector(rescanVideos)))
        utilities.addArrangedSubview(makeButton(title: "Reveal", symbol: "folder", action: #selector(revealCache)))
        detailStack.addArrangedSubview(utilities)
        detailStack.addArrangedSubview(NSView())

        main.addArrangedSubview(preview)
        main.addArrangedSubview(detail)
        stack.addArrangedSubview(main)

        return wrapInScrollView(stack)
    }

    private func makeLibraryView() -> NSView {
        let stack = makePageStack(title: "Library", subtitle: runtime.videoDirectory.path)
        if runtime.videos.isEmpty {
            stack.addArrangedSubview(makeEmptyState(title: "No Videos", symbol: "film"))
        } else {
            for video in runtime.videos {
                stack.addArrangedSubview(makeVideoRow(video))
            }
        }
        return wrapInScrollView(stack)
    }

    private func makeSettingsView() -> NSView {
        let stack = makePageStack(title: "Settings", subtitle: "Startup and source controls")
        let loginPanel = makePanel()
        let loginStack = makeVerticalStack(spacing: 12)
        loginPanel.addSubview(loginStack)
        loginStack.pinEdges(to: loginPanel, inset: 18)

        let loginToggle = NSButton(checkboxWithTitle: "Start on Login", target: self, action: #selector(toggleStartAtLogin))
        loginToggle.state = runtime.isStartAtLoginEnabled ? .on : .off
        loginToggle.font = .systemFont(ofSize: 14, weight: .medium)
        loginStack.addArrangedSubview(loginToggle)
        loginStack.addArrangedSubview(makeSecondaryLabel("Login Item: \(runtime.loginItemStatus.label)"))
        stack.addArrangedSubview(loginPanel)

        let sourcePanel = makePanel()
        let sourceStack = makeVerticalStack(spacing: 12)
        sourcePanel.addSubview(sourceStack)
        sourceStack.pinEdges(to: sourcePanel, inset: 18)
        sourceStack.addArrangedSubview(makeLabel("Video Source", size: 15, weight: .semibold))
        sourceStack.addArrangedSubview(makeSecondaryLabel(runtime.videoDirectory.path))

        let buttons = NSStackView()
        buttons.orientation = .horizontal
        buttons.spacing = 10
        buttons.addArrangedSubview(makeButton(title: "Rescan", symbol: "arrow.clockwise", action: #selector(rescanVideos)))
        buttons.addArrangedSubview(makeButton(title: "Reveal", symbol: "folder", action: #selector(revealCache)))
        sourceStack.addArrangedSubview(buttons)
        stack.addArrangedSubview(sourcePanel)

        if let message = runtime.lastErrorMessage {
            stack.addArrangedSubview(makeNotice(message))
        }

        return wrapInScrollView(stack)
    }

    private func makeLockScreenView() -> NSView {
        let stack = makePageStack(title: "Lock Screen", subtitle: "Immediate lock screen background is a private wallpaper path")
        let panel = makePanel()
        let panelStack = makeVerticalStack(spacing: 12)
        panel.addSubview(panelStack)
        panelStack.pinEdges(to: panel, inset: 18)
        panelStack.addArrangedSubview(makeLabel("Research Mode", size: 20, weight: .semibold))
        panelStack.addArrangedSubview(makeSecondaryLabel("App windows and ScreenSaverEngine do not own the password prompt background on macOS 15."))
        panelStack.addArrangedSubview(makeKeyValue("Desktop Wallpaper", "Active"))
        panelStack.addArrangedSubview(makeKeyValue("Screen Saver Path", "Separate bundle"))
        panelStack.addArrangedSubview(makeKeyValue("Immediate Lock Screen", "Private API research"))
        panelStack.addArrangedSubview(makeButton(title: "Open Wallpaper Settings", symbol: "gearshape", action: #selector(openWallpaperSettings)))
        stack.addArrangedSubview(panel)
        return wrapInScrollView(stack)
    }

    private func makePageStack(title: String, subtitle: String) -> NSStackView {
        let stack = makeVerticalStack(spacing: 18)
        stack.edgeInsets = NSEdgeInsets(top: 24, left: 24, bottom: 24, right: 24)
        stack.addArrangedSubview(makeLabel(title, size: 28, weight: .semibold))
        stack.addArrangedSubview(makeSecondaryLabel(subtitle))
        return stack
    }

    private func makeMetric(title: String, value: String, symbol: String) -> NSView {
        let panel = makePanel()
        let row = NSStackView()
        row.orientation = .horizontal
        row.spacing = 12
        row.alignment = .centerY
        panel.addSubview(row)
        row.pinEdges(to: panel, inset: 14)

        let image = NSImageView(image: NSImage(systemSymbolName: symbol, accessibilityDescription: nil) ?? NSImage())
        image.symbolConfiguration = .init(pointSize: 17, weight: .semibold)
        image.contentTintColor = .controlAccentColor
        image.translatesAutoresizingMaskIntoConstraints = false
        image.widthAnchor.constraint(equalToConstant: 32).isActive = true
        image.heightAnchor.constraint(equalToConstant: 32).isActive = true

        let labels = makeVerticalStack(spacing: 2)
        labels.addArrangedSubview(makeSecondaryLabel(title))
        labels.addArrangedSubview(makeLabel(value, size: 15, weight: .semibold))

        row.addArrangedSubview(image)
        row.addArrangedSubview(labels)
        return panel
    }

    private func makeVideoRow(_ video: URL) -> NSView {
        let panel = makePanel()
        let row = NSStackView()
        row.orientation = .horizontal
        row.spacing = 12
        row.alignment = .centerY
        panel.addSubview(row)
        row.pinEdges(to: panel, inset: 12)

        let icon = NSImageView(image: NSImage(systemSymbolName: "film", accessibilityDescription: nil) ?? NSImage())
        icon.contentTintColor = .secondaryLabelColor
        icon.translatesAutoresizingMaskIntoConstraints = false
        icon.widthAnchor.constraint(equalToConstant: 32).isActive = true

        let labels = makeVerticalStack(spacing: 3)
        labels.addArrangedSubview(makeLabel(VideoMenuTitle.title(for: video), size: 14, weight: .semibold))
        labels.addArrangedSubview(makeSecondaryLabel(video.deletingLastPathComponent().path))

        let select = makeButton(title: video == runtime.selectedVideo ? "Selected" : "Use", symbol: video == runtime.selectedVideo ? "checkmark.circle.fill" : "play.circle", action: #selector(selectVideoFromButton(_:)))
        select.tag = runtime.videos.firstIndex(of: video) ?? -1

        row.addArrangedSubview(icon)
        row.addArrangedSubview(labels)
        row.addArrangedSubview(select)
        return panel
    }

    private func makeEmptyState(title: String, symbol: String) -> NSView {
        let panel = makePanel()
        let stack = makeVerticalStack(spacing: 10)
        stack.alignment = .centerX
        panel.addSubview(stack)
        stack.pinEdges(to: panel, inset: 40)
        let image = NSImageView(image: NSImage(systemSymbolName: symbol, accessibilityDescription: nil) ?? NSImage())
        image.symbolConfiguration = .init(pointSize: 36, weight: .regular)
        image.contentTintColor = .secondaryLabelColor
        stack.addArrangedSubview(image)
        stack.addArrangedSubview(makeLabel(title, size: 18, weight: .semibold))
        return panel
    }

    private func makeNotice(_ message: String) -> NSView {
        let panel = makePanel()
        panel.layer?.backgroundColor = NSColor.systemOrange.withAlphaComponent(0.12).cgColor
        let label = makeSecondaryLabel(message)
        panel.addSubview(label)
        label.pinEdges(to: panel, inset: 14)
        return panel
    }

    private func makeKeyValue(_ key: String, _ value: String) -> NSView {
        let row = NSStackView()
        row.orientation = .horizontal
        row.spacing = 12
        row.addArrangedSubview(makeSecondaryLabel(key))
        row.addArrangedSubview(NSView())
        row.addArrangedSubview(makeLabel(value, size: 13, weight: .medium))
        return row
    }

    private func makeButton(title: String, symbol: String, action: Selector) -> NSButton {
        let button = NSButton(title: title, target: self, action: action)
        button.image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)
        button.imagePosition = .imageLeading
        button.bezelStyle = .rounded
        button.font = .systemFont(ofSize: 13, weight: .medium)
        return button
    }

    private func makePanel() -> NSView {
        let view = NSView()
        view.wantsLayer = true
        view.layer?.backgroundColor = NSColor.controlBackgroundColor.cgColor
        view.layer?.cornerRadius = 8
        view.layer?.cornerCurve = .continuous
        return view
    }

    private func makeVerticalStack(spacing: CGFloat) -> NSStackView {
        let stack = NSStackView()
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = spacing
        return stack
    }

    private func makeLabel(_ text: String, size: CGFloat, weight: NSFont.Weight) -> NSTextField {
        let label = NSTextField(labelWithString: text)
        label.font = .systemFont(ofSize: size, weight: weight)
        label.lineBreakMode = .byTruncatingMiddle
        label.maximumNumberOfLines = 2
        return label
    }

    private func makeSecondaryLabel(_ text: String) -> NSTextField {
        let label = makeLabel(text, size: 13, weight: .regular)
        label.textColor = .secondaryLabelColor
        return label
    }

    private func wrapInScrollView(_ stack: NSStackView) -> NSScrollView {
        let scroll = NSScrollView()
        scroll.drawsBackground = false
        scroll.hasVerticalScroller = true
        stack.translatesAutoresizingMaskIntoConstraints = false
        scroll.documentView = stack
        stack.widthAnchor.constraint(equalTo: scroll.contentView.widthAnchor).isActive = true
        return scroll
    }

    @objc private func togglePlayback() {
        runtime.togglePlayback()
        onRuntimeAction()
        refresh()
    }

    @objc private func reloadScreens() {
        runtime.reloadScreens()
    }

    @objc private func rescanVideos() {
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

    @objc private func selectVideoFromButton(_ sender: NSButton) {
        guard runtime.videos.indices.contains(sender.tag) else {
            return
        }

        let video = runtime.videos[sender.tag]
        runtime.selectVideo(video)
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
final class FluxWallPreviewView: NSView {
    private let player = AVPlayer()
    private let playerLayer: AVPlayerLayer
    private var currentVideoURL: URL?

    override init(frame frameRect: NSRect) {
        playerLayer = AVPlayerLayer(player: player)
        super.init(frame: frameRect)
        wantsLayer = true
        layer?.backgroundColor = NSColor.black.cgColor
        layer?.cornerRadius = 8
        layer?.cornerCurve = .continuous
        player.isMuted = true
        player.actionAtItemEnd = .none
        playerLayer.videoGravity = .resizeAspectFill
        layer?.addSublayer(playerLayer)
    }

    required init?(coder: NSCoder) {
        nil
    }

    deinit {
        NotificationCenter.default.removeObserver(self)
    }

    override func layout() {
        super.layout()
        playerLayer.frame = bounds
    }

    func configure(videoURL: URL?) {
        guard currentVideoURL != videoURL else {
            return
        }

        currentVideoURL = videoURL
        NotificationCenter.default.removeObserver(self)

        guard let videoURL else {
            player.replaceCurrentItem(with: nil)
            return
        }

        let item = AVPlayerItem(url: videoURL)
        player.replaceCurrentItem(with: item)
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(playerItemDidPlayToEnd),
            name: .AVPlayerItemDidPlayToEndTime,
            object: item
        )
        player.playImmediately(atRate: 1.0)
    }

    @objc private func playerItemDidPlayToEnd() {
        player.seek(to: .zero)
        player.playImmediately(atRate: 1.0)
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
