import AppKit
import HashCore

/// An `NSMenu` shown in the look of Hash's pop-up lists (ListPopover), with submenus. Like AppKit's own it runs until it is
/// closed, tells the menu's delegate, and then sends the picked item's action. HashMenuHooks sends every menu here.
@MainActor
final class HashMenu {
    private static var current: HashMenu?
    static var isOpen: Bool { current != nil }
    /// Tests turn it off: the Mac's own pointer and its clicks elsewhere would steer their menus.
    static var heedsPointer = true

    private let root: NSMenu
    private var panels: [MenuPanel] = []
    private var chosen: NSMenuItem?
    private var done = false
    /// The press that opened it, until it is let go.
    private var press: (at: NSPoint, time: TimeInterval)?
    private var last: NSPoint?
    /// What happens when the pointer rests: a submenu opens, or closes for the row under the pointer.
    private var waiting: (date: Date, run: () -> Void)?
    private var typed = "", typedAt: TimeInterval = 0
    /// The pointer left or entered other views meanwhile: they hear of it once the menu has closed.
    private var missed: [NSEvent] = []

    private init(_ root: NSMenu) { self.root = root }

    /// Shows `menu` with its top left corner at `point` on the screen, or `item`'s there. True when an item was picked.
    @discardableResult
    static func show(_ menu: NSMenu, at point: NSPoint, over item: NSMenuItem? = nil, event: NSEvent? = NSApp.currentEvent) -> Bool {
        current?.done = true
        let me = HashMenu(menu), before = current
        current = me
        defer { current = before }
        return me.run(at: point, over: item, event: event)
    }

    /// How big it will be, for a menu that lines up with more than its corner.
    static func size(of menu: NSMenu) -> NSSize? {
        prepare(menu)
        return MenuPanel(menu)?.size
    }

    /// Closes the menu that shows `menu`. False when it isn't one of these.
    static func cancel(_ menu: NSMenu) -> Bool {
        guard let current, current.root === menu || current.panels.contains(where: { $0.shown === menu }) else { return false }
        current.done = true
        // The loop looks up only for an event: without one the menu stood until the pointer moved.
        wake()
        return true
    }

    // MARK: Running

