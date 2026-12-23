import AppKit
import PestoEngine
import ObjectiveC
import QuickLookThumbnailing
import SwiftUI
import UniformTypeIdentifiers

/// Extensions, the site controls and the toolbar's other buttons, and Boosts.
/// Split from MainWindowController.swift so that an edit compiles this part, not all of it (docs/development.md).
extension MainWindowController {
    // MARK: Extensions



    /// The blocked pop-ups menu (bug-357) under the button that was pressed (screen rect): the
    /// toolbar's, or the sidebar URL field's "Pop-ups Blocked".
    func showBlockedPopups(_ id: UUID, from anchor: NSRect?) {
        guard let window, let content = window.contentView,
              let anchor = anchor ?? (shell.sidebarHost as? SidebarView)?.blockedPopupsFrameOnScreen else { return }
        let rect = content.convert(window.convertFromScreen(anchor), from: nil)
        blockedPopupsMenu(id).toggle(from: content, at: NSPoint(x: rect.minX, y: rect.minY - 4))
    }

    /// Chrome's blocked pop-ups bubble as a menu: the pop-ups (each opens as a tab below the page),
    /// Open All, and the site's Always Allow switch.
    func blockedPopupsMenu(_ id: UUID) -> NSMenu {
        let menu = NSMenu()
        menu.autoenablesItems = false
        let popups = browsers.blockedPopups(id)
        let heading = NSMenuItem(title: BlockedPopups.heading(count: popups.count), action: nil, keyEquivalent: "")
        heading.isEnabled = false
        menu.addItem(heading)
        for p in popups {
            let item = BlockMenuItem(title: BlockedPopups.menuTitle(url: p.url)) { [weak self] in self?.browsers.openBlockedPopups(id, popup: p.id) }
            item.toolTip = p.url
            menu.addItem(item)
        }
        if popups.count > 1 {
            menu.addItem(.separator())
            menu.addItem(BlockMenuItem(title: BlockedPopups.openAllTitle(count: popups.count)) { [weak self] in self?.browsers.openBlockedPopups(id) })
        }
        let pageURL = browsers.runtime(for: id)?.browser.currentURL ?? ""
        if let title = BlockedPopups.allowTitle(pageURL: pageURL) {
            menu.addItem(.separator())
            let allowed = browsers.popupsAllowed(id)
            let allow = BlockMenuItem(title: title) { [weak self] in self?.browsers.setPopupsAllowed(id, !allowed) }
            allow.state = allowed ? .on : .off
            menu.addItem(allow)
        }
        return menu
    }

    /// Screen y of the focused card's toolbar bottom (its top edge when the toolbar is hidden),
    /// and the card's right edge.
    func toolbarBottomOnScreen() -> (y: CGFloat, cardMaxX: CGFloat)? {
        guard let window else { return nil }
        // Whatever asks is about to hang something under the bar: a floating one comes out for it.
        shell.bringFloatingToolbarOut()
        let card = shell.focusedCard.map { shell.contentContainer.convert($0.frame, to: nil) }
            ?? shell.convert(shell.contentContainer.frame, to: nil)
        let onScreen = window.convertToScreen(card)
        let bar = shell.focusedCard?.toolbarHeight ?? PestoMetrics.toolbarHeight
        return (onScreen.maxY - (shell.panesShowBars ? bar : 0), onScreen.maxX)
    }

    /// Where a popup from a URL-bar button hangs: under the toolbar, or, with the toolbar
    /// hidden, under the sidebar's URL pill (also while the sidebar floats in its panel).
    private func urlBarBottomOnScreen() -> CGFloat? {
        guard !store.settings.showToolbar else { return toolbarBottomOnScreen()?.y }
        let host = shell.sidebarHost
        guard let w = host.window else { return nil }
        let rect = w.convertToScreen(host.convert(host.bounds, to: nil))
        // SidebarTopBar: title area, 2 pt, then the 36 pt pill.
        return rect.maxY - PestoMetrics.titleAreaHeight - 2 - 36
    }

    /// Whether a button (screen rect) sits in a bar above a page rather than in the sidebar.
    func isInPaneBar(_ button: NSRect) -> Bool {
        guard shell.panesShowBars, let window else { return false }
        let mid = NSPoint(x: button.midX, y: button.midY)
        return shell.paneCards.contains { card in
            window.convertToScreen(card.toolbarHost.convert(card.toolbarHost.bounds, to: nil)).contains(mid)
        }
    }

