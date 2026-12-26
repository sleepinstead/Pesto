import AppKit
import SwiftUI

/// Arc's toolbar above the page, in AppKit: nav buttons, the friendly URL (or the full URL in
/// developer mode), extensions and Split View. With no tab it carries the nav buttons and a
/// centred "Search or Enter URL…" placeholder; an empty split pane shows only that.
///
/// One bar per pane card. A tab switch points the same bar at another tab; the bar reads the
/// store inside an observation scope and changes only the views whose state changed, so a
/// button under the pointer keeps its hover.
@MainActor
final class PaneToolbarView: NSView {
    /// Between Arc's 32 pt right-hand boxes: a 36 pt pitch.
    static let rightGap: CGFloat = 4
    /// Split view: the pane's tab (nil = the window's selected tab).
    var paneTabID: UUID? { didSet { if paneTabID != oldValue { sync(rearm: true) } } }
    private let store: SidebarStore
    private let ui: SidebarUIState
    private let actions: SidebarActions

    private struct Model: Equatable {
        typealias Kind = ToolbarComposition.Kind
        struct Ext: Equatable { let id: String; let name: String; let icon: NSImage?; let badge: ExtensionBadge? }
        var kind = Kind.noTab
        var inSplit = false
        var focusedPane = true
        /// The pointer is over the bar: an unfocused pane shows its controls (Arc's onHover blueprint).
        var hovered = false
        var canGoBack = false
        var canGoForward = false
        var isLoading = false
        var url = ""
        var lead = ""
        var host = ""
        var path = ""
        var sidebarVisible = true
        var sidebarSide = SidebarSide.left
        var pinned: [Ext] = []
        /// Settings ▸ Toolbar.
        var options = ToolbarOptions()
        /// The running downloads together, nil with none.
        var downloads: Double?
        /// A WebKit page's service: its extension buttons dim (none run there).
        /// Pop-ups Chromium blocked on the page, not opened yet (bug-357): the blocked pop-ups button.
        var blockedPopups = 0
        /// Reader's button (bug-1202).
        var reader = ToolbarComposition.ReaderButton.none
        var fill = NSColor.clear
        /// Dark ink on the bar, so its Add button is the dark one.
        var lightBar = false
        /// The page's site refreshes ignoring the cache: ↻ has its second head (bug-942).
        var reloadIgnoresCache = false
        /// The page's site is in Developer Mode, even in a split pane whose bar stays the plain one: ↻ never turns into ✕.
        var developerMode = false
        /// What ↻ shows while the page loads (RefreshButton, bug-1733): ✕ only half a second into a load.
        var refreshGlyph = RefreshButton.Glyph.reload
        var fg = NSColor.labelColor
        var fgDim = NSColor.secondaryLabelColor
        var hairline: NSColor?
        var dividerColor = NSColor.clear
        /// Icon hover fill: white 10 % on a dark bar, black 5 % on a light one, Arc's 242 on white (ToolbarColor.hover, bug-694);
        /// the developer bar's own white 8 % (bug-42).
        var hover = NSColor.white.withAlphaComponent(0.1)
        /// The address's hover: white 8 % on a dark bar, the icons' black 5 % on a light one (bug-694).
        var urlHover = NSColor.white.withAlphaComponent(0.08)
        /// Arc's diagonal stripes behind the developer bar.
        var stripes = false
        /// The developer address field's selected text.
        var selection = NSColor.selectedTextBackgroundColor
        var tabID: UUID?
        /// The tab (its whole split) is pinned; nil where it can't be, in a Blank Window.
        var pinnedTab: Bool?
        /// The Chromium profile folder the bar's pinned extensions are listed for ("Default", "Profile <id>").
        var extensionProfile = "Default"
    }

    private var model = Model()

    /// The address's box on screen and what is drawn in it, for the panel that edits it there with the suggestions under it
    /// (ToolbarAddressPanel). nil for a bar that doesn't take the panel, or isn't on screen.
    var addressBarOnScreen: (box: NSRect, input: CommandBarDeveloperInput, developer: Bool)? {
        let developer = model.kind == .developer
        guard developer || model.kind == .normal && store.settings.suggestionsUnderToolbarAddress,
              !isHiddenOrHasHiddenAncestor, let window, superview is PaneCardView, let parts = urlButton.addressParts else { return nil }
        // Centred, the address takes the room between the buttons while it is edited.
        let box = developer ? urlButton.frame : NSRect(x: wideAddress.x, y: urlButton.frame.minY, width: wideAddress.width, height: urlButton.frame.height)
        let left = convert(urlButton.bounds, from: urlButton).minX - urlButton.convert(urlButton.bounds, to: nil).minX
        let input = CommandBarDeveloperInput(
            boxWidth: box.width, inputHeight: box.height,
            textX: developer ? parts.text.minX + left - box.minX + SidebarText.inset : CGFloat(AddressControls.textInset),
            glyphCenterX: parts.icon.midX + left - box.minX, glyph: developer ? parts.image : nil, glyphTint: parts.tint,
            font: parts.font, fill: model.fill.blended(withFraction: model.urlHover.alphaComponent, of: model.urlHover.withAlphaComponent(1)) ?? model.fill, light: model.lightBar)
        return (window.convertToScreen(convert(box, to: nil)), input, developer)
    }
    /// Where the address starts when it takes the room between the button groups (edited in place): the panel over a
    /// normal bar types from there, not from the centred host (ToolbarAddressPanel).
    private var wideAddress: (x: CGFloat, width: CGFloat) = (0, 0)
    private let observation = ObservationGate()
    private var buttons: [String: ToolbarGlyphButton] = [:]
    /// Left group, then trailing items, as laid out.
    private var left: [ToolbarGlyphButton] = []
    private var right: [NSView] = []
    private let urlButton = ToolbarURLButton()
    private let hairline = NSView()
    private let devDivider = NSView()
    /// Arc's rule between Capture and Console (bug-1295).
    private let devSecondDivider = NSView()
    /// Arc's rule between the developer buttons and the extensions.
    private let devTrailingDivider = NSView()
    private let stripes = DeveloperStripesView()
    /// Arc lifts the whole developer bar ~9% toward white while its address field is edited.
    private let editVeil = NSView()
    private let lights = FullScreenLights()
    var sidebarSlide: SidebarSlideLead? { didSet { if sidebarSlide != oldValue { needsLayout = true } } }
    private var ink: CGFloat = 1
    var standInShowsToggle = false { didSet { if standInShowsToggle != oldValue { needsLayout = true } } }
    var shellDrawsLights = false { didSet { if shellDrawsLights != oldValue { needsLayout = true } } }
    var lightsDark: Bool { lights.dark }
    private var press = WindowDragGesture(source: "toolbar")
    /// A pane's bar dragged in a split moves the pane (Arc reorders panes by their toolbar), not the window (bug-1417).
    fileprivate var paneMove = PaneMoveGesture()
    /// Not store state: the tracking area sets it and syncs.
    private var hovered = false {
        didSet { if hovered != oldValue { sync() } }
    }
    private var hoverArea: NSTrackingArea?

    init(paneTabID: UUID?, store: SidebarStore, ui: SidebarUIState, actions: SidebarActions) {
        self.paneTabID = paneTabID
        self.store = store
        self.ui = ui
        self.actions = actions
        super.init(frame: .zero)
        wantsLayer = true
        hairline.wantsLayer = true
        devDivider.wantsLayer = true
        devSecondDivider.wantsLayer = true
        devTrailingDivider.wantsLayer = true
        stripes.isHidden = true
        addSubview(stripes)
        urlButton.action = { [weak self] in self?.editURL() }
        urlButton.onCopy = { [weak self] in self?.copyURL() }
        urlButton.onSiteControls = { [weak self] in
            guard let self else { return }
            if let pane = self.paneTabID { self.actions.paneExtensionsMenu(pane) } else { self.actions.showExtensionsMenu() }
        }
        urlButton.onPin = { [weak self] in
            guard let self else { return }
            if let id = self.paneTabID { self.actions.focusPane(id) }
            self.actions.performAction("pinTab")
        }
        urlButton.onSiteSettings = { [weak self] anchor in self?.actions.showSiteSettings(self?.paneTabID, anchor) }
        urlButton.menuProvider = { [weak self] in self?.addressMenu() }
        urlButton.onCommit = { [weak self] typed in
            guard let self else { return }
            // The normal bar edits in place only with Settings ▸ Tabs' switch (SidebarAddressEdit),
            // and Return goes where the sidebar's would; the developer bar loads in the tab (bug-42).
            if self.model.kind == .normal, let id = self.model.tabID { self.actions.commitTabAddress(id, typed) } else { self.actions.loadTyped(typed) }
        }
        // Arc's developer bar: the first edit drops the suggestions across the card, in the panel ⌘L opens over it (bug-1736).
        urlButton.onSuggest = { [weak self] text, caret in
            guard let self else { return }
            if let id = self.paneTabID { self.actions.focusPane(id) }
            self.actions.editDeveloperAddress(text, caret)
        }
        urlButton.onEditingChange = { [weak self] in
            self?.editVeil.isHidden = !$0
            self?.needsLayout = true
        }
        editVeil.wantsLayer = true
        editVeil.layer?.backgroundColor = NSColor.white.withAlphaComponent(0.09).cgColor
        for v in [hairline, editVeil, devDivider, devSecondDivider, devTrailingDivider, urlButton] as [NSView] {
            v.isHidden = true
            addSubview(v)
        }
        sync()
    }

    required init?(coder: NSCoder) { fatalError() }

    override var isFlipped: Bool { true }

    override func viewDidMoveToSuperview() {
        super.viewDidMoveToSuperview()
        (superview as? PaneCardView)?.developerBar = model.kind == .developer ? model.fill : nil
    }

