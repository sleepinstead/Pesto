import AppKit
import PestoEngine
import ObjectiveC
import QuickLookThumbnailing
import SwiftUI
import UniformTypeIdentifiers
extension MainWindowController {
    /// The update row's news while this window's sidebar (which carries the row) is hidden:
    /// Pesto's toast with the row's action, staying until its ✕ so it isn't missed.
    func showUpdateToast(_ notice: UpdateNotice) {
        guard let window else { return }
        let page = shell.webContainer.convert(shell.webContainer.bounds, to: nil)
        toast.show(notice.toast, action: ShinyToast.Action(title: notice.button) { AppUpdater.shared.pressNotice() },
                   page: page, in: window, theme: focusedSpace.theme, onClose: {})
    }

    /// A Peek's page loads in the tab the Peek came from (⌘-click on Expand, bug-380): the tab
    /// comes to the front with the page, and a pinned one keeps its pinned address (updateTab).
    func loadPeekPage(_ url: String, inTab id: UUID) {
        guard store.item(id) != nil else { return }
        if selectedTabID != id { store.selectTab(id, window: windowID) }
        loadInSelectedTab(url)
        window?.makeKeyAndOrderFront(nil)
    }

    /// Navigate the focused tab (an empty split pane gets its first page here).
    /// Return in an address edited in place (bug-344), for `id`: it loads there or, for another host
    /// from a pinned tab, in a new tab (SidebarAddressEdit.commit). `id` is selected first, so a
    /// split pane's bar loads in its own pane.
    func commitAddress(_ typed: String, in id: UUID) {
        guard let item = store.item(id) else { return }
        switch SidebarAddressEdit.commit(typed: typed, currentURL: item.tab?.url ?? "", pinned: store.isPinned(id),
                                         searchURL: commandBar.engine.searchURL) {
        case .none: break
        case .load(let url):
            if selectedTabID != id { store.selectTab(id, window: windowID) }
            loadInSelectedTab(url)
        case .newTab(let url): store.createTab(url: url, window: windowID)
        }
    }

    func loadInSelectedTab(_ url: String) {
        guard let id = selectedTabID else { return }
        // Typed over an incognito tab, Chrome's Settings or Extensions page opens in a new tab of the
        // normal window (createTab sends it there), as Chrome's omnibox does; the tab keeps its page (bug-412).
        if store.isIncognito(item: id), !IncognitoPages.allows(url) {
            store.createTab(url: url, window: windowID)
            return
        }
        let wasEmpty = store.item(id)?.isEmptyTab == true
        store.updateTab(id, url: url)
        browsers.noteExplicitNavigation(id)
        if let rt = browsers.ensureRuntime(for: id), !wasEmpty { rt.browser.loadURL(url) }
        refresh()
        browsers.show(store.visiblePaneTabIDs(in: focusedSpaceID, window: windowID), focused: id, focus: true)
    }
}
