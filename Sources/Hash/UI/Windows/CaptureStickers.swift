import AppKit
import HashCore

/// Capture's three pictures in the Add menu's look, 96 × 70 points, posed by their motion.
@MainActor
enum CaptureStickerArt: StickerArt {
    static let size = NSSize(width: 96, height: 70)
    private static let grey = color(0x3B3B3C), paper = color(0xF6F4EF), words = color(0x4A4A4A)

    /// Drawn in the current, flipped context, its corner at zero. In the light the white edges have a hairline.
    static func draw(_ m: CaptureStickerMotion, dark: Bool) {
        switch m.mode {
        case .area: area(m, dark)
        case .page: page(m, dark)
        case .full: full(m, dark)
        }
    }

    private static func pose(_ m: CaptureStickerMotion, _ y: CGFloat, _ body: () -> Void) {
        group(about: 48, y, .init(translationX: 0, y: m[.y]).rotated(by: m[.turn] * rad).scaledBy(x: 1 + m[.squash], y: 1 - m[.squash]), body)
    }

    private static func area(_ m: CaptureStickerMotion, _ dark: Bool) {
        pose(m, 58) {
            card(rounded(CGRect(x: 12, y: 9, width: 72, height: 52), 11), dark)
            fill(rounded(CGRect(x: 14.5, y: 11.5, width: 67, height: 47), 8.5), grey)
            let hole = CGRect(x: 26, y: 19, width: 44, height: 32)
            fill(rounded(hole, 3), color(0x1C1C1D))
            // The dashes run with the cross.
            let round = m[.round] * 168, frame = NSBezierPath(roundedRect: NSRect(x: 24, y: 17, width: 48, height: 36), xRadius: 4.5, yRadius: 4.5)
            frame.lineWidth = 1.7
            frame.setLineDash([5, 3.6], count: 2, phase: -round * 0.5)
            // The piece it cuts out, over its hole.
            let over = cos(m[.flip] * rad), size = m[.pieceSize]
            group(about: 48, 35, .init(translationX: 0, y: m[.pieceY]).rotated(by: m[.pieceTurn] * rad).scaledBy(x: (abs(over) < 0.03 ? 0.03 : over) * size, y: size)) {
                if m[.pieceEdge] > 0.01 { fill(rounded(CGRect(x: 23.5, y: 16.5, width: 49, height: 37), 5.5), .white.withAlphaComponent(min(1, m[.pieceEdge]))) }
                sea(hole, 3)
            }
            color(0xE4E4E6).setStroke()
            frame.stroke()
            let at = CaptureStickerMotion.cross(m[.round])
            group(about: 0, 0, .init(translationX: at.x, y: at.y).rotated(by: round * 1.5 * rad)) {
                for (ink, width) in [(color(0x17181A), 4.6), (NSColor.white, 2.1)] as [(NSColor, CGFloat)] {
                    for r in [CGRect(x: -6 - width / 2, y: -width / 2, width: 12 + width, height: width), CGRect(x: -width / 2, y: -6 - width / 2, width: width, height: 12 + width)] {
                        fill(rounded(r, width / 2), ink)
                    }
                }
            }
        }
    }

    private static func page(_ m: CaptureStickerMotion, _ dark: Bool) {
        // Behind the window it is thrown from.
        let out = m[.photo], size = 0.5 + 0.5 * min(1.1, max(0, out))
        if m[.photoShows] > 0.01 {
            group(about: 0, 0, .init(translationX: 48 + 20 * out, y: 36 - 46 * out).rotated(by: m[.photoTurn] * rad).scaledBy(x: size, y: size), alpha: m[.photoShows]) {
                card(rounded(CGRect(x: -20, y: -15, width: 40, height: 30), 5), dark)
                sea(CGRect(x: -17.5, y: -12.5, width: 35, height: 25), 3)
            }
        }
        pose(m, 60) {
            card(rounded(CGRect(x: 11, y: 8, width: 74, height: 54), 12), dark)
            clipped(rounded(CGRect(x: 13.5, y: 10.5, width: 69, height: 49), 9.5)) {
                let inside = CGRect(x: 13, y: 10, width: 70, height: 50)
                fill(CGPath(rect: inside, transform: nil), paper)
                fill(CGPath(rect: CGRect(x: 13, y: 10, width: 70, height: 10.5), transform: nil), grey)
                for (x, light) in [(20, 0xFF5F57), (25.5, 0xFEBC2E), (31, 0x28C840)] as [(CGFloat, UInt32)] { fill(circle(x, 15.3, 1.7), color(light)) }
                sea(CGRect(x: 18, y: 25, width: 38, height: 30), 0)
                for (y, w) in [(27.5, 15), (33.5, 11), (39.5, 14), (45.5, 8)] as [(CGFloat, CGFloat)] { line(61, y, w) }
                let lid = m[.lids] * 25
                for y in [-15.5 + lid, 60 - lid] { fill(CGPath(rect: CGRect(x: 13, y: y, width: 70, height: 26), transform: nil), grey) }
                if m[.flash] > 0.01 { fill(CGPath(rect: inside, transform: nil), .white.withAlphaComponent(min(1, m[.flash]))) }
            }
        }
    }

