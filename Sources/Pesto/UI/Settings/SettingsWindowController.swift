import AppKit
import SwiftUI

/// What the pages hand back to the app.
struct SettingsActions {
    var importData: () -> Void = {}
    var rebuildArcProfiles: () -> Void = {}
    var openURL: (String) -> Void = { _ in }
    /// A page in a space on that profile (nil is Default), e.g. its chrome://settings/languages.
    var openProfilePage: (String, UUID?) -> Void = { _, _ in }
    /// Extensions ▸ Install from .crx File…: the package to Chrome's installer through chrome://extensions; a message
    /// back for a file that isn't a current package (bug-1065).
    var installCrx: (URL) -> String? = { _ in nil }
    /// Containers ▸ Clear Data…: Chrome's Delete browsing data in a new tab in that container (bug-1535).
    var clearContainerData: (UUID) -> Void = { _ in }
    var exportDiagnostics: () -> Void = {}
    var newProfile: () -> Void = {}
    /// The floating card of the basics (Help ▸ Essential Keyboard Shortcuts).
    var essentialShortcuts: () -> Void = {}
    /// Copies the version for a bug report (bug-461).
    var copyVersion: () -> Void = {}

    static let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "dev"

    @MainActor func run(_ command: SettingsCommand, _ context: SettingsContext) {
        switch command {
        case .importData: importData()
        case .quickActions: context.nav.sheet = .quickActions
        case .lightSites: context.nav.sheet = .lightSites
        case .keepActiveSites: context.nav.sheet = .keepActiveSites
        case .airTraffic: context.nav.sheet = .airTraffic
        case .linkHandlers: context.nav.sheet = .linkHandlers
        case .installedApps: context.nav.sheet = .installedApps
        case .clearBrowsingData: openURL(BrowsingDataClear.pageURL)
        case .chromiumSettings: openURL("chrome://settings")
        case .resetToolbar: context.change { $0.resetToolbar() }
        case .copyVersion: copyVersion()
        case .essentialShortcuts: essentialShortcuts()
        case .exportDiagnostics: exportDiagnostics()
        }
    }
}

/// A list Settings edits in a sheet over it.
enum SettingsSheet: String, Identifiable {
    case quickActions, lightSites, keepActiveSites, airTraffic, linkHandlers, installedApps
    var id: String { rawValue }
}

/// Where Settings is, what it searches for, and what it has over it.
@MainActor
@Observable
final class SettingsNavigation {
    private(set) var history = SettingsHistory()
    /// The window is on screen: panes that refresh (Performance) stop while it is closed or covered.
    var isOpen = false
    /// Counts each time Settings is brought up: blocks showing what changed elsewhere (a profile's languages, set on
    /// Chromium's page) read it again.
    private(set) var shown = 0
    var sheet: SettingsSheet?
    /// The action Shortcuts opens on: Use Both's toast's "Edit Shortcut" (bug-374).
    var shortcut: String?

    // Search (bug-1089): on while something is typed.
    var query = "" { didSet { if query != oldValue { selection = 0 } } }
    var searching: Bool { !query.trimmingCharacters(in: .whitespaces).isEmpty }
    /// The result ↓ ↑ moved to, which Return picks.
    private(set) var selection = 0
    /// The row a picked result lights, once for each pick.
    private(set) var highlight: (title: String, count: Int)?
    /// The commands with their keys, which a search finds too.
    @ObservationIgnored var shortcuts: () -> [SettingsSearch.Shortcut] = { [] }

    var page: SettingsPage { history.current.page }
    var profile: UUID? { history.current.profile }
    func didShow() { shown += 1 }

    func open(_ page: SettingsPage, profile: UUID? = nil) {
        endSearch()
        history.open(.init(page, profile: profile))
    }
    func back() { searching ? endSearch() : history.back() }
    func forward() { if !searching { history.forward() } }
    /// Back to the first page, as Settings opens.
    func reset() {
        endSearch()
        if history != SettingsHistory() { history = SettingsHistory() }
    }