    /// Under the extension's pinned toolbar button when the toolbar shows one, else under the
    /// toolbar at the card's right end.
    func extensionPopupAnchor(_ id: String) -> NSPoint? {
        guard let bar = toolbarBottomOnScreen() else { return nil }
        if shell.panesShowBars, let button = (shell.focusedCard?.toolbarHost as? PaneToolbarView)?.extensionButtonFrameOnScreen(id) {
            return NSPoint(x: button.maxX, y: bar.y)
        }
        return NSPoint(x: bar.cardMaxX - 8, y: bar.y)
    }

    /// Runs an extension's toolbar action on the focused page, like Arc's toolbar buttons and
    /// Dia's Extensions menu. The popup hangs under the toolbar, its right edge at `buttonRightX`
    /// (screen x of the clicked button; nil = the extension's toolbar button or the card's right end),
    /// its top at `buttonBottomY` (nil = under the URL bar).
    /// `shownBefore`: the extension whose popup was open as the command bar came up and took its focus (bug-1654).
    /// `withoutButton`: its keyboard shortcut or its command bar row ran it, so its popup opens at the window's top left,
    /// as Arc's does (ExtensionPopupCorner, bug-1703).
    func runExtensionAction(_ id: String, buttonRightX: CGFloat? = nil, buttonBottomY: CGFloat? = nil,
                            triggerFrame: NSRect? = nil, shownBefore: String? = nil, withoutButton: Bool = false) {
        if let window, ExtensionPageWindow.closeIfShowing(id: id, owner: window) { return }
        // Its popup is open: running it again closes it, as Chrome's button does, however it was opened (bug-1654). A shared
        // extension's popup run in another profile gives way to this profile's instead (bug-1430).
        let profile = profileDirectoryName + (pageIsIncognito ? " incognito" : "")
        let shown = ExtensionPopupWindow.shownExtensionID
        if ExtensionPopupToggle.closes(requested: id, shown: shown ?? shownBefore, requestedProfile: profile,
                                       shownProfile: shown != nil ? ExtensionPopupWindow.shownProfile : nil) {
            PestoLog.note("extension \(id.prefix(8)): its popup was open, closes it")
            ExtensionPopupWindow.closeShown()
            return
        }
        (NSApp.delegate as? AppDelegate)?.noteExtensionUse(profile: profileDirectoryName)
        let bar = toolbarBottomOnScreen()
        let browser = currentBrowser
        let actualTrigger = triggerFrame ?? (shell.focusedCard?.toolbarHost as? PaneToolbarView)?.extensionButtonFrameOnScreen(id)
        let anchor = bar.map { bar in
            // Under the URL bar, or under a grid pin lower down.
            buttonRightX.map { x in NSPoint(x: x, y: buttonBottomY ?? urlBarBottomOnScreen() ?? bar.y) } ?? extensionPopupAnchor(id) ?? NSPoint(x: bar.cardMaxX - 8, y: bar.y)
        }
        let available = profileExtensions
        switch ExtensionLaunch.decide(id, available: available, hasPage: bar != nil && browser != nil,
                                      noTab: selectedTabID == nil && !pageIsIncognito) {
        case .nothing: return
        case .runAction:
            guard let browser, let anchor else { return }
            let inDefaultProfile = profileDirectoryName == "Default"
            let corner = window.flatMap { window in
                ExtensionPopupCorner.hangsFromWindowCorner(pressedButton: !withoutButton, popover: ExtensionPopupWindow.style() == .popover)
                    ? ExtensionPopupCorner.anchor(inWindow: window.frame) : nil
            }
            Task {
                if await !ExtensionActions.shared.run(id, on: browser, anchor: corner ?? anchor, edge: corner != nil ? .topLeft : .topRight,
                                                      inDefaultProfile: inDefaultProfile, profile: profile),
                   let e = available.first(where: { $0.id == id }) {
                    self.perform(ExtensionLaunch.fallback(e), anchor: anchor, triggerFrame: actualTrigger)
                }
            }
        case let fallback: perform(fallback, anchor: anchor, triggerFrame: actualTrigger)
        }
    }

