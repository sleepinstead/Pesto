import AppKit
import PestoEngine
import ObjectiveC
import QuickLookThumbnailing
import SwiftUI
import UniformTypeIdentifiers

/// Observation: what the window follows in the store, refresh(), which brings the window up to date, and the test hooks
/// tests drive the sidebar with (testTabMenu, testDropLink, ...).
/// Split from MainWindowController.swift so that an edit compiles this part, not all of it (docs/development.md).
extension MainWindowController {
    // MARK: Observation

    func observeStore() {
        guard !isTornDown else { return }
        withObservationTracking {
            _ = store.revision
            _ = store.prefs
            _ = store.settings
            _ = store.spaces
            _ = SystemAppearance.shared.isDark
            _ = PowerSource.shared.onBattery
            _ = PowerSource.shared.lowBattery
        } onChange: { [weak self] in
            Task { @MainActor in
                self?.refresh()
                self?.observeStore()
            }
        }
    }

    /// Advanced ▸ Power saving mode: a see-through window without the system shadow, always, on battery (bug-1068) or on a
    /// battery at 20% or lower (bug-1483).
    /// See-through is the window's own opacity, which also follows the window going inactive (ShellView.onOpacityChange).
    /// A see-through window's shadow is drawn once under it (DrawnWindowShadow) instead of by macOS, which redraws it on
    /// every change on screen; during a live resize and in full screen it is the system's, which follows every frame.
    func refreshShadow() {
        guard let w = window else { return }
        let saving = store.settings.powerSaving.isActive(onBattery: PowerSource.shared.onBattery,
                                                         batteryLevel: PowerSource.shared.batteryLevel)
        let kind = WindowShadow.kind(seeThrough: !w.isOpaque, powerSaving: saving,
                                     fullScreen: w.styleMask.contains(.fullScreen) || fullScreenTransitioning, liveResize: w.inLiveResize,
                                     macOSMajor: DrawnWindowShadow.macOSMajor)
        // A closed window's children are gone (teardown); a late call doesn't hang a shadow on it again.
        if isTornDown { drawnShadow?.hide(); return }
        // The new shadow goes on before the old one comes off, so no frame shows the window without one.
        if kind == .system, !w.hasShadow { w.hasShadow = true }
        if kind == .drawn {
            let drawn = drawnShadow ?? DrawnWindowShadow(owner: w)
            drawnShadow = drawn
            drawn.show(active: shell.windowActive)
        } else {
            drawnShadow?.hide()
        }
        if kind != .system, w.hasShadow { w.hasShadow = false }
        // The light line inside the edge comes with the system's shadow; without it the window draws its own (bug-1881).
        let rim = windowRim ?? WindowRimLayer(window: w)
        windowRim = rim
        rim.show(WindowRim.drawn(kind: kind, fullScreen: w.styleMask.contains(.fullScreen) || fullScreenTransitioning),
                 active: shell.windowActive)
        // The loading bar holds still in a window behind while power saving is active (LoadingIndicator.animates).
        shell.loadingIndicator.powerSaving = saving
    }

    func refresh() { refresh(focusPageOnSelectionChange: true) }

