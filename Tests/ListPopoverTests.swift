import AppKit

/// Pesto's pop-up lists drawn off screen, against Dia's search menu (2x screenshot, 22 Dec 2026; ListPanelLayout).
@main
enum ListPopoverTests {
    private static var checks = 0

    private static func expect(_ condition: Bool, _ message: String) {
        checks += 1
        guard condition else {
            FileHandle.standardError.write("FAIL: \(message)\n".data(using: .utf8)!)
            exit(1)
        }
    }

    @MainActor
    static func main() throws {
        _ = NSApplication.shared
        NSApp.setActivationPolicy(.prohibited)
        for dark in [true, false] {
            let (window, list, image) = draw(dark: dark)
            sizes(list)
            colours(image, dark: dark)
            if let folder = ProcessInfo.processInfo.environment["PESTO_LIST_SNAPSHOTS"] {
                try image.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: folder).appendingPathComponent(dark ? "search-dark.png" : "search-light.png"))
            }
            window.close()
        }
        siteMarksShowOnTheirGround()
        try menuOfCommands()
        closesUnderADialog()
        closesOnEscapeAnywhere()
        opensByItself()
        print("ListPopoverTests: \(checks) checks passed")
    }

    /// GitHub's black mark on a dark list, and its white one on a light list, are drawn by their shape (bug-2299); an icon
    /// with a colour stays as it is. The rows are made before the list has a window, whose light or dark counts.
    @MainActor
    private static func siteMarksShowOnTheirGround() {
        func mark(_ color: NSColor) -> NSImage {
            NSImage(size: NSSize(width: 32, height: 32), flipped: false) { color.setFill(); NSBezierPath(ovalIn: $0.insetBy(dx: 4, dy: 4)).fill(); return true }
        }
        for dark in [true, false] {
            let list = ListPopoverView(width: ListPanelLayout.width, search: ("Search", ""))
            list.set([mark(.black), mark(.white), mark(.systemRed)].enumerated().map { .init(title: "\($0.offset)", icon: $0.element) { false } }, keepingSelection: false)
            let window = NSWindow(contentRect: NSRect(x: -10000, y: -10000, width: list.width, height: list.wantedHeight), styleMask: [.borderless], backing: .buffered, defer: false)
            window.isReleasedWhenClosed = false
            window.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
            window.contentView = list
            list.layoutSubtreeIfNeeded()
            func icons(_ v: NSView) -> [NSImageView] { v.subviews.flatMap { ($0 as? NSImageView).map { [$0] } ?? icons($0) } }
            let tinted = icons(list).filter { $0.frame.width == 16 && $0.image?.size.width == 32 }.map { $0.image?.isTemplate == true }
            expect(tinted == [dark, !dark, false], "site marks on \(dark ? "dark" : "light"): \(tinted)")
            window.close()
        }
    }

    private static func diaRows() -> [ListPopover.Row] {
        func item(_ t: String, _ s: String, _ end: ListPopover.Trailing = .none) -> ListPopover.Row { .init(title: t, symbol: s, trailing: end) { false } }
        return [.heading("Open Tabs"), item("lootera", "globe"), item("tatad tatad", "globe"), item("New Tab", "circle.fill"), item("MCA", "globe"), item("MCA (1)", "globe"),
                item("Show All", "ellipsis", .chevron),
                .heading("Recently Closed"), item("The Concept of Booth’s Algorithm", "globe"), item("Crunch · Free moodboard app for Mac", "globe"),
                item("Course: 2025CSET202: Engineering Reports and more", "globe"), item("Improve Native Mac App Request", "globe"),
                item("example/pesto: The open-source Arc replacement", "globe"), item("Window", "macwindow", .chevron), item("Show More", "ellipsis", .chevron),
                .separator, item("Downloads", "arrow.down.circle", .chevron), item("History", "clock", .chevron), item("Bookmarks", "bookmark", .chevron)]
    }

    @MainActor
    private static func draw(dark: Bool) -> (NSWindow, ListPopoverView, NSBitmapImageRep) {
        let list = ListPopoverView(width: ListPanelLayout.width, search: ("Search", "⇧⌘A"))
        list.set(diaRows(), keepingSelection: false)
        let window = NSWindow(contentRect: NSRect(x: -10000, y: -10000, width: list.width, height: list.wantedHeight), styleMask: [.borderless], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
        window.colorSpace = .sRGB
        window.backgroundColor = dark ? NSColor(srgbRed: 0.13, green: 0.137, blue: 0.153, alpha: 1) : .white
        window.contentView = list
        list.layoutSubtreeIfNeeded()
        let image = list.bitmapImageRepForCachingDisplay(in: list.bounds)!
        list.cacheDisplay(in: list.bounds, to: image)
        return (window, list, image)
    }

    @MainActor
    private static func sizes(_ list: ListPopoverView) {
        expect(abs(list.wantedHeight - 709.6) < 1.5, "Dia's rows make a panel as tall as Dia's (\(list.wantedHeight))")
        expect(list.width == 334, "the panel is as wide as Dia's")
    }

    /// The picked row is only a little lighter than the panel, and there is a line above the links but none under the field.
    @MainActor
    private static func colours(_ image: NSBitmapImageRep, dark: Bool) {
        let k = CGFloat(image.pixelsWide) / ListPanelLayout.width
        func white(_ x: CGFloat, _ y: CGFloat) -> CGFloat {
            guard let c = image.colorAt(x: Int(x * k), y: Int(y * k))?.usingColorSpace(.sRGB) else { return -1 }
            return (c.redComponent + c.greenComponent + c.blueComponent) / 3 * 255
        }
        let panel = white(200, 60), picked = white(200, 80)
        expect(abs(picked - panel) > 4 && abs(picked - panel) < 14, "the picked row stands out as faintly as Dia's (\(panel) \(picked))")
        let field = stride(from: CGFloat(40), through: 56, by: 0.5).map { white(200, $0) }
        expect(field.max()! - field.min()! < 3, "no line under the field")
        let y = ListPanelLayout.search + 2 * ListPanelLayout.heading + 13 * ListPanelLayout.row
        let line = stride(from: y + 1, through: y + ListPanelLayout.separator - 1, by: 0.5).map { white(200, $0) }
        expect(line.max()! - line.min()! > 12, "a line above the links")
    }

    /// The sidebar's + menu: as tall as its rows (22 Dec 2026: the old one kept an empty strip for a row that was gone), and
    /// the arrows and Return pass over what can't run.
    @MainActor
    private static func menuOfCommands() throws {
        for dark in [true, false] {
            let list = ListPopoverView(width: ListPopover.Metrics.menuWidth, search: nil)
            var ran: [String] = []
            list.onRun = { _ = $0.run?() }
            let groups = NewItemMenu.groups(canSplit: false, incognito: false)
            list.set(Array(groups.map { $0.map { row in
                ListPopover.Row(title: row.title, symbol: row.symbol, trailing: row.action == "newTab" ? .text("⌘T") : .none,
                                run: row.enabled ? { ran.append(row.title); return false } : nil)
            } }.joined(separator: [.separator])), keepingSelection: false)
            let rows = CGFloat(5) * ListPanelLayout.row + 2 * ListPanelLayout.separator
            expect(list.wantedHeight == rows + 2 * ListPanelLayout.inset, "the menu ends with its last row")
            let window = NSWindow(contentRect: NSRect(x: -10000, y: -10000, width: list.width, height: list.wantedHeight), styleMask: [.borderless], backing: .buffered, defer: false)
            window.isReleasedWhenClosed = false
            window.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
            window.backgroundColor = dark ? NSColor(srgbRed: 0.13, green: 0.137, blue: 0.153, alpha: 1) : .white
            window.contentView = list
            list.doCommand(by: #selector(NSResponder.moveDown(_:)))
            list.doCommand(by: #selector(NSResponder.insertNewline(_:)))
            expect(ran == ["New Folder"], "Down from New Tab passes over a dimmed New Split (\(ran))")
            if let folder = ProcessInfo.processInfo.environment["PESTO_LIST_SNAPSHOTS"] {
                list.layoutSubtreeIfNeeded()
                let image = list.bitmapImageRepForCachingDisplay(in: list.bounds)!
                list.cacheDisplay(in: list.bounds, to: image)
                try image.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: folder).appendingPathComponent(dark ? "menu-dark.png" : "menu-light.png"))
            }
            window.close()
        }
    }

    /// 22 Dec 2026: New Space… from the menu bar opened its dialog with the search list still open behind it.
    @MainActor
    private static func closesUnderADialog() {
        let window = NSWindow(contentRect: NSRect(x: -10000, y: -10000, width: 500, height: 400), styleMask: [.titled], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        let button = NSView(frame: NSRect(x: 10, y: 10, width: 20, height: 20))
        window.contentView!.addSubview(button)
        window.orderFrontRegardless()
        var closed = false
        let panel = ListPopover(kind: "search", anchor: button, side: .above, alignedRight: false, search: ("Search", "")) { _ in diaRows() } onClose: { closed = true }
        panel.show()
        expect(!closed, "the list is open")
        NotificationCenter.default.post(name: NSWindow.willBeginSheetNotification, object: window)
        expect(closed, "a dialog over the window closes the list")
        window.close()
    }

    /// The site's panel stayed open when Escape went to another window of Pesto's. While its share list is up it stays.
    // promise: bug-2291
    @MainActor
    private static func closesOnEscapeAnywhere() {
        let window = NSWindow(contentRect: NSRect(x: -10000, y: -10000, width: 500, height: 400), styleMask: [.titled], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.orderFrontRegardless()
        var closed = false
        let panel = ListPopover(kind: "site controls", anchor: window.contentView!, side: .below, alignedRight: false, search: nil) { _ in diaRows() } onClose: { closed = true }
        panel.show()
        func escape() {
            NSApp.postEvent(NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber,
                                             context: nil, characters: "\u{1b}", charactersIgnoringModifiers: "\u{1b}", isARepeat: false, keyCode: 53)!, atStart: false)
            while let e = NSApp.nextEvent(matching: .any, until: Date(timeIntervalSinceNow: 0.05), inMode: .default, dequeue: true) { NSApp.sendEvent(e) }
        }
        panel.staysOpen = true
        escape()
        expect(!closed, "held open")
        // The keys are the panel's own when Pesto is in front.
        panel.sendEvent(NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: panel.windowNumber,
                                         context: nil, characters: "\u{1b}", charactersIgnoringModifiers: "\u{1b}", isARepeat: false, keyCode: 53)!)
        expect(!closed, "held open with the keys in the panel")
        panel.staysOpen = false
        escape()
        expect(closed, "Escape in the browser's window closes the list")
        window.close()
    }
}

