import AppKit
import SwiftUI

/// What a Settings page needs to show and change things.
@MainActor
struct SettingsContext {
    let store: SidebarStore
    let bindings: KeyBindingRegistry
    let sync: SettingsSyncService
    let nav: SettingsNavigation
    let actions: SettingsActions

    func change(_ edit: (inout AppSettings) -> Void) {
        var s = store.settings
        edit(&s)
        if s != store.settings { store.settings = s }
    }

    /// A block's view, with everything the panes read from the environment.
    func hosted<V: View>(_ view: V) -> AnyView {
        AnyView(view.settingsLook().environment(store).environment(bindings).environment(sync))
    }

    /// A search result picked: what it does, its shortcut, or its page with the row lit.
    func reveal(_ entry: SettingsEntry) {
        if let command = entry.command {
            nav.endSearch()
            actions.run(command, self)
        } else if let shortcut = entry.shortcut {
            nav.shortcut = shortcut
            nav.open(.shortcuts)
        } else {
            nav.reveal(entry, in: store.settings)
        }
    }
}

/// One page of Settings drawn from `SettingsCatalog`: titles, cards of rows, and the blocks that are lists of their own.
/// Built once and kept, so going back to a page costs nothing.
@MainActor
final class SettingsFormView: NSView {
    let page: SettingsPage
    private let context: SettingsContext
    private let scroll = NSScrollView()
    private let document = FlippedView()
    private var blocks: [Block] = []
    /// The Shortcuts page's list and details, whose tools stand beside the page's name.
    private(set) var shortcuts: SettingsShortcutsView?
    private var fills: Bool { SettingsCatalog.sections(page).first?.hosted?.fillsPage == true }

    private struct Block {
        let title: NSTextField?
        let about: NSTextField?
        let body: NSView
        let note: NSTextField?
    }

    init(page: SettingsPage, context: SettingsContext) {
        self.page = page
        self.context = context
        super.init(frame: .zero)
        scroll.drawsBackground = false
        scroll.hasVerticalScroller = true
        scroll.scrollerStyle = .overlay
        scroll.autohidesScrollers = true
        scroll.automaticallyAdjustsContentInsets = false
        scroll.documentView = document
        addSubview(scroll)
        for section in SettingsCatalog.sections(page) {
            let title = section.title.isEmpty ? nil : settingsLabel(section.title, 13, 18, .title, SettingsPalette.title)
            let about = section.about.isEmpty ? nil : settingsLabel(section.about, 11, 14, .regular, SettingsPalette.faint, lines: 0)
            let note = section.note.isEmpty ? nil : settingsLabel(section.note, 11, 14, .regular, SettingsPalette.faint, lines: 0)
            let body: NSView
            if section.hosted == .shortcuts {
                let v = SettingsShortcutsView(context: context)
                shortcuts = v
                body = v
            } else if let hosted = section.hosted {
                let block = SettingsBlockView(SettingsBlocks.view(hosted, context: context))
                block.resized = { [weak self] in self?.blockChangedHeight() }
                body = block
            } else {
                body = SettingsCardView(section: section, context: context)
            }
            for v in [title, about, body, note].compactMap({ $0 }) { document.addSubview(v) }
            blocks.append(Block(title: title, about: about, body: body, note: note))
        }
        refresh(animated: false)
    }
    required init?(coder: NSCoder) { fatalError() }

    override var isFlipped: Bool { true }

    /// The settings as they are now, in every row; rows that hang on another come and go.
    func refresh(animated: Bool) {
        var moved = false
        for case let card as SettingsCardView in blocks.map(\.body) where card.refresh() { moved = true }
        guard moved else { return }
        layoutBlocks(animated: animated && window != nil)
    }

    override func layout() {
        super.layout()
        scroll.frame = bounds
        layoutBlocks(animated: false)
    }

    func blockChangedHeight() { needsLayout = true }

    private func place(_ view: NSView, _ frame: NSRect, _ animated: Bool) {
        guard view.frame != frame else { return }
        if animated { Glide.move(view, to: frame, .spring(.card), sized: true) } else { view.frame = frame }
    }

