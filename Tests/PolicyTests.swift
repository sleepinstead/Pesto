import AppKit

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private(set) var openedURLs: [URL] = []

    func application(_ application: NSApplication, open urls: [URL]) {
        openedURLs.append(contentsOf: urls)
    }
}

/// App policies tested without browser windows or Chromium.
@main
enum PolicyTests {
    private static var checks = 0

    @MainActor
    static func main() throws {
        extensionLaunch()
        extensionLaunchWithoutATab()
        devToolsToggle()
        sidebarWheel()
        sidebarPenPan()
        sidebarShiftWheel()
        pageContextMenuFocus()
        featureFlags()
        liveScheduler()
        try webHandoff()
        try defaultBrowserPicker()
        try openWithPDF()
        try hardenedRuntimeAsChrome()
        print("Policies: \(checks) checks passed")
    }

    // promise: bug-746
    private static func sidebarWheel() {
        func event(_ unit: CGScrollEventUnit, x: Int32, y: Int32 = 0, phase: NSEvent.Phase = [],
                   momentum: Int64 = 0) -> NSEvent {
            let wheel = CGEvent(scrollWheelEvent2Source: nil, units: unit, wheelCount: 2, wheel1: y, wheel2: x, wheel3: 0)!
            wheel.setIntegerValueField(.scrollWheelEventScrollPhase, value: Int64(phase.rawValue))
            wheel.setIntegerValueField(.scrollWheelEventMomentumPhase, value: momentum)
            return NSEvent(cgEvent: wheel)!
        }

        var wheel = WheelSpaceSwitch()
        // Smoothing divides a side-wheel flick into small, phase-less pixel events.
        let flick = event(.pixel, x: -5)
        let steps = (0..<3).compactMap { frame in
            flick.sidebarWheelLines.map { wheel.step(dx: $0, inverted: false, at: 1 + Double(frame) * 0.01) }
        }
        expect(steps == [0, 0, 1], "a smoothed sideways flick accumulates in lines and switches one space")
        expect(event(.line, x: 2).sidebarWheelLines == 2, "a line wheel keeps its distance and direction")
        expect(event(.pixel, x: 0, y: 5).sidebarWheelLines == nil, "vertical smoothing scrolls the list")
        expect(event(.pixel, x: 5, phase: .changed).sidebarWheelLines == nil, "the trackpad swipe owns its phases")
        expect(event(.pixel, x: 5, momentum: 1).sidebarWheelLines == nil, "momentum cannot start a wheel switch")
    }

    // promise: bug-1083
    /// A Wacom pen's Pan/Scroll: line-unit wheel events with a gesture phase page over the sidebar like a wheel,
    /// as they did up to 0.1.59; pixel events with a phase stay the trackpad swipe's.
    private static func sidebarPenPan() {
        func event(_ unit: CGScrollEventUnit, _ x: Int32, _ y: Int32, _ phase: NSEvent.Phase, _ momentum: Int64) -> NSEvent {
            let wheel = CGEvent(scrollWheelEvent2Source: nil, units: unit, wheelCount: 2, wheel1: y, wheel2: x, wheel3: 0)!
            wheel.setIntegerValueField(.scrollWheelEventScrollPhase, value: Int64(phase.rawValue))
            wheel.setIntegerValueField(.scrollWheelEventMomentumPhase, value: momentum)
            return NSEvent(cgEvent: wheel)!
        }
        expect(event(.line, -3, 0, .began, 0).sidebarWheelLines == -3, "a pen pan's first event pages")
        expect(event(.line, 2, 0, .changed, 0).sidebarWheelLines == 2, "a pen pan's sideways drag pages")
        expect(event(.line, 0, 3, .changed, 0).sidebarWheelLines == nil, "a pen pan's vertical drag scrolls the list")
        expect(event(.pixel, 5, 0, .began, 0).sidebarWheelLines == nil, "a trackpad swipe keeps its phases")
    }