    var results: [SettingsEntry] { SettingsSearch.results(for: query, shortcuts: shortcuts()) }
    func endSearch() { if !query.isEmpty { query = "" } }
    func moveSelection(_ by: Int) {
        let count = results.count
        if count > 0 { selection = min(max(0, selection + by), count - 1) }
    }
    /// A result picked: its page, with the row lit.
    func reveal(_ entry: SettingsEntry, in settings: AppSettings) {
        let target = SettingsCatalog.target(for: entry, in: settings)
        open(target.page)
        PestoLog.note("settings search: showed \(target.page.path), lit \(target.highlight ?? "nothing")")
        if let title = target.highlight { highlight = (title, (highlight?.count ?? 0) + 1) }
    }
}

/// Settings, as a card over the browser window: its sections down the left, one page of boxes at the right. It opens on
/// General every time. AppKit throughout, each page built once and kept, so it is up at once and pages change without a wait.
@MainActor
final class SettingsWindowController: NSWindowController {
    private let nav = SettingsNavigation()
    private let root: SettingsRootView
    let panel: SettingsWindow
    private var observers: [NSObjectProtocol] = []

    init(store: SidebarStore, bindings: KeyBindingRegistry, sync: SettingsSyncService, actions: SettingsActions) {
        var leave: () -> Void = {}
        nav.shortcuts = {
            let cards = store.settings.folderCards
            return bindings.actions.filter { $0.section != .help && TabGroupEdits.offers(action: $0.id, cards: cards) }
                .map { .init(id: $0.id, name: $0.name, menu: $0.section.title, keys: $0.shortcuts) }
        }
        root = SettingsRootView(context: SettingsContext(store: store, bindings: bindings, sync: sync, nav: nav, actions: actions)) { leave() }
        panel = SettingsWindow(card: root)
        super.init(window: panel)
        leave = { [weak panel] in panel?.close() }
        // On screen: shown and not entirely covered (it needn't have the keyboard).
        for name in [NSWindow.didChangeOcclusionStateNotification, NSWindow.willCloseNotification] {
            observers.append(NotificationCenter.default.addObserver(forName: name, object: panel, queue: .main) { [nav] note in
                MainActor.assumeIsolated {
                    guard let w = note.object as? NSWindow else { return }
                    let open = note.name != NSWindow.willCloseNotification && w.occlusionState.contains(.visible)
                    if nav.isOpen != open { nav.isOpen = open }
                }
            })
        }
        observers.append(NotificationCenter.default.addObserver(forName: NSApplication.didBecomeActiveNotification, object: nil, queue: .main) { [weak panel] _ in
            MainActor.assumeIsolated { if panel?.isUp == true { SettingsAppControls.readAgain() } }
        })
        observers.append(NotificationCenter.default.addObserver(forName: LinkHandlersView.show, object: nil, queue: .main) { [nav] _ in
            MainActor.assumeIsolated { nav.sheet = .linkHandlers }
        })
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    func show(_ page: SettingsPage) { nav.open(page) }
    /// Nothing while something is asked on it.
    func perform(_ command: SettingsOverlay.Command) { if panel.attachedSheet == nil { root.perform(command) } }
    func showQuickActions() {
        nav.open(.commandBar)
        nav.sheet = .quickActions
    }
    /// Shortcuts with `action` chosen.
    func showShortcut(_ action: String) {
        nav.shortcut = action
        nav.open(.shortcuts)
    }

    /// Over `browser`, on General unless it is up already.
    func open(over browser: NSWindow) {
        let fresh = !panel.isUp
        if fresh { nav.reset() }
        panel.place(over: browser)
        nav.didShow()
        SettingsAppControls.readAgain()
        if fresh { root.settle() }
        panel.comeUp()
        if fresh { root.takeKeys() }
    }

    /// Builds the pages one by one while nothing else is going on, so the first look at each is as quick as the next.
    func prewarm() { root.prewarm() }
}

/// What Settings is drawn in: a clear panel over the whole browser window, dimming it, with the card in the middle. A click
/// beside the card closes it, a drag there moves the browser window.
///
/// It takes no keyboard while Pesto comes forward for a press on Picture in Picture's window, as the browser windows do
/// (bug-1411).
final class SettingsWindow: NSPanel, DialogHostingPanel {
    private let backdrop: Backdrop
    private let card: SettingsRootView
    private(set) weak var browser: NSWindow?
    private var observers: [NSObjectProtocol] = []
    /// On screen and staying there: false from the moment it starts to go.
    private(set) var isUp = false
    private var turn = 0

