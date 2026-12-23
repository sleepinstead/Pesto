import AppKit

/// The tab list's context menus (the SwiftUI rows' .contextMenu, item for item).
@MainActor
enum SidebarMenus {
    private static func menu() -> NSMenu {
        let m = NSMenu()
        m.autoenablesItems = false
        return m
    }

    @discardableResult
    private static func add(_ menu: NSMenu, _ title: String, enabled: Bool = true, on: Bool? = nil, _ run: @escaping () -> Void) -> NSMenuItem {
        MenuItems.add(menu, title, enabled: enabled, on: on, run)
    }

    /// A row for a KeyBindings command, with its shortcut (MenuItems.add(_:action:)).
    @discardableResult
    private static func add(_ menu: NSMenu, action id: String, _ title: String? = nil, enabled: Bool = true, on: Bool? = nil,
                            _ run: @escaping () -> Void) -> NSMenuItem {
        MenuItems.add(menu, action: id, title: title, enabled: enabled, on: on, run)
    }

    private static func note(_ menu: NSMenu, _ title: String) {
        let item = NSMenuItem(title: title, action: nil, keyEquivalent: "")
        item.isEnabled = false
        menu.addItem(item)
    }

    private static func submenu(_ menu: NSMenu, _ title: String, image: NSImage? = nil) -> NSMenu {
        let sub = Self.menu()
        let item = NSMenuItem(title: title, action: nil, keyEquivalent: "")
        if let image {
            let icon = image.copy() as! NSImage
            icon.size = NSSize(width: 16, height: 16)
            item.image = icon
        }
        item.submenu = sub
        menu.addItem(item)
        return sub
    }

    /// The Mac's clipboard, or with PESTO_TEST_PASTEBOARD the test copy's own (AppDelegate.pasteboard).
    private static func copy(_ string: String) {
        AppDelegate.pasteboard.clearContents()
        AppDelegate.pasteboard.setString(string, forType: .string)
    }

    /// UserDefaults key: "Never show me this again." was ticked on the share warning.
    static let skipsShareWarningKey = "skipsShareLinkWarning"

    /// Arc asks before it makes a share link (AppDialog.shareLink): Copy Link to Folder goes on,
    /// Cancel or Escape stops; ticking "Never show me this again." and going on skips it from then on.
    static func confirmShare(over window: NSWindow?, kind: String = "Folder", _ share: @escaping () -> Void) {
        guard !UserDefaults.standard.bool(forKey: skipsShareWarningKey), let window = window ?? AppDialog.parentWindow else { share(); return }
        let dialog = AppDialog.shareLink(kind: kind)
        dialog.present(over: window) { response in
            guard response == .alertFirstButtonReturn else { return }
            if dialog.isSuppressed { UserDefaults.standard.set(true, forKey: skipsShareWarningKey) }
            share()
        }
    }

    // MARK: Tab groups

    /// Arc's Tab Group Context Menu: one item, "Remove header" (the tabs stay, loose). On Open folders on cards, the
    /// group's menu as on any group (cardsGroup).
    static func tabGroup(_ id: UUID, list: SpaceListView) -> NSMenu {
        if list.store.settings.folderCards, let item = list.store.item(id) { return cardsGroup(item, list: list) }
        let menu = menu()
        if let item = list.store.item(id) { colorRow(menu, item, list: list) }
        add(menu, "Remove header") { list.store.removeGroupHeader(id) }
        return menu
    }

    /// Dia's order (TabGroupEdits.menu), opening with Dia's color swatches (colorRow). Rename…, Share Group… and Move to ▸
    /// do what a folder's rows do. Change Icon… opens a tab's Emoji | Icon picker for a group that shows a site's logo or an
    /// icon picked for it (GroupIcon), and the folder symbols for one that shows Arc's folder. New Tab in Group opens ⌘T's
    /// bar for the group, as the + row of its preview does, and the address typed there opens at the group's end. New Group
    /// puts an empty group named Group N at the group's top, its name ready to type (SidebarStore.newGroup(inside:)).
    /// Separate Tabs leaves what the group holds loose in its place. Copy All Links copies what Copy Links does for tabs
    /// picked: each address without trackers, one per line.
    /// Close or Delete archives the group's tabs and removes it.
    private static func cardsGroup(_ item: SidebarItem, list: SpaceListView) -> NSMenu {
        let menu = menu()
        let group: TabGroupCards.Group = item.isTabGroup ? .tidyTabs : item.isLinkGroup ? .linkGroup : .folder
        addGroupRows(TabGroupEdits.menu(group), to: menu, item, list: list)
        return menu
    }

