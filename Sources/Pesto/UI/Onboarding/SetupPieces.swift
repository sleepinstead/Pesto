import AppKit
import PestoCore

// What the welcome's pages are made of.

/// One line in the middle of the page. It comes into focus as it appears.
final class SetupText: NSView {
    private let sharp = CALayer(), soft = CALayer()
    private let size: CGFloat, line: CGFloat, weight: NSFont.Weight, kern: CGFloat, color: NSColor
    var text: String { didSet { if text != oldValue { write(fading: true) } } }
    var clarity: CGFloat = 1 {
        didSet {
            guard clarity != oldValue else { return }
            sharp.opacity = Float(clarity)
            soft.opacity = Float(1 - clarity)
        }
    }

    /// `middle` and `top` of the line on the stage.
    init(_ text: String, _ size: CGFloat, line: CGFloat, weight: NSFont.Weight = .regular, kern: CGFloat = -0.008, color: NSColor = SetupArt.quiet, middle: CGFloat = 640, top: CGFloat,
         width: CGFloat = 1100) {
        (self.text, self.size, self.line, self.weight, self.kern, self.color) = (text, size, line, weight, kern, color)
        super.init(frame: NSRect(x: middle - width / 2, y: top - 12, width: width, height: line + 24))
        wantsLayer = true
        soft.opacity = 0
        for l in [soft, sharp] {
            l.frame = bounds
            layer?.addSublayer(l)
        }
        write(fading: false)
    }
    required init?(coder: NSCoder) { fatalError() }
    override var isFlipped: Bool { true }
    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    private func write(fading: Bool) {
        var look = settingsLook(size, line, weight, color, lines: 1)
        look[.kern] = size * kern
        let style = (look[.paragraphStyle] as! NSParagraphStyle).mutableCopy() as! NSMutableParagraphStyle
        style.alignment = .center
        look[.paragraphStyle] = style
        let words = NSAttributedString(string: text, attributes: look), box = NSRect(x: 0, y: 12, width: bounds.width, height: line), far: CGFloat = 4000
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        sharp.contents = SetupArt.image(bounds.size) { words.draw(in: box) }
        // Its own blurred shadow, from words drawn off the picture.
        soft.contents = SetupArt.image(bounds.size) { [color] in
            let shadow = NSShadow()
            shadow.shadowColor = color
            shadow.shadowBlurRadius = 18
            shadow.shadowOffset = NSSize(width: far * 2, height: 0)
            shadow.set()
            words.draw(in: box.offsetBy(dx: -far, dy: 0))
        }
        CATransaction.commit()
        guard fading, window != nil else { return }
        let fade = CATransition()
        fade.type = .fade
        fade.duration = 0.2
        sharp.add(fade, forKey: "words")
    }
    override func isAccessibilityElement() -> Bool { !text.isEmpty }
    override func accessibilityRole() -> NSAccessibility.Role? { .staticText }
    override func accessibilityValue() -> Any? { text }
}

/// Words that act: Back, Skip intro.
final class SetupLink: PressView {
    private let title: String, chevron: Bool, action: () -> Void
    /// Where it is on its way to, as it fades.
    var isShown = false
    private static let font = NSFont.systemFont(ofSize: 14, weight: SetupArt.label)

    init(_ title: String, chevron: Bool = false, action: @escaping () -> Void) {
        (self.title, self.chevron, self.action) = (title, chevron, action)
        super.init(frame: NSRect(x: 0, y: 0, width: Draw.width(title, Self.font) + 24 + (chevron ? 15 : 0), height: 44))
        wantsLayer = true
    }
    required init?(coder: NSCoder) { fatalError() }
    override var ringCorner: CGFloat { 10 }
    override func draw(_ dirtyRect: NSRect) {
        let color = hovered || pressed ? SetupArt.ink : SetupArt.quiet
        if chevron { SetupArt.stroke(SetupArt.back, 2.1, color, in: NSRect(x: 6, y: 13, width: 18, height: 18)) }
        Draw.text(title, Self.font, color, in: NSRect(x: chevron ? 27 : 12, y: 0, width: bounds.width, height: bounds.height))
    }
    override func press() { action() }
    override func accessibilityRole() -> NSAccessibility.Role? { .button }
    override func accessibilityLabel() -> String? { title }
}

