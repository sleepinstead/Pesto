import AppKit
import QuartzCore

/// Pesto's toast: every short confirmation, one at a time at the top right of its window. A card like a dialog's with a
/// tile that says how it went (PestoCore `ToastMessage`), a key or a button where there is one. It drops from the window's
/// top edge, stays 5 s (as long as the pointer is on it) and leaves the way it came; a swipe or a drag up sends it away.
///
/// Two child windows: `panel` draws and never takes the mouse, so its shadow and the room it drops through don't catch a
/// click meant for the page; `touch`, just the toast's own frame, takes the clicks.
@MainActor
final class PestoToast {
    struct Action {
        let title: String
        /// A symbol alone instead of the title, which VoiceOver still says.
        var symbol: String?
        var kind = ButtonKind.grey
        /// On a toast that stays: this button is its answer, so the toast goes with it. Any other leaves it up.
        var answers = false
        /// Given the button to hang a menu from; the toast stays up under it.
        var anchored: ((NSView, NSRect) -> Void)?
        var run: () -> Void = {}

        init(_ title: String, symbol: String? = nil, kind: ButtonKind = .grey, answers: Bool = false,
             anchored: ((NSView, NSRect) -> Void)? = nil, run: @escaping () -> Void = {}) {
            self.title = title
            self.symbol = symbol
            self.kind = kind
            self.answers = answers
            self.anchored = anchored
            self.run = run
        }

        /// The macOS share menu for the address, from the button.
        static func share(_ url: String) -> Action {
            Action("Share", symbol: "square.and.arrow.up", anchored: { view, rect in
                guard let u = SerializedURL.parse(url) else { return }
                NSSharingServicePicker(items: [u]).show(relativeTo: rect, of: view, preferredEdge: .maxY)
            })
        }

        var face: ButtonFace { symbol == nil ? ButtonFace(title: title, kind: kind) : ButtonFace(symbol: symbol, kind: kind) }
    }

    /// How long a toast stays after its last message.
    static let visibleFor: TimeInterval = 5
    static let drop: TimeInterval = 0.42
    static let leave: TimeInterval = 0.2
    static let close = "Close"
    /// Room at the toast's left and under it for its shadow.
    static let room: CGFloat = 36, under: CGFloat = 48

    private let panel = PestoToast.child(takesMouse: false)
    private let touch = PestoToast.child(takesMouse: true)
    /// Drops and leaves, inside the panel, which ends at the window's edges.
    private let mover = NSView()
    private let shadow = ToastShadow()
    private let ground = GlassGround(corner: ToastLayout.corner)
    private let face = ToastFace()
    private let hits = ToastTouch()

    private var hide: DispatchWorkItem?
    /// Which showing this is: a toast shown again while the last one leaves isn't taken away with it.
    private var turn = 0
    private var swipe = ToastSwipe()
    /// From its place to past the window's top edge.
    private var travel: CGFloat = 0
    private var buttons: [Action] = []
    private var onClose: (() -> Void)?
    private var onTap: (() -> Void)?

    private(set) var isShown = false
    /// What the toast says now, nil when it is gone.
    var message: ToastMessage? { isShown ? face.message : nil }
    /// The whole toast is a button (the new tab's opens it).
    var isTappable: Bool { isShown && onTap != nil }
    /// The toast on the screen, at rest.
    var frame: NSRect { touch.frame }
    /// The buttons' titles, for a test and VoiceOver.
    var buttonTitles: [String] { isShown ? buttons.map(\.title) : [] }

    init() {
        guard let stage = panel.contentView else { return }
        stage.wantsLayer = true
        for view in [mover, shadow, face] { view.wantsLayer = true }
        stage.addSubview(mover)
        mover.addSubview(shadow)
        mover.addSubview(ground)
        mover.addSubview(face)
        touch.contentView = hits
        hits.partAt = { [weak self] in self?.face.part(at: $0) }
        hits.onHover = { [weak self] part, pressed in self?.hovered(part, pressed: pressed) }
        hits.onPress = { [weak self] in self?.swipe.begin() }
        hits.onDrag = { [weak self] right, up in self?.dragged(right: right, up: up) ?? false }
        hits.onClick = { [weak self] in self?.clicked($0) }
        hits.onScroll = { [weak self] in self?.scrolled($0) }
    }

