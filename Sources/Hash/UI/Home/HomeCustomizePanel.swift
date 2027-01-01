import AppKit

/// Customize New Tab: the corner button's panel, and a right-click's on the page. The space's background as pictures, and
/// a switch for each thing the page can show (HashCore HomeExtra).
@MainActor
enum HomeCustomizePanel {
    static let width: CGFloat = 320

    struct State {
        var extras: HomeExtrasData
        var background: HomeBackground?
        var palette: [NSColor]
        var wallpaper: URL?
    }

    /// `state` is read again after each change; `act` does what was picked, `addWebsite` asks for one.
    static func show(from anchor: NSView, at rect: NSRect? = nil, state: @escaping () -> State?, act: @escaping (HomeExtraAction) -> Void,
                     addWebsite: @escaping () -> Void, onClose: @escaping () -> Void) -> ListPopover {
        weak var shown: ListPopover?
        let panel = ListPopover(kind: "customize new tab", anchor: anchor, anchorRect: rect, side: rect == nil ? .above : .below, alignedRight: rect == nil,
                                search: nil, width: width, rows: { _ in
            guard let s = state() else { return [] }
            var rows: [ListPopover.Row] = []
            if !s.extras.isPrivate {
                let grid = HomeBackgroundGrid(state: s) { kind in
                    guard let kind else {
                        shown?.dismiss()
                        return act(.chooseBackgroundPicture)
                    }
                    act(.background(kind))
                }
                rows = [.heading("Background"), ListPopover.Row(view: grid, viewHeight: grid.frame.height), .separator]
            }
            rows.append(.heading("Show"))
            let choices = s.extras.choices
            for extra in choices.offered(isPrivate: s.extras.isPrivate) {
                rows.append(toggle(extra.title, symbol: extra.symbol, on: choices.shows(extra)) {
                    act(.toggle(extra))
                    // The sites' own rows come and go with them.
                    if extra == .sites { DispatchQueue.main.async { shown?.reload(keepingSelection: true) } }
                })
            }
            guard !s.extras.isPrivate else { return rows }
            if choices.sites {
                rows.append(toggle("Sites for This Profile Only", symbol: "square.stack", on: s.extras.ownSites) {
                    act(.ownSites)
                    DispatchQueue.main.async { shown?.reload(keepingSelection: true) }
                })
            }
            rows.append(.separator)
            rows.append(ListPopover.Row(title: "Add Website…", symbol: "plus", run: choices.pinnedSites.count >= FrequentSites.limit ? nil : {
                DispatchQueue.main.async(execute: addWebsite)
                return false
            }))
            return rows
        }, onClose: onClose)
        shown = panel
        panel.opensAtPointer = rect != nil
        panel.show()
        return panel
    }

    private static func toggle(_ title: String, symbol: String, on: Bool, change: @escaping () -> Void) -> ListPopover.Row {
        let control = SettingsSwitch(label: title)
        control.isOn = on
        control.changed = { _ in change() }
        return ListPopover.Row(title: title, symbol: symbol, trailing: .control(control)) {
            control.press()
            return true
        }
    }
}

/// The space's backgrounds, four across: each drawn small over its name, the one shown ringed; the last picks a picture.
private final class HomeBackgroundGrid: NSView {
    private static let across = 4, gap: CGFloat = 8, inset: CGFloat = 8

    override var isFlipped: Bool { true }

    /// `pick` gets the kind clicked, nil for Choose a Picture….
    init(state: HomeCustomizePanel.State, pick: @escaping (HomeBackground.Kind?) -> Void) {
        let width = HomeCustomizePanel.width - 2 * ListPopover.Metrics.inset
        super.init(frame: NSRect(x: 0, y: 0, width: width, height: 0))
        var kinds: [HomeBackground.Kind?] = HomeBackground.menuKinds
        if state.background?.hasPicture == true { kinds.append(.picture) }
        kinds.append(nil)
        let ticked = state.background?.ticked ?? .none
        let w = floor((width - 2 * Self.inset - CGFloat(Self.across - 1) * Self.gap) / CGFloat(Self.across))
        let size = NSSize(width: w, height: 44 + 19)
        var tiles: [HomeBackgroundTile] = []
        for (i, kind) in kinds.enumerated() {
            let file = kind == .wallpaper ? state.wallpaper : kind == .picture ? HomeBackgroundFiles.url(state.background?.file) : nil
            let tile = HomeBackgroundTile(kind: kind, file: file, palette: state.palette)
            tile.isOn = kind == ticked
            tile.onPress = { [weak self] in
                if kind != nil { self?.subviews.forEach { ($0 as? HomeBackgroundTile)?.isOn = $0 === tile } }
                pick(kind)
            }
            tile.frame = NSRect(x: Self.inset + CGFloat(i % Self.across) * (w + Self.gap), y: 4 + CGFloat(i / Self.across) * (size.height + 8), width: size.width, height: size.height)
            tiles.append(tile)
            addSubview(tile)
        }
        frame.size.height = (tiles.last?.frame.maxY ?? 0) + 6
    }

