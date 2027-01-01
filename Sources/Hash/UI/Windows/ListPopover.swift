import AppKit
import HashCore

/// One of several buttons side by side in a list's row: the pointer and the arrows pick it as they pick a row.
@MainActor
protocol ListPopoverCell: NSView {
    var isEnabled: Bool { get }
    var hovered: Bool { get }
    var picked: Bool { get set }
    var onHover: () -> Void { get set }
    func press()
}

/// Dia's pop-up lists (search, downloads, extensions): one see-through panel with an optional search field and rows the
/// pointer or the arrows pick. A click elsewhere, Escape or another app in front closes it.
@MainActor
final class ListPopover: NSPanel {
    enum Trailing {
        case none, chevron
        case text(String)
        case count(Int)
        /// A control that follows the row: a click anywhere on it runs the row.
        case control(NSView)
        /// Small buttons at the row's end: symbol, tooltip, what a press does (the button, to hang a menu from).
        case buttons([(symbol: String, help: String, run: (NSView) -> Void)])
    }

    struct Row {
        enum Kind { case heading, separator, item, note }
        var kind = Kind.item
        var title = ""
        /// Grey, after the title.
        var detail = ""
        var icon: NSImage?
        var symbol: String?
        var trailing = Trailing.none
        /// Runs on a click or Return. True keeps the panel open.
        var run: (() -> Bool)?
        var menu: (() -> NSMenu?)?
        /// A view of its own in place of icon and title (a download).
        var view: NSView?
        var viewHeight: CGFloat = 56
        /// The buttons in `view`, each picked on its own.
        var cells: [any ListPopoverCell] = []
        /// It only says something: no press, and not dimmed for that.
        var informs = false

        static func heading(_ title: String) -> Row { Row(kind: .heading, title: title) }
        static let separator = Row(kind: .separator)
        static func note(_ title: String) -> Row { Row(kind: .note, title: title) }

        func height(_ look: Look) -> CGFloat {
            switch kind {
            case .heading: return look == .add ? ListPanelLayout.Add.heading : ListPanelLayout.heading
            case .separator: return look == .add ? ListPanelLayout.Add.separator : ListPanelLayout.separator
            case .item: return view != nil ? viewHeight : look == .small ? ListPanelLayout.Small.row : look == .add ? ListPanelLayout.Add.row : Metrics.row
            case .note: return look == .small ? ListPanelLayout.Small.note : 64
            }
        }
        var isSelectable: Bool { kind == .item && run != nil }
        /// A command that can't run now: there, dimmed, and passed over.
        var isDimmed: Bool { kind == .item && run == nil && view == nil && !informs }
    }

    /// Dia's lists, a smaller one (Downloads), or the Add menu: a field in a box, tighter rows, and buttons side by side.
    enum Look { case list, small, add }

    enum Metrics {
        static let width = ListPanelLayout.width
        /// A menu of commands (the sidebar's + and •••).
        static let menuWidth: CGFloat = 232
        static let corner = ListPanelLayout.corner
        static let inset = ListPanelLayout.inset
        static let row = ListPanelLayout.row
        static let search = ListPanelLayout.search
        static let maxHeight: CGFloat = 620
    }