    /// The rows of a group's menu on cards, `sections` a separator apart.
    private static func addGroupRows(_ sections: [[TabGroupEdits.MenuRow]], to menu: NSMenu, _ item: SidebarItem, list: SpaceListView) {
        let store = list.store, ui = list.ui, actions = list.actions
        let id = item.id, pinned = store.isPinned(id)
        for (i, section) in sections.enumerated() {
            if i > 0 { menu.addItem(.separator()) }
            for row in section {
                switch row {
                case .color: colorRow(menu, item, list: list)
                case .rename: add(menu, "Rename…") { ui.renamingID = id }
                case .changeIcon:
                    let showsIcon = GroupIcon.picksLikeATab(item, item: { store.item($0) }, cards: true,
                                                           siteIcons: store.settings.siteIconsOnFolders)
                    add(menu, "Change Icon…") { if showsIcon { list.showGroupIconPicker(id) } else { list.showFolderIconPicker(id) } }
                case .pin:
                    // A Blank Window has no Pinned to go to, and a live folder in a group never moves into Today.
                    let enabled = pinned ? TabGroupEdits.canUnpin(id, item: { store.item($0) }) : !store.isBlank(space: store.spaceID(ofItem: id))
                    add(menu, pinned ? "Unpin" : "Pin", enabled: enabled) {
                        if pinned { store.unpinGroup(id) } else { store.pinGroup(id) }
                    }
                case .newTabInGroup: add(menu, action: "newTabInGroup", "New Tab in Group") { actions.newTabInGroup(id) }
                case .newGroup:
                    add(menu, "New Group", enabled: store.newGroupPlace(inside: id) != nil) {
                        if let made = store.newGroup(inside: id) { ui.renamingID = made }
                    }
                case .separateTabs: add(menu, "Separate Tabs") { store.separateTabs(id) }
                case .duplicate:
                    let favicons = list.favicons
                    add(menu, "Duplicate") { store.duplicateGroup(id, window: ui.windowID, copyIcon: favicons.copyCustomIcon) }
                case .copyAllLinks:
                    let urls = store.tabs(under: id).compactMap { $0.tab?.url }
                    add(menu, "Copy All Links", enabled: !urls.isEmpty) {
                        copy(CleanURL.links(urls))
                        actions.showToast(.copiedLinks)
                    }
                case .shareGroup: shareFolderItem(menu, item, list: list)
                case .moveTo: moveToItems(menu, [id], list: list)
                case .remove:
                    add(menu, TabGroupEdits.removeRow(belowLine: !pinned, cards: true)) {
                        actions.closeGroup(id, TabGroupEdits.closesWhole(belowLine: !pinned, cards: true))
                    }
                }
            }
        }
    }

    // MARK: Tabs

    /// The menu on a tab's row, Today's, pinned or in a folder: PestoCore's TabMenu, Dia's order with what is seldom used
    /// under More.
    static func tab(_ m: TabRowModel, list: SpaceListView) -> NSMenu {
        let store = list.store, ui = list.ui
        let id = m.id
        let menu = menu()
        if list.closeGroup(for: id).count > 1 { return picked(ui.group(for: id, in: store), list: list) }
        guard let item = store.item(id), let tab = item.tab else { return menu }
        let web = SerializedURL.parse(CleanURL.withoutTrackers(tab.url)).flatMap { $0.scheme?.hasPrefix("http") == true ? $0 : nil }
        var t = TabMenu.Tab()
        t.pinned = m.pinned
        t.isWeb = web != nil
        t.isNote = Note.id(fromURL: tab.url) != nil
        t.isLive = tab.liveItemURL != nil
        t.named = item.title != nil
        t.ownIcon = tab.customIconKey != nil
        t.cards = store.settings.folderCards
        t.ownWindow = store.isBlank(space: store.spaceID(ofItem: id))
        t.splits = store.isSelected(id, window: ui.windowID)
            || store.selectedTabID(window: ui.windowID) != nil && store.spaceID(ofItem: id) == store.focusedSpaceID(window: ui.windowID)
        for (i, section) in TabMenu.sections(t).enumerated() {
            if i > 0 { menu.addItem(.separator()) }
            for row in section { tabRow(row, menu, m, tab, web: web, list: list) }
        }
        return menu
    }

    private static func tabRow(_ row: TabMenu.Row, _ menu: NSMenu, _ m: TabRowModel, _ tab: TabData, web: URL?, list: SpaceListView) {
        let store = list.store, ui = list.ui, actions = list.actions, id = m.id
        switch row {
        case .rename: add(menu, action: "renameTab", "Rename…") { ui.renamingID = id }
        case .pageTitle: add(menu, "Use Page Title") { store.rename(id, to: nil) }
        case .changeIcon: add(menu, "Change Icon…") { [weak list] in list?.showTabIconPicker(id) }
        case .siteIcon: useSiteIconItem(menu, id, custom: tab.customIconKey, list: list)
        case .pin: add(menu, action: "pinTab", m.pinned ? "Unpin" : "Pin") { store.withPinningWindow(ui.windowID) { store.togglePinned(id) } }
        case .favorite: add(menu, action: "favoriteTab", "Add to Favorites") { store.addToFavorites(id) }
        case .duplicate: add(menu, action: "duplicateTab", "Duplicate") { store.duplicateTab(id, window: ui.windowID) }
        case .mute: muteItem(menu, id, tab, ui: ui, store: store, actions: actions)
        case .split:
            if store.isSelected(id, window: ui.windowID) {
                add(menu, action: "addSplitView", "Add Split View") { actions.performAction("addSplitView") }
            } else {
                add(menu, "Open in Split View") { actions.performAction("openInSplit:\(id.uuidString)") }
            }
        case .newGroup:
            add(menu, action: "newGroupWithTab", "New Group with Tab", enabled: store.newGroupPlace(with: id) != nil) {
                if let group = store.newGroup(with: id) { ui.renamingID = group }
            }
        case .moveToGroup: moveToGroupItems(menu, id, list: list)
        case .moveToFolder: moveToFolderItems(menu, id, list: list)
        case .moveToSpace: moveToItems(menu, [id], list: list)
        case .copyLink: add(menu, action: "copyURL", "Copy Link") { copy(CleanURL.withoutTrackers(tab.url)) }
        case .share: if let web { SharePicker.addMenu(to: menu, url: web) }
        case .editPinnedURL: pinnedURLItems(menu, id, navigatedAway: m.navigatedAway, store: store, actions: actions)
        case .deleteNote:
            if let note = Note.id(fromURL: tab.url) {
                add(menu, "Delete Note…") { NoteFiles.confirmDelete(note, store: store, over: list.sheetWindow) { actions.closeTab($0) } }
            }
        case .more(let rows):
            let sub = submenu(menu, "More")
            for r in rows { tabRow(r, sub, m, tab, web: web, list: list) }
        case .container: containerItems(menu, [id], list: list)
        case .searchEngine:
            if let sid = store.spaceID(ofItem: id, window: ui.windowID), let space = store.space(sid) {
                SpaceMenu.addEngines(to: menu, tab: id, space: space, store: store, actions: actions)
            }
        case .cast: add(menu, action: "cast", "Cast…") { actions.performAction("castTab:\(id.uuidString)") }
        case .unload:
            add(menu, action: "unloadTab", "Unload Tab", enabled: TabUnload.isEnabled(awake: ui.awakeTabIDs.contains(id))) {
                actions.performAction("unloadTab:\(id.uuidString)")
            }
        case .close:
            // On cards ⌘W, whose key the row shows, takes a group whose last tab it is too. A pinned tab goes from the sidebar.
            let cards = store.settings.folderCards
            if m.pinned { add(menu, "Close and Remove") { store.archiveTab(id, reason: .manual) } } else {
                add(menu, action: "closeTab", "Close Tab") { cards ? actions.closeTabAsCommandW(id) : actions.closeTab(id) }
            }
        case .closeOthers:
            add(menu, "Close Other Tabs", enabled: store.hasTodayTabs(above: id) || store.hasTodayTabs(below: id)) { store.archiveOtherTabs(id) }
        case .closeBelow:
            let below = add(menu, "Close Tabs Below", enabled: store.hasTodayTabs(below: id)) { store.archiveTabsBelow(id) }
            alternate(add(menu, "Close Tabs Above", enabled: store.hasTodayTabs(above: id)) { store.archiveTabsAbove(id) }, of: below)
        }
    }