    /// The command bar's "Extension: <name>" rows (ExtensionCommand, bug-1580): every extension installed in the focused page's
    /// profile, with whether it is turned on there; each one's toolbar icon is kept for its row.
    var extensionCommandItems: [ExtensionCommand.Item] {
        let profile = profileDirectoryName, incognito = pageIsIncognito
        return ExtensionStore.shared.entries.filter { $0.isInstalled(inProfile: profile) }.map { e in
            let key = ExtensionCommand.iconKey(e.extensionID)
            if let icon = e.icon, app.favicons.storedImage(key) == nil { app.favicons.store(icon, forKey: key, persist: false) }
            return ExtensionCommand.Item(extensionID: e.extensionID, name: e.name, enabled: e.isEnabled(inProfile: profile, incognito: incognito))
        }
    }

    /// The extensions installed in the focused page's profile, turned on or not.
    private var profileExtensions: [ExtensionLaunch.Extension] {
        let profile = profileDirectoryName, incognito = pageIsIncognito
        return ExtensionStore.shared.entries.filter { $0.isInstalled(inProfile: profile) }.map {
            ExtensionLaunch.Extension(id: $0.extensionID, popupPath: $0.popupPath, optionsPath: $0.optionsPath,
                                      enabled: $0.isEnabled(inProfile: profile, incognito: incognito))
        }
    }

    /// The Chromium profile folder the focused page loads in.
    var profileDirectoryName: String { selectedTabID.map(store.profileDirectoryName(item:)) ?? store.profileDirectoryName(space: focusedSpaceID) }

    /// Whether the focused page is incognito: then only the extensions its profile allows in
    /// incognito are listed and run (bug-620).
    var pageIsIncognito: Bool { selectedTabID.map(store.isIncognito(item:)) ?? store.isIncognito(space: focusedSpaceID) }

    /// The extensions turned on in the focused page's profile (in incognito, those allowed there).
    var extensionEntries: [ExtensionStore.Entry] {
        ExtensionStore.shared.entries(inProfile: profileDirectoryName, incognito: pageIsIncognito)
    }

    /// The pinned-extension button under the pointer (screen rect), in the toolbar or the
    /// sidebar's grid (also in the floating sidebar's panel), so a popup hangs from the same
    /// place wherever the button was clicked (bug-8).
    static func extensionButtonUnderPointer() -> NSRect? {
        scenarioPressedButton ?? buttonFrameUnderPointer { $0 is ToolbarGlyphButton }
    }

    /// For tests: the button a test's press stands for, while its action runs. The pointer isn't on it then (bug-1975).
    static var scenarioPressedButton: NSRect?

    /// The button under the pointer (screen rect): the one just clicked.
    private static func buttonFrameUnderPointer(_ isButton: (NSView) -> Bool) -> NSRect? {
        let mouse = NSEvent.mouseLocation
        let number = NSWindow.windowNumber(at: mouse, belowWindowWithWindowNumber: 0)
        guard let w = NSApp.window(withWindowNumber: number), let content = w.contentView else { return nil }
        let p = w.convertPoint(fromScreen: mouse)
        var v = content.hitTest(content.superview?.convert(p, from: nil) ?? p)
        while let view = v, !isButton(view) { v = view.superview }
        return v.map { w.convertToScreen($0.convert($0.bounds, to: nil)) }
    }

    /// No page for Chrome's popup to attach to (no tab open, no DevTools pipe, a page it
    /// cannot reach): ExtensionLaunch picks the popup page in a popup-sized window under the
    /// button, else the options page, else Chrome's details page for the extension.
    private func perform(_ launch: ExtensionLaunch, anchor: NSPoint?, triggerFrame: NSRect?) {
        switch launch {
        case .nothing, .runAction: break
        case .popupWindow(let url):
            guard let window else { return }
            PestoLog.note("extension popup page in its own window")
            let fallback = NSPoint(x: window.frame.maxX - 16, y: window.frame.maxY - PestoMetrics.toolbarHeight)
            // The extension's own origin and the profile it was opened from.
            ExtensionPageWindow.open(url: url, anchor: anchor ?? fallback, app: app, owner: window,
                                     profilePath: ExtensionStore.profilePath(profileDirectoryName),
                                     triggerFrame: triggerFrame,
                                     showOnFirstFrame: selectedTabID == nil)
        case .openTab(let url):
            // An extension's own page is selected where it is already open, not opened twice.
            app.openExtensionPage(url, window: windowID, singleton: url.hasPrefix("chrome-extension://"))
        }
    }

    /// Selects a split pane and brings the shell along at once (refresh otherwise runs on the next
    /// turn), so the focused card, the visible page and the profile are that pane's when the
    /// caller reads them.
    func focusPaneNow(_ id: UUID) {
        guard selectedTabID != id else { return }
        store.selectTab(id, window: windowID)
        refresh()
    }

