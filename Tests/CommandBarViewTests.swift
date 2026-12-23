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
        lightsKeepTheirPlace()
        sidebarKeepsItsIcons(favicons: favicons)
        searchKeepsItsPlace(favicons: favicons)
        eachSpaceKeepsItsOpenTabLit(favicons: favicons)
        listHangsFromThePressedButton(store: store)
        sidebarButtonStaysThroughTheSlide(favicons: favicons)
        lightsStayThroughTheSlide(favicons: favicons)
        lightsOfASidebarOnTheRight(favicons: favicons)
        aNarrowSidebarsButtonStandsStill(favicons: favicons)
        tipShowsWhereTheBarDoesNotFit(favicons: favicons)
        customizeNewTab(favicons: favicons)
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
        let window = PestoWindow(contentRect: NSRect(x: -10000, y: -10000, width: 900, height: 600),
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
                for name in ["Search Tabs and History", "Downloads", "New"] {
                    expect(shown.filter { $0.accessibilityLabel() == name }.count == 1, "\(name) shows at \(width) pt, toolbar \(toolbar ? "shown" : "hidden")")
                }
                expect(frames.allSatisfy(sidebar.bounds.contains), "all inside the sidebar at \(width) pt (\(frames))")
                let clash = frames.indices.contains { i in frames.indices.contains { $0 > i && frames[i].insetBy(dx: 0.5, dy: 0.5).intersects(frames[$0]) } }
                if let search = shown.first(where: { $0.accessibilityLabel() == "Search Tabs and History" }) {
                    expect(search.active == (search.superview is SpaceDockView ? nil : ui.appActive), "Search has its row's tone at \(width) pt")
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
        let dock = SpaceDockView(store: store, ui: ui, actions: actions), toolbars = NSView(frame: NSRect(x: 500, y: 10, width: 32, height: 32))
        dock.frame = NSRect(x: 0, y: 0, width: 260, height: 60)
        for v in [dock, toolbars] { window.contentView!.addSubview(v) }
        ui.downloadsAnchors.add(toolbars)
        dock.layoutSubtreeIfNeeded()
        window.orderFront(nil)
        expect(ui.downloadsAnchor === toolbars, "from the keyboard it is the toolbar's")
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
            for edge in [220, 130, 40] as [CGFloat] {
                shell.contentContainer.frame = NSRect(x: edge, y: resting.minY, width: resting.maxX - edge, height: resting.height)
                shell.stepSidebarReveal()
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
        func mark() -> Bool { all(HomePestoMark.self, in: home).first?.isHiddenOrHasHiddenAncestor == false }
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
        if let logo = all(HomePestoMark.self, in: home).first,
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
