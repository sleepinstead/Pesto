import AppKit

/// A flat tile of the site's panel: a page's button, an extension or Add. Pesto's own button, an icon in a rounded square.
class SiteTile: PressView {
    static let corner = ButtonSize.corner(height: SitePanel.Grid.side)
    private let glyph = NSImageView()
    private var glyphSize: CGFloat?
    private let name: String
    var onPress: () -> Void = {}
    /// Its edge ringed: ⌘E's picker is on it (bug-709).
    var ringed = false { didSet { if ringed != oldValue { needsDisplay = true } } }

    init(name: String, symbol: String? = nil, help: String? = nil) {
        self.name = name
        super.init(frame: .zero)
        wantsLayer = true
        layer?.cornerRadius = Self.corner
        layer?.cornerCurve = .continuous
        addSubview(glyph)
        toolTip = help ?? name
        if let symbol { setGlyph(SidebarSymbols.image(symbol, size: 18, weight: .regular)) }
    }

    required init?(coder: NSCoder) { fatalError() }

    /// `size` fits a picture; a symbol keeps its own.
    func setGlyph(_ image: NSImage?, size: CGFloat? = nil) {
        glyph.image = image
        glyph.contentTintColor = size == nil ? .labelColor : nil
        glyph.imageScaling = size == nil ? .scaleNone : .scaleProportionallyUpOrDown
        glyphSize = size
        needsLayout = true
    }

    override var ringCorner: CGFloat { Self.corner }
    override func press() { onPress() }
    override func accessibilityRole() -> NSAccessibility.Role? { .button }
    override func accessibilityLabel() -> String? { name }
    override func accessibilityValue() -> Any? { ringed ? "Selected" : nil }

    override var wantsUpdateLayer: Bool { true }
    override func updateLayer() {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        layer?.backgroundColor = NSColor(palette.ink).withAlphaComponent(pressed ? 0.18 : hovered ? 0.13 : 0.08).cgColor
        layer?.borderWidth = ringed ? 2 : 0
        layer?.borderColor = NSColor(palette.main).cgColor
        CATransaction.commit()
    }

    override func layout() {
        super.layout()
        glyph.frame = glyphSize.map { NSRect(x: (bounds.width - $0) / 2, y: (bounds.height - $0) / 2, width: $0, height: $0) } ?? bounds
    }
}

/// An extension: a click runs it, the pin at its corner puts it on the toolbar or takes it off.
final class SiteExtensionTile: SiteTile {
    let pin: SitePin
    /// The extension's right-click menu, as its toolbar button's (bug-1769).
    var contextMenu: (() -> NSMenu)?
    private var shownIcon: NSImage??

    init(name: String, pinned: Bool) {
        pin = SitePin(pinned: pinned)
        super.init(name: name)
        pin.isHidden = !pinned
        pin.onLeave = { [weak self] in self?.showPin() }
    }

    required init?(coder: NSCoder) { fatalError() }

    /// The extension's icon as it is now, else the puzzle piece.
    func show(icon: NSImage?) {
        guard shownIcon.map({ $0 !== icon }) ?? true else { return }
        shownIcon = .some(icon)
        if let icon { setGlyph(icon, size: 20) } else { setGlyph(SidebarSymbols.image("puzzlepiece.extension", size: 17, weight: .regular)) }
    }

    override func menu(for event: NSEvent) -> NSMenu? { contextMenu?() }

    private func showPin() { pin.isHidden = !(pin.pinned || hovered || pin.hovered) }
    override func mouseEntered(with event: NSEvent) { super.mouseEntered(with: event); showPin() }
    override func mouseExited(with event: NSEvent) {
        super.mouseExited(with: event)
        // Onto the pin, which hangs over the corner: it says so itself first or a moment later.
        if pin.convert(pin.bounds, to: nil).contains(event.locationInWindow) { return }
        showPin()
    }
}

/// The pin at a tile's corner: ink on the toolbar, grey while the pointer is on the tile.
final class SitePin: PressView {
    static let size: CGFloat = 16
    let pinned: Bool
    var onPress: () -> Void = {}
    var onLeave: () -> Void = {}

    init(pinned: Bool) {
        self.pinned = pinned
        super.init(frame: NSRect(x: 0, y: 0, width: Self.size, height: Self.size))
        toolTip = pinned ? "Unpin from Toolbar" : "Pin to Toolbar"
    }

    required init?(coder: NSCoder) { fatalError() }

    override var ringCorner: CGFloat { Self.size / 2 }
    override func press() { onPress() }
    override func accessibilityRole() -> NSAccessibility.Role? { .button }
    override func accessibilityLabel() -> String? { toolTip }
    override func mouseExited(with event: NSEvent) { super.mouseExited(with: event); onLeave() }

    override func draw(_ dirtyRect: NSRect) {
        let grey = palette.isDark ? NSColor(white: hovered ? 0.52 : 0.42, alpha: 1) : NSColor(white: hovered ? 0.42 : 0.52, alpha: 1)
        (pinned ? NSColor(palette.main) : grey).setFill()
        NSBezierPath(ovalIn: bounds).fill()
        guard let glyph = NSImage(systemSymbolName: "pin.fill", accessibilityDescription: nil)?
            .withSymbolConfiguration(.init(pointSize: 8, weight: .semibold).applying(.init(paletteColors: [pinned ? NSColor(palette.mainInk) : .white]))) else { return }
        glyph.draw(in: NSRect(x: (bounds.midX - glyph.size.width / 2), y: bounds.midY - glyph.size.height / 2, width: glyph.size.width, height: glyph.size.height),
                   from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
    }
}

/// Tiles four across, a row of the panel's list.
final class SiteTileGrid: NSView {
    override var isFlipped: Bool { true }

    init(_ tiles: [SiteTile]) {
        super.init(frame: NSRect(x: 0, y: 0, width: SitePanel.Grid.rowWidth, height: SitePanel.Grid.height(count: tiles.count)))
        for (i, tile) in tiles.enumerated() {
            tile.frame = SitePanel.Grid.frame(i)
            addSubview(tile)
        }
        // Over the tiles, whose corners they hang from.
        for case let tile as SiteExtensionTile in tiles {
            tile.pin.setFrameOrigin(NSPoint(x: tile.frame.maxX - SitePin.size + 4, y: tile.frame.maxY - SitePin.size + 4))
            addSubview(tile.pin)
        }
    }

    required init?(coder: NSCoder) { fatalError() }
}
