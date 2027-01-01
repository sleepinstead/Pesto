import AppKit

/// The sidebar header and dock controls share a continuous hover corner.
private func roundSidebarButton(_ layer: CALayer?) {
    layer?.cornerRadius = ButtonSize.medium.corner
    layer?.cornerCurve = .continuous
}

/// The whole left column in AppKit, laid out like Arc: traffic lights + sidebar toggle with the
/// nav buttons at the right of the top row, the space pager (favorites, header, tab list), the
/// update banner and the dock. The Library takes the column over while it is open.
@MainActor
final class SidebarView: NSView {
    private let store: SidebarStore
    private let ui: SidebarUIState
    private let actions: SidebarActions
    private let favicons: FaviconCache
    private let tabs = FlippedView()
    let topBar: SidebarTopBarView

    /// The URL field's sliders button (screen rect), nil while the toolbar has it.
    var siteControlsButtonFrameOnScreen: NSRect? { topBar.siteControlsButtonFrameOnScreen }
    /// The URL field Arc's address panel hangs from (bug-663).
    var addressFrameOnScreen: NSRect? { topBar.addressFrameOnScreen }
    /// The URL field's "Pop-ups Blocked" (bug-357), on the translate line's place.
    var blockedPopupsFrameOnScreen: NSRect? { topBar.translateFrameOnScreen }
    /// Keeps the URL field's buttons out while a permission prompt hangs from its sliders (bug-943).
    func holdURLFieldAccessories(_ on: Bool) { topBar.accessoriesHeld = on }
    /// Keeps them out while the Site Control Center hangs from its sliders, as Arc does (bug-1769).
    func holdURLFieldAccessoriesForSiteControls(_ on: Bool) { topBar.accessoriesHeldBySiteControls = on }

    // The pointer over any part of the sidebar brings the URL field's buttons out, as in Arc (bug-942).
    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        for t in trackingAreas where t.owner === self && t.userInfo?["sidebarHover"] != nil { removeTrackingArea(t) }
        addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect], owner: self,
                                       userInfo: ["sidebarHover": true]))
    }
    override func mouseEntered(with event: NSEvent) {
        if event.trackingArea?.userInfo?["sidebarHover"] != nil { setPointerInSidebar(true) } else { super.mouseEntered(with: event) }
    }
    override func mouseExited(with event: NSEvent) {
        if event.trackingArea?.userInfo?["sidebarHover"] != nil { setPointerInSidebar(false) } else { super.mouseExited(with: event) }
    }
    /// The line above Today shows ↓ Clear on the same hover, in every list of this window but a Spaces card's (Arc).
    private func setPointerInSidebar(_ on: Bool) {
        pointerOver = on
        refreshHoverControls()
    }
    private var pointerOver = false
    /// The hover-only controls follow SidebarHover: the pointer over a docked sidebar, the whole time a floating one is
    /// out, which the pointer brought out from the window's edge (bug-1331).
    private func refreshHoverControls() {
        let shown = SidebarHover.controlsShown(pointerInSidebar: pointerOver, floating: floatingSidebarPanel != nil)
        topBar.sidebarHovered = shown
        ui.pointerInSidebar = shown
        SpaceListView.sidebarHoverChanged(for: ui)
    }
    // Into the floating panel or back into the window (⌘S, or the panel going in): no exit comes for the window the
    // sidebar left, so where the pointer is now decides, and a floating sidebar shows its controls at once (bug-1331).
    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        if let w = window {
            pointerOver = bounds.contains(convert(PointerHover.pointer(w), from: nil))
        } else {
            pointerOver = false
        }
        refreshHoverControls()
    }
    /// The URL field edited in place puts the address back (bug-344).
    func endAddressEditing() { topBar.endAddressEditing() }
    /// The URL field is being edited in place (bug-344).
    var isEditingAddress: Bool { topBar.isEditingAddress }
    private let pager: SpacePagerView
    private let player: NowPlayingTrayView
    private let bannerHost = UpdateBannerView()
    let dock: SidebarBottomBar
    /// The colours the header's ••• menu opens with (bug-822).
    /// The palette drawn now; a test reads it (bug-155).
    private(set) var palette: SpacePalette
    private var lastSpaceID: UUID?

    func followSharedFavoriteTint(from: Space, to: Space, palette: SpacePalette, target: SpacePalette,
                                  progress: Double, settleVelocity: Double?) {
        pager.followSharedFavoriteTint(from: from, to: to, palette: palette, target: target,
                                        progress: progress, settleVelocity: settleVelocity)
    }
    private var shownTheme: SpaceTheme?
    /// The player's colour setting and the glass it was drawn for (Ideas bug-366), to recolour it on a change.
    private var shownPlayerLook: (tint: NowPlayingTint, glass: Bool, reduceTransparency: Bool, active: Bool)?

    init(store: SidebarStore, ui: SidebarUIState, actions: SidebarActions, favicons: FaviconCache) {
        self.store = store
        self.ui = ui
        self.actions = actions
        self.favicons = favicons
        palette = ui.shownPalette(of: store.focusedSpace(window: ui.windowID))
        topBar = SidebarTopBarView(store: store, ui: ui, actions: actions)
        pager = SpacePagerView(store: store, ui: ui, actions: actions, favicons: favicons)
        player = NowPlayingTrayView(store: store, ui: ui, favicons: favicons)
        dock = SidebarBottomBar(store: store, ui: ui, actions: actions)
        super.init(frame: .zero)
        wantsLayer = true
        tabs.wantsLayer = true
        topBar.wantsLayer = true
        pager.wantsLayer = true
        for v in [topBar, pager, player, bannerHost, dock] as [NSView] { tabs.addSubview(v) }
        addSubview(tabs)
        player.onCountChange = { [weak self] in self?.needsLayout = true }
        observe()
    }



    required init?(coder: NSCoder) { fatalError() }

    override var isFlipped: Bool { true }

    private func observe() {
        var bannerHeight: CGFloat = 0
        let space = withObservationTracking {
            let space = store.focusedSpace(window: ui.windowID)
            // Settings ▸ Tabs ▸ Sidebar follows the page: the front page's colour (PageTint).
            _ = ui.pageTints
            _ = SystemAppearance.shared.isDark
            _ = store.settings.nowPlayingTint
            _ = store.settings.nowPlayingStyle
            _ = SidebarGlassSetting.shared.isOn
            _ = ReduceTransparency.shared.isOn
            _ = ui.windowActive
            bannerHeight = UpdateBannerView.preferredHeight
            return space
        } onChange: { [weak self] in
            Task { @MainActor in self?.observe() }
        }
        // Reduce transparency recolours the glass player at once, as it does the sidebar (Ady on Discord, 30 Nov 2026).
        // An inactive window's glass is flat, and the glass player with it (bug-2132).
        let playerLook = (tint: store.settings.nowPlayingTint, glass: SidebarGlassSetting.shared.isOn,
                          reduceTransparency: ReduceTransparency.shared.isOn,
                          active: !SidebarGlassSetting.shared.isOn || ui.windowActive)
        player.setStyle(store.settings.nowPlayingStyle)
        let changingSpace = lastSpaceID != nil && space.id != lastSpaceID
        let theme = ui.shownTheme(of: space)
        let paletteChanged = lastSpaceID == nil || theme.shown != shownTheme || changingSpace
            || shownPlayerLook.map { $0 != playerLook } ?? true
        shownTheme = theme.shown
        shownPlayerLook = playerLook
        if space.id != lastSpaceID {
            // A drag that hovered another space's icon carries the picks there; its end clears them.
            if lastSpaceID != nil, ui.draggingID == nil { ui.clearPicks() }
            lastSpaceID = space.id
        }
        let shownPalette = ui.shownPalette(of: space)
        if paletteChanged || palette.isDark != shownPalette.isDark {
            palette = shownPalette
            let colors = SidebarColors(palette)
            bannerHost.colors = colors
            let shown = theme.shown
            // Under the translucent sidebar the player is glass too, whatever its tint: the sidebar's own layers at
            // its bottom over a capture of what is behind the window (NowPlayingTint.glassOverlay). In the auto-hiding
            // sidebar's panel, the panel's own layers over its material instead (bug-1114).
            let bottom = SpaceBackground.stops(palette).last.map(\.color)
            func glass(floatingLift: Double?) -> (r: Double, g: Double, b: Double, a: Double)? {
                bottom.flatMap { c in
                    NowPlayingTint.glassOverlay(sidebarGlass: palette.glass, active: floatingLift != nil || playerLook.active,
                                                colour: (Double(c.redComponent), Double(c.greenComponent), Double(c.blueComponent)),
                                                // A page's colour fading into the glass is the glass's at the bottom (PageTint).
                                                colourAlpha: palette.glassFade ?? Double(c.alphaComponent), dark: palette.isDark,
                                                reduceTransparency: playerLook.reduceTransparency, floatingLift: floatingLift)
                }
            }
            // The theme observer can run before BrowserManager shows the committed Space's panes.
            // A card for one of those panes is about to fade: don't repaint it in the new palette.
            let returningPanes = changingSpace && player.shownCount > 0
                ? Set(store.visiblePaneTabIDs(in: space.id, window: ui.windowID)) : []
            player.setTheme(shown.accent ?? shown.colors.first, dark: palette.isDark, tint: playerLook.tint,
                            ground: NSColor(palette.playerGround), glass: glass(floatingLift: nil),
                            floatingGlass: glass(floatingLift: FloatingSidebarController.glassLift(dark: palette.isDark)),
                            glassActive: playerLook.active, retainingColorsFor: returningPanes)
        }
        self.bannerHeight = bannerHeight
        needsLayout = true
    }

    // MARK: Create a Space

    private var bannerHeight: CGFloat = 0

    override func hitTest(_ point: NSPoint) -> NSView? {
        super.hitTest(point)
    }

    override func layout() {
        super.layout()
        tabs.frame = bounds
        let b = bounds
        let th = topBar.preferredHeight
        topBar.frame = NSRect(x: 0, y: 0, width: b.width, height: th)
        let fits = topBar.searchX(width: b.width) != nil
        let corner = topBar.corner.button
        if fits, corner.superview !== topBar { topBar.addSubview(corner) }
        dock.topRight = fits ? nil : corner
        corner.active = fits ? ui.appActive : nil
        // Arc's list viewport ends 50 pt above the window bottom; the dock sits centred in that band.
        let dockH: CGFloat = 36
        dock.frame = NSRect(x: HashMetrics.rowInset, y: b.height - 6 - dockH, width: b.width - 2 * HashMetrics.rowInset, height: dockH)
        let bannerTop = b.height - 6 - dockH - 8 - bannerHeight
        bannerHost.frame = NSRect(x: 0, y: bannerTop, width: b.width, height: bannerHeight)
        // The player rests where the list ends and takes that room from it; opened, it grows over the list.
        player.frame = NSRect(x: 0, y: th, width: b.width, height: max(0, bannerTop - th))
        let listBottom = bannerTop - player.restHeight
        pager.frame = NSRect(x: 0, y: th, width: b.width, height: max(0, listBottom - th))
    }
}

