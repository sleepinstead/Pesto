import AppKit
import PestoCore

/// What stands on the import's small window: the picked browser's own spaces, tabs and extensions, as many as fit.
struct ImportLook: Equatable {
    struct Tab: Equatable { var title: String, url: String, icon: String? }
    struct Space: Equatable { var title: String, emoji: String, symbol: String? }
    var scene = ImportScene()
    var tabs: [Tab] = []
    var spaces: [Space] = []
    var extensions: [NSImage?] = []

    /// `picked` are the spaces that come over; `favorites` whether those do.
    init(_ plan: ImportPlan?, picked: Set<Int>, favorites: Bool, extensions: [NSImage?]) {
        self.extensions = Array(extensions.prefix(ImportScene.icons))
        scene.extensions = self.extensions.count
        func pages(_ items: [ImportedItem]) -> [ImportedItem] { items.flatMap { $0.isFolder ? pages($0.children) : $0.url == nil ? [] : [$0] } }
        func tab(_ item: ImportedItem) -> Tab {
            let url = item.url ?? "", title = [item.customTitle ?? "", item.pageTitle].first { !$0.isEmpty }
            return Tab(title: title ?? URL(string: url)?.host ?? url, url: url, icon: item.faviconPath)
        }
        let all = plan?.spaces ?? [], full = all.indices.filter { !pages(all[$0].pinned + all[$0].today).isEmpty }
        // The picked ones first, and others beside them while there is room.
        let shown = (full.filter(picked.contains) + full.filter { !picked.contains($0) }).prefix(ImportScene.spaces).sorted()
        var pins: [Tab] = []
        for item in pages((plan?.favorites ?? []) + shown.flatMap { all[$0].favorites }).map(tab) where !pins.contains(where: { $0.url == item.url }) { pins.append(item) }
        for pin in pins.prefix(ImportScene.favorites) {
            tabs.append(pin)
            scene.tabs.append(.init(space: nil, comes: favorites))
        }
        for (i, index) in shown.enumerated() {
            let space = all[index]
            spaces.append(Space(title: space.title, emoji: space.emoji, symbol: space.symbol))
            scene.grounds.append(Self.ground(space.theme, i))
            for item in pages(space.pinned + space.today).prefix(ImportScene.tabs(spaces: shown.count)) {
                tabs.append(tab(item))
                scene.tabs.append(.init(space: i, comes: picked.contains(index)))
            }
        }
        // Not read yet, or empty: a window has a tab.
        if tabs.isEmpty {
            tabs = [Tab(title: "New Tab", url: "", icon: nil)]
            scene.tabs = [.init(space: 0, comes: false)]
        }
    }

    /// A space's colour, light as the stage is.
    private static func ground(_ theme: SpaceTheme?, _ i: Int) -> RGB {
        func rgb(_ hex: String) -> RGB? { HexColor.components(hex).map { RGB($0.r, $0.g, $0.b) } }
        if let theme, let color = SpaceColor(theme: theme), let ground = rgb(color.ground(dark: false)) { return ground }
        return ImportScene.ground(theme?.resolved(systemDark: false).colors.first.flatMap(rgb), at: i)
    }

    /// The old browser's own window colour.
    static func frame(of source: ImportSource) -> RGB {
        let colors: [ImportSource.Kind: UInt32] = [.dia: 0xF1EADB, .arc: 0xE7E0F5, .safari: 0xE3E6EA, .firefox: 0xF4E1D3, .zen: 0xE9E4DC, .bookmarksFile: 0xDCE4EF]
        let known: [String: UInt32] = ["chrome": 0xD3E1FB, "edge": 0xD5E3EC, "brave": 0xEBDFDA, "opera": 0xF0DADC, "vivaldi": 0xF3D3CF]
        return RGB(hex: known[source.id] ?? colors[source.kind] ?? 0xDDE3EB)
    }
}

