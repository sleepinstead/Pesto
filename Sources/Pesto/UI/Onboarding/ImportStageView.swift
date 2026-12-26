import AppKit
import PestoCore

/// Import from Another Browser…, over the whole browser window: PestoCore's ImportStage says where everything is on every
/// frame, and this puts it there.
final class ImportStageView: NSView, BrowserCard {
    private let model: ImportFlowModel
    private let gate = ObservationGate()
    private var stage = ImportStage(still: ReduceMotion.isOn)
    /// 1280 × 800 pt in the middle, whatever the window's size.
    private let board = FlippedView(frame: NSRect(x: 0, y: 0, width: ImportStage.width, height: ImportStage.height))
    private let under = SetupLayers(), over = SetupLayers()
    private let picture = ImportPicture(), browsers: [CALayer], badge = CALayer(), logo = CALayer()
    private let lights = ImportLights()
    private var pages: [ImportPageOnStage] = []
    /// How many of a page's parts are on their way: cards come after its words.
    private var shown: [String: Int] = [:]
    private var link: CADisplayLink?
    private var last = 0.0
    /// The browser the arrow keys are on.
    private var keyed: Int?

    init(model: ImportFlowModel) {
        self.model = model
        browsers = model.sources.map { Self.logo(of: $0) }
        super.init(frame: NSRect(x: 0, y: 0, width: ImportStage.width, height: ImportStage.height))
        // Light on every Mac, as the first launch is.
        appearance = NSAppearance(named: .aqua)
        wantsLayer = true
        layer?.backgroundColor = NSColor(hex: "#F4F7FC").cgColor
        board.wantsLayer = true
        addSubview(board)
        addSubview(lights)
        under.root.addSublayer(picture.layer)
        for l in browsers + [badge, logo] {
            l.bounds = CGRect(x: 0, y: 0, width: 104, height: 104)
            over.root.addSublayer(l)
        }
        logo.contents = SetupArt.image(CGSize(width: 104, height: 104)) { SetupArt.put(BrandMark.ravioli, in: NSRect(x: 0, y: 0, width: 104, height: 104)) }
        [under, over].forEach(board.addSubview)
        setAccessibilityElement(true)
        setAccessibilityRole(.group)
        setAccessibilityLabel("Import")
        follow()
        paint()
    }
    required init?(coder: NSCoder) { fatalError() }
    override var isFlipped: Bool { true }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    private static func logo(of source: ImportSource) -> CALayer {
        let all = CGRect(x: 0, y: 0, width: 104, height: 104)
        return SetupArt.layer(all) { if source.kind == .bookmarksFile { SetupArt.bookmarks(in: all) } else { SetupArt.put(SetupArt.logo(source), in: all) } }
    }

    override func layout() {
        super.layout()
        let size = CGSize(width: ImportStage.width, height: ImportStage.height), scale = CGFloat(ImportStage.scale(in: bounds.size))
        board.frame = NSRect(x: ((bounds.width - size.width * scale) / 2).rounded(), y: ((bounds.height - size.height * scale) / 2).rounded(), width: size.width * scale, height: size.height * scale)
        board.setBoundsSize(size)
        lights.follow((window as? BrowserCardWindow)?.browser)
    }

    // MARK: What the model says

    private func follow() { gate.track({ refresh() }) { [weak self] in self?.follow() } }

    private func refresh() {
        let look = model.look, source = model.source
        // While its window is on its way out it stays whose it was.
        if model.page != .pick {
            picture.show(look) { tab in tab.icon.flatMap(NSImage.init(contentsOfFile:)) ?? tab.url.nonEmpty.flatMap(self.model.icon) }
        }
        if stage.page != model.page {
            stage.go(to: model.page)
            keyed = nil
        }
        var facts = stage.facts
        facts.browsers = browsers.count
        facts.act = model.page == .running ? model.run?.act : nil
        if model.page != .pick {
            let at = source.flatMap(model.sources.firstIndex)
            if at != facts.browser, let at { badge.contents = browsers[at].contents }
            facts.browser = at
            facts.frame = source.map(ImportLook.frame) ?? facts.frame
            facts.scene = look.scene
        }
        stage.facts = facts
        turn()
        wake()
    }