    // promise: bug-925
    private static func sidebarShiftWheel() {
        // Recent macOS versions turn a synthetic Shift wheel sideways before delivery.
        // Model the line event reported on macOS 15, where the vertical delta was left intact.
        final class VerticalWheel: NSEvent {
            var shift = false
            override var hasPreciseScrollingDeltas: Bool { false }
            override var scrollingDeltaX: CGFloat { 0 }
            override var scrollingDeltaY: CGFloat { -2 }
            override var modifierFlags: NSEvent.ModifierFlags { shift ? .shift : [] }
            override var phase: NSEvent.Phase { [] }
            override var momentumPhase: NSEvent.Phase { [] }
        }
        let wheel = VerticalWheel()
        expect(wheel.sidebarWheelLines == nil, "a plain vertical wheel scrolls the list")
        wheel.shift = true
        expect(wheel.sidebarWheelLines == -2, "Shift pages even when the wheel stays vertical")
    }

    @MainActor
    private static func webHandoff() throws {
        let plist = try Data(contentsOf: URL(fileURLWithPath: "resources/Info.plist"))
        let info = try PropertyListSerialization.propertyList(from: plist, format: nil) as? [String: Any]
        expect((info?["NSUserActivityTypes"] as? [String])?.contains(NSUserActivityTypeBrowsingWeb) == true,
               "macOS can offer Pesto for web Handoff")

        let app = NSApplication.shared
        app.setActivationPolicy(.prohibited)
        let receiver = AppDelegate()
        let delegate: NSApplicationDelegate = receiver
        let web = NSUserActivity(activityType: NSUserActivityTypeBrowsingWeb)
        let other = NSUserActivity(activityType: "com.example.other")
        expect(delegate.application?(app, willContinueUserActivityWithType: web.activityType) == true, "accept a web Handoff")
        expect(delegate.application?(app, willContinueUserActivityWithType: other.activityType) == false, "decline unrelated activities")

        func resume(_ activity: NSUserActivity) -> Bool? {
            delegate.application?(app, continue: activity, restorationHandler: { _ in })
        }
        expect(resume(web) == false, "a missing webpage cannot be continued")
        web.webpageURL = URL(string: "https:/missing-host")
        expect(resume(web) == false, "a web address without a host is ignored")
        let urls = ["http://example.test/", "https://example.test/a%20b?q=1#part"].map { URL(string: $0)! }
        other.webpageURL = urls[0]
        expect(resume(other) == false, "a webpage on an unrelated activity is ignored")
        for url in urls {
            web.webpageURL = url
            expect(resume(web) == true, "continue a handed-off web page")
        }
        expect(receiver.openedURLs == urls, "only the accepted pages reach normal URL opening, once each and intact")
    }

    // promise: bug-452
    /// bug-452: System Settings ▸ Desktop & Dock ▸ Default web browser lists only the apps that open
    /// http and https links and both public.html and public.xhtml files (DesktopSettings.appex asks
    /// LSOpenWithMenuConstructor for that set). With public.html alone, Pesto was missing from it.
    private static func defaultBrowserPicker() throws {
        let plist = try Data(contentsOf: URL(fileURLWithPath: "resources/Info.plist"))
        let info = try PropertyListSerialization.propertyList(from: plist, format: nil) as? [String: Any]
        let schemes = (info?["CFBundleURLTypes"] as? [[String: Any]] ?? [])
            .flatMap { $0["CFBundleURLSchemes"] as? [String] ?? [] }
        expect(schemes.contains("http") && schemes.contains("https"), "Pesto opens http and https links")
        let types = (info?["CFBundleDocumentTypes"] as? [[String: Any]] ?? [])
            .filter { ($0["CFBundleTypeRole"] as? String) == "Viewer" }
            .flatMap { $0["LSItemContentTypes"] as? [String] ?? [] }
        expect(types.contains("public.html"), "Pesto views HTML files")
        expect(types.contains("public.xhtml"), "Pesto views XHTML files, so the system's default browser picker lists it")
    }

    /// Finder's Open With lists Pesto for a PDF, which opens in Chrome's PDF viewer, as a link from
    /// another app does. Pesto is only an Alternate for it: Preview stays the PDF app a double-click opens.
    private static func openWithPDF() throws {
        let plist = try Data(contentsOf: URL(fileURLWithPath: "resources/Info.plist"))
        let info = try PropertyListSerialization.propertyList(from: plist, format: nil) as? [String: Any]
        let pdf = (info?["CFBundleDocumentTypes"] as? [[String: Any]] ?? [])
            .filter { ($0["LSItemContentTypes"] as? [String] ?? []).contains("com.adobe.pdf") }
        expect(pdf.count == 1, "Pesto declares PDF documents once, so Open With lists it")
        expect(pdf.first?["CFBundleTypeRole"] as? String == "Viewer", "Pesto only views PDFs")
        expect(pdf.first?["LSHandlerRank"] as? String == "Alternate", "Pesto never takes over PDFs from Preview")
    }