    /// Arc's sliders button (toolbar and URL pill): the Site Control Center, hung under the
    /// button that was clicked (buttons are 32 × 28), not wherever the pointer is in it.
    /// The Site Control Center as if its sliders button was clicked, wherever the request came from
    /// (the protected media toast's Why?): under the toolbar's button, else under the sidebar's URL
    /// field at its right end, where that button sits. The arrow shows where to find it next time.
    /// The Open Extensions shortcut (⌘E). Held ⌘, it is Arc's extension picker (ExtensionPicker, bug-709): the Site
    /// Control Center with its first extension ringed, the next one on each press, and the ringed one's popup when
    /// ⌘ is let go. From the command bar (no ⌘ held) it opens or closes the Site Control Center as its button does.
    func openExtensions(commandHeld: Bool, isPickerKey: @escaping (NSEvent) -> Bool) {
        let press = ExtensionPicker.press(commandHeld: commandHeld, picking: siteControlCenter.isPicking)
        // With the sidebar hidden and no toolbar's sliders to hang from, the sidebar slides out first, as at the window's
        // edge, and stays while the Site Control Center is open (FloatingSidebarKeepOut); ⌘E did nothing (bug-995).
        let toolbarSliders = (shell.focusedCard?.toolbarHost as? PaneToolbarView)?.siteControlsButtonFrameOnScreen() != nil
        if let floating = floatingSidebar, ExtensionPicker.revealsSidebar(press: press, open: siteControlCenter.isShown, toolbarSliders: toolbarSliders,
                                                                         sidebarShown: sidebarVisible, contentFullscreen: shell.contentFullscreen) {
            siteControlsComing = true
            floating.show(why: "Open Extensions") { [weak self] in
                self?.siteControlsComing = false
                self?.openExtensions(press, isPickerKey: isPickerKey)
            }
            // Not out after all (the slide gave way): it may go again.
            DispatchQueue.main.asyncAfter(deadline: .now() + 1) { [weak self] in self?.siteControlsComing = false }
            return
        }
        openExtensions(press, isPickerKey: isPickerKey)
    }

    /// Esc, or a press in this window (outside the floating sidebar, which has its own panel), while a ⌃Space
    /// reveal is out: the sidebar slides back, as in Arc 1.175 (bug-1094). True when it took the event (Esc only;
    /// the press still goes where it was aimed).
    func endKeyRevealIfAsked(by event: NSEvent) -> Bool {
        guard floatingOpenedByKey, let floating = floatingSidebar, floating.isShown,
              FloatingSidebarGeometry.mayReveal(sidebarShown: sidebarVisible, pageFullscreen: shell.contentFullscreen) else { return false }
        let end: FloatingSidebarKeepOut.RevealEnd
        switch event.type {
        case .keyDown where event.keyCode == 53
            && event.modifierFlags.intersection([.command, .control, .option, .shift]).isEmpty: end = .escape
        case .leftMouseDown, .rightMouseDown, .otherMouseDown:
            end = .click(event.window?.convertPoint(toScreen: event.locationInWindow) ?? NSEvent.mouseLocation)
        default: return false
        }
        guard FloatingSidebarKeepOut.revealEnds(by: end, openedByKey: true, panelFrame: floating.panelWindow?.frame) else { return false }
        PestoLog.note("floating sidebar reveal ended: \(end == .escape ? "Esc" : "click outside")")
        floating.hide(animated: true)
        return end == .escape
    }

    private func openExtensions(_ press: ExtensionPicker.Press, isPickerKey: @escaping (NSEvent) -> Bool) {
        switch press {
        case .step: siteControlCenter.step()
        case .toggle: showSiteControlsFromTheirButton()
        case .openPicking:
            if !siteControlCenter.isShown { showSiteControlsFromTheirButton() }
            siteControlCenter.startPicking(isPickerKey: isPickerKey)
        }
    }

    /// The site controls a permission prompt for `tabID` hangs from (bug-943): the focused pane's toolbar's, or the
    /// sidebar's address field's, while that tab is the one in front and they show.
    func siteControlsAnchor(for tabID: UUID) -> NSRect? {
        guard store.selectedTabID(window: windowID) == tabID || shell.focusedCard?.tabID == tabID else { return nil }
        if let card = shell.focusedCard, card.tabID == tabID, let button = (card.toolbarHost as? PaneToolbarView)?.siteControlsButtonFrameOnScreen() {
            return button
        }
        guard shell.sidebarVisible, let button = (shell.sidebarHost as? SidebarView)?.siteControlsButtonFrameOnScreen, !button.isEmpty else { return nil }
        return button
    }

