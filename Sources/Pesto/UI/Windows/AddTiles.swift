import AppKit
import PestoCore

/// The Add menu's pictures, drawn as Dia draws them: small stickers with a white edge. 68 × 46 points, posed by their motion.
@MainActor
enum AddTileArt {
    static let size = NSSize(width: 68, height: 46)
    private static let grey = NSColor(srgbRed: 0.231, green: 0.231, blue: 0.235, alpha: 1), paper = NSColor(srgbRed: 0.965, green: 0.957, blue: 0.937, alpha: 1)
    private static let back = NSColor(srgbRed: 0.851, green: 0.855, blue: 0.867, alpha: 1), text = NSFont.systemFont(ofSize: 10.5)
    private static let rad = CGFloat.pi / 180

    /// Drawn in the current, flipped context, its corner at zero. In the light the white edges have a hairline.
    static func draw(_ m: StickerMotion, dark: Bool) {
        let size = m[.size], flat = m[.squash]
        group(about: 34, 23, .init(translationX: m[.x], y: m[.y] + flat * 1.5).rotated(by: m[.turn] * rad)
            .scaledBy(x: size * (1 + 0.09 * flat), y: size * (1 - 0.15 * flat))) {
            switch m.tile {
            case .newTab: newTab(m, dark)
            case .split: split(m, dark)
            case .note:
                group(about: 0, 0, .init(translationX: 14.2, y: 3.8).scaledBy(x: 0.86, y: 0.86)) { book(NSRect(x: 0, y: 0, width: 46, height: 43.5), m, hairline: !dark) }
            case .capture: capture(m, dark)
            }
        }
    }

    private static func newTab(_ m: StickerMotion, _ dark: Bool) {
        let over = m[.flip] * rad, y = cos(over)
        group(about: 34, 23, .init(scaleX: 1 + 0.07 * abs(sin(over)), y: abs(y) < 0.03 ? 0.03 : y)) {
            let strip = CGRect(x: 5, y: 10, width: 58, height: 26)
            card(rounded(strip, 7), dark)
            fill(rounded(strip.insetBy(dx: 2, dy: 2), 5), y < 0 ? back : grey)
            guard y >= 0 else { return }
            let letters = Array("https://"), ink = NSColor(srgbRed: 0.651, green: 0.651, blue: 0.659, alpha: 1)
            var x: [CGFloat] = [0]
            for i in letters.indices { x.append((String(letters[...i]) as NSString).size(withAttributes: [.font: text]).width) }
            for (i, letter) in letters.enumerated() {
                let v = m[.letter(i)]
                guard v > 0.01 else { continue }
                group(about: 14 + x[i], 24, .init(translationX: 0, y: (1 - v) * -9).scaledBy(x: v, y: v), alpha: v * 2.5) {
                    (String(letter) as NSString).draw(at: NSPoint(x: 12 + x[i], y: 26.7 - text.ascender), withAttributes: [.font: text, .foregroundColor: ink])
                }
            }
            let at = min(max(m[.caretAt], 0), Double(letters.count)), i = min(letters.count - 1, Int(at))
            if m[.caret] > 0.01 { fill(rounded(CGRect(x: 13.2 + x[i] + (x[i + 1] - x[i]) * (at - Double(i)), y: 17, width: 1.3, height: 12), 0.65), .white.withAlphaComponent(min(1, m[.caret]))) }
        }
    }

