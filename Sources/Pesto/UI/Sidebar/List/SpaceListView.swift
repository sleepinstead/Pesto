import AppKit
import SwiftUI
import UniformTypeIdentifiers

extension NSPasteboard.PasteboardType {
    static let pestoSidebarItem = NSPasteboard.PasteboardType(UTType.pestoSidebarItem.identifier)
    /// A link's text, next to its `.URL` (Chromium and Safari write it).
    static let urlName = NSPasteboard.PasteboardType("public.url-name")
}

/// A space's pinned and Today list, drawn by AppKit like Arc's sidebar (an AppKit list of
/// cells), not SwiftUI. Scrolling moves one clip view; nothing is laid out or diffed per frame.
/// The list reads the store inside an observation scope, rebuilds its flat row models when
/// anything it read changes (once per run loop turn), and hands each row view a new model only
/// when it differs. Hover is one tracking area for the whole list, so scrolling under a resting
/// pointer costs a lookup, not a tracking-area pass over every row.
@MainActor
final class SpaceListView: NSView, NSDraggingSource {
    enum RowKey: Hashable {
        case item(UUID)
        case placeholder
        case divider
        case newTab
    }

    enum Content: Equatable {
        case tab(TabRowModel)
        case folder(FolderRowModel)
        case split(SplitRowModel)
        case placeholder(active: Bool)
        case divider(hasToday: Bool)
        case groupHeader(GroupHeaderRowModel)
        case newTab(active: Bool)
    }

    /// What view a row gets, known without its model (bug-618).
    enum Kind: Equatable { case tab, folder, split, placeholder, divider, groupHeader, newTab }

    struct Row {
        let key: RowKey
        var kind: Kind
        /// The model of a row that isn't a tab, folder or split. Theirs is built when the row gets a view
        /// (`content(of:)`): at 5,000 tabs a list rebuilt every one on each title or favicon a page reported (bug-618).
        var eager: Content?
        var decor = DropDecor()
        /// Item rows: where the item sits, for drops.
        var itemID: UUID?
        var parent: UUID?
        var index = 0
        var depth = 0
        var frame = CGRect.zero
        /// Item rows: what their model needs that the build works out anyway.
        var pinned = false
        var peeked = false
        /// The tab, or one of the split's tabs, is the one shown (selectedRow, activeRowKey).
        var selected = false
        /// A folder: open, shows a peeked tab, and its tab count when closed.
        var expanded = false
        var folderPeeks = false
        var folderTabCount = 0

        init(key: RowKey, content: Content? = nil, kind: Kind? = nil, decor: DropDecor = DropDecor(), itemID: UUID? = nil,
             parent: UUID? = nil, index: Int = 0, depth: Int = 0) {
            self.key = key
            self.eager = content
            self.kind = kind ?? content.map(Self.kind(of:)) ?? .newTab
            self.decor = decor; self.itemID = itemID; self.parent = parent; self.index = index; self.depth = depth
        }

        static func kind(of c: Content) -> Kind {
            switch c {
            case .tab: return .tab
            case .folder: return .folder
            case .split: return .split
            case .placeholder: return .placeholder
            case .divider: return .divider
            case .groupHeader: return .groupHeader
            case .newTab: return .newTab
            }
        }
    }

    let spaceID: UUID
    /// The column's header: the list's menu opens the icon picker on it and renames there.
    weak var header: SpaceHeaderView?
    let store: SidebarStore
    let ui: SidebarUIState
    let actions: SidebarActions
    let favicons: FaviconCache
    private(set) var palette: SpacePalette
    private let scrollView = SidebarListScrollView()
    private let document = SpaceListDocument()
    private(set) var rows: [Row] = []
    /// Rows before the divider (pinned and its placeholder).
    private var pinnedCount = 0
    private var views: [RowKey: SidebarRowView] = [:]
    private var colors = SidebarColors()
    private var pinnedFrame = CGRect.zero
    private var todayFrame = CGRect.zero
    /// Bottom of the last row; the list keeps Arc's ~121 pt of empty space after it.
    private var contentBottom: CGFloat = 0
    private var highlightPinned = false
    private var highlightToday = false
    private var dropLineSpec: SidebarListDrop.Line?
    /// The place the drag was last offered, for its tick (bug-883).
    var reorderHaptics = SidebarReorderHaptics<SidebarListDrop.Target>()
    /// A tab rested on another tab's middle offers a split only after Arc's wait (bug-942).
    var splitHold = SidebarSplitHold()
    private let topHairline = NSView()
    private let bottomHairline = NSView()
    private var hairlineState = (top: false, bottom: false)
    private let pinnedHighlight = CALayer()
    private let todayHighlight = CALayer()
    private let dropLine = CAShapeLayer()
    private let jumpPill = SidebarJumpPill()
    /// The jump button's click is scrolling the open tab in (bug-1747).
    private var jumpScrolling = false
    private let observation = ObservationGate()
    private var synced = false
    /// Changes while hidden or paged offscreen defer rebuilds until this list comes into sight.
    private var stale = false
    private var windowObservers: [NSObjectProtocol] = []
    private(set) var pagerVisible = true

    @discardableResult
    func setPagerVisible(_ visible: Bool) -> Bool {
        pagerVisible = visible
        return visible ? catchUp() : false
    }

    /// True once this list is synced, not stale, and laid out at a non-zero width.
    var isPagerReady: Bool {
        synced && !stale && laidOutWidth > 0 && bounds.width > 0
    }
    private var laidOutWidth: CGFloat = -1
    private weak var hovered: SidebarRowView?
    private weak var tipTarget: (any ArcTooltipTarget)?
    /// While the list scrolls, rows slide under the pointer: no tips until it has rested.
    private var scrolling = false
    private var scrollRest: Task<Void, Never>?
    private var lastRenaming: UUID?
    /// The active row at the last build: a change scrolls the new one into view.
    private var lastActive: RowKey?
    /// A tab made behind the page since the last build, whose row the next build scrolls into view (showOpenedTab).
    private var openedBehind: UUID?
    let autoscroller = DragAutoscroller()
    let edgePager = SidebarEdgePager()
    private static let all = NSHashTable<SpaceListView>.weakObjects()

    /// A swipe slides the lists under a resting pointer: their hover ends until it settles.
    static func endHover(for ui: SidebarUIState) {
        for l in all.allObjects where l.ui === ui { l.hoverAt(nil) }
    }

    /// Settings ▸ Tabs ▸ Tab height or Text size changed (Discussions bug-637): every list lays its rows out
    /// again and draws them afresh, since a row keeps the corner it was made with.
    static func densityChanged() {
        for l in all.allObjects {
            l.views.values.forEach(l.retire)
            l.views = [:]
            l.laidOutWidth = -1
            l.relayoutIfResized()
        }
    }

    static func refreshHover(for ui: SidebarUIState) {
        for l in all.allObjects where l.ui === ui { l.refreshHover() }
    }

    /// The pointer came into the window's sidebar or left it (SidebarUIState.pointerInSidebar): every line above Today in
    /// that window shows or hides ↓ Clear. A Library ▸ Spaces card's line keeps it whatever the pointer does.
    static func sidebarHoverChanged(for ui: SidebarUIState) {
        for l in all.allObjects where l.ui === ui { (l.views[.divider] as? DividerRowView)?.sidebarHoverChanged() }
    }

    /// The shown space's list in the sidebar of `ui`'s window, not a Spaces card's.
    private static func shownList(ui: SidebarUIState) -> SpaceListView? {
        all.allObjects.first { $0.ui === ui && $0.window != nil && $0.showsNewTab && $0.store.showsSpace($0.spaceID, in: $0, window: ui.windowID) }
    }

    /// Arc's Spaces page lists a space's tabs without the New Tab row.
    var showsNewTab = true { didSet { if showsNewTab != oldValue { scheduleSync() } } }

