import AppKit
import HashCore

/// A profile's round badge: its first letter on its colour. The switcher's list, menus, Settings and the tour draw the same one.
@MainActor
enum ProfileBadge {
    private static let cache = NSCache<NSString, NSImage>()

    static func image(name: String, theme: SpaceTheme?, side: CGFloat = 16) -> NSImage {
        let hex = theme.flatMap(SpaceColor.init(theme:))?.hex ?? theme?.accent ?? SpaceColor.graphite.hex
        let letter = ProfileMenu.letter(name)
        let key = "\(letter)\(hex)@\(side)" as NSString
        if let hit = cache.object(forKey: key) { return hit }
        let ground = HexColor.components(hex).map { NSColor(srgbRed: $0.r, green: $0.g, blue: $0.b, alpha: 1) } ?? .gray
        let ink = (HexColor.luminance(hex) ?? 0) > 0.55 ? NSColor.black.withAlphaComponent(0.8) : NSColor.white
        let font = NSFont.systemFont(ofSize: (side * 0.56).rounded(), weight: .semibold)
        let text = NSAttributedString(string: letter, attributes: [.font: font, .foregroundColor: ink])
        let image = NSImage(size: NSSize(width: side, height: side), flipped: false) { rect in
            ground.setFill()
            NSBezierPath(ovalIn: rect).fill()
            // Centred on the letter's own ink, which is measured from its baseline and drawn from its line's foot.
            let ink = text.boundingRect(with: rect.size, options: .usesDeviceMetrics)
            text.draw(at: NSPoint(x: rect.midX - ink.midX, y: rect.midY - ink.midY + font.descender))
            return true
        }
        image.isTemplate = false
        cache.setObject(image, forKey: key)
        return image
    }

    static func image(of profile: UUID?, in store: SidebarStore, side: CGFloat = 16) -> NSImage {
        image(name: store.profileName(profile), theme: store.list(ofProfile: profile)?.theme, side: side)
    }
}

/// One of the sidebar's buttons that can be another one (HashCore SidebarButtons), at the top right or in the bottom row.
/// The bars place `button` and give it its colours. Profiles is a person with the open profile's name in its tooltip, and a
/// press lists the profiles, in the panel Downloads and Extensions use (HashCore ProfileMenu).
@MainActor
final class SidebarSlot {
    let spot: SidebarButtons.Spot
    private let store: SidebarStore
    private let ui: SidebarUIState
    private let actions: SidebarActions
    let button = SidebarGlyphButton(symbol: "magnifyingglass", size: SidebarBottomBar.buttonSide, height: SidebarBottomBar.buttonSide,
                                    iconSize: 14, help: "", colors: SidebarColors(), hoverFade: .button, action: {})
    private(set) var shown = SidebarButtons.Item.nothing
    /// Read from the settings, so a bar laid out before `sync` has run leaves the right room.
    var isShown: Bool { store.settings.sidebarButtons[spot].isShown(standalone: store.isStandalone(window: ui.windowID)) }
    private var panel: ListPopover? { didSet { button.highlighted = panel != nil } }
    private let observation = ObservationGate(), downloadsObservation = ObservationGate()

    init(_ spot: SidebarButtons.Spot, store: SidebarStore, ui: SidebarUIState, actions: SidebarActions) {
        self.spot = spot
        self.store = store
        self.ui = ui
        self.actions = actions
        button.scalesOnPress = true
        button.takesFirstClick = true  // also with Hash behind another app, as the tabs do
        button.layer?.cornerRadius = ButtonSize.medium.corner
        button.action = { [weak self] in self?.press() }
        sync()
    }

    private func sync() {
        let was = shown
        var profile = "", help = ""
        observation.track({
            shown = store.settings.sidebarButtons[spot]
            profile = store.profileName(store.shownProfile(window: ui.windowID))
            let title = shown == .search ? "Search Tabs and History" : shown == .profiles ? profile : shown.title
            help = shown.action.map { KeyBindingRegistry.help(title, $0) } ?? title
            button.isHidden = !isShown
        }) { [weak self] in self?.sync() }
        if shown != was {
            closeList()
            for (item, anchors) in [(SidebarButtons.Item.search, ui.searchAnchors), (.downloads, ui.downloadsAnchors), (.extensions, ui.extensionsAnchors)] {
                if shown == item { anchors.add(button, first: true) } else { anchors.remove(button) }
            }
        }
        guard let symbol = shown.symbol else { return }
        let isProfiles = shown == .profiles
        button.exposeAsButton(isProfiles ? "Profile" : shown == .search ? "Search Tabs and History" : shown.title)
        button.setAccessibilityValue(isProfiles ? profile : nil)
        if shown == .downloads { return syncDownloads() }
        button.setSymbol(symbol, iconSize: isProfiles ? 16.5 : shown == .search ? 13.5 : 14, weight: isProfiles ? .regular : .medium, help: help)
    }

    /// The running downloads' ring, by itself: each step of one would set the rest again.
    private func syncDownloads() {
        guard shown == .downloads else { return }
        downloadsObservation.track({
            let image = DownloadsGlyph.image(side: 16, progress: DownloadHistory.shared.progress(incognito: store.window(ui.windowID).isIncognito))
            if button.shownImage !== image { button.setGlyph(image, help: DownloadsGlyph.help) } else { button.setHelp(DownloadsGlyph.help) }
        }) { [weak self] in self?.syncDownloads() }
    }

