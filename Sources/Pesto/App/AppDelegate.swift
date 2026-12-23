import AppKit
import Carbon.HIToolbox
import PestoEngine
import SwiftUI

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuItemValidation {
    /// The store, clock and flags; built the same way by the test hosts.
    let composition = AppComposition()
    var store: SidebarStore { composition.store }
    let bindings = KeyBindingRegistry.shared
    let favicons = FaviconCache()
    private var suggestionEngine: SuggestionEngine?
    var engine: SuggestionEngine {
        if let suggestionEngine { return suggestionEngine }
        let engine = SuggestionEngine(store: store, bindings: bindings)
        // The browser window's page in front (bug-1203): which engine the command bar offers to open it in.
        // Its extensions, as "Extension: <name>" rows (bug-1580).
        engine.extensionCommands = { [weak self] in self?.main?.extensionCommandItems ?? [] }
        suggestionEngine = engine
        return engine
    }

    /// Browser windows, one per WindowSession. Closing the last one only hides it.
    private(set) var mainWindows: [MainWindowController] = []
    /// The browser window in use: the key one, or the one last key.
    var main: MainWindowController! {
        mainWindows.first { $0.windowID == store.activeWindowID } ?? mainWindows.first
    }
    private var bootstrapped = false
    /// Pesto's windows behind another app's while Pesto comes forward for a press on Picture in Picture's window (bug-1882).
    private var pipActivationBehind: BrowserWindowsBehind?
    private var extensionCommandMonitor: Any?
    /// Extensions' start-up pages Pesto drops (bug-1558), from the launch on.
    private var startUpPages: ExtensionStartUpPages?
    /// The front window's page offered to the user's other devices through Handoff (bug-745).
    lazy var handoff = HandoffPublisher { [weak self] in self?.handoffPage() }
    private var pendingURLs: [String] = []
    /// Settings, over the browser window it was asked for in.
    var settingsWindow: BrowserCardWindow? { settingsController?.panel }
    var settingsController: SettingsWindowController?
    private var isRelaunching = false
    private lazy var extensionsMenu = ExtensionsMenu(app: self)
    lazy var extensionInstallPrompts = ExtensionInstallPrompts(clock: composition.clock)
    let passwordSavePrompts = PasswordSavePrompts()
    private lazy var spacesMenu = SpacesMenu(app: self)
    /// Windows as they went to the Dock, the last one minimized last (the reopen's pick, bug-2069).
    private let minimizedOrder = NSPointerArray.weakObjects()
    /// Arc's Little Arc windows: small, sidebar-less, disposable (see LittleWindowController).
    private(set) var littleWindows: [LittleWindowController] = [] {
        didSet { updateLittleWindowArchiveTimer() }
    }
    /// When each Little Window was last the key window, for Arc's "Archive Little Arcs after:".
    private var littleWindowLastUsed: [ObjectIdentifier: Date] = [:]
    private var littleWindowArchiveCheck: ScheduledWork?
    /// The app in use before Pesto came forward, which a Little Window opened from it goes back to (bug-430).
    private var frontmostApps = FrontmostAppHistory()

    /// Use Both's presses between OnPreKeyEvent and OnKeyEvent (bug-374).
    private var useBoth = UseBothPresses()

    // MARK: Lifecycle

    func applicationDidFinishLaunching(_ notification: Notification) { bootstrapIfNeeded() }

    // AppKit supplies a shared editor for ordinary fields, including those in Settings.
    @objc private func configureTextEditor(_ notification: Notification) {
        guard #available(macOS 15, *) else { return }
        let editor = notification.object as? NSTextView
            ?? (notification.object as? NSControl)?.currentEditor() as? NSTextView
            ?? (notification.object as? NSWindow)?.fieldEditor(false, for: nil) as? NSTextView
        editor?.writingToolsBehavior = .none
    }

    /// Settings ▸ General ▸ "Load pinned tabs when Pesto opens" (bug-1283, not in Arc): once the windows are up, every Favorite
    /// and pinned tab loads behind the open tab in the window in front (PinnedLaunchLoad), one every 0.2 s from a second
    /// after launch, so the open tab loads first and the launch doesn't stall on making many pages at once. A tab some
    /// window has loaded by then is left alone.
    private func loadPinnedTabsAtLaunch() {
        guard store.settings.loadPinnedTabsOnLaunch else { return }
        let containers = store.orderedSpaces.flatMap { [$0.favoritesContainerID, $0.pinnedContainerID] }
        let ids = PinnedLaunchLoad.tabs(in: containers) { [store] in store.item($0) }
        PestoLog.note("pinned launch load: \(ids.count) tabs")
        for (i, id) in ids.enumerated() {
            DispatchQueue.main.asyncAfter(deadline: .now() + 1 + Double(i) * 0.2) { [weak self] in
                guard let self, self.store.settings.loadPinnedTabsOnLaunch,
                      !self.mainWindows.contains(where: { $0.browsers.runtime(for: id) != nil }) else { return }
                self.main?.browsers.loadInBackground(id)
            }
        }
    }

    func bootstrapIfNeeded() {
        guard !bootstrapped else { return }
        bootstrapped = true
        NSApp.setActivationPolicy(.regular)
        if #available(macOS 15, *) {
            for name in [NSWindow.didBecomeKeyNotification, NSControl.textDidBeginEditingNotification,
                         NSText.didBeginEditingNotification] {
                NotificationCenter.default.addObserver(self, selector: #selector(configureTextEditor(_:)),
                                                       name: name, object: nil)
            }
        }
        // A crash on an Objective-C exception names it in the report: macOS 27 drops it from views that throw in
        // layout (crash-window-layout-exception).
        if !pestoInstallExceptionDiagnostics() { PestoLog.note("crash reports: AppKit's _crashOnException: changed, exceptions go unnamed") }
        // Before any window docks: window managers see one Pesto window, not its page and panels (bug-391).
        DockedWindowAccessibility.install()
        DockedWindowAccessibility.focusedWindowOverride = { PictureInPictureChrome.shared.focusedWindowForAccessibility }
        // Before Chromium opens a window: AeroSpace sorts a window once, when it first sees it.
        PictureInPictureAccessibility.install()
        SystemAppearance.shared.start()
        PageCaptures.isWindowParked = { ($0 as? LittleWindow)?.isParked == true }
        PageCaptures.resolveHostView = { browser in
            guard let host = browser.hostWindow else { return browser.containerView }
            if EmbeddedPages.isHost(host) { return EmbeddedPages.pageViews(of: host)?.last }
            return host.contentView
        }
        PointerHover.ignoreRealPointerEventsInTests()
        PowerSource.shared.start()
        ReduceTransparency.shared.start()
        DocumentPictureInPictureSpring.shared.start()
        // Take focus for PiP on an ordinary desktop only if Mission Control is already
        // configured not to switch Spaces on activation. Keep bug-1275's full-screen protection.
        PictureInPictureChrome.shared.desktopActivationBlocked = { [unowned self] leftButton in
            let elsewhere = mainWindows.filter { $0.window.map { $0.isVisible && !$0.isOnActiveSpace } ?? false }
            let fullscreen = elsewhere.contains {
                $0.window?.styleMask.contains(.fullScreen) == true || store.window($0.windowID).fullScreen
            }
            let globalSettings = UserDefaults.standard.persistentDomain(forName: UserDefaults.globalDomain)
            let switchesSpace = globalSettings?["AppleSpacesSwitchOnActivate"] as? Bool
            return PictureInPictureFront.preventsPiPActivation(hasWindowOnAnotherSpace: !elsewhere.isEmpty,
                                                               hasFullscreenWindowOnAnotherSpace: fullscreen,
                                                               switchesSpaceOnActivation: switchesSpace,
                                                               leftButton: leftButton)
        }
        // Coming forward for a press on Picture in Picture's window (bug-741), AppKit raised a browser window over the app
        // the user was in for a moment, even one that couldn't take the keyboard (24 Nov 2026), and with those
        // out of the way Settings, to stay (bug-1411): every window of Pesto's behind another app's goes back where it was as
        // the activation lands, and meanwhile none takes the keyboard or main. They stay on screen (bug-1882): taken out of
        // sight while the activation landed, the part of a browser window the other app didn't cover went away.
        PictureInPictureChrome.shared.windowsComingForward = { [unowned self] in
            // A second press before the first has landed picks its windows afresh: held back, none would count.
            PestoWindow.stayBehindWhileComingForward = false
            let behind = BrowserWindowsBehind(forPictureInPicture: NSApp.windows, stack: StackedWindow.onScreen(),
                                              displays: MainWindowController.activeDisplayBounds())
            PestoLog.note("pip: behind while Pesto comes forward: \(behind.names)")
            PestoWindow.stayBehindWhileComingForward = true
            pipActivationBehind = behind
            // `last` comes at once for a test copy behind the user's apps (HitchMonitor.background), which never takes the
            // front: it says it would, and its windows are let go.
            return { last in
                // Still in front for the window only: a click in one of them meanwhile brought it forward to stay.
                if PictureInPictureChrome.shared.isInFrontForWindow { behind.keepBehind() }
                if last { PestoWindow.stayBehindWhileComingForward = false; self.pipActivationBehind = nil }
            }
        }
        installURLEventHandler()
        observeFrontmostApp()
        PerfEngine.install(app: self)
        // The same favorites can appear in several windows and spaces, including spaces with no grid on screen.
        LiveCalendarClient.shared.favoriteKeys = { [store] in
            guard store.settings.liveCalendar else { return [] }
            var containers = Set<UUID>(), keys = Set<String>()
            for space in store.spaces.values where containers.insert(space.favoritesContainerID).inserted {
                for item in store.favoriteTabs(in: space) {
                    guard let url = item.tab?.url, let embed = CalendarPreview.embedURL(for: url) else { continue }
                    keys.insert(LiveCalendarClient.key(embed, store.profilePath(item: item.id)))
                }
            }
            return keys
        }
        HiddenPage.onClose = { [weak self] in
            self?.mainWindows
                .first { $0.browsers.runtimes.values.contains { $0.browser.isCreated && !$0.browser.isClosed } }?
                .browsers.scheduleMemoryReclaim()
        }
        PestoEngineRuntime.setChromeHosting(store.settings.chromeEngine)
        // PageScript's scripts, with the filter lists' scriptlets as the last run left them (bug-845).
        FilterPageScripts.install(table: nil)
        // WebKit pages' ad blocking, as the last run compiled it, until the lists are read again.
        startContentBlocking()
        observeGlobalShortcut()
        observeMenuBarMode()
        InstalledBundleWatcher.shared.start(app: self)
        AppUpdater.shared.start(app: self)
        buildMenus()
        store.duplicatePage = { [unowned self] source, copy in
            for window in self.mainWindows {
                guard let manager = window.browsers, let page = manager.runtime(for: source), !page.discarded else { continue }
                // Older frameworks and non-Chromium pages retain URL-only duplication.
                guard page.browser.isMember(of: PestoBrowser.self),
                      page.browser.responds(to: NSSelectorFromString("initWithFrame:url:delegate:incognito:profilePath:duplicating:"))
                else { return }
                manager.duplicatePage(page.browser, into: copy)
                return
            }
        }
        store.hasPage = { [unowned self] in self.runtime(for: $0).map { !$0.discarded } ?? false }
        // The commands of Open folders on cards and their keys only while cards are on (⌥⌘T goes to the page with them off).
        bindings.offers = { [unowned self] in TabGroupEdits.offers(action: $0, cards: self.store.settings.folderCards) }
        // On the next turn: the incognito window's own caller may still bring itself forward (bug-412).
        store.pageLeftIncognito = { [unowned self] id in
            DispatchQueue.main.async {
                let normal = self.mainWindows.first { $0.windowID == id } ?? self.useNormalWindow()
                self.store.activeWindowID = normal.windowID
                normal.showWindow(nil)
            }
        }
        // The sidebar in each profile's Chrome bookmarks (chrome://bookmarks, its Export), sent once Chromium is ready.
        bookmarksMirror = SidebarBookmarksMirror(store: store)
        // A tip takes the tones of the space its browser window is in (the sidebar may be a
        // floating panel, a child of that window).
        ArcTooltipController.shared.tones = { [unowned self] window in
            var w: NSWindow? = window
            while let x = w {
                // In the browser's appearance (View ▸ Appearance, or the Mac's), not the theme's: light in Light (bug-1100).
                if let m = mainWindows.first(where: { $0.window === x }) {
                    let dark = NSApp.effectiveAppearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
                    return TooltipTones(theme: m.focusedSpace.theme, darkAppearance: dark)
                }
                w = x.parent
            }
            return nil
        }
        NotificationCenter.default.addObserver(forName: .pestoKeyBindingsChanged, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in self?.buildMenus() }
        }
        // Saved page histories of tabs that are gone, other than the latest closed (PageHistory, bug-273).
        PageHistoryStore.shared.prune(keeping: PageHistory.kept(
            sidebarTabs: Set(store.allTabs().map(\.id)), archive: store.archive.map(\.id)))
        // Arc's "When opening Arc, restore windows from previous session", off: one window comes back.
        if !store.settings.restoreWindows { store.keepOnlyActiveWindow() }
        // Settings ▸ Advanced "When opening Pesto, start on a new tab": the window in front opens on
        // no tab, before any window is made, so the last page isn't loaded only to be hidden.
        // A link that starts Pesto arrives before this (application(_:open:)), into pendingURLs.
        // NSApplicationLaunchIsDefaultLaunchKey isn't used: it is false for any start without
        // LaunchServices, a plain one too.
        let launch = LaunchStart.launch(firstRun: needsOnboarding, withLinks: !pendingURLs.isEmpty,
                                        byWebApp: WebAppLaunch.startedByLauncher(arguments: CommandLine.arguments))
        // A web app's launcher started Pesto to run its app (bug-2072): only the app's window comes up, as with Safari's and
        // Chrome's web apps. The browser windows wait, hidden, until Pesto is asked for (showWindowsHeldBack). Decided
        // before any window is made, so nothing orders one in on the way.
        windowsHeldBack = !LaunchStart.showsBrowserWindows(launch)
        let startOnNewTab = LaunchStart.startsOnNewTab(enabled: store.settings.startOnNewTab, launch: launch)
        PestoLog.note("launch: \(launch)\(startOnNewTab ? ", on a new tab" : "")")
        if startOnNewTab { store.selectTab(nil, window: store.activeWindowID) }
        if startOnNewTab { logWhatEndsTheNewTabStart() }
        // Before any page is made: a note's tab opens its editor.
        NoteBrowser.register(self)
        CaptureEditors.make = { frame, image in CaptureEditorView(frame: frame, image: image) }
        // A window quit in full screen goes back there before it is on screen, as ⌘N's new window does (bug-1318). Shown
        // windowed first, it got a Space of its own on macOS 27 that the entry then left behind: a black "Pesto" in Mission
        // Control for each such window, every launch (bug-1467).
        mainWindows = store.prefs.windows.map { MainWindowController(app: self, session: $0, restoring: !needsOnboarding) }
        followKeyWindow()
        observeFlippingRows()
        observeUpdateNotice()
        // First launch: the welcome comes first, and the browser window appears once it is done (Dia does the same).
        if needsOnboarding {
            isOnboarding = true
            main.showImport(.firstLaunch)
        } else if windowsHeldBack {
            // Hidden, as the launcher starts Pesto (NSWorkspace's hides) and as `open -j` would: a window that a page
            // orders in on the way (its Chrome window attached to the browser window) stays off screen too.
            if !NSApp.isHidden { NSApp.hide(nil) }
            PestoLog.note("launch: a web app's launcher started Pesto, browser windows wait until Pesto is opened")
        } else {
            presentLaunchWindows()
            // As ⌘T: the command bar makes the new tab, Esc leaves the window empty.
            if startOnNewTab { DispatchQueue.main.async { [weak self] in self?.main.openCommandBar(.newTab) } }
        }
        installKeyFallbackMonitor()
        installSideButtonKeyMonitor()
        installCommandFileWatcher()
        handoff.start()
        composition.startPeriodicWork(autoArchived: { [weak self] in self?.noteAutoArchived($0) }) { [weak self] in self?.sleepIdleTabs() }
        composition.sync.keybindingsChanged = { [weak self] in self?.bindings.reloadOverrides() }
        // Opened at login, Pesto starts behind other apps and never resigns: the poller starts at that pace (bug-2224).
        composition.sync.appBecame(active: NSApp.isActive)
        composition.sync.start()
        observeSystemWake()
        observeMemoryPressure()
        logSidebarProblems()
        LiveFolderManager.shared.start(store: store)
        store.attributeHistoryProfiles()
        // An import's whole history goes into the profiles' Chromium history in the background (bug-1726); what a quit
        // cut short goes on once the launch has settled.
        SidebarStore.wholeHistory.engine = { file, query, profilePath, done in
            PestoEngineRuntime.importHistory(from: file.path, query: query, profilePath: profilePath) { added in done(added) }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 10) { [weak self] in self?.store.takeWholeHistory(atLaunch: true) }
        if windowsHeldBack {
            PestoLog.note("launch: opened for a web app, left hidden in the background")
        } else if !HitchMonitor.background {
            NSApp.activate(ignoringOtherApps: true)
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1) { [weak self] in self?.installURLEventHandler() }
        DispatchQueue.main.asyncAfter(deadline: .now() + 4) { [weak self] in self?.prewarmSettings() }
        // The Site Control Center's Share would otherwise pay for finding the share extensions.
        DispatchQueue.main.asyncAfter(deadline: .now() + 5) { [weak self] in
            SharePicker.warmUp()
            guard let self else { return }
            let spaces = Array(self.store.spaces.values)
            DispatchQueue.global(qos: .utility).async {
                HomeBackgroundFiles.removeUnused(spaces: spaces)
            }
        }
        // Extension welcome pages and chrome.tabs.create land in Pesto, not in a Chrome window.
        // --load-extension extensions count as freshly installed each time a profile loads them, so their
        // onInstalled welcome pages come back: in a profile's first 10 s, from its own load (bug-1558), drop them
        // unless an extension is new since the last launch (then open each page once). ExtensionStartUpPages.
        let launchedAt = Date()
        let welcomedFile = AppPaths.file("extensions-welcomed.json")
        let welcomed = Set((try? JSONDecoder().decode([String].self, from: Data(contentsOf: welcomedFile))) ?? [])
        let installed = ExtensionStore.shared.entries.map(\.extensionID)
        let installedSet = Set(installed)
        let hasNewExtension = !installedSet.isSubset(of: welcomed)
        if installedSet != welcomed || !FileManager.default.fileExists(atPath: welcomedFile.path) {
            try? JSONEncoder().encode(installedSet.sorted()).write(to: welcomedFile, options: .atomic)
        }
        startUpPages = ExtensionStartUpPages(launchedAt: launchedAt, hasNewExtension: hasNewExtension)
        ProfileLoads.add { [weak self] path in
            self?.startUpPages?.profileLoaded((path as NSString).lastPathComponent, at: Date())
        }
        DownloadDestinations.install(store: store)
        AppLinkPrompt.install()
        PestoBrowser.installViewSourceHandler()
        let dropsStartUpPage = { [weak self] (url: String, profile: String?) -> Bool in
            guard let self, let pages = self.startUpPages,
                  pages.drops(profile: profile, at: Date(), alreadyOpen: self.store.allTabs().contains(where: { $0.tab?.url == url })) else { return false }
            NSLog("Pesto: dropped start-up page from an extension (%@): %@", profile ?? "off the record", url)
            return true
        }
        PageWindowStart.install()
        PageHostWindows.install()
        // A click on a page while another app is in front only brings Pesto forward, as in Arc (bug-947).
        PageFirstClickPatch.install()
        PageDialogs.install()
        PageCrashes.install { [weak self] browser, message in
            guard let self else { return }
            let page = CrashedPageView(message: message) { [weak browser] in browser?.reload() }
            _ = self.mainWindows.contains { $0.browsers.pageCrashed(browser, showing: page) }
        }
        SiteIconLoader.chromiumVersion = PestoEngineRuntime.chromiumVersion()
        // macOS's one-time-code AutoFill bubble lands at the page's field, beside the sidebar (bug-2219).
        OneTimeCodeAutoFillAnchor.install()
        // A link from a site installed as an app (bug-470) leaves it as one from any other app does (Air Traffic Control).
        InstalledApps.store = { [weak self] in self?.store }
        InstalledApps.installLinkHandler(settings: { [weak self] in self?.store.settings ?? AppSettings() }) { [weak self] url in
            self?.openExternalURL(url)
        }
        PestoEngineRuntime.setStrayPageHandler { [weak self] url, profile in
            Task { @MainActor in
                guard let self, !dropsStartUpPage(url, profile) else { return }
                switch StrayPagePlacement.place(profile: profile) {
                case .incognitoWindow:
                    // Off the record (a ⇧-clicked link in an incognito window): it stays in incognito (bug-907).
                    guard !url.lowercased().hasPrefix("pesto:") else { return }
                    PestoLog.note("stray page from incognito: new incognito window")
                    _ = self.openNewWindow(incognito: true, url: url)
                case .tab(let profile):
                    // The window in use, and a space on the profile whose extension asked (bug-107).
                    let window = self.useNormalWindow()
                    let opened = self.openExtensionPage(url, window: window.windowID, profile: profile, askedByPesto: false)
                    if opened?.forward != false { window.showWindow(nil) }
                }
            }
        }
        // chrome.tabs.create: the page Chromium made becomes the new tab's, so the id the
        // extension got back is the tab that loads (bug-292). Declined (a dropped start-up page, an
        // options page already open), it goes to Chrome's window and the stray page handler.
        PestoEngineRuntime.setExtensionTabHandler { [weak self] url, profile, background, opener in
            MainActor.assumeIsolated {
                // A pesto: address never opens from a page or an extension, as BrowserManager drops page popups to one.
                guard let self, !url.lowercased().hasPrefix("pesto:"),
                      !dropsStartUpPage(url, profile) else { return nil }
                // Off the record (an extension allowed in incognito opening a tab from an incognito window): it stays in
                // incognito, as in Chrome (bug-1066).
                let openerWindow = opener.flatMap { o in self.mainWindows.first { $0.browsers.tabID(of: o) != nil } }
                let incognito = NSApp.orderedWindows.compactMap { w in self.mainWindows.first { $0.window === w && $0.isIncognito } }
                let opened: (tab: UUID, window: UUID, forward: Bool)?
                switch ExtensionTabWindow.place(offTheRecord: profile == nil, openerWindow: openerWindow.map { ($0.windowID, $0.isIncognito) },
                                                incognitoWindows: incognito.map(\.windowID)) {
                case .normal:
                    let window = self.useNormalWindow()
                    // From a container's tab (1Password's open-and-fill on it): the page opens in that container, a tab
                    // of its own that loads it in the container's folder. Chrome's page, made in the space's profile with
                    // its sign-ins, goes (TabContainerRule.forExtensionTab).
                    let inUse = self.store.selectedTabID(window: window.windowID).map {
                        (container: self.store.container(ofItem: $0)?.id, profile: self.store.profileDirectoryName(item: $0))
                    }
                    if let container = TabContainerRule.forExtensionTab(extensionProfile: profile, inUse: inUse, in: self.store.tabContainers) {
                        let tab = self.store.createTab(url: url, select: !background, window: window.windowID, container: container)
                        // An extension running in the container itself made the page in its folder: the tab keeps it, and
                        // the extension its tab id (bug-292). One of the space's profile made it there: it goes, and the tab
                        // loads the address in the container.
                        if self.store.container(container)?.directoryName == profile {
                            PestoLog.note("extension tab in a container: stays in it")
                            opened = (tab.id, window.windowID, true)
                        } else {
                            PestoLog.note("extension tab from a container's tab: opens in the container")
                            if !background {
                                window.browsers.show(tab.id, focus: true)
                                window.showWindow(nil)
                            }
                            return nil
                        }
                    } else {
                        opened = self.openExtensionPage(url, window: window.windowID, profile: profile, select: !background,
                                                        askedByPesto: false)
                    }
                case .incognito(let id):
                    PestoLog.note("extension tab off the record: its incognito window")
                    opened = (self.store.createTab(url: url, select: !background, window: id).id, id, true)
                case .newIncognito:
                    PestoLog.note("extension tab off the record: a new incognito window")
                    let c = self.openNewWindow(incognito: true)
                    opened = (self.store.createTab(url: url, select: true, window: c.windowID).id, c.windowID, true)
                }
                guard let opened, let controller = self.mainWindows.first(where: { $0.windowID == opened.window }) else { return nil }
                let host = controller.browsers.makePopupHost(for: opened.tab, opener: opener)
                if !background && opened.forward {
                    controller.browsers.show(opened.tab, focus: true)
                    controller.showWindow(nil)
                }
                return host
            }
        }
        // chrome.tabs.group: an extension's group shows as a group in Today on Open folders on cards (EngineTabGroups).
        EngineTabGroups.shared.install(store: store, tabID: { [weak self] page in
            self?.mainWindows.lazy.compactMap { $0.browsers.tabID(of: page) }.first
        }, hasPage: { [weak self] in self?.runtime(for: $0) != nil })
        PestoEngineRuntime.setRelaunchHandler { [weak self] urls in
            Task { @MainActor in
                guard let self else { return }
                // Each URL decides what to raise: a Little Window keeps the main
                // window where it is (Arc), pesto://action/… keeps the key window.
                if urls.isEmpty {
                    self.showWindowsHeldBack("opened again")
                    self.main.showWindow(nil)
                    NSApp.activate(ignoringOtherApps: true)
                }
                for u in urls { self.openExternalURL(u) }
            }
        }
        let urls = pendingURLs
        pendingURLs = []
        for u in urls { openExternalURL(u) }
        Perf.phase("windowsShown")
    }

    /// The browser windows as a launch brings them up: the window in use last in front; a background test copy orders
    /// them straight to the back in front-to-back order, so the first stays above the rest without flashing over other
    /// apps.
    private func presentLaunchWindows() {
        for step in TestScreen.launchPresentation(windowCount: mainWindows.count, background: HitchMonitor.background) {
            mainWindows[step.index].showWindow(step.presentation)
        }
        // Before they go back into full screen, which the shimmer leaves alone.
        let fullScreen = mainWindows.map { store.window($0.windowID).fullScreen }
        for w in mainWindows { w.enterSavedFullScreen() }
        loadPinnedTabsAtLaunch()
        // Arc's shimmer up each window as it starts (bug-2207), from the windows' first frames.
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            for (i, w) in mainWindows.enumerated() {
                guard let window = w.window, LaunchShimmer.plays(launching: true, onboarding: isOnboarding,
                    enteringFullScreen: i < fullScreen.count && fullScreen[i], reduceMotion: ReduceMotion.isOn) else { continue }
                LaunchShimmerPanel.play(over: window, name: "main\(i)")
            }
        }
    }

    /// The browser windows a web app's launch held back (bug-2072), until Pesto itself is asked for.
    private(set) var windowsHeldBack = false

    /// Pesto is asked for after a web app's launcher started it (its Dock icon clicked, ⌘⇥ to it, `open -a Pesto`): the
    /// browser windows that launch held back come up as any launch's would.
    func showWindowsHeldBack(_ why: String) {
        guard windowsHeldBack else { return }
        windowsHeldBack = false
        PestoLog.note("launch: browser windows held back for a web app come up (\(why))")
        if NSApp.isHidden { NSApp.unhide(nil) }
        presentLaunchWindows()
        // Their pages and panels waited for them to show (ChildWindowRaise).
        for w in mainWindows { w.browserManagerPageWindowsChanged(focus: false) }
    }

    /// Pesto hidden since a web app's launch comes back (its Dock icon, ⌘⇥ to it): so do its browser windows.
    func applicationDidUnhide(_ notification: Notification) {
        showWindowsHeldBack("unhidden")
    }

    /// This launch shows the welcome (ImportFlow), until it ends: the sidebar's sharing card waits.
    private(set) var isOnboarding = false

    var needsOnboarding: Bool {
        FirstLaunch.showsWelcome(store.settings, tabs: store.allTabs().count)
    }

    /// End of the import or the welcome. The first launch counts as done only here, so quitting halfway
    /// shows it again on the next launch.
    func importFinished(_ outcome: ImportOutcome, mode: ImportMode) {
        if mode == .firstLaunch {
            isOnboarding = false
            store.settings.hasSeenImportPrompt = true
        }
        if let id = outcome.focusSpaceID { store.focusSpace(id) }
        let links = pendingURLs
        pendingURLs = []
        // Chromium reads --load-extension only at start-up, and imported passwords
        // and cookies go into its databases before it starts (CredentialImport).
        if outcome.restart {
            // Little Windows don't come back after a restart: the links that waited are tabs.
            for url in links { store.createTab(url: url, select: true, fresh: true) }
            relaunch()
            return
        }
        main.showWindow(nil)
        NSApp.activate(ignoringOtherApps: true)
        for url in links { openExternalURL(url) }
    }

    /// Saves, quits and starts again once this process is gone (Chromium's profile is
    /// single-instance). A PESTO_DATA_DIR instance is re-executed directly so it keeps
    /// its environment; an installed one goes through LaunchServices.
    /// `arguments` go on the new Pesto's command line (the tests: those a web app's launcher starts it with).
    func relaunch(arguments: [String] = []) {
        store.saveAll()
        let custom = ProcessInfo.processInfo.environment["PESTO_DATA_DIR"] != nil
        let target = custom ? (Bundle.main.executablePath ?? "") : Bundle.main.bundlePath
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/bin/sh")
        let start = custom ? "exec \"$2\"" : "exec /usr/bin/open \"$2\"" + (arguments.isEmpty ? "" : " --args")
        // A downloaded update goes in between, while no Pesto runs from the app it replaces.
        let swap = AppUpdater.shared.takeSwap()
        let update = swap.map { "(set -- \"$PESTO_SWAP_APP\" \"$PESTO_SWAP_NEW\"\n" + $0.script + "\n)\n" } ?? ""
        p.arguments = ["-c", "while kill -0 \"$1\" 2>/dev/null; do sleep 0.1; done; sleep 0.3\n" + update + start + " \"${@:3}\"",
                       "pesto-relaunch", String(ProcessInfo.processInfo.processIdentifier), target] + arguments
        if let swap {
            p.environment = ProcessInfo.processInfo.environment.merging(["PESTO_SWAP_APP": swap.app, "PESTO_SWAP_NEW": swap.new]) { $1 }
        }
        p.standardOutput = FileHandle.nullDevice
        p.standardError = FileHandle.nullDevice
        do { try p.run() } catch { main.showWindow(nil); return }
        isRelaunching = true
        NSApp.terminate(nil)
    }

    /// The window material and editor controls can change in the same frame.
    /// Chromium still receives its preference through the observer; updating all
    /// its pages must not hold up the chrome on the first frame of an editor press.
    func stageWebsiteAppearanceChrome(_ appearance: WebsiteAppearance) {
        SystemAppearance.shared.setForced(appearance.forcesDark)
        let native = appearance.forcesDark.flatMap { NSAppearance(named: $0 ? .darkAqua : .aqua) }
        if NSApp.appearance?.name != native?.name { NSApp.appearance = native }
    }

    /// Third-party ad and tracker blocking (Settings > Privacy, Dia's onboarding
    /// checkbox). The bundled list (resources/blocklist) and the lists added in Settings (bug-507)
    /// are read off the main thread; the switch and the lists follow the settings live, no restart.
    private func startContentBlocking() {
        ChromiumFilterLists.wakeBrowsersProvider = { [weak self] in
            guard let self else { return [] }
            var browsers: [PestoBrowser] = []
            for window in self.mainWindows { browsers.append(contentsOf: window.browsers.runtimes.values.map(\.browser)) }
            for little in self.littleWindows { if let b = little.browser { browsers.append(b) } }
            browsers.append(contentsOf: SparePages.shared.allSpares)
            return browsers
        }
        observeContentBlocking()
        observeChanges(of: { [store] in store.settings.customBlocklists }) { [composition] in
            BlockLists.shared.set(addresses: $0, clock: composition.clock)
        }
        BlockLists.shared.hidingChanged = { [weak self] in
            for window in self?.mainWindows ?? [] { window.browsers.refreshElementHiding() }
            for little in self?.littleWindows ?? [] { little.refreshElementHiding() }
        }
        observeChanges(of: { [store] in store.settings.activePersonalFilters }) {
            BlockLists.shared.setPersonal($0)
        }
        observeHttpsOnly()
        // View ▸ Appearance: pages, and the browser itself as in Arc (its windows, menus, command bar
        // and Auto space themes follow NSApp's appearance), before the first window is made (bug-362).
        observeChanges(of: { [store] in store.settings.websiteAppearance }) { [weak self] appearance in
            self?.stageWebsiteAppearanceChrome(appearance)
            PestoEngineRuntime.setWebsiteAppearance(appearance.chromiumMode)
            self?.mainWindows.forEach { $0.refresh() }
        }
        // Pages in Safari's engine see the websites' Light or Dark, as Chromium's do, not the space's colour (bug-1449).
        // A live repaint can change the page's actual top edge without navigation.
        var previousPagesDark: Bool?
        observeChanges(of: { [store] in
            store.settings.websiteAppearance.pagesDark(macDark: SystemAppearance.shared.macOSDark)
        }) { [weak self] dark in
            let previous = previousPagesDark
            previousPagesDark = dark
            guard let previous, previous != dark else { return }
            self?.mainWindows.forEach { $0.browsers.websiteAppearanceDidChangeForToolbar() }
        }
        // Settings ▸ Pages ▸ Dark websites / Adaptive Dark Mode (bug-751): engine-level per-WebContents
        // paint-time darkening when supported, falling back to Chromium's per-profile force-dark pref.
        observeChanges(of: { [store] in DarkWebsitesSetting.plan(store.settings) }) { [store] _ in
            DarkWebsitesSetting.apply(store: store)
        }
        // …and its sites kept light (bug-1452): the open pages on them take the stylesheet or lose it.
        observeChanges(of: { [store] in [store.settings.darkenWebsites ? "on" : "off"] + (store.settings.lightWebsites ?? []).map(\.host) }) { [weak self] _ in
            for window in self?.mainWindows ?? [] { window.browsers.refreshKeptLight() }
            for little in self?.littleWindows ?? [] { little.refreshKeptLight() }
        }
        // Chromium's Mode in chrome://settings/appearance is the same setting, saved as Pesto's so the
        // next launch keeps it (bug-630).
        PestoEngineRuntime.setWebsiteAppearanceChangeHandler { [store] mode in
            guard let appearance = WebsiteAppearance(chromiumMode: mode),
                  store.settings.websiteAppearance != appearance else { return }
            PestoLog.note("website appearance from Chromium settings: \(appearance.rawValue)")
            store.settings.websiteAppearance = appearance
        }
        observeChanges(of: { [store] in store.settings.soundEffects }) { CaptureSound.enabled = $0 }
        observeLinkMenu()
        logSecureDNS()
        // Extensions' shortcuts outside Global scope: Chrome catches them on its own window, which Pesto never
        // shows, so Pesto catches them first, pages included, as Chrome does (bug-701).
        extensionCommandMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self else { return event }
            return self.closesExtensionPopup(event) || self.runExtensionCommand(event) ? nil : event
        }
    }

    /// A sidebar whose links disagree (SidebarIntegrity) says so in the log, one fault a problem.
    func logSidebarProblems() {
        let problems = store.integrityProblems()
        for p in problems.prefix(20) { PestoLog.fault("sidebar: \(p)") }
        if problems.count > 20 { PestoLog.fault("sidebar: \(problems.count - 20) more problems") }
    }

    /// AppComposition.tabFreezeAfter; tests shorten it for a test.
    var freezeAfter = AppComposition.tabFreezeAfter

    /// The last memory-pressure sweep (TabSleepPolicy.sweepsForPressure).
    var lastPressureSweep: Date?
    private var lastPressureSweepLevel: PerfSystemSample.Pressure?
    private var memoryPressureSource: DispatchSourceMemoryPressure?
    /// The last pass, timer or wake (TabSleepPolicy.passDue).
    private var lastSleepPass: Date?
    /// The sidebar in each profile's Chrome bookmarks (SidebarBookmarksMirror).
    private var bookmarksMirror: SidebarBookmarksMirror?
    /// The level the last pass read, so pesto.log says when it changes (bug-275: a report couldn't
    /// tell a late timer from a level that read normal).
    private var lastPressure: PerfSystemSample.Pressure?

    /// Reacts to macOS memory pressure events without waiting for the 60-second timer: reclaims
    /// Chromium memory, updates freezing votes, and triggers pressure-based sweeping
    /// (immediately escalating from warning to critical).
    private func observeMemoryPressure() {
        let source = DispatchSource.makeMemoryPressureSource(eventMask: [.warning, .critical], queue: .main)
        source.setEventHandler { [weak self, weak source] in
            MainActor.assumeIsolated {
                guard let self, let source else { return }
                let mask = source.data
                let pressure: PerfSystemSample.Pressure = mask.contains(.critical) ? .critical
                    : mask.contains(.warning) ? .warning : .normal
                guard pressure.isShort else { return }
                self.handleMemoryPressure(pressure)
            }
        }
        memoryPressureSource = source
        source.resume()
    }

    private func handleMemoryPressure(_ pressure: PerfSystemSample.Pressure) {
        for w in mainWindows where w.browsers.reclaimMemoryNow() { break }
        for w in mainWindows {
            w.browsers.freezeIdleTabs(hiddenLongerThan: freezeAfter)
        }
        if let lastPressure, lastPressure != pressure { PestoLog.note("memory pressure \(lastPressure.rawValue) → \(pressure.rawValue)") }
        lastPressure = pressure
        sweepForMemoryPressure(pressure)
    }

    /// Waking the Mac runs a pass at once (bug-275): the timer doesn't fire in system sleep, and
    /// one that is late, or held back by App Nap, left a full Mac alone for 24 minutes. The
    /// now-playing cards read their tabs' sound again.
    private func observeSystemWake() {
        NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.willSleepNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.systemWillSleep() }
        }
        NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.didWakeNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.systemDidWake() }
        }
    }

    // MARK: "Auto archived N tabs"

    private static let autoArchiveNoticeKey = "autoArchiveNoticePending"
    /// Arc's toast after an archive pass, held until someone is at Pesto (AutoArchiveNotice). Kept in the defaults, so
    /// the count from before an update restart overnight is still said in the morning. A test instance (PESTO_DATA_DIR) keeps
    /// it in a file in its own data folder, as Picture in Picture's placement: tests run as local.armaan.pestobrowser, so every
    /// archive pass in one added to the count the installed Pesto would toast, and to the next test's.
    private static let autoArchiveNoticeTestFile = ProcessInfo.processInfo.environment["PESTO_DATA_DIR"] == nil
        ? nil : AppPaths.file("auto-archive-notice.plist")
    private var autoArchiveNotice = AutoArchiveNotice(pending: AppDelegate.savedAutoArchivePending()) {
        didSet {
            let n = autoArchiveNotice.pending
            if let f = Self.autoArchiveNoticeTestFile {
                ([Self.autoArchiveNoticeKey: n] as NSDictionary).write(to: f, atomically: true)
            } else {
                UserDefaults.standard.set(n, forKey: Self.autoArchiveNoticeKey)
            }
        }
    }
    private static func savedAutoArchivePending() -> Int {
        guard let f = autoArchiveNoticeTestFile else { return UserDefaults.standard.integer(forKey: autoArchiveNoticeKey) }
        return (NSDictionary(contentsOf: f)?[autoArchiveNoticeKey] as? Int) ?? 0
    }
    /// While a count waits with Pesto in front: the first key, click or scroll there means someone is back.
    private var autoArchiveReturnMonitor: Any?

    private func noteAutoArchived(_ count: Int) {
        guard count > 0 else { return }
        autoArchiveNotice.archived(count, toastOn: store.settings.autoArchiveToast)
        PestoLog.note("auto archive: \(count) tabs, \(autoArchiveNotice.pending) waiting for the toast")
        showAutoArchiveNotice(becameActive: false)
    }

    private func showAutoArchiveNotice(becameActive: Bool) {
        guard autoArchiveNotice.pending > 0, !isOnboarding, !mainWindows.isEmpty else { return }
        let idle = CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: CGEventType(rawValue: ~0)!)
        let present = becameActive || AutoArchiveNotice.userPresent(appActive: NSApp.isActive, idleSeconds: idle)
        guard let text = autoArchiveNotice.take(userPresent: present, toastOn: store.settings.autoArchiveToast) else {
            watchForReturnToAutoArchiveNotice()
            return
        }
        if let m = autoArchiveReturnMonitor { NSEvent.removeMonitor(m); autoArchiveReturnMonitor = nil }
        PestoLog.note("auto archive toast: \(text)")
        // A click opens the Archive, where the tabs are.
        let window = main
        window?.showToast(.init(text, .archive)) { [weak window] in window?.showSearchPanel(.closed) }
    }

    private func watchForReturnToAutoArchiveNotice() {
        guard autoArchiveReturnMonitor == nil else { return }
        autoArchiveReturnMonitor = NSEvent.addLocalMonitorForEvents(matching: [.keyDown, .leftMouseDown, .rightMouseDown, .scrollWheel, .mouseMoved]) { [weak self] event in
            // After the event, so a click that lands keeps its target and the toast comes up beside it.
            DispatchQueue.main.async { self?.showAutoArchiveNotice(becameActive: false) }
            return event
        }
    }

    /// Chromium's audio service as the Mac went to sleep: waking says whether it lived (bug-286).
    private var audioServiceBeforeSleep: pid_t?

    func systemWillSleep() {
        audioServiceBeforeSleep = PerfProcessSampler.audioServicePID()
        PestoLog.note(AudioServiceWake.sleepLine(pid: audioServiceBeforeSleep))
    }

    func systemDidWake() {
        PestoLog.note("tab sleep: the Mac woke")
        PestoLog.note(AudioServiceWake.line(beforeSleep: audioServiceBeforeSleep, now: PerfProcessSampler.audioServicePID()))
        audioServiceBeforeSleep = nil
        for w in mainWindows { w.browsers.systemDidWake() }
        sleepIdleTabs()
    }

    /// Settings ▸ Tabs ▸ Tab Cleanup, read every minute so a change counts from the next pass.
    private func sleepIdleTabs() {
        let now = composition.clock.now
        guard TabSleepPolicy.passDue(lastPass: lastSleepPass, now: now) else { return }
        lastSleepPass = now
        let settings = store.settings
        // A profile that loaded since the last pass gets the kept-active sites in Chromium's list, and
        // an edit on chrome://settings/performance comes back to Settings (bug-458).
        ChromeKeepActiveSites.apply(store: store)
        // …and the sidebar in its bookmarks, a pinned tab's new page title too.
        bookmarksMirror?.push()
        for w in mainWindows {
            w.browsers.freezeIdleTabs(hiddenLongerThan: freezeAfter)
            w.releaseHiddenFrames(now: composition.clock.now)
            if settings.tabSleepTimerEnabled { w.browsers.sleepIdleTabs(.timer(settings.tabSleepAfter)) }
            // Pages already slept hold a browser and a window each for the session: past the budget they close (bug-616).
            w.browsers.closeSleptPages()
        }
        let pressure = PerfSystemSample.pressure(level: PerfSystemSampler.pressureLevel())
        if let lastPressure, lastPressure != pressure { PestoLog.note("memory pressure \(lastPressure.rawValue) → \(pressure.rawValue)") }
        lastPressure = pressure
        sweepForMemoryPressure(pressure)
    }


    /// "Force tabs out of memory when the Mac is short of memory" (bug-153): while macOS
    /// reports memory pressure, the pages hidden longest close, a few per sweep, until it doesn't.
    func sweepForMemoryPressure(_ pressure: PerfSystemSample.Pressure) {
        // Caches that come back on their own (the switcher's thumbnails of hidden tabs, decoded favicons beyond the
        // last 64, cached drawn shadow tiles, the command bar's search index) go only at critical pressure: macOS
        // reports warning often on an 8 GB Mac.
        if TabSleepPolicy.dropsCachesUnderPressure(pressure) {
            for w in mainWindows { w.browsers.clearHiddenSnapshots() }
            favicons.trimForMemoryPressure()
            suggestionEngine?.evictCachedIndex()
            DrawnWindowShadow.clearCache()
        }
        let now = composition.clock.now
        // Follow the same tabSleepOnMemoryPressure switch and 5-minute idle threshold as user tabs.
        guard TabSleepPolicy.sweepsForPressure(pressure, enabled: store.settings.tabSleepOnMemoryPressure,
                                               lastSweep: lastPressureSweep, lastLevel: lastPressureSweepLevel, now: now) else { return }
        lastPressureSweep = now
        lastPressureSweepLevel = pressure
        let policy = TabSleepPolicy.memoryPressure(pressure)
        PestoLog.note("tab sleep: memory pressure \(pressure.rawValue), closing up to \(policy.limit ?? 0) pages per window")
        for w in mainWindows { w.browsers.sleepIdleTabs(policy) }
    }

    /// Settings > Privacy > "Always use secure connections" and "Fingerprinting protection", live
    /// like content blocking.
    private func observeHttpsOnly() {
        observeChanges(of: { [store] in store.settings.httpsOnly }, apply: PestoEngineRuntime.setHttpsOnlyModeEnabled)
        observeChanges(of: { [store] in store.settings.fingerprintingProtection },
                       apply: PestoEngineRuntime.setFingerprintingProtectionEnabled)
        // Settings ▸ Tabs ▸ "Always keep these sites active" (bug-458), for Chromium's own freezing too.
        observeChanges(of: { [store] in store.settings.keepActiveSites }) { [store] _ in ChromeKeepActiveSites.apply(store: store) }
        // Chromium calls each profile what Pesto does, after a rename too (bug-666).
        store.onProfileNamesChanged = { [store] in ChromiumProfileNames.apply(store: store) }
        NotificationCenter.default.addObserver(forName: SidebarStore.documentReplaced, object: store, queue: .main) { [store] _ in
            MainActor.assumeIsolated { ChromiumProfileNames.apply(store: store) }
        }
        ChromiumProfileNames.apply(store: store)
        // Shared extensions belong in every profile, one made later too (bug-595).
        // A tab container's folder (bug-1535) is a profile of its own, so it gets them as well.
        ExtensionStore.profileFoldersSource = { [weak self] in ["Default"] + (self?.store.chromiumFolders ?? []) }
        observeChanges(of: { [store] in store.chromiumFolders }) { _ in ExtensionStore.shared.pushManagedExtensions() }
    }

    /// Chromium's secure DNS setting (Settings > Privacy, chrome://settings/security), left on
    /// Chromium's default like Arc: the log says what is in effect at launch and after each
    /// change (bug-110), and the Settings row follows it (bug-133).
    private func logSecureDNS() {
        var last: String?
        PestoEngineRuntime.setSecureDNSChangeHandler { [store, weak self] in
            // Called first once Chromium is ready: Default has loaded, so it takes its name now (bug-666).
            ChromiumProfileNames.apply(store: store)
            // …and Dark websites (bug-751).
            DarkWebsitesSetting.apply(store: store)
            // …and loses Chrome's "Sync history" card, which opens a Google 404 page in Pesto (bug-1344).
            ChromeSyncPromoSetting.apply(store: store)
            // …and the sidebar in every profile's Chrome bookmarks.
            self?.bookmarksMirror?.engineReady()
            let setting = SecureDNSSetting.shared
            setting.refresh()
            guard let line = setting.inEffect?.line else { return }
            if line != last { last = line; PestoLog.note("secure dns: " + line) }
        }
    }

    /// The page context menu's "Open Link in New Tab" (LinkMenu), read when the next menu opens:
    /// behind the page as in Arc unless Settings ▸ Tabs says to switch (bug-276). It and the image
    /// search item read in Chromium's language, as Arc's do.
    private func observeLinkMenu() {
        let newTab = PestoEngineRuntime.chromiumString(.openLinkInNewTab) ?? LinkMenu.newTabTitle
        observeChanges(of: { [store] in store.settings.openLinksInForeground }) { switches in
            let item = LinkMenu.item(switchesToTab: switches, newTabTitle: newTab)
            PestoEngineRuntime.setLinkMenuTitle(item.title, opensInBackground: item.opensInBackground)
        }
        PestoEngineRuntime.setImageSearchTitle { lens in
            guard let lensTemplate = PestoEngineRuntime.chromiumString(.searchLensForImage),
                  let webTemplate = PestoEngineRuntime.chromiumString(.searchWebForImage) else { return nil }
            return PageMenuLabels.imageSearch(lensLabel: lens, lensTemplate: lensTemplate, webTemplate: webTemplate)
        }
    }

    /// Arc's "Open Little Arc when I press ⌥⌘N" (bug-195): New Little Window's shortcut from any app,
    /// following the setting, the shortcut's binding and the keyboard layout. A test copy in the
    /// background leaves the shortcut to the installed Pesto: its handler is there, at launch as in
    /// any Pesto, for the tests, but it registers no key.
    private func observeGlobalShortcut() {
        let hotkey = GlobalHotkey { [weak self] in self?.perform("newLittleWindow") }
        globalHotkey = hotkey
        guard !HitchMonitor.background else { return }
        let chord = { [store, bindings] in
            GlobalShortcut.registrable(bindings.action("newLittleWindow")?.shortcuts ?? [], enabled: store.settings.littleWindowShortcutEverywhere)
        }
        observeChanges(of: chord) { hotkey.set($0) }
        // The same chord on another layout can be another key.
        DistributedNotificationCenter.default().addObserver(forName: NSNotification.Name(kTISNotifySelectedKeyboardInputSourceChanged as String),
                                                            object: nil, queue: .main) { _ in
            MainActor.assumeIsolated {
                hotkey.set(nil)
                hotkey.set(chord())
            }
        }
    }

    var globalHotkey: GlobalHotkey?

    private func observeContentBlocking() {
        observeChanges(of: { [store] in store.settings.pausedFilterHosts ?? [] }) {
            BlockLists.shared.setPausedHosts($0)
        }
        observeChanges(of: { [store] in store.settings.hasActiveBlockFilters }) {
            PestoEngineRuntime.setContentBlockingEnabled($0)
        }
        observeChanges(of: { [store] in
            (store.settings.adAwayEnabled ? ["adaway"] : []) + (store.settings.anudeepEnabled ? ["anudeep"] : [])
        }) {
            BlockLists.shared.setBundledSources($0)
        }
    }

    /// The last update notice toasted this launch (UpdateNotice.toast), and how many were.
    private var toldUpdate: UpdateNotice?
    private weak var toldIn: MainWindowController?
    private var updateToasts = 0

    /// An update that turns up, or a sidebar hidden while one waits, toasts in the front window
    /// when that window's sidebar is hidden: the row can't be seen there. It goes once the update has moved on.
    private func observeUpdateNotice() {
        observeChanges(of: { [unowned self] () -> UpdateNotice? in
            UpdateNotice.toast(AppUpdater.shared.notice, told: toldUpdate, sidebarVisible: main?.sidebarVisible ?? true,
                               asking: AppUpdater.shared.isAsking)
        }) { [weak self] notice in
            guard let self, let notice, let w = main, w.window?.isVisible == true else { return }
            toldUpdate = notice
            toldIn = w
            updateToasts += 1
            w.showUpdateToast(notice)
            PestoLog.note("update toast \(updateToasts): \(notice.toast) [\(notice.button)]")
        }
        observeChanges(of: { AppUpdater.shared.notice }) { [weak self] notice in
            guard let self, let told = toldUpdate, notice != told else { return }
            toldIn?.toast.dismiss(saying: told.toast)
        }
    }

    private func installURLEventHandler() {
        NSAppleEventManager.shared().setEventHandler(self, andSelector: #selector(handleGetURLEvent(_:reply:)),
                                                     forEventClass: AEEventClass(kInternetEventClass), andEventID: AEEventID(kAEGetURL))
    }

    func applicationDidBecomeActive(_ notification: Notification) {
        // First: AppKit has just raised Pesto's windows for a press on Picture in Picture's window, and those the user's
        // app covered go back behind it before the window server shows them over it (bug-741, bug-1882).
        pipActivationBehind?.keepBehind()
        comingForward = false
        installURLEventHandler()
        // keyOnComingForward's window=<n>: made key on the next turn, once AppKit has settled the keys on the window it
        // picked, so that window becomes the one in use just before the link is handled, as in the report.
        if let w = debugKeyOnComingForwardWindow {
            debugKeyOnComingForwardWindow = nil
            DispatchQueue.main.async { [self] in
                w.makeKeyAndOrderFront(nil)
                let inUse = mainWindows.first { $0.windowID == store.activeWindowID }?.focusedSpace.title ?? "-"
                PestoLog.note("key on coming forward: in use \(inUse)")
            }
        }
        // Someone brought Pesto forward: they're here to read what was archived while they were away.
        showAutoArchiveNotice(becameActive: true)
        // Sync's poller looks every 5 minutes behind other apps, and once now (bug-2224).
        composition.sync.appBecame(active: true)
        // Read now: a press on a Picture in Picture window brings Pesto forward with the pointer down (bug-1275).
        let pointerDown = NSEvent.pressedMouseButtons != 0
        DispatchQueue.main.async { [self] in raiseBrowserWindowOnAnotherSpace(pointerDown: pointerDown) }
    }

    func applicationDidResignActive(_ notification: Notification) {
        composition.sync.appBecame(active: false)
    }

    /// ⌘⇥ back to Pesto in full screen on another Space (a second display's, bug-1280) with a video in Picture in Picture:
    /// that window is on every Space, so macOS counted it as Pesto's window on the Space on screen and stayed there, Pesto in
    /// front with its browser window out of sight and the video still out. The browser window comes forward then, which
    /// takes the user to its Space as macOS does for an app with no window on screen; its tab's video comes home as the
    /// window takes the keyboard. Decided by PictureInPictureFront.
    private func raiseBrowserWindowOnAnotherSpace(pointerDown: Bool) {
        guard NSApp.isActive else { return }
        let elsewhere = mainWindows.filter { $0.window.map { $0.isVisible && !$0.isOnActiveSpace } ?? false }
        let videoOut = mainWindows.contains { $0.browsers?.hasVideoInPictureInPicture == true }
        let onScreen = NSApp.windows.first {
            PictureInPictureFront.isPestoWindowOnScreen(shown: $0.isVisible, onActiveSpace: $0.isOnActiveSpace, takesMain: $0.canBecomeMain,
                                                      panel: $0 is NSPanel, littleWindow: $0 is LittleWindow,
                                                      pictureInPicture: PictureInPictureChrome.shared.isVideoWindow($0))
        }
        guard PictureInPictureChrome.shared.raisesBrowserWindowComingForward(
            videoOut: videoOut, pointerDown: pointerDown, pestoWindowOnScreen: onScreen != nil, browserWindowElsewhere: !elsewhere.isEmpty
        ) else {
            if videoOut, !elsewhere.isEmpty {
                PestoLog.note("coming forward: browser window on another Space stays (pointer \(pointerDown ? "down" : "up"), on screen \(onScreen.map { NSStringFromClass(type(of: $0)) } ?? "-"))")
            }
            return
        }
        let target = elsewhere.first { $0.browsers?.hasVideoInPictureInPicture == true }
            ?? elsewhere.first { $0.windowID == store.lastNormalWindowID } ?? elsewhere[0]
        PestoLog.note("coming forward: browser window on another Space comes forward, its video out (bug-1280)")
        target.window?.makeKeyAndOrderFront(nil)
    }

    /// The window order and the browser window in use as Pesto comes forward, before AppKit raises its key and main
    /// window: a link clicked in another app brings Pesto forward (LaunchServices) before it arrives, so the browser
    /// window had already risen over that app when the Little Window opened (bug-607), and the window AppKit made key
    /// had become the one in use.
    private var beforeComingForward: BeforeComingForward?
    /// Pesto is coming forward (from applicationWillBecomeActive to applicationDidBecomeActive): AppKit picks its key
    /// window then, the browser window at times before a Little Window, which isn't the browser in use (bug-659).
    private var comingForward = false
    /// For tests: the next time Pesto comes forward, the browser window is made key on the
    /// way, as AppKit does by itself at times (bug-659).
    var debugKeyOnComingForward = false
    /// keyOnComingForward's window=<n>: the nth browser window (oldest first), made key as Pesto has come forward
    /// (applicationDidBecomeActive). Made key on the way instead, AppKit gave the keys back to the window in use.
    weak var debugKeyOnComingForwardWindow: NSWindow?
    func applicationWillBecomeActive(_ notification: Notification) {
        beforeComingForward = BeforeComingForward(at: store.clock.now, stack: StackedWindow.onScreen(), window: store.lastNormalWindowID)
        comingForward = true
        if debugKeyOnComingForward {
            debugKeyOnComingForward = false
            if debugKeyOnComingForwardWindow == nil { main?.window?.makeKey() }
        }
    }

    /// Arc's frontmostApplicationHistory: which app was in front before Pesto (bug-430).
    private func observeFrontmostApp() {
        let me = NSRunningApplication.current.processIdentifier
        if let front = NSWorkspace.shared.frontmostApplication?.processIdentifier, front != me {
            frontmostApps = FrontmostAppHistory(frontmost: front)
        }
        NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.didActivateApplicationNotification, object: nil, queue: .main) { [weak self] note in
            MainActor.assumeIsolated {
                guard let self, let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication else { return }
                let isPesto = app.processIdentifier == me
                self.frontmostApps.activated(app.processIdentifier, isPesto: isPesto, at: self.store.clock.now)
                guard isPesto else { return }
                for w in self.littleWindows { w.focusReturn.pestoCameForward(from: self.frontmostApps.beforePesto) }
            }
        }
    }

    /// bug-430: the browser window or Settings taking the keyboard means Pesto is in use, and a Little
    /// Window closes back to it. Panels (command bars, menus, a Peek) don't count.
    private func noteKeyWindow(_ top: NSWindow) {
        if let little = littleWindows.first(where: { $0.window === top }) {
            little.focusReturn.littleWindowBecameKey()
            return
        }
        guard !(top is NSPanel), top.isVisible, top.alphaValue > 0 else { return }
        for w in littleWindows { w.focusReturn.otherWindowBecameKey(whileComingForward: comingForward) }
    }

    @objc private func handleGetURLEvent(_ event: NSAppleEventDescriptor, reply: NSAppleEventDescriptor) {
        guard let s = event.paramDescriptor(forKeyword: AEKeyword(keyDirectObject))?.stringValue else { return }
        if bootstrapped { openExternalURL(s) } else { pendingURLs.append(s) }
    }

    /// The zone's subscription (CloudSync.subscriptionID): another Mac saved, so a sync round runs now.
    func application(_ application: NSApplication, didReceiveRemoteNotification userInfo: [String: Any]) {
        PestoLog.note("sync: push from iCloud, a round now")
        composition.sync.remoteNotification()
    }

    func application(_ application: NSApplication, didRegisterForRemoteNotificationsWithDeviceToken deviceToken: Data) {
        PestoLog.note("sync: registered for push")
    }

    func application(_ application: NSApplication, didFailToRegisterForRemoteNotificationsWithError error: Error) {
        PestoLog.note("sync: no push (\(error.localizedDescription)); rounds run on the poll")
    }

    func application(_ application: NSApplication, open urls: [URL]) {
        for u in urls {
            if bootstrapped { openExternalURL(u.absoluteString) } else { pendingURLs.append(u.absoluteString) }
        }
    }

    /// The Dock icon clicked, or Pesto opened again by a launcher (Raycast, Spotlight, `open -a`): the window with the
    /// keyboard, a Little Window too, is ordered front, or the front one of Pesto's windows when none has it (a Raycast
    /// hotkey brought Pesto forward with its window left behind, bug-1789). The browser window comes back only when nothing
    /// of Pesto's is on screen (ReopenWindow). Not AppKit's hasVisibleWindows: it counts panels and Picture in Picture,
    /// which leave nothing to come back to.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        leaveMenuBarForWindow()
        showWindowsHeldBack("reopen")
        if main?.raiseImport() == true { return true }
        let own = mainWindows.compactMap(\.window) + littleWindows.filter { !$0.isPeek }.compactMap(\.window)
        let windows = own.filter { ReopenWindow.countsOnScreen(visible: $0.isVisible, minimized: $0.isMiniaturized, alpha: Double($0.alphaValue)) }
        var key = NSApp.keyWindow
        while let parent = key?.parent { key = parent }
        let keyed = windows.first { $0 === key }
        // The one minimized last, of Pesto's own (bug-2069).
        let minimized = minimizedOrder.allObjects.reversed().compactMap { $0 as? NSWindow }
            .first { w in w.isMiniaturized && own.contains { $0 === w } } ?? own.first(where: \.isMiniaturized)
        switch ReopenWindow.on(pestoWindowOnScreen: !windows.isEmpty, pestoWindowHasKeyboard: keyed != nil,
                               pestoWindowMinimized: minimized != nil) {
        case .keyWindow:
            guard let keyed else { return true }
            PestoLog.note("reopen: \(reopenName(keyed)) has the keyboard and comes in front")
            keyed.makeKeyAndOrderFront(nil)
        case .frontWindow:
            let front = NSApp.orderedWindows.first { w in windows.contains { $0 === w } } ?? windows[0]
            PestoLog.note("reopen: no window had the keyboard, \(reopenName(front)) comes forward (bug-1789)")
            front.makeKeyAndOrderFront(nil)
        case .minimizedWindow:
            guard let minimized else { return true }
            PestoLog.note("reopen: nothing on screen, \(reopenName(minimized)) comes back from the Dock (bug-2069)")
            if let c = mainWindows.first(where: { $0.window === minimized }) { c.showWindow(nil) } else { minimized.makeKeyAndOrderFront(nil) }
        case .browserWindow:
            PestoLog.note("reopen: nothing on screen, the browser window comes back")
            main?.showWindow(nil)
        }
        return true
    }

    /// main<n>, little<n> or settings, oldest first, as the littleOrder readout names them.
    private func reopenName(_ w: NSWindow) -> String {
        if let i = mainWindows.firstIndex(where: { $0.window === w }) { return "main\(i)" }
        if let i = littleWindows.filter({ !$0.isPeek }).firstIndex(where: { $0.window === w }) { return "little\(i)" }
        return "settings"
    }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        // One quit at a time (bug-426): Chromium's exit sends another terminate once the pages start
        // closing, and a restart can send quit events while the question is open.
        switch quitRequests.begin() {
        case .new: break
        case .asking: return .terminateCancel
        case .quitting:
            PestoLog.note("quit: already quitting, not asked again")
            DragPasteboardPromises.dropBeforeQuit()
            return .terminateNow
        }
        if MenuBarMode.outcome(enabled: store.settings.keepInMenuBar, source: quitSource()) == .stayInMenuBar {
            quitRequests.answered(quit: false)
            stayInMenuBar()
            return .terminateCancel
        }
        // Arc asks while a download runs (quitting cancels it); otherwise Arc's "Warn before quitting", on
        // by default, for ⌘Q (bug-1999). Restarts skip both (bug-272).
        let quits: Bool
        switch quitPrompt(source: quitSource()) {
        case .downloadsInProgress: quits = confirmQuitCancellingDownloads()
        case .confirmQuit: quits = confirmQuit()
        case .none: quits = true
        }
        quitRequests.answered(quit: quits)
        guard quits else { return .terminateCancel }
        AppUpdater.shared.installOnQuit()
        // Before Chromium's NSApplicationWillTerminateNotification, whose AppKit observer would ask a finished drag's
        // file promise for a file name it no longer has (crash-quit-file-promise).
        DragPasteboardPromises.dropBeforeQuit()
        // A Web Store install the quit cuts short isn't the store's answer (bug-491).
        ExtensionStore.shared.isQuitting = true
        // Little Windows are not in the sidebar; keep their pages in the Library.
        for w in littleWindows { w.archivePage() }
        for w in mainWindows { w.saveFrameNow() }
        store.saveAll()
        // Each page's back and forward list, scroll positions included, as it is now (PageHistory,
        // bug-273). A page that doesn't answer in time keeps what was saved after its last load.
        let group = DispatchGroup()
        group.enter()
        DispatchQueue.global(qos: .utility).async {
            group.leave()
        }
        for w in mainWindows {
            group.enter()
            w.browsers.saveAllHistory { group.leave() }
        }
        var replied = false
        let reply: @MainActor @Sendable () -> Void = {
            guard !replied else { return }
            replied = true
            NSApp.reply(toApplicationShouldTerminate: true)
        }
        group.notify(queue: .main, execute: reply)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5, execute: reply)
        return .terminateLater
    }

    /// What quitting from `source` asks first. The `downloadGuards` readout asks it too, so a download
    /// Pesto doesn't list (a Web Store install's CRX, Chrome's own fetches) can't hold it unseen (bug-491).
    /// `downloadsOnly` leaves Warn before quitting out, for the readout of what a download holds.
    func quitPrompt(source: MenuBarMode.QuitSource, downloadsOnly: Bool = false) -> QuitPrompt {
        QuitPrompt.on(source: source, downloadsRunning: DownloadHistory.shared.hasRunningDownloads,
                      warnBeforeQuitting: !downloadsOnly && store.settings.warnBeforeQuitting)
    }

    func applicationWillShutdown() {
        memoryPressureSource?.cancel()
        memoryPressureSource = nil
        store.saveAll()
    }

    /// Asked when quitting would cancel downloads.
    func confirmQuitCancellingDownloads() -> Bool {
        PestoLog.note("quit asks: downloads in progress")
        let alert = AppDialog(title: "Downloads in progress",
                              message: "Closing Pesto will cancel them.",
                              actions: [DialogAction("Close Pesto", role: .destructive), DialogAction("Keep Browsing", role: .cancel)],
                              icon: .tile("arrow.down.to.line", .red))
        return alert.runModal() == .alertFirstButtonReturn
    }

    private func confirmQuit() -> Bool {
        PestoLog.note("quit asks: Quit Pesto?")
        let alert = AppDialog.quit(tabs: store.allTabs().count)
        // Arc takes ⌘Q again as Quit. The Quit menu item is off while the question runs modal, so the sheet reads it.
        alert.firstButtonKey = { QuitPrompt.confirmQuit.quitKey?.matches($0) == true }
        return alert.runModal() == .alertFirstButtonReturn
    }

    /// Help ▸ Troubleshooting ▸ Open Task Manager: Chrome's own, which belongs to the browser, as in Arc. Any open page's
    /// hidden Chrome window can open it, so no tab in front is no reason to refuse (bug-855, ChromeCommandPages).
    private func openTaskManager() {
        let elsewhere = mainWindows.filter { $0 !== main }.flatMap { $0.browsers.runtimes.values.map(\.browser) }
            + littleWindows.compactMap(\.browser)
        let pages = ChromeCommandPages.order(front: main.currentBrowser, sameWindow: main.browsers.runtimes.values.map(\.browser),
                                             elsewhere: elsewhere)
        if let page = pages.first(where: { $0.runChromeCommand("IDC_TASK_MANAGER") }) {
            PestoLog.note("task manager: opened from \(page === main.currentBrowser ? "the page in front" : "another open page")")
            return
        }
        PestoLog.note("task manager: no page open, \"Open a Page First\"")
        main.showToast(.openPageFirst)
    }

    /// Started on a new tab: for the next minute, the log says what makes a window show a tab again, and when, as the
    /// first frames of Pesto's own code (a reporter saw the last tab come back a few seconds after such a start, bug-1298).
    private func logWhatEndsTheNewTabStart() {
        let start = Date()
        store.onShowsATabAgain = { [weak self] window, tab in
            guard let self else { return }
            self.store.onShowsATabAgain = nil
            let after = Date().timeIntervalSince(start)
            guard after < 60 else { return }
            let frames = Thread.callStackSymbols.dropFirst(2).filter { $0.contains(" Pesto ") }.prefix(8)
                .map { $0.split(separator: " ", omittingEmptySubsequences: true).dropFirst(3).first.map(String.init) ?? "?" }
            PestoLog.note("launch: a window shows tab \(tab.uuidString.prefix(8)) \(String(format: "%.1f", after)) s after starting on a new tab, from \(frames.joined(separator: " < "))")
        }
    }

    func openExternalURL(_ url: String) {
        if FirstLaunch.holds(link: url, welcoming: isOnboarding) {
            pendingURLs.append(url)
            _ = main.raiseImport()
            NSApp.activate(ignoringOtherApps: true)
            return
        }
        // A link from another app soon after starting on a new tab: its tab is what the window
        // shows, so the bar that was waiting for a new tab goes.
        if store.settings.startOnNewTab, let m = main, m.commandBar.isOpen, m.selectedTab == nil { m.commandBar.close() }
        // A page in a named tab container (`ext+container:`, the Firefox extension's format, bug-1716): asked about first.
        if ContainerLink.isLink(url) {
            let normal = useNormalWindow()
            normal.showWindow(nil)
            if !HitchMonitor.background { NSApp.activate(ignoringOtherApps: true) }
            ContainerLinkOpen.offer(url, over: normal.window, from: "another app")
            return
        }
        if let u = URL(string: url), u.scheme?.lowercased() == "pesto" {
            if Self.isUserFacing(u) || UserDefaults.standard.bool(forKey: "scriptingURLs") {
                handleInternalURL(u)
            } else {
                NSLog("Pesto: ignored %@ from another app (defaults write local.armaan.pestobrowser scriptingURLs -bool YES allows it)", url)
            }
            return
        }
        // Pesto came forward for this link and AppKit made another browser window key on the way (a full-screen one on
        // another display): the window in use is still the one before, and the link opens in its space and profile.
        if let before = beforeComingForward?.forLink(at: store.clock.now, pestoActive: NSApp.isActive),
           mainWindows.contains(where: { $0.windowID == before.window && !$0.isStandalone }) {
            store.activeWindowID = before.window
        }
        // Links from other apps never land in an incognito window (Chrome does the same).
        useNormalWindow()
        // bug-1930: and not in a window on a desktop the user has left while one is on the desktop they're on.
        useNormalWindowOnShowingDesktop()
        // Arc's Air Traffic Control: the first matching route, else the default
        // ("Links from other apps open in Little Arc").
        switch store.settings.destination(forExternalURL: url) {
        case .littleWindow(let space):
            // bug-258: the route's space names the page's profile and where ⌘O sends it.
            openLittleWindow(url: url, space: openableSpace(space), fromOtherApp: true)
            return
        case .space(let id) where store.space(id) != nil:
            let target = useNormalWindow(forSpace: id)
            store.createTab(url: url, in: id, select: true, window: target.windowID, fresh: true)
        case .space, .mostRecentSpace:
            let tab = store.createTab(url: url, select: true, fresh: true)
            main.browsers.beginRedirectRouting(for: tab.id, space: store.focusedSpaceID(window: main.windowID))
        }
        main.showWindow(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    // MARK: Menu bar (bug-231)

    /// Settings ▸ Advanced ▸ "Keep Pesto in the menu bar": the item is there while the setting is
    /// on. A test copy in the background leaves the menu bar to the installed Pesto.
    private func observeMenuBarMode() {
        observeChanges(of: { [store] in store.settings.keepInMenuBar }) { [weak self] on in
            guard let self else { return }
            if on, menuBarItem == nil, !HitchMonitor.background {
                menuBarItem = MenuBarItem { [weak self] menu in self?.buildMenuBarItemMenu(menu) }
            } else if !on {
                menuBarItem?.remove()
                menuBarItem = nil
                // Turned off from Settings opened in the menu bar: the windows come back, or
                // nothing of Pesto would be left to click.
                if inMenuBar { main.showWindow(nil) }
            }
        }
    }

    private func buildMenuBarItemMenu(_ menu: NSMenu) {
        for id in ["newWindow", "newIncognitoWindow", "newLittleWindow"] { menu.addItem(item(id)) }
        menu.addItem(.separator())
        menu.addItem(item("settings"))
        menu.addItem(.separator())
        menu.addItem(withTitle: "Quit Pesto", action: #selector(quitFromMenuBar), keyEquivalent: "").target = self
    }

    /// The menu bar item's Quit, and the tests: Pesto quits for real.
    @objc func quitFromMenuBar() {
        quittingFromMenuBar = true
        NSApp.terminate(nil)
    }

    private var menuBarItem: MenuBarItem?
    private var quittingFromMenuBar = false
    /// The quit asked about or under way, so one ⌘Q asks once (bug-426).
    private var quitRequests = QuitRequests()

    /// Chromium stopped the quit (a page's "Leave site?" ▸ Stay): the next ⌘Q asks again.
    func quitWasCancelled() {
        PestoLog.note("quit: cancelled by a page")
        quitRequests.cancelled()
        // The quit dropped the engine's spare pages: the next tab would take one with no page (bug-1090). New ones
        // are made as tabs open.
        SparePages.shared.dropAll()
    }
    /// ⌘Q put Pesto in the menu bar, and no browser window has been opened since.
    private(set) var inMenuBar = false


    private func quitSource() -> MenuBarMode.QuitSource {
        if isRelaunching { return .relaunch }
        if quittingFromMenuBar { return .menuBarItem }
        if let e = NSAppleEventManager.shared().currentAppleEvent,
           e.eventClass == AEEventClass(kCoreEventClass), e.eventID == AEEventID(kAEQuitApplication) { return .appleEvent }
        return .appMenu
    }

    /// ⌘Q with the setting on: what a quit would close closes (Little Windows into the Library,
    /// incognito windows with their session, every page), the browser windows a relaunch would
    /// bring back are put away, and Pesto leaves the Dock. Chromium keeps running, so ⌥⌘N and the
    /// menu bar item open a window at once.
    private func stayInMenuBar() {
        PestoLog.note("menu bar: quit keeps Pesto in the menu bar")
        closeLittleWindows()
        settingsWindow?.close()
        let plan = MenuBarMode.windowsOnQuit(mainWindows.map { .init(id: $0.windowID, kind: $0.isIncognito ? .incognito : $0.isBlank ? .blank : .normal) },
                                            active: store.activeWindowID, restoreWindows: store.settings.restoreWindows)
        for c in mainWindows where plan.close.contains(c.windowID) { c.window?.close() }
        for c in mainWindows {
            c.saveFrameNow()
            c.putAway()
        }
        store.saveAll()
        inMenuBar = true
        settleDockIcon()
    }

    /// A browser window is about to show: the ones put away come back with it, as after a launch.
    func browserWindowWillShow(_ c: MainWindowController) {
        guard inMenuBar else { return c.bringBack() }
        inMenuBar = false
        leaveMenuBarForWindow()
        PestoLog.note("menu bar: browser windows back")
        for w in mainWindows {
            w.bringBack()
            if w !== c { w.window?.orderFront(nil) }
        }
    }

    /// Any window of Pesto's about to show: the Dock icon and the app menu come back first, or the
    /// window would come up in an app macOS treats as menu-bar-only.
    private func leaveMenuBarForWindow() {
        guard NSApp.activationPolicy() != .regular else { return }
        NSApp.setActivationPolicy(.regular)
        if NSApp.isHidden { NSApp.unhide(nil) }
    }

    /// In the menu bar with nothing open: no Dock icon, and the app in front before ⌘Q gets the keyboard.
    private func settleDockIcon() {
        let open = littleWindows.contains { $0.window?.isVisible == true }
            || mainWindows.contains { $0.window?.isVisible == true }
        guard !MenuBarMode.showsInDock(inMenuBar: inMenuBar, windowsOpen: open), NSApp.activationPolicy() == .regular else { return }
        NSApp.hide(nil)
        NSApp.setActivationPolicy(.accessory)
    }

    // MARK: Browser windows

    /// Menu commands and new tabs follow the browser window the user is in. Its key
    /// window is often a child (a page, the command bar, the find bar).
    private func followKeyWindow() {
        // Synchronous: a shortcut right after a click must already go to the new window.
        // Main covers windows raised while Pesto is in the background (Mission Control, the Window menu).
        for name in [NSWindow.didBecomeKeyNotification, NSWindow.didBecomeMainNotification] {
            NotificationCenter.default.addObserver(forName: name, object: nil, queue: .main) { [weak self] note in
                MainActor.assumeIsolated {
                    guard let self, var w = note.object as? NSWindow else { return }
                    while let parent = w.parent { w = parent }
                    if name == NSWindow.didBecomeKeyNotification { self.noteKeyWindow(w) }
                    if let c = self.mainWindows.first(where: { $0.window === w }) {
                        self.store.activeWindowID = c.windowID
                        self.retitleFlippingRows()
                    }
                    self.littleWindows.first { $0.window === w }?.refreshTarget()
                }
            }
        }
        // The order windows went to the Dock in, for the reopen: the one minimized last comes back first (bug-2069).
        NotificationCenter.default.addObserver(forName: NSWindow.didMiniaturizeNotification, object: nil, queue: .main) { [weak self] note in
            MainActor.assumeIsolated {
                guard let self, let w = note.object as? NSWindow else { return }
                self.minimizedOrder.compact()
                self.minimizedOrder.addPointer(Unmanaged.passUnretained(w).toOpaque())
            }
        }
    }

    /// Chromium's extension install prompt for a page in `window` (bug-998), as the engine hands it over
    /// (`browser:asksExtensionInstall:…` in PestoEngine.h) or tests make it up: Pesto's sheet when
    /// it takes the prompt, and the way to take the sheet down; nil leaves the prompt to Chromium. pesto.log says which,
    /// and later the answer.
    func askExtensionInstall(_ prompt: [String: Any], icon: NSImage?, over window: NSWindow, acceptDelay: TimeInterval,
                             answer: @escaping (Bool) -> Void) -> (() -> Void)? {
        let name = prompt[ExtensionInstallAsk.Key.name] as? String ?? ""
        guard let ask = ExtensionInstallAsk(bridge: prompt),
              let dialog = extensionInstallPrompts.offer(ask, icon: icon, over: window, acceptDelay: acceptDelay, answer: { accepted in
                  PestoLog.note("extension install \(name) answered \(accepted)")
                  answer(accepted)
              }) else {
            PestoLog.note("extension install asked \(name): left to Chromium")
            return nil
        }
        PestoLog.note("extension install asked \(name): \(extensionInstallPrompts.readout())")
        return { [weak dialog] in dialog?.close() }
    }

    /// Chromium's "Save password?" for a page in `window` (bug-1513), as the engine hands it over (`browser:asksPasswordSave:…`
    /// in PestoEngine.h) or tests make it up: Arc's sheet, and the way to take it down; nil leaves
    /// the prompt to Chromium's bubble. pesto.log says which, and later the answer.
    func askPasswordSave(_ prompt: [String: Any], over window: NSWindow,
                         answer: @escaping (PasswordSavePrompt.Answer) -> Void) -> (() -> Void)? {
        guard let ask = PasswordSavePrompt(bridge: prompt),
              let dialog = passwordSavePrompts.offer(ask, over: window, answer: { choice in
                  PestoLog.note("password save \(ask.host) answered \(choice)")
                  answer(choice)
              }) else {
            PestoLog.note("password save asked: left to Chromium")
            return nil
        }
        PestoLog.note("password save asked \(ask.host): \(passwordSavePrompts.readout())")
        return { [weak dialog] in dialog?.close() }
    }

    /// A page an extension opens as a tab. Its options page stays one tab, as in Chrome and
    /// Arc: opening it again selects the open one (bug-38).
    /// `profile` is the Chromium profile folder whose extension asked, nil for the focused page's.
    /// `singleton`: an open tab with the page in that profile is selected instead of a new one.
    /// `select` false opens a new tab behind (tabs.create's active: false). `askedByPesto` false: an extension opened it on
    /// its own, and a page for another space's profile waits there, behind, without switching the window
    /// (ExtensionPagePlacement.comesForward, bug-1792). Returns the new tab, its window and whether it came forward, nil when
    /// an open tab was selected or left as it was.
    @discardableResult
    func openExtensionPage(_ url: String, window: UUID, profile: String? = nil, singleton: Bool = false,
                           select: Bool = true, askedByPesto: Bool = true) -> (tab: UUID, window: UUID, forward: Bool)? {
        // Extensions run in the normal profile, so Chrome opens their pages in a normal window:
        // in an incognito one the page can't load (bug-107). Incognito is Default's off the record.
        var window = window, profile = profile
        if mainWindows.first(where: { $0.windowID == window })?.isIncognito == true {
            let normal = useNormalWindow()
            if !normal.isIncognito {
                window = normal.windowID
                profile = profile ?? "Default"
                normal.showWindow(nil)
            }
        }
        let page = { (u: String) in u.split(separator: "#", maxSplits: 1).first.map(String.init) ?? u }
        let space = { (id: UUID) in ExtensionPagePlacement.Space(id: id, profile: self.store.profileDirectoryName(space: id)) }
        let open = store.allTabs().compactMap { t -> (tab: UUID, space: UUID)? in
            guard t.tab.map({ page($0.url) == page(url) }) == true, let sid = store.spaceID(ofItem: t.id) else { return nil }
            return (t.id, sid)
        }
        let target = ExtensionPagePlacement.target(
            focused: space(store.focusedSpaceID(window: window)),
            spaces: store.orderedSpaces.filter { !store.isIncognito(space: $0.id) }.map { space($0.id) },
            profile: profile, openTabs: open, containerTabs: Set(open.map(\.tab).filter { store.container(ofItem: $0) != nil }),
            singleton: singleton || ExtensionStore.shared.optionsPageOwner(url) != nil)
        let forward = ExtensionPagePlacement.comesForward(target, focused: store.focusedSpaceID(window: window),
                                                          spaceOfTab: { self.store.spaceID(ofItem: $0) }, askedByPesto: askedByPesto)
        if !forward { PestoLog.note("extension page for another space: opened behind, the window stays") }
        switch target {
        case .select(let tab):
            if forward { store.selectTab(tab, window: window) }
            return nil
        case .create(let sid):
            return (store.createTab(url: url, in: sid, select: select && forward, window: window).id, window, forward)
        }
    }

    /// The window links from other apps, the Library and Little Windows go to: the
    /// normal window in use last, never an incognito or Blank Window.
    /// Settings ▸ Extensions ▸ Install from .crx File… (bug-1065): the package goes to Chrome's own installer the way Chrome
    /// takes one, let go on chrome://extensions with Developer mode on, so Pesto's install sheet asks (bug-998), Chrome checks
    /// the signature and keeps the package's update address (an unpacked folder gets neither). A file that isn't a current
    /// package (CrxPackage) isn't opened; its message comes back for Settings to show. Logged as "crx install: …".
    @discardableResult
    func installCrx(_ file: URL) -> String? {
        let header = (try? FileHandle(forReadingFrom: file)).map { h -> [UInt8] in
            defer { try? h.close() }
            return [UInt8]((try? h.read(upToCount: 12)) ?? Data())
        } ?? []
        if let why = CrxPackage.message(CrxPackage.check(header: header)) {
            PestoLog.note("crx install: \(file.lastPathComponent): \(why)")
            return why
        }
        let window = useNormalWindow()
        settingsWindow?.close()
        window.showWindow(nil)
        let tab = store.createTab(url: "chrome://extensions", select: true, window: window.windowID)
        PestoLog.note("crx install: \(file.lastPathComponent): opening chrome://extensions")
        dropCrxWhenReady(file, tab: tab.id, in: window, tries: 0)
        return nil
    }

    /// Once the extensions page has loaded: Developer mode on (Chrome takes a dropped package only then), then the drop.
    private func dropCrxWhenReady(_ file: URL, tab: UUID, in window: MainWindowController, tries: Int) {
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) { [weak self, weak window] in
            guard let self, let window else { return }
            guard let browser = window.browsers.runtime(for: tab)?.browser, browser.currentURL.hasPrefix("chrome://extensions"),
                  !browser.isLoading, browser.containerView.window != nil else {
                if tries < 60 { self.dropCrxWhenReady(file, tab: tab, in: window, tries: tries + 1) } else {
                    PestoLog.note("crx install: \(file.lastPathComponent): chrome://extensions didn't load")
                }
                return
            }
            browser.executeJavaScript("chrome.developerPrivate.updateProfileConfiguration({inDeveloperMode:true})")
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) { [weak browser] in
                guard let browser else { return }
                PageFileDrop.drop(file.path, on: browser.containerView)
                PestoLog.note("crx install: \(file.lastPathComponent): dropped on chrome://extensions")
            }
        }
    }

    @discardableResult
    func useNormalWindow() -> MainWindowController {
        if main.isStandalone, let normal = mainWindows.first(where: { $0.windowID == store.lastNormalWindowID })
            ?? mainWindows.first(where: { !$0.isStandalone }) {
            store.activeWindowID = normal.windowID
        }
        return main
    }

    /// A link from another app (bug-1930): the normal window in use, unless it is on a macOS desktop the user has left and
    /// another is on the one they're on (LinkWindow), so macOS doesn't switch desktops for it.
    private func useNormalWindowOnShowingDesktop() {
        guard let inUse = main, !inUse.isStandalone else { return }
        var seen = Set<UUID>()
        let windows = NSApp.orderedWindows.compactMap { w in mainWindows.first { $0.window === w } }
            .filter { !$0.isStandalone && seen.insert($0.windowID).inserted }
            .map { LinkWindow.Candidate(id: $0.windowID, onShowingDesktop: $0.isOnShowingDesktop) }
        store.activeWindowID = LinkWindow.choose(inUse: inUse.windowID, windows: windows)
    }

    /// Settings ▸ Containers ▸ Clear Data… (bug-1535): Chrome's Delete browsing data in a new tab in that container, in a
    /// normal window, as Clear Browsing Data opens it for the space's profile. The tab's row shows the container's colour.
    func openContainerClearData(_ id: UUID) {
        let (normal, space) = useContainerSpace(containerProfile: store.container(id)?.profileID)
        _ = store.createTab(url: TabContainerRule.clearDataPage, in: space, select: true, window: normal.windowID, container: id)
        normal.showWindow(nil)
    }

    /// Settings ▸ Profiles' pages (Clear Browsing Data, Search Settings…): Chromium's page for that profile (nil: Default),
    /// one tab of it per profile, in a normal window, which comes back for the caller to show.
    func openProfilePage(_ url: String, profileID: UUID?) -> MainWindowController {
        let window = useNormalWindow()
        openExtensionPage(url, window: window.windowID, profile: store.profile(profileID)?.directoryName ?? "Default", singleton: true)
        return window
    }

    /// The normal window and the space on the container's profile (nil: Default) a tab opened straight into a container
    /// goes to (bug-1749, bug-2012): the window's own space when it is on that profile, else the first on it, a new
    /// one when there is none.
    func useContainerSpace(containerProfile: UUID? = nil) -> (MainWindowController, UUID) {
        let last = useNormalWindow()
        let space = store.spaceForContainerTab(window: last.windowID, containerProfile: containerProfile)
            ?? store.focusedSpaceID(window: last.windowID)
        return (useNormalWindow(forSpace: space), space)
    }

    /// The normal window a page sent to `spaceID` opens in (SpaceWindow): one already showing
    /// the space, else the one in use last, which then switches to it.
    @discardableResult
    func useNormalWindow(forSpace spaceID: UUID) -> MainWindowController {
        let last = useNormalWindow()
        guard !last.isStandalone else { return last }
        var seen = Set<UUID>()
        let normal = NSApp.orderedWindows.compactMap { w in mainWindows.first { $0.window === w } }
            .filter { !$0.isStandalone && seen.insert($0.windowID).inserted }
            .map { (id: $0.windowID, space: store.focusedSpaceID(window: $0.windowID)) }
        store.activeWindowID = SpaceWindow.window(for: spaceID, windows: normal, lastUsed: last.windowID)
        return main
    }

    /// Arc's New Window (⌘N): another window on the space in use, cascaded from the
    /// current one, with the command bar up. With every window closed it brings the
    /// hidden one back instead. New Incognito Window (⇧⌘N) and Blank Window (⌃⌘N) always open
    /// a new one. With `url` (a page's Open Link in New Window) the window opens on that page instead.
    /// Returns the window, for AppleScript's `make new window`. `space`: the space a link asked for (a Little Window's
    /// ⇧-click and its Open Link in New Window, bug-1771), so the window opens there, in that space's profile, not on the space
    /// the last browser window shows.
    @discardableResult
    func openNewWindow(incognito: Bool = false, blank: Bool = false, url: String? = nil, space: UUID? = nil) -> MainWindowController {
        let linkSpace = space.flatMap { id in store.orderedSpaces.contains { $0.id == id } ? id : nil }
        let withSpaces = mainWindows.filter { !$0.isStandalone }
        let spacesShown = withSpaces.contains { $0.window?.isVisible == true || $0.window?.isMiniaturized == true }
        // ⌘N opens a window with tabs of its own, as in Dia (PestoCore NewWindow).
        let blank = blank || NewWindow.kind(incognito: incognito, spacesShown: spacesShown, forSpace: linkSpace != nil) == .ownTabs
        if !incognito, !blank, let hidden = withSpaces.first, !spacesShown {
            hidden.showWindow(nil)
            if !HitchMonitor.background { NSApp.activate(ignoringOtherApps: true) }
            if let linkSpace { store.focusSpace(linkSpace, window: hidden.windowID) }
            if let url { store.createTab(url: url, in: linkSpace, select: true, window: hidden.windowID) }
            return hidden
        }
        // From a window in full screen, the new one goes full screen on a Space of its own (bug-528). A page's video in full
        // screen counts too, in the window (Chrome's engine) or in a window of its own on the Space in view (WebKit's on
        // Safari's engine, Full-screen videos in their own Space): macOS 27 put the new window on a Space of its own by
        // itself, windowed in the black, and the Space stayed once it closed (bug-1843).
        let current = main.flatMap { m in m.window.flatMap { $0.isVisible ? (m, $0) : nil } }
        let videoFullScreen = NSApp.windows.first { $0.isVisible && $0.isOnActiveSpace && $0.styleMask.contains(.fullScreen) }
        let placement = NewWindowPlacement.of(
            source: current?.1.frame ?? videoFullScreen?.frame,
            sourceFullScreen: current?.1.styleMask.contains(.fullScreen) == true || videoFullScreen != nil,
            screen: (videoFullScreen?.screen ?? current?.1.screen ?? NSScreen.main)?.visibleFrame,
            defaultSize: MainWindowController.defaultSize)
        let frame = placement.frame.map(NSStringFromRect)
        // Incognito from a space goes in that space's profile's off-the-record one, as in Chrome (bug-620), and a
        // Blank Window takes that space's profile, as in Arc (bug-954).
        let fromSpace = linkSpace ?? main.map { $0.focusedSpaceID } ?? store.focusedSpaceID(window: store.lastNormalWindowID)
        let session = incognito ? store.addIncognitoWindow(frame: frame, profileID: store.profileID(space: fromSpace))
            : blank ? store.addBlankWindow(frame: frame, profileID: store.profileID(space: fromSpace))
            : store.addWindow(spaceID: linkSpace ?? store.focusedSpaceID(window: store.lastNormalWindowID), frame: frame)
        // It looks like the window it was opened from.
        if blank, !incognito, let look = store.space(fromSpace)?.theme, var own = session.focusedSpaceID.flatMap(store.space) {
            own.theme = look
            store.updateSpace(own)
        }
        if placement.opensFullScreen { store.updateWindow(session.id) { $0.fullScreen = true } }
        // It goes into full screen before it shows, so it never shows windowed (bug-1318), and the bar comes up once the
        // window is on its own Space, not on the one it left.
        let c = showNewWindow(session, inFullScreen: placement.opensFullScreen,
                              then: url == nil ? { $0.openCommandBar(.newTab) } : nil)
        if let url { store.createTab(url: url, select: true, window: c.windowID) }
        return c
    }

    /// `then` runs once the window is in full screen with `inFullScreen`, else once it is shown.
    /// The window number of the browser window nearest the front, for a background test copy's new window.
    private func frontmostBrowserWindowNumber() -> Int? {
        let existing = Set(mainWindows.compactMap(\.window))
        return NSApp.orderedWindows.first(where: { existing.contains($0) && $0.isVisible })?.windowNumber
            ?? mainWindows.compactMap(\.window).first(where: \.isVisible)?.windowNumber
    }

    @discardableResult
    private func showNewWindow(_ session: WindowSession, inFullScreen: Bool = false,
                               then: ((MainWindowController) -> Void)? = nil) -> MainWindowController {
        // A background test copy (PESTO_TEST_BACKGROUND) opens the window just above its frontmost sibling; only it needs
        // to know which that is.
        let existingFrontmost = HitchMonitor.background ? frontmostBrowserWindowNumber() : nil
        let c = MainWindowController(app: self, session: session)
        mainWindows.append(c)
        store.activeWindowID = c.windowID
        if inFullScreen {
            c.showInFullScreen(then: then.map { then in { [weak c] in if let c { then(c) } } })
        } else {
            c.showWindow(TestScreen.newWindowPresentation(background: HitchMonitor.background,
                                                          existingFrontmostWindowNumber: existingFrontmost))
        }
        // A background test instance (PESTO_TEST_BACKGROUND) never comes to the front.
        if !HitchMonitor.background { NSApp.activate(ignoringOtherApps: true) }
        if !inFullScreen { then?(c) }
        return c
    }

    /// A Blank Window's "Move to…" (Arc 1.172): its tabs go to the top of the space's Today, the one
    /// it had open opens in the main window with its page as it was, and the Blank Window closes.
    func moveBlankWindow(_ c: MainWindowController, toSpace sid: UUID) {
        guard c.isBlank, store.space(sid) != nil, !store.isStandalone(space: sid) else { return }
        let open = store.moveBlankWindowTabs(c.windowID, toSpace: sid)
        let target = useNormalWindow(forSpace: sid)
        if let open {
            store.selectTab(open, window: target.windowID)
            if let rt = c.browsers.release(open) { target.takePage(rt) }
        } else {
            store.focusSpace(sid, window: target.windowID)
        }
        c.window?.close()
        target.showWindow(nil)
    }

    /// A tab dragged out of every Pesto window and let go (bug-219): as in Arc, a Today tab moves into
    /// a new Blank Window placed where it was dropped, with its page as it was (no reload); a pinned
    /// one stays where it is and the window opens a copy (TabTearOff.copiesTab).
    /// `screenPoint` is where the pointer let go; the window takes the size of the one it came from.
    func tearOffTab(_ id: UUID, at screenPoint: NSPoint, from source: MainWindowController) {
        guard store.item(id)?.isTab == true, !store.isIncognito(item: id) else { return }
        let size = source.window?.frame.size ?? NSSize(width: 1200, height: 800)
        let screen = NSScreen.screens.first { NSMouseInRect(screenPoint, $0.frame, false) } ?? source.window?.screen ?? NSScreen.main
        let frame = TabTearOff.frame(size: size, droppedAt: screenPoint, visible: screen?.visibleFrame ?? .zero)
        let session = store.addBlankWindow(frame: NSStringFromRect(frame))
        // A pinned tab stays in its place (its folder too) with its page, and the window opens a copy (Arc 1.174.2).
        if TabTearOff.copiesTab(pinned: store.isPinned(id)) {
            store.copyToBlankWindow(id, window: session.id)
            _ = showNewWindow(session)
            return
        }
        store.moveToBlankWindow(id, window: session.id)
        let c = showNewWindow(session)
        // Handed over now, not left for whichever window is in use next to claim it.
        if let rt = source.browsers.release(id) { c.takePage(rt) }
    }

    /// A page's context menu: Arc's Open Link in New Window, Little Arc (Little Window here)
    /// and Incognito Window. From an incognito page a new window is incognito too, as in Chrome,
    /// and nothing opens in a Little Window, whose pages load in the normal profile.
    func openLink(_ url: String, in kind: PestoLinkWindow, space: UUID?, fromIncognito: Bool) {
        // pesto:// is Pesto's scripting scheme; a page must not drive it.
        if url.lowercased().hasPrefix("pesto:") { return }
        switch kind {
        case .little where !fromIncognito: openLittleWindow(url: url, space: space)
        case .incognito: openNewWindow(incognito: true, url: url)
        default: openNewWindow(incognito: fromIncognito, url: url, space: space)
        }
    }

    /// Closing one of several windows ends it; the last normal one stays around hidden,
    /// so a Dock click brings the browser back as it was. Incognito and Blank Windows always end
    /// (a window of its own leaves its tabs in Recently Closed), and with the last incognito window the
    /// off-the-record profile goes too.
    func mainWindowWillClose(_ c: MainWindowController) {
        guard !isRelaunching, c.isStandalone || mainWindows.contains(where: { $0 !== c && !$0.isStandalone }) else { return }
        mainWindows.removeAll { $0 === c }
        c.tearDown()
        if c.isBlank { store.archiveBlankWindowTabs(c.windowID) }
        store.removeWindow(c.windowID)
        if c.isIncognito, !mainWindows.contains(where: \.isIncognito) {
            PestoEngineRuntime.endIncognitoSession()
        }
        // AppKit makes the next window key on its own; until then actions go to the frontmost.
        if let front = NSApp.orderedWindows.compactMap({ w in mainWindows.first { $0.window === w } }).first {
            store.activeWindowID = front.windowID
        }
    }

    /// Every loaded page's sound, after a tab or a site was muted or unmuted.
    func applyMutes() { mainWindows.forEach { $0.browsers.applyMutes() } }

    /// A tab's live page, whichever window holds it.
    func runtime(for tabID: UUID) -> TabRuntime? {
        for w in mainWindows { if let rt = w.browsers.runtime(for: tabID) { return rt } }
        return nil
    }

    func applicationDockMenu(_ sender: NSApplication) -> NSMenu? {
        let menu = NSMenu()
        for (title, id) in [("New Window", "newWindow"), ("New Incognito Window", "newIncognitoWindow")] {
            let item = NSMenuItem(title: title, action: #selector(menuAction(_:)), keyEquivalent: "")
            item.representedObject = id
            item.target = self
            menu.addItem(item)
        }
        return menu
    }

    /// The key window when it is a page's DevTools undocked into a window of their own (a browser window's tab or a
    /// Little Window's page): titled and hanging from no window, where docked DevTools sit in their page's card (bug-2150).
    var keyUndockedDevToolsWindow: NSWindow? {
        guard let key = NSApp.keyWindow, key.parent == nil, key.styleMask.contains(.titled) else { return nil }
        let pages = mainWindows.flatMap { $0.browsers.runtimes.values.map(\.browser) } + littleWindows.compactMap(\.browser)
        return pages.contains { $0.devToolsWindow === key } ? key : nil
    }

    // MARK: Little Windows

    /// The little window that owns the key window (the window itself, or its
    /// Chrome-style page window, which is a child).
    var keyLittleWindow: LittleWindowController? {
        if let key = NSApp.keyWindow {
            return littleWindows.first { !$0.isParked && ($0.window === key || key.hangs(on: $0.window) || ($0.window?.drawnIn === key && $0.hasKeysInWindow)) }
        }
        // No key window while the app is inactive (e.g. during a pesto:// handoff from a
        // second launch): the frontmost window stands in for it.
        // Never a window no one can see: Chrome's own on the Chromium engine (a page's DevTools window before Pesto
        // takes its frontend, the window holding a profile's pages) stays on screen at alpha 0.
        // A Little Window (or Peek) is a panel of its own; other panels (Peek's dimming, tooltips) never count.
        // The window server's order, front to back: NSApp.orderedWindows leaves panels out, so a Little
        // Window was never the front one there and Back (⌘[, pesto://action/goBack) sent while Pesto wasn't
        // the active app went to the browser window behind it (bug-495's little-window-typed-back failed so).
        let onScreen = (NSWindow.windowNumbers(options: []) ?? []).compactMap { NSApp.window(withWindowNumber: $0.intValue) }
        guard let front = (onScreen.isEmpty ? NSApp.orderedWindows : onScreen).first(where: { $0.isVisible && $0.alphaValue > 0 && (!($0 is NSPanel) || $0 is LittleWindow) }) else { return nil }
        if let little = littleWindows.first(where: { !$0.isParked && ($0.window === front || $0.window === front.parent) }) { return little }
        // A Peek is a child of the browser window, above it.
        return littleWindows.first { !$0.isParked && $0.window?.isVisible == true && $0.window?.parent === front }
    }

    /// A space a link from outside may name (pesto://open, an Air Traffic Control Little Window):
    /// one that exists and isn't incognito, else nil, the space in use.
    private func openableSpace(_ id: UUID?) -> UUID? {
        id.flatMap { store.space($0) != nil && !store.isIncognito(space: $0) ? $0 : nil }
    }

    /// Creates a little window without showing it (`url` nil = popup host).
    func makeLittleWindow(url: String?, opener: PestoBrowser? = nil, space: UUID? = nil, fromTab: UUID? = nil) -> LittleWindowController {
        leaveMenuBarForWindow()
        let w = LittleWindowController(app: self, url: url, opener: opener, fromTab: fromTab, space: space)
        littleWindows.append(w)
        return w
    }


    /// `fromTab`: the tab a link came from, whose profile and container the window takes (a container's ⌥⌘-click, bug-1751).
    @discardableResult
    func openLittleWindow(url: String, activate: Bool = true, opener: PestoBrowser? = nil, space: UUID? = nil,
                          fromOtherApp: Bool = false, fromTab: UUID? = nil) -> LittleWindowController {
        // The browser windows stay where they were (bug-607): for a link, where they were before Pesto came forward for it.
        // They go back at once, before the Little Window is made, and again as it comes up.
        var behind = BrowserWindowsBehind.none
        if activate {
            let before = fromOtherApp ? beforeComingForward?.forLink(at: store.clock.now, pestoActive: NSApp.isActive)?.stack : nil
            behind = BrowserWindowsBehind(mainWindows.compactMap(\.window), stack: before ?? StackedWindow.onScreen())
            behind.putBack(clickedIfKey: false)
        }
        let w = makeLittleWindow(url: url, opener: opener, space: space, fromTab: fromTab)
        // Opened over another app (a link from it, the shortcut pressed in it): it goes back there (bug-430).
        if activate {
            w.focusReturn = LittleWindowReturn(app: frontmostApps.returnApp(at: store.clock.now))
            w.browsersBehind = behind
            w.show()
        } else {
            w.orderFrontInBackground()
        }
        return w
    }

    /// Arc's Peek: a Little Window over `parent` that closes when a click lands past it.
    /// One per tab (bug-242): a Peek another tab left waiting stays.
    /// `reopenedAt`: ⇧⌘T brought it back, the pointer there (screen coordinates, bug-944).
    /// `opener`: a page's pop-up (bug-1371), which `opener` fills: the Peek hosts it and returns its browser.
    @discardableResult
    func openPeek(url: String, over parent: MainWindowController, fromTab tabID: UUID? = nil, reopenedAt: NSPoint? = nil,
                  opener: PestoBrowser? = nil) -> PestoBrowser? {
        for p in littleWindows where p.peekParent === parent && (!p.isParked || p.peekSourceTab == tabID) { p.closeWindow() }
        let w = LittleWindowController(app: self, url: opener == nil ? url : nil, peekOver: parent, opener: opener, fromTab: tabID)
        if opener != nil { w.state.url = url }
        littleWindows.append(w)
        // Arc badges the tab the Peek came from with the peeked page's favicon (modalIcon), also
        // while the Peek waits on it.
        if let tabID { parent.sidebarUI.peekBadges[tabID] = .init(iconKey: FaviconKey.sectionKey(for: url)) }
        w.showAsPeek(fromTab: tabID, reopenedAt: reopenedAt)
        return w.browser
    }

    func removeLittleWindow(_ w: LittleWindowController) {
        littleWindows.removeAll { $0 === w }
        if inMenuBar { DispatchQueue.main.async { [weak self] in self?.settleDockIcon() } }
        if let parent = w.peekParent, let tab = w.peekSourceTab,
           !littleWindows.contains(where: { $0.peekParent === parent && $0.peekSourceTab == tab }) { parent.sidebarUI.peekBadges[tab] = nil }
        // A Peek gone from the list never stands for the sidebar's address field (bug-706).
        w.peekParent?.syncPeekAddress()
    }

    private func updateLittleWindowArchiveTimer() {
        if littleWindows.isEmpty {
            littleWindowArchiveCheck?.cancel()
            littleWindowArchiveCheck = nil
            littleWindowLastUsed.removeAll()
        } else if littleWindowArchiveCheck == nil {
            littleWindowArchiveCheck = composition.clock.every(60) { [weak self] in self?.archiveIdleLittleWindows() }
        }
    }

    private func archiveIdleLittleWindows() {
        let now = Date(), rule = store.settings.littleWindowArchiveAfter
        let open = Set(littleWindows.map(ObjectIdentifier.init))
        littleWindowLastUsed = littleWindowLastUsed.filter { open.contains($0.key) }
        // A Peek belongs to its tab; only Little Windows of their own are archived (Arc).
        for w in littleWindows where !w.isPeek {
            let id = ObjectIdentifier(w), isKey = w.window?.isKeyWindow == true
            if isKey || littleWindowLastUsed[id] == nil { littleWindowLastUsed[id] = now; continue }
            if rule.expired(lastUsed: littleWindowLastUsed[id]!, now: now, isKey: isKey) {
                PestoLog.note("archiving a Little Window left alone for \(rule.label)")
                w.closeWindow()
            }
        }
    }

    func closeLittleWindows() {
        for w in littleWindows { w.closeWindow() }
    }

    /// pesto:// URLs any app may send: they do what the user could do from the Dock.
    /// The rest (action, navigate, key, import, debug, open with a file: or javascript:
    /// URL) run scripts, DevTools Protocol and key presses, so a link in a mail or another
    /// browser must not reach them. PESTO_COMMAND_FILE and the scriptingURLs default do.
    static func isUserFacing(_ u: URL) -> Bool {
        switch u.host {
        case "commandbar", "dismiss":
            return true
        case "open":
            let target = URLComponents(url: u, resolvingAgainstBaseURL: false)?.queryItems?.first { $0.name == "url" }?.value
            let scheme = target.flatMap { URL(string: $0)?.scheme?.lowercased() }
            return scheme == "http" || scheme == "https"
        default:
            return false
        }
    }

    /// pesto://commandbar?query=…&mode=edit, pesto://action/<id>,
    /// pesto://open?url=…[&space=<space id>][&background=1|&little=1], pesto://dismiss.
    func handleInternalURL(_ u: URL) {
        let comps = URLComponents(url: u, resolvingAgainstBaseURL: false)
        func q(_ name: String) -> String? { comps?.queryItems?.first { $0.name == name }?.value }
        // What comes forward is InternalURLRaise's. A background test instance
        // (PESTO_TEST_BACKGROUND) never comes to the front.
        let little = u.host == "open" && q("little") == "1"
        let background = u.host == "open" && q("background") == "1"
        if InternalURLRaise.raises(host: u.host, little: little, background: background, littleWindowIsKey: keyLittleWindow != nil),
           !HitchMonitor.background {
            main.showWindow(nil)
            NSApp.activate(ignoringOtherApps: true)
        }
        switch u.host {
        case "commandbar":
            // With the bar already open a new query is the next keystroke, not a new session.
            if !(main.commandBar.isOpen && q("query") != nil) { main.openCommandBar(q("mode") == "edit" ? .editURL : .newTab) }
            if let text = q("query") {
                // With New tab opens ▸ Home Page the New Tab's bar opens a turn later: the query goes in then.
                if main.homeTabBarPending { main.afterHomeTabBar = { [weak main] in main?.commandBar.setQuery(text) } } else { main.commandBar.setQuery(text) }
            }
        case "action":
            perform(String(u.path.dropFirst()))
        case "navigate":
            // Load a URL in the focused tab / split pane (scripting).
            if let url = q("url") { main.loadInSelectedTab(url) }
        case "open":
            guard let url = q("url") else { break }
            // As for a link from another app (openExternalURL): its tab is what the window shows, so the bar
            // that was waiting for a new tab goes. On CEF the new page's window took the bar's key and closed it anyway.
            if !background, !little, store.settings.startOnNewTab, let m = main, m.commandBar.isOpen, m.selectedTab == nil {
                m.commandBar.close()
            }
            // space=<id> (bug-168): a real, normal space, as Air Traffic Control routes to; an unknown
            // or incognito one opens where it did before, in the space in use.
            let space = openableSpace(q("space").flatMap(UUID.init(uuidString:)))
            if little {
                openLittleWindow(url: url, space: space)
            } else if let space {
                // Held: useNormalWindow(forSpace:) can change which window is main.
                let target = useNormalWindow(forSpace: space)
                let tab = store.createTab(url: url, in: space, select: !background, window: target.windowID, fresh: true)
                if background { store.markUnread(tab.id, true); target.browsers.ensureRuntime(for: tab.id) }
                if !background, !HitchMonitor.background { target.showWindow(nil) }
            } else {
                useNormalWindow()
                let tab = store.createTab(url: url, select: !background, fresh: true)
                if background { store.markUnread(tab.id, true); main.browsers.ensureRuntime(for: tab.id) }
            }
        case "key":
            // Scripted key press through the normal event path (testing). `chars=left|right|up|down` is that
            // arrow key, as AppKit hands it over (function key, numeric pad), e.g. ⌥⌘→ for Next Space (bug-1082).
            let arrows: [String: (chars: String, code: UInt16)] = ["left": (Shortcut.left, 123), "right": (Shortcut.right, 124),
                                                                   "down": ("\u{F701}", 125), "up": ("\u{F700}", 126)]
            // To Settings or the import, or what is asked on it, while it is up.
            let settings = settingsWindow?.isUp == true ? settingsWindow : main.importWindow?.window
            guard let typed = q("chars"), let window = settings?.attachedSheet ?? settings ?? main.window else { break }
            let arrow = arrows[typed]
            let chars = arrow?.chars ?? typed
            var flags: NSEvent.ModifierFlags = arrow == nil ? [] : [.function, .numericPad]
            if q("cmd") == "1" { flags.insert(.command) }
            if q("shift") == "1" { flags.insert(.shift) }
            if q("opt") == "1" { flags.insert(.option) }
            if q("ctrl") == "1" { flags.insert(.control) }
            let codes: [String: UInt16] = ["a": 0, "s": 1, "d": 2, "f": 3, "h": 4, "g": 5, "z": 6, "x": 7, "c": 8, "v": 9, "b": 11, "q": 12, "w": 13,
                                           "e": 14, "r": 15, "y": 16, "t": 17, "1": 18, "2": 19, "3": 20, "4": 21, "6": 22, "5": 23, "=": 24, "9": 25,
                                           "7": 26, "-": 27, "8": 28, "0": 29, "]": 30, "o": 31, "u": 32, "[": 33, "i": 34, "p": 35, "l": 37, "j": 38,
                                           "k": 40, ";": 41, ",": 43, "/": 44, "n": 45, "m": 46, ".": 47, "\t": 48, "\r": 36, "\u{1b}": 53]
            let code = arrow?.code ?? codes[chars] ?? 0
            window.makeKeyAndOrderFront(nil)
            for type in [NSEvent.EventType.keyDown, .keyUp] {
                if let ev = NSEvent.keyEvent(with: type, location: .zero, modifierFlags: flags, timestamp: ProcessInfo.processInfo.systemUptime,
                                             windowNumber: window.windowNumber, context: nil, characters: chars, charactersIgnoringModifiers: chars,
                                             isARepeat: false, keyCode: code) {
                    NSApp.sendEvent(ev)
                }
            }
        case "import":
            // Headless import (scripting): pesto://import?source=arc&archive=1&settings=1, source any
            // ImportSource id that reads from disk (arc, dia, yab, ardia, phi, crest, chrome, zen…), or
            // source=bookmarks-file&file=<path> for a bookmarks .html file (bug-928).
            let source = ImportSource.allCases.first { $0.id == (q("source") ?? "arc") }
            let plan: ImportPlan?
            if source?.kind == .bookmarksFile, let file = q("file") {
                do { plan = try BookmarksFileImporter.read(URL(fileURLWithPath: file)).plan } catch {
                    plan = nil
                    NSLog("Pesto: bookmarks file not imported: %@", error.localizedDescription)
                }
            } else {
                plan = try? source.flatMap { $0.needsExportedFile ? nil : try $0.plan() }
            }
            if let plan {
                let r = store.apply(plan, includeArchive: q("archive") != "0", includeSettings: q("settings") != "0")
                favicons.reset()
                NSLog("Pesto: imported %d spaces, %d tabs, %d folders, %d archived, %d of %d tabs copied", r.spaces, r.tabs, r.folders, r.archived,
                      r.report[.tabs].copied, r.report[.tabs].total)
                // What was typed in the browser comes with its spaces, as in the import window (bug-809).
                if let source, source.kind.keepsTypedHistory {
                    store.importTypedHistory(userData: source.dataDir, sources: r.historySources, kind: source.kind) {
                        NSLog("Pesto: imported %d history entries (typed and visited)", $0)
                    }
                }
            }
        case "dismiss":
            main.dismissTransientUI()
            settingsWindow?.close()
        default:
            break
        }
    }

    // MARK: Actions

    @objc func menuAction(_ sender: NSMenuItem) {
        guard let id = sender.representedObject as? String else { return }
        perform(id)
    }

    /// Edit → Paste and Match Style (⇧⌘V) sends AppKit's `pasteAsPlainText:`, which text fields and
    /// WebKit tabs answer themselves. A Chromium page names the same command `pasteAndMatchStyle:`,
    /// so here, at the end of the responder chain, the menu item reaches it (bug-192).
    private static let chromiumPasteAndMatchStyle = NSSelectorFromString("pasteAndMatchStyle:")
    private var pageTakingPasteAndMatchStyle: NSResponder? {
        guard let responder = NSApp.keyWindow?.firstResponder, responder.responds(to: Self.chromiumPasteAndMatchStyle) else { return nil }
        return responder
    }

    @objc func pasteAsPlainText(_ sender: Any?) {
        guard let page = pageTakingPasteAndMatchStyle else { return }
        NSApp.sendAction(Self.chromiumPasteAndMatchStyle, to: page, from: sender)
    }

    /// File ▸ Notes: the notes on this Mac.
    private lazy var notesMenu = NotesMenu(app: self)

    /// The title of a menu row that says what it will do, as Arc's do: Hide Sidebar or Show Sidebar.
    private func flippingTitle(_ id: String) -> String? {
        guard let main = self.main else { return nil }
        switch id {
        case "toggleSidebar": return main.sidebarToggle.shows ? "Show Sidebar" : "Hide Sidebar"
        case "focusMode": return FocusMode.menuTitle(focused: main.sidebarUI.focusMode)
        case "toggleToolbar": return store.settings.showToolbar ? "Hide Toolbar" : "Show Toolbar"
        case "collapsePinned": return store.isPinnedCollapsed(main.focusedSpaceID) ? "Expand Pinned Tabs" : "Collapse Pinned Tabs"
        case "readerMode": return main.readerShown ? "Hide Reader" : "Show Reader"
        default: return nil
        }
    }
    private static let flippingRows = ["toggleSidebar", "toggleToolbar", "focusMode", "collapsePinned"]

    /// System Settings ▸ Keyboard ▸ App Shortcuts names a menu row by its title, and AppKit looks a
    /// key up among the titles the menu bar has at that moment, before it validates the row. So a
    /// flipping row takes its new title when what it shows changes, not when the menu next opens:
    /// after ⌘S hid the sidebar, a shortcut given to Show Sidebar found only "Hide Sidebar" (bug-253).
    private func observeFlippingRows() {
        observeChanges(of: { [weak self] in self.map { s in Self.flippingRows.compactMap(s.flippingTitle) } ?? [] }) { [weak self] _ in
            self?.retitleFlippingRows()
        }
    }

    /// Also when another window comes in front (its sidebar may be hidden) and after the menus are rebuilt.
    private func retitleFlippingRows() {
        func walk(_ menu: NSMenu) {
            for item in menu.items {
                if let id = item.representedObject as? String, let title = flippingTitle(id), item.title != title { item.title = title }
                if let sub = item.submenu { walk(sub) }
            }
        }
        NSApp.mainMenu.map(walk)
    }

    func validateMenuItem(_ item: NSMenuItem) -> Bool {
        if item.action == #selector(pasteAsPlainText(_:)) { return pageTakingPasteAndMatchStyle != nil }
        if item.action == #selector(autoFillVerificationCode) { return verificationBrowser != nil }
        if let id = item.representedObject as? String, let title = flippingTitle(id), item.title != title { item.title = title }
        // The menu bar's Tabs rows can act only when there is something to act on (PestoCore TabsMenu, bug-622).
        if let id = item.representedObject as? String, item.menu === tabsMenu, let state = tabsMenuState(id) {
            if let title = state.title, item.title != title { item.title = title }
            return state.enabled
        }
        switch item.representedObject as? String {
        // Not while the space's header is hidden: the pinned tabs show then (bug-1715).
        case "collapsePinned": return !main.isStandalone && store.canCollapsePinned(main.focusedSpaceID)
        // A Little Window in front answers for itself (bug-333).
        case "stayOnTop": item.state = (keyLittleWindow?.staysOnTop ?? main.staysOnTop) ? .on : .off
        case "allowAppleEventsJavaScript": item.state = store.settings.allowAppleEventsJavaScript ? .on : .off
        case "appearanceAutomatic", "appearanceLight", "appearanceDark":
            item.state = "appearance" + store.settings.websiteAppearance.title == item.representedObject as? String ? .on : .off
        case "toggleDarkWebsites":
            item.state = store.settings.darkenWebsites ? .on : .off
        case "toggleDarkWebsiteForSite":
            let url = keyLittleWindow.map { $0.hasPage ? $0.currentURL : nil } ?? store.selectedTab?.tab?.url
            let dark = store.settings.websiteAppearance.pagesDark(macDark: SystemAppearance.shared.macOSDark)
            let eligible = url.flatMap(AdaptiveDarkPolicy.siteHost(of:)) != nil
                && (store.settings.darkenWebsites || (dark && DarkWebsitesSetting.engineSupportsAdaptiveDark))
            item.state = eligible && url.map { store.settings.darkensSite(url: $0) } == true ? .on : .off
            return eligible
        case "copyURLQuote", "savePageAs", "captureFullPage", "capturePortrait", "share", "installApp":
            if let little = keyLittleWindow { return little.hasPage }
            return store.selectedTabID != nil
        case "revealTab": return store.selectedTabID != nil
        case "unloadTab": return keyLittleWindow == nil && store.selectedTabID != nil
        // Reader reads the window's selected tab; a Little Window in front has none of its own (bug-1202).
        case "readerMode": return keyLittleWindow == nil && store.selectedTabID != nil
        case "closeTab":
            // Arc shows Close Tab only while a tab is selected; ⌘W still closes the window (bug-279).
            item.isHidden = !FileMenu.shows("closeTab", tabSelected: store.selectedTabID != nil)
        case "newProfile": return !main.isIncognito
        case "clearArchive": return !store.archive.isEmpty
        case "resetSpaceTabs": return !main.isStandalone
        case "toggleDeveloperMode":
            let url = keyLittleWindow.map { $0.hasPage ? $0.currentURL : nil } ?? store.selectedTab?.tab?.url
            let on = url.map { store.settings.isDeveloperMode(url: $0) } ?? false
            item.title = on ? "Turn off Developer Mode for this Site" : "Turn on Developer Mode for this Site"
        case "pinTab":
            item.title = store.selectedTabID.map { store.isPinned($0) ? "Unpin Tab" : "Pin Tab" } ?? "Pin/Unpin Tab"
            return !main.isBlank  // a Blank Window has no pinned section (Arc)
        case "setDefaultBrowser":
            // Only the default browser: the rest of `refresh` held the Pesto menu up for seconds on some Macs (bug-1584).
            SystemIntegration.shared.refreshDefaultBrowser()
            return !SystemIntegration.shared.isDefaultBrowser
        case "pictureInPicture":
            let browser = keyLittleWindow.map { $0.browser } ?? main.currentBrowser
            item.title = browser?.isInPictureInPicture == true ? "Exit Picture in Picture" : "Picture in Picture"
        // Arc: Tabs ▸ "Open in <space>", there only while a Little Window or Peek is in front.
        case TabsMenu.openIn:
            let little = keyLittleWindow.flatMap { $0.hasPage ? $0 : nil }
            item.isHidden = !TabsMenu.showsOpenIn(littleWindowWithPage: little != nil)
            if let space = little?.openInSpace {
                let title = SpaceMenuTitle.named(space.title, prefix: "Open in ")
                item.setVisibleImage(SpaceMenuIcon.image(for: space))
                SpaceMenuTitle.apply(title, to: item)
            }
            return little != nil
        case "littleWindowOpenInMenu": return keyLittleWindow?.hasPage ?? false
        case "minimizeSplitPane": return main.shownPaneCount > 1
        case "closeSplitPane", "separateFromSplit", "flipSplitOrientation", "expandSplitPane":
            return store.selectedTabID.flatMap { store.splitContaining($0) } != nil
        case "addSplitView", "addRightSplit", "addBottomSplit": return store.selectedTabID != nil
        case "renameSpace", "deleteSpace", "nextSpace", "previousSpace", "changeProfile": return !main.isStandalone
        // A Blank Window has no favorites or pinned section to put a tab in (Arc).
        case "favoriteTab", "newFolder", "resetTab": return !main.isBlank
        case let id? where LiveFolderPluginStore.shared.entry(forCommand: id) != nil: return !main.isStandalone
        case "joinNextMeeting": return LiveCalendarClient.shared.nextCall()?.meetingURL != nil
        case "closeLittleWindows": return !littleWindows.isEmpty
        case let id? where id.hasPrefix("moveTabToSpace"):
            guard let n = Int(id.dropFirst(14)), n >= 1, n <= store.spaceOrder.count else { return false }
            if let little = keyLittleWindow { return little.hasPage }
            return store.selectedTabID != nil && !main.isIncognito
        default: break
        }
        return true
    }

    /// Testing aid: with PESTO_COMMAND_FILE set, every line appended to that file
    /// is handled like a pesto:// URL (a second instance run with PESTO_DATA_DIR
    /// cannot receive pesto:// URLs, which LaunchServices routes to the installed app).
    private var commandFileOffset: UInt64 = 0
    private var commandFilePoll: ScheduledWork?
    private func installCommandFileWatcher() {
        guard let path = ProcessInfo.processInfo.environment["PESTO_COMMAND_FILE"], !path.isEmpty else { return }
        FileManager.default.createFile(atPath: path, contents: nil)
        commandFileOffset = (try? FileManager.default.attributesOfItem(atPath: path)[.size] as? UInt64) ?? 0
        // A script writes only after this line: the file above starts empty.
        PestoLog.note("pid \(getpid()) reads commands from PESTO_COMMAND_FILE")
        commandFilePoll = composition.clock.every(0.15) { [weak self] in
            guard let self, let h = FileHandle(forReadingAtPath: path) else { return }
            defer { try? h.close() }
            let size = (try? h.seekToEnd()) ?? 0
            guard size > self.commandFileOffset else { return }
            try? h.seek(toOffset: self.commandFileOffset)
            let data = h.readDataToEndOfFile()
            self.commandFileOffset = size
            for line in String(decoding: data, as: UTF8.self).split(separator: "\n") {
                HitchMonitor.mark(String(line))
                if let u = URL(string: line.trimmingCharacters(in: .whitespaces)) { self.handleInternalURL(u) }
            }
        }
    }

    /// Menu key equivalents match characters, so ⌃⇧= and friends fail on
    /// layouts where "=" lives on another key (Danish: ⇧0). When the key
    /// window is one of ours (sidebar focused, no page), fall back to the
    /// physical-key matching in `Shortcut` for ⌘/⌃ shortcuts the menus missed.
    private var keyFallbackMonitor: Any?
    /// ⌥← / ⌥→ from a mouse whose driver types them (Logi Options+, bug-233).
    private var sideButtonKeyMonitor: Any?
    /// The swipe Logi Options+ posts for its own Back and Forward, and a three-finger swipe.
    private var sideButtonSwipeMonitor: Any?
    private func installKeyFallbackMonitor() {
        guard keyFallbackMonitor == nil else { return }
        keyFallbackMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            // Esc drops a ⌘/⇧-click tab selection before anything else sees it.
            if event.keyCode == 53, !(event.window is DialogPanel), let ui = self?.main.sidebarUI, !ui.multiSelection.isEmpty {
                ui.clearPicks()
                return nil
            }
            // An overlay drawn in the browser window (bug-1927) is its own panel here, as when it was a window: its field's ⌘←, ⌘Z…
            // stay its own.
            guard let self, event.modifierFlags.intersection([.command, .control]).isEmpty == false,
                  let window = event.overlayOrWindow else { return event }
            // The command bar's own panel keeps its keys (its field's ⌘A, ⌘Z…) but ⌘W, which goes to the
            // bar's window: in a window with no tab the File menu hides Close Tab and the panel has no close
            // button of its own, so ⌘W went nowhere (bug-644).
            let fromBar = window === self.main?.openCommandPanel
            // Settings, likewise, gets ⌘W from here only: over a window with no tab the hidden Close Tab matched
            // nothing and Settings stayed open (bug-2021). Its other keys stay its own (⌘F, its fields' ⌘A…).
            let fromSettings = window === self.settingsWindow || window === self.main?.importWindow?.cardWindow
            // Clicking Clear can leave the keyboard in the floating sidebar's separate panel.
            // Route undo to its owning browser, not to whichever browser was last key.
            if let panel = window as? FloatingSidebarPanel {
                guard let owner = self.mainWindows.first(where: { $0.floatingSidebar?.panelWindow === panel }) else { return event }
                return self.undoClosedTab(event, in: owner) ? nil : event
            }
            // So does the find bar drawn in this window, as from its panel: ⌘← is its caret's, not Go Back.
            if PeekInWindowHost.around(window.firstResponder as? NSView)?.level == .find { return event }
            let onlyCloseTab = fromBar || fromSettings
            guard window.windowController is MainWindowController || window === self.main.window || onlyCloseTab else { return event }
            if !onlyCloseTab, self.undoClosedTab(event) { return nil }
            guard let action = self.bindings.action(for: event), !onlyCloseTab || action.id == "closeTab" else { return event }
            // Let the menu bar take it first (normal path); only act when it cannot. A row the menu hides
            // still matches its key and runs nothing: Close Tab with no tab selected, where ⌘W is the
            // window's (FileMenu.shows, bug-644).
            let rowHidden = !FileMenu.shows(action.id, tabSelected: self.store.selectedTabID != nil)
            if !rowHidden, NSApp.mainMenu?.performKeyEquivalent(with: event) == true { return nil }
            // A dimmed row's key goes on to an extension that has it, as in Arc: Obsidian Web Clipper's ⌘⇧O in a
            // browser window, where Show Little Window "Open In" Menu can't run (bug-744).
            if ExtensionCommands.extensionTakes(pestoMenuRanIt: false, pestoRowHidden: rowHidden), self.runExtensionCommand(event) { return nil }
            self.perform(action.id)
            return nil
        }
    }

    /// ⌥← and ⌥→, the keystrokes Logi Options+ types for an MX Master's back and forward
    /// buttons (bug-233). A key goes to the focused page, not the view under the pointer,
    /// so the sidebar check is the pointer's. Over the sidebar that is the previous or next
    /// space; over a page it is history back and forward. A text field always keeps the key
    /// (⌥← moves by word, held or not). Other repeats are swallowed: holding the button must
    /// not walk every space.
    private func installSideButtonKeyMonitor() {
        guard sideButtonKeyMonitor == nil else { return }
        sideButtonKeyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self else { return event }
            let key = Shortcut.press(event)?.key ?? ""
            guard let offset = MouseButtonSpaceSwitch.offset(key: key, keyCode: event.keyCode,
                                                              modifiers: event.modifierFlags.rawValue) else { return event }
            let which = offset < 0 ? "back" : "forward"
            let editing = self.textFieldHasKey(event)
            let overSidebar = self.mainWindows.contains { $0.pointerOverSidebar() }
            // Typed on the keyboard it is the page's (YouTube's chapters, bug-714); only a mouse driver's posted one acts.
            let keyboard = MouseButtonSpaceSwitch.typedOnKeyboard(sourcePID: event.cgEvent?.getIntegerValueField(.eventSourceUnixProcessID) ?? 0)
            guard let action = MouseButtonSpaceSwitch.action(offset: offset, pointerOverSidebar: overSidebar, editingText: editing,
                                                              isRepeat: event.isARepeat, typedOnKeyboard: keyboard) else {
                if !event.isARepeat { PestoLog.note("mouse key \(which): left for \(editing ? "text" : "the page, typed on the keyboard")") }
                return event
            }
            switch action {
            case .swallow:
                return nil
            case .switchSpace(let step):
                if let window = self.mainWindows.first(where: { $0.pointerOverSidebar() }) {
                    window.stepSidebarPage(step)
                }
                PestoLog.note("mouse key \(which): switched space")
            case .history(let step):
                guard let browser = self.keyLittleWindow?.browser ?? self.keyMainWindow()?.currentBrowser else {
                    PestoLog.note("mouse key \(which): history, no window in front")
                    return event
                }
                if step < 0 { browser.goBack() } else { browser.goForward() }
                PestoLog.note("mouse key \(which): history")
            }
            return nil
        }
        // Logi Options+'s own Back and Forward (an MX Ergo's or MX Master's default) and a
        // trackpad's three-finger swipe between pages post a swipe event, not a button or a key.
        // Chromium's page view leaves `swipeWithEvent:` to Chrome's browser window, which Pesto's
        // pages don't have, so nothing went back. A swipe goes to the page under the pointer and
        // stays in that page's own history, like Arc's mouse back button: a tab a link opened
        // doesn't close back to its opener here (only the toolbar's Back and ⌘[ do that, bug-273).
        sideButtonSwipeMonitor = NSEvent.addLocalMonitorForEvents(matching: .swipe) { [weak self] event in
            guard let self, let offset = MouseButtonSpaceSwitch.offset(swipeDeltaX: event.deltaX, deltaY: event.deltaY),
                  let target = event.window else { return event }
            let which = offset < 0 ? "back" : "forward"
            if let window = self.mainWindows.first(where: { $0.pointerOverSidebar() }) {
                window.stepSidebarPage(offset)
                PestoLog.note("mouse swipe \(which): switched space")
                return nil
            }
            if let little = self.littleWindows.first(where: { !$0.isParked && $0.window != nil && (target === $0.window || target.hangs(on: $0.window) || $0.inWindowTakes(event)) }),
               let browser = little.browser {
                if offset < 0 { browser.goBack() } else { browser.goForward() }
            } else if let hit = self.mainWindows.lazy.compactMap({ m in m.pageTab(under: event).map { (main: m, id: $0) } }).first {
                let browser = hit.main.browsers.runtime(for: hit.id)?.browser
                if offset < 0 { browser?.goBack() } else { browser?.goForward() }
            } else {
                return event
            }
            PestoLog.note("mouse swipe \(which): history")
            return nil
        }
    }

    /// The main window that owns the key window (itself, or its page's child window).
    private func keyMainWindow() -> MainWindowController? {
        var w = NSApp.keyWindow
        while let window = w {
            if let m = mainWindows.first(where: { $0.window === window }) { return m }
            w = window.parent
        }
        return nil
    }

    /// The clipboard ⌥⌘V reads: the Mac's, or with PESTO_TEST_PASTEBOARD a named one of the test copy's own,
    /// so a test never touches what the user copied.
    static let pasteboard: NSPasteboard = ProcessInfo.processInfo.environment["PESTO_TEST_PASTEBOARD"]
        .map { NSPasteboard(name: NSPasteboard.Name($0)) } ?? .general

    /// Pastes ⌥⌘V has made, numbering its log lines for a test (bug-1217).
    private var pasteAndGoPastes = 0

    /// ⌥⌘V: the clipboard as a new tab, an address or a search, or a paste where you type (bug-610).
    func pasteAndGo(clipboard: String?, in main: MainWindowController) {
        // The key window's field, or with none (Pesto in the background) the shown page's.
        let window = NSApp.keyWindow ?? main.currentBrowser?.hostWindow ?? main.window
        switch PasteAndGo.outcome(typing: textFieldHasKey(in: window), clipboard: clipboard) {
        case .paste:
            pasteAndGoPastes += 1
            PestoLog.note("paste and go: pasted into the field (\(pasteAndGoPastes))")
            NSApp.sendAction(#selector(NSText.paste(_:)), to: nil, from: nil)
        case .open(let text):
            PestoLog.note("paste and go: \(SuggestionEngine.looksLikeURL(text) ? "address" : "search")")
            main.sidebarActions.openTyped(text)
        case .nothing:
            PestoLog.note("paste and go: nothing to open")
            NSSound.beep()
        }
    }

    /// A text field, or a page input, has the key: ⌥← moves by word there, and ⌘Z undoes text
    /// rather than the last closed tab. Chromium's page view reports its ui::TextInputType (0 = none).
    private func textFieldHasKey(_ event: NSEvent) -> Bool { textFieldHasKey(in: event.window ?? NSApp.keyWindow) }

    private func textFieldHasKey(in window: NSWindow?) -> Bool {
        window?.firstResponder is NSText || pageFieldHasKey(in: window)
    }

    /// A page's own input has the key, not one of Pesto's fields.
    private func pageFieldHasKey(in window: NSWindow?) -> Bool {
        guard let view = window?.firstResponder as? NSView, NSStringFromClass(type(of: view)) == "RenderWidgetHostViewCocoa",
              view.responds(to: NSSelectorFromString("textInputType")) else { return false }
        return (view.value(forKey: "textInputType") as? Int ?? 0) != 0
    }

    /// A key before the page sees it: Pesto takes native window commands, the shortcuts that prefer
    /// Pesto, and Use Both's second press of a shortcut the page kept (Settings ▸ Shortcuts, bug-374).
    /// The rest go to the page and come back through handleUnhandledKey if it leaves them alone.
    /// An extension's shortcut (chrome://extensions/shortcuts) pressed in a browser window: the ones that
    /// open its popup run as a click on its button does (bug-701); its own commands (chrome.commands.onCommand) go to
    /// the extension through the engine, with the page as the active tab. Global ones are the system's hot keys.
    /// Close Tab or Close Window typed in an extension's popup: the popup closes, not the tab behind it (bug-727). Chrome's
    /// bubble has the keyboard and would take the key before Pesto's menu.
    private func closesExtensionPopup(_ event: NSEvent) -> Bool {
        guard !event.isARepeat, let id = bindings.action(for: event)?.id, ["closeTab", "closeWindow"].contains(id),
              ExtensionPopupWindow.closes(forCloseCommandIn: event.window ?? NSApp.keyWindow) else { return false }
        PestoLog.note("extension popup: \(id) closes it")
        return true
    }

    /// A key a page in a browser window is about to get (the engine's key hook, before the page): an extension's shortcut
    /// comes first, as in Chrome and Arc. Pesto hands ⌘ keys to the page that has the keyboard before the app-wide watch
    /// that runs extensions' shortcuts sees them (PestoApplication.sendEvent), so the clipper's ⌘⇧O, and any ⌘ key set for
    /// "Activate the extension", reached only the page and then Pesto's own command (bug-744). A key whose Pesto row can run
    /// here stays Pesto's.
    func runExtensionCommandBeforePage(_ event: NSEvent) -> Bool {
        // Typing: an extension's shortcut always holds ⌘, ⌥ or ⌃.
        guard !event.modifierFlags.isDisjoint(with: [.command, .option, .control]) else { return false }
        let action = bindings.action(for: event)
        let hidden = action.map { !FileMenu.shows($0.id, tabSelected: store.selectedTabID != nil) } ?? false
        let canRun = action.map { a in menuRow(a.id).map { validateMenuItem($0) } ?? true }
        guard ExtensionCommands.extensionTakesBeforePage(pestoRowCanRun: canRun, pestoRowHidden: hidden) else { return false }
        return runExtensionCommand(event)
    }

    /// The menu bar's row for one of Pesto's commands, if it has one.
    private func menuRow(_ id: String) -> NSMenuItem? {
        func find(_ menu: NSMenu) -> NSMenuItem? {
            for item in menu.items {
                if item.representedObject as? String == id, item.target === self { return item }
                if let sub = item.submenu, let found = find(sub) { return found }
            }
            return nil
        }
        return NSApp.mainMenu.flatMap(find)
    }

    /// The key press an extension's shortcut last ran for: the app-wide watch and the page's key hook can both see one.
    private var extensionCommandPress: TimeInterval?

    /// The person ran one of a profile's extensions: what it opens next is theirs, not a start-up page (bug-1558).
    func noteExtensionUse(profile: String) {
        startUpPages?.extensionUsed(profile: profile, at: Date())
    }

    private func runExtensionCommand(_ event: NSEvent) -> Bool {
        let held = event.modifierFlags.intersection([.command, .option, .control])
        // In the browser window, or in an extension's popup over it: its shortcut there closes it (bug-1654).
        guard !held.isEmpty, !event.isARepeat, let main,
              event.window === main.window || event.window?.parent === main.window || ExtensionPopupWindow.isPopup(event.window) else { return false }
        if extensionCommandPress == event.timestamp { return true }
        // chrome://extensions/shortcuts records a key by its press: Chrome holds its shortcuts back there.
        if main.selectedTab?.tab?.url.hasPrefix("chrome://extensions") == true { return false }
        let path = store.profilePath(profile: main.focusedSpace.profileID)
        guard let json = PestoEngineRuntime.preference("extensions.commands", forProfile: path) else { return false }
        let bindings = ExtensionCommands.bindings(prefJSON: json)
        guard !bindings.isEmpty,
              let binding = ExtensionCommands.binding(in: bindings, characters: event.charactersIgnoringModifiers ?? "",
                                                      keyCode: event.keyCode, modifiers: event.modifierFlags.rawValue) else { return false }
        extensionCommandPress = event.timestamp
        noteExtensionUse(profile: main.profileDirectoryName)
        guard ExtensionCommands.opensPopup(binding.command) else {
            // Its own command: the engine delivers it to the extension with this page as the active tab (engine -19).
            let page = main.currentBrowser
            let sent = page?.responds(to: #selector(PestoBrowser.runExtensionCommand(_:extension:))) == true
                && page?.runExtensionCommand(binding.command, extension: binding.extensionID) == true
            PestoLog.note("extension command \(binding.extensionID.prefix(8)) \(binding.command): \(sent ? "sent" : "not sent")")
            return sent
        }
        PestoLog.note("extension command \(binding.extensionID.prefix(8)): opens its popup")
        main.runExtensionAction(binding.extensionID, withoutButton: true)
        return true
    }

    /// The page Handoff offers: a Little Window's or Peek's while it is in front, else the active window's selected tab.
    private func handoffPage() -> HandoffPublisher.Page? {
        if let little = keyLittleWindow {
            return .init(address: little.state.url, offTheRecord: little.browser?.isIncognito ?? false)
        }
        guard let main else { return nil }
        return .init(address: main.selectedTab?.tab?.url ?? "", offTheRecord: main.isIncognito)
    }

    /// ⌃⌘ and an arrow (SplitPaneFocus) while a split shows and the shortcut prefers Pesto: runs it, before the page's view
    /// has the key at all (PestoWindow.sendEvent).
    func movesPaneFocusBeforePage(_ event: NSEvent) -> Bool {
        guard event.modifierFlags.contains(.command) || event.modifierFlags.contains(.control),
              let action = bindings.action(for: event), SplitPaneFocus.Direction(action: action.id) != nil,
              bindings.priority(of: action.id) == .preferPesto else { return false }
        return handleReservedKey(event)
    }

    func handleReservedKey(_ event: NSEvent) -> Bool {
        if performNativePageShortcut(event) { return true }
        guard let action = bindings.action(for: event) else { return false }
        // With no other pane to go to, a page keeps the keys.
        if SplitPaneFocus.Direction(action: action.id) != nil, store.selectedTabID.flatMap({ store.splitContaining($0) }) == nil { return false }
        let priority = bindings.priority(of: action.id)
        let takes: Bool
        if priority == .useBoth {
            takes = useBoth.beforePage(action.id, at: event.timestamp, isRepeat: event.isARepeat)
            if !takes, !event.isARepeat { watchUseBoth(action, pressedAt: event.timestamp, window: event.window) }
        } else if action.id == "pasteAndGo" {
            // A page's text field gets ⌥⌘V first: Google Sheets' Paste format only (bug-1217).
            let pageField = pageFieldHasKey(in: event.window ?? NSApp.keyWindow)
            takes = PasteAndGo.takesBeforePage(priority, pageFieldHasKeys: pageField)
            if !takes, pageField { PestoLog.note("paste and go: the page's field gets it first") }
        } else {
            takes = priority.takesBeforePage()
        }
        guard takes else { return false }
        perform(action.id)
        return true
    }

    /// Quit, Hide, Hide Others, Minimize and Full Screen, as buildMenus makes them (`beforePage`).
    private var nativePageShortcuts: [NSMenuItem] = []

    /// A page can't keep the keys of the app and window commands macOS gives every app: Quit, Hide,
    /// Hide Others and Minimize run before the page sees them, so a page that cancels every key
    /// still lets Pesto quit, hide and minimize (bug-480). Arc does the same with ⌘Q and ⌘M (measured
    /// 17 Nov 2026, Arc 1.172.2). Full Screen's keys go first only to leave full screen: Arc lets a
    /// page keep ⌃⌘F to enter it, and Chrome reserves it only in full screen
    /// (BrowserCommandController::IsReservedCommandOrKey). Keys the user gave a Pesto shortcut are
    /// that shortcut's, with its own priority (Settings ▸ Shortcuts, bug-374).
    private func performNativePageShortcut(_ event: NSEvent) -> Bool {
        guard event.type == .keyDown, bindings.action(for: event) == nil else { return false }
        let modifiers = event.modifierFlags.intersection([.command, .shift, .option, .control, .function])
        guard !modifiers.isEmpty else { return false }
        let key = event.charactersIgnoringModifiers?.lowercased()
        let typed = event.characters?.lowercased()
        func matches(_ item: NSMenuItem) -> Bool {
            let equivalent = item.keyEquivalent
            let letter = equivalent.lowercased()
            guard letter == key || letter == typed else { return false }
            // AppKit also lets a menu encode Shift with an uppercase letter.
            var mask = item.keyEquivalentModifierMask
            if equivalent != letter { mask.insert(.shift) }
            return mask == modifiers
        }
        let shortcut = nativePageShortcuts.lazy.compactMap { item -> NSMenuItem? in
            if matches(item) { return item.copy() as? NSMenuItem }
            // macOS also installs an alternate for Full Screen (Fn+F and Control-Command-F).
            guard item.action == #selector(NSWindow.toggleFullScreen(_:)) else { return nil }
            return item.menu?.items.first { $0.action == item.action && matches($0) }?.copy() as? NSMenuItem
        }.first
        guard let shortcut else { return false }
        if shortcut.isAlternate { shortcut.isAlternate = false }

        if shortcut.action == #selector(NSWindow.performMiniaturize(_:)) || shortcut.action == #selector(NSWindow.toggleFullScreen(_:)) {
            // Chromium's page may own the keyboard in a child window. Act on its Pesto window.
            // Stop at a Little Window or Peek before reaching the browser window behind it.
            var target = event.window ?? NSApp.keyWindow
            while let parent = target?.parent, !(target is PestoWindow), !(target is LittleWindow) {
                target = parent
            }
            guard let target else { return false }
            if shortcut.action == #selector(NSWindow.toggleFullScreen(_:)), !target.styleMask.contains(.fullScreen) { return false }
            shortcut.target = target
        }

        // A menu of its own runs the native item alone, validated as the menu bar's is: Pesto's quit
        // rules (Keep in menu bar, Quit Pesto?) and whether the window can minimize (a Peek can't).
        let menu = NSMenu()
        menu.addItem(shortcut)
        menu.update()
        guard shortcut.isEnabled else { return false }
        return menu.performKeyEquivalent(with: event)
    }

    /// Use Both: a press the page hasn't handed back by UseBothPresses.offerAfter was the page's. Pesto
    /// says so in the window it was pressed in, as Arc's `webContentConsumedHotkey` toast does
    /// ("[⌘S] again to Hide Sidebar", with an Edit Shortcut button, bug-2135), and takes the next press while it shows.
    private func watchUseBoth(_ action: KeyAction, pressedAt: TimeInterval, window: NSWindow?) {
        DispatchQueue.main.asyncAfter(deadline: .now() + UseBothPresses.offerAfter) { [weak self, weak window] in
            guard let self else { return }
            let now = ProcessInfo.processInfo.systemUptime
            guard useBoth.pageKept(action.id, pressedAt: pressedAt, now: now, offerTime: PestoToast.visibleFor) else { return }
            PestoLog.note("shortcut \(action.id): the page kept it, Use Both offers the next press")
            let keys = bindings.action(action.id)?.primary?.display ?? ""
            let edit = PestoToast.Action(ExitShortcut.editTitle) { [weak self] in self?.showShortcutSettings(action.id) }
            let offer = ToastMessage.again(keys, UseBothPresses.againText(action.name), .key)
            // The page is a child window of the browser window or Little Window it shows in.
            var w = window
            while let x = w {
                if let little = littleWindows.first(where: { $0.window === x || ($0.window?.drawnIn === x && $0.hasKeysInWindow) }) { little.showToast(offer, action: edit); return }
                if let m = mainWindows.first(where: { $0.window === x }) { m.showToast(offer, action: edit); return }
                w = x.parent
            }
            main.showToast(offer, action: edit)
        }
    }

    /// A slow page handed back a Use Both press after Pesto offered it: Pesto runs it now, so the toast that
    /// offered it goes, wherever it shows (bug-2135).
    private func dropUseBothToast(_ id: String) {
        guard let name = bindings.action(id)?.name else { return }
        let text = UseBothPresses.againText(name)
        let toasts = mainWindows.map(\.toast) + littleWindows.map(\.toast)
        for toast in toasts where toast.message?.after == text { toast.dismiss() }
        PestoLog.note("shortcut \(id): the page handed it back late, its toast goes")
    }

    /// Keys the page let through (the bridge's KeyEvent). Anything we know runs here;
    /// returning false lets the bridge pass the key on to the menu bar (⌘Q, ⌘H…).
    func handleUnhandledKey(_ event: NSEvent) -> Bool {
        if undoClosedTab(event) { return true }
        // Chromium's page view takes every key equivalent before the menu bar, ⌘ or not, and
        // hands one the page left alone back to the menu bar through its own window's command
        // dispatcher (⌘C, ⌘V, ⌘A, ⌘Z exist only as Edit menu items). An embedded page sits in
        // Pesto's window, which has none, so it goes to the menu bar here, first: the menu runs
        // the keys it shows, which AppKit fits to the keyboard layout (Turkish Q: Zoom In ⌘.,
        // Stop ⌘ç, Back ⌘ğ), the way the sidebar's keys go (bug-212). ⌃, ⌥ and F-keys too:
        // a System Settings App Shortcut such as ⌃` for Hide/Show Sidebar is a menu key (bug-253).
        if !event.modifierFlags.intersection([.command, .control, .option, .function]).isEmpty,
           let window = event.window ?? NSApp.keyWindow,
           !window.responds(to: NSSelectorFromString("commandDispatcher")),
           NSApp.mainMenu?.performKeyEquivalent(with: event) == true {
            return true
        }
        if let action = bindings.action(for: event) {
            perform(action.id)
            return true
        }
        return false
    }

    /// Arc: ⇧⌘T brings back the tab closed last, whether pinned, archived or a closed Peek. A Peek grows from the
    /// pointer (`pointer`, screen coordinates; the mouse's own unless a test gives one) and closes back into it (bug-944).
    /// `undo` is ⌘Z's (undoClosedTab): after Delete Folder it brings the folder back with its tabs at once. In an
    /// Incognito window it brings back the tab closed there last, kept in memory only (bug-1369). After one ⌘W on picked tabs
    /// it brings all of them back as the ⌘W found them: picked, with the one in front in front (ReopenClosedPicks).
    func reopenClosedTab(pointer: NSPoint? = nil, undo: Bool = false, in browser: MainWindowController? = nil) {
        guard let owner = browser ?? main else { return }
        let peek = owner.closedPeek.map { ReopenClosedTab.ClosedPeek(url: $0.url, tabID: $0.tabID, closedAt: $0.at) }
        let outcome = store.reopenLastClosed(in: owner.windowID, peek: peek, undo: undo)
        // The picks of one ⌘W come back picked, so a second ⌘W closes them together again (ReopenClosedPicks).
        let picks = store.takeReopenedPicks()
        if !picks.isEmpty {
            owner.sidebarUI.clearPicks(anchor: store.selectedTabID(window: owner.windowID))
            owner.sidebarUI.multiSelection = picks
            owner.sidebarUI.openWhenPicked = store.selectedTabID(window: owner.windowID)
        }
        if case .peek(let url, let tabID)? = outcome {
            owner.closedPeek = nil
            if let tabID, store.item(tabID) != nil { store.selectTab(tabID, window: owner.windowID) }
            openPeek(url: url, over: owner, fromTab: tabID, reopenedAt: pointer ?? NSEvent.mouseLocation)
        }
    }

    /// Arc: ⌘Z brings back the tab you closed last (closing registers an undo, bug-21), undoes
    /// the last Tidy, or puts back a favorite taken off with Remove Favorite (bug-806), unless the keyboard
    /// is in something with text to undo: a text field, or an editable element in a page (Chromium's
    /// page view reports its ui::TextInputType, 0 = none). On an Easel, ⌘Z undoes canvas edits instead. On Open folders on
    /// cards, ⌘Z right after New Group with Tab or New Group with N Tabs takes the group back, also from the group's name
    /// field while nothing is typed there (TabGroupEdits.undoesFromNameField).
    private func undoClosedTab(_ event: NSEvent, in browser: MainWindowController? = nil) -> Bool {
        guard Shortcut("z", .command).matches(event), let owner = browser ?? main else { return false }
        if textFieldHasKey(event) { return undoNewGroupFromNameField(event, in: owner) }
        if undoNewGroup(in: owner) || undoRemoveFavorite(in: owner) { return true }
        // ⇧⌘T's reopen, counted as its use, but with ⌘Z's own step after Delete Folder (bug-1207).
        store.recordCommandUse("reopenClosedTab")
        reopenClosedTab(undo: true, in: owner)
        return true
    }

    /// ⌘Z's undo of New Group with Tab or New Group with N Tabs in the front window, unless a Peek closed since comes back
    /// first. A name field still open on the group closes as Escape closes it, whether or not it has the keyboard.
    private func undoNewGroup(in owner: MainWindowController) -> Bool {
        guard keyLittleWindow == nil else { return false }
        let group = store.groupToUndo
        let peek = owner.closedPeek.map { ReopenClosedTab.ClosedPeek(url: $0.url, tabID: $0.tabID, closedAt: $0.at) }
        guard store.undoNewGroup(peek: peek) else { return false }
        if owner.sidebarUI.renamingID == group { owner.sidebarUI.renamingID = nil }
        return true
    }

    /// ⌘Z typed in the name field New Group opens, before a name is typed there: the group goes. Any other ⌘Z in a text
    /// field is the field's.
    private func undoNewGroupFromNameField(_ event: NSEvent, in owner: MainWindowController) -> Bool {
        let typed = ((event.window ?? NSApp.keyWindow)?.firstResponder as? NSText)?.string ?? ""
        let group = store.groupToUndo
        return TabGroupEdits.undoesFromNameField(renaming: owner.sidebarUI.renamingID, typed: typed, made: group,
                                                 name: group.flatMap { store.item($0)?.title }) && undoNewGroup(in: owner)
    }

    /// ⌘Z's Remove Favorite undo in the front window, unless something closed since comes back first.
    private func undoRemoveFavorite(in owner: MainWindowController) -> Bool {
        guard keyLittleWindow == nil, !owner.isIncognito else { return false }
        let peek = owner.closedPeek.map { ReopenClosedTab.ClosedPeek(url: $0.url, tabID: $0.tabID, closedAt: $0.at) }
        return store.undoRemoveFavorite(in: owner.windowID, peek: peek)
    }

    func perform(_ id: String) {
        // A Use Both press the page left alone comes back by OnKeyEvent or, redispatched by Chromium,
        // through the menu bar: either way it ends here, so the page didn't keep it (bug-374).
        if useBoth.pageLeft(id) { dropUseBothToast(id) }
        // A Tabs row dimmed in the menu does nothing from its shortcut or the command bar either, and
        // isn't counted as used (bug-622).
        if tabsMenuState(id)?.enabled == false { return }
        if let dialog = NSApp.keyWindow as? DialogPanel, ["closeTab", "closeWindow"].contains(id) {
            dialog.close()
            return
        }
        store.recordCommandUse(id)
        // A shortcut that moves the window to another tab closes the command bar over it, as Arc's does when the
        // focus moves (bug-1428): ⌘Y, ⌘1, ⌃Tab. One that works in the bar keeps it, and so does a space switch, which
        // the bar follows (bug-721; CommandBarShortcut).
        let barWindow = main
        // ⌃Tab closes it before the switcher comes up, since the tab it picks comes only when ⌃ is let go (bug-1759).
        if let barWindow, CommandBarShortcut.closesBarAtOnce(action: id, openBefore: barWindow.commandBar.isOpen) {
            PestoLog.note("command bar: \(id) brings up the tab switcher, the bar closes")
            barWindow.commandBar.close()
        }
        let barOpen = barWindow?.commandBar.isOpen == true, tabBefore = barWindow?.selectedTab?.id
        let spaceBefore = barWindow?.focusedSpaceID, openingsBefore = barWindow?.commandBar.openings
        defer {
            if let barWindow, CommandBarShortcut.closesBar(openBefore: barOpen, openAfter: barWindow.commandBar.isOpen,
                                                           tabBefore: tabBefore, tabAfter: barWindow.selectedTab?.id,
                                                           spaceChanged: barWindow.focusedSpaceID != spaceBefore,
                                                           openedBar: barWindow.commandBar.openings != openingsBefore) {
                PestoLog.note("command bar: \(id) moved to another tab, the bar closes")
                barWindow.commandBar.close()
            }
        }
        // An extension's own window (Arc: BrowserExtensionWindowController.closeCurrentItem:)
        // closes on ⌘W instead of the tab behind it.
        if ["closeTab", "closeWindow"].contains(id), let key = NSApp.keyWindow, PestoEngineRuntime.isExtensionWindow(key) {
            key.performClose(nil)
            return
        }
        // DevTools undocked into a window of their own close on ⌘W, as Chrome's and Arc's do, not the tab they
        // inspect: the menu bar takes ⌘W before the window does, and Close Tab closed the page under them (bug-2150).
        if ["closeTab", "closeWindow"].contains(id), let devTools = keyUndockedDevToolsWindow {
            PestoLog.note("close tab: undocked devtools")
            devTools.performClose(nil)
            return
        }
        // An extension's popup in front, its menu item picked (bug-727).
        if ["closeTab", "closeWindow"].contains(id), ExtensionPopupWindow.closes(forCloseCommandIn: NSApp.keyWindow) { return }
        // Settings in front closes on ⌘W, not the tab in the browser window behind it. With a
        // sheet up (an open panel) nothing closes: the sheet is answered first.
        if ["closeTab", "closeWindow"].contains(id), settingsInFront {
            if let settings = settingsWindow, settings.attachedSheet == nil {
                PestoLog.note("close tab: settings")
                settings.close()
            }
            return
        }
        // The first launch is gone through before anything else: there is no browser window yet.
        if isOnboarding, !["copyAppInfo", "revealData", "exportDiagnostics"].contains(id) { _ = main.raiseImport(); return }
        // The import goes for what is under it as Settings does, but stays while things are coming over.
        if let card = main.importWindow, card.covers(main.window) {
            let closing = ["closeTab", "closeWindow"].contains(id)
            if closing || SettingsOverlay.closes(for: id), !card.giveWay() || closing { return }
        }
        // Any other command that acts on what is under Settings puts it away first (SettingsOverlay).
        if settingsWindow?.isUp == true {
            if let command = SettingsOverlay.command(for: id), settingsInFront { settingsController?.perform(command); return }
            if SettingsOverlay.closes(for: id) { settingsWindow?.close() }
        }
        // Every page in every window, whichever window is key (bug-438).
        if id == "pauseAllMedia" { pauseAllMediaFromCommand(); return }
        // A key Little Window takes the page/window actions first (⌘W, ⌘L, ⌘R…).
        if let little = keyLittleWindow, little.handle(action: id) { return }
        if let entry = LiveFolderPluginStore.shared.entry(forCommand: id) {
            guard !main.isStandalone else { return }
            SidebarMenus.addPluginFolder(entry, space: store.focusedSpace.id, store: store, window: main.window)
            return
        }
        let current = store.selectedTabID
        switch id {
        case "newLittleWindow": openLittleWindow(url: "")
        case "closeLittleWindows": closeLittleWindows()
        case "promoteLittleWindow", "littleWindowOpenInMenu": break  // only meaningful while a little window is key
        case "newTab":
            // A second ⌘T closes the ⌘T bar, as Arc's does (bug-2010; CommandBarShortcut.newTabClosesBar).
            if CommandBarShortcut.newTabClosesBar(openMode: main.commandBar.isOpen ? main.commandBar.mode : nil,
                                                  overPage: !main.commandBarOnHome && !main.commandBar.compact) {
                PestoLog.note("command bar: ⌘T again, the bar closes")
                main.commandBar.close()
            } else {
                main.openCommandBar(.newTab)
            }
        case "newWindow": openNewWindow()
        case "newIncognitoWindow": openNewWindow(incognito: true)
        case "newBlankWindow": openNewWindow(blank: true)
        case "editURL": main.openCommandBar(.editURL)
        case "newFolder":
            guard !main.isBlank else { break }
            // On Open folders on cards Dia's New Group: an empty Group N at the top of Today, its name ready to type.
            if store.settings.folderCards {
                if let group = store.newGroup(inSpace: store.focusedSpace.id) { main.sidebarUI.renamingID = group } else { NSSound.beep() }
                break
            }
            // Arc's New Folder: an empty folder at the end of Pinned, its name ready to type (bug-1649).
            if let f = store.newFolder(inSpace: store.focusedSpace.id) { main.sidebarUI.renamingID = f.id }
        case "newSpace": main.beginSpaceCreation()
        case "newProfile": if !main.isIncognito, let w = main.window { main.showNewProfileDialog(over: w) }
        case "share": main.shareSelectedPage()
        case "newNote":
            guard !main.isIncognito else { break }
            _ = store.createTab(url: Note().url, title: Note.untitled, select: true, window: main.windowID)
        case "renameSpace": if !main.isStandalone { main.showRenameSpaceDialog(space: store.focusedSpace) }
        case "changeProfile": if !main.isStandalone { main.showChangeProfileDialog(forSpace: store.focusedSpace.id) }
        case "deleteSpace": if !main.isStandalone { confirmDeleteSpace(store.focusedSpace) }
        case "closeTab":
            // Arc: "Close current tab or window". With the command bar open over a tab, ⌘W closes the bar,
            // as Escape does, and the tab stays (bug-497); a window with no tab closes, bar and all (bug-644).
            // On the home page the bar is the page's own search, so the tab goes at once.
            let target = FileMenu.closeTab(commandBarOpen: main.commandBar.isOpen, tabSelected: current != nil,
                                           barInPage: main.commandBarOnHome)
            PestoLog.note("close tab: \(target.rawValue)")
            switch target {
            case .commandBar: main.commandBar.close()
            case .tab: main.closeCurrentTab()
            case .window: main.window?.performClose(nil)
            }
        case "closeWindow": main.window?.performClose(nil)
        case "reopenClosedTab": reopenClosedTab()
        case "copyURL":
            // With the command bar open on a page's row, that page's address, and the bar closes, as Arc's (bug-1758).
            let bar = main.commandBar
            let row = bar.isOpen && bar.result.items.indices.contains(bar.selectedIndex) ? bar.result.items[bar.selectedIndex] : nil
            if case .commandBarRow(let url) = CopyURL.source(commandBarOpen: bar.isOpen, rowURL: row?.url, rowIsPage: row?.isPage == true) {
                let clean = CleanURL.withoutTrackers(url)
                copy(clean)
                PestoLog.note("copy url: the command bar's row, \(PestoLog.host(clean))")
                bar.close()
                main.showToast(.copiedURL, action: .share(clean))
                break
            }
            // Arc: "Copy the current tab's URL without trackers"; with tabs picked in the sidebar,
            // every picked tab's, one per line ("Copied item links", bug-322).
            let ids = CleanURL.tabsToCopy(picked: main.sidebarUI.multiSelection,
                                          listed: store.listedTabIDs(in: main.focusedSpaceID, window: main.windowID), open: current)
            let urls = ids.compactMap { store.item($0)?.tab?.url }
            if urls.count > 1 {
                copy(CleanURL.links(urls))
                main.showToast(.copiedLinks)  // Arc's wording, lower case as in Arc
            } else if let url = urls.first.map(CleanURL.withoutTrackers) {
                copy(url)
                main.showToast(.copiedURL, action: .share(url))
            }
        case "copyURLMarkdown":
            if let c = current, let it = store.item(c), let url = it.tab?.url {
                copy(CleanURL.markdown(title: it.displayTitle, url: url))
                main.showToast(.copiedMarkdown)
            }
        case "copyURLQuote": main.copyURLAsQuote()
        case "pasteAndGo":
            // Read on the press: the user asked for the paste, so macOS lets it through or asks once.
            pasteAndGo(clipboard: Self.pasteboard.string(forType: .string), in: main)
        case "savePageAs": main.savePageAs()
        case "installApp": main.installPageAsApp()
        case "captureFullPage": main.captureFullPage()
        case "capturePortrait": main.capturePortrait()
        case "collapsePinned": if !main.isStandalone { store.togglePinnedCollapsed(main.focusedSpaceID) }
        case "revealTab": main.revealCurrentTab()
        case "resetSpaceTabs": main.resetAllPinnedTabs()
        case "collapseAllFolders": store.setAllFoldersExpanded(false, inSpace: main.focusedSpaceID, window: main.windowID)
        case "expandAllFolders": store.setAllFoldersExpanded(true, inSpace: main.focusedSpaceID, window: main.windowID)
        case "openExtensions":
            // From the keyboard with ⌘ held: Arc's picker (bug-709). The command bar's Return and a click carry no ⌘.
            let held = NSApp.currentEvent.map { $0.type == .keyDown && $0.modifierFlags.contains(.command) } ?? false
            main.openExtensions(commandHeld: held) { [bindings] e in bindings.action(for: e)?.id == "openExtensions" }
        case "manageExtensions": main.openExtensionsPage()
        case "cast": if main.currentBrowser?.runChromeCommand("IDC_ROUTE_MEDIA") != true { main.showToast(.nothingToCast) }
        case "taskManager": openTaskManager()
        case "showArchive": main.showSearchPanel(.closed)
        case "clearArchive": store.clearArchive()
        case "stayOnTop": main.toggleStayOnTop()
        case "allowAppleEventsJavaScript": store.settings.allowAppleEventsJavaScript.toggle()
        case "appearanceAutomatic": store.settings.websiteAppearance = .automatic
        case "appearanceLight": store.settings.websiteAppearance = .light
        case "appearanceDark": store.settings.websiteAppearance = .dark
        case "toggleDarkWebsites": store.settings.darkenWebsites.toggle()
        case "toggleDarkWebsiteForSite":
            let url = keyLittleWindow.map { $0.hasPage ? $0.currentURL : nil } ?? store.selectedTab?.tab?.url
            if let url, AdaptiveDarkPolicy.siteHost(of: url) != nil {
                store.settings.toggleAdaptiveDarkWebsite(url: url)
            }
        case "essentialShortcuts":
            EssentialShortcutsWindow.shared.show(bindings: bindings) { [weak self] in
                self?.showSettingsWindow()
                self?.settingsController?.show(.shortcuts)
            }
        case "revealData": NSWorkspace.shared.activateFileViewerSelecting([AppPaths.supportDir])
        // Arc's Release Notes (bug-1025): Pesto's, in a new tab, from the Help menu or the ⌘T bar.
        case "releaseNotes": openReleases()
        case "checkForUpdates": AppUpdater.shared.press()
        case "copyAppInfo":
            copy(appInfo())
            main.showToast(.init("Copied Pesto Info!", .copied))  // Arc's `basicInfoCopied` toast, "Copied Arc Info!"
        case "print": main.currentBrowser?.print()
        case "capturePage": main.capturePage()
        case "find": main.showFindBarForCommand()
        case "findNext": main.findNext(forward: true)
        case "findPrevious": main.findNext(forward: false)
        case "useSelectionForFind": main.useSelectionForFind()
        case "jumpToSelection": main.jumpToSelection()
        case "toggleSidebar": main.toggleSidebar()
        case "toggleToolbar": store.settings.showToolbar.toggle()
        case "focusMode": main.toggleFocusMode()
        case "toggleDeveloperMode": if let url = store.selectedTab?.tab?.url { store.settings.toggleDeveloperMode(url: url) }
        // A site picked to refresh ignoring the cache in Developer Mode's ⌄ menu does so on ⌘R and ↻ too (bug-942).
        case "reload":
            if store.selectedTab?.tab.map({ store.settings.refreshesIgnoringCache(url: $0.url) }) == true {
                PestoLog.note("reload: ignoring the cache, as picked for this site")
                main.currentBrowser?.reloadIgnoringCache()
            } else {
                main.currentBrowser?.reload()
            }
        case "hardReload": main.currentBrowser?.reloadIgnoringCache()
        case "clearCache": main.currentBrowser?.clearSiteDataAndReload(.cache)
        case "clearCookies": main.currentBrowser?.clearSiteDataAndReload(.cookies)
        case "openPasswords":
            // The space's profile's passwords, searched for the site in front; from an incognito window, Default's whole
            // list in a normal one (bug-905).
            let page = PasswordManagerPage.address(forPage: main.selectedTab?.tab?.url, incognito: main.isIncognito)
            let profile = main.isIncognito ? "Default" : store.profileDirectoryName(space: main.focusedSpace.id)
            let window = useNormalWindow()
            openExtensionPage(page, window: window.windowID, profile: profile, singleton: true)
            window.showWindow(nil)
        case "clearSiteData": main.currentBrowser?.clearSiteDataAndReload(.siteData)
        case "stop": main.currentBrowser?.stopLoading()
        case "zoomIn": main.zoom(in: true)
        case "zoomOut": main.zoom(in: false)
        case "resetZoom": main.resetPageZoom()
        case "viewSource": main.currentBrowser?.viewSource()
        // Like Arc: ⌥⌘I closes open DevTools; ⌥⌘J and Network switch to their panel and close
        // DevTools only when that panel already shows (DevToolsToggle.run).
        case "devTools": main.browsers.runDevTools(.toggle)
        case "jsConsole": main.browsers.runDevTools(.console)
        case "networkPanel": main.browsers.runDevTools(.network)
        case "inspectElement": main.browsers.runDevTools(.inspect)
        // Arc's View History (⌘Y): Chromium's page in the space's profile, not the archive (bug-590).
        case HistoryPage.action:
            let normal = useNormalWindow()
            _ = store.createTab(url: HistoryPage.url, select: true)
            normal.showWindow(nil)
        // ⇧⌘J shows the Downloads list, and puts it away again.
        case "viewDownloads": main.toggleDownloadsPanel()
        case "searchTabs": main.toggleSearchPanel()
        case "goBack": main.goBack()
        case "goForward": main.currentBrowser?.goForward()
        case "pinTab":
            // With other tabs picked along with the open one, they all go (bug-1018).
            if let c = current, !main.isBlank {
                let was = store.isPinned(c)
                let picks = main.sidebarUI.group(for: c, in: store)
                if picks.count > 1 { store.togglePinned(picks, following: c) } else { store.togglePinned(c) }
                // Arc's toast says where it went (bug-1503).
                if store.isPinned(c) != was {
                    let title = store.spaceID(ofItem: c).flatMap { store.space($0)?.title } ?? ""
                    main.showToast(.init(PinTabToast.text(pinned: !was, spaceTitle: title), was ? .unpin : .pin))
                }
            }
        case "favoriteTab":
            if let c = current, !main.isBlank { store.isFavorite(c) ? store.removeFromFavorites(c) : store.addToFavorites(c) }
        case "joinNextMeeting":
            if let url = LiveCalendarClient.shared.nextCall()?.meetingURL { main.sidebarActions.openURL(url) } else { NSSound.beep() }
        // A pane has no row of its own: its split's name is edited.
        // A favorite has no row to rename in: Arc's Rename Tab… dialog (bug-1372).
        case "renameTab":
            let target = current.map { store.splitContaining($0)?.id ?? $0 }
            if let target, TabRenameDialog.asks(isFavorite: store.isFavorite(target)) {
                main.showRenameTabDialog(target)
            } else {
                main.sidebarUI.renamingID = target
            }
        // Arc's Duplicate Current Tab (command bar) leaves the copy in the background too (bug-600).
        case "duplicateTab": if let c = current { store.duplicateTab(c, window: main.windowID) }
        case OpenTabInLittleWindow.action:
            guard let c = current, OpenTabInLittleWindow.opens(tabHasPage: store.item(c)?.isEmptyTab == false,
                                                               littleWindowInFront: keyLittleWindow != nil) else { break }
            main.openTabInLittleWindow(c)
        // Dia's New Group with Tab on the open tab, with its name ready to type, as the tab's menu does (Open folders on cards).
        case "newGroupWithTab":
            if let group = current.flatMap({ store.newGroup(with: $0) }) { main.sidebarUI.renamingID = group } else { NSSound.beep() }
        // Dia's New Tab in Group (⌥⌘T): ⌘T's bar for the open tab's group, as the group's menu opens it; the address typed
        // there opens at the group's end.
        case "newTabInGroup":
            if let group = current.flatMap({ store.groupForNewTab(of: $0) }) { main.openCommandBar(.newTab, group: group) } else { NSSound.beep() }
        case "resetTab": if let c = current { main.resetPinnedTab(c) }
        case "unloadTab": if let c = current { main.unloadTab(c) }
        case "muteTab":
            if let c = current, let t = store.item(c)?.tab {
                store.setMuted(c, !store.settings.isMuted(t))
                applyMutes()
            }
        case "clearToday": main.clearToday()
        case "pictureInPicture": main.currentBrowser?.requestPictureInPicture(automatic: false)
        case "readerMode": main.toggleReader()
        case "nextTab": main.cycleTab(1)
        case "previousTab": main.cycleTab(-1)
        // ⌃Tab lists every space's recent tabs, as Arc 1.177's does, unless "⌃Tab stays in the current Space" (bug-1526).
        case "recentTab", "recentTabBackward", "recentTabAllSpaces", "recentTabAllSpacesBackward":
            main.cycleRecentTabs(id.hasSuffix("Backward") ? -1 : 1, event: NSApp.currentEvent,
                                 allSpaces: TabSwitcherScope.allSpaces(action: id, inCurrentSpace: store.settings.recentTabsInCurrentSpace),
                                 labelsSpaces: TabSwitcherScope.labelsSpaces(action: id))
        // The Library is the page before the first space, as for a swipe or a mouse's back button (bug-707).
        case "nextSpace": main.stepSidebarPage(1, menu: true)
        case "previousSpace": main.stepSidebarPage(-1, menu: true)
        case "addSplitView": main.addSplitPane()
        case "addRightSplit": main.addSplitPane(on: .right)
        case "addBottomSplit": main.addSplitPane(on: .bottom)
        case "closeSplitPane": if let c = current { main.closeSplitPane(c) }
        case "minimizeSplitPane": if let c = current { main.minimizeSplitPane(c) }
        case "separateFromSplit": if let c = current { main.separatePane(c) }
        case "expandSplitPane": if let c = current { main.expandSplitPane(c) }
        case "flipSplitOrientation": if let c = current, let s = store.splitContaining(c) { store.flipSplitOrientation(s.id) }
        case "nextSplitPane": main.cycleSplitPane(1)
        case "previousSplitPane": main.cycleSplitPane(-1)
        case "focusPaneLeft", "focusPaneRight", "focusPaneUp", "focusPaneDown":
            if let direction = SplitPaneFocus.Direction(action: id) { main.focusSplitPane(direction) }
        case "settings": showSettingsWindow()
        case "toolbarSettings": showSettingsWindow(on: .toolbar)
        case "quickActions":
            showSettingsWindow()
            settingsController?.showQuickActions()
        case "importData": showImport(.importing)
        case "showWelcome": showImport(.welcomeAgain)
        case "rebuildArcProfiles": ArcProfileRebuilder.run(store: store) { [weak self] in self?.relaunch() }
        case "setDefaultBrowser": Task { await SystemIntegration.shared.makeDefaultBrowser() }
        case "languageSettings":
            // Chromium's page edits the profile of the space it opens in.
            let normal = useNormalWindow()
            _ = store.createTab(url: BrowserLanguages.settingsPage, select: true)
            normal.showWindow(nil)
        case "clearBrowsingData":
            // Chrome's dialog, in a normal window: what it deletes from history leaves the command bar too.
            let normal = useNormalWindow()
            _ = store.createTab(url: BrowsingDataClear.pageURL, select: true)
            normal.showWindow(nil)
        default:
            if id.hasPrefix("item"), let n = Int(id.dropFirst(4)) {
                let tabs = store.numberedTabs(in: main.focusedSpaceID, window: main.windowID)
                // ⌘9 is the last one (Arc's "Go to last Sidebar Item").
                if n == 9, let last = tabs.last { store.selectTab(last, window: main.windowID) } else if n - 1 < tabs.count { store.selectTab(tabs[n - 1], window: main.windowID) }
            } else if id.hasPrefix("splitPane"), let n = Int(id.dropFirst(9)) {
                main.selectSplitPane(n)
            } else if id.hasPrefix("space"), let n = Int(id.dropFirst(5)) {
                if n - 1 < store.spaceOrder.count { store.focusSpace(store.spaceOrder[n - 1]) }
            } else if id.hasPrefix("moveTabToSpace"), let n = Int(id.dropFirst(14)) {
                if let c = current, n - 1 < store.spaceOrder.count { store.moveTabAndFollow(c, toSpace: store.spaceOrder[n - 1]) }
            }
        }
    }

    /// Help ▸ Troubleshooting ▸ Copy Pesto Info: what a bug report needs about this copy.
    private func appInfo() -> String {
        let info = Bundle.main.infoDictionary
        let os = ProcessInfo.processInfo.operatingSystemVersion
        return """
        Pesto \(info?["CFBundleShortVersionString"] as? String ?? "") (\(info?["CFBundleVersion"] as? String ?? ""))
        \(EngineVersion.label(chromium: PestoEngineRuntime.chromiumVersion()))
        macOS \(os.majorVersion).\(os.minorVersion).\(os.patchVersion)
        """
    }

    /// Settings ▸ Advanced ▸ About: a click on the version copies it on one line (bug-461) and says so with
    /// Arc's `didCopyVersionToClipboard` toast, "Arc version copied to clipboard".
    private func copyVersion() {
        let info = Bundle.main.infoDictionary
        copy(PestoVersion.line(short: info?["CFBundleShortVersionString"] as? String ?? "dev",
                             build: info?["CFBundleVersion"] as? String ?? "",
                             engine: EngineVersion.label(chromium: PestoEngineRuntime.chromiumVersion())))
        main.showToast(.init("Pesto Version Copied", .copied))
    }

    /// The clipboard, or a test copy's own (PESTO_TEST_PASTEBOARD), so a test's Copy URL never replaces what the
    /// user copied.
    private func copy(_ s: String) {
        Self.pasteboard.clearContents()
        Self.pasteboard.setString(s, forType: .string)
    }

    func confirmDeleteSpace(_ space: Space, in window: NSWindow? = nil) {
        let window = window ?? main?.window ?? AppDialog.parentWindow
        guard store.spaceOrder.count > 1 else {
            let a = AppDialog(title: "This is your only space", message: "Make another space before you delete this one.")
            a.runModal(over: window)
            return
        }
        // Arc deletes an empty space without asking (bug-1944): only one with tabs or folders to archive asks.
        let count = { (id: UUID) in self.store.item(id)?.children.count ?? 0 }
        guard SpaceDeletion.asksFirst(pinned: count(space.pinnedContainerID), today: count(space.todayContainerID),
                                      favorites: count(space.favoritesContainerID), sharedFavorites: store.settings.sharedFavorites) else {
            store.deleteSpace(space.id)
            return
        }
        let a = AppDialog(title: "Delete your “\(space.title)” Space?",
                          message: "This closes all the tabs and folders inside it.",
                          actions: [DialogAction("Delete Space", role: .destructive), .cancel], icon: .delete)
        if a.runModal(over: window) == .alertFirstButtonReturn { store.deleteSpace(space.id) }
    }

    // MARK: Windows

    /// Settings opened on `page` (the command bar's Search Settings… opens Profiles, where the engines are, bug-372).
    func showSettingsWindow(on page: SettingsPage) {
        showSettingsWindow()
        settingsController?.show(page)
    }

    /// Settings ▸ Shortcuts with `action` chosen (Use Both's "Edit Shortcut", bug-374).
    func showShortcutSettings(_ action: String) {
        PestoLog.note("settings: Shortcuts on \(action)")
        showSettingsWindow()
        settingsController?.showShortcut(action)
    }

    /// Settings is the window in front: the key window, or the frontmost one while Pesto isn't
    /// active (as keyLittleWindow reads it). A sheet on Settings (an open panel) counts as Settings.
    var settingsInFront: Bool {
        guard let settings = settingsWindow, settings.isUp else { return false }
        let front = NSApp.keyWindow ?? NSApp.orderedWindows.first { $0.isVisible && $0.alphaValue > 0 && !($0 is NSPanel) }
        return front === settings || front?.sheetParent === settings || front === settings.browser
    }

    /// A page opened in a new tab of a normal window, from a Little Window too.
    func openInNormalWindow(_ url: String) {
        let window = useNormalWindow()
        _ = store.createTab(url: url, select: true, window: window.windowID)
        window.showWindow(nil)
    }

    /// The import or the welcome over the browser window in front, in Settings' place.
    func showImport(_ mode: ImportMode) {
        leaveMenuBarForWindow()
        if main.window?.isVisible != true || main.window?.isMiniaturized == true { useNormalWindow().showWindow(nil) }
        settingsWindow?.close()
        main.showImport(mode)
    }

    /// Over the browser window in front, a normal one brought up when none is on screen.
    func showSettingsWindow() {
        makeSettingsWindow()
        leaveMenuBarForWindow()
        if main.window?.isVisible != true || main.window?.isMiniaturized == true { useNormalWindow().showWindow(nil) }
        guard let window = main.window else { return }
        if settingsWindow?.isUp != true { main.dismissTransientUI() }
        guard main.importWindow?.covers(window) != true else { return }
        settingsController?.open(over: window)
    }

    /// Made ahead of the first ⌘, while Pesto has nothing else to do, so Settings opens at once.
    func prewarmSettings() {
        makeSettingsWindow()
        settingsController?.prewarm()
    }

    private func makeSettingsWindow() {
        if settingsController == nil {
            let actions = SettingsActions(
                importData: { [weak self] in self?.showImport(.importing) },
                rebuildArcProfiles: { [weak self] in
                    guard let self else { return }
                    ArcProfileRebuilder.run(store: self.store) { [weak self] in self?.relaunch() }
                },
                openURL: { [weak self] url in
                    guard let self else { return }
                    self.useNormalWindow()
                    _ = self.store.createTab(url: url, select: true)
                    self.settingsWindow?.close()
                    self.main.showWindow(nil)
                },
                openProfilePage: { [weak self] url, profileID in
                    guard let self else { return }
                    let window = self.openProfilePage(url, profileID: profileID)
                    self.settingsWindow?.close()
                    window.showWindow(nil)
                },
                installCrx: { [weak self] url in self?.installCrx(url) },
                clearContainerData: { [weak self] id in
                    guard let self else { return }
                    self.openContainerClearData(id)
                    self.settingsWindow?.close()
                },
                exportDiagnostics: { [weak self] in self?.exportDiagnostics() },
                newProfile: { [weak self] in
                    guard let self, let w = self.settingsWindow else { return }
                    self.main.showNewProfileDialog(over: w)
                },
                essentialShortcuts: { [weak self] in self?.perform("essentialShortcuts") },
                copyVersion: { [weak self] in self?.copyVersion() })
            let c = SettingsWindowController(store: store, bindings: bindings, sync: composition.sync, actions: actions)
            settingsController = c
        }
    }

    // MARK: Menus (Arc's layout)

    /// The menu bar's Tabs menu, as last built: its decided rows follow PestoCore TabsMenu (bug-622).
    private weak var tabsMenu: NSMenu?

    /// Whether a Tabs row can act now, and its title: the same answer for the menu and the action (bug-622).
    private func tabsMenuState(_ id: String) -> TabsMenu.RowState? {
        guard TabsMenu.decides(id) else { return nil }
        return TabsMenu.state(of: id, main.tabsMenuFacts(littleWindowInFront: keyLittleWindow != nil))
    }

    private func item(_ id: String) -> NSMenuItem {
        guard let a = bindings.action(id) else { return NSMenuItem() }
        let m = NSMenuItem(title: a.name, action: #selector(menuAction(_:)), keyEquivalent: "")
        m.representedObject = a.id
        m.target = self
        m.showShortcut(of: id)
        return m
    }

    private func std(_ title: String, _ sel: Selector, _ key: String = "", _ mods: NSEvent.ModifierFlags = .command,
                     beforePage: Bool = false) -> NSMenuItem {
        let m = NSMenuItem(title: title, action: sel, keyEquivalent: key)
        m.keyEquivalentModifierMask = mods
        if beforePage { nativePageShortcuts.append(m) }
        return m
    }

    /// Pesto ▸ Services, AppKit's Services menu (bug-2205): one for the app's life, as AppKit keeps the first it is given.
    private static let servicesMenu = NSMenu(title: AppMenu.servicesTitle)

    func buildMenus() {
        nativePageShortcuts.removeAll()
        let menubar = NSMenu()

        let appMenu = NSMenu(title: "Pesto")
        appMenu.addItem(withTitle: "About Pesto", action: #selector(showAbout), keyEquivalent: "").target = self
        appMenu.addItem(.separator())
        // Arc's rows and sections (AppMenu): Settings…, Share Arc, Set as Default Browser, then the import and updates.
        for (i, section) in AppMenu.sections.enumerated() {
            for id in section {
                let row = item(id)
                if id == "setDefaultBrowser", row.keyEquivalent.isEmpty { row.keyEquivalent = "♡"; row.keyEquivalentModifierMask = .command }
                appMenu.addItem(row)
            }
            if i == AppMenu.servicesAfterSection {
                // Arc's Services row (bug-2205). AppKit fills it, and routes Services and Shortcuts-app keyboard
                // shortcuts through NSApp.servicesMenu: without one they did nothing in Pesto. AppKit keeps the
                // first menu it is given, so every rebuild moves that one menu into the new row.
                let services = Self.servicesMenu
                services.supermenu?.items.first { $0.submenu === services }?.submenu = nil
                appMenu.addItem(withTitle: AppMenu.servicesTitle, action: nil, keyEquivalent: "").submenu = services
                if NSApp.servicesMenu !== services { NSApp.servicesMenu = services }
            }
            appMenu.addItem(.separator())
        }
        appMenu.addItem(std("Hide Pesto", #selector(NSApplication.hide(_:)), "h", beforePage: true))
        appMenu.addItem(std("Hide Others", #selector(NSApplication.hideOtherApplications(_:)), "h", [.command, .option], beforePage: true))
        appMenu.addItem(std("Show All", #selector(NSApplication.unhideAllApplications(_:))))
        appMenu.addItem(.separator())
        appMenu.addItem(std("Quit Pesto", #selector(NSApplication.terminate(_:)), "q", beforePage: true))
        menubar.addItem(submenu: appMenu, title: "Pesto")

        // Arc's File menu, its sections and rows (FileMenu, bug-279).
        let file = NSMenu(title: "File")
        for (i, section) in FileMenu.sections.enumerated() {
            if i > 0 { file.addItem(.separator()) }
            for id in section {
                file.addItem(item(id))
                if id == "newNote" { file.addItem(submenu: notesMenu.newMenu(), title: "Notes") }
            }
        }
        menubar.addItem(submenu: file, title: "File")

        let edit = NSMenu(title: "Edit")
        edit.addItem(std("Undo", Selector(("undo:")), "z"))
        edit.addItem(std("Redo", Selector(("redo:")), "z", [.command, .shift]))
        edit.addItem(.separator())
        edit.addItem(std("Cut", #selector(NSText.cut(_:)), "x"))
        edit.addItem(std("Copy", #selector(NSText.copy(_:)), "c"))
        edit.addItem(item("copyURL")); edit.addItem(item("copyURLMarkdown")); edit.addItem(item("copyURLQuote"))
        edit.addItem(item("pasteAndGo"))
        edit.addItem(std("Paste", #selector(NSText.paste(_:)), "v"))
        edit.addItem(std("Paste and Match Style", #selector(pasteAsPlainText(_:)), "v", [.command, .shift]))
        edit.addItem(withTitle: "AutoFill Verification Code…", action: #selector(autoFillVerificationCode), keyEquivalent: "").target = self
        edit.addItem(std("Delete", #selector(NSText.delete(_:))))
        edit.addItem(std("Select All", #selector(NSText.selectAll(_:)), "a"))
        edit.addItem(.separator())
        let find = NSMenu(title: "Find")
        for id in ["find", "findNext", "findPrevious", "useSelectionForFind", "jumpToSelection"] { find.addItem(item(id)) }
        edit.addItem(submenu: find, title: "Find")
        menubar.addItem(submenu: edit, title: "Edit")

        let view = NSMenu(title: "View")
        // Arc: View ▸ Appearance ▸ "Websites, Easels, and Notes will use:" Automatic / Light / Dark.
        let appearance = NSMenu(title: "Appearance")
        appearance.addItem(withTitle: "Websites will use:", action: nil, keyEquivalent: "").isEnabled = false
        for a in WebsiteAppearance.allCases {
            let m = item("appearance" + a.title)
            m.title = a.title
            appearance.addItem(m)
        }
        appearance.addItem(.separator())
        appearance.addItem(item("toggleDarkWebsites"))
        appearance.addItem(item("toggleDarkWebsiteForSite"))
        view.addItem(submenu: appearance, title: "Appearance")
        view.addItem(.separator())
        view.addItem(item("toggleSidebar")); view.addItem(item("toggleToolbar")); view.addItem(item("focusMode")); view.addItem(item("collapsePinned"))
        view.addItem(.separator())
        view.addItem(item("stop")); view.addItem(item("reload")); view.addItem(item("hardReload"))
        // Arc's View menu order: cookies, then cache.
        // Pesto's Clear Site Data and Refresh (bug-853) sits with them.
        view.addItem(item("clearCookies")); view.addItem(item("clearCache")); view.addItem(item("clearSiteData"))
        view.addItem(.separator())
        view.addItem(item("resetZoom")); view.addItem(item("zoomIn")); view.addItem(item("zoomOut"))
        view.addItem(.separator())
        view.addItem(item("readerMode"))
        view.addItem(.separator())
        view.addItem(item("pictureInPicture")); view.addItem(item("cast"))
        view.addItem(.separator())
        // Arc's order: Add, Close, Separate, Expand Current Split (Pesto's Right and Bottom after Add, its Flip last).
        for id in ["addSplitView", "addRightSplit", "addBottomSplit", "minimizeSplitPane", "closeSplitPane", "separateFromSplit", "expandSplitPane", "flipSplitOrientation"] { view.addItem(item(id)) }
        view.addItem(.separator())
        let dev = NSMenu(title: "Developer")
        for id in ["viewSource", "devTools", "inspectElement", "jsConsole"] { dev.addItem(item(id)) }
        dev.addItem(item("allowAppleEventsJavaScript"))
        dev.addItem(.separator())
        dev.addItem(item("toggleDeveloperMode"))
        view.addItem(submenu: dev, title: "Developer")
        view.addItem(.separator())
        view.addItem(std("Enter Full Screen", #selector(NSWindow.toggleFullScreen(_:)), "f", [.command, .control], beforePage: true))
        menubar.addItem(submenu: view, title: "View")

        menubar.addItem(submenu: spacesMenu.makeMenu(), title: "Spaces")

        let tabs = NSMenu(title: "Tabs")
        tabsMenu = tabs
        // Arc's three groups (bug-622); Open in <space> shows only while a Little Window or Peek is in front (bug-279).
        for (i, section) in TabsMenu.sections.enumerated() {
            if i > 0 { tabs.addItem(.separator()) }
            for id in section {
                let row = item(id)
                if id == "newFolder" { row.title = "New Folder…" }
                tabs.addItem(row)
            }
        }
        // The rows Pesto had and Arc keeps out of its menu; hidden, they still take their shortcuts (⌃⇥, ⌘1–⌘9,
        // any set in Settings ▸ Shortcuts) through the menu bar.
        for id in TabsMenu.hidden {
            let row = item(id)
            row.isHidden = true
            row.allowsKeyEquivalentWhenHidden = true
            tabs.addItem(row)
        }
        menubar.addItem(submenu: tabs, title: "Tabs")

        let archive = NSMenu(title: "History")
        archive.addItem(item("goBack")); archive.addItem(item("goForward"))
        archive.addItem(.separator())
        for id in ["searchTabs", "viewArchive", "showArchive", "clearArchive"] { archive.addItem(item(id)) }
        menubar.addItem(submenu: archive, title: "History")

        // Dia: Extensions sits just before Window.
        menubar.addItem(submenu: extensionsMenu.makeMenu(), title: "Extensions")

        let window = NSMenu(title: "Window")
        window.addItem(item("stayOnTop"))
        window.addItem(std("Minimize Window", #selector(NSWindow.performMiniaturize(_:)), "m", beforePage: true))
        window.addItem(std("Zoom", #selector(NSWindow.performZoom(_:))))
        window.addItem(.separator())
        window.addItem(item("viewDownloads"))
        window.addItem(.separator())
        window.addItem(item("littleWindowOpenInMenu")); window.addItem(item("closeLittleWindows"))
        window.addItem(.separator())
        window.addItem(std("Bring All to Front", #selector(NSApplication.arrangeInFront(_:))))
        menubar.addItem(submenu: window, title: "Window")
        NSApp.windowsMenu = window

        let help = NSMenu(title: "Help")
        help.addItem(withTitle: EngineVersion.label(chromium: PestoEngineRuntime.chromiumVersion()), action: nil, keyEquivalent: "")
        help.addItem(.separator())
        help.addItem(item("showWelcome"))
        help.addItem(item("essentialShortcuts"))
        for entry in HelpMenuLinks.all {
            // Release Notes is a command, so the ⌘T bar finds it too (bug-1025).
            guard let url = entry.url else { help.addItem(item("releaseNotes")); continue }
            let link = NSMenuItem(title: entry.title, action: #selector(openHelpLink(_:)), keyEquivalent: "")
            link.target = self
            link.representedObject = url
            help.addItem(link)
        }
        help.addItem(.separator())
        // Arc: Help ▸ Troubleshooting.
        let trouble = NSMenu(title: "Troubleshooting")
        trouble.addItem(withTitle: "Export Diagnostics…", action: #selector(exportDiagnostics), keyEquivalent: "").target = self
        trouble.addItem(.separator())
        trouble.addItem(item("taskManager")); trouble.addItem(item("revealData")); trouble.addItem(item("copyAppInfo"))
        help.addItem(submenu: trouble, title: "Troubleshooting")
        menubar.addItem(submenu: help, title: "Help")
        NSApp.helpMenu = help

        NSApp.mainMenu = menubar
        retitleFlippingRows()
    }

    /// Help menu links open as a tab in the normal window in use, like Arc's.
    @objc private func openHelpLink(_ sender: NSMenuItem) {
        guard let url = sender.representedObject as? String else { return }
        useNormalWindow()
        store.createTab(url: url, select: true)
        main.showWindow(nil)
    }

    /// Pesto's releases on GitHub, in a new tab.
    func openReleases(_ page: String = AppUpdate.releasesPage) {
        useNormalWindow()
        store.createTab(url: page, select: true)
        main.showWindow(nil)
    }

    /// A zip of logs and page state for a bug report (Diagnostics.swift).
    @objc private func exportDiagnostics() {
        Diagnostics.export(windows: mainWindows, store: store)
    }

    @objc private func showAbout() {
        let info = Bundle.main.infoDictionary
        let version = info?["CFBundleShortVersionString"] as? String ?? ""
        let build = info?["CFBundleVersion"] as? String ?? ""
        NSApp.orderFrontStandardAboutPanel(options: [
            .applicationName: "Pesto",
            .applicationVersion: version,
            .version: "\(build) · Chromium \(PestoEngineRuntime.chromiumVersion())",
        ])
    }
}

private extension NSMenu {
    func addItem(submenu: NSMenu, title: String) {
        let item = NSMenuItem(title: title, action: nil, keyEquivalent: "")
        item.submenu = submenu
        addItem(item)
    }
}
