import AppKit
import HashCore
import SwiftUI

/// One page's words and controls. The stage moves them in and out; what is on them follows the model in `refresh`.
class SetupPage: NSView {
    let model: ImportFlowModel
    /// Its name for the stage: a page that says something else is another one.
    let name: String
    private(set) var parts: [(view: NSView, delay: Double, home: NSPoint)] = []
    /// The one that is asked for: the ones on their way out take no clicks.
    var isCurrent = false { didSet { setAccessibilityHidden(!isCurrent) } }

    init(_ model: ImportFlowModel, _ name: String) {
        (self.model, self.name) = (model, name)
        super.init(frame: NSRect(x: 0, y: 0, width: SetupStage.width, height: SetupStage.height))
        setAccessibilityElement(false)
    }
    required init?(coder: NSCoder) { fatalError() }
    override var isFlipped: Bool { true }
    override func hitTest(_ point: NSPoint) -> NSView? {
        guard isCurrent, let hit = super.hitTest(point), hit !== self else { return nil }
        return hit
    }

    /// `order` from the top: each starts a little after the one before.
    func add(_ view: NSView, order: Double) { add(view, delay: 0.03 + order * 0.035) }
    func add(_ view: NSView, delay: Double) {
        view.wantsLayer = true
        view.alphaValue = 0
        parts.append((view, delay, view.frame.origin))
        addSubview(view)
    }
    /// A title and the line under it.
    @discardableResult
    func words(_ title: String, _ line: String, top: CGFloat, size: CGFloat = 56, order: Double = 0) -> (title: SetupText, line: SetupText) {
        let big = size > 50, height = size + 8
        let title = SetupText(title, size, line: height, weight: SetupArt.heading, kern: -0.034, color: SetupArt.ink, top: top)
        let line = SetupText(line, big ? 19 : 18, line: 28, top: top + height + (big ? 10 : 6))
        add(title, order: order)
        add(line, order: order + 1)
        return (title, line)
    }
    func refresh() {}
    /// It is on its way in.
    func enter(back: Bool) {}

    func place(_ motion: SetupMotion) {
        for (i, part) in parts.enumerated() {
            let id = SetupActor.part(page: name, i), alpha = motion.alpha(id)
            part.view.alphaValue = alpha
            part.view.isHidden = !motion.isSeen(id)
            part.view.setFrameOrigin(NSPoint(x: part.home.x, y: part.home.y + motion.value(id, .y)))
            (part.view as? SetupText)?.clarity = ReduceMotion.isOn ? 1 : alpha * alpha
        }
    }
}

final class SetupWelcomePage: SetupPage {
    init(_ model: ImportFlowModel) {
        super.init(model, "welcome")
        words("Welcome to Hash", "A calm browser for your Mac.", top: 190)
        let start = FlatButton("Get Started", key: "↩", kind: .main, size: .setup) { model.proceed() }
        start.frame = NSRect(x: 542, y: 322, width: 196, height: 48)
        add(start, order: 2)
    }
    required init?(coder: NSCoder) { fatalError() }
}

final class SetupProfilesPage: SetupPage {
    init(_ model: ImportFlowModel, back: Bool) {
        super.init(model, "profiles")
        for (i, space) in [(392.0, "Work"), (640, "Projects"), (888, "Free time")].enumerated() {
            add(SetupText(space.1, 15, line: 18, weight: SetupArt.label, kern: 0, middle: space.0, top: 440, width: 160), delay: (back ? 0.05 : 0.8) + Double(i) * 0.05)
        }
        words("A profile for everything", "Keep the parts of your life apart, each with its own tabs and logins.", top: 540)
    }
    required init?(coder: NSCoder) { fatalError() }
}

/// The lock in the middle of the sites, a line that closes round them, and trackers that come no further.
final class SetupPrivacyPage: SetupPage {
    private let lock = NSView(frame: NSRect(x: 601, y: 251, width: 78, height: 78)), round = NSView(frame: NSRect(x: 340, y: 90, width: 600, height: 400))
    private let shackle = CALayer(), ring = CAShapeLayer()
    private var trackers: [(layer: CALayer, side: Double, delay: Double)] = []

