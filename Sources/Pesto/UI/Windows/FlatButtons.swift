import AppKit
import PestoCore

/// What a press on a control does and how it looks while pressed, for the buttons and menus drawn here.
class PressView: NSView {
    var isEnabled = true { didSet { if isEnabled != oldValue { enabledChanged() } } }
    var pressed = false { didSet { if pressed != oldValue { answered() } } }
    private(set) var hovered = false { didSet { if hovered != oldValue { answered() } } }
    var ringCorner: CGFloat { 6 }
    /// Overridden to draw the way there (SpringView); others go straight to it.
    func answered() { needsDisplay = true }
    func enabledChanged() { alphaValue = isEnabled ? 1 : 0.45 }
    var palette: DialogPalette { .of(effectiveAppearance) }

    /// AppKit crops a view's picture to what shows of it in its place. One that slides there, half outside its list or its
    /// box, has to be whole on the way (bug-2317).
    override var visibleRect: NSRect { bounds }
    override var isFlipped: Bool { true }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override var acceptsFirstResponder: Bool { isEnabled && NSApp.isFullKeyboardAccessEnabled }
    override var mouseDownCanMoveWindow: Bool { false }
    override var focusRingMaskBounds: NSRect { bounds }
    override func drawFocusRingMask() { NSBezierPath(roundedRect: bounds, xRadius: ringCorner, yRadius: ringCorner).fill() }
    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        needsDisplay = true
    }
    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        hovered = trackHover(.activeInActiveApp)
    }
    override func mouseEntered(with event: NSEvent) { hovered = true }
    override func mouseExited(with event: NSEvent) { hovered = false }
    override func viewDidHide() {
        super.viewDidHide()
        hovered = false
    }
    /// After a menu: the pointer may have left while it was up.
    func endPress() {
        pressed = false
        hovered = window.map { bounds.contains(convert($0.mouseLocationOutsideOfEventStream, from: nil)) } ?? false
    }
    func press() {}
    override func keyDown(with event: NSEvent) {
        if isEnabled, event.keyCode == 49 { press() } else { super.keyDown(with: event) }
    }
    /// Pressed while the pointer stays on it, and it acts when the button comes up there.
    override func mouseDown(with event: NSEvent) {
        guard isEnabled, let window else { return }
        pressed = true
        while let e = window.nextEvent(matching: [.leftMouseUp, .leftMouseDragged]) {
            pressed = bounds.contains(convert(e.locationInWindow, from: nil))
            if e.type == .leftMouseUp { break }
        }
        let fires = pressed
        pressed = false
        if fires { press() }
    }
    override func isAccessibilityElement() -> Bool { true }
    override func isAccessibilityEnabled() -> Bool { isEnabled }
    override func accessibilityPerformPress() -> Bool {
        guard isEnabled else { return false }
        press()
        return true
    }
}

extension NSView {
    /// Its one tracking area for a hover, and whether the pointer is on it already: nothing says so when the view moved or came
    /// back under a pointer that stood still. Over the part of its bounds that shows: `.inVisibleRect` covers the whole window
    /// since macOS 14, where a view doesn't clip what it holds, and every row lit at once.
    func trackHover(_ active: NSTrackingArea.Options) -> Bool {
        trackingAreas.filter { $0.owner === self }.forEach(removeTrackingArea)
        let rect = isHiddenOrHasHiddenAncestor ? .zero : PointerInside.hoverRect(bounds: bounds, visible: superview.map { convert($0.visibleRect, from: $0) } ?? visibleRect)
        guard let window, !rect.isEmpty else { return false }
        let inside = NSApp.isActive && window.isVisible && rect.contains(convert(window.mouseLocationOutsideOfEventStream, from: nil))
        var options: NSTrackingArea.Options = [.mouseEnteredAndExited, active]
        if inside { options.insert(.assumeInside) }
        addTrackingArea(NSTrackingArea(rect: rect, options: options, owner: self))
        return inside
    }
}

/// A control in a button's shape: its colour fades, its corners spring round under the pointer and it gives a little when
/// pressed. The ring for the keys goes round with them.
class SpringView: PressView {
    private(set) var answer = ButtonAnswer()
    private lazy var clock = FrameClock { [weak self] in self?.needsDisplay = true }
    private let ring = CALayer()
    var size: ButtonSize { .small }
    /// Lit as under a press while what it opened is open.
    var isHeld = false { didSet { if isHeld != oldValue { answered() } } }
    /// Under the pointer; a list that picks for itself says otherwise.
    var isLit: Bool { hovered }
    override var ringCorner: CGFloat { size.corner }

    override init(frame: NSRect) {
        super.init(frame: frame)
        focusRingType = .none
    }
    required init?(coder: NSCoder) { fatalError() }