    private func layoutBlocks(animated: Bool) {
        // Shortcuts scrolls by itself.
        if fills, let block = blocks.first?.body {
            block.frame = bounds
            return document.setFrameSize(bounds.size)
        }
        let inset = SettingsMetrics.paneInset, width = bounds.width - 2 * inset
        guard width > 0 else { return }
        /// Words stand 2 pt in from the box's edge; a label's own padding is those 2 pt.
        func words(_ label: NSTextField, _ y: CGFloat) -> CGFloat {
            let height = label.sizeThatFits(NSSize(width: width, height: .greatestFiniteMagnitude)).height
            place(label, NSRect(x: inset, y: y, width: width, height: height), animated)
            return height
        }
        var y: CGFloat = 4
        for (i, block) in blocks.enumerated() {
            if i > 0 { y += SettingsMetrics.sectionGap }
            if let title = block.title {
                y += words(title, y) + 8
                if let about = block.about { y += words(about, y - 4) + 6 }
            }
            let height: CGFloat
            if let card = block.body as? SettingsCardView {
                height = card.layoutRows(width: width, animated: animated)
            } else {
                height = (block.body as? SettingsBlockView)?.height(width: width) ?? 0
            }
            place(block.body, NSRect(x: inset, y: y, width: width, height: height), animated)
            y += height
            if let note = block.note { y += 10 + words(note, y + 10) }
        }
        // A shorter page can scroll back by itself: what is on it goes along instead of jumping there.
        let scrolled = scroll.contentView.bounds.minY
        place(document, NSRect(x: 0, y: 0, width: bounds.width, height: max(y + 28, bounds.height)), false)
        if animated { Glide.follow(document, dy: scroll.contentView.bounds.minY - scrolled, .spring(.card)) }
    }

    func scrollToTop() { document.scroll(.zero) }

    /// Brings a row into view and lights it for a moment (a search result picked).
    func light(_ title: String) {
        layoutSubtreeIfNeeded()
        for case let card as SettingsCardView in blocks.map(\.body) {
            guard let row = card.rowView(title) else { continue }
            let r = row.convert(row.bounds, to: document)
            document.scrollToVisible(r.insetBy(dx: 0, dy: -min(160, bounds.height / 3)))
            row.light()
            return
        }
    }

    private final class FlippedView: NSView { override var isFlipped: Bool { true } }
}

/// A box of rows.
@MainActor
final class SettingsCardView: SettingsLayerView {
    private var rows: [SettingsRowView] = []
    private let context: SettingsContext
    private var ordersToolbar = false
    /// Rows that came since the last layout.
    private var fresh: Set<ObjectIdentifier> = []

    init(section: SettingsSection, context: SettingsContext) {
        self.context = context
        super.init(fill: SettingsPalette.card, corner: SettingsMetrics.cardCorner, edge: SettingsPalette.hairline)
        layer?.masksToBounds = true
        for row in section.rows {
            if case .app(.toolbarButtons) = row.control {
                ordersToolbar = true
                for button in context.store.settings.toolbar.order { add(SettingsToolbarButtonRow(button: button, context: context)) }
            } else {
                add(SettingsRowView(row: row, context: context))
            }
        }
    }
    required init?(coder: NSCoder) { fatalError() }

    private func add(_ row: SettingsRowView) {
        rows.append(row)
        addSubview(row)
    }

    func rowView(_ title: String) -> SettingsRowView? {
        rows.first { $0.row.title == title && !$0.isAway } ?? (ordersToolbar && title == "Toolbar buttons" ? rows.first : nil)
    }