    /// The rows for what is typed.
    private let rows: (String) -> [Row]
    private let list: ListPopoverView
    let kind: String
    private weak var anchor: NSView?
    /// The part of `anchor` it hangs from, in the view's own coordinates; nil for the whole view.
    private let anchorRect: NSRect?
    private let side: PopoverPlacement.Side
    /// It hangs from where the right button was pressed (`anchorRect`), not from a button.
    var opensAtPointer = false
    private let alignedRight: Bool
    private let onClose: () -> Void
    private var monitors: [Any] = []
    private var observers: [Any] = []
    private(set) var isClosing = false
    /// For the sidebar it hangs from: out under an open list, free to go once the list fades (bug-2297).
    var holdsSidebar: Bool { isVisible && !isClosing }
    /// It opened without being asked for (a download started): the keyboard stays where it was, and it goes once the pointer
    /// has been off it for a while, unless it was used.
    var leavesByItself = false
    var leavesAfter = DownloadBin.listStays
    private var lastSeen = Date(), leaving: Timer?
    /// A share list is up over it: presses there, and its windows in front, leave it open.
    var staysOpen = false

    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }

    /// `search` is the field's placeholder and the shortcut shown at its end; nil has no field.
    init(kind: String, anchor: NSView, anchorRect: NSRect? = nil, side: PopoverPlacement.Side, alignedRight: Bool, search: (placeholder: String, hint: String)?, width: CGFloat = Metrics.width, look: Look = .list,
         rows: @escaping (String) -> [Row], onClose: @escaping () -> Void) {
        self.rows = rows
        self.kind = kind
        self.anchor = anchor
        self.anchorRect = anchorRect
        self.side = side
        self.alignedRight = alignedRight
        self.onClose = onClose
        list = ListPopoverView(width: width, search: search, look: look)
        super.init(contentRect: NSRect(x: 0, y: 0, width: width, height: 200), styleMask: [.borderless, .nonactivatingPanel, .fullSizeContentView],
                   backing: .buffered, defer: false)
        backgroundColor = .clear
        isOpaque = false
        hasShadow = true
        hidesOnDeactivate = false
        isReleasedWhenClosed = false
        animationBehavior = .none
        collectionBehavior = [.fullScreenAuxiliary]
        appearance = NSApp.effectiveAppearance
        contentView = list
        list.onQuery = { [weak self] in self?.reload() }
        list.onRun = { [weak self] row in self?.pick(row) }
        list.onEscape = { [weak self] in if self?.staysOpen == false { self?.dismiss() } }
    }

    func show() {
        guard let anchor, let parent = anchor.window else { return }
        _ = MenuPresses.shared
        ArcTooltipController.shared.dismiss()
        reload()
        // Off the floating sidebar's panel too: a child of its window goes where that goes.
        parent.addChildWindow(self, ordered: .above)
        if leavesByItself { waitToLeave() } else {
            makeKeyAndOrderFront(nil)
            list.focus()
        }
        watch()
        guard !ReduceMotion.isOn else { return }
        list.animateIn(from: side, gently: leavesByItself)
    }

    /// Another download landed: it stays as long again.
    func stay() { lastSeen = Date() }

    private func waitToLeave() {
        stay()
        leaving = Timer.scheduledTimer(withTimeInterval: 0.25, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self, !self.isClosing else { return }
                if self.isKeyWindow { self.leavesByItself = false }
                if self.staysOpen || self.frame.contains(NSEvent.mouseLocation) { self.stay() }
                if DownloadBin.listLeaves(taken: !self.leavesByItself, idle: Date().timeIntervalSince(self.lastSeen), stays: self.leavesAfter) { return self.dismiss() }
                if !self.leavesByItself { self.leaving?.invalidate() }
            }
        }
    }

    /// Lists again, for a change while it is open; the highlighted row stays.
    func reload(keepingSelection: Bool = false) {
        list.picksFirst = !leavesByItself
        list.set(rows(list.query), keepingSelection: keepingSelection)
        place()
    }

    private let changes = ObservationGate()

    /// Lists again whenever what `read` reads does, while it is open. What it reads outlives the list, so nothing it is
    /// handed may hold the list (bug-2343).
    func follow(_ read: @escaping () -> Void) {
        changes.track(read) { [weak self] in
            guard let self, !self.isClosing else { return }
            self.reload(keepingSelection: true)
            self.follow(read)
        }
    }

    private func place() {
        guard let anchor, let window = anchor.window, let screen = window.screen ?? NSScreen.main else { return }
        let at = window.convertToScreen(anchor.convert(anchorRect ?? anchor.bounds, to: nil))
        let size = CGSize(width: list.width, height: min(Metrics.maxHeight, list.wantedHeight))
        let frame = opensAtPointer ? PopoverPlacement.atPointer(size: size, point: CGPoint(x: at.minX, y: at.maxY), screen: screen.visibleFrame)
            : PopoverPlacement.frame(size: size, anchor: at, side: side, alignedRight: alignedRight, gap: list.look == .add ? ListPanelLayout.Add.gap : 6, screen: screen.visibleFrame)
        list.arrowX = at.midX - frame.minX
        setFrame(frame, display: true)
        invalidateShadow()
    }

    private func pick(_ row: Row) {
        guard let run = row.run else { return }
        if !run() { dismiss() }
    }

    private func watch() {
        monitors.append(NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown, .otherMouseDown]) { [weak self] e in
            guard let self, e.window !== self, !self.staysOpen else { return e }
            // A menu of a row's own is a window too.
            if let w = e.window, w.level.rawValue >= NSWindow.Level.popUpMenu.rawValue { return e }
            let onAnchor = self.anchor.map { a in a !== a.window?.contentView && a.window === e.window && a.bounds.contains(a.convert(e.locationInWindow, from: nil)) } == true
            self.dismiss()
            // The button that opened it only closes it.
            return onAnchor ? nil : e
        } as Any)
        // Escape closes it wherever the keyboard is: with the floating sidebar's panel key it closed the browser window (bug-1938).
        monitors.append(NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] e in
            guard let self, e.keyCode == 53, e.window !== self, !self.staysOpen else { return e }
            self.dismiss()
            return nil
        } as Any)
        observers.append(NotificationCenter.default.addObserver(forName: NSApplication.didResignActiveNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { if self?.staysOpen == false { self?.dismiss() } }
        })
        // A dialog over the window: the list would stay open behind it.
        observers.append(NotificationCenter.default.addObserver(forName: NSWindow.willBeginSheetNotification, object: parent, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.dismiss() }
        })
        observers.append(NotificationCenter.default.addObserver(forName: NSWindow.willCloseNotification, object: parent, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.dismiss() }
        })
    }

    func dismiss() {
        guard !isClosing else { return }
        isClosing = true
        leaving?.invalidate()
        MenuPresses.shared.closed(kind)
        monitors.forEach(NSEvent.removeMonitor)
        observers.forEach(NotificationCenter.default.removeObserver)
        monitors = []
        observers = []
        ignoresMouseEvents = true
        // Nobody closed it: it goes back into its button, slowly enough to see (bug-2297).
        let gently = leavesByItself && !ReduceMotion.isOn
        if gently { list.animateOut(to: side, for: DownloadBin.Leaving.menuFade) }
        let owner = parent, wasKey = isKeyWindow
        onClose()
        if wasKey { owner?.makeKey() }
        NSAnimationContext.runAnimationGroup { c in
            c.duration = gently ? DownloadBin.Leaving.menuFade : 0.1
            if gently { c.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut) }
            animator().alphaValue = 0
        } completionHandler: { [self] in
            MainActor.assumeIsolated {
                parent?.removeChildWindow(self)
                orderOut(nil)
            }
        }
    }
}

