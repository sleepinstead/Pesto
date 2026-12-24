import AppKit
import PestoCore

/// Sends every menu that pops up in Pesto, a page's too, to `PestoMenu`. The menu bar's stay macOS's own. AppKit has no hook
/// for this, so its public ways to open a menu are swapped once, before any window is there.
@MainActor
enum PestoMenuHooks {
    private static let installation: Void = {
        let menus: AnyClass = object_getClass(NSMenu.self)!
        swap(menus, #selector(NSMenu.popUpContextMenu(_:with:for:)), #selector(NSMenu.pestoContextMenu(_:with:for:)))
        swap(menus, #selector(NSMenu.popUpContextMenu(_:with:for:with:)), #selector(NSMenu.pestoContextMenu(_:with:for:font:)))
        swap(NSMenu.self, #selector(NSMenu.popUp(positioning:at:in:)), #selector(NSMenu.pestoPopUp(positioning:at:in:)))
        swap(NSMenu.self, #selector(NSMenu.cancelTracking), #selector(NSMenu.pestoCancelTracking))
        swap(NSMenu.self, #selector(NSMenu.cancelTrackingWithoutAnimation), #selector(NSMenu.pestoCancelTrackingWithoutAnimation))
        // A right click asks the view for its menu; text views have their own way of doing it.
        swap(NSView.self, #selector(NSView.rightMouseDown(with:)), #selector(NSView.pestoRightMouseDown(with:)))
        swap(NSTextView.self, #selector(NSTextView.rightMouseDown(with:)), #selector(NSTextView.pestoTextRightMouseDown(with:)))
        // A row's own view closes the menu through its item (a group's colors).
        swap(NSView.self, #selector(getter: NSView.enclosingMenuItem), #selector(NSView.pestoEnclosingMenuItem))
        // The window asks for a ⌃-click's menu, before the view hears of the click.
        _ = NSEvent.addLocalMonitorForEvents(matching: .leftMouseDown) { e in
            MainActor.assumeIsolated { controlClicked(e) ? nil : e }
        }
    }()

    static func install() { _ = installation }

    /// Swaps two of a class's methods, giving it one of its own first where it only inherits it.
    private static func swap(_ type: AnyClass, _ old: Selector, _ new: Selector) {
        guard let was = class_getInstanceMethod(type, old), let now = class_getInstanceMethod(type, new) else { return }
        if class_addMethod(type, old, method_getImplementation(now), method_getTypeEncoding(now)) {
            class_replaceMethod(type, new, method_getImplementation(was), method_getTypeEncoding(was))
        } else {
            method_exchangeImplementations(was, now)
        }
    }

    private static func controlClicked(_ e: NSEvent) -> Bool {
        guard e.modifierFlags.contains(.control), let window = e.window, let content = window.contentView, let frame = content.superview,
              let view = frame.hitTest(frame.convert(e.locationInWindow, from: nil)), window.isKeyWindow || view.acceptsFirstMouse(for: e) else { return false }
        return open(view.menu(for: e), with: e, for: view)
    }

    /// False when there is no menu to open.
    static func open(_ menu: NSMenu?, with e: NSEvent, for view: NSView) -> Bool {
        guard let menu else { return false }
        view.willOpenMenu(menu, with: e)
        let at = view.window?.convertPoint(toScreen: e.locationInWindow) ?? e.locationInWindow
        PestoMenu.show(menu, at: at, event: e)
        view.didCloseMenu(menu, with: NSApp.currentEvent)
        return true
    }
}

private extension NSMenu {
    @objc dynamic class func pestoContextMenu(_ menu: NSMenu, with event: NSEvent, for view: NSView) {
        _ = MainActor.assumeIsolated { PestoMenuHooks.open(menu, with: event, for: view) }
    }
    @objc dynamic class func pestoContextMenu(_ menu: NSMenu, with event: NSEvent, for view: NSView, font: NSFont?) {
        _ = MainActor.assumeIsolated { PestoMenuHooks.open(menu, with: event, for: view) }
    }
    @objc dynamic func pestoPopUp(positioning item: NSMenuItem?, at point: NSPoint, in view: NSView?) -> Bool {
        MainActor.assumeIsolated {
            let at = view.flatMap { v in v.window?.convertPoint(toScreen: v.convert(point, to: nil)) } ?? point
            return PestoMenu.show(self, at: at, over: item)
        }
    }
    @objc dynamic func pestoCancelTracking() { if !MainActor.assumeIsolated({ PestoMenu.cancel(self) }) { pestoCancelTracking() } }
    @objc dynamic func pestoCancelTrackingWithoutAnimation() { if !MainActor.assumeIsolated({ PestoMenu.cancel(self) }) { pestoCancelTrackingWithoutAnimation() } }
}

private extension NSView {
    @objc dynamic func pestoEnclosingMenuItem() -> NSMenuItem? {
        if let item = pestoEnclosingMenuItem() { return item }
        return MainActor.assumeIsolated { sequence(first: self as NSView, next: \.superview).lazy.compactMap { ($0 as? MenuRowView)?.item }.first }
    }
    @objc dynamic func pestoRightMouseDown(with event: NSEvent) {
        // Without a menu of its own the click goes on to the view around it.
        if !PestoMenuHooks.open(menu(for: event), with: event, for: self) { pestoRightMouseDown(with: event) }
    }
}

private extension NSTextView {
    @objc dynamic func pestoTextRightMouseDown(with event: NSEvent) {
        if acceptsFirstResponder, window?.firstResponder !== self { window?.makeFirstResponder(self) }
        if !PestoMenuHooks.open(menu(for: event), with: event, for: self) { pestoTextRightMouseDown(with: event) }
    }
}