    // promise: bug-1793
    /// bug-1793: 1.0.0 signed the app and every helper with CEF's cefclient set of hardened-runtime exceptions: JIT,
    /// unsigned executable memory, library validation off and DYLD environment variables, which let
    /// DYLD_INSERT_LIBRARIES load any library into Pesto (r/browsers asked about it; Chrome, Crest and Ardia carry none
    /// of that). Signed as Chrome signs its own (chrome/installer/mac/signing/parts.py): no exception for the app, JIT
    /// for the Renderer and GPU helpers, library validation off for the plain helper alone, which loads the Widevine
    /// CDM Google signs (as Arc and Dia), and nothing for the Alerts helpers. scripts/check-hardened-runtime.sh holds a
    /// signed build to the same table.
    private static func hardenedRuntimeAsChrome() throws {
        func exceptions(_ path: String?) throws -> Set<String> {
            guard let path else { return [] }
            let data = try Data(contentsOf: URL(fileURLWithPath: path))
            let plist = try PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any] ?? [:]
            return Set(plist.filter { $0.key.hasPrefix("com.apple.security.cs.") && $0.value as? Bool == true }.map(\.key))
        }
        // The file scripts/build.sh signs a helper with, nil for none.
        func helperEntitlements(_ helper: String) throws -> String? {
            let process = Process()
            process.executableURL = URL(fileURLWithPath: "scripts/helper-entitlements.sh")
            process.arguments = ["/Applications/Pesto.app/Contents/Frameworks/Pesto Framework.framework/Helpers/\(helper).app"]
            let pipe = Pipe()
            process.standardOutput = pipe
            try process.run()
            let out = pipe.fileHandleForReading.readDataToEndOfFile()
            process.waitUntilExit()
            let path = String(decoding: out, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
            return path.isEmpty ? nil : path
        }
        let app = try exceptions("resources/Pesto.entitlements")
        expect(app.isEmpty,
               "the app claims no hardened-runtime exception: no DYLD variables, unsigned memory, JIT or foreign libraries")
        let jit: Set = ["com.apple.security.cs.allow-jit"]
        let widevine: Set = ["com.apple.security.cs.disable-library-validation"]
        let helpers: [(String, Set<String>)] = [
            ("Pesto Host", widevine), ("Pesto Host (Aperitif)", widevine), ("Pesto Host (Renderer)", jit), ("Pesto Host (GPU)", jit),
            ("Pesto Host (Aperitif Renderer)", jit), ("Pesto Host (Aperitif GPU)", jit), ("Pesto Host (Alerts)", []),
            ("Pesto Helper", widevine), ("Pesto Helper (Aperitif)", widevine), ("Pesto Helper (Plugin)", widevine),
            ("Pesto Helper (Renderer)", jit), ("Pesto Helper (GPU)", jit),
            ("Pesto Helper (Aperitif Renderer)", jit), ("Pesto Helper (Aperitif GPU)", jit),
            ("Pesto Helper (Alerts)", []), ("Pesto Helper (Aperitif Alerts)", []),
        ]
        for (helper, want) in helpers {
            let got = try exceptions(helperEntitlements(helper))
            expect(got == want, "\(helper) claims \(want.sorted()) as Chrome's does, not \(got.sorted())")
        }
    }

