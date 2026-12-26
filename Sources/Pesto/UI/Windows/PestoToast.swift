import AppKit
import QuartzCore

/// Pesto's toast: every short confirmation, one at a time in the middle of its page's top edge, half over the toolbar. A
/// picture, a few words and a key or a button where there is one (PestoCore `ToastMessage`). It slides down from the window's
/// top edge, stays a moment (as long as the pointer is on it) and slides back up; a swipe or a drag up sends it away. The next
/// one while it is up doesn't come anew: the card glides into it (`ToastMorph`).
///
/// Two child windows: `panel` draws and never takes the mouse, so its shadow and the room it drops through don't catch a
/// click meant for the page; `touch`, just the toast's own frame, takes the clicks.
@MainActor
final class PestoToast {
    struct Action {
        let title: String
        var kind = ButtonKind.grey
        /// On a toast that stays: this button is its answer, so the toast goes with it. Any other leaves it up.
        var answers = false
        /// Given the button to hang a menu from; the toast stays up under it.
        var anchored: ((NSView, NSRect) -> Void)?
        /// The ✕ of a toast that stays.
        fileprivate var closes = false
        var run: () -> Void = {}

        init(_ title: String, kind: ButtonKind = .grey, answers: Bool = false, anchored: ((NSView, NSRect) -> Void)? = nil, run: @escaping () -> Void = {}) {
            self.title = title
            self.kind = kind
            self.answers = answers
            self.anchored = anchored
            self.run = run
        }

        static func share(_ url: String) -> Action {
            Action("Share", anchored: { view, rect in
                guard let u = SerializedURL.parse(url) else { return }
                NSSharingServicePicker(items: [u]).show(relativeTo: rect, of: view, preferredEdge: .maxY)
            })
        }

        fileprivate static var close: Action {
            var close = Action("Close", kind: .quiet)
            close.closes = true
            return close
        }

        fileprivate var face: ButtonFace { closes ? ButtonFace(glyph: .close, kind: kind, size: .toast) : ButtonFace(title: title, kind: kind, size: .toast) }
    }

    /// Room at the toast's sides and under it for its shadow.
    private static let room: CGFloat = 26, under: CGFloat = 32

    private let panel = PestoToast.child(takesMouse: false)
    private let touch = PestoToast.child(takesMouse: true)
    /// Drops and leaves, inside the panel, which ends at the window's top edge.
    private let mover = NSView()
    private let shadow = ToastShadow()
    private let ground = GlassGround(corner: ToastLayout.corner)
    private let face = ToastFace()
    private let hits = ToastTouch()
    private lazy var clock = FrameClock { [weak self] in self?.pose() }

    private var hide: DispatchWorkItem?
    /// Which showing this is: a toast shown again while the last one leaves isn't taken away with it.
    private var turn = 0
    private var swipe = ToastSwipe()
    /// Its place in the panel, and how far from there to past the window's top edge.
    private var rest = NSRect.zero
    private var travel: CGFloat = 0
    /// When it began to drop and to leave, and where it was then.
    private var began = 0.0
    private var start = ToastPose.rest
    private var left: Double?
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
        stage.layer?.masksToBounds = true
        for view in [mover, shadow, face] { view.wantsLayer = true }
        stage.addSubview(mover)
        for view in [shadow, ground, face] { mover.addSubview(view) }
        face.layer?.masksToBounds = true
        face.layer?.cornerCurve = .continuous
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

