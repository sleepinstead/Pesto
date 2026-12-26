import AppKit

/// What a card over the browser window answers to the window it is drawn in.
@MainActor
protocol BrowserCard: NSView {
    /// Esc: true when the card did something with it and stays.
    func escape(_ event: NSEvent) -> Bool
    /// Return: true when the card took it.
    func enter(_ event: NSEvent) -> Bool
    /// Whether a click beside it, ⌘W and the like put it away now.
    var closesNow: Bool { get }
}

extension BrowserCard {
    func enter(_ event: NSEvent) -> Bool { false }
    var closesNow: Bool { true }
}

/// What Settings and the import are drawn in: a clear panel over the whole browser window, dimming it, with the card in the
/// middle. A click beside the card closes it, a drag there moves the browser window. The import's covers all of it.
///
/// It takes no keyboard while Pesto comes forward for a press on Picture in Picture's window, as the browser windows do
/// (bug-1411).
final class BrowserCardWindow: NSPanel, DialogHostingPanel {
    private let backdrop: Backdrop
    private let card: BrowserCard
    private(set) weak var browser: NSWindow?
    private var observers: [NSObjectProtocol] = []
    /// On screen and staying there: false from the moment it starts to go.
    private(set) var isUp = false
    private var turn = 0
    /// Once it is gone, whatever put it away.
    var closed: () -> Void = {}

    /// `place` is where the card stands in a browser window of that size; one that `covers` it only fades in.
    init(card: BrowserCard, title: String, covers: Bool = false, place: @escaping (CGSize) -> CGRect) {
        self.card = card
        backdrop = Backdrop(card: card, covers: covers, place: place)
        super.init(contentRect: NSRect(origin: .zero, size: SettingsPlacement.size), styleMask: [.borderless], backing: .buffered, defer: false)
        self.title = title
        isReleasedWhenClosed = false
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        hidesOnDeactivate = false
        isExcludedFromWindowsMenu = true
        animationBehavior = .none
        // On the browser window's Space, a full-screen one's too (bug-431).
        collectionBehavior = [.fullScreenAuxiliary]
        contentView = backdrop
        backdrop.leave = { [weak self] in if self?.card.closesNow == true { self?.close() } }
        delegate = backdrop
    }

    override var canBecomeKey: Bool { !PestoWindow.stayBehindWhileComingForward && isUp }
    override var canBecomeMain: Bool { false }

    /// Its own sheets hang on it, and so do the ones asked for over the browser window it covers.
    var dialogHost: NSWindow? { self }
    var coversParent: Bool { isUp }

    // MARK: Up and away

    func place(over window: NSWindow) {
        if browser !== window {
            leaveBrowser()
            browser = window
            let center = NotificationCenter.default
            func on(_ name: Notification.Name, _ act: @escaping @MainActor (BrowserCardWindow, NSWindow) -> Void) {
                observers.append(center.addObserver(forName: name, object: window, queue: .main) { [weak self, weak window] _ in
                    MainActor.assumeIsolated { if let self, let window { act(self, window) } }
                })
            }
            for name in [NSWindow.didResizeNotification, NSWindow.didEnterFullScreenNotification, NSWindow.didExitFullScreenNotification] {
                on(name) { panel, window in panel.follow(window) }
            }
            on(NSWindow.willCloseNotification) { panel, _ in panel.finishClose() }
            // Something else asks over the browser window (a page's own dialog): it is answered there.
            on(NSWindow.willBeginSheetNotification) { panel, _ in panel.finishClose() }
            on(NSWindow.didBecomeKeyNotification) { panel, window in if panel.isUp, window.attachedSheet == nil { panel.makeKey() } }
        }
        follow(window)
    }

    private func follow(_ window: NSWindow) {
        if frame != window.frame { setFrame(window.frame, display: true) }
        backdrop.corner = window.styleMask.contains(.fullScreen) ? 0 : LittleWindow.cornerRadius(of: window)
        backdrop.layoutSubtreeIfNeeded()
    }

