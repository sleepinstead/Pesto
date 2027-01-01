import AppKit
import Observation

/// Hash's pop-up lists drawn off screen, against Dia's search menu (2x screenshot, 22 Dec 2026; ListPanelLayout).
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
            if let folder = ProcessInfo.processInfo.environment["HASH_LIST_SNAPSHOTS"] {
                try image.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: folder).appendingPathComponent(dark ? "search-dark.png" : "search-light.png"))
            }
            window.close()
        }
        siteMarksShowOnTheirGround()
        try menuOfCommands()
        try addMenu()
        arrowsLeaveThePointersButton()
        aSpacePicksNothing()
        closesUnderADialog()
        closesOnEscapeAnywhere()
        opensByItself()
        goesWhenClosed()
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
                item("example/hash: The open-source Arc replacement", "globe"), item("Window", "macwindow", .chevron), item("Show More", "ellipsis", .chevron),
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

    /// A menu of commands: as tall as its rows (22 Dec 2026: the old one kept an empty strip for a row that was gone), and
    /// the arrows and Return pass over what can't run.
    @MainActor
    private static func menuOfCommands() throws {
        for dark in [true, false] {
            let list = ListPopoverView(width: ListPopover.Metrics.menuWidth, search: nil)
            var ran: [String] = []
            list.onRun = { _ = $0.run?() }
            // The second can't run.
            let groups = [["New Tab", "New Split"], ["New Folder", "New Note"], ["New Profile"]]
            list.set(Array(groups.map { $0.map { title in
                ListPopover.Row(title: title, symbol: "plus", trailing: title == "New Tab" ? .text("⌘T") : .none,
                                run: title == "New Split" ? nil : { ran.append(title); return false })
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
            if let folder = ProcessInfo.processInfo.environment["HASH_LIST_SNAPSHOTS"] {
                list.layoutSubtreeIfNeeded()
                let image = list.bitmapImageRepForCachingDisplay(in: list.bounds)!
                list.cacheDisplay(in: list.bounds, to: image)
                try image.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: folder).appendingPathComponent(dark ? "menu-dark.png" : "menu-light.png"))
            }
            window.close()
        }
    }

    /// The Add menu: as tall as its rows, nothing picked until the arrows or the pointer pick it, every sticker, row and
    /// button reached by the keys, and Esc clears what is typed before it closes.
    @MainActor
    private static func addMenu() throws {
        typealias Add = ListPanelLayout.Add
        let site = NSImage(size: NSSize(width: 32, height: 32), flipped: false) { NSColor.systemOrange.setFill(); NSBezierPath(roundedRect: $0, xRadius: 8, yRadius: 8).fill(); return true }
        func tab(_ title: String) -> SearchPanelList.Entry { .init(.open(UUID()), title: title, url: "https://\(title.lowercased()).example/a/long/address/that/goes/on") }
        for dark in [true, false] {
            var ran: [String] = []
            let list = ListPopoverView(width: Add.width, search: ("Search or enter an address", ""), look: .add)
            func fill(_ query: String, hasPage: Bool = true) {
                list.set(AddPanelList.rows(query: query, facts: .init(hasPage: hasPage), open: [tab("Design"), tab("Roadmap"), tab("Photos")], visited: []).map { row in
                    @MainActor func line(_ cells: [any ListPopoverCell], _ height: CGFloat, _ gap: CGFloat, _ top: CGFloat) -> ListPopover.Row {
                        var r = ListPopover.Row()
                        (r.cells, r.view, r.viewHeight) = (cells, AddCellsRow(cells, gap: gap, top: top), height)
                        return r
                    }
                    switch row {
                    case .tiles(let on): return line(AddPanelList.Tile.allCases.map { t in AddTileView(t, enabled: on.contains(t)) { ran.append(t.title) } }, Add.tiles, 4, 0)
                    case .places: return line(AddPanelList.Place.allCases.map { p in AddPlaceButton(p) { ran.append(p.title) } }, Add.places, 6, 2)
                    case .heading(let title): return .heading(title)
                    case .separator: return .separator
                    case .command(let c): return .init(title: c.title, symbol: c.symbol, trailing: c.action == "pinTab" ? .text("⌘D") : .none) { ran.append(c.title); return false }
                    case .go(let typed, let isAddress): return .init(title: typed, symbol: "magnifyingglass", trailing: .text(isAddress ? "Open" : "Search")) { ran.append(typed); return false }
                    case .beside(let e): return .init(title: e.title, icon: site) { ran.append(e.title); return false }
                    case .entry(let e): return .init(title: e.title, icon: site, trailing: .text(e.url)) { ran.append(e.title); return false }
                    }
                }, keepingSelection: false)
            }
            list.onRun = { _ = $0.run?() }
            var closed = false
            list.onEscape = { closed = true }
            list.onQuery = { fill(list.query) }
            let window = NSWindow(contentRect: NSRect(x: -10000, y: -10000, width: list.width, height: 573), styleMask: [.borderless], backing: .buffered, defer: false)
            window.isReleasedWhenClosed = false
            window.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
            window.colorSpace = .sRGB
            window.backgroundColor = dark ? NSColor(srgbRed: 0.13, green: 0.137, blue: 0.153, alpha: 1) : .white
            window.contentView = list
            func key(_ selector: Selector) { list.doCommand(by: selector) }
            func views(_ v: NSView) -> [NSView] { [v] + v.subviews.flatMap(views) }
            func picked() -> [String] { views(list).compactMap { ($0 as? any ListPopoverCell)?.picked == true ? $0.accessibilityLabel() : nil } }
            func shot(_ name: String) throws {
                window.setContentSize(NSSize(width: list.width, height: list.wantedHeight))
                list.layoutSubtreeIfNeeded()
                guard let folder = ProcessInfo.processInfo.environment["HASH_LIST_SNAPSHOTS"] else { return }
                let image = list.bitmapImageRepForCachingDisplay(in: list.bounds)!
                list.cacheDisplay(in: list.bounds, to: image)
                try image.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: folder).appendingPathComponent("add-\(name)-\(dark ? "dark" : "light").png"))
            }

            fill("", hasPage: false)
            try shot("blank")
            key(#selector(NSResponder.moveDown(_:)))
            key(#selector(NSResponder.moveRight(_:)))
            expect(picked() == ["Note"], "a greyed Split View is passed over (\(picked()))")

            fill("")
            expect(list.wantedHeight == Add.height(beside: 3, commands: 6, separators: 3), "as tall as its rows (\(list.wantedHeight))")
            expect(list.selected == nil && picked().isEmpty, "nothing is picked as it opens")
            key(#selector(NSResponder.insertNewline(_:)))
            expect(ran.isEmpty, "so Return does nothing")
            key(#selector(NSResponder.moveDown(_:)))
            key(#selector(NSResponder.moveRight(_:)))
            key(#selector(NSResponder.moveRight(_:)))
            expect(picked() == ["Note"], "the arrows go along the drawings (\(picked()))")
            try shot("page")
            key(#selector(NSResponder.insertNewline(_:)))
            expect(ran == ["Note"], "Return presses the picked one (\(ran))")
            for _ in 0..<11 { key(#selector(NSResponder.moveDown(_:))) }
            expect(picked() == ["Import"], "down through the rows, in the same column (\(picked()))")
            try shot("foot")
            key(#selector(NSResponder.insertNewline(_:)))
            key(#selector(NSResponder.moveUp(_:)))
            key(#selector(NSResponder.insertNewline(_:)))
            expect(ran == ["Note", "Import", "Reopen Closed Tab"] && picked().isEmpty, "then the row above (\(ran))")
            for _ in 0..<11 { key(#selector(NSResponder.moveUp(_:))) }
            expect(list.selected == nil, "up from the drawings is back in the field")
            list.mouseExited(with: NSEvent())

            let field = views(list).compactMap { $0 as? NSTextField }.first { $0.isEditable }!
            field.stringValue = "design"
            list.onQuery()
            expect(list.selected == 0, "typing picks what Return opens")
            try shot("typing")
            key(#selector(NSResponder.moveDown(_:)))
            key(#selector(NSResponder.insertNewline(_:)))
            expect(ran.last == "Design", "the arrows go through what was found (\(ran))")
            key(#selector(NSResponder.cancelOperation(_:)))
            expect(!closed && list.query.isEmpty && list.wantedHeight == 543, "Esc clears what is typed")
            key(#selector(NSResponder.cancelOperation(_:)))
            expect(closed, "and closes the menu the second time")
            window.close()
        }
        // Every act, part way: drawn whole, in the room it has.
        for tile in AddPanelList.Tile.allCases {
            var motion = StickerMotion(tile)
            motion.play(now: 0)
            for step in 1...60 {
                motion.advance(to: Double(step) / 30)
                let room = Int(AddTileView.room), w = 68 + 2 * room, h = 46 + 2 * room, image = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 68 + 2 * room, pixelsHigh: 46 + 2 * room, bitsPerSample: 8, samplesPerPixel: 4,
                                                                   hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
                NSGraphicsContext.saveGraphicsState()
                let c = NSGraphicsContext(bitmapImageRep: image)!.cgContext
                c.translateBy(x: 0, y: CGFloat(h))
                c.scaleBy(x: 1, y: -1)
                c.translateBy(x: CGFloat(room), y: CGFloat(room))
                NSGraphicsContext.current = NSGraphicsContext(cgContext: c, flipped: true)
                AddTileArt.draw(motion, dark: false)
                NSGraphicsContext.restoreGraphicsState()
                func ink(_ x: Int, _ y: Int) -> Bool { (image.colorAt(x: x, y: y)?.alphaComponent ?? 0) > 0.05 }
                expect(!(0..<w).contains { ink($0, 0) || ink($0, h - 1) } && !(0..<h).contains { ink(0, $0) || ink(w - 1, $0) }, "\(tile) is not cut off at \(step)/30 s")
                expect((0..<h).contains { y in (0..<w).contains { ink($0, y) } }, "\(tile) is there at \(step)/30 s")
            }
        }
    }

    /// The Add menu's drawings, a row and its foot, in a window; and what is picked in it.
    @MainActor
    private static func smallAddMenu(ran: @escaping (String) -> Void) -> (window: NSWindow, list: ListPopoverView, foot: [AddPlaceButton], picked: () -> [String]) {
        let list = ListPopoverView(width: ListPanelLayout.Add.width, search: ("Search or enter an address", ""), look: .add)
        let tiles = AddPanelList.Tile.allCases.map { AddTileView($0, enabled: true) {} }, foot = AddPanelList.Place.allCases.map { AddPlaceButton($0) {} }
        func line(_ cells: [any ListPopoverCell], _ height: CGFloat) -> ListPopover.Row {
            var r = ListPopover.Row()
            (r.cells, r.view, r.viewHeight) = (cells, AddCellsRow(cells, gap: 4), height)
            return r
        }
        list.onQuery = { [weak list] in
            list?.set([line(tiles, ListPanelLayout.Add.tiles), .init(title: "Pin Tab", symbol: "pin") { ran("Pin Tab"); return false }, line(foot, ListPanelLayout.Add.places)], keepingSelection: false)
        }
        list.onRun = { _ = $0.run?() }
        let window = NSWindow(contentRect: NSRect(x: -10000, y: -10000, width: list.width, height: 400), styleMask: [.borderless], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = list
        list.onQuery()
        return (window, list, foot, { (tiles as [any ListPopoverCell] + foot).filter(\.picked).compactMap { $0.accessibilityLabel() } })
    }

    /// The arrows could not leave a button at the foot of the Add menu that the pointer rested on.
    // promise: bug-2324
    @MainActor
    private static func arrowsLeaveThePointersButton() {
        let (window, list, foot, picked) = smallAddMenu { _ in }
        foot[0].mouseEntered(with: NSEvent())
        expect(picked() == ["History"], "the pointer picks a button at the foot (\(picked()))")
        list.doCommand(by: #selector(NSResponder.moveRight(_:)))
        expect(picked() == ["Downloads"], "and the arrows go on from it, the pointer still there (\(picked()))")
        foot[0].superview?.superview?.mouseMoved(with: NSEvent())
        expect(picked() == ["History"], "until it moves again (\(picked()))")
        foot[0].mouseExited(with: NSEvent())
        expect(picked() == ["History"], "between two buttons the last one stays picked (\(picked()))")
        window.close()
    }

    /// A space alone left the whole Add menu up with Pin Tab picked: Return pinned the page.
    // promise: bug-2325
    @MainActor
    private static func aSpacePicksNothing() {
        var ran: [String] = []
        let (window, list, _, picked) = smallAddMenu { ran.append($0) }
        list.subviews.compactMap { $0 as? NSTextField }.first { $0.isEditable }!.stringValue = " "
        list.onQuery()
        list.doCommand(by: #selector(NSResponder.insertNewline(_:)))
        expect(list.selected == nil && ran.isEmpty, "a space alone picks nothing (\(ran))")
        list.doCommand(by: #selector(NSResponder.moveDown(_:)))
        expect(picked() == ["New Tab"], "and the arrows still go to the drawings (\(picked()))")
        window.close()
    }

    /// 22 Dec 2026: New Profile… from the menu bar opened its dialog with the search list still open behind it.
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

    /// The site's panel stayed open when Escape went to another window of Hash's. While its share list is up it stays.
    @Observable final class Downloads { var count = 0 }

    /// A list that follows the downloads lists them again, and nothing keeps it once it closed: the Downloads list stayed in
    /// memory, window and rows, each time it was opened, until the next download (bug-2343).
    // promise: bug-2343
    @MainActor
    private static func goesWhenClosed() {
        let downloads = Downloads()
        let window = NSWindow(contentRect: NSRect(x: -10000, y: -10000, width: 300, height: 200), styleMask: [.borderless], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        weak var closed: ListPopover?
        var listed: [Int] = []
        autoreleasepool {
            let panel = ListPopover(kind: "downloads", anchor: window.contentView!, side: .below, alignedRight: false, search: nil) { _ in
                listed.append(downloads.count)
                return [.note("\(downloads.count)")]
            } onClose: {}
            panel.show()
            panel.follow { _ = downloads.count }
            for n in 1...2 {
                downloads.count = n
                RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.02))
                expect(listed.last == n, "the open list follows its downloads: \(listed)")
            }
            panel.dismiss()
            closed = panel
        }
        let end = Date(timeIntervalSinceNow: 3)
        while closed != nil, Date() < end { autoreleasepool { _ = RunLoop.main.run(mode: .default, before: Date(timeIntervalSinceNow: 0.02)) } }
        expect(closed == nil, "a closed list goes")
        window.close()
    }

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
        // The keys are the panel's own when Hash is in front.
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