/// Something to choose: grey, and white with a line of ink round it once it is. Its picture gives under a press.
class SetupCard: PressView {
    let body = CALayer(), content = CALayer()
    private let corner: CGFloat, name: String, action: () -> Void
    private let line: CGFloat
    var isOn = false { didSet { if isOn != oldValue { look(animated: window != nil) } } }

    init(_ name: String, frame: NSRect, corner: CGFloat, line: CGFloat = 2, action: @escaping () -> Void) {
        (self.name, self.corner, self.line, self.action) = (name, corner, line, action)
        super.init(frame: frame)
        wantsLayer = true
        layer?.masksToBounds = false
        body.frame = bounds
        body.cornerRadius = corner
        body.cornerCurve = .continuous
        content.frame = bounds
        body.addSublayer(content)
        layer?.addSublayer(body)
    }
    required init?(coder: NSCoder) { fatalError() }
    override var ringCorner: CGFloat { corner }
    override var wantsUpdateLayer: Bool { true }
    override func updateLayer() {}

    func fill(_ draw: @escaping () -> Void) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        content.contents = SetupArt.image(bounds.size, draw)
        CATransaction.commit()
    }

    override func answered() { look(animated: true) }
    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        look(animated: false)
    }
    func look(animated: Bool) {
        SetupMove.run(pressed ? 0.1 : 0.2, animated: animated) {
            body.backgroundColor = (isOn || hovered ? .white : NSColor(hex: "#F4F5F7")).cgColor
            body.borderColor = (isOn ? SetupArt.ink : SetupArt.shade(0.05)).cgColor
            body.borderWidth = isOn ? line : 1
            if !ReduceMotion.isOn { body.transform = CATransform3DMakeScale(pressed ? 0.98 : 1, pressed ? 0.98 : 1, 1) }
            changes()
        }
    }
    /// What else changes with it.
    func changes() {}

    override func press() { action() }
    override func accessibilityLabel() -> String? { name }
    override func accessibilityRole() -> NSAccessibility.Role? { .checkBox }
    override func accessibilityValue() -> Any? { isOn ? 1 : 0 }
}

/// A change that eases to its end, from wherever it stands.
@MainActor
enum SetupMove {
    static func run(_ time: Double, animated: Bool = true, _ change: () -> Void) {
        CATransaction.begin()
        CATransaction.setDisableActions(!animated)
        CATransaction.setAnimationDuration(time)
        CATransaction.setAnimationTimingFunction(CAMediaTimingFunction(controlPoints: 0.2, 0.7, 0.2, 1))
        change()
        CATransaction.commit()
    }
}

/// A round tick in a card's corner.
@MainActor
final class SetupTick {
    let layer = CALayer()
    private let full: CALayer

    /// `empty` shows its circle while it is off.
    init(_ frame: CGRect, empty: Bool) {
        let all = CGRect(origin: .zero, size: frame.size), side = frame.width
        full = SetupArt.layer(all) {
            Draw.box(all, corner: side / 2, SetupArt.ink)
            SetupArt.stroke(SetupArt.check, 3, .white, in: all.middle(side * 0.58))
        }
        layer.frame = frame
        if empty {
            layer.cornerRadius = side / 2
            layer.borderWidth = 1.5
            layer.borderColor = SetupArt.shade(0.22).cgColor
        }
        layer.addSublayer(full)
    }
    var isOn = false {
        didSet {
            full.opacity = isOn ? 1 : 0
            let k = isOn || ReduceMotion.isOn ? 1 : 0.6
            full.transform = CATransform3DMakeScale(k, k, 1)
        }
    }
}

/// "What should come over?": a picture that greys out, a name, how much of it, and a tick. Where there is more than one thing
/// to pick from, how much of it opens the list.
final class SetupPartCard: SetupCard {
    private let kind: ImportCard.Kind
    private let art = CALayer(), greyArt = CALayer()
    private let tick = SetupTick(CGRect(x: 194, y: 16, width: 26, height: 26), empty: true)
    private var detail = ""
    let list: SetupMenuButton

