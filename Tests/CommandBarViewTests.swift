import AppKit
import HashCore
@testable import Hash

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
                if let folder = ProcessInfo.processInfo.environment["HASH_BAR_SNAPSHOTS"] {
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
        profileSwitcher(store: store)
        everySidebarButtonCanBeAnother(favicons: favicons)
        tooltipsNameTheKeysAsTheyAre(favicons: favicons)
        barMakesTheRowsItShows(engine: engine, store: store, favicons: favicons)
        aSilentTabHasNoSoundButton(favicons: favicons)
        incognitoHeader(store: store)
        lightsKeepTheirPlace()
        sidebarKeepsItsIcons(favicons: favicons)
        searchKeepsItsPlace(favicons: favicons)
        eachSpaceKeepsItsOpenTabLit(favicons: favicons)
        listHangsFromThePressedButton(store: store)
        sidebarButtonStaysThroughTheSlide(favicons: favicons)
        lightsStayThroughTheSlide(favicons: favicons)
        lightsOfASidebarOnTheRight(favicons: favicons)
        aNarrowSidebarsButtonStandsStill(favicons: favicons)
        sidebarButtonDoesNotHop(favicons: favicons)
        addressShowsItsButtonsUnderThePointer()
        theToolbarsHoverBoxesAreSquare()
        try theDeveloperBar()
        theDeveloperTabsRing()
        suggestionsHangUnderTheAddress(engine: engine, store: store, favicons: favicons)
        barIsSolid(engine: engine, store: store, favicons: favicons)
        floatingToolbarStaysWhileItsAddressIsEdited()
        tipShowsWhereTheBarDoesNotFit(favicons: favicons)
        customizeNewTab(favicons: favicons)
        try incognitoPage(favicons: favicons)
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

    /// AppKit puts the window's lights back in its own corner whenever it lays the title bar out again (the keys going to a
    /// panel, a new title). They were there for a frame, up and to the left, before the window's next layout moved them back.
    // promise: bug-2270
    @MainActor private static func lightsKeepTheirPlace() {
        let window = HashWindow(contentRect: NSRect(x: -10000, y: -10000, width: 900, height: 600),
                                 styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        let lights = [NSWindow.ButtonType.closeButton, .miniaturizeButton, .zoomButton].compactMap { window.standardWindowButton($0) }
        let system = lights.map(\.frame.origin)
        window.positionTrafficLights()
        let own = lights.map(\.frame.origin)
        expect(lights.count == 3 && own[0].x == CGFloat(TrafficLightLayout.leading) && own != system, "the lights go to the title row (\(own))")
        for (n, (b, at)) in zip(lights, system).enumerated() {
            b.setFrameOrigin(at)
            expect(lights.map(\.frame.origin) == own, "light \(n + 1) put back in the corner is in its row again before anything is drawn (\(lights.map(\.frame.origin)))")
        }
        // Moving one can make AppKit lay the others out again, in the middle of it.
        var again = true
        let watch = NotificationCenter.default.addObserver(forName: NSView.frameDidChangeNotification, object: lights[0], queue: nil) { _ in
            MainActor.assumeIsolated {
                guard again, lights[0].frame.origin == own[0] else { return }
                again = false
                lights[2].setFrameOrigin(system[2])
            }
        }
        for (b, at) in zip(lights, system) { b.setFrameOrigin(at) }
        NotificationCenter.default.removeObserver(watch)
        expect(!again && lights.map(\.frame.origin) == own, "so does one moved while the others are put back (\(lights.map(\.frame.origin)))")
        window.close()
    }

    /// The sidebar has its Search and Downloads buttons at every width and with every button of the toolbar off. Downloads
    /// followed the toolbar's, and Search was gone from a narrow sidebar with the toolbar hidden.
    // promise: bug-2271
    @MainActor private static func sidebarKeepsItsIcons(favicons: FaviconCache) {
        let store = SidebarStore(), ui = SidebarUIState()
        ui.windowID = store.activeWindowID
        let was = store.settings
        defer { store.settings = was }
        for b in ToolbarOptions.Button.allCases { store.settings.toolbar.set(b, shown: false) }
        for toolbar in [true, false] {
            store.settings.showToolbar = toolbar
            let sidebar = SidebarView(store: store, ui: ui, actions: SidebarActions(), favicons: favicons)
            for width in [164, 192, 211, 212, 243, 244, 300, 164] as [CGFloat] {
                sidebar.frame = NSRect(x: 0, y: 0, width: width, height: 600)
                sidebar.layoutSubtreeIfNeeded()
                let shown = all(SidebarGlyphButton.self, in: sidebar).filter { !$0.isHiddenOrHasHiddenAncestor }
                let frames = shown.map { $0.convert($0.bounds, to: sidebar) }
                for name in ["Search Tabs and History", "Downloads"] {
                    expect(shown.filter { $0.accessibilityLabel() == name }.count == 1, "\(name) shows at \(width) pt, toolbar \(toolbar ? "shown" : "hidden")")
                }
                expect(frames.allSatisfy(sidebar.bounds.contains), "all inside the sidebar at \(width) pt (\(frames))")
                let clash = frames.indices.contains { i in frames.indices.contains { $0 > i && frames[i].insetBy(dx: 0.5, dy: 0.5).intersects(frames[$0]) } }
                if let search = shown.first(where: { $0.accessibilityLabel() == "Search Tabs and History" }) {
                    expect(search.active == (search.superview is SidebarBottomBar ? nil : ui.appActive), "Search has its row's tone at \(width) pt")
                }
                expect(!clash, "no two on top of each other at \(width) pt (\(frames))")
            }
        }
    }

    /// Search ends the sidebar's top row on a website, a Developer Mode page and with ← → ↻ there. On a localhost page it stood
    /// in the row's middle, so it jumped from space to space.
    // promise: bug-2276
    @MainActor private static func searchKeepsItsPlace(favicons: FaviconCache) {
        let store = SidebarStore(), ui = SidebarUIState()
        ui.windowID = store.activeWindowID
        let was = store.settings
        defer { store.settings = was }
        store.settings.showToolbar = true
        let web = store.createTab(url: "https://a.example/", title: "Web"), local = store.createTab(url: "http://localhost:3000/", title: "Local")
        var at: [CGFloat] = []
        for (tab, toolbar) in [(web, true), (local, true), (web, false)] {
            store.settings.showToolbar = toolbar
            store.selectTab(tab.id)
            let sidebar = SidebarView(store: store, ui: ui, actions: SidebarActions(), favicons: favicons)
            sidebar.frame = NSRect(x: 0, y: 0, width: 300, height: 600)
            sidebar.layoutSubtreeIfNeeded()
            let row = all(SidebarGlyphButton.self, in: sidebar.topBar).filter { !$0.isHiddenOrHasHiddenAncestor }
            guard let search = row.first(where: { $0.accessibilityLabel() == "Search Tabs and History" }) else { return expect(false, "Search is in the top row") }
            at.append(search.frame.minX)
            expect(row.allSatisfy { $0 === search || $0.frame.maxX <= search.frame.minX + 0.5 }, "nothing stands past it (\(row.map(\.frame)))")
        }
        expect(Set(at).count == 1, "Search is in one place on every page (\(at))")
    }

    /// Sliding from one space to the next, both show which tab is open. The one left lost it as the slide began.
    // promise: bug-2275
    @MainActor private static func eachSpaceKeepsItsOpenTabLit(favicons: FaviconCache) {
        let store = SidebarStore(), ui = SidebarUIState()
        ui.windowID = store.activeWindowID
        let home = store.focusedSpaceID, work = store.createSpace(title: "Work", emoji: "💼", focus: false).id
        let tabs = [home, work].map { space in
            _ = store.createTab(url: "https://other.example/", title: "Other", in: space, select: false)
            return store.createTab(url: "https://\(space.uuidString).example/", title: "Open", in: space).id
        }
        let window = NSWindow(contentRect: NSRect(x: -10000, y: -10000, width: 520, height: 600), styleMask: [.borderless], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.orderFront(nil)
        let lists = [home, work].enumerated().map { i, space in
            let list = SpaceListView(spaceID: space, store: store, ui: ui, actions: SidebarActions(), favicons: favicons)
            list.frame = NSRect(x: CGFloat(i) * 260, y: 0, width: 260, height: 600)
            window.contentView!.addSubview(list)
            return list
        }
        for focused in [home, work, home] {
            store.focusSpace(focused)
            RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.05))
            window.contentView!.layoutSubtreeIfNeeded()
            let lit = lists.map { $0.rows.filter(\.selected).compactMap { if case .item(let id) = $0.key { id } else { nil } } }
            expect(lit == tabs.map { [$0] }, "each space has its open tab lit, whichever is in use (\(lit), \(tabs))")
        }
        window.close()
    }

    /// With a Downloads button in the toolbar too, the list hangs from the one pressed. It always took the one furthest right.
    // promise: bug-2272
    @MainActor private static func listHangsFromThePressedButton(store: SidebarStore) {
        let ui = SidebarUIState(), actions = SidebarActions()
        ui.windowID = store.activeWindowID
        var from: NSView?
        actions.toggleDownloadsPanel = { from = ui.downloadsAnchor }
        let window = NSWindow(contentRect: NSRect(x: -10000, y: -10000, width: 600, height: 60), styleMask: [.borderless], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        let dock = SidebarBottomBar(store: store, ui: ui, actions: actions), toolbars = NSView(frame: NSRect(x: 500, y: 10, width: 32, height: 32))
        dock.frame = NSRect(x: 0, y: 0, width: 260, height: 60)
        for v in [dock, toolbars] { window.contentView!.addSubview(v) }
        ui.downloadsAnchors.add(toolbars)
        dock.layoutSubtreeIfNeeded()
        window.orderFront(nil)
        expect(ui.downloadsAnchor === toolbars, "from the keyboard it is the toolbar's")
        expect(ui.downloadsAnchors.shownFirst !== toolbars, "a finished download's list opens from the sidebar's")
        guard let downloads = all(SidebarGlyphButton.self, in: dock).first(where: { $0.accessibilityLabel() == "Downloads" }) else { return expect(false, "the dock has Downloads") }
        click(downloads.convert(NSPoint(x: downloads.bounds.midX, y: downloads.bounds.midY), to: nil), in: window)
        expect(from === downloads, "pressed in the sidebar, the list hangs from the sidebar's button")
        window.close()
    }

    /// ⌘S hides the sidebar's own button only when there is another at its spot for the slide. With no page's bar to take
    /// one from, it was gone until the slide ended.
    // promise: bug-2273
    @MainActor private static func sidebarButtonStaysThroughTheSlide(favicons: FaviconCache) {
        let store = SidebarStore(), ui = SidebarUIState()
        ui.windowID = store.activeWindowID
        store.settings.showToolbar = true
        let window = NSWindow(contentRect: NSRect(x: -10000, y: -10000, width: 1000, height: 600), styleMask: [.borderless], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        let sidebar = SidebarView(store: store, ui: ui, actions: SidebarActions(), favicons: favicons)
        let shell = ShellView(frame: window.contentView!.bounds, background: NSView(), sidebar: sidebar, toolbar: NSView(), status: NSView(), find: NSView())
        window.contentView = shell
        shell.layoutSubtreeIfNeeded()
        shell.animateSidebar(visible: false, floating: false, fullscreen: false, width: 260)
        expect(shell.panesShowBars && sidebar.topBar.toggleStandsStill, "the slide is one a stand-in is for")
        expect(!sidebar.topBar.standInShowsToggle && sidebar.topBar.sidebarToggleButton?.alphaValue == 1, "the sidebar's button is there while it slides")
        window.close()
    }

    /// At rest the sidebar button's picture stood half a point over the one shown while the sidebar slides, so it hopped at
    /// either end of ⌘S; clicked, it also jumped back from its pressed size, its highlight from a square to a wider box.
    // promise: bug-2287
    @MainActor private static func sidebarButtonDoesNotHop(favicons: FaviconCache) {
        let store = SidebarStore(), ui = SidebarUIState()
        ui.windowID = store.activeWindowID
        store.settings.showToolbar = true
        let sidebar = SidebarView(store: store, ui: ui, actions: SidebarActions(), favicons: favicons), bar = sidebar.topBar
        for width in [268, 200] as [CGFloat] {
            sidebar.frame = NSRect(x: 0, y: 0, width: width, height: 600)
            sidebar.layoutSubtreeIfNeeded()
            guard let button = bar.sidebarToggleButton, let still = bar.makeStandInToggle() else { return expect(false, "both buttons are there") }
            button.layoutSubtreeIfNeeded()
            // Where the shell puts the one that stands still: on the row's centre.
            still.frame = NSRect(x: CGFloat(PaneBar.toggleCentre) - still.width / 2, y: HashMetrics.titleRowCenter - 14, width: still.width, height: 28)
            still.layoutSubtreeIfNeeded()
            func centre(_ v: NSView) -> NSPoint {
                let r = all(NSImageView.self, in: v).first.map { v.convert($0.bounds, from: $0) } ?? .zero
                return NSPoint(x: v.frame.minX + r.midX, y: v.frame.minY + v.bounds.height - r.midY)
            }
            expect(centre(button) == centre(still), "the pictures are at one spot at \(width) pt (\(centre(button)), \(centre(still)))")
            let fill = button.hoverFillFrame ?? button.bounds
            let highlight = NSRect(x: button.frame.minX + fill.minX, y: button.frame.minY + button.bounds.height - fill.maxY, width: fill.width, height: fill.height)
            expect(highlight == still.frame, "and so are the highlights (\(highlight), \(still.frame))")
            expect(!button.scalesOnPress, "a press leaves the picture its size, as on the page's bar")
        }
    }

    /// Under 212 pt the sidebar button stood 2 pt off the bar's, so it went with the sidebar, over the lights. Where ← leaves it
    /// no room to stand there it fades on its way.
    // promise: bug-2286
    @MainActor private static func aNarrowSidebarsButtonStandsStill(favicons: FaviconCache) {
        let store = SidebarStore(), ui = SidebarUIState()
        ui.windowID = store.activeWindowID
        store.settings.showToolbar = true
        let sidebar = SidebarView(store: store, ui: ui, actions: SidebarActions(), favicons: favicons)
        for width in [268, 200, 170] as [CGFloat] {
            sidebar.frame = NSRect(x: 0, y: 0, width: width, height: 600)
            sidebar.layoutSubtreeIfNeeded()
            expect(sidebar.topBar.toggleStandsStill, "the button of a \(width) pt sidebar is where the bar's is (\(sidebar.topBar.sidebarToggleButton?.frame ?? .zero))")
        }
        store.settings.showToolbar = false
        let tight = SidebarView(store: store, ui: ui, actions: SidebarActions(), favicons: favicons)
        tight.frame = NSRect(x: 0, y: 0, width: 213, height: 600)
        tight.layoutSubtreeIfNeeded()
        tight.topBar.clearButtons(moved: -20)
        let alpha = tight.topBar.sidebarToggleButton?.alphaValue ?? 1
        expect(!tight.topBar.toggleStandsStill && alpha < 1, "one beside ← fades as it goes (\(alpha))")
        tight.topBar.clearButtons(moved: 0)
        expect(tight.topBar.sidebarToggleButton?.alphaValue == 1, "and is whole at rest")
    }

    /// A sidebar on the right has the lights in its top row. As it starts to go they are at the left end of the bar, and they
    /// come in with it. They hung over the page until it had gone.
    // promise: bug-2285
    @MainActor private static func lightsOfASidebarOnTheRight(favicons: FaviconCache) {
        let store = SidebarStore(), ui = SidebarUIState()
        ui.windowID = store.activeWindowID
        store.settings.showToolbar = true
        let window = NSWindow(contentRect: NSRect(x: -10000, y: -10000, width: 1000, height: 600), styleMask: [.borderless], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        let sidebar = SidebarView(store: store, ui: ui, actions: SidebarActions(), favicons: favicons)
        let shell = ShellView(frame: window.contentView!.bounds, background: NSView(), sidebar: sidebar, toolbar: NSView(), status: NSView(), find: NSView())
        window.contentView = shell
        shell.sidebarSide = .right
        shell.layoutSubtreeIfNeeded()
        let docked = shell.trafficLightsOffset
        expect(docked > 500, "docked, they are in the sidebar (\(docked))")
        func finish() {
            let end = Date(timeIntervalSinceNow: 5)
            while shell.slidingSidebar, Date() < end { RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.02)) }
        }
        shell.animateSidebar(visible: false, floating: false, fullscreen: false, width: 260)
        expect(shell.trafficLightsOffset == 0, "at the bar's end as it goes (\(shell.trafficLightsOffset))")
        finish()
        expect(shell.trafficLightsOffset == 0, "and once it has gone")
        shell.animateSidebar(visible: true, floating: false, fullscreen: false, width: 260)
        expect(shell.trafficLightsOffset > docked, "they come in with it (\(shell.trafficLightsOffset))")
        finish()
        expect(shell.trafficLightsOffset == docked, "and are back in it (\(shell.trafficLightsOffset))")
        window.close()
    }

    /// In full screen one set of lights stands still, whole, before, during and after ⌘S. The sidebar and the bar had one each, and
    /// they faded into one another.
    // promise: bug-2281
    // promise: bug-2283
    @MainActor private static func lightsStayThroughTheSlide(favicons: FaviconCache) {
        let store = SidebarStore(), ui = SidebarUIState()
        ui.windowID = store.activeWindowID
        ui.windowFullscreen = true
        store.settings.showToolbar = true
        let window = NSWindow(contentRect: NSRect(x: -10000, y: -10000, width: 1000, height: 600), styleMask: [.borderless], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        let sidebar = SidebarView(store: store, ui: ui, actions: SidebarActions(), favicons: favicons)
        let shell = ShellView(frame: window.contentView!.bounds, background: NSView(), sidebar: sidebar, toolbar: NSView(), status: NSView(), find: NSView())
        window.contentView = shell
        shell.windowFullscreen = true
        shell.layoutSubtreeIfNeeded()
        func shown() -> [NSRect] {
            all(FullScreenLights.self, in: shell).filter { !$0.isHiddenOrHasHiddenAncestor && shell.bounds.intersects($0.convert($0.bounds, to: shell)) }.map { lights in
                var alpha: CGFloat = 1, view: NSView? = lights
                while let v = view { alpha *= v.alphaValue; view = v.superview }
                return alpha == 1 ? lights.convert(lights.bounds, to: nil) : .zero
            }
        }
        let before = shown()
        expect(before.count == 1 && before != [.zero], "one set with the sidebar shown (\(before))")
        for visible in [false, true] {
            shell.animateSidebar(visible: visible, floating: false, fullscreen: false, width: 260)
            expect(shown() == before, "the same as the sidebar slides \(visible ? "in" : "out") (\(shown()))")
            let end = Date(timeIntervalSinceNow: 5)
            // No display frames off the screen: the page's edge is moved by hand.
            let resting = shell.contentContainer.frame
            for edge in [220, 130.3, 40] as [CGFloat] {
                shell.contentContainer.frame = NSRect(x: edge, y: resting.minY, width: resting.maxX - edge, height: resting.height)
                shell.stepSidebarReveal()
                let pixel = sidebar.frame.minX * window.backingScaleFactor
                expect(pixel == pixel.rounded(), "the sidebar stands on whole pixels at \(edge) (\(sidebar.frame.minX))")
                expect(abs(sidebar.frame.maxX - edge) <= 8 && sidebar.frame.width == 260 && sidebar.alphaValue == 1, "the sidebar goes whole with the page's edge at \(edge) (\(sidebar.frame))")
            }
            shell.contentContainer.frame = resting
            while shell.slidingSidebar, Date() < end { RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.02)) }
            expect(shown() == before, "and once it is \(visible ? "in" : "out") (\(shown()))")
        }
        window.close()
    }

    private final class HomeHost: HomeDesignHost {
        let favicons: FaviconCache
        var choices = HomePageChoices()
        var asked: [String] = []
        init(_ favicons: FaviconCache) { self.favicons = favicons }
        func designSearch() {}
        func designOpen(_ site: FrequentSites.Site, _ mods: NSEvent.ModifierFlags) {}
        func designHide(_ site: FrequentSites.Site) {}
        func designExtras() -> HomeExtrasData {
            var d = HomeExtrasData()
            d.choices = choices
            d.clock = "9:41"
            d.greeting = "Good morning"
            d.defaultBar = .ask
            d.tip = (["⌘", "T"], "New Tab")
            return d
        }
        func designExtra(_ action: HomeExtraAction) { if case .toggle(let e) = action { asked.append(e.rawValue) } }
        func designBackground() -> HomeBackground? { nil }
    }

    /// The home page's foot has the default browser's buttons, or the tip where a narrow page has no room for them. It had neither.
    // promise: bug-2274
    @MainActor private static func tipShowsWhereTheBarDoesNotFit(favicons: FaviconCache) {
        let host = HomeHost(favicons), home = RiseHomeView(frame: .zero)
        home.host = host
        home.appear(first: false)
        for (width, bar) in [(900, true), (360, false), (900, true)] as [(CGFloat, Bool)] {
            home.frame = NSRect(x: 0, y: 0, width: width, height: 800)
            home.needsLayout = true
            home.layoutSubtreeIfNeeded()
            expect(all(HomeDefaultBar.self, in: home).first?.isHidden == !bar, "the bar \(bar ? "shows" : "is away") at \(width) pt")
            let tip = all(HomeTipView.self, in: home).first
            expect(tip?.isHidden == bar && (bar || (tip?.frame.height ?? 0) > 0), "the tip \(bar ? "is away" : "shows") at \(width) pt")
        }
    }

    /// An incognito window's page is one line and the box: no mark, no extras, nothing that plays in.
    @MainActor private static func incognitoPage(favicons: FaviconCache) throws {
        let host = HomeHost(favicons), home = RiseHomeView(frame: NSRect(x: 0, y: 0, width: 940, height: 700))
        host.choices.clock = true
        host.choices.greeting = true
        home.host = host
        home.light = false
        home.incognito = true
        guard let page = all(IncognitoLineView.self, in: home).first else { return expect(false, "the line is on the page") }
        page.wantsLayer = true
        home.appear(first: true)
        home.layoutSubtreeIfNeeded()
        let labels = all(NSTextField.self, in: page)
        expect(labels.map(\.stringValue) == [IncognitoPage.line], "one line, nothing else (\(labels.map(\.stringValue)))")
        expect(all(HomeHashMark.self, in: home).allSatisfy(\.isHiddenOrHasHiddenAncestor), "no mark")
        expect(all(HomeDefaultBar.self, in: home).allSatisfy(\.isHidden) && all(HomeTipView.self, in: home).allSatisfy(\.isHidden), "no foot")
        expect(all(GlyphButton.self, in: home).filter { $0.accessibilityLabel() == "Customize New Tab" }.allSatisfy(\.isHidden), "nothing to customize")
        expect(!all(NSTextField.self, in: home).contains { $0.stringValue == "9:41" && !$0.isHidden }, "no clock")
        func still(_ l: CALayer) -> Bool { l.animationKeys()?.isEmpty != false && (l.sublayers ?? []).allSatisfy(still) }
        expect(page.layer.map(still) == true, "nothing on it moves")
        let box = home.searchFrame
        expect(box.width > 0 && labels.allSatisfy { $0.frame.maxY < box.minY && $0.frame.midX == page.bounds.midX }, "centred over the box")
        expect(page.hitTest(NSPoint(x: labels[0].frame.midX, y: labels[0].frame.midY)) == nil, "a click goes through to the card")
        try snapshot(home, "incognito-page")

        let alone = IncognitoLineView()
        alone.frame = NSRect(x: 0, y: 0, width: 420, height: 380)
        alone.layoutSubtreeIfNeeded()
        expect(all(NSTextField.self, in: alone).allSatisfy { alone.bounds.contains($0.frame) && $0.intrinsicContentSize.width <= 420 }, "a small card holds it")
        var typed: [String] = []
        expect(!alone.acceptsFirstResponder, "over the box the page has the keys")
        alone.onType = { typed.append($0) }
        alone.onSearch = { typed.append("return") }
        for (key, code) in [("e", 14), ("\r", 36)] as [(String, UInt16)] {
            NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [], timestamp: 1, windowNumber: 0, context: nil, characters: key,
                             charactersIgnoringModifiers: key, isARepeat: false, keyCode: code).map(alone.keyDown)
        }
        expect(alone.acceptsFirstResponder && typed == ["e", "return"], "typing and Return bring the command bar")
        try snapshot(alone, "incognito-small")

        // Back in an ordinary window the page has its own things again.
        home.incognito = false
        home.appear(first: false)
        home.layoutSubtreeIfNeeded()
        expect(all(IncognitoLineView.self, in: home).isEmpty && all(HomeHashMark.self, in: home).first?.isHiddenOrHasHiddenAncestor == false, "the mark is back")
    }

    @MainActor private static func snapshot(_ view: NSView, _ name: String) throws {
        guard let folder = ProcessInfo.processInfo.environment["HASH_BAR_SNAPSHOTS"], let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { return }
        view.cacheDisplay(in: view.bounds, to: rep)
        try rep.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: folder).appendingPathComponent("\(name).png"))
    }

    /// Customize New Tab's switches show and hide what they name, and its panel opens from the corner and closes with the page.
    // promise: bug-2282
    @MainActor private static func customizeNewTab(favicons: FaviconCache) {
        let host = HomeHost(favicons), home = RiseHomeView(frame: NSRect(x: 0, y: 0, width: 1000, height: 800))
        let window = NSWindow(contentRect: NSRect(x: -10000, y: -10000, width: 1000, height: 800), styleMask: [.borderless], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView!.addSubview(home)
        window.orderFront(nil)
        home.host = host
        home.appear(first: false)
        home.layoutSubtreeIfNeeded()
        func shown(_ text: String) -> Bool { all(NSTextField.self, in: home).contains { $0.stringValue == text && !$0.isHidden } }
        func mark() -> Bool { all(HomeHashMark.self, in: home).first?.isHiddenOrHasHiddenAncestor == false }
        expect(mark() && !shown("9:41") && !shown("Good morning"), "the page starts with its mark alone")
        host.choices.logo = false
        host.choices.clock = true
        host.choices.greeting = true
        home.extrasChanged()
        home.layoutSubtreeIfNeeded()
        expect(!mark() && shown("9:41") && shown("Good morning"), "the clock and the greeting show, the mark doesn't")
        guard let corner = all(GlyphButton.self, in: home).first(where: { $0.accessibilityLabel() == "Customize New Tab" }) else { return expect(false, "the page has its corner button") }
        func panel() -> ListPopover? { window.childWindows?.compactMap { $0 as? ListPopover }.first { !$0.isClosing } }
        _ = corner.accessibilityPerformPress()
        let switches = panel().map { all(SettingsSwitch.self, in: $0.contentView!) } ?? []
        expect(switches.map(\.isOn) == host.choices.offered(isPrivate: false).map(host.choices.shows), "a switch for each, as it is")
        switches.first?.press()
        expect(host.asked == ["logo"], "a switch asks for its own")
        func named(_ name: String, in view: NSView) -> NSView? {
            view.accessibilityLabel() == name && view.accessibilityRole() == .button ? view : view.subviews.lazy.compactMap { named(name, in: $0) }.first
        }
        let clock = panel().flatMap { named("Clock", in: $0.contentView!) }
        expect(clock?.accessibilityPerformPress() == true && host.asked == ["logo", "clock"], "a row answers VoiceOver's press (\(host.asked))")
        panel()?.dismiss()
        host.choices.logo = true
        home.extrasChanged()
        home.layoutSubtreeIfNeeded()
        if let logo = all(HomeHashMark.self, in: home).first,
           let press = NSEvent.mouseEvent(with: .rightMouseDown, location: NSPoint(x: 500, y: 500), modifierFlags: [], timestamp: 5, windowNumber: window.windowNumber,
                                          context: nil, eventNumber: 0, clickCount: 1, pressure: 1) {
            _ = logo.menu(for: press)
            let first = panel()
            _ = home.menu(for: press)
            expect(first != nil && panel() === first, "a right-click on the mark opens the panel once")
        }
        home.isHidden = true
        expect(panel() == nil, "the panel goes with the page")
        window.close()
    }

    /// The profile switcher at the sidebar's bottom left: its list has every profile with the open one ticked, a row switches,
    /// and a second press closes it. Not there in an incognito or Blank Window. HASH_BAR_SNAPSHOTS keeps pictures.
    @MainActor private static func profileSwitcher(store: SidebarStore) {
        store.oneListPerProfile()
        let ui = SidebarUIState(), actions = SidebarActions()
        ui.windowID = store.activeWindowID
        let home = store.profileName(nil), work = store.addProfile(named: "Work")
        defer { store.deleteProfile(work.id) }
        var ran: [String] = []
        actions.performAction = { ran.append($0) }
        let window = NSWindow(contentRect: NSRect(x: -10000, y: -10000, width: 260, height: 60), styleMask: [.borderless], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        let bar = SidebarBottomBar(store: store, ui: ui, actions: actions)
        bar.frame = window.contentView!.bounds
        window.contentView!.addSubview(bar)
        bar.layoutSubtreeIfNeeded()
        window.orderFront(nil)
        let switcher = bar.left, button = switcher.button
        func name() -> String { button.accessibilityValue() as? String ?? "" }
        expect(!button.isHidden && name() == home && button.frame.minX < 20, "it knows the open profile, at the left (\(name()))")
        // The owner, 29 Dec 2026: "i wanted a simple profile icon", not a letter, a name and arrows.
        expect(button.showsSymbol("person.crop.circle") && all(NSTextField.self, in: button).isEmpty && all(NSImageView.self, in: button).count == 1, "it is one icon, as Downloads is")
        expect(button.acceptsFirstMouse(for: nil), "a click on it counts with Hash behind another app")
        expect(!all(SidebarGlyphButton.self, in: bar).contains { $0.accessibilityLabel() == "New" }, "the plus is gone")
        func open() -> ListPopover? { window.childWindows?.compactMap { $0 as? ListPopover }.first { !$0.isClosing } }
        _ = button.accessibilityPerformPress()
        guard let menu = open() else { return expect(false, "a press opens the list") }
        let words = all(NSTextField.self, in: menu.contentView!).map(\.stringValue)
        expect([home, "Work", "New Profile…"].allSatisfy { w in words.contains(w) }, "it has every profile and New Profile… (\(words))")
        expect(!words.contains { $0.contains("Space") }, "and no space (\(words))")
        _ = button.accessibilityPerformPress()
        expect(open() == nil, "a second press closes it")
        let rows = switcher.rows()
        guard let second = rows.first(where: { $0.title == "Work" }), let new = rows.first(where: { $0.title == "New Profile…" }) else { return expect(false, "its rows") }
        _ = second.run?()
        // The switcher hears of it on the main queue: this comes after it there, however busy the Mac is.
        settle()
        expect(store.shownProfile(window: ui.windowID) == work.id && name() == "Work", "Work's row shows Work, and the switcher says so (\(name()))")
        _ = new.run?()
        expect(ran == ["newProfile"], "New Profile… asks for its name (\(ran))")
        let at = button.convert(NSPoint(x: 20, y: button.bounds.midY), to: nil)
        for (n, shown) in [true, false, true, false].enumerated() {
            click(at, in: window)
            expect((open() != nil) == shown, "click \(n + 1) on it leaves its list \(shown ? "open" : "closed")")
        }
        if ProcessInfo.processInfo.environment["HASH_BAR_SNAPSHOTS"] != nil {
            for dark in [true, false] {
                window.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
                window.backgroundColor = dark ? NSColor(white: 0.13, alpha: 1) : NSColor(white: 0.95, alpha: 1)
                let side = SidebarView(store: store, ui: ui, actions: actions, favicons: FaviconCache())
                side.frame = NSRect(x: 0, y: 0, width: 260, height: 420)
                let holder = NSWindow(contentRect: NSRect(x: -10000, y: -10000, width: 260, height: 420), styleMask: [.borderless], backing: .buffered, defer: false)
                holder.isReleasedWhenClosed = false
                holder.appearance = window.appearance
                holder.backgroundColor = window.backgroundColor
                holder.contentView = side
                try? snapshot(side, "sidebar-\(dark ? "dark" : "light")")
                holder.close()
                _ = button.accessibilityPerformPress()
                if let list = open()?.contentView { try? snapshot(list, "profiles-\(dark ? "dark" : "light")") }
                _ = button.accessibilityPerformPress()
            }
        }
        window.close()
    }

    /// Waits until what the main queue has now is done: the sidebar hears of a change there.
    @MainActor private static func settle() {
        var heard = false
        DispatchQueue.main.async { heard = true }
        while !heard { RunLoop.main.run(mode: .default, before: .distantFuture) }
    }

    /// The owner, 29 Dec 2026: "every icon in the sidebar should be customizable". Each spot shows what it was given and does
    /// it, the top row closes up without the buttons that are off, and the right-click menu has the profiles whatever is there.
    @MainActor private static func everySidebarButtonCanBeAnother(favicons: FaviconCache) {
        let store = SidebarStore(), ui = SidebarUIState(), actions = SidebarActions()
        ui.windowID = store.activeWindowID
        let was = store.settings
        defer { store.settings = was }
        store.oneListPerProfile()
        let work = store.addProfile(named: "Errands")
        defer { store.deleteProfile(work.id) }
        store.settings.showToolbar = false
        store.selectTab(store.createTab(url: "https://a.example/", title: "Web").id)
        var ran: [String] = []
        actions.performAction = { ran.append($0) }
        actions.toggleDownloadsPanel = { ran.append("downloads") }
        actions.toggleExtensionsPanel = { ran.append("extensions") }
        let window = NSWindow(contentRect: NSRect(x: -10000, y: -10000, width: 300, height: 600), styleMask: [.borderless], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        let sidebar = SidebarView(store: store, ui: ui, actions: actions, favicons: favicons)
        window.contentView = sidebar
        window.orderFront(nil)
        defer { window.close() }
        func lay(_ width: CGFloat = 300) {
            settle()
            window.setContentSize(NSSize(width: width, height: 600))
            sidebar.layoutSubtreeIfNeeded()
        }
        func shown(_ view: NSView) -> [SidebarGlyphButton] {
            all(SidebarGlyphButton.self, in: view).filter { !$0.isHiddenOrHasHiddenAncestor }.sorted { $0.frame.minX < $1.frame.minX }
        }
        lay()
        let top = shown(sidebar.topBar)
        expect(top.count == 5, "the sidebar button, ← → ↻ and Search (\(top.map(\.frame)))")
        let end = top.last?.frame.maxX ?? 0
        let slots = [sidebar.topBar.corner, sidebar.dock.left, sidebar.dock.right]
        for item in SidebarButtons.Item.allCases where item != .nothing && item != .profiles {
            for slot in slots {
                store.settings.sidebarButtons.set(item, at: slot.spot)
                lay()
                expect(slot.shown == item && !slot.button.isHidden && slot.button.shownImage != nil, "\(slot.spot) shows \(item)")
                expect(slots.filter { $0.shown == item }.count == 1, "\(item) is there once")
                ran = []
                click(slot.button.convert(NSPoint(x: 16, y: 16), to: nil), in: window)
                let does = item == .downloads ? "downloads" : item == .extensions ? "extensions" : item.action
                expect(ran == [does ?? ""], "\(item) at \(slot.spot) does it (\(ran))")
            }
        }
        store.settings.sidebarButtons = SidebarButtons()
        store.settings.sidebarButtons.set(.extensions, at: .bottomRight)
        lay()
        expect(ui.extensionsAnchor === sidebar.dock.right.button && ui.downloadsAnchor == nil && ui.searchAnchor === sidebar.topBar.corner.button,
               "a panel hangs from the button that is there, not from one that was")
        store.settings.sidebarButtons.set(.nothing, at: .bottomRight)
        lay(200)
        let foot = shown(sidebar.dock)
        expect(foot.count == 2 && foot.last === sidebar.topBar.corner.button && foot.last?.frame.maxX == sidebar.dock.bounds.maxX, "Search takes the empty end of a narrow one's foot (\(foot.map(\.frame)))")
        store.settings.sidebarButtons.set(.nothing, at: .topRight)
        lay()
        expect(shown(sidebar.dock).count == 1 && shown(sidebar.topBar).last?.frame.maxX == end + 2, "with nothing at the top right, ↻ ends the row")
        for (off, count) in [(SidebarButtons.Fixed.sidebar, 3), (.forward, 2), (.refresh, 1), (.back, 0)] {
            store.settings.sidebarButtons.set(off, shown: false)
            lay()
            let row = shown(sidebar.topBar)
            expect(row.count == count, "without \(off) there are \(count) (\(row.count))")
            expect(row.last.map { $0.frame.maxX == end + 2 } ?? true, "and they end the row (\(row.map(\.frame)))")
        }
        for n in [0, 1] {
            let menu = n == 0 ? sidebar.dock.menu(for: NSEvent()) : sidebar.topBar.spaceMenu()
            let profiles = menu?.item(withTitle: "Profile")?.submenu
            let ticked = profiles?.items.filter { $0.state == .on }.map(\.title) ?? []
            expect(ticked == [store.profileName(store.shownProfile(window: ui.windowID))], "the right-click menu ticks the open profile (\(ticked))")
            let other = n == 0 ? nil : work.id
            if let at = profiles?.indexOfItem(withTitle: store.profileName(other)), at >= 0 { profiles?.performActionForItem(at: at) }
            expect(store.shownProfile(window: ui.windowID) == other, "and a row changes to its own")
            expect(profiles?.item(withTitle: "New Profile…") != nil && menu?.item(withTitle: "Customize Sidebar…") != nil, "and the way to more")
        }
    }

    /// Opening the bar made a row for each of its fifteen results, for the five in view.
    // promise: bug-2346
    @MainActor private static func barMakesTheRowsItShows(engine: SuggestionEngine, store: SidebarStore, favicons: FaviconCache) {
        let bar = CommandBarController(engine: engine, store: store)
        bar.query = "page"
        bar.fieldText = "page"
        bar.fieldTextVersion = 1
        bar.result = SuggestionResult(items: (0..<15).map {
            Suggestion(id: "p\($0)", kind: .history, title: "Page \($0)", subtitle: "", url: "https://p.example/\($0)", faviconKey: nil, symbol: nil, trailing: nil, score: 1)
        }, query: "page")
        bar.isOpen = true
        let view = CommandBarView(controller: bar, favicons: favicons)
        view.frame = NSRect(x: 0, y: 0, width: CommandBarLayout.width, height: CommandBarView.height(forRows: bar.rowPlaces))
        view.applyBeforeShowing()
        view.layoutSubtreeIfNeeded()
        expect(all(CommandBarRowView.self, in: view).count == CommandBarRowWindow.visibleRows, "only the rows in view are made")
        bar.selectedIndex = 14
        view.applyBeforeShowing()
        view.layoutSubtreeIfNeeded()
        let shown = all(CommandBarRowView.self, in: view).filter { !$0.isHidden }
        let titles = shown.flatMap { all(NSTextField.self, in: $0).map(\.stringValue) }
        expect(shown.count == CommandBarRowWindow.visibleRows && titles.contains { $0.hasPrefix("Page 14") } && !titles.contains { $0.hasPrefix("Page 9") }, "↑ from the first shows the last five (\(titles))")
    }

    /// Hiding the speaker of a tab that makes no sound made one for every tab, a third of what a folder's rows took to open.
    // promise: bug-2347
    @MainActor private static func aSilentTabHasNoSoundButton(favicons: FaviconCache) {
        let store = SidebarStore(), ui = SidebarUIState()
        ui.windowID = store.activeWindowID
        store.createTab(url: "https://quiet.example/", title: "Quiet")
        let sidebar = SidebarView(store: store, ui: ui, actions: SidebarActions(), favicons: favicons)
        sidebar.frame = NSRect(x: 0, y: 0, width: 300, height: 600)
        settle()
        sidebar.layoutSubtreeIfNeeded()
        let rows = all(TabRowView.self, in: sidebar)
        expect(!rows.isEmpty, "the tab has a row")
        for row in rows {
            let made = Mirror(reflecting: row).children.first { $0.label?.hasSuffix("soundButton") == true }.map { "\($0.value)" }
            expect(made == "nil", "a silent tab makes no speaker (\(made as Any))")
        }
    }

    /// "Go Back (⌘[)" and the other tooltips had their keys written in: after a change in Settings ▸ Shortcuts they named keys
    /// that no longer did it.
    // promise: bug-2344
    @MainActor private static func tooltipsNameTheKeysAsTheyAre(favicons: FaviconCache) {
        let store = SidebarStore(), ui = SidebarUIState(), actions = SidebarActions(), bindings = KeyBindingRegistry.shared
        ui.windowID = store.activeWindowID
        let was = store.settings
        defer { store.settings = was }
        store.settings.showToolbar = false
        store.selectTab(store.createTab(url: "https://a.example/", title: "Web").id)
        let sidebar = SidebarView(store: store, ui: ui, actions: actions, favicons: favicons)
        let bar = PaneToolbarView(paneTabID: nil, store: store, ui: ui, actions: actions)
        sidebar.frame = NSRect(x: 0, y: 0, width: 300, height: 600)
        bar.frame = NSRect(x: 0, y: 0, width: 1000, height: 42)
        func tip(_ words: String, in view: NSView) -> [String]? {
            settle()
            view.layoutSubtreeIfNeeded()
            return all(ArcTooltipAnchorView.self, in: view).first { $0.text == words }?.keys
        }
        let places: [(String, String, NSView)] = [("Go Back", "goBack", sidebar), ("Search Tabs and History", "searchTabs", sidebar),
                                                  ("Downloads", "viewDownloads", sidebar), ("Go Forward", "goForward", bar), ("Copy URL", "copyURL", bar)]
        for (words, id, view) in places {
            let before = tip(words, in: view)
            expect(before?.isEmpty == false, "\(words) has its keys (\(String(describing: before)))")
            bindings.setShortcuts([Shortcut("9", [.command, .control, .option])], for: id)
            let after = tip(words, in: view)
            expect(after != before && after?.contains("9") == true, "\(words) names the new ones (\(String(describing: after)))")
            bindings.setShortcuts([], for: id)
            expect(tip(words, in: view) == [], "and none once it has none")
            bindings.resetShortcuts(for: id)
            expect(tip(words, in: view) == before, "and its own again")
        }
    }

    /// An incognito window's sidebar starts with the sunglasses and its name, over New Tab's plus and words. A Blank Window's has no glyph.
    // promise: bug-2342
    @MainActor private static func incognitoHeader(store: SidebarStore) {
        let private_ = store.addIncognitoWindow(frame: nil), blank = store.addBlankWindow(frame: nil)
        defer { for w in [private_, blank] { store.removeWindow(w.id) } }
        for (id, name, glyph) in [(private_.focusedSpaceID, "Incognito", true), (blank.focusedSpaceID, "This Window", false)] {
            guard let id else { return expect(false, "\(name) has a list") }
            let header = SpaceHeaderView(spaceID: id, store: store, ui: SidebarUIState(), actions: SidebarActions())
            header.frame = NSRect(x: 0, y: 0, width: 240, height: 34)
            header.layoutSubtreeIfNeeded()
            let icon = all(NSImageView.self, in: header).first { !$0.isHidden && $0.image != nil }
            let label = all(NSTextField.self, in: header).first { $0.stringValue == name }
            expect((icon != nil) == glyph, "\(name) \(glyph ? "has its sunglasses" : "has no glyph")")
            expect(label != nil && (icon.map { $0.frame.maxX <= label!.frame.minX + 6 } ?? true), "\(name) is after them")
        }
    }

    /// A press and release at a point of the window, as AppKit routes the pointer's.
    /// Back, Forward and Reload are 35.5 pt wide and 28 tall, and lit up as wide boxes under the pointer.
    // promise: bug-2295
    @MainActor private static func theToolbarsHoverBoxesAreSquare() {
        let store = SidebarStore(), ui = SidebarUIState()
        ui.windowID = store.activeWindowID
        store.selectTab(store.createTab(url: "https://a.example/page", title: "A page").id)
        let bar = PaneToolbarView(paneTabID: nil, store: store, ui: ui, actions: SidebarActions())
        bar.frame = NSRect(x: 0, y: 0, width: 1000, height: 42)
        bar.layoutSubtreeIfNeeded()
        let buttons = bar.subviews.compactMap { $0 as? ToolbarGlyphButton }
        expect(buttons.contains { $0.accessibilityLabel() == "Refresh" }, "the bar has its buttons (\(buttons.map { $0.accessibilityLabel() ?? "" }))")
        for b in buttons where b.accessibilityLabel()?.hasPrefix("Add") != true {
            expect(b.hoverBox.width == b.hoverBox.height && b.hoverBox.midX == b.bounds.midX, "\(b.accessibilityLabel() ?? ""): its hover box is a square (\(b.hoverBox))")
        }
    }

    /// The pointer over the page's address: a box as tall as Dia's behind it, with Copy Link, Pin Tab and Site Settings at its end;
    /// away from it, the address alone. The box was 24 pt tall and had no buttons.
    // promise: bug-2289
    @MainActor private static func addressShowsItsButtonsUnderThePointer() {
        let store = SidebarStore(), ui = SidebarUIState(), actions = SidebarActions()
        ui.windowID = store.activeWindowID
        let was = store.settings
        defer { store.settings = was }
        let tab = store.createTab(url: "https://a.example/page", title: "A long title that goes on and on past the end of a short toolbar")
        store.selectTab(tab.id)
        var pressed: [String] = []
        actions.performAction = { pressed.append($0) }
        actions.showSiteSettings = { _, frame in pressed.append(frame == nil ? "no place" : "settings") }
        let window = NSWindow(contentRect: NSRect(x: -10000, y: -10000, width: 1000, height: 42), styleMask: [.borderless], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        for address in ToolbarOptions.AddressPlace.allCases {
            store.settings.toolbar.address = address
            let bar = PaneToolbarView(paneTabID: nil, store: store, ui: ui, actions: actions)
            bar.frame = NSRect(x: 0, y: 0, width: 1000, height: 42)
            window.contentView = bar
            window.orderFront(nil)
            bar.layoutSubtreeIfNeeded()
            guard let field = all(ToolbarURLButton.self, in: bar).first else { return expect(false, "the bar has its address") }
            expect(field.frame.height == 30 && field.frame.midY == 21, "the box is Dia's 30 pt (\(field.frame))")
            let shown = { all(ToolbarGlyphButton.self, in: field).filter { !$0.isHidden }.sorted { $0.frame.minX < $1.frame.minX } }
            let label = { all(NSTextField.self, in: field)[0].frame }
            let rest = label()
            expect(shown().isEmpty, "no buttons without the pointer")
            func pointer(_ type: NSEvent.EventType) {
                let e = NSEvent.enterExitEvent(with: type, location: field.convert(NSPoint(x: 40, y: 15), to: nil), modifierFlags: [], timestamp: 0,
                                               windowNumber: window.windowNumber, context: nil, eventNumber: 0, trackingNumber: 0, userData: nil)!
                if type == .mouseEntered { field.mouseEntered(with: e) } else { field.mouseExited(with: e) }
                field.layoutSubtreeIfNeeded()
            }
            pointer(.mouseEntered)
            expect(shown().map { $0.accessibilityLabel() } == ["Copy Link", "Pin Tab", "Site Settings"], "Dia's three, in its order (\(shown().map { $0.accessibilityLabel() ?? "" }))")
            expect(shown().allSatisfy { field.bounds.contains($0.frame) }, "inside the box")
            expect(label().minX == rest.minX && label().maxX <= shown()[0].frame.minX + 4, "the address stays where it is, clear of them (\(rest), \(label()))")
            pressed = []
            for b in shown() { click(b.convert(NSPoint(x: b.bounds.midX, y: b.bounds.midY), to: nil), in: window) }
            expect(pressed == ["copyURL", "pinTab", "settings"], "each does what it says (\(pressed))")
            bar.holdAddressForSiteControls(true)
            pointer(.mouseExited)
            expect(shown().count == 3, "they stay while the site's panel hangs from them")
            bar.holdAddressForSiteControls(false)
            field.layoutSubtreeIfNeeded()
            expect(shown().isEmpty && label() == rest, "gone with the panel")
            bar.holdAddressForSiteControls(true)
            pointer(.mouseEntered)
            pointer(.mouseExited)
            expect(shown().isEmpty, "a panel opened from elsewhere holds nothing")
            bar.holdAddressForSiteControls(false)
            pointer(.mouseEntered)
            pointer(.mouseExited)
            expect(shown().isEmpty && label() == rest, "gone with the pointer")
        }
        window.close()
    }

    /// Developer Mode's toolbar is the page's ordinary one with a dashed line, the whole address and one button for the tools.
    @MainActor private static func theDeveloperBar() throws {
        let store = SidebarStore(), ui = SidebarUIState(), actions = SidebarActions()
        ui.windowID = store.activeWindowID
        let was = store.settings
        defer { store.settings = was }
        var did: [String] = []
        actions.performAction = { did.append($0) }
        actions.focusPane = { _ in did.append("focus") }
        let page = store.createTab(url: "http://localhost:3000/projects/atlas?tab=files", title: "Atlas"), other = store.createTab(url: "https://a.example/page", title: "A page")
        store.selectTab(page.id)
        let window = NSWindow(contentRect: NSRect(x: -10000, y: -10000, width: 900, height: 42), styleMask: [.borderless], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        func save(_ name: String, _ view: NSView) throws {
            guard let folder = ProcessInfo.processInfo.environment["HASH_BAR_SNAPSHOTS"] else { return }
            let image = view.bitmapImageRepForCachingDisplay(in: view.bounds)!
            view.cacheDisplay(in: view.bounds, to: image)
            try image.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: folder).appendingPathComponent("\(name).png"))
        }
        func bar(_ pane: UUID?, width: CGFloat) -> PaneToolbarView {
            window.setContentSize(NSSize(width: width, height: 42))
            let bar = PaneToolbarView(paneTabID: pane, store: store, ui: ui, actions: actions)
            bar.frame = NSRect(x: 0, y: 0, width: width, height: 42)
            window.contentView = bar
            window.orderFront(nil)
            bar.layoutSubtreeIfNeeded()
            return bar
        }
        func pointer(_ type: NSEvent.EventType, _ field: NSView) {
            let e = NSEvent.enterExitEvent(with: type, location: field.convert(NSPoint(x: 60, y: 15), to: nil), modifierFlags: [], timestamp: 0,
                                           windowNumber: window.windowNumber, context: nil, eventNumber: 0, trackingNumber: 0, userData: nil)!
            if type == .mouseEntered { field.mouseEntered(with: e) } else { field.mouseExited(with: e) }
            field.layoutSubtreeIfNeeded()
        }
        for line in [true, false] {
            store.settings.toolbar.showsLine = line
            let b = bar(nil, width: 900)
            let lines = all(DeveloperLineView.self, in: b).filter { !$0.isHidden }
            expect(lines.count == 1 && lines[0].frame.height == 1 && lines[0].frame.width == 900, "the dashed line shows, whatever Settings says of the plain one (\(lines.map(\.frame)))")
        }
        let alone = bar(nil, width: 900)
        guard let tools = all(DeveloperMenuButton.self, in: alone).first, let field = all(ToolbarURLButton.self, in: alone).first else { return expect(false, "it has its button and its address") }
        let names = alone.subviews.compactMap { $0 as? ToolbarGlyphButton }.filter { !$0.isHidden }.compactMap { $0.accessibilityLabel() }
        expect(!names.contains { ["Console", "Network", "Inspect Element", "Capture Window"].contains($0) }, "no tool has a button of its own (\(names))")
        expect(tools.frame.height == 28 && tools.frame.midY == 21, "the Developer button is 28 pt tall, in the bar's middle (\(tools.frame))")
        expect(all(NSTextField.self, in: field)[0].stringValue == "http://localhost:3000/projects/atlas?tab=files", "the whole address shows (\(all(NSTextField.self, in: field)[0].stringValue))")
        expect(field.frame.maxX <= tools.frame.minX, "clear of the button (\(field.frame), \(tools.frame))")
        try save("developer-rest", alone)
        let copy = { all(ToolbarGlyphButton.self, in: field).filter { !$0.isHidden }.compactMap { $0.accessibilityLabel() } }
        expect(copy().isEmpty, "Copy Link waits for the pointer")
        pointer(.mouseEntered, field)
        expect(copy() == ["Copy Link"], "Copy Link shows under the pointer (\(copy()))")
        try save("developer-hover", alone)
        pointer(.mouseExited, field)
        expect(copy().isEmpty, "and goes with it")

        HashMenuHooks.install()
        HashMenu.heedsPointer = false
        func key(_ code: UInt16) {
            NSApp.postEvent(NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [], timestamp: 200, windowNumber: 0, context: nil, characters: "", charactersIgnoringModifiers: "", isARepeat: false, keyCode: code)!, atStart: false)
        }
        let rows = DeveloperMenuRows.sections.flatMap { $0 }
        for (n, id) in rows.enumerated() {
            did = []
            for code in Array(repeating: UInt16(125), count: n + 1) + [36] { key(code) }
            expect(tools.accessibilityPerformPress(), "the button can be pressed")
            expect(did == [id], "row \(n + 1) of its list is \(id) (\(did))")
        }
        var held = false
        DispatchQueue.main.async {
            held = tools.isHeld
            key(53)
        }
        did = []
        _ = tools.accessibilityPerformPress()
        expect(held && !tools.isHeld && did.isEmpty, "it stays lit while its list is open, and only then (\(held), \(tools.isHeld), \(did))")

        ui.splitPaneIDs = [page.id, other.id]
        let pane = bar(page.id, width: 520)
        guard let small = all(DeveloperMenuButton.self, in: pane).first, let paneField = all(ToolbarURLButton.self, in: pane).first else { return expect(false, "a split pane has them too") }
        expect(small.compact && small.frame.width < tools.frame.width, "with a glyph for its name")
        expect(all(NSTextField.self, in: paneField)[0].stringValue == "localhost:3000/projects/atlas?tab=files", "and the address without its scheme (\(all(NSTextField.self, in: paneField)[0].stringValue))")
        expect(all(DeveloperLineView.self, in: pane).contains { !$0.isHidden }, "and the dashed line")
        try save("developer-split", pane)
        let plain = bar(other.id, width: 520)
        expect(all(DeveloperMenuButton.self, in: plain).isEmpty && all(DeveloperLineView.self, in: plain).allSatisfy(\.isHidden), "the pane beside it, on another site, has neither")
        try save("developer-split-other", plain)
        for dark in [true, false] {
            let menu = DeveloperMenu.make(actions) { nil }
            menu.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
            guard let panel = MenuPanel(menu) else { return expect(false, "the list opens") }
            expect(HashMenu.size(of: menu)?.width == panel.size.width, "its width is known before it opens")
            panel.setFrame(NSRect(x: -5000, y: 100, width: panel.size.width, height: panel.size.height), display: true)
            try save("developer-list-\(dark ? "dark" : "light")", panel.contentView!)
        }
        window.close()
    }

    /// The open tab of a site in Developer Mode had 2 pt of yellow and black round it.
    @MainActor private static func theDeveloperTabsRing() {
        let ring = FocusRingLayer(developer: .white, radius: 12)
        ring.frame = CGRect(x: 0, y: 0, width: 240, height: 36)
        ring.layoutSublayers()
        let shown = (ring.sublayers ?? []).compactMap { $0 as? CAShapeLayer }.filter { !$0.isHidden && $0.strokeColor != nil }
        expect(shown.count == 1 && shown[0].lineWidth == CGFloat(DeveloperMark.lineWidth), "one thin line (\(shown.map(\.lineWidth)))")
        expect(shown[0].lineDashPattern?.map(\.doubleValue) == DeveloperMark.dash, "with the toolbar's dashes")
        expect(shown[0].path.map { ring.bounds.contains($0.boundingBox.insetBy(dx: -0.5, dy: -0.5)) } == true, "inside the row")
    }

    /// A toolbar that hides itself slid away while its address was being typed in, and left the box behind over the page.
    // promise: bug-2293
    @MainActor private static func floatingToolbarStaysWhileItsAddressIsEdited() {
        let window = NSWindow(contentRect: NSRect(x: -10000, y: -10000, width: 1000, height: 600), styleMask: [.borderless], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        let shell = ShellView(frame: window.contentView!.bounds, background: NSView(), sidebar: NSView(), toolbar: NSView(), status: NSView(), find: NSView())
        window.contentView = shell
        shell.hasTab = true
        shell.paneCards.first?.hasPage = true
        shell.autoHideToolbar = true
        shell.layoutSubtreeIfNeeded()
        guard let card = shell.paneCards.first, card.toolbarIsFloating else { return expect(false, "the bar floats over its page") }
        var now: TimeInterval = 100, editing = true
        shell.toolbarNow = { now }
        shell.toolbarPointer = { NSPoint(x: 600, y: 100) }
        shell.holdsFloatingToolbar = { editing }
        shell.bringFloatingToolbarOut()
        func wait() { for _ in 0..<5 { now += 2; shell.sampleToolbarPointer() } }
        wait()
        expect(card.toolbarRevealed, "out while the address is edited, the pointer down in the page")
        editing = false
        wait()
        expect(!card.toolbarRevealed, "gone once it isn't")
        window.close()
    }

    /// Edited in the toolbar, the address keeps its box, and the suggestions hang under it with the page between them. They
    /// were one panel over the whole toolbar.
    // promise: bug-2290
    @MainActor private static func suggestionsHangUnderTheAddress(engine: SuggestionEngine, store: SidebarStore, favicons: FaviconCache) {
        for light in [true, false] {
            let bar = CommandBarController(engine: engine, store: store)
            let items = lists(store).first { $0.2.count > 1 }!.2
            bar.query = "a"
            bar.fieldText = "a"
            bar.fieldTextVersion = 1
            bar.result = SuggestionResult(items: items, query: "a")
            bar.isOpen = true
            let fill: NSColor = light ? .white : .black
            bar.developer = CommandBarDeveloperInput(boxWidth: 500, inputHeight: 30, boxX: 60, textX: 10, font: .systemFont(ofSize: 13), fill: fill, light: light)
            let whole = CommandBarView(controller: bar, favicons: favicons), view = whole.body
            let size = NSSize(width: 600, height: ToolbarAddressPanel.height(rows: bar.rowPlaces, boxHeight: 30)), room = ToolbarAddressPanel.shadowRoom
            let window = NSWindow(contentRect: NSRect(origin: NSPoint(x: -10000, y: -10000), size: size), styleMask: [.borderless], backing: .buffered, defer: false)
            window.isReleasedWhenClosed = false
            // The Mac's own look is the other one: the field reads on the toolbar's colour all the same.
            window.appearance = NSAppearance(named: light ? .darkAqua : .aqua)
            window.contentView = whole
            window.setContentSize(NSSize(width: size.width + 2 * room, height: size.height + room))
            whole.applyBeforeShowing()
            whole.layoutSubtreeIfNeeded()
            expect(view.frame == NSRect(origin: NSPoint(x: room, y: 0), size: size), "room for the shadow round it (\(view.frame))")
            guard let outline = (view.layer?.mask as? CAShapeLayer)?.path else { return expect(false, "the bar has an outline") }
            expect(outline.contains(CGPoint(x: 300, y: 15)), "the address's box")
            expect(!outline.contains(CGPoint(x: 300, y: 33)) && !outline.contains(CGPoint(x: 30, y: 15)) && !outline.contains(CGPoint(x: 580, y: 15)),
                   "nothing over the toolbar round it, or between it and the suggestions")
            expect(outline.contains(CGPoint(x: 30, y: 60)) && outline.contains(CGPoint(x: 580, y: 60)), "the suggestions under it")
            let rows = all(CommandBarRowView.self, in: view).filter { !$0.isHidden }
            expect(rows.allSatisfy { $0.convert($0.bounds, to: view).minY >= 36 + CommandBarLayout.inset }, "every row is in them")
            expect(abs(size.height - rows.map { $0.convert($0.bounds, to: view).maxY }.max()! - CommandBarLayout.inset) < 0.6, "which end under the last")
            let field = all(NSTextField.self, in: view).first { $0.isEditable }!
            expect(field.frame.minX >= 60 && field.frame.maxX <= 560 && field.frame.maxY <= 30, "what is typed is in the box (\(field.frame))")
            expect(field.effectiveAppearance.bestMatch(from: [.aqua, .darkAqua]) == (light ? .aqua : .darkAqua), "and reads on the toolbar's colour")
            window.close()
        }
    }

    /// Nothing of the page or the desktop comes through the bar, over a page and under the toolbar's address (the owner, 25 Dec 2026).
    // promise: bug-2303
    @MainActor private static func barIsSolid(engine: SuggestionEngine, store: SidebarStore, favicons: FaviconCache) {
        let view = CommandBarView(controller: CommandBarController(engine: engine, store: store), favicons: favicons)
        expect(all(NSVisualEffectView.self, in: view).isEmpty, "the bar blurs nothing")
        for dark in [true, false] {
            view.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
            view.applyBeforeShowing()
            let ground = all(CommandBarColorView.self, in: view).first?.color
            expect(ground == NSColor(DialogPalette(dark: dark).card) && ground?.alphaComponent == 1, "its ground is the dialogs' colour, solid: \(ground as Any)")
        }
    }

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
