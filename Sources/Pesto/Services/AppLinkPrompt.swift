import AppKit
import PestoEngine

/// Chrome's external protocol dialog for a page in either engine: a link, target=_blank link or
/// window.open to another app's address (AppLinks) opens no tab. "Open Spotify?" comes up over
/// the page that asked, and macOS opens the app, as in Arc (bug-207: Spotify's "Open in
/// Desktop app" left a blank spotify: tab). A Chromium page's same-tab links keep Chrome's own
/// dialog (PestoEngine's OnProtocolExecution).
@MainActor
enum AppLinkPrompt {
    /// The app macOS opens `target` with. Tests make Pesto that app for a scheme (`debugSchemesOwnedByPesto`).
    private static func application(toOpen target: URL) -> URL? {
        if let scheme = target.scheme?.lowercased(), debugSchemesOwnedByPesto.contains(scheme) { return Bundle.main.bundleURL }
        if let scheme = target.scheme?.lowercased(), debugSchemesOpenedByApp.contains(scheme) { return debugApp }
        return NSWorkspace.shared.urlForApplication(toOpen: target)
    }

    /// Whether `app` is Pesto (this copy, or another one macOS would hand the link to): AppLinks.handsBackToPesto.
    private static func isPesto(_ app: URL) -> Bool {
        AppLinks.handsBackToPesto(handlerBundleID: Bundle(url: app)?.bundleIdentifier, handlerPath: app.standardizedFileURL.path,
                                ownBundleID: Bundle.main.bundleIdentifier, ownPath: Bundle.main.bundleURL.standardizedFileURL.path)
    }

    /// For tests (bug-821): Pesto stands as the Mac's app for the scheme, as when it was made
    /// the mail app, without touching the Mac's real choice. Handing such an address to macOS comes back as a link from
    /// another app, as macOS sends it, at most five times so a copy without the fix can't freeze for good.
    static var debugSchemesOwnedByPesto: Set<String> = []
    private static var debugHandedBack = 0

    /// For tests: another app stands as the Mac's app for the scheme, so a test sees
    /// the address handed over (and the tab it took there close) without a real app on the Mac. Nothing reaches macOS.
    static var debugSchemesOpenedByApp: Set<String> = []
    private static let debugApp = URL(fileURLWithPath: "/Applications/Scenario App.app")

    /// Gives `target` to the app macOS has for it.
    private static func handOver(_ target: URL, original: String) {
        if let scheme = target.scheme?.lowercased(), debugSchemesOwnedByPesto.contains(scheme) {
            debugHandedBack += 1
            PestoLog.note("macOS hands \(scheme): back to Pesto (\(debugHandedBack))")
            guard debugHandedBack <= 5 else { return }
            DispatchQueue.main.async { (NSApp.delegate as? AppDelegate)?.openExternalURL(target.absoluteString) }
            return
        }
        if let scheme = target.scheme?.lowercased(), debugSchemesOpenedByApp.contains(scheme) {
            PestoLog.note("macOS opens \(scheme): in Scenario App")
            return
        }
        #if DEBUG
        // pesto.log is exported with diagnostics. Compare the handoff without recording paths or tokens.
        let sent = target.absoluteString
        let change = sent == original ? "unchanged" :
            (sent == original.replacingOccurrences(of: "|", with: "%7C") ? "pipes escaped" : "other changes")
        PestoLog.note("app link to macOS: \(change)")
        #endif
        NSWorkspace.shared.open(target)
    }

    /// Chromium's new tabs and windows (PestoEngine's OnBeforePopup) and a page's own navigation to
    /// another app (the engine's HandleExternalProtocol) come here first. The page's own redirect
    /// gets Chrome's flood guard, as WebKit pages do: asked once per page load. Slack's
    /// "Launching…" page after a browser sign-in has no button to click, so it was dropped (bug-560).
    static func install() {
        PestoEngineRuntime.setAppLinkHandler { browser, url, userGesture in
            MainActor.assumeIsolated {
                handle(url, from: browser, userGesture: userGesture || mayAskWithoutClick(url, from: browser))
            }
        }
    }