    private static func split(_ m: StickerMotion, _ dark: Bool) {
        let door = m[.door] * rad, x = cos(door)
        func left() {
            group(about: 30, 41, .init(translationX: m[.left], y: 0).rotated(by: m[.leftTurn] * rad)) {
                card(side(CGRect(x: 9.5, y: 5, width: 26.5, height: 36), left: 8, right: 2), dark)
                fill(side(CGRect(x: 11.5, y: 7, width: 21.5, height: 32), left: 6, right: 1.5), paper)
                for (i, (y, w)) in [(13.5, 7), (18.5, 11.5), (22.5, 9.5), (26.5, 11.5), (30.5, 5)].enumerated() where m[.line(i)] > 0.02 {
                    fill(rounded(CGRect(x: 15.85, y: y - 0.65, width: (w + 1.3) * m[.line(i)], height: 1.3), 0.65), NSColor(white: 0.29, alpha: 1))
                }
            }
        }
        func right() {
            group(about: 38, 41, .init(translationX: m[.right], y: 0).rotated(by: m[.rightTurn] * rad)) {
                group(about: 34, 23, skew((x < 0 ? 9 : -9) * sin(door)).scaledBy(x: abs(x) < 0.03 ? 0.03 : x, y: 1 + sin(door) * 0.1)) {
                    card(side(CGRect(x: 32, y: 5, width: 26.5, height: 36), left: 2, right: 8), dark)
                    fill(side(CGRect(x: 35, y: 7, width: 21.5, height: 32), left: 1.5, right: 6), x < 0 ? back : grey)
                }
            }
        }
        // While it is shut it lies over the page.
        if abs(m[.door]) > 4 { left(); right() } else { right(); left() }
    }

    private static func capture(_ m: StickerMotion, _ dark: Bool) {
        let shot = m[.photo]
        if shot > 0.01 {
            group(about: 0, 0, .init(translationX: 34 + 13 * shot, y: 23 - 19 * shot).rotated(by: 13 * shot * rad).scaledBy(x: 0.35 + 0.65 * shot, y: 0.35 + 0.65 * shot), alpha: shot * 4) {
                card(rounded(CGRect(x: -13.5, y: -10, width: 27, height: 20), 4.5), dark)
                let picture = CGRect(x: -11.8, y: -8.3, width: 23.6, height: 16.6), hill = CGMutablePath()
                fill(rounded(picture, 3), NSColor(srgbRed: 0.788, green: 0.80, blue: 0.824, alpha: 1))
                hill.addLines(between: [(-11.8, 3.5), (-6.2, -2.5), (-1.8, 2.1), (1.4, -1.1), (11.8, 7.1), (11.8, 8.3), (-11.8, 8.3)].map { CGPoint(x: $0.0, y: $0.1) })
                fill(hill.intersection(rounded(picture, 3)), NSColor(srgbRed: 0.455, green: 0.467, blue: 0.494, alpha: 1))
                fill(CGPath(ellipseIn: CGRect(x: 3.8, y: -5.8, width: 4.4, height: 4.4), transform: nil), .white)
            }
        }
        let frame = CGRect(x: 9.5, y: 5, width: 49, height: 36), inside = rounded(frame.insetBy(dx: 2, dy: 2), 6)
        card(rounded(frame, 8), dark)
        fill(inside, grey)
        let from = StickerMotion.areaFrom, x = m[.crossX], y = m[.crossY], ink = min(1, m[.area])
        if ink > 0.01, x - from.x > 1, y - from.y > 1 {
            let area = NSBezierPath(roundedRect: NSRect(x: from.x, y: from.y, width: x - from.x, height: y - from.y), xRadius: 2, yRadius: 2)
            area.setLineDash([4, 3], count: 2, phase: 2 - m[.dashes])
            area.lineWidth = 1.4
            NSColor(white: 0.855, alpha: ink).setStroke()
            area.stroke()
        }
        for r in [CGRect(x: x - 5.35, y: y - 0.85, width: 10.7, height: 1.7), CGRect(x: x - 0.85, y: y - 5.35, width: 1.7, height: 10.7)] { fill(rounded(r, 0.85), .white) }
        if m[.flash] > 0.01 { fill(inside, .white.withAlphaComponent(min(1, m[.flash]))) }
    }