    init(_ kind: ImportCard.Kind, name: String, middle: CGFloat, top: CGFloat = 364, height: CGFloat = 176, open: @escaping () -> Void = {}, action: @escaping () -> Void) {
        self.kind = kind
        list = SetupMenuButton("Choose \(name.lowercased())", action: open)
        super.init(name, frame: NSRect(x: middle - 118, y: top, width: 236, height: height), corner: 22, action: action)
        list.setFrameOrigin(NSPoint(x: 12, y: height - 44))
        list.isHidden = true
        addSubview(list)
        let all = CGRect(x: 0, y: 0, width: 110, height: 66)
        let picture = SetupArt.image(all.size) {
            let at = NSRect(x: 4, y: 5, width: 100, height: 56)
            switch kind {
            case .spaces: SetupArt.spaces(in: at)
            case .passwords: SetupArt.passwords(in: at.offsetBy(dx: 0, dy: -1))
            case .extensions: SetupArt.extensions(in: at)
            }
        }
        (art.contents, greyArt.contents) = (picture, SetupArt.grey(picture))
        for l in [greyArt, art] {
            l.frame = all.offsetBy(dx: 16, dy: 16)
            body.addSublayer(l)
        }
        body.addSublayer(tick.layer)
    }
    required init?(coder: NSCoder) { fatalError() }

    /// `words` are those of its list.
    func show(_ card: ImportCard, words: String? = nil) {
        list.isHidden = words == nil
        if let words { list.words = words }
        let line = words == nil ? card.detail : "", foot = bounds.height
        if detail != line || content.contents == nil {
            detail = line
            fill {
                Draw.text(card.title, .systemFont(ofSize: 16, weight: SetupArt.strong), SetupArt.ink, in: NSRect(x: 20, y: foot - 62, width: 200, height: 22))
                Draw.text(line, .systemFont(ofSize: 14), SetupArt.quiet, in: NSRect(x: 20, y: foot - 40, width: 200, height: 20))
            }
        }
        isOn = card.isOn
    }
    override func changes() {
        art.opacity = isOn ? 1 : 0
        greyArt.opacity = isOn ? 0 : 0.45
        tick.isOn = isOn
    }
    override func accessibilityLabel() -> String? { [super.accessibilityLabel() ?? "", list.isHidden ? detail : list.words].joined(separator: ", ") }
    // A press on the list is not one on the card.
    override func accessibilityChildren() -> [Any]? { list.isHidden ? [] : [list] }
}

/// "All 4" with a chevron, which opens a list.
final class SetupMenuButton: PressView {
    private let name: String, action: () -> Void
    private static let font = NSFont.systemFont(ofSize: 14, weight: SetupArt.label)
    var isOpen = false { didSet { if isOpen != oldValue { needsDisplay = true } } }
    var words = "" {
        didSet {
            guard words != oldValue else { return }
            setFrameSize(NSSize(width: Draw.width(words, Self.font) + 34, height: 28))
            needsDisplay = true
        }
    }

    init(_ name: String, action: @escaping () -> Void) {
        (self.name, self.action) = (name, action)
        super.init(frame: NSRect(x: 0, y: 0, width: 60, height: 28))
        wantsLayer = true
    }
    required init?(coder: NSCoder) { fatalError() }
    override var ringCorner: CGFloat { 8 }
    override func draw(_ dirtyRect: NSRect) {
        let lit = hovered || pressed || isOpen, color = lit ? SetupArt.ink : SetupArt.quiet
        if lit { Draw.box(bounds, corner: 8, SetupArt.shade(0.07)) }
        Draw.text(words, Self.font, color, in: NSRect(x: 8, y: 0, width: bounds.width - 28, height: 28))
        SetupArt.stroke("m7 10 5 5 5-5", 2.2, color, in: NSRect(x: bounds.width - 21, y: 7, width: 15, height: 15))
    }
    override func press() { action() }
    override func accessibilityRole() -> NSAccessibility.Role? { .popUpButton }
    override func accessibilityLabel() -> String? { name }
    override func accessibilityValue() -> Any? { words }
}

