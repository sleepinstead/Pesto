import AppKit

/// What the site's panel does with the page it is for.
struct SiteControlCenterActions {
    /// Gets the Share button, to hang the share list from.
    var share: (NSView) -> Void = { _ in }
    var copyURL: () -> Void = {}
    var capture: () -> Void = {}
    var captureFullPage: () -> Void = {}
    var runExtension: (String) -> Void = { _ in }
    /// A page of an extension's right-click menu (Options, Manage Extension…) in a new tab (bug-1769).
    var openURL: (String) -> Void = { _ in }
    var addExtension: () -> Void = {}
    var manageExtensions: () -> Void = {}
    var clearCache: () -> Void = {}
    var clearCookies: () -> Void = {}
    /// Hash's "Clear Site Data" (bug-853): everything the page's origin keeps, then a reload past the cache.
    var clearSiteData: () -> Void = {}
    var siteSettings: () -> Void = {}
    /// The lock: the page's certificate. nil without one (http, Chromium's pages).
    var showCertificate: (() -> Void)?
}

/// The sliders button's panel (HashCore SitePanel): one of Hash's pop-up lists, from the toolbar's or the sidebar's address.
@MainActor
final class SiteControlCenterPopover {
    /// The page it is for.
    private struct Page {
        let url: String
        /// The connection (ConnectionSecurity).
        let secure: Bool
        /// The page's Chromium profile folder: only its extensions are offered, in incognito only those allowed there (bug-620).
        let profile: String
        let incognito: Bool
        /// The page's tab, whose extension icons the tiles show.
        let tab: UUID?
        let store: SidebarStore
        let actions: SiteControlCenterActions
    }

    /// What the rows show, to list again when something else changes it.
    private struct Shown: Equatable {
        var extensions: [String] = []
        var switches: [SitePanel.Switch: Bool] = [:]
    }

    /// By its tab: in a split, the press on another pane's button that closes this one's panel opens that pane's.
    private static func name(_ tab: UUID?) -> String { "site controls \(tab?.uuidString ?? "")" }
    /// The tab in front when it opened.
    private var openedOn: UUID?
    private var panel: ListPopover?
    private var page: Page?
    private var shown = Shown()
    /// The tiles by extension ID, whose icons follow the extensions' own changes in place.
    private var tiles: [String: SiteExtensionTile] = [:]
    /// The extension ⌘E's picker is on, by its place in the grid.
    private var picked: Int?
    /// An old panel closing for a new one: a picker started for the new one goes on.
    private var replacing = false
    /// While it is open the URL field keeps its buttons, so it hangs from its sliders, as in Arc (bug-1769).
    var onShown: (Bool) -> Void = { _ in }

    var isShown: Bool { panel.map { !$0.isClosing } ?? false }

    /// The sliders button pressed while the panel is up, or by the click that just closed it: it closes (and stays closed)
    /// instead of opening again. Asked before anything slower than the click itself, while the click is the current event.
    func closesInstead(on tab: UUID?) -> Bool {
        if isShown { close(); return openedOn == tab }
        return MenuPresses.shared.staysClosed(Self.name(tab))
    }

    func close() { panel?.dismiss() }

    /// `rect` is the button's, in `view`.
    func show(relativeTo rect: NSRect, of view: NSView, url: String, secure: Bool, profile: String, incognito: Bool = false, tab: UUID?,
              openedOn: UUID?, stays: @escaping () -> Bool, store: SidebarStore, actions: SiteControlCenterActions) {
        replacing = true
        close()
        replacing = false
        self.openedOn = openedOn
        page = Page(url: url, secure: secure, profile: profile, incognito: incognito, tab: tab, store: store, actions: actions)
        let onScreen = view.window?.convertToScreen(view.convert(rect, to: nil)) ?? rect
        let right = SitePanel.alignsRight(buttonMaxX: onScreen.maxX, windowMinX: view.window?.frame.minX ?? 0)
        weak var opened: ListPopover?
        let p = ListPopover(kind: Self.name(openedOn), anchor: view, anchorRect: rect, side: .below, alignedRight: right, search: nil, width: SitePanel.width,
                            rows: { [weak self] _ in self?.rows() ?? [] }, onClose: { [weak self] in self?.closed(opened) })
        opened = p
        panel = p
        p.show()
        onShown(true)
        observe(p)
        observeChanges(of: { [weak self, weak p] in p == nil || self?.panel !== p || stays() }) { [weak self] stays in
            if !stays { self?.close() }
        }
        showPicked()
        if letGoBeforeShown { letGo() }
    }

    private func closed(_ p: ListPopover?) {
        guard p === panel else { return }
        panel = nil
        tiles = [:]
        picked = nil
        onShown(false)
        if !replacing { endPicking() }
    }