    required init?(coder: NSCoder) { fatalError() }
}

private final class HomeBackgroundTile: PressView {
    private static let corner: CGFloat = 8, pictureHeight: CGFloat = 44
    private let kind: HomeBackground.Kind?
    private let palette_: [NSColor]
    private var picture: CGImage? { didSet { needsDisplay = true } }
    var onPress: () -> Void = {}
    var isOn = false { didSet { if isOn != oldValue { needsDisplay = true } } }

    init(kind: HomeBackground.Kind?, file: URL?, palette: [NSColor]) {
        self.kind = kind
        palette_ = palette
        super.init(frame: .zero)
        toolTip = kind?.title ?? "Choose a Picture…"
        guard let file else { return }
        Task { [weak self] in
            let image = await Task.detached(priority: .userInitiated) { HomeBackgroundFiles.load(file, maxPixels: 240) }.value
            self?.picture = image
        }
    }

    required init?(coder: NSCoder) { fatalError() }

    override var ringCorner: CGFloat { Self.corner }
    override func press() { onPress() }
    override func accessibilityRole() -> NSAccessibility.Role? { kind == nil ? .button : .radioButton }
    override func accessibilityLabel() -> String? { toolTip }
    override func accessibilityValue() -> Any? { kind == nil ? nil : isOn ? 1 : 0 }

    override func draw(_ dirtyRect: NSRect) {
        guard let ctx = NSGraphicsContext.current?.cgContext else { return }
        let box = NSRect(x: 0, y: 0, width: bounds.width, height: Self.pictureHeight), ink = NSColor(palette.ink)
        // The ring stands off the picture, so it reads on any of them.
        let shown = isOn ? box.insetBy(dx: 4, dy: 4) : box
        let corner = isOn ? Self.corner - 3 : Self.corner
        ctx.saveGState()
        NSBezierPath(roundedRect: shown, xRadius: corner, yRadius: corner).addClip()
        ink.withAlphaComponent(hovered ? 0.13 : 0.08).setFill()
        shown.fill()
        // Pictures are drawn y up.
        ctx.translateBy(x: shown.minX, y: shown.maxY)
        ctx.scaleBy(x: 1, y: -1)
        if let kind, kind.isDrawn {
            HomeBackgroundArt.draw(kind, palette: palette_, in: ctx, size: shown.size)
        } else if let picture {
            HomeBackgroundArt.fill(picture, in: ctx, size: shown.size)
        }
        ctx.restoreGState()
        if kind == nil || kind == HomeBackground.Kind.none, let glyph = SidebarSymbols.image(kind == nil ? "plus" : "circle.slash", size: 14, weight: .regular) {
            let tinted = NSImage(size: glyph.size, flipped: false) { r in
                glyph.draw(in: r)
                ink.withAlphaComponent(0.6).set()
                r.fill(using: .sourceIn)
                return true
            }
            tinted.draw(in: NSRect(x: box.midX - glyph.size.width / 2, y: box.midY - glyph.size.height / 2, width: glyph.size.width, height: glyph.size.height),
                        from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
        }
        if isOn {
            let ring = NSBezierPath(roundedRect: box.insetBy(dx: 1, dy: 1), xRadius: Self.corner - 1, yRadius: Self.corner - 1)
            ring.lineWidth = 2
            SettingsPalette.main.setStroke()
            ring.stroke()
        } else {
            let edge = NSBezierPath(roundedRect: box.insetBy(dx: 0.5, dy: 0.5), xRadius: Self.corner - 0.5, yRadius: Self.corner - 0.5)
            ink.withAlphaComponent(hovered ? 0.28 : 0.10).setStroke()
            edge.stroke()
        }
        let middle = NSMutableParagraphStyle()
        middle.alignment = .center
        middle.lineBreakMode = .byTruncatingTail
        NSAttributedString(string: kind?.shortTitle ?? "Choose…", attributes: [
            .font: NSFont.systemFont(ofSize: 11, weight: isOn ? .medium : .regular),
            .foregroundColor: NSColor(isOn ? palette.title : palette.body), .paragraphStyle: middle,
        ]).draw(in: NSRect(x: -3, y: Self.pictureHeight + 4, width: bounds.width + 6, height: 15))
    }
}