/// The browser's extensions, a chip each, in rows in the middle. More than two rows of them scroll.
final class SetupChips: NSView {
    private final class Chip: SetupCard {
        static let font = NSFont.systemFont(ofSize: 14, weight: SetupArt.label)
        private let mark: CALayer
        init(_ name: String, action: @escaping () -> Void) {
            let width = min(220, 38 + Draw.width(name, Self.font) + 17)
            mark = SetupArt.layer(CGRect(x: 14, y: 14, width: 16, height: 16)) { SetupArt.stroke(SetupArt.check, 2.6, SetupArt.ink, in: NSRect(x: 0, y: 0, width: 16, height: 16)) }
            super.init(name, frame: NSRect(x: 0, y: 0, width: width, height: 44), corner: 14, line: 1.5, action: action)
            body.addSublayer(mark)
            fill { Draw.text(name, Self.font, SetupArt.ink, in: NSRect(x: 38, y: 0, width: width - 50, height: 44)) }
        }
        required init?(coder: NSCoder) { fatalError() }
        override func changes() { mark.opacity = isOn ? 1 : 0.2 }
    }
    private let scroll = NSScrollView(), document = FlippedView()
    private let chips: [Chip]

    init(_ names: [String], toggle: @escaping (Int) -> Void) {
        chips = names.enumerated().map { i, name in Chip(name) { toggle(i) } }
        super.init(frame: NSRect(x: 340, y: 572, width: 600, height: 108))
        scroll.drawsBackground = false
        scroll.hasVerticalScroller = true
        scroll.scrollerStyle = .overlay
        scroll.autohidesScrollers = true
        scroll.verticalScrollElasticity = .none
        scroll.automaticallyAdjustsContentInsets = false
        scroll.frame = bounds
        scroll.documentView = document
        addSubview(scroll)
        var rows: [[Chip]] = [[]], width: CGFloat = 0
        for chip in chips {
            if !rows[rows.count - 1].isEmpty, width + chip.frame.width > bounds.width - 16 {
                rows.append([])
                width = 0
            }
            rows[rows.count - 1].append(chip)
            width += chip.frame.width + 8
            document.addSubview(chip)
        }
        for (i, row) in rows.enumerated() {
            var x = ((bounds.width - row.reduce(-8) { $0 + $1.frame.width + 8 }) / 2).rounded()
            for chip in row {
                chip.setFrameOrigin(NSPoint(x: x, y: 4 + CGFloat(i) * 52))
                x += chip.frame.width + 8
            }
        }
        document.frame = NSRect(x: 0, y: 0, width: bounds.width, height: max(bounds.height, CGFloat(rows.count) * 52))
    }
    required init?(coder: NSCoder) { fatalError() }
    override var isFlipped: Bool { true }
    func show(_ on: [Bool]) { for (chip, on) in zip(chips, on) { chip.isOn = on } }
}

/// A favorite to pin.
final class SetupPinCard: SetupCard {
    private let tick = SetupTick(CGRect(x: 132, y: 12, width: 24, height: 24), empty: false)

    init(_ pin: StarterFavorite, index i: Int, action: @escaping () -> Void) {
        super.init(pin.name, frame: NSRect(x: 280 + CGFloat(i % 4) * 184, y: 266 + CGFloat(i / 4) * 152, width: 168, height: 136), corner: 22, action: action)
        body.addSublayer(tick.layer)
        fill {
            SetupArt.put(SetupArt.site(pin.logo), in: NSRect(x: 58, y: 27, width: 52, height: 44))
            Draw.text(pin.name, .systemFont(ofSize: 15, weight: SetupArt.label), SetupArt.ink, in: NSRect(x: 8, y: 86, width: 152, height: 20), alignment: .center)
        }
    }
    required init?(coder: NSCoder) { fatalError() }
    override func changes() { tick.isOn = isOn }
}

/// Above the page, or in the sidebar.
final class SetupOption: SetupCard {
    init(_ name: String, x: CGFloat, action: @escaping () -> Void) {
        super.init(name, frame: NSRect(x: x, y: 0, width: 176, height: 44), corner: 12, action: action)
        fill { Draw.text(name, .systemFont(ofSize: 15, weight: .semibold), SetupArt.ink, in: NSRect(x: 0, y: 0, width: 176, height: 44), alignment: .center) }
    }
    required init?(coder: NSCoder) { fatalError() }
    override func accessibilityRole() -> NSAccessibility.Role? { .radioButton }
}