    /// Whether a row came or went.
    func refresh() -> Bool {
        let s = context.store.settings
        var moved = false
        for row in rows {
            let hidden = !row.row.shows(s)
            if row.isAway != hidden {
                row.isAway = hidden
                // Until the layout says whether it fades.
                row.isHidden = false
                fresh.insert(ObjectIdentifier(row))
                moved = true
            }
            // One that goes keeps how it looked.
            if !hidden { row.refresh(s) }
        }
        if ordersToolbar, dragged == nil {
            let order = s.toolbar.order
            let sorted = rows.sorted { a, b in
                func place(_ r: SettingsRowView) -> Int { (r as? SettingsToolbarButtonRow).flatMap { order.firstIndex(of: $0.button) } ?? 0 }
                return place(a) < place(b)
            }
            if !zip(sorted, rows).allSatisfy({ $0 === $1 }) {
                rows = sorted
                moved = true
            }
        }
        return moved
    }

    func layoutRows(width: CGFloat, animated: Bool) -> CGFloat {
        var y: CGFloat = 0
        for row in rows where row.isAway && !row.isHidden && fresh.contains(ObjectIdentifier(row)) {
            // It fades where it stands while the ones under it close over it.
            guard animated, row.frame.width > 0, !ReduceMotion.isOn else { row.isHidden = true; continue }
            Glide.fadeOut(row, 0.2) { [weak row] in
                guard let row, row.isAway else { return }
                row.isHidden = true
                row.layer?.mask = nil
            }
        }
        for row in rows where !row.isAway {
            row.drawsLine = y > 0
            let height = row.height(width)
            let f = NSRect(x: 0, y: y, width: width, height: height)
            if animated, fresh.contains(ObjectIdentifier(row)) {
                // Where it belongs from the start, while the ones under it make room.
                row.frame = f
                Glide.fadeIn(row, 0.2)
            } else if row !== dragged, row.frame != f || row.alphaValue < 1 {
                // It may have been fading out.
                row.alphaValue = 1
                row.layer?.mask = nil
                if animated, row.frame.width > 0 { Glide.move(row, to: f, .spring(.card)) } else { row.frame = f }
            }
            y += height
        }
        if animated {
            for (i, row) in rows.enumerated() where fresh.contains(ObjectIdentifier(row)) {
                if let next = rows[(i + 1)...].first(where: { !$0.isAway && !fresh.contains(ObjectIdentifier($0)) }) { Glide.curtain(row, above: next) }
            }
        }
        fresh = []
        return y
    }

    // MARK: Dragging the toolbar's buttons into order

    private var dragged: SettingsToolbarButtonRow?

    func drag(_ row: SettingsToolbarButtonRow, from event: NSEvent) {
        guard let window else { return }
        let grip = convert(event.locationInWindow, from: nil).y - row.frame.minY
        dragged = row
        row.layer?.zPosition = 1
        row.lifted = true
        var speed = PointerSpeed(), end = event.timestamp
        while let e = window.nextEvent(matching: [.leftMouseUp, .leftMouseDragged]), e.type == .leftMouseDragged {
            let y = GlideMotion.held(convert(e.locationInWindow, from: nil).y - grip, in: 0...max(0, bounds.height - row.frame.height), length: row.frame.height)
            speed.add(NSPoint(x: 0, y: y), at: e.timestamp)
            end = e.timestamp
            row.setFrameOrigin(NSPoint(x: 0, y: y))
            let to = min(max(Int((y / row.frame.height).rounded()), 0), rows.count - 1)
            guard let from = rows.firstIndex(where: { $0 === row }), from != to else { continue }
            rows.insert(rows.remove(at: from), at: to)
            _ = layoutRows(width: bounds.width, animated: true)
        }
        // The release has the time of its own event, which ends the loop.
        if let up = NSApp.currentEvent, up.type == .leftMouseUp { end = max(end, up.timestamp) }
        dragged = nil
        if let to = rows.firstIndex(where: { $0 === row }) {
            let thrown = speed.speed(at: end), f = NSRect(x: 0, y: rows[..<to].reduce(0) { $0 + $1.frame.height }, width: row.frame.width, height: row.frame.height)
            Glide.move(row, to: f, .spring(.drop(speed: thrown)), speed: thrown) { [weak self, weak row] in
                // It covers the ones it still passes until it is in its place.
                guard self?.dragged !== row else { return }
                row?.layer?.zPosition = 0
                row?.lifted = false
            }
        }
        _ = layoutRows(width: bounds.width, animated: true)
        if let to = rows.firstIndex(where: { $0 === row }) { context.change { $0.toolbar.move(row.button, to: to) } }
    }
}

