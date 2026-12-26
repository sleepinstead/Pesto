import AppKit
import PestoCore

/// One of "Set up Pesto": a picture of what it does, its name and a switch. Turning it moves the picture and the switch, never
/// the card.
final class SetupChoice: NSView {
    static let size = NSSize(width: 232, height: 304)
    private let scene: SetupScene
    private let toggle: SettingsSwitch
    private let words = CALayer()
    private let name: String, detail: String
    private var said: String?

    init(_ name: String, _ detail: String, scene: SetupScene, middle: CGFloat, set: @escaping (Bool) -> Void) {
        (self.name, self.detail, self.scene) = (name, detail, scene)
        toggle = SettingsSwitch(label: name, scale: 1.25)
        super.init(frame: NSRect(x: middle - 116, y: 278, width: Self.size.width, height: Self.size.height))
        wantsLayer = true
        let card = SetupArt.box(bounds, corner: 26, NSColor(hex: "#F6F7F8"))
        card.masksToBounds = true
        card.borderWidth = 1
        card.borderColor = SetupArt.shade(0.05).cgColor
        card.addSublayer(scene.layer)
        words.frame = CGRect(x: 0, y: 218, width: 232, height: 60)
        card.addSublayer(words)
        layer?.addSublayer(card)
        addSubview(toggle)
        toggle.setFrameOrigin(NSPoint(x: 212 - toggle.frame.width, y: 231 - toggle.frame.height / 2))
        toggle.changed = set
    }
    required init?(coder: NSCoder) { fatalError() }
    override var isFlipped: Bool { true }

    /// `error` in place of what it does.
    func show(_ on: Bool, error: String? = nil) {
        toggle.isOn = on
        scene.show(on, animated: window != nil)
        let line = error ?? detail
        guard line != said else { return }
        said = line
        words.contents = SetupArt.image(words.bounds.size) { [name] in
            Draw.text(name, .systemFont(ofSize: 16, weight: SetupArt.strong), SetupArt.ink, in: NSRect(x: 20, y: 0, width: 140, height: 26))
            Draw.text(line, .systemFont(ofSize: 14), error == nil ? SetupArt.quiet : NSColor(hex: "#C5303C"), in: NSRect(x: 20, y: 32, width: 196, height: 20))
        }
        toggle.toolTip = error
    }
    func enter() { scene.enter() }
}

/// The picture on a card, off or on.
@MainActor
class SetupScene {
    static let size = CGSize(width: 232, height: 196)
    let layer = CALayer()
    private let ground: NSColor
    private var isOn: Bool?

    init(_ ground: String) {
        self.ground = NSColor(hex: ground)
        layer.frame = CGRect(origin: .zero, size: Self.size)
        layer.masksToBounds = true
    }
    func show(_ on: Bool, animated: Bool) {
        guard on != isOn else { return }
        isOn = on
        let still = ReduceMotion.isOn
        SetupMove.run(0.42, animated: animated && !still) {
            layer.backgroundColor = (on ? ground : NSColor(hex: "#ECEEF1")).cgColor
            pose(on)
        }
    }
    func pose(_ on: Bool) {}
    /// Its page came up.
    func enter() {}

    /// A sheet of paper with a shadow, whose own content is cut at its edge.
    static func sheet(_ frame: CGRect) -> (sheet: CALayer, inside: CALayer) {
        let sheet = SetupArt.box(frame, corner: 13, .white), inside = SetupArt.box(CGRect(origin: .zero, size: frame.size), corner: 13, nil)
        sheet.shadowColor = SetupArt.ink.cgColor
        sheet.shadowOpacity = 0.1
        sheet.shadowRadius = 10
        sheet.shadowOffset = CGSize(width: 0, height: 8)
        sheet.borderWidth = 1
        sheet.borderColor = SetupArt.shade(0.08).cgColor
        inside.masksToBounds = true
        sheet.addSublayer(inside)
        return (sheet, inside)
    }
    static func lights() -> CALayer {
        SetupArt.layer(CGRect(x: 10, y: 9, width: 26, height: 6)) {
            for (i, color) in ["#FF5F57", "#FEBC2E", "#28C840"].enumerated() { Draw.box(NSRect(x: CGFloat(i) * 10, y: 0, width: 6, height: 6), corner: 3, NSColor(hex: color)) }
        }
    }
    static func lines(_ widths: [CGFloat], at: CGPoint) -> CALayer {
        SetupArt.layer(CGRect(x: at.x, y: at.y, width: widths.max() ?? 0, height: 8 + 15 * CGFloat(widths.count - 1))) {
            for (i, width) in widths.enumerated() {
                Draw.box(NSRect(x: 0, y: i == 0 ? 0 : 2 + 15 * CGFloat(i), width: width, height: i == 0 ? 8 : 6), corner: i == 0 ? 4 : 3, i == 0 ? SetupArt.ink : NSColor(hex: "#D3D6DC"))
            }
        }
    }
}