    init(spaceID: UUID, store: SidebarStore, ui: SidebarUIState, actions: SidebarActions, favicons: FaviconCache) {
        self.spaceID = spaceID
        self.store = store
        self.ui = ui
        self.actions = actions
        self.favicons = favicons
        palette = ui.shownPalette(of: store.space(spaceID) ?? store.focusedSpace(window: ui.windowID))
        super.init(frame: .zero)
        wantsLayer = true
        scrollView.drawsBackground = false
        scrollView.contentView.drawsBackground = false
        scrollView.verticalScroller = SidebarScroller()
        scrollView.hasVerticalScroller = true
        scrollView.autohidesScrollers = true
        scrollView.hasHorizontalScroller = false
        scrollView.horizontalScrollElasticity = .none
        scrollView.verticalScrollElasticity = .allowed
        scrollView.automaticallyAdjustsContentInsets = false
        document.list = self
        document.wantsLayer = true
        scrollView.documentView = document
        scrollView.contentView.postsBoundsChangedNotifications = true
        NotificationCenter.default.addObserver(self, selector: #selector(scrolled), name: NSView.boundsDidChangeNotification, object: scrollView.contentView)
        // A legacy scroller narrows the clip view when it appears or goes (rows added, the
        // "Show scroll bars" setting, a mouse plugged in) without the list resizing.
        scrollView.contentView.postsFrameChangedNotifications = true
        NotificationCenter.default.addObserver(self, selector: #selector(relayoutIfResized), name: NSView.frameDidChangeNotification, object: scrollView.contentView)
        addSubview(scrollView)
        for h in [topHairline, bottomHairline] {
            h.wantsLayer = true
            h.alphaValue = 0
            addSubview(h)
        }
        jumpPill.onClick = { [weak self] in self?.scrollToSelected() }
        addSubview(jumpPill)
        for l in [pinnedHighlight, todayHighlight] {
            l.cornerRadius = 10
            l.zPosition = -1
            l.opacity = 0
            document.layer?.addSublayer(l)
        }
        dropLine.fillColor = nil
        dropLine.lineWidth = SidebarListMetrics.dropLineWidth
        dropLine.actions = ["path": NSNull(), "strokeColor": NSNull()]
        dropLine.zPosition = 5
        dropLine.opacity = 0
        document.layer?.addSublayer(dropLine)
        // A link from a page or another app opens as a tab where it is let go (bug-419), and so does a
        // file Chromium shows (an image, a PDF) dragged out of the downloads tray or the Finder.
        document.registerForDraggedTypes([.pestoSidebarItem, .URL, .string, .fileURL])
        autoscroller.anchor = document
        edgePager.anchor = self
        edgePager.onPage = { [weak self] in self?.pageSpace($0) }
        Self.all.add(self)
        sync()
    }

    required init?(coder: NSCoder) { fatalError() }

    override var isFlipped: Bool { true }

    override func layout() {
        super.layout()
        catchUp()
        scrollView.frame = bounds
        topHairline.frame = NSRect(x: 0, y: 0, width: bounds.width, height: 1)
        bottomHairline.frame = NSRect(x: 0, y: bounds.height - 1, width: bounds.width, height: 1)
        relayoutIfResized()
        updateHairlines(animated: false)
        updateJumpPill(animated: false)
    }

    /// A legacy scroller ("Show scroll bars: Always") takes its width from the clip view; the clip
    /// view also rounds itself to pixels, so a fraction of a point less is still no scroller.
    private var legacyScrollerShown: Bool {
        let clip = scrollView.contentView.frame.width
        return clip > 0 && bounds.width - clip > 1
    }

    /// Arc's rows give up 8 pt to a legacy scroller, none to an overlay one.
    private var rowsWidth: CGFloat { legacyScrollerShown ? bounds.width - 8 : bounds.width }

    @objc private func relayoutIfResized() {
        guard rowsWidth != laidOutWidth else { return fitDocumentHeight() }
        laidOutWidth = rowsWidth
        layoutRows()
        placeViews(motion: nil, fresh: [], gone: [])
        materialize()
    }

    /// The list got taller or shorter without a new width (the window resized, the list laid out before the sidebar
    /// had its height): the document follows, or a short list kept a taller sidebar's height, overflowed, and showed
    /// a legacy knob nearly as tall as the sidebar (bug-1319).
    ///
    /// The resize can scroll the list, and a scroll fits again (scrolled()). A fit inside a fit leaves the document to the
    /// outer one: in a 1.0.1 crash report each resize scrolled the list, each scroll resized it again inside the last
    /// one, and Pesto ran out of stack as the sidebar docked back (crash-sidebar-list-fit-recursion).
    private func fitDocumentHeight() {
        guard fitting == 0 else { return }
        fitting += 1
        defer { fitting -= 1 }
        Self.deepestFit = max(Self.deepestFit, fitting)
        let height = documentHeight
        if document.frame.height != height { document.setFrameSize(NSSize(width: document.frame.width, height: height)) }
        showScrollerIfOverflowing()
    }

    /// How many fitDocumentHeight calls are running in this list, the outer one included, and the most the tests
    /// has seen at once.
    private var fitting = 0
    private static var deepestFit = 0

    /// The document's height for the rows as laid out, never shorter than the bottom of what the list shows: a group or
    /// folder that closes near the end leaves the rows above it in place (SidebarListHeight.document).
    private var documentHeight: CGFloat {
        let clip = scrollView.contentView.bounds
        return SidebarListHeight.document(contentBottom: contentBottom, visible: clip.height, shownTop: clip.minY,
                                          current: document.frame.height)
    }

    // MARK: Model

    private var shouldSyncNow: Bool {
        guard pagerVisible, !isHiddenOrHasHiddenAncestor else { return false }
        guard let window else { return !synced }
        return window.isVisible
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        windowObservers.forEach(NotificationCenter.default.removeObserver)
        windowObservers = []
        catchUp()
        guard let window else { return }
        for name in [NSWindow.didChangeOcclusionStateNotification, NSWindow.didDeminiaturizeNotification, NSWindow.didBecomeMainNotification] {
            windowObservers.append(NotificationCenter.default.addObserver(forName: name, object: window, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { _ = self?.catchUp() }
            })
        }
    }

    override func viewDidUnhide() {
        super.viewDidUnhide()
        catchUp()
    }

    @discardableResult
    func catchUp() -> Bool {
        guard stale, shouldSyncNow else { return false }
        stale = false
        sync()
        return true
    }

    private func scheduleSync() {
        guard shouldSyncNow else { stale = true; return }
        observation.schedule { [weak self] in self?.sync() }
    }

    private func sync() {
        guard shouldSyncNow else { stale = true; return }
        stale = false
        let t0 = DispatchTime.now().uptimeNanoseconds
        let built = observation.track({ build() }) { [weak self] in
            guard let self else { return }
            if self.shouldSyncNow {
                self.sync()
            } else {
                self.stale = true
            }
        }
        let t1 = DispatchTime.now().uptimeNanoseconds
        if let built { apply(built) }
        let t2 = DispatchTime.now().uptimeNanoseconds
        Self.stats.add(rows: built?.rows.count ?? 0, build: Double(t1 - t0) / 1e6, apply: Double(t2 - t1) / 1e6, models: Self.modelsBuilt)
        Self.modelsBuilt = 0
    }

    /// For the tests (bug-618): what the list rebuilds cost since the last readout.
    struct BuildStats {
        var count = 0, rows = 0, models = 0
        var build = 0.0, buildMax = 0.0, apply = 0.0, applyMax = 0.0
        mutating func add(rows: Int, build: Double, apply: Double, models: Int) {
            count += 1; self.rows = max(self.rows, rows); self.models = max(self.models, models)
            self.build += build; buildMax = max(buildMax, build); self.apply += apply; applyMax = max(applyMax, apply)
        }
        var line: String {
            guard count > 0 else { return "no rebuilds" }
            return String(format: "%d rebuilds, up to %d rows, up to %d row models a rebuild: build %.2f ms avg (max %.2f), apply %.2f ms avg (max %.2f)",
                          count, rows, models, build / Double(count), buildMax, apply / Double(count), applyMax)
        }
    }
    static var stats = BuildStats()
    /// Tab, folder and split models built since the last rebuild was counted.
    static var modelsBuilt = 0

    private struct Built {
        var rows: [Row]
        var pinnedCount: Int
        var palette: SpacePalette
        var highlightPinned: Bool
        var highlightToday: Bool
        var line: SidebarListDrop.Line?
        /// Builds a tab's, folder's or split's model from what this build read (bug-618).
        var model: @MainActor (Row) -> Content?
        /// ⌃Space's ringed stop (SidebarKeyRing, bug-1387).
        var keyRing: SidebarKeyRing.Stop? = nil
    }

    /// The last build's model maker, for rows that get a view after it (scrolling, `materialize`).
    private var model: @MainActor (Row) -> Content? = { _ in nil }

    /// A row's model: its own, or built now from the store (bug-618).
    private func content(of row: Row) -> Content { row.eager ?? model(row) ?? .newTab(active: false) }

    /// A tab's title as its row shows it. Arc's tidy titles: a known site's page shows a shorter title unless the tab
    /// has a name.
    /// `showsPage`: a renamed pinned tab away from its pinned page shows the page's title (RenamedTabTitle, bug-1560).
    private static func shownTitle(_ item: SidebarItem, showsPage: Bool = false) -> String {
        guard let tab = item.tab, item.title == nil || showsPage else { return item.displayTitle }
        return TidyTitleRules.arc.tidy(item.pageTitle, url: tab.url)
    }

    private func build() -> Built? {
        guard let space = store.space(spaceID) else { return nil }
        let palette = ui.shownPalette(of: space)
        let window = ui.windowID
        let drop = ui.listDrop
        let picks = ui.multiSelection
        let renaming = ui.renamingID
        let focusID = ui.keyboardFocusID
        let keyRing = ui.keyRing
        let capturing = ui.capturingTabIDs
        let shared = ui.sharedTabIDs
        let shareInstead = ui.shareInsteadTabIDs
        let audible = ui.audibleTabIDs
        let awake = ui.awakeTabIDs
        let fadeUnloaded = store.settings.fadeUnloadedPinnedTabs
        let fadeUnloadedToday = store.settings.fadeUnloadedTodayTabs
        let incognito = store.isIncognito(space: spaceID)
        // What the models read, read here so a change still rebuilds the list: the models themselves are built
        // only for rows that get a view, outside this observation (bug-618).
        _ = favicons.images
        _ = store.settings
        let peekBadges = ui.peekBadges
        // The ⌘T bar's New Tab row takes the selection's fill while it is open.
        let placeholder = showsNewTab && ui.newTabPlaceholderActive && store.focusedSpaceID(window: window) == spaceID
        var out: [Row] = []
        // The space's open tab, once: `isSelected` per row looked the window up again for each of 5,000 (bug-618).
        let openTab = store.openTabID(inSpace: spaceID, window: window)
        func decor(_ id: UUID) -> DropDecor {
            guard let drop else { return DropDecor() }
            var d = DropDecor()
            d.nudge = drop.rowAbove == id ? -SidebarListMetrics.nudge : (drop.rowBelow == id ? SidebarListMetrics.nudge : 0)
            d.dimmed = drop.draggedID == id || (picks.count > 1 && picks.contains(drop.draggedID) && picks.contains(id))
            switch drop.target {
            case .into(let t)? where t == id:
                let folder = store.item(id)?.isFolder == true
                d.badge = folder ? .init(symbol: "folder", label: "Move to Folder") : .init(symbol: "rectangle.split.3x1", label: "Add to Split")
            case .split(let t, let leading)? where t == id:
                d.combine = .split(leading: leading)
                d.combineDragged = drop.draggedID
            default: break
            }
            return d
        }

        // Arc keeps the open tab of a closed folder in sight, one level in (FolderPeek). With every loaded tab of a big
        // folder in sight (bug-1031), each parent's children are indexed once (SidebarChildOrder), not searched per row.
        var peekIndexes: [UUID: [UUID: Int]] = [:]
        func peekIndex(of t: SidebarItem) -> Int {
            guard let p = t.parentID else { return 0 }
            if peekIndexes[p] == nil { peekIndexes[p] = SidebarChildOrder.indexes(store.item(p)?.children ?? []) }
            return peekIndexes[p]?[t.id] ?? 0
        }
        func addPeeked(_ tabs: [SidebarItem], under folder: UUID, depth: Int, pinned: Bool) {
            for t in tabs {
                let index = peekIndex(of: t)
                add(t, depth: depth, pinned: pinned, parent: t.parentID ?? folder, index: index, peeked: true)
            }
        }

        func add(_ item: SidebarItem, depth: Int, pinned: Bool, parent: UUID, index: Int, peeked: Bool = false) {
            var row = Row(key: .item(item.id), kind: .newTab, decor: decor(item.id), itemID: item.id, parent: parent, index: index, depth: depth)
            if item.isTabGroup {
                // Arc lists a group's tabs under its header without an indent and always open.
                row.eager = .groupHeader(GroupHeaderRowModel(id: item.id, title: item.title ?? "Untitled"))
                row.kind = .groupHeader
                out.append(row)
                for (index, c) in SidebarChildOrder.listed(item.children, lookup: store.item) {
                    add(c, depth: depth, pinned: pinned, parent: item.id, index: index)
                }
            } else if item.isFolder {
                let expanded = store.isExpanded(item.id, window: ui.windowID)
                let peeked = expanded ? [] : store.peekedTabs(in: item.id, window: ui.windowID)
                row.kind = .folder
                row.pinned = pinned
                row.expanded = expanded
                row.folderPeeks = !peeked.isEmpty
                row.folderTabCount = expanded ? 0 : store.tabCount(under: item.id)
                out.append(row)
                guard expanded else { return addPeeked(peeked, under: item.id, depth: depth + 1, pinned: pinned) }
                for (index, c) in SidebarChildOrder.listed(item.children, lookup: store.item) {
                    add(c, depth: depth + 1, pinned: pinned, parent: item.id, index: index)
                }
            } else if item.tab != nil {
                row.kind = .tab
                row.pinned = pinned
                row.peeked = peeked
                row.selected = item.id == openTab
                out.append(row)
            } else if item.isSplit {
                row.kind = .split
                row.pinned = pinned
                // Its tabs are read here, so a change to one rebuilds the list.
                row.selected = store.children(of: item.id).contains { $0.isTab && $0.id == openTab }
                out.append(row)
            }
        }

        // The models, built only for the rows that get a view (bug-618): the same models the build made for every row.
        let model: @MainActor (Row) -> Content? = { [weak self] row in
            guard let self, let id = row.itemID, let item = self.store.item(id) else { return nil }
            Self.modelsBuilt += 1
            let store = self.store
            @MainActor func icon(_ key: String?) -> (NSImage?, Bool) {
                guard let img = self.favicons.image(forKey: key) else { return (nil, false) }
                return (img, self.favicons.glyphIsDark(forKey: key) == palette.isDark)
            }
            switch row.kind {
            case .folder:
                let glyph = palette.folderColors(item.folderIcon)
                return .folder(FolderRowModel(
                    id: item.id, depth: row.depth, title: item.title ?? "Folder",
                    renameText: item.title ?? "",
                    editing: renaming == item.id, expanded: row.expanded, peeked: row.folderPeeks,
                    linkGroup: item.isLinkGroup,
                    tint: NSColor(glyph.tint), fill: NSColor(glyph.fill), back: NSColor(glyph.back),
                    tabCount: row.folderTabCount,
                    symbol: item.drawnFolderIconPick, picked: picks.contains(item.id),
                    fade: fadeUnloaded || fadeUnloadedToday
                        ? UnloadedTabFade.folderOpacity(fadePinned: fadeUnloaded, fadeToday: fadeUnloadedToday, pinned: row.pinned,
                                                        tabs: store.tabs(under: item.id).map { (awake: awake.contains($0.id), selected: $0.id == openTab) })
                        : 1))
            case .tab:
                guard let tab = item.tab else { return nil }
                let selected = row.selected, pinned = row.pinned
                let pickLook = SidebarRowPicks.look(picked: picks.contains(item.id), open: selected && !placeholder, picking: !picks.isEmpty)
                let navigatedAway = pinned && tab.url != tab.savedURL && !tab.savedURL.isEmpty
                // An easel's row has an easel glyph, not a favicon (Arc's EaselCellView).
                let native = NativeAddress.isNative(tab.url) && tab.customIconKey == nil
                let (img, flip) = native ? (Self.nativeGlyph(tab.url), false) : icon(tab.iconKey)
                if !native, !self.favicons.hasOwnImage(forKey: tab.iconKey) {
                    // A tab that never loaded here, or shows only its host's icon (bug-909): its site's icon, the rows on screen before those near it
                    // and those of spaces paged out of view.
                    let shown = store.showsSpace(self.spaceID, in: self, window: window)
                    let visible = shown && self.placed(row).intersects(self.scrollView.contentView.bounds)
                    SiteIconLoader.shared.want(.init(url: tab.url, iconKey: tab.iconKey, visible: visible, incognito: incognito,
                                                     open: shown && selected || store.hasPage(item.id)),
                                               into: self.favicons)
                }
                let (homeImg, homeFlip) = navigatedAway ? icon(tab.customIconKey ?? FaviconKey.sectionKey(for: tab.savedURL)) : (img, flip)
                let developerMode = store.settings.isDeveloperMode(url: tab.url)
                // Tidy Tab Titles' rename: "Double-click to rename" under the new name for a few seconds.
                let subtitle = tab.sidebarSubtitle(developerMode: developerMode)
                let title = Self.shownTitle(item, showsPage: RenamedTabTitle.showsPage(
                    enabled: store.settings.renamedPinnedTabsShowPage, renamed: item.title != nil, pinned: pinned, navigatedAway: navigatedAway))
                let mark = HomePage.rowShowsMark(opens: store.settings.newTabOpens, emptyTab: item.isEmptyTab, customIcon: tab.customIconKey != nil) ? HomeRowMark.image : nil
                return .tab(TabRowModel(
                    id: item.id, depth: row.depth, pinned: pinned, title: title, customTitle: item.title != nil,
                    renameText: item.title ?? title, subtitle: subtitle,
                    icon: img, flipIcon: flip, mark: mark,
                    editing: renaming == item.id, selected: selected,
                    highlighted: pickLook == .open, picked: pickLook == .picked,
                    capturing: capturing.contains(item.id), shared: shared.contains(item.id),
                    canShareInstead: shareInstead.contains(item.id),
                    audible: audible.contains(item.id), muted: store.settings.isMuted(tab), unread: item.isUnread,
                    navigatedAway: navigatedAway,
                    focusRing: focusID == item.id, developerMode: developerMode, peeked: row.peeked,
                    homeIcon: homeImg, homeFlipIcon: homeFlip,
                    peekIcon: peekBadges[item.id].flatMap { icon($0.iconKey).0 },
                    fade: UnloadedTabFade.opacity(fadePinned: fadeUnloaded, fadeToday: fadeUnloadedToday, pinned: pinned,
                                                  awake: awake.contains(item.id), selected: selected),
                    containerColor: store.container(ofItem: item.id)?.color.hex))
            case .split:
                let children = store.children(of: item.id).filter(\.isTab)
                let cells = children.map { c -> SplitRowModel.Cell in
                    let (img, flip) = icon(c.tab?.iconKey)
                    let title = c.title == nil ? c.tab.map { TidyTitleRules.arc.tidy(c.displayTitle, url: $0.url) } ?? c.displayTitle : c.displayTitle
                    return .init(id: c.id, title: title, icon: img, flipIcon: flip, isEmpty: c.isEmptyTab)
                }
                let title = SplitStrip.title(name: item.title, panes: cells.map { .init(title: $0.title, isEmpty: $0.isEmpty) })
                let selected = row.selected
                return .split(SplitRowModel(
                    id: item.id, depth: row.depth, today: !row.pinned,
                    title: title, renameText: title, editing: renaming == item.id,
                    selected: selected, highlighted: selected && !placeholder,
                    focusRing: focusID.map { f in children.contains { $0.id == f } } ?? false,
                    cells: cells,
                    icon: item.split.flatMap { SpaceMenuIcon.image(emoji: $0.emoji ?? "", symbol: $0.symbol) }))
            default:
                return nil
            }
        }

        // A Blank Window's sidebar is its tabs only: no pinned section, no line (Arc, bug-220).
        let blank = store.isBlank(space: spaceID)
        let pinnedKids = blank ? [] : store.item(space.pinnedContainerID)?.children ?? []
        let pinnedItems = blank ? [] : store.listedPinnedItems(in: space, window: window)
        // Each child's stored index in one pass, not a firstIndex(of:) per row (bug-618).
        let pinnedIndex = SidebarChildOrder.indexes(pinnedKids)
        for item in pinnedItems {
            add(item, depth: 0, pinned: true, parent: space.pinnedContainerID, index: pinnedIndex[item.id] ?? 0)
        }
        let section = dropSection(drop)
        // With nothing pinned the list takes no room; a drag opens a real target. Not when
        // collapsed: the placeholder would claim an empty list and open under the pointer,
        // taking drops meant for the top of Today.
        if pinnedKids.isEmpty && drop != nil && !blank {
            out.append(Row(key: .placeholder, content: .placeholder(active: section == .pinned)))
        }
        let pinnedCount = out.count
        let todayKids = store.item(space.todayContainerID)?.children ?? []
        out.reserveCapacity(out.count + todayKids.count + 4)
        out.append(Row(key: .divider, content: .divider(hasToday: !todayKids.isEmpty && !blank)))
        let newTab = Content.newTab(active: placeholder)
        let atTop = store.settings.newTabButtonAtTop
        if atTop && showsNewTab { out.append(Row(key: .newTab, content: newTab)) }
        for (index, item) in SidebarChildOrder.listed(todayKids, lookup: store.item) {
            add(item, depth: 0, pinned: false, parent: space.todayContainerID, index: index)
        }
        if !atTop && showsNewTab { out.append(Row(key: .newTab, content: newTab)) }
        return Built(rows: out, pinnedCount: pinnedCount, palette: palette,
                     highlightPinned: section == .pinned && !pinnedItems.isEmpty, highlightToday: section == .today,
                     line: drop?.line, model: model, keyRing: keyRing)
    }

    /// An easel's glyph, where its row would show a favicon (Arc's EaselCellView): one image for every row.
    static let noteGlyph = NSImage(systemSymbolName: "note.text", accessibilityDescription: "Note")
    static func nativeGlyph(_ url: String) -> NSImage? { Note.id(fromURL: url) != nil ? noteGlyph : easelGlyph }
    static let easelGlyph = NSImage(systemSymbolName: "pencil.and.scribble", accessibilityDescription: "Easel")

    /// Which list a drop lands in, when that pins or unpins the dragged item; that list
    /// lights up while the drag hovers.
    private func dropSection(_ drop: SidebarListDrop?) -> SidebarSection? {
        guard let drop, let target = drop.target else { return nil }
        let lands: SidebarSection
        switch target {
        case .insert(let parent, _): lands = isPinnedList(parent) ? .pinned : .today
        case .into(let id): lands = isPinnedList(id) ? .pinned : .today
        case .split: lands = .today
        }
        return lands == (isPinnedList(drop.draggedID) ? .pinned : .today) ? nil : lands
    }

    private func isPinnedList(_ id: UUID) -> Bool {
        if case .pinned? = store.rootContainer(of: id) { return true }
        return false
    }

    private func apply(_ b: Built) {
        let wasSynced = synced
        palette = b.palette
        (scrollView.verticalScroller as? SidebarScroller)?.isDarkTheme = b.palette.isDark
        let newColors = SidebarColors(b.palette)
        let recolor = newColors != colors
        colors = newColors
        // Only rows near the screen have views, so only theirs are compared, decorated and placed (bug-618).
        let previousRows = rows[nearRows.clamped(to: rows.indices)]
        let oldRows = Dictionary(previousRows.map { row in
            (row.key, (frame: row.frame, folderExpanded: row.kind == .folder ? row.expanded : nil))
        }, uniquingKeysWith: { first, _ in first })
        rows = b.rows
        model = b.model
        pinnedCount = b.pinnedCount
        highlightPinned = b.highlightPinned
        highlightToday = b.highlightToday
        dropLineSpec = b.line
        keyRing = b.keyRing
        layoutRows()
        var fresh: [SidebarRowView] = []
        var keep = Set<RowKey>()
        let range = wantedRange()
        let near = rowIndices(near: range)
        nearRows = near
        let toggledFolders = rows[near].filter { row in
            guard row.kind == .folder, let old = oldRows[row.key]?.folderExpanded else { return false }
            return row.expanded != old
        }
        let folderExpanded = toggledFolders.first?.expanded
        let motion = wasSynced && window != nil && ui.spaceSwipe == 0 ? SidebarListMetrics.motion(folderExpanded: folderExpanded) : nil
        for row in rows[near] where Self.inRange(placed(row), range) {
            keep.insert(row.key)
            var view = views[row.key]
            if let v = view, !Self.fits(v, row.kind) {
                retire(v)
                view = nil
            }
            if view == nil {
                // One that is still on its way out comes back from what shows of it.
                let back = leaving[row.key].flatMap { Self.fits($0, row.kind) ? $0 : nil }
                let v = back ?? makeView(row)
                leaving[row.key] = nil
                v.isLeaving = false
                v.isHovered = false
                v.layer?.mask = nil
                views[row.key] = v
                if back == nil { document.addSubview(v) } else { v.setColors(colors) }
                fresh.append(v)
                view = v
            }
            guard let view else { continue }
            if recolor { view.setColors(colors) }
            configure(view, content(of: row), folderMotion: ReduceMotion.isOn ? nil : motion)
            view.setKeyRing(keyRing != nil && Self.keyRingStop(row) == keyRing)
        }
        let closing = FolderDrawer.contents(of: Set(toggledFolders.lazy.filter { !$0.expanded }.map(\.key)), in: previousRows.map { ($0.key, $0.depth) })
        let opening = FolderDrawer.contents(of: Set(toggledFolders.lazy.filter(\.expanded).map(\.key)), in: rows[near].map { ($0.key, $0.depth) })
        let closingChildren = Set(closing.flatMap(\.rows))
        var gone: [SidebarRowView] = []
        for (k, v) in views where !keep.contains(k) {
            views[k] = nil
            // Nothing slides over them with Reduce Motion.
            if closingChildren.contains(k), motion == nil || ReduceMotion.isOn {
                retire(v)
                continue
            }
            v.isLeaving = true
            leaving[k]?.removeFromSuperview()
            leaving[k] = v
            // A row closed from its own ✕ never gets a press (the button takes it), and its view fades out instead of
            // being retired: its card goes now, not when the pointer next clicks elsewhere.
            TabHoverCardController.shared.cancel(v)
            gone.append(v)
        }
        let goneViews = Dictionary(gone.map { ($0.key, $0) }, uniquingKeysWith: { first, _ in first })
        let moved = rows[near].contains { row in oldRows[row.key].map { $0.frame != row.frame } ?? false }
        let layoutMotion = !fresh.isEmpty || !gone.isEmpty || moved ? motion : nil
        for row in rows[near] { views[row.key]?.applyDecor(row.decor, animated: synced) }
        placeViews(motion: layoutMotion, way: folderExpanded == nil ? .spring(.row) : nil, fresh: fresh, gone: gone)
        for drawer in closing + opening {
            guard let under = drawer.under.flatMap({ views[$0] }) else { continue }
            for key in drawer.rows { if let v = views[key] ?? goneViews[key] { Glide.curtain(v, above: under) } }
        }
        materializedAt = scrollView.contentView.bounds.minY
        updateDropChrome()
        synced = true
        if let h = hovered, h.superview == nil || gone.contains(h) { hovered = nil }
        refreshHover()
        TabHoverCardController.shared.refresh(in: self)
        scrollToRenaming()
        if wasSynced { revealActiveRow() } else { lastActive = activeRowKey() }
        updateJumpPill(animated: synced)
    }

    private static func fits(_ v: SidebarRowView, _ k: Kind) -> Bool {
        switch k {
        case .tab: return v is TabRowView
        case .folder: return v is FolderRowView
        case .split: return v is SplitRowView
        case .placeholder: return v is PinPlaceholderRowView
        case .divider: return v is DividerRowView
        case .groupHeader: return v is GroupHeaderRowView
        case .newTab: return v is NewTabRowView
        }
    }

    private func makeView(_ row: Row) -> SidebarRowView {
        switch row.kind {
        case .tab: return TabRowView(key: row.key, list: self, colors: colors)
        case .folder: return FolderRowView(key: row.key, list: self, colors: colors)
        case .split: return SplitRowView(key: row.key, list: self, colors: colors)
        case .placeholder: return PinPlaceholderRowView(key: row.key, list: self, colors: colors)
        case .divider: return DividerRowView(key: row.key, list: self, colors: colors)
        case .groupHeader: return GroupHeaderRowView(key: row.key, list: self, colors: colors)
        case .newTab: return NewTabRowView(key: row.key, list: self, colors: colors)
        }
    }

    /// ⌃Space's ringed stop as of the last apply (SidebarKeyRing, bug-1387).
    private var keyRing: SidebarKeyRing.Stop?

    /// The stop a row is for the ring: a tab, split or folder, and Today's New Tab row; nil for the rest.
    static func keyRingStop(_ row: Row) -> SidebarKeyRing.Stop? {
        switch (row.key, row.kind) {
        case (.item(let id), .tab), (.item(let id), .split), (.item(let id), .folder), (.item(let id), .groupHeader): return .item(id)
        case (.newTab, _): return .newTab
        default: return nil
        }
    }

    private func configure(_ v: SidebarRowView, _ c: Content, folderMotion: SidebarRowMotion? = nil) {
        switch c {
        case .tab(let m): (v as? TabRowView)?.apply(m)
        case .folder(let m): (v as? FolderRowView)?.apply(m, motion: folderMotion)
        case .split(let m): (v as? SplitRowView)?.apply(m)
        case .placeholder(let active): (v as? PinPlaceholderRowView)?.apply(active: active)
        case .divider(let hasToday): (v as? DividerRowView)?.apply(hasToday: hasToday)
        case .groupHeader(let m): (v as? GroupHeaderRowView)?.apply(m)
        case .newTab(let active): (v as? NewTabRowView)?.apply(active: active)
        }
    }

    // MARK: Rows near the screen

    /// Rows get views only within a screen or so of what shows, like NSTableView's cells: on
    /// every frame of a scroll AppKit walks every view in the list to update tracking areas.
    private var materializedAt: CGFloat = 0

    private func wantedRange() -> (CGFloat, CGFloat) {
        let clip = scrollView.contentView.bounds
        let margin = max(400, clip.height)
        return (clip.minY - margin, clip.maxY + margin)
    }

    private static func inRange(_ f: CGRect, _ r: (CGFloat, CGFloat)) -> Bool { f.maxY >= r.0 && f.minY <= r.1 }

    private func materialize() {
        materializedAt = scrollView.contentView.bounds.minY
        let range = wantedRange()
        let near = rowIndices(near: range)
        nearRows = near
        var inside = Set<RowKey>()
        for row in rows[near] where Self.inRange(placed(row), range) {
            inside.insert(row.key)
            guard views[row.key] == nil else { continue }
            let v = makeView(row)
            views[row.key] = v
            document.addSubview(v)
            configure(v, content(of: row))
            v.setKeyRing(keyRing != nil && Self.keyRingStop(row) == keyRing)
            v.applyDecor(row.decor, animated: false)
            v.frame = placed(row)
        }
        for (k, v) in views where !inside.contains(k) {
            views[k] = nil
            retire(v)
        }
    }

    /// The rows the last apply or scroll put views on, or could have: near the screen.
    private var nearRows: Range<Int> = 0..<0

    /// The rows whose frames reach into `range`, give or take a drop's nudge. Frames grow down the list
    /// (layoutRows), so the first and last are found by bisection, not by walking 5,000 rows (bug-618).
    private func rowIndices(near range: (CGFloat, CGFloat)) -> Range<Int> {
        let slack = abs(SidebarListMetrics.nudge) + 1
        func first(_ past: (Row) -> Bool) -> Int {
            var lo = 0, hi = rows.count
            while lo < hi {
                let mid = (lo + hi) / 2
                if past(rows[mid]) { hi = mid } else { lo = mid + 1 }
            }
            return lo
        }
        let lo = first { $0.frame.maxY >= range.0 - slack }
        let hi = first { $0.frame.minY > range.1 + slack }
        return lo..<max(lo, hi)
    }

    private func retire(_ v: SidebarRowView) {
        if hovered === v { hovered = nil }
        TabHoverCardController.shared.cancel(v)
        v.removeFromSuperview()
    }

    func depth(of key: RowKey) -> Int { rows.first { $0.key == key }?.depth ?? 0 }

    // MARK: Layout

    /// SpaceSectionView's stacks: 3 pt on top, pinned rows, the 18 pt divider, then Today; rows
    /// 1 pt apart and 10 pt in from the sides. Arc 1.171 (31 Oct): every pinned row takes 41 pt,
    /// the first one too, so the first sits 1 pt lower than Today's; nothing pinned takes none.
    /// With Today empty the divider takes no room either: Arc 1.171 (2 Nov) puts New Tab one
    /// pinned row (41 pt) under the last pinned tab, and Pesto's line left an 18 pt gap there
    /// (reported, 2 Nov 2026, with the pinned tabs collapsed).
    private func layoutRows() {
        let width = rowsWidth
        let inner = max(0, width - 2 * PestoMetrics.rowInset)
        var y: CGFloat = 3
        let pinnedTop = y
        var afterLine = false
        for i in 0..<rows.count {
            let isDivider = rows[i].key == .divider
            if i == pinnedCount {
                pinnedFrame = NSRect(x: PestoMetrics.rowInset, y: pinnedTop, width: inner, height: y - pinnedTop)
            }
            if isDivider {
                if case .divider(true)? = rows[i].eager { afterLine = true } else { afterLine = false }
                let h: CGFloat = afterLine ? 18 : 0
                rows[i].frame = NSRect(x: 0, y: y, width: width, height: h)
                y += h
                continue
            }
            if !(afterLine && i == pinnedCount + 1) { y += PestoMetrics.rowSpacing }
            let h = PestoMetrics.rowHeight
            rows[i].frame = NSRect(x: PestoMetrics.rowInset, y: y, width: inner, height: h)
            y += h
        }
        let todayTop = rows.indices.contains(pinnedCount) ? rows[pinnedCount].frame.maxY : y
        todayFrame = NSRect(x: PestoMetrics.rowInset, y: todayTop, width: inner, height: max(0, y - todayTop))
        contentBottom = y
        let height = documentHeight
        let docWidth = legacyScrollerShown ? scrollView.contentView.frame.width : width
        if document.frame.size != NSSize(width: docWidth, height: height) {
            document.frame = NSRect(x: 0, y: 0, width: docWidth, height: height)
        }
        showScrollerIfOverflowing()
    }

    /// Arc's list has a scroller only while its rows overflow (bug-48). AppKit's autohiding kept a legacy one for a
    /// document exactly as tall as the list, or half a point taller once the clip view rounded itself to pixels: a
    /// list of one tab showed a knob as tall as the sidebar (bug-1319). The list decides from its rows instead.
    private func showScrollerIfOverflowing() {
        let overflows = SidebarListHeight.overflows(contentBottom: contentBottom, visible: scrollView.contentView.bounds.height)
        if scrollView.hasVerticalScroller != overflows { scrollView.hasVerticalScroller = overflows }
    }

    private func placed(_ row: Row) -> NSRect { row.frame.offsetBy(dx: 0, dy: row.decor.nudge) }

    /// `way`: how the rows travel, else as `motion` says, a folder's own.
    private func placeViews(motion: SidebarRowMotion?, way: Glide.Way? = nil, fresh: [SidebarRowView], gone: [SidebarRowView]) {
        let near = nearRows.clamped(to: rows.indices)
        guard let motion else {
            for row in rows[near] { views[row.key]?.frame = placed(row) }
            gone.forEach(left)
            return
        }
        let freshSet = Set(fresh.map(ObjectIdentifier.init))
        for row in rows[near] {
            guard let v = views[row.key], freshSet.contains(ObjectIdentifier(v)) else { continue }
            // They fade in place, a folder's from behind the row that slides off them.
            v.frame = placed(row)
            Glide.fadeIn(v, motion.duration, motion.timing)
        }
        let way = way ?? .curve(motion.duration, motion.timing)
        for row in rows[near] { if let v = views[row.key] { Glide.move(v, to: placed(row), way) } }
        for v in gone { Glide.fadeOut(v, motion.duration, motion.timing) { [weak self] in if v.isLeaving { self?.left(v) } } }
    }

    /// The rows on their way out, which come back as they are when they are wanted again.
    private var leaving: [RowKey: SidebarRowView] = [:]

    private func left(_ v: SidebarRowView) {
        if leaving[v.key] === v { leaving[v.key] = nil }
        v.removeFromSuperview()
    }

    private func updateDropChrome() {
        let fill = colors.hoverFill.cgColor
        CATransaction.begin()
        CATransaction.setAnimationDuration(ReduceMotion.time(0.2))
        pinnedHighlight.backgroundColor = fill
        todayHighlight.backgroundColor = fill
        pinnedHighlight.frame = pinnedFrame.insetBy(dx: -2, dy: 0)
        todayHighlight.frame = todayFrame.insetBy(dx: -2, dy: 0)
        pinnedHighlight.opacity = highlightPinned ? 1 : 0
        todayHighlight.opacity = highlightToday ? 1 : 0
        if let line = dropLineSpec {
            dropLine.strokeColor = colors.textPrimary.withAlphaComponent(SidebarListMetrics.dropLineAlpha).cgColor
            let ring = SidebarListMetrics.dropRing
            let frame = NSRect(x: line.minX, y: line.y - ring / 2, width: max(ring, line.maxX - line.minX), height: ring)
            if dropLine.opacity == 0 {
                CATransaction.setDisableActions(true)
                dropLine.frame = frame
                CATransaction.setDisableActions(false)
            } else {
                dropLine.frame = frame
            }
            dropLine.path = Self.dropLinePath(width: frame.width)
            dropLine.opacity = 1
        } else {
            dropLine.opacity = 0
        }
        CATransaction.commit()
    }

    /// Arc's insertion line is AppKit's between-rows drop indicator: a hollow ring where the row's
    /// content starts, then the line (Arc 1.172.1, 2x capture, 13 Nov 2026, measured by Hritish
    /// Mahajan in bug-422). Tab drags and link drops (bug-419) share it.
    private static func dropLinePath(width: CGFloat) -> CGPath {
        let ring = SidebarListMetrics.dropRing, stroke = SidebarListMetrics.dropLineWidth
        let p = CGMutablePath()
        p.addEllipse(in: CGRect(x: stroke / 2, y: stroke / 2, width: ring - stroke, height: ring - stroke))
        p.move(to: CGPoint(x: ring, y: ring / 2))
        p.addLine(to: CGPoint(x: width, y: ring / 2))
        return p
    }

    // MARK: Scrolling

    @objc private func scrolled() {
        // The room that kept the rows in place when rows left near the end (documentHeight) goes as the list scrolls up.
        fitDocumentHeight()
        if abs(scrollView.contentView.bounds.minY - materializedAt) > 120 { materialize() }
        if !scrolling {
            scrolling = true
            if let t = tipTarget { ArcTooltipController.shared.mouseExited(t) }
            tipTarget = nil
            ArcTooltipController.shared.paused = true
        }
        TabHoverCardController.shared.dismiss(in: self)
        scrollRest?.cancel()
        scrollRest = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .milliseconds(200))
            guard !Task.isCancelled else { return }
            ArcTooltipController.shared.paused = false
            self?.scrolling = false
            self?.refreshHover()
            // The row the pointer rests on now gets its card, as it would had the pointer moved onto it.
            self?.tabHoverCard(self?.hovered)
        }
        updateHairlines(animated: true)
        updateJumpPill(animated: true)
        refreshHover()
    }

