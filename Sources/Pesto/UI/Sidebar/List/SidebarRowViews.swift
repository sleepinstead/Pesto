import AppKit
import SwiftUI

// The rows of a space's tab list, drawn by AppKit (see SpaceListView). Each row is a plain
// layer-backed view: hover comes from the list's one tracking area, clicks and drags from the
// row's own mouse events. Rows draw what their model says and nothing else; the list rebuilds
// the models when the store changes and hands a row a new one only when it differs.

/// The palette's colours as AppKit colours, converted once per list update.
struct SidebarColors: Equatable {
    var isDark = false
    var textPrimary = NSColor.labelColor
    var textSecondary = NSColor.secondaryLabelColor
    var textTertiary = NSColor.tertiaryLabelColor
    var hoverFill = NSColor.clear
    var selectedFill = NSColor.clear
    var separator = NSColor.separatorColor
    var pillFill = NSColor.clear
    var pillHoverFill = NSColor.clear
    var countBadgeFill = NSColor.clear

    init() {}

    init(_ p: SpacePalette) {
        isDark = p.isDark
        textPrimary = NSColor(p.textPrimary)
        textSecondary = NSColor(p.textSecondary)
        textTertiary = NSColor(p.textTertiary)
        hoverFill = NSColor(p.hoverFill)
        selectedFill = NSColor(p.selectedFill)
        separator = NSColor(p.separator)
        pillFill = NSColor(p.pillFill)
        pillHoverFill = NSColor(p.pillHoverFill)
        countBadgeFill = NSColor(p.countBadgeFill)
    }

    /// SidebarIconButton's glyph tone outside the header (no active state).
    var glyph: NSColor { isDark ? NSColor.white.withAlphaComponent(0.55) : NSColor.black.withAlphaComponent(0.26) }
    /// The fill of a picked row that isn't the open tab (bug-1972): Arc's (SidebarRowPicks.fill), the same under the pointer.
    var pickedFill: NSColor {
        let f = SidebarRowPicks.fill(dark: isDark)
        return (f.white ? NSColor.white : NSColor.black).withAlphaComponent(f.alpha)
    }
    /// The space header's title and a tab group's name, dimmer than other secondary text: white 0.45
    /// on dark themes (1 Nov), black 0.46 on light ones (Arc 1.172.1 at 1x, 9 Nov, bug-293).
    var sectionTitle: NSColor {
        let t = SidebarTones.sectionTitle(dark: isDark)
        return (t.white ? NSColor.white : NSColor.black).withAlphaComponent(t.alpha)
    }
    /// ↓ Clear above Today at rest (SidebarTones.todayClear): dimmer than the tertiary text over a dark space, as Arc's.
    var todayClear: NSColor {
        let t = SidebarTones.todayClear(dark: isDark)
        return (t.white ? NSColor.white : NSColor.black).withAlphaComponent(t.alpha)
    }
    /// A one-colour favicon or GitHub's mark on the sidebar.
    var monoGlyph: NSColor { isDark ? NSColor.white.withAlphaComponent(0.92) : NSColor.black.withAlphaComponent(0.85) }
}

extension NSColor {
    /// A PestoCore colour, in sRGB.
    convenience init(_ c: ArcThemeData.Color) {
        self.init(srgbRed: c.rgb.r, green: c.rgb.g, blue: c.rgb.b, alpha: c.alpha)
    }
}

enum SidebarSymbols {
    /// Arc's ↻ for a site that refreshes ignoring the cache (bug-942): the arrow with a second head behind its own.
    static let ignoreCacheReload = "pesto.arrow.clockwise.ignoringCache"
    /// Arc's squircle site controls glyph (PestoCore SiteControlsGlyph, bug-1742), `size` points square.
    static let siteControls = "pesto.siteControls"
    /// Dia's Site Settings: two lines, a ring on each.
    static let sliders = "pesto.sliders"
    private static func slidersImage(size: CGFloat, weight: NSFont.Weight) -> NSImage {
        let line: CGFloat = weight.rawValue > NSFont.Weight.regular.rawValue ? 1.5 : 1.2, ring: CGFloat = size * 0.15, half = size * 0.2
        let image = NSImage(size: NSSize(width: size, height: size), flipped: true) { r in
            NSColor.black.setStroke()
            for (y, x) in [(r.midY - half, size * 0.68), (r.midY + half, size * 0.32)] {
                let p = NSBezierPath()
                p.lineWidth = line
                p.lineCapStyle = .round
                p.move(to: NSPoint(x: line / 2, y: y)); p.line(to: NSPoint(x: x - ring, y: y))
                p.move(to: NSPoint(x: x + ring, y: y)); p.line(to: NSPoint(x: size - line / 2, y: y))
                p.appendOval(in: NSRect(x: x - ring, y: y - ring, width: 2 * ring, height: 2 * ring))
                p.stroke()
            }
            return true
        }
        image.isTemplate = true
        return image
    }
    private static func siteControlsImage(size: CGFloat, boosted: Bool = false) -> NSImage {
        let image = NSImage(size: NSSize(width: size, height: size), flipped: true) { _ in
            guard let cg = NSGraphicsContext.current?.cgContext else { return false }
            cg.addPath(boosted ? SiteControlsGlyph.filledOutline(side: Double(size)) : SiteControlsGlyph.outline(side: Double(size)))
            cg.setFillColor(NSColor.black.cgColor)
            cg.fillPath()
            return true
        }
        image.isTemplate = true
        return image
    }

    /// A space's icon glyph: Arc's Ionicons planet, pizza or skull for their SF Symbol stand-ins (bug-944), else `image`.
    static func spaceImage(_ name: String, size: CGFloat, weight: NSFont.Weight = .regular) -> NSImage? {
        IoniconSpaceGlyph.image(forSymbol: name, pointSize: size) ?? image(name, size: size, weight: weight)
    }

    static func image(_ name: String, size: CGFloat, weight: NSFont.Weight = .regular) -> NSImage? {
        if name == ignoreCacheReload { return ignoreCacheReloadImage(size: size, weight: weight) }
        if name == sliders { return slidersImage(size: size, weight: weight) }
        if name == siteControls { return siteControlsImage(size: size) }
        return NSImage(systemSymbolName: name, accessibilityDescription: nil)?
            .withSymbolConfiguration(.init(pointSize: size, weight: weight))
    }

    /// A glyph before an address or a search: Arc's short-handled magnifier (ArcGlassImage) in place of SF's
    /// `magnifyingglass`, whose handle reaches twice as far past the ring (bug-1400), and SF's symbols for the rest.
    static func addressImage(_ name: String, size: CGFloat) -> NSImage? {
        name == "magnifyingglass" ? ArcGlassImage.image(size: size) : image(name, size: size, weight: .medium)
    }

    /// The symbol for what a refresh button shows (RefreshButton.Glyph, bug-1733).
    static func refresh(_ glyph: RefreshButton.Glyph) -> String {
        switch glyph {
        case .reload: "arrow.clockwise"
        case .ignoreCacheReload: ignoreCacheReload
        case .stop: "xmark"
        }
    }

    /// Arc's double-headed ↻ (icon-browser-navigation-force-reload, bug-942, bug-1733): a circle open from its right to its top,
    /// whose line runs on from the top into a head, and a second head on its own just ahead of that one, with no line
    /// between them. Stroked from Arc's 20 pt vector, its points as offsets from the circle's centre (y up), and sized
    /// and placed as arrow.clockwise is at `size`: the circle's centre sits 1/16 of the height below the image's middle
    /// (NSImageView.pressTurn), its outer edge 0.47 × the point size out.
    private static func ignoreCacheReloadImage(size: CGFloat, weight: NSFont.Weight) -> NSImage? {
        guard let base = image("arrow.clockwise", size: size, weight: weight) else { return nil }
        let s = base.size
        // Arc's line is a touch thicker or thinner as the weight goes.
        let g = DoubleArrowGlyph.self
        let k = size * 0.47 / g.outerRadius
        let line = g.lineWidth * k * (weight == .regular ? 0.9 : weight == .semibold ? 1.12 : weight == .bold ? 1.25 : 1)
        let out = NSImage(size: s, flipped: false) { _ in
            let c = NSPoint(x: s.width / 2, y: s.height / 2 - s.height / 16)
            func at(_ p: DoubleArrowGlyph.Point) -> NSPoint { NSPoint(x: c.x + p.x * k, y: c.y + p.y * k) }
            let p = NSBezierPath()
            p.appendArc(withCenter: c, radius: g.circleRadius * k, startAngle: 0, endAngle: 90, clockwise: true)
            for (i, stroke) in [g.tail, g.backLowerArm, g.frontHead].enumerated() {
                for (j, point) in stroke.enumerated() where i > 0 || j > 0 {
                    if j == 0 { p.move(to: at(point)) } else { p.line(to: at(point)) }
                }
            }
            p.lineWidth = line
            p.lineCapStyle = .round
            p.lineJoinStyle = .round
            NSColor.black.setStroke()
            p.stroke()
            return true
        }
        out.isTemplate = true
        out.accessibilityDescription = "Refresh (Ignore Cache)"
        return out
    }

    /// The tab row's ✕ (or − for a pinned tab that stays): Arc strokes two 2 pt round-capped lines
    /// 4.25 pt out from a centre on a whole point, crisp at 1x. No SF Symbol size matches it, and an
    /// NSImage drawn for it came out thinner and off-centre at 1x, so the button strokes this itself.
    static func closeMark(minus: Bool = false, centre c: CGPoint) -> CGPath {
        let d: CGFloat = 4.25
        let p = CGMutablePath()
        if minus {
            p.move(to: CGPoint(x: c.x - d, y: c.y)); p.addLine(to: CGPoint(x: c.x + d, y: c.y))
        } else {
            p.move(to: CGPoint(x: c.x - d, y: c.y - d)); p.addLine(to: CGPoint(x: c.x + d, y: c.y + d))
            p.move(to: CGPoint(x: c.x - d, y: c.y + d)); p.addLine(to: CGPoint(x: c.x + d, y: c.y - d))
        }
        return p
    }

    /// Arc's separate-from-split glyph (bug-1539), filled, on Arc's 22 pt grid about `c` (y up): a window 15.5 × 13.5
    /// with a 1.5 pt frame whose left side is open between its corners, a divider just right of the middle, and
    /// a 2 pt ↙ arrow coming out through the open side. Measured from Arc 1.176's icon-separate-from-split-opaque: its
    /// corners are tight (2 pt outside, 0.5 pt inside at 45°), so the frame's middle line turns on 1.3 pt.
    static func separateFromSplit(centre c: CGPoint) -> CGPath {
        func at(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: c.x + x, y: c.y + y) }
        let window = CGPath(roundedRect: CGRect(x: c.x - 7.75, y: c.y - 6.75, width: 15.5, height: 13.5),
                            cornerWidth: 1.3, cornerHeight: 1.3, transform: nil)
            .copy(strokingWithWidth: 1.5, lineCap: .butt, lineJoin: .miter, miterLimit: 10)
            .subtracting(CGPath(rect: CGRect(x: c.x - 10, y: c.y - 5.5, width: 3, height: 11), transform: nil))
            .union(CGPath(rect: CGRect(x: c.x - 0.5, y: c.y - 6, width: 1.5, height: 12), transform: nil))
        let corner = CGMutablePath()
        corner.addLines(between: [at(-9, 3), at(-9, -2), at(-4, -2)])
        let shaft = CGMutablePath()
        shaft.addLines(between: [at(-9, -2), at(-4, 3)])
        let arrow = corner.copy(strokingWithWidth: 2, lineCap: .butt, lineJoin: .miter, miterLimit: 10)
            .union(shaft.copy(strokingWithWidth: 2, lineCap: .butt, lineJoin: .miter, miterLimit: 10))
        return window.union(arrow)
    }
}

/// For tests (bug-1733): the last ↻ ⇄ ✕ swap's duration and curve.
@MainActor enum SymbolSwapLog { static var last = "none" }

extension NSImageView {
    /// Arc's refresh ⇄ stop swap (RefreshButton.swapDuration, bug-1733): the old glyph fades while shrinking to 0.7 and
    /// the new one fades in growing from 0.7, both at once, easing out over 150 ms as in Arc 1.177. (The system's
    /// Replace transition un-draws arrow.clockwise over 0.8 s.)
    func swapSymbol(_ image: NSImage?) {
        guard let superview, window != nil, let old = self.image, image != nil else { self.image = image; return }
        let ghost = NSImageView(frame: frame)
        ghost.wantsLayer = true
        ghost.imageScaling = imageScaling
        ghost.image = old
        ghost.contentTintColor = contentTintColor
        superview.addSubview(ghost, positioned: .above, relativeTo: self)
        self.image = image
        guard let layer, let ghostLayer = ghost.layer else { ghost.removeFromSuperview(); return }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        CATransaction.setCompletionBlock { ghost.removeFromSuperview() }
        // A press turn still settling goes out with the old glyph; the new one starts square.
        ghostLayer.transform = layer.transform
        for key in layer.animationKeys() ?? [] where key.hasPrefix("turn") {
            if let turn = layer.animation(forKey: key) { ghostLayer.add(turn, forKey: key) }
            layer.removeAnimation(forKey: key)
        }
        layer.transform = CATransform3DIdentity
        layer.setValue(nil, forKey: "turn")
        ghostLayer.opacity = 0
        ghostLayer.add(Self.swapAnimation(ghostLayer, fadeIn: false), forKey: "swap")
        layer.add(Self.swapAnimation(layer, fadeIn: true), forKey: "swap")
        CATransaction.commit()
    }

    private static func swapAnimation(_ layer: CALayer, fadeIn: Bool) -> CAAnimationGroup {
        let c = centre(of: layer)
        var small = CATransform3DMakeTranslation(c.x, c.y, 0)
        small = CATransform3DScale(small, RefreshButton.swapScale, RefreshButton.swapScale, 1)
        small = CATransform3DTranslate(small, -c.x, -c.y, 0)
        // Added to whatever turn the glyph has.
        let scale = CABasicAnimation(keyPath: "transform")
        scale.isAdditive = true
        scale.fromValue = NSValue(caTransform3D: fadeIn ? small : CATransform3DIdentity)
        scale.toValue = NSValue(caTransform3D: fadeIn ? CATransform3DIdentity : small)
        let fade = CABasicAnimation(keyPath: "opacity")
        fade.fromValue = fadeIn ? 0 : 1
        fade.toValue = fadeIn ? 1 : 0
        let group = CAAnimationGroup()
        group.animations = [scale, fade]
        group.duration = RefreshButton.swapDuration
        let k = RefreshButton.swapCurve.map { Float($0) }
        group.timingFunction = CAMediaTimingFunction(controlPoints: k[0], k[1], k[2], k[3])
        if fadeIn { SymbolSwapLog.last = "\(group.duration) \(RefreshButton.swapCurve.map { "\($0)" }.joined(separator: ","))" }
        return group
    }

    /// Arc's press on the refresh arrow (same capture): a quarter turn clockwise about the arrow's
    /// circle while the button is down, back on release. The sidebar springs past each endpoint. A
    /// turn is added on top of one still running, so a quick click only nudges the arrow.
    func pressTurn(_ down: Bool, spring: Spring? = nil) {
        // arrow.clockwise's circle sits 1/16 of the image's height below the image's centre.
        turn(to: down ? 90 : 0, below: (image?.size.height ?? 0) / 16, spring: spring)
    }

    /// Clockwise to `degrees` from upright, about a point `below` its centre.
    func turn(to degrees: Double, below: CGFloat = 0, spring: Spring? = nil) {
        guard let layer else { return }
        let to = CGFloat(degrees) * .pi / 180
        let from = layer.value(forKey: "turn") as? CGFloat ?? 0
        guard to != from else { return }
        layer.setValue(to, forKey: "turn")
        let flipped = layer.contentsAreFlipped()
        var c = Self.centre(of: layer)
        c.y += (flipped ? 1 : -1) * below
        func turned(_ angle: CGFloat) -> CATransform3D {
            var t = CATransform3DMakeTranslation(c.x, c.y, 0)
            t = CATransform3DRotate(t, flipped ? angle : -angle, 0, 0, 1)
            return CATransform3DTranslate(t, -c.x, -c.y, 0)
        }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        layer.transform = turned(to)
        if window != nil, !ReduceMotion.isOn {
            // Sample the angle so the pivot stays fixed, including during the sidebar spring's overshoot.
            let steps = 30
            let turn = CAKeyframeAnimation(keyPath: "transform")
            turn.duration = spring?.settlingDuration ?? 0.15
            turn.values = (0...steps).map { step in
                let t = Double(step) / Double(steps)
                let progress = spring?.value(target: 1.0, time: t * turn.duration) ?? t
                return NSValue(caTransform3D: turned((from - to) * (1 - progress)))
            }
            turn.isAdditive = true
            turn.timingFunction = CAMediaTimingFunction(name: spring == nil ? .easeInEaseOut : .linear)
            turn.beginTime = layer.convertTime(CACurrentMediaTime(), from: nil)
            layer.add(turn, forKey: "turn\(turn.beginTime)")
        }
        CATransaction.commit()
    }

    /// The double-headed ↻'s full turn when a load starts (clockwise) or ends (anticlockwise), on Arc's spring
    /// (RefreshButton.spinTurns, bug-1733), about the arrow's circle as pressTurn turns it.
    func spin(_ direction: RefreshButton.Spin) {
        guard let layer, window != nil else { return }
        let flipped = layer.contentsAreFlipped()
        var c = Self.centre(of: layer)
        c.y += (flipped ? 1 : -1) * (image?.size.height ?? 0) / 16
        let sign: CGFloat = (direction == .clockwise) == flipped ? 1 : -1
        func turned(_ turns: Double) -> CATransform3D {
            var t = CATransform3DMakeTranslation(c.x, c.y, 0)
            t = CATransform3DRotate(t, sign * CGFloat(turns) * 2 * .pi, 0, 0, 1)
            return CATransform3DTranslate(t, -c.x, -c.y, 0)
        }
        let steps = 60
        let d = RefreshButton.spinDuration
        let anim = CAKeyframeAnimation(keyPath: "transform")
        anim.values = (0...steps).map { NSValue(caTransform3D: turned(RefreshButton.spinTurns(at: d * Double($0) / Double(steps)) - 1)) }
        anim.isAdditive = true
        anim.duration = d
        anim.calculationMode = .linear
        layer.add(anim, forKey: "spin")
    }