    /// Dia's open book: a white edge that dips at the spine, a dark cover, two written pages and a ribbon. `shadow` is the home
    /// page's, where it lies on the space's colour.
    static func book(_ r: NSRect, _ m: StickerMotion = .init(.note), hairline: Bool = false, shadow: NSShadow? = nil) {
        let mid = r.midX
        func open(_ r: NSRect, _ radius: CGFloat, dip: CGFloat, left: Bool = true) -> CGPath {
            let p = CGMutablePath()
            p.move(to: CGPoint(x: mid, y: r.minY + dip))
            p.addCurve(to: CGPoint(x: mid + 6, y: r.minY), control1: CGPoint(x: mid + 1.5, y: r.minY + dip), control2: CGPoint(x: mid + 3, y: r.minY))
            p.addArc(tangent1End: CGPoint(x: r.maxX, y: r.minY), tangent2End: CGPoint(x: r.maxX, y: r.maxY), radius: radius)
            p.addArc(tangent1End: CGPoint(x: r.maxX, y: r.maxY), tangent2End: CGPoint(x: r.minX, y: r.maxY), radius: radius)
            if left {
                p.addArc(tangent1End: CGPoint(x: r.minX, y: r.maxY), tangent2End: CGPoint(x: r.minX, y: r.minY), radius: radius)
                p.addArc(tangent1End: CGPoint(x: r.minX, y: r.minY), tangent2End: CGPoint(x: r.maxX, y: r.minY), radius: radius)
                p.addLine(to: CGPoint(x: mid - 6, y: r.minY))
                p.addCurve(to: CGPoint(x: mid, y: r.minY + dip), control1: CGPoint(x: mid - 3, y: r.minY), control2: CGPoint(x: mid - 1.5, y: r.minY + dip))
            } else {
                p.addLine(to: CGPoint(x: mid, y: r.maxY))
            }
            p.closeSubpath()
            return p
        }
        let ribbon = NSRect(x: mid - 1.8, y: r.maxY - 5, width: 3.4, height: 6.6)
        func hanging(_ body: () -> Void) { group(about: mid, r.maxY - 5.5, .init(rotationAngle: m[.ribbon] * rad), body) }
        NSGraphicsContext.saveGraphicsState()
        shadow?.set()
        if shadow != nil { NSGraphicsContext.current?.cgContext.beginTransparencyLayer(auxiliaryInfo: nil) }
        card(open(r, 8, dip: 1.8), !hairline)
        hanging { card(rounded(ribbon.insetBy(dx: -1.8, dy: -1.8), 2.4), !hairline) }
        if hairline { fill(open(r, 8, dip: 1.8), .white) }
        if shadow != nil { NSGraphicsContext.current?.cgContext.endTransparencyLayer() }
        NSGraphicsContext.restoreGraphicsState()
        fill(open(r.insetBy(dx: 2, dy: 2), 6.4, dip: 1.8), NSColor(white: 0.21, alpha: 1))
        // The pages under the open one, then the open one.
        let page = NSRect(x: r.minX + 3.2, y: r.minY + 3.2, width: r.width - 6.4, height: r.height - 7.6)
        fill(open(page.offsetBy(dx: 0, dy: 1.6), 5, dip: 1.6), NSColor(srgbRed: 0.80, green: 0.78, blue: 0.74, alpha: 1))
        let sheet = open(page, 5, dip: 1.6)
        fill(sheet, NSColor(srgbRed: 0.965, green: 0.955, blue: 0.935, alpha: 1))
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current?.cgContext.addPath(sheet)
        NSGraphicsContext.current?.cgContext.clip()
        NSGradient(colors: [NSColor.black.withAlphaComponent(0), .black.withAlphaComponent(0.13), .black.withAlphaComponent(0)])?
            .draw(in: NSRect(x: mid - 3, y: page.minY, width: 6, height: page.height), angle: 0)
        NSGraphicsContext.restoreGraphicsState()
        // Handwriting: each line a few words of uneven length.
        let lines: [[CGFloat]] = [[5, 3.4, 2.6], [6, 1.6, 2.6], [3, 2, 3], [2.4, 3.4], [], [3.4, 2.4, 4.4], [4, 4.6],
                                  [2.4, 2.2], [], [6.4, 3], [2, 5, 3.6], [3.4, 3], [2.4, 3, 5], [5.6]]
        for (i, words) in lines.enumerated() where m[.writing(i)] > 0.02 {
            var x = i < 7 ? r.minX + 6.8 : mid + 3.8
            group(about: x, 0, .init(scaleX: m[.writing(i)], y: 1)) {
                for w in words {
                    fill(rounded(NSRect(x: x, y: r.minY + 7 + CGFloat(i % 7) * 3.75, width: w, height: 1.15), 0.5), NSColor(white: 0.18, alpha: 0.8))
                    x += w + 0.9
                }
            }
        }
        // The pages in the air.
        for i in 0..<StickerMotion.pages where m[.page(i)] > 1.5 && m[.page(i)] < 178.5 {
            let a = m[.page(i)] * rad, x = cos(a), up = sin(a), leaf = open(page, 5, dip: 1.6, left: false)
            group(about: mid, r.maxY - 3.5, skew((x < 0 ? 13 : -13) * up).scaledBy(x: abs(x) < 0.02 ? 0.02 : x, y: 1 + up * 0.06)) {
                fill(leaf, NSColor(srgbRed: 1, green: 0.996, blue: 0.98, alpha: 1))
                fill(leaf, .black.withAlphaComponent(0.04 + up * 0.2))
            }
        }
        hanging { fill(CGPath(rect: ribbon, transform: nil), NSColor(srgbRed: 0.33, green: 0.20, blue: 0.22, alpha: 1)) }
    }

