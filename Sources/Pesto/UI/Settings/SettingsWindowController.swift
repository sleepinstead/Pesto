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
    let panel: BrowserCardWindow
    private var observers: [NSObjectProtocol] = []

    init(store: SidebarStore, bindings: KeyBindingRegistry, sync: SettingsSyncService, actions: SettingsActions) {
        var leave: () -> Void = {}
        nav.shortcuts = {
            let cards = store.settings.folderCards
            return bindings.actions.filter { $0.section != .help && TabGroupEdits.offers(action: $0.id, cards: cards) }
                .map { .init(id: $0.id, name: $0.name, menu: $0.section.title, keys: $0.shortcuts) }
        }
        root = SettingsRootView(context: SettingsContext(store: store, bindings: bindings, sync: sync, nav: nav, actions: actions)) { leave() }
        panel = BrowserCardWindow(card: root, title: "Settings") { SettingsPlacement(window: $0).card }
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