    // MARK: Jump to the open tab (Arc's disc, bug-1747)

    /// The selected tab's row (a split row when the tab is in one) and the item IDs whose
    /// favicons stand for it. A tab in a closed folder has no row: the folder stands in for it.
    private func selectedRow() -> (row: Row, tabs: [UUID])? {
        for row in rows where row.selected {
            guard let id = row.itemID else { continue }
            if row.kind == .tab { return (row, [id]) }
            if row.kind == .split { return (row, store.children(of: id).filter(\.isTab).map(\.id)) }
        }
        guard let id = store.selectedTabID(in: spaceID, window: ui.windowID) else { return nil }
        var parent = store.item(id)?.parentID
        while let p = parent {
            if let row = rows.first(where: { $0.key == .item(p) }) { return (row, [id]) }
            parent = store.item(p)?.parentID
        }
        return nil
    }

    /// The button shows while the selected row is wholly past an edge of the visible list, at that edge, and not
    /// while its own click scrolls the tab in (Arc's disc goes at once).
    private func updateJumpPill(animated: Bool) {
        let visible = scrollView.contentView.bounds
        var edge: SidebarJumpPill.Edge?
        var tabs: [UUID] = []
        if !jumpScrolling, let (row, ids) = selectedRow(), visible.height > 0 {
            let f = placed(row)
            if f.maxY <= visible.minY { edge = .top } else if f.minY >= visible.maxY { edge = .bottom }
            tabs = ids
        }
        // Its tip is the open tab's title (a split's first tab's).
        let title = tabs.first.flatMap { store.item($0).map(\.displayTitle) }
        jumpPill.show(edge: edge, title: title, animated: animated && window != nil)
        guard let edge else { return }
        let size = SidebarJumpPill.size
        let y = edge == .top ? SidebarJumpPill.inset : bounds.height - SidebarJumpPill.inset - size.height
        let frame = NSRect(x: ((bounds.width - size.width) / 2).rounded(), y: y, width: size.width, height: size.height)
        if jumpPill.frame != frame { jumpPill.frame = frame }
    }

