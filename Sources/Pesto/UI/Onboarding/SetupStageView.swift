import AppKit
import PestoCore

/// Holds layers that only show something: clicks go through it.
final class SetupLayers: NSView {
    let root = CALayer()
    init() {
        super.init(frame: NSRect(x: 0, y: 0, width: SetupStage.width, height: SetupStage.height))
        layer = root
        wantsLayer = true
    }
    required init?(coder: NSCoder) { fatalError() }
    override var isFlipped: Bool { true }
    override func hitTest(_ point: NSPoint) -> NSView? { nil }
}

/// The welcome: PestoCore's SetupStage says where everything is on every frame, and this puts it there.
final class SetupStageView: NSView {
    private let model: ImportFlowModel
    private let gate = ObservationGate()
    private(set) var stage: SetupStage
    /// 1280 × 800 pt whatever the window's size: its bounds scale what is on it.
    private let board = FlippedView(frame: NSRect(x: 0, y: 0, width: SetupStage.width, height: SetupStage.height))
    private let under = SetupLayers(), windowHost = SetupLayers(), over = SetupLayers()
    private let picture = SetupPicture()
    private let tiles: [SetupTile], browsers: [CALayer], logo = CALayer(), rail: CALayer, glows: [CAGradientLayer]
    private var pages: [SetupPage] = []
    private let main: FlatButton, second: FlatButton, back: SetupLink, skip: SetupLink, dots = SetupDots()
    private var foot: (main: (() -> Void)?, second: (() -> Void)?) = (nil, nil)
    private var link: CADisplayLink?
    private var last = 0.0
    /// The browser the arrow keys are on.
    private var keyed: Int?
    private var tinted: SpaceColor?

    init(model: ImportFlowModel) {
        self.model = model
        stage = SetupStage(page: model.page, plays: true, still: ReduceMotion.isOn)
        tiles = zip(SetupArt.sites, SetupArt.siteNames).map(SetupTile.init)
        rail = SetupArt.box(CGRect(x: 542, y: 288, width: 196, height: 4), corner: 2, NSColor(hex: "#E9EAED"))
        browsers = model.sources.map { source in
            SetupArt.layer(CGRect(x: 0, y: 0, width: 104, height: 104)) {
                let all = NSRect(x: 0, y: 0, width: 104, height: 104)
                if source.kind == .bookmarksFile { SetupArt.bookmarks(in: all) } else { SetupArt.put(SetupArt.logo(source), in: all) }
            }
        }
        glows = SetupGlow.spots.map { spot in
            let l = CAGradientLayer()
            l.type = .radial
            l.startPoint = CGPoint(x: 0.5, y: 0.5)
            l.endPoint = CGPoint(x: 1, y: 1)
            l.bounds = CGRect(x: 0, y: 0, width: spot.width, height: spot.width)
            l.locations = SetupGlow.falloff.indices.map { NSNumber(value: Double($0) / Double(SetupGlow.falloff.count - 1)) }
            return l
        }
        var pressMain: () -> Void = {}, pressSecond: () -> Void = {}
        main = FlatButton("Continue", key: "↩", kind: .main, size: .setup) { pressMain() }
        second = FlatButton("Skip", key: "esc", size: .setup) { pressSecond() }
        back = SetupLink("Back", chevron: true) { model.back() }
        skip = SetupLink("Skip intro") { model.leave() }
        super.init(frame: NSRect(x: 0, y: 0, width: SetupStage.width, height: SetupStage.height))
        wantsLayer = true
        board.wantsLayer = true
        addSubview(board)
        [rail].forEach(under.root.addSublayer)
        tiles.map(\.layer).forEach(under.root.addSublayer)
        glows.forEach(under.root.addSublayer)
        windowHost.root.addSublayer(picture.layer)
        browsers.forEach(over.root.addSublayer)
        // Up to 1.8 times its size in the film.
        logo.bounds = CGRect(x: 0, y: 0, width: 104, height: 104)
        logo.contents = SetupArt.image(CGSize(width: 208, height: 208)) { SetupArt.put(BrandMark.ravioli, in: NSRect(x: 0, y: 0, width: 208, height: 208)) }
        over.root.addSublayer(logo)
        [under, windowHost, over].forEach(board.addSubview)
        for (button, width) in [(main, 196.0), (second, 132)] {
            button.wantsLayer = true
            button.frame = NSRect(x: 0, y: 694, width: width, height: 48)
            board.addSubview(button)
        }
        dots.frame = NSRect(x: 540, y: 23, width: 200, height: 6)
        back.setFrameOrigin(NSPoint(x: 86, y: 4))
        skip.setFrameOrigin(NSPoint(x: SetupStage.width - 16 - skip.frame.width, y: 4))
        for link in [back, skip] { (link.alphaValue, link.isHidden) = (0, true) }
        [dots, back, skip].forEach(board.addSubview)
        pressMain = { [weak self] in self?.press(\.main) }
        pressSecond = { [weak self] in self?.press(\.second) }
        setAccessibilityElement(true)
        setAccessibilityRole(.group)
        setAccessibilityLabel("Welcome to Pesto")
        follow()
        paint()
    }
    required init?(coder: NSCoder) { fatalError() }
    override var isFlipped: Bool { true }