/// A container that lays its subviews out from the top.
final class FlippedView: NSView {
    override var isFlipped: Bool { true }
}

// MARK: - Top bar

/// Row 1: traffic lights, the sidebar toggle right after them, nav buttons right-aligned. When
/// the toolbar is hidden the URL pill moves into the sidebar on a second row.
///
/// Toolbar hidden, measured on Arc 1.170 (window capture and AX tree, 26 Oct): toggle and
/// ← → ↻ are 32 pt buttons centred 1 pt above the traffic lights, the nav buttons 2 pt apart
/// and 6 pt from the sidebar edge, no ⌄ menu. The URL pill spans the sidebar 8 pt in from each
/// side, 36 pt tall, 2 pt under the title area, radius 10, the bare host in 13 pt at 12 pt in.
/// Its accessories (pinned extensions, copy link, site controls) show while the header is hovered.
/// Pins that would crowd the address out move to a grid over the favorites instead, as in Arc
/// 1.171 (PinnedExtensionGrid.fitsInURLField, FavoritesGridView; 4 Nov).
final class SidebarTopBarView: NSView {
    private let store: SidebarStore
    private let ui: SidebarUIState
    private let actions: SidebarActions
    private var colors = SidebarColors()
    private var compact = false
    /// ← → ↻ in the title row: the toolbar hidden and no split, whose panes have them in their bars (bug-1796).
    private var navRow = false
    /// Toolbar hidden and the sidebar under 214 pt: ← → ••• with no toggle (bug-287).
    private var narrow = false
    /// The sidebar is under 212 pt, whatever the header carries.
    private var narrowWidth = false
    private var toggleShown = true
    /// Which of ← → ↻ Settings ▸ Sidebar keeps.
    private var navShown = [true, true, true]
    private var morePanel: ListPopover?
    private var devNav = false
    private var fullscreen = false
    /// Search, or the button picked in its place. SidebarView puts it in this row, or in the dock where it doesn't fit.
    let corner: SidebarSlot
    private let lights = FullScreenLights()
    private var buttons: [String: SidebarGlyphButton] = [:]
    private var rowButtons: [SidebarGlyphButton] = []
    private var chevron: NSView?
    private let pill = SidebarURLPill()

    /// The URL field (screen rect), which Arc's address panel hangs from (bug-663); nil while it isn't shown.
    var addressFrameOnScreen: NSRect? {
        guard !pill.isHiddenOrHasHiddenAncestor, let window else { return nil }
        return window.convertToScreen(pill.convert(pill.bounds, to: nil))
    }


    /// Where the URL field's sliders button is or appears on hover (screen rect): its last
    /// accessory, 28 pt ending 5 pt in. nil while the field isn't shown (the toolbar has it).
    var siteControlsButtonFrameOnScreen: NSRect? {
        guard !pill.isHiddenOrHasHiddenAncestor, let window else { return nil }
        let f = window.convertToScreen(pill.convert(pill.bounds, to: nil))
        return NSRect(x: f.maxX - 5 - 28, y: f.minY + (f.height - 28) / 2, width: 28, height: 28)
    }
    private var hoverHeader = false { didSet { if hoverHeader != oldValue { refreshAccessoriesShown() } } }
    /// The field's buttons stay out while a permission prompt hangs from its sliders (bug-943), as Arc's do.
    var accessoriesHeld = false { didSet { if accessoriesHeld != oldValue { refreshAccessoriesShown() } } }
    var accessoriesHeldBySiteControls = false { didSet { if accessoriesHeldBySiteControls != oldValue { refreshAccessoriesShown() } } }
    /// The pointer anywhere over the sidebar: Arc shows the field's buttons then, not only over the field (bug-942).
    var sidebarHovered = false { didSet { if sidebarHovered != oldValue { refreshAccessoriesShown() } } }
    private func refreshAccessoriesShown() { pill.showAccessories = hoverHeader || accessoriesHeld || accessoriesHeldBySiteControls || sidebarHovered }

    private var lastReloadSymbol = ""
    private var reloadTracker = RefreshButton.Tracker()
    private var reloadRecheck: DispatchWorkItem?