    func refresh(focusPageOnSelectionChange: Bool) {
        
        guard !isTornDown, !isPutAway else { return }
        let space = focusedSpace
        shell.syncEmptyCardAfterSwipe(to: space.theme)
        // Every palette reads the setting; the store's change reaches the windows here (SidebarGlassSetting).
        if SidebarGlassSetting.shared.isOn != store.settings.translucentSidebar { SidebarGlassSetting.shared.isOn = store.settings.translucentSidebar }
        // The panel's edge follows its switch where it is out (bug-1277).
        if shownFloatingSidebarOutline != store.settings.floatingSidebarOutline {
            shownFloatingSidebarOutline = store.settings.floatingSidebarOutline
            floatingSidebar?.refreshBackdrop()
        }
        // Settings ▸ Tabs ▸ "Sidebar player" (bug-1317): the window's player shows its cards, or none.
        if sidebarUI.nowPlaying.playerOn != store.settings.sidebarPlayer { sidebarUI.nowPlaying.playerOn = store.settings.sidebarPlayer }
        let barHeight = CGFloat(store.settings.toolbar.height.points)
        if PestoMetrics.toolbarHeight != barHeight {
            PestoMetrics.toolbarHeight = barHeight
            for w in app.mainWindows {
                for c in w.shell.paneCards where c.developerBar == nil { c.toolbarHeight = barHeight }
                w.shell.needsLayout = true
                (w.window as? PestoWindow)?.positionTrafficLights()
            }
        }
        if SidebarDensitySetting.current != store.settings.tabSize {
            SidebarDensitySetting.current = store.settings.tabSize
            SpaceListView.densityChanged()
            FavoritesGridView.densityChanged()
            SpaceHeaderView.densityChanged()
            SpaceDockView.densityChanged()
            NowPlayingIslandCardView.densityChanged()
            SidebarURLPill.densityChanged()
        }
        // Its extensions belong to the space's profile.
        if siteControlCenter.isShown, siteControlCenterSpaceID != space.id { siteControlCenter.close() }
        // A space change under an open ⌘T bar lists that space's tabs, as Arc's bar does (bug-721).
        commandBar.follow(space: space.id)
        // Before the theme: a switch to another tab shows its colour in the same frame, not the last tab's (bug-84).
        syncPageTint()
        refreshSpaceAppearance(for: space)

        refreshShadow()

        let ring = NSColor(space.theme.shadedDark)
        if shell.dropRingColor != ring { shell.dropRingColor = ring }
        browsers.pruneMissingTabs()
        let selected = selectedTabID
        // The switcher's ring goes once another tab is selected (bug-1526).
        if let ringed = sidebarUI.keyboardFocusID,
           !TabSwitcherRing.stays(on: ringed, isTab: store.item(ringed)?.isTab == true, selected: selected) {
            sidebarUI.keyboardFocusID = nil
        }
        // ⌘T's new tab, a link or ⌃Tab opened another tab: the ⌘/⇧-click picks end, as in Arc, and its row is drawn selected.
        sidebarUI.endPicks(ifAnotherTabOpened: selected)
        // Split view: the selected tab's split decides which panes are on screen.
        let panes = store.visiblePaneTabIDs(in: focusedSpaceID, window: windowID)
        let split = selected.flatMap { store.splitContaining($0) }
        let factors = SplitPaneLayout.normalizedFactors(ids: panes, stored: split?.split?.widthFactors ?? [:])
        let empty = Set(panes.filter { store.item($0)?.isEmptyTab == true })
        // A lone page's bar: the toolbar, or the developer bar on a Developer Mode site (bug-185).
        let loneBar = store.settings.showsBar(above: panes.count == 1 ? store.item(panes[0])?.tab?.url : nil)
        if shell.showToolbar != loneBar { shell.showToolbar = loneBar }
        // That bar floats over the page when the setting says so (ToolbarAutoHide); a split's bars never do.
        let hidesBar = store.settings.hidesToolbar(above: panes.count == 1 ? store.item(panes[0])?.tab?.url : nil, focusMode: sidebarUI.focusMode)
        if shell.autoHideToolbar != hidesBar { shell.autoHideToolbar = hidesBar }
        shell.revealToolbarAtOnce = store.settings.revealToolbarAtOnce
        if shell.edgeToEdge != store.settings.edgeToEdgeContent { shell.edgeToEdge = store.settings.edgeToEdgeContent }
        shell.edgeToEdgeRoundedCorners = store.settings.edgeToEdgeRoundedCorners
        shell.pageMargin = store.settings.pageMargin
        shell.cornerRoundness = store.settings.tabSize.roundness
        shell.sidePanelLook = ExtensionSidePanelLook(headerAbove: store.settings.sidePanelHeaderAbove)
        if shell.sidebarSide != store.settings.sidebarSide { moveSidebar(to: store.settings.sidebarSide) }
        // Before setPanes: a pane whose page is not live yet gets its bar colour now, not white.
        let bars = toolbarColors(panes: panes)
        if bars != shell.toolbarColors { shell.toolbarColors = bars }
        // The same for the bar itself: retarget builds it at once, before browsers.show makes the
        // pane's page visible, so a live page's colour and buttons must already be there. Without
        // them a switch between loaded tabs drew one frame with Back greyed out, on a white bar when
        // the tab had no saved colour (incognito, or any tab before 0.1.26) (bug-84).
        syncNavStates(panes)
        syncReaders()
        // Before the bars and panes are laid out: they are a split's also while all but one pane is minimized.
        let inSplit = split.map { $0.children.count > 1 } ?? false
        sidebarUI.splitPaneIDs = inSplit ? selected.map(store.paneTabIDs(for:)) ?? [] : []
        shell.inSplit = inSplit
        shell.splitGrid = store.settings.splitGrid
        shell.setPanes(panes, factors: factors, orientation: split?.split?.orientation ?? .horizontal, grid: split?.split?.grid,
                       stacks: store.settings.splitStacks ? split?.split?.stacks : nil, focused: selected, empty: empty, animated: true)
        syncHomePage(panes: panes, inSplit: split != nil)
        // A page is on screen in one window at a time. Arc keeps the tab selected in every window
        // that has it open: the window in use holds the page, the others show a blurred snapshot
        // until they are used again (windowDidBecomeKey takes the page back).
        let elsewhere = Set(panes.filter(showsElsewhere))
        let live = panes.filter { !elsewhere.contains($0) }
        let liveFocus = selected.flatMap { elsewhere.contains($0) ? nil : $0 }
        for c in shell.paneCards {
            c.showsElsewhere = elsewhere.contains(c.tabID)
            c.elsewhereSnapshot = c.showsElsewhere || c.videoAway != nil ? app.runtime(for: c.tabID)?.snapshot : nil
        }
        syncVideoSpaceStandIns()
        syncElsewhereStandIns()
        askAboutContainerTabsSoon()
        syncThumbnails(split)
        // Arc keeps the find bar with the tab it was opened on: it goes when you switch away (before
        // browsers.show, so the old page stops finding) and comes back when you return.
        let findReturns = findParked && !overlay.findVisible && selected != nil && selected == findTabID
        if overlay.findVisible, selected != findTabID { hideFindBar(); findParked = true }
        if live != browsers.visibleTabIDs || liveFocus != browsers.visibleTabID
            || live.contains(where: { browsers.runtime(for: $0) == nil && store.item($0)?.isEmptyTab == false })
            || live.contains(where: browsers.waitsForItsPane) {
            // Arc: a tab switch puts a playing video in Picture in Picture, a space switch doesn't (bug-703).
            let autoPiP = AutoPictureInPictureMoment.opensOnLeaving(from: pagesShownForSpace, to: focusedSpaceID,
                                                                    alsoOnSpaceSwitch: store.settings.autoPictureInPictureOnSpaceSwitch)
            // A window not in use that gets its page back leaves the keys where they are (bug-1499).
            browsers.show(live, focused: liveFocus,
                          focus: PageElsewhere.focusesPage(requested: focusPageOnSelectionChange && !commandBar.isOpen, windowInUse: isActiveWindow),
                          autoPictureInPicture: autoPiP)
        } else if pagesShownForSpace != focusedSpaceID {
            browsers.spaceChanged(to: focusedSpaceID)
        }
        pagesShownForSpace = focusedSpaceID
        // Chrome keeps an extension's side panel opened for one tab to that tab: it hides when
        // another tab comes to the front and comes back with its tab.
        sidePanel.followSelectedTab()
        shell.layoutContentChildren()
        floatingSidebar?.finishMaterialHandoff(to: space.id)
        // After browsers.show: the bar finds on the page now in front (showFindBar does). Typing stays with the page.
        if findReturns { showFindBar(focus: false) }
        syncPeeks(onScreen: panes)
        syncRingPanel()
        syncSidebarUI()
        window?.title = selectedTab?.displayTitle ?? space.title

        if sidebarVisible != lastSidebarVisible {
            lastSidebarVisible = sidebarVisible
            if lastSidebarVisible, !shell.contentFullscreen, let floating = floatingSidebar, floating.beginDock() {
                // Docking the sidebar while it is out over the window: it grows into place on the
                // window's own slide, and the window's buttons come back once it is docked, as the floating
                // sidebar's stand-ins go. A page in full screen docks it out of sight, the old way.
                shell.animateSidebar(visible: true, floating: false, fullscreen: shell.contentFullscreen, width: shell.sidebarWidth,
                                     alongside: { floating.dockProgress($0) },
                                     completion: { [weak self] in
                                         if floating.finishDock() {
                                             let drift = self?.shell.lastSidebarSlidePageDrift.map { ": page moved \($0) pt" } ?? ""
                                             PestoLog.note("sidebar docked in place\(drift)")
                                         }
                                         guard let self else { return }
                                         (self.window as? PestoWindow)?.trafficLightsHidden = !self.lastSidebarVisible
                                     })
            } else {
                // Hidden in a window with no tab, the sidebar is held open over it (bug-483): the shell lays
                // out for a floating sidebar, so its flags match the panel the sidebar is about to be in.
                let heldOpen = sidebarPresentation.mode == .heldOpen
                // ⌘S between docked and hidden: without a bar to stand on, the window's buttons ride the slide in the
                // sidebar's top row, as the icons under them do (bug-2022). Into the floating panel, or with a page in
                // full screen, they fade.
                let rides = TrafficLightLayout.windowButtonsRideSlide(sidebarFloats: heldOpen, pageFullScreen: shell.contentFullscreen,
                                                                       barShown: shell.panesShowBars)
                let pestoWindow = window as? PestoWindow
                if !rides { pestoWindow?.trafficLightsHidden = !lastSidebarVisible }
                // Anchoring while the sidebar floats: bring it home first so it slides from there.
                if lastSidebarVisible { floatingSidebar?.prepareForAnchoring() }
                // Sliding out they go once it has taken them out of the window; a slide back in before then keeps them.
                let hideAfterSlide: (() -> Void)? = rides && !lastSidebarVisible ? { [weak self] in
                    guard let self, !self.lastSidebarVisible else { return }
                    (self.window as? PestoWindow)?.setTrafficLightsHidden(true, fading: false)
                } : nil
                shell.animateSidebar(visible: lastSidebarVisible, floating: heldOpen, fullscreen: shell.contentFullscreen, width: shell.sidebarWidth,
                                     completion: hideAfterSlide)
                // Sliding in they show at once, now that the slide has them at the window's edge with the sidebar.
                if rides, lastSidebarVisible {
                    pestoWindow?.setTrafficLightsHidden(false, fading: false)
                    pestoWindow?.positionTrafficLights()
                }
            }
            floatingSidebar?.sidebarVisibilityChanged()
        }
        holdSidebarOpenIfEmpty()
        if CGFloat(store.prefs.sidebarWidth) != lastSidebarWidth {
            lastSidebarWidth = CGFloat(store.prefs.sidebarWidth)
            shell.sidebarWidth = lastSidebarWidth
        }
    }

