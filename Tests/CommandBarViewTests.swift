import AppKit
import PestoCore
@testable import Pesto

/// The command bar's own view, off screen, on the app's code as built (Tests/harnesses/test-command-bar-view.sh): its rows line up
/// with its field, the picked one stands out and says what Return does, and it is as tall as its panel.
@main
enum CommandBarViewTests {
    private static var checks = 0
    private static func expect(_ ok: Bool, _ what: String) {
        checks += 1
        if !ok { print("FAILED: \(what)"); exit(1) }
    }

    @MainActor static func main() throws {
        _ = NSApplication.shared
        NSApp.setActivationPolicy(.prohibited)
        let store = SidebarStore(), bindings = KeyBindingRegistry.shared, favicons = FaviconCache()
        let engine = SuggestionEngine(store: store, bindings: bindings)
        favicons.store(mark(.systemRed), forKey: "red", persist: false)
        favicons.store(mark(.systemTeal), forKey: "teal", persist: false)
        for dark in [true, false] {
            for (name, query, items, pick) in lists(store) {
                let bar = CommandBarController(engine: engine, store: store)
                bar.query = query
                bar.fieldText = query
                bar.fieldTextSelected = false
                bar.fieldTextVersion = 1
                bar.result = SuggestionResult(items: items, query: query)
                bar.selectedIndex = pick
                bar.isOpen = true
                let view = CommandBarView(controller: bar, favicons: favicons)
                let size = NSSize(width: CommandBarLayout.width, height: CommandBarView.height(forRows: bar.rowPlaces))
                let window = NSWindow(contentRect: NSRect(origin: NSPoint(x: -10000, y: -10000), size: size), styleMask: [.borderless], backing: .buffered, defer: false)
                window.isReleasedWhenClosed = false
                window.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
                window.contentView = view
                view.applyBeforeShowing()
                view.layoutSubtreeIfNeeded()
                let rows = all(CommandBarRowView.self, in: view).filter { !$0.isHidden }
                expect(rows.count == min(items.count, CommandBarRowWindow.visibleRows), "\(name): five rows at most in view, each shown (\(rows.count))")
                if let last = rows.last {
                    let f = last.convert(last.bounds, to: view)
                    expect(abs(size.height - f.maxY - CommandBarLayout.inset) < 0.6, "\(name): the bar ends \(CommandBarLayout.inset) pt under its last row")
                    expect(abs(f.minX - CommandBarLayout.inset) < 0.6 && abs(size.width - f.maxX - CommandBarLayout.inset) < 0.6, "\(name): the same room at both sides")
                    let title = all(NSTextField.self, in: last)[0], field = all(NSTextField.self, in: view).first { $0.isEditable }!
                    let gap = title.convert(title.bounds, to: view).minX - field.convert(field.bounds, to: view).minX
                    expect(abs(gap) <= 2, "\(name): what is typed starts over the titles (\(gap))")
                    for field in all(NSTextField.self, in: view) where !field.isHiddenOrHasHiddenAncestor {
                        var white: CGFloat = 0
                        window.appearance!.performAsCurrentDrawingAppearance {
                            let shown = field.attributedStringValue.length > 0
                                ? field.attributedStringValue.attribute(.foregroundColor, at: field.attributedStringValue.length - 1, effectiveRange: nil) as? NSColor : nil
                            white = (shown ?? field.textColor ?? .labelColor).usingColorSpace(.deviceGray)?.whiteComponent ?? -1
                        }
                        // 22 Dec 2026: the grey words were white on the white bar.
                        expect(dark ? white > 0.5 : white < 0.5, "\(name): “\(field.stringValue)” can be read (\(white))")
                    }
                    for (i, row) in rows.enumerated() {
                        let caps = all(CommandBarKeycap.self, in: row).filter { !$0.isHidden }
                        expect(caps.contains { $0.shortcut == nil } == (i == pick), "\(name): Return is on the picked row alone (\(i))")
                        for cap in caps {
                            // 23 Dec 2026: the ↩ sat 2 pt high in its key.
                            let (off, ink) = drawn(cap)
                            expect(abs(off.x) <= 0.6 && abs(off.y) <= 0.6, "\(name): “\(cap.shortcut ?? "Return")” is in the middle of its key (\(off))")
                            // The arrow whole: cut to its alignment box it lost its top and its point, 8 pt tall.
                            if cap.shortcut == nil { expect(ink.height > 9.4 && ink.height < 12, "\(name): the whole Return arrow shows (\(ink))") }
                        }
                    }
                }
                if let folder = ProcessInfo.processInfo.environment["PESTO_BAR_SNAPSHOTS"] {
                    let image = view.bitmapImageRepForCachingDisplay(in: view.bounds)!
                    view.cacheDisplay(in: view.bounds, to: image)
                    try image.representation(using: .png, properties: [:])!
                        .write(to: URL(fileURLWithPath: folder).appendingPathComponent("bar-\(name)-\(dark ? "dark" : "light").png"))
                }
                window.close()
            }
        }
        keys(engine: engine, store: store)
        pasteAndGo()
        plusMenu(store: store)
        print("CommandBarViewTests: \(checks) checks passed")
        exit(0)
    }