    /// Shows `message` in the middle of the top edge of `page` (window coordinates).
    /// `onClose`: the toast stays until its ✕ is pressed (which tells this) or an answering button is: something Pesto has
    /// to be sure the user saw. `onTap`: a click anywhere on it runs this, and it goes.
    func show(_ message: ToastMessage, action: Action? = nil, page: NSRect, in window: NSWindow, onClose: (() -> Void)? = nil,
              onTap: (() -> Void)? = nil) {
        let now = FrameClock.now, still = ReduceMotion.isOn, was = standing(at: now)
        // Some of it is on this window still, staying or leaving.
        let isUp = panel.parent === window && was.above < 1 && was.alpha > 0
        self.onClose = onClose
        self.onTap = action == nil ? onTap : nil
        buttons = [action, onClose == nil ? nil : .close].compactMap { $0 }
        face.say(message, buttons: buttons.map(\.face), opens: self.onTap != nil, from: isUp ? now : nil)
        hits.opens = face.opens
        // One that isn't on its way out goes on as it was.
        if !isUp || left != nil { (began, start) = (now, isUp ? was : .away(still: still)) }
        turn += 1
        isShown = true
        left = nil
        place(page: page, in: window)
        for child in [panel, touch] where child.parent !== window {
            child.parent?.removeChildWindow(child)
            window.addChildWindow(child, ordered: .above)
        }
        clock.run(isUp ? max(ToastPose.arrives, ToastMorph.card.end) : ToastPose.arrives, in: mover)
        hits.speak(message.spoken, buttons: buttons.enumerated().map { i, b in (b.title, face.layoutNow.buttons[i], { [weak self] in self?.clicked(.button(i)) }) },
                   tap: self.onTap == nil ? nil : { [weak self] in self?.clicked(.whole) })
        NSAccessibility.post(element: window, notification: .announcementRequested,
                             userInfo: [.announcement: message.spoken, .priority: NSAccessibilityPriorityLevel.medium.rawValue])
        scheduleHide(after: message.stays(hasButton: !buttons.isEmpty || onTap != nil))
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
        let at = ToastPlacement.frame(size: size, page: page, window: bounds)
        travel = ToastPlacement.travel(from: at, window: bounds)
        // Up to the window's top edge: the toast drops out of it. As wide as a toast gets, so its card can change its width.
        let most = ToastPlacement.frame(size: NSSize(width: max(face.limit, size.width), height: size.height), page: page, window: bounds)
        let bottom = max(0, at.minY - Self.under), start = max(0, most.minX - Self.room)
        let area = NSRect(x: start, y: bottom, width: min(bounds.maxX, most.maxX + Self.room) - start, height: bounds.maxY - bottom)
        panel.setFrame(window.convertToScreen(area), display: false)
        touch.setFrame(window.convertToScreen(at), display: false)
        rest = at.offsetBy(dx: -start, dy: -bottom)
        ground.appearance = window.effectiveAppearance
        pose()
    }

    // MARK: Motion

    private func standing(at now: Double) -> ToastPose {
        let still = ReduceMotion.isOn
        var pose = ToastPose.arriving(from: start, at: now - began, still: still)
        if let left {
            // It may be on its way in still.
            let out = ToastPose.leaving(at: now - left, still: still)
            pose.above = max(pose.above, out.above)
            pose.alpha = min(pose.alpha, out.alpha)
        }
        return pose
    }

    /// Everything as it stands now.
    private func pose() {
        let now = FrameClock.now, pose = standing(at: now), width = face.layout(at: now).width
        let corner = ToastLayout.corner + (ToastLayout.height / 2 - ToastLayout.corner) * face.whole.roundness(at: now)
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        mover.frame = NSRect(x: rest.midX - width / 2, y: rest.minY + pose.above * travel, width: width, height: rest.height)
        mover.alphaValue = pose.alpha
        for view in [shadow, ground, face] { view.frame = mover.bounds }
        ground.corner = corner
        face.layer?.cornerRadius = corner
        shadow.draw(dark: face.palette.isDark, corner: corner)
        // A view's layer turns about its corner.
        let scale = face.whole.scale(ButtonMotion.pressedScale, at: now)
        mover.layer?.transform = CATransform3DScale(CATransform3DMakeTranslation(width * (1 - scale) / 2, rest.height * (1 - scale) / 2, 0), scale, scale, 1)
        CATransaction.commit()
        face.needsDisplay = true
    }