    /// Apply the current Space material without rebuilding panes or waiting for the website repaint.
    func refreshSpaceAppearance(for space: Space) {
        // The sidebar's theme: the space's, or its front page's colour (Settings ▸ Tabs ▸ Sidebar follows the page).
        let theme = sidebarUI.shownTheme(of: space)
        let palette = sidebarUI.shownPalette(of: space)
        // refresh runs on every store change (each page title, each window move). A new root
        // view rebuilds its whole SwiftUI tree, and a new window appearance or background redraws
        // every view, so all of these follow the theme only when it changes. What the root
        // views show beyond the palette they observe themselves.
        // The material too: View ▸ Appearance picks it for every space without changing the theme (bug-700).
        if shownTheme != theme.shown || shownGlass != palette.glass || shownLightMaterial != palette.lightMaterial
            || shownMacOSDark != palette.macOSDark {
            shownTheme = theme.shown
            shownGlass = palette.glass
            shownLightMaterial = palette.lightMaterial
            shownMacOSDark = palette.macOSDark
            // A swipe in the floating sidebar changes space under it (bug-12).
            floatingSidebar?.refreshBackdrop()
            shell.isDarkTheme = palette.isDark
            shell.cardGround = theme.emptyCardGround
            // The space's light or dark goes to the window's content (sidebar, toolbar, pages'
            // frame), not to the window: AppKit hands a window's appearance to every menu, sheet,
            // alert and popover it presents, and those follow macOS as Arc's do, whatever the
            // space colour (bug-171).
            shell.appearance = NSAppearance(named: palette.isDark ? .darkAqua : .aqua)
            // The command bar follows macOS (bug-187); only its selected row and info badge take the
            // space's palette, also when the space changes under an open bar.
            shell.setSpaceTheme(palette)
        }
    }

