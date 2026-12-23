import AppKit
import PestoEngine
import ObjectiveC
import QuickLookThumbnailing
import SwiftUI
import UniformTypeIdentifiers

/// Tabs: closing, Back and Forward, Arc's window commands and the ⌃Tab switcher.
/// Split from MainWindowController.swift so that an edit compiles this part, not all of it (docs/development.md).
extension MainWindowController {
    // MARK: Tabs

    func closeCurrentTab() {
        // ⌘W with tabs picked in the sidebar takes all of them. As in Arc (SidebarClose.commandW),
        // a Today tab among them archives them all, pinned ones too; otherwise they all keep
        // their place and unload.
        // Picked folders stay (bug-1972): ⌘W closes tabs.
        let picked = sidebarUI.multiSelection.filter { store.item($0)?.isTab == true }
        let ids = picked.isEmpty ? selectedTabID.map { [$0] } ?? [] : Array(picked)
        guard !ids.isEmpty else { return }
        sidebarUI.clearPicks()
        let action = SidebarClose.commandW(anyToday: ids.contains { !store.isPinned($0) })
        // The open tab goes last so closing it doesn't hop through tabs about to close.
        let open = selectedTabID
        // One ⇧⌘T or ⌘Z then brings back all of them, each at its place, with the open one in front and all of them picked,
        // as the ⌘W found them (ReopenClosedPicks).
        if action == .archive {
            store.keepClosedPicks(ids.flatMap { store.isPinned($0) ? store.paneTabIDs(for: $0) : [$0] }, front: open)
        }
        for id in ids.filter({ $0 != open }) + ids.filter({ $0 == open }) {
            if action == .keep || !store.isPinned(id) {
                closeTab(id, asking: true, commandW: true)
            } else {
                // A pinned split goes as one, as it closes as one.
                for p in store.paneTabIDs(for: id) { store.archiveTab(p, reason: .manual) }
            }
        }
    }

    /// Back (⌘[, the toolbar, the Go menu) on tab `id`, the one in front by default: the page's
    /// own history, else a tab a link opened closes and the tab it came from shows again, as
    /// Arc's navigateBackToReferrer (bug-273).
    func goBack(_ id: UUID? = nil) {
        guard let id = id ?? browsers.visibleTabID, let b = browsers.runtime(for: id)?.browser else { return }
        switch store.backStep(id, canGoBack: b.canGoBack) {
        case .history:
            b.goBack()
        case .close(let referrer):
            store.closeToReferrer(id, referrer: referrer, window: windowID)
        case .none:
            break
        }
    }

    /// A ⌘-click on Reload (the sidebar's ↻ or a toolbar's) duplicates tab `id` right after it, in the background, or in
    /// front with ⇧ too, as Arc, Safari and Chrome do (bug-1149); false when it was a plain click, which reloads. Logs
    /// "reload: duplicated <address> in the background|in front".
    func duplicateIfCommandClickedReload(_ id: UUID?) -> Bool {
        guard let id, let e = NSApp.currentEvent else { return false }
        let action = ReloadClick.action(commandHeld: e.modifierFlags.contains(.command), shiftHeld: e.modifierFlags.contains(.shift),
                                        byMouse: e.type == .leftMouseUp || e.type == .leftMouseDown)
        guard case .duplicate(let select) = action, let copy = store.duplicateTab(id, window: windowID, select: select) else { return false }
        PestoLog.note("reload: duplicated \(copy.tab?.url ?? "-") \(select ? "in front" : "in the background")")
        return true
    }

    /// Whether the Back or Forward being pressed now was ⌘-clicked (bug-797): a click, not ⌘[.
    var commandClicked: Bool {
        guard let e = NSApp.currentEvent else { return false }
        return BackForwardMenu.opensNewTab(commandHeld: e.modifierFlags.contains(.command),
                                           byMouse: e.type == .leftMouseUp || e.type == .leftMouseDown)
    }

    /// ⌘-click on Back or Forward (bug-797): the nearest page that way in tab `tab`'s history (the tab in
    /// front by default) opens in a new tab that comes to the front, where new tabs go, opened from
    /// `tab`; `tab` stays on its page, as in Arc. Logs "history new tab: <direction> <address>".
    func openHistoryInNewTab(_ direction: BackForwardMenu.Direction, from tab: UUID? = nil) {
        guard let id = tab ?? browsers.visibleTabID, let b = browsers.runtime(for: id)?.browser else { return }
        b.sendDevToolsMethod("Page.getNavigationHistory", params: "{}") { [weak self] result, _ in
            MainActor.assumeIsolated {
                guard let self, let result, let page = BackForwardMenu.newTabPage(history: result, direction: direction) else { return }
                self.openHistoryPage(page, direction, from: id)
            }
        }
    }

