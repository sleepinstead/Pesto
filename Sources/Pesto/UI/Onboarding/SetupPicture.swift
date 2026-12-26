import AppKit
import PestoCore

/// Pesto's own window, 1040 × 650 pt, in layers that move by themselves: its sidebar folds, its address goes from the toolbar
/// into the sidebar, its favorites come and go and its frame takes a colour.
@MainActor
final class SetupPicture {
    static let size = CGSize(width: 1040, height: 650)
    let layer = CALayer()

    /// A favorite in its sidebar.
    struct Favorite: Equatable {
        let host: String
        let icon: NSImage?
        static func == (a: Favorite, b: Favorite) -> Bool { a.host == b.host && a.icon === b.icon }
    }

    private let wide = CALayer(), near = CALayer(), edge = CALayer(), frame = CALayer()
    private let sidebar = CALayer(), page = CALayer(), clip = CALayer()
    private let loupe: CALayer, arrows: CALayer, address: CALayer, rows: CALayer, toolbar: CALayer, article: CALayer
    /// The toolbar's right end stays at the page's edge as the sidebar folds.
    private let toolbarEnd: CALayer
    private let toolbarLine = CALayer()
    private let favorites = CALayer()
    private var shown: [(favorite: Favorite, layer: CALayer)] = []
    /// It is shown up to 1.23 times its size.
    private static let scale: CGFloat = 2.5

    init() {
        func art(_ x: CGFloat, _ y: CGFloat, _ width: CGFloat, _ height: CGFloat, _ draw: @escaping (NSRect) -> Void) -> CALayer {
            SetupArt.layer(CGRect(x: x, y: y, width: width, height: height), scale: Self.scale) { draw(NSRect(x: 0, y: 0, width: width, height: height)) }
        }
        loupe = art(225, 15, 17, 17) { Self.icon(.loupe, in: $0) }
        arrows = art(175, 15, 69, 17) { r in
            for (i, glyph) in [Glyph.back, .forward, .reload].enumerated() { Self.icon(glyph, in: NSRect(x: CGFloat(i) * 26, y: 0, width: 17, height: 17)) }
        }
        address = art(8, 48, 240, 32) { r in
            Draw.box(r, corner: 10, SetupArt.shade(0.065))
            Draw.text(Self.site, .systemFont(ofSize: 13.5, weight: SetupArt.label), SetupArt.ink, in: r.insetBy(dx: 11, dy: 0))
        }
        rows = art(8, 0, 240, 34 + 36 * 7) { _ in Self.drawRows() }
        toolbar = art(0, 0, 460, 44) { _ in Self.drawToolbar() }
        toolbarEnd = art(0, 0, 140, 44) { _ in Self.drawToolbarEnd() }
        article = art(0, 0, 772, 598) { _ in Self.drawArticle() }

        let all = CGRect(origin: .zero, size: Self.size)
        layer.bounds = all
        for (shadow, radius, drop, alpha) in [(wide, 45.0, 34.0, 0.20), (near, 9, 6, 0.08)] {
            shadow.frame = all
            shadow.shadowColor = SetupArt.ink.cgColor
            shadow.shadowRadius = radius
            shadow.shadowOffset = CGSize(width: 0, height: drop)
            shadow.shadowOpacity = Float(alpha)
            layer.addSublayer(shadow)
        }
        edge.frame = all.insetBy(dx: -1, dy: -1)
        edge.backgroundColor = SetupArt.shade(0.13).cgColor
        frame.frame = all
        frame.masksToBounds = true
        for l in [edge, frame] {
            l.cornerCurve = .continuous
            layer.addSublayer(l)
        }

        sidebar.frame = CGRect(x: 0, y: 0, width: 256, height: 650)
        sidebar.addSublayer(art(18, 15, 86, 17) { _ in
            for (i, color) in ["#FF5F57", "#FEBC2E", "#28C840"].enumerated() { Draw.box(NSRect(x: CGFloat(i) * 20, y: 3, width: 12, height: 12), corner: 6, NSColor(hex: color)) }
            Self.icon(.sidebar, in: NSRect(x: 68, y: 0, width: 17, height: 17))
        })
        sidebar.addSublayer(art(16, 619, 224, 17) { r in
            for (x, glyph) in [(0, Glyph.plus), (103.5, .home), (207, .download)] { Self.icon(glyph, in: NSRect(x: x, y: 0, width: 17, height: 17)) }
        })
        [loupe, arrows, address, favorites, rows].forEach(sidebar.addSublayer)
        // The page's own hairline stays outside its rounding.
        page.backgroundColor = SetupArt.shade(0.07).cgColor
        page.cornerRadius = 12
        clip.backgroundColor = NSColor.white.cgColor
        clip.cornerRadius = 11
        clip.masksToBounds = true
        for l in [page, clip] { l.cornerCurve = .continuous }
        toolbarLine.backgroundColor = SetupArt.shade(0.08).cgColor
        [article, toolbarLine, toolbar, toolbarEnd].forEach(clip.addSublayer)
        [sidebar, page, clip].forEach(frame.addSublayer)
    }

