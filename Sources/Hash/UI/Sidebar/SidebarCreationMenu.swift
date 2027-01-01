import AppKit

/// The history menu's colours: Dia's list panel's, solid.
struct SidebarCreationMenuColors {
    var isDark = true
    var fill: NSColor { isDark ? NSColor(srgbRed: 0.145, green: 0.147, blue: 0.153, alpha: 1) : .white }
    var hover: NSColor { ink.withAlphaComponent(isDark ? 0.09 : 0.06) }
    /// Titles and glyphs: white in Dark mode, black in Light.
    var ink: NSColor { isDark ? .white : NSColor(white: 0, alpha: 0.85) }
}

/// A view an ArcMenu window shows: Back and Forward's history (bug-416).
@MainActor
protocol ArcMenuContent: NSView {
    /// The tail's x in the view.
    var arrowX: CGFloat { get set }
    func animate(opening: Bool, delegate: CAAnimationDelegate?)
    /// Arrows, Return and Escape; false lets the key through to the browser.
    func handleKey(_ event: NSEvent) -> Bool
}

/// ArcMenu's open and close: from 95 % about the tail's tip, 100 ms scale and 50 ms fade in, 70 ms out.
@MainActor
enum ArcMenuMotion {
    /// `tip` is the pivot for the layer transform.
    static func animate(_ view: NSView, tip: CGPoint, opening: Bool, delegate: CAAnimationDelegate?) {
        guard let layer = view.layer else { return }
        let x = tip.x - view.bounds.width * layer.anchorPoint.x
        let y = tip.y - view.bounds.height * layer.anchorPoint.y
        var small = CATransform3DMakeTranslation(x, y, 0)
        small = CATransform3DScale(small, 0.95, 0.95, 1)
        small = CATransform3DTranslate(small, -x, -y, 0)
        let oldScale = layer.animation(forKey: "creationMenuTransform") as? CABasicAnimation
        let oldFade = layer.animation(forKey: "creationMenuOpacity") as? CABasicAnimation
        let presented = layer.presentation()
        let fromTransform = presented?.transform ?? (oldScale?.fromValue as? NSValue)?.caTransform3DValue ?? layer.transform
        let fromOpacity = presented?.opacity ?? (oldFade?.fromValue as? NSNumber)?.floatValue ?? layer.opacity
        let targetTransform = opening ? CATransform3DIdentity : small
        let targetOpacity: Float = opening ? 1 : 0
        let timing = CAMediaTimingFunction(controlPoints: 0.215, 0.61, 0.355, 1)
        let scale = CABasicAnimation(keyPath: "transform")
        scale.fromValue = NSValue(caTransform3D: opening ? small : fromTransform)
        scale.toValue = NSValue(caTransform3D: targetTransform)
        scale.duration = opening ? 0.1 : 0.07
        scale.timingFunction = timing
        let fade = CABasicAnimation(keyPath: "opacity")
        fade.fromValue = opening ? 0 : fromOpacity
        fade.toValue = targetOpacity
        fade.duration = opening ? 0.05 : 0.07
        fade.timingFunction = timing
        fade.delegate = delegate
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        layer.transform = targetTransform
        layer.opacity = targetOpacity
        layer.add(scale, forKey: "creationMenuTransform")
        layer.add(fade, forKey: "creationMenuOpacity")
        CATransaction.commit()
    }
}

@MainActor
final class SidebarCreationMenuController {
    private var panel: SidebarCreationMenuWindow?
    private var localMonitor: Any?
    private var globalMonitor: Any?
    private var observers: [NSObjectProtocol] = []
    private var onOpenChange: ((Bool) -> Void)?

    var isOpen: Bool { panel != nil }
    /// What is showing and the button it hangs from (debug readouts).
    var content: NSView? { panel?.contentView }
    private(set) weak var anchor: NSView?

