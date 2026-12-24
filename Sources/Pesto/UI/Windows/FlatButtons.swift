import AppKit
import PestoCore

/// What a press on a control does and how it looks while pressed, for the buttons and menus drawn here.
class PressView: NSView {
    var isEnabled = true { didSet { if isEnabled != oldValue { enabledChanged() } } }
    var pressed = false { didSet { if pressed != oldValue { needsDisplay = true } } }
    private(set) var hovered = false { didSet { if hovered != oldValue { needsDisplay = true } } }
    var ringCorner: CGFloat { 6 }
    func enabledChanged() { alphaValue = isEnabled ? 1 : 0.45 }
    var palette: DialogPalette { .of(effectiveAppearance) }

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
        let rect = isHiddenOrHasHiddenAncestor ? .zero : PointerInside.hoverRect(bounds: bounds, visible: visibleRect)
        guard let window, !rect.isEmpty else { return false }
        let inside = NSApp.isActive && window.isVisible && rect.contains(convert(window.mouseLocationOutsideOfEventStream, from: nil))
        var options: NSTrackingArea.Options = [.mouseEnteredAndExited, active]
        if inside { options.insert(.assumeInside) }
        addTrackingArea(NSTrackingArea(rect: rect, options: options, owner: self))
        return inside
    }
}

/// One of the palette's buttons: a title with its key or a symbol beside it (never both), or a symbol alone in a square.
final class FlatButton: PressView {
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

    /// `label` is what VoiceOver says for a button without a title.
    init(_ title: String, key: String = "", symbol: String? = nil, label: String? = nil, kind: ButtonKind = .grey, size: ButtonSize = .small,
         action: @escaping () -> Void) {
        self.title = title
        self.action = action
        self.label = label
        face = ButtonFace(title: title, key: key, symbol: symbol, kind: kind, size: size)
        super.init(frame: .zero)
        frame.size = intrinsicContentSize
        if title.isEmpty { toolTip = label }
    }
    required init?(coder: NSCoder) { fatalError() }

    override func enabledChanged() { needsDisplay = true }
    override var ringCorner: CGFloat { face.size.corner }
    override var intrinsicContentSize: NSSize { NSSize(width: face.width, height: face.size.height) }
    override var fittingSize: NSSize { intrinsicContentSize }
    override func draw(_ dirtyRect: NSRect) { face.draw(in: bounds, palette: palette, hovered: hovered, pressed: pressed, enabled: isEnabled) }
    override func press() { action() }
    override func accessibilityRole() -> NSAccessibility.Role? { .button }
    override func accessibilityLabel() -> String? { label ?? title }
}

/// A button that is only a glyph: no fill until the pointer is on it.
final class GlyphButton: PressView {
    var symbol: String { didSet { if symbol != oldValue { needsDisplay = true } } }
    var tint: NSColor? { didSet { needsDisplay = true } }
    /// Lit while what it opened is open.
    var isHeld = false { didSet { if isHeld != oldValue { needsDisplay = true } } }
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

    override func enabledChanged() { alphaValue = isEnabled ? 1 : 0.35 }
    override var intrinsicContentSize: NSSize { NSSize(width: 28, height: 28) }
    override var ringCorner: CGFloat { ButtonSize.medium.corner }
    override func draw(_ dirtyRect: NSRect) {
        let colors = palette.button(.quiet)
        Draw.box(bounds, corner: ringCorner, NSColor(colors.fill(hovered: hovered && isEnabled, pressed: pressed || isHeld)))
        Draw.symbol(symbol, points, .semibold, tint ?? NSColor(colors.label), in: bounds)
    }
    override func press() { action(self) }
    override func accessibilityRole() -> NSAccessibility.Role? { .button }
    override func accessibilityLabel() -> String? { label }
}
