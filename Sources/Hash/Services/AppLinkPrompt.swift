import AppKit
import HashEngine

/// Chrome's external protocol dialog for a page in either engine: a link, target=_blank link or
/// window.open to another app's address (AppLinks) opens no tab. "Open Spotify?" comes up over
/// the page that asked, and macOS opens the app, as in Arc (bug-207: Spotify's "Open in
/// Desktop app" left a blank spotify: tab). A Chromium page's same-tab links keep Chrome's own
/// dialog (HashEngine's OnProtocolExecution).
@MainActor
enum AppLinkPrompt {
    /// The app macOS opens `target` with.
    private static func application(toOpen target: URL) -> URL? { NSWorkspace.shared.urlForApplication(toOpen: target) }

    /// Whether `app` is Hash (this copy, or another one macOS would hand the link to): AppLinks.handsBackToHash.
    private static func isHash(_ app: URL) -> Bool {
        AppLinks.handsBackToHash(handlerBundleID: Bundle(url: app)?.bundleIdentifier, handlerPath: app.standardizedFileURL.path,
                                ownBundleID: Bundle.main.bundleIdentifier, ownPath: Bundle.main.bundleURL.standardizedFileURL.path)
    }

    /// Gives `target` to the app macOS has for it.
    private static func handOver(_ target: URL, original: String) {
        #if DEBUG
        // hash.log is exported with diagnostics. Compare the handoff without recording paths or tokens.
        let sent = target.absoluteString
        let change = sent == original ? "unchanged" :
            (sent == original.replacingOccurrences(of: "|", with: "%7C") ? "pipes escaped" : "other changes")
        HashLog.note("app link to macOS: \(change)")
        #endif
        NSWorkspace.shared.open(target)
    }

    /// Chromium's new tabs and windows (HashEngine's OnBeforePopup) and a page's own navigation to
    /// another app (the engine's HandleExternalProtocol) come here first. The page's own redirect
    /// gets Chrome's flood guard, as WebKit pages do: asked once per page load. Slack's
    /// "Launching…" page after a browser sign-in has no button to click, so it was dropped (bug-560).
    static func install() {
        HashEngineRuntime.setAppLinkHandler { browser, url, userGesture in
            MainActor.assumeIsolated {
                handle(url, from: browser, userGesture: userGesture || mayAskWithoutClick(url, from: browser))
            }
        }
    }

    /// An address typed in a command bar and sent with Return (bug-604): another app's opens it here and
    /// needs no tab; the caller loads a page, searches an address no app opens, and drops a refused one.
    static func openTyped(_ url: String) -> AppLinks.Typed {
        // A shared payload is local data. Never submit it to a search provider.
        if url.lowercased().hasPrefix("hash-share:") {
            DispatchQueue.main.async { showLocalShare(url) }
            return .openApp
        }
        let target = SerializedURL.parse(url)
        let app = target.flatMap { application(toOpen: $0) }
        let typed = AppLinks.typed(url, hasApp: app != nil, appIsHash: app.map(isHash) ?? false)
        let scheme = url.prefix { $0 != ":" }.lowercased() + ":"
        switch typed {
        case .load: break
        case .openApp:
            let name = app.map { FileManager.default.displayName(atPath: $0.path).replacingOccurrences(of: ".app", with: "") } ?? "?"
            HashLog.note("command bar opens \(name) for \(scheme)")
            if let target { handOver(target, original: url) }
        case .search: HashLog.note("command bar: no app opens \(scheme)\(app.map(isHash) == true ? " but Hash" : ""), searched")
        case .refuse: HashLog.note("command bar can't open \(scheme) (refused)")
        }
        return typed
    }

    private static func showLocalShare(_ url: String) {
        let window = AppDialog.parentWindow
        if url.utf8.count <= 1_048_576, let folder = FolderShareLink.folder(from: url) {
            let menu = NSMenu()
            menu.addItem(withTitle: folder.title, action: nil, keyEquivalent: "").isEnabled = false
            menu.addItem(.separator())
            addSharedItems(folder.items, to: menu)
            menu.popUp(positioning: nil, at: NSEvent.mouseLocation, in: nil)
        } else if let window {
            AppDialog(title: "This Hash link doesn’t work",
                      message: "Check that you copied the whole link.", picture: .problem).present(over: window) { _ in }
        }
    }

    private static func addSharedItems(_ items: [FolderShareLink.Node], to menu: NSMenu) {
        for item in items {
            switch item {
            case .folder(let title, let children):
                let submenu = NSMenu()
                addSharedItems(children, to: submenu)
                menu.addItem(withTitle: title, action: nil, keyEquivalent: "").submenu = submenu
            case .link(let title, let url):
                guard let host = URL(string: url)?.host else { continue }
                MenuItems.add(menu, "\(title) — \(host)") {
                    guard let app = NSApp.delegate as? AppDelegate else { return }
                    let target = app.useNormalWindow()
                    app.store.createTab(url: url, select: true, window: target.windowID)
                }.toolTip = url
            }
        }
    }

    /// A Chromium page committed in its main frame (a new page or a reload; its tab's or Little
    /// Window's delegate says so): its own redirect may ask once again.
    static func pageLoaded(_ browser: HashBrowser) {
        redirectGuards.object(forKey: browser)?.value.pageLoaded()
    }

    /// Only another app's address or mail spends the page's one go (bug-684); a refused scheme doesn't.
    private static func mayAskWithoutClick(_ url: String, from browser: HashBrowser) -> Bool {
        guard AppLinks.mayGoWithoutClick(url) else { return false }
        return redirectGuard(for: browser).value.mayAsk(userGesture: false)
    }