    init(_ model: ImportFlowModel) {
        super.init(model, "privacy")
        lock.wantsLayer = true
        round.wantsLayer = true
        add(round, delay: 0)
        add(lock, delay: 0.27)
        words("Private from the start", "No account, no AI, and nothing collected about you.", top: 540)
        let tile = SetupArt.box(CGRect(x: 0, y: 0, width: 78, height: 78), corner: 22, SetupArt.ink), at = NSRect(x: 22, y: 22, width: 34, height: 34), up = Self.up
        // AppKit's own y in a view that isn't flipped: the glyph is a picture, right side up.
        shackle.frame = CGRect(x: 0, y: 0, width: 78, height: 78)
        shackle.contents = SetupArt.image(CGSize(width: 78, height: 78)) { SetupArt.stroke("M8 11V8a4 4 0 0 1 8 0v3", 2.2, .white, in: at) }
        let body = SetupArt.layer(CGRect(x: 0, y: 0, width: 78, height: 78)) {
            Draw.box(NSRect(x: at.minX + 5 * up - 1.5, y: at.minY + 11 * up - 1.5, width: 14 * up + 3, height: 9 * up + 3), corner: 4.5, .white)
        }
        [shackle, body].forEach(tile.addSublayer)
        lock.layer?.addSublayer(tile)

        ring.frame = CGRect(x: 108, y: 8, width: 384, height: 384)
        ring.path = SVGPath.path("M192 6H294A84 84 0 0 1 378 90V294A84 84 0 0 1 294 378H90A84 84 0 0 1 6 294V90A84 84 0 0 1 90 6H192")
        ring.strokeColor = SetupArt.ink.cgColor
        ring.fillColor = nil
        ring.lineWidth = 4
        ring.lineCap = .round
        round.layer?.addSublayer(ring)
        // From the left or the right of the line, where each turns back.
        for (left, x, y, delay) in [(true, 420.0, 210.0, 1.25), (false, 846, 250, 1.42), (true, 420, 350, 1.63), (false, 846, 376, 1.8), (false, 846, 170, 2.02), (true, 420, 282, 2.2)] {
            let dot = SetupArt.box(CGRect(x: x - 340, y: 400 - (y - 90) - 14, width: 14, height: 14), corner: 7, NSColor(hex: "#A9ADB5"))
            dot.cornerCurve = .circular
            dot.opacity = 0
            round.layer?.addSublayer(dot)
            trackers.append((dot, left ? -1 : 1, delay))
        }
    }
    required init?(coder: NSCoder) { fatalError() }
    private static let up: CGFloat = 34 / 24

    override func enter(back: Bool) {
        guard !ReduceMotion.isOn else { return }
        let now = CACurrentMediaTime()
        func add(_ key: String, _ values: [Any], times: [NSNumber]? = nil, _ time: Double, after: Double, curves: [CAMediaTimingFunction], repeats: Float = 1, to layer: CALayer) {
            let a = CAKeyframeAnimation(keyPath: key)
            (a.values, a.keyTimes, a.timingFunctions) = (values, times, curves)
            (a.duration, a.beginTime, a.repeatCount, a.fillMode) = (time, now + after, repeats, .backwards)
            layer.add(a, forKey: key)
        }
        let spring = CAMediaTimingFunction(controlPoints: 0.2, 0.8, 0.2, 1)
        add("strokeEnd", [0, 1], 1.05, after: 0.15, curves: [CAMediaTimingFunction(controlPoints: 0.45, 0, 0.15, 1)], to: ring)
        add("transform.scale", [0.7, 1], 0.5, after: 0.42, curves: [spring], to: lock.layer!.sublayers![0])
        // It snaps shut as the line closes.
        add("transform.translation.y", [4, 0], 0.35, after: 1.15, curves: [spring], to: shackle)
        let come = CAMediaTimingFunction(controlPoints: 0.5, 0, 0.9, 0.6), go = CAMediaTimingFunction(controlPoints: 0.1, 0.4, 0.4, 1)
        for (dot, side, delay) in trackers {
            add("transform.translation.x", [side * 90, 0, side * 64], times: [0, 0.45, 1], 1.3, after: delay, curves: [come, go], repeats: 2, to: dot)
            add("opacity", [0, 1, 0], times: [0, 0.45, 1], 1.3, after: delay, curves: [come, go], repeats: 2, to: dot)
        }
    }
}

