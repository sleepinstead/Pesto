import AppKit
import SwiftUI

/// The command bar (⌘T, ⌘L): the home page's search box, floating over the page. A tall field with the box's arrow at its
/// end, then the rows (CommandBarList). It draws what CommandBarController holds and nothing of its own.
@MainActor
final class CommandBarView: NSView {
    static func height(forRows n: Int) -> CGFloat { CommandBarLayout.height(rows: n) }

    private let controller: CommandBarController
    private let favicons: FaviconCache
    private let text: CommandTextField
    private let list: CommandBarList
    /// The bar itself: the whole view, or, over a page's toolbar, less the room for the shadow.
    let body = FlippedView()
    /// Under the suggestions of a page's toolbar, cut out where they are: the glass is see-through.
    private let dropShadow = CALayer()
    private let shadowCut = CAShapeLayer()
    private let blur = NSVisualEffectView()
    /// Over the blur, under the field and the rows.
    private let chrome = FlippedView()
    private let shape = CAShapeLayer()
    /// The rim, brighter along the top as if lit from there.
    private let rim = CAGradientLayer()
    private let edge = CAShapeLayer()
    /// The toolbar's address box, under the field, when the bar edits the address there.
    private let box = CommandBarColorView(corner: 8)
    private let glyph = NSImageView()
    /// The site or list Tab scoped the bar to, before the field.
    private let scope = CommandBarScopeChip()
    /// "Search YouTube ⇥" at the field's end while Tab offers it.
    private let hint = NSTextField(labelWithString: "")
    /// Opens the picked row, as Return does; the home box's button.
    private let go = SendButton()
    private let close = CommandBarIconButton(symbol: "xmark", size: 11, label: "Close")
    private let observation = ObservationGate()
    /// Opened from the sidebar's address: over that field, not in the window's middle.
    private var compact = false
    /// Opened from a page's toolbar: the field in its address box, the rows in a panel under it.
    private var toolbar: CommandBarDeveloperInput?
    /// The card ⌥⌘N opens (bug-337): the bar is the whole Little Window, with a ✕ at the field's end.
    var card: CommandBarCard? { didSet { scheduleSync(); needsLayout = true } }
    /// The field ends in the ✕ outside a card too: a Little Window's bar (LittleCard.barHasClose).
    var closable = false { didSet { scheduleSync(); needsLayout = true } }

    init(controller: CommandBarController, favicons: FaviconCache) {
        self.controller = controller
        self.favicons = favicons
        text = CommandTextField(controller: controller)
        list = CommandBarList(controller: controller, favicons: favicons)
        super.init(frame: .zero)
        wantsLayer = true
        body.wantsLayer = true
        body.layer?.mask = shape
        dropShadow.shadowColor = NSColor.black.cgColor
        dropShadow.shadowRadius = 12
        dropShadow.shadowOffset = CGSize(width: 0, height: 6)
        shadowCut.fillRule = .evenOdd
        dropShadow.mask = shadowCut
        layer?.addSublayer(dropShadow)
        addSubview(body)
        blur.material = .menu
        blur.blendingMode = .behindWindow
        blur.state = .active
        chrome.wantsLayer = true
        edge.fillColor = nil
        edge.lineWidth = 1
        edge.strokeColor = NSColor.black.cgColor
        rim.mask = edge
        rim.zPosition = 10
        body.layer?.addSublayer(rim)
        go.title = "Open"
        go.toolTip = "Open"
        go.onPress = { [weak controller] in controller?.commit() }
        glyph.wantsLayer = true
        glyph.layer?.cornerRadius = 3
        glyph.layer?.cornerCurve = .continuous
        glyph.layer?.masksToBounds = true
        hint.font = .systemFont(ofSize: CommandBarLayout.detailText)
        hint.textColor = ListPanelInk.quiet
        close.onPress = { [weak controller] in controller?.close() }
        for v in [blur, chrome, box, glyph, scope, text.field, hint, go, close, list] as [NSView] { body.addSubview(v) }
        sync()
    }

    required init?(coder: NSCoder) { fatalError() }

    override var isFlipped: Bool { true }
    private var dark: Bool { effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        sync()
    }