/// A link in a message leads to Pesto.
final class SetupLinksScene: SetupScene {
    private let wire = CAShapeLayer(), logo = CALayer(), greyLogo = CALayer()

    init() {
        super.init("#DCEBFE")
        let bubble = SetupArt.layer(CGRect(x: 0, y: 6, width: 190, height: 104)) {
            let shadow = NSShadow()
            shadow.shadowColor = SetupArt.shade(0.14)
            shadow.shadowBlurRadius = 24
            shadow.shadowOffset = NSSize(width: 0, height: -14)
            NSGraphicsContext.saveGraphicsState()
            shadow.set()
            let r = NSRect(x: 20, y: 20, width: 148, height: 62), path = NSBezierPath()
            path.appendArc(withCenter: NSPoint(x: r.minX + 16, y: r.minY + 16), radius: 16, startAngle: 180, endAngle: 270)
            path.appendArc(withCenter: NSPoint(x: r.maxX - 16, y: r.minY + 16), radius: 16, startAngle: 270, endAngle: 0)
            path.appendArc(withCenter: NSPoint(x: r.maxX - 16, y: r.maxY - 16), radius: 16, startAngle: 0, endAngle: 90)
            path.appendArc(withCenter: NSPoint(x: r.minX + 5, y: r.maxY - 5), radius: 5, startAngle: 90, endAngle: 180)
            path.close()
            NSColor.white.setFill()
            path.fill()
            NSGraphicsContext.restoreGraphicsState()
            let font = NSFont.systemFont(ofSize: 12)
            Draw.text("Try this one tonight", font, SetupArt.ink, in: NSRect(x: 34, y: 32, width: 130, height: 18))
            let link = NSAttributedString(string: "recipes.example.com", attributes: [.font: font, .foregroundColor: NSColor(hex: "#1B63C6"), .underlineStyle: NSUnderlineStyle.single.rawValue])
            link.draw(at: NSPoint(x: 34, y: 51))
        }
        wire.frame = CGRect(origin: .zero, size: Self.size)
        wire.path = SVGPath.path("M94 96c0 34 14 44 42 44")
        wire.strokeColor = SetupArt.ink.cgColor
        wire.fillColor = nil
        wire.lineWidth = 2.5
        wire.lineCap = .round
        let at = CGRect(x: 142, y: 104, width: 72, height: 72), picture = SetupArt.image(at.size) { SetupArt.put(BrandMark.ravioli, in: NSRect(x: 0, y: 0, width: 72, height: 72)) }
        (logo.contents, greyLogo.contents) = (picture, SetupArt.grey(picture))
        [logo, greyLogo].forEach { $0.frame = at }
        [bubble, wire, greyLogo, logo].forEach(layer.addSublayer)
    }
    override func pose(_ on: Bool) {
        wire.strokeEnd = on ? 1 : 0
        wire.opacity = on ? 1 : 0
        for l in [logo, greyLogo] { l.transform = CATransform3DMakeScale(on ? 1 : 0.86, on ? 1 : 0.86, 1) }
        logo.opacity = on ? 1 : 0
        greyLogo.opacity = on ? 0 : 0.45
    }
}

/// The Mac starts, and Pesto is there.
final class SetupLoginScene: SetupScene {
    private let screen = CALayer(), window = CALayer(), picture = SetupPicture()

    init(_ favorites: [SetupPicture.Favorite]) {
        super.init("#FFF0C9")
        let case_ = SetupArt.box(CGRect(x: 20, y: 24, width: 192, height: 126), corner: 14, NSColor(hex: "#26282D"))
        screen.frame = CGRect(x: 5, y: 5, width: 182, height: 116)
        screen.cornerRadius = 9
        screen.cornerCurve = .continuous
        screen.masksToBounds = true
        window.frame = CGRect(x: 13, y: 9, width: 156, height: 97.5)
        picture.stand(width: 156, favorites: favorites)
        window.addSublayer(picture.layer)
        screen.addSublayer(window)
        case_.addSublayer(screen)
        let base = SetupArt.box(CGRect(x: 4, y: 150, width: 224, height: 11), corner: 8, NSColor(hex: "#B4B8C0"))
        base.maskedCorners = [.layerMinXMaxYCorner, .layerMaxXMaxYCorner]
        let notch = SetupArt.box(CGRect(x: 94, y: 0, width: 36, height: 4), corner: 4, NSColor(hex: "#8E939D"))
        notch.maskedCorners = base.maskedCorners
        base.addSublayer(notch)
        [case_, base].forEach(layer.addSublayer)
    }
    override func pose(_ on: Bool) {
        screen.backgroundColor = NSColor(hex: on ? "#A9CCF7" : "#4A4D55").cgColor
        window.transform = CATransform3DMakeTranslation(0, on ? 0 : 118, 0)
    }
}