    /// A page of tab `id`'s history in a new tab that comes to the front, where new tabs go, opened from
    /// `id`, which stays on its page: ⌘-click on Back or Forward (bug-797) or on a row of their menu.
    private func openHistoryPage(_ page: BackForwardMenu.Row, _ direction: BackForwardMenu.Direction, from id: UUID) {
        store.createTab(url: page.url, title: page.title, in: store.spaceID(ofItem: id), select: true, window: windowID, referrer: id)
        PestoLog.note("history new tab: \(direction == .back ? "back" : "forward") \(page.url)")
    }

    /// Right-click or hold Back or Forward (bug-416): the pages that way in tab `tab`'s history (a
    /// split pane's, or the tab in front), in Arc's menu under the button; a row goes straight to
    /// its page, or with ⌘ held opens it in a new tab in front, as ⌘-click on the button does (bug-797).
    /// Chromium's history comes over DevTools, so the main thread never waits for it.
    func showBackForwardMenu(tab: UUID?, direction: BackForwardMenu.Direction, anchor: NSView) {
        // The sidebar's ← → while its address field shows a Peek: the Peek's history (bug-648).
        let peek = tab == nil ? sidebarPeek?.browser : nil
        guard let id = tab ?? browsers.visibleTabID, let b = peek ?? browsers.runtime(for: id)?.browser else { return }
        let forPeek = peek != nil
        ArcTooltipController.shared.dismiss()
        b.sendDevToolsMethod("Page.getNavigationHistory", params: "{}") { [weak self, weak anchor] result, _ in
            MainActor.assumeIsolated {
                guard let self, let anchor, let parent = anchor.window, let result else { return }
                let rows = BackForwardMenu.rows(history: result, direction: direction)
                PestoLog.note("back-forward menu: \(direction == .back ? "back" : "forward"), \(rows.count) rows")
                guard !rows.isEmpty else { return }
                let favicons = self.app.favicons
                let items = rows.map { row in
                    let key = FaviconKey.sectionKey(for: row.url)
                    return BackForwardMenuItem(title: row.title, icon: favicons.image(forKey: key), flip: favicons.glyphIsDark(forKey: key) == true)
                }
                let menu = BackForwardMenuView(items: items, colors: self.backForwardMenuColors()) { [weak self, weak b] index in
                    guard let self else { return }
                    self.backForwardMenu.close()
                    guard let index, let b = forPeek ? b : self.browsers.runtime(for: id)?.browser else { return }
                    if tab != nil, self.selectedTabID != id { self.store.selectTab(id, window: self.windowID) }
                    b.sendDevToolsMethod("Page.navigateToHistoryEntry", params: "{\"entryId\":\(rows[index].entryID)}") { _, error in
                        if let error { PestoLog.note("back-forward menu: \(error)") }
                    }
                }
                menu.onNewTab = { [weak self] index in
                    guard let self else { return }
                    self.backForwardMenu.close()
                    guard let page = BackForwardMenu.newTabPage(history: result, entryID: rows[index].entryID) else { return }
                    self.openHistoryPage(page, direction, from: id)
                }
                let rect = parent.convertToScreen(anchor.convert(anchor.bounds, to: nil))
                let screen = parent.screen?.visibleFrame ?? rect.insetBy(dx: -1000, dy: -1000)
                let place = BackForwardMenu.Layout.placement(button: rect, screen: screen, rows: items.count)
                menu.arrowX = place.tailX
                self.backForwardMenu.present(menu, frame: place.frame, from: anchor, systemShadow: false)
            }
        }
    }

    /// Dia's list colours for the Mac's appearance.
    func backForwardMenuColors() -> SidebarCreationMenuColors { SidebarCreationMenuColors(isDark: SystemAppearance.shared.isDark) }

    /// The tab whose page `event` landed on: a Chromium page in its own host window, or the pane
    /// under the point for a page in this window (an embedded Chromium page, whose view lives in
    /// the pane card and not its host window, or an Easel or WebKit page). A swipe goes to the
    /// page under the pointer, which in Split View needn't be the focused pane. nil anywhere else
    /// (the sidebar, a panel).
    func pageTab(under event: NSEvent) -> UUID? {
        guard let target = event.window else { return nil }
        return browsers.visibleTabIDs.first { id in
            guard let browser = browsers.runtime(for: id)?.browser else { return false }
            if let host = browser.hostWindow, host === target { return true }
            let embedded = browser.hostWindow.flatMap { EmbeddedPages.isHost($0) ? EmbeddedPages.pageViews(of: $0)?.last : nil }
            let view = embedded ?? browser.containerView
            return view.window === target && view.bounds.contains(view.convert(event.locationInWindow, from: nil))
        }
    }