    /// Settings ▸ Tabs ▸ "Sidebar follows the page" (PageTint): the selected tab's toolbar colour (the focused pane in a
    /// split), as ToolbarColor reads it but with no canvas stand-in, so a page whose colour isn't known yet leaves the
    /// space's own. Returns whether it changed.
    @discardableResult
    func syncPageTint() -> Bool {
        var fronts: [UUID: (reported: String?, remembered: String?)] = [:]
        if store.settings.sidebarFollowsPage {
            // The spaces a swipe pages through each show their own front page's colour, not only this one (bug-1850).
            for space in store.pagedSpaces(window: windowID) {
                let tab = space.id == focusedSpaceID ? selectedTabID : store.selectedTabID(in: space.id, window: windowID)
                guard let tab else { continue }
                fronts[space.id] = (browsers.runtime(for: tab)?.themeColor, store.item(tab)?.tab?.themeColor)
            }
        }
        let tints = PageTint.colors(enabled: store.settings.sidebarFollowsPage, fronts: fronts)
        guard sidebarUI.pageTints != tints else { return false }
        sidebarUI.pageTints = tints
        return true
    }

    /// The browser window the user is in (AppDelegate follows the key window).
    private var isActiveWindow: Bool { store.activeWindowID == windowID }

    /// Each card blurred because another window has its page says so, with Show Here; a full-screen video's card wins.
    private func syncElsewhereStandIns() {
        for c in shell.paneCards {
            let wants = c.showsElsewhere && c.videoAway == nil
            if wants, c.elsewhereCard == nil {
                c.elsewhereCard = NSHostingView(rootView: ElsewhereStandIn(showHere: { [weak self] in self?.showPageHere() }))
            } else if !wants, c.elsewhereCard != nil {
                c.elsewhereCard = nil
            }
        }
    }