    // MARK: Pages

    private func turn() {
        let name: String
        switch model.page {
        case .bring: name = ImportBringPage.name(model)
        case .running: name = ImportRunPage.name(model)
        default: name = "pick"
        }
        let old = pages.first(where: \.isCurrent)
        if old?.name != name {
            if let old {
                old.isCurrent = false
                old.refresh()
                stage.hide(old.name, parts: old.parts.count)
            }
            let new: ImportPageOnStage
            if let there = pages.first(where: { $0.name == name }) { new = there } else {
                new = make()
                new.isTurning = { [weak self] in self?.stage.isTurning ?? true }
                pages.append(new)
                board.addSubview(new, positioned: .below, relativeTo: over)
            }
            new.isCurrent = true
            shown[name] = 0
            if let title = new.parts.map(\.view).first(where: { $0 is SetupText }), let window {
                NSAccessibility.post(element: window, notification: .layoutChanged, userInfo: [.uiElements: [title]])
            }
        }
        guard let page = pages.first(where: \.isCurrent) else { return }
        page.refresh()
        let from = shown[name] ?? 0
        guard page.parts.count > from else { return }
        shown[name] = page.parts.count
        let words = old?.name != name
        stage.show(name, parts: page.parts.enumerated().dropFirst(from).map { ($0.offset, $0.element.delay) },
                   soon: words ? old.map { type(of: $0) == type(of: page) } ?? false : !stage.isTurning)
    }
    private func make() -> ImportPageOnStage {
        switch model.page {
        case .bring: return ImportBringPage(model)
        case .running: return ImportRunPage(model)
        default: return ImportPickPage(model) { [weak self] hover in
            self?.keyed = nil
            self?.hover(hover)
        }
        }
    }
    private func hover(_ hover: SetupStage.Hover) {
        stage.hover = hover
        wake()
    }

    // MARK: Frames

    private func wake() {
        guard link == nil, window != nil else { return }
        let link = displayLink(target: self, selector: #selector(frame(_:)))
        link.add(to: .main, forMode: .common)
        (self.link, last) = (link, 0)
    }
    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        if window == nil {
            link?.invalidate()
            link = nil
        } else {
            window?.makeFirstResponder(self)
            wake()
        }
    }

    @objc private func frame(_ link: CADisplayLink) {
        let dt = last == 0 ? 1.0 / 60 : link.timestamp - last
        last = link.timestamp
        let moves = stage.step(dt)
        paint()
        for page in pages where !page.isCurrent && stage.isGone(page.name, parts: page.parts.count) {
            stage.forget(page.name, parts: page.parts.count)
            page.removeFromSuperview()
        }
        pages.removeAll { $0.superview == nil }
        guard !moves else { return }
        link.invalidate()
        self.link = nil
    }

    private func paint() {
        let motion = stage.motion
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        func stand(_ layer: CALayer, _ id: SetupActor) {
            layer.opacity = Float(motion.alpha(id))
            layer.isHidden = !motion.isSeen(id)
            guard !layer.isHidden else { return }
            let scale = motion.value(id, .scale)
            layer.position = CGPoint(x: motion.value(id, .x), y: motion.value(id, .y))
            layer.transform = CATransform3DMakeScale(scale, scale, 1)
        }
        for (i, browser) in browsers.enumerated() { stand(browser, .browser(i)) }
        stand(badge, .badge)
        stand(logo, .logo)
        for page in pages { page.place(motion) }
        CATransaction.commit()
        // Its own: what is typed on it eases.
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        picture.place(stage)
        CATransaction.commit()
    }

    // MARK: The pointer and the keys

    override func mouseDown(with event: NSEvent) { (window as? BrowserCardWindow)?.browser?.performDrag(with: event) }

    private var list: ImportList? { pages.first(where: \.isCurrent).flatMap { ($0 as? ImportBringPage)?.list } }

    var closesNow: Bool { model.closesNow }
    func escape(_ event: NSEvent) -> Bool {
        if let list { list.close() } else if !event.isARepeat, !stage.isTurning { model.leave() }
        return true
    }
    func enter(_ event: NSEvent) -> Bool {
        guard !event.isARepeat, !stage.isTurning else { return true }
        if let list {
            if !list.tick() { list.close() }
        } else if model.page == .pick {
            if let keyed { model.bring(from: model.sources[keyed]) }
        } else { model.proceed() }
        return true
    }