    /// The site's own icon back in place of the one picked (beside the picker's Remove).
    private static func useSiteIconItem(_ menu: NSMenu, _ id: UUID, custom: String?, list: SpaceListView) {
        guard let custom else { return }
        let store = list.store, favicons = list.favicons
        add(menu, "Use Site Icon") {
            store.setCustomIcon(nil, for: id)
            favicons.removeCustomIcon(custom)
        }
    }

    /// Mute / Unmute. Arc dims Mute while the tab makes no sound (bug-600): it is on while the page
    /// plays, and Unmute while the tab is muted.
    static func muteItem(_ menu: NSMenu, _ id: UUID, _ tab: TabData, ui: SidebarUIState, store: SidebarStore, actions: SidebarActions) {
        let muted = store.settings.isMuted(tab), site = store.settings.isSiteMuted(url: tab.url)
        add(menu, action: "muteTab", muted ? "Unmute" : "Mute", enabled: muted || ui.audibleTabIDs.contains(id)) {
            store.setMuted(id, !muted)
            actions.performAction("muteTab:\(id)")
        }
        // An incognito tab's site is written down nowhere.
        if AppSettings.canMuteSite(url: tab.url), !store.isIncognito(item: id) {
            add(menu, site ? "Unmute Site" : "Mute Site") {
                store.setSiteMuted(!site, url: tab.url)
                actions.performAction("muteTab:\(id)")
            }
        }
    }

    /// Arc's ⌥ row: shown in place of `primary` while ⌥ is held.
    private static func alternate(_ item: NSMenuItem, of primary: NSMenuItem) {
        item.keyEquivalent = primary.keyEquivalent
        item.keyEquivalentModifierMask = primary.keyEquivalentModifierMask.union(.option)
        item.isAlternate = true
    }

    /// Move to Group ▸ on Open folders on cards: the space's groups with ✓ on the tab's own (TabGroupEdits).
    private static func moveToGroupItems(_ menu: NSMenu, _ id: UUID, list: SpaceListView) {
        let store = list.store
        let groups = store.groupsToMoveTo(id)
        let sub = submenu(menu, "Move to Group")
        menu.items.last?.isEnabled = !groups.isEmpty
        let own = store.item(id)?.parentID
        for group in groups {
            // Folder for a folder.
            let title = store.item(group).map { $0.title ?? ($0.isTabGroup ? "Untitled" : "Folder") } ?? "Folder"
            add(sub, title, on: group == own) {
                guard group != own else { return }
                store.moveTabToGroup(id, group: group)
            }
        }
    }

    /// Move to Container ▸ (bug-1535, not in Arc; Firefox's and Ardia's tab containers): No Container, then each container with
    /// its colour, ✓ on the tab's, then New Container. The page loads again in the container's own cookies and storage.
    /// Only in a space on Default (bug-1749): in a space on a profile it is dimmed with the reason under it
    /// (SpaceContainerRule.menuRow), and incognito has none.
    private static func containerItems(_ menu: NSMenu, _ ids: [UUID], list: SpaceListView) {
        let store = list.store
        let rows = ids.map { store.containerMenuRow(item: $0) }
        guard rows.contains(.offered) else { return }
        offeredContainerItems(menu, ids, list: list)
    }

    private static func offeredContainerItems(_ menu: NSMenu, _ ids: [UUID], list: SpaceListView) {
        let store = list.store
        let sub = submenu(menu, "Move to Container")
        let own = ids.first.flatMap { store.container(ofItem: $0)?.id }
        // The space's profile's containers (bug-2012); New Container makes one for that profile.
        let offered = ids.first.map { store.containersForMenu(item: $0) } ?? []
        let profileID = ids.first.flatMap { store.spaceID(ofItem: $0) }.flatMap { store.space($0)?.profileID }
        add(sub, "No Container", on: own == nil) { store.moveTabs(ids, to: nil, offered: offered) }
        sub.addItem(.separator())
        for c in offered {
            MenuItems.add(sub, c.name, on: c.id == own, image: containerDot(c.color)) { store.moveTabs(ids, to: c, offered: offered) }
        }
        sub.addItem(.separator())
        add(sub, "New Container") {
            let used = Set(store.tabContainers.map(\.color))
            let color = TabContainer.Color.allCases.first { !used.contains($0) } ?? .blue
            let c = store.addContainer(name: "Container \(offered.count + 1)", color: color, profileID: profileID)
            store.setContainer(c.id, forTabs: ids)
        }
    }