    /// bug-41: a click never reaches an extension turned off in chrome://extensions (Chromium crashed
    /// on it). bug-22: nor one the page's profile doesn't have; that click does nothing.
    // promise: bug-22 bug-41
    private static func extensionLaunch() {
        typealias E = ExtensionLaunch.Extension
        let popup = E(id: "pop", popupPath: "popup.html", optionsPath: "options.html")
        let options = E(id: "opt", popupPath: nil, optionsPath: "settings.html")
        let bare = E(id: "bare")
        let off = E(id: "off", popupPath: "popup.html", enabled: false)
        let all = [popup, options, bare, off]
        expect(ExtensionLaunch.decide("pop", available: all, hasPage: true) == .runAction, "with a page, Chrome runs the action")
        expect(ExtensionLaunch.decide("off", available: all, hasPage: true) == .nothing,
               "a click never reaches an extension turned off in chrome://extensions")
        expect(ExtensionLaunch.decide("off", available: all, hasPage: false) == .nothing, "not even without a page")
        expect(ExtensionLaunch.fallback(off) == .nothing, "nor when Chrome's action failed")
        expect(ExtensionLaunch.decide("gone", available: all, hasPage: true) == .nothing, "an extension of another profile does nothing")
        expect(ExtensionLaunch.decide("pop", available: all, hasPage: false) == .popupWindow(url: "chrome-extension://pop/popup.html"),
               "no page: the popup page in its own window")
        expect(ExtensionLaunch.decide("opt", available: all, hasPage: false) == .openTab(url: "chrome-extension://opt/settings.html"),
               "no popup: the options page in a tab")
        expect(ExtensionLaunch.decide("bare", available: all, hasPage: false) == .openTab(url: "chrome://extensions/?id=bare"),
               "neither: Chrome's details page for it")
    }

    /// bug-1646: NordPass's popup asks for the active tab and closes at once in a window with none
    /// selected, so its button did nothing there. Without a tab its own page opens in a tab instead; with a tab,
    /// or in a private window, and for every other extension, nothing changes.
    private static func extensionLaunchWithoutATab() {
        typealias E = ExtensionLaunch.Extension
        let nordPass = E(id: "eiaeiblijfjekdanodkjadfinkhbfgcd", popupPath: "popup.html")
        let popup = E(id: "pop", popupPath: "popup.html")
        let all = [nordPass, popup]
        expect(ExtensionLaunch.decide(nordPass.id, available: all, hasPage: false, noTab: true)
               == .openTab(url: "chrome-extension://eiaeiblijfjekdanodkjadfinkhbfgcd/app.html"),
               "no tab: NordPass's own page in a tab, not its popup that closes itself")
        expect(ExtensionLaunch.decide(nordPass.id, available: all, hasPage: true, noTab: false) == .runAction,
               "with a tab NordPass runs Chrome's action")
        expect(ExtensionLaunch.decide(nordPass.id, available: all, hasPage: false, noTab: false)
               == .popupWindow(url: "chrome-extension://eiaeiblijfjekdanodkjadfinkhbfgcd/popup.html"),
               "a tab but no toolbar to hang from (or a private window): its popup in a window, as before")
        expect(ExtensionLaunch.decide("pop", available: all, hasPage: false, noTab: true) == .popupWindow(url: "chrome-extension://pop/popup.html"),
               "no tab: any other extension's popup still opens in a window of its own")
        let off = E(id: nordPass.id, popupPath: "popup.html", enabled: false)
        expect(ExtensionLaunch.decide(off.id, available: [off], hasPage: false, noTab: true) == .nothing,
               "never when NordPass is turned off")
    }