    /// Updates the header again when ↻ is due to turn into ✕ (RefreshButton.stopDelay).
    private func recheckReload(after delay: TimeInterval?) {
        reloadRecheck?.cancel()
        reloadRecheck = nil
        guard let delay else { return }
        let work = DispatchWorkItem { [weak self] in
            guard let self else { return }
            self.reloadRecheck = nil
            self.sync()
        }
        reloadRecheck = work
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: work)
    }

    func endAddressEditing() { pill.endEditing(commit: false) }
    var isEditingAddress: Bool { !pill.isHidden && pill.isEditing }

    private let observation = ObservationGate()

    var preferredHeight: CGFloat { HashMetrics.titleAreaHeight + (compact ? 2 + pill.height + 8 : 0) }

    var translateFrameOnScreen: NSRect? {
        guard !pill.isHiddenOrHasHiddenAncestor, let window, let f = pill.translateFrame else { return nil }
        return window.convertToScreen(pill.convert(f, to: nil))
    }

    init(store: SidebarStore, ui: SidebarUIState, actions: SidebarActions) {
        self.store = store
        self.ui = ui
        self.actions = actions
        corner = SidebarSlot(.topRight, store: store, ui: ui, actions: actions)
        super.init(frame: .zero)
        pill.actions = actions
        pill.onCommit = { [weak actions] in actions?.commitAddress($0) }
        addSubview(pill)
        addSubview(lights)
        sync()
    }

    required init?(coder: NSCoder) { fatalError() }

    override var isFlipped: Bool { true }

    override func viewWillMove(toWindow newWindow: NSWindow?) {
        if newWindow !== window { corner.closeList() }
        super.viewWillMove(toWindow: newWindow)
    }

    // Moving between the window and the floating panel lays the header out again.
    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        needsLayout = true
    }

    private func sync() {
        observation.track({ apply() }) { [weak self] in self?.sync() }
    }

    private func button(_ key: String, symbol: String, help: String, size: CGFloat, height: CGFloat, iconSize: CGFloat,
                        weight: NSFont.Weight = .regular, active: Bool?, enabled: Bool = true, animated: Bool = false,
                        history: BackForwardMenu.Direction? = nil, action: @escaping () -> Void) -> SidebarGlyphButton {
        let b = buttons[key] ?? {
            let b = SidebarGlyphButton(symbol: symbol, size: size, height: height, iconSize: iconSize, weight: weight, help: help, colors: colors, action: action)
            b.hoverFade = .button
            roundSidebarButton(b.layer)
            buttons[key] = b
            addSubview(b)
            return b
        }()
        b.setSymbol(symbol, iconSize: iconSize, weight: weight, help: help, animated: animated)
        b.colors = colors
        b.active = active
        b.enabled = enabled
        b.action = action
        b.secondaryAction = history.map { direction in { [weak self] view in self?.actions.showBackForwardMenu(nil, direction, view) } }
        // Held, Back's arrow moves left and Forward's right, as Arc's (bug-1750).
        b.pressKind = history.map { $0 == .back ? .back : .forward } ?? .other
        return b
    }


    /// Arc's ← → and ↻ are the same size and weight in the header as in the toolbar (bug-1400), and smaller in the narrow
    /// header's 28 pt boxes, as Arc's are.
    private func navIconSize(narrow: Bool) -> CGFloat {
        CGFloat(narrow ? ToolbarComposition.narrowNavigationGlyphPointSize : ToolbarComposition.navigationGlyphPointSize)
    }
    /// ↻ a little smaller than ← → to match Arc's ring; ✕ as big as the arrows (bug-1733).
    private func reloadIconSize(_ glyph: RefreshButton.Glyph) -> CGFloat {
        glyph == .stop ? navIconSize(narrow: false) : CGFloat(ToolbarComposition.reloadGlyphPointSize)
    }
    private var navWeight: NSFont.Weight { ToolbarComposition.navigationGlyphWeight.nsWeight }
    private var toggleWeight: NSFont.Weight { ToolbarComposition.toggleGlyphWeight.nsWeight }
    /// The narrow header's arrows are semibold and its ••• bold.
    private var narrowNavWeight: NSFont.Weight { ToolbarComposition.narrowNavigationGlyphWeight.nsWeight }
    private var narrowMoreWeight: NSFont.Weight { ToolbarComposition.narrowMoreGlyphWeight.nsWeight }

    private func apply() {
        let wasCompact = compact, hadNav = (navRow, devNav)
        let wasHeight = preferredHeight
        compact = !store.settings.showToolbar
        colors = SidebarColors(ui.shownPalette(of: store.focusedSpace(window: ui.windowID)))
        let tab = store.selectedTab(window: ui.windowID)
        // Arc's developer title row, ← → ↻⌄, whether or not the toolbar is shown (bug-1544): the ⌄ is how a Developer
        // Mode site's refresh menu opens.
        let options = store.settings.sidebarButtons
        let developer = tab?.tab.map { store.settings.isDeveloperMode(url: $0.url) } ?? false
        devNav = developer && options.showsNavigation
        navShown = SidebarButtons.Fixed.navigation.map(options.shows)
        let splitShown = tab.map { store.paneTabIDs(for: $0.id).count > 1 } ?? false
        navRow = SidebarHeaderLayout.titleRowButtons(toolbarShown: !compact, splitShown: splitShown, developerMode: developer) == .navigation && options.showsNavigation
        let active = ui.appActive
        // A Peek in front takes the address row while the address is in the sidebar, as in Arc (bug-648).
        let peek = PeekAddress.sidebarShows(peek: ui.peekPage, showToolbar: store.settings.showToolbar)
        let canGoBack = peek?.canGoBack ?? ui.canGoBack, canGoForward = peek?.canGoForward ?? ui.canGoForward
        let ignoresCache = tab?.tab.map { store.settings.refreshesIgnoringCache(url: $0.url) } ?? false
        // Arc keeps ↻ for the first half second of a load, and never shows ✕ in Developer Mode or with Refresh (Ignore
        // Cache), whose double-headed ↻ spins at each end of the load instead (bug-1733).
        let refresh = reloadTracker.update(key: (tab?.id.uuidString ?? "") + (peek == nil ? "" : " peek"),
                                           isLoading: peek?.isLoading ?? ui.isLoading, ignoresCache: ignoresCache,
                                           developerMode: developer, now: Date())
        let reloadSymbol = SidebarSymbols.refresh(refresh.glyph)
        lastReloadSymbol = reloadSymbol
        recheckReload(after: refresh.recheck)
        fullscreen = ui.windowFullscreen
        // Arc 1.171: the header always carries the sidebar toggle; the toolbar has one only while the
        // sidebar is hidden (PaneToolbarView), so a floating sidebar shows both.
        let help = ui.showsSidebar(in: store) ? KeyBindingRegistry.help("Hide Sidebar", "toggleSidebar") : KeyBindingRegistry.help("Show Sidebar", "toggleSidebar")
        // Below 212 pt Arc's header goes narrow (bug-287): where it carries ← → ↻ (toolbar hidden, or
        // a Developer Mode page) the toggle goes and ← → ••• take its place, Reload and Toggle
        // Sidebar under the •••; with only the toggle, the toggle shrinks to 28 pt.
        narrowWidth = SidebarHeaderLayout.isNarrow(width: Double(bounds.width))
        narrow = (navRow || devNav) && narrowWidth
        if !narrow, let p = morePanel {
            // After this pass: closing it lays the header out again.
            DispatchQueue.main.async { p.dismiss() }
        }
        toggleShown = !narrow && options.shows(.sidebar)
        let toggle = !toggleShown ? nil : narrowWidth
            ? button("toggleS", symbol: store.settings.sidebarSide.toggleSymbol, help: help, size: 28, height: 28, iconSize: 13, weight: toggleWeight, active: active) { [weak self] in self?.actions.toggleSidebar() }
            : button("toggle", symbol: store.settings.sidebarSide.toggleSymbol, help: help, size: 32, height: 32, iconSize: 13, weight: toggleWeight, active: active) { [weak self] in self?.actions.toggleSidebar() }
        toggle?.tint = Self.toggleInk(dark: colors.isDark)
        var shown = [toggle].compactMap { $0 }
        let (backShown, forwardShown, reloadShown) = (navShown[0], navShown[1], navShown[2])
        if narrow {
            if backShown { shown.append(button("nback", symbol: "arrow.left", help: KeyBindingRegistry.help("Go Back", "goBack"), size: 28, height: 28, iconSize: navIconSize(narrow: true), weight: narrowNavWeight, active: active, enabled: canGoBack, history: .back) { [weak self] in self?.actions.goBack() }) }
            if forwardShown { shown.append(button("nforward", symbol: "arrow.right", help: KeyBindingRegistry.help("Go Forward", "goForward"), size: 28, height: 28, iconSize: navIconSize(narrow: true), weight: narrowNavWeight, active: active, enabled: canGoForward, history: .forward) { [weak self] in self?.actions.goForward() }) }
            // The ••• shrink with the arrows they sit beside, and stay heavier than them (bug-1400).
            shown.append(button("more", symbol: morePanel == nil ? "ellipsis" : "xmark", help: "More options", size: 28, height: 28,
                                iconSize: navIconSize(narrow: true), weight: narrowMoreWeight, active: active) { [weak self] in self?.toggleMorePanel() })
        } else if devNav {
            // Arc's boxes (bug-1730): ← → the toggle's 32 pt squares, ↻ the 19 pt half of a split button whose ⌄ is the other.
            let dev = SidebarHeaderLayout.developerButtons(width: Double(bounds.width)).map { CGFloat($0.width) }
            let h = CGFloat(SidebarHeaderLayout.developerButtonHeight)
            if backShown { shown.append(button("dback", symbol: "arrow.left", help: KeyBindingRegistry.help("Go Back", "goBack"), size: dev[0], height: h, iconSize: navIconSize(narrow: false), weight: navWeight, active: nil, enabled: canGoBack, history: .back) { [weak self] in self?.actions.goBack() }) }
            if forwardShown { shown.append(button("dforward", symbol: "arrow.right", help: KeyBindingRegistry.help("Go Forward", "goForward"), size: dev[1], height: h, iconSize: navIconSize(narrow: false), weight: navWeight, active: nil, enabled: canGoForward, history: .forward) { [weak self] in self?.actions.goForward() }) }
            if reloadShown { shown.append(button("dreload", symbol: reloadSymbol, help: KeyBindingRegistry.help("Refresh", "reload"), size: dev[2], height: h, iconSize: reloadIconSize(refresh.glyph), weight: navWeight, active: nil, animated: true) { [weak self] in self?.actions.reload() }) }
            if let spin = refresh.spin { buttons["dreload"]?.spin(spin) }
        } else if navRow {
            if backShown { shown.append(button("back", symbol: "arrow.left", help: KeyBindingRegistry.help("Go Back", "goBack"), size: 32, height: 32, iconSize: navIconSize(narrow: false), weight: navWeight, active: active, enabled: canGoBack, history: .back) { [weak self] in self?.actions.goBack() }) }
            if forwardShown { shown.append(button("forward", symbol: "arrow.right", help: KeyBindingRegistry.help("Go Forward", "goForward"), size: 32, height: 32, iconSize: navIconSize(narrow: false), weight: navWeight, active: active, enabled: canGoForward, history: .forward) { [weak self] in self?.actions.goForward() }) }
            if reloadShown { shown.append(button("reload", symbol: reloadSymbol, help: KeyBindingRegistry.help("Refresh", "reload"), size: 32, height: 32, iconSize: reloadIconSize(refresh.glyph), weight: navWeight, active: active, animated: true) { [weak self] in self?.actions.reload() }) }
            if let spin = refresh.spin { buttons["reload"]?.spin(spin) }
        }
        for (k, b) in buttons where !shown.contains(where: { $0 === b }) {
            b.removeFromSuperview()
            buttons[k] = nil
        }
        rowButtons = shown
        // In the dock it has its neighbours' tone.
        (corner.button.colors, corner.button.active) = (colors, corner.button.superview === self ? active : nil)
        lights.dark = colors.isDark
        lights.isHidden = !fullscreen || shellDrawsLights
        // The regular header's 32 pt buttons stand 2 pt apart, as in Arc; clicks reach across half of each gap (bug-818).
        // The narrow row's touch already, and so do a Developer Mode row's ↻ and ⌄ (bug-1730).
        for b in shown {
            let touching = narrow || (devNav && b === buttons["dreload"])
            b.hitOutset = touching ? 0 : CGFloat(SidebarHeaderLayout.hitOutset)
        }
        let showsChevron = devNav && !narrow && reloadShown
        if showsChevron, chevron == nil {
            let c = DevMenuChevron(actions: actions)
            addSubview(c)
            chevron = c
        } else if !showsChevron, let c = chevron {
            c.removeFromSuperview()
            chevron = nil
        }
        (chevron as? DevMenuChevron)?.tint = colors.textTertiary
        (chevron as? DevMenuChevron)?.hoverFill = colors.hoverFill
        let showsAddress = compact
        pill.isHidden = !showsAddress
        if !showsAddress { pill.endEditing(commit: false) }
        if showsAddress, let peek {
            // The Peek's page, with the tab's accessories acting on it, as in Arc (PeekAddress, bug-1891): its pins (the tab's
            // profile's, which the Peek's page is in), Copy Link and the Site Control Center.
            let host = IDNDisplay.host(URL(string: peek.url)?.host ?? "")
            let text = host.isEmpty ? SuggestionEngine.humanURL(peek.url) : host.replacingOccurrences(of: "www.", with: "")
            let ext = ExtensionStore.shared
            let profile = tab.map { store.profileDirectoryName(item: $0.id) }
                ?? store.profileDirectoryName(space: store.focusedSpaceID(window: ui.windowID))
            let incognito = tab.map { store.isIncognito(item: $0.id) } ?? store.isIncognito(space: store.focusedSpaceID(window: ui.windowID))
            let entries = ext.entries(inProfile: profile, incognito: incognito)
            let pinned = ext.pinnedIDs(inProfile: profile).compactMap { id in
                entries.first { $0.extensionID == id }.map {
                    (id, $0.name, ext.badged(ext.toolbarIcon(for: $0, profile: profile, tab: nil), ext.badge(for: $0, profile: profile, tab: nil),
                                             tint: colors.textSecondary))
                }
            }
            pill.pinsProfile = profile
            pill.show(text: text, url: peek.url, hasTab: !peek.url.isEmpty, colors: colors, active: active, pinned: pinned, tabID: peek.id,
                      editInPlace: store.settings.editAddressInPlace, peek: true)
            pill.onTranslate = {}
        } else if showsAddress {
            let url = tab?.tab?.url ?? ""
            // The host as people read it: Cyrillic, not Punycode (IDNDisplay, bug-1148).
            let host = IDNDisplay.host(URL(string: url)?.host ?? "")
            // With no tab the field reads its placeholder instead (SidebarAddressField).
            let text = host.isEmpty ? SuggestionEngine.humanURL(url) : host.replacingOccurrences(of: "www.", with: "")
            let ext = ExtensionStore.shared
            let profile = tab.map { store.profileDirectoryName(item: $0.id) }
                ?? store.profileDirectoryName(space: store.focusedSpaceID(window: ui.windowID))
            let incognito = tab.map { store.isIncognito(item: $0.id) } ?? store.isIncognito(space: store.focusedSpaceID(window: ui.windowID))
            let entries = ext.entries(inProfile: profile, incognito: incognito)
            let pinned = ext.pinnedIDs(inProfile: profile).compactMap { id in
                entries.first { $0.extensionID == id }.map {
                    (id, $0.name, ext.badged(ext.toolbarIcon(for: $0, profile: profile, tab: tab?.id),
                                             ext.badge(for: $0, profile: profile, tab: tab?.id), tint: colors.textSecondary))
                }
            }
            let popups = tab.map { ui.navState(for: $0.id).blockedPopups } ?? 0
            let line = popups > 0 ? BlockedPopups.buttonTitle(count: popups)
                : nil
            pill.pinsProfile = profile
            pill.show(text: text, url: url, hasTab: NativeAddress.hasAddress(tabURL: tab.map { _ in url }), colors: colors, active: active,
                      pinned: pinned,
                      translate: line,
                      reader: (tab.map { ui.navState(for: $0.id).reader } ?? .none).shown(store.settings.showReaderButton),
                      tabID: tab?.id,
                      // An empty split pane has no address: the bar's "Search or Enter URL…" fills it.
                      editInPlace: store.settings.editAddressInPlace && tab?.isEmptyTab != true,
                      // ⌃Space gave the field the keys: it reads its search placeholder (SidebarKeyRing, bug-1387).
                      searching: ui.keyRing != nil)
            let tabID = tab?.id
            pill.onTranslate = { [weak self] in
                guard let self, let tabID else { return }
                if popups > 0 { self.actions.showBlockedPopups(tabID, self.translateFrameOnScreen) }
            }
        }
        needsLayout = true
        if wasCompact != compact || wasHeight != preferredHeight || hadNav != (navRow, devNav) { superview?.superview?.needsLayout = true }
    }

    var sidebarToggleButton: SidebarGlyphButton? { toggleShown ? rowButtons.first : nil }

    /// Where the top right button stands in a row this wide, nil where it doesn't fit.
    func searchX(width: CGFloat) -> CGFloat? {
        SidebarHeaderLayout.searchX(width: Double(width), afterLights: Double(Self.afterLights), navigation: navRow, developer: devNav).map { CGFloat($0) }
    }

    /// In full screen too, where `lights` stand in for the window's.
    private static let afterLights = CGFloat(PaneBar.toggleCentre) - 16

    /// The sidebar button is where a page's bar has it with the sidebar hidden, so it can stand still through ⌘S.
    var toggleStandsStill: Bool { sidebarToggleButton.map { abs($0.frame.midX - CGFloat(PaneBar.toggleCentre)) < 0.5 } ?? false }
    /// The shell draws the button over the sliding card; the header's own is out of sight.
    var standInShowsToggle = false { didSet { if standInShowsToggle != oldValue { sidebarToggleButton?.alphaValue = standInShowsToggle ? 0 : 1 } } }

    /// The row's buttons fade before they reach the lights and the sidebar button, which stand still while the sidebar is
    /// `moved` from its docked place. A narrow sidebar has the top right one in its dock, with nothing in its way.
    func clearButtons(moved: CGFloat) {
        let still = PaneBar.toggleCentre + Double(SidebarSlideLead.toggleWidth) / 2
        // The sidebar button too, where it has no stand-in that stays.
        for b in rowButtons + [corner.button, chevron].compactMap({ $0 }) where !(standInShowsToggle && b === sidebarToggleButton) {
            b.alphaValue = b.superview !== self ? 1
                : CGFloat(SidebarMotion.headerButtonOpacity(rest: Double(b.frame.minX), moved: Double(moved), still: still))
        }
    }
    /// The shell draws the full-screen lights; a floating sidebar has its own.
    var shellDrawsLights = false { didSet { if shellDrawsLights != oldValue { lights.isHidden = !fullscreen || shellDrawsLights } } }
    var lightsDark: Bool { lights.dark }

    func makeStandInToggle() -> ToolbarGlyphButton? {
        let ink: NSColor = colors.isDark ? .white : .black
        let b = ToolbarGlyphButton()
        b.configure(symbol: store.settings.sidebarSide.toggleSymbol, image: nil, help: KeyBindingRegistry.help("Hide Sidebar", "toggleSidebar"), enabled: true, width: SidebarSlideLead.toggleWidth,
                    iconSize: 13, weight: toggleWeight, tint: Self.toggleInk(dark: colors.isDark), hover: ink.withAlphaComponent(0.1))
        b.iconRowHeight = 28
        b.action = { [weak self] in self?.actions.toggleSidebar() }
        return b
    }

    /// Dia draws it a step quieter than the button at the row’s other end.
    private static func toggleInk(dark: Bool) -> NSColor { NSColor(white: dark ? 1 : 0, alpha: 0.4) }

    func sidebarToggleFrame(_ toggle: SidebarGlyphButton) -> NSRect {
        let afterLights = Self.afterLights
        // Leave 2 pt before the navigation buttons when they are also in the header.
        let x = (navRow || devNav) && !narrow
            ? SidebarHeaderLayout.toggleX(width: Double(bounds.width), afterLights: afterLights, developer: devNav)
            : afterLights + (32 - toggle.size.width) / 2 // A narrow sidebar's 28 pt box, on the same centre (bug-2286).
        let size = toggle.size.width
        // On the lights' centre with the highlight of the page's bar: the button that stands there through ⌘S must not
        // differ from this one (bug-2287). ← → ↻ beside it leave no room for the wider highlight, and no bar has a button then.
        toggle.hoverFillFrame = navRow ? nil : NSRect(origin: .zero, size: toggle.size).insetBy(dx: (size - SidebarSlideLead.toggleWidth) / 2, dy: (size - 28) / 2)
        return NSRect(x: x, y: HashMetrics.titleRowCenter - size / 2, width: size, height: size)
    }

    override func layout() {
        super.layout()
        let w = bounds.width
        // A drag across 212 pt swaps the header's layout (bug-287).
        if SidebarHeaderLayout.isNarrow(width: Double(w)) != narrowWidth { apply() }
        // Row 1: 71 pt for the traffic lights, then the toggle. In fullscreen the lights are gone and
        // Arc draws it from 20 pt in (glyph 20–38.5 pt), in the floating panel too (bug-315); a windowed
        // floating panel draws stand-in lights.
        // It moves left to stay 2 pt clear of ← when the sidebar is just wide enough for both.
        // Every glyph in the row is centred on the lights, as in Arc (bug-876: Hash drew them 1 pt higher).
        let nav = toggleShown ? Array(rowButtons.dropFirst()) : rowButtons
        if let t = sidebarToggleButton, t.superview === self { t.frame = sidebarToggleFrame(t) }
        lights.setFrameOrigin(NSPoint(x: TrafficLightLayout.leading + 1, y: HashMetrics.titleRowCenter - lights.frame.height / 2))
        let inRow = corner.button.superview === self
        if let x = searchX(width: w), inRow {
            corner.button.frame = NSRect(x: x, y: HashMetrics.titleRowCenter - 16, width: 32, height: 32)
        }
        let shift = inRow && corner.isShown ? CGFloat(SidebarHeaderLayout.searchRoom) : 0
        // A narrow sidebar, docked or floating, sets ← → ••• 4 pt from the edge (bug-1400, bug-1472).
        if narrow {
            // ••• stays: it has Reload and the sidebar button.
            for (b, box) in zip(nav, SidebarHeaderLayout.navButtons(width: Double(w), shown: [navShown[0], navShown[1], true])) {
                b.frame = NSRect(x: box.x, y: HashMetrics.titleRowCenter - box.size / 2, width: box.size, height: box.size)
                b.glyphDrop = 0
            }
        }
        if compact {
            // ← → ↻ 2 pt apart (32 pt), 6 pt from the edge, centred on the same line.
            if navRow, !narrow {
                for (b, box) in zip(nav, SidebarHeaderLayout.navButtons(width: Double(w), shown: navShown)) {
                    b.frame = NSRect(x: CGFloat(box.x) - shift, y: HashMetrics.titleRowCenter - box.size / 2, width: box.size, height: box.size)
                    b.glyphDrop = 0
                }
            }
            pill.frame = NSRect(x: HashMetrics.rowInset, y: HashMetrics.titleAreaHeight + 2, width: w - 2 * HashMetrics.rowInset, height: pill.height)
        }
        if devNav, !narrow {
            // ← → ↻ ⌄ in Arc's boxes, all 32 pt tall, standing 1 pt above the lights with their glyphs on them (bug-1730).
            let boxes = SidebarHeaderLayout.developerButtons(width: Double(w), shown: navShown)
            let h = CGFloat(SidebarHeaderLayout.developerButtonHeight)
            let row = SidebarHeaderLayout.titleRowBox(centre: Double(HashMetrics.titleRowCenter), height: Double(h))
            let y = CGFloat(row.y), drop = CGFloat(row.glyphDrop)
            for (b, box) in zip(nav, boxes) {
                b.frame = NSRect(x: CGFloat(box.x) - shift, y: y, width: CGFloat(box.width), height: h)
                b.glyphDrop = drop
            }
            if let c = chevron as? DevMenuChevron, let box = boxes.last {
                c.frame = NSRect(x: CGFloat(box.x) - shift, y: y, width: CGFloat(box.width), height: h)
                c.glyphDrop = drop
            }
        }
    }

    /// The narrow header's ••• rows (HashCore's SidebarMoreMenu.rows): Reload and Toggle Sidebar with their shortcuts, and on
    /// a Developer Mode page Force Reload and Clear Cookies between them, as Arc's (bug-287, bug-1336).
    private func moreItems() -> [ListPopover.Row] {
        let keys = { (id: String) in KeyBindingRegistry.shared.action(id)?.primary?.display }
        let tab = store.selectedTab(window: ui.windowID)?.tab
        let developer = tab.map { store.settings.isDeveloperMode(url: $0.url) } ?? false
        return SidebarMoreMenu.rows(developerMode: developer).map { row in
            let symbol = switch row.action {
            case "hardReload": SidebarSymbols.ignoreCacheReload
            case "clearCookies": "arrow.triangle.2.circlepath"
            case "toggleSidebar": store.settings.sidebarSide.toggleSymbol
            default: "arrow.clockwise"
            }
            var out = ListPopover.Row(title: row.title, symbol: symbol, trailing: keys(row.action).map(ListPopover.Trailing.text) ?? .none)
            guard !row.needsTab || tab != nil else { return out }
            out.run = { [weak self] in
                switch row.action {
                case "reload": self?.actions.reload()
                case "toggleSidebar": self?.actions.toggleSidebar()
                default: self?.actions.performAction(row.action)
                }
                return false
            }
            return out
        }
    }

    /// The narrow header's ••• (Arc 1.17x, bug-287): its rows in a popover under the button, which shows ✕ while it's open.
    private func toggleMorePanel() {
        if let p = morePanel { p.dismiss(); return }
        guard !MenuPresses.shared.staysClosed("more"), let b = buttons["more"] else { return }
        let panel = ListPopover(kind: "more", anchor: b, side: .below, alignedRight: false, search: nil, width: ListPopover.Metrics.menuWidth) { [weak self] _ in
            self?.moreItems() ?? []
        } onClose: { [weak self] in
            self?.morePanel = nil
            self?.apply()
        }
        morePanel = panel
        panel.show()
        apply()
    }

    // A double click on the empty strip does the title bar's double-click action; a drag moves
    // the window (from the floating sidebar too, without tearing its panel off).
    override var mouseDownCanMoveWindow: Bool { false }
    private var press = WindowDragGesture(source: "sidebar top")
    override func mouseDown(with event: NSEvent) {
        if event.clickCount == 2, convert(event.locationInWindow, from: nil).y < HashMetrics.titleAreaHeight {
            _ = press.finish()
            actions.titleBarDoubleClick()
            return
        }
        press.begin(event)
    }
    override func mouseDragged(with event: NSEvent) { press.drag(event) }
    override func mouseUp(with event: NSEvent) { _ = press.finish() }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        // From the pointer, also when it is already inside (bug-1546).
        trackPointer()
    }
    override func mouseEntered(with event: NSEvent) { hoverHeader = true }
    override func mouseExited(with event: NSEvent) { hoverHeader = false }

    /// A right-click on the bar's empty part opens the open space's menu, as Arc's sidebar does (bug-942); its buttons
    /// and the URL field have their own.
    override func menu(for event: NSEvent) -> NSMenu? { spaceMenu() }

    func spaceMenu() -> NSMenu? {
        SpaceMenu.make(spaceID: store.focusedSpaceID(window: ui.windowID), store: store, ui: ui, actions: actions, anchor: self)
    }

}

