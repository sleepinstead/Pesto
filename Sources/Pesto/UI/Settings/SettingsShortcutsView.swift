import AppKit

/// Settings ▸ Shortcuts: the commands under the menu each is in with their keys, and beside them the chosen one: what it
/// does, its keys to change, and who gets them when a website wants them too (bug-374).
@MainActor
final class SettingsShortcutsView: NSView {
    private let context: SettingsContext
    /// What stands beside the page's name: search, the filter, and a menu.
    let tools = SettingsShortcutTools()
    private let list: SettingsShortcutList
    private let details: SettingsShortcutDetails
    private let gate = ObservationGate()
    private var rows: [ShortcutList.Row] = []
    private var query = "" { didSet { if query != oldValue { showList() } } }
    private var filter = ShortcutList.Filter.all { didSet { if filter != oldValue { showList() } } }
    private var chosen: String?

    init(context: SettingsContext) {
        self.context = context
        list = SettingsShortcutList()
        details = SettingsShortcutDetails(bindings: context.bindings)
        super.init(frame: .zero)
        addSubview(list)
        addSubview(details)
        list.picked = { [weak self] in self?.choose($0) }
        tools.typed = { [weak self] in self?.query = $0 }
        tools.done = { [weak self] in self.map { $0.window?.makeFirstResponder($0.list.table) } }
        tools.moved = { [weak self] by in self?.move(by) }
        tools.openFilter = { [weak self] in self?.openFilter(from: $0) }
        tools.openMore = { [weak self] in self?.openMore(from: $0) }
        follow()
    }
    required init?(coder: NSCoder) { fatalError() }
    override var isFlipped: Bool { true }

    private func follow() {
        gate.track({
            // The commands of cards only while Open folders on cards is on (TabGroupEdits.offers).
            let bindings = context.bindings, cards = context.store.settings.folderCards
            rows = bindings.actions.filter { TabGroupEdits.offers(action: $0.id, cards: cards) }
                .map { .init(id: $0.id, name: $0.name, section: $0.section, keys: $0.shortcuts, changed: bindings.isOverridden($0.id)) }
            openRequested()
            showList()
        }) { [weak self] in self?.follow() }
    }

    /// A search result, or Use Both's "Edit Shortcut", opens the page on its command.
    private func openRequested() {
        guard let id = context.nav.shortcut else { return }
        context.nav.shortcut = nil
        tools.endSearch()
        filter = .all
        chosen = id
        DispatchQueue.main.async { [weak self] in self?.list.reveal(id) }
    }

    private func showList() {
        let groups = ShortcutList.groups(rows, query: query, filter: filter)
        let shown = groups.flatMap(\.rows)
        // A command that is searched away stays in the details until another is chosen; at first, the top one is.
        if chosen == nil || !rows.contains(where: { $0.id == chosen }) { chosen = shown.first?.id }
        if !query.isEmpty, !shown.contains(where: { $0.id == chosen }), let first = shown.first { chosen = first.id }
        list.show(groups, chosen: chosen, empty: ShortcutList.empty(query: query, filter: filter))
        tools.filtered = filter != .all
        showDetails()
    }
    private func showDetails() {
        guard let row = rows.first(where: { $0.id == chosen }), let action = context.bindings.action(row.id) else { return details.isHidden = true }
        details.isHidden = false
        details.show(row, about: ShortcutDescriptions.text(for: action), shared: ShortcutList.sharedLine(for: row.id, in: rows.filter { $0.section != .help }),
                     priority: context.bindings.priority(of: row.id))
    }
    private func choose(_ id: String) {
        guard id != chosen else { return }
        chosen = id
        showDetails()
    }
    private func move(_ by: Int) {
        guard let id = ShortcutList.step(from: chosen, by: by, in: ShortcutList.groups(rows, query: query, filter: filter)) else { return }
        choose(id)
        list.reveal(id)
    }