    private static func child(takesMouse: Bool) -> NSPanel {
        let panel = NSPanel(contentRect: NSRect(x: 0, y: 0, width: 100, height: ToastLayout.height), styleMask: [.borderless, .nonactivatingPanel],
                            backing: .buffered, defer: false)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.ignoresMouseEvents = !takesMouse
        panel.hidesOnDeactivate = false
        panel.animationBehavior = .none
        return panel
    }

    /// Shows `message` at the top right of `window`, beside `page` when a sidebar is at the right (window coordinates).
    /// `onClose`: the toast stays until its ✕ is pressed (which tells this) or an answering button is: something Pesto has
    /// to be sure the user saw. `onTap`: a click anywhere on it runs this, and it goes.
    func show(_ message: ToastMessage, action: Action? = nil, page: NSRect, in window: NSWindow, onClose: (() -> Void)? = nil,
              onTap: (() -> Void)? = nil) {
        let change = isShown && touch.parent === window ? ToastChange.from(face.message, to: message) : .drop
        self.onClose = onClose
        self.onTap = action == nil ? onTap : nil
        buttons = [action, onClose == nil ? nil : Action(Self.close, symbol: "xmark", kind: .quiet)].compactMap { $0 }
        face.message = message
        face.buttons = buttons.map(\.face)
        face.opens = self.onTap != nil
        hits.opens = face.opens
        turn += 1
        isShown = true
        place(page: page, in: window)
        for child in [panel, touch] where child.parent !== window {
            child.parent?.removeChildWindow(child)
            window.addChildWindow(child, ordered: .above)
        }
        move(change)
        hits.speak(message.spoken, buttons: buttons.enumerated().map { i, b in (b.title, face.layoutNow.buttons[i], { [weak self] in self?.clicked(.button(i)) }) },
                   tap: self.onTap == nil ? nil : { [weak self] in self?.clicked(.whole) })
        NSAccessibility.post(element: window, notification: .announcementRequested,
                             userInfo: [.announcement: message.spoken, .priority: NSAccessibilityPriorityLevel.medium.rawValue])
        scheduleHide()
    }

    /// The window changed its size, or the page its place.
    func follow(page: NSRect, in window: NSWindow) {
        guard isShown, touch.parent === window else { return }
        place(page: page, in: window)
    }

    private func place(page: NSRect, in window: NSWindow) {
        let bounds = NSRect(origin: .zero, size: window.frame.size)
        face.palette = .of(window.effectiveAppearance)
        face.limit = ToastPlacement.limit(page: page, window: bounds)
        let size = NSSize(width: face.layoutNow.width, height: ToastLayout.height)
        let rest = ToastPlacement.frame(size: size, page: page, window: bounds)
        travel = ToastPlacement.travel(from: rest, window: bounds)
        // From the window's top edge down, and to its right edge: the toast drops out of the window's own edge.
        let bottom = max(0, rest.minY - Self.under)
        let area = NSRect(x: rest.minX - Self.room, y: bottom, width: bounds.maxX - rest.minX + Self.room, height: bounds.maxY - bottom)
        panel.setFrame(window.convertToScreen(area), display: false)
        touch.setFrame(window.convertToScreen(rest), display: false)
        mover.frame = NSRect(x: Self.room, y: rest.minY - bottom, width: size.width, height: size.height)
        face.frame = mover.bounds
        shadow.frame = mover.bounds
        ground.frame = mover.bounds
        ground.appearance = window.effectiveAppearance
        shadow.draw(dark: face.palette.isDark)
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        // The window's rounded corner, so the shadow doesn't show outside it.
        let square = window.styleMask.contains(.fullScreen) || !window.styleMask.contains(.titled)
        panel.contentView?.layer?.cornerRadius = square ? 0 : 10
        panel.contentView?.layer?.maskedCorners = .layerMaxXMaxYCorner
        panel.contentView?.layer?.masksToBounds = true
        CATransaction.commit()
        face.needsDisplay = true
    }

