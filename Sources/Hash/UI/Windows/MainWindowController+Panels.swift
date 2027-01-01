import AppKit
import HashEngine

/// Dia's pop-up lists from this window's buttons: search (⇧⌘A), downloads (⇧⌘J) and extensions. One is open at a time.
extension MainWindowController {
    /// The button a panel hangs from, or the corner where it would be: the sidebar's side for the ones only it has.
    private func panelAnchor(_ button: NSView?, side: SidebarSide = .right) -> (view: NSView, rect: NSRect?)? {
        if let button { return (button, nil) }
        guard let content = window?.contentView else { return nil }
        return (content, PopoverPlacement.corner(in: content.bounds, right: side == .right, clear: HashMetrics.titleAreaHeight, flipped: content.isFlipped))
    }

    private func opens(_ anchor: (view: NSView, rect: NSRect?)) -> (rect: NSRect?, side: PopoverPlacement.Side, alignedRight: Bool) {
        guard let window, let host = anchor.view.window else { return (anchor.rect, .below, true) }
        let bounds = anchor.view.bounds
        let to = PopoverPlacement.opens(from: host.convertToScreen(anchor.view.convert(anchor.rect ?? bounds, to: nil)), in: window.frame)
        // Opening rightwards it starts at the glyph's own edge, as Dia's search list does, not at the button's.
        return (anchor.rect ?? (to.alignedRight ? nil : bounds.offsetBy(dx: 8, dy: 0)), to.side, to.alignedRight)
    }

    private func closesOpenPanel(_ kind: String) -> Bool {
        guard let open = listPopover else { return MenuPresses.shared.staysClosed(kind) }
        let same = open.kind == kind
        open.dismiss()
        return same
    }

    private func open(_ panel: ListPopover, reloadsOn changes: @escaping () -> Void = {}) {
        // The site's panel, open when a shortcut brings this one, would lie over it.
        siteControlCenter.close()
        listPopover = panel
        panel.show()
        // Tabs that close and downloads that move on show in the open list.
        panel.follow(changes)
    }

    // MARK: Search

    func toggleSearchPanel() { if !closesOpenPanel("search") { showSearchPanel() } }

    /// `only` opens straight on one longer list, as Show All does.
    func showSearchPanel(_ only: SearchPanelList.Section? = nil) {
        listPopover?.dismiss()
        guard let anchor = panelAnchor(sidebarUI.searchAnchor, side: store.settings.sidebarSide) else { return }
        let opens = opens(anchor)
        searchPanelSection = only
        let hint = KeyBindingRegistry.shared.action("searchTabs")?.primary?.display ?? ""
        let panel = ListPopover(kind: "search", anchor: anchor.view, anchorRect: opens.rect, side: opens.side, alignedRight: opens.alignedRight,
                                search: ("Search", hint)) { [weak self] query in
            self?.searchRows(query) ?? []
        } onClose: { [weak self] in self?.searchClosed() }
        open(panel) { [weak self] in
            guard let self else { return }
            _ = (self.store.archive.count, self.store.allTabs().count)
        }
    }

    private func searchClosed() {
        listPopover = nil
        searchedPages = SearchedPages()
    }

    private func searchRows(_ query: String) -> [ListPopover.Row] {
        let rows = SearchPanelList.rows(open: openTabEntries(), closed: closedTabEntries(), visited: visitedEntries(), query: query, only: searchPanelSection,
                                        links: isIncognito ? [.bookmarks] : SearchPanelList.Link.allCases)
        return rows.map(searchRow)
    }

    private func openTabEntries() -> [SearchPanelList.Entry] {
        let here = focusedSpaceID
        return openRecentCards(limit: .max, allSpaces: true).flatMap(\.panes).compactMap { id in
            guard let item = store.item(id), let tab = item.tab, !item.isEmptyTab else { return nil }
            let space = store.spaceID(ofItem: id)
            return .init(.open(id), title: item.displayTitle, url: tab.url, iconKey: tab.iconKey, place: space == here ? nil : space.flatMap(store.space)?.title)
        }
    }