    static func jumpToFolder(_ id: UUID, for ui: SidebarUIState, space: UUID) {
        for list in all.allObjects where list.ui === ui && list.spaceID == space {
            if let row = list.rows.first(where: { $0.key == .item(id) }) { list.scrollTo(row) }
        }
    }

    /// Testing: the jump pill's click on the focused space's list.
    /// ⌃Space's stops in the space's list, top to bottom, nil for rows the ring passes over (SidebarKeyRing, bug-1387).
    static func keyRingRows(ui: SidebarUIState, space: UUID) -> [SidebarKeyRing.Stop?] {
        keyRingList(ui: ui, space: space)?.rows.map(keyRingStop) ?? []
    }

    /// The ringed row scrolled into sight, the least that shows it whole, at once as Arc's moves.
    static func showKeyRing(_ stop: SidebarKeyRing.Stop, ui: SidebarUIState, space: UUID) {
        guard let l = keyRingList(ui: ui, space: space), let row = l.rows.first(where: { keyRingStop($0) == stop }) else { return }
        let clip = l.scrollView.contentView
        let shown = clip.bounds, f = l.placed(row)
        let y: CGFloat
        if f.minY < shown.minY { y = f.minY } else if f.maxY > shown.maxY { y = f.maxY - shown.height } else { return }
        clip.setBoundsOrigin(NSPoint(x: 0, y: min(max(0, y), max(0, l.document.frame.height - shown.height))))
        l.scrollView.reflectScrolledClipView(clip)
    }