    override func layout() {
        super.layout()
        board.frame = bounds
        board.setBoundsSize(NSSize(width: SetupStage.width, height: SetupStage.height))
    }

    // MARK: What the model says

    private func follow() { gate.track({ refresh() }) { [weak self] in self?.follow() } }

    private func refresh() {
        let page = model.page
        var facts = SetupStage.Facts()
        facts.browsers = model.sources.count
        facts.browser = model.source.flatMap(model.sources.firstIndex)
        facts.progress = model.isRunning ? model.run?.progress : nil
        facts.failed = model.run?.failed?.part == .spaces
        let favorites = model.pictured
        facts.favorites = favorites.count
        facts.color = model.color ?? .graphite
        facts.addressInSidebar = model.addressBar == .sidebar
        facts.dot = page.dot(offersPins: model.offersPins)
        let buttons = buttons(page)
        (facts.hasMain, facts.hasSecond) = (buttons.main != nil, buttons.second != nil)
        foot = (buttons.main?.act, buttons.second?.act)
        if let b = buttons.main { label(main, b.title, enabled: b.enabled) }
        if let b = buttons.second { label(second, b.title, enabled: true) }
        let color = model.color ?? .graphite
        if tinted != color || page == .alone || stage.page == .alone {
            // "Just the page" has a sidebar that shows against it.
            picture.tint(NSColor(hex: page == .alone ? "#DEEBFA" : color.ground(dark: false)), animated: picture.layer.opacity > 0.5 && tinted != nil && page != .alone)
            tinted = color
            for (glow, spot) in zip(glows, SetupGlow.spots) {
                let hue = NSColor(RGB(hex: spot.color == 3 ? 0xFFFFFF : SetupGlow.colors(color)[spot.color]))
                glow.colors = SetupGlow.falloff.map { hue.withAlphaComponent($0 * spot.alpha).cgColor }
            }
        }
        picture.show(favorites, animated: stage.motion.isSeen(.window) && !stage.isStill)

        let turned = stage.page != page
        // Both at once: what is on the new page is never on the old one for a frame.
        if turned { stage.go(to: page) }
        stage.facts = facts
        if turned { keyed = nil }
        dots.count = ImportPage.dots(offersPins: model.offersPins)
        shows(back, model.hasBack)
        shows(skip, page.isIntro)
        turnTo(name(page), animated: true)
        for page in pages where page.isCurrent { page.refresh() }
        wake()
    }