    /// The layer's centre relative to its anchor: AppKit keeps a view layer's anchor where it likes.
    private static func centre(of layer: CALayer) -> CGPoint {
        CGPoint(x: layer.bounds.width * (0.5 - layer.anchorPoint.x), y: layer.bounds.height * (0.5 - layer.anchorPoint.y))
    }
}

enum SidebarText {
    /// NSTextField draws its text this far in from its frame; labels are placed that much
    /// further left so the text lands where SwiftUI's Text put it.
    static let inset: CGFloat = 2
}

extension NSTextField {
    static func sidebarLabel(size: CGFloat, weight: NSFont.Weight = .regular) -> NSTextField {
        let l = SidebarLabel(labelWithString: "")
        l.font = .systemFont(ofSize: size, weight: weight)
        l.lineBreakMode = .byTruncatingTail
        l.usesSingleLineMode = true
        l.maximumNumberOfLines = 1
        l.cell?.truncatesLastVisibleLine = true
        return l
    }
}

/// A row's name or subtitle. AppKit asks the view under the pointer whether it takes the click that brings Pesto forward,
/// and that is often the label: it answers as the row it sits on does (bug-1015).
final class SidebarLabel: NSTextField {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool {
        var view = superview
        while let v = view, !(v is SidebarRowView) { view = v.superview }
        return view?.acceptsFirstMouse(for: event) ?? super.acceptsFirstMouse(for: event)
    }
}

extension NSView {
}

/// SidebarIconButton for AppKit rows: a glyph with a rounded hover fill and an Arc tooltip.
final class SidebarGlyphButton: NSView {
    var action: () -> Void
    let size: NSSize
    private let glyph = NSImageView()
    /// The + that opens the creation menu, turned 45° into an × while it is open (Arc's PlusMenuIcon).
    private var plusMark: CAShapeLayer?
    private var shownSymbol: String?
    /// The size and weight `shownSymbol` was drawn at.
    private var shownSymbolStyle: (size: CGFloat, weight: NSFont.Weight)?
    /// Arc turns the refresh arrow while it is pressed (NSImageView.pressTurn).
    private static let refreshPressSpring = Spring(response: 0.28, dampingRatio: 0.64)
    private var turnsOnPress = false
    /// Stroked instead of the image (SidebarSymbols.closeMark).
    private var mark: CAShapeLayer?
    private var markMinus = false
    /// Filled in place of `mark` while ⌥ turns a split pane's ✕ into Arc's separate button (bug-1539).
    private var separateMark: CAShapeLayer?
    private var tip: ArcTooltipAnchorView?
    private var hovering = false { didSet { if hovering != oldValue { refresh(hoverChanged: true) } } }
    var hoverFade: SidebarHoverFade?
    var colors: SidebarColors { didSet { if colors != oldValue { refresh() } } }

    /// Header buttons follow the app's active state (nil: the plain sidebar tone).
    var active: Bool? { didSet { if active != oldValue { refresh() } } }
    var enabled = true { didSet { if enabled != oldValue { refresh() } } }
    /// Drawn in this colour instead of the sidebar's glyph tone.
    var tint: NSColor? { didSet { if tint != oldValue { refresh() } } }
    /// A tab row's speaker: drawn in the row glyph tone (SidebarTones.rowGlyph), as the row's ✕ is (bug-1790).
    var rowGlyph = false { didSet { if rowGlyph != oldValue { refresh() } } }
    /// Keeps the hover fill while what it opened is open (the player's volume drawer).
    var highlighted = false { didSet { if highlighted != oldValue { refresh() } } }
    /// Right-click, ⌃-click or a held press (ButtonHold): Back and Forward's history (bug-416).
    var secondaryAction: ((NSView) -> Void)?
    /// Takes the click that reaches it while its window isn't key: a button on a card that never becomes key, as the tab
    /// card's are (TabHoverCardController).
    var takesFirstClick = false
    private let hold = ButtonHold()
    /// The press began here. An open menu keeps the mouse-down that closes it, and the release alone must not act.
    private var tookPress = false
    /// The hover fill, on a layer of its own so a press shrinks it (bug-1750).
    private var pressFill: SidebarPressFill!
    /// A pane can fit the hover fill inside its highlight in the button's local coordinates.
    var hoverFillFrame: NSRect? { didSet { if hoverFillFrame != oldValue { needsLayout = true } } }
    /// Back and Forward push their arrow the way it points while held (bug-1750).
    var pressKind = SidebarButtonPress.Kind.other
    /// The address field scales its hover fill and glyph about the same centre.
    var scalesOnPress = false

    init(symbol: String, size: CGFloat, height: CGFloat? = nil, iconSize: CGFloat, weight: NSFont.Weight = .medium, help: String,
         optionHelp: String? = nil, colors: SidebarColors, hoverFade: SidebarHoverFade? = nil, action: @escaping () -> Void) {
        self.size = NSSize(width: size, height: height ?? min(size, 28))
        self.colors = colors
        self.hoverFade = hoverFade
        self.action = action
        super.init(frame: NSRect(origin: .zero, size: self.size))
        wantsLayer = true
        layer?.cornerRadius = ButtonSize.corner(height: self.size.height)
        layer?.cornerCurve = .continuous
        pressFill = SidebarPressFill(in: self)
        glyph.animations = [#keyPath(NSImageView.contentTintColor): CABasicAnimation()]
        glyph.image = SidebarSymbols.image(symbol, size: iconSize, weight: weight)
        shownSymbol = symbol
        shownSymbolStyle = (iconSize, weight)
        glyph.imageScaling = .scaleNone
        glyph.frame = bounds
        glyph.autoresizingMask = [.width, .height]
        addSubview(glyph)
        if !help.isEmpty {
            tip = ArcTooltipAnchorView.attach(to: self, help: help)
            tip?.optionText = optionHelp
        }
        refresh()
    }

    required init?(coder: NSCoder) { fatalError() }

    /// Opt in where the glyph is a separate control, rather than part of a labelled row.
    func exposeAsButton(_ label: String) {
        setAccessibilityElement(true)
        setAccessibilityRole(.button)
        setAccessibilityLabel(label)
    }

    override func accessibilityPerformPress() -> Bool {
        guard isAccessibilityElement(), accessibilityRole() == .button, enabled, !isHiddenOrHasHiddenAncestor else { return false }
        action()
        return true
    }

    /// Shows Arc's 14 × 14 pt menu + in place of the image; `open` turns it into an × on a spring.
    func setMenuOpen(_ open: Bool, animated: Bool = true) {
        let m: CAShapeLayer
        if let plusMark {
            m = plusMark
        } else {
            m = CAShapeLayer()
            m.fillColor = nil
            m.lineWidth = 2
            m.lineCap = .round
            m.actions = ["path": NSNull(), "strokeColor": NSNull(), "hidden": NSNull(), "bounds": NSNull(), "position": NSNull(), "transform": NSNull()]
            layer?.addSublayer(m)
            plusMark = m
            needsLayout = true
            refresh()
        }
        glyph.isHidden = true
        mark?.isHidden = true
        m.isHidden = false
        SidebarPlusMark.turn(m, open: open, animated: animated && window != nil && !ReduceMotion.isOn)
    }

    /// `animated` swaps another symbol in the way Arc swaps refresh and stop.
    func setSymbol(_ symbol: String, iconSize: CGFloat, weight: NSFont.Weight = .medium, help: String, animated: Bool = false) {
        turnsOnPress = animated && symbol == "arrow.clockwise"
        // The sidebar's top bar sets every button again on each load tick and badge update: the symbol it already shows
        // isn't looked up and drawn again (bug-2260). Not while the plus mark has the glyph hidden (setMenuOpen).
        if shownSymbol == symbol, !glyph.isHidden, let style = shownSymbolStyle, style.size == iconSize, style.weight == weight {
            setHelp(help)
            return
        }
        let image = SidebarSymbols.image(symbol, size: iconSize, weight: weight)
        if animated, shownSymbol != nil, shownSymbol != symbol {
            glyph.swapSymbol(image)
            setHelp(help)
        } else {
            setGlyph(image, help: help)
        }
        shownSymbol = symbol
        shownSymbolStyle = (iconSize, weight)
    }

    /// The double-headed ↻'s turn at either end of a load (bug-1733).
    func spin(_ direction: RefreshButton.Spin) { glyph.spin(direction) }

    /// Arc's link → checkmark → link after a click on Copy Link (bug-361).
    func playCopyCheck(glyphSize: CGFloat) { glyph.playCopyCheck(glyphSize: glyphSize) }

    var shownImage: NSImage? { glyph.image }

    func setGlyph(_ image: NSImage?, help: String) {
        shownSymbol = nil
        glyph.image = image
        glyph.isHidden = false
        plusMark?.isHidden = true
        mark?.isHidden = true
        separateMark?.isHidden = true
        setHelp(help)
    }

    /// Aligns the fill and its stroke on the same vertical pixel grid in a tab row.
    func alignCloseMarkWithFill() {
        pressFill.verticalAlignmentView = self
        needsLayout = true
    }

    /// Shows the tab row's ✕ / − (SidebarSymbols.closeMark) in place of the image.
    func setCloseMark(minus: Bool, help: String) {
        if mark == nil {
            let m = CAShapeLayer()
            m.fillColor = nil
            m.lineWidth = 2
            m.lineCap = .round
            m.actions = ["path": NSNull(), "strokeColor": NSNull(), "hidden": NSNull()]
            layer?.addSublayer(m)
            mark = m
        }
        markMinus = minus
        shownSymbol = nil
        glyph.isHidden = true
        plusMark?.isHidden = true
        mark?.isHidden = false
        separateMark?.isHidden = true
        needsLayout = true
        refresh()
        setHelp(help)
    }

    func showsSymbol(_ symbol: String) -> Bool { shownSymbol == symbol }

    func setHelp(_ help: String) {
        if let tip { (tip.text, tip.keys) = ArcTooltipLabel.split(help) } else if !help.isEmpty { tip = ArcTooltipAnchorView.attach(to: self, help: help) }
    }

    /// Arc 1.170 draws these glyphs at roughly 26% black while the app is in the background; with
    /// the app active its header glyphs darken to ~59% black, disabled ones stay at ~24%.
    private func refresh(hoverChanged: Bool = false, animateInk: Bool = false) {
        let tint: NSColor
        if colors.isDark || ((mark != nil || rowGlyph) && active == nil) {
            // Arc's row ✕ is a touch brighter than its other glyphs (white 0.6 over the hover fill, 1x); on a light theme the
            // row's ✕ and speaker take the tone Arc's glyphs have with Arc in front (bug-1790).
            let t = SidebarTones.rowGlyph(dark: colors.isDark, close: mark != nil)
            tint = enabled ? (t.white ? NSColor.white : NSColor.black).withAlphaComponent(t.alpha)
                : colors.textTertiary.withAlphaComponent(colors.textTertiary.alphaComponent * 0.55)
        } else if let active {
            tint = NSColor.black.withAlphaComponent(enabled && active ? 0.59 : 0.24)
        } else {
            tint = enabled ? colors.glyph : colors.textTertiary.withAlphaComponent(colors.textTertiary.alphaComponent * 0.55)
        }
        // Held, the glyph turns nearly opaque, as Arc's does (bug-1750).
        let resting = self.tint ?? tint
        let ink = pressFill.pressed
            ? resting.withAlphaComponent(SidebarButtonPress.glyphOpacity(resting: resting.alphaComponent, pressed: true)) : resting
        if animateInk {
            NSAnimationContext.runAnimationGroup { context in
                context.duration = SidebarButtonPress.duration
                glyph.animator().contentTintColor = ink
            }
        } else {
            glyph.contentTintColor = ink
        }
        plusMark?.strokeColor = ink.cgColor
        mark?.strokeColor = ink.cgColor
        separateMark?.fillColor = ink.cgColor
        let fill = ((hovering || highlighted) && enabled ? colors.hoverFill : .clear).cgColor
        if let hoverFade {
            let animate = hoverChanged && enabled && window != nil && !isHiddenOrHasHiddenAncestor
            SidebarHoverFade.fill(fill, on: pressFill.layer, fade: animate ? hoverFade : nil)
        } else {
            pressFill.layer.backgroundColor = fill
        }
    }

    /// Held or let go (bug-1750): the fill shrinks about its middle and Back's and Forward's arrow moves the way it points.
    private func setPressed(_ on: Bool, animated: Bool = true) {
        let on = on && enabled
        guard on != pressFill.pressed else { return }
        pressFill.press(on, animated: animated && window != nil, scaling: scalesOnPress ? layer : nil)
        // The glyph's ink fades to its held tone and back over the fill's time.
        let animateInk = animated && window != nil && !ReduceMotion.isOn
        // A crossfade would show two copies of a moving arrow. Animate its tint instead.
        let movingGlyph = turnsOnPress || pressKind != .other
        if animateInk, !movingGlyph, let g = glyph.layer {
            let fade = CATransition()
            fade.type = .fade
            fade.duration = SidebarButtonPress.duration
            g.add(fade, forKey: "pressInk")
        }
        refresh(animateInk: animateInk && movingGlyph)
        guard pressKind != .other, let g = glyph.layer else { return }
        nudged = on ? SidebarButtonPress.nudge(pressKind) : 0
        let spring = CASpringAnimation(perceptualDuration: 0.22, bounce: 0.17)
        SidebarPressFill.move(g, keyPath: "transform.translation.x", to: nudged, animated: animated && window != nil, spring: spring)
    }
    /// How far the press moved the glyph (Refresh's turn moves its layer too, about the ring's centre).
    private var nudged = 0.0

    /// How far the glyph sits below the box's centre: Arc's title-row boxes stand 1 pt above the traffic lights, their
    /// glyphs on them (bug-1730).
    var glyphDrop: CGFloat = 0 {
        didSet {
            guard glyphDrop != oldValue else { return }
            glyph.frame = bounds.offsetBy(dx: 0, dy: isFlipped ? glyphDrop : -glyphDrop)
            needsLayout = true
        }
    }

    override func layout() {
        super.layout()
        // The fill takes the corners the button is given (7 pt, or the dock's 6).
        pressFill.place(in: hoverFillFrame ?? bounds, corner: layer?.cornerRadius ?? CGFloat(ButtonSize.medium.corner))
        glyph.frame = bounds.offsetBy(dx: 0, dy: isFlipped ? glyphDrop : -glyphDrop)
        // The centre on a whole point of the window: a dragged sidebar width is fractional.
        let mid = convert(CGPoint(x: bounds.midX, y: bounds.midY - (isFlipped ? -glyphDrop : glyphDrop)), to: nil)
        let centre = convert(CGPoint(x: mid.x.rounded(), y: mid.y.rounded()), from: nil)
        if let plusMark {
            // Turned about its own centre, so the layer sits on the glyph, not on the button.
            plusMark.bounds = CGRect(x: 0, y: 0, width: 14, height: 14)
            plusMark.position = centre
            plusMark.path = SidebarPlusMark.path
            plusMark.contentsScale = window?.backingScaleFactor ?? 2
        }
        let closeCentre = CGPoint(x: centre.x, y: pressFill.verticalAlignmentView == nil ? centre.y : pressFill.layer.position.y)
        if let separateMark {
            separateMark.frame = bounds
            separateMark.path = SidebarSymbols.separateFromSplit(centre: closeCentre)
            separateMark.contentsScale = window?.backingScaleFactor ?? 2
        }
        guard let mark else { return }
        mark.frame = bounds
        mark.path = SidebarSymbols.closeMark(minus: markMinus, centre: closeCentre)
        mark.contentsScale = window?.backingScaleFactor ?? 2
    }

    override func viewDidChangeBackingProperties() {
        super.viewDidChangeBackingProperties()
        mark?.contentsScale = window?.backingScaleFactor ?? 2
        separateMark?.contentsScale = window?.backingScaleFactor ?? 2
        plusMark?.contentsScale = window?.backingScaleFactor ?? 2
        if pressFill?.verticalAlignmentView != nil { needsLayout = true }
    }

    override var mouseDownCanMoveWindow: Bool { false }
    /// The sidebar header's ← → ↻ lie in the hidden title bar's band beside the traffic lights, where AppKit (macOS 27)
    /// zooms the window for a double click on a plain view. As the toolbar's buttons (bug-1078), the button keeps its presses
    /// by answering this as NSControl does: two quick clicks on Back go back twice and the window stays as it is (bug-1671).
    @objc(_opaqueRectForWindowMoveWhenInTitlebar)
    func titlebarDragExclusion() -> NSRect { hitArea }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { takesFirstClick || takesClickFromChildWindow }
    // Rows hide their buttons rather than remove them: a hidden one must not take the row's
    // clicks or run the action it had when it last showed (AppKit's hitTest skips hidden views).
    override func hitTest(_ point: NSPoint) -> NSView? {
        !isHiddenOrHasHiddenAncestor && frame.insetBy(dx: -hitOutset, dy: 0).contains(point) ? self : nil
    }

    /// Clicks and hover reach this far past the drawn box, left and right (the sidebar header's 2 pt gaps, bug-818).
    var hitOutset: CGFloat = 0 { didSet { if hitOutset != oldValue { updateTrackingAreas() } } }
    private var hitArea: NSRect { bounds.insetBy(dx: -hitOutset, dy: 0) }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        for t in trackingAreas where t.owner === self { removeTrackingArea(t) }
        // A new area under the pointer gets no mouseEntered, so without assumeInside it never sends
        // the mouseExited either and the hover fill sticks (buttons moved under a resting pointer).
        let area = hitOutset > 0 ? hitArea : PointerInside.hoverRect(bounds: bounds, visible: visibleRect)
        let inside = window.map { area.contains(convert(PointerHover.pointer($0), from: nil)) } ?? false
        var options: NSTrackingArea.Options = [.mouseEnteredAndExited, .activeAlways]
        if hitOutset == 0 { options.insert(.inVisibleRect) }
        if inside { options.insert(.assumeInside) }
        addTrackingArea(NSTrackingArea(rect: hitOutset > 0 ? hitArea : .zero, options: options, owner: self, userInfo: nil))
        if hovering != inside { hovering = inside }
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        // A button that appears under a resting pointer (a row's hover buttons) is hovered at once.
        if let w = window { hovering = hitArea.contains(convert(PointerHover.pointer(w), from: nil)) }
    }

