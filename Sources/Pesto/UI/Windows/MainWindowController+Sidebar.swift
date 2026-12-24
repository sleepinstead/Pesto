import AppKit
import PestoEngine
import ObjectiveC
import SwiftUI

/// The sidebar in its window: the floating one, swipes and wheels between spaces, clicks around it.
/// Split from MainWindowController.swift so that an edit compiles this part, not all of it (docs/development.md).
extension MainWindowController {
    static let hiddenSidebarByDragKey = "hasHiddenSidebarWithGesture"

    /// Esc in the window the user made full screen, as in Arc (WindowFullscreenEscape, bug-1398): a press the page left
    /// alone, or that reached the window, shows "[⎋] again to exit full screen", and one more while that shows leaves
    /// full screen; with no page open its Esc leaves at once. A press on its
    /// way to the page (`.reachingPage`) only notes that the page has it.
    /// `true`: the press is used up.
    @discardableResult
    func escapeLeavesWindowFullscreen(_ event: NSEvent?, origin: WindowFullscreenEscape.Origin, from: String) -> Bool {
        // Arc's Exit, ⎋ unless the user gave it other keys (bug-1512).
        guard let window, let event, event.type == .keyDown, app.bindings.isExit(event) else { return false }
        let shown = WindowFullscreenEscape.Window(fullscreen: window.styleMask.contains(.fullScreen),
                                                  pageFullscreen: contentFullscreenTab != nil || pageFullscreenWindow.enteredForPage,
                                                  pageShown: browsers.visibleTabID != nil,
                                                  transitioning: fullScreenTransitioning, editingText: ownFieldHasKeys,
                                                  hintShown: toast.message?.after == WindowFullscreenEscape.againText)
        switch windowFullscreenEscape.press(at: event.timestamp, offerTime: PestoToast.visibleFor, isRepeat: event.isARepeat,
                                            origin: origin, window: shown) {
        case .notMine:
            return false
        case .ignore:
            PestoLog.note("window escape: ignored on the way in or out of full screen, \(from)")
            return true
        case .offerAgain:
            let keys = app.bindings.exitKeys ?? WindowFullscreenEscape.againKeys
            PestoLog.note("window notice: \(keys) \(WindowFullscreenEscape.againText), \(from)")
            // Arc's accessory under the hint opens Settings ▸ Shortcuts on Exit (bug-1512).
            let edit = PestoToast.Action(ExitShortcut.editTitle) { [weak self] in self?.app.showShortcutSettings(ExitShortcut.id) }
            showToast(.again(keys, WindowFullscreenEscape.againText, .fullScreen), action: edit)
            return true
        case .exitFullscreen:
            PestoLog.note("window escape: leaves full screen, \(from)")
            // The hint goes with full screen, at once as the window starts out (windowWillExitFullScreen): it would
            // stay a few seconds where the full-screen window's corner was.
            window.toggleFullScreen(nil)
            return true
        }
    }

    func holdFloatingSidebarForPopup() {
        guard floatingSidebar?.isShown == true else { return }
        floatingSidebarPopupHold = Date().addingTimeInterval(FloatingSidebarKeepOut.popupWait)
    }

    /// Settings ▸ Sidebar on the right (bug-464): the window is laid out again at once, the traffic
    /// lights with the sidebar. A hidden sidebar that is out goes home first, from the old edge.
    func moveSidebar(to side: SidebarSide) {
        floatingSidebar?.hide(animated: false)
        shell.sidebarSide = side
        shell.needsLayout = true
        shell.layoutSubtreeIfNeeded()
        (window as? PestoWindow)?.positionTrafficLights()
        PestoLog.note("sidebar on the \(side.rawValue)")
    }