    /// A two-finger swipe back over tab `id`'s page, which has nothing behind it, so Chromium's
    /// swipe asks Pesto (ChromiumHistorySwipe, bug-370): what Back does there, a link's tab
    /// closing to the tab it came from. nil when the swipe shouldn't start.
    func swipeBackClose(_ id: UUID) -> (() -> Void)? {
        guard case .close(let referrer) = store.backStep(id, canGoBack: false, swipe: true) else { return nil }
        return { [weak self] in
            guard let self else { return }
            store.closeToReferrer(id, referrer: referrer, window: windowID)
        }
    }

    /// Whether Back does anything on tab `id` showing `browser` (Arc: canNavigateBack).
    func canNavigateBack(_ id: UUID?, _ browser: PestoBrowser?) -> Bool {
        guard let id, let browser else { return false }
        return store.backStep(id, canGoBack: browser.canGoBack) != .none
    }

    /// Today tabs are archived. Pinned tabs and favorites stay; they unload
    /// and return to their pinned page (Arc's close-on-pinned behaviour). A Favorite is only deselected, unless
    /// `fromItsMenu` (its right-click menu's Close Tab) or its page is making sound, as in Arc (bug-740, bug-803).
    ///
    /// `asking` (the user's ⌘W, the row's ✕, a menu's Close Tab): a page that wants to keep the user is asked
    /// first, Chrome's "Leave site?", as in Arc (measured 30 Nov 2026, Arc 1.174): the tab stays until Leave, and
    /// Cancel keeps it and shows it (bug-944). Its beforeunload, pagehide and unload run either way, so a site that
    /// writes its sign-in back as it goes stays signed in (bug-705). A page with nothing to ask closes at once.
    ///
    /// `commandW` (the user's ⌘W, or on cards Archive Tab in a Today tab's menu, which shows ⌘W's key): on Open folders on
    /// cards a Today tab takes the groups whose last tab it was, as in Dia (SidebarStore.archiveTabClosedWithCommandW).
    ///
    /// `audibleWhenAsked`: whether the tab's pages made sound at the ⌘W, for the close that follows the question. Asking
    /// runs the page's unload, which stops its sound, so a Favorite playing sound read as silent afterwards and was only
    /// deselected, its video still playing (bug-803, from b0d2b4b03 in 0.1.60).
    func closeTab(_ id: UUID, fromItsMenu: Bool = false, asking: Bool = false, commandW: Bool = false,
                  audibleWhenAsked: Bool? = nil) {
        guard let item = store.item(id), item.isTab else { return }
        if asking {
            let audible = isAudible(id)
            if askPagesBeforeClosing(pagesClosing(id, fromItsMenu: fromItsMenu), then: { window in
                window.closeTab(id, fromItsMenu: fromItsMenu, commandW: commandW, audibleWhenAsked: audible)
            }) { return }
        }
        if store.isPinned(id) {
            let panes = store.paneTabIDs(for: id)
            let wasSelected = selectedTabID.map(panes.contains) ?? false
            let audible = audibleWhenAsked ?? isAudible(id)
            let away = panes.filter { p in store.item(p)?.tab.map { !$0.savedURL.isEmpty && $0.url != $0.savedURL } ?? false }
            // A silent Favorite is only deselected: its page keeps running, and a click on it shows it as it was (bug-740).
            // Away from its pinned page, it goes back there in the background and stays loaded (bug-804).
            // One playing sound unloads like a pinned tab, so a video in it stops (bug-803).
            switch CloseSuccessor.pinnedClose(isFavorite: store.isFavorite(id), fromItsMenu: fromItsMenu,
                                              audible: audible, awayFromPinnedPage: !away.isEmpty) {
            case .deselectKeepingPage:
                store.favoritesClosedWithCmdW.formUnion(panes)
                if wasSelected { store.selectTab(store.closeSuccessor(ofDeselectedFavorite: id, window: windowID), window: windowID) }
                PestoLog.note("close tab: favorite deselected, its page kept")
                return
            case .deselectGoingHome:
                store.favoritesClosedWithCmdW.formUnion(panes)
                if wasSelected { store.selectTab(store.closeSuccessor(ofDeselectedFavorite: id, window: windowID), window: windowID) }
                for p in away { resetPinnedTab(p) }
                PestoLog.note("close tab: favorite deselected, back to its pinned page")
                return
            case .unloadToPinnedPage:
                break
            }
            if audible, store.isFavorite(id) { PestoLog.note("close tab: favorite playing sound unloaded") }
            // A pinned split closes as one: every pane unloads and goes back to its page.
            for p in store.closePinnedTab(id, wasOpen: wasSelected) {
                for w in app.mainWindows { w.browsers.unload(p); w.dropPeeks(from: p) }
                // Back on its pinned page, it loads from the server when clicked again, as in Arc (bug-1476).
                if let home = store.item(p)?.tab?.url, PageHistoryStore.shared.load(p)?.goesWithPinnedClose(home: home) == true {
                    PageHistoryStore.shared.forget(p)
                    PestoLog.note("close tab: pinned page's history dropped, it loads fresh when opened")
                }
            }
            // Arc goes back to the tab shown before this one if its page is still loaded, and
            // otherwise shows nothing (CloseSuccessor). The panes were just unloaded, so they
            // don't count.
            if wasSelected { store.selectTab(store.closeSuccessor(ofPinned: id, window: windowID), window: windowID) }
        } else if commandW {
            store.archiveTabClosedWithCommandW(id)
        } else {
            store.archiveTab(id, reason: .manual)
        }
    }