    /// While the share list is up only Hash closes the panel.
    func holdOpen(_ hold: Bool) { panel?.staysOpen = hold }

    // MARK: Rows

    /// Pinned extensions in toolbar order, then the rest by name.
    private var extensions: [ExtensionStore.Entry] {
        guard let page else { return [] }
        let all = ExtensionStore.shared
        return all.pinned.menuOrder(all.entries(inProfile: page.profile, incognito: page.incognito), inProfile: page.profile, id: \.extensionID, name: \.name)
    }

    private func state() -> Shown {
        guard let page else { return Shown() }
        let settings = page.store.settings, all = ExtensionStore.shared, url = page.url
        // Dark Websites can be off for all: a site is then darkened on its own where the engine can.
        let dark = settings.websiteAppearance.pagesDark(macDark: SystemAppearance.shared.macOSDark)
        let switches = SitePanel.switches(hasSite: AppSettings.siteKey(for: url) != nil, isWebPage: AppSettings.filterHost(url) != nil,
                                          canDarken: settings.darkenWebsites || (dark && DarkWebsitesSetting.engineSupportsAdaptiveDark),
                                          developerMode: settings.developerModeEnabled)
        return Shown(extensions: extensions.map { "\($0.extensionID) \(all.isPinned($0.extensionID, inProfile: page.profile)) \($0.name)" },
                     switches: Dictionary(uniqueKeysWithValues: switches.map { s in
            switch s {
            case .adBlocking: return (s, AppSettings.filterHost(url).map { settings.pausedFilterHosts?.contains($0) != true } ?? false)
            case .developerMode: return (s, settings.isDeveloperMode(url: url))
            case .pictureInPicture: return (s, settings.allowsAutoPictureInPicture(url: url))
            case .darkWebsite: return (s, settings.darkensSite(url: url))
            }
        }))
    }

    private func toggle(_ s: SitePanel.Switch) {
        guard let page else { return }
        let url = page.url
        switch s {
        case .adBlocking: if let host = AppSettings.filterHost(url) { page.store.settings.toggleFilters(on: host) }
        case .developerMode: page.store.settings.toggleDeveloperMode(url: url)
        case .pictureInPicture: page.store.settings.toggleAutoPictureInPicture(url: url)
        case .darkWebsite: page.store.settings.toggleAdaptiveDarkWebsite(url: url)
        }
        // The switch moved by itself: listing again would cut its slide short. Ad Blocking's row also says something new.
        if s != .adBlocking { shown = state() }
    }

    private func observe(_ p: ListPopover) {
        observeChanges(of: { [weak self, weak p] in p == nil || self?.panel !== p ? nil : self?.state() }) { [weak self] now in
            guard let self, let now, now != self.shown else { return }
            self.panel?.reload(keepingSelection: true)
        }
        // An extension changing its icon or badge redraws only its tile, so the one under the pointer keeps its hover.
        observeChanges(of: { [weak self, weak p] in p == nil || self?.panel !== p ? [:] : self?.liveIcons() ?? [:] }) { [weak self] icons in
            for (id, icon) in icons { self?.tiles[id]?.show(icon: icon) }
        }
    }

    private func liveIcons() -> [String: NSImage?] { Dictionary(uniqueKeysWithValues: extensions.map { ($0.extensionID, liveIcon($0)) }) }

    private func liveIcon(_ e: ExtensionStore.Entry) -> NSImage? {
        guard let page else { return nil }
        let all = ExtensionStore.shared
        return all.badged(all.liveIcon(for: e, profile: page.profile, tab: page.tab), all.badge(for: e, profile: page.profile, tab: page.tab), tint: .labelColor)
    }

    private func rows() -> [ListPopover.Row] {
        guard let page else { return [] }
        shown = state()
        func row(_ tiles: [SiteTile]) -> ListPopover.Row {
            let grid = SiteTileGrid(tiles)
            return ListPopover.Row(view: grid, viewHeight: grid.frame.height)
        }
        var rows = [row(pageTiles(page.actions)), .heading("Extensions"), row(extensionTiles(page))]
        if !shown.switches.isEmpty {
            rows.append(.heading("Settings"))
            rows += SitePanel.Switch.allCases.compactMap { s in shown.switches[s].map { switchRow(s, on: $0) } }
        }
        rows.append(.separator)
        var connection = ListPopover.Row(title: page.secure ? "Connection Is Secure" : "Connection Is Not Secure", symbol: page.secure ? "lock" : "lock.open")
        connection.informs = true
        if let certificate = page.actions.showCertificate {
            connection.trailing = .chevron
            connection.run = closing(certificate)
        }
        rows.append(connection)
        var settings = ListPopover.Row(title: "Site Settings", symbol: "gearshape")
        settings.run = SiteSettingsPage.url(for: page.url) == nil ? nil : closing(page.actions.siteSettings)
        settings.trailing = .buttons([("ellipsis", "More", { [weak self] button in self?.moreMenu(page.actions).toggle(from: button, at: .zero) })])
        return rows + [settings]
    }

