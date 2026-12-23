import AppKit

/// The command bar's rows, under the bar's field and under the home page's: five in view, the rest scrolling behind them
/// (bug-805), the picked one always among them.
@MainActor
final class CommandBarList: NSView {
    private let controller: CommandBarController
    private let favicons: FaviconCache
    private var rows: [CommandBarRowView] = []
    private(set) var shownRows = 0
    /// Where the list is scrolled to, in points (PestoCore CommandBarRowWindow.Offset, bug-1333).
    private var offset: CGFloat = 0
    /// The picked row and list the offset was last lined up for: a later pass (a favicon arriving) leaves a row cut by the
    /// trackpad alone, and so does a hover on it.
    private var alignedFor: (selected: Int, listed: Int, query: String)?
    /// A wheel's notches not yet a whole row (bug-1333).
    private var wheel = CommandBarRowWindow.Wheel()
    private static let pitch = CommandBarLayout.row
    /// The line between the field and the rows.
    private let line = CommandBarColorView(corner: 0)
    /// Behind the picked row; it slides from one to the next.
    private let highlight = CommandBarColorView(corner: CommandBarLayout.rowCorner)
    private var highlighted: NSRect?

    /// The rows are a panel of their own, under the toolbar's address: no line above them, and the panel's corners.
    var detached = false {
        didSet {
            guard detached != oldValue else { return }
            highlight.layer?.cornerRadius = detached ? CGFloat(ToolbarAddressPanel.rowCorner) : CommandBarLayout.rowCorner
            needsLayout = true
        }
    }

    init(controller: CommandBarController, favicons: FaviconCache) {
        self.controller = controller
        self.favicons = favicons
        super.init(frame: .zero)
        wantsLayer = true
        layer?.masksToBounds = true
        addSubview(clip)
        clip.wantsLayer = true
        clip.layer?.masksToBounds = true
        clip.addSubview(highlight)
        addSubview(line)
    }

    required init?(coder: NSCoder) { fatalError() }

    /// The rows scroll inside it, clear of the line and of the bar's lower corners.
    private let clip = FlippedView()
    override var isFlipped: Bool { true }
    private var dark: Bool { effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua }

    /// The rows in view and the room under them.
    var fullHeight: CGFloat { CommandBarLayout.height(rows: shownRows, field: 0) }

    func clear() {
        for r in rows { r.isHidden = true }
        highlighted = nil
        highlight.isHidden = true
        shownRows = 0
        offset = 0
        alignedFor = nil
    }

    func apply() {
        let c = controller, items = c.result.items, dark = self.dark
        while rows.count < items.count { addRow() }
        shownRows = CommandBarRowWindow.shown(count: items.count)
        // The picked row alone changed, with the list where it was: the highlight slides to it.
        let slides = alignedFor.map { $0.listed == items.count && $0.query == c.query } == true
        let before = offset
        lineUp()
        let inView = rowsInView
        for (i, r) in rows.enumerated() {
            // Out of view: hidden, so it can't take the pointer over the field.
            guard i < items.count, inView.contains(i) else { r.isHidden = true; continue }
            let s = items[i]
            wantIcon(of: s)
            r.isHidden = false
            r.show(s, icon: s.faviconKey.flatMap { favicons.image(forKey: $0) }, place: place(of: s), selected: i == c.selectedIndex,
                   deletable: c.canDelete(row: i), dark: dark)
        }
        layoutRows()
        moveHighlight(slides: slides && before == offset)
        line.color = (dark ? NSColor.white : .black).withAlphaComponent(dark ? 0.09 : 0.08)
        highlight.color = (dark ? NSColor.white : .black).withAlphaComponent(dark ? 0.10 : 0.06)
        needsLayout = true
    }