/// The ⌄ after the developer-mode nav buttons: page actions in a menu. The other half of ↻'s split button, with the
/// same hover fill as the buttons beside it, kept while its menu is open (bug-1730).
private final class DevMenuChevron: NSView, PointerHovering {
    private let actions: SidebarActions
    private let image = NSImageView()
    var tint: NSColor = .tertiaryLabelColor { didSet { image.contentTintColor = tint } }
    var hoverFill: NSColor = .clear { didSet { if hoverFill != oldValue { refreshFill() } } }
    private var hovering = false { didSet { if hovering != oldValue { refreshFill(fading: true) } } }
    private var menuOpen = false { didSet { if menuOpen != oldValue { refreshFill() } } }

    init(actions: SidebarActions) {
        self.actions = actions
        super.init(frame: .zero)
        wantsLayer = true
        roundSidebarButton(layer)
        image.image = SidebarSymbols.image("chevron.down", size: 8, weight: .bold)
        image.imageScaling = .scaleNone
        image.autoresizingMask = [.width, .height]
        addSubview(image)
    }

    /// How far the glyph sits below the box's centre: Arc's title-row boxes stand 1 pt above the lights, their glyphs on
    /// them (bug-1730).
    var glyphDrop: CGFloat = 0 {
        didSet { if glyphDrop != oldValue { image.frame = bounds.offsetBy(dx: 0, dy: isFlipped ? glyphDrop : -glyphDrop) } }
    }

