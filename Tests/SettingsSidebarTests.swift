import AppKit
import PestoCore
@testable import Pesto

/// Settings' list of pages, off screen, on the app's code as built (Tests/harnesses/test-settings-sidebar.sh).
@main
enum SettingsSidebarTests {
    @MainActor static func main() {
        _ = NSApplication.shared
        NSApp.setActivationPolicy(.prohibited)
        aChosenPagesNameIsNoBolder()
        openingAsksMacOSOffTheMainThread()
        aSearchThatFindsNothingSaysSoInFull()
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
                precondition(plain == chosen, "\(page.title), \(dark ? "dark" : "light"): its name ends at \(plain) px, and at \(chosen) px once chosen")
            }
        }
        print("Settings list: a chosen page's name is as heavy as the others, passed")
    }

    /// Settings waited for macOS to say whether Pesto is the default browser and a login item before it came up.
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