    private func moveHighlight(slides: Bool) {
        let i = controller.selectedIndex
        guard shownRows > 0, controller.result.items.indices.contains(i), bounds.width > 0 else {
            highlighted = nil
            highlight.isHidden = true
            return
        }
        let to = rowFrame(i)
        guard to != highlighted else { return }
        let animated = slides && highlighted != nil && !highlight.isHidden && window != nil
            && !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        highlighted = to
        highlight.isHidden = false
        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = animated ? 0.16 : 0
            ctx.timingFunction = CAMediaTimingFunction(controlPoints: 0.2, 0.9, 0.3, 1)
            highlight.animator().frame = to
        }
    }

    private func rowFrame(_ i: Int) -> NSRect {
        NSRect(x: CommandBarLayout.inset, y: CGFloat(i) * Self.pitch - offset,
               width: max(0, bounds.width - 2 * CommandBarLayout.inset), height: Self.pitch)
    }

    private func addRow() {
        let r = CommandBarRowView()
        func index(_ list: CommandBarList, _ r: CommandBarRowView?) -> Int? { list.rows.firstIndex { $0 === r } }
        r.onHover = { [weak self, weak r] in
            guard let self, let i = index(self, r) else { return }
            self.controller.hover(row: i)
            // A hover picks the row where it is, a cut one included: the list doesn't move under the pointer.
            self.alignedFor = (self.controller.selectedIndex, self.controller.result.items.count, self.controller.query)
        }
        r.onClick = { [weak self, weak r] in
            guard let self, let i = index(self, r), self.controller.result.items.indices.contains(i) else { return }
            self.controller.commit(self.controller.result.items[i])
        }
        r.onDelete = { [weak self, weak r] in
            guard let self, let i = index(self, r) else { return }
            self.controller.delete(row: i)
        }
        rows.append(r)
        clip.addSubview(r)
    }

    /// A new pick or list brings the picked row into view; otherwise the list stays where it was (bug-1333).
    private func lineUp() {
        let c = controller, count = c.result.items.count, pitch = Double(Self.pitch)
        let key = (selected: c.selectedIndex, listed: count, query: c.query)
        let target = alignedFor.map { $0 == key } == true
            ? min(Double(offset), CommandBarRowWindow.Offset.maximum(count: count, shown: shownRows, pitch: pitch))
            : CommandBarRowWindow.Offset.keeping(selected: c.selectedIndex, count: count, shown: shownRows, previous: Double(offset),
                                                 pitch: pitch, rowHeight: pitch)
        alignedFor = key
        if CGFloat(target) != offset { c.listScrolled() }
        offset = CGFloat(target)
    }

    private var rowsInView: Range<Int> {
        CommandBarRowWindow.Offset.rowsInView(Double(offset), count: controller.result.items.count, shown: shownRows,
                                              pitch: Double(Self.pitch), rowHeight: Double(Self.pitch))
    }

    /// The space a row's tab or folder is in, when that isn't the one in front.
    private func place(of s: Suggestion) -> Space? {
        switch s.kind {
        case .switchSpace(let id), .moveToSpace(let id): return controller.store.space(id)
        case .switchToTab where s.spaceID != controller.focusedSpaceID, .moveToFolder, .archived: return s.spaceID.flatMap(controller.store.space)
        default: return nil
        }
    }

    /// No icon, or only its host's, which another app on the host may have left (bug-909): ask for its section's.
    private func wantIcon(of s: Suggestion) {
        guard !favicons.hasOwnImage(forKey: s.faviconKey), let url = s.url else { return }
        let store = controller.store
        let incognito = store.window().isIncognito || s.tabID.map(store.isIncognito(item:)) == true
        SiteIconLoader.shared.want(.init(url: url, iconKey: s.faviconKey, preset: s.isPresetSite, incognito: incognito), into: favicons)
    }

    /// Two fingers move the list point by point and a wheel's notch a row (bug-1333). Only the list moves: the picked row
    /// stays picked, and Return still opens it.
    override func scrollWheel(with event: NSEvent) {
        let count = controller.result.items.count, pitch = Double(Self.pitch)
        guard shownRows > 0, count > shownRows else { return }
        let before = offset
        if event.hasPreciseScrollingDeltas {
            offset = CGFloat(CommandBarRowWindow.Offset.scrolled(Double(offset), deltaY: Double(event.scrollingDeltaY),
                                                                 count: count, shown: shownRows, pitch: pitch))
        } else {
            let n = wheel.rows(deltaY: Double(event.scrollingDeltaY), precise: false, pitch: pitch)
            offset = CGFloat(CommandBarRowWindow.Offset.scrolled(Double(offset), rows: n, count: count, shown: shownRows, pitch: pitch))
        }
        guard offset != before else { return }
        controller.listScrolled()
        alignedFor = (controller.selectedIndex, count, controller.query)
        // On this event, not the next pass of the run loop: the rows follow the fingers.
        effectiveAppearance.performAsCurrentDrawingAppearance { apply() }
    }

    private func layoutRows() {
        for (i, r) in rows.enumerated() where !r.isHidden { r.frame = rowFrame(i) }
    }

    override func layout() {
        super.layout()
        let px = 1 / (window?.backingScaleFactor ?? 2)
        line.isHidden = shownRows == 0 || detached
        line.frame = NSRect(x: 0, y: 0, width: bounds.width, height: px)
        clip.frame = NSRect(x: 0, y: CommandBarLayout.inset, width: bounds.width, height: CGFloat(shownRows) * Self.pitch)
        layoutRows()
        moveHighlight(slides: false)
    }
}

/// A plain colour that takes no clicks.
final class CommandBarColorView: NSView {
    var color: NSColor? { didSet { if color != oldValue { layer?.backgroundColor = color?.cgColor } } }

    init(corner: CGFloat) {
        super.init(frame: .zero)
        wantsLayer = true
        layer?.cornerRadius = corner
        layer?.cornerCurve = .continuous
    }