/// One row of a box: a tile when it has one, its name with what it does under it, and its control at the right.
@MainActor
class SettingsRowView: NSView {
    let row: SettingsRow
    fileprivate let context: SettingsContext
    private let label: NSTextField
    private var help: NSTextField?
    private var tile: SettingsTileView?
    fileprivate var control: NSView?
    private var show: (AppSettings) -> Void = { _ in }
    private let wash = SettingsLayerView()
    private var helpHeight: (width: CGFloat, height: CGFloat) = (-1, 0)
    /// Not among the settings that apply now: it takes no room, and at most still fades out.
    var isAway = false
    var drawsLine = false { didSet { if drawsLine != oldValue { needsDisplay = true } } }
    /// Room before the tile, for a grip.
    fileprivate var lead: CGFloat { 0 }

    init(row: SettingsRow, context: SettingsContext) {
        self.row = row
        self.context = context
        label = settingsLabel(row.title, 13, 18, .regular, SettingsPalette.title)
        super.init(frame: .zero)
        wantsLayer = true
        addSubview(wash)
        addSubview(label)
        if let t = row.tile {
            let v = SettingsTileView(symbol: t.symbol, color: t.color.nsColor)
            addSubview(v)
            tile = v
        }
        if !row.help.isEmpty {
            let v = settingsLabel(row.help, 11, 14, .regular, SettingsPalette.faint, lines: 0)
            addSubview(v)
            help = v
        }
        makeControl()
        control.map(addSubview)
        control?.setAccessibilityHelp(row.help)
    }
    required init?(coder: NSCoder) { fatalError() }

    override var isFlipped: Bool { true }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func hitTest(_ point: NSPoint) -> NSView? { isAway ? nil : super.hitTest(point) }

    private var textX: CGFloat { SettingsMetrics.cardRowInset + lead + (tile == nil ? 0 : SettingsMetrics.tile + SettingsMetrics.rowGap) }
    private var controlSize: NSSize { control.map { $0 is NSImageView ? $0.frame.size : $0.fittingOrIntrinsicSize } ?? .zero }
    private func textWidth(_ width: CGFloat) -> CGFloat {
        max(40, width - SettingsMetrics.cardRowInset - textX - (control == nil ? 0 : controlSize.width + SettingsMetrics.rowGap))
    }

    /// How tall it stands in a box `width` wide: as tall as its words or its control need.
    func height(_ width: CGFloat) -> CGFloat {
        let text = textWidth(width)
        if let help, helpHeight.width != text {
            helpHeight = (text, help.sizeThatFits(NSSize(width: text + 4, height: .greatestFiniteMagnitude)).height)
        }
        return max(SettingsMetrics.cardRowHeight, 14 + 18 + helpHeight.height, row.pictures.isEmpty ? 0 : 14 + controlSize.height).rounded(.up)
    }