    // Rows hide their buttons rather than remove them; a button shown again under the pointer is hovered.
    override func viewDidHide() { hovering = false; setPressed(false, animated: false) }
    override func viewDidUnhide() {
        viewDidMoveToWindow()
        if mark != nil { needsLayout = true }   // the row may have scrolled while hidden
    }

    override func setFrameOrigin(_ newOrigin: NSPoint) {
        super.setFrameOrigin(newOrigin)
        if mark != nil { needsLayout = true }
    }

    override func mouseEntered(with event: NSEvent) { hovering = true }
    override func mouseExited(with event: NSEvent) { hovering = false }
    /// A repeated press that belongs to the view under the pointer now (bug-1347), and one that came back from it.
    private let repeatPress = RepeatPress()

    override func mouseDown(with event: NSEvent) {
        tookPress = true
        if repeatPress.down(event, owner: self) { return }
        setPressed(true)
        // A held press opens the history menu, which takes the release: the fill grows back as it opens.
        if hold.down(event, enabled: enabled, secondary: secondaryAction.map { f in { [weak self] in
            guard let self else { return }
            self.setPressed(false)
            f(self)
        } }) { return }
        if turnsOnPress, enabled { glyph.pressTurn(true, spring: Self.refreshPressSpring) }
    }
    override func mouseDragged(with event: NSEvent) {
        if repeatPress.dragged(event) { return }
        let inside = hitArea.contains(convert(event.locationInWindow, from: nil))
        // Dragged off, the fill grows back, as a release there does nothing (SidebarButtonPress.scale).
        setPressed(SidebarButtonPress.scale(pressed: true, inside: inside) != 1)
        if turnsOnPress, enabled { glyph.pressTurn(inside, spring: Self.refreshPressSpring) }
    }
    override func mouseUp(with event: NSEvent) {
        let tookPress = tookPress
        self.tookPress = false
        if repeatPress.up(event) { return }
        setPressed(false)
        if turnsOnPress { glyph.pressTurn(false, spring: Self.refreshPressSpring) }
        if hold.up() { return }
        if tookPress, enabled, hitArea.contains(convert(event.locationInWindow, from: nil)) { action() }
    }
    override func rightMouseDown(with event: NSEvent) {
        guard enabled, let secondaryAction else { return super.rightMouseDown(with: event) }
        secondaryAction(self)
    }
}

/// FaviconView for AppKit rows: the cached favicon, one-colour glyphs flipped to suit the fill,
/// a globe while there is none.
final class SidebarFaviconView: NSImageView {
    /// What stands in while there is no icon: a globe, or Arc's grey square on a tab's row (SidebarRowLook, bug-2206).
    enum Blank { case globe, square }
    var blank: Blank = .globe
    /// Arc's square, 14 pt in the favicon's place, shown only while `blank` is `.square` and no icon is on hand.
    private lazy var blankSquare: CALayer = {
        let l = CALayer()
        l.cornerRadius = CGFloat(SidebarRowLook.BlankFavicon.corner)
        l.cornerCurve = .continuous
        l.isHidden = true
        layer?.addSublayer(l)
        return l
    }()
    private var shown: (NSImage?, Bool, Bool, Double)?

    /// A tab's row (or a split's cell): Arc's grey square while the page has no icon (bug-2206).
    static func tabRow() -> SidebarFaviconView {
        let v = SidebarFaviconView()
        v.blank = .square
        return v
    }

    init(size: CGFloat = PestoMetrics.favicon) {
        super.init(frame: NSRect(x: 0, y: 0, width: size, height: size))
        imageScaling = .scaleProportionallyUpOrDown
        wantsLayer = true
        layer?.cornerCurve = .continuous
    }

    required init?(coder: NSCoder) { fatalError() }

    override var mouseDownCanMoveWindow: Bool { false }
    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    /// `opacity` below 1 draws the icon faded (UnloadedTabFade). It isn't the view's alpha, which a drag over the list sets
    /// (DropDecor).
    func show(_ icon: NSImage?, flip: Bool, colors: SidebarColors, opacity: Double = 1) {
        if let s = shown, s.0 === icon, s.1 == flip, s.2 == colors.isDark, s.3 == opacity { return }
        shown = (icon, flip, colors.isDark, opacity)
        let size = frame.width
        if let icon {
            imageScaling = .scaleProportionallyUpOrDown
            if flip {
                let t = icon.copy() as! NSImage
                t.isTemplate = true
                image = t
                contentTintColor = colors.monoGlyph.multipliedAlpha(opacity)
            } else {
                image = opacity < 1 ? Self.faded(icon, opacity) : icon
                contentTintColor = nil
            }
            layer?.cornerRadius = size * 0.22
            layer?.masksToBounds = true
        } else if blank == .square {
            image = nil
            contentTintColor = nil
            layer?.masksToBounds = false
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            let side = CGFloat(SidebarRowLook.BlankFavicon.side)
            blankSquare.frame = CGRect(x: (size - side) / 2, y: (size - side) / 2, width: side, height: side)
            blankSquare.backgroundColor = colors.textPrimary
                .withAlphaComponent(colors.textPrimary.alphaComponent * SidebarRowLook.BlankFavicon.inkOpacity(dark: colors.isDark))
                .multipliedAlpha(opacity).cgColor
            blankSquare.isHidden = false
            CATransaction.commit()
            return
        } else {
            imageScaling = .scaleNone
            image = SidebarSymbols.image("globe", size: size * 0.8)
            contentTintColor = colors.textTertiary.multipliedAlpha(opacity)
            layer?.masksToBounds = false
        }
    }

    override var image: NSImage? {
        didSet { if image != nil, blank == .square, !blankSquare.isHidden { blankSquare.isHidden = true } }
    }

    private static func faded(_ icon: NSImage, _ opacity: Double) -> NSImage {
        NSImage(size: icon.size, flipped: false) { rect in
            icon.draw(in: rect, from: .zero, operation: .sourceOver, fraction: opacity)
            return true
        }
    }

    func showMark(_ mark: NSImage, colors: SidebarColors, color: NSColor? = nil) {
        shown = nil
        imageScaling = .scaleProportionallyUpOrDown
        image = mark
        contentTintColor = color ?? colors.monoGlyph
        layer?.masksToBounds = false
    }
}

/// Arc's keyboard-focus ring: 2 pt systemYellow with black 6/6 dashes, inside the edge.
final class FocusRingLayer: CALayer {
    private let yellow = CAShapeLayer()
    private let dashes = CAShapeLayer()
    private var radius = PestoMetrics.rowCorner
    /// Arc's ring round the open tab of a site in developer mode (TabHighlightView,
    /// TabHighlightState.developerTab, bug-139): systemYellow under black dashes at 80 %, a
    /// radius of 11, and dashes cut to the edge's length (1/60, 1/80 or 1/100 of it by width).
    private(set) var developer = false

    convenience init(radius: CGFloat) {
        self.init()
        self.radius = radius
    }

    /// ⌃Space's ring with the address in the sidebar (SidebarKeyRing, bug-1387): one solid 2 pt line in the space's ink,
    /// as Arc 1.176 draws it (dark olive on a light space, white on a dark one), no dashes.
    private(set) var ink = false

    convenience init(ink color: NSColor, radius: CGFloat = PestoMetrics.rowCorner) {
        self.init()
        ink = true
        self.radius = radius
        dashes.isHidden = true
        setInk(color)
    }

    func setInk(_ color: NSColor) {
        guard ink else { return }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        yellow.strokeColor = color.cgColor
        CATransaction.commit()
    }

    convenience init(developer: Bool) {
        self.init()
        guard developer else { return }
        self.developer = true
        radius = 11
        yellow.strokeColor = NSColor.systemYellow.cgColor
        dashes.strokeColor = NSColor.black.cgColor
        dashes.opacity = 0.8
    }

    override init() {
        super.init()
        for l in [yellow, dashes] {
            l.fillColor = nil
            l.lineWidth = 2
            addSublayer(l)
        }
        yellow.strokeColor = NSColor(red: 1, green: 0.8, blue: 0, alpha: 1).cgColor
        dashes.strokeColor = NSColor.black.withAlphaComponent(0.92).cgColor
        dashes.lineDashPattern = [6, 6]
    }

    override init(layer: Any) { super.init(layer: layer) }
    required init?(coder: NSCoder) { fatalError() }

    override func layoutSublayers() {
        super.layoutSublayers()
        let rect = bounds.insetBy(dx: 1, dy: 1)
        let r = developer ? min(radius, rect.width / 2, rect.height / 2) : radius - 1
        let path = CGPath(roundedRect: rect, cornerWidth: r, cornerHeight: r, transform: nil)
        yellow.frame = bounds
        yellow.path = path
        dashes.frame = bounds
        if developer, rect.width > 0 {
            let count = rect.width < 210 ? 60 : rect.width < 346 ? 80 : 100
            let edge = 2 * rect.width + 2 * rect.height - 8 * r + 2 * .pi * r
            let d = NSNumber(value: Double(edge) / Double(count))
            dashes.lineDashPattern = [d, d]
        }
        dashes.path = path
    }
}

/// Arc's SlashView: between a pinned tab's favicon and its name once the tab has left its
/// pinned page (bug-139). A 2 pt round-capped stroke corner to corner of a 4 × 15 pt box,
/// in TabCellSlash (black or white at 30 %).
final class SidebarSlashView: NSView {
    static let size = NSSize(width: 4, height: 15)
    var color: NSColor = .gray { didSet { if color != oldValue { needsDisplay = true } } }

    override func hitTest(_ point: NSPoint) -> NSView? { nil }
    /// Whole while its row slides past the list's edge (see PressView).
    override var visibleRect: NSRect { bounds }

    override func draw(_ dirtyRect: NSRect) {
        let p = NSBezierPath()
        p.move(to: NSPoint(x: 1, y: 1))
        p.line(to: NSPoint(x: bounds.width - 1, y: bounds.height - 1))
        p.lineWidth = 2
        p.lineCapStyle = .round
        color.setStroke()
        p.stroke()
    }
}

/// What a drag over the list does to one row (SidebarDropPreview).
struct DropDecor: Equatable {
    var dimmed = false
    var nudge: CGFloat = 0
    /// "Move to Folder" / "Add to Split" on a folder or split the drop goes into.
    var badge: Badge?
    /// The row turns into what the drop makes.
    var combine: CombineDropPreview.Kind?
    var combineDragged: UUID?

    struct Badge: Equatable {
        let symbol: String
        let label: String
    }
}

@MainActor
extension NSView {
    /// Arc moves the layer's anchor to its centre; AppKit owns a layer-backed view's anchor, so the
    /// transform carries the centre instead.
    func springPress(_ down: Bool, scale s: Double) {
        guard let layer else { return }
        var to = CATransform3DIdentity
        if down {
            let a = layer.anchorPoint
            let c = CGPoint(x: bounds.width * (0.5 - a.x), y: bounds.height * (0.5 - a.y))
            to = CATransform3DTranslate(CATransform3DScale(CATransform3DMakeTranslation(c.x, c.y, 0), s, s, 1), -c.x, -c.y, 0)
        }
        let spring = CASpringAnimation(keyPath: "transform")
        spring.fromValue = NSValue(caTransform3D: layer.presentation()?.transform ?? CATransform3DIdentity)
        spring.toValue = NSValue(caTransform3D: to)
        spring.mass = 1
        spring.stiffness = SidebarRowPress.stiffness
        spring.damping = SidebarRowPress.damping
        spring.duration = spring.settlingDuration
        spring.fillMode = .forwards
        spring.isRemovedOnCompletion = !down
        layer.add(spring, forKey: "press_bounce")
    }
}

// MARK: - Row base

@MainActor
class SidebarRowView: NSView {
    /// A row whose item left the list fades out over the rows moving up, and takes no clicks while it does: in Arc
    /// (1.175, bug-1347) the next click on the same × archives the tab that slid under the pointer, not the one already gone.
    var isLeaving = false

    override func hitTest(_ point: NSPoint) -> NSView? { isLeaving ? nil : super.hitTest(point) }

    /// Arc's selection while a row's name is edited (bug-944): the row's ink at 20 % over the row, as the URL field's,
    /// not the system's accent colour. The window's field editor is shared, so its colours go back when the edit ends.
    private let renameTint = FieldEditorTint()

    func themeRenameEditor(_ field: NSTextField) {
        renameTint.apply(to: field, selection: Self.renameSelection(ink: colors.textPrimary), caret: colors.textPrimary)
    }

    func restoreRenameEditor(_ field: NSTextField) {
        renameTint.restore()
    }

    /// The selection's colours for a row whose text is `ink`.
    static func renameSelection(ink: NSColor) -> [NSAttributedString.Key: Any] {
        [.backgroundColor: ink.withAlphaComponent(0.2), .foregroundColor: ink]
    }

    weak var list: SpaceListView?
    let key: SpaceListView.RowKey
    var colors: SidebarColors
    var isHovered = false { didSet { if isHovered != oldValue { hoverChanged() } } }
    private(set) var decor = DropDecor()
    private var badgeView: DropBadgeView?
    private var combineView: NSView?
    private var press: (event: NSEvent, point: NSPoint)?
    /// The hover/selection fill. Arc 1.170 draws it 36 pt tall on the 41 pt row pitch, so two
    /// filled rows keep a 5 pt gap (bug-10: Pesto filled all 40 pt and rows touched).
    private let fillLayer = CALayer()
    private struct ShadowGeometry: Equatable {
        var bounds: CGRect
        var cornerRadius: CGFloat
        var reach: CGFloat
    }
    /// Casts the open row's shadow, inside the fill so it goes where the fill goes, masked to what lies outside the
    /// fill: the fill is translucent white, and a shadow under it showed through as grey (bug-831). Lazily created when
    /// the row is first lifted so unselected rows carry no extra layers.
    private var shadowLayer: CALayer?
    private var shadowMask: CAShapeLayer?
    private var shadowGeometry: ShadowGeometry?
    static let fillInset: CGFloat = 2
    /// Arc starts a nested row's fill after its indent, so the gutter by a folder's tabs stays
    /// empty (bug-139). The fill, shadow, drop badge and focus ring all follow it.
    var fillLeading: CGFloat { 0 }
    var fillCorner: CGFloat { PestoMetrics.rowCorner }
    var fillRect: CGRect {
        CGRect(x: fillLeading, y: Self.fillInset, width: max(0, bounds.width - fillLeading), height: max(0, bounds.height - 2 * Self.fillInset))
    }

    init(key: SpaceListView.RowKey, list: SpaceListView, colors: SidebarColors) {
        self.key = key
        self.list = list
        self.colors = colors
        super.init(frame: .zero)
        wantsLayer = true
        layer?.cornerRadius = PestoMetrics.rowCorner
        layer?.cornerCurve = .continuous
        // The open row's shadow spills past the row (bug-831): clipped, it showed only in the 2 pt between the row's edge
        // and its fill, cut flat, and the row read as inset. What the row draws inside rounds its own corners.
        clipsToBounds = false
        fillLayer.cornerRadius = fillCorner
        fillLayer.cornerCurve = .continuous
        // Changes show at once, as the view's own layer background did.
        fillLayer.actions = ["backgroundColor": NSNull(), "position": NSNull(), "bounds": NSNull(), "cornerRadius": NSNull(),
                             "shadowOpacity": NSNull(), "shadowPath": NSNull(), "shadowOffset": NSNull(),
                             "shadowColor": NSNull(), "shadowRadius": NSNull()]
        layer?.insertSublayer(fillLayer, at: 0)
    }

    required init?(coder: NSCoder) { fatalError() }

    override var isFlipped: Bool { true }
    override var mouseDownCanMoveWindow: Bool { false }

    /// `r`, a name's frame centred in the row, where Arc draws its names (bug-2206, SidebarRowLook.titleTop): a pixel
    /// higher on a 1x screen.
    func arcTitleFrame(_ r: NSRect) -> NSRect {
        guard let scale = window?.backingScaleFactor else { return r }
        var r = r
        r.origin.y = CGFloat(SidebarRowLook.titleTop(Double(r.minY), scale: Double(scale)))
        return r
    }

    override func viewDidChangeBackingProperties() {
        super.viewDidChangeBackingProperties()
        needsLayout = true
    }

    /// Settings ▸ Tabs ▸ "Switch tabs from behind other apps" (bug-1015): on, the row hears the click that brings Pesto
    /// forward however macOS orders the two, so that click opens it every time. Off (Arc's), AppKit keeps it.
    /// A click while a Peek or another of Pesto's windows has the keys is taken either way (bug-1124).
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool {
        PageFirstClick.sidebarRowTakesFirstMouse(switchFromBehind: switchesFromBehind,
                                                 broughtPestoForward: PageFirstClickPatch.bringsPestoForward(event))
    }
    var switchesFromBehind: Bool { list?.store.settings.switchTabsFromBehind ?? false }

    func hoverChanged() { refreshBackground() }
    /// The row's resting fill (hover, selection).
    func baseFill() -> NSColor { .clear }
    /// The closed group whose preview (FolderPreview) the pointer resting on this row opens; nil for every other row.
    var previewFolderID: UUID? { nil }
    /// Pointer moved within a hovered row (split rows track which pane it is over).
    func hoverMoved(to point: NSPoint) {}
    /// The item a press at `point` drags; nil when the row can't be dragged.
    func dragItemID(at point: NSPoint) -> UUID? { nil }
    func click(_ event: NSEvent, at point: NSPoint) {}
    func contextMenu(at point: NSPoint) -> NSMenu? { nil }
    /// The tooltip owner under the pointer.
    func tooltipTarget(at point: NSPoint) -> (any ArcTooltipTarget)? { nil }
    func setColors(_ c: SidebarColors) {
        guard c != colors else { return }
        colors = c
        keyRingLayer?.setInk(c.textPrimary)
        refreshBackground()
    }

    /// ⌃Space's ring round the row while it is the ringed stop (SidebarKeyRing, bug-1387), round the fill.
    private var keyRingLayer: FocusRingLayer?
    var showsKeyRing: Bool { keyRingLayer != nil }

    func setKeyRing(_ on: Bool) {
        guard on != showsKeyRing else { return }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        defer { CATransaction.commit() }
        guard on else {
            keyRingLayer?.removeFromSuperlayer()
            keyRingLayer = nil
            return
        }
        let r = FocusRingLayer(ink: colors.textPrimary, radius: fillCorner)
        r.frame = fillRect
        r.zPosition = 11
        layer?.addSublayer(r)
        keyRingLayer = r
    }