/// The eight colours, with a ring that glides to the picked one.
final class SetupColors: NSView {
    private final class Swatch: PressView {
        private let spot = CALayer(), color: SpaceColor, action: () -> Void
        var isOn = false
        init(_ color: SpaceColor, x: CGFloat, action: @escaping () -> Void) {
            (self.color, self.action) = (color, action)
            super.init(frame: NSRect(x: x, y: 0, width: 44, height: 44))
            wantsLayer = true
            spot.frame = bounds.insetBy(dx: 6, dy: 6)
            spot.cornerRadius = 16
            spot.backgroundColor = NSColor(hex: color.hex).cgColor
            layer?.addSublayer(spot)
        }
        required init?(coder: NSCoder) { fatalError() }
        override var ringCorner: CGFloat { 22 }
        override var wantsUpdateLayer: Bool { true }
        override func updateLayer() {}
        override func answered() {
            let k = ReduceMotion.isOn ? 1 : pressed ? 0.92 : hovered ? 1.08 : 1
            SetupMove.run(0.2) { spot.transform = CATransform3DMakeScale(k, k, 1) }
        }
        override func press() { action() }
        override func accessibilityRole() -> NSAccessibility.Role? { .radioButton }
        override func accessibilityLabel() -> String? { color.name }
        override func accessibilityValue() -> Any? { isOn ? 1 : 0 }
    }
    private let ring = CALayer()
    private let swatches: [Swatch]

    init(_ choose: @escaping (SpaceColor) -> Void) {
        swatches = SpaceColor.allCases.enumerated().map { i, color in Swatch(color, x: 4 + CGFloat(i) * 52) { choose(color) } }
        super.init(frame: NSRect(x: 432, y: 624, width: 416, height: 44))
        wantsLayer = true
        ring.frame = CGRect(x: 4, y: 0, width: 44, height: 44)
        ring.cornerRadius = 22
        ring.borderWidth = 2
        ring.borderColor = SetupArt.ink.cgColor
        layer?.addSublayer(ring)
        swatches.forEach(addSubview)
        setAccessibilityElement(true)
        setAccessibilityRole(.radioGroup)
        setAccessibilityLabel("Color")
    }
    required init?(coder: NSCoder) { fatalError() }
    override var isFlipped: Bool { true }

    func show(_ color: SpaceColor?) {
        let at = color.flatMap(SpaceColor.allCases.firstIndex)
        SetupMove.run(0.32, animated: window != nil && !ReduceMotion.isOn) {
            ring.opacity = at == nil ? 0 : 1
            if let at { ring.position.x = 26 + CGFloat(at) * 52 }
        }
        for (i, swatch) in swatches.enumerated() { swatch.isOn = i == at }
    }
}

/// A browser to pick: its name, and room for its logo, which the stage moves.
final class SetupBrowser: PressView {
    private let name: String, action: () -> Void, hover: (SetupStage.Hover) -> Void, index: Int

    init(_ name: String, index: Int, at place: SetupBrowsers.Place, step: Double, hover: @escaping (SetupStage.Hover) -> Void, action: @escaping () -> Void) {
        (self.name, self.index, self.hover, self.action) = (name, index, hover, action)
        let k = place.scale, width = min(164, step - 8)
        super.init(frame: NSRect(x: place.x - width / 2, y: place.y - 66 * k, width: width, height: 66 * k + 66 * k + 32))
        wantsLayer = true
    }
    required init?(coder: NSCoder) { fatalError() }
    override var ringCorner: CGFloat { 26 }
    override func draw(_ dirtyRect: NSRect) {
        Draw.text(name, .systemFont(ofSize: 16, weight: SetupArt.label), SetupArt.ink, in: NSRect(x: 0, y: bounds.height - 32, width: bounds.width, height: 20), alignment: .center)
    }
    override func answered() { hover(pressed ? .down(index) : hovered ? .over(index) : .none) }
    override func press() { action() }
    override func accessibilityRole() -> NSAccessibility.Role? { .button }
    override func accessibilityLabel() -> String? { name }
}
