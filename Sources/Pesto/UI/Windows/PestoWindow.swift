import AppKit
import PestoEngine
import ObjectiveC
import QuickLookThumbnailing
import SwiftUI
import UniformTypeIdentifiers

/// Window with Arc's taller title row: the traffic lights sit 24pt from the top.
/// They are AppKit's, drawn as in Apple's apps: in colour while the window is in use, grey while it isn't (7 Dec
/// 2026, bug-1321; Arc mutes them to grey discs until hovered). See WindowLights.
final class PestoWindow: NSWindow, FloatingLightsWindow, InWindowPanelHosting {
    /// While Pesto comes forward for a press on Picture in Picture's window (bug-741), a browser window takes neither the
    /// keyboard nor main, nor do Settings and Little Windows (bug-1411): the window's overlay has the keyboard, and Pesto's
    /// windows stay behind the app in use (PictureInPictureChrome.pressed).
    static var stayBehindWhileComingForward = false
    /// The find bar drawn in this window keeps the keys from the page it searches (FindBarKeys). The page gets them first,
    /// and the bar has them back before the next event, caret and all: a new page refused them found nothing it was
    /// searched for. Under the overlays drawn in the window (InWindowPanelRoster, makeFirstResponder below).
    private func makeFirstResponderKeepingFindBar(_ responder: NSResponder?) -> Bool {
        guard let page = responder as? NSView, NSStringFromClass(type(of: page)) == "RenderWidgetHostViewCocoa",
              let had = firstResponder as? NSView, let bar = PeekInWindowHost.around(had), bar.level == .find else {
            return super.makeFirstResponder(responder)
        }
        let press = NSApp.currentEvent.map { [.leftMouseDown, .rightMouseDown, .otherMouseDown].contains($0.type) } ?? false
        // A Peek's bar is in its card, as its page is; the window's own is in neither.
        let own = PeekInWindowHost.around(page) === bar.superview as? PeekInWindowHost
        // A field's first responder is the window's editor, lent to it.
        let field = (had as? NSTextView)?.delegate as? NSTextField
        let caret = (had as? NSTextView)?.selectedRange()
        let took = super.makeFirstResponder(responder)
        guard took, FindBarKeys.barKeeps(fromItsOwnPage: own, onPress: press) else { return took }
        DispatchQueue.main.async { [weak self, weak bar, weak page, weak had, weak field] in
            guard let self, let page, self.firstResponder === page, bar?.window === self, let holder = field ?? had else { return }
            guard self.makeFirstResponder(holder), let caret, let editor = field?.currentEditor(),
                  NSMaxRange(caret) <= (editor.string as NSString).length else { return }
            editor.selectedRange = caret
        }
        return took
    }

    override var canBecomeKey: Bool { !Self.stayBehindWhileComingForward && super.canBecomeKey }
    override var canBecomeMain: Bool { !Self.stayBehindWhileComingForward && super.canBecomeMain }

    /// After every ordering of the window: orderFront, orderOut, makeKeyAndOrderFront and the rest all come through
    /// order(_:relativeTo:). The drawn shadow, which isn't attached to the window, follows it from here (bug-1693).
    var onOrdered: (() -> Void)?

    override func order(_ place: NSWindow.OrderingMode, relativeTo otherWin: Int) {
        super.order(place, relativeTo: otherWin)
        onOrdered?()
    }

    /// Esc that nothing in the window used comes here: AppKit sends cancelOperation: up from the first responder, and
    /// a rename, an Easel canvas or the Library's own views take it before the window (a field with no use for it
    /// passes it on, and keeps it: LibraryEscape). With the Spaces page's search field hidden the window itself has
    /// the keys, and Esc reached nothing that knew the Library.
    /// macOS 27 no longer turns an Esc that reaches the window's keyDown: into cancelOperation:, so with the window itself
    /// holding the keys (the Library's Spaces page) Esc left nothing (GitHub's macOS 27.0.1 virtual Mac, 8 Dec 2026:
    /// keyDown 53, no cancelOperation). The window takes that Esc here first; macOS 26 still sends cancelOperation: too,
    /// which finds the Library gone and passes it on. In the user's full screen the window's Esc comes before the
    /// Library's (bug-1398): over a page the Library still closes first, and a press the window used never goes on.
    override func keyDown(with event: NSEvent) {
        if escapeUsed(event) { return }
        super.keyDown(with: event)
    }

    override func cancelOperation(_ sender: Any?) {
        if escapeUsed(NSApp.currentEvent) { return }
        super.cancelOperation(sender)
    }