    func refreshBackground() {
        var fill = baseFill()
        if decor.combine != nil { fill = .clear } else if decor.badge != nil, fill == .clear { fill = colors.selectedFill }
        fillLayer.backgroundColor = fill.cgColor
    }

    /// Arc's bounce when a close button keeps the item (TabCellView, `deselect`): the row jumps to
    /// 90 % and springs back in ~0.24 s without overshoot (critically damped, recorded at 100 fps).
    func bounce() {
        guard let layer else { return }
        let a = layer.anchorPoint
        let c = CGPoint(x: bounds.width * (0.5 - a.x), y: bounds.height * (0.5 - a.y))
        var t = CATransform3DMakeTranslation(c.x, c.y, 0)
        t = CATransform3DScale(t, 0.9, 0.9, 1)
        t = CATransform3DTranslate(t, -c.x, -c.y, 0)
        let spring = CASpringAnimation(keyPath: "sublayerTransform")
        spring.fromValue = NSValue(caTransform3D: t)
        spring.toValue = NSValue(caTransform3D: CATransform3DIdentity)
        // Critically damped; tuned against a Pesto recording to Arc's curve (half way at ~0.12 s).
        spring.mass = 1
        spring.stiffness = 119
        spring.damping = 21.8
        spring.duration = spring.settlingDuration
        layer.add(spring, forKey: "bounce")
    }

    /// For tests (bug-831): what the row draws now, read from its layers, "fill=<selected|picked|hover|clear|other>
    /// lifted=<0|1> panel=<floating|docked>".
    var debugDrawnLook: String {
        let drawn = fillLayer.backgroundColor
        func same(_ c: NSColor) -> Bool { drawn.map { CFEqual($0, c.cgColor) } ?? (c.alphaComponent == 0) }
        let f = same(colors.selectedFill) ? "selected" : same(colors.pickedFill) ? "picked"
            : same(colors.hoverFill) ? "hover" : same(.clear) ? "clear" : "other"
        let lifted = shadowLayer.map { !$0.isHidden && $0.shadowOpacity > 0 } ?? false
        return "fill=\(f) lifted=\(lifted ? 1 : 0) panel=\(floatingSidebarPanel != nil ? "floating" : "docked")"
    }

    /// For tests (bug-831): the shadow the row casts now, "opacity=<o> radius=<r> drop=<points below the row,
    /// negative above>", or "none".
    var debugShadow: String {
        guard let l = shadowLayer, !l.isHidden, l.shadowOpacity > 0, fillLayer.superlayer != nil else { return "none" }
        let drop = l.contentsAreFlipped() ? l.shadowOffset.height : -l.shadowOffset.height
        return String(format: "opacity=%.2f radius=%.1f drop=%.1f", l.shadowOpacity, l.shadowRadius, drop)
    }

    /// For tests (bug-831): where the open row's shadow can fall, "inside=<yes|no> below=<yes|no>": on the
    /// middle of its fill, and 1 pt below the fill's bottom edge; "none" without one. Read from the layer that casts it
    /// and its mask, as the window server draws them (a layer's shadow is cut by its mask).
    var debugShadowFalls: String {
        guard let caster = ([fillLayer] + (fillLayer.sublayers ?? [])).first(where: { !$0.isHidden && $0.shadowOpacity > 0 && $0.shadowPath != nil }),
              caster.superlayer != nil else { return "none" }
        let b = fillLayer.bounds
        let below = isFlipped ? b.maxY + 1 : b.minY - 1
        func falls(_ point: CGPoint) -> Bool {
            guard let mask = caster.mask as? CAShapeLayer, let path = mask.path else { return true }
            return path.contains(mask.convert(caster.convert(point, from: fillLayer), from: caster),
                                 using: mask.fillRule == .evenOdd ? .evenOdd : .winding)
        }
        func yes(_ b: Bool) -> String { b ? "yes" : "no" }
        return "inside=\(yes(falls(CGPoint(x: b.midX, y: b.midY)))) below=\(yes(falls(CGPoint(x: b.midX, y: below))))"
    }

    private func ensureShadowLayers() -> (layer: CALayer, mask: CAShapeLayer) {
        if let shadowLayer, let shadowMask { return (shadowLayer, shadowMask) }
        let shadow = CALayer()
        shadow.actions = ["position": NSNull(), "bounds": NSNull(), "hidden": NSNull(), "shadowOpacity": NSNull(),
                          "shadowPath": NSNull(), "shadowOffset": NSNull(), "shadowColor": NSNull(),
                          "shadowRadius": NSNull()]
        let mask = CAShapeLayer()
        mask.actions = ["position": NSNull(), "bounds": NSNull(), "path": NSNull(), "mask": NSNull()]
        mask.fillRule = .evenOdd
        shadow.mask = mask
        fillLayer.addSublayer(shadow)
        shadowLayer = shadow
        shadowMask = mask
        return (shadow, mask)
    }

    private func hideShadow() {
        guard let shadow = shadowLayer else { return }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        shadow.shadowOpacity = 0
        shadow.isHidden = true
        CATransaction.commit()
    }

    /// The open row's shadow around its fill, on light themes only: Arc's, tight and below the row, so the row reads
    /// as lifted (PestoCore SidebarRowShadow, bug-831). A layer of the fill's casts it, not the view's own layer: AppKit owns
    /// that layer's shadow and cleared it when the sidebar moved into the floating panel, so the open row there lay flat
    /// among the others until a click. It falls only outside the fill: cast by the fill itself, it fell under the whole
    /// translucent white too, and the open row came out grey (6 Dec 2026).
    func setLifted(_ selected: Bool) {
        let lifted = selected && !colors.isDark && decor.combine == nil
        guard lifted else { return hideShadow() }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        let (shadow, _) = ensureShadowLayers()
        shadow.isHidden = false
        shadow.shadowOpacity = Float(SidebarRowShadow.layerOpacity)
        shadow.shadowColor = NSColor.black.cgColor
        shadow.shadowRadius = SidebarRowShadow.layerRadius
        CATransaction.commit()
        placeShadow()
    }

    /// The shadow follows the fill's shape, and lies below it. Which way is down comes from the view, which is
    /// flipped: once AppKit has set up the row's layer, the fill's layers are flipped as the view is. Asked of the
    /// layer itself, the answer depends on when: a row made for a tab that ⇧⌘T brought back was lifted before AppKit
    /// had flipped its layer, and its shadow stayed above the row (bug-831).
    private func placeShadow() {
        let fill = fillLayer
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        if let l = shadowLayer, let sMask = shadowMask, !l.isHidden, l.shadowOpacity > 0 {
            let reach = SidebarRowShadow.reach, drop = SidebarRowShadow.layerDrop
            let offset = CGSize(width: 0, height: isFlipped ? drop : -drop)
            if l.shadowOffset != offset { l.shadowOffset = offset }
            let geometry = ShadowGeometry(bounds: fill.bounds, cornerRadius: fill.cornerRadius, reach: reach)
            if shadowGeometry != geometry {
                shadowGeometry = geometry
                l.frame = fill.bounds
                let shape = Path(roundedRect: l.bounds, cornerRadius: fill.cornerRadius, style: .continuous).cgPath
                l.shadowPath = shape
                // Everything around the fill, out as far as the shadow shows, and not the fill itself (even-odd).
                let outside = CGMutablePath()
                outside.addRect(l.bounds.insetBy(dx: -reach - 1, dy: -reach - 1))
                outside.addPath(shape)
                sMask.frame = l.bounds
                sMask.path = outside
            }
        }
        CATransaction.commit()
    }

    override func layout() {
        super.layout()
        fillLayer.frame = fillRect
        fillLayer.cornerRadius = fillCorner
        if (shadowLayer?.shadowOpacity ?? 0) > 0 { placeShadow() }
        if let keyRingLayer {
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            keyRingLayer.frame = fillRect
            CATransaction.commit()
        }
    }

    /// A stack of picked tabs names them in its front row's title's place (SidebarDragStack.stackTitle): the row shows
    /// `title` and gives back the title it showed, to put back after its shots. nil for a row with no title to swap.
    func swapTitle(_ title: String) -> String? { nil }

    func applyDecor(_ d: DropDecor, animated: Bool) {
        guard d != decor else { return }
        let old = decor
        decor = d
        let alpha: CGFloat = d.combine != nil ? 0 : (d.dimmed ? 0.4 : 1)
        for v in subviews where v !== combineView {
            animated ? (v.animator().alphaValue = alpha) : (v.alphaValue = alpha)
        }
        if let badge = d.badge {
            let v = badgeView ?? DropBadgeView()
            if badgeView == nil {
                badgeView = v
                v.frame = fillRect
                v.autoresizingMask = [.width, .height]
                addSubview(v)
            }
            v.show(badge, colors: colors)
            v.alphaValue = alpha
        } else if let v = badgeView {
            badgeView = nil
            v.removeFromSuperview()
        }
        if d.combine != old.combine || d.combineDragged != old.combineDragged {
            combineView?.removeFromSuperview()
            combineView = nil
            if let kind = d.combine, let dragged = d.combineDragged, let list, let target = list.store.item(itemIDForCombine),
               let draggedItem = list.store.item(dragged) {
                let depth = list.depth(of: key)
                let host = CombineDropPreview(kind: kind, target: target, dragged: draggedItem, depth: depth,
                                              palette: list.palette, favicons: list.favicons)
                host.frame = bounds
                host.autoresizingMask = [.width, .height]
                addSubview(host)
                combineView = host
            }
        }
        refreshBackground()
    }

    /// The item a combine preview draws as the drop's target.
    var itemIDForCombine: UUID { if case .item(let id) = key { return id }; return UUID() }

    var pressRow: SidebarRowPress.Row { .other }
    private var pushedIn = false

    private func push(in down: Bool) {
        guard down != pushedIn else { return }
        pushedIn = down
        springPress(down, scale: SidebarRowPress.scale(pressRow))
    }

    /// Whether the press already did what the click would (a tab switches on the press, as in Arc).
    private var actedOnPress = false

    /// A row that acts on the press does so here and returns true; the release then does nothing.
    func pressDown(_ event: NSEvent, at point: NSPoint) -> Bool { false }

    // Clicks act on release (SwiftUI's tap), a tab's switch on the press (pressDown); a press that
    // moves 3 pt starts the row's drag.
    override func mouseDown(with event: NSEvent) {
        // A pinned tab's Previews card goes at once, as a favorite's does.
        FavoritePreviewCard.shared.cancel(self)
        // So does a tab's card: the press may start a drag.
        TabHoverCardController.shared.cancel(self)
        // The click that brought Pesto forward from behind another app only does that, as Arc's does (bug-1015). macOS made
        // Pesto active before or after handing it over, so it switched the tab on most such clicks and not on others.
        // Settings ▸ Tabs ▸ "Switch tabs from behind other apps" opens the row on that click too.
        if event.type == .leftMouseDown, let panel = window as? FloatingSidebarPanel {
            // The floating sidebar's panel never makes Pesto active itself: its click while another app is in front goes as
            // on the docked sidebar, bringing Pesto forward and opening the row only with the setting on (bug-1070). The panel
            // brings Pesto forward on the press now (bug-1491), so the row asks whether Pesto was in use before it did.
            let click = PageFirstClick.floatingSidebarClick(pestoIsActive: panel.pestoWasActiveAtPress, switchFromBehind: switchesFromBehind)
            if click.bringsPestoForward {
                window?.parent?.makeKeyAndOrderFront(nil)
                NSApp.activate(ignoringOtherApps: true)
            }
            if !click.rowTakesClick {
                press = nil
                return
            }
        } else if event.type == .leftMouseDown,
           !PageFirstClick.sidebarRowTakesClick(broughtPestoForward: PageFirstClickPatch.broughtPestoForward(event),
                                                switchFromBehind: switchesFromBehind) {
            press = nil
            return
        }
        let point = convert(event.locationInWindow, from: nil)
        press = (event, point)
        if SidebarRowPress.pushesIn(pressRow, clickCount: event.clickCount) { push(in: true) }
        actedOnPress = pressDown(event, at: point)
    }

    override func mouseDragged(with event: NSEvent) {
        guard let p = press else { return }
        let q = convert(event.locationInWindow, from: nil)
        guard hypot(q.x - p.point.x, q.y - p.point.y) > 3 else { return }
        press = nil
        push(in: false)
        if let id = dragItemID(at: p.point) { list?.beginDrag(id, from: self, event: p.event) }
    }

    override func mouseUp(with event: NSEvent) {
        push(in: false)
        guard let p = press else { return }
        press = nil
        if actedOnPress { actedOnPress = false; return }
        click(event, at: p.point)
    }

    override func menu(for event: NSEvent) -> NSMenu? {
        contextMenu(at: convert(event.locationInWindow, from: nil))
    }
}

/// The badge a folder or split shows while a drop would go into it.
private final class DropBadgeView: NSView {
    private let pill = NSView()
    private let icon = NSImageView()
    private let label = NSTextField.sidebarLabel(size: 11, weight: .semibold)

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        layer?.cornerRadius = PestoMetrics.rowCorner
        layer?.cornerCurve = .continuous
        layer?.borderWidth = 1.5
        pill.wantsLayer = true
        pill.layer?.cornerRadius = 11
        pill.shadow = NSShadow()
        pill.layer?.shadowOpacity = 0.08
        pill.layer?.shadowRadius = 2
        pill.layer?.shadowOffset = CGSize(width: 0, height: -1)
        addSubview(pill)
        pill.addSubview(icon)
        pill.addSubview(label)
    }

    required init?(coder: NSCoder) { fatalError() }

    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    func show(_ badge: DropDecor.Badge, colors: SidebarColors) {
        layer?.borderColor = colors.textPrimary.withAlphaComponent(0.3).cgColor
        pill.layer?.backgroundColor = NSColor.white.withAlphaComponent(colors.isDark ? 0.14 : 0.9).cgColor
        icon.image = SidebarSymbols.image(badge.symbol, size: 10, weight: .semibold)
        icon.contentTintColor = colors.textPrimary
        label.stringValue = badge.label
        label.textColor = colors.textPrimary
        needsLayout = true
    }

    override func layout() {
        super.layout()
        let ls = label.intrinsicContentSize
        let w = 8 + 12 + 4 + ls.width + 8
        pill.frame = NSRect(x: bounds.width - 8 - w, y: (bounds.height - 22) / 2, width: w, height: 22)
        icon.frame = NSRect(x: 8, y: 5, width: 12, height: 12)
        label.frame = NSRect(x: 24, y: (22 - ls.height) / 2, width: ls.width, height: ls.height)
    }
}

// MARK: - Tab row

struct TabRowModel: Equatable {
    var id: UUID
    var depth: Int
    var pinned: Bool
    var title: String
    var customTitle: Bool
    var renameText: String
    var subtitle: String?
    var icon: NSImage?
    var flipIcon: Bool
    var mark: NSImage?
    var editing: Bool
    var selected: Bool
    /// The open tab's white (SidebarRowPicks.Look.open).
    var highlighted: Bool
    /// Picked with ⌘/⇧-click and not the open tab (bug-1972): Arc's pick fill.
    var picked: Bool = false
    var capturing: Bool
    /// A call shares the tab (TabSharing): Arc's yellow ring on the row.
    var shared: Bool = false
    /// A call shares another tab and can switch to this one: "Share this tab instead" on hover.
    var canShareInstead: Bool = false
    var audible: Bool
    var muted: Bool
    var unread: Bool
    var navigatedAway: Bool
    var focusRing: Bool
    /// The page's site is in developer mode: Arc rings the open tab (TabHighlightState.developerTab).
    var developerMode: Bool
    /// Shown under a closed folder (FolderPeek): its close button keeps it pinned.
    var peeked: Bool
    /// The pinned page's favicon (Arc: resetTabIcon), shown on the icon while it would go back there.
    var homeIcon: NSImage?
    var homeFlipIcon: Bool
    /// The favicon of a Peek opened from this tab (Arc: modalIcon), in the close button's place.
    var peekIcon: NSImage?
    /// Tidy Tab Titles just renamed it: the row plays Arc's rename once.
    /// The icon's and title's opacity: below 1 for a pinned tab with no live page while "Fade pinned tabs that aren’t
    /// loaded" is on (UnloadedTabFade).
    var fade: Double = 1
    /// The tab's container colour ("#RRGGBB", TabContainer, bug-1535): a bar at the row's leading edge. nil for none.
    var containerColor: String? = nil
}

final class TabRowView: SidebarRowView, ArcTooltipTarget, NSTextFieldDelegate {
    private(set) var model: TabRowModel?
    private let favicon = SidebarFaviconView.tabRow()
    private let titleLabel = NSTextField.sidebarLabel(size: PestoMetrics.titleSize)
    private let subtitleLabel = NSTextField.sidebarLabel(size: 11)
    private var renameField: NSTextField?
    private var accessories: [NSView] = []
    private var focusRing: FocusRingLayer?
    /// Arc's ring round a tab a call shares (TabSharing): 2 pt systemYellow along the fill's edge.
    private var sharedRing: CALayer?
    /// A tab container's colour bar (bug-1535) at the fill's leading edge.
    private var containerBar: CALayer?
    /// For tests: the row shows "Share this tab instead".
    private(set) var showsShareInsteadButton = false
    private let slash = SidebarSlashView(frame: NSRect(origin: .zero, size: SidebarSlashView.size))
    /// The pointer is on the favicon of a pinned tab away from its page (Arc's icon region):
    /// a click there goes back, and the line under the name says so.
    private var overIcon = false
    /// Bumped by each hover-subtitle fade, so a finished fade-out only hides the label it faded.
    private var subtitleFade = 0
    /// ⌘ is down while `overIcon`: a click separates the page from the pinned tab instead.
    private var separating = false
    private var flagsMonitor: Any?
    /// Arc's regional hover background for a tab that can go back: the icon's square or the body.
    private let regionLayer = CALayer()

    override var pressRow: SidebarRowPress.Row { .tab }

    override var fillCorner: CGFloat { PestoMetrics.tabFillCorner }

    override init(key: SpaceListView.RowKey, list: SpaceListView, colors: SidebarColors) {
        super.init(key: key, list: list, colors: colors)
        addSubview(favicon)
        addSubview(slash)
        addSubview(titleLabel)
        addSubview(subtitleLabel)
        regionLayer.cornerRadius = fillCorner
        regionLayer.cornerCurve = .continuous
        regionLayer.actions = ["backgroundColor": NSNull(), "position": NSNull(), "bounds": NSNull(), "hidden": NSNull()]
        layer?.insertSublayer(regionLayer, at: 1)
        setAccessibilityElement(true)
        setAccessibilityRole(.button)
    }

