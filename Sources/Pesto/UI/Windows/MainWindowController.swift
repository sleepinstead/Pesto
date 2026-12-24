import AppKit
import PestoEngine
import ObjectiveC
import QuickLookThumbnailing
import SwiftUI
import UniformTypeIdentifiers

@MainActor
final class MainWindowController: NSWindowController, NSWindowDelegate, BrowserManagerDelegate {
    unowned let app: AppDelegate
    /// Back and Forward's history menu (bug-416).
    let backForwardMenu = SidebarCreationMenuController()
    var store: SidebarStore { app.store }
    let sidebarUI = SidebarUIState()
    let sidebarActions = SidebarActions()
    let overlay = OverlayState()
    private var debugFindResults = false
    let commandBar: CommandBarController
    private(set) var browsers: BrowserManager!
    private(set) var shell: ShellView!
    var commandPanel: CommandBarPanel!
    /// The ⌘T bar's panel while it is open: where a scripted key press goes.
    var openCommandPanel: NSWindow? { commandBar.isOpen ? commandPanel : nil }
    var commandHost: CommandBarView!
    let tabSwitcher = TabSwitcher()
    let tabSwitcherPanel = TabSwitcherPanel()
    private(set) var importWindow: ImportController?
    var scrollMonitor: Any?
    var childClickMonitor: Any?
    var middleClickMonitor: Any?
    enum SwipeAxis { case undecided, horizontal, vertical }
    var swipeAxis = SwipeAxis.vertical
    /// A space or Library swipe is under the fingers: begun, its release not yet seen.
    var swipeTracking = false { didSet { sidebarUI.spaceSwipeTracking = swipeTracking } }
    var swipeX: CGFloat = 0
    var swipeY: CGFloat = 0
    /// Points travelled since the space swipe locked, and recent deltas for its release speed.
    var swipeTravel: CGFloat = 0
    var swipeSamples: [(time: TimeInterval, dx: CGFloat)] = []
    /// When the fingers lifted (the scroll's ended event), so a rest before the lift counts (LibrarySwipe.releaseSamples).
    var swipeLiftTime: TimeInterval?
    /// The trackpad ticks of the swipe: Arc's page detent, and one on release (bug-260).
    var swipeHaptics = PageDetentHaptics()
    /// Shift + wheel over the sidebar adding up toward a space change.
    var wheelSpaceSwitch = WheelSpaceSwitch()
    /// Shows the lists' overlay knob again once a swipe's scroller flash has faded.
    var swipeKnobReveal: DispatchWorkItem?
    /// Whether a touch over the sidebar hides the lists' knob (bug-77), or leaves it showing (bug-544).
    var listKnob = ListKnobGate()
    /// Whether the window is full screen for a page's own (a video's), and leaves it with the page (bug-636).
    var pageFullscreenWindow = PageFullscreenWindow()
    /// Settings ▸ Advanced ▸ "Full-screen videos in their own Space": the tabs whose page is full screen in a window of
    /// its own (MainWindowController+VideoSpaces).
    var videoSpaceWindows: [UUID: VideoSpaceWindow] = [:]
    /// Whether the sidebar and the shell lay out for full screen, from AppKit's calls and the window's style mask.
    var fullscreenLayout = WindowFullscreenLayout()
    /// The tab whose page (a video) is in element fullscreen.
    var contentFullscreenTab: UUID? { didSet { shell?.contentFullscreenTabID = contentFullscreenTab } }
    /// Esc in a page's full screen while the page holds the keyboard (Arc: "[⎋] again to exit full screen").
    var keyboardLockEscape = KeyboardLockEscape()
    /// Esc in the window the user made full screen: a press offers the next, which leaves (bug-1398).
    var windowFullscreenEscape = WindowFullscreenEscape()
    /// Between AppKit's will- and did-callbacks of entering or leaving full screen: Esc does nothing then (bug-1398).
    var fullScreenTransitioning = false
    /// Pesto is putting the window back into full screen (enterSavedFullScreen: a launch, a return from the menu bar, a
    /// new window from a full-screen one, bug-426): the user didn't just ask, so no toast (bug-1398).
    var restoringFullScreen = false
    /// A page's notice that came while the window was still going full screen: shown once it is there.
    var pendingNoticeToast: ExclusiveAccessNotice.Toast?
    var lastSidebarVisible = true
    /// The theme the window's root views were made with.
    var shownTheme: SpaceTheme?
    /// Settings ▸ Tabs ▸ "Translucent sidebar" as the window last drew it (bug-366).
    var shownGlass: Bool?
    var shownLightMaterial: Bool?
    /// macOS's own Dark, which picks an inactive window's grey under the sidebar (bug-876).
    var shownMacOSDark: Bool?
    var lastSidebarWidth: CGFloat = 0
    var commandBarOpenedAt = Date.distantPast
    /// The extension whose popup was open as the command bar came up over it, taking its focus (bug-1654).
    var popupUnderCommandBar: String?
    /// The sidebar address the open bar hangs from (bug-663), nil while it is the centred bar.
    var commandBarAnchor: NSRect?
    /// ⌘L opened Arc's panel over the focused page's developer bar (bug-663 follow-up).
    var commandBarOverDeveloperBar = false
    /// The empty split pane the open bar is filling (Add Split View): it closes with the bar when nothing is picked (bug-1226).
    var commandBarEmptyPane: UUID?
    /// The home page (PestoCore HomePage), made the first time a card shows it.
    lazy var homePage: HomePageView = makeHomePage()
    /// Whether a card shows the home page now.
    var homeShown = false
    /// The New Tab ⌘T made for the home page, until it gets a page or closes.
    var homeTabID: UUID?
    /// The bar is open in the home page, its field and rows drawn there, not in the middle of the window.
    var commandBarOnHome = false
    /// What the home page's sites were worked out for (space, history size, hidden sites).
    var homeSitesKey = ""
    /// The home page's extras between showings: Today's Tabs' line and how often the page showed (the tip).
    let homeExtrasState = HomeExtrasState()
    /// The tabs (and "none") the home page has played in for: it plays in once each.
    var homeIntroSeen: Set<String> = []
    /// Set while the home page's own box or a key opens its search (not ⌘T).
    var homeSearchFromPage = false
    /// What a ⌘T with New tab opens ▸ Home Page still has to do once its New Tab's bar is open a turn later (⌥⌘G's
    var afterHomeTabBar: (() -> Void)?
    /// Set from openHomeTab until its New Tab's bar opens, the turn after: only then does what's asked of the bar wait.
    var homeTabBarPending = false
    /// The home page just came in (Pesto's first window, a window whose last tab closed): its search opens on the box, caret
    /// blinking, once the window is the one in use (startHomeSearch).
    var homeSearchWaits = false
    /// The home page's extras as last gathered: the space and choices they were for (they gather again on a change).
    var homeExtrasKey = ""
    var commandBarClosingClick = DismissingClick()
    /// The window that took the keys from the bar and closed it (bug-429); nil when the bar closed itself.
    var commandBarLostKeysTo: CommandBarClosing.KeyHolder?
    let toast = PestoToast()
    /// The page whose protected-video prompt this window last showed (its tab and page key), and
    /// whether the toast still shows it (false once another toast took its place or it was answered).
    /// Each live tab's load clock for the loading bar (LoadingIndicator.Clock, bug-942) and the check when the shown pill
    /// is due to widen.
    var loadingClocks: [UUID: LoadingIndicator.Clock] = [:]
    var loadingBarCheck: ScheduledWork?
    /// releaseHiddenFrames, HiddenFrameRelease.afterPageChange after the last page change.
    var frameReleaseAfterChange: ScheduledWork?
    var commandObserving = false
    /// Closed for good (another window stayed open): it no longer follows the store.
    var isTornDown = false

    var currentBrowser: PestoBrowser? { browsers.visibleRuntime?.browser }

    /// The window's extension side panel (chrome.sidePanel; Chrome's, which Arc lacks).
    private(set) lazy var sidePanel = ExtensionSidePanelController(app: app, shell: shell, owner: self)

    /// The side panel's page window joined this window's children: the overlay panels stay above it.
    func sidePanelPageAttached() { raiseOverlayPanels() }

    /// This window's entry in the store (WindowSession): its space, open tabs, frame.
    let windowID: UUID
    /// Pages load in the off-the-record profile; nothing is saved (WindowSession.isIncognito).
    let isIncognito: Bool
    /// The link preview over the page's bottom left (bug-689).
    private(set) var statusBubble: StatusBubbleView?
    /// The tab whose page reported the link under the pointer: the preview sits over that pane, which in a split need not
    /// be the focused one, and speaks for that tab (bug-1771).
    private(set) var linkPreviewTabID: UUID?
    /// Arc's Blank Window (bug-220): a sidebar of its own, "This Window", in the normal profile.
    var isBlank: Bool { store.isBlank(window: windowID) }
    /// Shows only a space of its own (incognito or Blank): no other spaces, no space switching.
    var isStandalone: Bool { isIncognito || isBlank }
    var focusedSpaceID: UUID { store.focusedSpaceID(window: windowID) }
    var focusedSpace: Space { store.focusedSpace(window: windowID) }
    var selectedTabID: UUID? { store.selectedTabID(window: windowID) }
    /// A sidebar tab or a link dragged over the panes (bug-419).
    private(set) lazy var splitDrop = PageSplitDrop(owner: self)
    /// The sidebar holds the content area's edge on its side: shown and docked, not floating over the page.
    var sidebarDocked: Bool { sidebarVisible && !shell.floatingSidebar }
    /// How this window presents its sidebar now, from what it shows (PestoCore SidebarPresentation).
    var sidebarPresentation: SidebarPresentation {
        SidebarPresentation(sidebarVisible: sidebarVisible, hasSelectedTab: selectedTabID != nil,
                            folderPreviewOpen: FolderPreviewController.shared.isOpen, pageFullscreen: shell.contentFullscreen,
                            homePageFillsWindow: HomePage.fillsEmptyWindow(opens: store.settings.newTabOpens))
    }
    var selectedTab: SidebarItem? { store.selectedTab(window: windowID) }
    var sidebarVisible: Bool {
        get { sidebarUI.showsSidebar(in: store) }
        set { store.updateWindow(windowID) { $0.sidebarVisible = newValue } }
    }

    /// A new window's size with nothing to go by.
    static let defaultSize = CGSize(width: 1400, height: 880)