    // MARK: Drawing

    private static func rounded(_ r: CGRect, _ radius: CGFloat) -> CGPath {
        let c = min(radius, r.width / 2, r.height / 2)
        return CGPath(roundedRect: r, cornerWidth: c, cornerHeight: c, transform: nil)
    }

    /// Half of a card: its outer corners rounder than those at the split.
    private static func side(_ r: CGRect, left: CGFloat, right: CGFloat) -> CGPath {
        let p = CGMutablePath()
        p.move(to: CGPoint(x: r.midX, y: r.minY))
        p.addArc(tangent1End: CGPoint(x: r.maxX, y: r.minY), tangent2End: CGPoint(x: r.maxX, y: r.maxY), radius: right)
        p.addArc(tangent1End: CGPoint(x: r.maxX, y: r.maxY), tangent2End: CGPoint(x: r.minX, y: r.maxY), radius: right)
        p.addArc(tangent1End: CGPoint(x: r.minX, y: r.maxY), tangent2End: CGPoint(x: r.minX, y: r.minY), radius: left)
        p.addArc(tangent1End: CGPoint(x: r.minX, y: r.minY), tangent2End: CGPoint(x: r.maxX, y: r.minY), radius: left)
        p.closeSubpath()
        return p
    }

    private static func fill(_ path: CGPath, _ color: NSColor) {
        guard let c = NSGraphicsContext.current?.cgContext else { return }
        c.setFillColor(color.cgColor)
        c.addPath(path)
        c.fillPath()
    }

    /// A sticker's white edge; on a light menu a hairline keeps it off the white behind it.
    private static func card(_ path: CGPath, _ dark: Bool) {
        if !dark, let c = NSGraphicsContext.current?.cgContext {
            c.setStrokeColor(NSColor(srgbRed: 0.086, green: 0.09, blue: 0.102, alpha: 0.16).cgColor)
            c.setLineWidth(1.2)
            c.addPath(path)
            c.strokePath()
        }
        fill(path, .white)
    }

    private static func skew(_ degrees: CGFloat) -> CGAffineTransform { CGAffineTransform(a: 1, b: tan(degrees * rad), c: 0, d: 1, tx: 0, ty: 0) }