    func installFloatingSidebar() {
        guard let window, floatingSidebar == nil else { return }
        let f = FloatingSidebarController(shell: shell, window: window, palette: { [weak self] in
            self.map { $0.sidebarUI.shownPalette(of: $0.focusedSpace) } ?? SpaceTheme.presets[0].palette
        }, makeBackground: { [store, sidebarUI] in
            SpaceBackgroundView(store: store, ui: sidebarUI, floating: true)
        })
        f.tintTransmission = SpaceBackground.transmission
        // bug-1277: the line around a dark floating panel can be turned off.
        // Settings ▸ General ▸ "Show the hidden sidebar without waiting" (bug-1229): no wait at the edge.
        f.revealWait = { [weak self] in
            FloatingSidebarGeometry.revealWait(atOnce: self?.app.store.settings.revealHiddenSidebarAtOnce == true)
        }
        // Also over a page in full screen, where the sidebar is out of sight (bug-315).
        // Not while Capture is up over this window's page, whose selection runs to the edge (bug-1583).
        f.capturing = { [weak self] in
            guard let self, let overlay = self.captureOverlay, overlay.isOpen else { return false }
            return overlay.parentWindow === self.window
        }
        f.sidebarHidden = { [weak self] in
            self.map { FloatingSidebarGeometry.mayReveal(sidebarShown: $0.sidebarVisible, pageFullscreen: $0.shell.contentFullscreen) } ?? false
        }
        // Also while what it opened is up: its Site Control Center, and an extension's popup that hangs
        // from it (or is on its way), which lie beside it, past where the pointer sends it away (bug-531);
        // and while the window has no tab, which holds a hidden sidebar open (SidebarPresentation, bug-483).
        f.staysShown = { [weak self, weak f] in
            // Its address being edited keeps it too: Arc's panel hanging from it (bug-691), or in place (bug-692).
            let addressOpen = (self?.commandBar.isOpen == true && self?.commandBar.compact == true)
                || (self?.shell.sidebarHost as? SidebarView)?.isEditingAddress == true
            // A tab's card on hover (TabHoverCard) lies beside it as a folder's preview does, and so does a favorite's
            // card (Gmail's inbox), which Arc keeps the sidebar out for until the pointer leaves the card too (bug-2157).
            let favoriteCard = FavoritePreviewCard.shared.hangs(from: f?.contentRoot?.window ?? f?.panelWindow)
            let keep = FloatingSidebarKeepOut(folderPreviewOpen: FolderPreviewController.shared.isOpen || TabHoverCardController.shared.isShown
                                                  || favoriteCard,
                                              siteControlsOpen: self?.siteControlCenter.isShown == true, addressOpen: addressOpen,
                                              popupAnchor: ExtensionPopupWindow.shownAnchor, panelFrame: f?.panelWindow?.frame,
                                              popupAwaitedUntil: self?.floatingSidebarPopupHold,
                                              revealedByKey: FloatingSidebarKeepOut.revealHolds(since: self?.floatingRevealedAt, now: Date(),
                                                                                                pointer: f?.pointer ?? NSEvent.mouseLocation,
                                                                                                panelFrame: f?.panelWindow?.frame),
                                              // A popover from it (Change Space Icon…'s picker) lies partly beside it (bug-1487), and so
                                              // does the narrow header's ••• (bug-1939, Arc keeps the sidebar out until it closes).
                                              // With the sidebar in the window (FloatingSidebarController.inWindow) the popover
                                              // hangs from the window instead, over the sidebar's frame.
                                              popoverOpen: FloatingSidebarKeepOut.popoverHangs(
                                                  fromPanel: Self.popoverFrames(f?.panelWindow),
                                                  fromWindow: FloatingSidebarController.inWindow ? Self.popoverFrames(self?.window) : [],
                                                  panelFrame: f?.panelWindow?.frame),
                                              // A sheet on the window (Delete Space's confirmation) keeps it under the dim (bug-1519).
                                              sheetOpen: f?.sheetUp == true,
                                              downloadShowing: self.map { $0.downloadArriving || $0.downloadLeaving || $0.listPopover?.kind == "downloads" } ?? false)
            if keep.revealedByKey == false { self?.floatingRevealedAt = nil }
            if keep.popupArrived { self?.floatingSidebarPopupHold = nil }
            // And while ⌘E's Site Control Center is on its way, until it opens from the sidebar (bug-995).
            return keep.staysOut(now: Date()) || self?.sidebarPresentation.mayRetract == false || self?.siteControlsComing == true
        }
        // A blank window holds the sidebar open, and a sheet on it leaves the sidebar out as Arc's (bug-1977).
        f.heldOpen = { [weak self] in self?.sidebarPresentation.mode == .heldOpen }
        f.didAttachPanel = { [weak self] in
            // Keep the find bar above the floating sidebar.
            self?.raiseOverlayPanels()
        }
        f.didHide = { [weak self, weak f] in
            // A folder's preview hanging from it goes with it, not back with the next reveal (bug-1527).
            // It hangs from the window the sidebar is drawn in: its panel, or the browser window with the sidebar in it.
            FolderPreviewController.shared.hostGoesAway(f?.contentRoot?.window ?? f?.panelWindow)
            // So does a favorite's card (bug-2157).
            FavoritePreviewCard.shared.hostGoesAway(f?.contentRoot?.window ?? f?.panelWindow)
            self?.floatingOpenedByKey = false
            self?.floatingRevealedAt = nil
        }
        f.install()
        floatingSidebar = f
    }

