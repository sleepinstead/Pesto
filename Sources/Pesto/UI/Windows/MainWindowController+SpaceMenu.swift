import AppKit
import SwiftUI

/// What Arc's space menu opens (the header's ••• and its right-click menu).
extension MainWindowController {
    /// Change Space Icon…: Arc's picker in a popover pointing up at the header's icon.
    func showSpaceIconPicker(space: Space, anchor: NSView) {
        guard let content = anchor.window?.contentView else { return }
        weak var popover: NSPopover?
        let id = space.id, store = self.store
        let set: (SpaceIcon) -> Void = { icon in
            guard var s = store.space(id) else { return }
            s.icon = icon
            store.updateSpace(s)
            popover?.performClose(nil)
        }
        // A new picture of one colour takes the theme's ink (Space.iconImageTinted); the Image tab's switch changes it.
        let pickImage: (Data) -> Void = { data in
            SpaceIconImage.setPicture(data, space: id, in: store)
            popover?.performClose(nil)
        }
        let picker = SpaceIconPicker(current: space.emoji, currentSymbol: space.symbol, currentImage: space.iconImage,
                                     onPick: { set(.emoji($0)) }, onPickSymbol: { set(.symbol($0)) },
                                     onPickImage: pickImage, currentImageTinted: space.tintsIconImage,
                                     onTintImage: { on in
                                         guard var s = store.space(id) else { return }
                                         s.iconImageTinted = on ? true : nil
                                         store.updateSpace(s)
                                     },
                                     onRemove: { set(.none) })
        var rect = anchor.convert((anchor as? SpaceHeaderView)?.iconRect ?? anchor.bounds, to: content)
        // From the dock (bug-339) Arc opens it above the bar, its arrow pointing down at the icon. Under the header its arrow
        // tip sits a point higher, at the icon box's last row.
        let above = anchor is SpaceCellView
        if !above { rect.origin.y += content.isFlipped ? -1 : 1 }
        popover = IconPickerPopover.show(picker, relativeTo: rect, of: content, above: above)
    }

    /// Rename Space… from the list's empty part, the top bar, the dock, the Library and the menu bar: Arc 1.176.0's
    /// dialog (SpaceRenameDialog), the name selected in its field. The header's own menu renames in place.
    func showRenameSpaceDialog(space: Space) {
        guard let window, let current = store.space(space.id) else { return }
        let store = self.store, id = space.id
        let dialog = AppDialog(title: SpaceRenameDialog.title(current.title), actions: SpaceRenameDialog.actions,
                               input: current.title, requiresInput: true)
        dialog.present(over: window) { response in
            guard response == .alertFirstButtonReturn, var s = store.space(id),
                  let name = SpaceRenameDialog.newName(dialog.input ?? "", current: s.title) else { return }
            s.rename(to: name)
            store.updateSpace(s)
        }
    }

    /// Rename… on a favorite, from its tile's menu or Rename Tab: Arc's Rename Tab… dialog (TabRenameDialog, bug-1372), the
    /// name selected in its field. A favorite's tile has no name to edit in place; the name shows once it is a row again.
    func showRenameTabDialog(_ id: UUID) {
        guard let window, let item = store.item(id) else { return }
        let store = self.store, shown = item.displayTitle
        let dialog = AppDialog(title: TabRenameDialog.title, actions: TabRenameDialog.actions,
                               input: shown, icon: .tile("pencil", .blue))
        dialog.present(over: window) { response in
            guard response == .alertFirstButtonReturn, let now = store.item(id),
                  case .rename(let name) = TabRenameDialog.outcome(dialog.input ?? "", shown: shown, hasOwnName: now.title != nil)
            else { return }
            store.rename(id, to: name)
        }
    }

