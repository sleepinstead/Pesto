import AppKit
import PestoCore
@testable import Pesto

/// Every menu that pops up in Pesto, in the look of its pop-up lists (PestoMenu), on the app's code as built
/// (Tests/harnesses/test-pesto-menu.sh). A menu runs until it closes, so the events that drive it are queued before it opens.
@main
enum PestoMenuTests {
    @MainActor static func main() {
        _ = NSApplication.shared
        NSApp.setActivationPolicy(.prohibited)
        PestoMenuHooks.install()
        PestoMenu.heedsPointer = false
        let window = NSWindow(contentRect: NSRect(x: 200, y: 200, width: 400, height: 300), styleMask: .borderless, backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.orderFrontRegardless()
        aRightClickOpensAPestoMenu(window)
        aControlClickDoesToo(window)
        textFieldsToo(window)
        theKeysReachASubmenu(window)
        aDropDownTakesItsPick(window)
        aMenuCanBeCancelled(window)
        whatAMenuShows()
        theyLetThePageThrough()
        if let folder = ProcessInfo.processInfo.environment["PESTO_MENU_SNAPSHOTS"] { snapshots(folder) }
        window.close()
        print("Pesto's menus: opened, picked and closed, passed")
    }

    /// Under the dialogs' tint a menu looked solid (the owner, 24 Dec 2026).
    @MainActor private static func theyLetThePageThrough() {
        guard !ReduceTransparency.shared.isOn else { return }
        for name in [NSAppearance.Name.darkAqua, .aqua] {
            let menu = NSMenu()
            menu.addItem(withTitle: "One", action: nil, keyEquivalent: "")
            menu.appearance = NSAppearance(named: name)
            guard let panel = MenuPanel(menu) else { preconditionFailure("no menu") }
            panel.contentView?.layoutSubtreeIfNeeded()
            panel.displayIfNeeded()
            func fills(_ v: NSView) -> [CGFloat] {
                v.updateLayer()
                return (v.layer?.backgroundColor.map { [$0.alpha] } ?? []) + v.subviews.flatMap(fills)
            }
            let palette = DialogPalette(dark: name == .darkAqua)
            let tint = panel.contentView!.subviews.first { $0 is GlassGround }.map(fills)?.last { $0 > 0 }
            precondition(tint.map { abs($0 - palette.barGlass.opacity) < 0.001 } == true, "the command bar's tint: \(tint as Any)")
        }
    }

    private final class Clicked: NSView, NSMenuDelegate {
        var log: [String] = []
        override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
        override func menu(for event: NSEvent) -> NSMenu? {
            let menu = NSMenu()
            menu.delegate = self
            menu.autoenablesItems = false
            for name in ["One", "Two", "Off", "More"] {
                let item = NSMenuItem(title: name, action: #selector(run(_:)), keyEquivalent: "")
                item.target = self
                item.isEnabled = name != "Off"
                menu.addItem(item)
            }
            let sub = NSMenu()
            sub.autoenablesItems = false
            for name in ["Inner", "Last"] { sub.addItem(withTitle: name, action: #selector(run(_:)), keyEquivalent: "").target = self }
            menu.items[3].submenu = sub
            return menu
        }
        @objc func run(_ item: NSMenuItem) { log.append(item.title) }
        func menuWillOpen(_ menu: NSMenu) { log.append("open \(PestoMenu.isOpen)") }
        func menuDidClose(_ menu: NSMenu) { log.append("closed") }
        override func willOpenMenu(_ menu: NSMenu, with event: NSEvent) { log.append("will") }
        override func didCloseMenu(_ menu: NSMenu, with event: NSEvent?) { log.append("did") }
    }

    @MainActor private static func add(_ view: NSView, to window: NSWindow) {
        window.contentView?.subviews.forEach { $0.removeFromSuperview() }
        view.frame = NSRect(x: 0, y: 0, width: 400, height: 300)
        window.contentView?.addSubview(view)
    }

    @MainActor private static func mouse(_ type: NSEvent.EventType, _ point: NSPoint, _ window: NSWindow, after: TimeInterval = 0, flags: NSEvent.ModifierFlags = []) -> NSEvent {
        NSEvent.mouseEvent(with: type, location: point, modifierFlags: flags, timestamp: 100 + after, windowNumber: window.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1)!
    }
    @MainActor private static func keys(_ codes: UInt16...) {
        for code in codes {
            NSApp.postEvent(NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [], timestamp: 200, windowNumber: 0, context: nil, characters: "", charactersIgnoringModifiers: "", isARepeat: false, keyCode: code)!, atStart: false)
        }
    }
    private static let down: UInt16 = 125, right: UInt16 = 124, left: UInt16 = 123, enter: UInt16 = 36, escape: UInt16 = 53

    /// The window behind takes what the menu didn't.
    @MainActor private static func aRightClickOpensAPestoMenu(_ window: NSWindow) {
        let view = Clicked(), at = NSPoint(x: 100, y: 250)
        add(view, to: window)
        // The click is let go at once, which leaves the menu open.
        NSApp.postEvent(mouse(.rightMouseUp, at, window, after: 0.05), atStart: false)
        keys(down, down, enter)
        window.sendEvent(mouse(.rightMouseDown, at, window))
        precondition(view.log == ["will", "open true", "closed", "Two", "did"], "\(view.log)")
        precondition(!PestoMenu.isOpen)
        // The pointer: over the second row, and a click.
        view.log = []
        let y = at.y - MenuPanelLayout.inset - 1.5 * MenuPanelLayout.row
        for (type, x) in [(NSEvent.EventType.mouseMoved, 110.0), (.mouseMoved, 120), (.leftMouseDown, 120), (.leftMouseUp, 120)] {
            NSApp.postEvent(mouse(type, NSPoint(x: x, y: y), window, after: 1), atStart: false)
        }
        window.sendEvent(mouse(.rightMouseDown, at, window))
        precondition(view.log.contains("Two"), "\(view.log)")
        // One that can't run stays put.
        view.log = []
        NSApp.postEvent(mouse(.leftMouseDown, NSPoint(x: 120, y: y - MenuPanelLayout.row), window, after: 1), atStart: false)
        NSApp.postEvent(mouse(.leftMouseUp, NSPoint(x: 120, y: y - MenuPanelLayout.row), window, after: 1), atStart: false)
        keys(escape)
        window.sendEvent(mouse(.rightMouseDown, at, window))
        precondition(view.log == ["will", "open true", "closed", "did"], "\(view.log)")
    }

    @MainActor private static func aControlClickDoesToo(_ window: NSWindow) {
        let view = Clicked()
        add(view, to: window)
        keys(down, enter)
        // Local monitors hear of events the app sends out.
        NSApp.sendEvent(mouse(.leftMouseDown, NSPoint(x: 50, y: 250), window, flags: .control))
        precondition(view.log.contains("One"), "\(view.log)")
    }

    @MainActor private static func textFieldsToo(_ window: NSWindow) {
        final class Text: NSTextView {
            var opened: [Bool] = []
            override func willOpenMenu(_ menu: NSMenu, with event: NSEvent) { opened.append(PestoMenu.isOpen) }
            override func didCloseMenu(_ menu: NSMenu, with event: NSEvent?) { opened.append(PestoMenu.isOpen) }
        }
        let text = Text(frame: .zero)
        text.string = "Pesto"
        add(text, to: window)
        keys(escape)
        window.sendEvent(mouse(.rightMouseDown, NSPoint(x: 20, y: 290), window))
        precondition(text.opened.count == 2, "a text view's menu: \(text.opened)")
    }

    @MainActor private static func theKeysReachASubmenu(_ window: NSWindow) {
        let view = Clicked()
        add(view, to: window)
        // One, Two, More (Off is passed over), into it, back out, in again and down.
        keys(down, down, down, right, left, right, down, enter)
        window.sendEvent(mouse(.rightMouseDown, NSPoint(x: 50, y: 250), window))
        precondition(view.log.contains("Last"), "\(view.log)")
    }

    @MainActor private static func aDropDownTakesItsPick(_ window: NSWindow) {
        let popup = SettingsPopup(label: "Icon size")
        popup.items = [.init(title: "Small"), .init(title: "Regular"), .init(title: "Large")]
        var picked: Int?
        popup.picked = { picked = $0 }
        add(popup, to: window)
        keys(down, down, down, enter)
        popup.press()
        precondition(picked == 2, "picked \(picked.map(String.init) ?? "nothing")")
    }

    @MainActor private static func aMenuCanBeCancelled(_ window: NSWindow) {
        let view = Clicked()
        add(view, to: window)
        let menu = NSMenu()
        menu.addItem(withTitle: "Row", action: nil, keyEquivalent: "")
        DispatchQueue.main.async { menu.cancelTracking() }
        precondition(!menu.popUp(positioning: nil, at: .zero, in: view))
        // A row's own view finds its menu, to close it (a group's colors).
        let item = NSMenuItem(title: "", action: nil, keyEquivalent: ""), inner = NSView(frame: NSRect(x: 0, y: 0, width: 200, height: 20))
        item.view = inner
        menu.addItem(item)
        DispatchQueue.main.async { inner.enclosingMenuItem?.menu?.cancelTracking() }
        precondition(!menu.popUp(positioning: nil, at: .zero, in: view))
    }

    @MainActor private static func whatAMenuShows() {
        let menu = NSMenu()
        func add(_ title: String, _ change: (NSMenuItem) -> Void = { _ in }) { change(menu.addItem(withTitle: title, action: nil, keyEquivalent: "")) }
        menu.addItem(.separator())
        add("Copy")
        add("Hidden") { $0.isHidden = true }
        add("Close") { $0.keyEquivalent = "w" }
        add("Close Others") { $0.keyEquivalent = "w"; $0.keyEquivalentModifierMask = [.command, .option]; $0.isAlternate = true }
        menu.addItem(.separator())
        precondition(MenuPanel.items(menu, flags: []).map(\.title) == ["Copy", "Close"])
        precondition(MenuPanel.items(menu, flags: .option).map(\.title) == ["Copy", "Close Others"])
    }

    /// The space's menu as the sidebar opens it, and a drop-down, for a look at them.
    @MainActor private static func snapshots(_ folder: String) {
        let store = SidebarStore(), space = store.orderedSpaces[0]
        for dark in [true, false] {
            NSApp.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
            let menu = SpaceMenu.make(spaceID: space.id, store: store, ui: SidebarUIState(), actions: SidebarActions(), anchor: NSView())!
            let choice = NSMenu()
            choice.autoenablesItems = false
            for (i, name) in ["Automatic", "Off", "Cloudflare", "Google"].enumerated() { choice.addItem(withTitle: name, action: nil, keyEquivalent: "").state = i == 2 ? .on : .off }
            for (name, menu) in [("space", menu), ("choice", choice)] {
                let panel = MenuPanel(menu)!
                panel.selected = panel.end(first: true)
                panel.setFrame(NSRect(x: 100, y: 100, width: panel.size.width, height: panel.size.height), display: true)
                let view = panel.contentView!, rep = view.bitmapImageRepForCachingDisplay(in: view.bounds)!
                view.cacheDisplay(in: view.bounds, to: rep)
                try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: folder).appendingPathComponent("\(name)-\(dark ? "dark" : "light").png"))
            }
        }
    }
}