    /// A press outside the sidebar's address while it is open, which never moves the keys (bug-691, bug-692):
    /// on the floating sidebar's empty space (its panel takes the keys only when a click needs them) it
    /// closes the bar, Arc's address panel or the centred one, and the sidebar stays as the pointer
    /// says; anywhere in the sidebar's window but the field it puts the address edited in place back.
    private func sidebarAddressOutsideClick(_ event: NSEvent) {
        guard let clicked = event.window else { return }
        // Its panel, or the sidebar drawn in the browser window (bug-1927): what the press hits there is in the sidebar.
        let floating = clicked === floatingSidebar?.panelWindow || floatingSidebar?.contentRoot.map { root in
            root.window === clicked && clicked.contentView?.superview?.hitTest(event.locationInWindow)?.isDescendant(of: root) == true
        } == true
        if SidebarAddressOutsideClick.closesBar(barOpen: commandBar.isOpen, inFloatingSidebar: floating) {
            if event.type == .leftMouseDown { commandBarClosingClick.panelClosed(byMouseDownAt: event.timestamp) }
            commandBarLostKeysTo = .barsWindow
            commandBar.close()
        }
        guard let sidebar = shell.sidebarHost as? SidebarView else { return }
        let onField = sidebar.addressFrameOnScreen?.contains(clicked.convertPoint(toScreen: event.locationInWindow)) ?? false
        if SidebarAddressOutsideClick.endsEdit(editing: sidebar.isEditingAddress, inSidebarsWindow: clicked === sidebar.window, onField: onField) {
            sidebar.endAddressEditing()
        }
    }

