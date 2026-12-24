import AppKit

/// The size of a download's row: a 40 pt picture with 6 pt corners, 8 pt in, its name and age beside it.
enum DownloadsTrayMetrics {
    static let thumbnail: CGFloat = 40
}

/// A download as the Downloads panel lists it, and the Little Window's download card (bug-1928): there a larger badge, the ✕ only under the pointer.
final class DownloadsTrayRowView: NSView, NSDraggingSource {
    var colors = SidebarColors() { didSet { refresh() } }
    private var listed: DownloadHistory.Listed?
    /// The finished file this row stands for (live rows have nothing to open or drag yet).
    private var entry: DownloadHistory.Entry? {
        if case .finished(let e)? = listed { return e }
        return nil
    }
    var now = Date() { didSet { refreshAge() } }
    private let thumb = NSView()
    /// A running download's progress badge in the picture's place, and its ✕ (bug-1747).
    private let badge: DownloadProgressBadgeView
    /// The Little Window's card (bug-1928): its ✕ shows only while the pointer is over the row.
    private let cancelOnHover: Bool
    private let cancel = DownloadsTrayCancelButton()
    /// The Downloads menu's row; the Little Window's card is the larger one.
    private let small: Bool
    private let name: NSTextField
    private let age: NSTextField
    private var downAt: NSPoint?
    /// The hover card (bug-896): the space's hover fill under the pointer, the selected tab's while pressed.
    private let card = CALayer()
    private var hovered = false {
        didSet {
            guard hovered != oldValue else { return }
            if cancelOnHover { refresh() } else { refreshCard() }
        }
    }
    private var pressed = false { didSet { if pressed != oldValue { refreshCard() } } }
    /// The list is up: a closing list lights no row.
    var listOpen = false {
        didSet {
            guard listOpen != oldValue else { return }
            if !listOpen { hovered = false; pressed = false }
            // A list opening under a resting pointer lights the row under it.
            else if let w = window { hovered = bounds.contains(convert(w.mouseLocationOutsideOfEventStream, from: nil)) }
            refreshCard()
        }
    }

    init(badgeSide: CGFloat = DownloadBin.rowBadgeSize, cancelOnHover: Bool = false, small: Bool = false) {
        self.small = small
        name = .sidebarLabel(size: small ? ListPanelLayout.Small.nameText : 14)
        age = .sidebarLabel(size: small ? ListPanelLayout.Small.ageText : 12)
        badge = DownloadProgressBadgeView(side: badgeSide)
        self.cancelOnHover = cancelOnHover
        super.init(frame: .zero)
        wantsLayer = true
        card.cornerRadius = small ? 8 : DownloadsTrayRow.corner
        card.cornerCurve = .continuous
        card.actions = ["backgroundColor": NSNull(), "position": NSNull(), "bounds": NSNull()]
        layer?.addSublayer(card)
        thumb.wantsLayer = true
        thumb.layer?.cornerRadius = small ? 5 : 6
        thumb.layer?.cornerCurve = .continuous
        thumb.layer?.masksToBounds = true
        thumb.layer?.contentsGravity = .resizeAspectFill
        addSubview(thumb)
        badge.isHidden = true
        addSubview(badge)
        name.lineBreakMode = .byTruncatingMiddle
        addSubview(name)
        addSubview(age)
        cancel.isHidden = true
        cancel.onPress = { [weak self] in
            guard case .live(let l)? = self?.listed, l.running else { return }
            DownloadHistory.shared.control(l.id, .cancel)
        }
        addSubview(cancel)
    }

    required init?(coder: NSCoder) { fatalError() }

    override var isFlipped: Bool { true }
    /// In a menu that opened by itself the first click counts.
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    /// Also when only a thumbnail arrived, and on every progress report.
    func show(_ l: DownloadHistory.Listed) {
        listed = l
        refresh()
    }