    /// A container's colour as a menu row's dot.
    static func containerDot(_ color: TabContainer.Color, size: CGFloat = 12) -> NSImage {
        NSImage(size: NSSize(width: size, height: size), flipped: false) { r in
            NSColor(hex: color.hex).setFill()
            NSBezierPath(ovalIn: r.insetBy(dx: 1.5, dy: 1.5)).fill()
            return true
        }
    }

    /// Move to Space ▸: every space, ✓ on the tab's own, ──, New Space… (which takes the tabs along).
    private static func moveToItems(_ menu: NSMenu, _ ids: [UUID], list: SpaceListView) {
        let store = list.store, ui = list.ui, actions = list.actions
        let sub = submenu(menu, "Move to Space")
        let own = ids.first.flatMap { store.spaceID(ofItem: $0) }
        for s in store.orderedSpaces {
            MenuItems.add(sub, space: s, on: s.id == own) {
                guard s.id != own else { return }
                for id in ids { store.moveTab(id, toSpace: s.id, window: ui.windowID) }
            }
        }
        sub.addItem(.separator())
        add(sub, "New Space…") { actions.newSpaceWith(ids) }
    }

    /// Move to Folder ▸ on a tab (bug-987, the owner's call, 1 Dec 2026; Arc's tab menu only had Move to for
    /// spaces, Zen's has this): the folders of the tab's space, each nested one indented under its parent
    /// (FolderMoveTarget.menu), the one it's in ticked, then New Folder with the tab in it, named in place
    /// (TabGroupEdits.moveToRow). On cards Move to Group ▸ (groupItems) takes its place.
    private static func moveToFolderItems(_ menu: NSMenu, _ id: UUID, list: SpaceListView) {
        let store = list.store, ui = list.ui, cards = store.settings.folderCards
        guard let space = store.spaceID(ofItem: id).flatMap(store.space) else { return }
        let sub = submenu(menu, TabGroupEdits.moveToRow(cards: cards))
        let moving = store.splitContaining(id)?.id ?? id
        let current = store.item(moving)?.parentID
        for target in FolderMoveTarget.menu(in: space, children: { store.children(of: $0) }) {
            let row = add(sub, target.name, on: target.folderID == current) {
                guard target.folderID != current else { return }
                _ = store.moveTabToFolder(id, folder: target.folderID, window: ui.windowID)
            }
            row.indentationLevel = target.depth
        }
        if !sub.items.isEmpty { sub.addItem(.separator()) }
        add(sub, TabGroupEdits.moveToNewRow(cards: cards)) { ui.renamingID = store.createFolder(with: [moving]).id }
    }

    /// The menu on a tab that is one of several picked with ⌘/⇧-click (bug-356): Arc's rows for every
    /// pick at once, from PickedTabsMenu. `ids` are the picks in sidebar order, `clicked` the row.
    static func picked(_ ids: [UUID], list: SpaceListView) -> NSMenu {
        let store = list.store, ui = list.ui, actions = list.actions
        let menu = menu()
        let tabs = ids.compactMap { id in store.item(id)?.tab.map { (id, $0) } }
        let folders = ids.filter { store.item($0)?.isFolder == true }
        // Copy Links and Share take a picked folder's tabs too (bug-1972).
        let links = ids.flatMap { id in store.item(id)?.isFolder == true ? store.tabs(under: id).compactMap(\.tab) : store.item(id)?.tab.map { [$0] } ?? [] }
        let picks = PickedTabsMenu.Picks(count: ids.count, anyEasel: tabs.contains { NativeAddress.isNative($0.1.url) },
                                         allMuted: !tabs.isEmpty && tabs.allSatisfy { store.settings.isMuted($0.1) },
                                         anySound: tabs.contains { store.settings.isMuted($0.1) || ui.audibleTabIDs.contains($0.0) },
                                         anyInSplit: ids.contains { store.splitContaining($0) != nil },
                                         paneLimit: store.splitPaneLimit, cards: store.settings.folderCards, anyFolder: !folders.isEmpty)
        for (i, section) in PickedTabsMenu.shown(for: picks).enumerated() {
            if i > 0 { menu.addItem(.separator()) }
            for row in section {
                let title = PickedTabsMenu.title(row, for: picks), enabled = PickedTabsMenu.isEnabled(row, for: picks)
                switch row {
                case "copyLinks":
                    // What ⇧⌘C copies with tabs picked (bug-322): each link without trackers, one per line.
                    add(menu, title, enabled: !links.isEmpty) {
                        copy(CleanURL.links(links.map(\.url)))
                        actions.showToast(.copiedLinks)
                    }
                case "share":
                    // Arc's Share N Items… copied an arc.net folder link ("Copied Folder URL"); Pesto's link
                    // carries the picks after its #, as Share Folder… does (FolderShareLink, bug-357).
                    let link = FolderShareLink.url(for: FolderShareLink.picked(ids.compactMap(store.item)) { store.children(of: $0) })
                    add(menu, title, enabled: link != nil) {
                        guard let link else { return }
                        confirmShare(over: list.sheetWindow) {
                            copy(link)
                            actions.showToast(.init("Copied Folder URL", .link))
                        }
                    }
                case "mute":
                    add(menu, title, enabled: enabled) {
                        for (id, _) in tabs {
                            store.setMuted(id, !picks.allMuted)
                            actions.performAction("muteTab:\(id)")
                        }
                    }
                case "openInSplitView":
                    add(menu, title, enabled: enabled) {
                        guard let split = store.createSplit(with: ids) else { return }
                        ui.clearPicks()
                        store.selectTab(store.paneID(for: ids[0], in: split) ?? ids[0], window: ui.windowID)
                    }
                case "duplicate":
                    add(menu, title) { for id in ids { store.duplicateTab(id, window: ui.windowID) } }
                case "moveTo":
                    // The spaces, the picks' own checked, then New Space… (which takes them along).
                    let sub = submenu(menu, title)
                    let own = store.spaceID(ofItem: ids[0])
                    for s in store.orderedSpaces {
                        MenuItems.add(sub, space: s, on: s.id == own) {
                            guard s.id != own else { return }
                            for id in PickedTabsMenu.moveOrder(ids.map { ($0, store.isPinned($0)) }) {
                                store.moveTab(id, toSpace: s.id, window: ui.windowID)
                            }
                            ui.clearPicks()
                        }
                    }
                    sub.addItem(.separator())
                    add(sub, "New Space…") { actions.newSpaceWith(ids) }
                case "newFolder" where picks.cards:
                    // On cards Dia's group in the first pick's place, in Today unless every pick is pinned, its name ready
                    // to type, as New Group with Tab makes one.
                    add(menu, title, enabled: store.newGroupPlace(with: ids) != nil) {
                        if let group = store.newGroup(with: ids) { ui.renamingID = group }
                    }
                case "newFolder":
                    add(menu, title) {
                        store.withPinningWindow(ui.windowID) {
                            ui.renamingID = store.createFolder(with: ids).id
                        }
                    }
                case "archive":
                    // Arc archives every pick, pinned ones too, without asking; a Today tab goes as ⌘W does, and on cards
                    // takes a group whose last tab it is, as ⌘W over the picks does. With folders picked it is Delete: each
                    // folder goes as its Delete Folder does, its tabs archived (bug-1972).
                    add(menu, title) {
                        let open = store.selectedTabID(window: ui.windowID)
                        let cards = store.settings.folderCards
                        for id in folders { store.deleteFolder(id) }
                        let tabIDs = ids.filter { !folders.contains($0) && store.item($0) != nil }
                        for id in tabIDs.filter({ $0 != open }) + tabIDs.filter({ $0 == open }) {
                            if store.isPinned(id) {
                                store.archiveTab(id, reason: .manual)
                            } else if cards {
                                actions.closeTabAsCommandW(id)
                            } else {
                                actions.closeTab(id)
                            }
                        }
                        ui.clearPicks()
                    }
                default: break
                }
            }
        }
        return menu
    }