    private func makeControl() {
        let context = context
        switch row.control {
        case .toggle(let get, let set):
            let v = SettingsSwitch(label: row.title)
            v.changed = { on in context.change { set(&$0, on) } }
            show = { v.isOn = get($0) }
            control = v
        case .choice(let titles, let get, let set) where !row.pictures.isEmpty:
            let v = SettingsPictureChoice(label: row.title, titles: titles, pictures: row.pictures)
            v.picked = { i in context.change { set(&$0, i) } }
            show = { v.selection = get($0) }
            control = v
        case .choice(let titles, let get, let set):
            let v = SettingsPopup(label: row.title)
            v.items = titles.map { .init(title: $0) }
            v.picked = { i in context.change { set(&$0, i) } }
            show = { v.selection = get($0) }
            control = v
        case .checks(let checks, let text):
            let v = SettingsPopup(label: row.title)
            v.picked = { i in context.change { checks[i].set(&$0, !checks[i].get($0)) } }
            show = { s in
                v.items = checks.map { .init(title: $0.title, isOn: $0.get(s)) }
                v.value = text(s)
            }
            control = v
        case .slider(let range, let step, let text, let get, let set):
            let v = SettingsSlider(label: row.title, range: range, step: step)
            v.changed = { n in context.change { set(&$0, n) } }
            show = { v.show(get($0), label: text($0)) }
            control = v
        case .text(let placeholder, let get, let set):
            let v = SettingsTextField(label: row.title, placeholder: placeholder)
            v.committed = { t in context.change { set(&$0, t) } }
            show = { v.show(get($0)) }
            control = v
        case .button(let title, let command):
            control = FlatButton(title) { context.actions.run(command, context) }
            if command == .copyVersion {
                let v = SettingsTrailing([Self.valueLabel(SettingsActions.version), control ?? NSView()])
                control = v
            }
        case .page:
            let v = NSImageView()
            v.image = NSImage(systemSymbolName: "chevron.right", accessibilityDescription: nil)?.withSymbolConfiguration(.init(pointSize: 11, weight: .semibold))
            v.contentTintColor = SettingsPalette.faint
            v.setAccessibilityElement(false)
            v.frame.size = NSSize(width: 10, height: 14)
            control = v
        case .app(let app):
            (control, show) = SettingsAppControls.make(app, row: row, context: context)
        }
    }

    static func valueLabel(_ text: String) -> NSTextField {
        let l = NSTextField(labelWithString: text)
        l.font = .monospacedDigitSystemFont(ofSize: 13, weight: .regular)
        l.textColor = SettingsPalette.faint
        l.alignment = .right
        l.lineBreakMode = .byTruncatingMiddle
        return l
    }

    func refresh(_ s: AppSettings) {
        show(s)
        let on = row.enabled(s)
        for v in [label, help, tile] as [NSView?] { v?.alphaValue = on ? 1 : 0.45 }
        (control as? NSControl)?.isEnabled = on
        (control as? PressView)?.isEnabled = on
        (control as? SettingsPictureChoice)?.isEnabled = on
        (control as? SettingsSlider)?.isEnabled = on
        needsLayout = true
    }

    override func layout() {
        super.layout()
        wash.frame = bounds
        let size = controlSize
        control?.frame = NSRect(x: bounds.width - SettingsMetrics.cardRowInset - size.width, y: ((bounds.height - size.height) / 2).rounded(), width: size.width, height: size.height)
        let needed = height(bounds.width), text = textWidth(bounds.width), words = 18 + helpHeight.height
        let middle = SettingsRowLayout.middle(row: bounds.height, words: words, pictures: !row.pictures.isEmpty), top = (middle - words / 2).rounded()
        tile?.frame = NSRect(x: SettingsMetrics.cardRowInset + lead, y: (middle - SettingsMetrics.tile / 2).rounded(), width: SettingsMetrics.tile, height: SettingsMetrics.tile)
        label.frame = NSRect(x: textX - 2, y: top, width: text + 4, height: 18)
        help?.frame = NSRect(x: textX - 2, y: top + 18, width: text + 4, height: helpHeight.height)
        // A control that grew ("Confirm in the Dialog…") can leave its row's words one line more.
        if needed != bounds.height, let form = enclosingScrollView?.superview as? SettingsFormView { form.blockChangedHeight() }
    }

    override func draw(_ dirtyRect: NSRect) {
        guard drawsLine else { return }
        SettingsPalette.hairline.setFill()
        NSRect(x: 0, y: 0, width: bounds.width, height: 1).fill(using: .sourceOver)
    }

    // MARK: Pointer

    private var opensPage: SettingsPage? {
        if case .page(let page) = row.control { return page }
        return nil
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        hover(trackHover(.activeInKeyWindow))
    }
    override func mouseEntered(with event: NSEvent) { hover(true) }
    override func mouseExited(with event: NSEvent) { hover(false) }
    override func viewDidHide() {
        super.viewDidHide()
        hover(false)
    }
    private func hover(_ on: Bool) {
        if opensPage != nil, !lit { wash.fill = on ? SettingsPalette.hoveredRow : nil }
    }