/// The panel's content: the blur, the field and the rows.
@MainActor
final class ListPopoverView: NSView, NSTextFieldDelegate {
    private typealias M = ListPopover.Metrics
    let width: CGFloat
    let look: ListPopover.Look
    /// Its button's middle, from the panel's left edge.
    var arrowX: CGFloat = 0
    var onQuery: () -> Void = {}
    var onRun: (ListPopover.Row) -> Void = { _ in }
    var onEscape: () -> Void = {}
    private(set) var shown: [ListPopover.Row] = []
    private let blur = NSVisualEffectView()
    /// Holds the layers below, over the blur: a layer of the view's own draws under its subviews.
    private let chrome = FlippedView()
    /// Dia's list is darker than the system's menus: a tint over the blur.
    private let tint = CALayer()
    private let edge = CALayer()
    /// The Add menu's field stands in a box.
    private let fieldBox = CALayer()
    private let field: NSTextField?
    private let glass = NSImageView()
    private let hint = NSTextField(labelWithString: "")
    private let scroll = NSScrollView()
    private let content = FlippedView()
    private var views: [ListPopoverRowView] = []
    /// Off while it has no keyboard: Return would go nowhere, so no row looks picked.
    var picksFirst = true
    private var spot: AddPanelList.Spot? { didSet { if spot != oldValue { refreshSelection(from: oldValue) } } }
    /// The picked line.
    private(set) var selected: Int? {
        get { spot?.line }
        set { spot = newValue.map { .init(line: $0) } }
    }
    private var corner: CGFloat { look == .add ? ListPanelLayout.Add.corner : M.corner }
    private var inset: CGFloat { look == .add ? ListPanelLayout.Add.inset : M.inset }
    /// The Add menu's stickers fly a little out of their line: the list they are in is that much larger at its sides and its top.
    private var room: CGFloat { look == .add ? ListPanelLayout.Add.inset : 0 }
    private var sky: CGFloat { 2 * room }
    /// The Add menu before anything is typed: nothing is picked until the pointer or the arrows are on it.
    private var rests: Bool { look == .add && query.allSatisfy(\.isWhitespace) }

    var query: String { field?.stringValue ?? "" }

