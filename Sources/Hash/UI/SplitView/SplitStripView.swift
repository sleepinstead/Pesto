import AppKit
import HashCore

/// The strip over a split's panes (Dia 1.62, `SplitStrip`): the sidebar button while the sidebar is hidden, a pill with the
/// split's name and its pages' icons, and Add at the far right. A click on the pill opens the split's options; a drag on
/// the strip moves the window.
final class SplitStripView: NSView {
    private struct Model: Equatable {
        var title = ""
        /// The keys its tooltips name (KeyBindingRegistry.revision).
        var keys = 0
        var pages: [SplitStackIcon.Page] = []
        var dark = false
        var sidebarVisible = true
        var sidebarSide = SidebarSide.left
        var options = ToolbarOptions()
        var downloads: Double?
    }

    /// How far under the window's top edge the strip starts, so its row lines up with the traffic lights.
    var cardInset: CGFloat = 0 { didSet { if cardInset != oldValue { needsLayout = true } } }
    /// The split's options, for the focused pane.
    var optionsMenu: () -> NSMenu? = { nil }

    private let store: SidebarStore
    private let ui: SidebarUIState
    private let actions: SidebarActions
    private let favicons: FaviconCache
    private let observation = ObservationGate()
    private var model: Model?
    private let pill = SplitTitlePill()
    private let toggle = ToolbarGlyphButton()
    private let add = ToolbarGlyphButton()
    private let extensions = ToolbarGlyphButton()
    private let downloads = ToolbarGlyphButton()
    private let lights = FullScreenLights()
    var sidebarSlide: SidebarSlideLead? { didSet { if sidebarSlide != oldValue { needsLayout = true } } }
    var shellDrawsLights = false { didSet { if shellDrawsLights != oldValue { needsLayout = true } } }
    var lightsDark: Bool { lights.dark }
    var standInShowsToggle = false { didSet { if standInShowsToggle != oldValue { needsLayout = true } } }
    private var press = WindowDragGesture(source: "split strip")

    init(store: SidebarStore, ui: SidebarUIState, actions: SidebarActions, favicons: FaviconCache) {
        self.store = store
        self.ui = ui
        self.actions = actions
        self.favicons = favicons
        super.init(frame: .zero)
        for v in [pill, lights, toggle, downloads, extensions, add] as [NSView] { addSubview(v) }
        pill.onPress = { [weak self] in self?.showMenu() }
        toggle.action = { [weak self] in self?.actions.toggleSidebar() }
        add.action = { [weak self] in
            guard let self else { return }
            self.actions.toggleAddPanel(self.add)
        }
        extensions.action = { [weak self] in self?.actions.toggleExtensionsPanel() }
        downloads.action = { [weak self] in self?.actions.toggleDownloadsPanel() }
        ui.extensionsAnchors.add(extensions)
        ui.downloadsAnchors.add(downloads)
        add.cornerRadius = 14
        sync()
    }

    required init?(coder: NSCoder) { fatalError() }

    override var isFlipped: Bool { true }

    private func build() -> Model {
        var m = Model()
        m.keys = KeyBindingRegistry.shared.revision
        m.dark = ui.shownPalette(of: store.focusedSpace(window: ui.windowID)).isDark
        m.sidebarVisible = ui.showsSidebar(in: store)
        m.sidebarSide = store.settings.sidebarSide
        m.options = store.settings.toolbar
        m.downloads = DownloadHistory.shared.progress(incognito: store.isIncognito(space: store.focusedSpaceID(window: ui.windowID)))
        guard let selected = store.selectedTabID(window: ui.windowID), let split = store.splitContaining(selected) else { return m }
        let panes = split.children.compactMap { store.item($0) }.filter(\.isTab)
        m.title = SplitStrip.title(name: split.title, panes: panes.map { .init(title: $0.displayTitle, isEmpty: $0.isEmptyTab) })
        m.pages = panes.filter { !$0.isEmptyTab }.map {
            let key = $0.tab?.iconKey
            return .init(icon: favicons.image(forKey: key), flip: favicons.glyphIsDark(forKey: key) == m.dark)
        }
        return m
    }

