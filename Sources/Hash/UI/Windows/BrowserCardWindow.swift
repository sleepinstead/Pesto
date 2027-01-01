import AppKit

/// What a card over the browser window answers to the window it is drawn in.
@MainActor
protocol BrowserCard: NSView {
    /// Esc: true when the card did something with it and stays.
    func escape(_ event: NSEvent) -> Bool
    /// Return: true when the card took it.
    func enter(_ event: NSEvent) -> Bool
    /// Whether ⌘W and the like put it away now.
    var closesNow: Bool { get }
}

extension BrowserCard {
    func enter(_ event: NSEvent) -> Bool { false }
    var closesNow: Bool { true }
}

/// What the import is drawn in: a clear panel over the whole browser window, which the card covers.
///
/// It takes no keyboard while Hash comes forward for a press on Picture in Picture's window, as the browser windows do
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

    init(card: BrowserCard, title: String) {
        self.card = card
        backdrop = Backdrop(card: card)
        super.init(contentRect: NSRect(x: 0, y: 0, width: 800, height: 600), styleMask: [.borderless], backing: .buffered, defer: false)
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
        delegate = backdrop
    }

    override var canBecomeKey: Bool { !HashWindow.stayBehindWhileComingForward && isUp }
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
        HashLog.note("\(title.lowercased()): closed")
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

    private final class Backdrop: NSView, NSWindowDelegate {
        var corner: CGFloat = 0 { didSet { layer?.cornerRadius = corner } }
        private let card: BrowserCard
        /// Over the card while something is asked on it.
        private let shade = SettingsLayerView(fill: NSColor.black.withAlphaComponent(0.32))

        init(card: BrowserCard) {
            self.card = card
            super.init(frame: .zero)
            wantsLayer = true
            layer?.masksToBounds = true
            shade.isHidden = true
            addSubview(card)
            addSubview(shade)
        }
        required init?(coder: NSCoder) { fatalError() }
        override var isFlipped: Bool { true }

        override func layout() {
            super.layout()
            card.frame = bounds
            shade.frame = bounds
        }

        /// Fades in, or out, from what shows of it now.
        func go(in comes: Bool, done: @escaping () -> Void = {}) {
            guard let layer else { return done() }
            CATransaction.begin()
            CATransaction.setCompletionBlock { MainActor.assumeIsolated(done) }
            let shown = layer.animation(forKey: "go") == nil ? nil : layer.presentation()
            let fade = CABasicAnimation(keyPath: "opacity")
            fade.fromValue = shown?.opacity ?? (comes ? 0 : 1)
            fade.toValue = comes ? 1 : 0
            fade.duration = comes ? 0.18 : 0.12
            fade.timingFunction = CAMediaTimingFunction(controlPoints: 0.2, 0.8, 0.2, 1)
            // Out of sight until the window is gone, or until it comes back.
            fade.fillMode = .forwards
            fade.isRemovedOnCompletion = comes
            layer.add(fade, forKey: "go")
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
    }
}