    /// What an open list searches through besides the open tabs, made once and again only after a change: with thousands of
    /// pages it took longer than a letter may. An incognito window has none of what the others did.
    struct SearchedPages {
        var closed: (version: Int, entries: [SearchPanelList.Entry])?
        var visited: (version: Int, profile: UUID?, entries: [SearchPanelList.Entry])?
    }

    private func closedTabEntries() -> [SearchPanelList.Entry] {
        guard !isIncognito else { return [] }
        if let made = searchedPages.closed, made.version == store.archiveVersion { return made.entries }
        let closed: [SearchPanelList.Entry] = store.archive.compactMap { a in
            guard let tab = a.item.tab, !a.item.isEmptyTab else { return nil }
            return .init(.closed(a.id), title: a.item.displayTitle, url: tab.url, iconKey: tab.iconKey, date: a.archivedAt)
        }
        searchedPages.closed = (store.archiveVersion, closed)
        return closed
    }

    private func visitedEntries() -> [SearchPanelList.Entry] {
        guard !isIncognito else { return [] }
        let profile = store.profileID(space: focusedSpaceID)
        if let made = searchedPages.visited, made.version == store.historyVersion, made.profile == profile { return made.entries }
        let visited = store.history.values.filter { CommandBarProfileScope.suggests($0, on: profile) }
            .sorted { $0.lastVisit > $1.lastVisit }
            .map { SearchPanelList.Entry(.visited($0.url), title: $0.title.isEmpty ? SuggestionEngine.humanURL($0.url) : $0.title, url: $0.url, date: $0.lastVisit) }
        searchedPages.visited = (store.historyVersion, profile, visited)
        return visited
    }

    private func searchRow(_ row: SearchPanelList.Row) -> ListPopover.Row {
        switch row {
        case .heading(let title): return .heading(title)
        case .separator: return .separator
        case .none(let text): return .note(text)
        case .more(let section):
            return .init(title: section.more, symbol: "ellipsis", trailing: .chevron) { [weak self] in self?.setSearchSection(section) ?? false }
        case .back(let section):
            return .init(title: section.title, symbol: "chevron.left") { [weak self] in self?.setSearchSection(nil) ?? false }
        case .link(let link):
            return .init(title: link.title, symbol: link.symbol, trailing: .chevron) { [weak self] in
                guard let self else { return false }
                switch link {
                case .history: self.app.perform(HistoryPage.action)
                case .bookmarks: self.store.createTab(url: "chrome://bookmarks", window: self.windowID)
                }
                return false
            }
        case .entry(let e):
            let icon = app.favicons.image(forKey: e.iconKey)
            var out = ListPopover.Row(title: e.title.isEmpty ? SuggestionEngine.humanURL(e.url) : e.title, icon: icon, symbol: icon == nil ? "globe" : nil)
            if let place = e.place { out.trailing = .text(place) }
            out.run = { [weak self] in
                guard let self else { return false }
                switch e.target {
                case .open(let id): self.showPickedTab(id)
                case .closed(let id): self.sidebarActions.restoreArchived(id)
                case .visited(let url): self.store.createTab(url: url, window: self.windowID, fresh: true)
                }
                return false
            }
            out.menu = { [weak self] in self?.searchMenu(e) }
            return out
        }
    }

    private func setSearchSection(_ section: SearchPanelList.Section?) -> Bool {
        searchPanelSection = section
        listPopover?.reload()
        return true
    }

    private func searchMenu(_ e: SearchPanelList.Entry) -> NSMenu {
        let menu = NSMenu()
        MenuItems.add(menu, "Copy URL") {
            AppDelegate.copy(CleanURL.withoutTrackers(e.url))
        }
        switch e.target {
        case .open(let id):
            menu.addItem(.separator())
            MenuItems.add(menu, "Close Tab") { [weak self] in self?.sidebarActions.archiveTab(id) }
        case .closed(let id):
            menu.addItem(.separator())
            MenuItems.add(menu, "Remove") { [weak self] in
                self?.store.removeFromArchive(id)
                self?.listPopover?.reload(keepingSelection: true)
            }
        case .visited(let url):
            menu.addItem(.separator())
            MenuItems.add(menu, "Remove from History") { [weak self] in
                guard let self else { return }
                self.store.deleteHistoryPage(url, profile: self.store.profileID(space: self.focusedSpaceID))
                self.listPopover?.reload(keepingSelection: true)
            }
        }
        return menu
    }