    func comeUp() {
        guard let browser else { return }
        turn += 1
        let fresh = !isUp
        isUp = true
        ignoresMouseEvents = false
        if parent !== browser { browser.addChildWindow(self, ordered: .above) }
        makeKeyAndOrderFront(nil)
        if fresh { backdrop.go(in: true) }
    }

    override func close() {
        guard isUp else { return }
        PestoLog.note("\(title.lowercased()): closed")
        isUp = false
        turn += 1
        let mine = turn
        ignoresMouseEvents = true
        if let sheet = attachedSheet { endSheet(sheet) }
        if isKeyWindow { browser?.makeKey() }
        guard isVisible else { return finishClose() }
        backdrop.go(in: false) { [weak self] in if let self, self.turn == mine { self.finishClose() } }
    }
    override func performClose(_ sender: Any?) { close() }

    private func finishClose() {
        isUp = false
        turn += 1
        if let sheet = attachedSheet { endSheet(sheet) }
        leaveBrowser()
        guard isVisible else { return }
        super.close()
        closed()
    }
    private func leaveBrowser() {
        observers.forEach(NotificationCenter.default.removeObserver)
        observers = []
        if let parent { parent.removeChildWindow(self) }
        browser = nil
    }

    // MARK: Keys

    override func sendEvent(_ event: NSEvent) {
        if event.type == .keyDown, event.modifierFlags.intersection([.command, .control, .option, .shift]).isEmpty, attachedSheet == nil {
            if event.keyCode == 53 {
                if !card.escape(event), card.closesNow { close() }
                return
            }
            if [36, 76].contains(event.keyCode), card.enter(event) { return }
        }
        super.sendEvent(event)
    }

    // MARK: Accessibility

    /// A dialog to window managers, which would tile it as a window of its own (bug-1956). Clients ask by attribute name,
    /// which NSWindow answers without its getter, so both answer alike.
    override func accessibilitySubrole() -> NSAccessibility.Subrole? { NSAccessibility.Subrole(rawValue: WindowManagers.settingsSubrole) }
    override func accessibilityAttributeValue(_ attribute: NSAccessibility.Attribute) -> Any? {
        if attribute == .subrole { return WindowManagers.settingsSubrole }
        return super.accessibilityAttributeValue(attribute)
    }

    // MARK: What it draws

    /// The dim over the browser window and the card on it.
    private final class Backdrop: NSView, NSWindowDelegate {
        var leave: () -> Void = {}
        var corner: CGFloat = 0 { didSet { layer?.cornerRadius = corner } }
        private let card: BrowserCard
        private let place: (CGSize) -> CGRect
        private let dim = SettingsLayerView(fill: SettingsPalette.dim)
        private let holder = Shadow()
        private let covers: Bool
        /// Over the card while something is asked on it.
        private let shade: SettingsLayerView

        init(card: BrowserCard, covers: Bool, place: @escaping (CGSize) -> CGRect) {
            self.card = card
            self.covers = covers
            self.place = place
            shade = SettingsLayerView(fill: NSColor.black.withAlphaComponent(0.32), corner: covers ? 0 : SettingsMetrics.corner)
            super.init(frame: .zero)
            wantsLayer = true
            layer?.masksToBounds = true
            shade.isHidden = true
            holder.isPlain = covers
            holder.addSubview(card)
            holder.addSubview(shade)
            addSubview(dim)
            addSubview(holder)
        }
        required init?(coder: NSCoder) { fatalError() }
        override var isFlipped: Bool { true }

        override func layout() {
            super.layout()
            dim.frame = bounds
            holder.frame = place(bounds.size)
            card.frame = holder.bounds
            shade.frame = holder.bounds
        }