    /// The pinned URL's rows on pinned tabs and favorites (bug-54), right after Rename… since they edit
    /// the same item. Arc has them in an Edit Pinned Page ▸ submenu; Pesto lists them flat to save a
    /// click, as the reporter asked on bug-55 (bug-76, and again on bug-600 after the Arc row-for-row menus put
    /// the submenu back; the owner's call, 22 Nov 2026). Replace is dimmed while the tab is on its
    /// pinned page, as in Arc. Locked by the tests.
    static func pinnedURLItems(_ menu: NSMenu, _ id: UUID, navigatedAway: Bool, store: SidebarStore, actions: SidebarActions) {
        add(menu, "Edit Pinned URL…") { actions.editPinnedURL(id) }
        add(menu, "Replace Pinned URL with Current", enabled: navigatedAway) { store.setPinnedHomeToCurrent(id) }
    }

    // MARK: Folders

    private static func iconColor(_ menu: NSMenu, _ item: SidebarItem, list: SpaceListView) {
        let sub = submenu(menu, "Icon Color")
        let id = item.id
        for (title, style) in [("Auto", FolderIconStyle?.none), ("White", .white), ("Black", .black)] {
            add(sub, title, on: item.folderIcon == style) { list.store.setFolderIcon(style, for: id) }
        }
    }

    /// Open folders on cards: Dia's 8 color swatches at the top of a group's menu, then the ring for a color of its own,
    /// a separator under them. The color the group draws is ringed, its own or the one it inherits (GroupColorSwatches);
    /// a pick saves it as the group's own, in a group inside a group too, as Dia allows, and a second click on its own
    /// color removes it (GroupColor.clicked). The ring opens the picker beside the group (showGroupColorPicker). With
    /// cards off the menu has no swatches, as Arc's.
    private static func colorRow(_ menu: NSMenu, _ item: SidebarItem, list: SpaceListView) {
        let store = list.store, id = item.id
        guard store.settings.folderCards else { return }
        let row = NSMenuItem(title: "Color", action: nil, keyEquivalent: "")
        row.view = GroupColorSwatches(current: GroupColor.drawn(id, cards: true, item: { store.item($0) }), own: item.groupColor,
                                      pick: { store.setGroupColor(GroupColor.clicked($0, own: store.item(id)?.groupColor), for: id) },
                                      custom: { [weak list] in list?.showGroupColorPicker(id) })
        menu.addItem(row)
        menu.addItem(.separator())
    }

    /// Share Folder… on a folder: Arc's copied an arc.net link ("Copied Folder URL"); Pesto's link carries the folder after
    /// its #, so nothing is stored anywhere (FolderShareLink, bug-357). On Open folders on cards it is Share Group…, and its
    /// question and toast say Group too (TabGroupEdits.shareRow).
    private static func shareFolderItem(_ menu: NSMenu, _ item: SidebarItem, list: SpaceListView) {
        let store = list.store, cards = store.settings.folderCards
        let link = FolderShareLink.url(for: FolderShareLink.folder(item) { store.children(of: $0) })
        let toast = list.actions.showToast
        let kind = TabGroupEdits.containerName(cards: cards)
        add(menu, TabGroupEdits.shareRow(cards: cards), enabled: link != nil) {
            guard let link else { return }
            confirmShare(over: list.sheetWindow, kind: kind) {
                copy(link)
                toast(.init("Copied \(kind) URL", .link))
            }
        }
    }

    /// Arc's folder menu. On Open folders on cards, the group's menu as on any group (cardsGroup).
    static func folder(_ item: SidebarItem, list: SpaceListView) -> NSMenu {
        if list.store.settings.folderCards { return cardsGroup(item, list: list) }
        let menu = menu()
        folderRows(menu, item, live: false, list: list)
        return menu
    }