    private static func group(about x: CGFloat, _ y: CGFloat, _ t: CGAffineTransform, alpha: CGFloat = 1, _ body: () -> Void) {
        guard let c = NSGraphicsContext.current?.cgContext else { return }
        c.saveGState()
        c.translateBy(x: x, y: y)
        c.concatenate(t)
        c.translateBy(x: -x, y: -y)
        if alpha < 1 {
            c.setAlpha(max(0, alpha))
            c.beginTransparencyLayer(auxiliaryInfo: nil)
            body()
            c.endTransparencyLayer()
        } else {
            body()
        }
        c.restoreGState()
    }
}

/// One of the Add menu's stickers over its name: picked, it puts on its act.
final class AddTileView: PressView, ListPopoverCell {
    let tile: AddPanelList.Tile
    var onHover: () -> Void = {}
    var picked = false { didSet { if picked != oldValue { pickedChanged() } } }
    private(set) var motion: StickerMotion
    private let art = AddTileArtView()
    private let fill = CALayer()
    private let name: NSTextField
    private let run: () -> Void
    private lazy var clock = FrameClock { [weak self] in self?.pose() }

    init(_ tile: AddPanelList.Tile, enabled: Bool, run: @escaping () -> Void) {
        self.tile = tile
        self.run = run
        motion = StickerMotion(tile)
        name = NSTextField(labelWithString: tile.title)
        super.init(frame: .zero)
        wantsLayer = true
        fill.cornerRadius = 12
        fill.cornerCurve = .continuous
        layer?.addSublayer(fill)
        name.font = .systemFont(ofSize: 12, weight: .medium)
        name.alignment = .center
        addSubview(name)
        addSubview(art)
        art.motion = motion
        isEnabled = enabled
    }
    required init?(coder: NSCoder) { fatalError() }

    /// A picture that flies out of its button lies over the ones beside it.
    static let room: CGFloat = 24

    override func layout() {
        super.layout()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        fill.frame = bounds
        CATransaction.commit()
        let size = AddTileArt.size
        art.frame = NSRect(x: (bounds.width - size.width) / 2, y: 8, width: size.width, height: size.height).insetBy(dx: -Self.room, dy: -Self.room)
        name.frame = NSRect(x: 0, y: bounds.height - 24, width: bounds.width, height: 15)
    }
    override func hitTest(_ point: NSPoint) -> NSView? { frame.contains(point) && !isHidden ? self : nil }
    override func enabledChanged() { alphaValue = isEnabled ? 1 : 0.35 }
    override func press() { run() }
    override func accessibilityRole() -> NSAccessibility.Role? { .button }
    override func accessibilityLabel() -> String? { tile.title }
    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        light()
        art.needsDisplay = true
    }
    override func viewWillMove(toWindow new: NSWindow?) {
        super.viewWillMove(toWindow: new)
        if new == nil { clock.stop() }
    }

    // MARK: Motion

    private var wasPressed = false
    override func answered() {
        guard isEnabled else { return }
        if hovered { onHover() }
        if pressed != wasPressed {
            wasPressed = pressed
            go { $0.press(self.pressed, now: $1) }
        }
    }

    private func pickedChanged() {
        light()
        layer?.zPosition = picked ? 1 : 0
        setAccessibilitySelected(picked)
        go { self.picked ? $0.play(now: $1) : $0.leave(now: $1) }
    }

    private func light() {
        CATransaction.begin()
        CATransaction.setAnimationDuration(0.12)
        fill.backgroundColor = (picked ? NSColor(palette.ink, alpha: palette.isDark ? 0.07 : 0.055) : .clear).cgColor
        CATransaction.commit()
    }

    /// Nothing moves with Reduce Motion: the fill alone says which one it is.
    private func go(_ change: (inout StickerMotion, Double) -> Void) {
        guard !ReduceMotion.isOn, window != nil else { return }
        let now = FrameClock.now
        change(&motion, now)
        clock.run(motion.ends(after: now) - now, in: self)
        pose()
    }

    private func pose() {
        motion.advance(to: FrameClock.now)
        if !motion.isMoving { clock.stop() }
        art.motion = motion
    }
}