    /// The tabs whose pages `closeTab(id)` would close: a Today tab's, or a pinned tab's panes when it unloads
    /// (a Favorite ⌘W only deselects keeps its page). Only pages that are loaded.
    /// Whether tab `id`'s page, or a pane of its split when it is pinned, makes sound now (its speaker, bug-962's hold included).
    private func isAudible(_ id: UUID) -> Bool {
        let panes = store.isPinned(id) ? store.paneTabIDs(for: id) : [id]
        return panes.contains { app.runtime(for: $0)?.isAudible == true }
    }

    private func pagesClosing(_ id: UUID, fromItsMenu: Bool) -> [UUID] {
        let pinned = store.isPinned(id)
        let panes = pinned ? store.paneTabIDs(for: id) : [id]
        let audible = isAudible(id)
        let away = panes.contains { p in store.item(p)?.tab.map { !$0.savedURL.isEmpty && $0.url != $0.savedURL } ?? false }
        let unloads = pinned && CloseSuccessor.pinnedClose(isFavorite: store.isFavorite(id), fromItsMenu: fromItsMenu,
                                                           audible: audible, awayFromPinnedPage: away) == .unloadToPinnedPage
        return TabCloseQuestion.pages(tab: id, pinned: pinned, unloads: unloads, panes: panes, loaded: { self.app.runtime(for: $0) != nil })
    }

    /// A group's ✕ or Close/Delete on cards: every loaded page in it is asked first, as for ⌘W (bug-944), then the group
    /// and its tabs go (SidebarStore.deleteFolder). Cancel on one keeps the group and all its tabs.
    func closeGroupAsking(_ id: UUID, closing: Bool) {
        let pages = store.tabs(under: id).map(\.id).filter { app.runtime(for: $0) != nil }
        if askPagesBeforeClosing(pages, then: { $0.store.deleteFolder(id, closing: closing) }) { return }
        store.deleteFolder(id, closing: closing)
    }

    func clearToday(_ spaceID: UUID? = nil, fromSidebar: Bool = false) {
        let sid = spaceID ?? focusedSpaceID
        let tabs = store.todayClearing(sid, playing: sidebarUI.audibleTabIDs, windowID: windowID)
        guard !tabs.isEmpty else { return }
        // The last press can now close the page on screen. Give it the same "Leave site?"
        // protection as the tab's own close button, without changing bulk Clear.
        // On a Spaces card that space's own tab, the one it shows, though another space is in front (bug-1612).
        if tabs.count == 1, let last = tabs.first, last == store.selectedTabID(in: sid, window: windowID),
           askPagesBeforeClosing([last], then: { window in
               guard window.store.todayClearing(sid, playing: window.sidebarUI.audibleTabIDs, windowID: window.windowID) == [last] else { return }
               window.store.clearToday(sid, playing: window.sidebarUI.audibleTabIDs, windowID: window.windowID)
               if fromSidebar { window.focusChromeAfterSidebarClear() }
           }) { return }
        store.clearToday(sid, playing: sidebarUI.audibleTabIDs, windowID: windowID)
        if fromSidebar { focusChromeAfterSidebarClear() }
    }

    /// The click was on browser UI, so the page must not get the next ⌘Z just because
    /// Clear left it visible. A normal click back in the page gives it its keys again.
    private func focusChromeAfterSidebarClear() {
        guard let window else { return }
        // Clear can reveal a different page (such as the last-used pinned tab). Lay
        // that page out now without giving it focus, before the store observer does it.
        if selectedTabID != browsers.visibleTabID { refresh(focusPageOnSelectionChange: false) }
        embedFocusTab = nil
        // The floating sidebar need not take key, and the renderer can be in a child window.
        if window.isVisible, NSApp.isActive, !window.isKeyWindow { window.makeKey() }
        window.makeFirstResponder(nil)
    }

