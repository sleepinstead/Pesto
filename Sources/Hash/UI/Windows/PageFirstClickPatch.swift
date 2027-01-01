import AppKit
import ObjectiveC

/// PageFirstClick's AppKit side (the rule is HashCore's): Chromium's page view (RenderWidgetHostViewCocoa) gets
/// `acceptsFirstMouse:` replaced once, so the click that brings Hash forward from behind another app only does that, as
/// in Arc (bug-947). Any other click gets Chromium's own answer.
@MainActor
enum PageFirstClickPatch {
    private static var installed = false
    /// When Hash last became active, on the uptime clock NSEvent.timestamp uses.
    nonisolated(unsafe) private static var activatedAt: Double?
    private typealias FirstMouseIMP = @convention(c) (AnyObject, Selector, NSEvent?) -> Bool

    /// Whether `event`, a click a view of Hash's was handed, is the one that brought Hash forward from behind another app
    /// (PageFirstClick, bug-1015). A view that doesn't take the first mouse only gets that click once macOS has made Hash
    /// active, so it is the click made no later than that moment. A click handed over while Hash isn't active is left alone.
    static func broughtHashForward(_ event: NSEvent) -> Bool {
        NSApp.isActive && PageFirstClick.broughtHashForward(hashIsActive: true, clickedAt: event.timestamp, activatedAt: activatedAt)
    }

    /// Whether the click a view is asked to take first (`acceptsFirstMouse`) is the one bringing Hash forward: Hash isn't
    /// active yet, or became active for it. One made while another of Hash's windows has the keys, a Peek's, isn't (bug-1124).
    static func bringsHashForward(_ event: NSEvent?) -> Bool {
        PageFirstClick.broughtHashForward(hashIsActive: NSApp.isActive,
                                         clickedAt: event?.timestamp ?? ProcessInfo.processInfo.systemUptime, activatedAt: activatedAt)
    }

    static func install() {
        guard !installed else { return }
        installed = true
        NotificationCenter.default.addObserver(forName: NSApplication.didBecomeActiveNotification, object: nil, queue: nil) { _ in
            activatedAt = ProcessInfo.processInfo.systemUptime
        }
        let sel = #selector(NSView.acceptsFirstMouse(for:))
        guard let cls = NSClassFromString("RenderWidgetHostViewCocoa"), let method = class_getInstanceMethod(cls, sel),
              let types = method_getTypeEncoding(method) else {
            return HashLog.note("page first click: no RenderWidgetHostViewCocoa to answer for")
        }
        let chromium = unsafeBitCast(method_getImplementation(method), to: FirstMouseIMP.self)
        let block: @convention(block) (AnyObject, NSEvent?) -> Bool = { view, event in
            let answer = chromium(view, sel, event)
            guard Thread.isMainThread else { return answer }
            return MainActor.assumeIsolated {
                return PageFirstClick.reachesPage(hashIsActive: NSApp.isActive, clickedAt: event?.timestamp, activatedAt: activatedAt,
                                                  chromiumAnswer: answer)
            }
        }
        // Replaces the class's own, or adds one over the inherited (whose code `chromium` holds).
        class_replaceMethod(cls, sel, imp_implementationWithBlock(block), types)
    }
}