    /// An address typed in a command bar and sent with Return (bug-604): another app's opens it here and
    /// needs no tab; the caller loads a page, searches an address no app opens, and drops a refused one.
    static func openTyped(_ url: String) -> AppLinks.Typed {
        // A shared payload is local data. Never submit it to a search provider.
        if url.lowercased().hasPrefix("pesto-share:") {
            DispatchQueue.main.async { showLocalShare(url) }
            return .openApp
        }
        let target = SerializedURL.parse(url)
        let app = target.flatMap { application(toOpen: $0) }
        let typed = AppLinks.typed(url, hasApp: app != nil, appIsPesto: app.map(isPesto) ?? false)
        let scheme = url.prefix { $0 != ":" }.lowercased() + ":"
        switch typed {
        case .load: break
        case .openApp:
            let name = app.map { FileManager.default.displayName(atPath: $0.path).replacingOccurrences(of: ".app", with: "") } ?? "?"
            PestoLog.note("command bar opens \(name) for \(scheme)")
            if let target { handOver(target, original: url) }
        case .search: PestoLog.note("command bar: no app opens \(scheme)\(app.map(isPesto) == true ? " but Pesto" : ""), searched")
        case .refuse: PestoLog.note("command bar can't open \(scheme) (refused)")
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
            AppDialog(title: "This Pesto link doesn’t work",
                      message: "Check that you copied the whole link.").present(over: window) { _ in }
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
    static func pageLoaded(_ browser: PestoBrowser) {
        redirectGuards.object(forKey: browser)?.value.pageLoaded()
    }

    /// Only another app's address or mail spends the page's one go (bug-684); a refused scheme doesn't.
    private static func mayAskWithoutClick(_ url: String, from browser: PestoBrowser) -> Bool {
        guard AppLinks.mayGoWithoutClick(url) else { return false }
        return redirectGuard(for: browser).value.mayAsk(userGesture: false)
    }

    /// Each Chromium page's `AppLinks.RedirectGuard`, gone with its page.
    private static let redirectGuards = NSMapTable<PestoBrowser, GuardBox>.weakToStrongObjects()
    private final class GuardBox { var value = AppLinks.RedirectGuard() }
    private static func redirectGuard(for browser: PestoBrowser) -> GuardBox {
        if let box = redirectGuards.object(forKey: browser) { return box }
        let box = GuardBox()
        redirectGuards.setObject(box, forKey: browser)
        return box
    }

    /// A page Pesto loads off screen, which no click reaches: its links open nothing.
    private static func nobodyClicks(_ browser: PestoBrowser) -> Bool {
        browser.isEaselCapture
    }

    /// Whether `url` is another app's. Then it is dealt with here (asked about, opened or
    /// refused) and must not load or open a tab. Without a click (`userGesture`) nothing opens.
    @discardableResult
    static func handle(_ url: String, from browser: PestoBrowser, userGesture: Bool) -> Bool {
        let kind = AppLinks.kind(of: url)
        if kind == .page { return false }
        if nobodyClicks(browser) {
            return true
        }
        let page = browser.isIncognito ? "(incognito)" : PestoLog.host(browser.currentURL)
        let scheme = url.prefix { $0 != ":" }.lowercased() + ":"
        guard kind != .refused, userGesture, let target = SerializedURL.parse(url) else {
            PestoLog.note("page \(page) can't open \(scheme) \(kind == .refused ? "(refused)" : "(no click)")")
            return true
        }
        // No app for it: nothing happens, as in Chrome.
        guard let app = application(toOpen: target) else {
            PestoLog.note("page \(page) wants \(scheme), no app opens it")
            closeIfBlank(browser, scheme: scheme, appOpens: false)
            return true
        }
        // Pesto is the Mac's app for it (made the mail app): macOS would hand it straight back, to a Little Window
        // that hands it over again, without end (bug-821). Nothing opens, as in Chrome.
        if isPesto(app) {
            PestoLog.note("page \(page) wants \(scheme), Pesto is the app for it: not handed back to itself")
            closeIfBlank(browser, scheme: scheme, appOpens: false)
            return true
        }
        let name = FileManager.default.displayName(atPath: app.path).replacingOccurrences(of: ".app", with: "")
        // What the engine knows about the origin that started it, while it asks (bug-785): Chrome's dialog names that
        // origin, and an origin the user always allowed opens the app without asking. An older engine says nothing.
        let context = (PestoEngineRuntime.self as AnyObject).responds(to: NSSelectorFromString("appLinkInitiatingOrigin"))
        let origin = context ? PestoEngineRuntime.appLinkInitiatingOrigin() : nil
        let rememberable = context && PestoEngineRuntime.appLinkOriginIsRememberable()
        if kind == .asksFirst, context, PestoEngineRuntime.appLinkAllowedWithoutAsking() {
            PestoLog.note("page \(page) opens \(name) for \(scheme): always allowed")
            handOver(target, original: url)
            closeIfBlank(browser, scheme: scheme)
            return true
        }
        if kind == .opens {
            PestoLog.note("page \(page) opens \(name) for \(scheme)")
            handOver(target, original: url)
            closeIfBlank(browser, scheme: scheme)
            return true
        }
        // One question at a time: a page asking again while it is up gets nothing.
        guard let window = browser.containerView.window, window.attachedSheet == nil else {
            PestoLog.note("page \(page) asks for \(name) again, already asking")
            return true
        }
        let ask = AppLinks.ask(app: name, initiator: origin, rememberable: rememberable, pageHost: URL(string: browser.currentURL)?.host)
        PestoLog.note("page \(page) asks to open \(name) for \(scheme)" + (ask.alwaysAllow == nil ? "" : ", always allow offered for \(origin ?? "?")"))
        let alert = AppDialog(title: ask.title, message: ask.message, actions: [DialogAction("Open \(name)"), .cancel],
                              suppressionTitle: ask.alwaysAllow, icon: .tile("arrow.up.forward.app", .blue))
        alert.present(over: window) { [weak browser] response in
            guard let browser else { return }
            guard response == .alertFirstButtonReturn else {
                return
            }
            // "Always allow": kept in the page's profile as Chrome keeps it, so this origin opens the app from now on.
            if alert.isSuppressed, let origin, browser.responds(to: #selector(PestoBrowser.allowAppLink(scheme:fromOrigin:))) {
                browser.allowAppLink(scheme: String(scheme.dropLast()), fromOrigin: origin)
                PestoLog.note("page \(page) always allows \(scheme) for its origin")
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
    private static func closeIfBlank(_ browser: PestoBrowser, scheme: String, appOpens: Bool = true) {
        func closes(_ opened: Bool) -> Bool {
            AppLinks.closesRequester(currentURL: browser.currentURL, canGoBack: browser.canGoBack, committedLoad: browser.hasCommittedLoad,
                                     navigationStarts: browser.navigationStarts, appOpens: opened)
        }
        guard closes(appOpens) else {
            if !appOpens, closes(true) { PestoLog.note("new page stays: nothing opened \(scheme)") }
            return
        }
        PestoLog.note("blank page closes: it only took \(scheme) to an app")
        browser.executeJavaScript("window.close()")
    }
}