    // MARK: As it stands now

    func place(_ motion: SetupMotion) {
        func v(_ key: SetupValue) -> CGFloat { motion.value(.window, key) }
        let scale = v(.scale) * v(.grown), folded = v(.folded), side = v(.side), radius = v(.radius)
        layer.opacity = Float(motion.alpha(.window))
        layer.isHidden = !motion.isSeen(.window)
        guard !layer.isHidden else { return }
        layer.position = CGPoint(x: v(.x), y: v(.y))
        layer.transform = CATransform3DMakeScale(scale, scale, 1)
        if frame.cornerRadius != radius || wide.shadowPath == nil {
            let outline = CGPath(roundedRect: CGRect(origin: .zero, size: Self.size), cornerWidth: radius, cornerHeight: radius, transform: nil)
            (frame.cornerRadius, edge.cornerRadius) = (radius, radius + 1)
            (wide.shadowPath, near.shadowPath) = (outline, outline)
        }
        sidebar.position = CGPoint(x: 128 - 262 * folded, y: 325)
        let left = 256 - 250 * folded, body = CGRect(x: left, y: 6, width: Self.size.width - left - 6, height: 638)
        page.frame = body.insetBy(dx: -1, dy: -1)
        clip.frame = body
        article.frame.origin = CGPoint(x: 122 * folded, y: 40 - 44 * side)
        toolbar.frame.origin.y = -45 * side
        toolbarEnd.frame.origin = CGPoint(x: body.width - 140, y: -45 * side)
        toolbarLine.frame = CGRect(x: 0, y: 43 - 45 * side, width: body.width, height: 1)
        func part(_ x: CGFloat) -> Float { Float(min(1, max(0, x))) }
        address.opacity = part(2.6 * side - 1.6)
        address.frame.origin.y = 40 + 8 * side
        loupe.opacity = part(1 - 2 * side)
        arrows.opacity = part(2 * side - 1)
        favorites.frame.origin.y = v(.favorites)
        rows.frame.origin.y = v(.tabs)
    }

    /// Fades to it, as the page's own does.
    func tint(_ color: NSColor, animated: Bool) {
        CATransaction.begin()
        CATransaction.setDisableActions(!animated)
        CATransaction.setAnimationDuration(0.35)
        frame.backgroundColor = color.cgColor
        CATransaction.commit()
    }

