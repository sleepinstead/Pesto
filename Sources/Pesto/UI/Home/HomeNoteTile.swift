import AppKit
import PestoCore

/// Dia's tile under the home page's box, a new note: it grows a little under the pointer, and shrinks while pressed.
@MainActor
final class HomeNoteTile: NSView {
    private let run: () -> Void
    private let art = NSImageView()
    private let label = NSTextField(labelWithString: "Note")
    private var hovering = false { didSet { refresh() } }
    private var pressed = false { didSet { refresh() } }
    /// Off while something covers it: clicks go past.
    var clickable = true

    init(run: @escaping () -> Void) {
        self.run = run
        super.init(frame: .zero)
        wantsLayer = true
        art.image = NSImage(size: NSSize(width: 84, height: 56), flipped: true) { r in
            let shadow = NSShadow()
            shadow.shadowColor = NSColor.black.withAlphaComponent(0.35)
            shadow.shadowBlurRadius = 5
            shadow.shadowOffset = NSSize(width: 0, height: -1)
            AddTileArt.book(NSRect(x: r.midX - 23, y: r.midY - 23, width: 46, height: 43.5), shadow: shadow)
            return true
        }
        art.imageScaling = .scaleNone
        art.wantsLayer = true
        label.font = .systemFont(ofSize: 12, weight: .medium)
        label.alignment = .center
        addSubview(art)
        addSubview(label)
        setAccessibilityElement(true)
        setAccessibilityRole(.button)
        setAccessibilityLabel("Note")
    }

    required init?(coder: NSCoder) { fatalError() }

    override var isFlipped: Bool { true }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func hitTest(_ point: NSPoint) -> NSView? { !clickable || super.hitTest(point) == nil ? nil : self }
    override func accessibilityPerformPress() -> Bool { run(); return true }

    override func layout() {
        super.layout()
        art.frame = NSRect(x: (bounds.width - 84) / 2, y: 7, width: 84, height: 56)
        label.frame = NSRect(x: 0, y: 75, width: bounds.width, height: 16)
    }

    private func refresh() {
        guard let layer = art.layer else { return }
        let s: CGFloat = pressed ? 0.95 : hovering ? 1.07 : 1
        // Scaled about its middle: AppKit's layers turn about a corner.
        let b = art.bounds
        var t = CATransform3DMakeTranslation(b.midX, b.midY, 0)
        t = CATransform3DScale(t, s, s, 1)
        t = CATransform3DTranslate(t, -b.midX, -b.midY, 0)
        if !ReduceMotion.isOn {
            let a = CASpringAnimation(keyPath: "transform")
            a.stiffness = 420
            a.damping = 33
            a.fromValue = layer.presentation()?.transform ?? layer.transform
            a.toValue = t
            a.duration = a.settlingDuration
            layer.add(a, forKey: "grow")
        }
        layer.transform = t
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        trackingAreas.filter { $0.owner === self }.forEach(removeTrackingArea)
        addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect], owner: self))
    }

    override func mouseEntered(with event: NSEvent) { hovering = true }
    override func mouseExited(with event: NSEvent) { hovering = false }
    override func mouseDown(with event: NSEvent) { pressed = true }
    override func mouseUp(with event: NSEvent) {
        pressed = false
        if bounds.contains(convert(event.locationInWindow, from: nil)) { run() }
    }
}