    init(width: CGFloat, search: (placeholder: String, hint: String)?, look: ListPopover.Look = .list) {
        self.width = width
        self.look = look
        field = search == nil ? nil : NSTextField()
        super.init(frame: NSRect(x: 0, y: 0, width: width, height: 200))
        wantsLayer = true
        blur.material = .menu
        blur.blendingMode = .behindWindow
        blur.state = .active
        blur.maskImage = NSImage.roundedMask(radius: look == .add ? ListPanelLayout.Add.corner : M.corner)
        blur.autoresizingMask = [.width, .height]
        blur.frame = bounds
        addSubview(blur)
        chrome.wantsLayer = true
        chrome.autoresizingMask = [.width, .height]
        chrome.frame = bounds
        addSubview(chrome)
        tint.cornerRadius = corner
        tint.cornerCurve = .continuous
        chrome.layer?.addSublayer(tint)
        if look == .add {
            fieldBox.cornerRadius = 10
            fieldBox.cornerCurve = .continuous
            chrome.layer?.addSublayer(fieldBox)
        }
        if let search, let field {
            glass.image = SidebarSymbols.image("magnifyingglass", size: look == .list ? 16 : 13, weight: .regular)
            glass.contentTintColor = .secondaryLabelColor
            addSubview(glass)
            field.isBordered = false
            field.drawsBackground = false
            field.focusRingType = .none
            let text = NSFont.systemFont(ofSize: look == .add ? ListPanelLayout.Add.fieldText : look == .small ? ListPanelLayout.Small.searchText : ListPanelLayout.searchText)
            field.font = text
            field.placeholderAttributedString = NSAttributedString(string: search.placeholder, attributes: [
                .font: text, .foregroundColor: look == .add ? NSColor.secondaryLabelColor : ListPanelInk.faint])
            field.usesSingleLineMode = true
            field.cell?.isScrollable = true
            field.delegate = self
            addSubview(field)
            hint.stringValue = search.hint
            hint.font = text
            hint.textColor = ListPanelInk.faint
            hint.alignment = .right
            addSubview(hint)
        }
        scroll.drawsBackground = false
        scroll.contentView.drawsBackground = false
        scroll.hasVerticalScroller = true
        scroll.autohidesScrollers = true
        scroll.scrollerStyle = .overlay
        scroll.documentView = content
        addSubview(scroll)
        edge.cornerRadius = corner
        edge.cornerCurve = .continuous
        edge.borderWidth = 1
        chrome.layer?.addSublayer(edge)
        setAccessibilityElement(false)
    }

    required init?(coder: NSCoder) { fatalError() }

    override var isFlipped: Bool { true }
    override var acceptsFirstResponder: Bool { true }

    func focus() { window?.makeFirstResponder(field ?? self) }

    private var top: CGFloat { look == .add ? ListPanelLayout.Add.search : field == nil ? M.inset : look == .small ? ListPanelLayout.Small.search : M.search }
    var wantedHeight: CGFloat { top + shown.reduce(0) { $0 + $1.height(look) } + inset }

    func set(_ rows: [ListPopover.Row], keepingSelection: Bool) {
        let old = keepingSelection ? selected : nil, offset = scroll.contentView.bounds.minY
        views.forEach { $0.removeFromSuperview() }
        shown = rows
        var y = sky
        let w = width - 2 * inset
        views = rows.enumerated().map { i, row in
            let v = ListPopoverRowView(row: row, look: look, frame: NSRect(x: room, y: y, width: w, height: row.height(look)))
            v.onHover = { [weak self] in
                if row.isSelectable { self?.selected = i }
                if let n = row.cells.firstIndex(where: { $0.hovered && $0.isEnabled }) { self?.spot = .init(line: i, cell: n) }
            }
            v.onClick = { [weak self] in self?.onRun(row) }
            for (n, cell) in row.cells.enumerated() { cell.onHover = { [weak self] in self?.spot = .init(line: i, cell: n) } }
            content.addSubview(v)
            y += row.height(look)
            return v
        }
        content.frame = NSRect(x: 0, y: 0, width: w + 2 * room, height: y)
        scroll.contentView.scroll(to: NSPoint(x: 0, y: keepingSelection ? offset : 0))
        spot = nil
        selected = old.flatMap { rows.indices.contains($0) && rows[$0].isSelectable ? $0 : nil } ?? (picksFirst && !rests ? rows.firstIndex(where: \.isSelectable) : nil)
        needsLayout = true
    }

    override func layout() {
        super.layout()
        if look == .add, let field {
            let h = ceil(field.fittingSize.height), box = NSRect(x: inset, y: inset, width: bounds.width - 2 * inset, height: ListPanelLayout.Add.field)
            glass.frame = NSRect(x: box.minX + 9, y: (box.midY - 10).rounded(), width: 20, height: 20)
            field.frame = NSRect(x: box.minX + 34, y: (box.midY - h / 2).rounded(), width: box.width - 44, height: h)
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            fieldBox.frame = box
            CATransaction.commit()
        } else if let field {
            let h = ceil(field.fittingSize.height)
            let small = look == .small
            let mid = small ? ListPanelLayout.Small.search / 2 + 1 : ListPanelLayout.fieldCenter, x: CGFloat = small ? 38 : 41, hw = hint.stringValue.isEmpty ? 0 : ceil(hint.fittingSize.width)
            glass.frame = NSRect(x: 16, y: (mid - 10).rounded(), width: 20, height: 20)
            field.frame = NSRect(x: x, y: (mid - h / 2).rounded(), width: bounds.width - x - hw - 20, height: h)
            hint.frame = NSRect(x: bounds.width - hw - 14, y: (mid - h / 2).rounded(), width: hw, height: h)
        }
        scroll.frame = NSRect(x: inset - room, y: top - sky, width: bounds.width - 2 * (inset - room), height: max(0, bounds.height - top + sky - inset))
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        edge.frame = bounds
        tint.frame = bounds
        CATransaction.commit()
        updateEdge()
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        updateEdge()
    }