/// The small window: 1040 × 650 pt, a browser with its tabs at the top that turns into Pesto. ImportStage says how far it is.
@MainActor
final class ImportPicture {
    let layer = CALayer()
    private let frame = CALayer(), sheet = CALayer(), sidebar = CALayer()
    private let left: CALayer, address: CALayer, pill = CALayer(), plus: CALayer, form = CALayer()
    private let typed: (email: CALayer, emailHint: CALayer, passwordHint: CALayer, key: CALayer), sign = CALayer(), dots: [CALayer]
    private var icons: [(slot: CALayer, icon: CALayer)] = []
    private var tabs: [TabLayer] = [], headings: [CALayer] = [], marks: [CALayer] = []
    private var look: ImportLook?
    private var done = (typed: false, dots: 0, extensions: 0, pesto: false)

    private static let font = NSFont.systemFont(ofSize: 13.5)

    init() {
        let all = CGRect(origin: .zero, size: ImportStage.window), outline = CGPath(roundedRect: all, cornerWidth: 16, cornerHeight: 16, transform: nil)
        func art(_ rect: CGRect, _ draw: @escaping (NSRect) -> Void) -> CALayer { SetupArt.layer(rect) { draw(NSRect(origin: .zero, size: rect.size)) } }
        func glyph(_ g: SetupPicture.Glyph, _ x: CGFloat, _ y: CGFloat) -> CALayer { art(CGRect(x: x, y: y, width: 18, height: 18)) { SetupPicture.icon(g, in: $0) } }

        left = art(CGRect(x: 14, y: 13, width: 80, height: 18)) { _ in
            for (i, g) in [SetupPicture.Glyph.back, .forward, .reload].enumerated() { SetupPicture.icon(g, in: NSRect(x: CGFloat(i) * 29, y: 0, width: 18, height: 18)) }
        }
        address = art(CGRect(x: 0, y: 7, width: 200, height: 30)) { Draw.text("account.example.com", Self.font, SetupArt.quiet, in: $0, alignment: .center) }
        plus = glyph(.plus, 0, 14)
        func words(_ text: String, _ y: CGFloat, _ color: NSColor) -> CALayer { art(CGRect(x: 15, y: y, width: 200, height: 46)) { Draw.text(text, .systemFont(ofSize: 14.5), color, in: $0) } }
        typed = (words("you@example.com", 88, SetupArt.ink), words("Email", 88, SetupArt.quiet), words("Password", 144, SetupArt.quiet),
                 art(CGRect(x: 233, y: 158, width: 18, height: 18)) {
                     SetupArt.stroke("M8.500 8.200a3.800 3.800 0 1 0 0 7.600 3.800 3.800 0 0 0 0-7.600zM12.300 12h8M17.500 12v3.200", 2, SetupArt.ink, in: $0)
                 })
        dots = (0..<ImportStage.dotCount).map { i in
            let dot = SetupArt.box(CGRect(x: 15 + CGFloat(i) * 14, y: 163, width: 8, height: 8), corner: 4, SetupArt.ink)
            dot.cornerCurve = .circular
            return dot
        }

        layer.bounds = all
        for (radius, drop, alpha) in [(40.0, 34.0, 0.20), (9, 6, 0.08)] {
            let shadow = CALayer()
            shadow.frame = all
            shadow.shadowPath = outline
            shadow.shadowColor = NSColor(hex: "#1C2C4A").cgColor
            shadow.shadowRadius = radius
            shadow.shadowOffset = CGSize(width: 0, height: drop)
            shadow.shadowOpacity = Float(alpha)
            layer.addSublayer(shadow)
        }
        layer.addSublayer(SetupArt.box(all.insetBy(dx: -1, dy: -1), corner: 17, SetupArt.shade(0.12)))
        frame.frame = all
        frame.cornerRadius = 16
        frame.cornerCurve = .continuous
        frame.masksToBounds = true
        layer.addSublayer(frame)

        sheet.backgroundColor = NSColor.white.cgColor
        sheet.borderColor = SetupArt.shade(0.07).cgColor
        sheet.borderWidth = 1
        sheet.cornerCurve = .continuous
        sheet.masksToBounds = true
        pill.backgroundColor = SetupArt.shade(0.06).cgColor
        pill.cornerRadius = 15
        form.bounds = CGRect(x: 0, y: 0, width: 264, height: 320)
        form.anchorPoint = CGPoint(x: 0.5, y: 0)
        form.addSublayer(art(CGRect(x: 0, y: 0, width: 264, height: 250)) { _ in
            var look = settingsLook(26, 34, SetupArt.heading, SetupArt.ink)
            look[.kern] = -0.65
            let title = NSAttributedString(string: "Welcome back", attributes: look)
            title.draw(at: NSPoint(x: (264 - title.size().width) / 2, y: 0))
            Draw.text("Sign in to your account", .systemFont(ofSize: 14.5), SetupArt.quiet, in: NSRect(x: 0, y: 38, width: 264, height: 22), alignment: .center)
            for y in [88.0, 144] { Draw.edge(NSRect(x: 0, y: y, width: 264, height: 46), corner: 11, SetupArt.shade(0.14), width: 1.5) }
        })
        sign.frame = CGRect(x: 0, y: 204, width: 264, height: 46)
        sign.cornerRadius = 11
        sign.cornerCurve = .continuous
        sign.addSublayer(art(CGRect(x: 0, y: 0, width: 264, height: 46)) { Draw.text("Sign In", .systemFont(ofSize: 14.5, weight: .semibold), .white, in: $0, alignment: .center) })
        ([typed.email, typed.emailHint, typed.passwordHint, typed.key, sign] + dots).forEach(form.addSublayer)
        [pill, address, left, form].forEach(sheet.addSublayer)

        for (g, x, y) in [(SetupPicture.Glyph.sidebar, 88.0, 14.0), (.loupe, 224, 14), (.plus, 17, 616), (.download, 222, 616)] { sidebar.addSublayer(glyph(g, x, y)) }
        [sheet, sidebar, plus].forEach(frame.addSublayer)
        for (i, color) in ["#FF5F57", "#FEBC2E", "#28C840"].enumerated() {
            let light = SetupArt.box(CGRect(x: 18 + CGFloat(i) * 20, y: 17, width: 12, height: 12), corner: 6, NSColor(hex: color))
            light.cornerCurve = .circular
            frame.addSublayer(light)
        }
        fill(animated: false)
    }