    /// Pages and DevTools are separate Chromium child windows, and Chromium drops a
    /// click on a window that isn't key. In Chrome they share one window, so moving
    /// between the page and DevTools never costs a click: make the target key first.
    /// Only while focus is already inside this window; a click into an inactive Pesto
    /// still just activates it, like Chrome.
    func installChildClickMonitor() {
        childClickMonitor = NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown, .otherMouseDown]) { [weak self] event in
            self?.sidebarAddressOutsideClick(event)
            // A press on a Peek's card drawn in this window gives its page the keys, as making its own window key did.
            if let self, event.window === self.window, let peek = self.peeks.first(where: { $0.inWindowTakes(event) }), !peek.hasKeysInWindow { peek.focusPage() }
            guard let self, let window = self.window, let target = event.window, target.parent === window,
                  target !== self.overlayPanel, !target.isKeyWindow, target.canBecomeKey, NSApp.isActive,
                  let key = NSApp.keyWindow, key === window || key.parent === window else { return event }
            target.makeKey()
            return event
        }
        // A mouse's back and forward buttons over the sidebar switch spaces, like Arc's
        // SidebarView (bug-233); over a page they stay Chromium's history back and forward.
        // Middle-click on a sidebar tab closes it, like Arc and Chrome. Anywhere else, a page
        // included, the click goes on to whatever is under it. The row is found under the click
        // itself: a remembered hover outlived its row when the tab joined a split, and a middle
        // click inside a split pane closed that tab (bug-208).
        middleClickMonitor = NSEvent.addLocalMonitorForEvents(matching: .otherMouseUp) { [weak self] event in
            guard let self else { return event }
            if self.mouseButtonSwitchesSpace(event.buttonNumber, event) { return nil }
            guard event.buttonNumber == 2, let window = self.window, let target = event.window,
                  target === window || target.parent === window,
                  let id = SpaceListView.tabID(under: event) else { return event }
            self.middleClickClose(id)
            return nil
        }
    }

    /// What the row's hover button does: close every picked tab when this is one of them;
    /// the open pinned tab unloads and stays pinned, another pinned tab is archived.
    /// A Favorite's tile does what its menu's Close Tab does: a loaded one unloads and stays, and the tab
    /// shown before it comes back; one not loaded has nothing to close.
    private func middleClickClose(_ id: UUID) {
        if store.isFavorite(id) {
            if store.isSelected(id, window: windowID) || sidebarUI.loadedTabIDs.contains(id) {
                closeTab(id, fromItsMenu: true, asking: true)
            }
            return
        }
        let group = sidebarUI.group(for: id, in: store)
        withAnimation(.snappy(duration: 0.22, extraBounce: 0)) {
            if group.count == 1, store.isPinned(id), selectedTabID != id {
                store.archiveTab(id, reason: .manual)
            } else {
                let open = selectedTabID
                for t in group.filter({ $0 != open }) + group.filter({ $0 == open }) { closeTab(t, asking: true) }
                sidebarUI.multiSelection.subtract(group)
            }
        }
    }

    /// Two-finger swipes over the sidebar page between spaces the way Dia does
    /// (ARCUI.PageSwipeController): the sidebar strip and the window tint follow the
    /// fingers 1:1, rubber-band past the first and last space, tick a haptic detent at
    /// each page, and on release a zero-bounce spring carries the release speed onto a
    /// page. A gesture locks to one axis early, so vertical list scrolling is untouched.
    func installSwipeMonitor() {
        scrollMonitor = NSEvent.addLocalMonitorForEvents(matching: .scrollWheel) { [weak self] event in
            guard let self else { return event }
            // Any new gesture ends the last space swipe. Pages are child windows (and every
            // main window has this monitor), so a scroll that starts there never reaches the
            // phase switch below; a stale .horizontal would eat the page's momentum and
            // scrolling would stop dead the moment the fingers lift.
            if event.phase == .began || event.phase == .mayBegin {
                // A swipe whose end never came (a view took the gesture's last events) is let go
                // now, so the sidebar isn't left between two pages.
                if self.swipeTracking { self.endSpaceSwipe() }
                self.swipeAxis = .vertical
            }
            // A mouse wheel only ever scrolls.
            if !event.hasPreciseScrollingDeltas { self.listScrolled(event) }
            // The momentum tail of a space swipe belongs to the swipe, not the tab list.
            if !event.momentumPhase.isEmpty {
                if self.swipeAxis == .horizontal { return nil }
                if self.isOverSidebar(event) { self.listScrolled(event) }
                return event
            }
            // Sideways wheels and Shift + wheel page over the sidebar (bug-93, bug-925), including
            // the phase-less pixel events sent by smoothing software (bug-746), unless Swipe between spaces is off (bug-1003).
            if let dx = self.sidebarWheelLines(event) {
                return self.wheelSwitchesSpace(event, dx: dx) ? nil : event
            }
            // The floating sidebar is in its own panel (FloatingSidebarController): its swipes
            // come from that window.
            let host = self.shell.sidebarHost
            guard event.window === self.window || (event.window != nil && event.window === host.window),
                  event.hasPreciseScrollingDeltas else { return event }
            switch event.phase {
            case .mayBegin, .began:
                let overSidebar = (self.shell.sidebarVisible || self.shell.floatingSidebar) && event.window === host.window
                    && host.bounds.contains(host.convert(event.locationInWindow, from: nil))
                self.swipeAxis = overSidebar ? .undecided : .vertical
                if overSidebar { self.hideListKnobs(at: event.timestamp) }
                self.swipeX = 0
                self.swipeY = 0
                return event
            case .changed:
                switch self.swipeAxis {
                case .vertical:
                    if self.isOverSidebar(event) { self.listScrolled(event) }
                    return event
                case .undecided:
                    self.swipeX += event.scrollingDeltaX
                    self.swipeY += event.scrollingDeltaY
                    guard max(abs(self.swipeX), abs(self.swipeY)) > 6 else { return event }
                    // One space still swipes, in a floating sidebar too.
                    guard abs(self.swipeX) > abs(self.swipeY) * 1.2, self.pagesSpaces else {
                        self.swipeAxis = .vertical
                        self.listScrolled(event)
                        return event
                    }
                    self.swipeAxis = .horizontal
                    HitchMonitor.mark("swipe-begin")
                    self.beginSpaceSwipe()
                    self.trackSpaceSwipe(by: self.swipeX, at: event.timestamp)
                    return nil
                case .horizontal:
                    self.trackSpaceSwipe(by: event.scrollingDeltaX, at: event.timestamp)
                    return nil
                }
            case .ended, .cancelled:
                if self.swipeAxis != .vertical { self.showListKnobs(after: ListKnobGate.shownAfterScroll) }
                guard self.swipeAxis == .horizontal else { return event }
                self.swipeLiftTime = event.timestamp
                self.endSpaceSwipe()
                return nil
            default:
                return event
            }
        }
    }

    /// Two fingers touched over the sidebar: the knob hides, unless it already shows (bug-544).
    private func hideListKnobs(at time: TimeInterval) {
        listKnob.touched(at: time)
        guard listKnob.hidden else { return }
        swipeKnobReveal?.cancel()
        swipeKnobReveal = nil
        showKnobsAsTheGateSays()
    }

    /// Each knob as ListKnobGate says: the overlay one hidden from a touch, the legacy one for a swipe (bug-1319).
    private func showKnobsAsTheGateSays() {
        SidebarScroller.hiddenForSwipe = !listKnob.shows(legacy: false)
        SidebarScroller.legacyHiddenForSwipe = !listKnob.shows(legacy: true)
    }

    /// A list scrolled, under the fingers, by its momentum or by a wheel: its knob shows.
    private func listScrolled(_ event: NSEvent) {
        swipeKnobReveal?.cancel()
        swipeKnobReveal = nil
        listKnob.listScrolled(at: event.timestamp)
        showKnobsAsTheGateSays()
    }

    /// After `delay` seconds: by then the knob AppKit flashed at the touch has faded out.
    private func showListKnobs(after delay: TimeInterval) {
        swipeKnobReveal?.cancel()
        let work = DispatchWorkItem { [weak self] in
            self?.listKnob.reveal()
            self?.showKnobsAsTheGateSays()
        }
        swipeKnobReveal = work
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: work)
    }

    private func beginSpaceSwipe() {
        FolderPreviewController.shared.sidebarWillMove(sidebarUI)
        swipeKnobReveal?.cancel()
        swipeKnobReveal = nil
        listKnob.beganSpaceSwipe()
        showKnobsAsTheGateSays()
        swipeTracking = true
        swipeTravel = 0
        swipeSamples = []
        swipeLiftTime = nil
        swipeHaptics = PageDetentHaptics()
        sidebarUI.spaceSettleVelocity = 0

    }

    /// The lines a wheel event pages by over this window's sidebar, nil with Swipe between spaces off (bug-1003).
    private func sidebarWheelLines(_ event: NSEvent) -> CGFloat? {
        event.sidebarPagingLines(swipeOff: !store.settings.swipeBetweenSpaces)
    }

    /// Whether a sideways swipe over this window's sidebar pages between spaces (SpaceSwipeLanding.pagesSpaces).
    private var pagesSpaces: Bool {
        SpaceSwipeLanding.pagesSpaces(standalone: isStandalone, swipeOff: !store.settings.swipeBetweenSpaces)
    }

    /// The window's place among the spaces and how many there are.
    private var swipeSpaces: (index: Int, count: Int) { (store.spaceOrder.firstIndex(of: focusedSpaceID) ?? 0, store.spaceOrder.count) }

    /// A sidebar swipe's tick: a page detent (`.alignment`) or the new-space ring filling or emptying (`.generic`).
    /// Settings' "Haptic feedback when switching spaces" off, none (bug-1392).
    /// `lifted`: asked for once the fingers are off the trackpad, which then can't tap (bug-1392).
    private func performSwipeHaptic(_ pattern: NSHapticFeedbackManager.FeedbackPattern = .alignment, lifted: Bool = false) {
        guard store.settings.hapticFeedbackOnSpaceSwipe else { return }
        SidebarSwipeTick.count += 1
        if lifted { SidebarSwipeTick.lifted += 1 }
        NSHapticFeedbackManager.defaultPerformer.perform(pattern, performanceTime: .now)
    }

    /// A mouse's back or forward button released over the sidebar (Arc's SidebarView, bug-233).
    /// Returns false for any other button, or one released anywhere else.
    func mouseButtonSwitchesSpace(_ button: Int, _ event: NSEvent) -> Bool {
        guard let offset = MouseButtonSpaceSwitch.offset(buttonNumber: button), isOverSidebar(event) else { return false }
        stepSidebarPage(offset)
        return true
    }

    /// The previous or next space, as the wheel turns it; the ends don't wrap. `menu`: Spaces ▸ Previous/Next Space,
    /// which wrap where the wheel stops (WheelSpaceSwitch.menuTarget, bug-707).
    func stepSidebarPage(_ step: Int, menu: Bool = false) {
        let order = store.spaceOrder
        let index = order.firstIndex(of: focusedSpaceID) ?? 0
        guard let target = menu ? WheelSpaceSwitch.menuTarget(step: step, index: index, count: order.count)
            : WheelSpaceSwitch.target(step: step, index: index, count: order.count) else { return }
        FolderPreviewController.shared.sidebarWillMove(sidebarUI)
        store.focusSpace(order[target], window: windowID)
    }

    /// Whether `event` is over this window's sidebar, docked or floating, in a window that has
    /// spaces to switch (not a Little Window).
    private func isOverSidebar(_ event: NSEvent) -> Bool {
        let host = shell.sidebarHost
        return (shell.sidebarVisible || shell.floatingSidebar) && event.window != nil && event.window === host.window
            && host.bounds.contains(host.convert(event.locationInWindow, from: nil)) && !isStandalone
    }

    /// Whether the pointer, not the key event's window, is over this window's sidebar. A key
    /// goes to the focused page, so ⌥← from a mouse button has to be hit-tested here (bug-233).
    func pointerOverSidebar() -> Bool {
        let host = shell.sidebarHost
        guard (shell.sidebarVisible || shell.floatingSidebar), !isStandalone, let window = host.window else { return false }
        let point = window.convertPoint(fromScreen: NSEvent.mouseLocation)
        guard host.bounds.contains(host.convert(point, from: nil)) else { return false }
        return NSWindow.windowNumber(at: NSEvent.mouseLocation, belowWindowWithWindowNumber: 0) == window.windowNumber
    }

    /// Shift + wheel, or a sideways wheel, over the sidebar: past a flick the next or previous
    /// space comes in on the space change's spring (WheelSpaceSwitch). Returns false for a
    /// wheel the sidebar doesn't take.
    private func wheelSwitchesSpace(_ event: NSEvent, dx: CGFloat) -> Bool {
        guard isOverSidebar(event) else { return false }
        let step = wheelSpaceSwitch.step(dx: dx, inverted: event.isDirectionInvertedFromDevice, at: event.timestamp)
        guard step != 0 else { return true }
        stepSidebarPage(step)
        return true
    }

    func updateSpaceSwipeBackdrop() {
        let spaces = store.pagedSpaces(window: windowID)
        guard let index = spaces.firstIndex(where: { $0.id == focusedSpaceID }) else { return }
        let swipe = sidebarUI.spaceSwipe
        let other = min(spaces.count - 1, max(0, index + (swipe < 0 ? -1 : 1)))
        let progress = other == index ? 0 : min(1, abs(Double(swipe)))
        // The space the swipe leaves may show its page's colour (PageTint); the one it heads to shows its own.
        let theme = sidebarUI.shownTheme(of: spaces[index])
        let target = progress == 0 ? theme : sidebarUI.shownTheme(of: spaces[other])
        let palette = sidebarUI.shownPalette(of: spaces[index])
        let targetPalette = progress == 0 ? palette : sidebarUI.shownPalette(of: spaces[other])
        let tracking = sidebarUI.spaceSwipeTracking
        let settling = swipe == 0 && !tracking
        let velocity = sidebarUI.spaceSettleVelocity
        shell.followSpaceBackdrop(from: palette, to: targetPalette,
                                  progress: progress, settling: settling, velocity: velocity)
        floatingSidebar?.followSpaceGround(from: palette, to: targetPalette,
                                           progress: progress, tracking: tracking, settling: settling, velocity: velocity)
        (shell.sidebarHost as? SidebarView)?.followSharedFavoriteTint(
            from: spaces[index], to: spaces[other], palette: palette, target: targetPalette,
            progress: progress, settleVelocity: settling ? velocity : nil)
        shell.followEmptyCard(from: theme, to: target, progress: progress,
                              tracking: tracking, settling: settling, velocity: velocity)
    }

    private func trackSpaceSwipe(by dx: CGFloat, at time: TimeInterval) {
        let width = max(1, shell.sidebarWidth)
        swipeTravel += dx
        swipeSamples.append((time, dx))
        swipeSamples.removeAll { time - $0.time > 0.08 }
        let index = CGFloat(swipeSpaces.index)
        let first = -index, last = CGFloat(swipeSpaces.count - 1) - index
        // Content follows the fingers at Arc's pace, half a point a point (SpaceSwipeLanding.tracking, bug-1700).
        var pages = max(-1, min(1, SpaceSwipeLanding.pages(travel: swipeTravel, width: width)))
        // Rubber band past either end, with the resistance curve AppKit scroll views use.
        func band(_ x: CGFloat) -> CGFloat { 1 - 1 / (x * 0.55 + 1) }
        if pages < first { pages = first - band(first - pages) * 0.5 }
        if pages > last { pages = last + band(pages - last) * 0.5 }
        // Past the last space the list gives as Arc's does, and that overscroll brings Arc's "+" out
        // (NewSpaceSwipe). Only for a swipe that began there: one that came from the space before
        // stops on the last space, as any swipe goes one page. The fingers' travel isn't held to a page.
        var overscroll: CGFloat = 0
        if last == 0, swipeTravel < 0, NewSpaceSwipe.isOffered(standalone: isStandalone) {
            overscroll = NewSpaceSwipe.overscroll(travel: -swipeTravel, page: width)
            pages = overscroll / width
        }
        setNewSpacePull(overscroll)
        sidebarUI.spaceSwipe = pages
        // One tick as the swipe sets off toward a space, while the fingers are surely on the trackpad (bug-1392), then
        // Arc's performsPageDetentHaptics past half.
        if swipeHaptics.trackSpaceSwipe(position: pages, pages: Int(first)...Int(last)) { performSwipeHaptic() }
    }

    /// The list is `overscroll` points past the last space: Arc's tick as the ring fills, and as it
    /// empties again.
    private func setNewSpacePull(_ overscroll: CGFloat) {
        let was = NewSpaceSwipe.isActivated(overscroll: sidebarUI.newSpacePull)
        let full = NewSpaceSwipe.isActivated(overscroll: overscroll)
        sidebarUI.newSpacePull = overscroll
        if full != was { performSwipeHaptic(.generic) }
        if !full { newSpaceFullSince = nil } else if newSpaceFullSince == nil { newSpaceFullSince = CACurrentMediaTime() }
    }

    /// The fingers lift: the "+" goes back out, and if its ring had been full long enough the
    /// Create Space dialog comes in.
    private func liftNewSpacePull() {
        let overscroll = sidebarUI.newSpacePull
        guard overscroll > 0 else { return }
        let fullFor = newSpaceFullSince.map { CACurrentMediaTime() - $0 }
        newSpaceFullSince = nil
        sidebarUI.newSpacePull = 0
        let creates = NewSpaceSwipe.createsOnLift(fullFor: fullFor)
        let outcome = creates ? "New Space opens" : fullFor != nil ? "the ring was full too briefly" : "nothing"
        PestoLog.note("new space pull: lifted \(String(format: "%.1f", Double(overscroll))) pt out, \(outcome)")
        if creates {
            (shell.sidebarHost as? SidebarView)?.finishNewSpacePull()
            CATransaction.flush()
            beginSpaceCreation()
        }
    }

    private func endSpaceSwipe() {
        // The feedback follows the pager's visible offset once its settle starts.
        defer { liftNewSpacePull() }
        HitchMonitor.mark("swipe-lift")
        swipeTracking = false
        // The legacy knob the swipe hid comes back once the pages settle, whoever ended the swipe (bug-1319).
        showListKnobs(after: ListKnobGate.shownAfterScroll)
        let width = max(1, shell.sidebarWidth)
        let pages = sidebarUI.spaceSwipe
        let span = (swipeSamples.last?.time ?? 0) - (swipeSamples.first?.time ?? 0)
        let moved = swipeSamples.reduce(0) { $0 + $1.dx }
        // Pages per second; a lone sample carries no timing, so treat it as a slow lift.
        let velocity = SpaceSwipeLanding.velocity(moved: moved, span: span, width: width)
        let index = swipeSpaces.index
        let step = SpaceSwipeLanding.step(position: pages, velocity: velocity, pages: -index...max(-index, swipeSpaces.count - 1 - index))
        // The swipe ticked as it set off (bug-1392), so this one comes only when the lift lands elsewhere (a swipe given
        // up goes home), and a lifted finger may not feel it.
        if swipeHaptics.land(on: step) { performSwipeHaptic(lifted: true) }
        let remaining = CGFloat(step) - pages
        sidebarUI.spaceSettleVelocity = abs(remaining) > 0.001 ? Double(max(-4, min(12, velocity / remaining))) : 0
        // The new space becomes the strip's page at once and the swipe returns to rest; the space
        // pager and the window tint spring from where they show to the page in Core Animation
        // (SpacePagerView, PagedGradientView), so a busy main thread doesn't stop the settle.
        if step != 0 {
            var instant = Transaction()
            instant.disablesAnimations = true
            withTransaction(instant) {
                // The space first: the strip and the tint read what's left of the swipe
                // against the space shown.
                store.focusSpace(store.spaceOrder[index + step], window: windowID)
                sidebarUI.spaceSwipe = pages - CGFloat(step)
            }
        }
        // The rebase may already have written zero.
        if step == 0 || sidebarUI.spaceSwipe != 0 { sidebarUI.spaceSwipe = 0 }
        // The strip's and the tint's springs reach the render server now, before the new space's tab is shown:
        // that can hold the main thread for several frames, and a settle that waited for it stood still (bug-1069).
        CATransaction.flush()
        // Clicks and shortcuts that switch spaces later start from rest.
        DispatchQueue.main.async { [weak self] in self?.sidebarUI.spaceSettleVelocity = 0 }
    }
}

extension MainWindowController {
    /// The frames of the popovers shown from `window` (its `_NSPopoverWindow` children, the narrow header's •••, bug-1939, and
    /// the + menu, bug-1981), for FloatingSidebarKeepOut.
    static func popoverFrames(_ window: NSWindow?) -> [CGRect] {
        (window?.childWindows ?? []).filter {
            if let list = $0 as? ListPopover { return list.holdsSidebar }
            return $0.isVisible && ($0 is SidebarCreationMenuWindow || NSStringFromClass(type(of: $0)) == "_NSPopoverWindow")
        }.map(\.frame)
    }
}

/// With the floating sidebar drawn in the browser window (FloatingSidebarController.inWindow), a sheet asked from its panel
/// hangs on that window and still counts as asked from the sidebar, which stays out under the dim (bug-1519).
extension FloatingSidebarPanelBase: DialogHostingPanel {
    var dialogHost: NSWindow? { inWindowHost?.window }
}