    private func updateEdge() {
        let dark = effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
        fieldBox.backgroundColor = ListPanelInk.faintFill(dark: dark).cgColor
        tint.backgroundColor = ListPanelInk.surface(dark: dark).cgColor
        edge.borderColor = ListPanelInk.edge(dark: dark).cgColor
    }

    /// Dia's: it grows a little from the button's side as it fades in. `small`: it grows out of the button, for a menu that nobody pressed for.
    func animateIn(from side: PopoverPlacement.Side, gently: Bool = false) {
        guard let layer, let window else { return }
        window.alphaValue = 0
        NSAnimationContext.runAnimationGroup { c in
            c.duration = gently ? DownloadBin.Arriving.menuFade : 0.12
            window.animator().alphaValue = 1
        }
        let spring = CASpringAnimation(keyPath: "sublayerTransform")
        spring.mass = 1
        // By itself it grows from its button, with no swing.
        spring.stiffness = gently ? 480 : 520
        spring.damping = gently ? 44 : 38
        let s: CGFloat = gently ? DownloadBin.Arriving.menuScale : 0.96
        spring.fromValue = NSValue(caTransform3D: scaled(s, towards: side, x: gently ? min(max(arrowX, 0), bounds.width) : bounds.width / 2))
        spring.toValue = NSValue(caTransform3D: CATransform3DIdentity)
        spring.duration = min(gently ? 0.45 : 0.35, spring.settlingDuration)
        layer.add(spring, forKey: "open")
    }

    /// The other way: it draws in towards its button as the window fades.
    func animateOut(to side: PopoverPlacement.Side, for duration: TimeInterval) {
        let shrink = CABasicAnimation(keyPath: "sublayerTransform")
        shrink.toValue = NSValue(caTransform3D: scaled(0.9, towards: side, x: min(max(arrowX, 0), bounds.width)))
        shrink.duration = duration
        shrink.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
        shrink.fillMode = .forwards
        shrink.isRemovedOnCompletion = false
        layer?.add(shrink, forKey: "open")
    }

    /// The layer scales about its corner: this keeps the button's side still. The view is flipped, so is its layer.
    private func scaled(_ s: CGFloat, towards side: PopoverPlacement.Side, x: CGFloat) -> CATransform3D {
        var t = CATransform3DMakeScale(s, s, 1)
        t.m41 = (1 - s) * x
        t.m42 = side == .above ? (1 - s) * bounds.height : 0
        return t
    }

    // MARK: Picking

    private func refreshSelection(from old: AddPanelList.Spot?) {
        func show(_ at: AddPanelList.Spot?, _ on: Bool) {
            guard let at, views.indices.contains(at.line) else { return }
            if shown[at.line].cells.indices.contains(at.cell) { shown[at.line].cells[at.cell].picked = on } else { views[at.line].highlighted = on }
        }
        show(old, false)
        show(spot, true)
    }

    /// The Add menu has lines of buttons too: the arrows go both ways, and up from its first line back to the field.
    private func go(_ step: AddPanelList.Step) {
        spot = AddPanelList.moved(from: spot, step, lines: shown.map { $0.cells.isEmpty ? [$0.isSelectable] : $0.cells.map(\.isEnabled) })
        if let spot { content.scrollToVisible(views[spot.line].frame.insetBy(dx: 0, dy: -sky)) }
    }