    /// ⌥⌘⌫ in the bar's panel (bug-779): the picked row leaves the history, when it is a visited page's.
    func deleteSelectedSuggestion() { controller.delete() }

    /// The bar as the controller holds it now, before its panel orders in (bug-1442): left to the next turn, the panel's
    /// first frame drew the layout it last had.
    func applyBeforeShowing() { sync() }

    private func scheduleSync() { observation.schedule { [weak self] in self?.sync() } }

    private func sync() {
        observation.track({ effectiveAppearance.performAsCurrentDrawingAppearance { apply() } }) { [weak self] in self?.sync() }
    }

    private func apply() {
        let c = controller
        compact = c.compact && card == nil
        toolbar = card == nil && !compact ? c.developer : nil
        text.update()
        text.setFont(toolbar?.font ?? .systemFont(ofSize: compact ? CGFloat(SidebarAddressPanel.fontSize) : CommandBarLayout.fieldText))
        // The box is the toolbar's colour, which may be light while the Mac is dark.
        let inBox = toolbar.flatMap { NSAppearance(named: $0.light ? .aqua : .darkAqua) }
        for v in [text.field, hint, scope] as [NSView] { v.appearance = inBox }
        dropShadow.isHidden = toolbar == nil || c.rowPlaces == 0
        dropShadow.shadowOpacity = dark ? 0.45 : 0.22
        box.isHidden = toolbar == nil
        box.color = toolbar?.fill
        list.detached = toolbar != nil
        chrome.layer?.backgroundColor = NSColor(DialogPalette(dark: dark).barGlass).cgColor
        rim.colors = (dark ? [NSColor(white: 1, alpha: 0.26), NSColor(white: 1, alpha: 0.10)] : [NSColor(white: 0, alpha: 0.08), NSColor(white: 0, alpha: 0.16)]).map(\.cgColor)
        close.isHidden = card == nil && !closable
        go.isHidden = compact || toolbar != nil || !close.isHidden
        go.light = !dark
        go.enabled = !c.query.trimmingCharacters(in: .whitespaces).isEmpty || c.selectedIndex > 0
        scope.isHidden = c.scope == nil
        scope.title = c.scope?.name ?? ""
        let offered = c.offeredScopeHint
        hint.isHidden = offered == nil
        hint.stringValue = offered.map { "\($0.text)  \($0.showsSpace ? "⇥ or Space" : "⇥")" } ?? ""
        applyGlyph()
        list.apply()
        needsLayout = true
    }

    /// What Return does: the picked row's icon, a magnifier before anything is typed.
    private func applyGlyph() {
        glyph.layer?.masksToBounds = false
        if let toolbar {
            glyph.imageScaling = .scaleNone
            glyph.image = toolbar.glyph
            glyph.contentTintColor = toolbar.glyphTint
            return
        }
        let c = controller, items = c.result.items
        let previewing = c.previewText != nil && items.indices.contains(c.selectedIndex)
        let row = previewing ? items[c.selectedIndex] : items.first
        let typed = c.query.trimmingCharacters(in: .whitespaces)
        let shown = CommandBarGlyph.resolve(
            editingURL: c.mode == .editURL && c.scope == nil, untouched: !previewing && (typed.isEmpty || typed == c.openedPrefill),
            scoped: c.scope != nil && c.scope != .actions, pageFaviconKey: c.openedPrefill.flatMap(FaviconKey.sectionKey(for:)),
            row: row.map { ($0.faviconKey, $0.symbol) }, hasFavicon: { [favicons] in favicons.image(forKey: $0) != nil })
        switch shown {
        case .favicon(let key):
            FaviconMarks.show(favicons.image(forKey: key), in: glyph, dark: dark)
            glyph.layer?.masksToBounds = true
        case .symbol(let name):
            glyph.imageScaling = .scaleNone
            glyph.image = SidebarSymbols.image(name, size: compact ? 13 : 18)
            glyph.contentTintColor = ListPanelInk.symbol
        }
    }