    private static func full(_ m: CaptureStickerMotion, _ dark: Bool) {
        pose(m, 62) {
            // Only what is out of the slot shows.
            clipped(CGPath(rect: CGRect(x: -40, y: -220, width: 176, height: 272), transform: nil)) {
                let sway = CGAffineTransform(a: 1, b: 0, c: tan(m[.sway] * rad), d: 1, tx: 0, ty: 0)
                group(about: 48, 52, sway) {
                    group(about: 0, 0, .init(translationX: 0, y: 6 - 104 * m[.length])) {
                        card(rounded(CGRect(x: 24, y: 0, width: 48, height: 190), 6), dark)
                        fill(rounded(CGRect(x: 26.5, y: 2.5, width: 43, height: 170), 4), paper)
                        sea(CGRect(x: 30, y: 8, width: 36, height: 28), 3)
                        for (y, w) in [(44, 26), (50, 20), (56, 28), (62, 17), (98, 28), (104, 22), (110, 26), (140, 24), (146, 28), (152, 18)] as [(CGFloat, CGFloat)] { line(34, y, w) }
                        fill(rounded(CGRect(x: 31, y: 70, width: 34, height: 20), 3), color(0xA9CBE4))
                        fill(rounded(CGRect(x: 31, y: 118, width: 15.5, height: 14), 3), color(0xE2553D))
                        fill(rounded(CGRect(x: 49.5, y: 118, width: 15.5, height: 14), 3), color(0xFFC34D))
                    }
                }
            }
            card(rounded(CGRect(x: 11, y: 45, width: 74, height: 19), 9.5), dark)
            fill(rounded(CGRect(x: 13.5, y: 47.5, width: 69, height: 14), 7), grey)
            fill(rounded(CGRect(x: 20, y: 50.3, width: 56, height: 3.6), 1.8), color(0x1A1A1B))
        }
    }

    /// A line of words, its ends round.
    private static func line(_ x: CGFloat, _ y: CGFloat, _ width: CGFloat) { fill(rounded(CGRect(x: x - 1, y: y - 1, width: width + 2, height: 2), 1), words) }