    private func refresh() {
        let ink: NSColor = colors.isDark ? .white : .black
        name.textColor = ink.withAlphaComponent(0.82)
        age.textColor = ink.withAlphaComponent(0.5)
        cancel.ink = ink.withAlphaComponent(0.5)
        cancel.boxFill = colors.hoverFill
        refreshCard()
        guard let listed else { return }
        var image: NSImage?
        let picture: DownloadsTrayRow.Picture
        switch listed {
        case .finished(let e):
            name.stringValue = (e.path as NSString).lastPathComponent
            // The file's icon until its own picture is made.
            image = DownloadHistory.shared.thumbnail(for: e.path) ?? NSWorkspace.shared.icon(forFile: e.path)
            picture = .file
        case .live(let l):
            // Arc's (bug-1747): running, the Library button's badge; cancelled or failed, nothing.
            name.stringValue = l.name
            picture = DownloadsTrayRow.picture(finished: false, running: l.running)
            if picture == .badge { badge.set(progress: DownloadList.progress([l]) ?? 0) }
        }
        badge.isHidden = picture != .badge
        let showsCancel: Bool = if case .live(let l) = listed {
            cancelOnHover ? LittleDownloadCard.showsCancel(running: l.running, hovered: hovered) : DownloadsTrayRow.showsCancel(running: l.running)
        } else { false }
        if cancel.isHidden == showsCancel {
            cancel.isHidden = !showsCancel
            needsLayout = true
        }
        if picture != .file {
            thumb.layer?.contents = nil
            thumb.layer?.backgroundColor = nil
        } else if let image {
            // .aspectRatio(contentMode: .fill): the layer fills and crops.
            let scale = window?.backingScaleFactor ?? 2
            var rect = NSRect(x: 0, y: 0, width: DownloadsTrayMetrics.thumbnail, height: DownloadsTrayMetrics.thumbnail)
            thumb.layer?.contents = image.cgImage(forProposedRect: &rect, context: nil, hints: [.ctm: AffineTransform(scale: scale)])
            thumb.layer?.contentsScale = scale
            thumb.layer?.backgroundColor = nil
        }
        refreshAge()
    }

    /// "54 seconds ago", "6 minutes ago"; progress, "Failed to Download" or "Cancelled · from site.com" (DownloadRow).
    private func refreshAge() {
        guard let listed else { return }
        let state: DownloadRow.State
        var host: String?
        switch listed {
        case .finished(let e): state = .finished(at: e.date)
        case .live(let l): (state, host) = (l.row, l.host)
        }
        let s = DownloadRow.subtitle(state, now: now, host: host)
        if age.stringValue != s { age.stringValue = s }
    }

    private var fill: DownloadsTrayRow.Fill {
        DownloadsTrayRow.fill(open: listOpen, hovered: hovered, pressed: pressed, canOpen: entry != nil)
    }

    private func refreshCard() {
        let color: NSColor = switch fill {
        case .none: .clear
        case .hover: colors.hoverFill
        case .pressed: colors.selectedFill
        }
        card.backgroundColor = color.cgColor
        // Arc's ✕ takes the hover fill in its box while the row is hovered (bug-1747).
        cancel.boxShown = listOpen && hovered
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        for t in trackingAreas where t.owner === self { removeTrackingArea(t) }
        addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect], owner: self, userInfo: nil))
    }

    override func mouseEntered(with event: NSEvent) { hovered = true }
    override func mouseExited(with event: NSEvent) { hovered = false }

    override func layout() {
        super.layout()
        let t = small ? ListPanelLayout.Small.picture : DownloadsTrayMetrics.thumbnail, pad = small ? (bounds.height - t) / 2 : DownloadsTrayRow.pad
        // In the menu it lights as wide as the rows under it.
        card.frame = bounds.insetBy(dx: small ? ListPanelLayout.pickInset : pad, dy: small ? ListPanelLayout.pickInset : 0)
        thumb.frame = NSRect(x: 8, y: pad, width: t, height: t)
        let b = badge.side
        badge.frame = NSRect(x: thumb.frame.midX - b / 2, y: thumb.frame.midY - b / 2, width: b, height: b)
        let box = DownloadsTrayRow.cancelBox
        cancel.frame = NSRect(x: card.frame.maxX - DownloadsTrayRow.cancelInset - box, y: (bounds.height - box) / 2, width: box, height: box)
        // HStack(spacing: 13); VStack(spacing: -1) of 17 + 15 with 1 pt on top, centred. The name ends
        // 8 pt inside the hover card, as it starts 8 pt in from the card's thumbnail, or before the ✕.
        let end = cancel.isHidden ? card.frame.maxX : cancel.frame.minX
        let x = 8 + t + (small ? 9 : 13), w = max(0, end - 8 - x)
        let top = pad + (t - 32) / 2 + 1
        if small {
            name.frame = NSRect(x: x - SidebarText.inset, y: 5, width: w + 2 * SidebarText.inset, height: 16)
            age.frame = NSRect(x: x - SidebarText.inset, y: 20, width: w + 2 * SidebarText.inset, height: 14)
            return
        }
        name.frame = NSRect(x: x - SidebarText.inset, y: top, width: w + 2 * SidebarText.inset, height: 17)
        age.frame = NSRect(x: x - SidebarText.inset, y: top + 16, width: w + 2 * SidebarText.inset, height: 15)
    }

    // MARK: Click and drag

    override var mouseDownCanMoveWindow: Bool { false }

    override func mouseDown(with event: NSEvent) {
        downAt = event.locationInWindow
        pressed = true
    }

    override func mouseDragged(with event: NSEvent) {
        guard let start = downAt, let entry else { return }
        let p = event.locationInWindow
        guard hypot(p.x - start.x, p.y - start.y) > 3 else { return }
        downAt = nil
        let item = NSDraggingItem(pasteboardWriter: URL(fileURLWithPath: entry.path) as NSURL)
        // Arc drags the row as it looks under the pointer, its hover card, picture, name and age (bug-1747); Pesto dragged
        // the picture alone.
        if let image = dragImage() {
            item.setDraggingFrame(card.frame, contents: image)
        } else {
            let image = DownloadHistory.shared.thumbnail(for: entry.path) ?? NSWorkspace.shared.icon(forFile: entry.path)
            item.setDraggingFrame(thumb.frame, contents: image)
        }
        beginDraggingSession(with: [item], event: event, source: self)
    }

    override func mouseUp(with event: NSEvent) {
        defer { downAt = nil; pressed = false }
        guard downAt != nil, let entry, bounds.contains(convert(event.locationInWindow, from: nil)) else { return }
        NSWorkspace.shared.open(URL(fileURLWithPath: entry.path))
    }

    /// Arc's Download Context Menu, as on Library ▸ Downloads (bug-272): Cancel Download on a running
    /// row, Open, Copy and Show in Finder on a finished one.
    override func menu(for event: NSEvent) -> NSMenu? {
        guard let listed else { return nil }
        let menu = NSMenu()
        DownloadRowMenu.fill(menu, for: listed)
        return menu.items.isEmpty ? nil : menu
    }

    /// The row's hover card as it shows under the pointer, with its picture, name and age: Arc's drag image (bug-1747).
    func dragImage() -> NSImage? {
        guard let layer, card.frame.width > 0, card.frame.height > 0 else { return nil }
        let scale = window?.backingScaleFactor ?? 2
        let size = card.frame.size
        guard let ctx = CGContext(data: nil, width: Int(size.width * scale), height: Int(size.height * scale), bitsPerComponent: 8,
                                  bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        // Drawn in the hover card's fill, whatever the press shows in place.
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        let fill = card.backgroundColor
        card.backgroundColor = colors.hoverFill.cgColor
        ctx.scaleBy(x: scale, y: scale)
        // The row is flipped (y down); the bitmap's y goes up.
        ctx.translateBy(x: -card.frame.minX, y: size.height + card.frame.minY)
        ctx.scaleBy(x: 1, y: -1)
        layer.render(in: ctx)
        card.backgroundColor = fill
        CATransaction.commit()
        guard let cg = ctx.makeImage() else { return nil }
        return NSImage(cgImage: cg, size: size)
    }

    /// Dragged out, the row stays picked until the drop (bug-896).
    func draggingSession(_ session: NSDraggingSession, endedAt screenPoint: NSPoint, operation: NSDragOperation) {
        pressed = false
        if let w = window { hovered = bounds.contains(convert(w.mouseLocationOutsideOfEventStream, from: nil)) }
    }

    func draggingSession(_ session: NSDraggingSession, sourceOperationMaskFor context: NSDraggingContext) -> NSDragOperation {
        context == .outsideApplication ? [.copy, .generic] : .copy
    }
}