    private func sync() {
        let m = observation.track({ build() }) { [weak self] in self?.sync() }
        guard m != model else { return }
        model = m
        let ink: NSColor = m.dark ? .white : .black
        pill.show(title: m.title, icon: SplitStackIcon.image(m.pages, dark: m.dark, onRow: false), dark: m.dark)
        toggle.configure(symbol: m.sidebarSide.toggleSymbol, image: nil, help: KeyBindingRegistry.help("Show Sidebar", "toggleSidebar"), enabled: true, width: SidebarSlideLead.toggleWidth, iconSize: Self.toggleSize(m),
                         weight: ToolbarComposition.toggleGlyphWeight.nsWeight, tint: ink.withAlphaComponent(0.8), hover: ink.withAlphaComponent(0.1))
        toggle.isHidden = m.sidebarVisible
        let addInk: NSColor = m.dark ? .black : .white
        add.configure(symbol: "plus", image: nil, help: "Add", enabled: true, width: m.options.labelsAdd ? 67 : 34, iconSize: 13, weight: .medium, tint: addInk)
        add.makePill(ink: addInk, fill: m.dark ? NSColor(white: 0.83, alpha: 1) : NSColor(white: 0.15, alpha: 1), labeled: m.options.labelsAdd)
        add.isHidden = !m.options.shows(.add)
        let tint = ink.withAlphaComponent(0.8), hover = ink.withAlphaComponent(0.1), change = CGFloat(m.options.iconSize.change)
        extensions.configure(symbol: DeveloperExtensionsList.symbol, image: nil, help: "Extensions", enabled: true, width: 32, iconSize: 14 + change,
                             tint: tint, hover: hover)
        extensions.isHidden = !m.options.shows(.extensions)
        downloads.configure(symbol: nil, image: DownloadsGlyph.image(side: 16 + change, progress: m.downloads), help: DownloadsGlyph.help, enabled: true,
                            width: 32, iconSize: 16 + change, tint: tint, hover: hover)
        downloads.isHidden = !m.options.showsDownloads(downloading: m.downloads != nil)
        lights.dark = m.dark
        needsLayout = true
    }

    override func layout() {
        super.layout()
        guard let m = model else { return }
        let y = CGFloat(SplitStrip.centre) - cardInset, w = bounds.width
        let bh: CGFloat = 28
        let lightRoom = CGFloat(PaneBar.windowControlsInset(fullscreen: window?.styleMask.contains(.fullScreen) == true, split: false,
                                                         sidebarShown: m.sidebarVisible))
        toggle.iconRowHeight = bh
        add.iconRowHeight = bh
        add.frame = NSRect(x: w - CGFloat(SplitStrip.addTrailing) - add.width, y: y - 14.25, width: add.width, height: 28.5)
        var left = CGFloat(SplitStrip.pillLeading) + lightRoom
        let full = window?.styleMask.contains(.fullScreen) == true
        lights.isHidden = shellDrawsLights || !full || m.sidebarVisible
        lights.setFrameOrigin(NSPoint(x: TrafficLightLayout.leading + 1 - convert(NSPoint.zero, to: nil).x, y: y - lights.frame.height / 2))
        // Extensions and Downloads stand before Add, as in a page's toolbar.
        var end = add.isHidden ? w - CGFloat(SplitStrip.addTrailing) : add.frame.minX - 4
        for b in [extensions, downloads] where !b.isHidden {
            b.iconRowHeight = bh
            b.frame = NSRect(x: end - b.width, y: y - bh / 2, width: b.width, height: bh)
            end = b.frame.minX - 4
        }
        var right = end - 8
        if !toggle.isHidden {
            if m.sidebarSide == .left {
                let x = CGFloat(PaneBar.toggleX(cardX: Double(convert(NSPoint.zero, to: nil).x), width: Double(toggle.width)))
                toggle.frame = NSRect(x: x, y: y - bh / 2, width: toggle.width, height: bh)
                left = toggle.frame.maxX + CGFloat(SplitStrip.toggleToPill)
            } else {
                toggle.frame = NSRect(x: end - toggle.width, y: y - bh / 2, width: toggle.width, height: bh)
                right = toggle.frame.minX - 8
            }
        }
        toggle.alphaValue = standInShowsToggle ? 0 : 1
        if let sidebarSlide { left = sidebarSlide.lead(docked: CGFloat(SplitStrip.pillLeading), gap: CGFloat(SplitStrip.toggleToPill)) }
        let width = CGFloat(SplitStrip.pillWidth(textWidth: Double(pill.textWidth), iconWidth: Double(SplitStackIcon.size.width), room: Double(right - left)))
        let h = CGFloat(SplitStrip.pillHeight)
        pill.frame = NSRect(x: left, y: y - h / 2, width: width, height: h)
    }

    /// As big as in a page's toolbar.
    private static func toggleSize(_ m: Model) -> CGFloat { 13 + CGFloat(m.options.iconSize.change) }