    /// Esc that nothing in the window used: the window's full screen (bug-1398), then the Library.
    private func escapeUsed(_ event: NSEvent?) -> Bool {
        guard let main = windowController as? MainWindowController else { return false }
        if main.escapeLeavesWindowFullscreen(event, origin: .window, from: "nothing in the window used it") { return true }
        return false
    }

    /// The real title bar is hidden under the content, so double-clicks on the
    /// header strip never reach AppKit's zoom handling. The SwiftUI header rows
    /// call this on a double-click of their empty parts; it performs the system
    /// "double-click a window's title bar" action from System Settings.
    func performTitleDoubleClickAction() {
        guard !styleMask.contains(.fullScreen) else { return }
        switch TitleBarDoubleClick(setting: UserDefaults.standard.string(forKey: "AppleActionOnDoubleClick")) {
        case .nothing: break
        case .minimize: miniaturize(nil)
        case .zoom: zoom(nil)
        }
    }

    /// The strip above the content card (the window's inset margin) stands in for the
    /// title bar there. It reaches 4 pt into the toolbar card, above its buttons, so a
    /// press just past the card's edge still counts. Movable-by-background only drags,
    /// and the toolbar takes a click as "edit URL", so the strip's presses are handled
    /// here: a double-click runs the title bar action, anything else drags the window.
    /// Edge to edge there is no margin, so only the 4 pt reaching into the toolbar (or the page) is left.
    /// The margin is the one Settings ▸ Pages ▸ Margin sets (Ideas bug-366, PageMargin.titleStrip).
    private var titleStripHeight: CGFloat {
        guard let shell = contentView as? ShellView else { return CGFloat(PageMargin.titleStrip(margin: PageMargin.arc, edgeToEdge: false)) }
        return CGFloat(PageMargin.titleStrip(margin: shell.pageMargin, edgeToEdge: shell.edgeToEdge))
    }

    /// Full screen is the system's to place (bug-308): no drag moves the window inside its Space,
    /// whether AppKit's own (title bar, background) or one of ours (`performDrag` from the title
    /// strip, the toolbar and the sidebar's top). Arc's full-screen window stays put the same way.
    /// The flags the sidebar sets while the pointer is over a draggable row stay as they were and
    /// apply again once the window leaves full screen.
    override var isMovable: Bool {
        get { super.isMovable && !styleMask.contains(.fullScreen) }
        set { super.isMovable = newValue }
    }

    override var isMovableByWindowBackground: Bool {
        get { super.isMovableByWindowBackground && !styleMask.contains(.fullScreen) }
        set { super.isMovableByWindowBackground = newValue }
    }

    override func performDrag(with event: NSEvent) {
        guard isMovable else { return }
        super.performDrag(with: event)
    }

    /// AppKit's screen-layout manager adjusts a window's frame on a move that takes it to another
    /// display (`_setFrameAfterMove:`, the server's report of a move, calls this): to the frame the
    /// window last had on that display, or, with none saved, to a proportional place on it. Meant
    /// for a display coming or going, it runs on a drag's moves and on its release as well, for a
    /// window an NSWindowController owns (a plain window is left alone), so the window jumped away
    /// from the pointer at each crossing, or at the release, and the offsets added up (three
    /// displays at 1x, 2x and 1x, 16 Nov 2026). Chromium's NativeWidgetMacNSWindow skips the same
    /// two callbacks while its move loop drags a tab across displays. Here the adjustment is skipped
    /// for every move the server reports, drags and their release; a display change, which comes
    /// another way, still gets AppKit's own adjustment.
    ///
    /// At a display crossing that adjustment is also what records the moved frame in AppKit. Skipped,
    /// AppKit kept the frame from before the crossing while the window was on the other display, and
    /// every menu opened away from the window: a `<select>`'s popup sat a display's width from its
    /// control (21 Nov 2026). So the frame the server reports is recorded here instead, where the
    /// window already is.
    @objc(_setFrameAfterMove:)
    func setFrameAfterMove(_ frameRect: NSRect) {
        guard let method = class_getInstanceMethod(NSWindow.self, Self.frameAfterMoveSelector) else { return }
        inFrameAfterMove = true
        skippedAdjustment = false
        typealias After = @convention(c) (NSWindow, Selector, NSRect) -> Void
        unsafeBitCast(method_getImplementation(method), to: After.self)(self, Self.frameAfterMoveSelector, frameRect)
        inFrameAfterMove = false
        if skippedAdjustment, frame != frameRect { setFrame(frameRect, display: false) }
    }