    // MARK: Whose it is

    func show(_ new: ImportLook, icon: (ImportLook.Tab) -> NSImage?) {
        guard look != new else { return }
        let old = look
        look = new
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        defer { CATransaction.commit() }
        if old?.tabs != new.tabs {
            tabs.forEach { $0.layer.removeFromSuperlayer() }
            tabs = zip(new.tabs, new.scene.tabs).map { TabLayer($0, icon: icon($0), isPin: $1.space == nil) }
            for tab in tabs { frame.insertSublayer(tab.layer, above: sheet) }
        }
        if old?.spaces != new.spaces {
            (headings + marks).forEach { $0.removeFromSuperlayer() }
            headings = new.spaces.map { space in
                SetupArt.layer(CGRect(x: 0, y: 0, width: 230, height: 20)) {
                    Self.draw(space, SetupArt.glyph, in: NSRect(x: 19, y: 1, width: 18, height: 18))
                    Draw.text(space.title, .systemFont(ofSize: 13.5, weight: SetupArt.strong), SetupArt.glyph, in: NSRect(x: 47, y: 0, width: 180, height: 20))
                }
            }
            marks = new.spaces.map { space in SetupArt.layer(CGRect(x: 0, y: 615, width: 20, height: 20)) { Self.draw(space, SetupArt.ink, in: NSRect(x: 1, y: 1, width: 18, height: 18)) } }
            (headings + marks).forEach(frame.addSublayer)
        }
        if old?.extensions != new.extensions {
            icons.forEach { $0.slot.removeFromSuperlayer() }
            icons = new.extensions.map { image in
                let slot = SetupArt.box(CGRect(x: 0, y: 12, width: 20, height: 20), corner: 6, nil)
                let icon = SetupArt.layer(CGRect(x: 0, y: 0, width: 20, height: 20), scale: 3) {
                    if let image { SetupArt.put(image, in: NSRect(x: 0, y: 0, width: 20, height: 20)) } else { SetupPicture.icon(.puzzle, in: NSRect(x: 1, y: 1, width: 18, height: 18)) }
                }
                slot.addSublayer(icon)
                sheet.addSublayer(slot)
                return (slot, icon)
            }
            fill(animated: false)
        }
    }

