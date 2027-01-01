import AppKit
import HashCore
@testable import Hash

/// Settings' list of pages, off screen, on the app's code as built (Tests/harnesses/test-settings-sidebar.sh).
@main
enum SettingsSidebarTests {
    @MainActor static func main() {
        _ = NSApplication.shared
        NSApp.setActivationPolicy(.prohibited)
        aChosenPagesNameIsNoBolder()
        openingAsksMacOSOffTheMainThread()
        aSearchThatFindsNothingSaysSoInFull()
        settingsIsAWindowOfItsOwn()
        theChosenPageIsInTheAccentColorWhileItsWindowHasTheKeys()
    }

    /// Like Dia's: its own macOS window beside the browser's, that closes and moves and keeps its size, and comes back where it was.
    @MainActor static func settingsIsAWindowOfItsOwn() {
        let store = SidebarStore(), sync = SettingsSyncService(store: store, clock: LiveScheduler(), device: "Test", deviceID: "test")
        let browser = NSWindow(contentRect: NSRect(x: 40, y: 80, width: 1000, height: 700), styleMask: [.titled, .resizable], backing: .buffered, defer: false)
        browser.isReleasedWhenClosed = false
        browser.orderBack(nil)
        let settings = SettingsWindowController(store: store, bindings: .shared, sync: sync, actions: SettingsActions()), w = settings.panel
        settings.open(beside: browser)
        precondition(w.isVisible && w.parent == nil && (browser.childWindows ?? []).isEmpty && w.sheetParent == nil, "it hangs on no other window")
        precondition(w.styleMask.contains([.titled, .closable]) && !w.styleMask.contains(.miniaturizable) && !w.styleMask.contains(.resizable), "it closes and keeps its size")
        precondition(w.frame.size == SettingsPlacement.size && w.canBecomeMain && w.title == "Settings", "\(w.frame) \(w.title)")
        let lights = [NSWindow.ButtonType.closeButton, .miniaturizeButton, .zoomButton].compactMap { w.standardWindowButton($0) }
        let middles = lights.map { $0.convert(NSPoint(x: $0.bounds.midX, y: $0.bounds.midY), to: nil) }
        precondition(middles.count == 3 && middles.allSatisfy { abs(w.frame.height - $0.y - SettingsMetrics.headerHeight / 2) <= 1 && $0.x < SettingsPlacement.listWidth },
                     "the lights are over the list, in line with the page's name: \(middles)")
        precondition(lights.map(\.isEnabled) == [true, false, false], "only the red one works")
        // The first try's toolbar took every click along the top of the window.
        func pressed(_ x: CGFloat, _ y: CGFloat) -> NSView? { w.contentView!.superview!.hitTest(NSPoint(x: x, y: w.frame.height - y)) }
        settings.show(.shortcuts)
        // The page follows on the main queue.
        var followed = false
        DispatchQueue.main.async { DispatchQueue.main.async { followed = true } }
        while !followed { RunLoop.main.run(mode: .default, before: .distantFuture) }
        w.contentView!.layoutSubtreeIfNeeded()
        for y in [16, 26, 36] as [CGFloat] {
            precondition(pressed(216, y)?.accessibilityLabel() == "Back", "Back at \(y): \(String(describing: pressed(216, y)))")
            precondition(pressed(SettingsPlacement.size.width - 34, y)?.accessibilityLabel() == "More", "More at \(y): \(String(describing: pressed(746, y)))")
        }
        for y in [21, 26, 31] as [CGFloat] { precondition(w.light(at: NSPoint(x: middles[0].x, y: w.frame.height - y)) === lights[0], "the red light at \(y)") }
        precondition(w.light(at: middles[1]) == nil && w.light(at: NSPoint(x: 100, y: w.frame.height - 107)) == nil, "and nothing else")
        w.setFrameOrigin(NSPoint(x: w.frame.minX + 12, y: w.frame.minY + 9))
        let left = w.frame.origin
        settings.show(.privacy)
        w.performClose(nil)
        precondition(!w.isVisible, "the red light closes it")
        settings.open(beside: browser)
        precondition(w.isVisible && w.frame.origin == left, "back where it was left: \(w.frame.origin), not \(left)")
        w.close()
        browser.close()
        print("Settings: a macOS window of its own, passed")
    }

    /// Dia's blue, or the Mac's own colour; grey behind another window.
    @MainActor static func theChosenPageIsInTheAccentColorWhileItsWindowHasTheKeys() {
        final class Keyed: NSWindow {
            var hasKeys = true
            override var isKeyWindow: Bool { hasKeys }
        }
        let store = SidebarStore(), sync = SettingsSyncService(store: store, clock: LiveScheduler(), device: "Test", deviceID: "test")
        let context = SettingsContext(store: store, bindings: .shared, sync: sync, nav: SettingsNavigation(), actions: SettingsActions())
        let list = SettingsSidebarView(context: context)
        let window = Keyed(contentRect: NSRect(x: 0, y: 0, width: 196, height: 600), styleMask: .borderless, backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.appearance = NSAppearance(named: .darkAqua)
        window.contentView = list
        list.selected = .tabs
        list.layoutSubtreeIfNeeded()
        let row = list.subviews.first { $0.accessibilityLabel() == "Tabs" }!
        final class Swatch: NSView {
            override func draw(_ dirtyRect: NSRect) {
                NSColor.controlAccentColor.setFill()
                bounds.fill()
            }
        }
        func ground(_ view: NSView) -> NSColor {
            let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds)!
            view.cacheDisplay(in: view.bounds, to: rep)
            return rep.colorAt(x: rep.pixelsWide - 20, y: rep.pixelsHigh / 2)!
        }
        let swatch = Swatch(frame: row.frame)
        list.addSubview(swatch)
        let accent = ground(swatch), keyed = ground(row)
        precondition(keyed.alphaComponent > 0.98 && abs(keyed.redComponent - accent.redComponent) < 0.04 && abs(keyed.blueComponent - accent.blueComponent) < 0.04, "\(keyed), not \(accent)")
        window.hasKeys = false
        let behind = ground(row)
        precondition(behind.alphaComponent < 0.3, "grey behind another window: \(behind)")
        window.close()
        print("Settings list: the chosen page in the accent colour, passed")
    }