    @objc(_setFrame:fromAdjustmentToScreen:anchorIfNeeded:animate:)
    func setFrame(_ frameRect: NSRect, fromAdjustmentToScreen screen: NSScreen?, anchorIfNeeded anchor: UnsafePointer<CGPoint>?, animate: Bool) {
        if inFrameAfterMove {
            skippedAdjustment = true
            return
        }
        guard let method = class_getInstanceMethod(NSWindow.self, Self.frameAdjustmentSelector) else { return }
        typealias Adjust = @convention(c) (NSWindow, Selector, NSRect, NSScreen?, UnsafePointer<CGPoint>?, Bool) -> Void
        unsafeBitCast(method_getImplementation(method), to: Adjust.self)(self, Self.frameAdjustmentSelector, frameRect, screen, anchor, animate)
    }

    private var inFrameAfterMove = false
    private var skippedAdjustment = false
    private static let frameAfterMoveSelector = NSSelectorFromString("_setFrameAfterMove:")
    private static let frameAdjustmentSelector = NSSelectorFromString("_setFrame:fromAdjustmentToScreen:anchorIfNeeded:animate:")

    /// The press the strip above the card took, whose drags and release stay with it (TitleStripPress).
    private var stripPress = TitleStripPress()

    override func sendEvent(_ event: NSEvent) {
        // A press or key of an overlay drawn in the window (bug-1927) goes to it, as it went to the overlay's own window.
        if let panel = inWindowPanels.panel(taking: event) {
            if event.type == .keyDown, panel.takesHostedKey(event) { return }
            if event.type == .leftMouseDown { _ = stripPress.keeps(.press(takenByStrip: false)) }
            super.sendEvent(event)
            return
        }
        // A press the strip takes keeps its drags and its release from the views under it. AppKit sends a release to the
        // view that had the last press AppKit saw: after a click on the window's top edge, its own title bar, which ran a
        // double click's zoom a second time and the window went straight back (TitleStripPress).
        let stripTakesPress = event.type == .leftMouseDown && stripTakes(event)
        switch event.type {
        case .leftMouseDown: _ = stripPress.keeps(.press(takenByStrip: stripTakesPress))
        case .leftMouseDragged: if stripPress.keeps(.drag) { return }
        case .leftMouseUp: if stripPress.keeps(.release) { return }
        default: break
        }
        // The key pressed, for the Esc Chrome makes of a page's ⌘. (CommandPeriodKey, bug-1955): a page's key comes
        // here past the app's key monitors.
        if event.type == .keyDown { BrowserManager.lastKeyDown = event }
        // page goes from Chrome's application straight to this window: no local key monitor
        // sees it, and the page would make it Escape before the menu's Stop Loading.
        // The open tab switcher (⌃Tab held) has every key, a page's too, which reach here past the app's monitors (bug-1611).
        if event.type == .keyDown, (windowController as? MainWindowController)?.tabSwitcher.takesKey(event) == true { return }
        // ⌥⌘⌫ in the home page's search deletes the selected visited page, as the ⌘T bar's panel does (bug-779): the field
        // editor never turns it into a command.
        if event.type == .keyDown, SuggestionDeletion.isShortcut(keyCode: event.keyCode, modifiers: event.modifierFlags.rawValue),
           let main = windowController as? MainWindowController, main.homeShown, main.homePage.searching, main.commandBar.isOpen {
            _ = main.commandBar.delete()
            return
        }
        // Esc or a click outside a sidebar ⌃Space slid out sends it back (bug-1094); a click goes on to what it hit.
        if [.keyDown, .leftMouseDown, .rightMouseDown, .otherMouseDown].contains(event.type),
           (windowController as? MainWindowController)?.endKeyRevealIfAsked(by: event) == true { return }
        // ⌃Space's ring with the address in the sidebar has the keys; a press ends it and goes on (bug-1387).
        if [.keyDown, .leftMouseDown, .rightMouseDown, .otherMouseDown].contains(event.type),
           (windowController as? MainWindowController)?.keyRingTakes(event) == true { return }
        // ⌃⌘ and an arrow moves the focus between a split's panes. Here, before the page: with a text field of the page's
        // focused its view asks macOS's text input about the key first, which knows no such command and beeps.
        if event.type == .keyDown, (windowController as? MainWindowController)?.app.movesPaneFocusBeforePage(event) == true { return }
        if stripTakesPress {
            if event.clickCount == 2 { performTitleDoubleClickAction() } else { performDrag(with: event) }
            return
        }
        (windowController as? MainWindowController)?.activatePageForContextMenu(event)
        super.sendEvent(event)
    }