    private func refreshFill(fading: Bool = false) {
        let fill = (hovering || menuOpen ? hoverFill : .clear).cgColor
        SidebarHoverFade.fill(fill, on: layer, fade: fading && window != nil && !isHiddenOrHasHiddenAncestor ? .button : nil)
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        trackPointer()
    }
    override func mouseEntered(with event: NSEvent) { hovering = true }
    override func mouseExited(with event: NSEvent) { hovering = false }
    var pointerHovered: Bool { hovering }
    func pointerHoverChecked(_ inside: Bool) { if hovering != inside { hovering = inside } }

    required init?(coder: NSCoder) { fatalError() }

    override var mouseDownCanMoveWindow: Bool { false }
    /// In the title bar's band beside ← → ↻, as SidebarGlyphButton: a double click opens the menu, it doesn't zoom (bug-1671).
    @objc(_opaqueRectForWindowMoveWhenInTitlebar)
    func titlebarDragExclusion() -> NSRect { bounds }
    override func layout() {
        super.layout()
        image.frame = bounds
    }

    override func mouseDown(with event: NSEvent) {
        // The ⌄ is there only while the page's site is in Developer Mode. Reload or Refresh (Ignore Cache) picked here
        // sticks to the site, as in Arc (bug-942). The menu opens where the pointer pressed, as Arc's does (bug-1733).
        guard !MenuPresses.shared.staysClosed(MenuPresses.name(self)) else { return }
        menuOpen = true
        defer { menuOpen = false; recheckPointer() }
        ReloadMenu.make(actions, developerMode: true, ignoresCache: actions.refreshIgnoresCache(), choose: actions.setRefreshIgnoresCache)
            .toggle(from: self, at: menuPoint(click: convert(event.locationInWindow, from: nil)))
    }

    /// The menu's top left in this view's coordinates for a press at `click` (nil: one from Accessibility, with no pointer).
    func menuPoint(click: NSPoint?) -> NSPoint {
        let h = Double(bounds.height)
        let at = RefreshMenuChevron.menuOrigin(click: click.map { (Double($0.x), isFlipped ? Double($0.y) : h - Double($0.y)) }, height: h)
        return NSPoint(x: at.x, y: isFlipped ? at.y : h - at.y)
    }
}

/// Arc's menu (Reload ✓ ⌘R, Refresh (Ignore Cache) ⇧⌘R | Clear Cookies and Refresh) with Hash's developer
/// items under it (bug-89). Developer Mode's ⌄ after ↻ opens it, and so does a right-click on the toolbar's ↻.
/// Its rows are HashCore's ReloadMenuRows (bug-1733: Arc's rows only, no Clear Cache or Clear Site Data).
@MainActor
enum ReloadMenu {
    /// `choose`: Developer Mode's ⌄ (bug-942), where Reload and Refresh (Ignore Cache) also set how the site refreshes;
    /// the check marks the one it uses (`ignoresCache`).
    static func make(_ actions: SidebarActions, developerMode: Bool, ignoresCache: Bool = false, choose: ((Bool) -> Void)? = nil) -> NSMenu {
        let m = NSMenu()
        m.autoenablesItems = false
        for group in ReloadMenuRows.shown(developerMode: developerMode) {
            if m.numberOfItems > 0 { m.addItem(.separator()) }
            for id in group {
                let on: Bool? = id == "reload" ? !ignoresCache : id == "hardReload" && ignoresCache ? true : nil
                MenuItems.add(m, action: id, title: ReloadMenuRows.title(id), on: on) {
                    if let choose, id == "reload" || id == "hardReload" { choose(id == "hardReload") }
                    actions.performAction(id)
                }
            }
        }
        return m
    }
}

