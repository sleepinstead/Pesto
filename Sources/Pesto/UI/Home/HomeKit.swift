import AppKit
import QuartzCore

/// The home page's motion: springs on Core Animation (PestoCore HomeMotion), none under Reduce Motion.
@MainActor
enum HomeAnim {
    static var reduceMotion: Bool { NSWorkspace.shared.accessibilityDisplayShouldReduceMotion }

    /// `keyPath` of `layer` becomes `to`, on `spring` from what shows now (or from `from`), `delay` seconds after `at`
    /// (CACurrentMediaTime's clock) or after now.
    static func spring(_ layer: CALayer?, _ keyPath: String, to: Any, from: Any? = nil, _ s: HomeMotion.Spring = HomeMotion.smooth,
                       delay: Double = 0, at start: CFTimeInterval? = nil, key: String? = nil) {
        guard let layer else { return }
        let shown = from ?? layer.presentation()?.value(forKeyPath: keyPath) ?? layer.value(forKeyPath: keyPath)
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        layer.setValue(to, forKeyPath: keyPath)
        CATransaction.commit()
        guard !reduceMotion, layer.delegate == nil || (layer.delegate as? NSView)?.window != nil else { return }
        let a = CASpringAnimation(keyPath: keyPath)
        a.mass = 1
        a.stiffness = s.stiffness
        a.damping = s.damping
        a.fromValue = shown
        a.toValue = to
        a.duration = HomeMotion.settle(s)
        if delay > 0 || start != nil {
            a.beginTime = layer.convertTime(start ?? CACurrentMediaTime(), from: nil) + delay
            a.fillMode = .backwards
        }
        layer.add(a, forKey: key ?? keyPath)
    }

    /// A transform that scales `s` about the centre of a `size` layer whose anchor AppKit keeps at its corner, then
    /// moves it `dx`, `dy` in the superlayer's coordinates.
    static func transform(size: CGSize, scale s: CGFloat = 1, dx: CGFloat = 0, dy: CGFloat = 0) -> CATransform3D {
        let cx = size.width / 2, cy = size.height / 2
        var t = CATransform3DMakeTranslation(cx + dx, cy + dy, 0)
        t = CATransform3DScale(t, s, s, 1)
        return CATransform3DTranslate(t, -cx, -cy, 0)
    }

    /// Whether +y goes down the screen in `layer`'s own coordinates (AppKit flips some layers for flipped views).
    static func yDown(_ layer: CALayer?) -> Bool { layer?.contentsAreFlipped() ?? false }

    /// The view's layer to `scale`/`dx`/`dy` on `spring`.
    static func move(_ view: NSView, scale: CGFloat = 1, dx: CGFloat = 0, dy: CGFloat = 0, _ s: HomeMotion.Spring = HomeMotion.smooth,
                     delay: Double = 0, from: CATransform3D? = nil, at start: CFTimeInterval? = nil) {
        guard let layer = view.layer else { return }
        // +dy is down the screen, whichever way the superlayer counts.
        let flip: CGFloat = yDown(view.superview?.layer) ? 1 : -1
        let t = transform(size: view.bounds.size, scale: scale, dx: dx, dy: dy * flip)
        spring(layer, "transform", to: NSValue(caTransform3D: t), from: from.map { NSValue(caTransform3D: $0) }, s, delay: delay, at: start)
    }

    static func fade(_ view: NSView, to alpha: Float, _ s: HomeMotion.Spring = HomeMotion.smooth, delay: Double = 0, from: Float? = nil,
                     at start: CFTimeInterval? = nil) {
        spring(view.layer, "opacity", to: alpha, from: from, s, delay: delay, at: start)
    }

    /// The transform a view would have offset by `dx`, `dy` and scaled by `scale`, for a `from:`.
    static func offset(_ view: NSView, scale: CGFloat = 1, dx: CGFloat = 0, dy: CGFloat = 0) -> CATransform3D {
        let flip: CGFloat = yDown(view.superview?.layer) ? 1 : -1
        return transform(size: view.bounds.size, scale: scale, dx: dx, dy: dy * flip)
    }
}