    // MARK: Downloads

    func toggleDownloadsPanel() { if !closesOpenPanel("downloads") { showDownloadsPanel() } }

    /// A download finished: the Downloads menu opens from the sidebar's button, without taking the keyboard, and goes by
    /// itself. A closed sidebar with that button comes out first, and the menu opens once it is there.
    func showFinishedDownload() {
        guard opensForFinishedDownload, !downloadArriving else { return }
        if let open = listPopover { return open.stay() }
        guard !sidebarVisible, store.settings.sidebarButtons.has(.downloads), let floating = floatingSidebar else { return showDownloadsPanel(byItself: true) }
        downloadArriving = true
        floating.show(why: "a finished download", gently: true)
        DispatchQueue.main.asyncAfter(deadline: .now() + DownloadBin.Arriving.sidebarSlide) { [weak self] in
            guard let self else { return }
            self.downloadArriving = false
            // A dialog or another list may have come up meanwhile.
            if self.opensForFinishedDownload, self.listPopover == nil { self.showDownloadsPanel(byItself: true) }
            self.sidebarLeavesAfterDownload()
        }
    }

    private var opensForFinishedDownload: Bool {
        guard !isTornDown, let window else { return false }
        let key = NSApp.keyWindow, other = listPopover.map { $0.kind != "downloads" } ?? false
        return DownloadBin.showsFinished(setting: store.settings.showsFinishedDownloads, windowInView: isOnShowingDesktop,
                                         pageFullscreen: shell.contentFullscreen,
                                         panelOpen: other || siteControlCenter.isShown || commandBar.isOpen || HashMenu.isOpen,
                                         // The import is a card over the window.
                                         dialogOpen: window.attachedSheet != nil || window.childWindows?.contains { ($0 as? BrowserCardWindow)?.isUp == true } == true,
                                         otherWindowInFront: key != nil && key !== window && key?.parent !== window)
    }

    /// The menu closed, or none opened: a closed sidebar eases back in a moment after it (DownloadBin.Leaving), unless the
    /// pointer is over it (bug-2296, bug-2297).
    func sidebarLeavesAfterDownload() {
        guard let floating = floatingSidebar, floating.isShown, !downloadLeaving, !downloadArriving, listPopover?.kind != "downloads" else { return }
        downloadLeaving = true
        DispatchQueue.main.asyncAfter(deadline: .now() + DownloadBin.Leaving.sidebarWait) { [weak self, weak floating] in
            self?.downloadLeaving = false
            guard let floating, floating.panelWindow?.frame.contains(floating.pointer) != true else { return }
            floating.requestAutomaticHide(gently: true)
        }
    }

    func showDownloadsPanel(byItself: Bool = false) {
        listPopover?.dismiss()
        guard let anchor = panelAnchor(byItself ? sidebarUI.downloadsAnchors.shownFirst : sidebarUI.downloadsAnchor) else { return }
        let opens = opens(anchor)
        var views: [String: DownloadsTrayRowView] = [:]
        let panel = ListPopover(kind: "downloads", anchor: anchor.view, anchorRect: opens.rect, side: opens.side,
                                alignedRight: opens.alignedRight, search: ("Search downloads", ""), width: ListPanelLayout.Small.width, look: .small) { [weak self] query in
            guard let self else { return [] }
            let history = DownloadHistory.shared
            let found = history.library(query: query, incognito: self.isIncognito)
            var rows: [ListPopover.Row] = found.prefix(query.isEmpty ? DownloadBin.listed : 100).map { listed in
                let view = views[listed.key] ?? DownloadsTrayRowView(small: true)
                views[listed.key] = view
                var colors = SidebarColors()
                colors.isDark = SystemAppearance.shared.isDark
                let ink: NSColor = colors.isDark ? .white : .black
                (colors.hoverFill, colors.selectedFill) = (ink.withAlphaComponent(0.10), ink.withAlphaComponent(0.16))
                view.colors = colors
                view.now = Date()
                view.listOpen = true
                view.show(listed)
                return .init(title: listed.name, view: view, viewHeight: ListPanelLayout.Small.download)
            }
            if rows.isEmpty { rows = [.note(query.isEmpty ? "No downloads yet" : "No Results")] }
            rows += [.separator, .init(title: "Open Downloads Folder", symbol: "folder") {
                NSWorkspace.shared.open(DownloadsPanel.folder)
                return false
            }]
            if !self.isIncognito {
                rows.append(.init(title: "Show All Downloads", symbol: "arrow.down.circle", trailing: .chevron) { [weak self] in
                    guard let self else { return false }
                    self.store.createTab(url: "chrome://downloads", window: self.windowID)
                    return false
                })
            }
            return rows
        } onClose: { [weak self] in
            self?.listPopover = nil
            self?.sidebarLeavesAfterDownload()
        }
        panel.leavesByItself = byItself
        open(panel) { _ = (DownloadHistory.shared.entries.count, DownloadHistory.shared.live.map(\.percent)) }
    }

