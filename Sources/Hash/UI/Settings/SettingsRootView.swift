import AppKit
import SwiftUI

/// What is in Settings' window: the sections down the left, the page's name with ‹ › over it, and the page.
@MainActor
final class SettingsRootView: SettingsLayerView {
    private let context: SettingsContext
    private let sidebar: SettingsSidebarView
    private let header: SettingsHeaderView
    private let search = SettingsTextField(label: "Search settings", placeholder: "Search", size: NSSize(width: 176, height: 28), symbol: "magnifyingglass",
                                           fill: SettingsPalette.searchFill, corner: 7)
    private let area = SettingsLayerView()
    private let results: SettingsResultsView
    private var pages: [SettingsPage: SettingsFormView] = [:]
    private var current: NSView?
    private var shownStop: SettingsHistory.Stop?
    private var litCount = 0
    private let pageGate = ObservationGate()
    private let settingsGate = ObservationGate()
    private let sheetGate = ObservationGate()

    private var nav: SettingsNavigation { context.nav }
    private var shortcuts: SettingsShortcutsView? { (current as? SettingsFormView)?.shortcuts }

    init(context: SettingsContext) {
        self.context = context
        sidebar = SettingsSidebarView(context: context)
        header = SettingsHeaderView(context: context)
        results = SettingsResultsView(context: context)
        super.init(fill: SettingsPalette.window)
        frame.size = SettingsPlacement.size
        area.layer?.masksToBounds = true
        [area, header, sidebar, search].forEach(addSubview)
        search.typed = { [weak self] in self?.nav.query = $0 }
        search.command = { [weak self] in self?.searchKey($0) ?? false }
        followPages()
        followSettings()
        followSheets()
        setAccessibilityElement(true)
        setAccessibilityRole(.group)
        setAccessibilityLabel("Settings")
    }
    required init?(coder: NSCoder) { fatalError() }

    override func layout() {
        super.layout()
        let side = SettingsPlacement.listWidth, top = SettingsMetrics.headerHeight
        sidebar.frame = NSRect(x: 0, y: 0, width: side, height: bounds.height)
        header.frame = NSRect(x: side, y: 0, width: bounds.width - side, height: top)
        area.frame = NSRect(x: side, y: top, width: bounds.width - side, height: bounds.height - top)
        current?.frame = area.bounds
        search.frame = NSRect(x: 10, y: 52, width: side - 20, height: 28)
    }

    private func followPages() {
        pageGate.track({
            let stop = nav.history.current, searching = nav.searching
            sidebar.selected = searching ? nil : stop.page.section
            if search.field.stringValue != nav.query { search.field.stringValue = nav.query }
            if searching { results.refresh() }
            show(stop, searching: searching)
            header.tools = shortcuts?.tools
            header.refresh()
            needsLayout = true
        }) { [weak self] in self?.followPages() }
    }

    private func followSettings() {
        settingsGate.track({
            _ = context.store.settings
            (current as? SettingsFormView)?.refresh(animated: true)
        }) { [weak self] in self?.followSettings() }
    }

    /// The lists Settings edits, each over it.
    private func followSheets() {
        sheetGate.track({
            guard let sheet = nav.sheet, let window else { return }
            nav.sheet = nil
            let context = context
            DialogPanel.present(over: window) { close in
                context.hosted(Group {
                    switch sheet {
                    case .quickActions: QuickActionsView(close: close)
                    case .lightSites: KeepActiveSitesView(list: \.lightWebsiteList, copy: .keptLight, close: close)
                    case .keepActiveSites: KeepActiveSitesView(close: close)
                    case .airTraffic: AirTrafficControlView(close: close)
                    case .linkHandlers: LinkHandlersView(close: close)
                    case .installedApps: InstalledAppsView(close: close)
                    }
                })
            }
        }) { [weak self] in self?.followSheets() }
    }

    /// Everything as it is now, before Settings comes up: what is written once a turn has passed would be seen changing.
    func settle() {
        followPages()
        followSettings()
        layoutSubtreeIfNeeded()
        (current as? SettingsFormView)?.scrollToTop()
    }
    /// ↑ and ↓ go through the sections until something else is clicked.
    func takeKeys() { window?.makeFirstResponder(sidebar) }