    /// Those that stay glide to their place, the others fade.
    func show(_ new: [Favorite], animated: Bool) {
        guard new != shown.map(\.favorite) else { return }
        CATransaction.begin()
        CATransaction.setDisableActions(!animated)
        CATransaction.setAnimationDuration(0.35)
        CATransaction.setAnimationTimingFunction(CAMediaTimingFunction(controlPoints: 0.2, 0.8, 0.2, 1))
        for old in shown where !new.contains(old.favorite) {
            old.layer.opacity = 0
            DispatchQueue.main.asyncAfter(deadline: .now() + (animated ? 0.35 : 0)) { old.layer.removeFromSuperlayer() }
        }
        shown = new.enumerated().map { i, favorite in
            let spot = CGRect(x: 8 + CGFloat(i % 4) * 61.5, y: CGFloat(i / 4) * 54, width: 54, height: 46)
            if let known = shown.first(where: { $0.favorite == favorite }) {
                known.layer.frame = spot
                return known
            }
            let l = SetupArt.layer(spot, scale: Self.scale) {
                Draw.box(NSRect(x: 0, y: 0, width: 54, height: 46), corner: 11, SetupArt.shade(0.065))
                SetupArt.putSite(favorite.icon, in: NSRect(x: 15, y: 13, width: 24, height: 20))
            }
            favorites.addSublayer(l)
            if animated {
                let fade = CABasicAnimation(keyPath: "opacity")
                fade.fromValue = 0
                fade.toValue = 1
                fade.duration = 0.2
                l.add(fade, forKey: "come")
            }
            return (favorite, l)
        }
        CATransaction.commit()
    }

    /// At rest `width` wide, for the laptop on "Open at login".
    func stand(width: CGFloat, favorites: [Favorite]) {
        show(favorites, animated: false)
        tint(NSColor(hex: SpaceColor.graphite.ground(dark: false)), animated: false)
        let scale = width / Self.size.width
        var motion = SetupMotion()
        motion.put([.window: SetupPose([.x: Double(width) / 2, .y: Double(Self.size.height * scale) / 2, .scale: Double(scale), .radius: 16, .folded: 0, .side: 0, .favorites: 52, .tabs: 112])], snap: true)
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        place(motion)
        CATransaction.commit()
    }

    // MARK: What is on it

    private static let site = "recipes.example.com"
    enum Glyph { case sidebar, loupe, download, home, back, forward, reload, plus, puzzle }
    static func icon(_ glyph: Glyph, in rect: NSRect, width: CGFloat = 1.8, _ color: NSColor = SetupArt.glyph) {
        let path: String
        switch glyph {
        case .sidebar: path = "M6.5 5h11a3 3 0 0 1 3 3v8a3 3 0 0 1-3 3h-11a3 3 0 0 1-3-3V8a3 3 0 0 1 3-3zM9.500 5v14"
        case .loupe: path = "M11 5.5a5.5 5.5 0 1 0 0 11 5.5 5.5 0 0 0 0-11zM15.200 15.200L19.500 19.500"
        case .download: path = "M12 3.5a8.5 8.5 0 1 0 0 17 8.5 8.5 0 0 0 0-17zM12 8v7.500M9 12.800l3 3 3-3"
        case .home: path = "M4 11l8-7 8 7v8a1 1 0 0 1-1 1h-4v-6H9v6H5a1 1 0 0 1-1-1z"
        case .back: path = SetupArt.back
        case .forward: path = "M9.500 6l6 6-6 6"
        case .reload: path = "M19 12a7 7 0 1 1-2.100-5M19.500 4.500V8H16"
        case .plus: path = SetupArt.plus
        case .puzzle: path = "M9 5a2 2 0 0 1 4 0v1h4v4h1a2 2 0 0 1 0 4h-1v5h-5v-1a2 2 0 0 0-4 0v1H5v-5h1a2 2 0 0 0 0-4H5V6h4z"
        }
        SetupArt.stroke(path, width, color, in: rect)
    }