    // MARK: Add

    /// The toolbar's and the split strip's Add button.
    func toggleAddPanel(from button: NSView) { if !closesOpenPanel("add") { showAddPanel(from: button) } }

    private func showAddPanel(from button: NSView) {
        listPopover?.dismiss()
        let here = selectedTabID, onScreen = Set(here.map(store.paneTabIDs) ?? []), favorite = here.map(store.isFavorite) ?? false
        let facts = AddPanelList.Facts(hasPage: selectedTab.map { !$0.isEmptyTab } ?? false, incognito: isIncognito, blankWindow: isBlank,
                                       pinned: !favorite && here.map(store.isPinned) ?? false, favorite: favorite)
        // Once the menu is gone: a command may open a panel or a dialog of its own.
        func then(_ run: @escaping (MainWindowController) -> Void) -> () -> Void {
            { [weak self] in
                self?.listPopover?.dismiss()
                DispatchQueue.main.async { if let self { run(self) } }
            }
        }
        let open = openTabEntries().filter { e in if case .open(let id) = e.target { return !onScreen.contains(id) } else { return true } }
        let panel = ListPopover(kind: "add", anchor: button, side: .below, alignedRight: true, search: ("Search or enter an address", ""),
                                width: ListPanelLayout.Add.width, look: .add) { [weak self] query in
            @MainActor func line(_ cells: [any ListPopoverCell], height: CGFloat, gap: CGFloat, top: CGFloat = 0) -> ListPopover.Row {
                var r = ListPopover.Row()
                (r.cells, r.view, r.viewHeight) = (cells, AddCellsRow(cells, gap: gap, top: top), height)
                return r
            }
            @MainActor func entry(_ e: SearchPanelList.Entry, address: Bool) -> ListPopover.Row {
                let icon = self?.app.favicons.image(forKey: e.iconKey), site = SuggestionEngine.humanURL(e.url)
                return .init(title: e.title.isEmpty ? site : e.title, icon: icon, symbol: icon == nil ? "globe" : nil,
                             trailing: address && !e.title.isEmpty ? .text(site) : .none) { [weak self] in
                    if case .open(let id) = e.target { self?.addPane(id) } else { self?.addPage(e.url) }
                    return false
                }
            }
            return AddPanelList.rows(query: query, facts: facts, open: open, visited: self?.visitedEntries() ?? []).map { row in
                switch row {
                case .tiles(let on):
                    return line(AddPanelList.Tile.allCases.map { tile in
                        AddTileView(tile, enabled: on.contains(tile), run: then { main in
                            switch tile {
                            case .split: main.addSplitPane()
                            case .note where main.selectedTabID != nil: main.addNotePane()
                            case .newTab, .note, .capture: main.app.perform(tile.rawValue)
                            }
                        })
                    }, height: ListPanelLayout.Add.tiles, gap: 4)
                case .places:
                    return line(AddPanelList.Place.allCases.map { place in AddPlaceButton(place, run: then { $0.app.perform(place.action) }) },
                                height: ListPanelLayout.Add.places, gap: 6, top: 2)
                case .heading(let title): return .heading(title)
                case .separator: return .separator
                case .command(let c):
                    let keys = KeyBindingRegistry.shared.action(c.action)?.primary?.display
                    return .init(title: c.title, symbol: c.symbol, trailing: keys.map { .text($0) } ?? .none) {
                        then { $0.app.perform(c.action) }()
                        return false
                    }
                case .go(let typed, let isAddress):
                    let engine = self?.commandBar.engine
                    return .init(title: typed, symbol: isAddress ? "globe" : "magnifyingglass", trailing: .text(isAddress ? "Open" : "Search")) { [weak self] in
                        self?.addPage(isAddress ? TypedURL.fromInput(typed) : engine?.searchURL(typed) ?? typed)
                        return false
                    }
                case .beside(let e): return entry(e, address: false)
                case .entry(let e): return entry(e, address: true)
                }
            }
        } onClose: { [weak self, weak button] in
            self?.searchClosed()
            (button as? ToolbarGlyphButton)?.isOpen = false
        }
        (button as? ToolbarGlyphButton)?.isOpen = true
        self.open(panel)
    }