    func makeStandInToggle() -> ToolbarGlyphButton? {
        guard let m = model else { return nil }
        let ink: NSColor = m.dark ? .white : .black
        let b = ToolbarGlyphButton()
        b.configure(symbol: m.sidebarSide.toggleSymbol, image: nil, help: KeyBindingRegistry.help("Show Sidebar", "toggleSidebar"), enabled: true, width: SidebarSlideLead.toggleWidth,
                    iconSize: Self.toggleSize(m), weight: ToolbarComposition.toggleGlyphWeight.nsWeight, tint: ink.withAlphaComponent(0.8),
                    hover: ink.withAlphaComponent(0.1))
        b.iconRowHeight = 28
        b.action = { [weak self] in self?.actions.toggleSidebar() }
        return b
    }

    private func showMenu() {
        optionsMenu()?.toggle(from: pill, at: NSPoint(x: 0, y: -6))
    }

    override var mouseDownCanMoveWindow: Bool { false }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { takesClickFromChildWindow }
    override func mouseDown(with event: NSEvent) { press.begin(event) }
    override func mouseDragged(with event: NSEvent) { press.drag(event) }
    override func mouseUp(with event: NSEvent) {
        guard press.finish() else { return }
        if pill.frame.contains(convert(event.locationInWindow, from: nil)) {
            showMenu()
        } else if TitleBarDoubleClick.runs(clickCount: event.clickCount, dragged: false) {
            (window as? HashWindow)?.performTitleDoubleClickAction()
        }
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        trackingAreas.filter { $0.owner === self }.forEach(removeTrackingArea)
        addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseEnteredAndExited, .mouseMoved, .activeAlways, .inVisibleRect], owner: self))
    }
    override func mouseMoved(with event: NSEvent) { pill.hovered = pill.frame.contains(convert(event.locationInWindow, from: nil)) }
    override func mouseEntered(with event: NSEvent) { mouseMoved(with: event) }
    override func mouseExited(with event: NSEvent) { pill.hovered = false }
}

/// The pill: the name, then the stacked icon. Presses go to the strip, which tells a click from a window drag.
private final class SplitTitlePill: NSView {
    private let label = NSTextField.sidebarLabel(size: 13, weight: .medium)
    private let icon = NSImageView()
    private var dark = false
    var onPress: () -> Void = {}
    var hovered = false { didSet { if hovered != oldValue { refresh() } } }
    var textWidth: CGFloat { label.attributedStringValue.size().width }

    init() {
        super.init(frame: .zero)
        wantsLayer = true
        layer?.borderWidth = 1
        layer?.cornerCurve = .continuous
        label.lineBreakMode = .byTruncatingTail
        icon.imageScaling = .scaleNone
        icon.setAccessibilityElement(false)
        label.setAccessibilityElement(false)
        addSubview(label)
        addSubview(icon)
    }

    required init?(coder: NSCoder) { fatalError() }

    override var isFlipped: Bool { true }
    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    func show(title: String, icon image: NSImage, dark: Bool) {
        label.stringValue = title
        icon.image = image
        self.dark = dark
        refresh()
        needsLayout = true
    }

    private func refresh() {
        let ink: NSColor = dark ? .white : .black
        label.textColor = ink.withAlphaComponent(0.9)
        layer?.backgroundColor = ink.withAlphaComponent(hovered ? 0.07 : 0.015).cgColor
        layer?.borderColor = ink.withAlphaComponent(dark ? 0.125 : 0.14).cgColor
    }

    override func layout() {
        super.layout()
        layer?.cornerRadius = bounds.height / 2
        let i = SplitStackIcon.size, h = label.intrinsicContentSize.height
        icon.frame = NSRect(x: bounds.width - CGFloat(SplitStrip.iconTrailing) - i.width, y: (bounds.height - i.height) / 2, width: i.width, height: i.height)
        let x = CGFloat(SplitStrip.textLeading)
        label.frame = NSRect(x: x - SidebarText.inset, y: (bounds.height - h) / 2,
                             width: max(0, icon.frame.minX - CGFloat(SplitStrip.textToIcon) - x + 1) + 2 * SidebarText.inset, height: h)
    }

    override func isAccessibilityElement() -> Bool { true }
    override func accessibilityRole() -> NSAccessibility.Role? { .popUpButton }
    override func accessibilityLabel() -> String? { "\(label.stringValue), Split View Options" }
    override func accessibilityPerformPress() -> Bool { onPress(); return true }
}
