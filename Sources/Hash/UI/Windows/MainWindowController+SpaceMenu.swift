import AppKit
import SwiftUI

/// Rename Tab, New Profile and the profile's colours.
extension MainWindowController {
    /// Rename… on a favorite, from its tile's menu or Rename Tab: Arc's Rename Tab… dialog (TabRenameDialog, bug-1372), the
    /// name selected in its field. A favorite's tile has no name to edit in place; the name shows once it is a row again.
    func showRenameTabDialog(_ id: UUID) {
        guard let window, let item = store.item(id) else { return }
        let store = self.store, shown = item.displayTitle
        let dialog = AppDialog(title: TabRenameDialog.title, actions: TabRenameDialog.actions,
                               input: shown, inputLetter: ToastMessage.initial(shown))
        dialog.present(over: window) { response in
            guard response == .alertFirstButtonReturn, let now = store.item(id),
                  case .rename(let name) = TabRenameDialog.outcome(dialog.input ?? "", shown: shown, hasOwnName: now.title != nil)
            else { return }
            store.rename(id, to: name)
        }
    }

    /// New Profile… in the switcher, the menu bar and Settings: made, it has its own tabs and shows.
    func showNewProfileDialog(over window: NSWindow) {
        let store = self.store, windowID = self.windowID
        DialogPanel.present(over: window) { close in
            CreateProfileDialog(syncOn: syncOn, onCreate: { [weak self] name in
                close()
                let profile = store.addProfile(named: name)
                if self?.isStandalone == false { store.showProfile(profile.id, window: windowID) }
            }, onCancel: close)
        }
    }

    /// Settings ▸ General ▸ Sync is on (iCloud or a folder): Create Profile says the profile syncs (bug-1453).
    private var syncOn: Bool { app.composition.sync.location != nil }
}

/// A profile's Color ▸ submenu: Dia's eight swatches, its own ticked. A theme from before Hash had these has none
/// ticked and stays until one is picked.
@MainActor
enum SpaceColorMenu {
    static func fill(_ menu: NSMenu, space: Space, store: SidebarStore) {
        let now = SpaceColor(theme: space.theme), id = space.id
        for c in SpaceColor.allCases {
            let item = MenuItems.add(menu, c.name, on: c == now) {
                guard var s = store.space(id) else { return }
                s.theme = c.theme
                store.updateSpace(s)
            }
            item.image = SpaceColorSwatch.image(c)
        }
    }
}
