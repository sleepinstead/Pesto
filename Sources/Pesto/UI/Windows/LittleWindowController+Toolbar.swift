import AppKit
import PestoEngine
import SwiftUI

/// The window's floating toolbar (Peek's too) and the command bar it opens, as Arc's Little Arc does.
/// Split from LittleWindowController.swift so that an edit compiles this part, not all of it (docs/development.md).
extension LittleWindowController {
    // MARK: Floating toolbar (bug-435, a Peek's bug-493)

    func stopBarLook() {
        barLook?.invalidate()
        barLook = nil
    }

    /// Settings ▸ Links' switch for this kind of window, followed while the window is open: the Little
    /// Window's, or a Peek's own (bug-493).
    func observeBarSetting() {
        let peek = isPeek
        observeChanges(of: { [weak self] in
            self.map { peek ? $0.store.settings.autoHidePeekToolbar : $0.store.settings.autoHideLittleWindowToolbar } ?? false
        }) { [weak self] _ in
            self?.syncPeekBar()
            self?.syncFloatingBar()
        }
        // Where the address is (bug-648): with it in the sidebar the card has no bar, and the field follows the Peek.
        guard peek else { return }
        observeChanges(of: { [weak self] in self?.store.settings.showToolbar ?? false }) { [weak self] _ in
            self?.syncPeekBar()
            self?.syncFloatingBar()
            self?.peekParent?.syncPeekAddress()
        }
    }

    /// A Peek's card has its own bar with the address in the toolbar, or with bug-493's switch on; with the
    /// address in the sidebar the sidebar's field stands for it (PeekAddress, bug-648).
    func syncPeekBar() {
        guard isPeek else { return }
        let hides = !PeekAddress.cardHasBar(showToolbar: store.settings.showToolbar, autoHidePeekToolbar: store.settings.autoHidePeekToolbar,
                                            easel: false)
        if shell.hidesBar != hides { shell.hidesBar = hides }
    }

    /// Whether the bar floats over the page now: the switch is on and the page is this window's own view.
    func syncFloatingBar() {
        let devToolsOpen = devToolsView != nil, pageInOwnWindow = browser?.hostWindow != nil
        let floats = isPeek
            ? ToolbarAutoHide.peekFloats(enabled: store.settings.autoHidePeekToolbar, hasBar: !shell.hidesBar, pageFullscreen: pageFullscreen,
                                         devToolsOpen: devToolsOpen, pageInOwnWindow: pageInOwnWindow)
            : ToolbarAutoHide.littleWindowFloats(enabled: store.settings.autoHideLittleWindowToolbar, card: isCard, peek: false,
                                                 pageFullscreen: pageFullscreen, devToolsOpen: devToolsOpen, pageInOwnWindow: pageInOwnWindow)
        guard shell.floatsBar != floats else { return }
        barTracker.reset()
        stopBarLook()
        shell.floatsBar = floats
        syncTrafficLights(animated: false)
        syncBarFocusWatch()
    }

    /// Follows the keyboard focus of the window the bar is drawn in: a Peek's card moves into the browser window after its
    /// bar is set up (PeekInWindow.swift).
    func syncBarFocusWatch() {
        guard shell.floatsBar, let window else {
            barFocusWatch = nil
            return
        }
        if barFocusWatch == nil || barFocusWindow !== window.drawnIn {
            barFocusWindow = window.drawnIn
            barFocusWatch = window.drawnIn.observe(\.firstResponder) { [weak self] _, _ in
                MainActor.assumeIsolated { self?.barFocusChanged() }
            }
        }
        barFocusChanged()
    }

    /// Whether one of the floating bar's buttons has the keyboard focus.
    private var barHasFocus: Bool {
        guard shell.floatsBar, let view = window?.firstResponder as? NSView else { return false }
        return view.isDescendant(of: shell.toolbarHost)
    }

    /// The focus came to the floating bar (out at once) or left it (the usual wait, then away). The window
    /// reports one change more than once: only a change of focus counts, or a report that changed nothing
    /// would call off the look the tracker asked for.
    private func barFocusChanged() {
        let inBar = barHasFocus
        guard shell.floatsBar, inBar != barTracker.focused else { return }
        apply(barTracker.focus(inBar, at: ProcessInfo.processInfo.systemUptime))
    }

    /// The shell saw the pointer move over the window (nil: it left). The page is a view in the
    /// window, so the shell's tracking area sees the pointer over the page too, whether Pesto is active
    /// or not: a Little Window over another app brings its bar out as well. A Peek's window is its card.
    func barPointerMoved(to p: NSPoint?) {
        guard shell.floatsBar else { return }
        sampleBar(at: p ?? pointerInShell)
    }