    // Arc reveals an unfocused pane's controls while the pointer is over its bar (its
    // ContentToolbarInteractionTracker hover session). Active always: the key window is often
    // a page's.
    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let hoverArea { removeTrackingArea(hoverArea) }
        let area = NSTrackingArea(rect: .zero, options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect], owner: self)
        addTrackingArea(area)
        hoverArea = area
        if let window {
            let inside = !isHiddenOrHasHiddenAncestor && (superview as? PaneCardView)?.toolbarInSight != false
                && bounds.contains(convert(PointerHover.pointer(window), from: nil))
            if inside != hovered { hovered = inside }
        }
    }

    override func mouseEntered(with event: NSEvent) { hovered = true }
    override func mouseExited(with event: NSEvent) { hovered = false }

    // MARK: Model

    private func sync(rearm: Bool = false) {
        var m = observation.track({ build() }, rearm: rearm) { [weak self] in self?.sync() }
        let refresh = refreshTracker.update(key: m.tabID?.uuidString ?? "", isLoading: m.isLoading,
                                            ignoresCache: m.reloadIgnoresCache, developerMode: m.developerMode, now: Date())
        m.refreshGlyph = refresh.glyph
        recheckRefresh(after: refresh.recheck)
        guard m != model else { return }
        let old = model
        model = m
        apply(old: old)
        if let spin = refresh.spin { buttons["reload"]?.spin(spin) }
    }

    private var refreshTracker = RefreshButton.Tracker()
    private var refreshRecheck: DispatchWorkItem?

    /// Builds the bar again when ↻ is due to turn into ✕ (RefreshButton.stopDelay).
    private func recheckRefresh(after delay: TimeInterval?) {
        refreshRecheck?.cancel()
        refreshRecheck = nil
        guard let delay else { return }
        let work = DispatchWorkItem { [weak self] in
            self?.refreshRecheck = nil
            self?.sync()
        }
        refreshRecheck = work
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: work)
    }

    private func build() -> Model {
        var m = Model()
        let palette = ui.shownPalette(of: store.focusedSpace(window: ui.windowID))
        let item = paneTabID.flatMap { store.item($0) } ?? (paneTabID == nil ? store.selectedTab(window: ui.windowID) : nil)
        m.inSplit = paneTabID != nil && ui.splitPaneIDs.count > 1
        m.focusedPane = paneTabID == nil || store.selectedTabID(window: ui.windowID) == paneTabID
        m.hovered = m.inSplit && hovered
        let nav = paneTabID.map { ui.navState(for: $0) }
            ?? TabNavState(canGoBack: ui.canGoBack, canGoForward: ui.canGoForward, isLoading: ui.isLoading, themeColor: ui.pageThemeColor)
        m.canGoBack = nav.canGoBack
        m.canGoForward = nav.canGoForward
        m.isLoading = nav.isLoading
        m.sidebarVisible = ui.showsSidebar(in: store)
        m.sidebarSide = store.settings.sidebarSide
        if let item, item.isEmptyTab {
            m.kind = .emptyPane
        } else if let item, let t = item.tab {
            m.tabID = item.id
            m.kind = !m.inSplit && store.settings.isDeveloperMode(url: t.url) ? .developer : .normal
            m.pinnedTab = store.isBlank(window: ui.windowID) ? nil : store.isPinned(store.splitContaining(item.id)?.id ?? item.id)
            m.reloadIgnoresCache = store.settings.refreshesIgnoringCache(url: t.url)
            m.developerMode = store.settings.isDeveloperMode(url: t.url)
            m.url = t.url
            let human = SuggestionEngine.humanURL(t.url)
            // The host as people read it: Cyrillic, not Punycode (IDNDisplay, bug-1148).
            m.host = AppSettings.siteKey(for: t.url).map(IDNDisplay.host) ?? human
            // Arc shows the host only unless "Show Full URL" is on (bug-88); then the whole address, scheme included (bug-2000).
            let address = ToolbarAddressText.make(url: t.url, host: m.host, showsFullURL: store.settings.toolbarShowsFullURL)
            (m.lead, m.host, m.path) = (address.lead, address.host, address.path)
            if !store.settings.toolbarShowsFullURL, store.settings.toolbar.showsPageTitle, let url = URL(string: t.url),
               url.path.count > 1, !item.pageTitle.isEmpty, item.pageTitle != m.host, item.pageTitle != t.url {
                m.path = " / " + item.pageTitle
            }
            if NativeAddress.isNative(t.url) { m.lead = ""; m.host = item.displayTitle; m.path = "" }
        }
        m.blockedPopups = m.tabID.map { ui.navState(for: $0).blockedPopups } ?? 0
        // Only with Settings ▸ General ▸ "Show the Reader button" on (bug-1253).
        m.reader = (m.tabID.map { ui.navState(for: $0).reader } ?? .none).shown(store.settings.showReaderButton)
        m.options = store.settings.toolbar
        let extensions = ExtensionStore.shared
        let profile = item.map { store.profileDirectoryName(item: $0.id) }
            ?? store.profileDirectoryName(space: store.focusedSpaceID(window: ui.windowID))
        let incognito = item.map { store.isIncognito(item: $0.id) } ?? store.isIncognito(space: store.focusedSpaceID(window: ui.windowID))
        if m.options.shows(.downloads) { m.downloads = DownloadHistory.shared.progress(incognito: incognito) }
        let entries = extensions.entries(inProfile: profile, incognito: incognito)
        m.extensionProfile = profile
        m.pinned = extensions.pinnedIDs(inProfile: profile).compactMap { id in
            entries.first { $0.extensionID == id }.map {
                Model.Ext(id: id, name: $0.name, icon: extensions.toolbarIcon(for: $0, profile: profile, tab: m.tabID),
                          badge: extensions.badge(for: $0, profile: profile, tab: m.tabID))
            }
        }
        // Arc's toolbar colour (ToolbarColor): the page's report, else the tab's last colour, else
        // the page canvas while websites are dark (bug-1024, a deviation), else white
        // (MainWindowController.toolbarColors uses the same rule for the card behind the bar).
        // The tab's own colour counts until its page is live: retarget builds this before it is.
        let onCard = AppSettings.toolbarHasOwnColor(m.kind)
        let cardHex = store.settings.toolbarBackground(macDark: SystemAppearance.shared.isDark,
            reported: nav.themeColor, remembered: item?.tab?.themeColor, canvas: ToolbarSampler.canvasHex)
        let light = ToolbarColor.isLight(hex: cardHex)
        // The hover shows on the bar it's on: dark on a light bar, where white didn't show (bug-694).
        let hover = ToolbarColor.hover(light: onCard ? light : !palette.isDark)
        m.hover = NSColor(white: hover.white, alpha: hover.alpha)
        if hover.white == 0 { m.urlHover = m.hover }
        let ink: NSColor = (onCard ? light : !palette.isDark) ? .black : .white
        m.fill = onCard ? NSColor(hex: cardHex) : .clear
        m.fg = ink.withAlphaComponent(0.80)
        m.fgDim = ink.withAlphaComponent(0.32)
        m.lightBar = ink == .black
        // With no page the bar is the card's own colour with no line under it, as in Dia.
        m.hairline = onCard && m.options.showsLine ? ink.withAlphaComponent(0.10) : nil
        m.urlHover = ink.withAlphaComponent(ink == .white ? 0.086 : 0.065)  // Dia: 22 on black
        m.dividerColor = ink == .black ? NSColor.black.withAlphaComponent(0.15) : NSColor.white.withAlphaComponent(0.22)
        if m.kind == .developer {
            // Arc's developer bar (bug-42): the space's colour under faint stripes, whatever the
            // page's theme-color, with near-white ink (Arc's foregroundPrimary, Personal 236/237/254),
            // a white 10% rule along the bottom and a white 8% hover.
            let theme = store.focusedSpace(window: ui.windowID).theme
            m.fill = theme.developerBarColor
            m.lightBar = (m.fill.usingColorSpace(.sRGB)?.brightnessComponent ?? 0) > 0.55
            let ink = NSColor.white.blended(withFraction: 0.07, of: m.fill) ?? .white
            m.fg = ink
            m.fgDim = ink
            m.hairline = NSColor.white.withAlphaComponent(0.1)
            m.dividerColor = theme.developerSecondaryColor.withAlphaComponent(0.45)
            m.selection = theme.developerSecondaryColor.withAlphaComponent(0.6)
            m.hover = NSColor.white.withAlphaComponent(0.08)
            m.stripes = true
        }
        return m
    }

    /// The suggestions panel over the developer bar closed: Escape or a pick leaves the address, a click into the page
    /// keeps what was typed on the bar (bug-1736).
    func developerPanelClosed(_ ending: DeveloperAddressEdit.Ending, text: String) {
        guard model.kind == .developer else { return }
        urlButton.panelClosed(ending, text: text)
    }

    /// The right-hand buttons as last laid out, in order.
    private var rightItems: [ToolbarComposition.Item] = []

    /// A pinned extension's button (screen rect), for popups opened from the menu bar or a shortcut.
    func extensionButtonFrameOnScreen(_ id: String) -> NSRect? { buttonFrameOnScreen("ext:" + id) }

    /// Only an address that is lit is held: opened from the extensions button, the panel hangs from that.
    func holdAddressForSiteControls(_ on: Bool) { urlButton.panelHangs = on && urlButton.pointerHovered }

    func siteControlsButtonFrameOnScreen() -> NSRect? { buttonFrameOnScreen("extensions") ?? buttonFrameOnScreen("add") }

    func buttonFrameOnScreen(_ key: String) -> NSRect? {
        // A floating bar put away above its card has no button to hang anything from.
        guard let b = buttons[key], !b.isHiddenOrHasHiddenAncestor, b.frame.width > 0, let window,
              (superview as? PaneCardView)?.toolbarInSight != false else { return nil }
        return window.convertToScreen(b.convert(b.bounds, to: nil))
    }

    // MARK: Views

    private func button(_ key: String, _ make: () -> ToolbarGlyphButton) -> ToolbarGlyphButton {
        if let b = buttons[key] { return b }
        let b = make()
        buttons[key] = b
        addSubview(b)
        return b
    }

    private func glyph(_ key: String, _ symbol: String, help: String, label: String? = nil, enabled: Bool = true, width: CGFloat = 26, iconSize: CGFloat = 13,
                       weight: NSFont.Weight = .regular, tint: NSColor? = nil, animated: Bool = false,
                       history: BackForwardMenu.Direction? = nil,
                       action: @escaping (PaneToolbarView) -> Void) -> ToolbarGlyphButton {
        let b = button(key) { ToolbarGlyphButton() }
        b.configure(symbol: symbol, image: nil, help: help, label: label, enabled: enabled, width: width, iconSize: iconSize, weight: weight,
                    tint: tint ?? model.fg, hover: model.hover, animated: animated, disabledOpacity: CGFloat(ToolbarComposition.disabledOpacity))
        b.action = { [weak self] in if let self { action(self) } }
        b.secondaryAction = history.map { direction in
            { [weak self] view in if let self { self.actions.showBackForwardMenu(self.paneTabID, direction, view) } }
        }
        return b
    }

    private func apply(old: Model) {
        let m = model
        // A tab's bar fades to the colour its page reports, like Arc's (white to the page's colour over
        // 14-16 frames at 100 fps, ease in and out, measured for bug-84). A tab switch is instant.
        if m.kind == .normal, old.kind == .normal, m.tabID != nil, m.tabID == old.tabID, m.fill != old.fill, let layer {
            let fade = CABasicAnimation(keyPath: "backgroundColor")
            fade.fromValue = layer.presentation()?.backgroundColor ?? old.fill.cgColor
            fade.duration = 0.18
            fade.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
            layer.add(fade, forKey: "barFade")
        } else {
            layer?.removeAnimation(forKey: "barFade")
        }
        layer?.backgroundColor = m.fill.cgColor
        stripes.isHidden = !m.stripes
        // The card under the bar takes its colour and height (Arc's developer bar is 40 pt, 32 otherwise).
        (superview as? PaneCardView)?.developerBar = m.kind == .developer ? m.fill : nil
        hairline.isHidden = m.hairline == nil
        hairline.layer?.backgroundColor = m.hairline?.cgColor
        let bar = ToolbarComposition(kind: m.kind, inSplit: m.inSplit, sidebarVisible: m.sidebarVisible, sidebarSide: m.sidebarSide,
                                     focusedPane: m.focusedPane,
                                     hovered: m.hovered, canGoBack: m.canGoBack, canGoForward: m.canGoForward, isLoading: m.isLoading,
                                     pinnedExtensions: m.pinned.map(\.id),
                                     blockedPopups: m.blockedPopups > 0, reader: m.reader,
                                     options: m.options, downloading: m.downloads != nil)
        let change = m.kind == .developer ? 0 : CGFloat(m.options.iconSize.change)
        // The no-tab bar and an empty pane show navigation that does nothing (Arc greys it out).
        let wide = m.kind == .noTab || m.kind == .emptyPane
        // Arc's 32 pt page toolbar draws all three navigation glyphs at 14 pt. Keep bug-1400 on the empty bar.
        let navSize: CGFloat = 13 + change
        let reloadSize = m.kind == .normal ? navSize : CGFloat(ToolbarComposition.reloadGlyphPointSize)
        let navWeight: NSFont.Weight = .regular
        // Arc's right-hand boxes: 32 pt, 4 pt apart (layout); 28 pt edge to edge on the developer bar.
        let rightBox: CGFloat = m.kind == .developer ? 28 : 32
        func view(_ item: ToolbarComposition.Item) -> NSView {
            switch item {
            case .toggleSidebar:
                // At the bar's right end with the sidebar on the right, a right-hand box like its neighbours (bug-464).
                return glyph("toggle", m.sidebarSide.toggleSymbol, help: m.sidebarVisible ? "Hide Sidebar (⌘S)" : "Show Sidebar (⌘S)",
                             width: m.sidebarSide == .right ? rightBox : 36, iconSize: 13 + change,
                             weight: ToolbarComposition.toggleGlyphWeight.nsWeight) { $0.actions.toggleSidebar() }
            case .back(let enabled):
                return glyph("back", "chevron.left", help: wide ? "" : "Go Back (⌘[)", label: "Go Back", enabled: enabled, width: 35.5, iconSize: navSize,
                             weight: navWeight, history: wide ? nil : .back) { if !wide { $0.navigate("goBack") } }
            case .forward(let enabled):
                return glyph("forward", "chevron.right", help: wide ? "" : "Go Forward (⌘])", label: "Go Forward", enabled: enabled, width: 35.5, iconSize: navSize,
                             weight: navWeight, history: wide ? nil : .forward) { if !wide { $0.navigate("goForward") } }
            case .reload(let loading, let enabled):
                // ✕ only half a second into a load, and never in Developer Mode or with Refresh (Ignore Cache) (bug-1733).
                let shows: RefreshButton.Glyph = loading ? m.refreshGlyph : m.reloadIgnoresCache ? .ignoreCacheReload : .reload
                let b = glyph("reload", SidebarSymbols.refresh(shows),
                              help: enabled ? (m.reloadIgnoresCache ? "Refresh (Ignore Cache) (⌘R)" : "Refresh (⌘R)") : "", label: "Refresh", enabled: enabled, width: 35.5,
                              iconSize: shows == .stop ? navSize : reloadSize, weight: navWeight,
                              animated: enabled) { if !wide { $0.navigate("reload") } }
                // A right-click (or ⌃-click) shows the reload menu: Force Refresh, Clear Cookies, Clear Cache and the
                // developer items, with Clear Site Data while this bar's site is in Developer Mode (a split pane's
                // too, though its bar stays the plain one). Its commands act on the focused page, so a split pane's
                // bar focuses its own first, while the menu opens: the window catches up before a row is picked.
                b.menuProvider = bar.reloadMenu ? { [weak self] in
                    guard let self else { return nil }
                    if let id = self.paneTabID { self.actions.focusPane(id) }
                    return ReloadMenu.make(self.actions, developerMode: self.store.settings.isDeveloperMode(url: self.model.url))
                } : nil
                return b
            case .copyURL:
                return glyph("copy", "link", help: "Copy URL (⇧⌘C)", width: rightBox, iconSize: 13 + change) { $0.copyURL() }
            case .divider:
                return devDivider
            case .secondDivider:
                return devSecondDivider
            case .captureWindow:
                // Arc's Capture Window: Capture in Portrait Mode's popover, hung under the button (bug-1295).
                return glyph("captureWindow", "photo", help: "Capture in Portrait Mode", width: 28) { bar in
                    if let b = bar.buttons["captureWindow"] { PageCommands.nextPortraitAnchor = (b, b.bounds, .minY) }
                    bar.actions.performAction("capturePortrait")
                }
            case .capture:
                return glyph("capture", "camera", help: "Capture a portion of this page" + (KeyBindingRegistry.shared.action("capturePage")?.primary.map { " (\($0.display))" } ?? ""), width: rightBox,
                             iconSize: 13 + change) { $0.actions.performAction("capturePage") }
            case .console:
                return glyph("console", "terminal", help: "Toggle Console (⌥⌘J)", width: 28) { $0.actions.performAction("jsConsole") }
            case .network:
                return glyph("network", "globe", help: "Toggle Network Panel", width: 28) { $0.actions.performAction("networkPanel") }
            case .inspect:
                return glyph("inspect", "scope", help: "Inspect Element (⌥⌘C)", width: 28) { $0.actions.performAction("inspectElement") }
            case .pinnedExtension(let id):
                let e = m.pinned.first { $0.id == id }
                let b = button("ext:" + id) { ToolbarGlyphButton() }
                // Arc: the 16 pt action icon with its badge, and no tooltip (Arc 1.171, bug-106). On a WebKit
                // page one without a popup dims and says why.
                b.configure(symbol: nil, image: ExtensionStore.shared.badged(e?.icon, e?.badge, tint: m.fgDim),
                            help: "", label: e?.name, enabled: true,
                            width: rightBox, iconSize: 16, tint: m.fgDim, hover: m.hover)
                let pane = paneTabID
                b.action = { [weak self] in
                    if let pane { self?.actions.paneRunExtension(pane, id) } else { self?.actions.runExtension(id) }
                }
                // Arc's menu for the pinned extension (bug-695), Pesto's icon choices in it.
                let profile = m.extensionProfile
                b.menuProvider = { [weak self] in
                    ExtensionStore.shared.entries.first { $0.extensionID == id }.map {
                        ExtensionsMenu.actionMenu(for: $0, profile: profile, open: { self?.actions.openURL($0) })
                    }
                }
                return b
            case .reader(let open):
                // Reader (bug-1202, not in Arc): a page of text, filled while Reader shows; this bar's own tab, a split
                // pane's too.
                let tab = m.tabID
                return glyph("reader", open ? "doc.plaintext.fill" : "doc.plaintext", help: open ? "Hide Reader (⌥⌘R)" : "Show Reader (⌥⌘R)",
                             width: rightBox, iconSize: 14 + change) { bar in bar.actions.toggleReader(tab) }
            case .blockedPopups:
                // Chrome's blocked pop-ups icon in the address bar: a window crossed out (bug-357).
                let tab = m.tabID
                return glyph("blockedPopups", "rectangle.on.rectangle.slash", help: BlockedPopups.buttonTitle(count: m.blockedPopups),
                             width: rightBox, iconSize: 15) { bar in
                    guard let tab else { return }
                    bar.actions.showBlockedPopups(tab, bar.buttonFrameOnScreen("blockedPopups"))
                }
            case .extensions where m.kind == .developer:
                // Arc's developer bar has its puzzle piece here, for the Extensions popover; the Site Control Center
                // hangs from the address glyph instead (bug-944).
                return glyph("extensions", DeveloperExtensionsList.symbol, help: "Extensions", width: rightBox, iconSize: 16) { bar in
                    bar.actions.showDeveloperExtensions(bar.paneTabID, bar.buttonFrameOnScreen("extensions"))
                }
            case .extensions:
                let b = glyph("extensions", DeveloperExtensionsList.symbol, help: "Extensions", width: rightBox, iconSize: 14 + change) {
                    $0.actions.toggleExtensionsPanel()
                }
                ui.extensionsAnchors.add(b)
                return b
            case .downloads:
                let b = button("downloads") { ToolbarGlyphButton() }
                let side = 16 + change
                b.configure(symbol: nil, image: DownloadsGlyph.image(side: side, progress: m.downloads), help: DownloadsGlyph.help, enabled: true,
                            width: rightBox, iconSize: side, tint: m.fg, hover: m.hover)
                b.action = { [weak self] in self?.actions.toggleDownloadsPanel() }
                ui.downloadsAnchors.add(b)
                return b
            case .search:
                let b = glyph("search", "magnifyingglass", help: "Search Tabs and History (⇧⌘A)", width: rightBox, iconSize: 13.5 + change) {
                    $0.actions.performAction("searchTabs")
                }
                ui.searchAnchors.add(b)
                return b
            case .newTab:
                return glyph("newTab", "square.and.pencil", help: "New Tab (⌘T)", width: rightBox, iconSize: 13.5 + change) { $0.actions.performAction("newTab") }
            case .addSplit where m.kind != .developer:
                let light = m.lightBar
                let ink: NSColor = light ? .white : .black
                let labels = m.options.labelsAdd
                let add = glyph("add", "plus", help: "Add", width: labels ? 67 : 34, iconSize: 13, weight: .medium, tint: ink) { bar in
                    guard let anchor = bar.buttons["add"] else { return }
                    bar.actions.toggleAddPanel(anchor)
                }
                add.makePill(ink: ink, fill: light ? NSColor(white: 0.15, alpha: 1) : NSColor(white: 0.83, alpha: 1), labeled: labels)
                return add
            case .addSplit:
                return glyph("split", "square.split.2x1", help: "Add Split View", width: rightBox) { $0.actions.performAction("addSplitView") }
            case .grip:
                let b = button("grip") { ToolbarGlyphButton() }
                b.configure(symbol: nil, image: Self.grip, help: "Drag to Move, Click for Split View Options", enabled: true, width: 33.5,
                            iconSize: Self.grip.size.width, tint: m.fg, hover: m.hover)
                b.action = { [weak self, weak b] in self?.showSplitMenu(from: b) }
                b.onDrag = { [weak self] event, began in
                    if began { self?.paneMove.begin(event) } else { _ = self?.dragPane(event) }
                }
                b.onDragEnd = { [weak self] in self?.endPaneMove() ?? false }
                return b
            case .minimizePane:
                let id = paneTabID
                return glyph("minimize", "minus", help: "Minimize Pane", width: rightBox, iconSize: 13) {
                    if let id { $0.actions.minimizePane(id) }
                }
            case .closePane:
                let id = paneTabID
                return glyph("close", "xmark", help: "Close this Split Pane (⌃⇧-)", width: rightBox, iconSize: 13) {
                    if let id { $0.actions.closePane(id) }
                }
            }
        }
        let l = bar.left.compactMap { view($0) as? ToolbarGlyphButton }
        rightItems = bar.right
        let r = rightItems.map(view)
        devDivider.layer?.backgroundColor = m.dividerColor.cgColor
        devSecondDivider.layer?.backgroundColor = m.dividerColor.cgColor
        devTrailingDivider.layer?.backgroundColor = m.dividerColor.cgColor
        let used = Set((l as [NSView] + r).map(ObjectIdentifier.init))
        for (k, b) in buttons where !used.contains(ObjectIdentifier(b)) {
            b.removeFromSuperview()
            buttons[k] = nil
        }
        devDivider.isHidden = !r.contains { $0 === devDivider }
        devSecondDivider.isHidden = !r.contains { $0 === devSecondDivider }
        devTrailingDivider.isHidden = devDivider.isHidden || r.last === buttons["inspect"]
        left = l
        right = r
        ink = bar.dimmed ? CGFloat(ToolbarComposition.dimmedOpacity) : 1
        for v in l as [NSView] + r + [urlButton] where v.alphaValue != ink { v.alphaValue = ink }

        if m.kind != old.kind || m.tabID != old.tabID || m.kind == .normal && !store.settings.editAddressInPlace {
            urlButton.endEditing(commit: false)
        }
        switch m.kind {
        case .normal, .developer:
            urlButton.isHidden = false
            // Arc's developer URL has no hover fill (it edits in place on a click).
            let urlHover = m.kind == .developer ? NSColor.clear : m.urlHover
            urlButton.show(lead: m.lead, host: m.host, path: m.path, url: m.url, developer: m.kind == .developer,
                           fg: m.fg, fgDim: m.fgDim, hover: urlHover, copyHover: m.hover, tabID: m.tabID, pinned: m.pinnedTab)
            urlButton.selection = m.selection
        case .noTab, .emptyPane:
            urlButton.isHidden = true
        }
        needsLayout = true
    }

    override func layout() {
        super.layout()
        let h = bounds.height, w = bounds.width
        let m = model
        hairline.frame = NSRect(x: 0, y: h - 1, width: w, height: 1)
        stripes.frame = bounds
        editVeil.frame = bounds
        // Buttons are 26 pt boxes on the 32 pt bar, 28 pt on the 40 pt developer bar (Arc).
        let bh: CGFloat = 28
        // At 2× the SF arrows sit one pixel above Arc's, with the opposite horizontal bearing to reload.
        let nudge: CGFloat = 0
        for (key, b) in buttons {
            switch key {
            case "back", "forward": b.iconOffset = NSPoint(x: -nudge, y: -nudge)
            case "reload": b.iconOffset = NSPoint(x: nudge, y: -nudge)
            default: break
            }
            b.cornerRadius = key == "add" ? 14 : ButtonSize.corner(height: bh)
            b.iconRowHeight = bh
        }
        // Right group, from the trailing edge, 5 pt in (Arc 1.171, captures and AX reads 8 Nov 2026):
        // pinned extensions … Split View as 32 pt boxes 4 pt apart (a 36 pt pitch), the last centred
        // 21 pt from the card edge like the left group's first icon. A split pane ends in options and
        // close, edge to edge, 4 pt after the sliders. The developer bar: Extensions, pins, Split View
        // as 28 pt boxes edge to edge, after copy | Capture Window, Capture | Console, Network, Inspect |
        // spaced as in bug-88.
        var rx = w - (right.isEmpty ? 0 : 5)
        var trailing = right
        var devGroup: [NSView] = []
        if m.kind == .developer, let i = trailing.firstIndex(where: { $0 === devDivider }),
           let end = trailing.firstIndex(where: { $0 === buttons["inspect"] }) {
            devGroup = Array(trailing[(i - 1)...end])
            trailing.removeSubrange((i - 1)...end)
        }
        // A narrow bar keeps the address (ToolbarRoom, Arc's …HasRoom): the pins go from the front,
        // then ↻, then the sliders. The Extensions menu still has the pins; ⌘R still reloads.
        let widthOf = { (v: NSView) in (v as? ToolbarGlyphButton)?.width ?? 26 }
        let pins = trailing.filter { v in m.pinned.contains { buttons["ext:" + $0.id] === v } }
        let reload = left.first { $0 === buttons["reload"] }
        let settings = trailing.first { $0 === buttons["extensions"] }
        // The gap after a box (to its right) when the next one along is a box too.
        let isBox = { (v: NSView) in m.kind != .developer && v !== self.buttons["minimize"] && v !== self.buttons["close"] }
        let gapAfter = { (items: [NSView], i: Int) -> CGFloat in
            if items[i] === self.buttons["minimize"] { return 2.5 }
            return i + 1 < items.count && isBox(items[i]) && isBox(items[i + 1]) ? PaneToolbarView.rightGap : 0
        }
        // Reserve space for the native window controls on the left when the sidebar is tucked away.
        let lightInset = CGFloat(PaneBar.windowControlsInset(
            fullscreen: window?.styleMask.contains(.fullScreen) == true, split: m.inSplit,
            sidebarShown: m.sidebarVisible))
        let edge: CGFloat = m.inSplit ? 3.25 : 2.5
        // The sidebar button stands where the sidebar's own does, whatever the page margin (Dia).
        let toggle = m.sidebarSide == .left ? left.first { $0 === buttons["toggle"] } : nil
        let toggleX = lightInset > 0 ? toggle.map { CGFloat(PaneBar.toggleX(cardX: Double(convert(NSPoint.zero, to: nil).x), width: Double($0.width))) } : nil
        toggle?.alphaValue = standInShowsToggle ? 0 : ink
        let first: CGFloat = toggleX ?? edge + lightInset
        // In full screen the system's lights are away: these stand in for them, beside the toggle as in a window.
        let standIns = !shellDrawsLights && lightInset > 0 && window?.styleMask.contains(.fullScreen) == true
        if standIns, lights.superview == nil { addSubview(lights) }
        lights.isHidden = !standIns
        lights.dark = !m.lightBar
        lights.setFrameOrigin(NSPoint(x: TrafficLightLayout.leading + 1 - convert(NSPoint.zero, to: nil).x, y: ((h - lights.frame.height) / 2).rounded()))
        urlButton.showsCopy = m.kind == .developer
        var plan = ToolbarRoom.Plan()
        if m.kind == .normal {
            let leftEnd = left.isEmpty ? 0 : first + left.reduce(0) { $0 + widthOf($1) }
            // Broken into sub-expressions: newer Swift type-checkers time out on the one-liner.
            let trailingWidth: CGFloat = trailing.indices.reduce(0) { $0 + widthOf(trailing[$1]) + gapAfter(trailing, $1) }
            let leftWidth: CGFloat = leftEnd + (left.isEmpty ? 0 : 6)
            let room = rx - trailingWidth - 6 - leftWidth - 2 * (8 + 6)
            // Each hidden box frees its width and the gap after it.
            let slot = { (v: NSView) -> CGFloat in
                let i = trailing.firstIndex { $0 === v }!
                return widthOf(v) + gapAfter(trailing, i)
            }
            plan = ToolbarRoom.plan(pins: pins.map(slot), reload: reload.map(widthOf), settings: settings.map(slot),
                                    needed: ToolbarRoom.needed(address: urlButton.idealWidth, inSplit: m.inSplit), room: room)
        }
        for (i, v) in pins.enumerated() { v.isHidden = i < plan.hiddenPins }
        reload?.isHidden = plan.hidesReload
        settings?.isHidden = plan.hidesSettings
        let dropped: [NSView] = Array(pins.prefix(plan.hiddenPins)) + (plan.hidesSettings ? settings.map { [$0] } ?? [] : [])
        trailing.removeAll { v in dropped.contains { $0 === v } }
        // Left group: icons edge to edge, the first (toggle or ←) centred 21 pt from the card edge (Arc 1.171).
        var x = toggleX == nil ? sidebarSlide?.lead(docked: edge) ?? first : first
        let shownLeft = left.filter { !(plan.hidesReload && $0 === reload) }
        for b in shownLeft {
            b.frame = NSRect(x: x, y: (h - bh) / 2, width: b.width, height: bh)
            x += b.width
            if toggleX != nil, b === toggle { x = sidebarSlide?.lead(docked: edge) ?? x }
        }
        let leftEnd = shownLeft.isEmpty ? 0 : x
        for (i, v) in trailing.enumerated().reversed() {
            let bw = (v as? ToolbarGlyphButton)?.width ?? 26
            rx -= gapAfter(trailing, i) + bw
            v.frame = NSRect(x: rx, y: (h - bh) / 2, width: bw, height: bh)
        }
        if !devGroup.isEmpty {
            // Arc: Inspect, 7 pt, a rule, 8 pt, Extensions; copy, 14 pt, a rule, 13 pt, Capture Window,
            // Capture, 8 pt, a rule, 8 pt, Console (bug-88, bug-1295).
            if !trailing.isEmpty {
                rx -= 8 + 1
                devTrailingDivider.frame = NSRect(x: rx, y: (h - 14) / 2, width: 1, height: 14)
                rx -= 7
            }
            for v in devGroup.reversed() {
                if v === devDivider {
                    rx -= 13 + 1
                    v.frame = NSRect(x: rx, y: (h - 14) / 2, width: 1, height: 14)
                    rx -= 14
                } else if v === devSecondDivider {
                    rx -= 8 + 1
                    v.frame = NSRect(x: rx, y: (h - 14) / 2, width: 1, height: 14)
                    rx -= 8
                } else {
                    let bw = (v as? ToolbarGlyphButton)?.width ?? 26
                    rx -= bw
                    v.frame = NSRect(x: rx, y: (h - bh) / 2, width: bw, height: bh)
                }
            }
        }
        let rightStart = rx
        // The middle, between the groups with the HStack's 6 pt spacing around it.
        let ownButtons = shownLeft.contains { $0 !== toggle }
        let a = sidebarSlide?.addressLead(buttonsEnd: ownButtons ? leftEnd : nil, gap: 6) ?? leftEnd + (left.isEmpty ? 0 : 6)
        let b = rightStart - (right.isEmpty ? 0 : 6)
        switch m.kind {
        case .normal:
            // The box starts right after the buttons, with the address where it always read.
            let start = max(4, (a - 5).rounded()), end = min(b, w - 4).rounded()
            let room = max(0, end - start)
            wideAddress = (start, room)
            // Centred on the bar while it reads, as far as the buttons leave room; edited, it takes all of it.
            urlButton.centresText = m.options.address == .centered && urlButton.editingText == nil
            let width = urlButton.centresText ? min(room, urlButton.idealWidth + 2 * urlButton.controlsRoom) : room
            let x = width < room ? min(max(start, ((w - width) / 2).rounded()), end - width) : start
            let height = CGFloat(AddressControls.fieldHeight(bar: Double(h)))
            urlButton.frame = NSRect(x: x, y: ((h - height) / 2).rounded(), width: width, height: height)
        case .developer:
            // Arc's address field (contentPanelTextField) runs from its 8 pt lead to 7 pt before
            // Copy Link (Arc 1.170, bug-88); it has no hover, so only clicks and long URLs see its width.
            let start = a + 8
            urlButton.frame = NSRect(x: start, y: (h - 28) / 2, width: max(0, rightStart - 7 - start), height: 28)
        case .noTab, .emptyPane:
            break
        }
    }

    func makeStandInToggle() -> ToolbarGlyphButton? {
        let b = ToolbarGlyphButton()
        b.configure(symbol: model.sidebarSide.toggleSymbol, image: nil, help: "Show Sidebar (⌘S)", enabled: true, width: 36,
                    iconSize: 13 + (model.kind == .developer ? 0 : CGFloat(model.options.iconSize.change)),
                    weight: ToolbarComposition.toggleGlyphWeight.nsWeight, tint: model.fg, hover: model.hover)
        b.iconRowHeight = 28
        b.action = { [weak self] in self?.actions.toggleSidebar() }
        return b
    }

    // MARK: Actions

    /// Dia's grip: two by two dots.
    private static let grip: NSImage = {
        let i = NSImage(size: NSSize(width: 7.5, height: 7.5), flipped: false) { _ in
            NSColor.black.setFill()
            for x in [0, 5] as [CGFloat] { for y in [0, 5] as [CGFloat] { NSBezierPath(ovalIn: NSRect(x: x, y: y, width: 2.5, height: 2.5)).fill() } }
            return true
        }
        i.isTemplate = true
        return i
    }()

    private func navigate(_ what: String) {
        if let id = paneTabID { actions.paneNavigate(id, what); return }
        switch what {
        case "goBack": actions.goBack()
        case "goForward": actions.goForward()
        default: actions.reload()
        }
    }

    /// Arc: the developer bar edits its full URL in place (ContentPanelTextField, bug-42); every
    /// other bar opens the command bar, unless Settings ▸ Tabs' "Edit the address in place" is on.
    private func editURL() {
        let hasTab = (model.kind == .normal || model.kind == .developer) && !urlButton.isHidden
        if SidebarAddressEdit.toolbarClick(developer: model.kind == .developer, editInPlace: store.settings.editAddressInPlace,
                                           suggestionsUnder: store.settings.suggestionsUnderToolbarAddress, hasTab: hasTab) == .editInPlace {
            // A split pane's bar edits its own tab: the pane takes the focus first, as Copy does.
            if let id = paneTabID { actions.focusPane(id) }
            urlButton.beginEditing()
            return
        }
        if let id = paneTabID { actions.editPaneURL(id) } else { actions.openCommandBar(model.kind == .noTab ? .newTab : .editURL) }
    }

    private func copyURL() {
        if let id = paneTabID { actions.focusPane(id) }
        actions.performAction("copyURL")
    }

    /// Arc's menu on the toolbar address (Arc 1.172.1): Copy URL, Capture…, Capture Full Page,
    /// Manage Extensions…, then Show Full URL / Hide Full URL for the normal bar (the developer
    /// bar always shows it) and Hide Toolbar. Arc's Share ▸ is in the Site Control Center here, and
    /// Shared Quotes go through arc.net, so neither is listed.
    private func addressMenu() -> NSMenu? {
        guard model.kind == .normal || model.kind == .developer else { return nil }
        let menu = NSMenu()
        let focus = { [weak self] in if let id = self?.paneTabID { self?.actions.focusPane(id) } }
        menu.addItem(ToolbarMenuAction.item("Copy URL", shortcut: "copyURL", { [weak self] in self?.copyURL() }))
        menu.addItem(ToolbarMenuAction.item("Capture…", shortcut: "capturePage", { [weak self] in focus(); self?.actions.performAction("capturePage") }))
        menu.addItem(ToolbarMenuAction.item("Capture Full Page", shortcut: "captureFullPage", { [weak self] in focus(); self?.actions.performAction("captureFullPage") }))
        menu.addItem(.separator())
        menu.addItem(ToolbarMenuAction.item("Manage Extensions…", { [weak self] in self?.actions.performAction("manageExtensions") }))
        menu.addItem(.separator())
        if model.kind == .normal {
            let full = store.settings.toolbarShowsFullURL
            menu.addItem(ToolbarMenuAction.item(full ? "Hide Full URL" : "Show Full URL", { [weak self] in
                self?.store.settings.toolbarShowsFullURL.toggle()
            }))
        }
        // The page's own toolbar, not a split pane's or the developer bar: those never hide.
        if ui.splitPaneIDs.count <= 1, model.kind == .normal {
            let hides = ToolbarMenuAction.item("Automatically Hide Toolbar", { [weak self] in self?.store.settings.autoHideToolbar.toggle() })
            hides.state = store.settings.autoHideToolbar ? .on : .off
            menu.addItem(hides)
        }
        menu.addItem(ToolbarMenuAction.item("Customize Toolbar…", { [weak self] in self?.actions.performAction("toolbarSettings") }))
        menu.addItem(ToolbarMenuAction.item("Hide Toolbar", shortcut: "toggleToolbar", { [weak self] in self?.store.settings.showToolbar = false }))
        return menu
    }

    private func showSplitMenu(from view: NSView?) {
        guard let id = paneTabID, let view else { return }
        // A hovered pane's options act on that pane: Copy Link and Flip read the focused one.
        actions.focusPane(id)
        splitMenu(for: id).toggle(from: view, at: NSPoint(x: 0, y: view.bounds.height + 4))
    }

    /// A drag on the bar in a split of two or more: the pane follows the pointer, trading places with the pane it
    /// crosses. True when it took the drag (the window must not move).
    fileprivate func dragPane(_ event: NSEvent) -> Bool {
        guard let id = paneTabID, (store.splitContaining(id)?.children.count ?? 0) >= 2 else { return false }
        return paneMove.drag(event, began: { [weak self] in
            self?.actions.focusPane(id)
            NSCursor.closedHand.push()
            PestoLog.note("pane drag from toolbar")
        }, move: { [weak self] point in self?.actions.movePane(id, point) })
    }

    /// The press that ends was a pane drag: true, and the hand cursor goes.
    fileprivate func endPaneMove() -> Bool {
        guard paneMove.finish() else { return false }
        NSCursor.pop()
        actions.dropPane()
        return true
    }

    /// The pane's Split View Options menu (tests read it through the tests).
    func splitMenu(for id: UUID) -> NSMenu {
        let menu = NSMenu()
        // Links ▸ "Stack panes in a split" (not in Arc): the layouts first, this pane the big one in a main layout.
        let layouts = SplitLayoutMenu.section(store: store, pane: id, choose: { [weak self] in self?.actions.applySplitLayout($0, id) })
        SidebarMenus.fill(menu, PaneMenu.sections(layouts: layouts != nil)) { row, menu in
            switch row {
            case .layouts: layouts?.items.forEach(menu.addItem)
            case .flip:
                menu.addItem(ToolbarMenuAction.item("Flip Split View Orientation", shortcut: "flipSplitOrientation", { [weak self] in self?.actions.performAction("flipSplitOrientation") }))
            case .swap: swapItems(menu, id)
            case .separate:
                menu.addItem(ToolbarMenuAction.item("Separate Tab from Split", shortcut: "separateFromSplit", { [weak self] in self?.actions.separatePane(id) }))
            case .minimize:
                menu.addItem(ToolbarMenuAction.item("Minimize this Split Pane", shortcut: "minimizeSplitPane", { [weak self] in self?.actions.minimizePane(id) }))
            case .close:
                menu.addItem(ToolbarMenuAction.item("Close this Split Pane", shortcut: "closeSplitPane", { [weak self] in self?.actions.closePane(id) }))
            }
        }
        return menu
    }

    /// Two panes trade places (bug-1417): the old layout picker did it for a split of two, by making this pane the big one.
    private func swapItems(_ menu: NSMenu, _ id: UUID) {
        switch SplitPaneSwap.menuEntry(pane: id, children: store.splitContaining(id)?.children ?? []) {
        case .swap(let other)?:
            menu.addItem(ToolbarMenuAction.item(SplitPaneSwap.swapTitle, { [weak self] in self?.actions.swapPanes(id, other) }))
        case .swapWith(let others)?:
            let item = NSMenuItem(title: SplitPaneSwap.swapWithTitle, action: nil, keyEquivalent: "")
            let sub = NSMenu(title: SplitPaneSwap.swapWithTitle)
            for other in others {
                let title = store.item(other)?.displayTitle ?? "Untitled"
                sub.addItem(ToolbarMenuAction.item(title.isEmpty ? "Untitled" : title, { [weak self] in self?.actions.swapPanes(id, other) }))
            }
            item.submenu = sub
            menu.addItem(item)
        case nil:
            break
        }
    }

    // Arc 1.170 opens the command bar from the address only (ToolbarURLButton) or the no-tab
    // placeholder; a click on the bar's empty space just focuses its pane (bug-88), and a
    // drag moves the window.
    override var mouseDownCanMoveWindow: Bool { false }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { takesClickFromChildWindow }
    override func mouseDown(with event: NSEvent) { press.begin(event); paneMove.begin(event) }
    override func mouseDragged(with event: NSEvent) { if !dragPane(event) { press.drag(event) } }
    override func mouseUp(with event: NSEvent) {
        if endPaneMove() { _ = press.finish(); return }
        guard press.finish() else { return }
        if TitleBarDoubleClick.runs(clickCount: event.clickCount, dragged: false) {
            // The bar stands in for the hidden title bar: a double click on its empty part zooms (or minimizes) the
            // window as macOS is set to, as the sidebar's top and the strip above the card do (bug-685).
            (window as? PestoWindow)?.performTitleDoubleClickAction()
        } else if let id = paneTabID {
            actions.focusPane(id)
        }
    }
}