    private func runPicked() {
        guard let spot, shown.indices.contains(spot.line) else { return }
        let row = shown[spot.line]
        row.cells.indices.contains(spot.cell) ? row.cells[spot.cell].press() : onRun(row)
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        guard look == .add else { return }
        trackingAreas.filter { $0.owner === self }.forEach(removeTrackingArea)
        addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect], owner: self))
    }
    override func mouseExited(with event: NSEvent) { if rests { spot = nil } }

    private func move(_ step: Int) {
        selected = ListSelection.moved(from: selected, by: step, count: shown.count) { shown[$0].isSelectable }
        if let selected { content.scrollToVisible(views[selected].frame.insetBy(dx: 0, dy: -4)) }
    }

    private func command(_ selector: Selector) -> Bool {
        switch selector {
        case #selector(NSResponder.moveDown(_:)) where rests: go(.down)
        case #selector(NSResponder.moveUp(_:)) where rests: go(.up)
        case #selector(NSResponder.moveLeft(_:)) where rests: go(.left)
        case #selector(NSResponder.moveRight(_:)) where rests: go(.right)
        case #selector(NSResponder.insertTab(_:)) where rests: go(.next)
        case #selector(NSResponder.insertBacktab(_:)) where rests: go(.previous)
        case #selector(NSResponder.moveDown(_:)), #selector(NSResponder.insertTab(_:)): move(1)
        case #selector(NSResponder.moveUp(_:)), #selector(NSResponder.insertBacktab(_:)): move(-1)
        case #selector(NSResponder.insertNewline(_:)): runPicked()
        // What is typed goes first, then the menu.
        case #selector(NSResponder.cancelOperation(_:)) where look == .add && !query.isEmpty:
            field?.stringValue = ""
            onQuery()
        case #selector(NSResponder.cancelOperation(_:)): onEscape()
        default: return false
        }
        return true
    }

    func control(_ control: NSControl, textView: NSTextView, doCommandBy selector: Selector) -> Bool { command(selector) }
    func controlTextDidChange(_ note: Notification) { onQuery() }

    override func keyDown(with event: NSEvent) { interpretKeyEvents([event]) }
    override func doCommand(by selector: Selector) { if !command(selector) { super.doCommand(by: selector) } }
    override func insertText(_ insertString: Any) {}
}

/// The colours of the pop-up lists and the command bar.
enum ListPanelInk {
    /// Over the blur: Dia's list is darker than the system's menus.
    static func surface(dark: Bool) -> NSColor { NSColor(DialogPalette(dark: dark).glass) }
    static func edge(dark: Bool) -> NSColor { dark ? NSColor.white.withAlphaComponent(ListPanelLayout.edge) : NSColor.black.withAlphaComponent(0.10) }
    /// A field's box and a button at rest in the Add menu.
    static func faintFill(dark: Bool) -> NSColor { dark ? NSColor.white.withAlphaComponent(0.07) : NSColor.black.withAlphaComponent(0.055) }
    /// A symbol before a row.
    static let symbol = ink(dark: 0.55, light: 0.55)
    /// Words that come second: an address after its title, "Switch to Tab".
    static let quiet = ink(dark: DialogPalette.dark.barQuietOpacity, light: DialogPalette.light.barQuietOpacity)
    /// The command bar's grey text before anything is typed.
    static let placeholder = ink(dark: 0.48, light: 0.46)
    /// Headings, a field's shortcut and chevrons.
    static let faint = ink(dark: ListPanelLayout.faintInk, light: 0.42)
    /// White on Dark and black on Light, read each time it is drawn: `labelColor` with an alpha keeps the ink of the
    /// appearance it was made in.
    static func ink(dark: CGFloat, light: CGFloat) -> NSColor {
        NSColor(name: nil) { a in
            a.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua ? NSColor(white: 1, alpha: dark) : NSColor(white: 0, alpha: light)
        }
    }
}

/// One row of a pop-up list.
@MainActor
private final class ListPopoverRowView: NSView {
    private let row: ListPopover.Row
    private let look: ListPopover.Look
    private var small: Bool { look == .small }
    var onHover: () -> Void = {}
    var onClick: () -> Void = {}
    var highlighted = false { didSet { if highlighted != oldValue { refresh() } } }
    private var buttons: [ListPopoverRowButton] = []
    private var pressed = false
    private let fill = CALayer()
    private var siteIcon: NSImageView?

    init(row: ListPopover.Row, look: ListPopover.Look, frame: NSRect) {
        self.row = row
        self.look = look
        super.init(frame: frame)
        wantsLayer = true
        fill.cornerRadius = look == .add ? ListPanelLayout.Add.rowCorner : 8
        fill.cornerCurve = .continuous
        layer?.addSublayer(fill)
        build()
        if row.kind == .item, row.cells.isEmpty {
            setAccessibilityElement(true)
            setAccessibilityRole(.button)
            setAccessibilityLabel(row.title)
        }
    }

    required init?(coder: NSCoder) { fatalError() }

    override var isFlipped: Bool { true }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    private func label(_ s: String, size: CGFloat, weight: NSFont.Weight = .regular, color: NSColor) -> NSTextField {
        let l = NSTextField(labelWithString: s)
        l.font = .systemFont(ofSize: size, weight: weight)
        l.textColor = color
        l.lineBreakMode = .byClipping
        l.sizeToFit()
        addSubview(l)
        return l
    }