    override func mouseDown(with event: NSEvent) {
        guard let page = opensPage else { return super.mouseDown(with: event) }
        wash.fill = SettingsPalette.chosenRow
        let up = window?.nextEvent(matching: [.leftMouseUp])
        wash.fill = nil
        if let up, bounds.contains(convert(up.locationInWindow, from: nil)) { context.nav.open(page) }
    }
    override var acceptsFirstResponder: Bool { opensPage != nil && NSApp.isFullKeyboardAccessEnabled }
    override var focusRingMaskBounds: NSRect { bounds }
    override func drawFocusRingMask() { bounds.insetBy(dx: 3, dy: 3).fill() }
    override func keyDown(with event: NSEvent) {
        if let page = opensPage, event.keyCode == 49 { context.nav.open(page) } else { super.keyDown(with: event) }
    }
    override func isAccessibilityElement() -> Bool { opensPage != nil }
    override func accessibilityRole() -> NSAccessibility.Role? { opensPage != nil ? .button : super.accessibilityRole() }
    override func accessibilityLabel() -> String? { opensPage != nil ? row.title : super.accessibilityLabel() }
    override func accessibilityPerformPress() -> Bool {
        guard let page = opensPage else { return false }
        context.nav.open(page)
        return true
    }

    // MARK: Light

    private var lit = false
    func light() {
        lit = true
        wash.fill = SettingsPalette.found
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.4) { [weak self] in
            guard let self else { return }
            let fade = CATransition()
            fade.duration = 0.5
            self.wash.layer?.add(fade, forKey: "fade")
            self.wash.fill = nil
            self.lit = false
        }
    }
}

extension NSView {
    /// A control's own size: what its content needs, or its frame's when it has no opinion.
    var fittingOrIntrinsicSize: NSSize {
        let s = intrinsicContentSize
        // A label cut to its own width, fractions off, drops letters from its middle.
        if self is NSTextField { return NSSize(width: s.width.rounded(.up) + 8, height: s.height) }
        return NSSize(width: s.width > 0 ? s.width : frame.width, height: s.height > 0 ? s.height : frame.height)
    }
}

/// A square of colour with a white glyph.
final class SettingsTileView: NSView {
    private let color: NSColor
    private let symbol: String
    init(symbol: String, color: NSColor) {
        self.color = color
        self.symbol = symbol
        super.init(frame: .zero)
        setAccessibilityElement(false)
    }
    required init?(coder: NSCoder) { fatalError() }
    override func draw(_ dirtyRect: NSRect) { Draw.tile(symbol, color, .white, in: bounds) }
}

/// Words in one of the palette's colours on lines `line` tall; with `lines` 0 on as many as they need.
@MainActor
func settingsLabel(_ text: String, _ size: CGFloat, _ line: CGFloat, _ weight: NSFont.Weight, _ color: NSColor, lines: Int = 1) -> NSTextField {
    let l = lines == 1 ? NSTextField(labelWithString: "") : NSTextField(wrappingLabelWithString: "")
    l.isSelectable = false
    l.attributedStringValue = NSAttributedString(string: text, attributes: settingsLook(size, line, weight, color, lines: lines))
    if lines == 1 { l.lineBreakMode = .byTruncatingTail }
    return l
}

func settingsLook(_ size: CGFloat, _ line: CGFloat, _ weight: NSFont.Weight, _ color: NSColor, lines: Int = 0) -> [NSAttributedString.Key: Any] {
    let style = NSMutableParagraphStyle()
    style.minimumLineHeight = line
    style.maximumLineHeight = line
    style.lineBreakMode = lines == 1 ? .byTruncatingTail : .byWordWrapping
    let font = NSFont.systemFont(ofSize: size, weight: weight)
    // A taller line puts its extra room over the words; half of it belongs under them.
    return [.font: font, .foregroundColor: color, .paragraphStyle: style, .baselineOffset: (line - (font.ascender - font.descender)) / 2]
}

