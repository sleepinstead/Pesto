import AppKit
import PestoCore

/// Chrome's bars over a page, drawn by Pesto for the Chromium engine (PageInfoBar): Chrome would draw them in its
/// never-shown window. A card per bar, top first as Chrome stacks them: the message, then the bar's link and buttons and
/// its ✕ (bug-241: the debugger bar's Cancel and ✕ take clicks).
final class InfoBarStrip: NSView {
    /// A press: the bar's id and "ok", "cancel", "link" or "close" (PestoBrowser.infoBar(_:action:)).
    var onAction: ((Int, String) -> Void)?

    private(set) var bars: [PageInfoBar] = []
    private var rows: [Row] = []

    override var isFlipped: Bool { true }

    var height: CGFloat { CGFloat(PageInfoBar.inset(for: bars)) }

    func show(_ bars: [PageInfoBar]) {
        guard bars != self.bars else { return }
        self.bars = bars
        rows.forEach { $0.removeFromSuperview() }
        rows = bars.map { bar in Row(bar) { [weak self] in self?.onAction?(bar.id, $0) } }
        rows.forEach(addSubview)
        needsLayout = true
    }

    override func layout() {
        super.layout()
        let h = CGFloat(PageInfoBar.height), gap = CGFloat(PageInfoBar.gap)
        for (i, row) in rows.enumerated() {
            row.frame = NSRect(x: gap, y: gap + CGFloat(i) * (h + gap), width: max(0, bounds.width - 2 * gap), height: h)
        }
    }

    private final class Row: NSView {
        private let icon = NSImageView()
        private let message: NSTextField
        /// In Chrome's order, the ✕ last.
        private var buttons: [PressView] = []

        init(_ bar: PageInfoBar, press: @escaping (String) -> Void) {
            message = NSTextField(labelWithString: bar.message)
            super.init(frame: .zero)
            icon.image = PestoSymbol.image("info.circle", 14, .medium)
            message.font = .systemFont(ofSize: 13)
            message.lineBreakMode = .byTruncatingTail
            message.toolTip = bar.message
            if let link = bar.link { buttons.append(FlatButton(link, kind: .quiet, size: .medium) { press("link") }) }
            if let ok = bar.ok { buttons.append(FlatButton(ok, kind: bar.kind(of: ok), size: .medium) { press("ok") }) }
            if let cancel = bar.cancel { buttons.append(FlatButton(cancel, kind: bar.kind(of: cancel), size: .medium) { press("cancel") }) }
            if bar.closeable { buttons.append(GlyphButton("xmark", points: 11, label: "Close") { _ in press("close") }) }
            for v in [icon, message] + buttons as [NSView] { addSubview(v) }
        }

        required init?(coder: NSCoder) { fatalError() }

        override var isFlipped: Bool { true }

        override func draw(_ dirtyRect: NSRect) {
            let palette = DialogPalette.of(effectiveAppearance)
            Draw.box(bounds, corner: DialogMetrics.corner, NSColor(palette.card))
            Draw.edge(bounds, corner: DialogMetrics.corner, NSColor(palette.ink, alpha: palette.edgeOpacity))
        }

        override func viewWillDraw() {
            super.viewWillDraw()
            let palette = DialogPalette.of(effectiveAppearance)
            icon.contentTintColor = NSColor(palette.body)
            message.textColor = NSColor(palette.title)
        }

        override func viewDidChangeEffectiveAppearance() {
            super.viewDidChangeEffectiveAppearance()
            needsDisplay = true
        }

        override func layout() {
            super.layout()
            let h = bounds.height
            var right = bounds.width - 8
            for b in buttons.reversed() {
                let size = b.intrinsicContentSize
                b.frame = NSRect(x: right - size.width, y: (h - size.height) / 2, width: size.width, height: size.height)
                right = b.frame.minX - 8
            }
            icon.frame = NSRect(x: 14, y: (h - 16) / 2, width: 16, height: 16)
            let lh = ceil(message.fittingSize.height)
            message.frame = NSRect(x: 40, y: (h - lh) / 2, width: max(0, right - 40), height: lh)
        }
    }
}