    /// Show Here: this becomes the window in use, as a click on it does, so its blurred pages come back to it.
    func showPageHere() {
        store.activeWindowID = windowID
        showWindow(nil)
        NSApp.activate()
        refresh()
    }

    /// PageElsewhere (bug-1499): a window that holds the page but has switched away gives it back, so the blur goes.
    private func showsElsewhere(_ id: UUID) -> Bool {
        if isActiveWindow || browsers.runtime(for: id) != nil { return false }
        let windows = store.prefs.windows.map { w in
            PageElsewhere.Window(id: w.id,
                                 shows: store.visiblePaneTabIDs(in: store.focusedSpaceID(window: w.id), window: w.id).contains(id),
                                 holdsPage: app.mainWindows.contains { $0.windowID == w.id && $0.browsers.runtime(for: id) != nil })
        }
        return PageElsewhere.blurs(in: windowID, windows: windows, activeWindow: store.activeWindowID)
    }

    /// Runs on every page event (progress, title, favicon). An @Observable property notifies
    /// on every assignment, equal or not, and every sidebar row reads some of these, so each
    /// one is assigned only when it changed.
    func syncSidebarUI() {
        let loaded = Set(app.mainWindows.flatMap { $0.browsers.runtimes.keys })
        let awake = Set(app.mainWindows.flatMap { $0.browsers.runtimes.filter { !$0.value.discarded }.keys })
        let capturing = Set(app.mainWindows.flatMap { $0.browsers.runtimes.filter { $0.value.browser.isCapturingMedia }.keys })
        let audible = Set(app.mainWindows.flatMap { $0.browsers.runtimes.filter { $0.value.isAudible }.keys })
        let soundPlaying = Set(app.mainWindows.flatMap { $0.browsers.runtimes.filter { $0.value.soundPlaying }.keys })
        // Every window lists the same live pages: a page that sleeps, closes or loads here changes the rows of a closed
        // folder in the others too, which ⌘1…⌘9 and Next Tab already follow (store.hasPage, bug-1031), and a call or a sound
        // that starts or stops here changes the recording dot, the speaker and the notes on its row there. This window
        // first: in init it is not in app.mainWindows yet.
        for ui in [sidebarUI] + app.mainWindows.filter({ $0 !== self }).map(\.sidebarUI) {
            if loaded != ui.loadedTabIDs { ui.loadedTabIDs = loaded }
            if awake != ui.awakeTabIDs { ui.awakeTabIDs = awake }
            if capturing != ui.capturingTabIDs { ui.capturingTabIDs = capturing }
            if audible != ui.audibleTabIDs { ui.audibleTabIDs = audible }
            if soundPlaying != ui.soundPlayingTabIDs { ui.soundPlayingTabIDs = soundPlaying }
        }
        syncTabSharing()
        let b = browsers.visibleRuntime?.browser
        let canGoBack = canNavigateBack(browsers.visibleTabID, b)
        if sidebarUI.canGoBack != canGoBack { sidebarUI.canGoBack = canGoBack }
        if sidebarUI.canGoForward != (b?.canGoForward ?? false) { sidebarUI.canGoForward = b?.canGoForward ?? false }
        let loading = b?.showsPageLoading ?? false
        if sidebarUI.isLoading != loading { sidebarUI.isLoading = loading }
        syncLoadingBar()
        let themeColor = browsers.visibleRuntime?.themeColor ?? ""
        if sidebarUI.pageThemeColor != themeColor { sidebarUI.pageThemeColor = themeColor }
        // A colour read while the page is up (its load ended, a reload) reaches the sidebar too.
        if syncPageTint() { refreshSpaceAppearance(for: focusedSpace) }
        for (id, rt) in browsers.runtimes where sidebarUI.progress[id] != rt.progress { sidebarUI.progress[id] = rt.progress }
        syncNavStates(browsers.visibleTabIDs)
    }