    /// The row's ✕ on a tab it archives (bug-944): its page is asked first, as for ⌘W.
    func archiveTabAsking(_ id: UUID) {
        let pages = app.runtime(for: id) == nil ? [] : [id]
        if askPagesBeforeClosing(pages, then: { $0.store.archiveTab(id, reason: .manual) }) { return }
        store.archiveTab(id, reason: .manual)
    }

    /// Asks `pages` one after another whether they may go (BrowserManager.askBeforeClosing, bug-944); `close` runs once
    /// every one has let its page go. Cancel on one stops there: its tab stays and is shown. False when there was no
    /// page to ask: the caller closes at once. True also when the first page is already being asked (a second ⌘W
    /// before "Leave site?" is up): the first question's answer closes it.
    @discardableResult
    private func askPagesBeforeClosing(_ pages: [UUID], then close: @escaping (MainWindowController) -> Void) -> Bool {
        guard let page = pages.first else { return false }
        let rest = Array(pages.dropFirst())
        guard let manager = app.mainWindows.first(where: { $0.browsers.runtime(for: page) != nil })?.browsers else {
            return askPagesBeforeClosing(rest, then: close)
        }
        let browser = manager.runtime(for: page)?.browser
        let start = manager.askBeforeClosing(page) { [weak self, weak app, weak manager, weak browser] outcome in
            // The requesting window can close or hand the page to another window while the sheet is up.
            var target = self
            if let owner = app?.mainWindows.first(where: { $0.browsers === browser?.delegate }),
               owner.browsers !== manager || target?.isTornDown != false {
                target = owner
            }
            guard let target, !target.isTornDown else { return }
            switch outcome {
            case .stayed:
                PestoLog.note("close tab: the page asked, Cancel keeps the tab")
                target.store.closeCanceled(page)
                if target.store.item(page) != nil { target.store.selectTab(page, window: target.windowID) }
            case .closed, .forced:
                if !target.askPagesBeforeClosing(rest, then: close) { close(target) }
            }
        }
        switch start {
        case .asking: return true
        case .alreadyAsking: return true
        case .noPage: return askPagesBeforeClosing(rest, then: close)
        }
    }

    /// The space's open tabs, the latest first, a split as one card (bug-554). A pinned tab that was
    /// closed (unloaded) isn't open: ⌃Tab doesn't list it, nor a pinned split none of whose panes is open,
    /// nor a Favorite closed with ⌘W whose page kept running (bug-784, as in Arc).
    func openRecentCards(limit: Int, allSpaces: Bool = false) -> [RecentTabOrder.Card] {
        let recent = allSpaces ? store.recentCardsInAllSpaces(limit: .max, window: windowID)
            : store.recentCards(in: focusedSpaceID, limit: .max, window: windowID)
        return Array(recent.filter { card in
            card.panes.contains {
                RecentTabOrder.listsPane(selected: $0 == selectedTabID, pinned: store.isPinned($0), loaded: app.runtime(for: $0) != nil,
                                         closedWithCmdW: store.favoritesClosedWithCmdW.contains($0))
            }
        }.prefix(limit))
    }

    /// Unload Tab (TabUnload; Pesto's own, Zen's, asked for, 5 Dec 2026): the tab's page closes now, in every window
    /// that holds it, as a pinned tab's ⌘W closes it, but the tab stays on its page: opened again, it loads that page with
    /// its back and forward list (PageHistory). A split's panes go together. The open tab first hands over to the newest
    /// tab shown before that is still loaded, else to none. A page that asks before it closes isn't asked (Zen doesn't).
    func unloadTab(_ id: UUID) {
        guard store.item(id)?.isTab == true else { return }
        let panes = store.paneTabIDs(for: id)
        let holders = app.mainWindows.filter { w in panes.contains { w.browsers.runtime(for: $0) != nil } }
        guard !holders.isEmpty else { return }
        let wasSelected = selectedTabID.map(panes.contains) ?? false
        if wasSelected { store.selectTab(store.unloadSuccessor(of: id, window: windowID), window: windowID) }
        for p in panes {
            for w in holders { w.browsers.unload(p); w.dropPeeks(from: p) }
        }
        PestoLog.note("unload tab: \(panes.count) page\(panes.count == 1 ? "" : "s") closed\(wasSelected ? ", the open tab handed over" : "")")
    }

    func resetPinnedTab(_ id: UUID) {
        guard let home = store.resetPinnedTab(id) else { return }
        app.runtime(for: id)?.browser.loadURL(home)
    }

