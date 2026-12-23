import AppKit

/// The Add pop-up's tiles, drawn as Dia draws them: small stickers with a white edge, a name under each.
@MainActor
enum AddTileArt {
    static func image(_ tile: AddPanelList.Tile) -> NSImage {
        NSImage(size: NSSize(width: 84, height: 56), flipped: true) { r in
            let shadow = NSShadow()
            shadow.shadowColor = NSColor.black.withAlphaComponent(0.35)
            shadow.shadowBlurRadius = 5
            shadow.shadowOffset = NSSize(width: 0, height: -1)
            let mid = NSPoint(x: r.midX, y: r.midY)
            func sticker(_ rect: NSRect, _ radius: CGFloat, fill: NSColor) {
                NSGraphicsContext.saveGraphicsState()
                shadow.set()
                NSColor.white.setFill()
                NSBezierPath(roundedRect: rect.insetBy(dx: -2, dy: -2), xRadius: radius + 2, yRadius: radius + 2).fill()
                NSGraphicsContext.restoreGraphicsState()
                fill.setFill()
                NSBezierPath(roundedRect: rect, xRadius: radius, yRadius: radius).fill()
            }
            let dark = NSColor(white: 0.235, alpha: 1)
            switch tile {
            case .webpage:
                let tilt = NSAffineTransform()
                tilt.translateX(by: mid.x, yBy: mid.y)
                tilt.rotate(byDegrees: -1.2)
                tilt.concat()
                sticker(NSRect(x: -34.5, y: -12.5, width: 69, height: 25), 4.5, fill: dark)
                ("https://" as NSString).draw(at: NSPoint(x: -29, y: -7.5), withAttributes: [
                    .font: NSFont.systemFont(ofSize: 11.5), .foregroundColor: NSColor(white: 0.62, alpha: 1)])
            case .note:
                book(NSRect(x: mid.x - 23, y: mid.y - 23, width: 46, height: 43.5))
            case .capture:
                let frame = NSRect(x: mid.x - 27, y: mid.y - 18, width: 54, height: 36)
                sticker(frame, 6, fill: dark)
                let area = NSBezierPath(roundedRect: frame.insetBy(dx: 8, dy: 7), xRadius: 2, yRadius: 2)
                area.setLineDash([4, 3], count: 2, phase: 2)
                area.lineWidth = 1.4
                NSColor(white: 0.86, alpha: 1).setStroke()
                area.stroke()
                let cross = NSBezierPath()
                let c = NSPoint(x: frame.maxX - 8, y: frame.maxY - 7)
                cross.move(to: NSPoint(x: c.x - 5, y: c.y)); cross.line(to: NSPoint(x: c.x + 5, y: c.y))
                cross.move(to: NSPoint(x: c.x, y: c.y - 5)); cross.line(to: NSPoint(x: c.x, y: c.y + 5))
                cross.lineWidth = 1.6
                NSColor.white.setStroke()
                cross.stroke()
            }
            return true
        }
    }