    /// Only while it still says `message`: another toast may have taken its place.
    func dismiss(saying old: ToastMessage) { if message == old { dismiss() } }

    func dismiss() {
        guard isShown else { return }
        let leaving = forget()
        left = FrameClock.now
        let time = ReduceMotion.isOn ? ToastPose.fades : ToastPose.leaves
        clock.run(time, in: mover)
        DispatchQueue.main.asyncAfter(deadline: .now() + time) { [weak self] in self?.remove(leaving) }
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
        clock.stop()
        panel.parent?.removeChildWindow(panel)
        panel.orderOut(nil)
    }

    private func scheduleHide(after time: Double = ToastMessage.afterPointer) {
        hide?.cancel()
        hide = nil
        guard onClose == nil else { return }
        let work = DispatchWorkItem { [weak self] in self?.dismiss() }
        hide = work
        DispatchQueue.main.asyncAfter(deadline: .now() + time, execute: work)
    }

    // MARK: Pointer

    private func hovered(_ part: ToastFace.Part?, pressed: Bool) {
        guard isShown else { return }
        face.point(at: part, pressed: pressed)
        clock.run(ButtonMotion.corner.end, in: mover)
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
                return scheduleHide(after: ToastMessage.pressTime)
            }
            if button.closes, let closed {
                dismiss()
                return closed()
            }
            if closed == nil || button.answers { dismiss() }
            button.run()
        }
    }
}

/// The shadow under a toast.
private final class ToastShadow: NSView {
    func draw(dark: Bool, corner: CGFloat) {
        guard let layer else { return }
        layer.masksToBounds = false
        layer.shadowPath = CGPath(roundedRect: bounds, cornerWidth: corner, cornerHeight: corner, transform: nil)
        layer.shadowColor = .black
        layer.shadowOffset = CGSize(width: 0, height: -6)
        layer.shadowRadius = 10
        layer.shadowOpacity = dark ? 0.34 : 0.14
    }
}

/// What stands on the toast's card, drawn.
final class ToastFace: NSView {
    enum Part: Equatable { case whole, button(Int) }

    var message = ToastMessage("", .glyph(.link))
    var buttons: [ButtonFace] = [] { didSet { if buttons.count != oldValue.count { answers = buttons.map { _ in ButtonAnswer() } } } }
    var opens = false
    var palette = DialogPalette.dark
    var limit = ToastLayout.maxWidth
    /// The toast that is one button, and the buttons on it.
    private(set) var whole = ButtonAnswer()
    private var answers: [ButtonAnswer] = []

    /// What this toast said before, while it becomes what it says now.
    private struct Last {
        let message: ToastMessage, buttons: [ButtonFace], answers: [ButtonAnswer]
        /// Where its parts were and how much there was of each as the change began.
        let layout: ToastLayout, alpha: [Piece: Double]
        let began: Double
    }
    private enum Piece: Hashable { case picture, text, after, key, button(Int) }
    private var last: Last?
    /// The digits of a message that is a number, on their way from the last one's.
    private var number: RollingNumber?

    /// Says something else: at once, or `from` now on gliding into it.
    func say(_ message: ToastMessage, buttons: [ButtonFace], opens: Bool, from now: Double?) {
        let before = now.map { now in
            let pieces = [Piece.picture, .text, .after, .key] + self.buttons.indices.map { .button($0) }
            return Last(message: self.message, buttons: self.buttons, answers: answers, layout: layout(at: now),
                        alpha: Dictionary(uniqueKeysWithValues: pieces.map { ($0, alpha($0, at: now)) }), began: now)
        }
        let same = before.map { $0.buttons.map(\.title) == buttons.map(\.title) && self.opens == opens } ?? false
        number = message.percent.map { percent in
            guard let now, let number else { return RollingNumber(percent) }
            return number.rolled(to: percent, moved(at: now))
        }
        (last, self.message, self.buttons, self.opens) = (before, message, buttons, opens)
        // The pointer may be on a button that stays.
        if !same { answers = buttons.map { _ in ButtonAnswer() } }
        if now == nil { whole = ButtonAnswer() } else if !same { point(at: nil, pressed: false) }
    }