    /// Arc's ⌘-click on the favicon of a pinned tab away from its page ("Separate From Pinned
    /// Tab", bug-139): the page moves to a new Today tab at the top, the pinned tab goes back
    /// to its page and stays open.
    /// Open Tab in Little Window (bug-2161): the tab's page in a Little Window, in the tab's space, profile and
    /// container; the tab stays. An incognito tab's opens in a normal one, as Arc's ⌥⌘-click does: no Little
    /// Window is incognito, so it takes nothing from the incognito space.
    func openTabInLittleWindow(_ id: UUID) {
        guard let url = store.item(id)?.tab?.url, !url.isEmpty else { return }
        PestoLog.note("open tab in little window")
        if isIncognito {
            app.openLittleWindow(url: url)
            return
        }
        app.openLittleWindow(url: url, space: store.spaceID(ofItem: id, window: windowID), fromTab: id)
    }

    func separatePinnedTab(_ id: UUID) {
        guard let t = store.item(id)?.tab, store.isPinned(id), t.url != t.savedURL else { return }
        _ = store.createTab(url: t.url, title: t.savedTitle, in: store.spaceID(ofItem: id), select: false, index: 0)
        resetPinnedTab(id)
        store.selectTab(id, window: windowID)
    }

    /// Arc's ⌘-click on a Favorite (bug-801, Arc 1.174.2 measured 25 Nov 2026): its page moves to a new Today
    /// tab at the top, in the background and saved read, never visited; the Favorite stays open, back on its
    /// pinned page if it was away, on it or not. Arc moves the live page; here the new tab loads it, and a
    /// Favorite at home keeps its own.
    func separateFavorite(_ id: UUID) {
        guard let t = store.item(id)?.tab, store.isFavorite(id) else { return }
        let page = store.createTab(url: t.url, title: t.savedTitle, in: store.spaceID(ofItem: id), select: false, index: 0)
        store.markDuplicateRead(page.id)
        if t.url != t.savedURL { resetPinnedTab(id) }
        store.selectTab(id, window: windowID)
        PestoLog.note("favorite separated: page to a new Today tab at the top, favorite \(t.url != t.savedURL ? "back on its pinned page" : "kept")")
    }

    /// Edit Pinned URL… (bug-54): Arc's dialog with the pinned URL. A page showing the old
    /// pinned URL loads the new one; one navigated away stays where it is.
    func editPinnedURL(_ id: UUID) {
        guard let window, let tab = store.item(id)?.tab, store.isPinned(id), tab.liveItemURL == nil else { return }
        DialogPanel.present(over: window) { [weak self] close in
            EditPinnedURLDialog(url: tab.savedURL, onSave: { url in
                close()
                guard let self, let before = self.store.item(id)?.tab, self.store.setPinnedURL(id, to: url),
                      before.url == before.savedURL, before.url != url else { return }
                self.app.runtime(for: id)?.browser.loadURL(url)
            }, onCancel: close)
        }
    }

    func cycleTab(_ delta: Int) {
        let tabs = store.shortcutTabs(in: focusedSpaceID, window: windowID)
        guard !tabs.isEmpty else { return }
        let index = selectedTabID.flatMap(tabs.firstIndex(of:)) ?? (delta > 0 ? -1 : 0)
        store.selectTab(tabs[(index + delta + tabs.count) % tabs.count], window: windowID)
    }

    /// View ▸ Zoom In / Zoom Out (⌘+ ⌘−): Chrome's next step, and Arc's toast names it ("125%", bug-856).
    func zoom(in zoomIn: Bool) {
        guard let label = currentBrowser?.zoomStep(in: zoomIn) else { return }
        showToast(.init(label, .zoom))
    }

    /// View ▸ Zoom to Actual Size (⌘0), with Arc's "100%" toast (bug-856).
    func resetPageZoom() {
        guard let label = currentBrowser?.resetZoomShowing() else { return }
        showToast(.init(label, .zoom))
    }

    /// The capture menu's choice, once the overlay is down.
    func captureFinished(_ action: CaptureOverlay.Action?, _ png: Data?, in peek: LittleWindowController? = nil) {
        captureOverlay = nil
        if let peek {
            if peek.canCapturePage, action != nil || NSApp.isActive { peek.focusPage() }
        } else if action != nil || NSApp.isActive, window?.isVisible == true {
            window?.makeKey()
            currentBrowser?.setFocused(true)
        }
        switch action {
        case .copy?:
            guard let png else { return }
            PageCommands.copyCapture(png)
            if let peek { peek.showToast(.screenshotCopied) } else { showToast(.screenshotCopied) }
        case .save?:
            if let png { saveCapture(png, over: peek?.window) }
        case .message?:
            if let png { sendCaptureViaMessages(png, in: peek) }
        case .retake?:
            capturePage(in: peek)
        case .edit?, nil:
            // Edit stays in the capture (its editor); it never ends the mode.
            break
        }
    }

