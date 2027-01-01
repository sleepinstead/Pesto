import AppKit
import HashCore

/// Developer Mode's button in the toolbar and in a split pane's bar: a grey button with a ⌄, whose list has the tools
/// (HashCore DeveloperMenuRows). A pane has room for its glyph only.
final class DeveloperMenuButton: SpringView {
    private let menuProvider: () -> NSMenu
    /// The glyph in place of the word.
    var compact = false { didSet { if compact != oldValue { invalidateIntrinsicContentSize(); needsDisplay = true } } }
    private static let title = "Developer"
    private static let glyphWidth: CGFloat = 15
    private var tip: ArcTooltipAnchorView?

    init(menu: @escaping () -> NSMenu) {
        menuProvider = menu
        super.init(frame: .zero)
    }
    required init?(coder: NSCoder) { fatalError() }

    override var size: ButtonSize { .toolbar }
    private var font: NSFont { .systemFont(ofSize: size.font, weight: .semibold) }
    private var end: CGFloat { size.padding - 2 }
    private var lead: CGFloat { compact ? end : size.padding }
    private var words: CGFloat { compact ? Self.glyphWidth : Draw.width(Self.title, font) }
    override var intrinsicContentSize: NSSize { NSSize(width: lead + words + size.gap + size.icon + end, height: size.height) }

    /// Its colours go by the bar it is on, which has the page's, not the Mac's.
    func show(onLightBar light: Bool, compact: Bool) {
        self.compact = compact
        let name: NSAppearance.Name = light ? .aqua : .darkAqua
        if appearance?.name != name { appearance = NSAppearance(named: name) }
        if compact, tip == nil { tip = ArcTooltipAnchorView.attach(to: self, help: Self.title) }
        if !compact { tip?.removeFromSuperview(); tip = nil }
    }

    override func draw(_ dirtyRect: NSRect) {
        guard let to = NSGraphicsContext.current?.cgContext else { return }
        let now = FrameClock.now, colors = palette.button(.grey), ink = NSColor(colors.label), scale = answer.scale(ButtonMotion.pressedScale, at: now)
        to.saveGState()
        defer { to.restoreGState() }
        to.translateBy(x: bounds.midX, y: bounds.midY)
        to.scaleBy(x: scale, y: scale)
        to.translateBy(x: -bounds.midX, y: -bounds.midY)
        Draw.box(bounds, corner: ButtonMotion.corner(of: size, hover: answer.roundness(at: now)), NSColor(answer.fill(colors, at: now)))
        let body = NSRect(x: lead, y: 0, width: words, height: bounds.height)
        if compact { Draw.symbol("terminal", 12, .medium, ink, in: body) } else { Draw.text(Self.title, font, ink, in: body.insetBy(dx: -1, dy: 0)) }
        Draw.symbol("chevron.down", size.icon, .semibold, ink, in: NSRect(x: body.maxX + size.gap, y: 0.5, width: size.icon, height: bounds.height))
    }

    /// Its list hangs under it, their right edges in line; it stays lit while the list is open.
    override func press() {
        let menu = menuProvider(), width = HashMenu.size(of: menu)?.width ?? bounds.width
        isHeld = true
        menu.toggle(from: self, at: NSPoint(x: bounds.maxX - width, y: bounds.maxY + 6))
        isHeld = false
        endPress()
    }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { takesClickFromChildWindow }
    /// As ToolbarGlyphButton's: in the title bar's band a double click on it is its own.
    @objc(_opaqueRectForWindowMoveWhenInTitlebar)
    func titlebarDragExclusion() -> NSRect { bounds }
    override func accessibilityRole() -> NSAccessibility.Role? { .menuButton }
    override func accessibilityLabel() -> String? { Self.title }
    override func accessibilityPerformShowMenu() -> Bool { accessibilityPerformPress() }
}

/// Developer Mode's dashed line (HashCore DeveloperMark), along the toolbar's lower edge.
final class DeveloperLineView: NSView {
    var ink = NSColor.white { didSet { if ink != oldValue { needsDisplay = true } } }

    override func hitTest(_ point: NSPoint) -> NSView? { nil }
    override func setFrameSize(_ new: NSSize) {
        super.setFrameSize(new)
        needsDisplay = true
    }
    override func draw(_ dirtyRect: NSRect) {
        ink.setFill()
        let on = CGFloat(DeveloperMark.dash[0]), step = on + CGFloat(DeveloperMark.dash[1])
        for x in stride(from: 0, to: bounds.width, by: step) { NSRect(x: x, y: 0, width: on, height: bounds.height).fill() }
    }
}

/// The tools under the Developer button.
@MainActor
enum DeveloperMenu {
    /// `anchor`: what Capture in Portrait Mode's popover hangs from.
    static func make(_ actions: SidebarActions, anchor: @escaping () -> NSView?) -> NSMenu {
        let menu = NSMenu()
        menu.autoenablesItems = false
        SidebarMenus.fill(menu, DeveloperMenuRows.sections) { id, menu in
            MenuItems.add(menu, action: id, title: DeveloperMenuRows.title(id)) {
                if id == "capturePortrait", let view = anchor() { PageCommands.nextPortraitAnchor = (view, view.bounds, .minY) }
                actions.performAction(id)
            }
        }
        return menu
    }
}
