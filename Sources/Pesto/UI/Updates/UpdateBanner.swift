import AppKit
import PestoCore

/// The sidebar's one notice, above the space dock, for updates (UpdateNotice): a row like a tab's, with the version or the
/// download's percent at its end and a close button there under the pointer. A click shows what is new, or restarts.
@MainActor
final class UpdateBannerView: NSView {
    /// Room the sidebar gives the row.
    static var preferredHeight: CGFloat { AppUpdater.shared.notice == nil ? 0 : PestoMetrics.rowHeight }

    var colors = SidebarColors() { didSet { if colors != oldValue { row?.colors = colors } } }
    private var shown: UpdateNotice?
    private var row: UpdateRow?

    override init(frame: NSRect) {
        super.init(frame: frame)
        observe()
    }

    required init?(coder: NSCoder) { fatalError() }

    override var isFlipped: Bool { true }

    private func observe() {
        let notice = withObservationTracking { AppUpdater.shared.notice } onChange: { [weak self] in
            Task { @MainActor in self?.observe() }
        }
        guard notice != shown else { return }
        shown = notice
        guard let notice else {
            row?.removeFromSuperview()
            row = nil
            return
        }
        // The next step of the same update changes the words in place.
        if let row { return row.show(notice) }
        let r = UpdateRow(notice, colors: colors)
        addSubview(r)
        row = r
        needsLayout = true
    }

    override func layout() {
        super.layout()
        row?.frame = bounds.insetBy(dx: PestoMetrics.rowInset, dy: 0)
    }

    override func hitTest(_ point: NSPoint) -> NSView? {
        let hit = super.hitTest(point)
        return hit === self ? nil : hit
    }
}

@MainActor
private final class UpdateRow: NSView {
    var colors: SidebarColors { didSet { recolor() } }
    private let icon = NSImageView()
    private let title = NSTextField.sidebarLabel(size: PestoMetrics.titleSize)
    private let detail = NSTextField.sidebarLabel(size: 12)
    private let close = NSImageView()
    private var hovering = false {
        didSet {
            guard hovering != oldValue else { return }
            detail.isHidden = hovering
            close.isHidden = !hovering
            recolor()
        }
    }

    init(_ notice: UpdateNotice, colors: SidebarColors) {
        self.colors = colors
        super.init(frame: .zero)
        wantsLayer = true
        layer?.cornerCurve = .continuous
        icon.imageScaling = .scaleNone
        title.lineBreakMode = .byTruncatingTail
        detail.alignment = .right
        close.image = SidebarSymbols.image("xmark", size: 10, weight: .medium)
        close.imageScaling = .scaleNone
        close.isHidden = true
        _ = ArcTooltipAnchorView.attach(to: close, help: "Dismiss")
        for v in [icon, title, detail, close] as [NSView] { addSubview(v) }
        setAccessibilityElement(true)
        setAccessibilityRole(.button)
        show(notice)
        recolor()
    }

    required init?(coder: NSCoder) { fatalError() }

    override var isFlipped: Bool { true }

    func show(_ notice: UpdateNotice) {
        icon.image = SidebarSymbols.image(notice.restarts ? "arrow.clockwise" : "arrow.down.circle", size: 14.5, weight: .medium)
        title.stringValue = notice.title
        detail.stringValue = notice.detail
        setAccessibilityLabel("\(notice.title), \(notice.detail)")
        needsLayout = true
    }

    private func recolor() {
        layer?.backgroundColor = (hovering ? colors.selectedFill : colors.hoverFill).cgColor
        icon.contentTintColor = colors.textPrimary
        title.textColor = colors.textPrimary
        detail.textColor = colors.textSecondary
        close.contentTintColor = colors.textSecondary
    }

    override func layout() {
        super.layout()
        layer?.cornerRadius = PestoMetrics.tabFillCorner
        let h = bounds.height, side = PestoMetrics.favicon, end = bounds.width - PestoMetrics.rowLeading
        func place(_ label: NSTextField, x: CGFloat, width: CGFloat) {
            let lh = label.intrinsicContentSize.height
            label.frame = NSRect(x: x - SidebarText.inset, y: ((h - lh) / 2).rounded(), width: width + 2 * SidebarText.inset, height: lh)
        }
        icon.frame = NSRect(x: PestoMetrics.rowLeading, y: 0, width: side, height: h)
        close.frame = NSRect(x: end - side, y: 0, width: side, height: h)
        let dw = ceil(detail.intrinsicContentSize.width)
        place(detail, x: end - dw, width: dw)
        let x = icon.frame.maxX + CGFloat(SidebarRowLook.newTabTitleGap)
        place(title, x: x, width: max(0, end - max(dw, side) - 8 - x))
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        for t in trackingAreas where t.owner === self { removeTrackingArea(t) }
        addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect], owner: self, userInfo: nil))
    }

    override func mouseEntered(with event: NSEvent) { hovering = true }
    override func mouseExited(with event: NSEvent) { hovering = false }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override var mouseDownCanMoveWindow: Bool { false }
    override func mouseDown(with event: NSEvent) {}

    override func mouseUp(with event: NSEvent) {
        let p = convert(event.locationInWindow, from: nil)
        guard bounds.contains(p) else { return }
        if !close.isHidden, p.x >= close.frame.minX - 5 { AppUpdater.shared.dismissNotice() } else { AppUpdater.shared.pressNotice() }
    }

    override func accessibilityPerformPress() -> Bool {
        AppUpdater.shared.pressNotice()
        return true
    }
}