/// The URL pill on the sidebar's second row while the toolbar is hidden.
final class SidebarURLPill: NSView, NSTextFieldDelegate {
    var actions: SidebarActions?
    /// The Chromium profile folder its pinned extensions are listed for, for their menus' Unpin (bug-695).
    var pinsProfile = "Default"
    /// The pill's copy, Reader and Extensions glyphs take the navigation's weight (bug-1475).
    private var accessoryWeight: NSFont.Weight { ToolbarComposition.urlPillGlyphWeight.nsWeight }
    var showAccessories = false { didSet { if showAccessories != oldValue { refreshAccessories(animated: true) } } }
    private let label = NSTextField.sidebarLabel(size: 13)
    /// The magnifier before "Search..." while there's no page (bug-1400).
    private let glass = SidebarFieldGlass()
    /// Arc's red crossed-out lock in the magnifier's place: an http page off this Mac (bug-1737).
    private let lock = NSImageView()
    private var textLeading = CGFloat(SidebarAddressField.addressLeading)
    private let tip: ArcTooltipAnchorView
    private var accessories: [(item: ToolbarComposition.Item, view: NSView)] = []
    private let accessoryStrip = SidebarAddressAccessoryStrip()
    private var hovering = false { didSet { if hovering != oldValue { refreshFill(hoverChanged: true) } } }
    private var colors = SidebarColors()
    private var hasTab = false
    private var url = ""
    private var tabID: UUID?
    /// Settings ▸ Tabs "Edit the address in place" (bug-344): a click edits in place.
    private var editInPlace = false
    /// The address field while it is edited in place (bug-344), and the tab it edits.
    private var field: NSTextField?
    private(set) var editingTab: UUID?
    /// The window's field editor is shared: its colours go back when the edit ends (FieldEditorTint).
    private let editorTint = FieldEditorTint()
    private var resignObserver: NSObjectProtocol?
    /// Return in the field, with what was typed.
    var onCommit: (String) -> Void = { _ in }


    /// Arc's menu on the sidebar's URL field (bug-942): Copy URL, Share, Capture…, Capture Full Page, then Show as Toolbar.
    /// (Arc's last row, Enable Shared Quotes, is a feature Hash doesn't have.)
    override func menu(for event: NSEvent) -> NSMenu? { field == nil ? contextMenu() : nil }

    func contextMenu() -> NSMenu? {
        guard hasTab, let actions else { return nil }
        let m = NSMenu()
        m.autoenablesItems = false
        MenuItems.add(m, action: "copyURL", title: "Copy URL") { actions.performAction("copyURL") }
        if let link = SerializedURL.parse(url) {
            let share = NSSharingServicePicker(items: [link]).standardShareMenuItem
            share.title = "Share"
            m.addItem(share)
        }
        MenuItems.add(m, action: "capturePage", title: "Capture…") { actions.performAction("capturePage") }
        MenuItems.add(m, action: "captureFullPage", title: "Capture Full Page") { actions.performAction("captureFullPage") }
        m.addItem(.separator())
        MenuItems.add(m, action: "toggleToolbar", title: "Show as Toolbar") { actions.performAction("toggleToolbar") }
        return m
    }
    private var model: (pinned: [(String, String, NSImage?)], active: Bool)?
    /// The field shows a Peek's page (bug-648): its accessories act on that page (bug-1891).
    private var showsPeek = false

    /// Arc's 12 pt continuous corner on the field; Settings ▸ Design ▸ Sidebar ▸ Tab size ▸ Corners scales it (CornerRoundness).
    static let arcCorner: CGFloat = 12
    private static let accessoryCorner: CGFloat = 9
    private static let all = NSHashTable<SidebarURLPill>.weakObjects()

    /// Corners changed in Settings: every field takes the new corner at its next layout.
    static func densityChanged() {
        for p in all.allObjects { p.needsLayout = true }
    }

    override init(frame: NSRect) {
        tip = ArcTooltipAnchorView(frame: .zero)
        super.init(frame: frame)
        Self.all.add(self)
        wantsLayer = true
        layer?.cornerRadius = Self.arcCorner
        layer?.cornerCurve = .continuous
        // Arc shows an address's start and fades it out before the buttons, no "…" (bug-1489, SidebarAddressField.fade).
        label.lineBreakMode = .byClipping
        addSubview(label)
        glass.isHidden = true
        layer?.addSublayer(glass)
        lock.isHidden = true
        lock.image = SidebarSymbols.image(SidebarAddressField.lockSymbol, size: CGFloat(SidebarAddressField.lockPointSize), weight: .semibold)
        lock.contentTintColor = NSColor(DeveloperBarAddress.insecureRed)
        lock.setAccessibilityLabel("Not Secure")
        addSubview(lock)
        translateLine.isHidden = true
        tip.followsCursor = true
        tip.autoresizingMask = [.width, .height]
        addSubview(tip)
        addSubview(translateLine)
        accessoryStrip.wantsLayer = true
        accessoryStrip.layer?.opacity = 0
        addSubview(accessoryStrip)
    }

    required init?(coder: NSCoder) { fatalError() }

    override var isFlipped: Bool { true }
    override var mouseDownCanMoveWindow: Bool { false }

    /// Arc's "Translation Available" under the address (bug-310), "Translated" once translated (bug-942): a
    /// second line in the field at the address's left edge, opening the translate popover. The field stays
    /// 36 pt tall; the address moves up and dims (HashCore's PopupURLLine, from bug-942's screenshots).
    private let translateLine = TranslateLineButton()
    var onTranslate: () -> Void = {}
    var translateFrame: NSRect? { translateLine.isHidden ? nil : translateLine.frame }
    var height: CGFloat { CGFloat(PopupURLLine.fieldHeight) }

    func show(text: String, url: String, hasTab: Bool, colors: SidebarColors, active: Bool,
              pinned: [(String, String, NSImage?)], translate: String? = nil,
              reader: ToolbarComposition.ReaderButton = .none,
              tabID: UUID? = nil, editInPlace: Bool = false, peek: Bool = false, searching: Bool = false) {
        // Another tab, or the option turned off, ends the edit; the same tab loading keeps it. A Peek
        // passes its own id, so the field going over to it, or back to the tab, ends an edit too (bug-648).
        if field != nil, tabID != editingTab || !editInPlace { endEditing(commit: false) }
        self.editInPlace = editInPlace
        showsPeek = peek
        self.url = url
        self.tabID = tabID
        field?.textColor = colors.textPrimary
        self.reader = reader
        translateLine.isHidden = translate == nil
        translateLine.title = translate ?? ""
        translateLine.ink = colors.textPrimary.withAlphaComponent(CGFloat(PopupURLLine.lineInk))
        translateLine.action = { [weak self] in self?.onTranslate() }
        self.colors = colors
        self.hasTab = hasTab
        tip.text = url
        let reads = SidebarAddressField.reads(address: text, hasPage: hasTab, searching: searching, url: url)
        // Arc slides the text across when the magnifier comes or goes (bug-1492); only a field on screen does.
        let wasGlass = !glass.isHidden
        let slide = window == nil || isHiddenOrHasHiddenAncestor || field != nil ? nil
            : SidebarAddressField.slide(from: shownReads, to: reads,
                                        reduceMotion: ReduceMotion.isOn)
        shownReads = reads
        label.stringValue = reads.text
        label.font = .systemFont(ofSize: 13, weight: reads.textIsMedium ? .medium : .regular)
        textLeading = CGFloat(reads.textLeading)
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        glass.isHidden = !reads.showsGlass
        lock.isHidden = !reads.showsInsecureLock
        effectiveAppearance.performAsCurrentDrawingAppearance { glass.strokeColor = colors.textTertiary.cgColor }
        CATransaction.commit()
        let tone = SidebarTones.addressPlaceholder(dark: colors.isDark)
        let placeholder = (tone.white ? NSColor.white : NSColor.black).withAlphaComponent(tone.alpha)
        // A page's address is dim on a dark space, as Arc's (bug-1397); with the translate line it takes the field's
        // secondary ink (Arc, bug-942).
        let address = SidebarTones.address(dark: colors.isDark).map { (($0.white ? NSColor.white : NSColor.black)).withAlphaComponent($0.alpha) }
        label.textColor = !hasTab || searching ? placeholder : translate != nil && PopupURLLine.addressIsSecondary ? colors.textSecondary : address ?? colors.textPrimary
        model = (pinned, active)
        refreshAccessories(animated: false)
        refreshFill()
        needsLayout = true
        if let slide { slideText(from: CGFloat(slide), glassLeaves: wasGlass && glass.isHidden) }
    }

    /// What the field read last, for the slide to the next (bug-1492).
    private var shownReads: SidebarAddressField?
    /// Slides still running: the field clips to its rounded edge while one does, as Arc's.
    private var slidesRunning = 0