    /// Arc's "Send via iMessage…": Messages' compose sheet with the capture attached.
    private func sendCaptureViaMessages(_ png: Data, in peek: LittleWindowController? = nil) {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("Pesto Captures", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let url = dir.appendingPathComponent(PageCommands.captureFileName())
        guard (try? png.write(to: url)) != nil, let service = NSSharingService(named: .composeMessage),
              service.canPerform(withItems: [url]) else {
            showCaptureToast(.failed("Messages Isn’t Available", "message.fill"), in: peek)
            return
        }
        service.perform(withItems: [url])
    }

    // MARK: Arc parity

    /// Arc's Window ▸ Stay On Top: the window floats over other apps' windows.
    var staysOnTop: Bool { window?.level == .floating }
    func toggleStayOnTop() { window?.level = staysOnTop ? .normal : .floating }

    /// Arc's Reveal Tab in Sidebar / Reveal Current Tab (⌃Space): the sidebar comes out with the
    /// open tab's folders and pinned section open, and scrolls to it. A hidden sidebar slides out over the
    /// page as at the window's edge, without docking, holds about 3 s with the pointer elsewhere, and a
    /// second ⌃Space slides it back, as in Arc 1.175 (bug-1094; it used to dock, and the page reflowed).
    func revealSelectedTab() {
        guard let id = selectedTabID else { return }
        if !sidebarVisible, let floating = floatingSidebar, floating.isShown,
           FloatingSidebarKeepOut.revealPressSlidesBack(revealOut: floatingOpenedByKey) {
            floating.hide(animated: true)
            return
        }
        store.revealInSidebar(store.splitContaining(id)?.id ?? id, window: windowID)
        if !sidebarVisible {
            if let floating = floatingSidebar {
                slideFloatingSidebarOutByKey(floating, why: "Reveal Current Tab")
            } else {
                toggleSidebar()
            }
        }
        let ui = sidebarUI, space = focusedSpaceID
        DispatchQueue.main.async { SpaceListView.jumpToSelected(for: ui, space: space) }
    }

    /// A key slides the floating sidebar out (⌃Space, or ⌘S over a full-screen page): it holds about 3 s with the
    /// pointer elsewhere, then the pointer decides; Esc or a click outside it sends it back (bug-1094, bug-1171).
    func slideFloatingSidebarOutByKey(_ floating: FloatingSidebarController, why: String) {
        let at = Date()
        floatingRevealedAt = at
        floatingOpenedByKey = true
        floating.show(why: why)
        // When the hold runs out, the pointer decides, still or not (bug-1094).
        DispatchQueue.main.asyncAfter(deadline: .now() + FloatingSidebarKeepOut.revealHold + 0.05) { [weak self, weak floating] in
            guard self?.floatingRevealedAt == at else { return }
            floating?.lookAtPointer()
        }
    }

    /// Arc's Switch to Split View 1–4 (⌃⇧1…4): the n-th pane of the open split.
    func selectSplitPane(_ n: Int) {
        guard let current = selectedTabID else { return }
        let panes = store.paneTabIDs(for: current)
        guard panes.count > 1, n >= 1, n <= panes.count else { return }
        store.selectTab(panes[n - 1], window: windowID)
    }

    /// Chrome's extensions page, as the Site Control Center's Manage Extensions… opens it.
    func openExtensionsPage() { openTab("chrome://extensions") }

    /// Arc's Tabs ▸ Reset all tabs in this Space: every pinned tab away from its page goes back.
    func resetAllPinnedTabs() {
        guard !isStandalone else { return }
        for t in pinnedTabsAway { resetPinnedTab(t.id) }
    }

    /// The focused space's pinned tabs away from their saved page, folders included, Favorites not:
    /// what Reset all tabs in this Space takes back.
    private var pinnedTabsAway: [SidebarItem] {
        store.tabs(under: store.focusedSpace(window: windowID).pinnedContainerID).filter { t in
            t.tab.map { $0.url != $0.savedURL } == true
        }
    }

    /// What the Tabs menu's rows can act on in this window's focused space (PestoCore TabsMenu, bug-622).
    func tabsMenuFacts(littleWindowInFront: Bool) -> TabsMenu.Facts {
        let selection: TabsMenu.Facts.Selection = switch selectedTabID.flatMap({ store.rootContainer(of: $0) }) {
        case .favorites: .favorite
        case .pinned: .pinned
        case .today: .today
        case nil: .none
        }
        // Counted only as far as the rules look (one tab, another tab) and stopped at the first
        // clearable Today row: AppKit checks every row on each menu check, at any sidebar size.
        let count = store.visibleTabCount(in: focusedSpaceID, upTo: 2, window: windowID, including: selectedTabID)
        return TabsMenu.Facts(selection: selection, tabs: count,
                              clearableToday: store.todayHasClearable(playing: sidebarUI.audibleTabIDs, windowID: windowID),
                              resettablePinned: !pinnedTabsAway.isEmpty,
                              window: isBlank ? .blank : isIncognito ? .incognito : .normal,
                              littleWindowInFront: littleWindowInFront, makingSpace: false,
                              cards: store.settings.folderCards)
    }

    /// Arc's Edit ▸ Copy URL as Quote, Save Page As and the page captures, on the open tab (PageCommands).
    func copyURLAsQuote() { PageCommands.copyURLAsQuote(self) }
    func savePageAs() { PageCommands.savePageAs(self) }
    func installPageAsApp() { PageCommands.installApp(self) }

    func captureFullPage() {
        captureOverlay?.close()
        PageCommands.captureFullPage(self)
    }

    func capturePortrait() {
        captureOverlay?.close()
        PageCommands.capturePortrait(self)
    }

    /// The toast's Save: Arc's "Save Capture Image" panel, in Downloads.
    private func saveCapture(_ png: Data, over sourceWindow: NSWindow? = nil) {
        guard let window = sourceWindow ?? window else { return }
        PageCommands.saveCapture(png, over: window, host: self)
    }

    // MARK: Tab switcher

    /// ⌃Tab / ⌃⇧Tab: Arc's switcher over recent tabs, every space's as in Arc 1.177 (`allSpaces`, bug-1526), or the
    /// space's own with "⌃Tab stays in the current Space". ⌃⌥Tab (bug-467, not in Arc): every space's, each card naming
    /// its space (`labelsSpaces`); Arc's ⌃Tab cards show the page alone.
    func cycleRecentTabs(_ delta: Int, event: NSEvent?, allSpaces: Bool = false, labelsSpaces: Bool? = nil) {
        let theme = focusedSpace.theme
        let dark = NSApp.effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
        if !tabSwitcher.isOpen {
            tabSwitcher.isDark = dark
            tabSwitcher.highlight = theme.switcherHighlight(dark: dark)
            tabSwitcher.palette = theme.palette
        }
        tabSwitcher.cycle(delta, current: selectedTabID, event: event) {
            tabSwitcherItems(allSpaces: allSpaces, labelsSpaces: labelsSpaces ?? allSpaces)
        }
        // The pages on screen are the freshest thumbnails there are: retake them for their card
        // (every pane of a split on screen).
        guard tabSwitcher.isOpen else { return }
        for current in browsers.visibleTabIDs {
            browsers.captureSnapshot(current) { [weak self] in
                guard let self else { return }
                self.tabSwitcher.updateSnapshot(current, self.browsers.runtime(for: current)?.snapshot)
            }
        }
    }

    func tabSwitcherItems(allSpaces: Bool, labelsSpaces: Bool? = nil) -> [TabSwitcher.Item] {
        openRecentCards(limit: TabSwitcherMetrics.maxItems, allSpaces: allSpaces).compactMap { card in
            let id = card.opens
            guard let it = store.item(id), let tab = it.tab else { return nil }
            let space = (labelsSpaces ?? allSpaces) ? store.spaceID(ofItem: id, window: windowID).flatMap(store.space) : nil
            var item = TabSwitcher.Item(id: id, title: it.displayTitle, iconKey: tab.iconKey, snapshot: browsers.runtime(for: id)?.snapshot,
                                        space: space.map { TabSwitcher.SpaceLabel(title: $0.title, icon: SpaceMenuIcon.image(for: $0)) })
            if card.isSplit {
                let factors = SplitPaneLayout.normalizedFactors(ids: card.panes, stored: store.item(card.id)?.split?.widthFactors ?? [:])
                item.panes = card.panes.compactMap { pid in
                    guard let p = store.item(pid), let t = p.tab else { return nil }
                    return TabSwitcher.Pane(id: pid, title: p.displayTitle, iconKey: t.iconKey, snapshot: browsers.runtime(for: pid)?.snapshot,
                                            width: factors[pid] ?? 1 / CGFloat(card.panes.count))
                }
            }
            return item
        }
    }

    /// Centred on the whole window, like Arc (sidebar included).
    func showTabSwitcherPanel() {
        guard let window else { return }
        let size = TabSwitcherMetrics.windowSize(count: tabSwitcher.items.count)
        let wf = window.frame
        tabSwitcherPanel.setFrame(NSRect(x: (wf.midX - size.width / 2).rounded(.down), y: (wf.midY - size.height / 2).rounded(.down),
                                         width: size.width, height: size.height), display: true)
        if tabSwitcherPanel.parent !== window { window.addChildWindow(tabSwitcherPanel, ordered: .above) }
        tabSwitcherPanel.orderFront(nil)
    }

    func hideTabSwitcherPanel() {
        if tabSwitcherPanel.parent != nil { window?.removeChildWindow(tabSwitcherPanel) }
        tabSwitcherPanel.orderOut(nil)
    }
}