    private func buttons(_ page: ImportPage) -> (main: (title: String, enabled: Bool, act: () -> Void)?, second: (title: String, act: () -> Void)?) {
        let model = model, go = { model.proceed() }, leave = { model.leave() }
        switch page {
        case .welcome, .ready: return (nil, nil)
        case .spaces, .privacy, .alone, .color, .address: return (("Continue", true, go), nil)
        case .setup: return (("Continue", !model.applyingSetup, go), nil)
        case .pick: return (nil, ("Skip", leave))
        case .bring: return ((model.needsFullDiskAccess ? "Open Settings" : "Import", model.needsFullDiskAccess || !model.parts.isEmpty, go), nil)
        case .running: return (model.run?.main.map { ($0.title, true, go) }, model.run?.leave.map { ($0.title, leave) })
        case .pins: return ((model.pickedPins.isEmpty ? "Pin" : "Pin \(model.pickedPins.count)", !model.pickedPins.isEmpty, go), ("Skip", leave))
        }
    }

    private func label(_ button: FlatButton, _ title: String, enabled: Bool) {
        if button.title != title, button.alphaValue > 0.1 {
            let fade = CATransition()
            fade.type = .fade
            fade.duration = 0.16
            button.layer?.add(fade, forKey: "words")
        }
        button.title = title
        button.isEnabled = enabled
    }
    private func shows(_ link: SetupLink, _ on: Bool) {
        guard link.isShown != on else { return }
        link.isShown = on
        if on { link.isHidden = false }
        NSAnimationContext.runAnimationGroup({ context in
            context.duration = 0.22
            link.animator().alphaValue = on ? 1 : 0
        }, completionHandler: { MainActor.assumeIsolated { link.isHidden = !link.isShown } })
    }

    /// A press right after the page turned was the second of a double click.
    private func press(_ which: KeyPath<(main: (() -> Void)?, second: (() -> Void)?), (() -> Void)?>) {
        guard !stage.isTurning else { return }
        foot[keyPath: which]?()
    }

    // MARK: Pages

    private func name(_ page: ImportPage) -> String {
        switch page {
        case .bring: return SetupBringPage.name(model)
        case .running: return SetupRunPage.name(model)
        case .pins: return SetupPinsPage.name(model)
        default: return "\(page)"
        }
    }
    private func make(_ page: ImportPage) -> SetupPage {
        switch page {
        case .welcome: return SetupWelcomePage(model)
        case .spaces: return SetupSpacesPage(model, back: stage.isBack)
        case .privacy: return SetupPrivacyPage(model)
        case .alone: return SetupAlonePage(model) { [weak self] near in self?.change { $0.isNear = near } }
        case .pick: return SetupPickPage(model) { [weak self] hover in
            self?.keyed = nil
            self?.change { $0.hover = hover }
        }
        case .bring: return SetupBringPage(model)
        case .running: return SetupRunPage(model)
        case .setup: return SetupOptionsPage(model)
        case .pins: return SetupPinsPage(model)
        case .color: return SetupColorPage(model)
        case .address: return SetupAddressPage(model)
        case .ready: return SetupReadyPage(model)
        }
    }

    /// The page called `name` comes, and the one there goes. The film's first page has its words at the end of it.
    private func turnTo(_ name: String, animated: Bool) {
        guard pages.first(where: \.isCurrent)?.name != name, stage.film == 3 else { return }
        pages.filter(\.isCurrent).forEach(leave)
        let new: SetupPage
        if let there = pages.first(where: { $0.name == name }) { new = there } else {
            new = make(model.page)
            pages.append(new)
            board.addSubview(new, positioned: .below, relativeTo: over)
        }
        new.isCurrent = true
        new.refresh()
        stage.show(name, parts: new.parts.enumerated().map { ($0.offset, $0.element.delay) })
        new.enter(back: stage.isBack)
        if let title = new.parts.map(\.view).first(where: { $0 is SetupText }), let window {
            NSAccessibility.post(element: window, notification: .layoutChanged, userInfo: [.uiElements: [title]])
        }
    }
    private func leave(_ page: SetupPage) {
        page.isCurrent = false
        stage.hide(page.name, parts: page.parts.count)
    }