    // promise: bug-88 bug-138
    /// DevTools' toggle, and the developer bar's Console, Network and Inspect as Chrome runs them (bug-88).
    /// bug-138: the developer bar's Console and Network switch open DevTools to their panel and close
    /// them only when that panel already shows; a press while they open picks the panel.
    private static func devToolsToggle() {
        var t = DevToolsToggle()
        expect(t.toggle() == .show && t.state == .opening, "closed: a press opens")
        t.didOpen()
        expect(t.toggle() == .close && t.state == .closing(reopen: false), "open: a press closes")
        expect(t.toggle() == .none && t.state == .closing(reopen: true), "closing: a press is remembered, not sent")
        expect(t.toggle() == .none && t.state == .closing(reopen: false), "a third press takes it back")
        expect(t.didClose() == .none && t.state == .closed, "closed with nothing pending stays closed")
        _ = t.toggle()
        t.didOpen()
        _ = t.toggle()
        expect(t.show() == .none && t.state == .closing(reopen: true), "Inspect Element while closing waits for the close")
        expect(t.didClose() == .show && t.state == .opening, "and opens them once closed")
        t.didOpen()
        expect(t.show() == .show && t.state == .open, "Inspect Element on open DevTools moves them to the element")
        var external = DevToolsToggle()
        external.didOpen()
        expect(external.state == .open && external.toggle() == .close, "DevTools opened from Chromium's menu close on the next press")
        var userClosed = DevToolsToggle()
        _ = userClosed.toggle()
        userClosed.didOpen()
        expect(userClosed.didClose() == .none && userClosed.toggle() == .show, "closed from DevTools' own button: the next press opens")

        // The developer bar and ⌥⌘J/⌥⌘C (bug-88): Console and Network switch panels, close only their own (bug-138).
        var bar = DevToolsToggle()
        expect(bar.run(.console) == (.show, "console"), "Console on closed DevTools opens them on the Console")
        expect(bar.run(.network) == (.none, "network") && bar.state == .opening, "pressed while they open: they open on Network instead")
        bar.didOpen()
        bar.didShowPanel("console")
        expect(bar.run(.network) == (.frontend, "network") && bar.state == .open, "Network on the Console switches panel, DevTools stay open")
        expect(bar.run(.network) == (.close, nil) && bar.state == .closing(reopen: false),
               "pressed again before the frontend reports the switch: Network shows, so it closes")
        expect(bar.run(.network) == (.none, "network") && bar.state == .closing(reopen: true), "pressed while closing: reopened on Network")
        expect(bar.run(.console) == (.none, nil) && bar.state == .closing(reopen: false), "a second press takes the reopen back")
        expect(bar.run(.console) == (.none, "console"), "a third asks again, on the Console")
        expect(bar.didClose() == .show && bar.panel == nil, "once closed they reopen, the old panel forgotten")
        bar.didOpen()
        bar.didShowPanel("elements")
        expect(bar.run(.console) == (.frontend, "console"), "Console on Elements switches")
        bar.didShowPanel("console")
        expect(bar.run(.console) == (.close, nil), "Console on the Console closes")
        expect(bar.didClose() == .none && bar.state == .closed && bar.panel == nil, "and stays closed")
        bar.didShowPanel("network")
        expect(bar.panel == nil, "a report from a closed frontend is dropped")
        var unknown = DevToolsToggle()
        unknown.didOpen()
        expect(unknown.run(.console) == (.frontend, "console"), "a frontend that never said its panel: switch, never close")
        bar = DevToolsToggle()
        _ = bar.run(.console)
        bar.didOpen()
        expect(bar.run(.inspect) == (.show, "inspect") && bar.state == .open, "Inspect never closes: the picker on open DevTools")
        expect(bar.run(.toggle) == (.close, nil), "⌥⌘I closes")
        var plain = DevToolsToggle()
        expect(plain.run(.toggle) == (.show, nil), "⌥⌘I opens DevTools as they were")
    }

    /// The app's clock: work runs whether or not the caller keeps the handle, and only cancel()
    /// stops it. SharingService's first usage report, 30 s after launch, was dropped because its
    /// handle wasn't kept, so 0.1.38 sent no stats until six hours in.
    @MainActor
    private static func liveScheduler() {
        let clock = LiveScheduler()
        var dropped = false, kept = false, cancelled = false
        _ = clock.after(0.05) { dropped = true }
        let handle = clock.after(0.05) { kept = true }
        clock.after(0.05) { cancelled = true }.cancel()
        let until = Date().addingTimeInterval(2)
        while !(dropped && kept), Date() < until { RunLoop.main.run(until: Date().addingTimeInterval(0.02)) }
        RunLoop.main.run(until: Date().addingTimeInterval(0.1))
        expect(kept, "kept work runs")
        expect(dropped, "work whose handle was let go still runs")
        expect(!cancelled, "cancelled work doesn't run")
        _ = handle
    }