    /// A row that closes the panel and does its work after.
    private func closing(_ run: @escaping () -> Void) -> () -> Bool { { DispatchQueue.main.async(execute: run); return false } }

    private func pageTiles(_ actions: SiteControlCenterActions) -> [SiteTile] {
        func tile(_ name: String, _ symbol: String, help: String? = nil, _ run: @escaping () -> Void) -> SiteTile {
            let t = SiteTile(name: name, symbol: symbol, help: help)
            t.onPress = { [weak self] in self?.close(); run() }
            return t
        }
        let share = tile("Share", "square.and.arrow.up") {}
        // The share list opens over the panel.
        share.onPress = { [weak share] in share.map(actions.share) }
        let keys = KeyBindingRegistry.shared.action("capturePage")?.primary.map { " (\($0.display))" } ?? ""
        return [share, tile("Copy Link", "link", actions.copyURL),
                tile("Capture", "camera", help: "Capture a Part of the Page" + keys, actions.capture),
                tile("Capture Full Page", "text.viewfinder", actions.captureFullPage)]
    }

    private func extensionTiles(_ page: Page) -> [SiteTile] {
        let all = ExtensionStore.shared, profile = page.profile, actions = page.actions
        tiles = [:]
        var list: [SiteTile] = extensions.map { e in
            let id = e.extensionID, tile = SiteExtensionTile(name: e.name, pinned: all.isPinned(id, inProfile: profile))
            tile.show(icon: liveIcon(e))
            tile.onPress = { [weak self] in self?.close(); actions.runExtension(id) }
            // Pinning keeps the panel open.
            tile.pin.onPress = { all.setPinned(id, !all.isPinned(id, inProfile: profile), inProfile: profile) }
            tile.contextMenu = { [weak self] in
                ExtensionsMenu.actionMenu(for: e, profile: profile, pinned: all.isPinned(id, inProfile: profile)) { self?.close(); actions.openURL($0) }
            }
            tiles[id] = tile
            return tile
        }
        ring(picked)
        let add = SiteTile(name: "Add Extension", symbol: "plus")
        add.onPress = { [weak self] in self?.close(); actions.addExtension() }
        list.append(add)
        return list
    }

    private func switchRow(_ s: SitePanel.Switch, on: Bool) -> ListPopover.Row {
        let control = SettingsSwitch(label: s.title)
        control.isOn = on
        control.changed = { [weak self] _ in self?.toggle(s) }
        return ListPopover.Row(title: s.title, detail: s.note(on: on), symbol: s.symbol, trailing: .control(control)) {
            control.press()
            return true
        }
    }

    /// The "…" after Site Settings, its rows from SiteMoreMenu.
    private func moreMenu(_ actions: SiteControlCenterActions) -> NSMenu {
        let menu = NSMenu()
        menu.autoenablesItems = false
        for group in SiteMoreMenu.groups {
            if menu.numberOfItems > 0 { menu.addItem(.separator()) }
            for row in group {
                let run: () -> Void
                switch row {
                case .clearCache: run = actions.clearCache
                case .clearCookies: run = actions.clearCookies
                case .clearSiteData: run = actions.clearSiteData
                case .manageExtensions: run = actions.manageExtensions
                case .addExtension: run = actions.addExtension
                case .allSiteSettings: run = actions.siteSettings
                }
                menu.addItem(BlockMenuItem(title: row.title) { [weak self] in self?.close(); run() })
            }
        }
        return menu
    }

    // MARK: ⌘E's picker (bug-709)

    private var picker: ExtensionPicker?
    private var pickerMonitors: [Any] = []
    /// ⌘ was let go before the popover was up (it waits up to 0.3 s on the page): it runs once it is.
    private var letGoBeforeShown = false

    var isPicking: Bool { picker != nil }