    override func layout() {
        super.layout()
        let inset = SettingsMetrics.paneInset, width = bounds.width - 2 * inset, tight = width < 580, gap: CGFloat = tight ? 20 : 28
        let wide = min(tight ? 290 : 320, max(200, (width * 0.54).rounded()))
        list.frame = NSRect(x: inset, y: 4, width: wide, height: max(0, bounds.height - 4 - inset))
        details.frame = NSRect(x: inset + wide + gap, y: 4, width: max(0, width - wide - gap), height: list.frame.height)
        tools.isTight = tight
    }

    func startSearch() { tools.startSearch() }
    /// Esc: true when the page had something to give up first.
    func escape() -> Bool {
        if details.stopRecording() { return true }
        guard tools.isSearching else { return false }
        tools.endSearch()
        return true
    }

    // MARK: Menus

    private func openFilter(from button: GlyphButton) {
        let menu = NSMenu()
        for f in ShortcutList.Filter.allCases {
            let item = NSMenuItem(title: f.title, action: #selector(pickFilter(_:)), keyEquivalent: "")
            item.target = self
            item.tag = f.rawValue
            item.state = f == filter ? .on : .off
            menu.addItem(item)
        }
        menu.toggle(from: button, at: NSPoint(x: 0, y: button.bounds.maxY + 4))
        button.endPress()
    }
    @objc private func pickFilter(_ item: NSMenuItem) { filter = ShortcutList.Filter(rawValue: item.tag) ?? .all }

    private func openMore(from button: GlyphButton) {
        let menu = NSMenu()
        menu.autoenablesItems = false
        func add(_ title: String, _ action: Selector) -> NSMenuItem {
            let item = NSMenuItem(title: title, action: action, keyEquivalent: "")
            item.target = self
            menu.addItem(item)
            return item
        }
        _ = add("Essential Shortcuts", #selector(showEssentials))
        _ = add("Extension Shortcuts…", #selector(showExtensions))
        menu.addItem(.separator())
        add("Reset All Shortcuts", #selector(resetAll)).isEnabled = rows.contains(where: \.changed)
        menu.toggle(from: button, at: NSPoint(x: 0, y: button.bounds.maxY + 4))
        button.endPress()
    }
    @objc private func showEssentials() { context.actions.essentialShortcuts() }
    @objc private func showExtensions() { context.actions.openURL("chrome://extensions/shortcuts") }
    @objc private func resetAll() { context.bindings.resetOverrides() }
}

// MARK: - Tools

/// Search, the filter and the menu, beside the page's name.
@MainActor
final class SettingsShortcutTools: NSView {
    var typed: (String) -> Void = { _ in }
    var done: () -> Void = {}
    var moved: (Int) -> Void = { _ in }
    var openFilter: (GlyphButton) -> Void = { _ in }
    var openMore: (GlyphButton) -> Void = { _ in }
    var filtered = false { didSet { if filtered != oldValue { filter.tint = filtered ? SettingsPalette.main : nil } } }
    var isTight = false { didSet { if isTight != oldValue { changed() } } }
    private(set) var isSearching = false

    private var search, filter, more: GlyphButton!
    private let field = SettingsTextField(label: "Search shortcuts", placeholder: "Name, or keys like ⇧⌘T", size: NSSize(width: 210, height: 30), symbol: "magnifyingglass",
                                          fill: SettingsPalette.card, corner: 10)

    init() {
        super.init(frame: .zero)
        search = GlyphButton("magnifyingglass", label: "Search shortcuts", tip: "Search Shortcuts (⌘F)") { [weak self] _ in self?.startSearch() }
        filter = GlyphButton("line.3.horizontal.decrease", points: 14, label: "Show") { [weak self] in self?.openFilter($0) }
        more = GlyphButton("ellipsis", points: 14, label: "More") { [weak self] in self?.openMore($0) }
        field.clear = GlyphButton("xmark", points: 10, label: "Clear search") { [weak self] _ in self?.endSearch() }
        field.typed = { [weak self] in self?.typed($0) }
        field.command = { [weak self] selector in
            switch selector {
            case #selector(NSResponder.moveDown(_:)): self?.moved(1)
            case #selector(NSResponder.moveUp(_:)): self?.moved(-1)
            case #selector(NSResponder.insertNewline(_:)): self?.done()
            default: return false
            }
            return true
        }
        field.isHidden = true
        [search, filter, more, field].forEach(addSubview)
    }
    required init?(coder: NSCoder) { fatalError() }
    override var isFlipped: Bool { true }

    private var fieldWidth: CGFloat { isTight ? 176 : 210 }
    override var intrinsicContentSize: NSSize { NSSize(width: (isSearching ? fieldWidth + 4 : 30) + 58, height: 30) }
    private func changed() {
        invalidateIntrinsicContentSize()
        needsLayout = true
        superview?.needsLayout = true
    }
    override func layout() {
        super.layout()
        field.frame = NSRect(x: 0, y: 0, width: fieldWidth, height: 30)
        search.frame = NSRect(x: 0, y: 1, width: 28, height: 28)
        filter.frame = NSRect(x: bounds.width - 58, y: 1, width: 28, height: 28)
        more.frame = NSRect(x: bounds.width - 28, y: 1, width: 28, height: 28)
    }

    func startSearch() {
        if !isSearching {
            isSearching = true
            field.isHidden = false
            search.isHidden = true
            changed()
        }
        window?.makeFirstResponder(field.field)
        field.field.currentEditor()?.selectAll(nil)
    }
    func endSearch() {
        guard isSearching else { return }
        isSearching = false
        done()
        field.field.stringValue = ""
        field.isHidden = true
        search.isHidden = false
        changed()
        typed("")
    }
}

// MARK: - The list

@MainActor
private final class SettingsShortcutList: SettingsLayerView, NSTableViewDataSource, NSTableViewDelegate {
    private enum Item { case heading(String, first: Bool), row(ShortcutList.Row) }

    let table = NSTableView()
    var picked: (String) -> Void = { _ in }
    private let scroll = NSScrollView()
    private let empty = settingsLabel("", 13, 18, .regular, SettingsPalette.faint, lines: 0)
    private var groups: [ShortcutList.Group] = []
    private var items: [Item] = []
    private var selecting = false

    init() {
        super.init(fill: SettingsPalette.card, corner: SettingsMetrics.cardCorner, edge: SettingsPalette.hairline)
        layer?.masksToBounds = true
        table.addTableColumn(NSTableColumn(identifier: .init("command")))
        table.headerView = nil
        table.style = .plain
        table.backgroundColor = .clear
        table.intercellSpacing = .zero
        table.selectionHighlightStyle = .regular
        table.focusRingType = .none
        table.allowsEmptySelection = true
        table.columnAutoresizingStyle = .uniformColumnAutoresizingStyle
        table.dataSource = self
        table.delegate = self
        table.setAccessibilityLabel("Shortcuts")
        scroll.drawsBackground = false
        scroll.hasVerticalScroller = true
        scroll.scrollerStyle = .overlay
        scroll.autohidesScrollers = true
        scroll.automaticallyAdjustsContentInsets = false
        scroll.documentView = table
        empty.alignment = .center
        addSubview(scroll)
        addSubview(empty)
    }
    required init?(coder: NSCoder) { fatalError() }

    override func layout() {
        super.layout()
        scroll.frame = bounds
        table.sizeLastColumnToFit()
        empty.frame = NSRect(x: 16, y: 96, width: max(0, bounds.width - 32), height: 40)
    }

    func show(_ now: [ShortcutList.Group], chosen: String?, empty words: String) {
        if now != groups {
            // The same commands with other keys: their rows only, so the list doesn't move.
            let same = now.map(\.title) == groups.map(\.title) && now.map { $0.rows.map(\.id) } == groups.map { $0.rows.map(\.id) }
            groups = now
            items = now.enumerated().flatMap { i, group in [Item.heading(group.title, first: i == 0)] + group.rows.map(Item.row) }
            selecting = true
            if same { table.reloadData(forRowIndexes: IndexSet(items.indices), columnIndexes: [0]) } else { table.reloadData() }
            selecting = false
        }
        empty.isHidden = !now.isEmpty
        if now.isEmpty {
            let style = NSMutableParagraphStyle()
            style.alignment = .center
            empty.attributedStringValue = NSAttributedString(string: words, attributes: [.font: NSFont.systemFont(ofSize: 13), .foregroundColor: SettingsPalette.faint, .paragraphStyle: style])
        }
        select(chosen)
    }
    private func index(of id: String?) -> Int? {
        items.firstIndex { if case .row(let row) = $0 { return row.id == id } else { return false } }
    }
    private func select(_ id: String?) {
        let rows = index(of: id).map { IndexSet(integer: $0) } ?? []
        guard table.selectedRowIndexes != rows else { return }
        selecting = true
        table.selectRowIndexes(rows, byExtendingSelection: false)
        selecting = false
    }
    /// Chosen, and in the middle of the list unless it already shows.
    func reveal(_ id: String) {
        layoutSubtreeIfNeeded()
        select(id)
        guard let row = index(of: id) else { return }
        let at = table.rect(ofRow: row), seen = scroll.contentView.bounds
        guard at.minY < seen.minY + 40 || at.maxY > seen.maxY - 8 else { return }
        if at.minY > seen.maxY + 80 || at.maxY < seen.minY - 80 {
            table.scroll(NSPoint(x: 0, y: min(max(0, at.midY - seen.height / 2), max(0, table.bounds.height - seen.height))))
        } else {
            table.scrollToVisible(at.insetBy(dx: 0, dy: -40))
        }
    }

    func numberOfRows(in tableView: NSTableView) -> Int { items.count }
    func tableView(_ tableView: NSTableView, heightOfRow row: Int) -> CGFloat {
        if case .heading(_, let first) = items[row] { return first ? 37 : 41 }
        return 38
    }
    func tableView(_ tableView: NSTableView, shouldSelectRow row: Int) -> Bool { if case .row = items[row] { return true } else { return false } }
    func tableView(_ tableView: NSTableView, rowViewForRow row: Int) -> NSTableRowView? {
        let v = RowView()
        if case .row = items[row] { v.isCommand = true }
        return v
    }
    func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row: Int) -> NSView? {
        switch items[row] {
        case .heading(let title, _): return Heading(title)
        case .row(let row): return Cell(row)
        }
    }
    func tableViewSelectionDidChange(_ notification: Notification) {
        guard !selecting, items.indices.contains(table.selectedRow), case .row(let row) = items[table.selectedRow] else { return }
        picked(row.id)
    }

    private final class RowView: NSTableRowView {
        var isCommand = false
        override var isSelected: Bool { didSet { redraw() } }
        override var isEmphasized: Bool { get { true } set {} }
        private func redraw() {
            needsDisplay = true
            subviews.forEach { $0.needsDisplay = true }
        }
        override func drawBackground(in dirtyRect: NSRect) {
            guard isCommand, !isSelected else { return }
            SettingsPalette.hairline.setFill()
            NSRect(x: 0, y: 0, width: bounds.width, height: 1).fill(using: .sourceOver)
        }
        override func drawSelection(in dirtyRect: NSRect) {
            SettingsPalette.main.setFill()
            bounds.fill()
        }
    }

    private final class Heading: NSView {
        private let title: String
        init(_ title: String) {
            self.title = title
            super.init(frame: .zero)
            setAccessibilityElement(true)
            setAccessibilityRole(.staticText)
            setAccessibilityLabel(title)
        }
        required init?(coder: NSCoder) { fatalError() }
        override var isFlipped: Bool { true }
        override func draw(_ dirtyRect: NSRect) {
            Draw.text(title, .systemFont(ofSize: 12, weight: .title), SettingsPalette.faint, in: NSRect(x: 12, y: bounds.height - 23, width: bounds.width - 24, height: 16))
        }
    }

    private final class Cell: NSView {
        private let row: ShortcutList.Row
        init(_ row: ShortcutList.Row) {
            self.row = row
            super.init(frame: .zero)
            setAccessibilityElement(true)
            setAccessibilityRole(.staticText)
            setAccessibilityLabel(row.name)
            setAccessibilityValue(row.keys.first?.display ?? "No shortcut")
        }
        required init?(coder: NSCoder) { fatalError() }
        override var isFlipped: Bool { true }
        override func draw(_ dirtyRect: NSRect) {
            let on = (superview as? NSTableRowView)?.isSelected == true
            let caps = row.keys.first?.caps ?? [], keys = caps.isEmpty ? 0 : SettingsKeyCaps.width(caps)
            Draw.text(row.name, .systemFont(ofSize: 13, weight: .medium), on ? SettingsPalette.mainInk : SettingsPalette.title,
                      in: NSRect(x: 12, y: 0, width: bounds.width - 24 - (keys == 0 ? 0 : keys + 10), height: bounds.height))
            SettingsKeyCaps.draw(caps, at: NSPoint(x: bounds.width - 12 - keys, y: (bounds.height - 22) / 2), fill: on ? DialogPalette.dynamic { NSColor($0.button(.main).keyCap) } : SettingsPalette.chosenRow,
                                 ink: on ? SettingsPalette.mainInk : SettingsPalette.title)
        }
    }
}

// MARK: - The chosen command

@MainActor
private final class SettingsShortcutDetails: NSView {
    private let bindings: KeyBindingRegistry
    private var id = ""
    private var hasKeys = false
    private let name = settingsLabel("", 17, 22, .title, SettingsPalette.title, lines: 0)
    private let about = settingsLabel("", 13, 19, .regular, SettingsPalette.body, lines: 0)
    private let keys = SettingsKeyField()
    private let sharedMark = NSImageView()
    private let shared = settingsLabel("", 12, 16, .regular, SettingsPalette.warning, lines: 0)
    private let line = SettingsLayerView(fill: SettingsPalette.hairline)
    private let asks = settingsLabel("If a site uses it too", 13, 18, .medium, SettingsPalette.title)
    private let priority = SettingsPopup(label: "If a site uses it too")
    private let means = settingsLabel("", 12, 16, .regular, SettingsPalette.faint, lines: 0)
    private var reset: FlatButton!

    init(bindings: KeyBindingRegistry) {
        self.bindings = bindings
        super.init(frame: .zero)
        name.setAccessibilityRole(.staticText)
        sharedMark.image = NSImage(systemSymbolName: "exclamationmark.triangle", accessibilityDescription: nil)?.withSymbolConfiguration(.init(pointSize: 11, weight: .semibold))
        sharedMark.contentTintColor = SettingsPalette.warning
        sharedMark.setAccessibilityElement(false)
        priority.items = ShortcutPriority.allCases.map { .init(title: $0.title) }
        priority.picked = { [weak self] i in self.map { $0.bindings.setPriority(ShortcutPriority.allCases[i], for: $0.id) } }
        keys.recorded = { [weak self] shortcuts in self.map { $0.bindings.setShortcuts(shortcuts, for: $0.id) } }
        reset = FlatButton("Reset to Default", size: .medium) { [weak self] in self.map { $0.bindings.resetShortcuts(for: $0.id) } }
        [name, about, keys, sharedMark, shared, line, asks, priority, means, reset].forEach(addSubview)
    }
    required init?(coder: NSCoder) { fatalError() }
    override var isFlipped: Bool { true }

    func show(_ row: ShortcutList.Row, about text: String, shared clash: String?, priority p: ShortcutPriority) {
        if row.id != id { _ = keys.stop() }
        id = row.id
        hasKeys = !row.keys.isEmpty
        set(name, row.name)
        set(about, text)
        keys.show(row.keys, of: row.name)
        set(shared, clash ?? "")
        for v in [sharedMark, shared] as [NSView] { v.isHidden = clash == nil }
        priority.selection = ShortcutPriority.allCases.firstIndex(of: p) ?? 0
        set(means, p.subtitle)
        for v in [line, asks, priority, means] as [NSView] { v.isHidden = !hasKeys }
        reset.isHidden = !row.changed
        needsLayout = true
    }
    /// Other words in the label's own look.
    private func set(_ label: NSTextField, _ text: String) {
        guard label.stringValue != text else { return }
        label.attributedStringValue = NSAttributedString(string: text, attributes: looks[ObjectIdentifier(label)])
    }
    private lazy var looks: [ObjectIdentifier: [NSAttributedString.Key: Any]] = [
        ObjectIdentifier(name): settingsLook(17, 22, .title, SettingsPalette.title), ObjectIdentifier(about): settingsLook(13, 19, .regular, SettingsPalette.body),
        ObjectIdentifier(shared): settingsLook(12, 16, .regular, SettingsPalette.warning), ObjectIdentifier(means): settingsLook(12, 16, .regular, SettingsPalette.faint),
    ]

    func stopRecording() -> Bool { keys.stop() }

    override func layout() {
        super.layout()
        let width = bounds.width
        func words(_ label: NSTextField, _ x: CGFloat, _ y: CGFloat) -> CGFloat {
            let height = label.sizeThatFits(NSSize(width: width - x + 4, height: .greatestFiniteMagnitude)).height
            label.frame = NSRect(x: x - 2, y: y, width: width - x + 4, height: height)
            return height
        }
        var y: CGFloat = 10
        y += words(name, 0, y) + 6
        y += words(about, 0, y) + 16
        let glow = SettingsKeyField.glow
        keys.frame = NSRect(x: -glow, y: y - glow, width: width + 2 * glow, height: 40 + 2 * glow)
        y += 40
        if !shared.isHidden {
            sharedMark.frame = NSRect(x: 0, y: y + 11, width: 14, height: 14)
            y += 10 + words(shared, 20, y + 10)
        }
        if hasKeys {
            line.frame = NSRect(x: 0, y: y + 20, width: width, height: 1)
            y += 37
            let button = priority.intrinsicContentSize, asked = asks.intrinsicContentSize.width.rounded(.up)
            let beside = asked + 10 + button.width <= width
            asks.frame = NSRect(x: -2, y: y + 3, width: min(asked + 4, width), height: 18)
            if !beside { y += 28 }
            priority.frame = NSRect(x: beside ? width - button.width : 0, y: y, width: button.width, height: button.height)
            y += 24 + 8
            y += words(means, 0, y)
        }
        if !reset.isHidden { reset.frame = NSRect(origin: NSPoint(x: 0, y: y + 20), size: reset.intrinsicContentSize) }
    }
}

/// The chosen command's keys. A click, or Space, waits for new ones: Esc leaves them as they were, ⌫ or ✕ takes them away.
@MainActor
private final class SettingsKeyField: PressView {
    /// Room round the field for its ring.
    static let glow: CGFloat = 6

    var recorded: ([Shortcut]) -> Void = { _ in }
    private var shortcuts: [Shortcut] = []
    private var name = ""
    private var monitor: Any?
    private var recording = false { didSet { if recording != oldValue { needsDisplay = true; clear.isHidden = recording || shortcuts.isEmpty } } }
    private var clear: GlyphButton!

    init() {
        super.init(frame: .zero)
        clear = GlyphButton("xmark", points: 10.5, label: "Remove shortcut") { [weak self] _ in self?.recorded([]) }
        clear.tint = SettingsPalette.faint
        addSubview(clear)
        toolTip = "Click, then type the new keys. Esc cancels, ⌫ removes them."
    }
    required init?(coder: NSCoder) { fatalError() }

    func show(_ now: [Shortcut], of command: String) {
        if now != shortcuts || command != name { needsDisplay = true }
        shortcuts = now
        name = command
        clear.isHidden = recording || now.isEmpty
    }

    private var field: NSRect { bounds.insetBy(dx: Self.glow, dy: Self.glow) }
    override var ringCorner: CGFloat { 10 }
    override func drawFocusRingMask() { NSBezierPath(roundedRect: field, xRadius: 10, yRadius: 10).fill() }
    override func layout() {
        super.layout()
        clear.frame = NSRect(x: field.maxX - 32, y: field.minY + 8, width: 24, height: 24)
    }
    override func draw(_ dirtyRect: NSRect) {
        if recording {
            Draw.edge(bounds, corner: 14, NSColor(palette.main, alpha: 0.24), width: 4)
            Draw.edge(bounds.insetBy(dx: 4, dy: 4), corner: 10, SettingsPalette.main, width: 2)
        }
        Draw.box(field, corner: 10, SettingsPalette.card)
        if !recording { Draw.edge(field, corner: 10, SettingsPalette.fieldEdge) }
        guard !recording, !shortcuts.isEmpty else {
            return Draw.text(recording ? "Type the new keys" : "Click to add keys", .systemFont(ofSize: 13, weight: .medium), SettingsPalette.faint, in: field, alignment: .center)
        }
        let keys = shortcuts.map(\.caps), gap: CGFloat = 12
        let width = keys.reduce(0) { $0 + SettingsKeyCaps.width($1, height: 24) } + gap * CGFloat(keys.count - 1)
        var x = field.midX - width / 2
        for caps in keys {
            SettingsKeyCaps.draw(caps, at: NSPoint(x: x, y: field.midY - 12), height: 24, fill: SettingsPalette.chosenRow, ink: SettingsPalette.title)
            x += SettingsKeyCaps.width(caps, height: 24) + gap
        }
    }

    // MARK: Recording

    override func press() { recording ? _ = stop() : start() }

    private func start() {
        recording = true
        monitor = NSEvent.addLocalMonitorForEvents(matching: [.keyDown, .leftMouseDown, .rightMouseDown]) { [weak self] e in
            MainActor.assumeIsolated {
                guard let self, self.recording else { return e }
                guard e.type == .keyDown else {
                    // A press elsewhere ends it and does what it does there.
                    if e.window !== self.window || !self.field.contains(self.convert(e.locationInWindow, from: nil)) { _ = self.stop() }
                    return e
                }
                self.take(e)
                return nil
            }
        }
    }
    /// Whether it was waiting for keys.
    func stop() -> Bool {
        monitor.map(NSEvent.removeMonitor)
        monitor = nil
        defer { recording = false }
        return recording
    }
    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        if window == nil { _ = stop() }
    }

    private func take(_ e: NSEvent) {
        switch Shortcut.recordingStep(keyCode: e.keyCode, modifiers: e.modifierFlags.rawValue) {
        case .cancel: _ = stop()
        case .clear:
            _ = stop()
            recorded([])
        case .record:   // ⇧⎋ and the like too (bug-855)
            guard let s = Shortcut.from(event: e) else { return }
            _ = stop()
            recorded([s])
        }
    }
    override func accessibilityRole() -> NSAccessibility.Role? { .button }
    override func accessibilityLabel() -> String? { "Shortcut for \(name)" }
    override func accessibilityValue() -> Any? { recording ? "Type the new keys" : shortcuts.first?.display ?? "No shortcut" }
    override func isAccessibilityElement() -> Bool { true }
}