    /// The text (and an arriving magnifier) start `dx` from home and slide back, ease-out (bug-1492). A leaving
    /// magnifier slides out the same way on a stand-in of its own, so a refresh mid-slide can't cut it short.
    private func slideText(from dx: CGFloat, glassLeaves: Bool) {
        layoutSubtreeIfNeeded()
        guard let pillLayer = layer, let labelLayer = label.layer else { return }
        let duration = SidebarAddressField.slideDuration
        func slide(_ l: CALayer, from: CGFloat, to: CGFloat) {
            let a = CABasicAnimation(keyPath: "transform.translation.x")
            a.fromValue = from
            a.toValue = to
            a.isAdditive = true
            a.duration = duration
            a.timingFunction = CAMediaTimingFunction(name: .easeOut)
            a.fillMode = .both
            l.add(a, forKey: "slide1492")
        }
        slidesRunning += 1
        // The field clips to its own rounded edge with a mask, not masksToBounds: once masksToBounds has been on and off,
        // AppKit draws the field's rounded fill without antialiasing (jagged corners in the url-pill snapshot, 12 Dec).
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        let clip = CALayer()
        clip.frame = pillLayer.bounds
        clip.cornerRadius = pillLayer.cornerRadius
        clip.cornerCurve = pillLayer.cornerCurve
        clip.backgroundColor = NSColor.black.cgColor
        pillLayer.mask = clip
        CATransaction.commit()
        CATransaction.begin()
        CATransaction.setCompletionBlock { [weak self] in
            guard let self else { return }
            self.slidesRunning -= 1
            if self.slidesRunning == 0 { self.layer?.mask = nil }
        }
        slide(labelLayer, from: dx, to: 0)
        if !glass.isHidden { slide(glass, from: dx, to: 0) }
        if glassLeaves {
            let ghost = SidebarFieldGlass()
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            ghost.frame = glass.frame
            ghost.contentsScale = glass.contentsScale
            ghost.strokeColor = glass.strokeColor
            pillLayer.addSublayer(ghost)
            CATransaction.commit()
            CATransaction.begin()
            CATransaction.setCompletionBlock { ghost.removeFromSuperlayer() }
            let a = CABasicAnimation(keyPath: "transform.translation.x")
            a.fromValue = 0
            a.toValue = -dx
            a.duration = duration
            a.timingFunction = CAMediaTimingFunction(name: .easeOut)
            a.fillMode = .forwards
            a.isRemovedOnCompletion = false
            ghost.add(a, forKey: "slide1492")
            CATransaction.commit()
        }
        CATransaction.commit()
    }

    private func refreshFill(hoverChanged: Bool = false) {
        let highlighted = hovering || field != nil
        let fade: SidebarHoverFade? = hoverChanged && window != nil ? .field : nil
        SidebarHoverFade.fill((highlighted ? colors.pillHoverFill : colors.pillFill).cgColor, on: layer, fade: fade)
    }

    /// Whether the pins go in this field (else in the grid over the favorites), for its width.
    private var pinsInField = true
    /// A WebKit page's service: the pins dim and say why.
    /// Reader's button (bug-1202): the page has an article, or Reader shows.
    private var reader = ToolbarComposition.ReaderButton.none

    /// Arc's URL-bar accessories (ToolbarComposition.urlFieldAccessories): pinned extensions
    /// (while they leave the address room), Copy Link, then the Site Control Center's sliders,
    /// which show with no extension installed too (bug-226).
    private func refreshAccessories(animated: Bool) {
        guard showAccessories, hasTab, field == nil, let m = model, let actions else {
            showAccessoryStrip(false, animated: animated)
            return
        }
        pinsInField = PinnedExtensionGrid.fitsInURLField(count: m.pinned.count, fieldWidth: bounds.width)
        let icons = Dictionary(m.pinned.map { ($0.0, $0.2) }, uniquingKeysWith: { a, _ in a })
        let items = ToolbarComposition.urlFieldAccessories(pinnedExtensions: m.pinned.map(\.0), fieldWidth: bounds.width, reader: reader)
        let previous = accessories
        // Reader and Site Control Center refresh the header from their actions. Keep the buttons attached
        // so their hover fill and release animation survive the refresh.
        accessories = (showsPeek ? PeekAddress.fieldAccessories(items) : items).compactMap { item in
            let existing = previous.first { old in
                if case .reader = item, case .reader = old.item { return true }
                return old.item == item
            }?.view
            let view: NSView
            switch item {
            case .pinnedExtension(let id):
                let b = existing as? ToolbarGlyphButton ?? ToolbarGlyphButton()
                // Arc's pinned extension buttons have no tooltip (bug-106), unless they can't run here.
                b.configure(symbol: nil, image: icons[id] ?? nil, help: "", label: ExtensionStore.shared.entries.first { $0.extensionID == id }?.name,
                            enabled: true, width: 28, iconSize: 16, tint: colors.textSecondary)
                b.action = { actions.runExtension(id) }
                b.menuProvider = { [weak self] in
                    ExtensionStore.shared.entries.first { $0.extensionID == id }.map {
                        ExtensionsMenu.actionMenu(for: $0, profile: self?.pinsProfile ?? "Default", open: { actions.openURL($0) })
                    }
                }
                view = b
            case .copyURL:
                let copy = glyphAccessory(existing, symbol: "link", size: 14, help: KeyBindingRegistry.help("Copy URL", "copyURL"))
                // Arc confirms a click here in place as well as with the toast; ⇧⌘C only toasts (bug-361).
                copy.action = { [weak copy] in
                    actions.performAction("copyURL")
                    copy?.playCopyCheck(glyphSize: 14)
                }
                copy.active = m.active
                view = copy
            case .reader(let open):
                let tab = tabID
                let r = glyphAccessory(existing, symbol: open ? "doc.plaintext.fill" : "doc.plaintext", size: 14,
                                       help: open ? KeyBindingRegistry.help("Hide Reader", "readerMode") : KeyBindingRegistry.help("Show Reader", "readerMode"))
                r.action = { actions.toggleReader(tab) }
                r.active = m.active
                view = r
            case .extensions:
                let e = glyphAccessory(existing, symbol: SidebarSymbols.siteControls,
                                       size: CGFloat(SiteControlsGlyph.box), help: "Site Control Center")
                e.action = { actions.showExtensionsMenu() }
                e.active = m.active
                view = e
            default:
                return nil
            }
            return (item, view)
        }
        for (_, view) in previous where !accessories.contains(where: { $0.view === view }) { view.removeFromSuperview() }
        for (_, view) in accessories where view.superview == nil { accessoryStrip.addSubview(view) }
        needsLayout = true
        showAccessoryStrip(true, animated: animated)
    }

    private func glyphAccessory(_ existing: NSView?, symbol: String, size: CGFloat, help: String) -> SidebarGlyphButton {
        if let button = existing as? SidebarGlyphButton {
            button.colors = colors
            // A refresh should also leave the copy confirmation's in-flight symbol alone.
            if !button.showsSymbol(symbol) { button.setSymbol(symbol, iconSize: size, weight: accessoryWeight, help: help) }
            else { button.setHelp(help) }
            return button
        }
        let button = SidebarGlyphButton(symbol: symbol, size: 28, height: 28, iconSize: size, weight: accessoryWeight,
                                        help: help, colors: colors, hoverFade: .button) {}
        return button
    }

    private func removeAccessories() {
        accessories.forEach { $0.view.removeFromSuperview() }
        accessories.removeAll()
        needsLayout = true
    }

    private func showAccessoryStrip(_ on: Bool, animated: Bool) {
        accessoryStrip.takesPointer = on
        guard let layer = accessoryStrip.layer else {
            if !on { removeAccessories() }
            return
        }
        let target: Float = on ? 1 : 0
        // A model refresh while it appears leaves the fade on the strip in place, and one while it leaves too: Arc's buttons
        // fade out over the address and only then does its mask come off (bug-1748). The header's update runs on any change
        // it watches, and one as the pointer left cut the buttons and the mask away in the same frame.
        if layer.opacity == target && (on || animated || layer.animation(forKey: SidebarHoverFade.key) != nil) { return }
        let shown = layer.presentation()?.opacity ?? layer.opacity
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        layer.removeAnimation(forKey: SidebarHoverFade.key)
        layer.opacity = target
        if animated, window != nil, !ReduceMotion.isOn, shown != target {
            if !on {
                CATransaction.setCompletionBlock { [weak self, weak layer] in
                    MainActor.assumeIsolated {
                        // A return to the sidebar may have reversed the fade.
                        if let layer, layer.opacity == 0, layer.animation(forKey: SidebarHoverFade.key) == nil {
                            self?.removeAccessories()
                        }
                    }
                }
            }
            layer.add(SidebarHoverFade.field.animation("opacity", from: shown, to: target), forKey: SidebarHoverFade.key)
        } else if !on {
            removeAccessories()
        }
        CATransaction.commit()
    }

    /// The accessories' hover fill is the sidebar's, not the toolbar's.
    override func layout() {
        super.layout()
        let corner = HashMetrics.roundness.radius(arc: Self.arcCorner, side: bounds.height)
        if layer?.cornerRadius != corner {
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            layer?.cornerRadius = corner
            CATransaction.commit()
        }
        if let m = model, showAccessories, PinnedExtensionGrid.fitsInURLField(count: m.pinned.count, fieldWidth: bounds.width) != pinsInField {
            refreshAccessories(animated: false)
        }
        let h = bounds.height
        accessoryStrip.frame = bounds
        // Arc 1.171 (4 Nov): one every 28 pt, the last centred 19 pt in from the end.
        var right = bounds.width - 5
        for (_, v) in accessories.reversed() {
            right -= 28
            v.frame = NSRect(x: right, y: (h - 28) / 2, width: 28, height: 28)
            if let button = v as? ToolbarGlyphButton {
                button.cornerRadius = Self.accessoryCorner
            } else {
                v.layer?.cornerRadius = Self.accessoryCorner
            }
        }
        let x = textLeading
        let box = CGFloat(SidebarAddressField.glassBox), centre = CGFloat(SidebarAddressField.glassCentre)
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        glass.frame = backingAlignedRect(NSRect(x: centre - box / 2, y: (h - box) / 2, width: box, height: box), options: .alignAllEdgesNearest)
        glass.contentsScale = window?.backingScaleFactor ?? 2
        CATransaction.commit()
        let lh = label.intrinsicContentSize.height
        let labelY = translateLine.isHidden ? (h - lh) / 2 : CGFloat(PopupURLLine.addressBaseline) - label.firstBaselineOffsetFromTop
        label.frame = NSRect(x: x - SidebarText.inset, y: labelY, width: max(0, right - x) + 2 * SidebarText.inset, height: lh)
        // The lock's middle where the magnifier's is, on the address's line (bug-1737).
        let ls = lock.image?.size ?? .zero
        lock.frame = backingAlignedRect(NSRect(x: centre - ls.width / 2, y: label.frame.midY - ls.height / 2, width: ls.width, height: ls.height),
                                        options: .alignAllEdgesNearest)
        refreshFade(room: max(0, right - x))
        tip.frame = NSRect(x: 0, y: 0, width: right, height: h)
        field?.frame = label.frame
        if !translateLine.isHidden {
            let tw = min(translateLine.fittingWidth, max(0, right - x))
            translateLine.frame = NSRect(x: x, y: CGFloat(PopupURLLine.lineBaseline) - translateLine.baselineFromTop, width: tw, height: 17)
        }
    }