extension NSEvent {
    /// A mouse button going down or up: focus offered while this is the current event comes from a click.
    var isPointerPress: Bool {
        [.leftMouseDown, .leftMouseUp, .rightMouseDown, .rightMouseUp, .otherMouseDown, .otherMouseUp].contains(type)
    }
}

extension ToolbarKeyboard {
    /// Whether this key, pressed on a focused toolbar button, presses it.
    static func presses(_ event: NSEvent) -> Bool {
        let flags = event.modifierFlags
        return presses(characters: event.characters ?? "", command: flags.contains(.command), option: flags.contains(.option),
                       control: flags.contains(.control))
    }
}

/// The ••• in the Add pop-up: tabs and notes of their own, then what the page itself can do. `done` runs before each.
@MainActor
enum AddMenu {
    static func make(store: SidebarStore, ui: SidebarUIState, actions: SidebarActions, done: @escaping () -> Void) -> NSMenu {
        let menu = NSMenu()
        func command(_ title: String, _ id: String) {
            menu.addItem(ToolbarMenuAction.item(title, shortcut: id) { done(); actions.performAction(id) })
        }
        let selected = store.selectedTabID(window: ui.windowID)
        let notes = !store.isIncognito(space: store.focusedSpaceID(window: ui.windowID))
        command("New Tab", "newTab")
        if notes { command("New Note", "newNote") }
        if let tab = selected.flatMap(store.item), !tab.isEmptyTab {
            menu.addItem(.separator())
            command("Pin or Unpin Tab", "pinTab")
            command("Add to Favorites", "favoriteTab")
            command("Copy URL", "copyURL")
        }
        menu.addItem(.separator())
        menu.addItem(ToolbarMenuAction.item("Site Controls…") { done(); actions.showExtensionsMenu() })
        return menu
    }
}