    override var acceptsFirstResponder: Bool { true }
    override func keyDown(with event: NSEvent) {
        let flags = event.modifierFlags.intersection([.command, .control, .option, .shift])
        guard flags.isEmpty else { return super.keyDown(with: event) }
        if event.charactersIgnoringModifiers == " " {
            if list?.tick() != true { super.keyDown(with: event) }
            return
        }
        switch event.keyCode {
        case 123: arrow(right: -1, down: 0)
        case 124: arrow(right: 1, down: 0)
        case 125: arrow(right: 0, down: 1)
        case 126: arrow(right: 0, down: -1)
        default: super.keyDown(with: event)
        }
    }
    private func arrow(right: Int, down: Int) {
        if let list { return down == 0 ? () : list.move(down) }
        guard model.page == .pick, !model.sources.isEmpty else { return }
        let to = keyed.map { SetupBrowsers(count: model.sources.count).moved(from: $0, right: right, down: down) } ?? 0
        hover(.over(to))
        keyed = to
        NSAccessibility.post(element: self, notification: .announcementRequested, userInfo: [.announcement: model.sources[to].name, .priority: NSAccessibilityPriorityLevel.high.rawValue])
    }
}

/// The browser window's own close, minimize and zoom, which this covers: drawn where they are, and pressed there.
private final class ImportLights: NSView {
    private final class Light: PressView {
        private let type: NSWindow.ButtonType, color: NSColor, glyph: String
        weak var browser: NSWindow?
        init(_ type: NSWindow.ButtonType, _ color: String, _ glyph: String) {
            (self.type, self.color, self.glyph) = (type, NSColor(hex: color), glyph)
            super.init(frame: .zero)
        }
        required init?(coder: NSCoder) { fatalError() }
        override var ringCorner: CGFloat { bounds.width / 2 }
        override func draw(_ dirtyRect: NSRect) {
            let all = bounds.middle(min(bounds.width, bounds.height, 12))
            Draw.box(all, corner: all.width / 2, color)
            if pressed { Draw.box(all, corner: all.width / 2, NSColor.black.withAlphaComponent(0.18)) }
            if (superview as? ImportLights)?.isLit == true { SetupArt.stroke(glyph, 2.6, NSColor.black.withAlphaComponent(0.55), in: all) }
        }
        override func answered() { (superview as? ImportLights)?.answered() }
        override func press() { browser?.standardWindowButton(type)?.performClick(nil) }
        override func accessibilityRole() -> NSAccessibility.Role? { .button }
        override func accessibilityLabel() -> String? { type == .closeButton ? "Close" : type == .miniaturizeButton ? "Minimize" : "Zoom" }
        var kind: NSWindow.ButtonType { type }
    }
    private let lights = [Light(.closeButton, "#FF5F57", "M8 8l8 8M16 8l-8 8"), Light(.miniaturizeButton, "#FEBC2E", "M7 12h10"), Light(.zoomButton, "#28C840", "M12 7v10M7 12h10")]
    /// The pointer is on one of them: all show their signs, as macOS' do.
    var isLit: Bool { lights.contains(where: \.hovered) }

    init() {
        super.init(frame: .zero)
        lights.forEach(addSubview)
    }
    required init?(coder: NSCoder) { fatalError() }
    override var isFlipped: Bool { true }
    func answered() { lights.forEach { $0.needsDisplay = true } }

    func follow(_ browser: NSWindow?) {
        frame = superview?.bounds ?? .zero
        for light in lights {
            light.browser = browser
            guard let button = browser?.standardWindowButton(light.kind), window != nil, browser?.styleMask.contains(.fullScreen) != true else {
                light.isHidden = true
                continue
            }
            light.isHidden = false
            // The panel is as big as the browser window, over it.
            light.frame = convert(button.convert(button.bounds, to: nil), from: nil)
        }
    }
    override func hitTest(_ point: NSPoint) -> NSView? { super.hitTest(point).flatMap { $0 === self ? nil : $0 } }
}

private extension String { var nonEmpty: String? { isEmpty ? nil : self } }