    required init?(coder: NSCoder) { fatalError() }

    override func swapTitle(_ title: String) -> String? {
        let shown = titleLabel.stringValue
        titleLabel.stringValue = title
        return shown
    }

    func apply(_ m: TabRowModel) {
        guard m != model else { return }
        // A subtitle coming or going moves the title (developer mode on a live tab, bug-88).
        if (m.subtitle == nil) != (model?.subtitle == nil) || m.depth != model?.depth || m.navigatedAway != model?.navigatedAway {
            needsLayout = true
        }
        model = m
        if overIcon, !canReset { overIcon = false; stopWatchingFlags(); needsLayout = true }
        refreshIcon()
        slash.color = (colors.isDark ? NSColor.white : .black).withAlphaComponent(0.3)
        titleLabel.stringValue = m.title
        titleLabel.textColor = colors.textPrimary.multipliedAlpha(m.fade)
        refreshSubtitle()
        setAccessibilityLabel(m.title)
        // The open tab's row reads as selected, as Arc's does (bug-1085).
        setAccessibilitySelected(SidebarRowAccessibility.selected(openInWindow: m.selected))
        if m.editing != (renameField != nil) {
            m.editing ? beginRename(m.renameText) : endRename()
            // The tab's card on hover is asked again: a rename from the keyboard leaves the pointer resting on the row.
            list?.tabRowRenameChanged(self)
        }
        // The keyboard's ring wins over developer mode's; they differ in tone and dash length.
        let ring: Bool? = m.focusRing ? false : (m.developerMode && m.selected ? true : nil)
        if ring != focusRing.map(\.developer) {
            focusRing?.removeFromSuperlayer()
            focusRing = nil
            if let developer = ring {
                let r = FocusRingLayer(developer: developer)
                r.frame = fillRect
                r.zPosition = 10
                layer?.addSublayer(r)
                focusRing = r
            }
        }
        if m.shared != (sharedRing != nil) {
            sharedRing?.removeFromSuperlayer()
            sharedRing = nil
            if m.shared {
                let r = CALayer()
                r.borderWidth = TabSharing.ringWidth
                r.borderColor = NSColor.systemYellow.cgColor
                r.cornerRadius = fillCorner
                r.cornerCurve = .continuous
                r.actions = ["bounds": NSNull(), "position": NSNull()]
                r.frame = fillRect
                r.zPosition = 9  // under the keyboard's ring
                layer?.addSublayer(r)
                sharedRing = r
            }
        }
        if let hex = m.containerColor {
            let bar = containerBar ?? {
                let b = CALayer()
                b.cornerRadius = 1.5
                b.actions = ["bounds": NSNull(), "position": NSNull(), "backgroundColor": NSNull()]
                b.zPosition = 8
                layer?.addSublayer(b)
                containerBar = b
                return b
            }()
            bar.backgroundColor = NSColor(hex: hex).cgColor
            bar.frame = containerBarRect
        } else if containerBar != nil {
            containerBar?.removeFromSuperlayer()
            containerBar = nil
        }
        rebuildAccessories()
        refreshBackground()
        // A rename that just happened plays once; a row rebuilt later shows only the subtitle.
    }

    override func setColors(_ c: SidebarColors) {
        guard c != colors else { return }
        super.setColors(c)
        if let m = model { model = nil; apply(m) }
    }

    /// Arc's rename (TabCellView: animatedGradientView over the old and new title, sparksView;
    /// measured at 120 fps on Arc 1.171, 4 Nov 2026): one soft front 72 pt wide crosses the row
    /// left to right at ~1,180 pt/s, fading the old title out and the new title and its "Double-click
    /// to rename" in, the subtitle bright meanwhile; sparkles rise along a band that crosses the row in
    /// 0.55 s, and everything stops at once when it has.
    override func baseFill() -> NSColor {
        guard let m = model else { return .clear }
        if m.highlighted { return colors.selectedFill }
        if m.picked { return colors.pickedFill }
        // A tab that can go back fills only the hovered region (regionLayer), as Arc does.
        return isHovered && !canReset ? colors.hoverFill : .clear
    }

    override func refreshBackground() {
        super.refreshBackground()
        setLifted(model?.highlighted == true)
        refreshRegion()
    }

    private func layoutFocusRing() { focusRing?.frame = fillRect }

    override func hoverChanged() {
        super.hoverChanged()
        if !isHovered { setOverIcon(false) }
        refreshIcon()
        rebuildAccessories()
    }

    override func hoverMoved(to point: NSPoint) { setOverIcon(canReset && iconRegion.contains(point)) }

    private var canReset: Bool { model.map { $0.navigatedAway && !$0.editing } ?? false }
    /// Arc's icon region (TabCellView.BackgroundRegion.icon): the 36 pt square at the fill's left.
    private var iconRegion: NSRect {
        NSRect(x: fillLeading, y: 0, width: Self.iconRegionWidth, height: bounds.height)
    }
    private static let iconRegionWidth: CGFloat = 36
    /// The body region starts this far into the fill (it overlaps the icon's square by 6 pt).
    private static let bodyRegionInset: CGFloat = 30

    private func setOverIcon(_ on: Bool) {
        guard on != overIcon else { return }
        let hadLine = shownSubtitle != nil, oldText = subtitleLabel.stringValue
        titleLabel.wantsLayer = true
        layoutSubtreeIfNeeded()
        let oldTitle = titleLabel.layer?.position
        overIcon = on
        if on { watchFlags() } else { stopWatchingFlags() }
        refreshIcon()
        refreshSubtitle()
        rebuildAccessories()
        refreshBackground()
        needsLayout = true
        if hadLine != (shownSubtitle != nil) { slideSubtitle(appearing: !hadLine, titleFrom: oldTitle, leavingText: oldText) }
    }

    /// Arc's hover subtitle comes in as a transition, not a cut (bug-189): the title slides
    /// between its centred and two-line places while "Back to Pinned URL" fades in under it, and
    /// back out the same way. layout() still sets both end states; the slide is an additive
    /// offset on the title's layer that settles to zero, so a relayout mid-way can't fight it.
    private func slideSubtitle(appearing: Bool, titleFrom old: CGPoint?, leavingText: String) {
        layoutSubtreeIfNeeded()
        let duration = PinnedIconClick.hoverSubtitleSlide
        guard window != nil, !ReduceMotion.isOn,
              let layer = titleLabel.layer, let old else { return }
        let move = CABasicAnimation(keyPath: "position")
        move.isAdditive = true
        move.fromValue = NSValue(point: NSPoint(x: old.x - layer.position.x, y: old.y - layer.position.y))
        move.toValue = NSValue(point: .zero)
        move.duration = duration
        move.timingFunction = CAMediaTimingFunction(name: .easeOut)
        layer.add(move, forKey: "hoverSubtitle")
        subtitleFade += 1
        let token = subtitleFade
        if appearing {
            subtitleLabel.alphaValue = 0
            NSAnimationContext.runAnimationGroup { ctx in
                ctx.duration = duration
                ctx.timingFunction = CAMediaTimingFunction(name: .easeOut)
                subtitleLabel.animator().alphaValue = 1
            }
        } else {
            // The label stays where it was, with its text, until it has faded.
            subtitleLabel.stringValue = leavingText
            subtitleLabel.isHidden = false
            NSAnimationContext.runAnimationGroup({ ctx in
                ctx.duration = duration
                ctx.timingFunction = CAMediaTimingFunction(name: .easeOut)
                subtitleLabel.animator().alphaValue = 0
            }, completionHandler: { [weak self] in
                // AppKit calls this on the main thread; finishing here keeps the order of fades as before.
                MainActor.assumeIsolated {
                    guard let self, self.subtitleFade == token else { return }
                    self.subtitleLabel.alphaValue = 1
                    self.refreshSubtitle()
                }
            })
        }
    }

    private func watchFlags() {
        separating = NSEvent.modifierFlags.contains(.command)
        guard flagsMonitor == nil else { return }
        flagsMonitor = NSEvent.addLocalMonitorForEvents(matching: .flagsChanged) { [weak self] event in
            if let self, self.overIcon {
                let cmd = event.modifierFlags.contains(.command)
                if cmd != self.separating {
                    self.separating = cmd
                    self.refreshIcon()
                    self.refreshSubtitle()
                }
            }
            return event
        }
    }

    private func stopWatchingFlags() {
        separating = false
        if let m = flagsMonitor { NSEvent.removeMonitor(m) }
        flagsMonitor = nil
    }

    override func viewWillMove(toWindow newWindow: NSWindow?) {
        super.viewWillMove(toWindow: newWindow)
        if newWindow == nil { stopWatchingFlags() }
    }

    /// On the icon the pinned page's favicon stands in (⌘: the page's own, which separates);
    /// the slash hides on the icon and, on a background row, on the body too.
    private func refreshIcon() {
        guard let m = model else { return }
        if overIcon && !separating {
            favicon.show(m.homeIcon, flip: m.homeFlipIcon, colors: colors, opacity: m.fade)
        } else if let mark = m.mark {
            favicon.showMark(mark, colors: colors)
        } else {
            favicon.show(m.icon, flip: m.flipIcon, colors: colors, opacity: m.fade)
        }
        slash.isHidden = !m.navigatedAway || overIcon || (isHovered && !m.highlighted)
    }

    private func refreshRegion() {
        guard let m = model, canReset, isHovered else { regionLayer.isHidden = true; return }
        let fill = fillRect
        if overIcon {
            // Over the open row's white fill only the icon's left corners round.
            regionLayer.frame = CGRect(x: fill.minX, y: fill.minY, width: Self.iconRegionWidth, height: fill.height)
            regionLayer.maskedCorners = m.highlighted ? [.layerMinXMinYCorner, .layerMinXMaxYCorner]
                : [.layerMinXMinYCorner, .layerMinXMaxYCorner, .layerMaxXMinYCorner, .layerMaxXMaxYCorner]
        } else if !m.highlighted && !m.picked {
            // A picked row keeps its fill under the pointer, as in Arc (bug-1972).
            regionLayer.frame = CGRect(x: fill.minX + Self.bodyRegionInset, y: fill.minY,
                                       width: max(0, fill.width - Self.bodyRegionInset), height: fill.height)
            regionLayer.maskedCorners = [.layerMinXMinYCorner, .layerMinXMaxYCorner, .layerMaxXMinYCorner, .layerMaxXMaxYCorner]
        } else {
            regionLayer.isHidden = true
            return
        }
        regionLayer.backgroundColor = colors.hoverFill.cgColor
        regionLayer.isHidden = false
    }

    /// Arc's hover subtitle (HoverSubtitleState.reset, ⌘: resetAndSeparate) stands in for the
    /// line under the title while the pointer is on the icon.
    private var shownSubtitle: String? {
        overIcon ? (separating ? "Separate From Pinned Tab" : "Back to Pinned URL") : fittingSubtitle
    }

    /// The row's own line under its title, while the row has room for both inside its fill (bug-1174).
    private var fittingSubtitle: String? {
        guard let s = model?.subtitle, bounds.height > 0,
              TabSize.fitsSubtitle(rowHeight: bounds.height, titleLine: titleLabel.intrinsicContentSize.height,
                                   subtitleLine: subtitleLabel.intrinsicContentSize.height) else { return nil }
        return s
    }

    /// The container's bar: 3 pt wide at the fill's leading edge, half its height (bug-1535).
    private var containerBarRect: CGRect {
        let f = fillRect
        return CGRect(x: f.minX + 3, y: f.midY - f.height / 4, width: 3, height: f.height / 2)
    }

    private func refreshSubtitle() {
        // A fade-out still running ends here: the label shows what it should, fully.
        if subtitleLabel.alphaValue < 1, shownSubtitle != nil { subtitleFade += 1; subtitleLabel.alphaValue = 1 }
        subtitleLabel.stringValue = shownSubtitle ?? ""
        subtitleLabel.textColor = colors.textTertiary
        subtitleLabel.isHidden = shownSubtitle == nil || renameField != nil
    }

    /// Arc's recording dot (RecordingDot): before the favicon, pulsing. Made once per row and shown or hidden.
    private lazy var captureDot: NSView = {
        let d = CGFloat(RecordingDot.diameter)
        let dot = NSView(frame: NSRect(x: 0, y: 0, width: d, height: d))
        dot.wantsLayer = true
        dot.layer?.cornerRadius = d / 2
        dot.layer?.backgroundColor = NSColor.systemRed.cgColor
        _ = ArcTooltipAnchorView.attach(to: dot, help: "This tab is using your camera or microphone")
        addSubview(dot)
        return dot
    }()
    private var showsCaptureDot = false

    /// Arc's pulse: the red toward white and back, forever; still under Reduce Motion.
    private func syncCapturePulse() {
        guard let layer = captureDot.layer else { return }
        let pulse = showsCaptureDot && window != nil && !ReduceMotion.isOn
        guard pulse != (layer.animation(forKey: "pulse") != nil) else { return }
        guard pulse else { layer.removeAnimation(forKey: "pulse"); return }
        let red = NSColor.systemRed
        let a = CABasicAnimation(keyPath: "backgroundColor")
        a.fromValue = red.cgColor
        a.toValue = (red.blended(withFraction: CGFloat(RecordingDot.pulseWhite), of: .white) ?? red).cgColor
        a.duration = RecordingDot.pulseHalfPeriod
        a.autoreverses = true
        a.repeatCount = .infinity
        a.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
        layer.add(a, forKey: "pulse")
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        if showsCaptureDot { syncCapturePulse() }
    }
    /// Arc 1.171: a playing or muted tab shows a speaker between the favicon and the title (17.5 pt
    /// wide, 8 pt before the title, in the glyph tone); clicking it mutes or unmutes the tab
    /// (31 Oct 2026, bug-28).
    private lazy var soundButton = SidebarGlyphButton(symbol: Self.soundSymbol, size: Self.closeSize, iconSize: 13,
                                                     help: "Mute Tab", colors: colors, hoverFade: .tabRowButton) { [weak self] in
        guard let self, let m = self.model, let list = self.list else { return }
        list.store.setMuted(m.id, !m.muted)
        list.actions.performAction("muteTab:\(m.id)")
    }
    private static let soundSymbol = "speaker.wave.3"
    private static let soundGlyphWidth: CGFloat = 17.5
    private var showsSound = false
    private lazy var peekBadge = SidebarFaviconView()

    private lazy var unreadDot: NSView = {
        let dot = NSView(frame: NSRect(x: 0, y: 0, width: 6, height: 6))
        dot.wantsLayer = true
        dot.layer?.cornerRadius = 3
        return dot
    }()
    private lazy var closeButton: SidebarGlyphButton = {
        let b = SidebarGlyphButton(symbol: "xmark", size: Self.closeSize, iconSize: 13, help: "", colors: colors,
                                   hoverFade: .tabRowButton) {}
        b.setCloseMark(minus: false, help: "")
        b.alignCloseMarkWithFill()
        return b
    }()
    /// Arc's tab-row audio and close buttons draw 24 pt square fills (bug-139).
    private static let closeSize: CGFloat = 24
    /// Arc's "Share this tab instead", against the close button while a call can switch to the tab (TabSharing).
    private lazy var shareInsteadButton: SidebarGlyphButton = {
        SidebarGlyphButton(symbol: TabSharing.shareInsteadSymbol, size: Self.closeSize, iconSize: 12.5, weight: .semibold,
                           help: TabSharing.shareInsteadHelp, colors: colors, hoverFade: .tabRowButton) { [weak self] in
            guard let self, let m = self.model, let list = self.list else { return }
            list.actions.shareTabInstead(m.id)
        }
    }()
    private var closeKind: SidebarClose.Button?

    private func rebuildAccessories() {
        guard let m = model, list != nil else { return }
        let id = m.id
        var shown: [NSView] = []
        if m.capturing != showsCaptureDot {
            showsCaptureDot = m.capturing
            captureDot.isHidden = !m.capturing
            needsLayout = true
        }
        if showsCaptureDot { syncCapturePulse() }
        let sound = (m.muted || m.audible) && !m.editing
        if sound {
            if soundButton.superview == nil { addSubview(soundButton) }
            soundButton.colors = colors
            soundButton.rowGlyph = true
            soundButton.setSymbol(m.muted ? "speaker.slash" : Self.soundSymbol, iconSize: 13,
                                  help: m.muted ? "Unmute Tab" : "Mute Tab")
        }
        soundButton.isHidden = !sound
        if sound != showsSound { showsSound = sound; needsLayout = true }
        // A tab with a Peek open keeps its badge on hover, as Arc's does: the × comes in after it, not in its place (bug-944).
        if let peek = m.peekIcon, !m.editing {
            peekBadge.show(peek, flip: false, colors: colors)
            shown.append(peekBadge)
        }
        if m.unread && !m.selected && !isHovered {
            unreadDot.layer?.backgroundColor = colors.textPrimary.withAlphaComponent(0.55).cgColor
            shown.append(unreadDot)
        }
        showsShareInsteadButton = TabSharing.showsShareInstead(hovered: isHovered, editing: m.editing,
                                                               canShareInstead: m.canShareInstead, shared: m.shared)
        if showsShareInsteadButton {
            shareInsteadButton.colors = colors
            shown.append(shareInsteadButton)
        }
        // Arc hides the button while the pointer is on the icon of a tab it can take back.
        if isHovered && !m.editing && !overIcon {
            // SidebarClose: a minus keeps the tab pinned (it unloads and goes back to its page), an
            // ✕ archives it. Either acts on this row only, picked tabs or not; ⌘W takes them all.
            let button = SidebarClose.tab(pinned: m.pinned, current: m.selected, navigatedAway: m.navigatedAway, peeked: m.peeked)
            if button != closeKind {
                closeKind = button
                closeButton.setCloseMark(minus: button.minus, help: button.help)
                closeButton.action = { [weak self] in
                    guard let self, let list = self.list else { return }
                    if button.minus {
                        self.bounce()
                        list.actions.closeTab(id)
                    } else {
                        list.actions.archiveTab(id)
                    }
                    list.ui.multiSelection.remove(id)
                }
            }
            closeButton.colors = colors
            shown.append(closeButton)
        }
        guard shown.map(ObjectIdentifier.init) != accessories.map(ObjectIdentifier.init) else { return }
        for v in accessories where !shown.contains(where: { $0 === v }) { v.isHidden = true }
        for v in shown {
            if v.superview == nil { addSubview(v) }
            v.isHidden = false
        }
        accessories = shown
        needsLayout = true
    }