    private static func draw(_ space: ImportLook.Space, _ color: NSColor, in rect: NSRect) {
        if let symbol = space.symbol {
            if let glyph = IoniconSpaceGlyph.image(forSymbol: symbol, pointSize: 14) { return SetupArt.put(glyph.tinted(color), in: rect) }
            return Draw.symbol(symbol, 14, .medium, color, in: rect)
        }
        // A see-through colour fades an emoji too.
        Draw.text(space.emoji, .systemFont(ofSize: 14), .black, in: rect.insetBy(dx: -3, dy: 0), alignment: .center)
    }

    // MARK: As it stands now

    func place(_ stage: ImportStage) {
        let motion = stage.motion
        func v(_ id: SetupActor, _ key: SetupValue) -> CGFloat { motion.value(id, key) }
        layer.opacity = Float(motion.alpha(.window))
        layer.isHidden = !motion.isSeen(.window)
        guard !layer.isHidden else { return }
        let scale = v(.window, .scale)
        layer.position = CGPoint(x: v(.window, .x), y: v(.window, .y))
        layer.transform = CATransform3DMakeScale(scale, scale, 1)
        frame.backgroundColor = CGColor(srgbRed: v(.window, .red) / 255, green: v(.window, .green) / 255, blue: v(.window, .blue) / 255, alpha: 1)
        let width = v(.sheet, .width)
        sheet.frame = CGRect(x: v(.sheet, .x), y: v(.sheet, .y), width: width, height: v(.sheet, .height))
        sheet.cornerRadius = v(.sheet, .radius)
        pill.opacity = Float(v(.window, .old))
        sidebar.opacity = Float(max(0, v(.window, .sidebar) * 1.6 - 0.6))
        let right = width - 14 - CGFloat(icons.count) * 28
        for (i, icon) in icons.enumerated() { icon.slot.position = CGPoint(x: right + 18 + CGFloat(i) * 28, y: 22) }
        pill.frame = CGRect(x: 104, y: 7, width: max(0, right - 6 - 104), height: 30)
        address.position.x = pill.frame.midX
        form.position = CGPoint(x: width / 2, y: 146)
        for (i, tab) in tabs.enumerated() { tab.place(motion, .tab(i), isPin: look?.scene.tabs[i].space == nil) }
        plus.opacity = Float(motion.alpha(.plus))
        plus.position.x = v(.plus, .x) + 9
        for (i, heading) in headings.enumerated() {
            heading.opacity = Float(ImportStage.clear(motion.alpha(.heading(i))))
            heading.frame.origin = CGPoint(x: v(.heading(i), .x), y: v(.heading(i), .y))
        }
        // In the middle of the ones that came.
        let there = marks.indices.filter { motion.isSeen(.mark($0)) }
        for (i, mark) in marks.enumerated() {
            mark.opacity = Float(motion.alpha(.mark(i)) * motion.value(.mark(i), .label))
            if let at = there.firstIndex(of: i) { mark.position.x = 128 + (CGFloat(at) - CGFloat(there.count - 1) / 2) * 34 }
        }
        let now = (typed: stage.isTyped, dots: stage.dots, extensions: stage.extensions, pesto: stage.isPesto)
        guard now != done else { return }
        done = now
        fill(animated: true)
    }

    /// The password as far as it is typed, and the extensions that are in.
    private func fill(animated: Bool) {
        SetupMove.run(0.3, animated: animated) {
            func shows(_ layer: CALayer, _ on: Bool, from small: CGFloat = 1) {
                layer.opacity = on ? 1 : 0
                let k = on || ReduceMotion.isOn ? 1 : small
                layer.transform = CATransform3DMakeScale(k, k, 1)
            }
            shows(typed.email, done.typed)
            shows(typed.emailHint, !done.typed)
            shows(typed.passwordHint, done.dots == 0)
            for (i, dot) in dots.enumerated() { shows(dot, done.dots > i, from: 0.3) }
            let full = done.dots >= dots.count
            shows(typed.key, full, from: 0.7)
            sign.backgroundColor = (full ? SetupArt.ink : NSColor(hex: "#C9CCD2")).cgColor
            for (i, icon) in icons.enumerated() {
                let isIn = !done.pesto || done.extensions > i
                shows(icon.icon, isIn, from: 0.7)
                icon.slot.backgroundColor = SetupArt.shade(isIn ? 0 : 0.09).cgColor
            }
        }
    }
}