    private func build() {
        let h = bounds.height
        switch row.kind {
        case .separator:
            fill.cornerRadius = 0
        case .heading:
            let add = look == .add, x: CGFloat = 8
            let l = label(row.title, size: add ? 12 : ListPanelLayout.headingText, weight: .semibold, color: add ? ListPanelInk.quiet : ListPanelInk.faint)
            l.frame = NSRect(x: x, y: ((add ? ListPanelLayout.Add.headingCenter : ListPanelLayout.headingCenter) - l.frame.height / 2).rounded(), width: bounds.width - 16, height: l.frame.height)
        case .note:
            let l = label(row.title, size: small ? ListPanelLayout.Small.rowText : 13, color: .secondaryLabelColor)
            l.alignment = .center
            l.frame = NSRect(x: 8, y: (h - 18) / 2, width: bounds.width - 16, height: 18)
        case .item:
            if let view = row.view {
                view.frame = bounds
                addSubview(view)
                return
            }
            let icon = NSImageView(frame: NSRect(x: 10, y: (h - 16) / 2, width: 16, height: 16))
            if row.icon?.isTemplate == false {
                siteIcon = icon  // refresh() draws it, for the list's light or dark
            } else {
                icon.image = row.icon ?? row.symbol.flatMap { SidebarSymbols.image($0, size: 14, weight: .regular) }
                icon.imageScaling = row.icon == nil ? .scaleNone : .scaleProportionallyUpOrDown
                icon.contentTintColor = row.isDimmed ? ListPanelInk.faint : .secondaryLabelColor
            }
            icon.wantsLayer = true
            icon.layer?.cornerRadius = 3
            icon.layer?.masksToBounds = row.icon != nil
            addSubview(icon)
            var right = bounds.width - 10
            switch row.trailing {
            case .none: break
            case .chevron:
                let c = NSImageView(frame: NSRect(x: right - 9, y: (h - 12) / 2, width: 10, height: 12))
                c.image = SidebarSymbols.image("chevron.right", size: 12, weight: .medium)
                c.contentTintColor = ListPanelInk.faint
                addSubview(c)
                right -= 18
            case .text(let s):
                let l = label(s, size: 12, color: look == .add ? ListPanelInk.quiet : .tertiaryLabelColor), most = bounds.width * 0.42
                fadeEnd(l, room: most)
                l.frame = NSRect(x: right - min(most, l.frame.width), y: ((h - l.frame.height) / 2).rounded(), width: min(most, l.frame.width), height: l.frame.height)
                right = l.frame.minX - 8
            case .count(let n):
                let l = label("\(n)", size: 11, weight: .medium, color: .secondaryLabelColor)
                l.alignment = .center
                l.wantsLayer = true
                l.layer?.cornerRadius = 4
                l.layer?.backgroundColor = NSColor.gray.withAlphaComponent(0.25).cgColor
                let w = max(18, l.frame.width + 6)
                l.frame = NSRect(x: right - w, y: ((h - 16) / 2).rounded(), width: w, height: 16)
                right = l.frame.minX - 8
            case .control(let v):
                let size = v.intrinsicContentSize
                v.frame = NSRect(x: right - size.width, y: ((h - size.height) / 2).rounded(), width: size.width, height: size.height)
                addSubview(v)
                right -= size.width + 8
            case .buttons(let list):
                for b in list.reversed() {
                    let v = ListPopoverRowButton(symbol: b.symbol, help: b.help, run: b.run)
                    v.frame = NSRect(x: right - 24, y: (h - 24) / 2, width: 24, height: 24)
                    addSubview(v)
                    buttons.append(v)
                    right -= 26
                }
            }
            let title = label(row.title, size: small ? ListPanelLayout.Small.rowText : ListPanelLayout.rowText, color: row.isDimmed ? ListPanelInk.faint : .labelColor)
            let x: CGFloat = look == .add ? 34 : 32, th = title.frame.height, room = max(0, right - x)
            fadeEnd(title, room: row.detail.isEmpty ? room : room - min(row.detail.isEmpty ? 0 : room * 0.4, room) - 8)
            if row.detail.isEmpty {
                title.frame = NSRect(x: x, y: ((h - th) / 2).rounded(), width: room, height: th)
            } else {
                let detail = label(row.detail, size: 12, color: .secondaryLabelColor)
                let dw = min(detail.frame.width, room * 0.4), tw = min(title.frame.width, room - dw - 8)
                title.frame = NSRect(x: x, y: ((h - th) / 2).rounded(), width: tw, height: th)
                fadeEnd(detail, room: room - tw - 8)
                detail.frame = NSRect(x: x + tw + 8, y: ((h - detail.frame.height) / 2).rounded(), width: room - tw - 8, height: detail.frame.height)
            }
        }
        refresh()
    }