    private func form(_ page: SettingsPage) -> SettingsFormView {
        if let f = pages[page] { return f }
        let f = SettingsFormView(page: page, context: context)
        pages[page] = f
        return f
    }

    private func show(_ stop: SettingsHistory.Stop, searching: Bool) {
        let next: NSView = searching ? results : form(stop.page)
        if next !== current {
            let was = current, before = shownStop
            next.frame = area.bounds
            (next as? SettingsFormView)?.refresh(animated: false)
            // A field left in the old page is done with before its page goes, or the keys would go nowhere.
            if let was, let first = window?.firstResponder as? NSView, first.isDescendant(of: was) { takeKeys() }
            area.addSubview(next)
            if let form = next as? SettingsFormView,
               SettingsHistory.startsAtTop(stop.page, from: before?.page, lights: (nav.highlight?.count ?? 0) != litCount) {
                form.layoutSubtreeIfNeeded()
                form.scrollToTop()
            }
            current = next
            was?.removeFromSuperview()
            // A page a row opened slides in from the right, and back out to it, a few points as it fades in.
            if let before, !searching, window?.isVisible == true, !ReduceMotion.isOn {
                let deeper = stop.page.parent != nil && before.page == stop.page.parent
                let back = before.page.parent != nil && before.page.parent == stop.page
                if deeper || back { slide(next, from: deeper ? 24 : -24) }
            }
        }
        if !searching { shownStop = stop }
        if let lit = nav.highlight, lit.count != litCount {
            litCount = lit.count
            (current as? SettingsFormView)?.light(lit.title)
        }
    }

    private func slide(_ view: NSView, from x: CGFloat) {
        view.wantsLayer = true
        let move = CABasicAnimation(keyPath: "transform.translation.x")
        move.fromValue = x
        move.toValue = 0
        let fade = CABasicAnimation(keyPath: "opacity")
        fade.fromValue = 0
        fade.toValue = 1
        let both = CAAnimationGroup()
        both.animations = [move, fade]
        both.duration = 0.2
        both.timingFunction = CAMediaTimingFunction(controlPoints: 0.2, 0.8, 0.2, 1)
        view.layer?.add(both, forKey: "slide")
    }

    func prewarm() {
        guard let page = SettingsPage.madeAhead.first(where: { pages[$0] == nil }) else { return }
        let f = form(page)
        f.frame = NSRect(x: 0, y: 0, width: SettingsPlacement.size.width - SettingsPlacement.listWidth, height: SettingsPlacement.size.height - SettingsMetrics.headerHeight)
        f.layoutSubtreeIfNeeded()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) { [weak self] in self?.prewarm() }
    }

    // MARK: Keys

    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        let flags = event.modifierFlags.intersection([.command, .shift, .option, .control])
        guard flags == .command, window?.attachedSheet == nil else { return super.performKeyEquivalent(with: event) }
        switch event.charactersIgnoringModifiers {
        case "f": perform(.find)
        case "[": perform(.back)
        case "]": perform(.forward)
        default: return super.performKeyEquivalent(with: event)
        }
        return true
    }

    func perform(_ command: SettingsCommands.Own) {
        switch command {
        case .find:
            if let shortcuts, !nav.searching { shortcuts.startSearch() } else {
                window?.makeFirstResponder(search.field)
                search.field.currentEditor()?.selectAll(nil)
            }
        case .back: nav.back()
        case .forward: nav.forward()
        }
    }

    private func searchKey(_ selector: Selector) -> Bool {
        guard nav.searching else { return false }
        switch selector {
        case #selector(moveDown(_:)): nav.moveSelection(1)
        case #selector(moveUp(_:)): nav.moveSelection(-1)
        case #selector(insertNewline(_:)):
            let found = nav.results
            if found.indices.contains(nav.selection) { context.reveal(found[nav.selection]) }
        default: return false
        }
        return true
    }

    /// What Esc does here (SettingsCommands.escape); false when it closes Settings.
    func escape(_ event: NSEvent) -> Bool {
        if shortcuts?.escape() == true { return true }
        let editor = window?.firstResponder as? NSText, inSearch = editor != nil && search.field.currentEditor() === editor
        switch SettingsCommands.escape(typing: editor != nil && !inSearch, searching: nav.searching) {
        case .endEditing:
            // The field takes it first: one that is being renamed goes back to what it said.
            editor?.keyDown(with: event)
            if window?.firstResponder === editor { takeKeys() }
        case .clearSearch: nav.endSearch()
        case .close: return false
        }
        return true
    }
}