private final class ToolbarMenuAction: NSObject {
    let run: () -> Void
    init(_ run: @escaping () -> Void) { self.run = run }
    @objc func fire() { run() }

    /// `shortcut` names the KeyBindings command whose keys the row shows (bug-89).
    @MainActor static func item(_ title: String, shortcut: String? = nil, _ run: @escaping () -> Void) -> NSMenuItem {
        let a = ToolbarMenuAction(run)
        let item = NSMenuItem(title: title, action: #selector(fire), keyEquivalent: "")
        item.target = a
        item.representedObject = a
        if let shortcut { item.showShortcut(of: shortcut) }
        return item
    }
}

/// ToolbarIcon / ToolbarImageButton: a glyph (or an extension's icon) with a rounded hover fill.
final class ToolbarGlyphButton: NSView {
    var action: () -> Void = {}
    /// Right-click menu (a pinned extension's icon options).
    var menuProvider: (() -> NSMenu?)?
    /// Right-click, ⌃-click or a held press (ButtonHold): Back and Forward's history (bug-416).
    var secondaryAction: ((NSView) -> Void)?
    /// A press that is dragged instead of clicked (a split pane's grip): each step, `began` for the press itself.
    var onDrag: ((_ event: NSEvent, _ began: Bool) -> Void)?
    /// The press ends: true when it was a drag, which is no click.
    var onDragEnd: (() -> Bool)?
    private let hold = ButtonHold()
    private(set) var width: CGFloat = 26
    private let imageView = NSImageView()
    private var pillLabel: NSTextField?

