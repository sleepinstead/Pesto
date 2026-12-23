import AppKit
import ObjectiveC

/// macOS's "Fill code … From Messages" bubble over a page's one-time-code field (bug-2219). AppKit's
/// `-[NSAutoFillHeuristicController _showOneTimeCodeAutoFillIfNecessaryForTextInputContext:view:selectedTextRect:]` gets
/// the caret's screen rect (`firstRectForCharacterRange:`) and turns it into the window coordinates SafariPlatformSupport
/// places the bubble in: it converts it from the window into the view when the view isn't flipped (Chromium's page view
/// isn't), then takes off the view's frame origin on the screen as if its superview were the window. That is right only
/// for a view at the window's bottom left, as Chrome's page is. Pesto's page sits beside the sidebar, so the bubble landed
/// one sidebar width left of the field. The caret rect itself, which IME candidates and the emoji picker use, is right.
/// For Chromium's page view the rect AppKit gets is moved by what it takes off, so the bubble lands at the caret.
@MainActor
enum OneTimeCodeAutoFillAnchor {
    private static let showSelector = NSSelectorFromString("_showOneTimeCodeAutoFillIfNecessaryForTextInputContext:view:selectedTextRect:")
    private typealias ShowIMP = @convention(c) (AnyObject, Selector, AnyObject?, NSView?, NSRect) -> Void
    private static var installed = false

    static func install() {
        guard !installed else { return }
        installed = true
        guard let cls = NSClassFromString("NSAutoFillHeuristicController"), let m = class_getInstanceMethod(cls, showSelector),
              let types = method_getTypeEncoding(m), String(cString: types) == "v64@0:8@16@24{CGRect={CGPoint=dd}{CGSize=dd}}32" else {
            PestoLog.note("one-time code AutoFill: AppKit's method changed, its bubble's place left as it is")
            return
        }
        let original = unsafeBitCast(method_getImplementation(m), to: ShowIMP.self)
        let block: @convention(block) (AnyObject, AnyObject?, NSView?, NSRect) -> Void = { controller, context, view, rect in
            let moved = view.map { v in MainActor.assumeIsolated { anchor(rect, in: v) } } ?? rect
            original(controller, showSelector, context, view, moved)
        }
        method_setImplementation(m, imp_implementationWithBlock(block))
    }

    /// `rect` (screen) as AppKit has to get it for its bubble to land on it in `view`, Chromium's page view.
    static func anchor(_ rect: NSRect, in view: NSView) -> NSRect {
        guard NSStringFromClass(type(of: view)) == "RenderWidgetHostViewCocoa" else { return rect }
        var r = view.isFlipped ? rect : view.convert(rect, to: nil)
        r.origin.x += view.frame.minX
        r.origin.y += view.frame.minY
        return r
    }

    // MARK: For tests


}
