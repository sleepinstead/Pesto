import AppKit

/// The import's card: one page of it at a time.
final class ImportRootView: SettingsLayerView, BrowserCard {
    private let model: ImportFlowModel
    private let gate = ObservationGate()
    private let ground = GlassGround(corner: SettingsMetrics.corner)
    private var page: ImportPageView?
    private var shown: ImportPage?

    init(model: ImportFlowModel) {
        self.model = model
        super.init(corner: SettingsMetrics.corner)
        layer?.masksToBounds = true
        addSubview(ground)
        setAccessibilityElement(true)
        setAccessibilityRole(.group)
        setAccessibilityLabel(model.mode.isWelcome ? "Welcome to Pesto" : "Import")
        follow()
    }
    required init?(coder: NSCoder) { fatalError() }

    private func follow() { gate.track({ refresh() }) { [weak self] in self?.follow() } }

    private func refresh() {
        if shown != model.page {
            let fades = shown != nil && !ReduceMotion.isOn
            shown = model.page
            page?.removeFromSuperview()
            let new = make(model.page)
            page = new
            addSubview(new)
            new.frame = bounds
            if fades {
                let fade = CABasicAnimation(keyPath: "opacity")
                fade.fromValue = 0
                fade.toValue = 1
                fade.duration = 0.18
                new.wantsLayer = true
                new.layer?.add(fade, forKey: "appear")
            }
        }
        page?.refresh()
    }

    private func make(_ page: ImportPage) -> ImportPageView {
        switch page {
        case .welcome: return WelcomePage(model: model)
        case .setup: return SetupPage(model: model)
        case .pick: return ImportPickPage(model: model)
        case .running: return ImportRunPage(model: model)
        case .pins: return PinsPage(model: model)
        case .look: return LookPage(model: model)
        }
    }

    override func layout() {
        super.layout()
        ground.frame = bounds
        page?.frame = bounds
    }

    var closesNow: Bool { model.closesNow }
    func escape(_ event: NSEvent) -> Bool {
        model.leave()
        return true
    }
    func enter(_ event: NSEvent) -> Bool {
        if !event.isARepeat { model.proceed() }
        return true
    }
}

/// The import, a card over a browser window, or Pesto's first launch, a window of its own.
@MainActor
final class ImportController {
    private let model: ImportFlowModel
    let window: NSWindow
    /// What it is drawn in as a card; nil for the first launch's own window.
    var cardWindow: BrowserCardWindow? { window as? BrowserCardWindow }
    private var observer: NSObjectProtocol?

    init(store: SidebarStore, favicons: FaviconCache, mode: ImportMode, onFinish: @escaping (ImportOutcome) -> Void, onClosed: @escaping () -> Void) {
        var close: () -> Void = {}
        model = ImportFlowModel(store: store, favicons: favicons, mode: mode, onClose: { close() }, onFinish: { outcome in
            close()
            onFinish(outcome)
        })
        let root = ImportRootView(model: model)
        if mode == .firstLaunch {
            window = WelcomeWindow(root, closed: onClosed)
        } else {
            let card = BrowserCardWindow(card: root, title: mode.isWelcome ? "Welcome to Pesto" : "Import") { ImportPlacement(window: $0).card }
            card.closed = onClosed
            window = card
        }
        close = { [weak window] in window?.close() }
        // Back from System Settings, where Full Disk Access is turned on.
        observer = NotificationCenter.default.addObserver(forName: NSApplication.didBecomeActiveNotification, object: nil, queue: .main) { [weak model] _ in
            MainActor.assumeIsolated { model?.recheckFullDiskAccess() }
        }
    }
    deinit { if let observer { NotificationCenter.default.removeObserver(observer) } }

    func show(over browser: NSWindow?) {
        if let card = cardWindow {
            guard let browser else { return }
            card.place(over: browser)
            card.comeUp()
        } else {
            window.centerOnTestScreen()
            window.makeKeyAndOrderFront(nil)
            NSApp.activate(ignoringOtherApps: true)
        }
    }

    /// In front again (a Dock click during the first launch).
    func raise() { window.makeKeyAndOrderFront(nil) }

    /// Up as a card over `browser`, and in the way of what is under it.
    func covers(_ browser: NSWindow?) -> Bool { cardWindow?.isUp == true && cardWindow?.browser === browser }
    /// Put away for what is asked under it; false when it stays (an import under way).
    func giveWay() -> Bool {
        guard model.closesNow else { return false }
        window.close()
        return true
    }
}

/// The first launch's window: the card alone, moved by any part of it.
private final class WelcomeWindow: NSWindow {
    private let card: ImportRootView
    private let closed: () -> Void

    init(_ card: ImportRootView, closed: @escaping () -> Void) {
        self.card = card
        self.closed = closed
        super.init(contentRect: NSRect(origin: .zero, size: ImportPlacement.size), styleMask: [.borderless], backing: .buffered, defer: false)
        title = "Welcome to Pesto"
        isReleasedWhenClosed = false
        isOpaque = false
        backgroundColor = .clear
        hasShadow = true
        isMovableByWindowBackground = true
        contentView = card
    }

    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }

    override func close() {
        guard isVisible else { return }
        super.close()
        closed()
    }

    override func sendEvent(_ event: NSEvent) {
        if event.type == .keyDown, event.modifierFlags.intersection([.command, .control, .option, .shift]).isEmpty, attachedSheet == nil {
            if event.keyCode == 53, card.escape(event) { return }
            if [36, 76].contains(event.keyCode), card.enter(event) { return }
        }
        super.sendEvent(event)
    }
}