    private static func keyRingList(ui: SidebarUIState, space: UUID) -> SpaceListView? {
        all.allObjects.first { $0.ui === ui && $0.spaceID == space && $0.window != nil && $0.showsNewTab }
    }

    static func jumpToSelected(for ui: SidebarUIState, space: UUID) {
        for l in all.allObjects where l.ui === ui && l.spaceID == space { l.scrollToSelected() }
    }

    /// Arc's Change Icon… on a split (bug-600): the Emoji / Icon picker under the row's icon.
    func showSplitIconPicker(_ id: UUID) {
        guard let row = views[.item(id)] as? SplitRowView, let split = store.item(id)?.split,
              let content = row.window?.contentView else { return }
        weak var popover: ListPopover?
        let store = self.store
        let set: (SpaceIcon) -> Void = { icon in
            store.setSplitIcon(id, icon)
            popover?.dismiss()
        }
        let picker = SpaceIconPicker(current: split.emoji ?? "", currentSymbol: split.symbol, showsImage: false,
                                     onPick: { set(.emoji($0)) }, onPickSymbol: { set(.symbol($0)) }, onRemove: { set(.none) })
        popover = IconPickerPanel.show(picker, relativeTo: row.convert(row.iconRect, to: content), of: content)
    }

    /// Change Icon… on a tab's row (bug-640): the picker under the row's icon.
    func showTabIconPicker(_ id: UUID) {
        guard let row = views[.item(id)] else { return }
        let rect = NSRect(x: PestoMetrics.rowLeading, y: 0, width: PestoMetrics.favicon, height: row.bounds.height)
        TabIconPicker.show(for: id, store: store, favicons: favicons, anchor: row, rect: rect)
    }

    /// Change Icon… on a folder: Arc's folder picker with the search.
    func showFolderIconPicker(_ id: UUID) {
        guard let row = views[.item(id)] as? FolderRowView, let item = store.item(id) else { return }
        FolderIconPicker.show(current: item.folderIconPick, anchor: row, rect: row.iconRect) { [store] pick in
            store.setFolderIconPick(pick, for: id)
        }
    }

    /// Scrolls the selected tab to the middle of the list (as far as the list allows).
    private func scrollToSelected() {
        guard let (row, _) = selectedRow() else { return }
        // Arc's jump scrolls in 0.2 s (bug-1747), with the button gone until the scroll ends.
        jumpScrolling = true
        scrollTo(row, duration: SidebarJumpButton.scrollDuration) { [weak self] in
            self?.jumpScrolling = false
            self?.updateJumpPill(animated: true)
        }
    }