final class SetupAlonePage: SetupPage {
    /// The small window's place: the pointer on it brings its sidebar back.
    private final class Reach: PressView {
        var reached: (Bool) -> Void = { _ in }
        override func answered() { reached(hovered) }
        override var acceptsFirstResponder: Bool { false }
        override func mouseDown(with event: NSEvent) { window?.performDrag(with: event) }
        override func isAccessibilityElement() -> Bool { false }
        override func draw(_ dirtyRect: NSRect) {}
    }
    init(_ model: ImportFlowModel, reached: @escaping (Bool) -> Void) {
        super.init(model, "alone")
        let reach = Reach(frame: NSRect(x: 290, y: 70, width: 700, height: 440))
        reach.reached = reached
        add(reach, delay: 0)
        words("Just the page", "The sidebar folds away, and comes back when you reach for it.", top: 540)
    }
    required init?(coder: NSCoder) { fatalError() }
}

final class SetupPickPage: SetupPage {
    init(_ model: ImportFlowModel, hover: @escaping (SetupStage.Hover) -> Void) {
        super.init(model, "pick")
        words("Bring your browser along", "Pick the one you use now.", top: 100, size: 46)
        let grid = SetupBrowsers(count: model.sources.count)
        for (i, source) in model.sources.enumerated() {
            add(SetupBrowser(source.name, index: i, at: grid.places[i], step: grid.step, hover: hover) { model.bring(from: source) }, delay: 0.08 + Double(i) * 0.022)
        }
    }
    required init?(coder: NSCoder) { fatalError() }
}

/// What of the picked browser comes over: cards to turn on and off, or what has to happen before there are any.
final class SetupBringPage: SetupPage {
    enum Content: Equatable {
        case loading, access, file
        case message(String, String)
        case cards([ImportCard.Kind])
    }
    private var cards: [(kind: ImportCard.Kind, view: SetupPartCard)] = []
    private var chips: SetupChips?
    private var drop: ImportDropBox?
    private let spinner = NSProgressIndicator()

    static func content(_ model: ImportFlowModel) -> Content {
        let name = model.source?.name ?? ""
        if model.needsFullDiskAccess { return .access }
        if model.source?.needsExportedFile == true { return .file }
        if let error = model.loadError { return .message("Couldn’t read \(name)", error) }
        guard let offer = model.offer else { return .loading }
        let cards = model.cards
        guard cards.isEmpty else { return .cards(cards.map(\.kind)) }
        let unreadable = model.plan?.skipped.contains { $0.reason == .unreadable } == true
        return .message("Nothing to bring over", unreadable ? "Hash couldn’t read \(offer.browser)’s files." : "\(offer.browser) has nothing Hash can use.")
    }
    static func name(_ model: ImportFlowModel) -> String { "bring \(model.source?.id ?? "") \(content(model))" }