    /// Shows `menu` at `frame` (screen) as a child of `anchor`'s window. `anchorTakesClicks`: a left
    /// click on the anchor goes to it (the + toggles its menu); otherwise any click on the anchor
    /// only closes the menu, as a click outside a menu does.
    /// `systemShadow`: the window's own shadow (the + menu); false when the menu draws its own.
    /// Wait for an actual move by default: a held history button can trigger `willMove` while the window stays put.
    func present(_ menu: NSView & ArcMenuContent, frame: NSRect, from anchor: NSView, anchorTakesClicks: Bool = false,
                 systemShadow: Bool = true, parentMoveNotification: Notification.Name = NSWindow.didMoveNotification,
                 onOpenChange: ((Bool) -> Void)? = nil) {
        close(animated: false)
        guard let parent = anchor.window else { return }
        let popup = SidebarCreationMenuWindow(contentRect: frame, styleMask: .borderless, backing: .buffered, defer: false)
        popup.backgroundColor = .clear
        popup.isOpaque = false
        popup.hasShadow = systemShadow
        popup.isReleasedWhenClosed = false
        popup.hidesOnDeactivate = false
        popup.animationBehavior = .default
        popup.collectionBehavior = [.fullScreenAuxiliary, .moveToActiveSpace]
        popup.contentView = menu
        panel = popup
        self.anchor = anchor
        self.onOpenChange = onOpenChange
        menu.layoutSubtreeIfNeeded()
        menu.animate(opening: true, delegate: nil)
        parent.addChildWindow(popup, ordered: .above)
        popup.makeKeyAndOrderFront(nil)
        popup.makeFirstResponder(menu)
        onOpenChange?(true)
        localMonitor = NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown, .otherMouseDown, .keyDown]) { [weak self, weak popup, weak anchor] event in
            guard let self, let popup else { return event }
            if event.type == .keyDown {
                if menu.handleKey(event) { return nil }
                self.close()
            } else if event.window !== popup {
                let overAnchor = event.window === parent
                    && anchor.map { $0.bounds.contains($0.convert(event.locationInWindow, from: nil)) } == true
                if overAnchor, !anchorTakesClicks { self.close(); return nil }
                if overAnchor, event.type == .leftMouseDown { return event }
                self.close()
            }
            return event
        }
        // A click in another app closes it, as in Arc. Not in a test copy behind other apps (HASH_TEST_BACKGROUND):
        // those clicks are the person's at the Mac, never meant for it, and closed a test's menu mid-test.
        if ProcessInfo.processInfo.environment["HASH_TEST_BACKGROUND"] != "1" {
            globalMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown, .otherMouseDown]) { [weak self] _ in
                MainActor.assumeIsolated { self?.close() }
            }
        }
        let center = NotificationCenter.default
        for name in [NSWindow.willCloseNotification, parentMoveNotification, NSWindow.didResizeNotification] {
            observers.append(center.addObserver(forName: name, object: parent, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.close(animated: false) }
            })
        }
        observers.append(center.addObserver(forName: NSApplication.didResignActiveNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.close() }
        })
    }

    func close(animated: Bool = true) {
        guard let popup = panel else { return }
        panel = nil
        if let localMonitor { NSEvent.removeMonitor(localMonitor) }
        if let globalMonitor { NSEvent.removeMonitor(globalMonitor) }
        localMonitor = nil
        globalMonitor = nil
        observers.forEach(NotificationCenter.default.removeObserver)
        observers.removeAll()
        let parent = popup.parent
        let wasKey = popup.isKeyWindow
        popup.dismiss(animated: animated)
        if wasKey { parent?.makeKey() }
        let done = onOpenChange
        onOpenChange = nil
        done?(false)
    }
}

/// The + menu's window, and the Arc menus SidebarCreationMenuController presents: a floating sidebar stays out while one
/// hangs from it (bug-1981).
final class SidebarCreationMenuWindow: NSWindow, CAAnimationDelegate {
    private var isDismissing = false

    override var canBecomeKey: Bool { !isDismissing }
    override var canBecomeMain: Bool { false }

    func dismiss(animated: Bool) {
        ignoresMouseEvents = true
        guard animated, let menu = contentView as? ArcMenuContent, menu.layer != nil else {
            finishDismissal()
            return
        }
        isDismissing = true
        menu.animate(opening: false, delegate: self)
    }

    func animationDidStop(_ animation: CAAnimation, finished flag: Bool) {
        if isDismissing { finishDismissal() }
    }

    private func finishDismissal() {
        isDismissing = false
        contentView?.layer?.removeAnimation(forKey: "creationMenuTransform")
        contentView?.layer?.removeAnimation(forKey: "creationMenuOpacity")
        parent?.removeChildWindow(self)
        orderOut(nil)
    }
}