    /// The fade over the end of an address too long for the field, from the text's left edge (bug-1489).
    private(set) var shownFade: ClosedRange<Double>?
    private let fadeMask = CAGradientLayer()

    private func refreshFade(room: CGFloat) {
        let drawn = (label.stringValue as NSString).size(withAttributes: [.font: label.font ?? .systemFont(ofSize: 13)]).width
        shownFade = SidebarAddressField.fade(textWidth: Double(drawn), room: Double(room))
        guard let fade = shownFade, label.bounds.width > 0 else { label.layer?.mask = nil; return }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        fadeMask.frame = label.bounds
        fadeMask.startPoint = CGPoint(x: 0, y: 0.5)
        fadeMask.endPoint = CGPoint(x: 1, y: 0.5)
        let w = label.bounds.width, inset = SidebarText.inset
        fadeMask.colors = [NSColor.black.cgColor, NSColor.black.cgColor, NSColor.clear.cgColor, NSColor.clear.cgColor]
        fadeMask.locations = [0, NSNumber(value: Double((inset + CGFloat(fade.lowerBound)) / w)),
                              NSNumber(value: Double((inset + CGFloat(fade.upperBound)) / w)), 1]
        label.layer?.mask = fadeMask
        CATransaction.commit()
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        // From the pointer, also when it is already inside (bug-1546).
        trackPointer()
    }
    override func mouseEntered(with event: NSEvent) { hovering = true }
    override func mouseExited(with event: NSEvent) { hovering = false }
    override func mouseDown(with event: NSEvent) {}
    override func mouseUp(with event: NSEvent) {
        let p = convert(event.locationInWindow, from: nil)
        guard bounds.contains(p), !onLock(p) else { return }
        click()
    }

    /// A click before the address with the lock shown does nothing, as in Arc (bug-1737).
    private func onLock(_ p: NSPoint) -> Bool { !lock.isHidden && field == nil && p.x < textLeading - SidebarText.inset }

    /// Arc opens the command bar; with bug-344's option the address is edited where it is.
    func click() {
        switch SidebarAddressEdit.click(editInPlace: editInPlace, hasTab: hasTab) {
        case .editInPlace: beginEditing()
        case .commandBarEditURL: actions?.openAddressPanel(.editURL)
        case .commandBarNewTab: actions?.openAddressPanel(.newTab)
        }
    }

    var isEditing: Bool { field != nil }

    /// The full URL becomes editable where the host is drawn, all of it selected, as the
    /// developer bar's address does (ToolbarURLButton.beginEditing). The buttons step aside.
    func beginEditing() {
        guard field == nil, let window else { return }
        // Edited as read: a Cyrillic host in Cyrillic (bug-1148). Chromium encodes it again when it goes.
        let f = NSTextField(string: IDNDisplay.url(url))
        f.isBordered = false
        f.drawsBackground = false
        f.focusRingType = .none
        f.font = label.font
        f.textColor = colors.textPrimary
        f.cell?.isScrollable = true
        f.cell?.wraps = false
        f.delegate = self
        f.setAccessibilityLabel("Address")
        field = f
        editingTab = tabID
        label.isHidden = true
        tip.isHidden = true
        refreshAccessories(animated: false)
        refreshFill()
        layoutSubtreeIfNeeded()
        f.frame = label.frame
        addSubview(f)
        window.makeKey()
        window.makeFirstResponder(f)
        editorTint.apply(to: f, selection: [.backgroundColor: colors.textPrimary.withAlphaComponent(0.2), .foregroundColor: colors.textPrimary],
                         caret: colors.textPrimary)
        f.currentEditor()?.selectAll(nil)
        // A click into the page (its own window) ends the edit, like a click elsewhere in the sidebar.
        resignObserver = NotificationCenter.default.addObserver(forName: NSWindow.didResignKeyNotification, object: window, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.endEditing(commit: false) }
        }
    }

    /// Return loads what was typed; Escape, or anything else that ends the edit, puts the address back.
    func endEditing(commit: Bool) {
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
        refreshAccessories(animated: false)
        refreshFill()
        if commit { onCommit(text) }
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

    func controlTextDidEndEditing(_ obj: Notification) { endEditing(commit: false) }
}

/// The accessories can still be fading out after the address stops offering their actions.
private final class SidebarAddressAccessoryStrip: NSView {
    var takesPointer = false
    override var isFlipped: Bool { true }

    override func didAddSubview(_ subview: NSView) {
        super.didAddSubview(subview)
        (subview as? SidebarGlyphButton)?.scalesOnPress = true
        (subview as? ToolbarGlyphButton)?.scalesOnPress = true
    }

    override func hitTest(_ point: NSPoint) -> NSView? {
        guard takesPointer, let hit = super.hitTest(point), hit !== self else { return nil }
        return hit
    }
}

/// The URL field's magnifier (bug-1400): Arc's short-handled magnifier (SidebarAddressField), stroked in the field's
/// tertiary ink. A layer, not a view, so a click on it is a click on the field.
private final class SidebarFieldGlass: CAShapeLayer {
    override init() {
        super.init()
        // SidebarAddressField measures from the top left, as the pill's flipped layer does.
        let side = CGFloat(SidebarAddressField.glassBox)
        path = ArcGlassImage.path(side: side)
        fillColor = nil
        lineWidth = ArcGlassImage.stroke(side: side)
        lineCap = .round
    }

    override init(layer: Any) { super.init(layer: layer) }

    required init?(coder: NSCoder) { fatalError() }
}

/// The URL field's "Translation Available" line (bug-310): plain text, Arc's 80 % ink, underlined while
/// the pointer is on it (bug-942's screenshots), that opens Arc's translate popover. Arc's AX frame is
/// 122 × 17 pt, the width of the title in 12 pt.
final class TranslateLineButton: NSView {
    var action: () -> Void = {}
    private let label = NSTextField.sidebarLabel(size: 12)
    var ink = NSColor.labelColor { didSet { refresh() } }
    private var hovering = false { didSet { refresh() } }
    private var text = ""
    var title: String {
        get { text }
        set {
            text = newValue
            setAccessibilityLabel(newValue)
            refresh()
            needsLayout = true
        }
    }
    /// The text's baseline from the button's top.
    var baselineFromTop: CGFloat {
        let h = label.intrinsicContentSize.height
        return (17 - h) / 2 + label.firstBaselineOffsetFromTop
    }
    /// The title's own width (Arc's button is as wide as its text).
    var fittingWidth: CGFloat {
        ceil((text as NSString).size(withAttributes: [.font: label.font ?? .systemFont(ofSize: 12)]).width) + 1
    }

    override init(frame: NSRect) {
        super.init(frame: frame)
        label.lineBreakMode = .byTruncatingTail
        addSubview(label)
        setAccessibilityElement(true)
        setAccessibilityRole(.button)
        refresh()
    }

    required init?(coder: NSCoder) { fatalError() }

    override var isFlipped: Bool { true }
    override var mouseDownCanMoveWindow: Bool { false }

    private func refresh() {
        let paragraph = NSMutableParagraphStyle()
        paragraph.lineBreakMode = .byTruncatingTail
        var attributes: [NSAttributedString.Key: Any] = [.font: label.font ?? NSFont.systemFont(ofSize: 12), .foregroundColor: ink,
                                                         .paragraphStyle: paragraph]
        if PopupURLLine.underlined(hovering: hovering) { attributes[.underlineStyle] = NSUnderlineStyle.single.rawValue }
        label.attributedStringValue = NSAttributedString(string: text, attributes: attributes)
    }

    override func layout() {
        super.layout()
        let h = label.intrinsicContentSize.height
        label.frame = NSRect(x: -SidebarText.inset, y: (bounds.height - h) / 2, width: bounds.width + 2 * SidebarText.inset, height: h)
    }

    override func accessibilityPerformPress() -> Bool { action(); return true }
    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        // From the pointer, also when it is already inside (bug-1546).
        trackPointer()
    }
    override func mouseEntered(with event: NSEvent) { hovering = true }
    override func mouseExited(with event: NSEvent) { hovering = false }
    override func mouseDown(with event: NSEvent) {}
    override func mouseUp(with event: NSEvent) {
        if bounds.contains(convert(event.locationInWindow, from: nil)) { action() }
    }
}

/// An ArcMenu's colours from HashCore's tones (the + menu, the ••• menu, Back and Forward's history; bug-822).
extension SidebarURLPill: PointerHovering {
    var pointerHovered: Bool { hovering }
    func pointerHoverChecked(_ inside: Bool) {
        guard hovering != inside else { return }
        hovering = inside
    }
}

extension SidebarTopBarView: PointerHovering {
    var pointerHovered: Bool { hoverHeader }
    func pointerHoverChecked(_ inside: Bool) {
        guard hoverHeader != inside else { return }
        hoverHeader = inside
    }
}

extension TranslateLineButton: PointerHovering {
    var pointerHovered: Bool { hovering }
    func pointerHoverChecked(_ inside: Bool) {
        guard hovering != inside else { return }
        hovering = inside
    }
}