    /// Whether a left press belongs to the strip above the card (with the 4 pt of the toolbar card it reaches into).
    private func stripTakes(_ event: NSEvent) -> Bool {
        guard WindowDragRegion.allows(event, in: self), let content = contentView,
              event.locationInWindow.y >= content.bounds.height - titleStripHeight else { return false }
        return isTitleStrip(content.hitTest(content.convert(event.locationInWindow, from: nil)))
    }

    /// The sidebar, web content and native controls handle their own presses. Content
    /// fullscreen also leaves no title strip to drag.
    private func isTitleStrip(_ view: NSView?) -> Bool {
        var v = view
        while let current = v {
            if current is SidebarView || current is NSControl || current is NSTextView
                || NSStringFromClass(type(of: current)) == "WebContentsViewCocoa" { return false }
            if let shell = current as? ShellView, shell.contentFullscreen { return false }
            if current is PeekInWindowHost { return false }
            v = current.superview
        }
        return view != nil
    }

    /// Arc hides the traffic lights with the sidebar; the floating sidebar carries its
    /// own set (FloatingSidebarController). Full screen keeps them in the revealed title bar.
    var trafficLightsHidden = false {
        didSet { if trafficLightsHidden != oldValue { updateTrafficLights(animated: fadesTrafficLights && isVisible) } }
    }
    private var fadesTrafficLights = true

    /// Shown or hidden at once, without the fade: riding the sidebar's slide (⌘S), they come in from the edge with it
    /// and go once it has taken them out (TrafficLightLayout.windowButtonsRideSlide, bug-2022).
    func setTrafficLightsHidden(_ hidden: Bool, fading: Bool) {
        fadesTrafficLights = fading
        defer { fadesTrafficLights = true }
        trafficLightsHidden = hidden
    }
    private var appliedTrafficLightsHidden = false
    /// The floating sidebar is out inside the window (FloatingSidebarController.inWindow), and the window's own
    /// lights show in its top row, this far right and down of their docked place.
    var floatingLightsShift: CGSize? {
        didSet {
            guard floatingLightsShift != oldValue else { return }
            updateTrafficLights(animated: false)
            positionTrafficLights()
        }
    }

    var lightsStandOnBar: Bool { (contentView as? ShellView)?.panesShowBars == true }

    /// The frame's hover area for the lights (Option, and the ×, − and + on hover) is laid out once, where AppKit put the
    /// buttons, and never follows them: moved buttons only lit for a pointer where they used to be.
    ///
    /// `_updateMouseTracking` rebuilds it from where the buttons are now: a sidebar on the right takes them there (bug-464),
    /// and one drawn in the window (PESTO_FLAGS=sidebar=window) into its row. It runs once they have stopped moving, not on
    /// every frame of the sidebar's slide.
    private func refitLightsHoverOnceStill() {
        lightsHoverRefit?.cancel()
        let refit = DispatchWorkItem { [weak self] in
            self?.lightsHoverRefit = nil
            self?.refitLightsHover()
        }
        lightsHoverRefit = refit
        DispatchQueue.main.asyncAfter(deadline: .now() + Self.lightsStillAfter, execute: refit)
    }
    private var lightsHoverRefit: DispatchWorkItem?
    /// Longer than a frame of the slide, so the slide's moves count as one.
    private static let lightsStillAfter: TimeInterval = 0.1

    private func refitLightsHover() {
        guard let frame = contentView?.superview else { return }
        let sel = NSSelectorFromString("_updateMouseTracking")
        guard frame.responds(to: sel) else { PestoLog.note("lights hover: frame has no _updateMouseTracking"); return }
        frame.perform(sel)
    }

    /// Entering or leaving full screen changes whether the lights show (bug-308), so they are
    /// recomputed then rather than waiting for a layout pass to reach `layoutIfNeeded`.
    func fullScreenChanged() {
        leavingFullScreen = false
        updateTrafficLights(animated: false, fullScreenChanged: true)
    }

    /// AppKit announced the way out of full screen: with the sidebar hidden the lights go now, not once it has ended (bug-1175).
    func fullScreenWillExit() {
        leavingFullScreen = true
        updateTrafficLights(animated: false)
    }
    private var leavingFullScreen = false