    func showSiteControlsFromTheirButton() {
        if let button = (shell.focusedCard?.toolbarHost as? PaneToolbarView)?.siteControlsButtonFrameOnScreen() {
            return showToolbarExtensionsMenu(from: button, inToolbar: true)
        }
        guard let button = (shell.sidebarHost as? SidebarView)?.siteControlsButtonFrameOnScreen else { return showToolbarExtensionsMenu() }
        showToolbarExtensionsMenu(from: button, inToolbar: false)
    }

    /// Arc's Extensions popover from the developer bar's puzzle piece (bug-944): the page's profile and its extensions.
    func showDeveloperExtensions(from anchor: NSRect?) {
        guard let window, let content = window.contentView, let anchor else { return }
        ExtensionStore.shared.reload()
        let rect = content.convert(window.convertFromScreen(anchor), from: nil)
        let profileID = selectedTabID.flatMap { id in
            store.profileList(ofItem: id)?.profileID ?? store.spaceID(ofItem: id).flatMap { store.spaces[$0]?.profileID }
        } ?? store.spaces[focusedSpaceID]?.profileID
        developerExtensions.show(relativeTo: rect, of: content, profile: profileDirectoryName, profileName: store.profileName(profileID),
                                 incognito: pageIsIncognito, tab: selectedTabID, dark: SystemAppearance.shared.isDark,
                                 run: { [weak self] id in self?.runExtensionAction(id) })
    }