    private static func folderRows(_ menu: NSMenu, _ item: SidebarItem, live: Bool, list: SpaceListView) {
        let store = list.store, ui = list.ui, actions = list.actions, id = item.id
        for (i, section) in FolderMenu.sections(live: live).enumerated() {
            if i > 0 { menu.addItem(.separator()) }
            for row in section {
                switch row {
                case .rename: add(menu, "Rename…") { ui.renamingID = id }
                case .changeIcon: add(menu, "Change Icon…") { list.showFolderIconPicker(id) }
                case .iconColor: iconColor(menu, item, list: list)
                case .source: liveFolderSource(menu, item, list: list)
                case .newTab: add(menu, "New Tab in Folder") { actions.newTabInGroup(id) }
                case .newFolder:
                    add(menu, "New Folder Inside") {
                        let f = store.createFolder(named: "New Folder", in: id, index: 0)
                        store.setExpanded(id, true, window: ui.windowID)
                        ui.renamingID = f.id
                    }
                case .duplicate:
                    // The folder and everything in it, below it, as a group's Duplicate makes it (TabGroupEdits.duplicate, bug-2081).
                    let favicons = list.favicons
                    add(menu, "Duplicate") { store.duplicateGroup(id, window: ui.windowID, copyIcon: favicons.copyCustomIcon) }
                case .moveToSpace: moveToItems(menu, [id], list: list)
                case .copyLinks:
                    let urls = store.tabs(under: id).compactMap { $0.tab?.url }
                    add(menu, "Copy All Links", enabled: !urls.isEmpty) {
                        copy(CleanURL.links(urls))
                        actions.showToast(.copiedLinks)
                    }
                case .copyMarkdown:
                    add(menu, "Copy All Links as Markdown", enabled: !item.children.isEmpty) {
                        let lines = store.tabs(under: id).compactMap { c in
                            c.tab.map { "- " + CleanURL.markdown(title: c.displayTitle, url: $0.liveItemURL ?? $0.url) }
                        }
                        copy(lines.joined(separator: "\n"))
                    }
                case .share: shareFolderItem(menu, item, list: list)
                case .delete:
                    if live {
                        let window = list.sheetWindow
                        add(menu, "Delete Live Folder…") { confirmDeleteLiveFolder(item, store: store, in: window) }
                    } else {
                        add(menu, TabGroupEdits.removeRow(belowLine: !store.isPinned(id), cards: false)) { store.deleteFolder(id) }
                    }
                }
            }
        }
    }

    /// The live folder's menu. On Open folders on cards, Dia's color swatches above it (colorRow).
    static func liveFolder(_ item: SidebarItem, list: SpaceListView) -> NSMenu {
        let menu = menu()
        colorRow(menu, item, list: list)
        folderRows(menu, item, live: true, list: list)
        return menu
    }

    /// Where a live folder gets its tabs: when it last did, how often, and which ones.
    private static func liveFolderSource(_ menu: NSMenu, _ item: SidebarItem, list: SpaceListView) {
        let store = list.store, actions = list.actions
        let manager = LiveFolderManager.shared
        let id = item.id
        let live = item.liveFolder ?? LiveFolderData()
        let entry = LiveFolderPluginStore.shared.entry(for: live)
        let requests = submenu(menu, entry?.presentation.menuTitle ?? item.title ?? "Live Folder", image: entry?.icon)
        note(requests, manager.refreshing.contains(id) ? "Updating…" : LiveFolderText.lastUpdate(live))
        if let detail = live.plugin?.detailLabel { note(requests, detail) }
        if let intervals = entry?.presentation.refreshIntervals, !intervals.isEmpty {
            let sub = submenu(requests, "Fetch Interval")
            let defaultInterval = entry?.presentation.defaultRefreshInterval ?? LiveFolderManager.refreshInterval
            let current = live.effectiveRefreshInterval(default: defaultInterval)
            for seconds in intervals {
                add(sub, LiveFolderRefreshInterval.title(for: seconds), on: abs(current - seconds) < 1) {
                    store.updateLiveFolder(id) { $0.refreshInterval = seconds }
                    manager.refreshStale()
                }
            }
        }
        add(requests, "Refresh") { manager.refresh(id) }
        if !(entry?.presentation.filters ?? []).isEmpty {
            requests.addItem(.separator())
            for filter in entry?.presentation.filters ?? [] {
                let on = live.plugin?.filters.contains(filter.id) == true
                add(requests, filter.title, on: on) {
                    store.updateLiveFolder(id) { live in
                        if on { live.plugin?.filters.removeAll { $0 == filter.id } }
                        else { live.plugin?.filters.append(filter.id) }
                    }
                    manager.refresh(id, force: true)
                }
            }
        }
        if let groups = entry?.presentation.optionGroups, !groups.isEmpty {
            requests.addItem(.separator())
            for group in groups {
                let selected = live.plugin?.selectedOption(for: group)
                let sub = submenu(requests, group.title)
                for choice in group.choices {
                    add(sub, choice.title, on: selected == choice.id) {
                        store.updateLiveFolder(id) { $0.plugin?.settings[group.id] = choice.id }
                        manager.refresh(id, force: true)
                    }
                }
            }
        }
        let repos = store.liveRepositories(id, fetched: manager.repositories[id])
        if !repos.isEmpty, let groups = entry?.presentation.groups {
            requests.addItem(.separator())
            let sub = submenu(requests, groups.title)
            note(sub, groups.description)
            sub.addItem(.separator())
            for repo in repos {
                let shown = !live.filter.isRepositoryHidden(repo)
                add(sub, repo, on: shown) {
                    store.updateLiveFolder(id) { l in
                        l.filter.setRepository(repo, hidden: shown)
                    }
                    manager.refresh(id, force: true)
                }
            }
        }
        // Arc's Single Sign-On ▸ Required (toggleSSO, after Repositories): off, organisations behind SSO stop
        // holding the folder back (bug-1279). Shown while some do, and while it's off so it can go back on.
        if let toggle = entry?.presentation.signInSwitch, let plugin = live.plugin,
           !plugin.signInRequired || plugin.snapshot?.warning != nil || plugin.snapshot?.actions.isEmpty == false {
            requests.addItem(.separator())
            let sub = submenu(requests, toggle.title)
            if let message = toggle.note { note(sub, message) }
            let required = plugin.signInRequired
            add(sub, toggle.item, on: required) {
                store.updateLiveFolder(id) { $0.plugin?.signInRequired = !required }
                manager.refresh(id, force: true)
            }
        }
        if live.lastError == .notSignedIn, let signIn = live.plugin?.signIn {
            requests.addItem(.separator())
            add(requests, signIn.title) { actions.openURL(signIn.url) }
        } else if let plugin = live.plugin, !plugin.heldBackActions.isEmpty {
            requests.addItem(.separator())
            if let message = plugin.snapshot?.actionMessage { note(requests, message) }
            for action in plugin.heldBackActions { add(requests, action.title) { actions.openURL(action.url) } }
        }
    }