    init(_ model: ImportFlowModel) {
        super.init(model, Self.name(model))
        let browser = model.source?.name ?? "", top: CGFloat = 214
        switch Self.content(model) {
        case .loading:
            words("What should come over?", "From \(browser) to Hash, without leaving your Mac.", top: top, size: 46)
            spinner.style = .spinning
            spinner.frame = NSRect(x: 624, y: 436, width: 32, height: 32)
            spinner.startAnimation(nil)
            // One that is read at once needs no spinner.
            add(spinner, delay: 0.5)
        case .access: words("Let Hash read \(browser)", "Turn on Hash in Full Disk Access, then come back.", top: top, size: 46)
        case .message(let title, let line): words(title, line, top: top, size: 46)
        case .file:
            let safari = model.source?.kind == .safari
            words(safari ? "Export from Safari" : "Bring your bookmarks",
                  safari ? "In Safari, choose File, then Export Browsing Data to File." : "Export them from any browser as an HTML file.", top: top, size: 46)
            let box = ImportDropBox(model)
            box.frame = NSRect(x: 360, y: 372, width: 560, height: 196)
            drop = box
            add(box, order: 4)
        case .cards(let kinds):
            words("What should come over?", "From \(browser) to Hash, without leaving your Mac.", top: top, size: 46)
            for (i, kind) in kinds.enumerated() {
                let name = kind == .spaces ? ImportPart.spaces.title : kind == .passwords ? ImportPart.passwords.title : ImportPart.extensions.title
                let card = SetupPartCard(kind, name: name, middle: 640 + (CGFloat(i) - CGFloat(kinds.count - 1) / 2) * 252) {
                    if let now = model.cards.first(where: { $0.kind == kind }) { model.flip(now) }
                }
                cards.append((kind, card))
                add(card, order: 3)
            }
            if kinds.contains(.extensions) {
                let chips = SetupChips(model.extensions.map(\.name)) { model.toggle(extension: model.extensions[$0].id) }
                self.chips = chips
                add(chips, order: 6)
            }
        }
    }
    required init?(coder: NSCoder) { fatalError() }

    override func refresh() {
        let now = model.cards
        for (kind, view) in cards { if let card = now.first(where: { $0.kind == kind }) { view.show(card) } }
        chips?.show(model.extensions.map { model.pickedExtensions.contains($0.id) })
        drop?.refresh()
    }
}

/// While it comes over, and once it is over.
final class SetupRunPage: SetupPage {
    private var said: (title: SetupText, line: SetupText)!
    private var left: SetupLink!
    private var popover: NSPopover?

    static func name(_ model: ImportFlowModel) -> String { model.isRunning ? "running" : "over \(model.run?.failed?.part.rawValue ?? "")" }

    init(_ model: ImportFlowModel) {
        super.init(model, Self.name(model))
        said = words(model.run?.title ?? "", model.run?.detail ?? "", top: 540)
        guard let out = model.run?.leftOut, !out.isEmpty else { return }
        left = SetupLink("Show What Stayed") { [weak self] in self?.showLeft(out) }
        left.setFrameOrigin(NSPoint(x: 640 - left.frame.width / 2, y: 640))
        add(left, order: 3)
    }
    required init?(coder: NSCoder) { fatalError() }
    override func refresh() {
        // On its way out it keeps its words.
        guard isCurrent, let run = model.run else { return }
        said.title.text = run.title
        said.line.text = run.detail
    }
    private func showLeft(_ out: [ImportSkip]) {
        let p = NSPopover()
        p.behavior = .transient
        p.contentViewController = NSHostingController(rootView: SkippedList(report: ImportReport(.tabs, skipped: out)))
        p.show(relativeTo: left.bounds, of: left, preferredEdge: .minY)
        popover = p
    }
}

final class SetupOptionsPage: SetupPage {
    private var choices: [(view: SetupChoice, isOn: () -> Bool, login: Bool)] = []

