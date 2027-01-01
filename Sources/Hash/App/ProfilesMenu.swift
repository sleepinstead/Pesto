import AppKit
import HashCore

/// The menu bar's Profiles menu: the switcher's rows (ProfileMenu), and the open profile's colour. Built when it opens, so a
/// new, renamed or deleted profile is there without rebuilding the menu bar.
@MainActor
final class ProfilesMenu: NSObject, NSMenuDelegate {
    private unowned let app: AppDelegate

    init(app: AppDelegate) { self.app = app }

    func makeMenu() -> NSMenu {
        let menu = NSMenu(title: "Profiles")
        menu.delegate = self
        return menu
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        Self.addProfiles(to: menu, store: app.store, window: app.main.windowID) { menu.addItem(boundItem($0, title: $1)) }
        menu.addItem(.separator())
        if !app.main.isStandalone { SpaceColorMenu.fill(MenuItems.submenu(menu, "Color"), space: app.store.focusedSpace, store: app.store) }
        for id in ["nextProfile", "previousProfile"] { menu.addItem(boundItem(id)) }
    }

    /// The switcher's rows (ProfileMenu), here and in the sidebar's right-click menu. `command` adds one that isn't a profile.
    static func addProfiles(to menu: NSMenu, store: SidebarStore, window: UUID?, command: (_ action: String, _ title: String) -> Void) {
        for row in store.profileMenuRows(window: window) {
            switch row {
            case .separator: menu.addItem(.separator())
            case .profile(let id, let name, let isOpen, let shortcut):
                let item = MenuItems.add(menu, name, on: isOpen) { store.showProfile(id, window: window) }
                item.setVisibleImage(ProfileBadge.image(of: id, in: store))
                if let shortcut { item.showShortcut(of: shortcut) }
            case .command(let action, let title, _): command(action, title)
            }
        }
    }

    private func boundItem(_ id: String, title: String? = nil) -> NSMenuItem {
        guard let action = app.bindings.action(id) else { return NSMenuItem() }
        let item = NSMenuItem(title: title ?? action.name, action: #selector(AppDelegate.menuAction(_:)), keyEquivalent: "")
        item.representedObject = action.id
        item.target = app
        item.showShortcut(of: id)
        return item
    }
}