    /// Dia's open book: a white edge that dips at the spine, a dark cover, two written pages and a ribbon.
    private static func book(_ r: NSRect) {
        let mid = r.midX
        func open(_ r: NSRect, _ radius: CGFloat, dip: CGFloat) -> NSBezierPath {
            let p = NSBezierPath()
            p.move(to: NSPoint(x: mid, y: r.minY + dip))
            p.curve(to: NSPoint(x: mid + 6, y: r.minY), controlPoint1: NSPoint(x: mid + 1.5, y: r.minY + dip), controlPoint2: NSPoint(x: mid + 3, y: r.minY))
            p.appendArc(from: NSPoint(x: r.maxX, y: r.minY), to: NSPoint(x: r.maxX, y: r.maxY), radius: radius)
            p.appendArc(from: NSPoint(x: r.maxX, y: r.maxY), to: NSPoint(x: r.minX, y: r.maxY), radius: radius)
            p.appendArc(from: NSPoint(x: r.minX, y: r.maxY), to: NSPoint(x: r.minX, y: r.minY), radius: radius)
            p.appendArc(from: NSPoint(x: r.minX, y: r.minY), to: NSPoint(x: r.maxX, y: r.minY), radius: radius)
            p.line(to: NSPoint(x: mid - 6, y: r.minY))
            p.curve(to: NSPoint(x: mid, y: r.minY + dip), controlPoint1: NSPoint(x: mid - 3, y: r.minY), controlPoint2: NSPoint(x: mid - 1.5, y: r.minY + dip))
            p.close()
            return p
        }
        let ribbon = NSRect(x: mid - 1.8, y: r.maxY - 5, width: 3.4, height: 6.6)
        NSGraphicsContext.saveGraphicsState()
        let glow = NSShadow()
        glow.shadowColor = NSColor.black.withAlphaComponent(0.35)
        glow.shadowBlurRadius = 5
        glow.shadowOffset = NSSize(width: 0, height: -1)
        glow.set()
        NSColor.white.setFill()
        let edge = open(r, 8, dip: 1.8)
        edge.append(NSBezierPath(roundedRect: ribbon.insetBy(dx: -1.8, dy: -1.8), xRadius: 2.4, yRadius: 2.4))
        edge.windingRule = .nonZero
        edge.fill()
        NSGraphicsContext.restoreGraphicsState()
        NSColor(white: 0.21, alpha: 1).setFill()
        open(r.insetBy(dx: 2, dy: 2), 6.4, dip: 1.8).fill()
        // The pages under the open one, then the open one.
        let page = NSRect(x: r.minX + 3.2, y: r.minY + 3.2, width: r.width - 6.4, height: r.height - 7.6)
        NSColor(srgbRed: 0.80, green: 0.78, blue: 0.74, alpha: 1).setFill()
        open(page.offsetBy(dx: 0, dy: 1.6), 5, dip: 1.6).fill()
        NSColor(srgbRed: 0.965, green: 0.955, blue: 0.935, alpha: 1).setFill()
        let paper = open(page, 5, dip: 1.6)
        paper.fill()
        NSGraphicsContext.saveGraphicsState()
        paper.addClip()
        NSGradient(colors: [NSColor.black.withAlphaComponent(0), .black.withAlphaComponent(0.13), .black.withAlphaComponent(0)])?
            .draw(in: NSRect(x: mid - 3, y: page.minY, width: 6, height: page.height), angle: 0)
        NSGraphicsContext.restoreGraphicsState()
        // Handwriting: each line a few words of uneven length.
        NSColor(white: 0.18, alpha: 0.8).setFill()
        let lines: [[[CGFloat]]] = [[[5, 3.4, 2.6], [6, 1.6, 2.6], [3, 2, 3], [2.4, 3.4], [], [3.4, 2.4, 4.4], [4, 4.6]],
                                    [[2.4, 2.2], [], [6.4, 3], [2, 5, 3.6], [3.4, 3], [2.4, 3, 5], [5.6]]]
        for (side, text) in lines.enumerated() {
            for (i, words) in text.enumerated() {
                var x = side == 0 ? r.minX + 6.8 : mid + 3.8
                for w in words {
                    NSBezierPath(roundedRect: NSRect(x: x, y: r.minY + 7 + CGFloat(i) * 3.75, width: w, height: 1.15), xRadius: 0.5, yRadius: 0.5).fill()
                    x += w + 0.9
                }
            }
        }
        NSColor(srgbRed: 0.33, green: 0.20, blue: 0.22, alpha: 1).setFill()
        NSBezierPath(rect: ribbon).fill()
    }
}

/// The tiles in a row, four to its width as in Dia, with ••• for the page's own actions at the top right.
@MainActor
final class AddTilesView: NSView {
    static let height: CGFloat = 118
    private let tiles: [AddTileView]
    private let more: ListPopoverRowButton
    /// The tile the arrows are on.
    private(set) var picked: Int? { didSet { for (i, t) in tiles.enumerated() { t.picked = i == picked } } }

    init(width: CGFloat, tiles: [AddPanelList.Tile], more: @escaping (NSView) -> Void, run: @escaping (AddPanelList.Tile) -> Void) {
        self.tiles = tiles.map { tile in AddTileView(tile) { run(tile) } }
        self.more = ListPopoverRowButton(symbol: "ellipsis", help: "More", run: more)
        super.init(frame: NSRect(x: 0, y: 0, width: width, height: Self.height))
        let pitch = (width - 12) / 4
        for (i, t) in self.tiles.enumerated() {
            t.frame = NSRect(x: 6 + CGFloat(i) * pitch, y: 20, width: pitch, height: 90)
            addSubview(t)
        }
        self.more.frame = NSRect(x: width - 36, y: 0, width: 24, height: 24)
        addSubview(self.more)
    }