    private func press() {
        switch shown {
        case .profiles: toggleList()
        case .downloads: actions.toggleDownloadsPanel()
        case .extensions: actions.toggleExtensionsPanel()
        default: if let action = shown.action { actions.performAction(action) }
        }
    }

    /// With its button gone from the window, the list goes too.
    func closeList() { panel?.dismiss() }

    private func toggleList() {
        if let panel { panel.dismiss(); return }
        guard !MenuPresses.shared.staysClosed("profiles"), let window = button.window else { return }
        let opens = PopoverPlacement.opens(from: button.convert(button.bounds, to: nil), in: window.contentView?.bounds ?? window.frame)
        let p = ListPopover(kind: "profiles", anchor: button, side: spot == .topRight ? .below : .above, alignedRight: opens.alignedRight, search: nil,
                            width: ListPopover.Metrics.menuWidth) { [weak self] _ in
            self?.rows() ?? []
        } onClose: { [weak self] in
            self?.panel = nil
        }
        panel = p
        p.show()
    }

    /// The panel's rows; a test reads them.
    func rows() -> [ListPopover.Row] {
        store.profileMenuRows(window: ui.windowID).map { row in
            switch row {
            case .separator: return .separator
            case .profile(let id, let name, let isOpen, let shortcut):
                var out = ListPopover.Row(title: name, icon: ProfileBadge.image(of: id, in: store, side: 18))
                if isOpen { out.trailing = .control(Self.tick()) }
                else if let keys = shortcut.flatMap({ KeyBindingRegistry.shared.action($0)?.primary?.display }) { out.trailing = .text(keys) }
                out.run = { [weak self] in
                    guard let self else { return false }
                    self.store.showProfile(id, window: self.ui.windowID)
                    return false
                }
                return out
            case .command(let action, let title, let symbol):
                return ListPopover.Row(title: title, symbol: symbol, run: { [actions] in actions.performAction(action); return false })
            }
        }
    }

    private static func tick() -> NSView {
        let v = NSImageView(image: SidebarSymbols.image("checkmark", size: 11, weight: .semibold) ?? NSImage())
        v.contentTintColor = .labelColor
        v.setAccessibilityLabel("Open")
        return v
    }
}

extension SidebarStore {
    /// The switcher's rows, and the menu bar's Profiles menu's.
    func profileMenuRows(window: UUID?) -> [ProfileMenu.Row] {
        ProfileMenu.rows(profiles: ([nil] + profiles.map { Optional($0.id) }).map { ($0, profileName($0)) }, open: shownProfile(window: window))
    }
}

/// The sidebar's bottom row: a button at each end (SidebarSlot), as they come the profile switcher and Downloads, with the
/// top right one beside the second where a narrow header has no room for it. A right-click has the sidebar's menu.
final class SidebarBottomBar: NSView {
    static let buttonSide: CGFloat = 32
    private let store: SidebarStore
    private let ui: SidebarUIState
    private let actions: SidebarActions
    let left: SidebarSlot, right: SidebarSlot
    /// The header's button, here while a narrow header has no room for it.
    var topRight: SidebarGlyphButton? {
        didSet {
            guard topRight !== oldValue else { return }
            if let topRight { addSubview(topRight) }
            needsLayout = true
        }
    }
    private let observation = ObservationGate()

    init(store: SidebarStore, ui: SidebarUIState, actions: SidebarActions) {
        self.store = store
        self.ui = ui
        self.actions = actions
        left = SidebarSlot(.bottomLeft, store: store, ui: ui, actions: actions)
        right = SidebarSlot(.bottomRight, store: store, ui: ui, actions: actions)
        super.init(frame: .zero)
        for slot in [left, right] { addSubview(slot.button) }
        sync()
    }

    required init?(coder: NSCoder) { fatalError() }

    override var isFlipped: Bool { true }

    override func menu(for event: NSEvent) -> NSMenu? {
        SpaceMenu.make(spaceID: store.focusedSpaceID(window: ui.windowID), store: store, ui: ui, actions: actions, anchor: self)
    }

    override func viewWillMove(toWindow newWindow: NSWindow?) {
        if newWindow !== window { for slot in [left, right] { slot.closeList() } }
        super.viewWillMove(toWindow: newWindow)
    }

    private func sync() {
        observation.track({
            let colors = SidebarColors(ui.shownPalette(of: store.focusedSpace(window: ui.windowID)))
            for slot in [left, right] { slot.button.colors = colors }
            // The one from the header moves over where there is none at the right.
            _ = right.isShown
        }) { [weak self] in self?.sync() }
        needsLayout = true
    }

    override func layout() {
        super.layout()
        let side = Self.buttonSide, y = (bounds.height - side) / 2
        left.button.frame.origin = NSPoint(x: 0, y: y)
        right.button.frame.origin = NSPoint(x: bounds.maxX - side, y: y)
        topRight?.frame = NSRect(x: bounds.maxX - (right.isShown ? 2 : 1) * side, y: y, width: side, height: side)
    }
}