    private static func drawRows() {
        let bold = NSFont.systemFont(ofSize: 13.5, weight: .semibold), plain = NSFont.systemFont(ofSize: 13.5)
        func row(_ y: CGFloat, _ height: CGFloat, _ glyph: Glyph, _ name: String, _ font: NSFont) {
            icon(glyph, in: NSRect(x: 11, y: y + (height - 17) / 2, width: 17, height: 17))
            Draw.text(name, font, SetupArt.glyph, in: NSRect(x: 39, y: y, width: 190, height: height))
        }
        row(0, 34, .home, "Home", bold)
        let tabs = [("Pesto alla genovese", "P", "#B4532A"), ("Tomatoes in season", "T", "#C2412D"), ("Fresh pasta, by hand", "F", "#8A6A12"), ("Market days", "M", "#7A4B8E"),
                    ("Olive oil, explained", "O", "#5E6E2A"), ("A table for eight", "A", "#2F6CA8")]
        for (i, tab) in tabs.enumerated() {
            let y = 34 + CGFloat(i) * 36
            if i == 0 { Draw.box(NSRect(x: 0, y: y, width: 240, height: 36), corner: 10, SetupArt.shade(0.085)) }
            let tile = NSRect(x: 11, y: y + 9, width: 18, height: 18)
            Draw.box(tile, corner: 5, NSColor(hex: tab.2))
            Draw.text(tab.1, .systemFont(ofSize: 11, weight: .bold), .white, in: tile, alignment: .center)
            Draw.text(tab.0, plain, SetupArt.ink, in: NSRect(x: 40, y: y, width: 190, height: 36))
        }
        row(250, 36, .plus, "New Tab", plain)
    }

    private static func drawToolbar() {
        for (i, glyph) in [Glyph.back, .forward, .reload].enumerated() { icon(glyph, in: NSRect(x: 14 + CGFloat(i) * 32, y: 13, width: 17, height: 17)) }
        let bold = NSFont.systemFont(ofSize: 13.5, weight: SetupArt.label), wide = Draw.width(site, bold)
        Draw.text(site, bold, SetupArt.ink, in: NSRect(x: 121, y: 6, width: wide + 2, height: 32))
        Draw.text(" / Pesto alla genovese", .systemFont(ofSize: 13.5), SetupArt.quiet, in: NSRect(x: 121 + wide, y: 6, width: 200, height: 32))
    }
    private static func drawToolbarEnd() {
        let add = NSRect(x: 140 - 8 - 70, y: 7, width: 70, height: 30)
        Draw.box(add, corner: 15, SetupArt.ink)
        icon(.plus, in: NSRect(x: add.minX + 10, y: 15, width: 14, height: 14), width: 2.4, .white)
        Draw.text("Add", .systemFont(ofSize: 13, weight: .semibold), .white, in: NSRect(x: add.minX + 29, y: 7, width: 34, height: 30))
        icon(.puzzle, in: NSRect(x: add.minX - 31, y: 13, width: 17, height: 17))
        icon(.download, in: NSRect(x: add.minX - 62, y: 13, width: 17, height: 17))
    }

    private static func drawArticle() {
        var look = settingsLook(38, 44, .bold, SetupArt.ink)
        look[.kern] = -1.3
        ("Pesto alla genovese" as NSString).draw(in: NSRect(x: 48, y: 44, width: 460, height: 48), withAttributes: look)
        ("Ready in ten minutes, for four people" as NSString).draw(in: NSRect(x: 48, y: 96, width: 460, height: 20), withAttributes: settingsLook(15, 18, .regular, SetupArt.quiet))
        let text = """
        Crush the garlic and salt in a mortar. Add the basil a handful at a time and press it against the sides until it gives up its oil.

        Work in the pine nuts, then the cheese. Loosen it with the olive oil, a little at a time.

        Never heat it. Stir it through the pasta off the stove, with a spoon of the cooking water.

        What is left keeps for three days in the fridge, under a thin layer of oil.
        """
        (text as NSString).draw(in: NSRect(x: 48, y: 134, width: 436, height: 440), withAttributes: settingsLook(16, 27, .regular, NSColor(hex: "#3C3F45")))
        let font = NSFont.systemFont(ofSize: 14)
        for (i, line) in [("Basil", "50 g"), ("Parmesan", "50 g"), ("Pine nuts", "25 g"), ("Olive oil", "100 ml"), ("Garlic", "1 clove"), ("Salt", "1 pinch")].enumerated() {
            let r = NSRect(x: 528, y: 52 + CGFloat(i) * 40, width: 196, height: 39)
            Draw.text(line.0, font, NSColor(hex: "#3C3F45"), in: r)
            Draw.text(line.1, font, SetupArt.quiet, in: r, alignment: .right)
            SetupArt.shade(0.09).setFill()
            NSRect(x: r.minX, y: r.maxY, width: r.width, height: 1).fill()
        }
    }
}