    private func scrollTo(_ row: Row, duration: TimeInterval = 0.45, done: (() -> Void)? = nil) {
        let clip = scrollView.contentView
        let visible = clip.bounds
        let f = placed(row)
        let y = min(max(0, f.midY - visible.height / 2), max(0, document.frame.height - visible.height))
        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = ReduceMotion.time(duration)
            ctx.timingFunction = CAMediaTimingFunction(controlPoints: 0.3, 0, 0.2, 1)
            clip.animator().setBoundsOrigin(NSPoint(x: 0, y: y))
        } completionHandler: { [weak self] in
            MainActor.assumeIsolated {
                self?.scrollView.reflectScrolledClipView(clip)
                done?()
            }
        }
    }

    /// Arc 1.170 draws a full-width 1 pt hairline (~5% black over the light theme) at an edge of
    /// the list only while rows are hidden past it, fading over ~0.25 s.
    private func updateHairlines(animated: Bool) {
        let clip = scrollView.contentView.bounds
        let state = (top: clip.minY > 0.5, bottom: contentBottom - clip.minY > clip.height + 0.5)
        let color = (colors.isDark ? NSColor.white.withAlphaComponent(0.07) : NSColor.black.withAlphaComponent(0.05)).cgColor
        topHairline.layer?.backgroundColor = color
        bottomHairline.layer?.backgroundColor = color
        guard state != hairlineState || !animated else { return }
        hairlineState = state
        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = animated ? 0.25 : 0
            ctx.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
            topHairline.animator().alphaValue = state.top ? 1 : 0
            bottomHairline.animator().alphaValue = state.bottom ? 1 : 0
        }
    }

    /// A new folder starts renaming at the top of pinned, maybe scrolled away.
    private func scrollToRenaming() {
        let id = ui.renamingID
        defer { lastRenaming = id }
        guard let id, id != lastRenaming, let row = rows.first(where: { $0.key == .item(id) }) else { return }
        let clip = scrollView.contentView
        let visible = clip.bounds
        guard row.frame.minY < visible.minY || row.frame.maxY > visible.maxY else { return }
        let y = min(max(0, row.frame.midY - visible.height / 2), max(0, document.frame.height - visible.height))
        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = ReduceMotion.time(0.25)
            ctx.timingFunction = SidebarListMetrics.timing
            clip.animator().setBoundsOrigin(NSPoint(x: 0, y: y))
        }
    }

    /// The row standing for what is open: the ⌘T bar's New Tab row, else the selected tab's
    /// row or its split's. A tab in a closed folder has none (Arc leaves the list alone then).
    private func activeRowKey() -> RowKey? {
        if ui.newTabPlaceholderActive, rows.contains(where: { row in
            if case .newTab(true)? = row.eager { return true }
            return false
        }) { return .newTab }
        return rows.first { $0.selected && ($0.kind == .tab || $0.kind == .split) }?.key
    }

    /// A tab made behind the page (a ⌘-click, a middle click, ⌘Return in the command bar): the shown list brings its row,
    /// or its closed group's, into view at its next build, and the selection stays, as Arc 1.177 and Dia 1.61 do
    /// (SidebarReveal).
    static func showOpenedTab(_ id: UUID, ui: SidebarUIState) {
        guard let list = shownList(ui: ui) else { return }
        list.openedBehind = id
        list.scheduleSync()
    }

    /// Arc 1.171 (1 Nov 2026) brings whatever becomes active into view, whatever made it so: ⌘T's
    /// New Tab row, the tab a commit opens, the tab Escape goes back to, Next Tab, a tab picked
    /// anywhere. Arc 1.177 does the same for a tab made behind the page (showOpenedTab). It scrolls
    /// as little as shows the whole row, which lands on the top or bottom edge, and not at all when
    /// the row already shows, so a scroll by hand stays put (SidebarReveal).
    private func revealActiveRow() {
        let active = activeRowKey()
        let opened = openedBehind.flatMap { id in
            SidebarReveal.shownItem(for: id, parent: { store.item($0)?.parentID },
                                    hasRow: { item in rows.contains { $0.key == .item(item) } })
        }
        defer {
            lastActive = active
            openedBehind = nil
        }
        guard showsNewTab,
              let key = SidebarReveal.row(active: active, lastActive: lastActive, openedBehind: opened.map(RowKey.item),
                                          dragging: ui.listDrop != nil),
              let row = rows.first(where: { $0.key == key }) else { return }
        let clip = scrollView.contentView
        let visible = clip.bounds
        guard let y = SidebarReveal.origin(top: row.frame.minY, bottom: row.frame.maxY, shownTop: visible.minY,
                                           shownHeight: visible.height, documentHeight: document.frame.height) else { return }
        guard window != nil else {
            clip.setBoundsOrigin(NSPoint(x: 0, y: y))
            scrollView.reflectScrolledClipView(clip)
            return
        }
        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = ReduceMotion.time(SidebarListMetrics.duration)
            ctx.timingFunction = SidebarListMetrics.timing
            clip.animator().setBoundsOrigin(NSPoint(x: 0, y: y))
        } completionHandler: { [weak self] in
            MainActor.assumeIsolated { self?.scrollView.reflectScrolledClipView(clip) }
        }
    }

    // MARK: Hover

    func pointerMoved(_ event: NSEvent?) {
        hoverAt(event?.locationInWindow)
    }

    fileprivate func refreshHover() {
        guard let w = window else { return }
        let p = w.mouseLocationOutsideOfEventStream
        let inside = document.shownRect.contains(document.convert(p, from: nil)) && w.isVisible
        hoverAt(inside && document.isMouseInside ? p : nil)
    }

    private var isButtonDown: Bool { NSEvent.pressedMouseButtons != 0 }

    /// Recrossing the same row after a cancelled swipe must begin a fresh preview hover.
    func clearFolderPreviewHover() {
        guard hovered?.previewFolderID != nil else { return }
        hovered?.isHovered = false
        hovered = nil
    }

    private func hoverAt(_ windowPoint: NSPoint?) {
        var target: SidebarRowView?
        var local = NSPoint.zero
        // A swipe slides the strip under the pointer: no hover until it settles. Nor under a list hung over the
        // tabs (Library's downloads): its rows, not the tabs under them, are what the pointer is on (bug-770).
        // Nor under a drag: the rows hold still, as Arc's do, and none shows its ✕ (SidebarDragStill, bug-1760).
        // The Spaces page uses this same list inside each card. Only the visible copy owns the hover.
        if let wp = windowPoint, ui.spaceSwipe == 0, !ui.spaceSwipeTracking, showsNewTab,
           SidebarDragStill.hovers(dragging: ui.draggingID != nil || ui.listDrop != nil),
           let window, isUncovered(atScreenPoint: window.convertPoint(toScreen: wp)) {
            let p = document.convert(wp, from: nil)
            if document.shownRect.contains(p), let row = rows.first(where: { placed($0).contains(p) }), let v = views[row.key] {
                target = v
                local = v.convert(wp, from: nil)
            }
        }
        if hovered !== target {
            hovered?.isHovered = false
            hovered = target
            target?.isHovered = true
            FolderPreviewController.shared.hover(target, in: self)
            tabPreviewHover(target)
            tabHoverCard(target)
        }
        target?.hoverMoved(to: local)
        // A pinned tab with a Previews card shows the card instead of its name, as a favorite does; so does a tab with
        // Dia's card, while it is up or on its way.
        let tip = scrolling || (target != nil && (target === previewRow || target === TabHoverCardController.shared.row))
            ? nil : target?.tooltipTarget(at: local)
        if let old = tipTarget, old !== tip { ArcTooltipController.shared.mouseExited(old) }
        tipTarget = tip
        if let tip { ArcTooltipController.shared.mouseMoved(in: tip) }
    }

    /// The pinned tab whose Previews card is up or on its way.
    private weak var previewRow: TabRowView?

    /// Arc's Previews on a pinned tab ("Hover your mouse over an Arc Folder, Pinned, or Favorited
    /// tab"): Gmail, Calendar or a site's recent pages (PestoCore SidebarTabPreview), right of the
    /// sidebar, not on the open tab.
    private func tabPreviewHover(_ row: SidebarRowView?) {
        if let old = previewRow, old !== row {
            FavoritePreviewCard.shared.leave(old)
            previewRow = nil
        }
        guard let tab = row as? TabRowView, tab !== previewRow, let m = tab.model, m.pinned, !m.selected, !m.editing,
              ui.draggingID == nil, !isButtonDown, let url = store.item(m.id)?.tab?.url else { return }
        guard SidebarTabPreview.kind(for: url, settings: store.settings) != nil else { return }
        previewRow = tab
        let id = m.id
        FavoritePreviewCard.shared.hover(tab, target: .sidebarTab(
            id, url: url, store: store, favicons: favicons, beside: self,
            open: { [weak self] u in
                guard let self else { return }
                self.store.selectTab(id, window: self.ui.windowID)
                (self.window?.windowController as? MainWindowController)?.loadInSelectedTab(u)
            },
            openNewTab: { [weak self] u in self?.actions.openURL(u) }))
    }

    /// Dia's card beside a resting tab (Settings ▸ Tabs ▸ "Tab card on hover", PestoCore TabHoverCard): any tab row, the
    /// open one too, unless the row gets a Previews card. Called after tabPreviewHover, which sets previewRow.
    private func tabHoverCard(_ row: SidebarRowView?) {
        let tab = (row as? TabRowView).flatMap { tabHoverCardOpens($0) ? $0 : nil }
        TabHoverCardController.shared.hover(tab, list: self)
    }

    /// Whether `tab`'s card may open now (TabHoverCard.opens). Asked when the hovered row changes, again when the row's
    /// rename begins or ends, and right before a card that waited for the rest shows: a rename from the keyboard, a drag
    /// or a pick can come while the pointer stays on the row. Off, the row's facts aren't even read. On, only what the
    /// row's own model and the list hold: this runs on every change of the hovered row. The buttons' facts wait for the
    /// card to show (tabHoverCardTab).
    func tabHoverCardOpens(_ tab: TabRowView) -> Bool {
        let setting = store.settings.tabHoverCard
        guard setting, let m = tab.model else { return false }
        return TabHoverCard.opens(setting: setting, row: TabHoverCard.Row(
            renaming: m.editing, dragging: ui.draggingID != nil, buttonDown: isButtonDown,
            scrolling: scrolling, picks: closeGroup(for: m.id).count, previewCard: tab === previewRow))
    }

    /// A tab row's rename began or ended, as Rename Tab does from the keyboard while the pointer rests on the row, so the
    /// hovered row stays the same. A rename takes the row: its card, up or on its way, goes at once, not through the grace,
    /// which would leave it beside the field. Then the hovered row's card is asked for again, so it comes back once the
    /// rename ends.
    func tabRowRenameChanged(_ row: TabRowView) {
        if row.model?.editing == true { TabHoverCardController.shared.cancel(row) }
        if hovered === row { tabHoverCard(row) }
    }

    /// What a tab row's card decides its buttons from, read once as the card shows. Where the tab lives is the store's
    /// answer, as ⌘D's and Add to Favorites' are. Split and the open tab follow the tab menu's rule (SidebarMenus.tab). Ask
    /// the cached status before the system's.
    func tabHoverCardTab(_ tab: TabRowView) -> TabHoverCard.Tab? {
        guard let m = tab.model else { return nil }
        let space = store.spaceID(ofItem: m.id)
        return TabHoverCard.Tab(
            pinned: store.isPinned(m.id),
            open: store.isSelected(m.id, window: ui.windowID),
            canSplit: store.selectedTabID(window: ui.windowID) != nil && space == store.focusedSpaceID(window: ui.windowID),
            blank: store.isBlank(space: space))
    }

    // MARK: Clicks

    /// The tab whose sidebar row or Favorite tile is under a mouse event, if any: a split row's panes, a page and
    /// everything else that isn't a tab row or tile give nil.
    static func tabID(under event: NSEvent) -> UUID? {
        guard let content = event.window?.contentView else { return nil }
        let root = content.superview ?? content
        guard let hit = root.hitTest(root.convert(event.locationInWindow, from: nil)) else { return nil }
        return sequence(first: hit, next: \.superview).lazy.compactMap { ($0 as? TabRowView)?.model?.id ?? ($0 as? FavoriteTileView)?.itemID }.first
    }

    func clickTab(_ id: UUID, event: NSEvent) {
        let flags = event.modifierFlags
        let open = store.selectedTabID(window: ui.windowID)
        // What the tab menu's Open in Split View needs (SidebarMenus.tab): a tab with a page open in this space.
        let canSplit = open.map { store.item($0)?.isEmptyTab == false && store.spaceID(ofItem: id) == store.focusedSpaceID(window: ui.windowID) } ?? false
        switch SidebarRowPress.tabClick(command: flags.contains(.command), shift: flags.contains(.shift), option: flags.contains(.option),
                                        clickCount: event.clickCount, isOpen: id == open, canSplit: canSplit) {
        case .pick(let range):
            ui.pick(id, range: range, in: store)
        case .rename:
            PestoLog.note("sidebar double-click: rename")
            ui.renamingID = id
        case .openInSplit:
            PestoLog.note("sidebar option-click: open in split view")
            ui.clearPicks(anchor: id)
            if ui.keyboardFocusID != nil { ui.keyboardFocusID = nil }
            actions.performAction("openInSplit:\(id.uuidString)")
        case .select:
            ui.clearPicks(anchor: id)
            if ui.keyboardFocusID != nil { ui.keyboardFocusID = nil }
            store.selectTab(id, window: ui.windowID)
        }
    }

    /// The window shows a split and `id` isn't one of its panes: a press on it waits for the release, so a drag
    /// from it can aim at the split (SidebarRowPress.selectsOnPress).
    func outsideShownSplit(_ id: UUID) -> Bool {
        guard let open = store.selectedTabID(window: ui.windowID), store.splitContaining(open) != nil else { return false }
        return !store.paneTabIDs(for: open).contains(id)
    }

    /// Close acts on every picked tab when this row is one of them.
    func closeGroup(for id: UUID) -> [UUID] {
        ui.multiSelection.contains(id) && ui.multiSelection.count > 1 ? Array(ui.multiSelection) : [id]
    }

    func closeTabs(_ ids: [UUID]) {
        // The open tab goes last so closing it doesn't hop through tabs about to close.
        let open = store.selectedTabID(window: ui.windowID)
        let ordered = ids.filter { $0 != open } + ids.filter { $0 == open }
        for id in ordered { actions.closeTab(id) }
        ui.multiSelection.subtract(ids)
    }

    /// them, and ⇧⌘T or ⌘Z then builds the group again in its place with them, as Dia does (SidebarStore.keepClosedGroup).
    func closeTabGroup(_ id: UUID) {
        store.keepClosedGroup(id)
        closeTabs(store.tabs(under: id).map(\.id))
    }

    /// Arc's − on a closed folder, "Close This Folder" (bug-1493): the tabs it keeps in sight under it, the rows the list
    /// draws there (its peeked tabs),
    /// and every other loaded tab inside it (FolderPeek.closedByMinus, as Arc's) close as closeTabs closes them, so a
    /// pinned one goes back inside, still pinned, the folder stays closed, and one press leaves none of its tabs in sight.
    func closeTabsInSight(of folder: UUID) {
        let inside = store.tabs(under: folder).map(\.id)
        let shown = store.peekedTabs(in: folder, window: ui.windowID).map(\.id)
        let closing = FolderPeek.closedByMinus(inSight: shown, isLoaded: ui.awakeTabIDs.contains, tabsInside: inside)
        PestoLog.note("close this folder: \(closing.count) tab\(closing.count == 1 ? "" : "s")")
        closeTabs(closing)
    }

    func listMenu() -> NSMenu? { SidebarMenus.spaceList(self) }

    // MARK: Drag source

    func beginDrag(_ id: UUID, from row: SidebarRowView, event: NSEvent) {
        // Picked tabs float as Arc's stack with their count, and the rows stay in place.
        let stacked = lineStack(of: row)
        hoverAt(nil)
        dragBegan(id)
        let pb = NSPasteboardItem()
        if let data = try? JSONEncoder().encode(SidebarDragItem(id: id)) { pb.setData(data, forType: .pestoSidebarItem) }
        let item = NSDraggingItem(pasteboardWriter: pb)
        // The row follows the pointer at its own size, as in Arc (bug-942).
        if let stacked {
            item.setDraggingFrame(stacked.frame, unscaled: stacked.image)
        } else {
            item.setDraggingFrame(row.bounds, unscaled: dragImage(of: row))
        }
        row.beginDraggingSession(with: [item], event: event, source: self)
        edgePager.start()
    }

    /// A row's drag begins. A folder's preview goes at once, not with its fade, which a busy main thread kept over the
    /// row into the drag.
    private func dragBegan(_ id: UUID) {
        FolderPreviewController.shared.close(restoreFocus: false, animated: false)
        ui.draggingID = id
        reorderHaptics = .init()
        splitHold = .init()
    }

    /// A row held at the sidebar's edge pages to the space on that side (bug-499); the drag goes on
    /// in that space's list.
    func pageSpace(_ direction: SidebarEdgeDrag.Direction) {
        guard ui.spaceSwipe == 0 else { return }
        let ids = store.pagedSpaces(window: ui.windowID).map(\.id)
        guard let i = ids.firstIndex(of: store.focusedSpaceID(window: ui.windowID)),
              let j = SidebarEdgeDrag.target(from: i, count: ids.count, direction) else { return }
        store.focusSpace(ids[j], window: ui.windowID)
    }

    /// The row as it looks at rest, on a rounded card.
    private func dragImage(of row: SidebarRowView) -> NSImage {
        let size = row.bounds.size
        let rep = row.bitmapImageRepForCachingDisplay(in: row.bounds)
        if let rep { row.cacheDisplay(in: row.bounds, to: rep) }
        let fill = dragFill
        return NSImage(size: size, flipped: false) { r in
            fill.setFill()
            NSBezierPath(roundedRect: r, xRadius: PestoMetrics.rowCorner, yRadius: PestoMetrics.rowCorner).fill()
            rep?.draw(in: r)
            return true
        }
    }

    /// The rounded card a row floats on.
    private var dragFill: NSColor { colors.isDark ? NSColor(white: 0.18, alpha: 0.92) : NSColor(white: 1, alpha: 0.92) }

    /// Picked tabs float as Arc's stack with their count: the row as it looks at rest on its rounded card in front, naming
    /// the picked tabs in its title's place (SidebarDragStack.stackTitle), the cards behind it in the same look, and the
    /// count on a red badge (SidebarDragStack.stack). `frame` is in the row's coordinates.
    private struct LineStack {
        var image: NSImage
        var frame: NSRect
    }

    /// The stack `row`'s picked tabs float as; nil for one item, which floats its row alone.
    private func lineStack(of row: SidebarRowView) -> LineStack? {
        let picks: [UUID] = if case .item(let id) = row.key { ui.group(for: id, in: store) } else { [] }
        let size = row.bounds.size
        let label = Self.countLabel(picks.count)
        guard let stack = SidebarDragStack.stack(row: size, count: picks.count, label: label.size().width) else { return nil }
        let words = SidebarDragStack.stackTitle(picks.compactMap { store.item($0) }.map { Self.shownTitle($0) })
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        let own = words.flatMap(row.swapTitle)
        let rep = row.bitmapImageRepForCachingDisplay(in: row.bounds)
        if let rep { row.cacheDisplay(in: row.bounds, to: rep) }
        if let own { _ = row.swapTitle(own) }
        CATransaction.commit()
        let whole = stack.frame
        // The stack's rects are y down from the row's top left, as the row's own; the image draws y up from its bottom left.
        func up(_ r: CGRect) -> NSRect { NSRect(x: r.minX - whole.minX, y: whole.maxY - r.maxY, width: r.width, height: r.height) }
        let front = up(CGRect(origin: .zero, size: size))
        let cards = stack.cards.map(up)
        let badge = up(stack.badge)
        let fill = dragFill, edge = (colors.isDark ? NSColor.white : NSColor.black).withAlphaComponent(0.1)
        let corner = PestoMetrics.rowCorner
        let image = NSImage(size: whole.size, flipped: false) { _ in
            guard let ctx = NSGraphicsContext.current?.cgContext else { return false }
            for r in cards + [front] {
                fill.setFill()
                NSBezierPath(roundedRect: r, xRadius: corner, yRadius: corner).fill()
                edge.setStroke()
                NSBezierPath(roundedRect: r.insetBy(dx: 0.5, dy: 0.5), xRadius: corner - 0.5, yRadius: corner - 0.5).stroke()
            }
            rep?.draw(in: front)
            ctx.setFillColor(NSColor.systemRed.cgColor)
            ctx.addPath(CGPath(roundedRect: badge, cornerWidth: badge.height / 2, cornerHeight: badge.height / 2, transform: nil))
            ctx.fillPath()
            let s = label.size()
            label.draw(at: NSPoint(x: badge.midX - s.width / 2, y: badge.midY - s.height / 2))
            return true
        }
        return LineStack(image: image, frame: whole)
    }

    /// The count on a stack's badge: white digits, bold, as on Arc's and Dia's.
    private static func countLabel(_ count: Int) -> NSAttributedString {
        NSAttributedString(string: "\(count)", attributes: [.font: NSFont.systemFont(ofSize: 11, weight: .bold), .foregroundColor: NSColor.white])
    }

    func draggingSession(_ session: NSDraggingSession, sourceOperationMaskFor context: NSDraggingContext) -> NSDragOperation {
        context == .withinApplication ? [.move, .copy, .generic, .private] : []
    }

    /// Outside every Pesto window a tab doesn't slide back to its row: let go, it opens there (bug-219).
    func draggingSession(_ session: NSDraggingSession, movedTo screenPoint: NSPoint) {
        let back = Self.isOverAppWindow(screenPoint)
        if session.animatesToStartingPositionsOnCancelOrFail != back { session.animatesToStartingPositionsOnCancelOrFail = back }
    }

    /// Whether the window under a screen point, any app's, is one of Pesto's.
    static func isOverAppWindow(_ point: NSPoint) -> Bool {
        let n = NSWindow.windowNumber(at: point, belowWindowWithWindowNumber: 0)
        return n > 0 && NSApp.window(withWindowNumber: n) != nil
    }

    func draggingSession(_ session: NSDraggingSession, endedAt screenPoint: NSPoint, operation: NSDragOperation) {
        dragEnded(ui.draggingID, at: screenPoint, operation: operation)
    }

    /// A row's drag is over (tests end one the same way).
    func dragEnded(_ dragged: UUID?, at screenPoint: NSPoint, operation: NSDragOperation) {
        autoscroller.stop()
        edgePager.stop()
        // Let go outside every Pesto window where nothing took it: Arc opens the tab in a Blank Window there.
        if let id = dragged, TabTearOff.tearsOff(isTab: store.item(id)?.isTab == true, incognito: store.isIncognito(item: id),
                                                       dropAccepted: !operation.isEmpty, overAppWindow: Self.isOverAppWindow(screenPoint)) {
            actions.tearOffTab(id, screenPoint)
        }
        ui.draggingID = nil
        FavoritesGridView.sidebarDragEnded()
        // The drag switched spaces; picks don't outlive leaving their space.
        if store.focusedSpaceID(window: ui.windowID) != spaceID { ui.clearPicks() }
        if ui.listDrop != nil { ui.listDrop = nil }
    }

    // MARK: Drop target

    /// The tab a link dragged in from a page or another app would open (bug-419), read once per drag;
    /// nil for a sidebar row's drag and for anything that isn't a web page's address.
    private var linkDrag: (sequence: Int, tab: SidebarLinkDrop.Tab?)?
    private func draggedLink(_ info: NSDraggingInfo) -> SidebarLinkDrop.Tab? {
        if let l = linkDrag, l.sequence == info.draggingSequenceNumber { return l.tab }
        let tab = Self.link(on: info.draggingPasteboard)
        linkDrag = (info.draggingSequenceNumber, tab)
        return tab
    }

    /// The tab a drag would open; selected text searches with the default engine, as in Arc (bug-926).
    static func link(on pb: NSPasteboard) -> SidebarLinkDrop.Tab? {
        guard pb.availableType(from: [.pestoSidebarItem]) == nil else { return nil }
        let engine = (NSApp.delegate as? AppDelegate)?.engine
        return SidebarLinkDrop.tab(from: (pb.pasteboardItems ?? []).map {
            SidebarLinkDrop.Item(url: $0.string(forType: .URL), name: $0.string(forType: .urlName), text: $0.string(forType: .string),
                                 file: $0.string(forType: .fileURL))
        }, search: engine.map { e in { e.searchURL($0) } }, searchName: engine?.searchEngine.name)
    }

    func dragUpdated(_ info: NSDraggingInfo, entered: Bool) -> NSDragOperation {
        // A link has no row: it lands where a row would, between rows, in Pinned or at the end of Today.
        if draggedLink(info) != nil {
            autoscroller.update()
            let drop = resolve(dragged: SidebarListDrop.link, at: document.convert(info.draggingLocation, from: nil))
            if drop != ui.listDrop { ui.listDrop = drop }
            return drop.target == nil ? [] : .copy
        }
        // Rows here set draggingID when the drag starts; a drag from another window only says
        // what it carries through the pasteboard.
        if entered, let data = info.draggingPasteboard.data(forType: .pestoSidebarItem),
           let d = try? JSONDecoder().decode(SidebarDragItem.self, from: data), ui.draggingID != d.id {
            ui.draggingID = d.id
        }
        autoscroller.update()
        if entered { reorderHaptics = .init(); splitHold = .init() }
        guard let id = ui.draggingID, store.item(id) != nil else { return [] }
        let drop = resolve(dragged: id, at: document.convert(info.draggingLocation, from: nil))
        offer(drop)
        // A closed folder stays closed under a drag: Arc 1.172 only highlights its row, however
        // long the tab hovers (2.5 s, offline copy, 9 Nov 2026, bug-266).
        return info.draggingSourceOperationMask.contains(.move) ? .move : .copy
    }

    /// The dragged row is offered `drop`: a tick each time that's a new place, for a tab, a folder
    /// or a split alike, as in Arc (bug-883: only a tab offering to combine into a split ticked).
    func offer(_ drop: SidebarListDrop) {
        guard drop != ui.listDrop else { return }
        ui.listDrop = drop
        if reorderHaptics.offer(drop.target), store.settings.hapticFeedbackOnReorder { SidebarReorderTick.play() }
    }

    func dragExited() {
        autoscroller.stop()
        splitHold = .init()
        _ = reorderHaptics.offer(nil)
        if ui.listDrop != nil { ui.listDrop = nil }
    }

    func performDrop(_ info: NSDraggingInfo) -> Bool {
        autoscroller.stop()
        if let link = draggedLink(info) {
            let point = document.convert(info.draggingLocation, from: nil)
            return dropLink(link, drop: ui.listDrop.flatMap { $0.isLink ? $0 : nil } ?? resolve(dragged: SidebarListDrop.link, at: point)) != nil
        }
        guard let id = ui.draggingID, store.item(id) != nil else { return false }
        let point = document.convert(info.draggingLocation, from: nil)
        let drop = ui.listDrop ?? resolve(dragged: id, at: point)
        ui.listDrop = nil
        reorderHaptics = .init()
        // ⌥ held: a copy goes there and the dragged tab stays, in its own window too (bug-1067).
        let copying = copies(drop, operations: info.draggingSourceOperationMask)
        let selectedBefore = store.selectedTabID(window: ui.windowID)
        // Read before the drop, which ends the picks when they go into a split (PicksAfterDrop).
        // By tab: a folder let go in Today is gone, and its tabs are there.
        let tabs = ui.group(for: id, in: store).flatMap { store.item($0)?.isTab == true ? [$0] : store.tabs(under: $0).map(\.id) }
        applyDrop(drop, copying: copying)
        // The copy opens here, so this window comes forward for it too.
        let before = copying ? selectedBefore : store.selectedTabID(window: ui.windowID)
        // From another window's space (a Blank Window's, or across windows and spaces): the tab
        // leaves the window that showed it and opens here; this window comes forward, so its page
        // moves in at once.
        if !copying { for t in tabs { store.tookTab(t, into: ui.windowID) } }
        if store.selectedTabID(window: ui.windowID) != before { window?.makeKeyAndOrderFront(nil) }
        // A click whose pointer slipped 3 pt became a drag; let go on its own row it is still a
        // click, so the tab opens (bug-7: "a single click on a tab sometimes did nothing").
        if drop.target == nil, store.item(id)?.isTab == true, ui.multiSelection.count <= 1,
           rows.first(where: { $0.itemID == id })?.frame.contains(point) == true {
            ui.clearPicks(anchor: id)
            store.selectTab(id, window: ui.windowID)
        }
        // Dia: Tabs ▸ "Haptic feedback when reordering tabs".
        if drop.target != nil, store.settings.hapticFeedbackOnReorder {
            NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .drawCompleted)
        }
        ui.draggingID = nil
        return true
    }

    /// A link let go on the list opens there as a new tab, behind the page you're on (Arc 1.172.1, bug-419).
    @discardableResult
    func dropLink(_ link: SidebarLinkDrop.Tab, drop: SidebarListDrop) -> SidebarItem? {
        ui.listDrop = nil
        let place: (parent: UUID, index: Int)
        switch drop.target {
        case .insert(let parent, let index)?: place = (parent, index)
        // Into a folder at the top, which stays as it was, as a tab dropped there goes (bug-266).
        case .into(let folder)? where store.item(folder)?.isFolder == true: place = (folder, 0)
        default: return nil
        }
        return store.createTab(url: link.url, title: link.title, in: spaceID, select: false, parent: place.parent, index: place.index, window: ui.windowID,
                               fresh: true)
    }

    private func isInside(_ id: UUID, _ ancestor: UUID) -> Bool {
        var cur = store.item(id)?.parentID
        var hops = 0
        while let c = cur, hops < 64 {
            if c == ancestor { return true }
            cur = store.item(c)?.parentID
            hops += 1
        }
        return false
    }

    /// Top and bottom quarters of a row insert before/after it; the middle combines: a folder
    /// takes the item, a tab, pinned or not, makes a split in its place (the dragged tab goes on
    /// the side of the row it hovers), a split row takes a pane. A link (`SidebarListDrop.link`)
    /// combines with nothing: a tab's or split's middle takes nothing, a folder's middle takes it in
    /// at the top (Arc 1.173.1, measured on a closed folder). A tab's middle offers its split only once
    /// the dragged tab has rested there for SidebarSplitHold's wait (`now`, system uptime); until then the
    /// row's halves reorder, as in Arc (bug-942). AppKit sends draggingUpdated while the pointer rests, so the
    /// split shows without a move.
    func resolve(dragged id: UUID, at p: CGPoint, now: TimeInterval = ProcessInfo.processInfo.systemUptime) -> SidebarListDrop {
        guard let space = store.space(spaceID) else { return SidebarListDrop(draggedID: id) }
        let items = rows.filter { $0.itemID != nil }
        let group = ui.group(for: id, in: store)
        // A picked folder among the dragged rows makes no split (bug-1972): only tabs go into one.
        let isTab = store.item(id)?.isTab == true && group.allSatisfy { store.item($0)?.isTab == true }
        let combines = id != SidebarListDrop.link
        let half = PestoMetrics.rowSpacing / 2
        var target: SidebarListDrop.Target?
        var holding: UUID?
        defer { if id != SidebarListDrop.link { _ = splitHold.over(holding, at: now) } }

        if let r = items.first(where: { p.y >= $0.frame.minY - half && p.y < $0.frame.maxY + half }),
           let rid = r.itemID, let parent = r.parent, let item = store.item(rid) {
            let f = (p.y - r.frame.minY) / max(1, r.frame.height)
            let middle = (0.25..<0.75).contains(f)
            let before = SidebarListDrop.Target.insert(parent: parent, index: r.index)
            let after = SidebarListDrop.Target.insert(parent: parent, index: r.index + 1)
            // Inside a dragged folder too, a picked one's as well (bug-1972).
            if group.contains(rid) || group.contains(where: { isInside(rid, $0) }) {
                target = nil
            } else if item.isFolder {
                if f < 0.25 { target = before }
                else if f >= 0.75 { target = store.isExpanded(rid, window: ui.windowID) ? .insert(parent: rid, index: 0) : after }
                else { target = .into(rid) }
            } else if middle && isTab && item.isTab && SplitDropPicks.fit(group.count, into: 1, limit: store.splitPaneLimit) {
                // Arc combines two tabs into a split wherever the target sits (bug-191), in the
                // target's place: on a pinned tab it is a pinned split (bug-180). Only after a rest on
                // the row (bug-942); passing over it reorders. Picked tabs go in together, so more than
                // the split holds reorder instead (SplitDropPicks).
                holding = rid
                var hold = splitHold
                target = hold.over(rid, at: now) ? .split(with: rid, leading: p.x < r.frame.midX) : (f < 0.5 ? before : after)
            } else if middle && isTab && item.isSplit {
                // A full split takes no more (bug-498): Arc's four, or eight with more panes on. Picked tabs go in
                // together or not at all (SplitDropPicks).
                target = SplitDropPicks.fit(group.count, into: item.children.count, limit: store.splitPaneLimit) ? .into(rid) : nil
            } else if middle && !combines {
                // Arc 1.173.1 takes nothing on a tab's middle (measured: no line, no tab, the tab kept its page).
                target = nil
            } else {
                target = f < 0.5 ? before : after
            }
        } else {
            // Between sections or past the last row: the divider splits pinned from today.
            if p.y < (pinnedFrame.maxY + todayFrame.minY) / 2, !store.isBlank(space: spaceID) {
                target = .insert(parent: space.pinnedContainerID, index: p.y < pinnedFrame.minY ? 0 : store.children(of: space.pinnedContainerID).count)
            } else {
                // The New Tab row may lead Today, so its first tab, not the section, marks the top.
                let firstToday = items.first { $0.parent == space.todayContainerID }?.frame.minY ?? todayFrame.minY
                target = .insert(parent: space.todayContainerID, index: p.y < firstToday ? 0 : store.children(of: space.todayContainerID).count)
            }
        }

        // Dropping next to itself, or a folder into itself, changes nothing.
        if case .insert(let parent, let index)? = target {
            if group.contains(where: { parent == $0 || isInside(parent, $0) }) {
                target = nil
            } else if group.count == 1, store.item(id)?.parentID == parent, let old = store.item(parent)?.children.firstIndex(of: id), index == old || index == old + 1 {
                target = nil
            }
        }

        var drop = SidebarListDrop(draggedID: id, target: target)
        guard case .insert(let parent, let index)? = target else { return drop }
        let kids = store.item(parent)?.children ?? []
        var y: CGFloat?
        if index < kids.count, let f = items.first(where: { $0.itemID == kids[index] })?.frame {
            y = f.minY - half
        } else if index > 0, let r = items.last(where: { $0.itemID == kids[index - 1] || ($0.itemID.map { isInside($0, kids[index - 1]) } ?? false) }) {
            y = r.frame.maxY + half
        } else if store.item(parent)?.isFolder == true, let f = items.first(where: { $0.itemID == parent })?.frame {
            y = f.maxY + half
        }
        // An empty pinned list shows its own placeholder instead of a line.
        guard let y else { return drop }
        // A group's tabs sit at its header's depth (Arc doesn't indent them).
        let depth = items.first { $0.itemID == parent }
            .map { store.item(parent)?.isTabGroup == true ? $0.depth : $0.depth + 1 } ?? 0
        // Arc: the ring's outer edge 2 pt before the favicon, the line's end 3 pt inside the row.
        drop.line = .init(y: y, minX: todayFrame.minX + PestoMetrics.rowLeading - SidebarListMetrics.dropLead + CGFloat(depth) * PestoMetrics.indent,
                          maxX: todayFrame.maxX - SidebarListMetrics.dropTrail)
        drop.rowAbove = items.last { $0.frame.maxY <= y + 1 }?.itemID
        drop.rowBelow = items.first { $0.frame.minY >= y - 1 }?.itemID
        return drop
    }
}