    func makePill(ink: NSColor, fill: NSColor, labeled: Bool = true) {
        let title = pillLabel ?? NSTextField(labelWithString: "Add")
        if pillLabel == nil { addSubview(title); pillLabel = title }
        title.isHidden = !labeled
        title.font = .systemFont(ofSize: 12, weight: .medium)
        title.textColor = ink
        restFill = fill
        hover = fill.blended(withFraction: 0.13, of: ink) ?? fill
        box.borderWidth = 0.75
        box.borderColor = NSColor.white.withAlphaComponent(0.48).cgColor
        refreshFill()
    }
    /// The glyph in place of its own while what it opens is open (Add's, as in Dia).
    var openSymbol: String? {
        didSet {
            guard openSymbol != oldValue, let shown, let symbol = openSymbol ?? shown.0 else { return }
            imageView.image = SidebarSymbols.image(symbol, size: shown.2, weight: shown.5)
        }
    }
    private var tip: ArcTooltipAnchorView?
    private var enabled = true
    private var contextClick = false
    private var receivedMouseDown = false
    /// Arc turns the refresh arrow while it is pressed (NSImageView.pressTurn).
    private var turnsOnPress = false
    private var hovering = false { didSet { if hovering != oldValue { refreshFill() } } }
    private var shown: (String?, NSImage?, CGFloat, NSColor, Bool, NSFont.Weight)?
    private var hover = NSColor.white.withAlphaComponent(0.1)
    private var iconBox: NSSize?
    fileprivate var iconOffset = NSPoint.zero
    var cornerRadius: CGFloat = ButtonSize.medium.corner { didSet { box.cornerRadius = cornerRadius } }
    private let box = CALayer()
    /// What lights up under the pointer: a square round the glyph, or the whole button where it has a fill at rest (Add, a pin's tile).
    var hoverBox: NSRect { pillLabel != nil || restFill.alphaComponent > 0 ? bounds : ButtonSize.hoverBox(in: bounds.size) }
    /// Pinned extensions use the address field's press when they appear in the sidebar.
    var scalesOnPress = false
    /// The fill while not hovered (the sidebar's pinned extension grid draws its cells like tiles).
    var restFill: NSColor = .clear { didSet { refreshFill() } }
    /// The height an extension icon is centred in, from the bottom (the toolbar sets its button height;
    /// the sidebar pill keeps the 26 pt it was laid out with).
    var iconRowHeight: CGFloat = 26 { didSet { needsLayout = true } }

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        box.cornerRadius = cornerRadius
        box.cornerCurve = .continuous
        layer?.insertSublayer(box, at: 0)
        imageView.imageScaling = .scaleNone
        imageView.setAccessibilityElement(false)
        addSubview(imageView)
    }

    required init?(coder: NSCoder) { fatalError() }

    // MARK: Keyboard and VoiceOver (ToolbarKeyboard)

    /// What VoiceOver calls the button: `label`, else its tooltip without the shortcut.
    private var axLabel = ""

    /// The keyboard can focus the button (Tab with Full Keyboard Access); a click never does, so
    /// clicking Back leaves the keys with the page.
    override var acceptsFirstResponder: Bool {
        ToolbarKeyboard.takesFocus(enabled: enabled, byClick: NSApp.currentEvent?.isPointerPress == true)
    }
    override var canBecomeKeyView: Bool {
        ToolbarKeyboard.tabStops(fullKeyboardAccess: NSApp.isFullKeyboardAccessEnabled, enabled: enabled) && super.canBecomeKeyView
    }
    override var focusRingMaskBounds: NSRect { hoverBox }
    override func drawFocusRingMask() {
        NSBezierPath(roundedRect: hoverBox, xRadius: cornerRadius, yRadius: cornerRadius).fill()
    }
    override func keyDown(with event: NSEvent) {
        guard enabled, ToolbarKeyboard.presses(event) else { return super.keyDown(with: event) }
        action()
    }

    override func isAccessibilityElement() -> Bool { true }
    override func accessibilityRole() -> NSAccessibility.Role? { .button }
    override func accessibilityLabel() -> String? { axLabel }
    override func isAccessibilityEnabled() -> Bool { enabled }
    override func accessibilityPerformPress() -> Bool {
        guard enabled else { return false }
        action()
        return true
    }

    /// Copy's link → checkmark → link.
    func playCopyCheck(glyphSize: CGFloat) { imageView.playCopyCheck(glyphSize: glyphSize) }

    /// The double-headed ↻'s turn at either end of a load (bug-1733).
    func spin(_ direction: RefreshButton.Spin) { imageView.spin(direction) }