extension ListPopoverTests {
    /// A finished download's menu: the keyboard stays with the page, it is small, and one that was asked for doesn't leave.
    @MainActor
    fileprivate static func opensByItself() {
        let window = NSWindow(contentRect: NSRect(x: -10000, y: -10000, width: 500, height: 400), styleMask: [.titled], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.orderFrontRegardless()
        func wait(_ seconds: TimeInterval) {
            let end = Date(timeIntervalSinceNow: seconds)
            while Date() < end { RunLoop.main.run(mode: .default, before: Date(timeIntervalSinceNow: 0.05)) }
        }
        func open(byItself: Bool, closed: @escaping () -> Void) -> ListPopover {
            let panel = ListPopover(kind: "downloads", anchor: window.contentView!, side: .above, alignedRight: false, search: ("Search downloads", ""),
                                    width: ListPanelLayout.Small.width, look: .small) { _ in
                [.note("No downloads yet"), .separator, .init(title: "Open Downloads Folder", symbol: "folder") { false }, .init(title: "Show All Downloads", symbol: "arrow.down.circle") { false }]
            } onClose: { closed() }
            panel.leavesByItself = byItself
            panel.leavesAfter = 1.2
            panel.show()
            return panel
        }
        var left = false, closed = false
        let own = open(byItself: true) { left = true }
        expect(!own.isKeyWindow && own.isVisible, "opened by itself it leaves the keyboard alone")
        expect(own.frame.width == ListPanelLayout.Small.width, "the small list's width, not \(own.frame.width)")
        wait(0.7)
        expect(!left, "still there before its time")
        own.stay()
        wait(0.8)
        expect(!left, "another download keeps it")
        wait(1)
        expect(left, "gone once nobody used it")
        let asked = open(byItself: false) { closed = true }
        wait(1.6)
        expect(!closed, "one that was asked for stays")
        // bug-2297: the list fades for longer than the sidebar waits; still counted, it kept the sidebar from easing away, which
        // then went at the pointer's speed.
        expect(asked.holdsSidebar, "an open list keeps the sidebar out")
        asked.dismiss()
        expect(asked.isVisible && !asked.holdsSidebar, "one fading away no longer does")
        window.close()
        let list = ListPopoverView(width: ListPanelLayout.Small.width, search: ("Search downloads", ""), look: .small)
        let links: [ListPopover.Row] = [.separator, .init(title: "Open Downloads Folder", symbol: "folder") { false }, .init(title: "Show All Downloads", symbol: "arrow.down.circle") { false }]
        list.set([.note("No downloads yet")] + links, keepingSelection: false)
        expect(list.wantedHeight == ListPanelLayout.Small.height(downloads: 0, links: 2), "the empty list's height, not \(list.wantedHeight)")
        expect(list.selected == 2, "the first row is picked, not \(String(describing: list.selected))")
        list.picksFirst = false
        list.set([.note("No downloads yet")] + links, keepingSelection: false)
        expect(list.selected == nil, "without the keyboard no row looks picked")
        list.set((0..<DownloadBin.listed).map { _ in .init(title: "file", view: NSView(), viewHeight: ListPanelLayout.Small.download) } + links, keepingSelection: false)
        expect(list.wantedHeight == 308, "the full list's height, not \(list.wantedHeight)")
    }
}

// What the list takes from files that need the whole app.
@MainActor final class ArcTooltipController {
    static let shared = ArcTooltipController()
    func dismiss() {}
}

final class FlippedView: NSView { override var isFlipped: Bool { true } }

@MainActor enum SidebarSymbols {
    static func image(_ name: String, size: CGFloat, weight: NSFont.Weight) -> NSImage? {
        NSImage(systemSymbolName: name, accessibilityDescription: nil)?.withSymbolConfiguration(.init(pointSize: size, weight: weight))
    }
}