    /// ⇧⌘Return searches what was typed, an address too; Paste and Go opens what was copied, not what the field holds.
    @MainActor private static func keys(engine: SuggestionEngine, store: SidebarStore) {
        let bar = CommandBarController(engine: engine, store: store)
        var opened: [(kind: String, url: String, typed: String)] = []
        bar.onCommit = { s, typed, _ in opened.append((s.map { "\($0.kind)" } ?? "typed", s?.url ?? "", typed)) }
        bar.query = "example.com"
        bar.commitSearch()
        expect(opened.last?.kind == "search" && opened.last?.url == engine.searchURL("example.com"), "⇧⌘Return searches for an address (\(opened))")
        bar.query = "half typed"
        bar.go(to: "https://example.org/")
        expect(opened.last?.kind == "typed" && opened.last?.typed == "https://example.org/", "Paste and Go opens the copied address (\(opened))")
    }

    @MainActor private static func pasteAndGo() {
        let editor = CommandFieldEditor(), board = AppDelegate.pasteboard
        guard board.name != .general else { return expect(false, "the test has a clipboard of its own") }
        var went: [String] = []
        let plain = NSMenu()
        for (title, action) in [("Copy", #selector(NSText.copy(_:))), ("Paste", #selector(NSText.paste(_:))), ("Look Up", #selector(NSText.selectAll(_:)))] {
            plain.addItem(NSMenuItem(title: title, action: action, keyEquivalent: ""))
        }
        board.clearContents()
        board.setString("https://example.org/", forType: .string)
        expect(editor.withPasteAndGo(plain) === plain, "a field that opens nothing keeps macOS's menu")
        editor.pasteAndGo = { went.append($0) }
        let menu = editor.withPasteAndGo(plain)!
        expect(menu.items.map(\.title) == ["Copy", "Paste", "Paste and Go", "Look Up"] && plain.items.count == 3, "Paste and Go is under Paste (\(menu.items.map(\.title)))")
        menu.performActionForItem(at: 2)
        expect(went == ["https://example.org/"], "it goes to what was copied (\(went))")
        board.clearContents()
        expect(editor.withPasteAndGo(plain) === plain, "with nothing copied it isn't there")
        board.releaseGlobally()
    }

    /// The dock's + opens Dia's list under its own rows, a row runs its command, and a second press closes it.
    @MainActor private static func plusMenu(store: SidebarStore) {
        let ui = SidebarUIState(), actions = SidebarActions()
        ui.windowID = store.activeWindowID
        var ran: [String] = []
        actions.performAction = { ran.append($0) }
        let window = NSWindow(contentRect: NSRect(x: -10000, y: -10000, width: 260, height: 60), styleMask: [.borderless], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        let dock = SpaceDockView(store: store, ui: ui, actions: actions)
        dock.frame = window.contentView!.bounds
        window.contentView!.addSubview(dock)
        dock.layoutSubtreeIfNeeded()
        window.orderFront(nil)
        guard let plus = all(SidebarGlyphButton.self, in: dock).first(where: { $0.accessibilityLabel() == "New" }) else { return expect(false, "the dock has its +, named for VoiceOver") }
        func open() -> ListPopover? { window.childWindows?.compactMap { $0 as? ListPopover }.first { !$0.isClosing } }
        _ = plus.accessibilityPerformPress()
        guard let menu = open() else { return expect(false, "+ opens the list") }
        let words = all(NSTextField.self, in: menu.contentView!).map(\.stringValue)
        expect(["New Tab", "New Split", "New Folder", "New Note", "New Space"].allSatisfy(words.contains), "the list has what + makes (\(words))")
        guard let list = all(ListPopoverView.self, in: menu.contentView!.superview ?? menu.contentView!).first else { return expect(false, "the list's view") }
        list.doCommand(by: #selector(NSResponder.insertNewline(_:)))
        expect(ran == ["newTab"] && open() == nil, "Return makes a tab and closes the list (\(ran))")
        _ = plus.accessibilityPerformPress()
        expect(open() != nil, "+ opens it again")
        _ = plus.accessibilityPerformPress()
        expect(open() == nil, "a second press closes it")
        // The pointer's clicks, through the app's event queue: the open list keeps the mouse-down, the button still gets the up.
        let at = plus.convert(NSPoint(x: plus.bounds.midX, y: plus.bounds.midY), to: nil)
        for (n, shown) in [true, false, true, false].enumerated() {
            click(at, in: window)
            expect((open() != nil) == shown, "click \(n + 1) on + leaves its list \(shown ? "open" : "closed")")
        }
        window.close()
    }

    /// A press and release at a point of the window, as AppKit routes the pointer's.
    @MainActor private static func click(_ at: NSPoint, in window: NSWindow) {
        for type in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
            NSApp.postEvent(NSEvent.mouseEvent(with: type, location: at, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
                                               windowNumber: window.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1)!, atStart: false)
            while let e = NSApp.nextEvent(matching: .any, until: Date(timeIntervalSinceNow: 0.05), inMode: .default, dequeue: true) { NSApp.sendEvent(e) }
        }
    }

    @MainActor private static func lists(_ store: SidebarStore) -> [(String, String, [Suggestion], Int)] {
        func row(_ kind: SuggestionKind, _ title: String, url: String? = nil, icon: String? = nil, symbol: String? = nil, subtitle: String = "", trailing: String? = nil) -> Suggestion {
            Suggestion(id: title, kind: kind, title: title, subtitle: subtitle, url: url, faviconKey: icon, symbol: symbol, trailing: trailing, score: 0)
        }
        let command = row(.command("newWindow"), "New Window", symbol: "macwindow", trailing: "⌘N")
        return [
            ("empty", "", [], 0),
            ("tabs", "", [
                row(.switchToTab(UUID()), "Apple Developer Documentation", url: "https://developer.apple.com/documentation", icon: "red", trailing: "Switch to Tab"),
                row(.switchToTab(UUID()), "Example Domain", url: "https://example.com/", trailing: "Switch to Tab"),
                row(.archived(UUID()), "The browser that puts you first", url: "https://brave.com", icon: "teal", subtitle: "Archived 8 min. ago", trailing: "Restore"),
            ], 0),
            ("typed", "swift", [
                row(.search, "swift", url: "https://www.google.com/search?q=swift", symbol: "magnifyingglass"),
                row(.switchToTab(UUID()), "Swift.org", url: "https://www.swift.org/", icon: "red", trailing: "Switch to Tab"),
                command,
                row(.search, "swift playgrounds", url: "https://www.google.com/search?q=swift+playgrounds", symbol: "magnifyingglass"),
                row(.topDomain, "Swift: a title much longer than the room there is for it in the bar, which ends in dots", url: "https://developer.apple.com/swift/", icon: "teal"),
                row(.search, "swift 6", url: "https://www.google.com/search?q=swift+6", symbol: "magnifyingglass"),
            ], 1),
        ]
    }

    /// How far the middle of what is drawn on the key is from the key's own middle, and its size, in points.
    @MainActor private static func drawn(_ cap: CommandBarKeycap) -> (off: CGPoint, size: CGSize) {
        cap.layoutSubtreeIfNeeded()
        let image = cap.bitmapImageRepForCachingDisplay(in: cap.bounds)!
        cap.cacheDisplay(in: cap.bounds, to: image)
        let k = CGFloat(image.pixelsWide) / cap.bounds.width
        let face = image.colorAt(x: Int(3 * k), y: image.pixelsHigh / 2)!.alphaComponent
        var x0 = Int.max, x1 = 0, y0 = Int.max, y1 = 0
        for y in 0..<image.pixelsHigh {
            for x in Int(3 * k)..<image.pixelsWide - Int(3 * k) where (image.colorAt(x: x, y: y)?.alphaComponent ?? 0) > face + 0.25 {
                x0 = min(x0, x); x1 = max(x1, x); y0 = min(y0, y); y1 = max(y1, y)
            }
        }
        return (CGPoint(x: (CGFloat(x0 + x1 + 1) - CGFloat(image.pixelsWide)) / 2 / k, y: (CGFloat(y0 + y1 + 1) - CGFloat(image.pixelsHigh)) / 2 / k),
                CGSize(width: CGFloat(x1 - x0 + 1) / k, height: CGFloat(y1 - y0 + 1) / k))
    }

    private static func mark(_ color: NSColor) -> NSImage {
        NSImage(size: NSSize(width: 32, height: 32), flipped: false) { color.setFill(); NSBezierPath(roundedRect: $0, xRadius: 8, yRadius: 8).fill(); return true }
    }

    private static func all<V: NSView>(_ type: V.Type, in view: NSView) -> [V] {
        view.subviews.flatMap { ($0 as? V).map { [$0] } ?? [] + all(type, in: $0) }
    }
}