    /// `animated` swaps another symbol in the way Arc swaps refresh and stop.
    func configure(symbol: String?, image: NSImage?, help: String, label: String? = nil, enabled: Bool, width: CGFloat, iconSize: CGFloat,
                   weight: NSFont.Weight = .regular, tint: NSColor,
                   hover: NSColor = .white.withAlphaComponent(0.1), animated: Bool = false, disabledOpacity: CGFloat = 0.4) {
        let tint = enabled || symbol == nil ? tint : tint.withAlphaComponent(tint.alphaComponent * disabledOpacity)
        self.width = width
        self.enabled = enabled
        self.hover = hover
        if shown == nil || shown!.0 != symbol || shown!.1 !== image || shown!.2 != iconSize || shown!.3 != tint || shown!.4 != enabled
            || shown!.5 != weight {
            let was = shown?.0
            shown = (symbol, image, iconSize, tint, enabled, weight)
            if let symbol {
                imageView.imageScaling = .scaleNone
                let glyph = SidebarSymbols.image(openSymbol ?? symbol, size: iconSize, weight: weight)
                if animated, was != nil, was != symbol { imageView.swapSymbol(glyph) } else { imageView.image = glyph }
                turnsOnPress = animated && symbol == "arrow.clockwise"
                imageView.contentTintColor = tint
            } else {
                imageView.imageScaling = .scaleProportionallyUpOrDown
                imageView.image = image ?? SidebarSymbols.image("puzzlepiece.extension", size: iconSize)
                // A monochrome extension icon (ExtensionStore.toolbarIcon) is a template: the bar's ink.
                imageView.contentTintColor = image == nil || image?.isTemplate == true ? tint : nil
            }
            // An icon in its own colours can't be tinted grey: a disabled one fades instead.
            imageView.alphaValue = symbol == nil && !enabled ? 0.35 : 1
        }
        iconBox = symbol == nil ? NSSize(width: iconSize, height: iconSize) : nil
        needsLayout = true
        axLabel = label ?? ArcTooltipLabel.split(help).0
        if help.isEmpty {
            tip?.removeFromSuperview()
            tip = nil
        } else if let tip {
            (tip.text, tip.keys) = ArcTooltipLabel.split(help)
        } else {
            tip = ArcTooltipAnchorView.attach(to: self, help: help)
        }
        refreshFill()
    }

    override func layout() {
        super.layout()
        noteFocusRingMaskChanged()
        refreshFill()
        let h = bounds.height
        if let pillLabel {
            imageView.frame = NSRect(x: pillLabel.isHidden ? (bounds.width - 16) / 2 : 10, y: 0, width: 16, height: h)
            let height = pillLabel.intrinsicContentSize.height
            pillLabel.frame = NSRect(x: 30, y: (h - height) / 2, width: 32, height: height)
            return
        }
        imageView.frame = iconBox.map { NSRect(x: (bounds.width - $0.width) / 2, y: (iconRowHeight - $0.height) / 2, width: $0.width, height: $0.height) }
            ?? NSRect(origin: iconOffset, size: NSSize(width: width, height: h))
    }

    private func refreshFill() {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        box.frame = hoverBox
        box.backgroundColor = (hovering && enabled ? hover : restFill).cgColor
        CATransaction.commit()
    }

    override var mouseDownCanMoveWindow: Bool { false }
    /// Edge to edge the bar lies in the hidden title bar's band, where AppKit zooms the window for a double click on a
    /// plain view. A control keeps its own presses by answering this, as NSControl does: two quick clicks on Back go
    /// back twice.
    @objc(_opaqueRectForWindowMoveWhenInTitlebar)
    func titlebarDragExclusion() -> NSRect { bounds }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { takesClickFromChildWindow }
    /// The button takes its clicks itself: AppKit asks the hit view about the first click, and
    /// that was the glyph's image view.
    override func hitTest(_ point: NSPoint) -> NSView? { frame.contains(point) ? self : nil }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        // From the pointer, also when it is already inside (bug-1546).
        trackPointer()
    }

    override func mouseEntered(with event: NSEvent) { hovering = true }
    override func mouseExited(with event: NSEvent) { hovering = false }
    private func scaleForPress(_ on: Bool) {
        guard scalesOnPress, let layer else { return }
        SidebarPressFill.scaleButton(layer, pressed: on, animated: window != nil)
    }

    override func mouseDown(with event: NSEvent) {
        receivedMouseDown = true
        onDrag?(event, true)
        if hold.down(event, enabled: enabled, secondary: secondaryAction.map { f in { [weak self] in if let self { f(self) } } }) {
            contextClick = true
            return
        }
        contextClick = event.modifierFlags.contains(.control) && menuProvider != nil
        if contextClick, let menu = menuProvider?() { NSMenu.popUpContextMenu(menu, with: event, for: self) }
        if !contextClick, enabled {
            scaleForPress(true)
            if turnsOnPress { imageView.pressTurn(true) }
        }
    }
    override func mouseDragged(with event: NSEvent) {
        guard !contextClick, enabled else { return }
        if let onDrag { onDrag(event, false); return }
        let inside = bounds.contains(convert(event.locationInWindow, from: nil))
        scaleForPress(inside)
        if turnsOnPress { imageView.pressTurn(inside) }
    }
    override func mouseUp(with event: NSEvent) {
        scaleForPress(false)
        if turnsOnPress { imageView.pressTurn(false) }
        let pressedHere = receivedMouseDown
        receivedMouseDown = false
        if onDragEnd?() == true { return }
        if hold.up() { return }
        // A popup can consume the down that dismisses it; its up still reaches this view.
        guard pressedHere else { return }
        if !contextClick, enabled, bounds.contains(convert(event.locationInWindow, from: nil)) { action() }
    }
    override func rightMouseDown(with event: NSEvent) {
        guard enabled, let secondaryAction else { return super.rightMouseDown(with: event) }
        secondaryAction(self)
    }
    override func menu(for event: NSEvent) -> NSMenu? { menuProvider?() }
}

/// The URL in the middle of the bar: Arc's Copy Current URL glyph and the host (the dimmer path
/// after it with Show Full URL; the full URL in monospace after a lock in developer mode).
final class ToolbarURLButton: NSView, NSTextFieldDelegate {
    var action: () -> Void = {}
    /// The link glyph's own click (Copy Current URL) and the address's right-click menu.
    var onCopy: () -> Void = {}
    /// A click on the developer bar's glyph (the lock, or "i" over http): the Site Control Center, as Arc's (bug-942, bug-944).
    var onSiteControls: () -> Void = {}
    /// The two of the hover's buttons that aren't Copy Link (AddressControls): Pin Tab, and the Site Control Center hung from
    /// the button's frame on screen.
    var onPin: () -> Void = {}
    var onSiteSettings: (NSRect?) -> Void = { _ in }
    /// Dia's box: Copy Link, Pin and Site Settings at the address's end, only while the pointer is on it.
    private var controls: [AddressControls.Item: ToolbarGlyphButton] = [:]
    private var pinned: Bool?
    /// Settings ▸ Toolbar's centred address: the text is in the middle of the box, clear of the buttons on either side.
    var centresText = false { didSet { if centresText != oldValue { needsLayout = true } } }
    var controlsRoom: CGFloat { CGFloat(AddressControls.room(count: AddressControls.all(canPin: pinned != nil).count)) }
    private var shownControls: [AddressControls.Item] {
        split && region != .none && field == nil ? AddressControls.shown(width: Double(bounds.width), canPin: pinned != nil) : []
    }
    /// The developer bar's glyph, by its SF Symbol name.
    private(set) var developerGlyph = ""

    var menuProvider: (() -> NSMenu?)?
    /// Developer mode's in-place address field: the text Return submits, and editing starting/ending.
    var onCommit: (String) -> Void = { _ in }
    var onEditingChange: (Bool) -> Void = { _ in }
    /// Developer mode: the first edit hands the text and its caret to the suggestions panel over the bar (bug-1736).
    var onSuggest: (String, Int) -> Void = { _, _ in }
    var selection = NSColor.selectedTextBackgroundColor
    private var field: NSTextField?
    /// The tab the bar shows, and what an edit left on the bar when the keys went elsewhere (Arc, bug-1736).
    private var tabID: UUID?
    private(set) var draft: DeveloperAddressEdit.Draft?
    /// The text the field started with: an edit that changes it opens the suggestions (bug-1736).
    private var editStart = ""
    /// Where the click that starts an edit landed: the caret goes there, as Arc's (bug-1736).
    private var clickInWindow: NSPoint?
    /// The window's field editor is shared: its colours go back when the edit ends (FieldEditorTint).
    private let editorTint = FieldEditorTint()
    private var resignObserver: NSObjectProtocol?
    private var url = ""
    private var ink = NSColor.white
    private var press = WindowDragGesture(source: "toolbar address")
    /// The pane's bar: a drag on the address moves the pane in a split as the bar's does (bug-1417).
    private var bar: PaneToolbarView? {
        var v = superview
        while let view = v, !(view is PaneToolbarView) { v = view.superview }
        return v as? PaneToolbarView
    }
    private var contextClick = false
    private let content = NSView()
    private let icon = NSImageView()
    private let label = NSTextField.sidebarLabel(size: 13)
    private let tip: ArcTooltipAnchorView
    private let copyTip: ArcTooltipAnchorView
    private var developer = false

    /// The bar's glyph and address in window coordinates, for the panel ⌘L opens over them (bug-663 follow-up; any bar's with
    /// ToolbarAddressPanel), and the address's font.
    var addressParts: (icon: NSRect, text: NSRect, image: NSImage?, tint: NSColor?, font: NSFont)? {
        guard window != nil, field == nil else { return nil }
        return (icon.convert(icon.bounds, to: nil), label.convert(label.bounds, to: nil), icon.image, icon.contentTintColor,
                label.font ?? Self.addressFont)
    }
    private var hover = NSColor.white.withAlphaComponent(0.08)
    private var copyHover = NSColor.white.withAlphaComponent(0.1)
    /// Arc's normal bar (1.171, bug-88): the glyph is a 24 pt button of its own and the host has its
    /// own pill, 24 pt tall, starting 20 pt in with the text 7 pt inside it. Each has its own hover;
    /// the pointer picks one where they meet. The developer bar is one piece.
    private var split = false
    /// Arc drops the copy glyph in a narrow pane, at the width where the sliders go (bug-178).
    var showsCopy = true {
        didSet {
            guard showsCopy != oldValue else { return }
            for v in [icon, copyFill, copyTip] as [NSView] { v.isHidden = !showsCopy || (v === copyTip && !split) }
            needsLayout = true
        }
    }
    fileprivate var lead: CGFloat { showsCopy ? Self.pillStart : 0 }
    private enum Region { case none, copy, address, site }
    private var region = Region.none {
        didSet {
            guard region != oldValue else { return }
            refreshFill()
            if (region == .none) != (oldValue == .none) { needsLayout = true }
        }
    }
    private let copyFill = NSView()
    private let addressFill = NSView()
    /// The developer glyph's hover fill (bug-942).
    private let siteFill = NSView()
    private static let copyBox: CGFloat = 24, pillStart: CGFloat = 20, textStart: CGFloat = 20 + CGFloat(AddressControls.textInset),
                       pillPad = CGFloat(AddressControls.textInset)
    /// The developer bar's URL, Arc's 11 pt monospaced (bug-1731).
    static let developerFont = NSFont.monospacedSystemFont(ofSize: CGFloat(DeveloperBarAddress.urlFontSize), weight: .regular)

    override init(frame: NSRect) {
        tip = ArcTooltipAnchorView(frame: .zero)
        copyTip = ArcTooltipAnchorView(frame: .zero)
        super.init(frame: frame)
        wantsLayer = true
        layer?.cornerCurve = .continuous
        for f in [copyFill, addressFill, siteFill] {
            f.wantsLayer = true
            f.layer?.cornerRadius = f === siteFill ? 5 : f === addressFill ? 8 : 7
            f.layer?.cornerCurve = .continuous
            addSubview(f)
        }
        icon.imageScaling = .scaleNone
        content.wantsLayer = true
        content.addSubview(icon)
        content.addSubview(label)
        addSubview(content)
        tip.followsCursor = true
        addSubview(tip)
        (copyTip.text, copyTip.keys) = ArcTooltipLabel.split("Copy URL (⇧⌘C)")
        addSubview(copyTip)
        for item in AddressControls.Item.allCases {
            let b = ToolbarGlyphButton()
            b.isHidden = true
            b.cornerRadius = 6
            b.action = { [weak self] in self?.press(item) }
            controls[item] = b
            addSubview(b)
        }
        for v in [icon, label] as [NSView] { v.setAccessibilityElement(false) }
    }

    required init?(coder: NSCoder) { fatalError() }

