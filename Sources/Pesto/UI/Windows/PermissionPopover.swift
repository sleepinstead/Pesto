import AppKit
import PestoCore

/// A page's request to use the camera, show notifications and the like: a small card under the address field's site
/// controls (bug-943), or in the page's top left corner where they don't show, in a Little Window say (bug-371). It is
/// not a sheet: the page, the tabs and the rest of the window stay usable while it is up, and since a page has the keys
/// then, the card's buttons have none.
///
/// The card sits in a borderless child panel of the page's window, so it shows over a page that lives in a window of its
/// own too, and it follows the page when the window or the page moves.
@MainActor
final class PermissionPopover: NSObject {
    let title: String
    let actions: DialogActions
    /// The site's first letter, and the symbol of what it asks for.
    private let letter: String, symbol: String
    /// Runs once the prompt is down, whichever way (bug-943: the sidebar field lets go of its buttons).
    var onEnd: (() -> Void)?
    private var completion: ((NSApplication.ModalResponse) -> Void)?
    private var panel: NSPanel?
    private weak var page: NSView?
    /// The site controls on screen, asked again as the window changes; nil in the page's corner.
    private var anchor: (() -> NSRect?)?
    private var observers: [NSObjectProtocol] = []
    private(set) var card: PermissionCardView?

    /// How far the card sits in from the page's top left corner, and from the site controls above it.
    static let inset: CGFloat = 12
    static let anchorGap: CGFloat = 8

    /// The cards up, for tests and for ordering the window's child panels.
    private static let showing = NSHashTable<PermissionPopover>.weakObjects()

    init(title: String, actions: [DialogAction], letter: String, symbol: String) {
        self.title = title
        self.letter = letter
        self.actions = DialogActions(actions)
        self.symbol = symbol
    }

    /// The card in the top left corner of `view`, or under `anchor`. `completion` gets `.alertFirstButtonReturn` and on for
    /// the button pressed, or `.abort` when AppKit took the card down unanswered (its page left the window).
    func present(over view: NSView, under anchor: (() -> NSRect?)? = nil, completion: @escaping (NSApplication.ModalResponse) -> Void) {
        guard let window = view.window else { completion(.abort); return }
        self.completion = completion
        self.anchor = anchor
        page = view
        let card = PermissionCardView(title: title, letter: letter, symbol: symbol, actions: actions.buttons) { [weak self] index in self?.finish(index) }
        self.card = card
        let p = NSPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        p.isOpaque = false
        p.backgroundColor = .clear
        p.hasShadow = true
        p.isMovable = false
        p.hidesOnDeactivate = false
        p.isReleasedWhenClosed = false
        p.becomesKeyOnlyIfNeeded = true
        p.animationBehavior = .none
        // As large as the card from the start: it would grow with an empty view, out of the panel (bug-2266).
        let ground = GlassGround(corner: DialogMetrics.corner), content = NSView(frame: card.frame)
        for view in [ground, card] as [NSView] {
            view.frame = content.bounds
            view.autoresizingMask = [.width, .height]
            content.addSubview(view)
        }
        p.contentView = content
        panel = p
        place()
        p.alphaValue = 0
        window.addChildWindow(p, ordered: .above)
        p.orderFront(nil)
        DialogPanel.arrive(p)
        Self.showing.add(self)
        // The page moves with the sidebar, a split's divider and the window's own size.
        view.postsFrameChangedNotifications = true
        let center = NotificationCenter.default
        observers = [
            center.addObserver(forName: NSView.frameDidChangeNotification, object: view, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.place() }
            },
            center.addObserver(forName: NSWindow.didResizeNotification, object: window, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.place() }
            },
            center.addObserver(forName: NSWindow.willCloseNotification, object: window, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.end(.abort) }
            },
        ]
        PestoLog.note("permission card: \(title)")
    }

    /// Takes the card down as if nothing was chosen: its completion gets `.abort`.
    func close() { end(.abort) }

    private func finish(_ index: Int) {
        end(NSApplication.ModalResponse(rawValue: NSApplication.ModalResponse.alertFirstButtonReturn.rawValue + index))
    }

    private func end(_ response: NSApplication.ModalResponse) {
        for o in observers { NotificationCenter.default.removeObserver(o) }
        observers = []
        Self.showing.remove(self)
        let ended = onEnd
        onEnd = nil
        ended?()
        if let panel {
            let parent = panel.parent
            DialogPanel.leave(panel, over: parent)
            parent?.removeChildWindow(panel)
            panel.orderOut(nil)
        }
        panel = nil
        let done = completion
        completion = nil
        done?(response)
    }

    private func place() {
        guard let panel, let card, let page, let window = page.window else { return }
        let size = card.fittingSize
        let area = window.convertToScreen(page.convert(page.bounds, to: nil))
        var origin = NSPoint(x: area.minX + Self.inset, y: area.maxY - Self.inset - size.height)
        if let at = anchor?() {
            let edge = window.frame.insetBy(dx: Self.inset, dy: Self.inset)
            origin = NSPoint(x: max(edge.minX, min(at.midX - size.width / 2, edge.maxX - size.width)).rounded(), y: at.minY - Self.anchorGap - size.height)
        }
        let frame = NSRect(origin: origin, size: size)
        if panel.frame != frame { panel.setFrame(frame, display: true) }
    }

    /// The window's cards, to keep above its page windows (MainWindowController.raiseOverlayPanels).
    static func panels(over window: NSWindow) -> [NSWindow] {
        showing.allObjects.compactMap(\.panel).filter { $0.parent === window && $0.isVisible }
    }
}