/// The picture, with room round it to move in.
private final class AddTileArtView: NSView {
    var motion = StickerMotion(.newTab) { didSet { if motion != oldValue { needsDisplay = true } } }
    override var isFlipped: Bool { true }
    override var visibleRect: NSRect { bounds }
    override func hitTest(_ point: NSPoint) -> NSView? { nil }
    override func draw(_ dirtyRect: NSRect) {
        NSGraphicsContext.current?.cgContext.translateBy(x: AddTileView.room, y: AddTileView.room)
        AddTileArt.draw(motion, dark: DialogPalette.of(effectiveAppearance).isDark)
    }
}

/// History, Downloads, Import and Settings at the menu's foot: a glyph in a box that goes round and turns to ink, and its name.
final class AddPlaceButton: SpringView, ListPopoverCell {
    var onHover: () -> Void = {}
    var picked = false { didSet { if picked != oldValue { answered() } } }
    private let place: AddPanelList.Place
    private let run: () -> Void
    private static let measures = ButtonSize(height: 36, padding: 0, font: 11.5, icon: 18, gap: 5, corner: 10)

    init(_ place: AddPanelList.Place, run: @escaping () -> Void) {
        self.place = place
        self.run = run
        super.init(frame: .zero)
    }
    required init?(coder: NSCoder) { fatalError() }

    override var size: ButtonSize { Self.measures }
    /// The arrows light it too, and only one at a time is lit.
    override var isLit: Bool { picked }
    private var wasHovered = false
    override func answered() {
        // Only as the pointer comes, or presses: the arrows can go on from it while it rests here.
        if hovered, !wasHovered || pressed { onHover() }
        wasHovered = hovered
        super.answered()
        setAccessibilitySelected(picked)
    }
    override func press() { run() }
    override func accessibilityRole() -> NSAccessibility.Role? { .button }
    override func accessibilityLabel() -> String? { place.title }

    override func draw(_ dirtyRect: NSRect) {
        let now = FrameClock.now, height = CGFloat(size.height), s = answer.scale(0.95, at: now)
        let whole = NSRect(x: 0, y: 0, width: bounds.width, height: height)
        let box = whole.insetBy(dx: whole.width * (1 - s) / 2, dy: whole.height * (1 - s) / 2)
        let lit = answer.lit(at: now), ink = ButtonColors.Fill(palette.main)
        Draw.box(box, corner: ButtonMotion.corner(of: size, hover: answer.roundness(at: now)),
                 NSColor(ButtonColors.Fill(palette.ink, palette.isDark ? 0.07 : 0.055).mixed(with: ink, lit)))
        Draw.symbol(place.symbol, 14.5, .regular, NSColor(ink.mixed(with: .init(palette.mainInk), lit)), in: box)
        Draw.text(place.title, .systemFont(ofSize: 11.5), NSColor(palette.title), in: NSRect(x: 0, y: whole.maxY + 5, width: bounds.width, height: 15), alignment: .center)
    }
}

/// Several buttons side by side, as one line of the menu.
final class AddCellsRow: NSView {
    private let cells: [NSView], gap, top: CGFloat

    init(_ cells: [NSView], gap: CGFloat, top: CGFloat = 0) {
        (self.cells, self.gap, self.top) = (cells, gap, top)
        super.init(frame: .zero)
        cells.forEach(addSubview)
    }
    required init?(coder: NSCoder) { fatalError() }

    override var isFlipped: Bool { true }
    override func layout() {
        super.layout()
        let width = (bounds.width - gap * CGFloat(cells.count - 1)) / CGFloat(cells.count)
        for (i, cell) in cells.enumerated() { cell.frame = NSRect(x: CGFloat(i) * (width + gap), y: top, width: width, height: bounds.height - top) }
    }
}
