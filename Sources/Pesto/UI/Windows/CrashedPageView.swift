import AppKit
import PestoCore
import PestoEngine

/// Hears of a page's process ending with the page it was. The engine tells the app only the site
/// (setProcessEventHandler), and two tabs can have the same one, so the page's own report is read on its way there.
@MainActor
enum PageCrashes {
    private typealias EventIMP = @convention(c) (AnyObject, Selector, NSString, NSString, UnsafeRawPointer) -> Void

    static func install(_ crashed: @escaping (PestoBrowser, String) -> Void) {
        let selector = NSSelectorFromString("pageProcessEvent:detail:url:")
        guard let method = class_getInstanceMethod(PestoBrowser.self, selector) else {
            return PestoLog.note("page crashes: the engine doesn't report them")
        }
        let original = unsafeBitCast(method_getImplementation(method), to: EventIMP.self)
        let block: @convention(block) (AnyObject, NSString, NSString, UnsafeRawPointer) -> Void = { page, kind, detail, url in
            original(page, selector, kind, detail, url)
            guard let message = PageCrash.message(kind: kind as String, detail: detail as String), let browser = page as? PestoBrowser else { return }
            // After the engine is done with the page.
            DispatchQueue.main.async { crashed(browser, message) }
        }
        method_setImplementation(method, imp_implementationWithBlock(block))
    }
}

/// The page shown where a crashed one was, over its card as Reader is.
final class CrashedPageView: NSView {
    private let title = NSTextField(labelWithString: PageCrash.title)
    private let message: NSTextField
    private let button: FlatButton
    private var tile = NSRect.zero

    init(message text: String, onReload: @escaping () -> Void) {
        message = NSTextField(wrappingLabelWithString: text)
        button = FlatButton(PageCrash.button, key: "⌘R", kind: .hue(.blue), size: .large, action: onReload)
        super.init(frame: .zero)
        wantsLayer = true
        title.font = .systemFont(ofSize: 20, weight: .title)
        message.font = .systemFont(ofSize: 13)
        message.isSelectable = false
        for v in [title, message, button] { addSubview(v) }
        setAccessibilityElement(true)
        setAccessibilityRole(.group)
        setAccessibilityLabel("\(PageCrash.title) \(text)")
    }

    required init?(coder: NSCoder) { fatalError() }

    override var isFlipped: Bool { true }
    override var mouseDownCanMoveWindow: Bool { false }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        needsDisplay = true
    }

    override func viewWillDraw() {
        super.viewWillDraw()
        let palette = DialogPalette.of(effectiveAppearance)
        title.textColor = NSColor(palette.title)
        message.textColor = NSColor(palette.body)
    }

    override func draw(_ dirtyRect: NSRect) {
        let palette = DialogPalette.of(effectiveAppearance)
        NSColor(palette.card).setFill()
        bounds.fill()
        Draw.box(tile, corner: tile.width * 0.275, NSColor(palette.button(.grey).rest))
        Self.drawFrown(NSColor(palette.title), in: tile.insetBy(dx: 9, dy: 9))
    }

    override func layout() {
        super.layout()
        let width = max(0, min(400, bounds.width - 48)), x = ((bounds.width - width) / 2).rounded()
        tile = NSRect(x: x, y: max(24, min(160, bounds.height * 0.22)).rounded(), width: DialogMetrics.tile, height: DialogMetrics.tile)
        // Labels keep 2 pt of their own at each side.
        title.frame = NSRect(x: x - 2, y: tile.maxY + 16, width: width + 4, height: 26)
        message.preferredMaxLayoutWidth = width
        let height = message.sizeThatFits(NSSize(width: width + 4, height: .greatestFiniteMagnitude)).height
        message.frame = NSRect(x: x - 2, y: title.frame.maxY + 6, width: width + 4, height: height)
        button.frame = NSRect(origin: NSPoint(x: x, y: message.frame.maxY + 16), size: button.intrinsicContentSize)
        needsDisplay = true
    }

    /// A sad face: SF Symbols has none on macOS 14.
    private static func drawFrown(_ ink: NSColor, in r: NSRect) {
        func at(_ x: CGFloat, _ y: CGFloat) -> NSPoint { NSPoint(x: r.minX + r.width * x, y: r.minY + r.height * y) }
        let line = NSBezierPath(ovalIn: r.insetBy(dx: 1, dy: 1))
        line.lineWidth = 1.8
        line.lineCapStyle = .round
        line.move(to: at(0.32, 0.72))
        line.curve(to: at(0.68, 0.72), controlPoint1: at(0.40, 0.58), controlPoint2: at(0.60, 0.58))
        ink.setStroke()
        line.stroke()
        ink.setFill()
        for x in [0.36, 0.64] { NSBezierPath(ovalIn: NSRect(origin: at(x, 0.40), size: .zero).insetBy(dx: -1.3, dy: -1.3)).fill() }
    }
}