    override func answered() {
        answer.set(hovered: isLit && isEnabled, pressed: (pressed && isEnabled) || isHeld, at: FrameClock.now, still: ReduceMotion.isOn)
        needsDisplay = true
        clock.run(ButtonMotion.corner.end, in: self)
    }
    override func enabledChanged() { answered() }
    override func viewWillMove(toWindow new: NSWindow?) {
        super.viewWillMove(toWindow: new)
        if new == nil { clock.stop() }
    }
    override func becomeFirstResponder() -> Bool {
        wantsLayer = true
        layer?.masksToBounds = false
        layer?.addSublayer(ring)
        placeRing()
        return super.becomeFirstResponder()
    }
    override func resignFirstResponder() -> Bool {
        ring.removeFromSuperlayer()
        return super.resignFirstResponder()
    }
    override func setFrameSize(_ new: NSSize) {
        super.setFrameSize(new)
        placeRing()
    }
    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        placeRing()
    }
    /// 2 pt of ink, 2 pt off the button.
    private func placeRing() {
        guard ring.superlayer != nil else { return }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        ring.frame = bounds.insetBy(dx: -4, dy: -4)
        ring.cornerRadius = ringCorner + 4
        ring.cornerCurve = .continuous
        ring.borderWidth = 2
        ring.borderColor = NSColor(palette.main).cgColor
        CATransaction.commit()
    }
}

/// One of the palette's buttons: a title with its key or a symbol beside it (never both), or a symbol alone in a square.
final class FlatButton: SpringView {
    var action: () -> Void
    var title: String {
        didSet {
            guard title != oldValue else { return }
            face.title = title
            invalidateIntrinsicContentSize()
            needsDisplay = true
        }
    }
    private var face: ButtonFace
    private let label: String?

    /// `label` is what VoiceOver says for a button without a title; `leads` puts the title at the left without a key too.
    init(_ title: String, key: String = "", symbol: String? = nil, label: String? = nil, kind: ButtonKind = .grey, size: ButtonSize = .small,
         leads: Bool = false, action: @escaping () -> Void) {
        self.title = title
        self.action = action
        self.label = label
        face = ButtonFace(title: title, key: key, symbol: symbol, kind: kind, size: size, leads: leads)
        super.init(frame: .zero)
        frame.size = intrinsicContentSize
        if title.isEmpty { toolTip = label }
    }
    required init?(coder: NSCoder) { fatalError() }

    override var size: ButtonSize { face.size }
    override var intrinsicContentSize: NSSize { NSSize(width: face.width, height: face.size.height) }
    override var fittingSize: NSSize { intrinsicContentSize }
    override func draw(_ dirtyRect: NSRect) { face.draw(in: bounds, palette: palette, answer: answer, at: FrameClock.now, enabled: isEnabled) }
    override func press() { action() }
    override func accessibilityRole() -> NSAccessibility.Role? { .button }
    override func accessibilityLabel() -> String? { label ?? title }
}

/// A button that is only a glyph: no fill until the pointer is on it.
final class GlyphButton: SpringView {
    var symbol: String { didSet { if symbol != oldValue { needsDisplay = true } } }
    var tint: NSColor? { didSet { needsDisplay = true } }
    private let points: CGFloat
    private let label: String
    private let action: (GlyphButton) -> Void

    init(_ symbol: String, points: CGFloat = 13, label: String, tip: String? = nil, action: @escaping (GlyphButton) -> Void) {
        self.symbol = symbol
        self.points = points
        self.label = label
        self.action = action
        super.init(frame: NSRect(x: 0, y: 0, width: 28, height: 28))
        toolTip = tip ?? label
    }
    required init?(coder: NSCoder) { fatalError() }

    private static let measures = ButtonSize(height: 28, padding: 0, font: 13, icon: 15, gap: 0, corner: 9)
    override var size: ButtonSize { Self.measures }
    override func enabledChanged() {
        super.enabledChanged()
        alphaValue = isEnabled ? 1 : 0.35
    }
    override var intrinsicContentSize: NSSize { NSSize(width: 28, height: 28) }
    override func draw(_ dirtyRect: NSRect) {
        let colors = palette.button(.quiet), now = FrameClock.now
        Draw.box(bounds, corner: ButtonMotion.corner(of: size, hover: answer.roundness(at: now)), NSColor(answer.fill(colors, at: now)))
        Draw.symbol(symbol, points, .semibold, tint ?? NSColor(colors.label), in: bounds)
    }
    override func press() { action(self) }
    override func accessibilityRole() -> NSAccessibility.Role? { .button }
    override func accessibilityLabel() -> String? { label }
}