    /// A page beside this one, in the split's empty pane that is open, or in a tab of its own with nothing open.
    private func addPage(_ url: String) {
        guard let current = selectedTabID else { store.createTab(url: url, window: windowID, fresh: true); return }
        if store.item(current)?.isEmptyTab == true { loadInSelectedTab(url); return }
        guard store.paneTabIDs(for: current).count < store.splitPaneLimit else { showToast(.cannotAddPane); return }
        openTabInSplit(store.createTab(url: url, select: false, window: windowID).id)
        refresh()
    }

    /// An open tab beside this page.
    private func addPane(_ id: UUID) {
        guard let current = selectedTabID else { store.selectTab(id, window: windowID); return }
        if store.item(current)?.isEmptyTab == true { fillEmptyPane(current, with: id) } else { openTabInSplit(id) }
        refresh()
    }

    // MARK: Extensions

    func toggleExtensionsPanel() { if !closesOpenPanel("extensions") { showExtensionsPanel() } }

    func showExtensionsPanel() {
        listPopover?.dismiss()
        guard let anchor = panelAnchor(sidebarUI.extensionsAnchor) else { return }
        // From the sidebar's own it opens over the page, as Downloads does.
        let inSidebar = sequence(first: anchor.view, next: \.superview).contains { $0 is SidebarView }
        let opens = inSidebar ? opens(anchor) : (anchor.rect, .below, true)
        let extensions = ExtensionStore.shared
        extensions.reload()
        let panel = ListPopover(kind: "extensions", anchor: anchor.view, anchorRect: opens.rect, side: opens.side, alignedRight: opens.alignedRight,
                                search: extensionEntries.count > 8 ? ("Search extensions", "") : nil) { [weak self] query in
            guard let self else { return [] }
            let profile = self.profileDirectoryName, tab = self.selectedTabID
            let entries = self.extensionEntries.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
                .filter { query.isEmpty || $0.name.localizedCaseInsensitiveContains(query) }
            var rows: [ListPopover.Row] = entries.map { e in
                let id = e.extensionID, pinned = extensions.isPinned(id, inProfile: profile)
                let icon = extensions.badged(extensions.toolbarIcon(for: e, profile: profile, tab: tab), extensions.badge(for: e, profile: profile, tab: tab),
                                             tint: .labelColor)
                let menu = { [weak self] in
                    ExtensionsMenu.actionMenu(for: e, profile: profile, pinned: extensions.isPinned(id, inProfile: profile)) { url in
                        self?.listPopover?.dismiss()
                        self?.sidebarActions.openURL(url)
                    }
                }
                var row = ListPopover.Row(title: e.name, icon: icon, symbol: icon == nil ? "puzzlepiece.extension" : nil)
                row.trailing = .buttons([
                    (pinned ? "pin.fill" : "pin", pinned ? "Unpin from Toolbar" : "Pin to Toolbar", { [weak self] _ in
                        extensions.setPinned(id, !pinned, inProfile: profile)
                        self?.listPopover?.reload(keepingSelection: true)
                    }),
                    ("ellipsis", "More", { button in menu().toggle(from: button, at: .zero) }),
                ])
                row.menu = menu
                row.run = { [weak self] in
                    // Its pop-up hangs from the puzzle piece the list hung from.
                    let at = self?.sidebarUI.extensionsAnchor.flatMap { v in v.window?.convertToScreen(v.convert(v.bounds, to: nil)) }
                    DispatchQueue.main.async { self?.runExtensionAction(id, triggerFrame: at, withoutButton: at == nil) }
                    return false
                }
                return row
            }
            if rows.isEmpty { rows = [.note(query.isEmpty ? "No extensions yet" : "No Results")] }
            rows += [.separator,
                     .init(title: "Add Extension…", symbol: "plus") { [weak self] in
                         self?.sidebarActions.openURL(ExtensionsMenu.webStore)
                         return false
                     },
                     .init(title: "Manage Extensions…", symbol: "gearshape") { [weak self] in
                         self?.app.perform("manageExtensions")
                         return false
                     }]
            return rows
        } onClose: { [weak self] in self?.listPopover = nil }
        open(panel)
    }
}