    /// Arc asks first ("Delete your %@ Live Folder?") and says how to get it back, in its own words.
    static func confirmDeleteLiveFolder(_ item: SidebarItem, store: SidebarStore, in window: NSWindow? = nil) {
        let alert = AppDialog(title: "Delete your \(item.title ?? "Pull Requests") Live Folder?",
                              message: "You can restore this folder at any time by right-clicking the sidebar.",
                              actions: [DialogAction("Delete Folder", role: .destructive), .cancel], icon: .delete)
        let id = item.id
        if let window = window ?? AppDialog.parentWindow {
            alert.present(over: window) { if $0 == .alertFirstButtonReturn { store.deleteFolder(id) } }
        } else if alert.runModal() == .alertFirstButtonReturn {
            store.deleteFolder(id)
        }
    }

    // MARK: Splits

    static func addLiveFolderPlugins(to menu: NSMenu, space: UUID, store: SidebarStore, window: NSWindow?) {
        let registry = LiveFolderPluginStore.shared
        for entry in registry.entries.values.sorted(by: { $0.package.manifest.name < $1.package.manifest.name }) {
            let existing = store.liveFolders.filter { store.isInSpace($0.id, space) && $0.liveFolder?.plugin?.id == entry.package.manifest.id }
                .sorted { ($0.liveFolder?.plugin?.instanceLabel ?? "") < ($1.liveFolder?.plugin?.instanceLabel ?? "") }
            if entry.presentation.setup == nil {
                add(menu, entry.package.manifest.name, enabled: !store.isStandalone(space: space), on: !existing.isEmpty) {
                    if let folder = existing.first { confirmDeleteLiveFolder(folder, store: store, in: window) }
                    else { addPluginFolder(entry, space: space, store: store, window: window) }
                }
            } else {
                for folder in existing {
                    add(menu, folder.liveFolder?.plugin?.instanceLabel ?? entry.package.manifest.name, on: true) {
                        confirmDeleteLiveFolder(folder, store: store, in: window)
                    }
                }
                add(menu, entry.package.manifest.name + "…", enabled: !store.isStandalone(space: space) && window != nil) {
                    addPluginFolder(entry, space: space, store: store, window: window)
                }
            }
        }

    }