    private static func featureFlags() {
        expect(FeatureFlags(parsing: "").backdrop == .layer, "the calibrated backdrop layer is the default")
        expect(FeatureFlags(parsing: "backdrop=material").backdrop == .material, "PESTO_FLAGS picks the material path")
        expect(FeatureFlags(parsing: "x=1&backdrop=material&y").backdrop == .material, "other keys around it are ignored")
        expect(FeatureFlags(parsing: "backdrop=glass").backdrop == .layer && FeatureFlags(parsing: "backdrop").backdrop == .layer,
               "an unknown value or a bare key keeps the default")
        expect(FeatureFlags(parsing: "backdrop=material").summary == "backdrop=material sidebarSlide=live sidebar=window", "the log line names the paths")
        // bug-613: ⌘S resizes the page as the sidebar slides, as Arc does; frozen keeps bug-317's page sized up front.
        expect(FeatureFlags(parsing: "").sidebarSlide == .live, "the sidebar's slide resizes the page live by default (Arc's)")
        expect(FeatureFlags(parsing: "sidebarSlide=frozen&backdrop=material").sidebarSlide == .frozen, "PESTO_FLAGS picks the frozen slide")
        expect(FeatureFlags(parsing: "sidebarSlide=fast").sidebarSlide == .live, "an unknown slide keeps the default")
        // bug-1927: the floating sidebar and the overlays in the browser window, the default since the owner tried it (20 Dec 2026).
        expect(FeatureFlags(parsing: "").sidebar == .window, "the floating sidebar and the overlays are in the browser window by default")
        expect(FeatureFlags(parsing: "backdrop=material&sidebar=panels").sidebar == .panels, "PESTO_FLAGS puts them in windows of their own")
        expect(FeatureFlags(parsing: "sidebar=1").sidebar == .window, "an unknown place keeps the window")
    }