    // MARK: Keyboard and VoiceOver (ToolbarKeyboard)

    /// As the glyph buttons: Tab with Full Keyboard Access focuses the address, a click never does
    /// (it opens the command bar or the address field, which take the keys themselves).
    override var acceptsFirstResponder: Bool {
        ToolbarKeyboard.takesFocus(enabled: field == nil, byClick: NSApp.currentEvent?.isPointerPress == true)
    }
    override var canBecomeKeyView: Bool {
        ToolbarKeyboard.tabStops(fullKeyboardAccess: NSApp.isFullKeyboardAccessEnabled, enabled: field == nil) && super.canBecomeKeyView
    }
    override var focusRingMaskBounds: NSRect { bounds }
    override func drawFocusRingMask() {
        let r = layer?.cornerRadius ?? 7
        NSBezierPath(roundedRect: bounds, xRadius: r, yRadius: r).fill()
    }
    override func keyDown(with event: NSEvent) {
        guard field == nil, ToolbarKeyboard.presses(event) else { return super.keyDown(with: event) }
        action()
    }

    override func isAccessibilityElement() -> Bool { field == nil }
    override func accessibilityRole() -> NSAccessibility.Role? { .button }
    override func accessibilityLabel() -> String? { url.isEmpty ? "Address" : "Address, \(url)" }
    override func accessibilityPerformPress() -> Bool {
        guard field == nil else { return false }
        action()
        return true
    }
    override func accessibilityCustomActions() -> [NSAccessibilityCustomAction]? {
        guard field == nil else { return nil }
        var actions: [NSAccessibilityCustomAction] = []
        if showsCopy {
            actions.append(NSAccessibilityCustomAction(name: "Copy URL") { [weak self] in
                self?.copyFromGlyph()
                return true
            })
        }
        // The hover's buttons, for whoever has no pointer.
        for item in split ? AddressControls.all(canPin: pinned != nil) : [] {
            actions.append(NSAccessibilityCustomAction(name: name(of: item)) { [weak self] in
                self?.press(item)
                return true
            })
        }
        return actions.isEmpty ? nil : actions
    }

    override var isFlipped: Bool { true }
    override var mouseDownCanMoveWindow: Bool { false }
    /// As ToolbarGlyphButton's: a double click on the address is the address's, not the hidden title bar's.
    @objc(_opaqueRectForWindowMoveWhenInTitlebar)
    func titlebarDragExclusion() -> NSRect { bounds }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { takesClickFromChildWindow }
    /// Clicks land on the button, not its label (AppKit asks the hit view about the first click);
    /// the address field takes its own while editing.
    override func hitTest(_ point: NSPoint) -> NSView? {
        guard frame.contains(point) else { return nil }
        guard field == nil else { return super.hitTest(point) }
        let p = superview.map { convert(point, from: $0) } ?? point
        return controls.values.first { !$0.isHidden && $0.frame.contains(p) } ?? self
    }

    private func name(of item: AddressControls.Item) -> String {
        switch item {
        case .copyLink: "Copy Link"
        case .pin: pinned == true ? "Unpin Tab" : "Pin Tab"
        case .siteSettings: "Site Settings"
        }
    }

    private func press(_ item: AddressControls.Item) {
        switch item {
        case .copyLink:
            onCopy()
            controls[.copyLink]?.playCopyCheck(glyphSize: 13)
        case .pin: onPin()
        case .siteSettings:
            // From the keyboard or VoiceOver the button may not show: the box's end, where it would be.
            let b = controls[.siteSettings].flatMap { $0.isHidden ? nil : $0 }
            let end = NSRect(x: bounds.maxX - 28, y: 0, width: 26, height: bounds.height)
            onSiteSettings(window?.convertToScreen(b.map { $0.convert($0.bounds, to: nil) } ?? convert(end, to: nil)))
        }
    }

    private static func keys(_ command: String) -> String { KeyBindingRegistry.shared.action(command)?.primary.map { " (\($0.display))" } ?? "" }

    private func configureControls() {
        for (item, b) in controls {
            let symbol = switch item {
            case .copyLink: "link"
            case .pin: pinned == true ? "bookmark.fill" : "bookmark"
            case .siteSettings: SidebarSymbols.sliders
            }
            let keys = switch item {
            case .copyLink: Self.keys("copyURL")
            case .pin: Self.keys("pinTab")
            case .siteSettings: ""
            }
            b.configure(symbol: symbol, image: nil, help: name(of: item) + keys, label: name(of: item), enabled: true,
                        width: CGFloat(AddressControls.pitch), iconSize: 13, tint: ink.withAlphaComponent(0.6), hover: copyHover)
        }
    }

    private static let linkSize: CGFloat = 12
    private static let addressFont = NSFont.systemFont(ofSize: 13, weight: .medium)

    /// The text's natural width plus padding; the bar centres and clips the button to it.
    var idealWidth: CGFloat { idealWidth(withCopy: showsCopy) }

    func idealWidth(withCopy: Bool) -> CGFloat {
        let text = label.attributedStringValue.size().width
        let start = Self.textStart - (withCopy ? 0 : Self.pillStart)
        return ceil(split ? start + text + Self.pillPad : 10 + iconWidth + 7 + text + 10)
    }

    /// The glyph's own width, as SwiftUI lays an Image out; developer mode boxes it at 14 pt.
    private var iconWidth: CGFloat { developer ? 14 : ceil(icon.image?.size.width ?? 12) }

    func show(lead: String = "", host: String, path: String, url: String, developer: Bool, fg: NSColor, fgDim: NSColor, hover: NSColor,
              copyHover: NSColor, tabID: UUID? = nil, pinned: Bool? = nil) {
        self.developer = developer
        self.tabID = tabID
        // Another tab, or this one somewhere else: an edit left on the bar goes (bug-1736).
        draft = developer ? DeveloperAddressEdit.kept(draft, tabID: tabID, url: url) : nil
        self.hover = hover
        self.copyHover = copyHover
        split = !developer
        copyTip.isHidden = !split || !showsCopy
        self.url = url
        ink = fg
        field?.textColor = fg
        self.pinned = pinned
        configureControls()
        refreshFill()
        // Arc's developer bar shows no tooltip with the URL it already shows (bug-1731).
        tip.text = developer && !DeveloperBarAddress.showsURLTooltip ? "" : url
        if developer {
            // Arc: a lock over https, its red crossed-out lock over http off this Mac, an "i" for this Mac's own
            // addresses and anything else (bug-944, bug-1731), 14 pt.
            let glyph = DeveloperBarAddress.glyph(url: url)
            developerGlyph = glyph.symbol
            icon.image = SidebarSymbols.image(developerGlyph, size: CGFloat(DeveloperBarAddress.glyphPointSize), weight: .semibold)
            icon.contentTintColor = glyph == .insecure ? NSColor(DeveloperBarAddress.insecureRed) : fgDim
            // A Punycode host as people read it (bug-1148); what an edit left on the bar instead (bug-1736).
            label.attributedStringValue = NSAttributedString(string: draft?.text ?? IDNDisplay.url(url),
                                                             attributes: [.font: Self.developerFont, .foregroundColor: fg])
        } else {
            icon.image = SidebarSymbols.image("link", size: Self.linkSize, weight: .semibold)
            icon.contentTintColor = fgDim
            let s = NSMutableAttributedString(string: lead, attributes: [.font: Self.addressFont, .foregroundColor: fgDim])
            s.append(NSAttributedString(string: host, attributes: [.font: Self.addressFont, .foregroundColor: fg]))
            s.append(NSAttributedString(string: path, attributes: [.font: Self.addressFont, .foregroundColor: fgDim]))
            // Its own "…": without one, a long title was cut mid-letter beside the buttons.
            let cut = NSMutableParagraphStyle()
            cut.lineBreakMode = .byTruncatingTail
            s.addAttribute(.paragraphStyle, value: cut, range: NSRange(location: 0, length: s.length))
            label.attributedStringValue = s
        }
        label.lineBreakMode = .byTruncatingTail
        layer?.cornerRadius = developer ? 6 : 8
        needsLayout = true
    }

    override func layout() {
        super.layout()
        noteFocusRingMaskChanged()
        content.frame = bounds
        let h = bounds.height
        if split {
            let box = Self.copyBox, y = (h - box) / 2, e: CGFloat = 0
            copyFill.frame = NSRect(x: e, y: y, width: box, height: box)
            addressFill.frame = NSRect(x: e + lead, y: 0, width: max(0, bounds.width - e - lead), height: h)
            let nudge: CGFloat = window?.backingScaleFactor == 2 ? 0.5 : 0
            icon.frame = NSRect(x: e + nudge, y: -nudge, width: box, height: h)
            let lh = label.intrinsicContentSize.height
            let shown = shownControls, taken = shown.isEmpty ? 0 : CGFloat(AddressControls.room(count: shown.count)) + 6
            layoutControls(shown)
            let start = e + lead + Self.textStart - Self.pillStart
            let text = label.attributedStringValue.size().width
            let textStart = centresText ? max(start, ((bounds.width - text) / 2).rounded(.down)) : start
            label.frame = NSRect(x: textStart - SidebarText.inset, y: (h - lh) / 2,
                                 width: max(0, bounds.width - textStart - max(Self.pillPad, taken)) + 2 * SidebarText.inset, height: lh)
            field?.frame = fieldFrame
            copyTip.frame = NSRect(x: e, y: 0, width: lead, height: h)
            tip.frame = NSRect(x: e + lead, y: 0, width: max(0, bounds.width - e - lead - taken), height: h)
            return
        }
        layoutControls([])
        tip.frame = bounds
        let pad: CGFloat = developer ? 6 : 10
        let iconW = iconWidth
        let gap: CGFloat = developer ? 12 : 7
        icon.frame = NSRect(x: pad, y: 0, width: iconW, height: h)
        // The glyph's own button in developer mode: Arc's 28 pt box round it (bug-1731).
        siteFill.isHidden = !developer
        let box = CGFloat(DeveloperBarAddress.glyphHoverBox)
        siteFill.frame = NSRect(x: pad + iconW / 2 - box / 2, y: (h - box) / 2, width: box, height: box)
        let lh = label.intrinsicContentSize.height
        let lx = pad + iconW + gap
        label.frame = NSRect(x: lx - SidebarText.inset, y: (h - lh) / 2, width: max(0, bounds.width - lx - pad) + 2 * SidebarText.inset, height: lh)
        field?.frame = fieldFrame
    }

    private func layoutControls(_ shown: [AddressControls.Item]) {
        let pitch = CGFloat(AddressControls.pitch), height = CGFloat(24)
        let first = bounds.width - CGFloat(AddressControls.room(count: shown.count))
        for (item, b) in controls {
            guard let i = shown.firstIndex(of: item) else { b.isHidden = true; continue }
            b.frame = NSRect(x: first + CGFloat(i) * pitch, y: ((bounds.height - height) / 2).rounded(), width: pitch, height: height)
            b.isHidden = false
        }
    }

    /// The text in the address field while it is edited in place.
    var editingText: String? { field?.stringValue }

    /// The address's ink as drawn into a cached display (it matches a window capture: rest 55-75 px, edited 51-71 px at
    /// 2x before the fix).
    private func inkRows() -> ClosedRange<CGFloat>? {
        guard let rep = bitmapImageRepForCachingDisplay(in: bounds) else { return nil }
        cacheDisplay(in: bounds, to: rep)
        let scale = CGFloat(rep.pixelsHigh) / max(1, bounds.height)
        let x0 = Int((label.frame.minX + SidebarText.inset + 2) * scale), x1 = min(rep.pixelsWide, x0 + Int(40 * scale))
        var top: Int?, bottom: Int?
        for y in 0..<rep.pixelsHigh {
            var ink = false
            for x in x0..<x1 where (rep.colorAt(x: x, y: y)?.alphaComponent ?? 0) > 0.5 { ink = true; break }
            if ink { top = top ?? y; bottom = y }
        }
        guard let top, let bottom else { return nil }
        return CGFloat(top) / scale...CGFloat(bottom + 1) / scale
    }