    /// Rings the first extension and follows the keyboard: `isPickerKey` (the Open Extensions shortcut) rings the
    /// next one, letting go of ⌘ runs the ringed one, Esc closes. The popover is up or about to be.
    func startPicking(isPickerKey: @escaping (NSEvent) -> Bool) {
        endPicking()
        picker = ExtensionPicker()
        letGoBeforeShown = false
        showPicked()
        pickerMonitors = [
            NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
                MainActor.assumeIsolated {
                    guard let self, self.picker != nil else { return event }
                    if event.keyCode == 53 { self.endPicking(); self.close(); return nil }
                    guard isPickerKey(event) else { return event }
                    self.step()
                    return nil
                }
            },
            NSEvent.addLocalMonitorForEvents(matching: .flagsChanged) { [weak self] event in
                MainActor.assumeIsolated {
                    if !event.modifierFlags.contains(.command) { self?.letGo() }
                    return event
                }
            },
        ].compactMap { $0 }
    }

    /// The shortcut again, ⌘ still held: the next extension.
    func step() {
        picker?.press()
        showPicked()
    }

    private func showPicked() {
        guard let picker, isShown else { return }
        ring(picker.picked(among: extensions.count))
    }

    private func letGo() {
        guard picker != nil else { return }
        guard isShown else {
            // Shown within the page's 0.3 s, it runs then; a popover that never came (no window) ends the picker.
            letGoBeforeShown = true
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { [weak self] in
                guard let self, self.letGoBeforeShown, !self.isShown else { return }
                self.endPicking()
            }
            return
        }
        // Nothing ringed (no extensions): the panel stays up, as opened by its button.
        let entry = picked.flatMap { i in extensions.indices.contains(i) ? extensions[i] : nil }
        endPicking()
        guard let entry else { return }
        HashLog.note("extension picker: runs \(entry.name)")
        close()
        page?.actions.runExtension(entry.extensionID)
    }

    private func endPicking() {
        pickerMonitors.forEach(NSEvent.removeMonitor)
        pickerMonitors = []
        picker = nil
        letGoBeforeShown = false
        ring(nil)
    }

    private func ring(_ i: Int?) {
        picked = i
        for (n, e) in extensions.enumerated() { tiles[e.extensionID]?.ringed = n == i }
    }
}

final class BlockMenuItem: NSMenuItem {
    private let block: () -> Void
    init(title: String, action: @escaping () -> Void) {
        block = action
        super.init(title: title, action: #selector(run), keyEquivalent: "")
        target = self
    }
    required init(coder: NSCoder) { fatalError() }
    @objc private func run() { block() }
}

/// The Site Control Center's share list (bug-90). macOS finds the share extensions the
/// first time a process asks, about 0.3 s on the main thread, so that happens once off it
/// soon after launch. The list keeps the system's own services, as Arc's shorter one does.
@MainActor
final class SharePicker: NSObject, @preconcurrency NSSharingServicePickerDelegate {
    static let shared = SharePicker()
    private static let kept: [NSSharingService.Name] = [
        .composeMessage, .composeEmail, .sendViaAirDrop, .init("com.apple.Notes.SharingExtension"),
        .init("com.apple.reminders.sharingextension"),
    ]
    private var picker: NSSharingServicePicker?
    private var done: (_ chose: Bool) -> Void = { _ in }

    nonisolated static func warmUp() {
        DispatchQueue.global(qos: .utility).async {
            // Deprecated, but the only call that finds them without showing a menu.
            _ = NSSharingService.sharingServices(forItems: [URL(string: "https://example.com")!])
        }
    }

    /// Arc's Share ▸ submenu on a sidebar tab: the same services, as menu items.
    static func addMenu(to menu: NSMenu, url: URL) {
        let sub = NSMenu()
        for name in kept {
            guard let service = NSSharingService(named: name), service.canPerform(withItems: [url]) else { continue }
            let item = MenuItems.add(sub, service.title, image: service.image) { service.perform(withItems: [url]) }
            item.image?.size = NSSize(width: 16, height: 16)
        }
        guard !sub.items.isEmpty else { return }
        let share = NSMenuItem(title: "Share", action: nil, keyEquivalent: "")
        share.submenu = sub
        menu.addItem(share)
    }

    /// `done` runs when the list goes, `chose` when a service was picked.
    func show(_ url: URL, relativeTo anchor: NSView, done: @escaping (_ chose: Bool) -> Void) {
        let picker = NSSharingServicePicker(items: [url])
        picker.delegate = self
        self.picker = picker
        self.done = done
        picker.show(relativeTo: anchor.bounds, of: anchor, preferredEdge: .minY)
    }

    func sharingServicePicker(_ sharingServicePicker: NSSharingServicePicker, sharingServicesForItems items: [Any],
                              proposedSharingServices proposedServices: [NSSharingService]) -> [NSSharingService] {
        // NSSharingService has no public name: match the titles of the named services.
        let titles = Set(Self.kept.compactMap { NSSharingService(named: $0)?.title })
        let kept = proposedServices.filter { titles.contains($0.title) }
        return kept.isEmpty ? proposedServices : kept
    }

    func sharingServicePicker(_ sharingServicePicker: NSSharingServicePicker, didChoose service: NSSharingService?) {
        guard sharingServicePicker === picker else { return }
        picker = nil
        done(service != nil)
    }
}