    /// Something that held the bar out closed (a menu, the command bar): one more look,
    /// since the pointer may be away by now without moving again.
    func barHoldEnded() {
        guard shell.floatsBar, barTracker.shown else { return }
        sampleBar(at: pointerInShell)
    }

    private var pointerInShell: NSPoint {
        guard let window else { return .zero }
        return shell.convert(window.convertPoint(fromScreen: NSEvent.mouseLocation), from: nil)
    }

    /// The bar's height: Little Arc's strip, or a Peek card's own 32 pt bar.
    private var floatingBarHeight: CGFloat { isPeek ? PeekLayout.barHeight : LittleMetrics.barHeight }

    private func sampleBar(at p: NSPoint) {
        let where_ = ToolbarAutoHide.classify(p, card: shell.page.frame, container: shell.bounds, barHeight: floatingBarHeight,
                                              shown: barTracker.shown)
        apply(barTracker.sample(where_, held: barHeld, at: ProcessInfo.processInfo.systemUptime))
    }

    /// A button held down (a drag begun on the bar), a menu or the command bar keeps the bar out.
    private var barHeld: Bool {
        barTracker.shown && (NSEvent.pressedMouseButtons != 0 || popup != nil || commandBar.isOpen)
    }

    /// The bar shows what the tracker says; `due` is when the tracker wants another look.
    private func apply(_ due: TimeInterval?, animated: Bool = true) {
        let wasOut = shell.barRevealed
        shell.setBarRevealed(barTracker.shown, animated: animated)
        if wasOut != shell.barRevealed {
            syncTrafficLights(animated: animated)
            finder.refit()
        }
        stopBarLook()
        guard let due else { return }
        barLook = Timer.scheduledTimer(withTimeInterval: max(0, due - ProcessInfo.processInfo.systemUptime), repeats: false) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self, self.shell.floatsBar else { return }
                self.apply(self.barTracker.tick(held: self.barHeld, at: ProcessInfo.processInfo.systemUptime))
            }
        }
    }

    /// The traffic lights sit in the bar: they go with it and come back with it.
    private func syncTrafficLights(animated: Bool) {
        guard let window, !isPeek, !isCard else { return }
        let shown = !shell.barAway
        let buttons = [NSWindow.ButtonType.closeButton, .miniaturizeButton, .zoomButton].compactMap { window.standardWindowButton($0) }
        guard animated else {
            for b in buttons { b.isHidden = !shown; b.alphaValue = 1 }
            return
        }
        // Back while they fade: from what shows of them.
        if shown { for b in buttons where b.isHidden { b.alphaValue = 0; b.isHidden = false } }
        NSAnimationContext.runAnimationGroup({ ctx in
            ctx.duration = shown ? ToolbarAutoHide.revealDuration : ToolbarAutoHide.hideDuration
            for b in buttons { b.animator().alphaValue = shown ? 1 : 0 }
        }, completionHandler: { [weak self] in
            MainActor.assumeIsolated {
                guard let self, self.shell.barAway == !shown else { return }
                for b in buttons { b.isHidden = !shown; b.alphaValue = 1 }
            }
        })
    }

    /// Arc grows the window from a small rectangle under the pointer to its
    /// full frame in about 120 ms (content laid out at full size, no fade).
    func show() {
        guard let window else { return }
        browsersBehind.putBack(clickedIfKey: false)
        if isCard {
            // Arc's card is on screen at its size from its first frame (98 % of it, settling within
            // 100 ms), the bar already in it.
            window.makeKeyAndOrderFront(nil)
            rejoinPage()
            NSApp.activate(ignoringOtherApps: true)
            openCommandBar()
            putBrowserWindowsBackOnceShown()
            return
        }
        let final = window.frame
        let mouse = NSEvent.mouseLocation
        var start = NSRect(x: mouse.x - 24, y: mouse.y - 15, width: 48, height: 30)
        start.origin.x = min(max(final.minX, start.minX), final.maxX - start.width)
        start.origin.y = min(max(final.minY, start.minY), final.maxY - start.height)
        // Content stays laid out at the full size (Arc clips it); a Chrome page
        // window would stick out of the growing frame, so it waits until the end.
        shell.frozenSize = final.size
        let host = browser?.hostWindow
        if let host, host.parent === window { host.alphaValue = 0 }   // orderOut would detach the child
        let grows = !ReduceMotion.isOn
        window.setFrame(grows ? start : final, display: false)
        window.makeKeyAndOrderFront(nil)
        rejoinPage()
        NSApp.activate(ignoringOtherApps: true)
        // NSWindow frame animation (animationResizeTime is overridden to 120 ms).
        if grows { window.setFrame(final, display: true, animate: true) }
        shell.frozenSize = nil
        shell.needsLayout = true
        shell.layoutSubtreeIfNeeded()
        if let host, host.parent === window { host.alphaValue = 1 }
        // A popup host has no URL until Chromium navigates it, but it is a page
        // all the same: the command bar would cover a sign-in popup.
        if hasPage || isPopupHost { focusPage() } else { openCommandBar() }
        putBrowserWindowsBackOnceShown()
        cameUp()
    }

    // MARK: Command bar (Arc: clicking the pill or ⌘L opens the command bar in the window)

    func openCommandBar() {
        guard let window else { return }
        tooltipTimer?.invalidate(); hideTooltip()
        closeCapture()
        closePopup()
        let prefill = hasPage ? currentURL : nil
        // Suggestions come from the normal profile even when an incognito window was in front.
        app.useNormalWindow()
        commandBar.focusedSpaceID = store.focusedSpaceID
        commandBar.spaceShown = isPeek ? nil : state.targetSpaceID
        commandBar.window = isPeek ? .peek : .littleWindow
        commandBar.open(mode: hasPage ? .editURL : .newTab, prefill: prefill)
        commandBar.panelWidth = isCard ? window.frame.width - 2 * LittleMetrics.edgeInset
            : min(LittleMetrics.commandBarWidth, window.frame.width - 40)
        // Little Arc's palette is dark whatever macOS uses, the card's bar with it.
        commandPanel.appearance = isCard ? NSAppearance(named: .darkAqua) : nil
        commandHost.applyBeforeShowing()
        positionCommandPanel()
        if commandPanel.parent == nil { window.addChildWindow(commandPanel, ordered: .above) }
        commandBarOpenedAt = Date()
        commandPanel.makeKeyAndOrderFront(nil)
        observeCommandBar()
    }

    private func observeCommandBar() {
        guard !commandObserving else { return }
        commandObserving = true
        withObservationTracking {
            _ = commandBar.rowPlaces
            _ = commandBar.isOpen
        } onChange: { [weak self] in
            Task { @MainActor in
                self?.commandObserving = false
                guard let self, self.commandBar.isOpen else { return }
                self.positionCommandPanel()
                self.observeCommandBar()
            }
        }
    }

    /// Arc puts the bar's top a third of the way down the window; in the card it is the window, inside
    /// its rim, down to its rows.
    func positionCommandPanel() {
        guard let window else { return }
        let h = CommandBarView.height(forRows: commandBar.rowPlaces)
        let w = commandBar.panelWidth
        let wf = window.frame
        if isCard {
            let inset = LittleMetrics.edgeInset
            let bar = LittleCard.barFrame(height: h, in: wf, inset: inset)
            let radius = max(0, (window as? LittleWindow)?.systemCornerRadius ?? LittleMetrics.cornerRadius) - inset
            let card = CommandBarCard(top: radius, bottom: bar.fills ? radius : LittleCard.barBottomRadius)
            if commandHost.card != card { commandHost.card = card }
            commandPanel.setFrame(bar.frame, display: true)
            return
        }
        commandPanel.setFrame(NSRect(x: wf.midX - w / 2, y: wf.maxY - wf.height / 3 - h, width: w, height: h), display: true)
    }

    func hideCommandPanel() {
        if commandPanel.parent != nil { window?.removeChildWindow(commandPanel) }
        let panel = commandPanel!
        let bar = commandBar
        // Not tied to self: the window may be closing (promotion), and the panel must still go.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.09) {
            if !bar.isOpen { panel.orderOut(nil); panel.level = .floating }
        }
        guard window?.isVisible == true else { return }
        // Once the bar has closed, the toolbar it held out may go (bug-435).
        DispatchQueue.main.async { [weak self] in self?.barHoldEnded() }
        if isCard {
            // The bar closes before its row runs: a row that opens a page expands the card by then.
            DispatchQueue.main.async { [weak self] in
                guard let self, self.isCard, !self.commandBar.isOpen else { return }
                self.dismissCard()
            }
            return
        }
        // Lost to another window, the keys stay there (bug-429).
        let lostTo = commandBarLostKeysTo
        commandBarLostKeysTo = nil
        let closing: CommandBarClosing = lostTo.map { .lostKeys(to: $0) } ?? .byBar
        guard closing.barsWindowTakesKeys else { return }
        window?.makeKeyAndOrderFront(nil)
        focusPage()
    }

    /// Another app came to the front with the bar open: it stays with what was typed (bug-551, as in Arc),
    /// below the other app's windows rather than floating over them.
    private func commandBarWaitsForPesto() {
        if NSApp.isActive { commandPanel.makeKeyAndOrderFront(nil); return }
        commandPanel.waitsBehindOtherApps(over: window)
    }

    /// Pesto stopped being the active app with the bar open: it waits under the app now in front, whatever became of its
    /// keys (MainWindowController.commandBarPestoLeft).
    func commandBarPestoLeft() {
        guard commandBar.isOpen, !isCard, let panel = commandPanel, panel.isVisible, panel.level != .normal else { return }
        panel.waitsBehindOtherApps(over: window)
    }

    /// Pesto is in front again: the bar that waited takes the keys back. A click that brought Pesto back
    /// closes it, as any click outside the bar does (MainWindowController.commandBarPestoCameBack).
    func commandBarPestoCameBack() {
        guard commandBar.isOpen, !isCard, window?.isVisible == true, let panel = commandPanel else { return }
        panel.level = .floating
        if let e = NSApp.currentEvent, [.leftMouseDown, .rightMouseDown, .otherMouseDown].contains(e.type), e.window !== panel {
            commandBarLostTheKeys()
            return
        }
        if !panel.isKeyWindow { panel.makeKeyAndOrderFront(nil) }
    }

    /// The bar's panel lost the keys, or a click went past it: a click in Pesto closes the bar, another
    /// app coming to the front doesn't (CommandBarClosing).
    func commandBarLostTheKeys() {
        commandPanel.keysWent(owns: { [weak self] w in
            guard let self else { return false }
            return w === self.window?.drawnIn || w === self.popup || self.peekWindows.contains { $0 === w }
        }, finish: { [weak self] holder in
            guard let self, self.commandBar.isOpen, !self.commandPanel.isKeyWindow else { return }
            guard CommandBarClosing.closesBar(lostKeysTo: holder) else { self.commandBarWaitsForPesto(); return }
            self.commandBarLostKeysTo = holder
            self.commandBar.close()
        })
    }

    func handleCommit(_ s: Suggestion?, typed: String, mode: CommandBarMode) {
        let query = commandBar.query
        // address: what opens is an address entered, not a search; counted for the completion (bug-667).
        func open(_ url: String, address: Bool = false) {
            var url = url, entered = address
            // Another app's address opens that app, with no page (bug-604).
            switch AppLinkPrompt.openTyped(url) {
            case .load: break
            case .openApp, .refuse: return
            case .search: url = commandBar.engine.searchURL(typed); entered = false
            }
            if !isIncognito {
                store.recordQuerySelection(query: query, url: url)
                if entered { store.recordTyped(url: url, profile: state.profileID) }
            }
            navigate(url)
        }
        guard let s else {
            if typed.isEmpty { return }
            let address = SuggestionEngine.looksLikeURL(typed)
            open(address ? SuggestionEngine.urlFromInput(typed) : commandBar.engine.searchURL(typed), address: address)
            return
        }
        switch s.kind {
        case .switchToTab(let id):
            if !isIncognito { store.recordQuerySelection(query: query, url: s.url ?? "") }
            app.useNormalWindow()
            store.selectTab(id)
            app.main.showWindow(nil)
        case .archived(let id):
            app.useNormalWindow()
            store.restoreArchived(id)
            app.main.showWindow(nil)
        case .navigate:
            let address = TypedURL.navigation(typed: typed, rowURL: s.url, rowIsForTyped: typed == query)
            open(address ?? commandBar.engine.searchURL(typed), address: address != nil)
        case .search:
            open(s.url ?? commandBar.engine.searchURL(typed))
        case .history, .topDomain:
            open(s.url ?? "", address: true)
        case .command(let id):
            app.perform(id)
        case .switchSpace(let id):
            // Switching spaces in a Little Window switches its own "Open in", not the browser
            // window's space (bug-316); the next Little Window follows the window used last again.
            // A Peek's follows the window it covers, and an incognito space switches the window
            // as before.
            if isPeek || store.isIncognito(space: id) {
                store.focusSpace(id)
            } else {
                target.pick(id)
            }
            refreshTarget()
            // The card is its bar: it stays open, now opening into the space picked.
            if isCard { openCommandBar() }
        case .moveToSpace(let id):
            promote(to: id)
        case .moveToFolder, .revealFolder:
            break
        }
    }

    func navigate(_ url: String) {
        let empty = !hasPage && browser?.canGoBack == false
        expandCard()
        state.url = url
        openedURL = empty ? url : nil
        // An empty window's page is about:blank: loading over it left that entry behind the first
        // page, so Back and the swipe back went to a blank page instead of closing the window
        // (bug-495). A new page at the address starts its history there.
        if empty { replacePage(at: url) } else { browser?.loadURL(url) }
        focusPage()
    }
}