    required init?(coder: NSCoder) { fatalError() }
    override func hitTest(_ point: NSPoint) -> NSView? { nil }
}

/// A key at a row's end: Return on the picked one, a command's shortcut.
final class CommandBarKeycap: NSView {
    private let label = NSTextField(labelWithString: "")
    /// Return as a symbol: the character sits high in its line.
    private let glyph = NSImageView()
    /// nil is the Return key.
    var shortcut: String? { didSet { if shortcut != oldValue { show() } } }
    static let height: CGFloat = 22
    var fittingWidth: CGFloat { shortcut == nil ? 26 : max(26, ceil(label.fittingSize.width) + 10) }

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        layer?.cornerRadius = 6
        layer?.cornerCurve = .continuous
        label.font = .systemFont(ofSize: 12, weight: .medium)
        label.textColor = ListPanelInk.ink(dark: 0.65, light: 0.65)
        glyph.image = NSImage(systemSymbolName: "return", accessibilityDescription: "Return")?.withSymbolConfiguration(.init(pointSize: 11, weight: .semibold))
        glyph.imageScaling = .scaleNone
        glyph.contentTintColor = ListPanelInk.ink(dark: 0.65, light: 0.65)
        addSubview(label)
        addSubview(glyph)
        show()
    }

    required init?(coder: NSCoder) { fatalError() }

    private func show() {
        label.stringValue = shortcut ?? ""
        label.isHidden = shortcut == nil
        glyph.isHidden = shortcut != nil
        needsLayout = true
    }

    override var wantsUpdateLayer: Bool { true }
    override func updateLayer() { layer?.backgroundColor = ListPanelInk.ink(dark: 0.12, light: 0.07).cgColor }
    override func hitTest(_ point: NSPoint) -> NSView? { nil }
    override func layout() {
        super.layout()
        glyph.frame = bounds
        let s = label.fittingSize
        label.frame = NSRect(x: (bounds.width - s.width) / 2, y: ((bounds.height - s.height) / 2).rounded(), width: ceil(s.width), height: s.height)
    }
}

/// One row: the icon on a tile, the title, the address in grey after it. The picked row says what Return does at its end.
final class CommandBarRowView: NSView {
    var onHover: () -> Void = {}
    var onClick: () -> Void = {}
    var onDelete: () -> Void = {}
    private let tile = CommandBarColorView(corner: 8)
    private let icon = NSImageView()
    private let label = NSTextField(labelWithString: "")
    private let trailing = NSTextField(labelWithString: "")
    private let cap = CommandBarKeycap()
    /// Takes a visited page out of the history (bug-779), on the picked row.
    private let remove = CommandBarIconButton(symbol: "xmark", size: 10, label: SuggestionDeletion.tooltip)