    /// Tests (bug-1177): the window's lights shown again as it leaves full screen, as AppKit does on macOS 27 when it
    /// puts the title bar back into the window.
    static var exitShowsLightsForTests = false
    func showLightsAsAppKitDoes() {
        guard Self.exitShowsLightsForTests else { return }
        for type in [NSWindow.ButtonType.closeButton, .miniaturizeButton, .zoomButton] { standardWindowButton(type)?.isHidden = false }
    }

    private func updateTrafficLights(animated: Bool, fullScreenChanged: Bool = false) {
        let hide = TrafficLightLayout.windowButtonsHidden(sidebarHidden: trafficLightsHidden && floatingLightsShift == nil && (contentView as? ShellView)?.panesShowBars != true, fullScreen: styleMask.contains(.fullScreen),
                                                          leavingFullScreen: leavingFullScreen)
        // The end of a way into or out of full screen sets them again: AppKit can show them as it puts the title bar
        // back, and hidden as the exit started they stayed over the toolbar in the window (bug-1177).
        guard TrafficLightLayout.setsWindowButtons(hidden: hide, applied: appliedTrafficLightsHidden,
                                                   fullScreenChanged: fullScreenChanged) else { return }
        appliedTrafficLightsHidden = hide
        let buttons = [NSWindow.ButtonType.closeButton, .miniaturizeButton, .zoomButton].compactMap { standardWindowButton($0) }
        // Hidden buttons rest at alpha 1: AppKit refuses to miniaturize a window whose
        // minimize button has alpha 0 (⌘M and the floating sidebar's yellow button did nothing).
        guard animated, !(hide && buttons.allSatisfy(\.isHidden)) else {
            for b in buttons { b.alphaValue = 1; b.isHidden = hide }
            parkTrafficLights(hide)
            // Already parked, they may still be where AppKit put them back (bug-1177).
            if fullScreenChanged { positionTrafficLights() }
            return
        }
        if !hide {
            parkTrafficLights(false)
            for b in buttons where b.isHidden { b.alphaValue = 0; b.isHidden = false }
        }
        // Same timing as the sidebar's slide (ShellView.animateSidebar).
        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = SidebarMotion.fade
            for b in buttons { b.animator().alphaValue = hide ? 0 : 1 }
        } completionHandler: { [weak self] in
            guard let self, self.appliedTrafficLightsHidden == hide else { return }
            for b in buttons { b.isHidden = hide; b.alphaValue = 1 }
            if hide { self.parkTrafficLights(true) }
        }
    }

    /// Hidden lights also wait outside the window, `parkedShift` left of their spot and spaced as they
    /// were. With the sidebar hidden the toolbar's toggle and ← sit where they were, and on macOS 27.2
    /// a click on ← there did nothing or zoomed the window (bug-449; on 26 the toolbar gets it).
    /// Out of the window, hidden buttons can't take a press on any macOS.
    private var trafficLightsParked = false
    private static let parkedShift: CGFloat = 1000

    private func parkTrafficLights(_ parked: Bool) {
        guard parked != trafficLightsParked else { return }
        trafficLightsParked = parked
        positionTrafficLights()
    }

    override func layoutIfNeeded() {
        super.layoutIfNeeded()
        positionTrafficLights()
        updateTrafficLights(animated: false)
    }

    override func makeKeyAndOrderFront(_ sender: Any?) {
        super.makeKeyAndOrderFront(sender)
        positionTrafficLights()
    }

    // MARK: Overlays drawn in the window (bug-1927)

    /// The overlay panels drawn in this window (InWindowPanel), with PESTO_FLAGS=sidebar=window.
    private(set) lazy var inWindowPanels: InWindowPanelRoster = {
        let roster = InWindowPanelRoster(window: self)
        // A Peek is still a window over this one: the overlays opened meanwhile are windows too, so the ⌘T bar opened
        // from it stays over it (bug-379), and a folder's preview from the sidebar slid out over it isn't under it.
        roster.drawsOverlays = { [weak self] in (self?.windowController as? MainWindowController)?.peekOver != true }
        roster.isPage = { NSStringFromClass(type(of: $0)) == "RenderWidgetHostViewCocoa" }
        return roster
    }()

    /// With the sidebar in the window, an overlay panel added here is drawn in the window instead, as Arc's are.
    override func addChildWindow(_ childWin: NSWindow, ordered place: NSWindow.OrderingMode) {
        guard FloatingSidebarController.inWindow, inWindowPanels.add(childWin) else {
            (childWin as? InWindowPanel)?.leaveWindow()
            return super.addChildWindow(childWin, ordered: place)
        }
    }

    override func removeChildWindow(_ childWin: NSWindow) {
        guard inWindowPanels.remove(childWin) else { return super.removeChildWindow(childWin) }
    }

    override func makeFirstResponder(_ responder: NSResponder?) -> Bool {
        // The command bar and a folder's preview keep the keys first (bug-1927), then the find bar (bug-2137).
        inWindowPanels.makeFirstResponder(responder) { makeFirstResponderKeepingFindBar($0) }
    }

    override func becomeKey() {
        super.becomeKey()
        inWindowPanels.syncKeys()
    }

    override func resignKey() {
        super.resignKey()
        inWindowPanels.syncKeys()
    }

    private var systemLightsX: [Double] = []
    private var lightsMoved: [NSObjectProtocol] = []
    private var placingLights = false, lightsMovedMeanwhile = false

    deinit { lightsMoved.forEach(NotificationCenter.default.removeObserver) }

    /// Also from the shell's layout while the sidebar is on the right, where the lights go with it, and whenever AppKit moves
    /// them: it lays the title bar out again as the keys or the title change, with them in its own corner. Left to the next
    /// layout, they were drawn there for a frame (bug-2270).
    func positionTrafficLights() {
        guard !placingLights else { lightsMovedMeanwhile = true; return }
        placingLights = true
        defer { placingLights = false }
        // Moving one can make AppKit put another back meanwhile. Not for ever, should the two disagree.
        for _ in 0..<4 {
            lightsMovedMeanwhile = false
            placeTrafficLights()
            guard lightsMovedMeanwhile else { return }
        }
    }

    private func placeTrafficLights() {
        // Full screen is the system's to place, except lights still out of the window (bug-449).
        let fullScreen = styleMask.contains(.fullScreen)
        // The system's spacing between the buttons stays (20 pt on macOS 15, 23 on 26, bug-445).
        let buttons = [NSWindow.ButtonType.closeButton, .miniaturizeButton, .zoomButton].compactMap { standardWindowButton($0) }
        // In the sidebar's top row, wherever the sidebar docks (bug-464). Parked lights wait left of the
        // window whatever the side (bug-449: 1000 pt left of a right-hand sidebar's would still be inside),
        // and full screen's come back to the system's left-hand spot.
        let parked = trafficLightsParked
        // While ⌘S slides the docked sidebar they ride in its top row (bug-2022).
        let shell = contentView as? ShellView
        let offset = parked || fullScreen ? 0
            : Double(shell?.trafficLightsOffset ?? 0)
        let shift = fullScreen || parked ? .zero : (floatingLightsShift ?? .zero)
        var moved = false
        // As AppKit first spaced them: it moves them one at a time, so the gaps between them now can be anything.
        if systemLightsX.count != buttons.count {
            systemLightsX = buttons.map { Double($0.frame.minX) }
            lightsMoved = buttons.map { b in
                b.postsFrameChangedNotifications = true
                return NotificationCenter.default.addObserver(forName: NSView.frameDidChangeNotification, object: b, queue: nil) { [weak self] _ in
                    MainActor.assumeIsolated { self?.positionTrafficLights() }
                }
            }
        }
        let xs = TrafficLightLayout.originsX(system: systemLightsX, leading: TrafficLightLayout.leading + offset)
        for (b, x) in zip(buttons, xs) {
            guard let sv = b.superview else { continue }
            if fullScreen, trafficLightsParked || b.frame.minX > -Self.parkedShift / 2 { continue }
            let x = CGFloat(x) + shift.width - (parked ? Self.parkedShift : 0)
            let y = sv.bounds.height - PestoMetrics.titleRowCenter - b.frame.height / 2 - shift.height
            let target = NSPoint(x: x, y: y)
            if abs(b.frame.origin.x - target.x) > 0.5 || abs(b.frame.origin.y - target.y) > 0.5 {
                b.setFrameOrigin(target)
                moved = true
            }
        }
        // The hover goes with them once they stop (refitLightsHoverOnceStill).
        if moved { refitLightsHoverOnceStill() }
    }
}

/// A sidebar swipe's ticks (performSwipeHaptic: page detents and the new-space ring, none with Settings' "Haptic feedback
/// when switching spaces" off, bug-1392). It counts for tests, as `SidebarReorderTick` does (bug-942).
@MainActor
enum SidebarSwipeTick {
    static var count = 0
    /// Those asked for after the fingers lifted, which a Force Touch trackpad can't play (bug-1392).
    static var lifted = 0
}