    /// How far it is on its way from the last one.
    private func moved(at now: Double) -> Double { last.map { ToastMorph.moved(at: now - $0.began, still: ReduceMotion.isOn) } ?? 1 }

    /// `layoutNow`, or on the way there.
    func layout(at now: Double) -> ToastLayout { last.map { layoutNow.moving(from: $0.layout, moved(at: now)) } ?? layoutNow }

    /// Whether what this toast said before had the same there.
    private func stays(_ piece: Piece, from last: Last) -> Bool {
        switch piece {
        case .picture: last.message.look == message.look
        case .text: last.message.text == message.text || (last.message.percent != nil && message.percent != nil)
        case .after: last.message.after == message.after
        case .key: last.message.key == message.key
        case .button(let i): last.buttons.indices.contains(i) && buttons.indices.contains(i) && last.buttons[i].title == buttons[i].title
            && last.buttons[i].kind == buttons[i].kind
        }
    }

    private func alpha(_ piece: Piece, at now: Double) -> Double {
        guard let last else { return 1 }
        return ToastMorph.coming(from: stays(piece, from: last) ? last.alpha[piece] ?? 1 : 0, at: now - last.began)
    }

    static let font = NSFont.systemFont(ofSize: 13, weight: .semibold)
    /// Digits of one width, so those that stand still don't move.
    private static let numberFont = NSFont.monospacedDigitSystemFont(ofSize: 13, weight: .semibold)
    private static func font(of message: ToastMessage) -> NSFont { message.percent == nil ? font : numberFont }
    /// How far apart the digits of a rolling number stand, and where they are gone.
    private static let rollStep = 16.0, rollEdge = 12.0
    private static let quietFont = NSFont.systemFont(ofSize: 13)
    private static let keyFont = NSFont.systemFont(ofSize: 12.5, weight: .medium)

    override var isFlipped: Bool { true }

    var layoutNow: ToastLayout {
        ToastLayout(text: Draw.width(message.text, Self.font(of: message)), after: Draw.width(message.after, Self.quietFont),
                    key: message.key.map { Draw.width($0, Self.keyFont) } ?? 0, buttons: buttons.map(\.width), limit: limit)
    }

    func part(at point: NSPoint) -> Part? {
        let row = layoutNow
        guard NSRect(x: 0, y: 0, width: row.width, height: ToastLayout.height).contains(point) else { return nil }
        // Two buttons share the gap between them.
        if let i = row.buttons.firstIndex(where: { $0.insetBy(dx: -1, dy: -6).contains(point) }) { return .button(i) }
        return .whole
    }

    func point(at part: Part?, pressed: Bool) {
        let now = FrameClock.now, still = ReduceMotion.isOn
        whole.set(hovered: opens && part == .whole, pressed: opens && part == .whole && pressed, at: now, still: still)
        for i in answers.indices { answers[i].set(hovered: part == .button(i), pressed: part == .button(i) && pressed, at: now, still: still) }
    }
    override func draw(_ dirtyRect: NSRect) {
        guard let to = NSGraphicsContext.current?.cgContext else { return }
        let now = FrameClock.now
        if let last {
            draw(last.message, last.buttons, last.answers, last.layout, to, now) { stays($0, from: last) ? 0 : ToastMorph.going(from: last.alpha[$0] ?? 1, at: now - last.began) }
        }
        draw(message, buttons, answers, layout(at: now), to, now, rolling: number) { alpha($0, at: now) }
    }