    static func addPluginFolder(_ entry: LiveFolderPluginStore.Entry, space: UUID, store: SidebarStore, window: NSWindow?) {
        func create(_ settings: [String: String]) {
            Task {
                do {
                    var configuration = try LiveFolderManager.configuration(entry: entry, settings: settings,
                        filters: entry.presentation.filters.filter(\.enabledByDefault).map(\.id))
                    try await LiveFolderManager.shared.updateSignIn(&configuration, entry: entry)
                    guard let folder = store.createPluginFolder(configuration, title: entry.presentation.folderTitle, inSpace: space,
                        legacySource: entry.package.manifest.legacySource) else { return }
                    if let interval = entry.presentation.defaultRefreshInterval {
                        store.updateLiveFolder(folder.id) { $0.refreshInterval = interval }
                    }
                    store.setExpanded(folder.id, true)
                    LiveFolderManager.shared.refresh(folder.id, force: true)
                } catch { AppDialog(title: "Could not add live folder", message: error.localizedDescription).runModal(over: window) }
            }
        }
        guard let setup = entry.presentation.setup else { create([:]); return }
        guard let window else { return }
        let dialog = AppDialog(title: setup.title, message: setup.message,
            actions: [DialogAction("Add Folder"), .cancel], input: "", placeholder: setup.placeholder, icon: .tile("folder", .blue))
        dialog.present(over: window) { response in
            guard response == .alertFirstButtonReturn else { return }
            let input = (dialog.input ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            guard let address = LiveFolderPluginConfiguration.normalizedAddress(input.isEmpty ? setup.defaultValue : input,
                                                                                   allowQuery: setup.allowQuery == true) else {
                DispatchQueue.main.async { AppDialog(title: setup.invalidTitle, message: setup.invalidMessage).runModal(over: window) }
                return
            }
            create([setup.key: address])
        }
    }

    /// A split's menu on its row (SplitMenu).
    static func split(_ m: SplitRowModel, list: SpaceListView) -> NSMenu {
        split(m.id, panes: m.cells.map { ($0.id, $0.title) }, open: m.selected, store: list.store, ui: list.ui, actions: list.actions,
              window: list.window, changeIcon: { [weak list] in list?.showSplitIconPicker(m.id) })
    }

    /// A split's menu, from its sidebar row or its favorite tile. `changeIcon` shows the icon picker
    /// where the split is drawn; a favorite tile has no such row. `keep` adds the tile's own rows after its name.
    static func split(_ id: UUID, panes: [(id: UUID, title: String)], open: Bool, store: SidebarStore, ui: SidebarUIState,
                      actions: SidebarActions, window: NSWindow? = nil, changeIcon: (() -> Void)? = nil,
                      keep: ((NSMenu) -> Void)? = nil) -> NSMenu {
        let menu = menu()
        let children = panes.map(\.id)
        let renamed = store.item(id)?.title != nil || store.item(id)?.split?.icon != SpaceIcon.none
        var first: NSMenuItem?
        for (i, section) in SplitMenu.sections(renamed: renamed, onTile: changeIcon == nil, pinned: store.isPinned(id), open: open).enumerated() {
            if i > 0 { menu.addItem(.separator()) }
            if i == 1, let keep { keep(menu); menu.addItem(.separator()) }
            for row in section {
                switch row {
                case .rename:
                    // A favorite's tile has no name to edit in place: the Rename dialog (bug-1372).
                    if TabRenameDialog.asks(isFavorite: store.isFavorite(id)) {
                        add(menu, "Rename…") { actions.performAction("renameFavorite:\(id.uuidString)") }
                    } else {
                        add(menu, "Rename…") { ui.renamingID = id }
                    }
                case .resetName: add(menu, "Reset Name and Icon") { store.resetSplitNameAndIcon(id) }
                case .changeIcon: add(menu, "Change Icon…") { changeIcon?() }
                case .addTab:
                    // Off while the split is closed (no pane to add next to).
                    add(menu, action: "addSplitView", "Add Tab…", enabled: open && children.count < store.splitPaneLimit) {
                        if let first = children.first {
                            actions.focusPane(first)
                            actions.performAction("addSplitView")
                        }
                    }
                case .orientation:
                    add(menu, action: "flipSplitOrientation", SplitMenu.orientationTitle(store.item(id)?.split?.orientation)) {
                        store.flipSplitOrientation(id)
                    }
                case .separate: add(menu, "Separate Tabs") { store.separateAll(id) }
                case .panes: for c in panes { paneItems(submenu(menu, c.title), c.id, store: store, ui: ui, actions: actions) }
                case .duplicate: add(menu, "Duplicate") { store.duplicateSplit(id, window: ui.windowID) }
                case .moveToSpace:
                    let spaces = submenu(menu, "Move to Space")
                    for s in store.orderedSpaces {
                        let current = store.isInSpace(id, s.id)
                        MenuItems.add(spaces, space: s, on: current) {
                            if !current { store.moveTab(id, toSpace: s.id, window: ui.windowID) }
                        }
                    }
                    spaces.addItem(.separator())
                    add(spaces, "New Space…") { actions.newSpaceWith([id]) }
                case .share:
                    // The link carries the panes after its #, as Share Folder… does.
                    let link = FolderShareLink.url(for: FolderShareLink.picked(children.compactMap(store.item)))
                    add(menu, "Share Split View…", enabled: link != nil) {
                        guard let link else { return }
                        confirmShare(over: window, kind: "Split View") {
                            copy(link)
                            actions.showToast(.init("Copied Split View URL", .link))
                        }
                    }
                case .close: if let pane = children.first { add(menu, "Close Split View") { actions.closeTab(pane) } }
                case .remove:
                    first = add(menu, store.isPinned(id) ? "Close and Remove" : "Close Split View") {
                        for c in children { store.archiveTab(c, reason: .manual) }
                    }
                case .closeOthers:
                    guard let pane = children.first, let first else { break }
                    alternate(add(menu, "Close Other Tabs", enabled: store.hasTodayTabs(above: pane) || store.hasTodayTabs(below: pane)) {
                        store.archiveOtherTabs(pane)
                    }, of: first)
                case .closeBelow:
                    guard let pane = children.first else { break }
                    let below = add(menu, "Close Tabs Below", enabled: store.hasTodayTabs(below: pane)) { store.archiveTabsBelow(pane) }
                    alternate(add(menu, "Close Tabs Above", enabled: store.hasTodayTabs(above: pane)) { store.archiveTabsAbove(pane) }, of: below)
                }
            }
        }
        return menu
    }

    /// One pane's submenu: Separate from Split View | Mute, Copy Link, Copy Link as Markdown, Share ▸ | Close Tab.
    private static func paneItems(_ menu: NSMenu, _ id: UUID, store: SidebarStore, ui: SidebarUIState, actions: SidebarActions) {
        guard let tab = store.item(id)?.tab else { return }
        // No shortcut glyphs: every pane has this submenu, and the keys act on the focused one.
        add(menu, "Separate from Split View") { store.separateFromSplit(id) }
        menu.addItem(.separator())
        let muted = store.settings.isMuted(tab)
        add(menu, muted ? "Unmute" : "Mute", enabled: muted || ui.audibleTabIDs.contains(id)) {
            store.setMuted(id, !muted)
            actions.performAction("muteTab:\(id)")
        }
        add(menu, "Copy Link") { copy(CleanURL.withoutTrackers(tab.url)) }
        add(menu, "Copy Link as Markdown") {
            copy(CleanURL.markdown(title: store.item(id)?.displayTitle ?? tab.savedTitle, url: tab.url))
        }
        if let url = SerializedURL.parse(CleanURL.withoutTrackers(tab.url)), url.scheme?.hasPrefix("http") == true {
            SharePicker.addMenu(to: menu, url: url)
        }
        menu.addItem(.separator())
        add(menu, "Close Tab") { store.archiveTab(id, reason: .manual) }
    }

    // MARK: The list

    /// A right-click on the list's empty part opens the header's menu, row for row, as in Arc 1.176.0 (captured
    /// 30 Nov 2026); its Rename Space… opens Arc's dialog rather than the header's field. With the header hidden
    /// (one space, or Settings ▸ Tabs ▸ Space header off) it is the header's menu still, offering Show Space Header
    /// (SpaceMenuLayout).
    static func spaceList(_ list: SpaceListView) -> NSMenu? {
        list.header?.makeSpaceMenu(renamesInPlace: false)
    }
}
