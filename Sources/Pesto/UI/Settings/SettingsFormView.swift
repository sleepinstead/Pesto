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
        AnyView(view
            .buttonStyle(SettingsButtonStyle())
            .environment(store).environment(bindings).environment(sync))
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
            let title = section.title.isEmpty ? nil : Self.label(section.title, size: 13, weight: .bold, color: .labelColor)
            let about = section.about.isEmpty ? nil : Self.label(section.about, size: 11, weight: .regular, color: .secondaryLabelColor)
            let note = section.note.isEmpty ? nil : Self.label(section.note, size: 11, weight: .regular, color: .secondaryLabelColor)
            let body: NSView
            if let hosted = section.hosted {
                body = SettingsBlockView(rootView: SettingsBlocks.view(hosted, context: context))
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

    static func label(_ text: String, size: CGFloat, weight: NSFont.Weight, color: NSColor) -> NSTextField {
        let l = NSTextField(wrappingLabelWithString: text)
        l.isSelectable = false
        l.font = .systemFont(ofSize: size, weight: weight)
        l.textColor = color
        return l
    }

    /// The settings as they are now, in every row; rows that hang on another come and go.
    func refresh(animated: Bool) {
        var moved = false
        for case let card as SettingsCardView in blocks.map(\.body) where card.refresh() { moved = true }
        guard moved else { return }
        guard animated, window != nil, !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion else { return layoutBlocks(animated: false) }
        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = 0.2
            ctx.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
            ctx.allowsImplicitAnimation = true
            layoutBlocks(animated: true)
        }
    }

    override func layout() {
        super.layout()
        scroll.frame = bounds
        layoutBlocks(animated: false)
    }

    func blockChangedHeight() { needsLayout = true }

    private func place(_ view: NSView, _ frame: NSRect, _ animated: Bool) {
        guard view.frame != frame else { return }
        if animated { view.animator().frame = frame } else { view.frame = frame }
    }

    private func layoutBlocks(animated: Bool) {
        // Shortcuts scrolls by itself.
        if fills, let block = blocks.first?.body {
            block.frame = bounds
            return document.setFrameSize(bounds.size)
        }
        let inset = SettingsMetrics.paneInset, width = SettingsMetrics.cardWidth, textX = inset + SettingsMetrics.cardRowInset
        guard bounds.width > 0 else { return }
        var y: CGFloat = SettingsMetrics.paneInset
        for (i, block) in blocks.enumerated() {
            if let title = block.title {
                // 24.5 pt from the card above to the title's middle, 13.5 from there to its own card.
                let centre = i == 0 ? y + 8 : y + 24.5
                place(title, NSRect(x: textX - 2, y: centre - 8, width: width - 20, height: 16), animated)
                y = centre + 13.5
                if let about = block.about {
                    let size = about.sizeThatFits(NSSize(width: width - 20, height: .greatestFiniteMagnitude))
                    place(about, NSRect(x: textX - 2, y: centre + 13.5, width: width - 20, height: size.height), animated)
                    y += size.height + 8
                }
            } else if i > 0 {
                y += SettingsMetrics.paneInset
            }
            let height: CGFloat
            if let card = block.body as? SettingsCardView {
                height = card.layoutRows(width: width, animated: animated)
            } else {
                height = (block.body as? SettingsBlockView)?.height(width: width) ?? 0
            }
            place(block.body, NSRect(x: inset, y: y, width: width, height: height), animated)
            y += height
            if let note = block.note {
                let size = note.sizeThatFits(NSSize(width: width - 20, height: .greatestFiniteMagnitude))
                place(note, NSRect(x: textX - 2, y: y + 8, width: width - 20, height: size.height), animated)
                y += 8 + size.height
            }
        }
        let height = max(y + SettingsMetrics.paneInset, bounds.height)
        place(document, NSRect(x: 0, y: 0, width: bounds.width, height: height), animated)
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

/// A SwiftUI block in the form, as tall as it wants to be.
final class SettingsBlockView: NSHostingView<AnyView> {
    required init(rootView: AnyView) {
        super.init(rootView: rootView)
        sizingOptions = [.intrinsicContentSize]
    }
    required init?(coder: NSCoder) { fatalError() }

    func height(width: CGFloat) -> CGFloat {
        if frame.width != width { setFrameSize(NSSize(width: width, height: max(1, frame.height))) }
        return max(1, intrinsicContentSize.height)
    }

    override func invalidateIntrinsicContentSize() {
        super.invalidateIntrinsicContentSize()
        var view = superview
        while let v = view {
            if let form = v as? SettingsFormView { return form.blockChangedHeight() }
            view = v.superview
        }
    }
}

/// A rounded card of rows.
@MainActor
final class SettingsCardView: SettingsLayerView {
    private var rows: [SettingsRowView] = []
    private let context: SettingsContext
    private var ordersToolbar = false

    init(section: SettingsSection, context: SettingsContext) {
        self.context = context
        super.init(fill: SettingsPalette.card, corner: SettingsMetrics.cardCorner, edge: SettingsPalette.cardEdge)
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
        rows.first { $0.row.title == title && !$0.isHidden } ?? (ordersToolbar && title == "Toolbar buttons" ? rows.first : nil)
    }

    /// Whether a row came or went.
    func refresh() -> Bool {
        let s = context.store.settings
        var moved = false
        for row in rows {
            let hidden = !row.row.shows(s)
            if row.isHidden != hidden {
                row.isHidden = hidden
                moved = true
            }
            row.refresh(s)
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
        for row in rows where !row.isHidden {
            row.drawsLine = y > 0
            let f = NSRect(x: 0, y: y, width: width, height: row.fullHeight)
            if row !== dragged, row.frame != f { if animated, row.frame.width > 0 { row.animator().frame = f } else { row.frame = f } }
            y += row.fullHeight
        }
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
        while let e = window.nextEvent(matching: [.leftMouseUp, .leftMouseDragged]), e.type == .leftMouseDragged {
            let y = min(max(convert(e.locationInWindow, from: nil).y - grip, 0), bounds.height - row.frame.height)
            row.setFrameOrigin(NSPoint(x: 0, y: y))
            let to = min(max(Int((y / SettingsMetrics.cardRowHeight).rounded()), 0), rows.count - 1)
            guard let from = rows.firstIndex(where: { $0 === row }), from != to else { continue }
            rows.insert(rows.remove(at: from), at: to)
            animateRows()
        }
        dragged = nil
        row.lifted = false
        animateRows()
        row.layer?.zPosition = 0
        if let to = rows.firstIndex(where: { $0 === row }) { context.change { $0.toolbar.move(row.button, to: to) } }
    }

    private func animateRows() {
        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = 0.16
            ctx.timingFunction = CAMediaTimingFunction(name: .easeOut)
            _ = layoutRows(width: bounds.width, animated: true)
        }
    }
}

/// One line of a card: a tile when it has one, its name, an ⓘ with what it does while the pointer is over the row, and its
/// control at the right.
@MainActor
class SettingsRowView: NSView {
    let row: SettingsRow
    fileprivate let context: SettingsContext
    fileprivate let label = NSTextField(labelWithString: "")
    private let info = NSImageView()
    private var tile: SettingsTileView?
    fileprivate var control: NSView?
    private var show: (AppSettings) -> Void = { _ in }
    private let wash = SettingsLayerView()
    var drawsLine = false { didSet { if drawsLine != oldValue { needsDisplay = true } } }

    /// How tall it stands: taller with pictures to pick from.
    var fullHeight: CGFloat { row.pictures.isEmpty ? SettingsMetrics.cardRowHeight : SettingsMetrics.pictureRowHeight }

    init(row: SettingsRow, context: SettingsContext) {
        self.row = row
        self.context = context
        super.init(frame: .zero)
        wantsLayer = true
        addSubview(wash)
        label.stringValue = row.title
        label.font = .systemFont(ofSize: 13)
        label.lineBreakMode = .byTruncatingTail
        addSubview(label)
        if let t = row.tile {
            let v = SettingsTileView(symbol: t.symbol, color: t.color.nsColor)
            addSubview(v)
            tile = v
        }
        if !row.help.isEmpty {
            info.image = NSImage(systemSymbolName: "info.circle", accessibilityDescription: nil)?.withSymbolConfiguration(.init(pointSize: 12, weight: .regular))
            info.contentTintColor = SettingsPalette.info
            info.alphaValue = 0
            info.toolTip = row.help
            label.toolTip = row.help
            addSubview(info)
        }
        makeControl()
        control.map(addSubview)
        control?.setAccessibilityHelp(row.help)
    }
    required init?(coder: NSCoder) { fatalError() }

    override var isFlipped: Bool { true }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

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
            control = SettingsButton(title) { context.actions.run(command, context) }
            if command == .copyVersion {
                let v = SettingsTrailing([Self.valueLabel(SettingsActions.version), control ?? NSView()])
                control = v
            }
        case .page:
            let v = NSImageView()
            v.image = NSImage(systemSymbolName: "chevron.right", accessibilityDescription: nil)?.withSymbolConfiguration(.init(pointSize: 11, weight: .semibold))
            v.contentTintColor = .tertiaryLabelColor
            v.setAccessibilityElement(false)
            v.frame.size = NSSize(width: 10, height: 14)
            control = v
        case .app(let app):
            (control, show) = SettingsAppControls.make(app, row: row, context: context)
        }
    }

    static func valueLabel(_ text: String) -> NSTextField {
        let l = NSTextField(labelWithString: text)
        l.font = .systemFont(ofSize: 13)
        l.textColor = .secondaryLabelColor
        l.alignment = .right
        l.lineBreakMode = .byTruncatingMiddle
        return l
    }

    func refresh(_ s: AppSettings) {
        show(s)
        let on = row.enabled(s)
        label.textColor = on ? .labelColor : .tertiaryLabelColor
        (control as? NSControl)?.isEnabled = on
        (control as? SettingsPressView)?.isEnabled = on
        (control as? SettingsPictureChoice)?.isEnabled = on
        needsLayout = true
    }

    override func layout() {
        super.layout()
        wash.frame = bounds
        // The name of a row with pictures stands where any other's does.
        let middle = row.pictures.isEmpty ? bounds.height / 2 : SettingsMetrics.cardRowHeight / 2
        var x = SettingsMetrics.cardRowInset
        if let tile {
            tile.frame = NSRect(x: x, y: middle - 10, width: 20, height: 20)
            x += 28
        }
        var right = bounds.width - SettingsMetrics.cardRowInset
        if let control {
            let size = control is NSImageView ? control.frame.size : control.fittingOrIntrinsicSize
            control.frame = NSRect(x: right - size.width, y: row.pictures.isEmpty ? (middle - size.height / 2).rounded() : 8, width: size.width, height: size.height)
            right -= size.width + 10
        }
        let wide = min(label.intrinsicContentSize.width.rounded(.up) + 6, right - x - (row.help.isEmpty ? 0 : 20))
        label.frame = NSRect(x: x - 2, y: (middle - 8).rounded(), width: wide, height: 16)
        info.frame = NSRect(x: x + wide, y: (middle - 7.5).rounded(), width: 15, height: 15)
    }

    override func draw(_ dirtyRect: NSRect) {
        guard drawsLine else { return }
        SettingsPalette.hairline.setFill()
        NSRect(x: SettingsMetrics.cardRowInset, y: 0, width: bounds.width - 2 * SettingsMetrics.cardRowInset, height: 0.5).fill(using: .sourceOver)
    }

    // MARK: Pointer

    private var opensPage: SettingsPage? {
        if case .page(let page) = row.control { return page }
        return nil
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        trackingAreas.filter { $0.owner === self }.forEach(removeTrackingArea)
        addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseEnteredAndExited, .activeInKeyWindow, .inVisibleRect], owner: self))
    }
    override func mouseEntered(with event: NSEvent) { hover(true) }
    override func mouseExited(with event: NSEvent) { hover(false) }
    override func viewDidHide() {
        super.viewDidHide()
        hover(false)
    }
    private func hover(_ on: Bool) {
        info.animator().alphaValue = on ? 1 : 0
        if opensPage != nil, !lit { wash.fill = on ? SettingsPalette.hoveredRow : nil }
    }

    override func mouseDown(with event: NSEvent) {
        guard let page = opensPage else { return super.mouseDown(with: event) }
        wash.fill = SettingsPalette.selectedRow
        let up = window?.nextEvent(matching: [.leftMouseUp])
        wash.fill = nil
        if let up, bounds.contains(convert(up.locationInWindow, from: nil)) { context.nav.open(page) }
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
        wash.fill = NSColor.controlAccentColor.withAlphaComponent(0.25)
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

/// Dia's 20 pt square of colour with a white glyph.
final class SettingsTileView: NSView {
    private let color: NSColor
    private let glyph: NSImage?
    init(symbol: String, color: NSColor) {
        self.color = color
        glyph = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)?
            .withSymbolConfiguration(.init(pointSize: 10, weight: .semibold).applying(.init(paletteColors: [.white])))
        super.init(frame: .zero)
        setAccessibilityElement(false)
    }
    required init?(coder: NSCoder) { fatalError() }
    override func draw(_ dirtyRect: NSRect) {
        color.setFill()
        NSBezierPath(roundedRect: bounds, xRadius: 5, yRadius: 5).fill()
        guard let glyph else { return }
        let scale = min(1, 14 / max(glyph.size.width, glyph.size.height)), size = NSSize(width: glyph.size.width * scale, height: glyph.size.height * scale)
        glyph.draw(in: NSRect(x: bounds.midX - size.width / 2, y: bounds.midY - size.height / 2, width: size.width, height: size.height))
    }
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
        NSSize(width: shown.reduce(0) { $0 + $1.fittingOrIntrinsicSize.width } + CGFloat(max(0, shown.count - 1)) * 10, height: 24)
    }
    override func layout() {
        super.layout()
        var x: CGFloat = 0
        for v in shown {
            let s = v.fittingOrIntrinsicSize
            v.frame = NSRect(x: x, y: ((bounds.height - s.height) / 2).rounded(), width: s.width, height: s.height)
            x += s.width + 10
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
    private let backing = SettingsLayerView()
    var lifted = false { didSet { backing.fill = lifted ? SettingsPalette.pressedButton : nil } }

    init(button: ToolbarOptions.Button, context: SettingsContext) {
        self.button = button
        super.init(row: SettingsCatalog.toolbarRow(button), context: context)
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
        grip.frame = NSRect(x: bounds.width - SettingsMetrics.cardRowInset - 16, y: bounds.midY - 12, width: 16, height: 24)
        if let control { control.setFrameOrigin(NSPoint(x: grip.frame.minX - 10 - control.frame.width, y: control.frame.minY)) }
    }
}

/// The ≡ a row is dragged by; ↑ and ↓ move it from the keyboard.
final class SettingsGrip: NSView {
    var pressed: (NSEvent) -> Void = { _ in }
    var moved: (Int) -> Void = { _ in }
    override func draw(_ dirtyRect: NSRect) {
        NSColor.tertiaryLabelColor.setFill()
        for i in -1...1 { NSRect(x: 2, y: bounds.midY - 0.5 + CGFloat(i) * 4, width: 12, height: 1).fill(using: .sourceOver) }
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