    private func draw(_ message: ToastMessage, _ buttons: [ButtonFace], _ answers: [ButtonAnswer], _ row: ToastLayout, _ to: CGContext, _ now: Double,
                      rolling: RollingNumber? = nil, alpha: (Piece) -> Double) {
        func piece(_ piece: Piece, _ draw: () -> Void) {
            let alpha = alpha(piece)
            guard alpha > 0 else { return }
            guard alpha < 1 else { return draw() }
            to.saveGState()
            to.setAlpha(alpha)
            to.beginTransparencyLayer(auxiliaryInfo: nil)
            draw()
            to.endTransparencyLayer()
            to.restoreGState()
        }
        let title = NSColor(palette.title), quiet = NSColor(palette.body)
        piece(.picture) { drawPicture(message.look, in: ToastLayout.picture, title) }
        piece(.text) {
            if let rolling, moved(at: now) < 1 { drawRolling(rolling.places(moved(at: now)), in: row.text, title) }
            else { Draw.text(message.text, Self.font(of: message), title, in: row.text) }
        }
        piece(.after) { Draw.text(message.after, Self.quietFont, quiet, in: row.after) }
        if let key = message.key {
            piece(.key) { Draw.text(key, Self.keyFont, quiet, in: row.key.offsetBy(dx: 0, dy: key == "esc" ? -0.5 : 0), alignment: .center) }
        }
        for (i, button) in buttons.enumerated() where answers.indices.contains(i) {
            piece(.button(i)) { button.draw(in: row.buttons[i], palette: palette, answer: answers[i], at: now, pressedScale: ButtonMotion.toastPressedScale) }
        }
    }

    /// The digits as they turn, each cut softly above and below the line, and the "%" after them.
    private func drawRolling(_ places: [RollingNumber.Place], in rect: NSRect, _ ink: NSColor) {
        let wide = ("0" as NSString).size(withAttributes: [.font: Self.numberFont]).width
        var x = rect.minX
        for place in places.reversed() {
            x += wide * place.presence
            for (digit, below) in place.digits {
                let y = CGFloat(below) * Self.rollStep, seen: CGFloat = min(1, (Self.rollEdge - abs(y)) / 5) * CGFloat(place.presence)
                guard seen > 0 else { continue }
                // Room at its right, or a digit as wide as its box ends in "…".
                Draw.text("\(digit)", Self.numberFont, ink.withAlphaComponent(ink.alphaComponent * seen), in: NSRect(x: x - wide, y: rect.minY + y, width: wide + 4, height: rect.height))
            }
        }
        Draw.text("%", Self.numberFont, ink, in: NSRect(x: x, y: rect.minY, width: 20, height: rect.height))
    }

    private func drawPicture(_ look: ToastMessage.Look, in rect: NSRect, _ ink: NSColor) {
        switch look {
        case .glyph(let glyph): Draw.glyph(glyph, ink, in: rect.middle(19), line: 2.1)
        case .letter(let letter):
            let tile = rect.middle(18)
            Draw.box(tile, corner: 5, NSColor(palette.main))
            Draw.text(letter, .systemFont(ofSize: 11, weight: .bold), NSColor(palette.mainInk), in: tile.insetBy(dx: -4, dy: 0), alignment: .center)
        case .pesto:
            BrandMark.draw(in: rect.middle(24))
        case .screenshot:
            // A small page: a picture's place, three lines of words and a square.
            let page = NSRect(x: rect.midX - 10, y: rect.midY - 8, width: 20, height: 16), dark = NSColor(RGB(hex: 0x8B8F96)), light = NSColor(RGB(hex: 0xB9BCC2))
            Draw.box(page, corner: 4, NSColor(RGB(hex: 0xF2F3F5)))
            for (x, y, w, h, corner, color) in [(3.0, 3.0, 7.0, 2.0, 1.0, dark), (3, 7, 5, 1.5, 0.75, light), (3, 10, 5, 1.5, 0.75, light), (11, 7, 6, 6, 1.5, dark)] {
                Draw.box(NSRect(x: page.minX + x, y: page.minY + y, width: w, height: h), corner: corner, color)
            }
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