        /// Fades in as the card grows a little, or out the same way, from what shows of it now.
        func go(in comes: Bool, done: @escaping () -> Void = {}) {
            CATransaction.begin()
            CATransaction.setCompletionBlock { MainActor.assumeIsolated(done) }
            // About the card's middle: a view's layer turns about its corner.
            let size = holder.bounds.size, from: CGFloat = 0.97
            let small = CATransform3DScale(CATransform3DMakeTranslation(size.width * (1 - from) / 2, size.height * (1 - from) / 2, 0), from, from, 1)
            for part in [dim, holder] as [NSView] {
                guard let layer = part.layer else { continue }
                let shown = layer.animation(forKey: "go") == nil ? nil : layer.presentation()
                let fade = CABasicAnimation(keyPath: "opacity")
                fade.fromValue = shown?.opacity ?? (comes ? 0 : 1)
                fade.toValue = comes ? 1 : 0
                let both = CAAnimationGroup()
                both.animations = [fade]
                if part === holder, !covers, !ReduceMotion.isOn {
                    let grow = CABasicAnimation(keyPath: "transform")
                    grow.fromValue = shown?.transform ?? (comes ? small : CATransform3DIdentity)
                    grow.toValue = comes ? CATransform3DIdentity : small
                    both.animations?.append(grow)
                }
                both.duration = comes ? 0.18 : 0.12
                both.timingFunction = CAMediaTimingFunction(controlPoints: 0.2, 0.8, 0.2, 1)
                // Out of sight until the window is gone, or until it comes back.
                both.fillMode = .forwards
                both.isRemovedOnCompletion = comes
                layer.add(both, forKey: "go")
            }
            CATransaction.commit()
        }

        // Dialogs in the middle of the card, not at the browser window's top.
        func window(_ window: NSWindow, willPositionSheet sheet: NSWindow, using rect: NSRect) -> NSRect {
            NSRect(x: 0, y: (bounds.height + sheet.frame.height) / 2, width: bounds.width, height: 0)
        }
        func windowWillBeginSheet(_ notification: Notification) { shade(true) }
        func windowDidEndSheet(_ notification: Notification) { shade(false) }
        private var shades = false
        private func shade(_ on: Bool) {
            shades = on
            if on, shade.isHidden { shade.alphaValue = 0; shade.isHidden = false }
            NSAnimationContext.runAnimationGroup({ ctx in
                ctx.duration = on ? DialogMotion.dimIn : DialogMotion.leave.duration
                shade.animator().alphaValue = on ? 1 : 0
            }, completionHandler: { [weak self] in
                MainActor.assumeIsolated { if let self, !self.shades { self.shade.isHidden = true } }
            })
        }

        // MARK: Beside the card

        override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
        override func mouseDown(with event: NSEvent) {
            guard let window, let browser = (window as? BrowserCardWindow)?.browser else { return }
            let start = event.locationInWindow
            // A press nothing on the card took comes up here too: it does nothing.
            guard !holder.frame.contains(convert(start, from: nil)) else { return }
            // The browser window's own close, minimize and zoom, under the dim.
            for type in [NSWindow.ButtonType.closeButton, .miniaturizeButton, .zoomButton] {
                guard let button = browser.standardWindowButton(type), !button.isHiddenOrHasHiddenAncestor, button.convert(button.bounds, to: nil).contains(start) else { continue }
                return button.performClick(nil)
            }
            while let e = window.nextEvent(matching: [.leftMouseUp, .leftMouseDragged]) {
                if e.type == .leftMouseUp { return leave() }
                if hypot(e.locationInWindow.x - start.x, e.locationInWindow.y - start.y) > 3 { return browser.performDrag(with: event) }
            }
        }

        /// Holds the card and its shadow, which the card's own rounding would cut off.
        private final class Shadow: NSView {
            var isPlain = false
            override var isFlipped: Bool { true }
            override var wantsUpdateLayer: Bool { true }
            override init(frame: NSRect) {
                super.init(frame: frame)
                wantsLayer = true
                layer?.masksToBounds = false
            }
            required init?(coder: NSCoder) { fatalError() }
            override func layout() {
                super.layout()
                layer?.shadowPath = CGPath(roundedRect: bounds, cornerWidth: SettingsMetrics.corner, cornerHeight: SettingsMetrics.corner, transform: nil)
            }
            override func updateLayer() {
                layer?.shadowColor = NSColor.black.cgColor
                layer?.shadowOpacity = isPlain ? 0 : DialogPalette.of(effectiveAppearance).isDark ? 0.5 : 0.22
                layer?.shadowRadius = 30
                layer?.shadowOffset = CGSize(width: 0, height: 24)
            }
        }
    }
}