// MARK: - Sections

/// The sections down the left on macOS's own sidebar ground, with Chromium's own settings after them.
@MainActor
final class SettingsSidebarView: SettingsLayerView {
    private let nav: SettingsNavigation
    private var rows: [Row] = []
    private let ground = NSVisualEffectView(), line = SettingsLayerView(fill: SettingsPalette.divider)
    private var chromium: Row!
    var selected: SettingsPage? { didSet { if selected != oldValue { for (row, page) in zip(rows, SettingsPage.sections) { row.isChosen = page == selected } } } }

    init(context: SettingsContext) {
        nav = context.nav
        super.init()
        ground.material = .sidebar
        ground.blendingMode = .behindWindow
        let nav = nav
        rows = SettingsPage.sections.map { page in Row(page.title, page.symbol) { nav.open(page) } }
        let entry = SettingsCatalog.chromium
        chromium = Row(entry.title, "globe", leaves: true) { context.reveal(entry) }
        ([ground, line, chromium] + rows).forEach(addSubview)
        setAccessibilityElement(true)
        setAccessibilityRole(.list)
        setAccessibilityLabel("Settings sections")
    }
    required init?(coder: NSCoder) { fatalError() }

    override func layout() {
        super.layout()
        let list = SettingsList(count: rows.count, groups: SettingsPage.groups)
        func place(_ row: Row, _ y: CGFloat) { row.frame = NSRect(x: 10, y: y, width: bounds.width - 20, height: SettingsList.rowHeight) }
        for (i, row) in rows.enumerated() { place(row, list.y(i)) }
        place(chromium, list.last)
        ground.frame = bounds
        line.frame = NSRect(x: bounds.width - 1, y: 0, width: 1, height: bounds.height)
    }

