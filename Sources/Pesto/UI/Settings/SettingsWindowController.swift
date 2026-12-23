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
    /// The action Shortcuts opens on: Use Both's toast's "Edit the shortcut" (bug-374).
    var shortcut: String?

    // Search (bug-1089).
    private(set) var searching = false
    var query = "" { didSet { if query != oldValue { selection = 0 } } }
    /// The result ↓ ↑ moved to, which Return picks.
    private(set) var selection = 0
    /// The row a picked result lights, once for each pick.
    private(set) var highlight: (title: String, count: Int)?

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

    var results: [SettingsEntry] { SettingsSearch.results(for: query) }
    func startSearch() { searching = true }
    func endSearch() {
        guard searching else { return }
        searching = false
        query = ""
    }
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

/// Dia's Settings window: its sections down the left, one page of cards at the right, one size. It opens on General
/// every time. AppKit throughout, each page built once and kept, so it is up at once and pages change without a wait.
@MainActor
final class SettingsWindowController: NSWindowController {
    private let nav = SettingsNavigation()
    private let root: SettingsRootView
    private let toast = ShinyToast()
    private var observers: [NSObjectProtocol] = []

    init(store: SidebarStore, bindings: KeyBindingRegistry, sync: SettingsSyncService, actions: SettingsActions) {
        root = SettingsRootView(context: SettingsContext(store: store, bindings: bindings, sync: sync, nav: nav, actions: actions))
        let window = SettingsWindow(contentRect: NSRect(origin: .zero, size: SettingsMetrics.windowSize),
                                    styleMask: [.titled, .closable, .fullSizeContentView], backing: .buffered, defer: false)
        super.init(window: window)
        window.title = "Settings"
        window.titleVisibility = .hidden
        window.titlebarAppearsTransparent = true
        window.titlebarSeparatorStyle = .none
        window.isReleasedWhenClosed = false
        window.backgroundColor = SettingsPalette.window
        // Opened from a full-screen window, Settings comes over it on that window's Space, as Arc's and Safari's
        // do, instead of macOS swiping back to a Desktop to show it; one shown before follows to the active Space (bug-431).
        window.collectionBehavior = [.fullScreenAuxiliary, .moveToActiveSpace]
        window.contentView = root
        window.setContentSize(SettingsMetrics.windowSize)
        window.centerOnTestScreen()
        // On screen: shown and not entirely covered (the window needn't be key).
        for name in [NSWindow.didChangeOcclusionStateNotification, NSWindow.willCloseNotification] {
            observers.append(NotificationCenter.default.addObserver(forName: name, object: window, queue: .main) { [nav] note in
                MainActor.assumeIsolated {
                    guard let w = note.object as? NSWindow else { return }
                    let open = note.name != NSWindow.willCloseNotification && w.occlusionState.contains(.visible)
                    if nav.isOpen != open { nav.isOpen = open }
                }
            })
        }
        observers.append(NotificationCenter.default.addObserver(forName: NSApplication.didBecomeActiveNotification, object: nil, queue: .main) { [weak window] _ in
            MainActor.assumeIsolated { if window?.isVisible == true { SettingsAppControls.readAgain() } }
        })
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    /// Pesto's one toast, over the top right of the page, as a browser window shows it.
    func showToast(_ text: String, colors: ShinyToast.Colors) {
        guard let window, let content = window.contentView else { return }
        var pane = content.convert(content.bounds, to: nil)
        pane.origin.x += SettingsMetrics.sidebarWidth
        pane.size.width -= SettingsMetrics.sidebarWidth
        pane.size.height -= SettingsMetrics.headerHeight
        toast.show(text, page: pane, in: window, colors: colors)
    }

    func show(_ page: SettingsPage) { nav.open(page) }
    func showQuickActions() {
        nav.open(.commandBar)
        nav.sheet = .quickActions
    }
    /// Shortcuts with `action` chosen.
    func showShortcut(_ action: String) {
        nav.shortcut = action
        nav.open(.shortcuts)
    }

    func willShow() {
        if window?.isVisible != true { nav.reset() }
        nav.didShow()
        SettingsAppControls.readAgain()
        root.settle()
    }

    /// Builds the pages one by one while nothing else is going on, so the first look at each is as quick as the next.
    func prewarm() { root.prewarm() }
}

/// Takes neither the keyboard nor main while Pesto comes forward for a press on Picture in Picture's window, as the
/// browser windows do (bug-1411): AppKit raised it then, over the app the user was in. The covered one goes back behind
/// that app as the activation lands (BrowserWindowsBehind); this keeps AppKit from picking one that isn't covered, such
/// as one on another Space.
final class SettingsWindow: NSWindow {
    override var canBecomeKey: Bool { !PestoWindow.stayBehindWhileComingForward && super.canBecomeKey }
    override var canBecomeMain: Bool { !PestoWindow.stayBehindWhileComingForward && super.canBecomeMain }

    /// Fixed-size dialog larger than yabai's 500×500 undersized threshold: AppKit reports a main-capable
    /// NSWindow as AXStandardWindow, so yabai tiled it into a BSP slot (bug-1956). Answering AXDialog lets
    /// yabai auto-float it while keeping it a real window and keeping AeroSpace's workspace placement.
    /// Clients ask by attribute name, which NSWindow answers without its getter, so both answer alike.
    override func accessibilitySubrole() -> NSAccessibility.Subrole? {
        NSAccessibility.Subrole(rawValue: WindowManagers.settingsSubrole)
    }
    override func accessibilityAttributeValue(_ attribute: NSAccessibility.Attribute) -> Any? {
        if attribute == .subrole { return WindowManagers.settingsSubrole }
        return super.accessibilityAttributeValue(attribute)
    }

    /// Dia's lights: the first centred 26 pt from the window's left and top.
    override func layoutIfNeeded() {
        super.layoutIfNeeded()
        placeLights()
    }
    override func makeKeyAndOrderFront(_ sender: Any?) {
        super.makeKeyAndOrderFront(sender)
        placeLights()
    }
    private func placeLights() {
        let buttons = [NSWindow.ButtonType.closeButton, .miniaturizeButton, .zoomButton].compactMap { standardWindowButton($0) }
        guard let first = buttons.first else { return }
        let xs = TrafficLightLayout.originsX(system: buttons.map { Double($0.frame.minX) }, leading: Double(26 - first.frame.width / 2))
        for (b, x) in zip(buttons, xs) {
            guard let bar = b.superview else { continue }
            let at = NSPoint(x: CGFloat(x), y: bar.bounds.height - 26 - b.frame.height / 2)
            if abs(b.frame.minX - at.x) > 0.5 || abs(b.frame.minY - at.y) > 0.5 { b.setFrameOrigin(at) }
        }
    }
}