/// The search every design shares: the window's own command bar (its controller, its field, its rows), drawn in the
/// page instead of a panel over it. The design puts `field` where its search sits and `list` where the rows go, and
/// hears `onRows` when the number of rows in view changes so it can grow.
@MainActor
final class HomeSearch {
    let controller: CommandBarController
    let text: CommandTextField
    let list: CommandBarList
    var field: NSTextField { text.field }
    /// The rows in view changed: (count, scoped).
    var onRows: ((Int) -> Void)?
    private(set) var rows = 0
    private var listHeight: CGFloat = 0
    private var live = false

    init(controller: CommandBarController, favicons: FaviconCache) {
        self.controller = controller
        text = CommandTextField(controller: controller)
        list = CommandBarList(controller: controller, favicons: favicons)
    }

    func setFont(size: CGFloat, weight: NSFont.Weight = .medium) {
        field.font = .systemFont(ofSize: size, weight: weight)
        field.placeholderAttributedString = NSAttributedString(string: controller.placeholder, attributes: [
            .font: NSFont.systemFont(ofSize: size, weight: weight),
            .foregroundColor: NSColor(white: 0.5, alpha: 0.75),
        ])
    }

    func start() {
        live = true
        sync()
    }

    func stop() {
        live = false
        list.clear()
        rows = 0
    }

    /// Everything of the bar the field and the rows draw from; nil once the search stopped, which ends the watch.
    private struct Seen: Equatable {
        var open: Bool, mode: CommandBarMode, query: String, items: [Suggestion], completion: String?, selected: Int
        var fieldText: String, fieldVersion: Int, fieldSelected: Bool, allowCompletion: Bool
        var preview: String?, previewVersion: Int, placeholder: String, scope: CommandBarScope?
    }

    private func sync() {
        observeChanges(of: { [weak self] () -> Seen? in
            guard let self, self.live else { return nil }
            let c = self.controller
            return Seen(open: c.isOpen, mode: c.mode, query: c.query, items: c.result.items, completion: c.result.inlineCompletion,
                        selected: c.selectedIndex, fieldText: c.fieldText, fieldVersion: c.fieldTextVersion,
                        fieldSelected: c.fieldTextSelected, allowCompletion: c.allowCompletion, preview: c.previewText,
                        previewVersion: c.previewVersion, placeholder: c.placeholder, scope: c.scope)
        }) { [weak self] seen in
            if seen != nil { self?.apply() }
        }
    }

    private func apply() {
        guard controller.isOpen else { return }
        text.update()
        list.effectiveAppearance.performAsCurrentDrawingAppearance { list.apply() }
        if list.shownRows != rows || list.fullHeight != listHeight {
            rows = list.shownRows
            listHeight = list.fullHeight
            onRows?(rows)
        }
    }
}

/// What every design's site is: a click opens it (⌘ or a middle click behind), a right-click offers Open in New Tab,
/// Copy Link, and (where the design lets the row be edited) Edit…, Pin, Move Left and Right, Remove and Add Website…; it
/// presses down and springs back. The design draws it: `onState` hears hover and press.
class HomeSiteControl: NSView {
    let site: FrequentSites.Site
    var onOpen: ((NSEvent.ModifierFlags) -> Void)?
    var onHide: (() -> Void)?
    /// Pin or unpin it; nil leaves Pin out of its menu.
    var onPin: (() -> Void)?
    var pinned = false
    /// Edit…: its address and name; nil leaves it out.
    var onEdit: (() -> Void)?
    /// Move Left (-1) and Move Right (+1), each offered where the row goes on that way; nil leaves both out.
    var onMove: ((Int) -> Void)?
    var canMove: () -> (left: Bool, right: Bool) = { (false, false) }
    /// Add Website… from a card as from the page; nil leaves it out.
    var onAddWebsite: (() -> Void)?
    private(set) var hovered = false
    private(set) var pressed = false
    /// How far a press goes down (1: not at all).
    var pressScale: CGFloat = HomeMotion.pressScale
    /// What the press scales: the whole control unless the design says.
    weak var pressTarget: NSView?
    /// How far the target rises under the pointer.
    var hoverLift: CGFloat = 0
    /// False while the design has put it out of reach (faded behind the search's rows): clicks go past it.
    var clickable = true { didSet { setAccessibilityElement(clickable) } }
    /// A drag past a few points picks it up: `onDrag` hears it begin, move and end, the pointer in the superview's
    /// coordinates, and the click doesn't open it. Nil: it only clicks.
    enum DragPhase { case began, moved, ended }
    var onDrag: ((DragPhase, NSPoint) -> Void)?
    /// Picked up and following the pointer: a little bigger, with its hover look.
    private(set) var lifted = false
    private var downAt: NSPoint?
    private var dragging = false