    override func layout() {
        super.layout()
        // Laid out at once: Core Animation would play the outline's move to a new size as the bar appears (bug-1442).
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        defer { CATransaction.commit() }
        let room = toolbar == nil ? 0 : CGFloat(ToolbarAddressPanel.shadowRoom)
        let b = NSRect(x: 0, y: 0, width: max(0, bounds.width - 2 * room), height: max(0, bounds.height - room))
        body.frame = b.offsetBy(dx: room, dy: 0)
        let row = toolbar?.inputHeight ?? (compact ? CGFloat(SidebarAddressPanel.inputHeight) : CommandBarLayout.field)
        // The glass: the whole bar, or under the toolbar's address box the rows alone.
        let listY = toolbar == nil ? row : row + CGFloat(ToolbarAddressPanel.gap)
        let glass = toolbar == nil ? b : NSRect(x: 0, y: listY, width: b.width, height: max(0, b.height - listY))
        let field = toolbar.map { NSRect(x: $0.boxX, y: 0, width: $0.boxWidth, height: row) } ?? NSRect(x: 0, y: 0, width: b.width, height: row)
        blur.frame = glass
        chrome.frame = glass
        box.frame = field
        shape.frame = b
        edge.frame = b
        rim.frame = b
        rim.startPoint = CGPoint(x: 0.5, y: 0)
        rim.endPoint = CGPoint(x: 0.5, y: min(1, 120 / max(1, b.height)))
        let corner = toolbar == nil ? CommandBarLayout.corner : CGFloat(ToolbarAddressPanel.corner)
        let outline = CGMutablePath()
        outline.addPath(Self.outline(glass, top: card?.top ?? corner, bottom: card?.bottom ?? corner))
        if toolbar != nil { outline.addPath(Self.outline(field, top: 8, bottom: 8)) }
        shape.path = outline
        dropShadow.frame = bounds
        shadowCut.frame = bounds
        var move = CGAffineTransform(translationX: room, y: 0)
        let under = Self.outline(glass, top: corner, bottom: corner).copy(using: &move)
        dropShadow.shadowPath = under
        let cut = CGMutablePath()
        // Not over the toolbar: only from the suggestions' top edge down.
        cut.addRect(CGRect(x: 0, y: glass.minY, width: bounds.width, height: max(0, bounds.height - glass.minY)))
        if let under { cut.addPath(under) }
        shadowCut.path = cut
        edge.path = Self.outline(glass.insetBy(dx: 0.5, dy: 0.5), top: (card?.top ?? corner) - 0.5, bottom: (card?.bottom ?? corner) - 0.5)
        let mid = row / 2
        let side: CGFloat = toolbar == nil ? (showsFavicon ? (compact ? 16 : 20) : 24) : 22
        glyph.frame = NSRect(x: (toolbar.map { $0.boxX + $0.glyphCenterX } ?? (compact ? 26 : CommandBarLayout.glyphCenterX)) - side / 2, y: mid - side / 2, width: side, height: side)
        var right = field.maxX - (toolbar == nil ? 14 : CGFloat(AddressControls.textInset))
        if !close.isHidden {
            close.frame = NSRect(x: b.width - 12 - 24, y: mid - 12, width: 24, height: 24)
            right = close.frame.minX - 8
        }
        if !go.isHidden {
            let d = RiseLayout.buttonHeight
            go.frame = NSRect(x: b.width - 15 - d, y: mid - d / 2, width: d, height: d)
            right = go.frame.minX - 12
        }
        if !hint.isHidden {
            let s = hint.fittingSize
            hint.frame = NSRect(x: right - ceil(s.width), y: (mid - s.height / 2).rounded(), width: ceil(s.width), height: s.height)
            right = hint.frame.minX - 12
        }
        var x = toolbar.map { $0.boxX + $0.textX - 2 } ?? (compact ? 41 : CommandBarLayout.textX) - 2
        if !scope.isHidden {
            scope.frame = NSRect(x: x, y: mid - 13, width: scope.fittingWidth, height: 26)
            x = scope.frame.maxX + 8
        }
        let h = ceil(text.field.intrinsicContentSize.height)
        text.field.frame = NSRect(x: x, y: (mid - h / 2).rounded(), width: max(0, right - x), height: h)
        list.frame = NSRect(x: 0, y: listY, width: b.width, height: list.fullHeight)
    }