    override func layout() {
        super.layout()
        guard let m = model else { return }
        let h = bounds.height
        let lead = RecordingDot.leading(iconX: Double(PestoMetrics.rowLeading + CGFloat(m.depth) * PestoMetrics.indent), recording: showsCaptureDot)
        if let dx = lead.dotX {
            let d = CGFloat(RecordingDot.diameter)
            captureDot.frame = NSRect(x: CGFloat(dx), y: (h - d) / 2, width: d, height: d)
        }
        var x = CGFloat(lead.iconX)
        favicon.frame = NSRect(x: x, y: (h - PestoMetrics.favicon) / 2, width: PestoMetrics.favicon, height: PestoMetrics.favicon)
        if m.navigatedAway {
            // Arc: 4 pt, the slash, then the name 5 pt on (2 pt later than without it).
            x += PestoMetrics.favicon + 4
            let s = SidebarSlashView.size
            slash.frame = NSRect(x: x, y: ((h - s.height) / 2).rounded(), width: s.width, height: s.height)
            x += s.width + 5
        } else {
            x += PestoMetrics.favicon + CGFloat(SidebarRowLook.tabTitleGap)
        }
        if showsSound {
            let s = soundButton.size
            soundButton.frame = NSRect(x: x - (s.width - Self.soundGlyphWidth) / 2, y: (h - s.height) / 2, width: s.width, height: s.height)
            x += Self.soundGlyphWidth + 8
        }
        // The unread dot and a peek badge are centred where the close button shows on hover.
        let trailing = TabRowTrailing.layout(rowWidth: bounds.width, textX: x, controls: accessories.map {
            TabRowTrailing.Control(width: $0.frame.width,
                                   slot: $0 === unreadDot || ($0 === peekBadge && !isHovered) ? Self.closeSize : nil,
                                   gapAfter: $0 === shareInsteadButton ? 0 : TabRowTrailing.controlGap)
        })
        for (v, vx) in zip(accessories, trailing.controlX) {
            let s = v.frame.size
            v.frame = NSRect(x: vx, y: (h - s.height) / 2, width: s.width, height: s.height)
        }
        let textWidth = trailing.textWidth
        let th = titleLabel.intrinsicContentSize.height
        // The row's own line comes and goes with the row's height (bug-1174); the icon's hover line keeps its fades.
        if !overIcon, model?.subtitle != nil {
            subtitleLabel.stringValue = shownSubtitle ?? ""
            subtitleLabel.isHidden = shownSubtitle == nil || renameField != nil
        }
        if shownSubtitle != nil {
            let sh = subtitleLabel.intrinsicContentSize.height
            let top = (h - th - sh) / 2
            titleLabel.frame = arcTitleFrame(NSRect(x: x - SidebarText.inset, y: top, width: textWidth + 2 * SidebarText.inset, height: th))
            subtitleLabel.frame = NSRect(x: x - SidebarText.inset, y: titleLabel.frame.maxY, width: textWidth + 2 * SidebarText.inset, height: sh)
        } else {
            titleLabel.frame = arcTitleFrame(NSRect(x: x - SidebarText.inset, y: (h - th) / 2, width: textWidth + 2 * SidebarText.inset, height: th))
        }
        if let f = renameField {
            let fh = f.intrinsicContentSize.height
            f.frame = NSRect(x: x - SidebarText.inset, y: (h - fh) / 2, width: max(0, bounds.width - 6 - x + SidebarText.inset), height: fh)
        }
        layoutFocusRing()
        sharedRing?.frame = fillRect
        containerBar?.frame = containerBarRect
        refreshRegion()
    }

    // MARK: Rename

    private func beginRename(_ text: String) {
        let f = NSTextField(string: text)
        f.isBordered = false
        f.drawsBackground = false
        f.focusRingType = .none
        f.font = .systemFont(ofSize: PestoMetrics.titleSize)
        f.textColor = colors.textPrimary
        f.delegate = self
        f.cell?.isScrollable = true
        renameField = f
        addSubview(f)
        titleLabel.isHidden = true
        subtitleLabel.isHidden = true
        needsLayout = true
        DispatchQueue.main.async { [weak self, weak f] in
            guard let f, let w = self?.window else { return }
            // The sidebar sliding out at the edge is a panel that becomes key only when a click needs
            // it, and a click on a row doesn't: the field showed selected while keys went to the page (bug-424).
            w.makeKey()
            w.makeFirstResponder(f)
            self?.themeRenameEditor(f)
        }
    }

    private func endRename() {
        guard let f = renameField else { return }
        renameField = nil
        f.delegate = nil
        restoreRenameEditor(f)
        if let w = window, let editor = f.currentEditor(), w.firstResponder === editor { w.makeFirstResponder(nil) }
        f.removeFromSuperview()
        titleLabel.isHidden = false
        refreshSubtitle()
    }

    private func commitRename() {
        guard let m = model, let list, list.ui.renamingID == m.id, let f = renameField else { return }
        let typed = f.stringValue
        list.store.rename(m.id, to: typed)
        list.ui.renamingID = nil
        // Whether typed keys reached the field (bug-424), without the name itself.
        PestoLog.note(typed == m.renameText ? "sidebar rename: name unchanged" : "sidebar rename: new name, \(typed.count) characters")
    }

    func control(_ control: NSControl, textView: NSTextView, doCommandBy sel: Selector) -> Bool {
        if sel == #selector(NSResponder.cancelOperation(_:)) { list?.ui.renamingID = nil; return true }
        if sel == #selector(NSResponder.insertNewline(_:)) { commitRename(); return true }
        return false
    }

    func controlTextDidEndEditing(_ obj: Notification) { commitRename() }

    // MARK: Events

    override func dragItemID(at point: NSPoint) -> UUID? { model?.editing == true ? nil : model?.id }

    /// Arc switches tabs on the press (SidebarRowPress.selectsOnPress): a plain single press on the
    /// row, not on a pinned tab's icon away from home (that one goes back or separates on release).
    override func pressDown(_ event: NSEvent, at point: NSPoint) -> Bool {
        guard let m = model, let list, !m.editing,
              SidebarRowPress.selectsOnPress(pressRow, clickCount: event.clickCount,
                                             modified: !event.modifierFlags.intersection([.command, .shift, .control, .option]).isEmpty,
                                             inPicks: list.closeGroup(for: m.id).count > 1,
                                             outsideShownSplit: list.outsideShownSplit(m.id)),
              !(canReset && iconRegion.contains(point)) else { return false }
        list.ui.iconWentBack = nil
        list.ui.tabBeforePress = list.store.selectedTabID(window: list.ui.windowID)
        list.clickTab(m.id, event: event)
        return true
    }

    override func click(_ event: NSEvent, at point: NSPoint) {
        guard let m = model, let list else { return }
        // A click on the row (not the field) ends a rename, so it can never get stuck.
        if m.editing { commitRename() }
        // Arc: the favicon of a pinned tab away from its page takes it back there and opens it;
        // with ⌘ the page moves out to a new Today tab first (bug-139). A double-click there
        // goes back once and doesn't rename the tab now at home (bug-345).
        let action = PinnedIconClick.action(clickCount: event.clickCount, onIcon: iconRegion.contains(point), navigatedAway: canReset,
                                            command: event.modifierFlags.contains(.command), previousWentBack: list.ui.iconWentBack == m.id)
        list.ui.iconWentBack = action.wentBack ? m.id : nil
        switch action {
        case .separateFromPinnedTab:
            setOverIcon(false)
            list.actions.separatePinnedTab(m.id)
        case .backToPinnedPage:
            setOverIcon(false)
            PestoLog.note("pinned icon: back to pinned URL")
            list.actions.resetPinnedTab(m.id)
            list.ui.clearPicks(anchor: m.id)
            list.store.selectTab(m.id, window: list.ui.windowID)
        case .nothing:
            PestoLog.note("pinned icon: a double-click's second press stays home")
        case .row:
            list.clickTab(m.id, event: event)
        }
    }

    override func contextMenu(at point: NSPoint) -> NSMenu? {
        guard let m = model, let list else { return nil }
        TabHoverCardController.shared.cancel(self)
        return SidebarMenus.tab(m, list: list)
    }

    override func tooltipTarget(at point: NSPoint) -> (any ArcTooltipTarget)? { self }

    // ArcTooltipTarget: the title by the pointer, and on the window's rename-hint tab "Double-click to rename" under it,
    // hover after hover (Arc's renameHintItemID, TabTooltip; bug-944). Tab tips always wait their delay.
    var text: String { model.map { $0.editing ? "" : $0.title } ?? "" }
    var keys: [String] { [] }
    var followsCursor: Bool { true }
    var alwaysWaits: Bool { true }
    var idleDelay: TimeInterval { TabTooltip.delay }
    private var renameHint: (shows: Bool, hintItem: UUID?)? {
        guard let m = model, let ui = list?.ui else { return nil }
        return TabTooltip.renameHint(for: m.id, renamed: m.customTitle != false, windowHintItem: ui.renameHintItemID)
    }
    var subtitle: String? { renameHint?.shows == true ? TabTooltip.renameHintText : nil }
    var optionText: String? { nil }
    var onShow: (() -> Void)? {
        { [weak self] in
            guard let self, let hint = self.renameHint else { return }
            self.list?.ui.renameHintItemID = hint.hintItem
        }
    }
    var screenFrame: NSRect { window?.convertToScreen(convert(bounds, to: nil)) ?? .zero }
    var hostWindow: NSWindow? { window }
}

// MARK: - Folder row

struct FolderRowModel: Equatable {
    var id: UUID
    var depth: Int
    var title: String
    var renameText: String
    var editing: Bool
    var expanded: Bool
    /// Closed with tabs kept in sight under it (FolderPeek): Arc draws three dots in the glyph.
    var peeked: Bool
    /// A ⌘-click group (LinkGroupFolder): Dia's ✕ under the pointer closes its tabs (bug-1104).
    var linkGroup = false
    var tint: NSColor
    var fill: NSColor
    var back: NSColor
    var tabCount: Int
    /// Change Icon…'s pick as drawn: Arc's glyph or an SF Symbol.
    var symbol: FolderIconPick? = nil
    /// Picked with ⌘/⇧-click (bug-1972): Arc's pick fill (SidebarRowPicks.fill), as on a picked tab.
    var picked = false
    /// Below 1, the glyph (or icon) and the name are drawn faded: every tab in it is unloaded (UnloadedTabFade, bug-2233).
    var fade: Double = 1
}

final class FolderRowView: SidebarRowView, NSTextFieldDelegate {
    private(set) var model: FolderRowModel?
    private let glyph = FolderGlyphView(frame: NSRect(x: 0, y: 0, width: PestoMetrics.favicon, height: 20))
    private let titleLabel = NSTextField.sidebarLabel(size: PestoMetrics.titleSize, weight: .medium)
    private var renameField: NSTextField?
    private var accessory: NSView?
    /// Arc's − "Close This Folder" shows under the pointer (bug-1493).
    private var closesInSight = false

    override var fillCorner: CGFloat { PestoMetrics.tabFillCorner }

    override init(key: SpaceListView.RowKey, list: SpaceListView, colors: SidebarColors) {
        super.init(key: key, list: list, colors: colors)
        addSubview(glyph)
        addSubview(titleLabel)
        setAccessibilityElement(true)
        setAccessibilityRole(.button)
    }

    /// Open or closed, as Arc's folder row reads (bug-1084), with the action that turns it the other way: Expand on a
    /// closed folder, Collapse on an open one.
    private func refreshAccessibilityState(_ m: FolderRowModel) {
        setAccessibilityExpanded(m.expanded)
        let action = SidebarRowAccessibility.folderAction(expanded: m.expanded)
        setAccessibilityCustomActions([NSAccessibilityCustomAction(name: action.rawValue) { [weak self] in
            guard let self, let id = self.model?.id, let list = self.list else { return false }
            list.store.setExpanded(id, action.opens, window: list.ui.windowID)
            return true
        }])
    }

    required init?(coder: NSCoder) { fatalError() }

    func apply(_ m: FolderRowModel, motion: SidebarRowMotion? = nil) {
        guard m != model else { return }
        // The same folder opening or closing turns its glyph; a row taking another folder doesn't.
        let toggled = model.map { $0.id == m.id && $0.expanded != m.expanded } ?? false
        model = m
        if toggled, m.expanded { FolderPreviewController.shared.folderDidExpand(m.id) }
        let emblem: FolderEmblem? = m.symbol.flatMap { pick in
            pick.image.map { FolderEmblem(image: $0, coloring: pick.coloring) }
        }
        glyph.show(expanded: m.expanded, peeked: m.peeked, emblem: emblem,
                   tint: m.tint, fillColor: m.fill, backColor: m.back, motion: toggled ? motion : nil)
        // Its tabs all unloaded, the folder fades as they do (bug-2233). The subviews', not the row's alpha: a drag sets that.
        glyph.alphaValue = m.fade
        titleLabel.stringValue = m.title
        titleLabel.textColor = colors.textPrimary.multipliedAlpha(m.fade)
        setAccessibilityLabel(m.title)
        refreshAccessibilityState(m)
        if m.editing != (renameField != nil) { m.editing ? beginRename(m.renameText) : endRename() }
        rebuildAccessory()
        refreshBackground()
    }

    override func setColors(_ c: SidebarColors) {
        guard c != colors else { return }
        super.setColors(c)
        if let m = model { model = nil; apply(m) }
    }

    override var fillLeading: CGFloat { CGFloat(model?.depth ?? 0) * PestoMetrics.indent }
    var iconRect: NSRect { glyph.frame }
    override func baseFill() -> NSColor {
        if model?.picked == true { return colors.pickedFill }
        return isHovered ? colors.hoverFill : .clear
    }
    override var previewFolderID: UUID? {
        guard let m = model, !m.expanded, !m.editing, m.tabCount > 0 else { return nil }
        return m.id
    }

    override func hoverChanged() {
        super.hoverChanged()
        rebuildAccessory()
    }

    /// Under the pointer: FolderRowAccessory's ✕, − or tab count.
    private func rebuildAccessory() {
        accessory?.removeFromSuperview()
        accessory = nil
        closesInSight = false
        guard let m = model, let list else { return }
        let id = m.id
        switch isHovered && !m.editing ? FolderRowAccessory.of(linkGroup: m.linkGroup, expanded: m.expanded, tabsInSight: m.peeked) : nil {
        case .close: accessory = closeButton(id, list: list)
        case .closeTabsInSight:
            accessory = closeInSightButton(id, list: list)
            closesInSight = true
        case .count:
            let l = NSTextField.sidebarLabel(size: 11, weight: .medium)
            l.stringValue = "\(m.tabCount)"
            l.textColor = colors.textTertiary
            l.sizeToFit()
            accessory = l
        case nil: break
        }
        if let a = accessory { addSubview(a) }
        needsLayout = true
    }

    /// Tidy's ✕ (GroupHeaderRowView): the group's tabs close as the ✕ on each would close it, so they go to the archive
    /// and the group goes with its last link (LinkGroupFolder); ⇧⌘T and ⌘Z bring it back with them
    /// (SpaceListView.closeTabGroup). A pinned tab or a favorite its links came from isn't in the group and stays.
    private func closeButton(_ id: UUID, list: SpaceListView) -> SidebarGlyphButton {
        let close = SidebarGlyphButton(symbol: "xmark", size: 26, iconSize: 13, help: "", colors: colors) { [weak list] in
            list?.closeTabGroup(id)
        }
        close.setCloseMark(minus: false, help: "Close tab group")
        return close
    }

    /// Arc's − on a closed folder, "Close This Folder" (bug-1493): a tab's 24 pt close button with its − mark, in the place a
    /// tab's − takes; the tabs the folder keeps in sight close as each one's − would (SpaceListView.closeTabsInSight).
    private func closeInSightButton(_ id: UUID, list: SpaceListView) -> SidebarGlyphButton {
        let close = SidebarGlyphButton(symbol: "minus", size: 24, iconSize: 13, help: "", colors: colors) { [weak list] in
            list?.closeTabsInSight(of: id)
        }
        close.setCloseMark(minus: true, help: "Close This Folder")
        return close
    }

    override func layout() {
        super.layout()
        guard let m = model else { return }
        let h = bounds.height
        var x = PestoMetrics.rowLeading + CGFloat(m.depth) * PestoMetrics.indent
        glyph.frame = NSRect(x: x, y: (h - 20) / 2, width: PestoMetrics.favicon, height: 20)
        x += PestoMetrics.favicon + 11
        var right = bounds.width
        if let a = accessory {
            let s = a.frame.size
            // A ⌘-click group's ✕ and Arc's − (bug-1493, 24 pt as a tab's) are centred over its
            // tabs' unread dots and close buttons (17 pt in).
            right -= (m.linkGroup ? 4 : closesInSight ? 5 : 8) + s.width
            a.frame = NSRect(x: right, y: (h - s.height) / 2, width: s.width, height: s.height)
            right -= 11
        }
        let th = titleLabel.intrinsicContentSize.height
        titleLabel.frame = NSRect(x: x - SidebarText.inset, y: (h - th) / 2, width: max(0, right - 8 - 11 - x) + 2 * SidebarText.inset, height: th)
        if let f = renameField {
            let fh = f.intrinsicContentSize.height
            f.frame = NSRect(x: x - SidebarText.inset, y: (h - fh) / 2, width: max(0, bounds.width - 8 - x + SidebarText.inset), height: fh)
        }
    }

    private func beginRename(_ text: String) {
        let f = NSTextField(string: text)
        f.isBordered = false
        f.drawsBackground = false
        f.focusRingType = .none
        f.font = .systemFont(ofSize: PestoMetrics.titleSize, weight: .medium)
        f.textColor = colors.textPrimary
        f.delegate = self
        f.cell?.isScrollable = true
        renameField = f
        addSubview(f)
        titleLabel.isHidden = true
        needsLayout = true
        DispatchQueue.main.async { [weak self, weak f] in
            guard let f, let w = self?.window else { return }
            // The sidebar sliding out at the edge is a panel that becomes key only when a click needs
            // it, and a click on a row doesn't: the field showed selected while keys went to the page (bug-424).
            w.makeKey()
            w.makeFirstResponder(f)
            self?.themeRenameEditor(f)
        }
    }