    init(site: FrequentSites.Site) {
        self.site = site
        super.init(frame: .zero)
        wantsLayer = true
        toolTip = site.host
        setAccessibilityElement(true)
        setAccessibilityRole(.button)
        setAccessibilityLabel(site.title)
    }

    required init?(coder: NSCoder) { fatalError() }
    override var isFlipped: Bool { true }
    override func hitTest(_ point: NSPoint) -> NSView? { clickable ? super.hitTest(point) : nil }

    /// The design's look for hover and press.
    func stateChanged() {}

    private func set(hovered h: Bool, pressed p: Bool) {
        let pressChanged = p != pressed
        guard h != hovered || pressChanged else { return }
        hovered = h
        pressed = p
        if let t = pressTarget ?? self as NSView? {
            let spring = pressChanged ? (p ? HomeMotion.press : HomeMotion.release) : HomeMotion.snappy
            HomeAnim.move(t, scale: p ? pressScale : 1, dy: h && !p ? -hoverLift : 0, spring)
        }
        stateChanged()
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        // From the pointer, also when it is already inside (bug-1546, bug-2110).
        trackPointer(options: [.activeInKeyWindow, .inVisibleRect])
    }

    /// The page went (a click opened the site) or came back (the next New Tab): AppKit sends no mouseExited or
    /// mouseEntered then, so the site takes the pointer's word where it is now (bug-2110).
    override func viewDidHide() {
        super.viewDidHide()
        set(hovered: false, pressed: false)
    }
    override func viewDidUnhide() {
        super.viewDidUnhide()
        recheckPointer()
    }
    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        recheckPointer()
    }

    override func mouseEntered(with event: NSEvent) { set(hovered: true, pressed: pressed) }
    override func mouseExited(with event: NSEvent) { set(hovered: false, pressed: false) }
    override func mouseDown(with event: NSEvent) {
        downAt = event.locationInWindow
        set(hovered: true, pressed: true)
    }
    override func mouseDragged(with event: NSEvent) {
        let p = superview?.convert(event.locationInWindow, from: nil) ?? .zero
        if !dragging, let d = downAt, onDrag != nil, hypot(event.locationInWindow.x - d.x, event.locationInWindow.y - d.y) > 4 {
            dragging = true
            set(hovered: false, pressed: false)
            onDrag?(.began, p)
        }
        if dragging { onDrag?(.moved, p); return }
        set(hovered: hovered, pressed: bounds.contains(convert(event.locationInWindow, from: nil)))
    }
    /// Picks it up or puts it down: bigger and lit while it follows the pointer.
    func lift(_ on: Bool) {
        guard on != lifted else { return }
        lifted = on
        if let t = pressTarget ?? self as NSView? { HomeAnim.move(t, scale: on ? 1.08 : 1, on ? HomeMotion.snappy : HomeMotion.release) }
        stateChanged()
    }
    override func mouseUp(with event: NSEvent) {
        downAt = nil
        if dragging {
            dragging = false
            onDrag?(.ended, superview?.convert(event.locationInWindow, from: nil) ?? .zero)
            return
        }
        let inside = bounds.contains(convert(event.locationInWindow, from: nil))
        let was = pressed
        set(hovered: inside, pressed: false)
        if was, inside { onOpen?(event.modifierFlags) }
    }
    override func otherMouseUp(with event: NSEvent) {
        if event.buttonNumber == 2 { onOpen?(.command) }
    }
    override func accessibilityPerformPress() -> Bool { onOpen?([]); return true }

    override func menu(for event: NSEvent) -> NSMenu? { siteMenu() }

    func siteMenu() -> NSMenu {
        let menu = NSMenu()
        func add(_ title: String, _ action: Selector, enabled: Bool = true) {
            let item = NSMenuItem(title: title, action: enabled ? action : nil, keyEquivalent: "")
            item.target = self
            item.isEnabled = enabled
            menu.addItem(item)
        }
        menu.autoenablesItems = false
        add("Open in New Tab", #selector(openBehind))
        add("Copy Link", #selector(copyLink))
        menu.addItem(.separator())
        if onEdit != nil { add("Edit…", #selector(edit)) }
        if onPin != nil { add(pinned ? "Unpin from Home Page" : "Pin to Home Page", #selector(pin)) }
        if onMove != nil {
            let room = canMove()
            add("Move Left", #selector(moveCardLeft), enabled: room.left)
            add("Move Right", #selector(moveCardRight), enabled: room.right)
        }
        if menu.items.last?.isSeparatorItem == false { menu.addItem(.separator()) }
        add(onEdit != nil ? "Remove “\(site.title)”" : "Hide “\(site.title)”", #selector(hide))
        if onAddWebsite != nil {
            menu.addItem(.separator())
            add("Add Website…", #selector(addWebsite))
        }
        return menu
    }

    @objc private func edit() { onEdit?() }
    @objc private func moveCardLeft() { onMove?(-1) }
    @objc private func moveCardRight() { onMove?(1) }
    @objc private func addWebsite() { onAddWebsite?() }
    @objc private func openBehind() { onOpen?(.command) }
    @objc private func copyLink() {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(CleanURL.withoutTrackers(site.url), forType: .string)
    }
    @objc private func hide() { onHide?() }
    @objc private func pin() { onPin?() }
}

/// A site's favicon, or its first letter on a soft square when there is none.
final class HomeSiteIcon: NSView {
    var icon: NSImage? { didSet { show() } }
    var letterColor: NSColor = .secondaryLabelColor { didSet { letter.textColor = letterColor } }
    var letterSize: CGFloat = 18 { didSet { letter.font = .systemFont(ofSize: letterSize, weight: .semibold); needsLayout = true } }
    /// The surface under it: a colourless mark that would vanish there (GitHub's white octocat on Light, its black one on
    /// Dark) is drawn by its shape instead, as the bar's rows do (bug-755, bug-2299); nil leaves it as it is.
    var onDark: Bool? { didSet { if onDark != oldValue { show() } } }
    private let image = NSImageView()
    private let letter = NSTextField(labelWithString: "")

    init(site: FrequentSites.Site, icon: NSImage?) {
        self.icon = icon
        super.init(frame: .zero)
        wantsLayer = true
        image.imageScaling = .scaleProportionallyUpOrDown
        image.wantsLayer = true
        image.layer?.cornerRadius = 4
        image.layer?.cornerCurve = .continuous
        image.layer?.masksToBounds = true
        addSubview(image)
        letter.alignment = .center
        letter.font = .systemFont(ofSize: letterSize, weight: .semibold)
        letter.stringValue = site.title.first.map { String($0).uppercased() } ?? "•"
        addSubview(letter)
        show()
    }

    required init?(coder: NSCoder) { fatalError() }
    override var isFlipped: Bool { true }

    private func show() {
        if let icon, let onDark, FaviconMarks.vanishes(icon, dark: onDark) {
            image.image = FaviconMarks.template(of: icon)
            image.contentTintColor = NSColor(white: onDark ? 1 : 0, alpha: 0.8)
        } else {
            image.image = icon
            image.contentTintColor = nil
        }
        image.isHidden = icon == nil
        letter.isHidden = icon != nil
    }

    override func layout() {
        super.layout()
        image.frame = bounds
        let lh = ceil(letter.intrinsicContentSize.height)
        letter.frame = NSRect(x: 0, y: (bounds.height - lh) / 2, width: bounds.width, height: lh)
    }
}

/// What the page tells its design, and what the design gives back.
@MainActor
protocol HomeDesignHost: AnyObject {
    var favicons: FaviconCache { get }
    func designSearch()
    func designOpen(_ site: FrequentSites.Site, _ mods: NSEvent.ModifierFlags)
    func designHide(_ site: FrequentSites.Site)
    /// What the extras (PestoCore HomeExtra) show, gathered now.
    func designExtras() -> HomeExtrasData
    func designExtra(_ action: HomeExtraAction)
    /// The space's background (bug-1684), for the corner button's Background menu.
    func designBackground() -> HomeBackground?
}

/// The home page's drawing (RiseHomeView). The page owns the search and the sites; the design lays them out, draws them
/// and moves them.
class HomeDesignView: NSView {
    weak var host: HomeDesignHost?
    var light = true { didSet { if light != oldValue { restyle() } } }
    /// The space's colours, lightest first is not assumed: as the theme lists them.
    var palette: [NSColor] = [] { didSet { if palette != oldValue { paletteChanged() } } }
    /// The card's ground as drawn (PestoCore HomePage.ground): what the space's colour as text has to read on.
    var ground: ColorContrast.RGB = (0.5, 0.5, 0.5) { didSet { if ground != oldValue { restyle() } } }
    /// HomeMark.vivid: a grey, black or white space stays neutral rather than turning red.
    static func vivid(_ color: NSColor) -> NSColor {
        let c = color.usingColorSpace(.sRGB) ?? .systemBlue
        let v = HomeMark.vivid(red: Double(c.redComponent), green: Double(c.greenComponent), blue: Double(c.blueComponent))
        return NSColor(hue: v.hue, saturation: v.saturation, brightness: v.brightness, alpha: 1)
    }
    var sites: [FrequentSites.Site] = [] { didSet { if sites != oldValue { sitesChanged() } } }
    /// The search while it is open in the page.
    private(set) var search: HomeSearch?

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
    }

    required init?(coder: NSCoder) { fatalError() }
    override var isFlipped: Bool { true }

    /// Where the search sits, in this view (the bar's box, for the debug readout and a click).
    var searchFrame: NSRect { .zero }
    /// The site controls on screen, in order.
    var siteControls: [HomeSiteControl] { [] }

    func restyle() {}
    func paletteChanged() { restyle() }
    func sitesChanged() {}
    /// The page came on screen (first time for this tab: `first`): play what plays in.
    func appear(first: Bool) {}
    /// The extras' content or which are on changed.
    func extrasChanged() {}
    /// The search opened in the page: put its field and list in.
    func searchBegan(_ search: HomeSearch) { self.search = search }
    /// It closed.
    func searchEnded() { search = nil }

    func refreshIcons() {
        for c in siteControls { (c as? HomeIconRefreshing)?.refreshIcon(host?.favicons.image(for: c.site.url)) }
    }

    func makeControl<T: HomeSiteControl>(_ make: (FrequentSites.Site, NSImage?) -> T, site: FrequentSites.Site) -> T {
        let c = make(site, host?.favicons.image(for: site.url))
        c.onOpen = { [weak self] mods in self?.host?.designOpen(site, mods) }
        c.onHide = { [weak self] in self?.host?.designHide(site) }
        return c
    }
}

@MainActor
protocol HomeIconRefreshing { func refreshIcon(_ image: NSImage?) }

/// A click target that opens the search: the resting search surface of a design.
final class HomeSearchTarget: NSView {
    var onClick: (() -> Void)?
    var onHover: ((Bool) -> Void)?
    override var isFlipped: Bool { true }
    override func mouseDown(with event: NSEvent) { onClick?() }
    override func resetCursorRects() { addCursorRect(bounds, cursor: .iBeam) }
    override func accessibilityPerformPress() -> Bool { onClick?(); return true }
    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        for a in trackingAreas { removeTrackingArea(a) }
        addTrackingArea(NSTrackingArea(rect: bounds, options: [.mouseEnteredAndExited, .activeInKeyWindow, .inVisibleRect], owner: self))
    }
    override func mouseEntered(with event: NSEvent) { onHover?(true) }
    override func mouseExited(with event: NSEvent) { onHover?(false) }
}

/// A site clicked on the page kept its hover look when the page came back with the pointer elsewhere: it set its hover only
/// from mouseEntered and mouseExited, and the page went before the mouseExited came (bug-2110). It takes the pointer's word
/// where it is now, as the page's search rows do (bug-1765). Not while pressed or carried: the press and the drag have the
/// pointer.
extension HomeSiteControl: PointerHovering {
    var pointerHovered: Bool { hovered }
    var pointerHoverNeedsActiveApp: Bool { true }
    func pointerHoverChecked(_ inside: Bool) {
        guard !pressed, !dragging, !lifted, inside != hovered else { return }
        set(hovered: inside, pressed: false)
    }
}

/// A plain container that lays out top-down, as the page does.
final class HomeFlippedView: NSView {
    override var isFlipped: Bool { true }
}