    /// A name too long for its room fades out at its end, as Dia's do.
    private func fadeEnd(_ label: NSTextField, room: CGFloat) {
        guard label.frame.width > room, room > 30 else { return }
        label.toolTip = label.stringValue
        label.wantsLayer = true
        let mask = CAGradientLayer()
        mask.frame = CGRect(x: 0, y: 0, width: room, height: label.frame.height)
        mask.startPoint = CGPoint(x: 0, y: 0.5)
        mask.endPoint = CGPoint(x: 1, y: 0.5)
        mask.colors = [NSColor.black.cgColor, NSColor.black.cgColor, NSColor.clear.cgColor]
        mask.locations = [0, NSNumber(value: Double(1 - 24 / room)), 1]
        label.layer?.mask = mask
    }

    override func updateLayer() { refresh() }
    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        refresh()
    }

    private func refresh() {
        let dark = effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
        if let siteIcon { FaviconMarks.show(row.icon, in: siteIcon, dark: dark) }
        let ink = dark ? NSColor.white : .black
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        if row.kind == .separator {
            let side: CGFloat = look == .add ? 10 : 0
            fill.frame = CGRect(x: side, y: ((bounds.height - 1) / 2).rounded(), width: bounds.width - 2 * side, height: 1)
            fill.backgroundColor = ink.withAlphaComponent(ListPanelLayout.line).cgColor
        } else {
            let add = look == .add, inset = add ? 0 : ListPanelLayout.pickInset
            let lit = add ? (dark ? 0.10 : 0.08) : ListPanelLayout.pickFill, down = add ? (dark ? 0.07 : 0.055) : ListPanelLayout.pressFill
            fill.frame = bounds.insetBy(dx: inset, dy: inset)
            fill.backgroundColor = highlighted && row.view == nil ? ink.withAlphaComponent(pressed ? down : lit).cgColor : nil
        }
        CATransaction.commit()
        buttons.forEach { $0.alphaValue = highlighted ? 1 : 0.55 }
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        trackingAreas.filter { $0.owner === self }.forEach(removeTrackingArea)
        addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseMoved, .mouseEnteredAndExited, .activeAlways, .inVisibleRect], owner: self))
    }

    override func mouseMoved(with event: NSEvent) { onHover() }
    override func mouseEntered(with event: NSEvent) { onHover() }

    override func hitTest(_ point: NSPoint) -> NSView? {
        guard let hit = super.hitTest(point) else { return nil }
        if row.view != nil || hit is ListPopoverRowButton { return hit }
        return self
    }

    override func mouseDown(with event: NSEvent) {
        guard row.isSelectable else { return }
        pressed = true
        refresh()
    }

    override func mouseUp(with event: NSEvent) {
        guard pressed else { return }
        pressed = false
        refresh()
        if bounds.contains(convert(event.locationInWindow, from: nil)) { onClick() }
    }

    override func menu(for event: NSEvent) -> NSMenu? { row.menu?() }

    /// VoiceOver's press, which a view that only calls itself a button doesn't answer.
    override func accessibilityPerformPress() -> Bool {
        guard row.isSelectable else { return false }
        onClick()
        return true
    }
}

/// A row's own small button (an extension's pin and its ···).
@MainActor
final class ListPopoverRowButton: NSView {
    private let run: (NSView) -> Void
    private let glyph = NSImageView()
    private var hovering = false { didSet { refresh() } }

    init(symbol: String, help: String, run: @escaping (NSView) -> Void) {
        self.run = run
        super.init(frame: NSRect(x: 0, y: 0, width: 24, height: 24))
        wantsLayer = true
        layer?.cornerRadius = ButtonSize.corner(height: 24)
        glyph.image = SidebarSymbols.image(symbol, size: 12, weight: .medium)
        glyph.contentTintColor = .labelColor
        glyph.imageScaling = .scaleNone
        glyph.frame = bounds
        addSubview(glyph)
        toolTip = help
        setAccessibilityElement(true)
        setAccessibilityRole(.button)
        setAccessibilityLabel(help)
    }

    required init?(coder: NSCoder) { fatalError() }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func hitTest(_ point: NSPoint) -> NSView? { super.hitTest(point) == nil ? nil : self }

    private func refresh() { layer?.backgroundColor = hovering ? NSColor.labelColor.withAlphaComponent(0.12).cgColor : nil }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        trackingAreas.filter { $0.owner === self }.forEach(removeTrackingArea)
        addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect], owner: self))
    }

    override func mouseEntered(with event: NSEvent) { hovering = true }
    override func mouseExited(with event: NSEvent) { hovering = false }
    override func mouseDown(with event: NSEvent) {}
    override func mouseUp(with event: NSEvent) {
        if bounds.contains(convert(event.locationInWindow, from: nil)) { run(self) }
    }
    override func accessibilityPerformPress() -> Bool { run(self); return true }
}
