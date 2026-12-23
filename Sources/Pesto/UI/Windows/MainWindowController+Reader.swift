import AppKit

/// Reader on the Mac (bug-1202): View ▸ Show Reader (⌥⌘R), the command bar's and the URL field's button show the tab's
/// article over its page (ReaderOverlayView); the same again, the reader's ✕ or Escape go back to the page.
extension MainWindowController {
    /// Whether the selected tab shows Reader: View ▸ Show Reader or Hide Reader.
    var readerShown: Bool { selectedTabID.flatMap { browsers.runtime(for: $0)?.reader } != nil }

    /// Reader over `id`'s page (the selected tab's for nil), or the page again if Reader shows.
    func toggleReader(_ id: UUID? = nil) {
        guard let id = id ?? selectedTabID, let rt = browsers.runtime(for: id) else { return NSSound.beep() }
        if rt.reader != nil { return closeReader(id) }
        browsers.readArticle(id) { [weak self] article in
            guard let self, let rt = self.browsers.runtime(for: id), rt.reader == nil else { return }
            guard let article else {
                PestoLog.note("reader: no article on the page")
                if id == self.selectedTabID { self.showToast(.hint("No article to read on this page", "doc.plaintext")) }
                return
            }
            self.openReader(article, in: id)
        }
    }

    private func openReader(_ article: ReaderArticle, in id: UUID) {
        guard let rt = browsers.runtime(for: id) else { return }
        let reader = ReaderOverlayView(tabID: id, article: article, settings: store.settings.reader)
        reader.onClose = { [weak self] in self?.closeReader(id) }
        reader.onLink = { [weak self] url, newTab in self?.followReaderLink(url, newTab: newTab, from: id) }
        reader.onSettings = { [weak self] settings in self?.changeReaderSettings(settings) }
        rt.reader = reader
        PestoLog.note("reader open: \(article.text.count) characters, \(article.html.components(separatedBy: "<p").count - 1) paragraphs")
        browserManagerDidUpdate(id)
        if id == selectedTabID { reader.focus() }
    }

    func closeReader(_ id: UUID) {
        guard let rt = browsers.runtime(for: id), let reader = rt.reader as? ReaderOverlayView else { return }
        let hadKeys = reader.hasKeys
        rt.reader = nil
        PestoLog.note("reader closed")
        browserManagerDidUpdate(id)
        // The keys go back to the page it covered.
        if hadKeys, id == selectedTabID {
            if let window, let view = rt.pageViews.last, view.window === window, let render = EmbeddedPages.renderView(in: view) {
                window.makeFirstResponder(render)
            }
            rt.browser.setFocused(true)
        }
    }

    /// A link in the article: it opens in the tab, which leaves Reader (the page changes), or with ⌘ in a new tab behind.
    private func followReaderLink(_ url: URL, newTab: Bool, from id: UUID) {
        if newTab {
            _ = store.createTab(url: url.absoluteString, select: false, window: windowID)
            PestoLog.note("reader link: new tab behind")
            return
        }
        closeReader(id)
        browsers.runtime(for: id)?.browser.loadURL(url.absoluteString)
    }

    /// The Aa menu: saved for the whole app, and every reader open takes it.
    func changeReaderSettings(_ settings: ReaderSettings) {
        if store.settings.reader != settings { store.settings.reader = settings }
        ReaderOverlayView.applyEverywhere(settings)
        PestoLog.note("reader settings: \(settings.font.rawValue) \(Int(settings.shownSize)) \(settings.width.rawValue) \(settings.theme.rawValue)")
    }

    /// Each tab's Reader goes to the card showing that tab, for the pages this window holds: a page on screen in
    /// another window keeps its Reader there.
    func syncReaders() {
        var readers: [UUID: NSView] = [:]
        for (id, rt) in browsers.runtimes {
            guard let reader = rt.crashPage ?? rt.reader, rt.pageWindow == nil || rt.pageWindow === window else { continue }
            readers[id] = reader
        }
        if readers.count != shell.readers.count || readers.contains(where: { shell.readers[$0.key] !== $0.value }) {
            shell.readers = readers
        }
    }

    // MARK: For tests

}