    private func endRename() {
        guard let f = renameField else { return }
        renameField = nil
        f.delegate = nil
        restoreRenameEditor(f)
        if let w = window, let editor = f.currentEditor(), w.firstResponder === editor { w.makeFirstResponder(nil) }
        f.removeFromSuperview()
        titleLabel.isHidden = false
    }

    private func commitRename() {
        guard let m = model, let list, list.ui.renamingID == m.id, let f = renameField else { return }
        // A name typed away leaves Folder.
        list.store.rename(m.id, to: f.stringValue.isEmpty ? "Folder" : f.stringValue)
        list.ui.renamingID = nil
        // A count, not the name: pesto.log keeps no names.
        PestoLog.note(f.stringValue == m.renameText ? "folder rename: name unchanged" : "folder rename: new name, \(f.stringValue.count) characters")
    }

    func control(_ control: NSControl, textView: NSTextView, doCommandBy sel: Selector) -> Bool {
        if sel == #selector(NSResponder.cancelOperation(_:)) { list?.ui.renamingID = nil; return true }
        if sel == #selector(NSResponder.insertNewline(_:)) { commitRename(); return true }
        return false
    }

    func controlTextDidEndEditing(_ obj: Notification) { commitRename() }

    override func dragItemID(at point: NSPoint) -> UUID? { model?.editing == true ? nil : model?.id }

    // A click opens or closes the folder at once. A double-click on the name renames it and puts the
    // folder back as the first click found it (ToggleRowClick); on the glyph every click toggles,
    // however fast they come (0.1.18 dropped a whole-row double-click rename: fast open/close clicks
    // started renames).
    override func click(_ event: NSEvent, at point: NSPoint) {
        guard let m = model, let list else { return }
        if m.editing {
            commitRename()
            list.store.setExpanded(m.id, FolderPeek.clickOpens(expanded: m.expanded), window: list.ui.windowID)
            return
        }
        // ⌘ and ⇧ pick the folder with tabs and other folders, as in Arc; it stays open or closed (bug-1972).
        if let range = SidebarRowPicks.picks(command: event.modifierFlags.contains(.command), shift: event.modifierFlags.contains(.shift)) {
            toggledAt = nil
            list.ui.pick(m.id, range: range, in: list.store)
            return
        }
        // The pair's first click toggled this folder only if it came within the double-click interval.
        let firstToggled = toggledAt.map { event.timestamp - $0 <= NSEvent.doubleClickInterval } ?? false
        // Only a quick pair on the name renames (bug-1087): two slower clicks open and close the folder.
        let sincePrevious = lastClickAt.map { event.timestamp - $0 }
        lastClickAt = event.timestamp
        let onName = point.x >= glyph.frame.maxX
        switch ToggleRowClick.action(clickCount: event.clickCount, onName: onName, firstClickToggled: firstToggled,
                                     sincePreviousClick: sincePrevious,
                                     renameWindow: ToggleRowClick.renameWindow(system: NSEvent.doubleClickInterval)) {
        case .toggle:
            // The store's state, not the row's: two quick clicks can both come before the row redraws.
            list.store.setExpanded(m.id, FolderPeek.clickOpens(expanded: list.store.isExpanded(m.id, window: list.ui.windowID)), window: list.ui.windowID)
            toggledAt = event.timestamp
        case .rename(let undoToggle):
            toggledAt = nil
            let open = list.store.isExpanded(m.id, window: list.ui.windowID)
            if undoToggle { list.store.setExpanded(m.id, !open, window: list.ui.windowID) }
            PestoLog.note("folder double-click: rename\(undoToggle ? ", put back \(open ? "closed" : "open")" : "")")
            list.ui.renamingID = m.id
        }
    }

    /// When this row's last click opened or closed the folder, for a double-click's second click to
    /// put it back.
    private var toggledAt: TimeInterval?
    /// When this row was last clicked, to time a double-click on the name (bug-1087).
    private var lastClickAt: TimeInterval?

    override func contextMenu(at point: NSPoint) -> NSMenu? {
        guard let m = model, let list, let item = list.store.item(m.id) else { return nil }
        // One of several picks: the menu for all of them, as on a picked tab (bug-1972).
        if list.closeGroup(for: m.id).count > 1 { return SidebarMenus.picked(list.ui.group(for: m.id, in: list.store), list: list) }
        return SidebarMenus.folder(item, list: list)
    }

}

// MARK: - Split row

struct SplitRowModel: Equatable {
    struct Cell: Equatable {
        var id: UUID
        var title: String
        var icon: NSImage?
        var flipIcon: Bool
        var isEmpty = false
    }
    var id: UUID
    var depth: Int
    var today: Bool
    /// The name given with Rename…, else the first page's (SplitStrip.title).
    var title: String
    var renameText: String
    var editing: Bool
    var selected: Bool
    /// Filled as the open row; not while the ⌘T bar's New Tab row stands in for it.
    var highlighted: Bool
    var focusRing: Bool
    var cells: [Cell]
    /// Arc's Change Icon… on a split (bug-600): its emoji or glyph, in place of the pages' icons.
    var icon: NSImage? = nil
}

/// A split's row, as Dia's: one row like a tab's, with the split's name (its first page's title until it is renamed) and its
/// pages' icons stacked in the favicon's place. Its close button follows SidebarClose.split.
final class SplitRowView: SidebarRowView, NSTextFieldDelegate, ArcTooltipTarget {
    private(set) var model: SplitRowModel?
    private var focusRing: FocusRingLayer?
    private let iconView = NSImageView()
    private let titleLabel = NSTextField.sidebarLabel(size: PestoMetrics.titleSize)
    private var renameField: NSTextField?
    private lazy var closeButton: SidebarGlyphButton = {
        let b = SidebarGlyphButton(symbol: "xmark", size: SplitRowMetrics.button, iconSize: 13, help: "", colors: colors,
                                   hoverFade: .tabRowButton) {}
        b.setCloseMark(minus: false, help: "")
        b.alignCloseMarkWithFill()
        b.isHidden = true
        addSubview(b)
        return b
    }()
    private var shownButton: SidebarClose.Button?

    override var fillCorner: CGFloat { PestoMetrics.tabFillCorner }
    override var pressRow: SidebarRowPress.Row { .split }

    override init(key: SpaceListView.RowKey, list: SpaceListView, colors: SidebarColors) {
        super.init(key: key, list: list, colors: colors)
        iconView.imageScaling = .scaleNone
        addSubview(iconView)
        addSubview(titleLabel)
    }

    /// Where the icon sits, for the icon picker's arrow.
    var iconRect: NSRect { iconView.frame }

    required init?(coder: NSCoder) { fatalError() }

    func apply(_ m: SplitRowModel) {
        guard m != model else { return }
        model = m
        iconView.image = m.icon ?? SplitStackIcon.image(m.cells.filter { !$0.isEmpty }.map { .init(icon: $0.icon, flip: $0.flipIcon) },
                                                        dark: colors.isDark, onRow: true)
        iconView.contentTintColor = m.icon == nil ? nil : colors.textSecondary
        titleLabel.stringValue = m.title
        titleLabel.textColor = colors.textPrimary
        titleLabel.isHidden = m.editing
        if m.editing != (renameField != nil) { m.editing ? beginRename(m.renameText) : endRename() }
        if m.focusRing != (focusRing != nil) {
            if m.focusRing {
                let r = FocusRingLayer()
                r.zPosition = 10
                layer?.addSublayer(r)
                focusRing = r
            } else {
                focusRing?.removeFromSuperlayer()
                focusRing = nil
            }
        }
        refreshButton()
        refreshBackground()
        needsLayout = true
    }

    override func setColors(_ c: SidebarColors) {
        guard c != colors else { return }
        super.setColors(c)
        if let m = model { model = nil; apply(m) }
    }

    override var fillLeading: CGFloat { CGFloat(model?.depth ?? 0) * PestoMetrics.indent }

    override func baseFill() -> NSColor {
        guard let m = model else { return .clear }
        return m.highlighted ? colors.selectedFill : (isHovered ? colors.hoverFill : .clear)
    }

    override func refreshBackground() {
        super.refreshBackground()
        setLifted(model?.highlighted == true)
    }

    override func hoverChanged() {
        super.hoverChanged()
        refreshButton()
    }

    /// The button shows while the row is hovered, as on a tab's row.
    private func refreshButton() {
        guard let m = model, let list else { return }
        let button = isHovered && !m.editing ? SidebarClose.split(pinned: !m.today, current: m.selected) : nil
        guard button != shownButton else { return }
        shownButton = button
        closeButton.isHidden = button == nil
        if let button {
            let panes = m.cells.map(\.id)
            closeButton.setCloseMark(minus: button.minus, help: button.help)
            closeButton.colors = colors
            closeButton.action = { [weak self, weak list] in
                guard let self, let list else { return }
                // Keep: the whole split unloads and stays pinned; archive: the whole split goes.
                if button.minus {
                    self.bounce()
                    if let first = panes.first { list.actions.closeTab(first) }
                } else {
                    for p in panes { list.store.archiveTab(p, reason: .manual) }
                }
            }
        }
        needsLayout = true
    }

    override func layout() {
        super.layout()
        guard let m = model else { return }
        let fill = fillRect, h = bounds.height
        focusRing?.frame = fill
        var right = bounds.width - 6
        if !closeButton.isHidden {
            closeButton.frame = NSRect(x: fill.maxX - SplitRowMetrics.buttonInset - SplitRowMetrics.button, y: (h - SplitRowMetrics.button) / 2,
                                       width: SplitRowMetrics.button, height: SplitRowMetrics.button)
            right = closeButton.frame.minX
        }
        // Laid out as a tab's row: the stack centred where the favicon goes, the name 11 pt on.
        var x = PestoMetrics.rowLeading + CGFloat(m.depth) * PestoMetrics.indent
        let s = SplitStackIcon.size
        iconView.frame = NSRect(x: x + (PestoMetrics.favicon - s.width) / 2, y: (h - s.height) / 2, width: s.width, height: s.height)
        x += PestoMetrics.favicon + 11
        let th = titleLabel.intrinsicContentSize.height
        titleLabel.frame = NSRect(x: x - SidebarText.inset, y: (h - th) / 2, width: max(0, right - 4 - x) + 2 * SidebarText.inset, height: th)
        if let f = renameField {
            let fh = f.intrinsicContentSize.height
            f.frame = NSRect(x: x - SidebarText.inset, y: (h - fh) / 2, width: max(0, bounds.width - 6 - x + SidebarText.inset), height: fh)
        }
    }

    // The split moves as one (into Pinned, a folder, another space); a pane leaves it through the menu.
    override func dragItemID(at point: NSPoint) -> UUID? { model?.editing == true ? nil : model?.id }

    override func click(_ event: NSEvent, at point: NSPoint) {
        guard let m = model, let list else { return }
        // A click on the row (not the field) ends a rename, so it can never get stuck.
        if m.editing { commitRename() }
        // It opens on the pane that had focus last.
        let panes = m.cells.map(\.id)
        let focus = list.store.item(m.id)?.split?.focusTabID.flatMap { panes.contains($0) ? $0 : nil }
        guard let pane = focus ?? panes.first else { return }
        list.store.selectTab(pane, window: list.ui.windowID)
    }

    // MARK: Rename (Arc: CustomInfo.isEditingTitle)

    private func beginRename(_ text: String) {
        let f = NSTextField(string: text)
        f.isBordered = false
        f.drawsBackground = false
        f.focusRingType = .none
        f.font = .systemFont(ofSize: PestoMetrics.titleSize)
        f.textColor = colors.textPrimary
        f.delegate = self
        f.cell?.isScrollable = true
        renameField = f
        addSubview(f)
        needsLayout = true
        DispatchQueue.main.async { [weak self, weak f] in
            guard let f, let w = self?.window else { return }
            // The sidebar sliding out at the edge is a panel that becomes key only when a click needs
            // it, and a click on a row doesn't: the field showed selected while keys went to the page (bug-424).
            w.makeKey()
            w.makeFirstResponder(f)
            self?.themeRenameEditor(f)
        }
    }

    private func endRename() {
        guard let f = renameField else { return }
        renameField = nil
        f.delegate = nil
        restoreRenameEditor(f)
        if let w = window, let editor = f.currentEditor(), w.firstResponder === editor { w.makeFirstResponder(nil) }
        f.removeFromSuperview()
    }

    /// An empty name gives the split its first page's again.
    private func commitRename() {
        guard let m = model, let list, list.ui.renamingID == m.id, let f = renameField else { return }
        list.store.rename(m.id, to: f.stringValue)
        list.ui.renamingID = nil
    }

    func control(_ control: NSControl, textView: NSTextView, doCommandBy sel: Selector) -> Bool {
        if sel == #selector(NSResponder.cancelOperation(_:)) { list?.ui.renamingID = nil; return true }
        if sel == #selector(NSResponder.insertNewline(_:)) { commitRename(); return true }
        return false
    }

    func controlTextDidEndEditing(_ obj: Notification) { commitRename() }

    // Arc shows the split's menu over any pane; each pane's own items are a submenu in it.
    override func contextMenu(at point: NSPoint) -> NSMenu? {
        guard let m = model, let list else { return nil }
        return SidebarMenus.split(m, list: list)
    }

    override func tooltipTarget(at point: NSPoint) -> (any ArcTooltipTarget)? { self }

    // ArcTooltipTarget: its name by the pointer (Arc 1.171).
    var text: String { model.map { $0.editing ? "" : $0.title } ?? "" }
    var keys: [String] { [] }
    var followsCursor: Bool { true }
    var subtitle: String? { nil }
    var optionText: String? { nil }
    var onShow: (() -> Void)? { nil }
    var screenFrame: NSRect { window?.convertToScreen(convert(bounds, to: nil)) ?? .zero }
    var hostWindow: NSWindow? { window }
}

/// Arc 1.171, measured at 1x (bug-139).
enum SplitRowMetrics {
    static let cellInset: CGFloat = 4
    static let button: CGFloat = 24
    /// The row's button ends this far before the fill's end.
    static let buttonInset: CGFloat = 6
    /// The favicon sits this far into its half of the drop preview.
    static let favicon: CGFloat = 6
}

// MARK: - Small rows

final class NewTabRowView: SidebarRowView {
    private let plus = NSImageView()
    private let label = NSTextField.sidebarLabel(size: PestoMetrics.titleSize)
    /// Zen's ⌘ + New Tab: the clipboard's text under "Paste and Search", in Arc's 11 pt second line.
    private let preview = NSTextField.sidebarLabel(size: 11)
    private var flagsMonitor: Any?
    /// What a click opens while ⌘ is held over the row with text on the clipboard; nil reads New Tab.
    private var paste: ClipboardPaste?
    private var pasteCheck: Task<Void, Never>?

    override var pressRow: SidebarRowPress.Row { .newTab }

    override init(key: SpaceListView.RowKey, list: SpaceListView, colors: SidebarColors) {
        super.init(key: key, list: list, colors: colors)
        // Arc's plus, fitted pixel by pixel at 1x and 2x.
        plus.image = Self.plusImage
        plus.imageScaling = .scaleNone
        label.stringValue = "New Tab"
        preview.lineBreakMode = .byTruncatingTail
        preview.isHidden = true
        addSubview(plus)
        addSubview(label)
        addSubview(preview)
        setAccessibilityElement(true)
        setAccessibilityRole(.button)
        setAccessibilityLabel("New Tab")
        refreshColors()
    }

    required init?(coder: NSCoder) { fatalError() }

    private static let plusImage = SidebarSymbols.image("plus", size: 14.5, weight: .medium)
    private static let clipboardImage = SidebarSymbols.image("doc.on.clipboard", size: 13, weight: .medium)

    /// While the ⌘T bar is open Arc draws this row as the open one: the selected tab's fill,
    /// shadow and text.
    private var active = false

    func apply(active: Bool) {
        guard active != self.active else { return }
        self.active = active
        refreshColors()
        refreshBackground()
    }

    /// Hovered, an ordinary hovered row with its muted ink; the selected look only while ⌘T's bar is open
    /// (PestoCore NewTabRowLook, bug-788).
    private var look: NewTabRowLook { NewTabRowLook(hovered: isHovered, barOpen: active) }

    private func refreshColors() {
        let c = look.ink == .primary ? colors.textPrimary : colors.textSecondary
        plus.contentTintColor = c
        label.textColor = c
        preview.textColor = colors.textTertiary
    }

    override func setColors(_ c: SidebarColors) {
        super.setColors(c)
        refreshColors()
    }

    override func baseFill() -> NSColor {
        switch look.fill {
        case .selected: return colors.selectedFill
        case .hover: return colors.hoverFill
        case .none: return .clear
        }
    }

    override func refreshBackground() {
        super.refreshBackground()
        setLifted(look.lifted)
    }

    override func hoverChanged() {
        super.hoverChanged()
        refreshColors()
        if isHovered, flagsMonitor == nil {
            flagsMonitor = NSEvent.addLocalMonitorForEvents(matching: .flagsChanged) { [weak self] e in
                self?.checkClipboard(e.modifierFlags)
                return e
            }
        } else if !isHovered {
            stopWatchingKeys()
        }
        checkClipboard(NSEvent.modifierFlags)
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        if window == nil { stopWatchingKeys() }
    }

    private func stopWatchingKeys() {
        if let m = flagsMonitor { NSEvent.removeMonitor(m) }
        flagsMonitor = nil
    }

    /// ⌘ alone over the row: what the clipboard holds, asked without reading it where reading
    /// would raise macOS's paste alert.
    private func checkClipboard(_ flags: NSEvent.ModifierFlags) {
        pasteCheck?.cancel()
        guard isHovered, flags.intersection([.command, .shift, .option, .control]) == .command else { return show(nil) }
        pasteCheck = Task { [weak self] in
            let found = await ClipboardPaste.peek()
            guard !Task.isCancelled else { return }
            self?.show(found)
        }
    }

    private func show(_ p: ClipboardPaste?) {
        guard p != paste else { return }
        paste = p
        plus.image = p == nil ? Self.plusImage : Self.clipboardImage
        label.stringValue = p?.title ?? "New Tab"
        preview.stringValue = p?.text?.replacingOccurrences(of: "\n", with: " ") ?? ""
        preview.isHidden = preview.stringValue.isEmpty
        setAccessibilityLabel(label.stringValue)
        needsLayout = true
    }