    /// Each Chromium page's `AppLinks.RedirectGuard`, gone with its page.
    private static let redirectGuards = NSMapTable<HashBrowser, GuardBox>.weakToStrongObjects()
    private final class GuardBox { var value = AppLinks.RedirectGuard() }
    private static func redirectGuard(for browser: HashBrowser) -> GuardBox {
        if let box = redirectGuards.object(forKey: browser) { return box }
        let box = GuardBox()
        redirectGuards.setObject(box, forKey: browser)
        return box
    }

    /// A page Hash loads off screen, which no click reaches: its links open nothing.
    private static func nobodyClicks(_ browser: HashBrowser) -> Bool {
        browser.isEaselCapture
    }

    /// Whether `url` is another app's. Then it is dealt with here (asked about, opened or
    /// refused) and must not load or open a tab. Without a click (`userGesture`) nothing opens.
    @discardableResult
    static func handle(_ url: String, from browser: HashBrowser, userGesture: Bool) -> Bool {
        let kind = AppLinks.kind(of: url)
        if kind == .page { return false }
        if nobodyClicks(browser) {
            return true
        }
        let page = browser.isIncognito ? "(incognito)" : HashLog.host(browser.currentURL)
        let scheme = url.prefix { $0 != ":" }.lowercased() + ":"
        guard kind != .refused, userGesture, let target = SerializedURL.parse(url) else {
            HashLog.note("page \(page) can't open \(scheme) \(kind == .refused ? "(refused)" : "(no click)")")
            return true
        }
        // No app for it: nothing happens, as in Chrome.
        guard let app = application(toOpen: target) else {
            HashLog.note("page \(page) wants \(scheme), no app opens it")
            closeIfBlank(browser, scheme: scheme, appOpens: false)
            return true
        }
        // Hash is the Mac's app for it (made the mail app): macOS would hand it straight back, to a Little Window
        // that hands it over again, without end (bug-821). Nothing opens, as in Chrome.
        if isHash(app) {
            HashLog.note("page \(page) wants \(scheme), Hash is the app for it: not handed back to itself")
            closeIfBlank(browser, scheme: scheme, appOpens: false)
            return true
        }
        let name = FileManager.default.displayName(atPath: app.path).replacingOccurrences(of: ".app", with: "")
        // What the engine knows about the origin that started it, while it asks (bug-785): Chrome's dialog names that
        // origin, and an origin the user always allowed opens the app without asking. An older engine says nothing.
        let context = (HashEngineRuntime.self as AnyObject).responds(to: NSSelectorFromString("appLinkInitiatingOrigin"))
        let origin = context ? HashEngineRuntime.appLinkInitiatingOrigin() : nil
        let rememberable = context && HashEngineRuntime.appLinkOriginIsRememberable()
        if kind == .asksFirst, context, HashEngineRuntime.appLinkAllowedWithoutAsking() {
            HashLog.note("page \(page) opens \(name) for \(scheme): always allowed")
            handOver(target, original: url)
            closeIfBlank(browser, scheme: scheme)
            return true
        }
        if kind == .opens {
            HashLog.note("page \(page) opens \(name) for \(scheme)")
            handOver(target, original: url)
            closeIfBlank(browser, scheme: scheme)
            return true
        }
        // One question at a time: a page asking again while it is up gets nothing.
        guard let window = browser.containerView.window, window.attachedSheet == nil else {
            HashLog.note("page \(page) asks for \(name) again, already asking")
            return true
        }
        let ask = AppLinks.ask(app: name, initiator: origin, rememberable: rememberable, pageHost: URL(string: browser.currentURL)?.host)
        HashLog.note("page \(page) asks to open \(name) for \(scheme)" + (ask.alwaysAllow == nil ? "" : ", always allow offered for \(origin ?? "?")"))
        let alert = AppDialog(title: ask.title, message: ask.message, actions: [DialogAction("Open \(name)"), .cancel],
                              suppressionTitle: ask.alwaysAllow, picture: .image(NSWorkspace.shared.icon(forFile: app.path)))
        alert.present(over: window) { [weak browser] response in
            guard let browser else { return }
            guard response == .alertFirstButtonReturn else {
                return
            }
            // "Always allow": kept in the page's profile as Chrome keeps it, so this origin opens the app from now on.
            if alert.isSuppressed, let origin, browser.responds(to: #selector(HashBrowser.allowAppLink(scheme:fromOrigin:))) {
                browser.allowAppLink(scheme: String(scheme.dropLast()), fromOrigin: origin)
                HashLog.note("page \(page) always allows \(scheme) for its origin")
            }
            handOver(target, original: url)
            closeIfBlank(browser, scheme: scheme)
        }
        return true
    }

    /// A new tab or window that never showed a page and was only sent to the app's address goes, as Chrome
    /// closes it (AppLinks.closesRequester, bug-684), also one whose first web address was sent on to the app before
    /// it showed anything (bug-1221). It closes itself, as a finished sign-in pop-up does, so its tab or Little Window
    /// goes the way window.close() takes it. When nothing opened the address (`appOpens` false), a tab opened on a web
    /// address stays: Slack's "Open <workspace>" sent its new tab to slack:// and, with no Slack app, the tab vanished.
    private static func closeIfBlank(_ browser: HashBrowser, scheme: String, appOpens: Bool = true) {
        func closes(_ opened: Bool) -> Bool {
            AppLinks.closesRequester(currentURL: browser.currentURL, canGoBack: browser.canGoBack, committedLoad: browser.hasCommittedLoad,
                                     navigationStarts: browser.navigationStarts, appOpens: opened)
        }
        guard closes(appOpens) else {
            if !appOpens, closes(true) { HashLog.note("new page stays: nothing opened \(scheme)") }
            return
        }
        HashLog.note("blank page closes: it only took \(scheme) to an app")
        browser.executeJavaScript("window.close()")
    }
}