/// A tab, in a strip, in a sidebar's row or as a favorite.
@MainActor
private final class TabLayer {
    let layer = CALayer()
    private let grey = CALayer(), paper = CALayer(), content: CALayer, fade = CAGradientLayer()

    init(_ tab: ImportLook.Tab, icon: NSImage?, isPin: Bool) {
        func mark(in rect: NSRect) {
            if let icon { return SetupArt.putSite(icon, in: rect) }
            guard !tab.url.isEmpty else { return Draw.symbol("globe", rect.width * 0.78, .regular, SetupArt.quiet, in: rect) }
            let colors = ["#2F6CA8", "#B4532A", "#7A4B8E", "#1F7F8C", "#8A6A12", "#5E6E2A"], code = tab.title.unicodeScalars.reduce(0) { ($0 &* 31 &+ Int($1.value)) & 0xFFFF }
            Draw.box(rect, corner: rect.width * 0.28, NSColor(hex: colors[code % colors.count]))
            Draw.text(String(tab.title.prefix(1)).uppercased(), .systemFont(ofSize: rect.width * 0.61, weight: .bold), .white, in: rect, alignment: .center)
        }
        content = SetupArt.layer(CGRect(x: 0, y: 0, width: isPin ? 24 : 240, height: isPin ? 24 : 36), scale: isPin ? 3 : 2) {
            guard !isPin else { return mark(in: NSRect(x: 2, y: 2, width: 20, height: 20)) }
            mark(in: NSRect(x: 11, y: 9, width: 18, height: 18))
            Draw.text(tab.title, .systemFont(ofSize: 13.5), SetupArt.ink, in: NSRect(x: 39, y: 0, width: 196, height: 36))
        }
        grey.backgroundColor = SetupArt.shade(0.08).cgColor
        paper.backgroundColor = NSColor.white.cgColor
        for (l, corner) in [(grey, isPin ? 11.0 : 10), (paper, 9)] {
            (l.cornerRadius, l.cornerCurve) = (corner, .continuous)
            layer.addSublayer(l)
        }
        layer.addSublayer(content)
        guard !isPin else { return }
        fade.colors = [NSColor.black.cgColor, NSColor.black.cgColor, NSColor.clear.cgColor]
        (fade.startPoint, fade.endPoint) = (CGPoint(x: 0, y: 0.5), CGPoint(x: 1, y: 0.5))
        fade.anchorPoint = .zero
        content.mask = fade
    }

    func place(_ motion: SetupMotion, _ id: SetupActor, isPin: Bool) {
        let alpha = motion.alpha(id), width = motion.value(id, .width), height = motion.value(id, .height)
        layer.opacity = Float(isPin ? alpha : ImportStage.clear(alpha))
        layer.frame = CGRect(x: motion.value(id, .x), y: motion.value(id, .y), width: width, height: height)
        (grey.frame, paper.frame) = (layer.bounds, layer.bounds)
        (grey.opacity, paper.opacity) = (Float(motion.value(id, .pill)), Float(motion.value(id, .paper)))
        if isPin { return content.position = CGPoint(x: width / 2, y: height / 2) }
        content.frame.origin = CGPoint(x: 0, y: (height - 36) / 2)
        fade.bounds = CGRect(x: 0, y: 0, width: width - 6, height: 36)
        fade.locations = [0, NSNumber(value: max(0, 1 - 18 / max(18, width - 6))), 1]
    }
}

private extension NSImage {
    func tinted(_ color: NSColor) -> NSImage {
        NSImage(size: size, flipped: false) { [self] all in
            draw(in: all)
            color.set()
            all.fill(using: .sourceAtop)
            return true
        }
    }
}