enum SidebarListMetrics {
    /// Rows either side of the insertion line ease this far apart: not at all, as in Arc (SidebarDragStill, bug-1760).
    static let nudge: CGFloat = SidebarDragStill.lineNudge
    /// The insertion line's ring (outer size) and stroke, and its ink over the sidebar: Arc 1.172.1
    /// draws #EFEFEC over a #383830 fill, 92 % of the way to white (2x capture, 13 Nov 2026, bug-422).
    static let dropRing: CGFloat = 8
    static let dropLineWidth: CGFloat = 2
    static let dropLineAlpha: CGFloat = 0.92
    /// The ring starts this far before a row's favicon; the line stops this far inside the row.
    static let dropLead: CGFloat = 2
    static let dropTrail: CGFloat = 3
    /// SwiftUI's .snappy(duration: 0.22, extraBounce: 0), which the list's changes used.
    static let duration: TimeInterval = 0.22
    static let timing = CAMediaTimingFunction(controlPoints: 0.2, 0.9, 0.25, 1)
    /// Arc 1.177 opens folders in 0.2 s with ease-out and closes them with Core Animation's default 0.25 s curve.
    /// The list, glyph and card share the chosen motion.
    static func motion(folderExpanded: Bool?) -> SidebarRowMotion {
        if let folderExpanded {
            return folderExpanded ? SidebarRowMotion(duration: 0.2, timing: CAMediaTimingFunction(name: .easeOut)) : .standard
        }
        return SidebarRowMotion(duration: duration, timing: timing)
    }
}