/// The ad goes, and the page moves up.
final class SetupAdsScene: SetupScene {
    private let ad: CALayer, text = SetupScene.lines([96, 140, 128, 136, 88, 140, 120, 60], at: CGPoint(x: 12, y: 82))

    init() {
        ad = SetupArt.layer(CGRect(x: 12, y: 28, width: 140, height: 42)) {
            Draw.box(NSRect(x: 0, y: 0, width: 140, height: 42), corner: 8, SetupArt.yellow)
            Draw.text("Ad: 50% off today", .systemFont(ofSize: 12, weight: .bold), SetupArt.ink, in: NSRect(x: 0, y: 0, width: 140, height: 42), alignment: .center)
        }
        super.init("#FFE2DB")
        let (sheet, inside) = Self.sheet(CGRect(x: 34, y: 24, width: 164, height: 150))
        [Self.lights(), ad, text].forEach(inside.addSublayer)
        layer.addSublayer(sheet)
    }
    override func pose(_ on: Bool) {
        ad.opacity = on ? 0 : 1
        ad.transform = CATransform3DMakeScale(on ? 0.92 : 1, on ? 0.92 : 1, 1)
        text.transform = CATransform3DMakeTranslation(0, on ? -52 : 0, 0)
    }
}

/// The eyes round the page shut.
final class SetupTrackersScene: SetupScene {
    private var lids: [CALayer] = [], pupils: [CALayer] = []

    init() {
        super.init("#E7E0FF")
        let (sheet, inside) = Self.sheet(CGRect(x: 58, y: 46, width: 116, height: 104))
        [Self.lights(), Self.lines([60, 88, 76, 84, 50], at: CGPoint(x: 14, y: 30))].forEach(inside.addSublayer)
        layer.addSublayer(sheet)
        for (x, y, side) in [(22.0, 22.0, 50.0), (166, 56, 44), (40, 126, 42)] {
            let eye = SetupArt.box(CGRect(x: x, y: y, width: side, height: side), corner: side / 2, .white)
            eye.cornerCurve = .circular
            eye.masksToBounds = true
            let pupil = SetupArt.box(CGRect(x: side * 0.3, y: side * 0.3, width: side * 0.4, height: side * 0.4), corner: side * 0.2, SetupArt.ink)
            pupil.cornerCurve = .circular
            let lid = SetupArt.box(CGRect(x: 0, y: 0, width: side, height: side), corner: 0, SetupArt.ink)
            lid.addSublayer(SetupArt.box(CGRect(x: side * 0.2, y: side * 0.62, width: side * 0.6, height: 3), corner: 1.5, .white))
            let ring = SetupArt.box(CGRect(x: 0, y: 0, width: side, height: side), corner: side / 2, nil)
            ring.cornerCurve = .circular
            ring.borderWidth = 3
            ring.borderColor = SetupArt.ink.cgColor
            [pupil, lid, ring].forEach(eye.addSublayer)
            layer.addSublayer(eye)
            lids.append(lid)
            pupils.append(pupil)
        }
    }
    override func pose(_ on: Bool) {
        for lid in lids { lid.transform = CATransform3DMakeTranslation(0, on ? 0 : -lid.bounds.height * 1.02, 0) }
    }
    /// They look about, twice.
    override func enter() {
        guard !ReduceMotion.isOn else { return }
        for pupil in pupils {
            let look = CAKeyframeAnimation(keyPath: "transform.translation.x")
            look.values = [0, 0, -5, -5, 5, 5, 0]
            look.keyTimes = [0, 0.2, 0.3, 0.5, 0.6, 0.85, 1]
            look.timingFunctions = Array(repeating: CAMediaTimingFunction(name: .easeInEaseOut), count: 6)
            look.duration = 4
            look.repeatCount = 2
            look.beginTime = CACurrentMediaTime() + 1.2
            pupil.add(look, forKey: "look")
        }
    }
}