    /// The bar pulses its pill until a load has run LoadingIndicator.trackDelay, then widens into the sweeping track,
    /// whether or not the page answered, as Arc's does (bug-942). Each tab keeps its own clock, so the window shows a tab it
    /// comes to as far along as that tab's load; a check is due when the shown pill is to widen.
    func syncLoadingBar() {
        let now = app.composition.clock.now
        var next: [UUID: LoadingIndicator.Clock] = [:]
        var shown: LoadingIndicator.Clock.Update?
        for (id, rt) in browsers.runtimes {
            var c = loadingClocks[id] ?? LoadingIndicator.Clock()
            let u = c.update(isLoading: rt.browser.showsPageLoading, now: now)
            next[id] = c
            if id == browsers.visibleTabID { shown = u }
        }
        loadingClocks = next
        loadingBarCheck?.cancel()
        loadingBarCheck = nil
        if let due = shown?.recheck {
            loadingBarCheck = app.composition.clock.after(due) { [weak self] in self?.syncLoadingBar() }
        }
        shell.setLoading(shown?.phase ?? .hidden, tab: browsers.visibleTabID)
    }

    /// Each pane's toolbar state, for the panes whose page is live in this window.
    private func syncNavStates(_ ids: [UUID]) {
        var nav: [UUID: TabNavState] = [:]
        for id in ids {
            guard let rt = browsers.runtime(for: id) else { continue }
            nav[id] = TabNavState(canGoBack: canNavigateBack(id, rt.browser), canGoForward: rt.browser.canGoForward, isLoading: rt.browser.showsPageLoading,
                                  themeColor: rt.themeColor,
                                  blockedPopups: rt.blockedPopups.waiting.count,
                                  reader: rt.reader != nil ? .open : ReaderArticle.offersReader(score: rt.readerScore) ? .offered : .none)
        }
        if nav != sidebarUI.navStates { sidebarUI.navStates = nav }
    }
}