    required init?(coder: NSCoder) { fatalError() }

    override var isFlipped: Bool { true }

    /// The field's arrows and Return while the tiles show. False leaves the key to the field.
    func command(_ selector: Selector) -> Bool {
        let step: AddPanelList.Step
        switch selector {
        case #selector(NSResponder.moveDown(_:)): step = .down
        case #selector(NSResponder.moveUp(_:)): step = .up
        case #selector(NSResponder.moveLeft(_:)) where picked != nil: step = .left
        case #selector(NSResponder.moveRight(_:)) where picked != nil: step = .right
        case #selector(NSResponder.insertTab(_:)): step = .next
        case #selector(NSResponder.insertBacktab(_:)): step = .previous
        case #selector(NSResponder.insertNewline(_:)):
            if let picked { tiles[picked].run() }
            return true
        default: return false
        }
        picked = AddPanelList.moved(from: picked, step, count: tiles.count)
        return true
    }
}

/// One tile: it grows a little under the pointer, and shrinks while pressed.
@MainActor
final class AddTileView: NSView {
    let run: () -> Void
    private let art = NSImageView()
    private let label: NSTextField
    private var hovering = false { didSet { refresh() } }
    private var pressed = false { didSet { refresh() } }
    var picked = false { didSet { refresh() } }
    /// Off while something covers it: clicks go past.
    var clickable = true
    private let labelGap: CGFloat

    init(_ tile: AddPanelList.Tile, labelGap: CGFloat = 4, run: @escaping () -> Void) {
        self.run = run
        self.labelGap = labelGap
        label = NSTextField(labelWithString: tile.title)
        super.init(frame: .zero)
        wantsLayer = true
        layer?.cornerRadius = 10
        layer?.cornerCurve = .continuous
        art.image = AddTileArt.image(tile)
        art.imageScaling = .scaleNone
        art.wantsLayer = true
        label.font = .systemFont(ofSize: 12, weight: .medium)
        label.alignment = .center
        addSubview(art)
        addSubview(label)
        setAccessibilityElement(true)
        setAccessibilityRole(.button)
        setAccessibilityLabel(tile.title)
    }

    required init?(coder: NSCoder) { fatalError() }

    override var isFlipped: Bool { true }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func hitTest(_ point: NSPoint) -> NSView? { !clickable || super.hitTest(point) == nil ? nil : self }
    override func accessibilityPerformPress() -> Bool { run(); return true }

    override func layout() {
        super.layout()
        art.frame = NSRect(x: (bounds.width - 84) / 2, y: 7, width: 84, height: 56)
        label.frame = NSRect(x: 0, y: 63 + labelGap, width: bounds.width, height: 16)
    }

    private func refresh() {
        let dark = effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
        layer?.backgroundColor = picked ? (dark ? NSColor.white : .black).withAlphaComponent(0.10).cgColor : nil
        guard let layer = art.layer else { return }
        let s: CGFloat = pressed ? 0.95 : hovering ? 1.07 : 1
        // Scaled about its middle: AppKit's layers turn about a corner.
        let b = art.bounds
        var t = CATransform3DMakeTranslation(b.midX, b.midY, 0)
        t = CATransform3DScale(t, s, s, 1)
        t = CATransform3DTranslate(t, -b.midX, -b.midY, 0)
        if !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
            let a = CASpringAnimation(keyPath: "transform")
            a.stiffness = 420
            a.damping = 22
            a.fromValue = layer.presentation()?.transform ?? layer.transform
            a.toValue = t
            a.duration = min(0.4, a.settlingDuration)
            layer.add(a, forKey: "grow")
        }
        layer.transform = t
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        trackingAreas.filter { $0.owner === self }.forEach(removeTrackingArea)
        addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect], owner: self))
    }

    override func mouseEntered(with event: NSEvent) { hovering = true }
    override func mouseExited(with event: NSEvent) { hovering = false }
    override func mouseDown(with event: NSEvent) { pressed = true }
    override func mouseUp(with event: NSEvent) {
        pressed = false
        if bounds.contains(convert(event.locationInWindow, from: nil)) { run() }
    }
}