    // promise: bug-1979
    /// bug-1979: right-clicking a Little Window on another monitor while the main window is key left the main window's
    /// tab active in Chrome's shared TabStripModel, so Reload (`IDC_RELOAD`) reloaded the main window instead.
    /// `PageContextMenuFocus` must match right-clicks (and Control-clicks inside Pesto) on a page view — including a
    /// non-key window or a split pane — while ignoring clicks on toolbars, docked DevTools, overlays and parked windows.
    @MainActor
    private static func pageContextMenuFocus() {
        _ = NSApplication.shared
        NSApp.setActivationPolicy(.prohibited)

        final class NonKeyWindow: NSWindow {
            override var canBecomeKey: Bool { false }
        }

        let window = NSWindow(contentRect: NSRect(x: -10000, y: -10000, width: 800, height: 600),
                              styleMask: [.titled, .resizable, .fullSizeContentView], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        let content = window.contentView!
        let toolbar = NSView(frame: NSRect(x: 0, y: 554, width: 800, height: 46))
        let webArea = NSView(frame: NSRect(x: 0, y: 0, width: 800, height: 554))
        let page1 = NSView(frame: NSRect(x: 0, y: 0, width: 300, height: 554))
        let render1 = NSView(frame: page1.bounds)
        page1.addSubview(render1)
        let devTools = NSView(frame: NSRect(x: 300, y: 0, width: 200, height: 554))
        let page2 = NSView(frame: NSRect(x: 500, y: 0, width: 300, height: 554))
        let render2 = NSView(frame: page2.bounds)
        page2.addSubview(render2)
        let floatingBar = NSView(frame: NSRect(x: 0, y: 510, width: 800, height: 44))
        webArea.addSubview(devTools)
        webArea.addSubview(page1)
        webArea.addSubview(page2)
        content.addSubview(toolbar)
        content.addSubview(webArea)
        content.addSubview(floatingBar, positioned: .above, relativeTo: webArea)
        let pages = [(id: "left", view: page1), (id: "right", view: page2)]

        func mouse(_ type: NSEvent.EventType, at point: NSPoint, in target: NSWindow = window,
                   modifiers: NSEvent.ModifierFlags = []) -> NSEvent {
            NSEvent.mouseEvent(with: type, location: point, modifierFlags: modifiers, timestamp: 1,
                               windowNumber: target.windowNumber, context: nil, eventNumber: 0,
                               clickCount: 1, pressure: 0)!
        }

        expect(PageContextMenuFocus.isContextMenuEvent(mouse(.rightMouseDown, at: NSPoint(x: 150, y: 200))),
               "rightMouseDown passes the hot-path context-menu event check")
        expect(PageContextMenuFocus.isContextMenuEvent(mouse(.leftMouseDown, at: NSPoint(x: 150, y: 200), modifiers: .control)),
               "Control-leftMouseDown passes the hot-path context-menu event check")
        expect(!PageContextMenuFocus.isContextMenuEvent(mouse(.leftMouseDown, at: NSPoint(x: 150, y: 200))),
               "plain leftMouseDown is skipped on the hot path")
        expect(!PageContextMenuFocus.isContextMenuEvent(mouse(.mouseMoved, at: NSPoint(x: 150, y: 200))),
               "mouseMoved is skipped on the hot path")
        expect(PageContextMenuFocus.targetPage(for: mouse(.rightMouseDown, at: NSPoint(x: 150, y: 200)),
                                               in: window, broughtPestoForward: false, pages: pages) == "left",
               "right-click inside an inactive window's page matches that page (bug-1979)")
        expect(PageContextMenuFocus.targetPage(for: mouse(.rightMouseDown, at: NSPoint(x: 650, y: 200)),
                                               in: window, broughtPestoForward: false, pages: pages) == "right",
               "right-click inside a second split pane matches that pane")
        expect(PageContextMenuFocus.targetPage(for: mouse(.rightMouseDown, at: NSPoint(x: 150, y: 200)),
                                               in: window, broughtPestoForward: true, pages: pages) == "left",
               "right-click from behind another app still matches the page")
        expect(PageContextMenuFocus.targetPage(for: mouse(.leftMouseDown, at: NSPoint(x: 150, y: 200), modifiers: .control),
                                               in: window, broughtPestoForward: false, pages: pages) == "left",
               "Control-left-click inside Pesto matches the page")
        expect(PageContextMenuFocus.targetPage(for: mouse(.leftMouseDown, at: NSPoint(x: 150, y: 200), modifiers: .control),
                                               in: window, broughtPestoForward: true, pages: pages) == nil,
               "Control-left-click bringing Pesto forward stays absorbed (bug-947)")
        expect(PageContextMenuFocus.targetPage(for: mouse(.leftMouseDown, at: NSPoint(x: 150, y: 200)),
                                               in: window, broughtPestoForward: false, pages: pages) == nil,
               "plain left-click is not a context-menu activation")
        expect(PageContextMenuFocus.targetPage(for: mouse(.otherMouseDown, at: NSPoint(x: 150, y: 200)),
                                               in: window, broughtPestoForward: false, pages: pages) == nil,
               "middle-click is not a context-menu activation")
        expect(PageContextMenuFocus.targetPage(for: mouse(.mouseMoved, at: NSPoint(x: 150, y: 200)),
                                               in: window, broughtPestoForward: false, pages: pages) == nil,
               "non-press mouse events are ignored")
        expect(PageContextMenuFocus.targetPage(for: mouse(.rightMouseDown, at: NSPoint(x: 150, y: 575)),
                                               in: window, broughtPestoForward: false, pages: pages) == nil,
               "right-click on the toolbar does not match a page")
        expect(PageContextMenuFocus.targetPage(for: mouse(.rightMouseDown, at: NSPoint(x: 400, y: 200)),
                                               in: window, broughtPestoForward: false, pages: pages) == nil,
               "right-click inside docked DevTools does not match the page")
        expect(PageContextMenuFocus.targetPage(for: mouse(.rightMouseDown, at: NSPoint(x: 150, y: 530)),
                                               in: window, broughtPestoForward: false, pages: pages) == nil,
               "right-click on a floating overlay above the page does not match the page")

        let parked = NonKeyWindow(contentRect: NSRect(x: -10000, y: -10000, width: 400, height: 300),
                                  styleMask: [.borderless], backing: .buffered, defer: false)
        parked.isReleasedWhenClosed = false
        let parkedPage = NSView(frame: parked.contentView!.bounds)
        parked.contentView!.addSubview(parkedPage)
        expect(PageContextMenuFocus.targetPage(for: mouse(.rightMouseDown, at: NSPoint(x: 100, y: 100), in: parked),
                                               in: parked, broughtPestoForward: false, pages: [(id: "peek", view: parkedPage)]) == nil,
               "a parked window that cannot become key does not activate")
        parked.close()
        window.close()
    }

    private static func expect(_ condition: @autoclosure () -> Bool, _ message: String) {
        guard condition() else {
            FileHandle.standardError.write(Data("FAIL: \(message)\n".utf8))
            exit(1)
        }
        checks += 1
    }
}