    /// The chosen page is grey while another window has the keys, as in every sidebar.
    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        for name in [NSWindow.didBecomeKeyNotification, NSWindow.didResignKeyNotification] {
            NotificationCenter.default.removeObserver(self, name: name, object: nil)
            if let window { NotificationCenter.default.addObserver(self, selector: #selector(keysMoved), name: name, object: window) }
        }
    }
    @objc private func keysMoved() { rows.forEach { $0.needsDisplay = true } }

    override func mouseDown(with event: NSEvent) { window?.performDrag(with: event) }
    override var acceptsFirstResponder: Bool { true }
    override func keyDown(with event: NSEvent) {
        guard event.keyCode == 125 || event.keyCode == 126, let now = SettingsPage.sections.firstIndex(of: nav.page.section) else { return super.keyDown(with: event) }
        let next = now + (event.keyCode == 125 ? 1 : -1)
        if SettingsPage.sections.indices.contains(next) { nav.open(SettingsPage.sections[next]) }
    }

    private final class Row: PressView {
        private let title, symbol: String
        /// It goes out of Settings: ↗ at its end.
        private let leaves: Bool
        private let action: () -> Void
        var isChosen = false { didSet { if isChosen != oldValue { needsDisplay = true } } }

        init(_ title: String, _ symbol: String, leaves: Bool = false, action: @escaping () -> Void) {
            self.title = title
            self.symbol = symbol
            self.leaves = leaves
            self.action = action
            super.init(frame: .zero)
        }
        required init?(coder: NSCoder) { fatalError() }

        override var ringCorner: CGFloat { 6 }
        override func draw(_ dirtyRect: NSRect) {
            let lit = isChosen && window?.isKeyWindow == true
            if isChosen { Draw.box(bounds, corner: 6, lit ? SettingsPalette.accent : SettingsPalette.chosenRow) }
            else if hovered || pressed { Draw.box(bounds, corner: 6, pressed ? SettingsPalette.chosenRow : SettingsPalette.hoveredRow) }
            let ink = lit ? SettingsPalette.accentInk : SettingsPalette.title
            Draw.symbol(symbol, 14, .regular, lit ? ink : SettingsPalette.body, in: NSRect(x: 7, y: (bounds.height - 20) / 2, width: 20, height: 20))
            Draw.text(title, .systemFont(ofSize: 13.5), ink, in: NSRect(x: 34, y: 0, width: bounds.width - 34 - (leaves ? 20 : 9), height: bounds.height))
            if leaves { Draw.symbol("arrow.up.right", 9, .semibold, SettingsPalette.faint, in: NSRect(x: bounds.width - 18, y: 0, width: 10, height: bounds.height)) }
        }
        override func press() { action() }
        // On the press, as a list does.
        override func mouseDown(with event: NSEvent) { leaves ? super.mouseDown(with: event) : action() }
        override func accessibilityRole() -> NSAccessibility.Role? { .button }
        override func accessibilityLabel() -> String? { title }
        override func isAccessibilitySelected() -> Bool { isChosen }
    }
}

// MARK: - Header

/// ‹ › and the page's name, and the page's own tools. It is the window's title bar too: a drag there moves it.
@MainActor
final class SettingsHeaderView: SettingsLayerView {
    private let context: SettingsContext
    private var nav: SettingsNavigation { context.nav }
    private let title = settingsLabel(" ", 15, 20, .title, SettingsPalette.title)
    private let back, forward: GlyphButton
    var tools: NSView? {
        didSet {
            guard tools !== oldValue else { return }
            oldValue?.removeFromSuperview()
            tools.map(addSubview)
            needsLayout = true
        }
    }

    init(context: SettingsContext) {
        self.context = context
        let nav = context.nav
        back = GlyphButton("chevron.left", label: "Back", tip: "Back (⌘[)") { _ in nav.back() }
        forward = GlyphButton("chevron.right", label: "Forward", tip: "Forward (⌘])") { _ in nav.forward() }
        super.init()
        [title, back, forward].forEach(addSubview)
    }
    required init?(coder: NSCoder) { fatalError() }

    override func layout() {
        super.layout()
        back.frame = NSRect(x: 7, y: 13, width: 26, height: 26)
        forward.frame = NSRect(x: 33, y: 13, width: 26, height: 26)
        var right = bounds.width - SettingsMetrics.paneInset
        if let tools {
            let size = tools.intrinsicContentSize
            right -= size.width
            tools.frame = NSRect(x: right, y: 11, width: size.width, height: size.height)
        }
        title.frame = NSRect(x: 65, y: 16, width: max(0, right - 73), height: 20)
    }
    override func mouseDown(with event: NSEvent) { window?.performDrag(with: event) }

    func refresh() {
        let searching = nav.searching
        let name = searching ? "Search results" : nav.page == .profile ? context.store.profileName(nav.profile) : nav.page.title
        if title.stringValue != name { title.attributedStringValue = NSAttributedString(string: name, attributes: settingsLook(15, 20, .title, SettingsPalette.title, lines: 1)) }
        back.isEnabled = nav.history.canGoBack || searching
        forward.isEnabled = nav.history.canGoForward && !searching
    }
}

// MARK: - Search results

/// What a search found, in the page's place: a box of rows, each with where it is.
@MainActor
final class SettingsResultsView: NSView {
    private let context: SettingsContext
    private var nav: SettingsNavigation { context.nav }
    private let scroll = NSScrollView()
    private let list = Flipped()
    private let box = SettingsLayerView(fill: SettingsPalette.card, corner: SettingsMetrics.cardCorner)
    private let hint = settingsLabel("No settings found", 13, 18, .regular, SettingsPalette.faint)
    private var rows: [Row] = []
    private var found: [SettingsEntry]?