/// Things side by side at a row's right end.
final class SettingsTrailing: NSView {
    private let parts: [NSView]
    init(_ parts: [NSView]) {
        self.parts = parts
        super.init(frame: .zero)
        parts.forEach(addSubview)
    }
    required init?(coder: NSCoder) { fatalError() }
    override var isFlipped: Bool { true }
    private var shown: [NSView] { parts.filter { !$0.isHidden } }
    override var intrinsicContentSize: NSSize {
        NSSize(width: shown.reduce(0) { $0 + $1.fittingOrIntrinsicSize.width } + CGFloat(max(0, shown.count - 1)) * 8, height: 24)
    }
    override func layout() {
        super.layout()
        var x: CGFloat = 0
        for v in shown {
            let s = v.fittingOrIntrinsicSize
            v.frame = NSRect(x: x, y: ((bounds.height - s.height) / 2).rounded(), width: s.width, height: s.height)
            x += s.width + 8
        }
    }
    func changed() {
        invalidateIntrinsicContentSize()
        needsLayout = true
        superview?.needsLayout = true
    }
}

/// One of the toolbar's right-hand buttons: its glyph and name, a switch, and a grip to drag it into order.
@MainActor
final class SettingsToolbarButtonRow: SettingsRowView {
    let button: ToolbarOptions.Button
    private let grip = SettingsGrip()
    private let backing = SettingsLayerView(fill: SettingsPalette.lifted)
    var lifted = false {
        didSet {
            guard lifted != oldValue else { return }
            lifted ? Glide.fadeIn(backing, 0.08) : Glide.fadeOut(backing, 0.15) {}
        }
    }
    fileprivate override var lead: CGFloat { 18 }

    init(button: ToolbarOptions.Button, context: SettingsContext) {
        self.button = button
        super.init(row: SettingsCatalog.toolbarRow(button), context: context)
        backing.alphaValue = 0
        addSubview(backing, positioned: .below, relativeTo: nil)
        grip.pressed = { [weak self] event in
            guard let self else { return }
            (self.superview as? SettingsCardView)?.drag(self, from: event)
        }
        grip.moved = { [weak self] by in
            guard let self, let at = context.store.settings.toolbar.order.firstIndex(of: self.button) else { return }
            context.change { $0.toolbar.move(self.button, to: at + by) }
        }
        grip.setAccessibilityLabel("Move \(button.title)")
        addSubview(grip)
    }
    required init?(coder: NSCoder) { fatalError() }

    override func layout() {
        super.layout()
        backing.frame = bounds
        grip.frame = NSRect(x: SettingsMetrics.cardRowInset - 4, y: 0, width: 16, height: bounds.height)
    }
}

/// The six dots a row is dragged by; ↑ and ↓ move it from the keyboard.
final class SettingsGrip: NSView {
    var pressed: (NSEvent) -> Void = { _ in }
    var moved: (Int) -> Void = { _ in }
    override func draw(_ dirtyRect: NSRect) {
        for i in -1...1 {
            for x in [6, 10] as [CGFloat] {
                Draw.box(NSRect(x: x - 1.2, y: bounds.midY + CGFloat(i) * 5 - 1.2, width: 2.4, height: 2.4), corner: 1.2, SettingsPalette.faint)
            }
        }
    }
    override func resetCursorRects() { addCursorRect(bounds, cursor: .openHand) }
    override func mouseDown(with event: NSEvent) { pressed(event) }
    override var mouseDownCanMoveWindow: Bool { false }
    override var acceptsFirstResponder: Bool { NSApp.isFullKeyboardAccessEnabled }
    override func keyDown(with event: NSEvent) {
        switch event.keyCode {
        case 126: moved(-1)
        case 125: moved(1)
        default: super.keyDown(with: event)
        }
    }
    override func isAccessibilityElement() -> Bool { true }
    override func accessibilityRole() -> NSAccessibility.Role? { .incrementor }
    override func accessibilityPerformIncrement() -> Bool { moved(1); return true }
    override func accessibilityPerformDecrement() -> Bool { moved(-1); return true }
}