    private func change(_ change: (inout SetupStage) -> Void) {
        change(&stage)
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
        } else { wake() }
    }

    @objc private func frame(_ link: CADisplayLink) {
        let dt = last == 0 ? 1.0 / 60 : link.timestamp - last
        last = link.timestamp
        let moves = stage.step(dt)
        if stage.film == 3 { turnTo(name(model.page), animated: true) }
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
        let shift = (x: motion.value(.pointer, .x), y: motion.value(.pointer, .y))
        func part(_ key: SetupValue) -> CGFloat { motion.value(.ground, key) / 255 }
        layer?.backgroundColor = CGColor(srgbRed: part(.red), green: part(.green), blue: part(.blue), alpha: 1)
        for (i, tile) in tiles.enumerated() { tile.place(motion, .tile(i), shift) }
        func stand(_ layer: CALayer, _ id: SetupActor) {
            layer.opacity = Float(motion.alpha(id))
            layer.isHidden = !motion.isSeen(id)
            guard !layer.isHidden else { return }
            let scale = motion.value(id, .scale) * motion.value(id, .grown)
            layer.position = CGPoint(x: motion.value(id, .x), y: motion.value(id, .y))
            layer.transform = CATransform3DMakeScale(scale, scale, 1)
        }
        for (i, browser) in browsers.enumerated() { stand(browser, .browser(i)) }
        stand(logo, .logo)
        rail.opacity = Float(motion.alpha(.rail))
        for (i, glow) in glows.enumerated() {
            let spot = SetupGlow.spots[i], id = SetupActor.glow(i), scale = motion.value(id, .scale), depth = SetupGlow.depth[i]
            glow.opacity = Float(motion.alpha(id))
            glow.isHidden = !motion.isSeen(id)
            glow.position = CGPoint(x: spot.x + motion.value(id, .x) + shift.x * depth, y: spot.y + motion.value(id, .y) + shift.y * depth)
            glow.transform = CATransform3DMakeScale(scale, scale, 1)
        }
        picture.place(motion)
        for (button, id) in [(main, SetupActor.main), (second, .second)] {
            button.alphaValue = motion.alpha(id)
            button.isHidden = !motion.isSeen(id)
            button.setFrameOrigin(NSPoint(x: CGFloat(motion.value(id, .x)) - button.frame.width / 2, y: 694))
        }
        dots.alphaValue = motion.alpha(.dots)
        dots.at = motion.value(.dots, .x)
        for page in pages { page.place(motion) }
        CATransaction.commit()
    }

    // MARK: The pointer and the keys

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        trackingAreas.filter { $0.owner === self }.forEach(removeTrackingArea)
        addTrackingArea(NSTrackingArea(rect: bounds, options: [.mouseMoved, .activeInActiveApp], owner: self))
    }
    override func mouseMoved(with event: NSEvent) {
        super.mouseMoved(with: event)
        guard !stage.isStill, [.spaces, .privacy, .ready].contains(stage.page) else { return }
        let p = convert(event.locationInWindow, from: nil)
        change { $0.pointer = ((p.x / bounds.width - 0.5) * 2, (p.y / bounds.height - 0.5) * 2) }
    }

    /// True when the key did something here.
    func key(_ event: NSEvent) -> Bool {
        let flags = event.modifierFlags.intersection([.command, .control, .option, .shift])
        if flags == .command, event.charactersIgnoringModifiers == "[" {
            if model.hasBack { model.back() }
            return true
        }
        guard flags.isEmpty else { return false }
        switch event.keyCode {
        case 53:
            if !event.isARepeat { escape() }
            return true
        case 36, 76:
            if !event.isARepeat { enter() }
            return true
        case 123: return arrow(right: -1, down: 0)
        case 124: return arrow(right: 1, down: 0)
        case 125: return arrow(right: 0, down: 1)
        case 126: return arrow(right: 0, down: -1)
        default: return false
        }
    }
    private func escape() {
        guard !stage.isTurning else { return }
        model.leave()
    }
    private func enter() {
        if stage.film < 3 { return change { $0.skipFilm() } }
        guard !stage.isTurning else { return }
        if model.page == .pick {
            if let keyed { model.bring(from: model.sources[keyed]) }
        } else if ![.setup, .bring, .running].contains(model.page) || main.isEnabled { model.proceed() }
    }
    private func arrow(right: Int, down: Int) -> Bool {
        switch model.page {
        case .pick:
            let to = keyed.map { SetupBrowsers(count: model.sources.count).moved(from: $0, right: right, down: down) } ?? 0
            change { $0.hover = .over(to) }
            keyed = to
            NSAccessibility.post(element: self, notification: .announcementRequested, userInfo: [.announcement: model.sources[to].name, .priority: NSAccessibilityPriorityLevel.high.rawValue])
        case .color where right != 0:
            let all = SpaceColor.allCases, at = model.color.flatMap(all.firstIndex) ?? 0
            model.choose(all[min(max(0, at + right), all.count - 1)])
        case .address where right != 0: model.addressBar = right > 0 ? .sidebar : .toolbar
        default: return false
        }
        return true
    }
}