    /// A press on the shadow is one outside the bar.
    override func mouseDown(with event: NSEvent) {
        guard toolbar != nil, shape.path?.contains(body.convert(event.locationInWindow, from: nil)) == false else { return super.mouseDown(with: event) }
        controller.close()
    }

    private var showsFavicon: Bool { glyph.imageScaling != .scaleNone }

    /// The Mac's smooth corners, the lower ones apart from the upper ones, in top-down coordinates.
    private static func outline(_ r: CGRect, top: CGFloat, bottom: CGFloat) -> CGPath {
        guard r.width > 0, r.height > 0 else { return CGPath(rect: .zero, transform: nil) }
        let most = min(r.width, r.height) / 2
        let radii = RectangleCornerRadii(topLeading: min(max(0, top), most), bottomLeading: min(max(0, bottom), most),
                                         bottomTrailing: min(max(0, bottom), most), topTrailing: min(max(0, top), most))
        return UnevenRoundedRectangle(cornerRadii: radii, style: .continuous).path(in: r).cgPath
    }
}

/// The card ⌥⌘N opens (bug-337), as the Little Window lays it out: the bar's upper corners (the window's) and its lower ones
/// (the window's too while the bar fills the card).
struct CommandBarCard: Equatable {
    var top: CGFloat
    var bottom: CGFloat
}

/// "YouTube" before the field while the bar searches one site, the open tabs or the actions.
final class CommandBarScopeChip: NSView {
    private let label = NSTextField(labelWithString: "")
    var title = "" { didSet { label.stringValue = title; needsLayout = true } }
    var fittingWidth: CGFloat { ceil(label.fittingSize.width) + 16 }

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        layer?.cornerRadius = 7
        layer?.cornerCurve = .continuous
        label.font = .systemFont(ofSize: ListPanelLayout.rowText, weight: .medium)
        label.textColor = .labelColor
        addSubview(label)
    }

    required init?(coder: NSCoder) { fatalError() }

    override var wantsUpdateLayer: Bool { true }
    override func updateLayer() { layer?.backgroundColor = ListPanelInk.ink(dark: 0.12, light: 0.07).cgColor }

    override func layout() {
        super.layout()
        let s = label.fittingSize
        label.frame = NSRect(x: 8, y: ((bounds.height - s.height) / 2).rounded(), width: ceil(s.width), height: s.height)
    }
}

/// A small symbol that is a button: the ✕ of a Little Window's bar and of a row. A faint square under the pointer.
final class CommandBarIconButton: NSView {
    var onPress: () -> Void = {}
    private let image = NSImageView()
    private var hovered = false { didSet { if hovered != oldValue { needsDisplay = true } } }

    init(symbol: String, size: CGFloat, label: String) {
        super.init(frame: .zero)
        wantsLayer = true
        layer?.cornerCurve = .continuous
        image.image = SidebarSymbols.image(symbol, size: size, weight: .medium)
        image.imageScaling = .scaleNone
        image.contentTintColor = ListPanelInk.symbol
        addSubview(image)
        toolTip = label
        setAccessibilityElement(true)
        setAccessibilityRole(.button)
        setAccessibilityLabel(label)
    }

    required init?(coder: NSCoder) { fatalError() }

    override var wantsUpdateLayer: Bool { true }
    override func updateLayer() { layer?.backgroundColor = hovered ? ListPanelInk.ink(dark: 0.12, light: 0.07).cgColor : nil }
    override func layout() { super.layout(); image.frame = bounds; layer?.cornerRadius = ButtonSize.corner(height: bounds.height) }
    override var isHidden: Bool { didSet { if isHidden { hovered = false } } }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        for t in trackingAreas where t.owner === self { removeTrackingArea(t) }
        addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect], owner: self))
    }
    override func mouseEntered(with event: NSEvent) { hovered = true }
    override func mouseExited(with event: NSEvent) { hovered = false }
    override func mouseDown(with event: NSEvent) {}
    override func mouseUp(with event: NSEvent) { if bounds.contains(convert(event.locationInWindow, from: nil)) { onPress() } }
    override func accessibilityPerformPress() -> Bool { onPress(); return true }
}