/// Arc's ✕ on a running download's row (bug-1747): a 10 pt cross in the age line's grey, in a 24 pt box with 6 pt
/// corners that takes the hover fill while the row is hovered. A click cancels the download.
@MainActor
private final class DownloadsTrayCancelButton: NSView {
    var onPress: () -> Void = {}
    var ink = NSColor.white.withAlphaComponent(0.5) { didSet { glyph.contentTintColor = ink } }
    var boxFill = NSColor.clear { didSet { refresh() } }
    var boxShown = false { didSet { if boxShown != oldValue { refresh() } } }
    private let glyph = NSImageView()
    private var down = false

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        layer?.cornerRadius = DownloadsTrayRow.cancelCorner
        layer?.cornerCurve = .continuous
        glyph.imageScaling = .scaleNone
        glyph.image = NSImage(systemSymbolName: "xmark", accessibilityDescription: nil)?
            .withSymbolConfiguration(.init(pointSize: DownloadsTrayRow.cancelGlyph + 2, weight: .regular))
        glyph.contentTintColor = ink
        addSubview(glyph)
        setAccessibilityRole(.button)
        setAccessibilityLabel("Cancel Download")
    }

    required init?(coder: NSCoder) { fatalError() }

    override var isFlipped: Bool { true }
    override var mouseDownCanMoveWindow: Bool { false }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    private func refresh() {
        layer?.backgroundColor = boxShown ? boxFill.cgColor : nil
    }

    override func layout() {
        super.layout()
        glyph.frame = bounds
    }

    override func mouseDown(with event: NSEvent) { down = true }

    override func mouseUp(with event: NSEvent) {
        defer { down = false }
        guard down, bounds.contains(convert(event.locationInWindow, from: nil)) else { return }
        onPress()
    }

    override func accessibilityPerformPress() -> Bool {
        onPress()
        return true
    }
}
