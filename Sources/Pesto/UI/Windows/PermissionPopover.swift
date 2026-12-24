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
    private let symbol: String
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

    init(title: String, actions: [DialogAction], symbol: String) {
        self.title = title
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
        let card = PermissionCardView(title: title, symbol: symbol, actions: actions.buttons) { [weak self] index in self?.finish(index) }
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
        window.addChildWindow(p, ordered: .above)
        p.orderFront(nil)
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
            panel.parent?.removeChildWindow(panel)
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

/// The card: what is asked for on a tile, the question beside it and the two answers under them.
final class PermissionCardView: NSView {
    static let width: CGFloat = 360
    private let symbol: String
    private let question = NSTextField(wrappingLabelWithString: "")
    private(set) var buttons: [FlatButton] = []

    init(title: String, symbol: String, actions: [DialogAction], press: @escaping (Int) -> Void) {
        self.symbol = symbol
        super.init(frame: .zero)
        question.stringValue = title
        question.font = .systemFont(ofSize: 15, weight: .title)
        question.isSelectable = false
        question.maximumNumberOfLines = 0
        addSubview(question)
        // The button that leaves things as they are first.
        let order = actions.indices.sorted { (actions[$0].role == .cancel ? 0 : 1) < (actions[$1].role == .cancel ? 0 : 1) }
        buttons = order.map { i in
            FlatButton(actions[i].title, kind: actions[i].role == .cancel ? .grey : .main, size: .large) { press(i) }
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

    private var textX: CGFloat { DialogMetrics.inset + DialogMetrics.tile + 14 }
    private var textHeight: CGFloat {
        ceil(question.sizeThatFits(NSSize(width: Self.width - textX - DialogMetrics.inset + 4, height: .greatestFiniteMagnitude)).height)
    }
    private var headHeight: CGFloat { max(DialogMetrics.tile, textHeight) }

    override var fittingSize: NSSize {
        NSSize(width: Self.width, height: 2 * DialogMetrics.inset + headHeight + DialogMetrics.gap + ButtonSize.large.height)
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
        let palette = DialogPalette.of(effectiveAppearance)
        Draw.tile(symbol, NSColor(palette.main), NSColor(palette.mainInk),
                  in: NSRect(x: DialogMetrics.inset, y: DialogMetrics.inset, width: DialogMetrics.tile, height: DialogMetrics.tile))
    }

    override func layout() {
        super.layout()
        let inset = DialogMetrics.inset, h = textHeight
        // A label keeps 2 pt of its own at each side.
        question.frame = NSRect(x: textX - 2, y: inset + ((headHeight - h) / 2).rounded(), width: Self.width - textX - inset + 4, height: h)
        let gap: CGFloat = 10, w = (Self.width - 2 * inset - gap * CGFloat(max(0, buttons.count - 1))) / CGFloat(max(1, buttons.count))
        for (i, b) in buttons.enumerated() {
            b.frame = NSRect(x: inset + CGFloat(i) * (w + gap), y: inset + headHeight + DialogMetrics.gap, width: w, height: ButtonSize.large.height)
        }
    }
}
