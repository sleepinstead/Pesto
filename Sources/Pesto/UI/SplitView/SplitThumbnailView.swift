import AppKit
import PestoCore

/// A minimized pane in the split's bottom right corner (`SplitMinimize`): a small picture of its page. A click brings the
/// pane back to its place; the ✕ under the pointer closes it.
final class SplitThumbnailView: NSView {
    let tabID: UUID
    var onRestore: () -> Void = {}
    var onClose: () -> Void = {}

    private let content = NSView()
    private let picture = CALayer()
    private let icon = NSImageView()
    private let label = NSTextField.sidebarLabel(size: 11, weight: .medium)
    private let close = ToolbarGlyphButton()
    private var hovering = false { didSet { close.isHidden = !hovering; refresh() } }
    private var pressed = false
    private var dark = true
    private var title = ""

    init(tabID: UUID) {
        self.tabID = tabID
        super.init(frame: .zero)
        wantsLayer = true
        layer?.shadowOpacity = 0.35
        layer?.shadowRadius = 8
        layer?.shadowOffset = CGSize(width: 0, height: -2)
        content.wantsLayer = true
        content.layer?.cornerRadius = 8
        content.layer?.cornerCurve = .continuous
        content.layer?.masksToBounds = true
        content.layer?.borderWidth = 1
        picture.contentsGravity = .resizeAspectFill
        picture.masksToBounds = true
        content.layer?.addSublayer(picture)
        icon.imageScaling = .scaleProportionallyUpOrDown
        label.lineBreakMode = .byTruncatingTail
        label.alignment = .center
        addSubview(content)
        content.addSubview(icon)
        content.addSubview(label)
        close.isHidden = true
        close.action = { [weak self] in self?.onClose() }
        addSubview(close)
    }

    required init?(coder: NSCoder) { fatalError() }

    func show(title: String, icon image: NSImage?, snapshot: NSImage?, dark: Bool) {
        self.title = title
        self.dark = dark
        label.stringValue = title
        icon.image = image
        let scale = window?.backingScaleFactor ?? 2
        picture.contents = snapshot?.layerContents(forContentsScale: scale)
        icon.isHidden = snapshot != nil
        label.isHidden = snapshot != nil
        close.configure(symbol: "xmark", image: nil, help: "Close this Split Pane", enabled: true, width: 20, iconSize: 9, weight: .bold, tint: .white,
                        hover: NSColor(white: 0.25, alpha: 0.95))
        close.restFill = NSColor(white: 0, alpha: 0.6)
        close.cornerRadius = 10
        close.iconRowHeight = 20
        toolTip = title
        refresh()
        needsLayout = true
    }

    private func refresh() {
        let ink: NSColor = dark ? .white : .black
        content.layer?.backgroundColor = NSColor(white: dark ? 0.153 : 0.97, alpha: 1).cgColor
        content.layer?.borderColor = ink.withAlphaComponent(hovering ? 0.4 : 0.18).cgColor
        label.textColor = ink.withAlphaComponent(0.8)
    }

    override func layout() {
        super.layout()
        content.frame = bounds
        layer?.shadowPath = CGPath(roundedRect: bounds, cornerWidth: 8, cornerHeight: 8, transform: nil)
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        picture.frame = content.bounds
        CATransaction.commit()
        let b = bounds
        icon.frame = NSRect(x: b.midX - 10, y: b.midY - 2, width: 20, height: 20)
        label.frame = NSRect(x: 8, y: b.midY - 24, width: b.width - 16, height: 16)
        close.frame = NSRect(x: b.maxX - 26, y: b.maxY - 26, width: 20, height: 20)
    }

    override func hitTest(_ point: NSPoint) -> NSView? {
        let p = convert(point, from: superview)
        guard bounds.contains(p) else { return nil }
        return !close.isHidden && close.frame.contains(p) ? close : self
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        trackingAreas.filter { $0.owner === self }.forEach(removeTrackingArea)
        addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect], owner: self))
    }
    override func mouseEntered(with event: NSEvent) { hovering = true }
    override func mouseExited(with event: NSEvent) { hovering = false }

    override var mouseDownCanMoveWindow: Bool { false }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func mouseDown(with event: NSEvent) { pressed = true }
    override func mouseUp(with event: NSEvent) {
        defer { pressed = false }
        if pressed, bounds.contains(convert(event.locationInWindow, from: nil)) { onRestore() }
    }

    override func isAccessibilityElement() -> Bool { true }
    override func accessibilityRole() -> NSAccessibility.Role? { .button }
    override func accessibilityLabel() -> String? { "Restore \(title)" }
    override func accessibilityPerformPress() -> Bool { onRestore(); return true }
}