    // MARK: Motion

    private var still: Bool { NSWorkspace.shared.accessibilityDisplayShouldReduceMotion }

    private func move(_ change: ToastChange) {
        guard let layer = mover.layer else { return }
        layer.removeAnimation(forKey: "leave")
        guard !still, change != .inPlace else { return }
        let animation = CAKeyframeAnimation(keyPath: "transform.translation.y")
        if change == .hop {
            animation.values = [0, -4, 0]
            animation.duration = 0.22
            animation.timingFunctions = [.init(name: .easeOut), .init(name: .easeInEaseOut)]
        } else {
            let curve = CAMediaTimingFunction(controlPoints: 0.22, 0.8, 0.3, 1)
            animation.values = [travel, -3, 0]
            animation.keyTimes = [0, 0.62, 1]
            animation.duration = Self.drop
            animation.timingFunctions = [curve, curve]
            // A new child window reaches the screen a frame or two late: it starts then.
            animation.beginTime = CACurrentMediaTime() + 0.03
            animation.fillMode = .backwards
        }
        layer.add(animation, forKey: "arrive")
    }

    /// Only while it still says `message`: another toast may have taken its place.
    func dismiss(saying text: String) { if message?.text == text { dismiss() } }

    func dismiss() {
        guard isShown else { return }
        let leaving = forget()
        guard !still, let layer = mover.layer else { return remove(leaving) }
        CATransaction.begin()
        CATransaction.setCompletionBlock { [weak self] in MainActor.assumeIsolated { self?.remove(leaving) } }
        let animation = CABasicAnimation(keyPath: "transform.translation.y")
        animation.fromValue = layer.presentation()?.value(forKeyPath: "transform.translation.y") ?? 0
        animation.toValue = travel
        animation.duration = Self.leave
        animation.timingFunction = CAMediaTimingFunction(controlPoints: 0.5, 0, 0.8, 0.4)
        animation.fillMode = .forwards
        animation.isRemovedOnCompletion = false
        layer.removeAnimation(forKey: "arrive")
        layer.add(animation, forKey: "leave")
        CATransaction.commit()
    }

    /// The window is about to leave full screen: a toast that goes on its time goes now, with no motion. macOS draws the
    /// window's way out with the child windows it still has, and one on its way out showed as a small dark square
    /// (bug-1398). A toast that stays (onClose) stays.
    func windowWillLeaveFullScreen() {
        guard onClose == nil else { return }
        remove(isShown ? forget() : turn)
    }

    /// Gone for everyone who asks and for the mouse; the picture may still be leaving.
    private func forget() -> Int {
        hide?.cancel()
        hide = nil
        onClose = nil
        onTap = nil
        isShown = false
        touch.parent?.removeChildWindow(touch)
        touch.orderOut(nil)
        return turn
    }

    private func remove(_ leaving: Int) {
        guard leaving == turn, !isShown else { return }
        mover.layer?.removeAllAnimations()
        panel.parent?.removeChildWindow(panel)
        panel.orderOut(nil)
    }

    private func scheduleHide() {
        hide?.cancel()
        hide = nil
        guard onClose == nil else { return }
        let work = DispatchWorkItem { [weak self] in self?.dismiss() }
        hide = work
        DispatchQueue.main.asyncAfter(deadline: .now() + Self.visibleFor, execute: work)
    }

    // MARK: Pointer

    private func hovered(_ part: ToastFace.Part?, pressed: Bool) {
        guard isShown else { return }
        face.hot = part
        face.pressed = pressed
        // It stays while the pointer is on it.
        if part != nil { hide?.cancel() } else { scheduleHide() }
    }

    private func dragged(right: CGFloat, up: CGFloat) -> Bool {
        guard isShown, onClose == nil, swipe.move(right: right, up: up) else { return false }
        dismiss()
        return true
    }