    init(card: SettingsRootView) {
        self.card = card
        backdrop = Backdrop(card: card)
        super.init(contentRect: NSRect(origin: .zero, size: SettingsPlacement.size), styleMask: [.borderless], backing: .buffered, defer: false)
        title = "Settings"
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
        backdrop.leave = { [weak self] in self?.close() }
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
            func on(_ name: Notification.Name, _ act: @escaping @MainActor (SettingsWindow, NSWindow) -> Void) {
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
        alphaValue = 1
        if parent !== browser { browser.addChildWindow(self, ordered: .above) }
        makeKeyAndOrderFront(nil)
        if fresh { backdrop.appear() }
    }

    override func close() {
        guard isUp else { return }
        PestoLog.note("settings: closed")
        isUp = false
        turn += 1
        let mine = turn
        ignoresMouseEvents = true
        if let sheet = attachedSheet { endSheet(sheet) }
        if isKeyWindow { browser?.makeKey() }
        guard isVisible, !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion else { return finishClose() }
        NSAnimationContext.runAnimationGroup({ ctx in
            ctx.duration = 0.12
            animator().alphaValue = 0
        }, completionHandler: { [weak self] in
            MainActor.assumeIsolated { if let self, self.turn == mine { self.finishClose() } }
        })
    }
    override func performClose(_ sender: Any?) { close() }

    private func finishClose() {
        isUp = false
        turn += 1
        if let sheet = attachedSheet { endSheet(sheet) }
        leaveBrowser()
        guard isVisible else { return }
        super.close()
    }
    private func leaveBrowser() {
        observers.forEach(NotificationCenter.default.removeObserver)
        observers = []
        if let parent { parent.removeChildWindow(self) }
        browser = nil
    }

    // MARK: Keys

    override func sendEvent(_ event: NSEvent) {
        if event.type == .keyDown, event.keyCode == 53, event.modifierFlags.intersection([.command, .control, .option, .shift]).isEmpty, attachedSheet == nil {
            if !card.escape(event) { close() }
            return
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
        private let card: SettingsRootView
        private let dim = SettingsLayerView(fill: SettingsPalette.dim)
        private let holder = Shadow()
        /// Over the card while something is asked on it.
        private let shade = SettingsLayerView(fill: NSColor.black.withAlphaComponent(0.32), corner: SettingsMetrics.corner)

        init(card: SettingsRootView) {
            self.card = card
            super.init(frame: .zero)
            wantsLayer = true
            layer?.masksToBounds = true
            shade.isHidden = true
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
            holder.frame = SettingsPlacement(window: bounds.size).card
            card.frame = holder.bounds
            shade.frame = holder.bounds
        }

        func appear() {
            guard !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion else { return }
            let fade = CABasicAnimation(keyPath: "opacity")
            fade.fromValue = 0
            fade.toValue = 1
            fade.duration = 0.18
            dim.layer?.add(fade, forKey: "appear")
            // About the card's middle: a view's layer turns about its corner.
            let size = holder.bounds.size, from: CGFloat = 0.97
            let grow = CABasicAnimation(keyPath: "transform")
            grow.fromValue = CATransform3DScale(CATransform3DMakeTranslation(size.width * (1 - from) / 2, size.height * (1 - from) / 2, 0), from, from, 1)
            grow.toValue = CATransform3DIdentity
            let both = CAAnimationGroup()
            both.animations = [fade, grow]
            both.duration = 0.18
            both.timingFunction = CAMediaTimingFunction(controlPoints: 0.2, 0.8, 0.2, 1)
            holder.layer?.add(both, forKey: "appear")
        }

        // Dialogs in the middle of the card, not at the browser window's top.
        func window(_ window: NSWindow, willPositionSheet sheet: NSWindow, using rect: NSRect) -> NSRect {
            NSRect(x: 0, y: (bounds.height + sheet.frame.height) / 2, width: bounds.width, height: 0)
        }
        func windowWillBeginSheet(_ notification: Notification) { shade.isHidden = false }
        func windowDidEndSheet(_ notification: Notification) { shade.isHidden = true }

        // MARK: Beside the card

        override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
        override func mouseDown(with event: NSEvent) {
            guard let window, let browser = (window as? SettingsWindow)?.browser else { return }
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
                layer?.shadowOpacity = DialogPalette.of(effectiveAppearance).isDark ? 0.5 : 0.22
                layer?.shadowRadius = 30
                layer?.shadowOffset = CGSize(width: 0, height: 24)
            }
        }
    }
}