    /// The icon picker under the tile in Create Space.
    private static func showIcons(under tile: NSView, current: SpaceIcon, onPick: @escaping (SpaceIcon) -> Void, onClose: @escaping () -> Void) {
        weak var popover: NSPopover?
        let set: (SpaceIcon) -> Void = { icon in
            onPick(icon)
            popover?.performClose(nil)
        }
        let picker = SpaceIconPicker(current: current.emoji, currentSymbol: current.symbol, currentImage: current.image,
                                     onPick: { set(.emoji($0)) }, onPickSymbol: { set(.symbol($0)) }, onPickImage: { set(.image($0)) }, onRemove: { set(.none) })
        popover = IconPickerPopover.show(picker, relativeTo: tile.bounds, of: tile, onClose: onClose)
    }

    /// The + in the sidebar's bottom row and New Space…: the space's icon, name and colour. It is on the profile of the one it
    /// was opened from. `created` runs with its id (Move to ▸ New Space…, bug-356).
    func beginSpaceCreation(created: ((UUID) -> Void)? = nil) {
        guard let window else { return }
        let store = self.store, windowID = self.windowID
        let shared = isStandalone ? nil : SpaceProfiles.forNewSpace(from: store.focusedSpace, profiles: store.profiles)
        let draft = SpaceDraft(color: .forNewSpace(among: store.orderedSpaces.map(\.theme)))
        PestoLog.note("new space dialog opens")
        DialogPanel.present(over: window) { close in
            CreateSpaceDialog(draft: draft, showIcons: Self.showIcons, onCreate: { draft in
                close()
                let space = store.createSpace(title: draft.title, emoji: draft.icon.emoji, symbol: draft.icon.symbol, theme: draft.color.theme)
                if let picture = draft.icon.image { SpaceIconImage.setPicture(picture, space: space.id, in: store) }
                store.setProfile(shared, forSpace: space.id)
                PestoLog.note("space made, colour \(draft.color.rawValue)")
                created?(space.id)
                if !store.isStandalone(window: windowID) { store.focusSpace(space.id, window: windowID) }
            }, onCancel: close)
        }
    }

    /// Set Profile ▸ New Profile…: Dia's dialog, with a switch to use it in this space (its open pages reload in it).
    func showNewProfileDialog(forSpace id: UUID) {
        guard let window else { return }
        showNewProfileDialog(over: window, space: store.space(id))
    }

    /// Settings ▸ Profiles ▸ Create Profile…: the same dialog over Settings, with no space to move.
    func showNewProfileDialog(over window: NSWindow, space: Space? = nil) {
        DialogPanel.present(over: window) { close in
            CreateProfileDialog(space: space, syncOn: syncOn, onCreate: { [weak self] name, ids in
                self?.createProfile(name: name, forSpaces: ids)
                close()
            }, onCancel: close)
        }
    }

    /// Spaces ▸ Change Profile, for the focused space.
    func showChangeProfileDialog(forSpace id: UUID) {
        guard let window, let space = store.space(id) else { return }
        let store = self.store
        DialogPanel.present(over: window) { close in
            ChangeProfileDialog(space: space, profiles: store.profiles, defaultName: store.profileName(nil), syncOn: syncOn, onChange: { p in
                store.setProfile(p, forSpace: id)
                close()
            }, onCreate: { [weak self] name, ids in
                self?.createProfile(name: name, forSpaces: ids)
                close()
            }, onCancel: close)
        }
    }

    /// Settings ▸ General ▸ Sync is on (iCloud or a folder): Create Profile says the profile syncs (bug-1453).
    private var syncOn: Bool { app.composition.sync.location != nil }

    private func createProfile(name: String, forSpaces ids: Set<UUID>) {
        let p = store.createProfile(name: name)
        for s in store.orderedSpaces where ids.contains(s.id) && !store.isIncognito(space: s.id) { store.setProfile(p.id, forSpace: s.id) }
    }
}

/// A space's Color ▸ submenu: Dia's eight swatches, the space's own ticked. A theme from before Pesto had these has none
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