/// The card: the question, at its right the site's letter with what it asks for on its corner, and the two answers under them.
final class PermissionCardView: NSView {
    private let letter: String, symbol: String
    private let question = NSTextField(wrappingLabelWithString: "")
    private(set) var buttons: [FlatButton] = []
    /// The heading's own room inside the card.
    private static let head = NSEdgeInsets(top: 10, left: 14, bottom: 10, right: 10)
    private static let line: CGFloat = 20

    init(title: String, letter: String, symbol: String, actions: [DialogAction], press: @escaping (Int) -> Void) {
        self.letter = letter
        self.symbol = symbol
        super.init(frame: .zero)
        let style = NSMutableParagraphStyle()
        style.minimumLineHeight = Self.line
        style.maximumLineHeight = Self.line
        question.attributedStringValue = NSAttributedString(string: title, attributes: [.font: NSFont.systemFont(ofSize: 15.5, weight: .title), .kern: -0.217, .paragraphStyle: style])
        question.isSelectable = false
        question.maximumNumberOfLines = 0
        addSubview(question)
        // The button that leaves things as they are first.
        let order = actions.indices.sorted { (actions[$0].role == .cancel ? 0 : 1) < (actions[$1].role == .cancel ? 0 : 1) }
        buttons = order.map { i in
            FlatButton(actions[i].title, kind: actions[i].role == .cancel ? .grey : .main, size: .dialog, leads: true) { press(i) }
        }
        buttons.forEach(addSubview)
        setAccessibilityElement(true)
        setAccessibilityRole(.group)
        setAccessibilityLabel(title)
        setFrameSize(fittingSize)
    }

    required init?(coder: NSCoder) { fatalError() }

    override var isFlipped: Bool { true }
    /// The card takes clicks without making Pesto's window lose key.
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    private var textX: CGFloat { DialogMetrics.inset + Self.head.left }
    private var tileX: CGFloat { DialogMetrics.width - DialogMetrics.inset - Self.head.right - DialogMetrics.tile }
    private var textWidth: CGFloat { tileX - 18 - textX }
    private var textHeight: CGFloat {
        ceil(question.sizeThatFits(NSSize(width: textWidth + 4, height: .greatestFiniteMagnitude)).height)
    }
    private var headHeight: CGFloat { Self.head.top + max(DialogMetrics.tile, textHeight) + Self.head.bottom }

    override var fittingSize: NSSize {
        NSSize(width: DialogMetrics.width, height: 2 * DialogMetrics.inset + headHeight + DialogMetrics.gap + ButtonSize.dialog.height)
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        needsDisplay = true
    }

    override func viewWillDraw() {
        super.viewWillDraw()
        question.textColor = NSColor(DialogPalette.of(effectiveAppearance).title)
    }

    override func draw(_ dirtyRect: NSRect) {
        let palette = DialogPalette.of(effectiveAppearance), side = DialogMetrics.tile
        let tile = NSRect(x: tileX, y: DialogMetrics.inset + ((headHeight - side) / 2).rounded(), width: side, height: side)
        Draw.box(tile, corner: 13, NSColor(palette.tile.fill))
        Draw.text(letter, .systemFont(ofSize: 22, weight: .bold), NSColor(palette.tile.glyph), in: tile, alignment: .center)
        // As DialogBadge, whose ring is the tile's own colour on the card.
        let badge = NSRect(x: tile.maxX - 15, y: tile.maxY - 15, width: 22, height: 22)
        Draw.box(badge.insetBy(dx: -3, dy: -3), corner: 11, NSColor(palette.tile.fill.over(palette.card)))
        Draw.box(badge, corner: 8, NSColor(palette.main))
        if symbol == "camera.fill" { Draw.glyph(.camera, NSColor(palette.mainInk), in: badge.middle(14), line: 2.1) }
        else { Draw.symbol(symbol, 10.5, .semibold, NSColor(palette.mainInk), in: badge) }
    }

    override func layout() {
        super.layout()
        let inset = DialogMetrics.inset, h = textHeight
        // A label keeps 2 pt of its own at each side.
        question.frame = NSRect(x: textX - 2, y: inset + ((headHeight - h) / 2).rounded(), width: textWidth + 4, height: h)
        let gap = DialogMetrics.rowGap, w = (DialogMetrics.width - 2 * inset - gap * CGFloat(max(0, buttons.count - 1))) / CGFloat(max(1, buttons.count))
        for (i, b) in buttons.enumerated() {
            b.frame = NSRect(x: inset + CGFloat(i) * (w + gap), y: inset + headHeight + DialogMetrics.gap, width: w, height: ButtonSize.dialog.height)
        }
    }
}