enum DownloadsPanel {
    /// The folder downloads go to.
    static var folder: URL { FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask).first ?? URL(fileURLWithPath: NSHomeDirectory()) }
}

extension DownloadList.Listed {
    /// The same for a download's row from its start to its end, so its view is kept.
    var key: String {
        switch self {
        case .finished(let e): return "file " + e.path
        case .live(let l): return "live \(l.id)"
        }
    }
}

/// The Downloads buttons' glyph: an arrow in a ring, which fills with the running downloads' progress.
@MainActor
enum DownloadsGlyph {
    private static var cache: [String: NSImage] = [:]
    static var help: String { KeyBindingRegistry.help("Downloads", "viewDownloads") }

    static func image(side: CGFloat, progress: Double?) -> NSImage {
        // A step a pixel of ring wide: the glyph is drawn again only when it looks different.
        let step = progress.map { Int((min(1, max(0, $0)) * 60).rounded()) }
        let key = "\(side) \(step ?? -1)"
        if let hit = cache[key] { return hit }
        let image = NSImage(size: NSSize(width: side, height: side), flipped: false) { rect in
            let line: CGFloat = 1.25, r = side / 2 - line / 2, c = NSPoint(x: rect.midX, y: rect.midY)
            let ring = NSBezierPath()
            ring.appendArc(withCenter: c, radius: r, startAngle: 0, endAngle: 360)
            ring.lineWidth = line
            NSColor.black.withAlphaComponent(step == nil ? 1 : 0.28).setStroke()
            ring.stroke()
            NSColor.black.setStroke()
            if let step, step > 0 {
                let arc = NSBezierPath()
                arc.appendArc(withCenter: c, radius: r, startAngle: 90, endAngle: 90 - CGFloat(step) * 6, clockwise: true)
                arc.lineWidth = line + 0.25
                arc.lineCapStyle = .round
                arc.stroke()
            }
            let arrow = NSBezierPath(), h = side * 0.23, head = side * 0.16
            arrow.move(to: NSPoint(x: c.x, y: c.y + h))
            arrow.line(to: NSPoint(x: c.x, y: c.y - h))
            arrow.move(to: NSPoint(x: c.x - head, y: c.y - h + head))
            arrow.line(to: NSPoint(x: c.x, y: c.y - h))
            arrow.line(to: NSPoint(x: c.x + head, y: c.y - h + head))
            arrow.lineWidth = line
            arrow.lineCapStyle = .round
            arrow.lineJoinStyle = .round
            arrow.stroke()
            return true
        }
        image.isTemplate = true
        if cache.count > 200 { cache.removeAll() }
        cache[key] = image
        return image
    }
}