    /// The page being shown had its name in bold: the grey box behind it says enough, and the name changed width under the pointer.
    // promise: bug-2294
    @MainActor static func aChosenPagesNameIsNoBolder() {
        let store = SidebarStore(), sync = SettingsSyncService(store: store, clock: LiveScheduler(), device: "Test", deviceID: "test")
        let context = SettingsContext(store: store, bindings: .shared, sync: sync, nav: SettingsNavigation(), actions: SettingsActions())
        let list = SettingsSidebarView(context: context)
        for dark in [true, false] {
            list.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
            list.frame = NSRect(x: 0, y: 0, width: 196, height: 600)
            for page in SettingsPage.sections {
                list.selected = nil
                list.layoutSubtreeIfNeeded()
                guard let row = list.subviews.first(where: { $0.accessibilityLabel() == page.title }) else { preconditionFailure("no row for \(page.title)") }
                let plain = nameEnd(row)
                list.selected = page
                precondition(row.isAccessibilitySelected(), "\(page.title) is chosen")
                let chosen = nameEnd(row)
                precondition(plain > 40, "\(page.title) is drawn (\(plain))")
                // To a quarter of a point, the edge of a letter: in bold it ends points later.
                precondition(abs(plain - chosen) <= 1, "\(page.title), \(dark ? "dark" : "light"): its name ends at \(plain) px, and at \(chosen) px once chosen")
            }
        }
        print("Settings list: a chosen page's name is as heavy as the others, passed")
    }

    /// Settings waited for macOS to say whether Hash is the default browser and a login item before it came up.
    @MainActor static func openingAsksMacOSOffTheMainThread() {
        let system = SystemIntegration.shared
        let before = system.looks, onMain = system.looksOnMain
        SettingsAppControls.readAgain()
        precondition(system.looks.loginItem == before.loginItem, "it doesn't wait for the answer")
        let end = Date(timeIntervalSinceNow: 10)
        while system.looks.loginItem == before.loginItem, Date() < end { RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.02)) }
        precondition(system.looks.loginItem == before.loginItem + 1 && system.looks.browser == before.browser + 1, "the answer comes after")
        precondition(system.looksOnMain.loginItem == onMain.loginItem && system.looksOnMain.dock == onMain.dock, "nothing was asked on the main thread")
        print("Settings: macOS is asked while it opens, not before, passed")
    }

    /// It read "No settings fou…".
    @MainActor static func aSearchThatFindsNothingSaysSoInFull() {
        let store = SidebarStore(), sync = SettingsSyncService(store: store, clock: LiveScheduler(), device: "Test", deviceID: "test")
        let context = SettingsContext(store: store, bindings: .shared, sync: sync, nav: SettingsNavigation(), actions: SettingsActions())
        context.nav.query = "tabzq"
        let results = SettingsResultsView(context: context)
        results.frame = NSRect(x: 0, y: 0, width: 584, height: 548)
        results.refresh()
        results.layoutSubtreeIfNeeded()
        guard let words = results.subviews.compactMap({ $0 as? NSTextField }).first(where: { !$0.isHidden }) else { preconditionFailure("nothing is said") }
        let cut = words.cell!.expansionFrame(withFrame: words.bounds, in: words)
        precondition(cut.isEmpty, "\(words.stringValue) is cut off in \(words.frame.width) pt")
        // Where the words are drawn, not only their box.
        let left = words.frame.minX + words.cell!.titleRect(forBounds: words.bounds).minX, wide = words.attributedStringValue.size().width
        let style = words.attributedStringValue.attribute(.paragraphStyle, at: 0, effectiveRange: nil) as? NSParagraphStyle
        let middle = style?.alignment == .center ? words.frame.midX : left + 2 + wide / 2
        precondition(abs(middle - results.bounds.midX) <= 2, "it is in the middle: \(middle) of \(results.bounds.midX)")
        print("Settings search: nothing found is said in full, passed")
    }

    /// Where the row's name ends, in pixels: the last column with something other than the row's own ground.
    @MainActor private static func nameEnd(_ row: NSView) -> Int {
        let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(row.bounds.width) * 4, pixelsHigh: Int(row.bounds.height) * 4, bitsPerSample: 8,
                                   samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
        rep.size = row.bounds.size
        row.cacheDisplay(in: row.bounds, to: rep)
        func alpha(_ x: Int, _ y: Int) -> CGFloat { rep.colorAt(x: x, y: y)!.alphaComponent }
        let ground = alpha(rep.pixelsWide - 20, rep.pixelsHigh / 2)
        // Inside the box's rounded ends.
        for x in stride(from: rep.pixelsWide - 40, to: 0, by: -1) where (40..<(rep.pixelsHigh - 40)).contains(where: { alpha(x, $0) > ground + 0.4 }) { return x }
        return 0
    }
}