/// One of the sites: a square with its logo, or a wide one with its name beside it.
@MainActor
private final class SetupTile {
    let layer = CALayer()
    private let logo: CALayer, name: CALayer

    init(_ site: String, _ title: String) {
        let room = CGRect(x: 0, y: 0, width: 62, height: 62)
        logo = SetupArt.layer(room, scale: 3) { SetupArt.put(SetupArt.site(site), in: NSRect(x: 4, y: 8, width: 54, height: 46)) }
        name = SetupArt.layer(CGRect(x: 0, y: 0, width: 130, height: 24)) {
            Draw.text(title, .systemFont(ofSize: 16, weight: SetupArt.name), SetupArt.ink, in: NSRect(x: 0, y: 0, width: 130, height: 24))
        }
        layer.masksToBounds = true
        layer.cornerCurve = .continuous
        layer.addSublayer(logo)
        layer.addSublayer(name)
    }

    func place(_ motion: SetupMotion, _ id: SetupActor, _ shift: (x: Double, y: Double)) {
        func v(_ key: SetupValue) -> CGFloat { motion.value(id, key) }
        layer.opacity = Float(motion.alpha(id))
        layer.isHidden = !motion.isSeen(id)
        guard !layer.isHidden else { return }
        let width = v(.width), height = v(.height), label = v(.label), grown = v(.grown), picture = v(.picture)
        layer.bounds = CGRect(x: 0, y: 0, width: width, height: height)
        layer.position = CGPoint(x: v(.x) + shift.x * v(.depth), y: v(.y) + shift.y * v(.depth))
        layer.transform = CATransform3DMakeScale(grown, grown, 1)
        layer.cornerRadius = v(.radius)
        layer.backgroundColor = CGColor(srgbRed: v(.red) / 255, green: v(.green) / 255, blue: v(.blue) / 255, alpha: 1)
        logo.position = CGPoint(x: width / 2 + (36 - width / 2) * label, y: height / 2)
        logo.transform = CATransform3DMakeScale(picture, picture, 1)
        name.opacity = Float(max(0, label * 1.6 - 0.6))
        name.frame.origin = CGPoint(x: 70, y: height / 2 - 12)
    }
}

/// A dot for each step, the one it is on a dash.
private final class SetupDots: NSView {
    var count = 8 { didSet { if count != oldValue { needsDisplay = true } } }
    var at = 0.0 { didSet { if at != oldValue { needsDisplay = true } } }
    override var isFlipped: Bool { true }
    override func hitTest(_ point: NSPoint) -> NSView? { nil }
    override func draw(_ dirtyRect: NSRect) {
        var x = (bounds.width - CGFloat(count) * 12 + 6 - 16) / 2
        for i in 0..<count {
            let near = max(0, 1 - abs(at - Double(i))), rest = Double(i) < at ? 0.42 : 0.15
            let width = 6 + 16 * near
            Draw.box(NSRect(x: x, y: 0, width: width, height: 6), corner: 3, SetupArt.shade(rest + (1 - rest) * near))
            x += width + 6
        }
    }
    override func isAccessibilityElement() -> Bool { alphaValue > 0 }
    override func accessibilityRole() -> NSAccessibility.Role? { .staticText }
    override func accessibilityValue() -> Any? { "Step \(Int(at.rounded()) + 1) of \(count)" }
}