/// The window's three lights drawn in the sidebar's header and the toolbar in full screen, where the system hides its own
/// until the pointer reaches the top: grey at rest, in colour under the pointer, as Dia has them.
@MainActor
final class FullScreenLights: NSView {
    private static let diameter: CGFloat = 12, pitch: CGFloat = 20
    static let size = NSSize(width: diameter + 2 * pitch, height: 14)
    private var hovering = false { didSet { if hovering != oldValue { needsDisplay = true } } }
    private var pressed: Int?
    var dark = true { didSet { if dark != oldValue { needsDisplay = true } } }
    /// Whether what is behind them is dark, asked each time they are drawn; nil: `dark`.
    var ground: (() -> Bool)?

    init() {
        super.init(frame: NSRect(origin: .zero, size: Self.size))
        setAccessibilityElement(true)
        setAccessibilityRole(.group)
        setAccessibilityLabel("Window controls")
        for name in [NSApplication.didBecomeActiveNotification, NSApplication.didResignActiveNotification] {
            NotificationCenter.default.addObserver(self, selector: #selector(appActiveChanged), name: name, object: nil)
        }
    }

    required init?(coder: NSCoder) { fatalError() }

    @objc private func appActiveChanged() { needsDisplay = true }

    override var mouseDownCanMoveWindow: Bool { false }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    private func circle(_ i: Int) -> NSRect {
        NSRect(x: CGFloat(i) * Self.pitch, y: (bounds.height - Self.diameter) / 2, width: Self.diameter, height: Self.diameter)
    }

    override func draw(_ dirtyRect: NSRect) {
        // Dia's stay in colour in full screen; grey only while another app is in front, as the system's do.
        let colors = [NSColor(srgbRed: 1, green: 0.373, blue: 0.341, alpha: 1), NSColor(srgbRed: 1, green: 0.737, blue: 0.173, alpha: 1),
                      NSColor(srgbRed: 0.157, green: 0.784, blue: 0.251, alpha: 1)]
        let lit = hovering || NSApp.isActive, dark = ground?() ?? dark
        for i in 0..<3 {
            let grey = (dark ? NSColor.white : .black).withAlphaComponent(dark ? 0.22 : 0.16)
            (lit ? colors[i] : grey).setFill()
            let path = NSBezierPath(ovalIn: circle(i))
            path.fill()
            if pressed == i {
                NSColor.black.withAlphaComponent(0.25).setFill()
                path.fill()
            }
            guard hovering, i != 1 else { continue }
            let c = NSPoint(x: circle(i).midX, y: circle(i).midY), mark = NSBezierPath()
            if i == 0 {
                for s: CGFloat in [1, -1] {
                    mark.move(to: NSPoint(x: c.x - 2.7, y: c.y - 2.7 * s))
                    mark.line(to: NSPoint(x: c.x + 2.7, y: c.y + 2.7 * s))
                }
                mark.lineWidth = 1.2
                NSColor.black.withAlphaComponent(0.55).setStroke()
                mark.stroke()
            } else {
                // Two arrowheads pointing at each other: out of full screen.
                for s: CGFloat in [1, -1] {
                    mark.move(to: NSPoint(x: c.x - 0.7 * s, y: c.y + 0.7 * s))
                    mark.line(to: NSPoint(x: c.x - 4 * s, y: c.y + 0.7 * s))
                    mark.line(to: NSPoint(x: c.x - 0.7 * s, y: c.y + 4 * s))
                    mark.close()
                }
                NSColor.black.withAlphaComponent(0.55).setFill()
                mark.fill()
            }
        }
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        trackingAreas.filter { $0.owner === self }.forEach(removeTrackingArea)
        addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect], owner: self))
    }

    override func mouseEntered(with event: NSEvent) { hovering = true }
    override func mouseExited(with event: NSEvent) { hovering = false }

    private func light(at event: NSEvent) -> Int? {
        let p = convert(event.locationInWindow, from: nil)
        return (0..<3).first { circle($0).insetBy(dx: -3, dy: -3).contains(p) }
    }

    override func mouseDown(with event: NSEvent) {
        pressed = light(at: event)
        needsDisplay = true
    }

    override func mouseUp(with event: NSEvent) {
        defer { pressed = nil; needsDisplay = true }
        guard let pressed, light(at: event) == pressed, let window = window?.parent ?? window else { return }
        switch pressed {
        case 0: window.performClose(nil)
        case 2: window.toggleFullScreen(nil)
        default: break
        }
    }
}