    override func layout() {
        super.layout()
        let h = bounds.height
        plus.frame = NSRect(x: PestoMetrics.rowLeading, y: 0, width: PestoMetrics.favicon, height: h)
        let th = label.intrinsicContentSize.height
        let x = PestoMetrics.rowLeading + PestoMetrics.favicon + CGFloat(SidebarRowLook.newTabTitleGap)
        let w = max(0, bounds.width - 10 - x) + 2 * SidebarText.inset
        guard !preview.isHidden else {
            label.frame = arcTitleFrame(NSRect(x: x - SidebarText.inset, y: (h - th) / 2, width: w, height: th))
            return
        }
        let ph = preview.intrinsicContentSize.height
        let top = (h - th - ph) / 2
        label.frame = arcTitleFrame(NSRect(x: x - SidebarText.inset, y: top, width: w, height: th))
        preview.frame = NSRect(x: x - SidebarText.inset, y: label.frame.maxY, width: w, height: ph)
    }

    override func click(_ event: NSEvent, at point: NSPoint) {
        // Read on the click: the user asked for the paste, so macOS lets it through or asks once.
        let selected = list.flatMap { l in l.store.selectedTabID(window: l.ui.windowID).flatMap(l.store.item) }
        switch NewTabClick.of(command: event.modifierFlags.contains(.command), option: event.modifierFlags.contains(.option),
                              canPaste: paste != nil, canSplit: selected.map { !$0.isEmptyTab } ?? false) {
        case .paste:
            guard let text = ClipboardPaste.read() else { fallthrough }
            show(nil)
            list?.actions.openTyped(text)
        case .open: list?.actions.openCommandBar(.newTab)
        case .split: list?.actions.performAction("addSplitView")
        }
    }
}

/// The clipboard's text as a new tab (Zen's ⌘ + New Tab; Chrome's "Paste and Go" / "Paste and Search").
struct ClipboardPaste: Equatable {
    let isAddress: Bool
    /// The text itself where it can be read without macOS's paste alert, else nil.
    let text: String?

    var title: String { PasteAndGo.title(isAddress: isAddress) }

    /// What the clipboard holds. Since macOS 15.4 reading it unasked raises an alert unless the user
    /// allowed Pesto always; asking what kind of text it is never does.
    @MainActor static func peek() async -> ClipboardPaste? {
        let board = AppDelegate.pasteboard
        guard board.types?.contains(.string) == true else { return nil }
        if #available(macOS 15.4, *), board.accessBehavior != .alwaysAllow {
            guard let found = try? await board.detectedPatterns(for: [\.probableWebURL, \.probableWebSearch]), !found.isEmpty else { return nil }
            return ClipboardPaste(isAddress: found.contains(\.probableWebURL), text: nil)
        }
        return read().map { ClipboardPaste(isAddress: TypedURL.looksLikeURL($0), text: $0) }
    }

    /// The clipboard's text on one line, nil when it holds none.
    @MainActor static func read() -> String? {
        PasteAndGo.line(AppDelegate.pasteboard.string(forType: .string))
    }

    /// The name of Paste and Go in a right-click menu, nil with no text to paste. A menu can't wait for `peek`.
    @MainActor static func menuTitle() -> String? {
        let board = AppDelegate.pasteboard
        guard board.types?.contains(.string) == true else { return nil }
        if #available(macOS 15.4, *), board.accessBehavior != .alwaysAllow { return PasteAndGo.title(isAddress: nil) }
        return read().map { PasteAndGo.title(isAddress: TypedURL.looksLikeURL($0)) }
    }
}

/// The line between pinned and Today; "Clear" shows while the pointer is over the sidebar, and always on a Library ▸
/// (TodayClear.buttonShown; Arc 1.171: UnpinnedSectionHeaderCellView with SidebarTidyButton, a SquiggleDivider while it
/// works).
final class DividerRowView: SidebarRowView {
    fileprivate static let lineThickness: CGFloat = 1
    private let line = NSView()
    /// Made the first time Clear shows, then kept and only faded in and out: the pager keeps a list per space, and each
    /// one's line made and dropped a button every time the pointer came into the sidebar or left it.
    private var clearButton: ClearButton?
    /// Clear's reveal, as Arc's (bug-1748): the line cut short at once and the word fading in over it; on the way out the
    /// word fades first and only then does the line grow back.
    private var clearReveal = SidebarHoverReveal()
    /// Clear while the line makes room for it: shown, or still fading out.
    private var clear: ClearButton? { clearReveal.covered ? clearButton : nil }
    /// Kept the same way: made the first time Tidy shows, then only faded and hidden.
    private var hasToday = false

    override init(key: SpaceListView.RowKey, list: SpaceListView, colors: SidebarColors) {
        super.init(key: key, list: list, colors: colors)
        line.wantsLayer = true
        addSubview(line)
    }

    required init?(coder: NSCoder) { fatalError() }

    override var mouseDownCanMoveWindow: Bool { true }
    override func mouseDown(with event: NSEvent) { super.mouseDown(with: event) }

    func apply(hasToday: Bool) {
        self.hasToday = hasToday
        refresh()
    }

    override func setColors(_ c: SidebarColors) {
        super.setColors(c)
        refresh()
    }

    override func hoverChanged() { refresh() }

    /// The pointer came into the window's sidebar or left it (SpaceListView.sidebarHoverChanged).
    func sidebarHoverChanged() { refresh() }

    private func refresh() {
        line.layer?.backgroundColor = colors.separator.cgColor
        // The squiggle stands in for the line while Tidy works.
        line.alphaValue = hasToday ? 1 : 0
        let inSidebar = list?.ui.pointerInSidebar == true, onCard = list?.showsNewTab == false
        let show = TodayClear.buttonShown(todayHasRows: hasToday, pointerInSidebar: inSidebar, pointerOnLine: isHovered,
                                          tidying: false, onSpacesCard: onCard)
        if show, clearButton == nil, let list {
            let b = ClearButton(colors: colors) { [weak list] in
                guard let list else { return }
                list.actions.clearToday(list.spaceID)
            }
            b.alphaValue = 0
            addSubview(b)
            clearButton = b
        }
        if let b = clearButton, show != clearReveal.buttonsOpaque {
            clearReveal.show(show)
            fadeKept(b, in: show, stillShown: { [weak self] in self?.clearReveal.buttonsOpaque == true }, beforeShow: { b.readKeys() },
                     gone: { [weak self] in self?.clearReveal.fadedOut() })
        }
        // A Spaces card shows Clear whenever its Today has tabs, and Tidy only while it sorts (Arc).
        clearButton?.colors = colors
        needsLayout = true
    }

    /// Only the button's alpha changes, both ways over the URL field's fade so the two move as one (bug-1748). Faded out, it
    /// is hidden as well, so it takes no click and brings up no tip where it was (the shown space's line shows it only
    /// while the pointer is in the sidebar), and only then does the line grow back (`gone`); unless it came back meanwhile.
    private func fadeKept(_ b: NSView, in show: Bool, stillShown: @escaping () -> Bool, beforeShow: () -> Void = {},
                          gone: @escaping () -> Void = {}) {
        if show {
            beforeShow()
            b.isHidden = false
        }
        // The line is cut at once on the way in (layout reads the reveal).
        needsLayout = true
        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = ReduceMotion.isOn || window == nil ? 0 : SidebarHoverReveal.fade
            ctx.timingFunction = CAMediaTimingFunction(name: .easeOut)
            b.animator().alphaValue = show ? 1 : 0
        } completionHandler: { [weak self] in
            guard !show, !stillShown() else { return }
            b.isHidden = true
            gone()
            self?.needsLayout = true
        }
    }

    override func layout() {
        super.layout()
        // Arc 1.177: the full line begins and ends 18 pt in. "Clear" also leaves about 18 pt after its ink.
        var right = bounds.width - 18
        if let clear {
            let s = clear.fittingSize
            // Text fields inset the word; align the frame to backing pixels even while the sidebar is dragged.
            clear.frame = backingAlignedRect(NSRect(x: bounds.width - 16 - s.width, y: (bounds.height - s.height) / 2, width: s.width,
                                                    height: s.height), options: .alignAllEdgesNearest)
            right = clear.leadingInkX - 10
        }
        let thickness = Self.lineThickness
        line.frame = backingAlignedRect(NSRect(x: 18, y: (bounds.height - thickness) / 2,
                                               width: max(0, right - 18), height: thickness), options: .alignAllEdgesNearest)
    }

    fileprivate static func actionLabel() -> NSTextField {
        // Clear in Arc 1.177 matches 10 pt bold at 1x and 2x. Keep Tidy on the same type as its neighbour.
        NSTextField.sidebarLabel(size: 10, weight: .bold)
    }

    private final class ClearButton: NSView {
        private let label = DividerRowView.actionLabel()
        private var tip: ArcTooltipAnchorView?
        private let action: () -> Void
        private var hovering = false { didSet { tint() } }
        private var held = false { didSet { tint() } }
        var colors: SidebarColors { didSet { tint() } }

        init(colors: SidebarColors, action: @escaping () -> Void) {
            self.action = action
            self.colors = colors
            super.init(frame: .zero)
            wantsLayer = true
            label.stringValue = "Clear"
            label.sizeToFit()
            addSubview(label)
            frame.size = fittingSize
            tip = ArcTooltipAnchorView.attach(to: self, help: "")
            readKeys()
            tint()
        }

        required init?(coder: NSCoder) { fatalError() }

        /// The tip, with Clear Today's keys as they are bound now: the line keeps its button, so a rebinding comes after it.
        func readKeys() {
            guard let tip else { return }
            let keys = KeyBindingRegistry.shared.action("clearToday")?.primary?.display
            (tip.text, tip.keys) = ArcTooltipLabel.split("Clear Today tabs" + (keys.map { " (\($0))" } ?? ""))
        }

        var leadingInkX: CGFloat { frame.minX + SidebarText.inset }
        override var fittingSize: NSSize { label.frame.size }

        override func layout() {
            super.layout()
            let l = label.frame.size
            label.frame = NSRect(x: 0, y: (bounds.height - l.height) / 2, width: l.width, height: l.height)
        }

        private func tint() {
            label.textColor = colors.dividerActionInk(hovering: hovering, held: held)
        }

        override func updateTrackingAreas() {
            super.updateTrackingAreas()
            for t in trackingAreas where t.owner === self { removeTrackingArea(t) }
            // Made or moved under a resting pointer, it gets no mouseEntered: it lights at once, and assumeInside brings the
            // mouseExited (ArcTooltipAnchorView does the same).
            let inside = pointerIsOn
            var options: NSTrackingArea.Options = [.mouseEnteredAndExited, .activeAlways, .inVisibleRect]
            if inside { options.insert(.assumeInside) }
            addTrackingArea(NSTrackingArea(rect: .zero, options: options, owner: self, userInfo: nil))
            if hovering != inside { hovering = inside }
        }

        private var pointerIsOn: Bool {
            guard !isHiddenOrHasHiddenAncestor, let w = window else { return false }
            // Inside its bounds as well: AppKit gives this button a visible rect far larger than itself (328 × 420 pt for
            // its 33 × 14 in a docked sidebar), so a pointer anywhere in the sidebar lit it as it came back (bug-1748).
            let p = convert(w.mouseLocationOutsideOfEventStream, from: nil)
            return bounds.contains(p) && visibleRect.contains(p)
        }

        // Hidden once faded out, not removed: shown again under the pointer, it lights at once.
        override func viewDidHide() { held = false; hovering = false }
        override func viewDidUnhide() { hovering = pointerIsOn }

        override func mouseEntered(with event: NSEvent) { hovering = true }
        override func mouseExited(with event: NSEvent) { hovering = false }
        override var mouseDownCanMoveWindow: Bool { false }
        // Faded out, it is hidden rather than removed (AppKit's hitTest skips hidden views, an override has to say so).
        override func hitTest(_ point: NSPoint) -> NSView? { !isHiddenOrHasHiddenAncestor && frame.contains(point) ? self : nil }
        override func mouseDown(with event: NSEvent) { held = true }
        override func mouseUp(with event: NSEvent) {
            hovering = bounds.contains(convert(event.locationInWindow, from: nil))
            held = false
            if hovering { action() }
        }
    }
}

private extension SidebarColors {
    // Arc 1.177 keeps the held word at 82% of its hovered contrast until release, even when dragged out.
    func dividerActionInk(hovering: Bool, held: Bool) -> NSColor {
        held ? textPrimary.multipliedAlpha(0.82) : hovering ? textPrimary : todayClear
    }
}

struct GroupHeaderRowModel: Equatable {
    var id: UUID
    var title: String
}

/// Arc's TabGroupHeaderCellView: a group's name over its tabs in Today (13 pt semibold in the space
/// header's tone, at the tabs' icon inset, a tab row's height). Hovered, it offers "Create Folder"
/// and "Close tab group"; its menu has "Remove header". Arc 1.171, offline copy, 4 Nov 2026.
final class GroupHeaderRowView: SidebarRowView {
    private(set) var model: GroupHeaderRowModel?
    private let titleLabel = NSTextField.sidebarLabel(size: 13, weight: .semibold)
    private var buttons: [SidebarGlyphButton] = []

    override init(key: SpaceListView.RowKey, list: SpaceListView, colors: SidebarColors) {
        super.init(key: key, list: list, colors: colors)
        addSubview(titleLabel)
        setAccessibilityElement(true)
        setAccessibilityRole(.staticText)
    }

    required init?(coder: NSCoder) { fatalError() }

    func apply(_ m: GroupHeaderRowModel) {
        guard m != model else { return }
        model = m
        titleLabel.stringValue = m.title
        titleLabel.textColor = colors.sectionTitle
        setAccessibilityLabel(m.title)
        refreshBackground()
        needsLayout = true
    }

    override func setColors(_ c: SidebarColors) {
        guard c != colors else { return }
        super.setColors(c)
        for b in buttons { b.colors = c }
        if let m = model { model = nil; apply(m) }
    }

    override func hoverChanged() {
        super.hoverChanged()
        if isHovered, buttons.isEmpty, let m = model, let list {
            let id = m.id
            let folder = SidebarGlyphButton(symbol: "folder.badge.plus", size: 26, iconSize: 13, weight: .regular,
                                            help: "Create Folder", colors: colors) { [weak list] in
                guard let list, let f = list.store.folderFromGroup(id) else { return }
                list.store.setExpanded(f.id, true, window: list.ui.windowID)
            }
            let close = SidebarGlyphButton(symbol: "xmark", size: 26, iconSize: 13, help: "", colors: colors) { [weak list] in
                list?.closeTabGroup(id)
            }
            close.setCloseMark(minus: false, help: "Close tab group")
            buttons = [folder, close]
            buttons.forEach(addSubview)
            needsLayout = true
        } else if !isHovered, !buttons.isEmpty {
            buttons.forEach { $0.removeFromSuperview() }
            buttons = []
            // The name takes back the room the buttons had: it stayed cut short ("Mu…") until the sidebar was shown
            // again (bug-1479).
            needsLayout = true
        }
    }

    override func layout() {
        super.layout()
        let h = bounds.height
        // Arc: the ✕ ends 5 pt in from the row, the folder button right before it.
        var right = bounds.width - 5
        for b in buttons.reversed() {
            b.frame = NSRect(x: right - b.size.width, y: (h - b.size.height) / 2, width: b.size.width, height: b.size.height)
            right = b.frame.minX
        }
        let x = PestoMetrics.rowLeading
        let th = titleLabel.intrinsicContentSize.height
        titleLabel.frame = NSRect(x: x - SidebarText.inset, y: (h - th) / 2, width: max(0, right - 8 - x) + 2 * SidebarText.inset, height: th)
    }

    override func contextMenu(at point: NSPoint) -> NSMenu? {
        guard let m = model, let list else { return nil }
        return SidebarMenus.tabGroup(m.id, list: list)
    }
}

/// "Drop to Pin": an empty pinned list opens a target while a drag is on.
final class PinPlaceholderRowView: SidebarRowView {
    private let border = CAShapeLayer()
    private let icon = NSImageView()
    private let label = NSTextField.sidebarLabel(size: 12, weight: .medium)
    private var active = false

    override init(key: SpaceListView.RowKey, list: SpaceListView, colors: SidebarColors) {
        super.init(key: key, list: list, colors: colors)
        border.fillColor = nil
        border.lineWidth = 1
        border.lineDashPattern = [4, 3]
        layer?.addSublayer(border)
        icon.image = SidebarSymbols.image("pin", size: 11, weight: .semibold)
        icon.imageScaling = .scaleNone
        label.stringValue = "Drop to Pin"
        addSubview(icon)
        addSubview(label)
    }

    required init?(coder: NSCoder) { fatalError() }

    func apply(active: Bool) {
        self.active = active
        refresh()
    }

    override func setColors(_ c: SidebarColors) {
        super.setColors(c)
        refresh()
    }

    override func baseFill() -> NSColor { active ? colors.hoverFill : .clear }

    private func refresh() {
        border.strokeColor = colors.textTertiary.withAlphaComponent(active ? 0.6 : 0.3).cgColor
        icon.contentTintColor = colors.textSecondary
        label.textColor = colors.textSecondary
        refreshBackground()
    }

    override func layout() {
        super.layout()
        border.frame = bounds
        border.path = CGPath(roundedRect: bounds.insetBy(dx: 0.5, dy: 0.5), cornerWidth: PestoMetrics.rowCorner, cornerHeight: PestoMetrics.rowCorner, transform: nil)
        let ls = label.intrinsicContentSize
        let w = 14 + 6 + ls.width
        let x = (bounds.width - w) / 2
        icon.frame = NSRect(x: x, y: 0, width: 14, height: bounds.height)
        label.frame = NSRect(x: x + 20, y: (bounds.height - ls.height) / 2, width: ls.width, height: ls.height)
    }
}

private extension NSColor {
    /// The colour with its alpha scaled, for a faded row (UnloadedTabFade); 1 returns it as it is.
    func multipliedAlpha(_ f: Double) -> NSColor { f >= 1 ? self : withAlphaComponent(alphaComponent * f) }
}

/// Its own tracking area already starts from the pointer; the sweep after the sidebar's slide re-checks it (bug-1546).
extension SidebarGlyphButton: PointerHovering {
    var pointerHoverRect: NSRect { hitOutset > 0 ? hitArea : PointerInside.hoverRect(bounds: bounds, visible: visibleRect) }
    var pointerHovered: Bool { hovering }
    func pointerHoverChecked(_ inside: Bool) {
        if hovering != inside { hovering = inside }
    }
}