    private func run(at point: NSPoint, over item: NSMenuItem?, event: NSEvent?) -> Bool {
        ArcTooltipController.shared.dismiss()
        Self.prepare(root)
        let screen = NSScreen.screens.first { NSMouseInRect(point, $0.frame, false) } ?? NSScreen.main
        guard let screen, let panel = MenuPanel(root) else { return false }
        let up = item.flatMap(panel.top(of:)) ?? 0
        panel.setFrame(MenuPanelLayout.frame(size: panel.size, point: NSPoint(x: point.x, y: point.y + up), screen: screen.visibleFrame), display: true)
        if let event, [.leftMouseDown, .rightMouseDown, .otherMouseDown].contains(event.type) { press = (Self.point(event), event.timestamp) }
        open(panel)
        let close: @Sendable (Notification) -> Void = { [weak self] _ in MainActor.assumeIsolated { self?.done = true; Self.wake() } }
        let watches = [NSApplication.didResignActiveNotification, NSWindow.willBeginSheetNotification].map {
            NotificationCenter.default.addObserver(forName: $0, object: nil, queue: nil, using: close)
        }
        // A press in another app closes it too, with Hash behind.
        let outside = !Self.heedsPointer ? nil : NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown, .otherMouseDown]) { [weak self] _ in
            MainActor.assumeIsolated { self?.done = true; Self.wake() }
        }
        while !done {
            autoreleasepool {
                if let e = NSApp.nextEvent(matching: .any, until: waiting?.date ?? .distantFuture, inMode: .eventTracking, dequeue: true) {
                    take(e)
                } else if let run = waiting?.run {
                    waiting = nil
                    run()
                }
            }
        }
        watches.forEach(NotificationCenter.default.removeObserver)
        outside.map(NSEvent.removeMonitor)
        waiting = nil
        closePanels(from: 0)
        if let chosen, let menu = chosen.menu { menu.performActionForItem(at: menu.index(of: chosen)) }
        for e in missed where e.window?.isVisible == true { NSApp.sendEvent(e) }
        return chosen != nil
    }

    private static func wake() {
        NSEvent.otherEvent(with: .applicationDefined, location: .zero, modifierFlags: [], timestamp: 0, windowNumber: 0, context: nil, subtype: 0, data1: 0, data2: 0)
            .map { NSApp.postEvent($0, atStart: true) }
    }

    /// Its rows as they are now: a delegate may only fill it here, and items ask whether they can run.
    private static func prepare(_ menu: NSMenu) {
        menu.delegate?.menuNeedsUpdate?(menu)
        menu.update()
    }

    private func open(_ panel: MenuPanel) {
        panels.append(panel)
        panel.shown.delegate?.menuWillOpen?(panel.shown)
        panel.appear()
    }

    /// Closes the panel at `index` and those it led to.
    private func closePanels(from index: Int) {
        while panels.count > index {
            let panel = panels.removeLast()
            panel.vanish()
            panel.shown.delegate?.menuDidClose?(panel.shown)
        }
    }

    // MARK: Events

    private static func point(_ e: NSEvent) -> NSPoint { e.window?.convertPoint(toScreen: e.locationInWindow) ?? e.locationInWindow }

    private func take(_ e: NSEvent) {
        switch e.type {
        case .mouseMoved, .leftMouseDragged, .rightMouseDragged, .otherMouseDragged:
            pointer(at: Self.point(e))
            passOn(e)
        case .mouseEntered, .mouseExited:
            guard e.window is MenuPanel else { missed.append(e); return }
            pointer(at: Self.point(e))
            NSApp.sendEvent(e)
        case .leftMouseDown, .rightMouseDown, .otherMouseDown:
            press = (Self.point(e), 0)
            guard let (index, row) = hit(Self.point(e)) else {
                // As with AppKit's menus, what is under the pointer gets the press.
                done = true
                NSApp.postEvent(e, atStart: true)
                return
            }
            if !passOn(e), let row { point(to: row, in: index, now: true) }
        case .leftMouseUp, .rightMouseUp, .otherMouseUp:
            released(e)
        case .scrollWheel:
            if hit(Self.point(e)) != nil { NSApp.sendEvent(e) }
        case .keyDown: key(e)
        case .flagsChanged: panels.last?.showAlternates(e.modifierFlags)
        case .keyUp: break
        default: NSApp.sendEvent(e)
        }
    }

    /// A row with a view of its own (a group's colors) handles the pointer itself.
    @discardableResult
    private func passOn(_ e: NSEvent) -> Bool {
        guard let (index, row) = hit(Self.point(e)), let row, panels[index].rows[row].item.view != nil else { return false }
        if e.window is MenuPanel { NSApp.sendEvent(e) }
        return true
    }

    private func released(_ e: NSEvent) {
        let at = Self.point(e), from = press
        press = nil
        if passOn(e) { return }
        guard let (index, row) = hit(at), let row, let from,
              MenuPanelLayout.picksOnRelease(held: from.time == 0 ? 1 : e.timestamp - from.time, moved: hypot(at.x - from.at.x, at.y - from.at.y)) else { return }
        point(to: row, in: index, now: true)
        pick(row, in: index)
    }

    /// The panel at a point, the last opened first, and the row there that can be picked.
    private func hit(_ p: NSPoint) -> (panel: Int, row: Int?)? {
        guard let i = panels.indices.last(where: { panels[$0].frame.contains(p) }) else { return nil }
        return (i, panels[i].row(at: p))
    }

    private func pointer(at p: NSPoint) {
        defer { last = p }
        guard let last, last != p else { return }
        guard let (index, row) = hit(p) else {
            if waiting == nil { panels.last?.selected = nil }
            return
        }
        NSCursor.arrow.set()
        guard let row else {
            if index == panels.count - 1 { panels[index].selected = nil }
            return
        }
        guard panels[index].selected != row else {
            // Back on the row whose submenu is open.
            if index < panels.count - 1 { waiting = nil }
            return
        }
        if index < panels.count - 1, MenuPanelLayout.heads(from: last, to: p, toward: panels[index + 1].frame) {
            wait(0.25) { [weak self] in self?.point(to: row, in: index, now: false) }
        } else {
            point(to: row, in: index, now: false)
        }
    }

    private func wait(_ time: TimeInterval, _ run: @escaping () -> Void) { waiting = (Date(timeIntervalSinceNow: time), run) }

    /// Makes a row the one picked; its submenu opens at once, or when the pointer has rested there.
    private func point(to row: Int, in index: Int, now: Bool) {
        waiting = nil
        guard panels.indices.contains(index) else { return }
        if panels[index].selected != row { closePanels(from: index + 1) }
        panels[index].selected = row
        guard panels.count == index + 1, panels[index].rows[row].item.hasSubmenu else { return }
        if now { openSubmenu(row, in: index) } else { wait(0.12) { [weak self] in self?.openSubmenu(row, in: index) } }
    }

    private func openSubmenu(_ row: Int, in index: Int) {
        guard panels.count == index + 1, let menu = panels[index].rows[row].item.submenu else { return }
        Self.prepare(menu)
        let parent = panels[index]
        guard let screen = parent.screen ?? NSScreen.main, let panel = MenuPanel(menu) else { return }
        panel.setFrame(MenuPanelLayout.submenu(size: panel.size, row: parent.frame(of: row), parent: parent.frame, screen: screen.visibleFrame), display: true)
        open(panel)
    }

    private func pick(_ row: Int, in index: Int) {
        let item = panels[index].rows[row].item
        if item.hasSubmenu { return openSubmenu(row, in: index) }
        chosen = item
        done = true
    }

    // MARK: Keys

    private func key(_ e: NSEvent) {
        // The arrows are in the last menu with a row picked: one that opened under the pointer waits for →.
        let index = panels.lastIndex { $0.selected != nil } ?? 0, panel = panels[index]
        waiting = nil
        switch e.keyCode {
        case 53: done = true
        case 125: move(to: panel.next(1), in: index)
        case 126: move(to: panel.next(-1), in: index)
        case 115, 116: move(to: panel.end(first: true), in: index)
        case 119, 121: move(to: panel.end(first: false), in: index)
        case 124: enter(index)
        case 123: if index > 0 { closePanels(from: index) }
        case 36, 76: activate(index)
        case 49 where typed.isEmpty || e.timestamp - typedAt > 1: activate(index)
        default:
            guard e.modifierFlags.isDisjoint(with: [.command, .control]), let c = e.characters, !c.isEmpty else { return }
            typed = e.timestamp - typedAt > 1 || typed == c ? c : typed + c
            typedAt = e.timestamp
            let titles = panel.rows.map { $0.canPick ? $0.item.title : nil }
            MenuPanelLayout.row(typed: typed, in: titles, after: panel.selected).map { move(to: $0, in: index) }
        }
    }

    private func move(to row: Int?, in index: Int) {
        guard let row else { return }
        closePanels(from: index + 1)
        panels[index].selected = row
        panels[index].reveal(row)
    }

    private func enter(_ index: Int) {
        guard let row = panels[index].selected, panels[index].rows[row].item.hasSubmenu else { return }
        if panels.count == index + 1 { openSubmenu(row, in: index) }
        guard panels.count > index + 1 else { return }
        move(to: panels[index + 1].end(first: true), in: index + 1)
    }

    private func activate(_ index: Int) {
        guard let row = panels[index].selected else { return }
        if panels[index].rows[row].item.hasSubmenu { enter(index) } else { pick(row, in: index) }
    }
}