    private func scrolled(_ event: NSEvent) {
        guard isShown, onClose == nil else { return }
        switch event.phase {
        case .mayBegin: return
        case .began: swipe.begin()
        case .changed: break
        default: return swipe.end()
        }
        let way = ToastSwipe.fingers(dx: event.scrollingDeltaX, dy: event.scrollingDeltaY, inverted: event.isDirectionInvertedFromDevice)
        if swipe.move(right: way.right, up: way.up) { dismiss() }
    }

    /// A click on `part`, or VoiceOver's press.
    func clicked(_ part: ToastFace.Part) {
        guard isShown else { return }
        switch part {
        case .whole:
            guard let tap = onTap else { return }
            dismiss()
            tap()
        case .button(let i):
            guard buttons.indices.contains(i) else { return }
            let button = buttons[i], closed = onClose
            if let anchored = button.anchored {
                hide?.cancel()
                anchored(hits, face.layoutNow.buttons[i])
                return scheduleHide()
            }
            if button.title == Self.close, button.symbol != nil, let closed {
                dismiss()
                return closed()
            }
            if closed == nil || button.answers { dismiss() }
            button.run()
        }
    }
}

/// The shadow under a toast: one soft drop, and a close one on a light page.
private final class ToastShadow: NSView {
    private let far = CALayer()
    private let near = CALayer()

    override init(frame: NSRect) {
        super.init(frame: frame)
        layer = CALayer()
        wantsLayer = true
        for l in [far, near] { layer?.addSublayer(l) }
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    func draw(dark: Bool) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        let path = CGPath(roundedRect: bounds, cornerWidth: ToastLayout.corner, cornerHeight: ToastLayout.corner, transform: nil)
        for l in [far, near] {
            l.frame = bounds
            l.shadowPath = path
            l.shadowColor = dark ? .black : CGColor(srgbRed: 20 / 255, green: 24 / 255, blue: 34 / 255, alpha: 1)
        }
        far.shadowOffset = CGSize(width: 0, height: -12)
        far.shadowRadius = 16
        far.shadowOpacity = dark ? 0.42 : 0.18
        // On dark it is a line round the card's edge.
        near.shadowOffset = CGSize(width: 0, height: dark ? 0 : -2)
        near.shadowRadius = dark ? 1 : 4
        near.shadowOpacity = dark ? 0.6 : 0.08
        CATransaction.commit()
    }
}

/// What stands on the toast's card, drawn.
final class ToastFace: NSView {
    enum Part: Equatable { case whole, button(Int) }

    var message = ToastMessage("", .link)
    var buttons: [ButtonFace] = []
    var opens = false
    var palette = DialogPalette.dark
    var limit = ToastLayout.maxWidth
    var hot: Part? { didSet { if hot != oldValue { needsDisplay = true } } }
    var pressed = false { didSet { if pressed != oldValue { needsDisplay = true } } }

    static let font = NSFont.systemFont(ofSize: 13, weight: .semibold)
    static let capFont = NSFont.systemFont(ofSize: 12.5, weight: .semibold)

    override var isFlipped: Bool { true }

    var layoutNow: ToastLayout {
        ToastLayout(text: Draw.width(message.text, Self.font), cap: message.key.map { max(24, Draw.width($0, Self.capFont) + 14) } ?? 0,
                    after: Draw.width(message.after, Self.font), opens: opens, buttons: buttons.map(\.width), limit: limit)
    }

    func part(at point: NSPoint) -> Part? {
        guard bounds.contains(point) else { return nil }
        // Two buttons share the gap between them.
        if let i = layoutNow.buttons.firstIndex(where: { $0.insetBy(dx: -2, dy: -8).contains(point) }) { return .button(i) }
        return .whole
    }