    init(_ model: ImportFlowModel) {
        super.init(model, "setup")
        words("Set up Hash", "You can change these in Settings.", top: 108, size: 46)
        var rows: [(String, String, () -> SetupScene, () -> Bool, (Bool) -> Void)] = []
        if model.offersDefaultBrowser { rows.append(("Default browser", "Links open in Hash", { SetupLinksScene() }, { model.makeDefault }, { model.makeDefault = $0 })) }
        rows.append(("Open at login", "Ready when your Mac starts", { SetupLoginScene(model.pictured) }, { model.launchAtLogin }, { model.launchAtLogin = $0 }))
        rows.append(("Block ads", "With the AdAway list", { SetupAdsScene() }, { model.blocksAds }, { model.blocksAds = $0 }))
        rows.append(("Block trackers", "With Anudeep’s Blacklist", { SetupTrackersScene() }, { model.blocksTrackers }, { model.blocksTrackers = $0 }))
        for (i, row) in rows.enumerated() {
            let choice = SetupChoice(row.0, row.1, scene: row.2(), middle: 640 + (CGFloat(i) - CGFloat(rows.count - 1) / 2) * 248, set: row.4)
            choices.append((choice, row.3, row.0 == "Open at login"))
            add(choice, order: 2 + Double(i))
        }
    }
    required init?(coder: NSCoder) { fatalError() }
    override func refresh() { for c in choices { c.view.show(c.isOn(), error: c.login ? model.setupError : nil) } }
    override func enter(back: Bool) { choices.forEach { $0.view.enter() } }
}

final class SetupPinsPage: SetupPage {
    private var cards: [(logo: String, view: SetupPinCard)] = []

    static func name(_ model: ImportFlowModel) -> String { "pins \(model.pinCandidates.map(\.logo))" }
    init(_ model: ImportFlowModel) {
        super.init(model, Self.name(model))
        words("Pin your favorites", "They stay at the top of the sidebar.", top: 108, size: 46)
        for (i, pin) in model.pinCandidates.enumerated() {
            let card = SetupPinCard(pin, index: i) { model.toggle(pin: pin.logo) }
            cards.append((pin.logo, card))
            add(card, order: 1.5 + Double(i) * 0.5)
        }
    }
    required init?(coder: NSCoder) { fatalError() }
    override func refresh() { for (logo, view) in cards { view.isOn = model.pickedPins.contains(logo) } }
}

final class SetupColorPage: SetupPage {
    private let colors: SetupColors
    init(_ model: ImportFlowModel) {
        colors = SetupColors { model.choose($0) }
        super.init(model, "color")
        words("Pick your color", "It tints the window. Every profile can have its own.", top: 80, size: 46)
        add(colors, order: 3)
    }
    required init?(coder: NSCoder) { fatalError() }
    override func refresh() { colors.show(model.color) }
}

final class SetupAddressPage: SetupPage {
    private var options: [(place: AddressBarPlacement, view: SetupOption)] = []
    init(_ model: ImportFlowModel) {
        super.init(model, "address")
        words("Where should the address bar go?", "You can move it later in Settings.", top: 80, size: 46)
        let row = FlippedView(frame: NSRect(x: 460, y: 624, width: 360, height: 44))
        for (i, place) in [AddressBarPlacement.toolbar, .sidebar].enumerated() {
            let option = SetupOption(place.title, x: CGFloat(i) * 184) { model.addressBar = place }
            options.append((place, option))
            row.addSubview(option)
        }
        row.setAccessibilityElement(true)
        row.setAccessibilityRole(.radioGroup)
        row.setAccessibilityLabel("Address bar")
        add(row, order: 3)
    }
    required init?(coder: NSCoder) { fatalError() }
    override func refresh() { for (place, view) in options { view.isOn = place == model.addressBar } }
}

final class SetupReadyPage: SetupPage {
    init(_ model: ImportFlowModel) {
        super.init(model, "ready")
        words("Hash is ready", "Everything is set up the way you picked.", top: 398, size: 76, order: 8)
        let open = FlatButton(model.endTitle, key: "↩", kind: .main, size: .setup) { model.proceed() }
        open.frame = NSRect(x: 534, y: 572, width: 212, height: 48)
        add(open, order: 12)
    }
    required init?(coder: NSCoder) { fatalError() }
}

extension ButtonSize {
    static let setup = ButtonSize(height: 48, padding: 16, font: 15, icon: 17, gap: 10, corner: 10)
}