/// One open menu: the glass, and its rows.
@MainActor
final class MenuPanel: NSPanel {
    let shown: NSMenu
    private(set) var rows: [MenuRowView] = []
    private(set) var size = NSSize.zero
    private let scroll = NSScrollView()
    private let content = MenuRows()
    private var flags: NSEvent.ModifierFlags = []

    var selected: Int? {
        didSet {
            guard selected != oldValue else { return }
            if let oldValue { rows[oldValue].highlighted = false }
            if let selected {
                rows[selected].highlighted = true
                NSAccessibility.post(element: rows[selected], notification: .focusedUIElementChanged)
            }
            shown.delegate?.menu?(shown, willHighlight: selected.map { rows[$0].item })
        }
    }

    /// Nil when the menu has nothing to show.
    init?(_ menu: NSMenu) {
        shown = menu
        let items = Self.items(menu, flags: [])
        guard !items.isEmpty else { return nil }
        super.init(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        level = .popUpMenu
        backgroundColor = .clear
        isOpaque = false
        hasShadow = true
        hidesOnDeactivate = false
        isReleasedWhenClosed = false
        animationBehavior = .none
        acceptsMouseMovedEvents = true
        ignoresMouseEvents = !HashMenu.heedsPointer
        collectionBehavior = [.fullScreenAuxiliary, .transient, .ignoresCycle]
        appearance = menu.appearance ?? NSApp.effectiveAppearance
        let ground = GlassGround(corner: MenuPanelLayout.corner, thin: true)
        ground.autoresizingMask = [.width, .height]
        let holder = MenuGround()
        holder.addSubview(ground)
        scroll.drawsBackground = false
        scroll.contentView.drawsBackground = false
        scroll.hasVerticalScroller = true
        scroll.autohidesScrollers = true
        scroll.scrollerStyle = .overlay
        scroll.documentView = content
        scroll.autoresizingMask = [.width, .height]
        holder.addSubview(scroll)
        contentView = holder
        holder.setAccessibilityRole(.menu)
        fill(items)
        holder.frame = NSRect(origin: .zero, size: size)
        ground.frame = holder.bounds
        scroll.frame = holder.bounds.insetBy(dx: MenuPanelLayout.inset, dy: MenuPanelLayout.inset)
    }

    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }

    /// What a menu shows: no hidden rows, no stray lines, and of a row and its alternates the one for the keys held.
    static func items(_ menu: NSMenu, flags: NSEvent.ModifierFlags) -> [NSMenuItem] {
        var out: [NSMenuItem] = [], base: NSMenuItem?
        let held = flags.intersection([.command, .option, .shift, .control])
        for item in menu.items where !item.isHidden && !(item.submenu != nil && item.submenu === NSApp.servicesMenu && item.submenu?.items.isEmpty != false) {
            if item.isAlternate, let first = base {
                if !held.isEmpty, item.keyEquivalentModifierMask.subtracting(first.keyEquivalentModifierMask) == held { out[out.count - 1] = item }
            } else {
                out.append(item)
                base = item
            }
        }
        return MenuPanelLayout.shown(out.map(MenuRowView.kind)).map { out[$0] }
    }

    private func fill(_ items: [NSMenuItem]) {
        rows.forEach { $0.removeFromSuperview() }
        let columns = MenuRowView.Columns(items)
        let wanted = max(items.map { MenuRowView.width($0, columns) }.max() ?? 0, shown.minimumWidth - 2 * MenuPanelLayout.inset, MenuPanelLayout.minWidth)
        // A view of a row's own is as wide as it is.
        let width = max(size.width - 2 * MenuPanelLayout.inset, min(MenuPanelLayout.maxWidth, wanted), items.compactMap { $0.view?.frame.width }.max() ?? 0).rounded(.up)
        var y: CGFloat = 0
        rows = items.map { item in
            let height = MenuRowView.height(item)
            let row = MenuRowView(item, columns: columns, frame: NSRect(x: 0, y: y, width: width, height: height))
            content.addSubview(row)
            y += height
            return row
        }
        content.frame = NSRect(x: 0, y: 0, width: width, height: y)
        content.setAccessibilityChildren(rows.filter { MenuRowView.kind($0.item) != .line })
        size = NSSize(width: width + 2 * MenuPanelLayout.inset, height: y + 2 * MenuPanelLayout.inset)
    }