    override func draw(_ dirtyRect: NSRect) {
        let row = layoutNow, title = NSColor(palette.title)
        let lit = opens && hot == .whole
        if lit { Draw.box(bounds, corner: ToastLayout.corner, NSColor(palette.ink, alpha: pressed ? palette.keyOpacity : palette.hoverOpacity)) }
        if let symbol = message.look.symbol {
            Draw.tile(symbol, NSColor(palette.tile(message.look.tile).fill), NSColor(palette.tile(message.look.tile).glyph), in: ToastLayout.tileFrame)
        } else {
            Draw.appIcon(in: ToastLayout.tileFrame)
        }
        Draw.text(message.text, Self.font, title, in: row.text)
        if let key = message.key {
            Draw.box(row.cap, corner: 6, NSColor(palette.ink, alpha: palette.keyOpacity))
            Draw.text(key, Self.capFont, title, in: row.cap, alignment: .center)
            Draw.text(message.after, Self.font, title, in: row.after)
        }
        if opens { Draw.symbol("chevron.right", 11, .bold, NSColor(palette.faint), in: row.chevron) }
        for (i, button) in buttons.enumerated() {
            button.draw(in: row.buttons[i], palette: palette, hovered: hot == .button(i), pressed: pressed && hot == .button(i))
        }
    }
}

/// Takes the toast's clicks without making Pesto active first, and says it to VoiceOver.
final class ToastTouch: NSView {
    var partAt: (NSPoint) -> ToastFace.Part? = { _ in nil }
    var onHover: (_ part: ToastFace.Part?, _ pressed: Bool) -> Void = { _, _ in }
    var onPress: () -> Void = {}
    /// True when the drag sent the toast away: letting go presses nothing.
    var onDrag: (_ right: CGFloat, _ up: CGFloat) -> Bool = { _, _ in false }
    var onClick: (ToastFace.Part) -> Void = { _ in }
    var onScroll: (NSEvent) -> Void = { _ in }
    /// The whole toast is a button: the pointing hand is over it.
    var opens = false
    private var down: ToastFace.Part?
    private var last = NSPoint.zero

    override var isFlipped: Bool { true }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        trackingAreas.forEach(removeTrackingArea)
        addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseEnteredAndExited, .mouseMoved, .cursorUpdate, .activeAlways, .inVisibleRect], owner: self))
    }

    private func point(_ event: NSEvent) -> NSPoint { convert(event.locationInWindow, from: nil) }

    override func mouseEntered(with event: NSEvent) { mouseMoved(with: event) }
    override func mouseMoved(with event: NSEvent) {
        onHover(partAt(point(event)), false)
        cursorUpdate(with: event)
    }
    override func mouseExited(with event: NSEvent) {
        onHover(nil, false)
        if opens { NSCursor.arrow.set() }
    }
    /// The panel never becomes key, so cursor rects don't apply.
    override func cursorUpdate(with event: NSEvent) { if opens { NSCursor.pointingHand.set() } }
    override func scrollWheel(with event: NSEvent) { onScroll(event) }

    override func mouseDown(with event: NSEvent) {
        last = event.locationInWindow
        down = partAt(point(event))
        onPress()
        onHover(down, true)
    }
    override func mouseDragged(with event: NSEvent) {
        let p = event.locationInWindow
        defer { last = p }
        if onDrag(p.x - last.x, p.y - last.y) { return down = nil }
        onHover(partAt(point(event)), partAt(point(event)) == down)
    }
    override func mouseUp(with event: NSEvent) {
        let part = partAt(point(event))
        defer { down = nil }
        onHover(part, false)
        if let part, part == down { onClick(part) }
    }

    func speak(_ words: String, buttons: [(title: String, frame: NSRect, press: () -> Void)], tap: (() -> Void)?) {
        setAccessibilityElement(true)
        setAccessibilityRole(tap == nil ? .group : .button)
        setAccessibilityLabel(words)
        press = tap
        setAccessibilityChildren(buttons.map { title, frame, press in
            let element = ToastButtonElement()
            element.press = press
            element.setAccessibilityRole(.button)
            element.setAccessibilityLabel(title)
            element.setAccessibilityParent(self)
            element.setAccessibilityFrameInParentSpace(NSRect(x: frame.minX, y: bounds.height - frame.maxY, width: frame.width, height: frame.height))
            return element
        })
    }
    private var press: (() -> Void)?
    override func accessibilityPerformPress() -> Bool {
        press?()
        return press != nil
    }
}

private final class ToastButtonElement: NSAccessibilityElement {
    var press: () -> Void = {}
    override func accessibilityPerformPress() -> Bool {
        press()
        return true
    }
}