/// The scroll view of every list in the sidebar: a space's tabs and the Library's pages. Space
/// and Library swipes are read by the window controller's scroll monitor, which has to see every
/// event of a gesture: responsive scrolling takes a gesture's events off that path once it starts
/// over the list, and the swipe then never arrives, or loses its end and stays between two pages
/// (over Library ▸ Downloads, 9 Nov 2026). A horizontal gesture never scrolls a list.
/// It goes on up instead: on the Library's Spaces page the cards scroll sideways under the
/// fingers, or under Shift and a mouse wheel, over a card's list too (Arc 1.171). A whole gesture
/// goes one way (ScrollGestureAxis): decided event by event, a sideways swipe's events that moved
/// more down than across stayed with the list, and the cards jerked (bug-1022).
final class SidebarListScrollView: NSScrollView {
    override class var isCompatibleWithResponsiveScrolling: Bool { false }
    private var axis = ScrollGestureAxis()

    override func scrollWheel(with event: NSEvent) {
        let route = axis.route(phase: .init(event.phase), momentum: .init(event.momentumPhase),
                               dx: Double(event.scrollingDeltaX), dy: Double(event.scrollingDeltaY))
        if route == .up {
            nextResponder?.scrollWheel(with: event)
            return
        }
        super.scrollWheel(with: event)
    }
}

extension ScrollGestureAxis.Phase {
    init(_ phase: NSEvent.Phase) {
        if phase.contains(.began) { self = .began }
        else if phase.contains(.changed) { self = .changed }
        else if phase.contains(.ended) { self = .ended }
        else if phase.contains(.cancelled) { self = .cancelled }
        else if phase.contains(.stationary) { self = .stationary }
        else if phase.contains(.mayBegin) { self = .mayBegin }
        else { self = .none }
    }
}

/// Arc 1.171's list scroller (31 Oct 2026, bug-31): AppKit's overlay scroller, shown while
/// scrolling and faded out after, with no track and a 4 pt knob 3 pt in from the sidebar's
/// edge, white at 49 % on dark themes. It is only as wide as the 10 pt gutter right of the rows,
/// so it never covers a row's trailing buttons.
/// With "Show scroll bars: Always" (or Automatic with a mouse) Arc follows the system to a legacy
/// scroller instead (1 Nov 2026, bug-48): always shown, no track, AppKit's legacy knob (5 pt
/// wide, 3 pt in, 1 pt inside its knob rect, 50 % white or black), and its rows give up 8 pt.
/// Forcing overlay there hid the knob: AppKit never fades an overlay knob in while the system
/// prefers legacy. The legacy knob snaps to pixels, as the sidebar can be any width.
final class SidebarScroller: NSScroller {
    var isDarkTheme = true { didSet { if isDarkTheme != oldValue { needsDisplay = true } } }

    /// AppKit flashes an overlay knob as soon as two fingers touch the trackpad over a list, and
    /// a swipe between spaces starts like that: the window's scroll monitor hides the knob until
    /// a gesture turns out to scroll the list (the legacy scroller always shows).
    static var hiddenForSwipe = false {
        didSet { if hiddenForSwipe != oldValue { for s in all.allObjects { s.needsDisplay = true } } }
    }
    /// A legacy knob hides while a swipe between spaces is under way, as Arc's does, instead of sliding along with
    /// the lists (bug-1319, ListKnobGate.shows).
    static var legacyHiddenForSwipe = false {
        didSet { if legacyHiddenForSwipe != oldValue { for s in all.allObjects { s.needsDisplay = true } } }
    }
    private static let all = NSHashTable<SidebarScroller>.weakObjects()

    override init(frame: NSRect) {
        super.init(frame: frame)
        Self.all.add(self)
    }

    required init?(coder: NSCoder) { fatalError() }

    override class var isCompatibleWithOverlayScrollers: Bool { true }
    override class func scrollerWidth(for controlSize: NSControl.ControlSize, scrollerStyle: NSScroller.Style) -> CGFloat { 10 }

    override func drawKnobSlot(in slotRect: NSRect, highlight flag: Bool) {}

    override func drawKnob() {
        let knob = rect(for: .knob)
        guard knob.height > 0 else { return }
        if scrollerStyle == .legacy {
            guard !Self.legacyHiddenForSwipe else { return }
            let r = NSRect(x: bounds.maxX - 8, y: knob.minY + 1, width: 5, height: max(0, knob.height - 2))
            NSColor(white: isDarkTheme ? 1 : 0, alpha: 0.5).setFill()
            NSBezierPath(roundedRect: backingAlignedRect(r, options: .alignAllEdgesNearest), xRadius: 2.5, yRadius: 2.5).fill()
            return
        }
        guard !Self.hiddenForSwipe else { return }
        let r = NSRect(x: bounds.maxX - 7, y: knob.minY + 2, width: 4, height: max(0, knob.height - 4))
        (isDarkTheme ? NSColor.white.withAlphaComponent(0.49) : NSColor.black.withAlphaComponent(0.3)).setFill()
        NSBezierPath(roundedRect: r, xRadius: 2, yRadius: 2).fill()
    }
}

/// The list's document: rows sit on it, it takes drops, hovers and the list's own menu.
final class SpaceListDocument: NSView {
    weak var list: SpaceListView?
    private(set) var isMouseInside = false

    override var isFlipped: Bool { true }
    override class var isCompatibleWithResponsiveScrolling: Bool { false }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        for t in trackingAreas where t.owner === self { removeTrackingArea(t) }
        // activeAlways: the key window is often a page, not the sidebar's. A new area under the
        // pointer gets no mouseEntered, so without assumeInside it never sends the mouseExited
        // either (SidebarGlyphButton does the same).
        var options: NSTrackingArea.Options = [.mouseEnteredAndExited, .mouseMoved, .activeAlways, .inVisibleRect]
        if pointerIsOver { options.insert(.assumeInside) }
        addTrackingArea(NSTrackingArea(rect: .zero, options: options, owner: self, userInfo: nil))
    }

    /// The pointer is on the list's shown part, and a click there would land in this window.
    private var pointerIsOver: Bool {
        guard let w = window, w.isVisible, !NSApp.isHidden,
              shownRect.contains(convert(w.mouseLocationOutsideOfEventStream, from: nil)) else { return false }
        return Self.topWindowNumber(at: NSEvent.mouseLocation) == w.windowNumber
    }

    /// The window under the pointer is a synchronous window-server call (~1 ms), and AppKit asks for
    /// tracking areas every frame of a space switch, once per space in the strip: 207 ms of the main
    /// thread over six switches. The answer is kept while the pointer stays put, for 0.1 s at most.
    private static var topWindow: (point: NSPoint, at: CFTimeInterval, number: Int)?
    private static func topWindowNumber(at point: NSPoint) -> Int {
        let now = CACurrentMediaTime()
        if let t = topWindow, t.point == point, now - t.at < 0.1 { return t.number }
        let number = NSWindow.windowNumber(at: point, belowWindowWithWindowNumber: 0)
        topWindow = (point, now, number)
        return number
    }

    override func mouseEntered(with event: NSEvent) { pointerAt(event) }
    override func mouseMoved(with event: NSEvent) { pointerAt(event) }

    /// The tracking area covers the visible rect, which for another space's list on the strip lies
    /// beside the sidebar, under the page: a pointer there is not on the list (bug-527).
    private func pointerAt(_ event: NSEvent) {
        guard shows(event) else {
            if isMouseInside { isMouseInside = false; list?.pointerMoved(nil) }
            return
        }
        isMouseInside = true
        list?.pointerMoved(event)
    }

    override func mouseExited(with event: NSEvent) {
        // AppKit sends stray exits while the pointer rests on the list, as a row's buttons show
        // under it. The row lost its hover and hid its ✕ just as the pointer reached it (bug-196).
        // Keep the hover, and re-arm the area so the real exit still comes.
        if pointerIsOver {
            updateTrackingAreas()
            list?.refreshHover()
            return
        }
        isMouseInside = false
        list?.pointerMoved(nil)
    }

    // Right-click on empty list space; rows have their own menus.
    override func menu(for event: NSEvent) -> NSMenu? { list?.listMenu() }

    /// A double click on empty list space opens the New Tab bar, as Arc's does
    /// (onDidDoubleClickSidebarBackground, command bar source sidebarEmptySpaceDoubleClick, bug-446).
    /// A press there that moves 3 pt moves the window, as Arc's sidebar background does (bug-547), an
    /// inactive window's too, as a title bar's press does. The press is this view's own, not AppKit's
    /// background drag, which the floating sidebar's panel can't use (it would tear off the panel).
    override var mouseDownCanMoveWindow: Bool { false }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    private var press = WindowDragGesture(source: "sidebar empty space")
    override func mouseDown(with event: NSEvent) {
        list?.actions.pressEmptySpace()
        guard event.clickCount == 2, let list else { return press.begin(event) }
        _ = press.finish()
        PestoLog.note("sidebar empty space double-click: new tab")
        list.actions.openCommandBar(.newTab)
    }
    override func mouseDragged(with event: NSEvent) { press.drag(event) }
    override func mouseUp(with event: NSEvent) { _ = press.finish() }

    override func draggingEntered(_ sender: NSDraggingInfo) -> NSDragOperation { list?.dragUpdated(sender, entered: true) ?? [] }
    override func draggingUpdated(_ sender: NSDraggingInfo) -> NSDragOperation { list?.dragUpdated(sender, entered: false) ?? [] }
    override func draggingExited(_ sender: NSDraggingInfo?) { list?.dragExited() }
    override func performDragOperation(_ sender: NSDraggingInfo) -> Bool { list?.performDrop(sender) ?? false }
    override func draggingEnded(_ sender: NSDraggingInfo) { list?.dragExited() }
}

extension SidebarStore {
    /// Whether `view`, a sidebar view of `space`, is where the user can see it: in a window that shows that
    /// space, not a page the pager keeps to one side. Rows on screen ask for site icons first.
    func showsSpace(_ space: UUID, in view: NSView, window: UUID?) -> Bool {
        view.window != nil && focusedSpaceID(window: window) == space
    }
}

/// The sidebar's reorder tick: a generic haptic, now (bug-883). It counts for tests, as `SpaceStyleTick` does.
@MainActor
enum SidebarReorderTick {
    static var count = 0

    static func play() {
        count += 1
        NSHapticFeedbackManager.defaultPerformer.perform(.generic, performanceTime: .now)
    }
}

extension NSDraggingItem {
    /// The drag image at `frame`, at its own size the whole drag (bug-942). setDraggingFrame(_:contents:)
    /// makes the image the item's `.icon` component, which AppKit shrinks to 200 pt wide once the pointer
    /// leaves the view the drag began in; a component of Pesto's own key keeps its size (measured on macOS 26
    /// with a 312 pt row: `.icon` 200 pt, two halves or one "row" component 312 pt).
    func setDraggingFrame(_ frame: NSRect, unscaled image: NSImage) {
        draggingFrame = frame
        let size = frame.size
        imageComponentsProvider = {
            let c = NSDraggingImageComponent(key: NSDraggingItem.ImageComponentKey(SidebarDragImage.componentKey))
            c.contents = image
            c.frame = NSRect(origin: .zero, size: size)
            return [c]
        }
    }
}