    /// Arc's ⌥ rows, while the key is held.
    func showAlternates(_ now: NSEvent.ModifierFlags) {
        let items = Self.items(shown, flags: now)
        guard items != rows.map(\.item) else { return }
        let at = items.count == rows.count ? selected : nil
        selected = nil
        fill(items)
        if let at, rows[at].canPick { selected = at }
    }

    // MARK: Rows

    func row(at p: NSPoint) -> Int? {
        let at = content.convert(convertPoint(fromScreen: p), from: nil)
        return rows.firstIndex { ($0.canPick || $0.item.view != nil) && $0.frame.contains(at) }
    }
    func frame(of row: Int) -> NSRect { convertToScreen(rows[row].convert(rows[row].bounds, to: nil)) }
    func reveal(_ row: Int) { rows[row].scrollToVisible(rows[row].bounds) }
    /// From the panel's top to `item`'s row.
    func top(of item: NSMenuItem) -> CGFloat? { rows.first { $0.item === item }.map { $0.frame.minY + MenuPanelLayout.inset } }
    func next(_ step: Int) -> Int? { ListSelection.moved(from: selected, by: step, count: rows.count) { rows[$0].canPick } }
    func end(first: Bool) -> Int? { first ? rows.firstIndex(where: \.canPick) : rows.lastIndex(where: \.canPick) }

    // MARK: Coming and going

    func appear() {
        alphaValue = ReduceMotion.isOn ? 1 : 0
        orderFrontRegardless()
        invalidateShadow()
        guard alphaValue == 0 else { return }
        NSAnimationContext.runAnimationGroup { c in
            c.duration = 0.1
            animator().alphaValue = 1
        }
    }

    func vanish() {
        ignoresMouseEvents = true
        NSAnimationContext.runAnimationGroup { c in
            c.duration = 0.1
            animator().alphaValue = 0
        } completionHandler: { [self] in MainActor.assumeIsolated { orderOut(nil) } }
    }
}

private final class MenuRows: NSView {
    override var isFlipped: Bool { true }
}

private final class MenuGround: NSView {
    override var isFlipped: Bool { true }
    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        trackingAreas.filter { $0.owner === self }.forEach(removeTrackingArea)
        addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseMoved, .mouseEnteredAndExited, .activeAlways, .inVisibleRect], owner: self))
    }
    // HashMenu reads the pointer.
    override func mouseMoved(with event: NSEvent) {}
    override func mouseEntered(with event: NSEvent) {}
    override func mouseExited(with event: NSEvent) {}
}

/// One row: its icon, name, and at the end a tick, its shortcut or the way to its submenu.
@MainActor
final class MenuRowView: NSView {
    /// What a menu's rows have in common, so that their names stand under each other.
    struct Columns {
        /// The widest icon, 0 without any.
        var icon: CGFloat = 0

        @MainActor init(_ items: [NSMenuItem]) {
            icon = items.compactMap { $0.image.map { MenuRowView.iconSize($0).width } }.max().map { max(MenuPanelLayout.icon, $0) } ?? 0
        }
        var words: CGFloat { MenuPanelLayout.lead + (icon == 0 ? 0 : icon + MenuPanelLayout.iconGap) }
    }

    let item: NSMenuItem
    private let fill = CALayer()
    var highlighted = false { didSet { if highlighted != oldValue { refresh() } } }
    var canPick: Bool { Self.kind(item) == .item && item.view == nil && item.isEnabled && (item.submenu?.items.isEmpty != true || item.submenu?.delegate != nil) }

