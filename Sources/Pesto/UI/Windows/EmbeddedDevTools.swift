import AppKit
import PestoEngine

/// A page's DevTools on the Chromium engine, laid out as Chrome lays them out in its own window: the frontend fills
/// the page's area, docked on the side it picks, and the page lies over the room it leaves (DevToolsPlaceholder),
/// so the frontend draws its own splitter, close button and dock menu.
///
/// The page is a view in its card, and a window over the card would cover it, so the frontend comes into the card
/// too, as a view under the page: one window, as in Chrome. Its views come out of the window the bridge keeps for
/// it (PestoBrowser.devToolsWindow, the DevTools window while undocked) and go back into it to undock.
@MainActor
enum EmbeddedDevTools {
    /// Holds a frontend's views in a card, under the page.
    final class Holder: NSView {
        /// The window the views came from.
        weak var home: NSWindow?
        /// The page's browser, whose frontend these are: the handle beside the page resizes DevTools through it.
        weak var browser: PestoBrowser?
        override var isFlipped: Bool { true }

        override func layout() {
            super.layout()
            for v in subviews where v.frame != bounds { v.frame = bounds }
        }
    }

    private static let holders = NSMapTable<NSWindow, Holder>.weakToStrongObjects()

    /// Whether `browser`'s DevTools go into its card: the engine's pages (not WebKit's, nor a Chrome-style page's).
    static func applies(to browser: PestoBrowser?) -> Bool {
        guard let browser else { return false }
        return browser.hostWindow == nil
    }

    /// The frontend of DevTools window `w`, in `area` right under `page` (else under all of the area's views).
    @discardableResult
    static func embed(_ w: NSWindow, in area: NSView, below page: NSView? = nil, browser: PestoBrowser? = nil) -> Holder? {
        guard let cv = w.contentView else { return nil }
        let holder = holders.object(forKey: w) ?? Holder()
        holder.home = w
        if let browser { holder.browser = browser }
        holders.setObject(holder, forKey: w)
        holder.wantsLayer = true
        if !cv.subviews.isEmpty {
            for v in cv.subviews {
                holder.addSubview(v)
                v.frame = holder.bounds
                v.autoresizingMask = [.width, .height]
            }
        }
        let anchor = page?.superview === area ? page : area.subviews.first { $0 !== holder }
        let subviews = area.subviews
        if holder.superview !== area || anchor.map({ a in
            (subviews.firstIndex(of: holder) ?? 0) > (subviews.firstIndex(of: a) ?? 0)
        }) ?? false {
            area.addSubview(holder, positioned: .below, relativeTo: anchor)
        }
        holder.isHidden = false
        // Nothing of the window shows while its views are in the card.
        if w.parent != nil { w.parent?.removeChildWindow(w) }
        if w.isVisible { w.orderOut(nil) }
        return holder
    }

    /// Out of the card it was in: the frontend's views back in their window (to undock, or for a tab no card shows).
    static func restore(_ w: NSWindow) {
        guard let holder = holders.object(forKey: w), let cv = w.contentView else { return }
        removeHandle(beside: holder)
        holder.removeFromSuperview()
        for v in holder.subviews {
            cv.addSubview(v)
            v.frame = cv.bounds
            v.autoresizingMask = [.width, .height]
        }
    }

    /// Out of the card while its tab isn't shown there; the views stay in the holder.
    static func park(_ w: NSWindow) {
        guard let holder = holders.object(forKey: w) else { return }
        removeHandle(beside: holder)
        holder.removeFromSuperview()
    }

    /// The handle goes with the frontend it stood beside (bug-1762).
    private static func removeHandle(beside holder: Holder) {
        if let area = holder.superview { handle(in: area)?.removeFromSuperview() }
    }

    static func holder(of w: NSWindow?) -> Holder? { w.flatMap { holders.object(forKey: $0) } }

    /// The holder in `area`, if a frontend is in it.
    static func holder(in area: NSView) -> Holder? { area.subviews.lazy.compactMap { $0 as? Holder }.first }

    /// The keys to the frontend of DevTools window `w`, as Chrome gives them to DevTools it shows
    /// (DevToolsFrontendCalls): docked in a card of `window`, it becomes that window's first responder; undocked into
    /// a titled window of its own, that window becomes key.
    static func giveKeys(to w: NSWindow, in window: NSWindow) {
        if let holder = holder(of: w), holder.window === window {
            if let render = EmbeddedPages.renderView(in: holder) { window.makeFirstResponder(render) }
        } else if w.isVisible, w.styleMask.contains(.titled) {
            w.makeKeyAndOrderFront(nil)
        }
    }

    /// Lays out `area`'s page views in `page` and, with a frontend in the area, the frontend over all of `page` and the
    /// page views over the room it left (`placeholder`; all of `page` until the frontend reports one).
    static func place(in area: NSView, page: NSRect, placeholder: DevToolsPlaceholder?) {
        guard let holder = holder(in: area) else {
            handle(in: area)?.removeFromSuperview()
            EmbeddedPages.place(area.subviews.filter { !($0 is DevToolsHandleView) }, in: page)
            return
        }
        if holder.frame != page { holder.frame = page }
        let pageViews = area.subviews.filter { $0 !== holder && !($0 is DevToolsHandleView) }
        let room = placeholder?.pageRect(in: page) ?? page
        // Arc's handle between the page and DevTools (bug-1762): the page gives up its share of the room to it.
        let split = DevToolsHandle.split(room: room, frontend: page)
        EmbeddedPages.place(pageViews, in: split?.page ?? room)
        placeHandle(split, in: area)
    }

    /// The handle in `area` (above the frontend), or none.
    static func handle(in area: NSView) -> DevToolsHandleView? { area.subviews.lazy.compactMap { $0 as? DevToolsHandleView }.first }

    /// The handle at `split` in `area`, above the frontend; none without a split.
    static func placeHandle(_ split: DevToolsHandle.Split?, in area: NSView) {
        guard let split else {
            handle(in: area)?.removeFromSuperview()
            return
        }
        let h = handle(in: area) ?? {
            let h = DevToolsHandleView()
            area.addSubview(h, positioned: .above, relativeTo: nil)
            return h
        }()
        if area.subviews.last !== h { area.addSubview(h, positioned: .above, relativeTo: nil) }
        let holder = holder(in: area)
        h.frontend = holder?.frame ?? .zero
        h.onResize = { [weak holder] size in holder?.browser?.executeJavaScript(resizeScript(size), inDevTools: true) }
        h.split = split
        if h.frame != split.handle { h.frame = split.handle }
    }

    /// The frontend's own call when its divider is dragged: its sidebar (DevTools) to `size` points, within its limits
    /// and remembered (AdvancedApp's root SplitWidget, which InspectorView names its owner split).
    static func resizeScript(_ size: CGFloat) -> String {
        "import('./ui/legacy/legacy.js').then(function(m){var s=m.InspectorView.InspectorView.instance().ownerSplit();"
            + "if(s)s.setSidebarSize(\(Int(size)))})"
    }
}