    init(context: SettingsContext) {
        self.context = context
        super.init(frame: .zero)
        scroll.drawsBackground = false
        scroll.hasVerticalScroller = true
        scroll.scrollerStyle = .overlay
        scroll.autohidesScrollers = true
        scroll.automaticallyAdjustsContentInsets = false
        scroll.documentView = list
        box.layer?.masksToBounds = true
        list.addSubview(box)
        addSubview(scroll)
        addSubview(hint)
    }
    required init?(coder: NSCoder) { fatalError() }
    override var isFlipped: Bool { true }

    func refresh() {
        let now = nav.results, selection = nav.selection
        if now != found {
            found = now
            rows.forEach { $0.removeFromSuperview() }
            rows = now.enumerated().map { i, entry in Row(entry, first: i == 0) { [context] in context.reveal(entry) } }
            rows.forEach(box.addSubview)
            box.isHidden = now.isEmpty
            hint.isHidden = !now.isEmpty
            list.scroll(.zero)
            needsLayout = true
        }
        for (i, row) in rows.enumerated() { row.isChosen = i == selection }
        if rows.indices.contains(selection), selection > 0 || !list.visibleRect.contains(rows[selection].frame) {
            layoutSubtreeIfNeeded()
            rows[selection].scrollToVisible(rows[selection].bounds.insetBy(dx: 0, dy: -8))
        }
    }

    private static let rowHeight: CGFloat = 44
    override func layout() {
        super.layout()
        scroll.frame = bounds
        let inset = SettingsMetrics.paneInset, width = bounds.width - 2 * inset
        box.frame = NSRect(x: inset, y: 4, width: width, height: CGFloat(rows.count) * Self.rowHeight)
        for (i, row) in rows.enumerated() { row.frame = NSRect(x: 0, y: CGFloat(i) * Self.rowHeight, width: width, height: Self.rowHeight) }
        list.frame = NSRect(x: 0, y: 0, width: bounds.width, height: max(bounds.height, box.frame.maxY + 28))
        // Its own size leaves out the 2 pt a label keeps at each side, and the end was cut off.
        let wide = hint.attributedStringValue.size().width.rounded(.up) + 4
        hint.frame = NSRect(x: ((bounds.width - wide) / 2).rounded(), y: 120, width: wide, height: 18)
    }

    private final class Flipped: NSView { override var isFlipped: Bool { true } }

    private final class Row: PressView {
        private let entry: SettingsEntry
        private let first: Bool
        private let action: () -> Void
        var isChosen = false { didSet { if isChosen != oldValue { needsDisplay = true } } }

        init(_ entry: SettingsEntry, first: Bool, action: @escaping () -> Void) {
            self.entry = entry
            self.first = first
            self.action = action
            super.init(frame: .zero)
        }
        required init?(coder: NSCoder) { fatalError() }
        override func draw(_ dirtyRect: NSRect) {
            if isChosen || hovered || pressed {
                (isChosen || pressed ? SettingsPalette.chosenRow : SettingsPalette.hoveredRow).setFill()
                bounds.fill(using: .sourceOver)
            }
            if !first {
                SettingsPalette.hairline.setFill()
                NSRect(x: 0, y: 0, width: bounds.width, height: 1).fill(using: .sourceOver)
            }
            let width = bounds.width - 12 - 34
            Draw.text(entry.title, .systemFont(ofSize: 13), SettingsPalette.title, in: NSRect(x: 12, y: 6, width: width, height: 18))
            Draw.text(entry.trail, .systemFont(ofSize: 11), SettingsPalette.faint, in: NSRect(x: 12, y: 24, width: width, height: 14))
            Draw.symbol(entry.command == nil ? "chevron.right" : "arrow.up.right", 11, .semibold, SettingsPalette.faint,
                        in: NSRect(x: bounds.width - 24, y: 0, width: 12, height: bounds.height))
        }
        override func press() { action() }
        override func accessibilityRole() -> NSAccessibility.Role? { .button }
        override func accessibilityLabel() -> String? { entry.title + ", " + entry.trail }
        override func isAccessibilitySelected() -> Bool { isChosen }
    }
}