    static func kind(_ item: NSMenuItem) -> MenuPanelLayout.Row { item.isSeparatorItem ? .line : item.isSectionHeader ? .heading : .item }

    static func height(_ item: NSMenuItem) -> CGFloat {
        switch kind(item) {
        case .line: return MenuPanelLayout.separator
        case .heading: return MenuPanelLayout.heading
        case .item: return item.view.map { $0.frame.height + 8 } ?? max(MenuPanelLayout.row, item.image.map { iconSize($0).height + 8 } ?? 0)
        }
    }

    /// Icons are 16 pt; a picture that says more (a split's layout) keeps its own size up to a row's.
    fileprivate static func iconSize(_ image: NSImage) -> NSSize {
        let limit: CGFloat = image.size.width > 1.2 * image.size.height ? 28 : MenuPanelLayout.icon
        let scale = min(1, limit / max(1, image.size.width), limit / max(1, image.size.height))
        return NSSize(width: image.size.width * scale, height: image.size.height * scale)
    }

    private static let font = NSFont.systemFont(ofSize: ListPanelLayout.rowText)
    private static func words(_ item: NSMenuItem) -> NSAttributedString {
        if let own = item.attributedTitle, own.length > 0 { return own }
        return NSAttributedString(string: item.title, attributes: [.font: font])
    }
    private static func shortcut(_ item: NSMenuItem) -> String {
        guard !item.keyEquivalent.isEmpty, !item.hasSubmenu else { return "" }
        var flags = item.keyEquivalentModifierMask
        if item.keyEquivalent != item.keyEquivalent.lowercased() { flags.insert(.shift) }
        return KeyChord(key: item.keyEquivalent.lowercased(), modifiers: flags.rawValue).display
    }
    /// The room its end takes, the gap before it included.
    private static func end(_ item: NSMenuItem) -> CGFloat {
        let shortcut = shortcut(item)
        var width: CGFloat = item.hasSubmenu ? 10 : 0
        if !shortcut.isEmpty { width += (shortcut as NSString).size(withAttributes: [.font: NSFont.systemFont(ofSize: 12)]).width.rounded(.up) }
        if item.state != .off { width += 14 + (width == 0 ? 0 : 8) }
        return width == 0 ? 0 : width + MenuPanelLayout.gap
    }

    static func width(_ item: NSMenuItem, _ columns: Columns) -> CGFloat {
        guard kind(item) != .line, item.view == nil else { return 0 }
        return columns.words + CGFloat(item.indentationLevel) * MenuPanelLayout.indent + words(item).size().width.rounded(.up) + 4 + end(item) + MenuPanelLayout.lead
    }

    init(_ item: NSMenuItem, columns: Columns, frame: NSRect) {
        self.item = item
        super.init(frame: frame)
        wantsLayer = true
        fill.cornerRadius = MenuPanelLayout.pickCorner
        fill.cornerCurve = .continuous
        layer?.addSublayer(fill)
        toolTip = item.toolTip
        build(columns)
        refresh()
    }
    required init?(coder: NSCoder) { fatalError() }

    override var isFlipped: Bool { true }

    private func label(_ text: NSAttributedString, _ color: NSColor) -> NSTextField {
        let l = NSTextField(labelWithAttributedString: text)
        l.textColor = color
        l.lineBreakMode = .byTruncatingTail
        l.maximumNumberOfLines = 1
        l.setAccessibilityElement(false)
        addSubview(l)
        return l
    }
    private func label(_ text: String, _ font: NSFont, _ color: NSColor) -> NSTextField {
        let l = label(NSAttributedString(string: text, attributes: [.font: font]), color)
        l.sizeToFit()
        return l
    }
    private func symbol(_ name: String, _ size: CGFloat, _ weight: NSFont.Weight, _ color: NSColor, in box: NSRect) {
        let v = NSImageView(frame: box)
        v.image = NSImage(systemSymbolName: name, accessibilityDescription: nil)?.withSymbolConfiguration(.init(pointSize: size, weight: weight))
        v.imageScaling = .scaleNone
        v.contentTintColor = color
        v.setAccessibilityElement(false)
        addSubview(v)
    }