    /// The full URL becomes editable where it is drawn, in Arc's selection tint: all of it selected, or in developer mode
    /// from a click the caret where it landed (bug-1736).
    func beginEditing() {
        guard field == nil, let window else { return }
        let click = clickInWindow
        clickInWindow = nil
        let restInk = inkRows()
        // Edited as read: a Cyrillic host in Cyrillic (bug-1148); in developer mode what an edit left on the bar (bug-1736).
        let start = developer ? draft?.text ?? IDNDisplay.url(url) : IDNDisplay.url(url)
        editStart = start
        let f = NSTextField(string: start)
        f.isBordered = false
        f.drawsBackground = false
        f.focusRingType = .none
        f.font = developer ? Self.developerFont : Self.addressFont
        f.textColor = ink
        f.cell?.isScrollable = true
        f.cell?.wraps = false
        f.usesSingleLineMode = true
        f.delegate = self
        f.frame = fieldFrame
        content.addSubview(f)
        field = f
        label.isHidden = true
        tip.isHidden = true
        window.makeKey()
        window.makeFirstResponder(f)
        editorTint.apply(to: f, selection: [.backgroundColor: selection, .foregroundColor: ink], caret: ink)
        alignInk(f, rest: restInk)
        if developer, let click, let editor = f.currentEditor() as? NSTextView {
            editor.setSelectedRange(NSRange(location: caretIndex(editor, at: click), length: 0))
        } else {
            f.currentEditor()?.selectAll(nil)
        }
        // A click into the page (its own window) ends the edit, like a click elsewhere on the bar; Arc's developer bar
        // keeps what was typed (bug-1736).
        resignObserver = NotificationCenter.default.addObserver(forName: NSWindow.didResignKeyNotification, object: window, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.endEditing(.blur) }
        }
        onEditingChange(true)
    }

    /// The character a click at `point` (window coordinates) puts the caret before.
    private func caretIndex(_ editor: NSTextView, at point: NSPoint) -> Int {
        let length = (editor.string as NSString).length
        return min(max(0, editor.characterIndexForInsertion(at: editor.convert(point, from: nil))), length)
    }

    /// Where the field goes: on the label, moved so its text's baseline is the label's. The field editor draws a line
    /// higher in the field than the label draws it, so the text jumped up as editing began (bug-1736).
    private var fieldFrame: NSRect { label.frame.offsetBy(dx: 0, dy: fieldDrop) }
    private var fieldDrop: CGFloat = 0

    /// Puts the edited text where it was read. The field editor draws it 2 pt higher in the same frame than the label
    /// does (a window capture at 2x: rows 55-75 read, 51-71 edited) while its layout reports the label's baseline, so
    /// the two are drawn and compared: `rest`, the label's ink taken before the field went in. The field sits in
    /// `content`, which isn't flipped: a lower frame is a smaller y.
    private func alignInk(_ f: NSTextField, rest: ClosedRange<CGFloat>?) {
        fieldDrop = 0
        f.frame = fieldFrame
        guard let rest, let editor = f.currentEditor() as? NSTextView else { return }
        let selected = editor.selectedRange(), caret = editor.insertionPointColor
        editor.insertionPointColor = .clear
        editor.setSelectedRange(NSRange(location: (editor.string as NSString).length, length: 0))
        if let edited = inkRows() {
            fieldDrop = edited.lowerBound - rest.lowerBound
            f.frame = fieldFrame
        }
        editor.insertionPointColor = caret
        editor.setSelectedRange(selected)
    }

    /// Return loads what was typed; anything else puts the URL back.
    func endEditing(commit: Bool) { endEditing(commit ? .commit : .cancel) }

    /// Return loads what was typed; Escape puts the URL back; in developer mode a blur keeps the edit on the bar (bug-1736).
    func endEditing(_ ending: DeveloperAddressEdit.Ending) {
        guard let f = field else { return }
        field = nil
        if let resignObserver { NotificationCenter.default.removeObserver(resignObserver) }
        resignObserver = nil
        let text = f.stringValue
        editorTint.restore()
        if f.currentEditor() != nil { f.window?.makeFirstResponder(nil) }
        f.removeFromSuperview()
        label.isHidden = false
        tip.isHidden = false
        if developer { keep(DeveloperAddressEdit.draft(after: ending, text: text, tabID: tabID, url: url, shownURL: IDNDisplay.url(url))) }
        onEditingChange(false)
        if ending == .commit { onCommit(text) }
    }

    /// What the bar shows after an edit: `draft`'s text, or the address.
    private func keep(_ kept: DeveloperAddressEdit.Draft?) {
        draft = kept
        guard developer else { return }
        let attributes = label.attributedStringValue.length > 0 ? label.attributedStringValue.attributes(at: 0, effectiveRange: nil) : [:]
        label.attributedStringValue = NSAttributedString(string: kept?.text ?? IDNDisplay.url(url), attributes: attributes)
        needsLayout = true
    }

    /// The suggestions panel over the bar closed (bug-1736): a pick or Escape leaves the address, anything else (a click into
    /// the page) keeps what was typed on the bar, as Arc's.
    func panelClosed(_ ending: DeveloperAddressEdit.Ending, text: String) {
        guard developer else { return }
        keep(DeveloperAddressEdit.draft(after: ending, text: text, tabID: tabID, url: url, shownURL: IDNDisplay.url(url)))
    }

    /// Developer mode: the first change to the text opens the suggestions across the card, the field's text and caret
    /// going on in the panel over the bar (Arc, bug-1736). The bar shows the edit meanwhile, under the panel fading in.
    func controlTextDidChange(_ obj: Notification) {
        guard developer, let f = field, DeveloperAddressEdit.opensSuggestions(text: f.stringValue, startedWith: editStart) else { return }
        let text = f.stringValue
        let caret = f.currentEditor()?.selectedRange.location ?? (text as NSString).length
        endEditing(.cancel)
        keep(tabID.map { DeveloperAddressEdit.Draft(tabID: $0, url: url, text: text) })
        onSuggest(text, caret)
    }

    func control(_ control: NSControl, textView: NSTextView, doCommandBy selector: Selector) -> Bool {
        switch selector {
        case #selector(NSResponder.insertNewline(_:)): endEditing(commit: true)
        // A field editor reads Esc as complete: (word completion), ⌘. as cancelOperation:.
        case #selector(NSResponder.cancelOperation(_:)), #selector(NSResponder.complete(_:)): endEditing(commit: false)
        default: return false
        }
        return true
    }

    func controlTextDidEndEditing(_ obj: Notification) { endEditing(.blur) }

    private func refreshFill() {
        layer?.backgroundColor = (!split && (region == .address || (!developer && region != .none)) ? hover : .clear).cgColor
        // The bar's URL has no hover in developer mode (its hover is clear); the glyph, a button, has the bar's (bug-1731).
        siteFill.layer?.backgroundColor = (developer && region == .site ? copyHover : .clear).cgColor
        copyFill.layer?.backgroundColor = (split && region == .copy ? copyHover : .clear).cgColor
        addressFill.layer?.backgroundColor = (split && region == .address ? hover : .clear).cgColor
    }

    private func region(at event: NSEvent) -> Region { region(at: convert(event.locationInWindow, from: nil)) }

    private func region(at p: NSPoint) -> Region {
        guard bounds.contains(p) else { return .none }
        if developer && !siteFill.isHidden && siteFill.frame.contains(p) { return .site }
        return split && p.x < lead ? .copy : .address
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        for t in trackingAreas where t.owner === self { removeTrackingArea(t) }
        addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseEnteredAndExited, .mouseMoved, .activeAlways, .inVisibleRect], owner: self, userInfo: nil))
    }

    override func mouseEntered(with event: NSEvent) { region = region(at: event) }
    override func mouseMoved(with event: NSEvent) { region = region(at: event) }
    override func mouseExited(with event: NSEvent) { if !panelHangs { region = .none } }
    /// The site's panel is open from its sliders: they stay, with the box, while the pointer is in the panel.
    var panelHangs = false {
        didSet {
            guard oldValue, !panelHangs, let window else { return }
            if !bounds.contains(convert(window.mouseLocationOutsideOfEventStream, from: nil)) { region = .none }
        }
    }
    // Part of the bar: a click edits the URL (or copies it from the glyph), a drag moves the window
    // like the rest of it.
    override func mouseDown(with event: NSEvent) {
        contextClick = event.modifierFlags.contains(.control)
        if contextClick { if let menu = menu(for: event) { NSMenu.popUpContextMenu(menu, with: event, for: self) }; return }
        press.begin(event)
        bar?.paneMove.begin(event)
    }
    override func mouseDragged(with event: NSEvent) { if !contextClick, bar?.dragPane(event) != true { press.drag(event) } }
    override func mouseUp(with event: NSEvent) {
        if bar?.endPaneMove() == true { _ = press.finish(); return }
        guard !contextClick, press.finish() else { return }
        switch region(at: event) {
        case .copy: copyFromGlyph()
        case .address:
            clickInWindow = event.locationInWindow
            action()
            clickInWindow = nil
        case .site: onSiteControls()
        case .none: break
        }
    }
    override func menu(for event: NSEvent) -> NSMenu? { field == nil ? menuProvider?() : nil }

    /// A click on the link glyph: Copy Current URL, and Arc's link → checkmark → link in its place.
    /// ⇧⌘C and the address menu's Copy URL only show the toast, as in Arc (bug-361).
    func copyFromGlyph() {
        onCopy()
        icon.playCopyCheck(glyphSize: Self.linkSize)
    }

}


/// Arc's developer-bar stripes (bug-42), measured on Arc 1.170 at 2x: white 2% bands at 45°
/// running down to the right, 21 pt wide along the bar every 45 pt, the first band starting
/// 14.5 pt from the bar's left edge at its top.
final class DeveloperStripesView: NSView {
    private static let pitch: CGFloat = 45, band: CGFloat = 21, phase: CGFloat = 14.5

    override var isFlipped: Bool { true }
    override func hitTest(_ point: NSPoint) -> NSView? { nil }
    override func setFrameSize(_ newSize: NSSize) {
        super.setFrameSize(newSize)
        needsDisplay = true
    }

    override func draw(_ dirtyRect: NSRect) {
        let h = bounds.height, w = bounds.width
        let path = NSBezierPath()
        var x = Self.phase - (floor((Self.phase + h) / Self.pitch) + 1) * Self.pitch
        while x < w {
            path.move(to: NSPoint(x: x, y: 0))
            path.line(to: NSPoint(x: x + Self.band, y: 0))
            path.line(to: NSPoint(x: x + Self.band + h, y: h))
            path.line(to: NSPoint(x: x + h, y: h))
            path.close()
            x += Self.pitch
        }
        NSColor.white.withAlphaComponent(0.02).setFill()
        path.fill()
    }
}

/// A press on a split pane's bar that may become a pane drag: past `SplitPaneSwap.dragThreshold`, each drag step
/// reports the pointer in screen coordinates (bug-1417).
@MainActor
struct PaneMoveGesture {
    private var start: NSPoint?
    private(set) var moving = false

    static func screenPoint(_ event: NSEvent) -> NSPoint? { event.window?.convertPoint(toScreen: event.locationInWindow) }

    mutating func begin(_ event: NSEvent) {
        start = Self.screenPoint(event)
        moving = false
    }

    mutating func drag(_ event: NSEvent, began: () -> Void, move: (NSPoint) -> Void) -> Bool {
        guard let start, let p = Self.screenPoint(event) else { return false }
        if !moving {
            guard hypot(p.x - start.x, p.y - start.y) > SplitPaneSwap.dragThreshold else { return true }
            moving = true
            began()
        }
        move(p)
        return true
    }

    /// True when the press was a pane drag.
    mutating func finish() -> Bool {
        defer { start = nil; moving = false }
        return moving
    }
}

extension ToolbarComposition.GlyphWeight {
    /// The AppKit weight the toolbar's and the sidebar header's ← → ↻ are drawn in (bug-1400).
    var nsWeight: NSFont.Weight {
        switch self {
        case .regular: .regular
        case .medium: .medium
        case .semibold: .semibold
        case .bold: .bold
        case .heavy: .heavy
        }
    }
}

extension ToolbarGlyphButton: PointerHovering {
    var pointerHovered: Bool { hovering }
    func pointerHoverChecked(_ inside: Bool) {
        guard hovering != inside else { return }
        hovering = inside
    }
}

/// Only the leaving half (bug-1546): which part of the address is hovered is mouseMoved's to say.
extension ToolbarURLButton: PointerHovering {
    var pointerHovered: Bool { region != .none }
    func pointerHoverChecked(_ inside: Bool) {
        if !inside, !panelHangs { region = .none }
    }
}