    private struct Shown: Equatable {
        var row: Suggestion, icon: NSImage?, place: Space?, selected: Bool, deletable: Bool, dark: Bool
    }
    private var shown: Shown?

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        icon.wantsLayer = true
        icon.layer?.cornerRadius = 3.5
        icon.layer?.cornerCurve = .continuous
        icon.layer?.masksToBounds = true
        label.lineBreakMode = .byTruncatingTail
        trailing.textColor = ListPanelInk.quiet
        remove.onPress = { [weak self] in self?.onDelete() }
        for v in [tile, icon, label, trailing, cap, remove] as [NSView] { addSubview(v) }
        setAccessibilityElement(true)
        setAccessibilityRole(.button)
    }

    required init?(coder: NSCoder) { fatalError() }

    override var isFlipped: Bool { true }

    func show(_ s: Suggestion, icon image: NSImage?, place: Space?, selected: Bool, deletable: Bool, dark: Bool) {
        let now = Shown(row: s, icon: image, place: place, selected: selected, deletable: deletable, dark: dark)
        guard now != shown else { return }
        shown = now
        let space: Space? = if case .switchSpace = s.kind { place } else { nil }
        let ink: NSColor = dark ? .white : .black
        tile.color = ink.withAlphaComponent(dark ? (selected ? 0.12 : 0.07) : 0.05)
        if let space {
            // A space's row wears the space's own colour.
            icon.imageScaling = .scaleNone
            let mark = SpaceMenuIcon.image(for: space, size: 14)
            icon.image = mark
            let color = space.theme.shown.colors.first.map { NSColor(hex: $0) }
            if let color { tile.color = color }
            icon.contentTintColor = mark?.isTemplate == true ? (color == nil ? ListPanelInk.symbol : .white) : nil
        } else if let image {
            FaviconMarks.show(image, in: icon, dark: dark)
        } else {
            icon.imageScaling = .scaleNone
            icon.image = SidebarSymbols.image(s.symbol ?? "globe", size: 14)
            icon.contentTintColor = selected ? .labelColor : ListPanelInk.symbol
        }
        let words = NSMutableAttributedString(string: String(s.title.prefix(300)), attributes: [
            .font: NSFont.systemFont(ofSize: CommandBarLayout.titleText, weight: .medium), .foregroundColor: NSColor.labelColor,
        ])
        if let detail = Self.detail(s) {
            words.append(NSAttributedString(string: "   " + detail, attributes: [
                .font: NSFont.systemFont(ofSize: CommandBarLayout.detailText), .foregroundColor: ListPanelInk.quiet,
            ]))
        }
        label.attributedStringValue = words
        let shortcut = s.trailing.flatMap { CommandBarLayout.isShortcut($0) ? $0 : nil }
        remove.isHidden = !(deletable && selected && s.tabID == nil)
        cap.shortcut = shortcut
        cap.isHidden = shortcut == nil && !selected
        trailing.attributedStringValue = Self.end(s, place: space == nil ? place : nil, selected: selected, shortcut: shortcut != nil, deletable: !remove.isHidden)
        trailing.isHidden = trailing.stringValue.isEmpty
        setAccessibilityLabel(s.title)
        setAccessibilitySelected(selected)
        needsLayout = true
    }

    /// The words at the row's end: on the picked row what Return does, on the others where an open tab is.
    private static func end(_ s: Suggestion, place: Space?, selected: Bool, shortcut: Bool, deletable: Bool) -> NSAttributedString {
        let font: [NSAttributedString.Key: Any] = [.font: NSFont.systemFont(ofSize: 12), .foregroundColor: ListPanelInk.quiet]
        guard !shortcut, !deletable else { return NSAttributedString() }
        if selected { return NSAttributedString(string: action(s), attributes: font) }
        guard s.tabID != nil else { return NSAttributedString() }
        guard let place else { return NSAttributedString(string: "Tab", attributes: font) }
        let words = NSMutableAttributedString(string: "●  ", attributes: [
            .font: NSFont.systemFont(ofSize: 8), .baselineOffset: 1.5,
            .foregroundColor: place.theme.shown.colors.first.map { NSColor(hex: $0) } ?? ListPanelInk.quiet,
        ])
        words.append(NSAttributedString(string: place.title, attributes: font))
        return words
    }

    private static func action(_ s: Suggestion) -> String {
        if let words = s.trailing, !words.isEmpty { return words }
        switch s.kind {
        case .search: return "Search"
        case .command: return "Run"
        case .switchSpace: return "Switch"
        case .moveToSpace, .moveToFolder: return "Move"
        default: return "Open"
        }
    }

    private static func detail(_ s: Suggestion) -> String? {
        switch s.kind {
        case .search, .command, .switchSpace, .moveToSpace, .moveToFolder, .revealFolder: return nil
        case .archived: return s.subtitle.isEmpty ? nil : s.subtitle
        default: return CommandBarLayout.detail(title: s.title, address: s.url.map(SuggestionEngine.humanURL))
        }
    }

    override func layout() {
        super.layout()
        let h = bounds.height, side = CommandBarLayout.tile
        tile.frame = NSRect(x: CommandBarLayout.tileInset, y: (h - side) / 2, width: side, height: side)
        icon.frame = tile.frame.insetBy(dx: (side - 16) / 2, dy: (side - 16) / 2)
        var right = bounds.width - 12
        if !remove.isHidden {
            remove.frame = NSRect(x: right - 22, y: (h - 24) / 2, width: 24, height: 24)
            right = remove.frame.minX - 4
        }
        if !cap.isHidden {
            cap.frame = NSRect(x: right - cap.fittingWidth, y: (h - CommandBarKeycap.height) / 2, width: cap.fittingWidth, height: CommandBarKeycap.height)
            right = cap.frame.minX - 8
        }
        if !trailing.isHidden {
            let s = trailing.fittingSize
            trailing.frame = NSRect(x: right - ceil(s.width), y: ((h - s.height) / 2).rounded(), width: ceil(s.width), height: s.height)
            right = trailing.frame.minX - 12
        }
        let lh = ceil(label.intrinsicContentSize.height), x = CommandBarLayout.rowTextX
        label.frame = NSRect(x: x, y: ((h - lh) / 2).rounded(), width: max(0, right - x), height: lh)
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        for t in trackingAreas where t.owner === self { removeTrackingArea(t) }
        addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseEnteredAndExited, .mouseMoved, .activeAlways, .inVisibleRect], owner: self))
    }
    override func mouseEntered(with event: NSEvent) { onHover() }
    override func mouseMoved(with event: NSEvent) { onHover() }
    override func mouseDown(with event: NSEvent) {}
    override func mouseUp(with event: NSEvent) { if bounds.contains(convert(event.locationInWindow, from: nil)) { onClick() } }
    override func accessibilityPerformPress() -> Bool { onClick(); return true }
}