    private func build(_ columns: Columns) {
        let h = bounds.height
        switch Self.kind(item) {
        case .line:
            fill.cornerRadius = 0
        case .heading:
            let l = label(item.title, .systemFont(ofSize: ListPanelLayout.headingText, weight: .semibold), ListPanelInk.faint)
            l.frame = NSRect(x: MenuPanelLayout.lead - 2, y: ((MenuPanelLayout.heading / 2 + 2) - l.frame.height / 2).rounded(), width: bounds.width - 16, height: l.frame.height)
        case .item:
            if let view = item.view {
                view.removeFromSuperview()
                view.frame.origin = NSPoint(x: 0, y: 4)
                addSubview(view)
                return
            }
            let on = canPick, ink = on ? NSColor.labelColor : ListPanelInk.faint
            if let image = item.image {
                let size = Self.iconSize(image)
                let v = NSImageView(frame: NSRect(x: MenuPanelLayout.lead + ((columns.icon - size.width) / 2).rounded(), y: ((h - size.height) / 2).rounded(), width: size.width, height: size.height))
                v.image = image
                v.imageScaling = .scaleProportionallyUpOrDown
                if image.isTemplate { v.contentTintColor = on ? .secondaryLabelColor : ListPanelInk.faint } else if !on { v.alphaValue = 0.45 }
                v.setAccessibilityElement(false)
                addSubview(v)
            }
            var right = bounds.width - MenuPanelLayout.lead
            if item.hasSubmenu {
                symbol("chevron.right", 10, .semibold, ListPanelInk.faint, in: NSRect(x: right - 10, y: ((h - 12) / 2).rounded(), width: 10, height: 12))
                right -= 18
            }
            let keys = Self.shortcut(item)
            if !keys.isEmpty {
                let l = label(keys, .systemFont(ofSize: 12), on ? .tertiaryLabelColor : ListPanelInk.faint)
                l.frame.origin = NSPoint(x: right - l.frame.width + 2, y: ((h - l.frame.height) / 2).rounded())
                right = l.frame.minX - 8
            }
            if item.state != .off {
                symbol(item.state == .on ? "checkmark" : "minus", 11, .semibold, ink, in: NSRect(x: right - 14, y: ((h - 14) / 2).rounded(), width: 14, height: 14))
                right -= 22
            }
            let l = label(Self.words(item), ink)
            let x = columns.words + CGFloat(item.indentationLevel) * MenuPanelLayout.indent, lh = l.fittingSize.height
            l.frame = NSRect(x: x - 2, y: ((h - lh) / 2).rounded(), width: max(0, right - x + 4), height: lh)
        }
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        refresh()
    }

    private func refresh() {
        let ink: NSColor = effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua ? .white : .black
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        if Self.kind(item) == .line {
            fill.frame = CGRect(x: 0, y: ((bounds.height - 1) / 2).rounded(), width: bounds.width, height: 1)
            fill.backgroundColor = ink.withAlphaComponent(ListPanelLayout.line).cgColor
        } else {
            fill.frame = bounds
            fill.backgroundColor = highlighted ? ink.withAlphaComponent(ListPanelLayout.pickFill).cgColor : nil
        }
        CATransaction.commit()
    }

    override func isAccessibilityElement() -> Bool { Self.kind(item) == .item && item.view == nil }
    override func accessibilityRole() -> NSAccessibility.Role? { .menuItem }
    override func accessibilityLabel() -> String? { item.title }
    override func isAccessibilityEnabled() -> Bool { canPick }
    override func isAccessibilitySelected() -> Bool { highlighted }
    override func accessibilityValue() -> Any? { item.state == .on ? "ticked" : nil }
}