    /// `restoring`: a window brought back by a launch, which goes into full screen before anything of it shows if it was
    /// quit there (bug-1467).
    init(app: AppDelegate, session: WindowSession, restoring: Bool = false) {
        self.app = app
        windowID = session.id
        isIncognito = session.isIncognito
        commandBar = CommandBarController(engine: app.engine, store: app.store)
        let frame = session.frame.map { NSRectFromString($0) } ?? NSRect(origin: .zero, size: Self.defaultSize)
        let window = PestoWindow(contentRect: frame,
                               styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
                               backing: .buffered, defer: false)
        super.init(window: window)
        window.titlebarAppearsTransparent = true
        window.titleVisibility = .hidden
        window.isMovableByWindowBackground = true
        window.minSize = NSSize(width: 640, height: 420)
        window.isReleasedWhenClosed = false
        window.tabbingMode = .disallowed
        window.title = "Pesto"
        // The initializer can shift a saved global frame onto the current screen.
        // Apply it after construction so a window on another display stays there.
        // A test instance (PESTO_TEST_SCREEN) keeps every window on its display.
        if TestScreen.screen != nil {
            if session.frame == nil { window.centerOnTestScreen() } else { window.setFrame(TestScreen.place(frame), display: false) }
        } else if session.frame != nil, NSScreen.screens.contains(where: { $0.visibleFrame.intersects(frame) }) {
            window.setFrame(frame, display: false)
        } else {
            window.center()
        }
        window.delegate = self
        sidebarUI.windowID = session.id
        sidebarUI.isIncognito = session.isIncognito

        let store = app.store
        SidebarGlassSetting.shared.isOn = store.settings.translucentSidebar
        SidebarDensitySetting.current = store.settings.tabSize
        let palette = focusedSpace.theme.palette
        let statusBubble = StatusBubbleView(overlay: overlay)
        self.statusBubble = statusBubble
        shell = ShellView(frame: window.contentView!.bounds,
                          background: SpaceBackgroundView(store: store, ui: sidebarUI),
                          sidebar: SidebarView(store: store, ui: sidebarUI, actions: sidebarActions, favicons: app.favicons),
                          toolbar: PaneToolbarView(paneTabID: nil, store: store, ui: sidebarUI, actions: sidebarActions),
                          status: statusBubble,
                          find: FindBarView(overlay: overlay, onFind: { [weak self] q, fwd in
                                                guard let self else { return }
                                                self.find(q, forward: fwd)
                                            },
                                            onClose: { [weak self] in self?.hideFindBar() }))
        sidebarUI.observeSpaceSwipe { [weak self] in self?.updateSpaceSwipeBackdrop() }
        // ⇧ over a link says "in Peek" only where a Shift-click peeks (browserManagerOpensPeek, bug-689).
        statusBubble.onScreenChanged = { [weak self] onScreen in
            guard let self, self.shell.statusVisible != onScreen else { return }
            self.shell.statusVisible = onScreen
            self.shell.statusExpanded = self.overlay.statusExpanded
            self.shell.layoutContentChildren()
        }
        statusBubble.peekOnShiftClick = { [weak self] in
            guard let self else { return false }
            return self.app.store.settings.peekOnShiftClick
        }
        // ⌥⇧ says "in a new tab" where "⌥⇧-click opens tab in group" takes the click (BrowserManager, GroupLinkClick).
        statusBubble.optionShiftOpensTab = { [weak self] in
            guard let self, self.app.store.settings.optionShiftClickOpensTabInGroup,
                  let id = self.linkPreviewTabID ?? self.browsers.visibleTabID else { return false }
            return GroupLinkClick.groupSlot(of: id, atTop: self.app.store.settings.newTabsAtTop, item: { self.app.store.item($0) }) != nil
        }
        // The capsule is a dark shade of the focused space's colour, as Arc's (bug-1771).
        statusBubble.themeColor = { [weak self] in
            guard let self else { return nil }
            return self.app.store.space(self.focusedSpaceID)?.theme.resolved(systemDark: SystemAppearance.shared.isDark).paletteSource
        }
        // ⌘⌥ says "in a Little Window" where the switch takes that click, as BrowserManager decides (not incognito, bug-1771).
        statusBubble.optionCommandOpensLittleWindow = { [weak self] in
            guard let self else { return false }
            return self.app.store.settings.littleWindowOnOptionCommandClick && !self.isIncognito
        }
        shell.isIncognito = isIncognito
        shell.sidebarWidth = CGFloat(store.prefs.sidebarWidth)
        shell.sidebarVisible = sidebarVisible
        shell.showToolbar = store.settings.showsBar(above: selectedTabID.flatMap { store.item($0)?.tab?.url })
        shell.autoHideToolbar = store.settings.hidesToolbar(above: selectedTabID.flatMap { store.item($0)?.tab?.url }, focusMode: sidebarUI.focusMode)
        shell.revealToolbarAtOnce = store.settings.revealToolbarAtOnce
        shell.edgeToEdge = store.settings.edgeToEdgeContent
        shell.edgeToEdgeRoundedCorners = store.settings.edgeToEdgeRoundedCorners
        shell.pageMargin = store.settings.pageMargin
        shell.sidebarSide = store.settings.sidebarSide
        lastSidebarVisible = sidebarVisible
        window.trafficLightsHidden = !sidebarVisible
        lastSidebarWidth = CGFloat(store.prefs.sidebarWidth)
        window.contentView = shell
        // Tab (with Full Keyboard Access) goes through the views there are now: toolbars come and go with
        // the cards, and their buttons with the page (ToolbarKeyboard).
        window.autorecalculatesKeyViewLoop = true
        window.backgroundColor = NSColor(palette.gradientColors.first ?? .gray)

        browsers = BrowserManager(store: store, favicons: app.favicons, container: shell.parkingView, clock: app.composition.clock)
        // What extensions set for a tab (chrome.action.setIcon with tabId) went with its page.
        browsers.pageClosed = { ExtensionStore.shared.forgetActionTab($0) }
        browsers.delegate = self
        // A split pane's thumbnail is taken in its place's shape on the split's switcher card (bug-554).
        browsers.snapshotAspect = { [weak self] id in
            guard let self, let split = self.store.item(id)?.parentID.flatMap(self.store.item), split.isSplit,
                  let pane = split.children.firstIndex(of: id) else { return nil }
            let factors = SplitPaneLayout.normalizedFactors(ids: split.children, stored: split.split?.widthFactors ?? [:])
            return SwitcherSplitLayout.paneAspect(in: TabSwitcherMetrics.thumbnail, widths: split.children.map { factors[$0] ?? 0 }, pane: pane)
        }
        // The pointer stayed on a link: the preview's strip widens to show the whole address.
        overlay.onStatusExpand = { [weak self] in
            guard let self else { return }
            self.shell.statusExpanded = self.overlay.statusExpanded
            self.shell.layoutContentChildren()
            // Over the page of the link, or with no page named the focused one, as positionPageWindows places it.
            if self.linkPreviewTabID == nil { self.positionPageWindows(self.lastPaneFrames) } else { self.placeLinkPreviewPanel() }
        }
        overlay.onFindQueryChange = { [weak self] query in
            guard let self else { return }
            if self.overlay.findVisible { self.find(query, forward: true) }
            else { self.browsers.prepareFind(query) }
        }
        browsers.windowID = session.id
        browsers.takeRuntimeFromOtherWindow = { [weak self] id in
            guard let self else { return nil }
            for other in self.app.mainWindows where other !== self {
                if let rt = other.browsers.release(id) {
                    // The window it came from keeps the tab selected behind a blurred stand-in.
                    DispatchQueue.main.async { [weak other] in other?.refresh() }
                    return rt
                }
            }
            return nil
        }
        // AppKit asks the view under a press whether it may move the window. In the
        // sidebar's list that is SwiftUI's scroll container, which always says yes,
        // so the window's own flag is what keeps a row press for the row's drag.
        sidebarUI.onPointerOverDraggableChange = { [weak window] over in window?.isMovableByWindowBackground = !over }
        browsers.paneHost = { [weak self] id in self?.shell.card(for: id)?.webArea }
        browsers.pictureInPictureReturning = { [weak self] returning in self?.floatingSidebar?.liftOverPictureInPicture(returning) }
        browsers.windowCloses = { [weak self] in self.map { $0.isTornDown || $0.isPutAway } ?? true }
        // A drop on a page from another app leaves Pesto behind (bug-1332).
        browsers.pageViewShown = { container in
            guard !PageDropActivation.patched, let page = EmbeddedPages.webContentsView(in: container) else { return }
            PageDropActivation.install(on: page)
        }
        browsers.siteControlsAnchor = { [weak self] id in self?.siteControlsAnchor(for: id) }
        browsers.holdSiteControls = { [weak self] on in (self?.shell.sidebarHost as? SidebarView)?.holdURLFieldAccessories(on) }
        weak var bar: PaneToolbarView?
        siteControlCenter.onShown = { [weak self] on in
            (self?.shell.sidebarHost as? SidebarView)?.holdURLFieldAccessoriesForSiteControls(on)
            // The same bar is let go of, whichever pane is in front by then.
            bar?.holdAddressForSiteControls(false)
            bar = on ? self?.shell.focusedCard?.toolbarHost as? PaneToolbarView : nil
            bar?.holdAddressForSiteControls(true)
        }
        shell.dropTarget = splitDrop
        shell.registerForSplitDrops()
        shell.makeToolbar = { [weak self] id in
            guard let self else { return NSView() }
            return PaneToolbarView(paneTabID: id, store: self.store, ui: self.sidebarUI, actions: self.sidebarActions)
        }
        let strip = SplitStripView(store: store, ui: sidebarUI, actions: sidebarActions, favicons: app.favicons)
        strip.optionsMenu = { [weak self] in
            guard let self, let id = self.selectedTabID else { return nil }
            return (self.shell.focusedCard?.toolbarHost as? PaneToolbarView)?.splitMenu(for: id)
        }
        shell.splitStrip = strip
        shell.onEmptyPaneClick = { [weak self] id in
            guard let self else { return }
            if id == ShellView.noTabID { self.openCommandBar(.newTab) } else { self.sidebarActions.editPaneURL(id) }
        }
        shell.onPaneResizeBegan = { [weak self] in self?.pageWindowsFollowLive = true }
        // The divider's 50/50 snap (bug-1417) ticks like a tab reorder does, with the same setting.
        shell.onDividerSnap = { [weak self] in
            guard self?.store.settings.hapticFeedbackOnReorder == true else { return }
            NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
        }
        shell.onPaneResizeEnded = { [weak self] factors in
            guard let self else { return }
            self.pageWindowsFollowLive = false
            if let sel = self.selectedTabID, let split = self.store.splitContaining(sel) {
                self.store.setSplitWidthFactors(split.id, factors.mapValues { Double($0) })
            }
        }
        shell.onStacksResizeEnded = { [weak self] stacks in
            guard let self else { return }
            self.pageWindowsFollowLive = false
            if let sel = self.selectedTabID, let split = self.store.splitContaining(sel) {
                self.store.setSplitStacks(split.id, stacks)
            }
        }
        shell.onGridResizeEnded = { [weak self] factors in
            guard let self else { return }
            self.pageWindowsFollowLive = false
            if let sel = self.selectedTabID, let split = self.store.splitContaining(sel) {
                self.store.setSplitGridFactors(split.id, factors)
            }
        }

        commandPanel = CommandBarPanel()
        commandHost = CommandBarView(controller: commandBar, favicons: app.favicons)
        // An Incognito window's bar is dark on a light Mac or under View ▸ Appearance ▸ Light, as Arc's (bug-1702); a normal
        // window's keeps no appearance of its own and follows the app (bug-187).
        commandPanel.appearance = IncognitoLook.commandBarDark(incognito: isIncognito).flatMap { NSAppearance(named: $0 ? .darkAqua : .aqua) }
        commandPanel.contentView = commandHost
        commandPanel.delegate = self
        tabSwitcherPanel.contentView = TabSwitcherView(switcher: tabSwitcher, favicons: app.favicons)
        tabSwitcher.onShow = { [weak self] in self?.showTabSwitcherPanel() }
        tabSwitcher.onHide = { [weak self] in self?.hideTabSwitcherPanel() }
        tabSwitcher.onCommit = { [weak self] id in
            guard let self, id != self.selectedTabID else { return }
            let space = self.focusedSpaceID
            self.store.selectTab(id, window: self.windowID)
            // Arc 1.177 shows a switcher pick from another space only as selected (bug-1526); the setting brings back
            // the keyboard ring Pesto drew on it before (bug-12's ring).
            if TabSwitcherRing.rings(changedSpace: self.focusedSpaceID != space,
                                     ringsAcrossSpaces: self.store.settings.tabSwitcherRingsAcrossSpaces) { self.sidebarUI.keyboardFocusID = id }
        }
        tabSwitcher.direction = { [weak app] event in
            guard let app, let press = Shortcut.press(event) else { return nil }
            return TabSwitcherKeys.direction(of: press, shortcuts: { app.bindings.action($0)?.shortcuts ?? [] },
                                             typable: KeyboardLayoutCharacters.types)
        }

        wireActions()
        // Arc's drag of the sidebar's edge (bug-287, SidebarResize): the edge stays under the pointer,
        // a slow drag snaps to 228 pt with a haptic tick, and the sidebar hides under 82 pt and
        // comes back at 164 if the drag returns before letting go.
        shell.resizeHandle.onBegin = { [weak self] in
            guard let self else { return }
            sidebarResize = SidebarResize(startWidth: Double(shell.sidebarWidth))
            hiddenByResize = false
        }
        shell.resizeHandle.onResize = { [weak self] translation, speed in
            guard let self, var resize = sidebarResize else { return }
            let wasSnapped = resize.isSnapped
            let outcome = resize.update(translation: Double(translation), speed: Double(speed))
            sidebarResize = resize
            switch outcome {
            case .hidden where !shell.floatingSidebar:
                // Hidden this way, it keeps the width the drag started from (Arc: ⌘S brings back
                // a 200 pt sidebar dragged shut from 200).
                shell.sidebarWidth = CGFloat(resize.startWidth)
                if sidebarVisible {
                    store.chooseSidebar(visible: false, window: windowID)
                    hiddenByResize = true
                }
            case .hidden:
                shell.sidebarWidth = CGFloat(SidebarWidth.minimum)
            case .width(let w):
                shell.sidebarWidth = CGFloat(w)
                if hiddenByResize {
                    hiddenByResize = false
                    store.chooseSidebar(visible: true, window: windowID)
                }
            }
            shell.layoutSubtreeIfNeeded()
            if resize.isSnapped, !wasSnapped {
                NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
            }
        }
        shell.resizeHandle.onEnd = { [weak self] in
            guard let self else { return }
            sidebarResize = nil
            // The first time a drag hides the sidebar, Arc's tip says how to get it back
            // (hasHiddenSidebarWithGesture: once, never again).
            if hiddenByResize, !UserDefaults.standard.bool(forKey: Self.hiddenSidebarByDragKey) {
                UserDefaults.standard.set(true, forKey: Self.hiddenSidebarByDragKey)
                let keys = KeyBindingRegistry.shared.action("toggleSidebar")?.primary?.display ?? "⌘S"
                showToast(.sidebarKey(keys))
            }
            hiddenByResize = false
            store.prefs.sidebarWidth = Double(shell.sidebarWidth)
            lastSidebarWidth = shell.sidebarWidth
        }
        // Arc: a double click on the edge gives the sidebar its default width, 228 pt (bug-819).
        shell.resizeHandle.onDoubleClick = { [weak self] in
            guard let self, sidebarResize == nil else { return }
            let width = CGFloat(SidebarResize.doubleClickWidth)
            shell.sidebarWidth = width
            shell.layoutSubtreeIfNeeded()
            store.prefs.sidebarWidth = Double(width)
            lastSidebarWidth = width
            PestoLog.note("sidebar edge double click: \(Int(width)) pt")
        }
        shell.onEdgeHover = { [weak self] inStrip in
            if inStrip { self?.floatingSidebar?.edgeHovered() } else { self?.floatingSidebar?.edgeLeft() }
        }

        installSwipeMonitor()
        installChildClickMonitor()
        installFloatingSidebar()
        observeStore()
        // Before the first refresh: the open tab's page window, ordered in as a child of this one, takes it on screen with
        // it, windowed, ahead of the launch's showWindow (bug-1467).
        if restoring { _ = enterFullScreenBeforeShowing() }
        refresh()
        shell.onDevToolsFrame = { [weak self] rect in
            guard let self, let id = self.browsers.visibleTabID else { return }
            self.positionDevToolsWindow(rect, tab: id)
        }
        shell.onPaneFrames = { [weak self] frames in self?.positionPageWindows(frames) }
        // The find bar hangs under the floating toolbar and keeps it while the pointer is on it.
        shell.onFloatingToolbarChange = { [weak self] animated in
            self?.refitFindPanel(followingToolbar: animated)
            self?.followToastPage()
        }
        shell.toolbarFollowers = { [weak self] in
            guard let self, let find = findPanel, overlay.findVisible else { return [] }
            return [find]
        }
        shell.holdsFloatingToolbar = { [weak self] in self.map { $0.commandBar.isOpen && $0.commandBarOverDeveloperBar } ?? false }
        shell.onAnimatePaneFrames = { [weak self] frames, d, timing in self?.animatePageWindows(to: frames, duration: d, timing: timing) }
        // A Peek keeps to the page area while the sidebar slides in or out under it (bug-402).
        shell.onSidebarSlideFrame = { [weak self] in self?.peeks.filter { !$0.isParked }.forEach { $0.repositionPeek() } }
        NotificationCenter.default.addObserver(forName: NSApplication.didBecomeActiveNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.commandBarPestoCameBack() }
            Task { @MainActor in self?.refreshMaterialActive(); self?.sidebarUI.appActive = true }
        }
        NotificationCenter.default.addObserver(forName: NSApplication.didResignActiveNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.commandBarPestoLeft() }
            Task { @MainActor in
                self?.refreshMaterialActive()
                self?.sidebarUI.appActive = false
            }
        }
        shell.activeAppearance.onChange = { [weak self] in self?.refreshMaterialActive() }
        shell.onWindowActiveChange = { [weak self] in
            guard let self else { return }
            self.sidebarUI.windowActive = self.shell.windowActive
            self.floatingSidebar?.refreshBackdrop()
            // The system's shadow is smaller round a window not in use; so is the drawn one.
            self.refreshShadow()
        }
        shell.onOpacityChange = { [weak self] in self?.refreshShadow() }
        // However the window is ordered (in front, out, put away, AppleScript's visible), its drawn shadow goes with it,
        // as it is no longer attached to it (bug-1693).
        (window as? PestoWindow)?.onOrdered = { [weak self] in self?.drawnShadow?.place() }
        // Any window: key and main move between this window, its page windows and other windows.
        for name in [NSWindow.didBecomeKeyNotification, NSWindow.didResignKeyNotification, NSWindow.didBecomeMainNotification,
                     NSWindow.didResignMainNotification, NSWindow.didMiniaturizeNotification, NSWindow.didDeminiaturizeNotification,
                     ExtensionPopupWindow.shownChanged] {
            NotificationCenter.default.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.refreshMaterialActive() }
            }
        }
    }

    /// The sidebar's material follows this window's active state, as AppKit's does for Arc's sidebar
    /// (SidebarBackdrop.windowActive, bug-156). Going inactive waits one turn of the run loop: key
    /// moving between this window and one of its page windows resigns one before the other takes it,
    /// and the sidebar must not flash its flat fill in between.
    func refreshMaterialActive() {
        if materialActiveNow() { shell.windowActive = true; return }
        guard shell.windowActive else { return }
        DispatchQueue.main.async { [weak self] in
            guard let self, !self.materialActiveNow() else { return }
            self.shell.windowActive = false
        }
    }

    private func materialActiveNow() -> Bool {
        guard let window, !isTornDown else { return false }
        func holds(_ w: NSWindow?) -> Bool {
            var w = w
            while let x = w { if x === window { return true }; w = x.parent }
            return false
        }
        return SidebarBackdrop.windowActive(appActive: NSApp.isActive, miniaturized: window.isMiniaturized,
                                            holdsKeyOrMain: holds(NSApp.keyWindow) || holds(NSApp.mainWindow),
                                            activeAppearance: shell.activeAppearance.isActive ?? false,
                                            extensionPopupHoldsKeys: ExtensionPopupWindow.holdsKeys(over: window),
                                            fullscreen: shell.windowFullscreen)
    }

    required init?(coder: NSCoder) { fatalError() }

    var offScreenTimer: Timer?
    /// A see-through window's shadow, drawn once under it (refreshShadow).
    var drawnShadow: DrawnWindowShadow?
    /// The light line inside the window's edge while the system's shadow is off (refreshShadow, bug-1881).
    var windowRim: WindowRimLayer?

    var offScreenWait = WindowCoverage.OffScreenWait()

    /// The looks after the window lost key (bug-1043).
    var coverageRecheck = WindowCoverage.Recheck()

    var coverageRecheckWork: DispatchWorkItem?

    /// Tests: this window counts as on a Space that isn't in front, as a full-screen
    /// window is from another desktop; a test copy can't switch Spaces (bug-1459).
    var debugOffActiveSpace = false

    /// On screen on a desktop (Mission Control Space) some display is showing, not one the user has left (bug-1930).
    var isOnShowingDesktop: Bool { window.map { $0.isVisible && $0.isOnActiveSpace } == true && !debugOffActiveSpace }

    /// How the window last went out of sight, for what brings its video home (WindowCoverage.Leaving).
    var leaving: WindowCoverage.Leaving?

    var frameSaveWork: DispatchWorkItem?

    /// Asked to close in full screen, the window is on its way out of it (bug-1238).
    var leavingFullScreenToClose = false

    /// ⌘Q put Pesto in the menu bar (bug-231): the window is out of sight and its pages are closed, as
    /// on a quit; the tabs stay. No page opens until `bringBack`.
    var isPutAway = false

    var fullScreenExit: NSObjectProtocol?

    var afterFullScreen: (() -> Void)?

    /// Pesto's own way into full screen, one at a time (bug-1289).
    var fullScreenEntry = FullScreenEntry()

    /// Arc's floating sidebar lives in its own panel above the page windows (see FloatingSidebarController).
    var floatingSidebar: FloatingSidebarController?

    /// Arc fades the page under a Peek to 28 % over the window's background, its sidebar as it is;
    /// Pesto also draws it back a little unless it fills the window edge to edge (bug-221).
    /// `PeekVeil` says which Peek it is veiled for, so a Peek that ended early never veils it and
    /// one whose close already fades it back doesn't snap that fade.
    var peekVeil = PeekVeil()

    /// The background-tab toasts this window showed, for pesto.log (test background-tab-toast).
    var backgroundTabToasts = 0

    /// The tabs the toast up now announced, oldest first: a click opens the newest (BackgroundTabToast.clickOpens).
    var announcedBackgroundTabs: [UUID] = []

    /// The link status bubble's panel, over the focused page's bottom left and always
    /// click-through: a click on a link under the bubble goes to the page. Anything clickable over
    /// the page gets its own panel just its size (the find bar). Only the bubble's strip, not
    /// the page: screenshot apps take the front window under the pointer, and a page-sized clear
    /// panel made every shot of the page blank white (bug-346).
    var overlayPanel: NSPanel?

    var findPanel: FindBarPanel?

    /// The tab selected when the find bar opened.
    var findTabID: UUID?

    /// The find bar went away because that tab was switched away from, and comes back with it.
    var findParked = false
    /// ChildWindowRaise (bug-1774): the panels wait to go back on top until the window is on the Space in front again.
    var overlayRaiseWaits = false

    /// ⌘F waiting for the page's selection (FindCommand.selectionWait); a newer ⌘F replaces it.
    var findSelectionWait: ScheduledWork?
    var findScheduler: Scheduler = LiveScheduler.shared

    /// The space whose pages the last refresh put on screen: a refresh for another space is a space switch (bug-703).
    var pagesShownForSpace: UUID?

    /// The focused page's screen rect the find panel was last placed on.
    var lastFindPage: NSRect?

    /// The focused pane's ring while its page is in a window of its own (DevTools docked in it):
    /// that window covers the card, and the card's ring with it (bug-178).
    var ringPanel: NSPanel?

    /// Page area per visible tab, window coordinates (one entry per pane).
    var lastPaneFrames: [UUID: NSRect] = [:]

    /// While a divider is dragged the page windows follow every mouse move.
    var pageWindowsFollowLive = false

    /// Page windows drawing once, hidden, so their last frame lets go of an evicted page (bug-195).
    var releasingFrames: Set<UUID> = []

    /// The tab whose embedded page should take keyboard focus once it is in its card.
    var embedFocusTab: UUID?

    var devToolsTreeDumps = 0

    /// The Peek closed last over this window and the tab it came from: Arc's ⇧⌘T brings it back
    /// when nothing was archived after it.
    var closedPeek: (url: String, tabID: UUID?, at: Date)?

    /// The drag of the sidebar's edge in progress (bug-287), and whether it has hidden the sidebar.
    private var sidebarResize: SidebarResize?

    private var hiddenByResize = false

    /// Until when the floating sidebar stays out for an extension's popup it asked for: Chrome shows the
    /// popup a moment after the click (up to the 3 s ExtensionActions waits), and the pointer, over the
    /// Site Control Center that just closed, would send the sidebar away meanwhile (bug-531).
    var floatingSidebarPopupHold: Date?

    /// When the ring of the "+" a swipe past the last space brings out became full, while it is.
    var newSpaceFullSince: CFTimeInterval?

    /// When ⌃Space slid the hidden sidebar out, while that reveal still holds it (bug-1094).
    var floatingRevealedAt: Date?

    /// ⌃Space slid the hidden sidebar out and it hasn't gone back since: Esc or a click outside it sends it back (bug-1094).
    var floatingOpenedByKey = false

    /// What had the keys when ⌃Space's ring took them (SidebarKeyRing, bug-1387): Esc gives them back.
    weak var keyRingResponder: NSResponder?

    var captureOverlay: CaptureOverlay?

    var captureRequest: (id: UUID, window: NSWindow)?

    /// ⌘E slid the hidden sidebar out and the Site Control Center opens from it once it is there (bug-995).
    var siteControlsComing = false

    let siteControlCenter = SiteControlCenterPopover()

    let developerExtensions = DeveloperExtensionsPopover()

    /// The space the Site Control Center was opened in.
    var siteControlCenterSpaceID: UUID?

    // MARK: Wiring

    private func wireActions() {
        sidebarActions.titleBarDoubleClick = { [weak self] in (self?.window as? PestoWindow)?.performTitleDoubleClickAction() }
        sidebarActions.openCommandBar = { [weak self] mode in
            // A click on the address field while it shows a Peek edits the Peek's address, as ⌘L there does (bug-648).
            if mode == .editURL, let peek = self?.sidebarPeek { peek.openCommandBar() } else { self?.openCommandBar(mode) }
        }
        sidebarActions.newTabInGroup = { [weak self] group in self?.openCommandBar(.newTab, group: group) }
        sidebarActions.openAddressPanel = { [weak self] mode in
            if mode == .editURL, let peek = self?.sidebarPeek { peek.openCommandBar() } else { self?.openCommandBar(mode, fromSidebarAddress: true) }
        }
        sidebarActions.closeTab = { [weak self] id in self?.closeTab(id, asking: true) }
        sidebarActions.closeTabFromItsMenu = { [weak self] id in self?.closeTab(id, fromItsMenu: true, asking: true) }
        sidebarActions.archiveTab = { [weak self] id in self?.archiveTabAsking(id) }
        sidebarActions.clearToday = { [weak self] space in self?.clearToday(space, fromSidebar: true) }
        sidebarActions.moveBlankWindow = { [weak self] space in
            guard let self else { return }
            self.app.moveBlankWindow(self, toSpace: space)
        }
        sidebarActions.tearOffTab = { [weak self] id, point in
            guard let self else { return }
            self.app.tearOffTab(id, at: point, from: self)
        }
        // The sidebar's ← → ↻ act on the Peek its address field shows (bug-648), else on the tab.
        // The click made this window key: the keys go back to the Peek, so ⌘[ and ⌘R carry on there.
        // ⌘-click opens the page that way in a new tab instead (bug-797).
        sidebarActions.goBack = { [weak self] in
            guard let self else { return }
            guard let peek = self.sidebarPeek else { self.commandClicked ? self.openHistoryInNewTab(.back) : self.goBack(); return }
            peek.goBack()
            peek.focusPage()
        }
        sidebarActions.goForward = { [weak self] in
            guard let self else { return }
            guard let peek = self.sidebarPeek else {
                if self.commandClicked { self.openHistoryInNewTab(.forward) } else { self.currentBrowser?.goForward() }
                return
            }
            peek.browser?.goForward()
            peek.focusPage()
        }
        sidebarActions.showBackForwardMenu = { [weak self] tab, direction, anchor in
            self?.showBackForwardMenu(tab: tab, direction: direction, anchor: anchor)
        }
        sidebarActions.reload = { [weak self] in
            let peek = self?.sidebarPeek
            // ⌘-click duplicates the tab instead (bug-1149); not a Peek's page, which has no tab of its own.
            if peek == nil, let self, self.currentBrowser?.showsPageLoading == false,
               self.duplicateIfCommandClickedReload(self.browsers.visibleTabID) { return }
            guard let b = peek?.browser ?? self?.currentBrowser else { return }
            b.showsPageLoading ? b.stopLoading() : b.reload()
            peek?.focusPage()
        }
        sidebarActions.newSpace = { [weak self] in self?.beginSpaceCreation() }
        sidebarActions.newSpaceWith = { [weak self] ids in
            self?.beginSpaceCreation { space in
                guard let self else { return }
                for id in PickedTabsMenu.moveOrder(ids.map { ($0, self.store.isPinned($0)) }) {
                    self.store.moveTab(id, toSpace: space, window: self.windowID)
                }
                self.sidebarUI.clearPicks()
            }
        }
        sidebarActions.changeSpaceIcon = { [weak self] s, anchor in self?.showSpaceIconPicker(space: s, anchor: anchor) }
        sidebarActions.renameSpace = { [weak self] s in self?.showRenameSpaceDialog(space: s) }
        sidebarActions.deleteSpace = { [weak self] s in self?.app.confirmDeleteSpace(s, in: self?.window) }
        sidebarActions.toggleSidebar = { [weak self] in self?.toggleSidebar() }
        // Restoring an archived tab: a toast says where it went and shows it when clicked.
        sidebarActions.restoreArchived = { [weak self] id in
            guard let self, let tab = self.store.restoreArchived(id, select: false) else { return }
            self.toastRestoredTab(tab.id)
        }
        sidebarActions.resetPinnedTab = { [weak self] id in self?.resetPinnedTab(id) }
        sidebarActions.dropPeeks = { [weak self] id in self?.dropPeeks(from: id) }
        sidebarActions.shareTabInstead = { [weak self] id in self?.shareTabInstead(id) }
        sidebarActions.separatePinnedTab = { [weak self] id in self?.separatePinnedTab(id) }
        sidebarActions.separateFavorite = { [weak self] id in self?.separateFavorite(id) }
        sidebarActions.editPinnedURL = { [weak self] id in self?.editPinnedURL(id) }
        sidebarActions.showToast = { [weak self] in self?.showToast($0) }
        sidebarActions.openURL = { [weak self] url in
            guard let self else { return }
            self.store.createTab(url: url, window: self.windowID)
        }
        sidebarActions.loadTyped = { [weak self] typed in
            guard let self else { return }
            let t = typed.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !t.isEmpty else { return }
            self.loadInSelectedTab(SuggestionEngine.looksLikeURL(t) ? SuggestionEngine.urlFromInput(t) : self.commandBar.engine.searchURL(t))
        }
        sidebarActions.commitAddress = { [weak self] typed in
            guard let self else { return }
            // Edited in place while the field shows a Peek: the Peek loads it (bug-648).
            if let peek = self.sidebarPeek {
                if case .load(let url) = SidebarAddressEdit.commit(typed: typed, currentURL: peek.currentURL, pinned: false,
                                                                   searchURL: self.commandBar.engine.searchURL) {
                    peek.navigate(url)
                }
                return
            }
            guard let id = self.selectedTabID else { return }
            self.commitAddress(typed, in: id)
        }
        sidebarActions.commitTabAddress = { [weak self] id, typed in self?.commitAddress(typed, in: id) }
        sidebarActions.openTyped = { [weak self] typed in
            guard let self else { return }
            let t = typed.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !t.isEmpty else { return }
            self.store.createTab(url: SuggestionEngine.looksLikeURL(t) ? SuggestionEngine.urlFromInput(t) : self.commandBar.engine.searchURL(t), window: self.windowID,
                                 fresh: true)
        }
        sidebarActions.focusPane = { [weak self] id in
            guard let self, self.selectedTabID != id else { return }
            self.store.selectTab(id, window: windowID)
        }
        sidebarActions.toggleReader = { [weak self] id in self?.toggleReader(id) }
        sidebarActions.closePane = { [weak self] id in self?.closeSplitPane(id) }
        sidebarActions.minimizePane = { [weak self] id in self?.minimizeSplitPane(id) }
        sidebarActions.addNotePane = { [weak self] in self?.addNotePane() }
        sidebarActions.separatePane = { [weak self] id in self?.separatePane(id) }
        sidebarActions.applySplitLayout = { [weak self] preset, id in self?.applySplitLayout(preset, main: id) }
        sidebarActions.swapPanes = { [weak self] a, b in self?.swapSplitPanes(a, b) }
        sidebarActions.movePane = { [weak self] id, point in self?.movePane(id, toScreen: point) }
        sidebarActions.refreshIgnoresCache = { [weak self] in
            guard let self, let url = self.selectedTabID.flatMap({ self.store.item($0)?.tab?.url }) else { return false }
            return self.store.settings.refreshesIgnoringCache(url: url)
        }
        sidebarActions.setRefreshIgnoresCache = { [weak self] on in
            guard let self, let url = self.selectedTabID.flatMap({ self.store.item($0)?.tab?.url }) else { return }
            self.store.settings.setRefreshIgnoresCache(on, url: url)
        }
        sidebarActions.paneNavigate = { [weak self] id, what in
            guard let self else { return }
            if self.selectedTabID != id { self.store.selectTab(id, window: windowID) }
            guard let b = self.browsers.runtime(for: id)?.browser else { return }
            switch what {
            case "goBack": self.commandClicked ? self.openHistoryInNewTab(.back, from: id) : self.goBack(id)
            case "goForward": self.commandClicked ? self.openHistoryInNewTab(.forward, from: id) : b.goForward()
            case "reload":
                if b.showsPageLoading { b.stopLoading() } else if self.duplicateIfCommandClickedReload(id) {} else if self.store.settings.refreshesIgnoringCache(url: b.currentURL) { b.reloadIgnoringCache() } else { b.reload() }
            default: break
            }
        }
        sidebarActions.editDeveloperAddress = { [weak self] text, caret in
            guard let self else { return }
            self.openCommandBar(.editURL)
            guard self.commandBar.isOpen, self.commandBarOverDeveloperBar else { return }
            self.commandBar.typeIn(text, caret: caret)
        }
        sidebarActions.editPaneURL = { [weak self] id in
            guard let self else { return }
            if self.selectedTabID != id { self.store.selectTab(id, window: windowID) }
            self.openCommandBar(.editURL)
        }
        // Toolbar buttons are ~34 pt wide and the click lands near the middle: the popup's
        // right edge lines up with the button's (Chrome anchors popups that way).
        sidebarActions.runExtension = { [weak self] id in
            guard let self else { return }
            let button = Self.extensionButtonUnderPointer()
            // A pin in the sidebar's grid (toolbar hidden) hangs its popup under its own button; one in
            // a bar above the page (the toolbar, a split pane's, the developer bar) under that bar.
            let inBar = button.map { self.isInPaneBar($0) } ?? false
            // A pin in the address field while it shows a Peek runs on the Peek's page, its popup under the pin (bug-1891).
            if !inBar, let peek = self.sidebarPeek {
                return peek.runExtension(id, hangingFrom: NSPoint(x: button?.maxX ?? NSEvent.mouseLocation.x + 17,
                                                                 y: button?.minY ?? NSEvent.mouseLocation.y - 14))
            }
            self.runExtensionAction(id, buttonRightX: button?.maxX ?? NSEvent.mouseLocation.x + 17,
                                    buttonBottomY: inBar ? self.toolbarBottomOnScreen()?.y
                                        : self.store.settings.showToolbar == false ? button?.minY : nil,
                                    triggerFrame: button)
        }
        sidebarActions.toggleExtensionsPanel = { [weak self] in self?.toggleExtensionsPanel() }
        sidebarActions.toggleDownloadsPanel = { [weak self] in self?.toggleDownloadsPanel() }
        sidebarActions.toggleAddPanel = { [weak self] in self?.toggleAddPanel(from: $0) }
        sidebarActions.showExtensionsMenu = { [weak self] in self?.showToolbarExtensionsMenu() }
        sidebarActions.showSiteSettings = { [weak self] pane, anchor in
            if let pane { self?.focusPaneNow(pane) }
            self?.showToolbarExtensionsMenu(from: anchor, inToolbar: true)
        }
        sidebarActions.showBlockedPopups = { [weak self] id, anchor in self?.showBlockedPopups(id, from: anchor) }
        // A press on the sidebar's empty space closes the Site Control Center itself (bug-1514): reported as staying open
        // on macOS 27, where only a click on the page closed it; AppKit's transient close did it on 26.
        sidebarActions.pressEmptySpace = { [weak self] in
            guard let self, self.siteControlCenter.isShown else { return }
            PestoLog.note("site controls closed by a press on the sidebar's empty space")
            self.siteControlCenter.close()
        }
        sidebarActions.paneRunExtension = { [weak self] pane, id in
            guard let self else { return }
            self.focusPaneNow(pane)
            self.sidebarActions.runExtension(id)
        }
        sidebarActions.showDeveloperExtensions = { [weak self] pane, anchor in
            if let pane { self?.focusPaneNow(pane) }
            self?.showDeveloperExtensions(from: anchor)
        }
        sidebarActions.paneExtensionsMenu = { [weak self] pane in
            self?.focusPaneNow(pane)
            self?.showToolbarExtensionsMenu()
        }
        // Popups from an extension's shortcut or chrome.action.openPopup() hang where the
        // menu bar's do: under the extension's toolbar button, else at the card's right end.
        // Arc puts every popup in one place, whatever opened it.
        // Arc's titled window, or a popover on the button (Settings ▸ Extensions ▸ Popups, bug-1379), read as each opens.
        ExtensionPopupWindow.style = { [weak app] in
            ExtensionPopupStyle(attachedToIcon: app?.store.settings.extensionPopupsAttachedToIcon == true)
        }
        ExtensionActions.shared.watchPopups { [weak app] id in
            // The window in use is Pesto's main window or one of its children at any depth: a popup Chrome opens
            // (chrome.action.openPopup()) is key itself, a child of the page's host strip, a child of the window.
            guard let main = app?.main, let window = main.window, var key = NSApp.keyWindow else { return nil }
            while key !== window {
                guard let parent = key.parent else { return nil }
                key = parent
            }
            return main.extensionPopupAnchor(id)
        }
        // Chromium's install and removal prompts come without a parent window (bug-349): they hang
        // over the browser window in use, where a sheet does.
        // Chrome's toolbar bubbles (a device chooser, "Save password?") go centred on the page in use, as Arc's (bug-1513).
        ChromiumDialogs.start(owner: { [weak app] in app?.main?.window }, page: { [weak app] window in
            guard let app else { return nil }
            let view = app.mainWindows.first { $0.window === window }?.currentBrowser?.containerView
                ?? app.littleWindows.first { $0.window === window }?.browser?.containerView
            return view.flatMap { v in v.window.map { $0.convertToScreen(v.convert(v.bounds, to: nil)) } }
        })
        ExtensionActions.shared.watchActions { [weak app] in
            app?.mainWindows.flatMap { $0.browsers.runtimes.values.map { (tab: $0.tabID, browser: $0.browser) } } ?? []
        }
        ExtensionActions.shared.sidePanelHandler = { [weak app] request, tab in
            guard let app else { return }
            ExtensionSidePanelController.route(request, tab: tab, app: app)
        }
        browsers.nowPlaying = sidebarUI.nowPlaying
        sidebarUI.nowPlaying.perform = { [weak self] id, action in
            guard let self else { return }
            switch action {
            case .show:
                store.selectTab(id, window: windowID)
                window?.makeKeyAndOrderFront(nil)
            case .toggleMute:
                store.setMuted(id, !(store.item(id)?.tab.map(store.settings.isMuted) ?? false))
                app.applyMutes()
            default:
                browsers.performNowPlaying(id, action)
            }
        }
        sidebarActions.performAction = { [weak self] id in
            if id.hasPrefix("openInSplit:"), let uuid = UUID(uuidString: String(id.dropFirst(12))) {
                self?.openTabInSplit(uuid)
            } else if id.hasPrefix("addSplitView:"), let uuid = UUID(uuidString: String(id.dropFirst(13))) {
                self?.addSplitPane(beside: uuid)
            } else if id.hasPrefix("find:"), let uuid = UUID(uuidString: String(id.dropFirst(5))) {
                self?.showFindBar(on: uuid)
            } else if id.hasPrefix("renameFavorite:"), let uuid = UUID(uuidString: String(id.dropFirst(15))) {
                self?.showRenameTabDialog(uuid)
            } else if id.hasPrefix("castTab:"), let uuid = UUID(uuidString: String(id.dropFirst(8))) {
                self?.castTab(uuid)
            } else if id.hasPrefix("unloadTab:"), let uuid = UUID(uuidString: String(id.dropFirst(10))) {
                self?.unloadTab(uuid)
            } else if id.hasPrefix("muteTab:") {
                self?.app.applyMutes()
            } else if id == "copyURL", let peek = self?.sidebarPeek {
                // The address field's link button while the field shows a Peek copies the Peek's (bug-648).
                peek.copyURL()
            } else {
                self?.app.perform(id)
            }
        }
        commandBar.onCommit = { [weak self] s, typed, mode in self?.handleCommit(s, typed: typed, mode: mode) }
        commandBar.onOpenInBackground = { [weak self] s, typed in self?.openInBackground(s, typed: typed) ?? false }
        commandBar.onOpenInSplit = { [weak self] s, typed in self?.openInSplit(s, typed: typed) ?? false }
        commandBar.onClose = { [weak self] in self?.hideCommandPanel() }
    }

    // MARK: Protected videos on mixed sites

    func browserManagerDidLoadFormPage(_ browser: PestoBrowser) { app.watchVerificationFields(in: browser) }

    /// Chromium's extension install prompt for a page of this window (bug-998): Pesto's sheet over it.
    func browserManagerAsksExtensionInstall(_ prompt: [String: Any], icon: NSImage?, acceptDelay: TimeInterval,
                                            answer: @escaping (Bool) -> Void) -> (() -> Void)? {
        guard let window else { return nil }
        return app.askExtensionInstall(prompt, icon: icon, over: window, acceptDelay: acceptDelay, answer: answer)
    }

    /// Chromium's "Save password?" for a page of this window (bug-1513): Arc's sheet over it.
    func browserManagerAsksPasswordSave(_ prompt: [String: Any],
                                        answer: @escaping (PasswordSavePrompt.Answer) -> Void) -> (() -> Void)? {
        guard let window else { return nil }
        return app.askPasswordSave(prompt, over: window, answer: answer)
    }

    // MARK: Split view

    /// Arc's "Add Split View" (⌃⇧=): a new empty pane opens after the focused
    /// one, with the command bar ready to fill it.
    func addSplitPane() {
        guard let current = selectedTabID else { openCommandBar(.newTab); return }
        if store.paneTabIDs(for: current).count >= store.splitPaneLimit {
            showToast(.cannotAddPane)
            return
        }
        // At the end of the split, whichever pane has focus, as in Arc (bug-1112). The new pane is this window's open one,
        // also while another window is in use (a sidebar tab's card, addSplitPane(beside:)).
        guard store.addEmptyPane(nextTo: current, placement: .end, window: windowID) != nil else { return }
        refresh()
        openCommandBar(.editURL)
    }

    /// Add Right Split and Add Bottom Split (⇧⌘↑, ⇧⌘↓): a new empty pane beside the focused one, where a page dropped on
    /// that edge of it would go, with the command bar ready to fill it.
    func addSplitPane(on side: SplitDropProposal.Side) {
        guard let current = selectedTabID else { openCommandBar(.newTab); return }
        let panes = store.paneTabIDs(for: current)
        let orientation = store.splitContaining(current)?.split?.orientation ?? .horizontal
        guard let index = panes.firstIndex(of: current),
              let target = SplitDropProposal.beside(index, on: side, ids: panes, orientation: orientation, paneLimit: store.splitPaneLimit,
                                                    stacking: PageSplitDrop.stacking(store: store, shell: shell), lines: shell.shownStackLines),
              PageSplitDrop.drop(.link(.init(url: "", title: "")), at: target, panes: panes, splitOrientation: orientation,
                                 store: store, window: windowID) != nil else {
            showToast(.cannotAddPane)
            return
        }
        refresh()
        openCommandBar(.editURL)
    }

    /// A sidebar tab card's Add Split View (TabHoverCardController): the pane joins that tab in this window, as Open in
    /// Split View acts in its own, also while the window is behind the one in use.
    func addSplitPane(beside id: UUID) {
        if selectedTabID != id { store.selectTab(id, window: windowID) }
        addSplitPane()
    }

    /// asks while the setting is on, also while the window is behind the one in use. Kept out of the find bar's own methods,
    /// which scripts/test-ask-on-page-service.sh compiles on their own.
    func showFindBar(on id: UUID) {
        store.selectTab(id, window: windowID)
        showFindBar()
    }

    /// A sidebar tab's Cast… (Pesto's row, not Arc's): the tab shows, then Chrome's Cast dialog opens for its
    /// page, as View ▸ Cast… does for the tab in front. A sleeping tab's page is made by the refresh.
    func castTab(_ id: UUID) {
        if selectedTabID != id {
            store.selectTab(id, window: windowID)
            refresh()
        }
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            let browser = app.runtime(for: id)?.browser ?? currentBrowser
            if browser?.runChromeCommand("IDC_ROUTE_MEDIA") != true { showToast(.nothingToCast) }
        }
    }

    /// Arc's "Open in Split View" on a sidebar tab: that tab joins the open one in a split, as the
    /// command bar's split row does with a tab it lists.
    func openTabInSplit(_ id: UUID) {
        guard let current = selectedTabID, current != id, store.item(current)?.isEmptyTab == false else { return }
        if store.paneTabIDs(for: current).contains(id) { store.selectTab(id, window: windowID); return }
        guard store.paneTabIDs(for: current).count < store.splitPaneLimit else { showToast(.cannotAddPane); return }
        let split = store.splitContaining(current).map { sp in store.addToSplit(sp.id, tabID: id, at: nil); return store.item(sp.id) }
            ?? store.createSplit(with: [current, id], at: current)
        store.selectTab(split.flatMap { store.paneID(for: id, in: $0) } ?? id, window: windowID)
    }

    /// An open tab picked for Add Split View's empty pane (bug-645): it takes that pane's place, as a tab
    /// dropped on a pane does, and is the open pane. A pinned tab stays where it is and a copy joins.
    func fillEmptyPane(_ empty: UUID, with id: UUID) {
        guard let split = store.splitContaining(empty), let index = store.item(split.id)?.children.firstIndex(of: empty) else {
            store.selectTab(id, window: windowID)
            return
        }
        let stacks = split.split?.stacks
        store.addToSplit(split.id, tabID: id, at: index, replacing: empty)
        guard let joined = store.splitContaining(empty), let pane = store.paneID(for: id, in: joined) else {
            store.selectTab(id, window: windowID)
            return
        }
        store.selectTab(pane, window: windowID)
        closeSplitPane(empty)
        // In a stack it takes the empty pane's place there, with its size; a pane no stack lists gets a line at the end.
        if let stacks { store.setSplitStacks(split.id, stacks.replacing(empty, with: pane)) }
    }

    /// Arc's "Close this Split Pane" (⌃⇧-): the pane's tab closes like any tab;
    /// the split keeps the other panes. A pinned split's pane leaves it (closing it
    /// would only unload the whole split).
    func closeSplitPane(_ id: UUID) {
        guard store.splitContaining(id) != nil else { closeTab(id); return }
        if store.item(id)?.isEmptyTab == true || store.isPinned(id) {
            store.archiveTab(id, reason: .manual)
        } else {
            closeTab(id)
        }
    }

    /// Arc's "Separate Page from Split View": the pane becomes a normal tab again.
    func separatePane(_ id: UUID) {
        guard store.splitContaining(id) != nil else { return }
        store.separateFromSplit(id)
        store.selectTab(id, window: windowID)
    }

    /// A layout from a pane's split menu (Links ▸ "Stack panes in a split", not in Arc): the split turns to the layout's
    /// orientation, its panes go in its lines with `main` the big one, and every line and pane starts with an equal share.
    func applySplitLayout(_ preset: SplitLayoutPreset, main: UUID) {
        guard let split = store.splitContaining(main) else { return }
        if split.split?.orientation != preset.orientation { store.flipSplitOrientation(split.id) }
        store.setSplitWidthFactors(split.id, [:])
        store.setSplitGridFactors(split.id, nil)
        store.setSplitStacks(split.id, preset.stacks(split.children, main: main))
        PestoLog.note("splitLayout: \(preset.rawValue)")
    }

    /// The pane goes to a thumbnail in the split's corner and its neighbour takes the focus (SplitMinimize).
    func minimizeSplitPane(_ id: UUID) {
        guard store.minimizePane(id, window: windowID) else { showToast(.hint("The last pane stays open", "rectangle.split.2x1")); return }
        refresh()
    }

    /// How many panes of the split on screen show.
    var shownPaneCount: Int { store.visiblePaneTabIDs(in: focusedSpaceID, window: windowID).count }

    /// Add ▸ Note: a new note beside this page, or in the split's empty pane that is open.
    func addNotePane() {
        guard !isIncognito, let current = selectedTabID else { return }
        let empty = store.item(current)?.isEmptyTab == true
        guard empty || store.paneTabIDs(for: current).count < store.splitPaneLimit else { showToast(.cannotAddPane); return }
        let note = store.createTab(url: Note().url, title: Note.untitled, select: false, window: windowID)
        if empty { fillEmptyPane(current, with: note.id) } else { openTabInSplit(note.id) }
        refresh()
    }

    /// The minimized panes of the split on screen, each a picture of its page as it was last seen.
    func syncThumbnails(_ split: SidebarItem?) {
        let ids = split.map { SplitMinimize.thumbnails(store.paneTabIDs(for: $0.children[0]), minimized: $0.split?.minimized ?? [], selected: selectedTabID) } ?? []
        let kept = Dictionary(uniqueKeysWithValues: shell.thumbnails.map { ($0.tabID, $0) })
        shell.thumbnails = ids.map { id in
            let v = kept[id] ?? SplitThumbnailView(tabID: id)
            v.onRestore = { [weak self] in
                guard let self else { return }
                self.store.selectTab(id, window: self.windowID)
            }
            v.onClose = { [weak self] in self?.closeSplitPane(id) }
            let item = store.item(id)
            v.show(title: item?.isEmptyTab == true ? "New Tab" : item?.displayTitle ?? "", icon: app.favicons.image(forKey: item?.tab?.iconKey),
                   snapshot: app.runtime(for: id)?.snapshot, dark: shell.isDarkTheme)
            return v
        }
    }

    /// Two panes trade places (bug-1417); the focused pane stays focused, now in the other place.
    func swapSplitPanes(_ a: UUID, _ b: UUID) {
        guard store.swapSplitPanes(a, b) else { return }
        PestoLog.note("swap panes: \(store.item(a)?.displayTitle ?? "?") <> \(store.item(b)?.displayTitle ?? "?")")
    }

    /// A pane dragged by its bar to `point` (screen): over another pane, the two trade places (bug-1417). The dragged pane
    /// lands under the pointer, so it stays put until the pointer crosses into another pane.
    func movePane(_ id: UUID, toScreen point: NSPoint) {
        guard let window, let shell else { return }
        let local = shell.contentContainer.convert(window.convertPoint(fromScreen: point), from: nil)
        let frames = shell.paneCards.reduce(into: [UUID: CGRect]()) { $0[$1.tabID] = $1.frame }
        guard let target = SplitPaneSwap.dropTarget(at: local, dragged: id, frames: frames), target != ShellView.noTabID else { return }
        swapSplitPanes(id, target)
    }

    /// Arc's View ▸ Expand Current Split: the pane takes the window and the other panes keep the
    /// minimum width, stored as the split's width factors like a divider drag (SplitPaneLayout.expanding).
    /// Arc lays it out in one frame; a double-click on a divider or a drag brings the panes back.
    func expandSplitPane(_ id: UUID) {
        guard let split = store.splitContaining(id) else { return }
        let factors = SplitPaneLayout.expanding(id, in: store.paneTabIDs(for: id))
        store.setSplitWidthFactors(split.id, factors.mapValues { Double($0) })
    }

    func cycleSplitPane(_ delta: Int) {
        guard let current = selectedTabID else { return }
        let panes = store.visiblePaneTabIDs(in: focusedSpaceID, window: windowID)
        guard panes.count > 1, let idx = panes.firstIndex(of: current) else { return }
        let n = panes.count
        store.selectTab(panes[((idx + delta) % n + n) % n])
    }

    /// ⌃⌘ and an arrow: the pane on that side of the focused one, as the split shows now (SplitPaneFocus). At the
    /// split's edge, or with one pane in full screen over the others, the focus stays.
    func focusSplitPane(_ direction: SplitPaneFocus.Direction) {
        guard let current = selectedTabID, store.paneTabIDs(for: current).count > 1, !shell.contentFullscreen,
              let next = SplitPaneFocus.neighbor(of: current, direction, frames: shell.dropBaseFrames,
                                                 recent: store.recentlyShownTabs(window: windowID)) else { return }
        store.selectTab(next, window: windowID)
    }

    // MARK: BrowserManagerDelegate

    func browserManagerDidUpdate(_ tabID: UUID) {
        syncSidebarUI()
        let colors = browsers.runtimes.compactMapValues { $0.backgroundColor.isEmpty ? nil : $0.backgroundColor }
        if colors != shell.pageColors { shell.pageColors = colors }
        syncReaders()
        let bars = toolbarColors(panes: shell.paneIDs)
        if bars != shell.toolbarColors { shell.toolbarColors = bars }
        if tabID == browsers.visibleTabID { window?.title = store.item(tabID)?.displayTitle ?? "Pesto" }
    }

    /// Each live page's and each pane's bar colour, by PaneToolbarView's rule (ToolbarColor):
    /// a pane shows before browsers.show creates its page, so it falls back to what the tab remembers.
    func toolbarColors(panes: [UUID]) -> [UUID: String] {
        var bars: [UUID: String] = [:]
        for id in Set(browsers.runtimes.keys).union(panes) {
            bars[id] = store.settings.toolbarBackground(macDark: SystemAppearance.shared.isDark, reported: browsers.runtime(for: id)?.themeColor, remembered: store.item(id)?.tab?.themeColor,
                                        canvas: ToolbarSampler.canvasHex)
        }
        return bars
    }

    func browserManager(statusMessage: String, tabID: UUID?) {
        // Over the pane of the link, not the focused one (bug-1771); kept as the preview goes, so it goes where it was.
        if !statusMessage.isEmpty { linkPreviewTabID = tabID }
        overlay.status = statusMessage
        shell.statusPaneID = linkPreviewTabID
        // The preview's strip comes and goes with the preview, which waits and fades (statusBubble.onScreenChanged, bug-1811).
        shell.statusExpanded = overlay.statusExpanded
        shell.layoutContentChildren()
        placeLinkPreviewPanel()
    }
    func browserManager(findState state: PageSearch.FindState) {
        if debugFindResults { logFindState() }
        guard overlay.findVisible else { return }
        overlay.findMatchCount = state.count
        overlay.findActiveMatch = state.activeMatch
    }

    /// A link loaded another page under the open find bar: the bar searches it for its words, as typing them would.
    func browserManager(findPageLoaded tabID: UUID) {
        guard FindAfterLoad.searchesAgain(loaded: tabID, barShown: overlay.findVisible, barTab: findTabID,
                                          shownTab: browsers.visibleTabID, query: overlay.findQuery,
                                          findsWhileTyping: true) else { return }
        find(overlay.findQuery, forward: true)
    }

    /// The bar's tab changed address (another page, or an anchor on it): the bar closes, as Arc's does, and one waiting for
    /// the tab to come back goes too (bug-2149). A reload keeps it.
    func browserManager(findPageLeft tabID: UUID) {
        guard tabID == findTabID else { return }
        if overlay.findVisible { hideFindBar() } else { findParked = false }
    }

    func browserManager(findAction action: PestoFindAction) {
        if debugFindResults { PestoLog.note("find nativeAction=\(action.rawValue)") }
        switch action {
        case .show: showFindBarForCommand()
        case .next: findNext(forward: true)
        case .previous: findNext(forward: false)
        @unknown default: break
        }
    }

    /// For tests: Chromium's report that a download finished reaches the window that much
    /// later, as under an engine build's load, so the watchdog ends the download from its file first (bug-1948).
    static var debugFinishLate: TimeInterval = 0
    /// A report Pesto makes (the watchdog's) or hands on late itself, not one straight from Chromium.
    private var reportFromPesto = false

    func browserManager(download: PestoDownloadInfo) {
        guard !isTornDown else { return }
        if Self.debugFinishLate > 0, download.state == .complete, !reportFromPesto {
            DispatchQueue.main.asyncAfter(deadline: .now() + Self.debugFinishLate) { [weak self] in
                guard let self else { return }
                self.reportFromPesto = true
                self.browserManager(download: download)
                self.reportFromPesto = false
            }
            return
        }
        let sourceTab = browsers.downloadSourceTab
        let sourceBrowser = sourceTab.flatMap { browsers.runtime(for: $0)?.browser }
        defer { if let sourceTab, onlyDownloads(sourceTab, download) { closeTabThatOnlyDownloads(sourceTab, download) } }
        if download.state == .removed {
            // Chrome dropped it from its own list: an extension took it over (Free Download Manager cancels and erases
            // each download it takes) or chrome://downloads removed it. Its row goes (bug-1382). Ids only,
            // never the file.
            PestoLog.note("Download \(download.identifier) removed from Chrome's list")
            DownloadHistory.shared.removedByChrome(id: download.identifier)
            downloadWatchdog.refresh()
            return
        }
        let name = (download.fullPath as NSString).lastPathComponent.isEmpty ? download.suggestedName : (download.fullPath as NSString).lastPathComponent
        let known = DownloadHistory.shared.live.first { $0.id == download.identifier }
        let inserted = !downloadWatchdog.ids.contains(download.identifier)
        if download.state == .inProgress, inserted || (known?.path.isEmpty != false && !download.fullPath.isEmpty) {
            // Each step once, for a diagnostics report (bug-491). Ids and sizes only, never the file.
            PestoLog.note("Download \(download.identifier) \(inserted ? "started" : "got its file name"): "
                + "\(download.fullPath.isEmpty ? "no file name yet" : "has its file name"), \(download.receivedBytes) of \(download.totalBytes) bytes")
        } else if download.state == .cancelled || download.state == .interrupted, known?.running == true {
            PestoLog.note("Download \(download.identifier) \(download.state == .cancelled ? "cancelled" : "failed"): \(download.receivedBytes) of \(download.totalBytes) bytes")
        }
        if inserted { ChromeDownloadAnimation.suppress() }
        // A download asking where to save flies, and is listed, once the panel has given it a place, never on Cancel
        // (bug-1645). Chrome's own list doesn't show a download without one either.
        let asks = sourceBrowser.map { DownloadDestinations.location(profileID: DownloadDestinations.profileID(
            profilePath: $0.isIncognito ? nil : $0.profilePath)).askWhereToSave } ?? false
        let placed = DownloadBin.flies(asksWhereToSave: asks, hasFileName: !download.fullPath.isEmpty)
        if placed, flownDownloads.insert(download.identifier).inserted {
            flyDownload(download)
        }
        // Progress and failures show in the downloads list, as in Arc (it has no download toast).
        if placed {
            DownloadHistory.shared.report(id: download.identifier, name: name, path: download.fullPath, received: download.receivedBytes,
                                          total: download.totalBytes, percent: download.percent, complete: download.state == .complete,
                                          cancelled: download.state == .cancelled, failed: download.state == .interrupted,
                                          paused: download.paused, incognito: isIncognito, url: download.url)
        }
        if download.state == .complete, !download.fullPath.isEmpty, finishedDownloads.insert(download.identifier).inserted {
            DownloadHistory.shared.add(path: download.fullPath, profile: browsers.downloadSourceTab.map(store.profileDirectoryName(item:)) ?? profileDirectoryName,
                                       incognito: isIncognito)
            // The address's scheme only, never the file: tests wait for this line.
            PestoLog.note("Download finished from a \(URL(string: download.url)?.scheme ?? "unknown"): address")
        }
        downloadWatchdog.report(download.identifier, active: placed && download.state == .inProgress && !download.paused)
    }

    private func onlyDownloads(_ tab: UUID, _ download: PestoDownloadInfo) -> Bool {
        guard let browser = browsers.runtime(for: tab)?.browser else { return false }
        return PeekDownload.closesTab(pinned: store.isPinned(tab), pageCommitted: browser.hasCommittedLoad, canGoBack: browser.canGoBack,
                                      navigationStarts: browser.navigationStarts,
                                      placed: download.state != .inProgress || !download.fullPath.isEmpty)
    }

    /// A turn later: Chromium is still telling of the download, with the page in hand.
    private func closeTabThatOnlyDownloads(_ tab: UUID, _ download: PestoDownloadInfo) {
        DispatchQueue.main.async { [weak self] in
            guard let self, !self.isTornDown, self.onlyDownloads(tab, download) else { return }
            PestoLog.note("tab \(tab.uuidString.prefix(8)): its link only downloads, the blank tab closes")
            self.store.archiveTab(tab, reason: .manual)
            // ⇧⌘T would download it again.
            self.store.removeFromArchive(tab)
        }
    }

    lazy var downloadWatchdog = DownloadWatchdog(history: .shared) { [weak self] t, ending, size in
        guard let self else { return }
        let state: PestoDownloadState = ending == .complete ? .complete : .cancelled
        let info = PestoDownloadInfo()
        info.identifier = t.id
        // Its address too: under load Chromium's own "finished" came after this one, which had none (bug-1948).
        info.url = t.url
        info.fullPath = t.path
        info.suggestedName = t.name
        info.totalBytes = t.total
        info.receivedBytes = size
        info.percent = state == .complete ? 100 : t.percent
        info.state = state
        self.reportFromPesto = true
        self.browserManager(download: info)
        self.reportFromPesto = false
    }

    /// Arc's download animation: a download glyph is thrown at the Downloads button from the pointer (DownloadFlight). The
    /// button shows the running downloads' ring (DownloadsButtonView).
    private func flyDownload(_ download: PestoDownloadInfo) {
        let anchor = sidebarUI.downloadsAnchors.shownFirst, host = anchor?.window
        let onSpace = window?.isOnActiveSpace == true && !debugOffActiveSpace
        let shown = host?.isVisible == true && anchor?.isHiddenOrHasHiddenAncestor == false
        // Never at a window on a Space that isn't in front: the flight's panel brought it into view (bug-1459).
        if let window, let anchor, let host,
           DownloadBin.flies(windowVisible: window.isVisible, onActiveSpace: onSpace, buttonShown: shown) {
            let glyph = host.convertToScreen(anchor.convert(anchor.bounds, to: nil))
            let landed = { [weak self, weak anchor] in
                if !ReduceMotion.isOn, let anchor { DownloadFlight.bounce(anchor) }
                self?.downloadLanded()
            }
            if ReduceMotion.isOn { landed() } else {
                DownloadFlight.launch(over: window, from: NSEvent.mouseLocation, to: NSPoint(x: glyph.midX, y: glyph.midY), landed: landed)
            }
            PestoLog.note("Download \(download.identifier) flight: thrown")
        } else {
            PestoLog.note("Download \(download.identifier) flight: none (visible=\(window?.isVisible == true ? 1 : 0) onSpace=\(onSpace ? 1 : 0) button=\(shown ? 1 : 0))")
        }
    }

    /// The open pop-up list (MainWindowController+Panels).
    var listPopover: ListPopover?
    /// The longer list Show All opened in the search panel.
    var searchPanelSection: SearchPanelList.Section?

    private var finishedDownloads: Set<UInt32> = []
    /// Downloads whose glyph flew to the button: once each, after a save panel's answer when it asks (bug-1645).
    private var flownDownloads: Set<UInt32> = []

    func browserManager(fullscreen: Bool, tabID: UUID) {
        guard let window else { return }
        // A sidebar that came out over the page's full screen goes home when the shown one comes back (bug-315).
        if !fullscreen, sidebarVisible { floatingSidebar?.hide(animated: false) }
        shell.contentFullscreen = fullscreen
        updateTitleBarFill()
        floatingSidebar?.sidebarVisibilityChanged()
        contentFullscreenTab = fullscreen ? tabID : nil
        if !fullscreen {
            keyboardLockEscape.reset()
            pendingNoticeToast = nil
        }
        let step = pageFullscreenWindow.page(fullscreen: fullscreen, windowFullscreen: window.styleMask.contains(.fullScreen),
                                             closing: isTornDown || isPutAway)
        // Arc's "To exit full screen, press ⎋.", only when the page takes the window full screen with it: none in a
        // window the user had made full screen (bug-1373). Pesto takes a page full screen itself (pesto-fullscreen-status.patch),
        // so Chrome's own notice for it never comes; it shows once the window is full screen.
        if let toast = ExclusiveAccessNotice.pageFullscreenToast(step) { pendingNoticeToast = toast }
        switch step {
        case .enter, .leave: window.toggleFullScreen(nil)
        case .stay: break
        }
    }

    /// Arc's toast for what the page took: "To exit full screen, press ⎋." or "Your cursor is hidden…", over
    /// the page it is about. In the middle of going full screen it waits for the window.
    func browserManager(exclusiveAccessToast toast: ExclusiveAccessNotice.Toast, tabID: UUID) {
        // A page full screen in its own Space: the toast is over it there.
        if let space = videoSpaceWindows[tabID] {
            PestoLog.note("page notice: \(toast.text)")
            space.toast.show(toast.message, page: space.window.contentView?.bounds ?? .zero, in: space.window)
            return
        }
        guard let window, browsers.visibleTabIDs.contains(tabID) || contentFullscreenTab == tabID else { return }
        if contentFullscreenTab == tabID, !window.styleMask.contains(.fullScreen) {
            pendingNoticeToast = toast
            return
        }
        showNoticeToast(toast)
    }

    func showNoticeToast(_ toast: ExclusiveAccessNotice.Toast) {
        PestoLog.note("page notice: \(toast.text)")
        showToast(toast.message)
    }

    /// On CEF, Chromium owned the DevTools window (embedding in our NSView tripped a Chromium CHECK
    /// on macOS). DevTools docks inside the content card (Chrome's default), to the right of the page.
    func browserManagerDevToolsHost(for tabID: UUID) -> NSView? {
        // The engine's frontend docks in the card itself (EmbeddedDevTools): no room is made beside the page.
        if EmbeddedDevTools.applies(to: browsers.runtime(for: tabID)?.browser) { return nil }
        shell.devToolsVisible = true
        shell.needsLayout = true
        shell.layoutSubtreeIfNeeded()
        return shell.devToolsHost
    }

    // MARK: Sidebar

    func toggleSidebar() {
        switch sidebarToggle {
        case .slideOver(let out):
            // Over a page in full screen the docked sidebar is out of sight: it comes out over the page, as in
            // Arc, and the saved choice stays (bug-1171).
            guard let floating = floatingSidebar else { return }
            if out { slideFloatingSidebarOutByKey(floating, why: "Toggle Sidebar over a full-screen page") } else { floating.hide(animated: true) }
        case .choose(let visible):
            // Asked for by name, the sidebar comes back whatever Focus Mode hid.
            sidebarUI.focusMode = false
            // New windows open with it as it is now, as in Arc (bug-644).
            store.chooseSidebar(visible: visible, window: windowID)
            if !sidebarVisible { floatingSidebar?.hide(animated: true) }
        }
    }

    /// View ▸ Focus Mode (PestoCore FocusMode).
    func toggleFocusMode() {
        sidebarUI.focusMode.toggle()
        if sidebarVisible { floatingSidebar?.hide(animated: true) }
        refresh()
    }

    /// What Toggle Sidebar does now (PestoCore SidebarToggle): dock or hide, or over a full-screen page slide out or back.
    var sidebarToggle: SidebarToggle {
        SidebarToggle(sidebarVisible: sidebarVisible, pageFullscreen: shell.contentFullscreen, floatingOut: floatingSidebar?.isShown == true)
    }

    // MARK: Find

    private func logFindState() {
        let state = browsers.findState
        PestoLog.note("find generation=\(state.request?.id.uuidString ?? "none") identifier=\(state.identifier.map(String.init) ?? "none") "
                    + "count=\(state.count.map(String.init) ?? "pending") ordinal=\(state.activeMatch) final=\(state.finalUpdate) "
                    + "purpose=\(state.request?.purpose == .quote ? "quote" : "ordinary")")
    }

    func showFindBar(focus: Bool = true) {
        let opening = !overlay.findVisible
        if opening { browsers.stopFinding(false) }
        overlay.findVisible = true
        findTabID = selectedTabID
        findParked = false
        // Opening finds the text again on the page in front: a fresh search, so it starts at the first match.
        if opening, !overlay.findQuery.isEmpty { find(overlay.findQuery, forward: true) }
        if focus { overlay.findFocusToken += 1 }
        shell.findVisible = true
        shell.layoutContentChildren()
        followToastPage()
        if let window, let find = findPanel {
            find.attach(to: window)
            refitFindPanel()
            if focus { find.makeKeyAndOrderFront(nil) } else { find.orderFront(nil) }
        }
    }

    func hideFindBar() {
        findParked = false
        overlay.findVisible = false
        overlay.findMatchCount = nil
        shell.findVisible = false
        browsers.stopFinding(true)
        shell.layoutContentChildren()
        followToastPage()
        if let find = findPanel, let window {
            // Typing goes back to the page, unless focus already moved elsewhere.
            let hadKeys = find.holdsFirstResponder, drawnHere = find.inWindowHost != nil
            if find.isKeyWindow, let rt = browsers.visibleRuntime {
                // The page's Chrome window (Chrome-style), else the page's view in this window (the Chromium engine).
                if let host = rt.hostWindow { host.makeKey() } else {
                    window.makeKey()
                    if let render = rt.pageViews.last.flatMap(EmbeddedPages.renderView(in:)) { window.makeFirstResponder(render) }
                }
            }
            find.detach()
            // Drawn in this window, its field had the keys the page kept beside a panel: they go back, in front or not.
            if hadKeys, drawnHere { takeKeysBack() }
        }
        currentBrowser?.setFocused(true)
    }

    /// Arc's (and Chrome's) Edit ▸ Find ▸ Use Selection to Find: the page's selection becomes the
    /// search, on the find pasteboard too as macOS apps share it, and the bar finds it.
    func useSelectionForFind() {
        readPageSelection { [weak self] selection in
            let text = (selection ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            guard let self, !text.isEmpty else { return }
            let pb = NSPasteboard(name: .find)
            pb.clearContents()
            pb.setString(text, forType: .string)
            self.showFindBar(searching: text)
        }
    }

    /// Find… (⌘F). With text selected on the page (a double-clicked word) the bar opens searching it,
    /// as Chrome's does; with none, or the page silent for FindCommand.selectionWait, it opens with the
    /// last search. The find pasteboard keeps what it had: only Use Selection to Find writes it.
    func showFindBarForCommand() {
        findSelectionWait?.cancel()
        findSelectionWait = nil
        // An empty tab has nothing to find: the bar would stand over the home page and never match.
        guard currentBrowser != nil || overlay.findVisible else { return }
        guard FindCommand.show.showsBarWithSelection(barHasKeys: findPanel?.isKeyWindow == true) else { showFindBar(); return }
        let wait = findScheduler.after(FindCommand.selectionWait) { [weak self] in
            self?.findSelectionWait = nil
            self?.showFindBar()
        }
        findSelectionWait = wait
        // The page's selection, collapsed to its start as it is read: its find then starts at the selected word.
        let asked = readPageSelection(params: FindCommand.selectionParams) { [weak self] selection in
            // Too late (the bar opened without it) or a newer ⌘F asked again: that one decides.
            guard let self, self.findSelectionWait === wait else { return }
            wait.cancel()
            self.findSelectionWait = nil
            if let query = selection.flatMap(FindCommand.query(fromSelection:)) { self.showFindBar(searching: query) }
            else { self.showFindBar() }
        }
        if !asked {
            wait.cancel()
            findSelectionWait = nil
            showFindBar()
        }
    }

    /// The bar, searching the page's selection.
    private func showFindBar(searching text: String) {
        // Typing does not search in a conversation; this explicit Find command still must.
        let needsSearch = overlay.findVisible && (overlay.findQuery == text)
        overlay.findQuery = text
        showFindBar()
        if needsSearch { find(text, forward: true) }
    }

    /// Reads the selected text of the page in front, then calls `done` with it, or with nil when another
    /// page came to the front meanwhile. False when there is no page to ask; `done` is not called then.
    @discardableResult
    private func readPageSelection(params: String = #"{"expression":"getSelection().toString()","returnByValue":true}"#,
                                   _ done: @escaping (String?) -> Void) -> Bool {
        guard let b = currentBrowser, let owner = browsers.findPageContext() else { return false }
        b.sendDevToolsMethod("Runtime.evaluate", params: params) { [weak self] result, _ in
            MainActor.assumeIsolated {
                guard let self else { return }
                guard self.currentBrowser === b, self.browsers.findPageContext() == owner else { done(nil); return }
                let o = result.flatMap { try? JSONSerialization.jsonObject(with: Data($0.utf8)) as? [String: Any] }
                done((o?["result"] as? [String: Any])?["value"] as? String ?? "")
            }
        }
        return true
    }

    /// Arc's (and Chrome's) Edit ▸ Find ▸ Jump to Selection (⌘J): the page scrolls its selection into view.
    func jumpToSelection() { PageCommands.jumpToSelection(currentBrowser) }

    func findNext(forward: Bool) {
        if !overlay.findVisible { showFindBar(); return }
        find(overlay.findQuery, forward: forward)
    }

    /// Always a follow-up find: Chromium restarts the search when the text changes, and
    /// unlike a first request that selects a match (Chrome's find bar does this while
    /// typing), so the bar shows "1/3" rather than "0/3".
    func find(_ q: String, forward: Bool) {
        browsers.find(q, forward: forward)
    }

    /// The find panel takes the card's size, its top trailing corner where it was.
    /// `followingToolbar`: the floating toolbar slides out or away, and the panel moves with it.
    private func refitFindPanel(followingToolbar: Bool = false) {
        guard let window, let find = findPanel, overlay.findVisible, let page = lastFindPage else { return }
        let frame = findPanelFrame(page: page)
        guard find.parent === window, find.frame != frame else { return }
        guard followingToolbar else { find.setFrame(frame, display: true); return }
        let out = shell.floatingToolbarCover > 0
        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = out ? ToolbarAutoHide.revealDuration : ToolbarAutoHide.hideDuration
            ctx.timingFunction = CAMediaTimingFunction(name: out ? .easeOut : .easeIn)
            find.slide(to: frame)
        }
    }

    // MARK: Sheets

    /// The import, or the welcome (UI/Onboarding): a card over this window, or on the first launch a window in its place.
    func showImport(_ mode: ImportMode) {
        if let importWindow { return importWindow.raise() }
        if mode != .firstLaunch { dismissTransientUI() }
        let controller = ImportController(store: store, favicons: app.favicons, mode: mode,
                                          onFinish: { [weak self] outcome in self?.app.importFinished(outcome, mode: mode) },
                                          onClosed: { [weak self] in self?.importWindow = nil })
        importWindow = controller
        controller.show(over: window)
    }

    /// Brings the first launch's window forward, there in place of the browser window (a Dock click).
    func raiseImport() -> Bool {
        guard let importWindow, importWindow.cardWindow == nil else { return false }
        importWindow.raise()
        return true
    }

    /// Close whatever transient UI is up (used by pesto://dismiss for scripting).
    func dismissTransientUI() {
        if let window { ExtensionPageWindow.dismiss(owner: window) }
        if let sheet = window?.attachedSheet { window?.endSheet(sheet) }
        _ = importWindow?.giveWay()
        commandBar.close()
        if overlay.findVisible { hideFindBar() }
    }

}