    func showToolbarExtensionsMenu(from anchor: NSRect? = nil, inToolbar: Bool = false) {
        // Decided now, while the click is the current event: the page is asked a question below.
        if siteControlCenter.closesInstead(on: selectedTabID) { return }
        listPopover?.dismiss()
        // A split pane's bar has the sliders even with the toolbar hidden: hang under that bar then.
        let pressed = anchor.map { inToolbar ? $0 : nil } ?? Self.buttonFrameUnderPointer { $0 is ToolbarGlyphButton }
        guard let window, let content = window.contentView,
              let y = pressed != nil && shell.panesShowBars ? toolbarBottomOnScreen()?.y : urlBarBottomOnScreen() else { return }
        ExtensionStore.shared.reload()
        let midX = SiteControlsPopupAnchor.buttonMidX(given: anchor ?? pressed, underPointer: Self.buttonFrameUnderPointer { $0 is SidebarGlyphButton },
                                                      sliders: (shell.sidebarHost as? SidebarView)?.siteControlsButtonFrameOnScreen,
                                                      pointerX: NSEvent.mouseLocation.x)
        // The panel's top is on the bar's lower edge, as the address's suggestions are; under the sidebar's address, a gap below it.
        let inBar = pressed != nil && shell.panesShowBars
        let onScreen = NSRect(x: midX - 16, y: y + (inBar ? 6 : 0), width: 32, height: 28)
        let rect = content.convert(window.convertFromScreen(onScreen), from: nil)
        // A Peek in the sidebar's address field (bug-1891): the sliders there are the Peek page's, as Arc's are, and so is
        // everything the popover does. A split pane's own bar stays its pane's.
        let peek = pressed != nil && shell.panesShowBars ? nil : sidebarPeek
        let url = peek.map { $0.currentURL == "about:blank" ? "" : $0.currentURL } ?? selectedTabID.flatMap { store.item($0)?.tab?.url } ?? ""
        let page = peek != nil ? peek?.browser : currentBrowser
        var actions = SiteControlCenterActions()
        actions.share = { [weak self] anchor in self?.sharePage(url, from: anchor) }
        actions.copyURL = { [weak self, weak peek] in if let peek { peek.copyURL() } else { self?.app.perform("copyURL") } }
        actions.capture = { [weak self, weak peek] in self?.capturePage(in: peek) }
        actions.captureFullPage = { [weak self, weak peek] in if let peek { PageCommands.captureFullPage(peek) } else { self?.captureFullPage() } }
        // Opened from the sidebar's URL field (toolbar hidden): the popup hangs under that field from the
        // sliders, as a pin in the sidebar's grid hangs it from its own button. It hung at the page's top
        // right, away from a floating sidebar, which then slid away under it (bug-531).
        let fromSidebar = SiteControlsPopupAnchor.fromSidebar(
            showToolbar: store.settings.showToolbar, openedInPaneBar: pressed != nil && shell.panesShowBars,
            slidersFrame: (shell.sidebarHost as? SidebarView)?.siteControlsButtonFrameOnScreen, urlFieldBottom: y)
        actions.runExtension = { [weak self, weak peek] id in
            guard let self else { return }
            if let peek { return peek.runExtension(id, hangingFrom: fromSidebar) }
            guard let anchor = fromSidebar else { return self.runExtensionAction(id) }
            self.holdFloatingSidebarForPopup()
            self.runExtensionAction(id, buttonRightX: anchor.x, buttonBottomY: anchor.y)
        }
        actions.openURL = { [weak self] in self?.openTab($0) }
        actions.addExtension = { [weak self] in self?.openTab("https://chromewebstore.google.com/category/extensions") }
        actions.manageExtensions = { [weak self] in self?.openTab("chrome://extensions") }
        actions.clearCache = { [weak page] in page?.clearSiteDataAndReload(.cache) }
        actions.clearCookies = { [weak page] in page?.clearSiteDataAndReload(.cookies) }
        actions.clearSiteData = { [weak page] in page?.clearSiteDataAndReload(.siteData) }
        let ssl = page?.sslStatus()
        let secure = ConnectionSecurity.isSecure(url: url, status: ssl.map {
            ConnectionSecurity.Status(secureConnection: $0.secureConnection, certStatus: $0.certStatus, contentStatus: $0.contentStatus)
        })
        if let certificates = ssl?.certificates, !certificates.isEmpty, CertificateWindow.sheetCanList(certificates) {
            actions.showCertificate = { [weak self, weak page] in page.map { self?.showCertificate(of: $0) } }
        }
        let fromPeek = peek != nil
        actions.siteSettings = { [weak self] in
            guard let self, let page = SiteSettingsPage.url(for: url) else { return }
            // In a Peek over the page, as Arc does (bug-1815), not a tab of its own. A Peek's own popover opens them in a new
            // tab instead, so the Peek isn't replaced and waits on its tab (bug-1815).
            if SiteSettingsPage.opensInPeek(fromPeek: fromPeek) {
                self.app.openPeek(url: page, over: self, fromTab: self.selectedTabID)
            } else { self.openTab(page) }
        }
        siteControlCenterSpaceID = focusedSpaceID
        let tab = selectedTabID, isPeek = peek != nil
        siteControlCenter.show(relativeTo: rect, of: content, url: url, secure: secure, profile: profileDirectoryName, incognito: pageIsIncognito,
                               tab: peek == nil ? selectedTabID : nil, openedOn: tab, stays: { [weak self, weak peek] in
            guard let self else { return false }
            // A Peek's page has no tab of its own to follow: the panel goes with the tab under it.
            let now = self.selectedTabID
            return SitePanel.stays(openedOn: (tab, url), now: (now, isPeek ? peek?.currentURL ?? "" : now.flatMap { self.store.item($0)?.tab?.url } ?? ""))
        }, store: store, actions: actions)
    }

    func openTab(_ url: String) {
        store.createTab(url: url, select: true, window: windowID)
        showWindow(nil)
    }

    /// The share list over the Site Control Center's Share button; the control center stays
    /// open behind it, as in Arc.
    /// The Site Control Center's Share: `url`, the page it is for (the tab's, or a Peek's, bug-1891).
    private func sharePage(_ address: String, from anchor: NSView) {
        guard let url = SerializedURL.parse(address) else { return }
        siteControlCenter.holdOpen(true)
        SharePicker.shared.show(url, relativeTo: anchor) { [weak self] chose in
            self?.siteControlCenter.holdOpen(false)
            // The service's own window (Mail, AirDrop) takes over.
            if chose { self?.siteControlCenter.close() }
        }
    }

    /// File ▸ Share… (bug-279), on the open tab.
    func shareSelectedPage() { PageCommands.share(self) }

    /// The lock in the Site Control Center: the certificate of the page on screen.
    private func showCertificate(of b: PestoBrowser) {
        guard let window else { return }
        let host = URL(string: b.currentURL)?.host ?? ""
        guard let certificates = b.sslStatus()?.certificates, !certificates.isEmpty else { return }
        CertificateWindow.show(certificates, host: host, over: window)
    }


}