    /// A swimmer in the sea, 60 × 40 made to fill `r`.
    private static func sea(_ r: CGRect, _ corner: CGFloat) {
        clipped(rounded(r, corner)) {
            group(about: 0, 0, .init(translationX: r.minX, y: r.minY).scaledBy(x: r.width / 60, y: r.height / 40)) {
                fill(CGPath(rect: CGRect(x: 0, y: 0, width: 60, height: 40), transform: nil), color(0xCFE3F1))
                fill(circle(44, 11, 5), color(0xFFD98A))
                let hills = CGMutablePath()
                hills.move(to: CGPoint(x: 0, y: 18))
                hills.addCurve(to: CGPoint(x: 34, y: 17), control1: CGPoint(x: 14, y: 12), control2: CGPoint(x: 26, y: 13))
                hills.addCurve(to: CGPoint(x: 60, y: 16), control1: CGPoint(x: 42, y: 21), control2: CGPoint(x: 50, y: 19))
                hills.addLine(to: CGPoint(x: 60, y: 40))
                hills.addLine(to: CGPoint(x: 0, y: 40))
                fill(hills, color(0x8FB4CF))
                fill(CGPath(rect: CGRect(x: 0, y: 23, width: 60, height: 17), transform: nil), color(0x2E78AE))
                let waves = CGMutablePath()
                waves.move(to: CGPoint(x: 0, y: 29))
                for i in 0..<6 {
                    let x = CGFloat(i) * 10, from: CGFloat = i % 2 == 0 ? 29 : 31, to: CGFloat = i % 2 == 0 ? 31 : 29
                    waves.addCurve(to: CGPoint(x: x + 10, y: to), control1: CGPoint(x: x + 5, y: from), control2: CGPoint(x: x + 5, y: to))
                }
                waves.addLine(to: CGPoint(x: 60, y: 40))
                waves.addLine(to: CGPoint(x: 0, y: 40))
                fill(waves, color(0x24659A))
                fill(circle(24, 26.5, 3), color(0xF2C7A5))
                let cap = CGMutablePath()
                cap.addArc(center: CGPoint(x: 24, y: 26), radius: 3, startAngle: .pi, endAngle: 2 * .pi, clockwise: false)
                fill(cap, color(0xE2553D))
            }
        }
    }
}

/// One of Capture's stickers over its name: picked, it puts on its act and the page shows what it would take.
final class CaptureStickerView: PressView {
    let mode: CaptureMode
    var onHover: () -> Void = {}
    var picked = false { didSet { if picked != oldValue { pickedChanged() } } }
    private(set) var motion: CaptureStickerMotion
    private let art = Art()
    private let fill = CALayer()
    private let name: NSTextField
    private let run: () -> Void
    private lazy var clock = FrameClock { [weak self] in self?.pose() }

    init(_ mode: CaptureMode, run: @escaping () -> Void) {
        self.mode = mode
        self.run = run
        motion = CaptureStickerMotion(mode)
        name = NSTextField(labelWithString: mode.title)
        super.init(frame: .zero)
        wantsLayer = true
        fill.cornerRadius = 12
        fill.cornerCurve = .continuous
        layer?.addSublayer(fill)
        name.font = .systemFont(ofSize: 12.5, weight: .medium)
        name.alignment = .center
        name.lineBreakMode = .byTruncatingTail
        addSubview(name)
        addSubview(art)
        art.motion = motion
    }
    required init?(coder: NSCoder) { fatalError() }

    /// The page shoots far up out of its slot, and the photo flies out beside it.
    private static let room = NSEdgeInsets(top: 136, left: 44, bottom: 14, right: 44)

    override func layout() {
        super.layout()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        fill.frame = bounds
        CATransaction.commit()
        let size = CaptureStickerArt.size, room = Self.room
        art.frame = NSRect(x: (bounds.width - size.width) / 2 - room.left, y: 10 - room.top, width: size.width + room.left + room.right, height: size.height + room.top + room.bottom)
        name.frame = NSRect(x: 0, y: bounds.height - 27, width: bounds.width, height: 16)
    }
    override func hitTest(_ point: NSPoint) -> NSView? { frame.contains(point) && !isHidden ? self : nil }
    override var ringCorner: CGFloat { 12 }
    override func press() { run() }
    /// The keyboard on it lights it as the pointer does, and Return takes the one that is lit.
    override func becomeFirstResponder() -> Bool {
        onHover()
        return super.becomeFirstResponder()
    }
    override func accessibilityRole() -> NSAccessibility.Role? { .button }
    override func accessibilityLabel() -> String? { mode.title }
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
    private func go(_ change: (inout CaptureStickerMotion, Double) -> Void) {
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

    private final class Art: NSView {
        var motion = CaptureStickerMotion(.area) { didSet { if motion != oldValue { needsDisplay = true } } }
        override var isFlipped: Bool { true }
        override var visibleRect: NSRect { bounds }
        override func hitTest(_ point: NSPoint) -> NSView? { nil }
        override func draw(_ dirtyRect: NSRect) {
            NSGraphicsContext.current?.cgContext.translateBy(x: CaptureStickerView.room.left, y: CaptureStickerView.room.top)
            CaptureStickerArt.draw(motion, dark: DialogPalette.of(effectiveAppearance).isDark)
        }
    }
}
