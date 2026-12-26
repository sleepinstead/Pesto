import AppKit
import SwiftUI

/// Settings' switches are the dialogs' own, 34 × 20 pt (bug-1772, bug-1788): the rows drawn in AppKit use SettingsSwitch and
/// the SwiftUI blocks `.settingsSwitch()`. Both hold the setting's state and tell VoiceOver what they are.
@main
struct SettingsSwitchesTests {
    @MainActor static func main() {
        _ = NSApplication.shared
        NSApp.finishLaunching()
        // Ask SwiftUI to materialize the accessibility tree for this test process.
        _ = AXUIElementSetAttributeValue(AXUIElementCreateApplication(getpid()), "AXManualAccessibility" as CFString, kCFBooleanTrue)
        settingsSwitchesHoldTheirSettings()
        settingsSwitchTellsOnlyWhatThePersonDid()
        everyIconIsASymbolOfThisMac()
        picturesAreARadioGroup()
        onlyTheButtonUnderThePointerLights()
        aBlockGrowsWithWhatItHolds()
        aControlSlidingOutOfItsBoxIsWhole()
        theSitePanelsTilesAreFlat()
    }

    // promise: bug-1772 bug-1788
    @MainActor static func settingsSwitchesHoldTheirSettings() {
        var a = true, b = false
        let view = VStack {
            SettingsToggleRow("Row", detail: "A row", isOn: Binding(get: { a }, set: { a = $0 }))
            SettingsToggleRow("Other", detail: "", isOn: Binding(get: { b }, set: { b = $0 }))
        }
        let host = NSHostingView(rootView: view.frame(width: 600))
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 600, height: 400), styleMask: [.borderless], backing: .buffered, defer: false)
        window.contentView = host
        window.orderFront(nil)
        host.layoutSubtreeIfNeeded()
        window.displayIfNeeded()
        func switches(_ element: AnyObject) -> [AnyObject] {
            element.accessibilityRole?() == .checkBox ? [element] : (element.accessibilityChildren?() ?? []).flatMap { switches($0 as AnyObject) }
        }
        let found = switches(host)
        precondition(found.map { $0.accessibilityLabel?() } == ["Row", "Other"], "switches: \(found.map { $0.accessibilityLabel?() ?? "" })")
        let states = found.map { (($0 as? NSObject)?.value(forKey: "accessibilityValue") as? NSNumber)?.intValue }
        precondition(states == [1, 0], "states: \(states)")
        precondition(found[1].accessibilityPerformPress?() == true && b && a, "a press turns its own setting")
        window.orderOut(nil)

        let own = SettingsSwitch(label: "Own")
        own.isOn = true
        precondition(own.accessibilityValue() as? Int == 1 && own.accessibilityLabel() == "Own" && own.accessibilitySubrole() == .switch
                     && own.intrinsicContentSize == NSSize(width: 34, height: 20), "the AppKit rows' switch")
        print("Settings switches: one size, holding their settings, passed")
    }

    /// AppKit crops a view's picture to what shows of it, and a row that slides out of a box that got smaller showed half its
    /// pictures and half its button on the way.
    // promise: bug-2317
    @MainActor static func aControlSlidingOutOfItsBoxIsWhole() {
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 300, height: 200), styleMask: [.borderless], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        let box = SettingsLayerView()
        box.layer?.masksToBounds = true
        box.frame = NSRect(x: 0, y: 0, width: 300, height: 200)
        window.contentView?.wantsLayer = true
        window.contentView?.addSubview(box)
        let popup = SettingsPopup(label: "Size")
        popup.items = [.init(title: "Regular")]
        popup.frame = NSRect(origin: NSPoint(x: 10, y: 100), size: popup.intrinsicContentSize)
        box.addSubview(popup)
        window.orderFrontRegardless()
        window.displayIfNeeded()
        box.setFrameSize(NSSize(width: 300, height: 110))
        popup.needsDisplay = true
        window.displayIfNeeded()
        CATransaction.flush()
        let drawn = (popup.layer?.sublayers ?? []).map(\.frame.maxY).max() ?? 0
        precondition(drawn >= popup.bounds.height - 1, "drawn down to \(drawn) of \(popup.bounds.height)")
        window.orderOut(nil)
        print("Settings controls sliding past an edge: drawn whole, passed")
    }

    /// A name SF Symbols doesn't have would leave a bare square.
    @MainActor static func everyIconIsASymbolOfThisMac() {
        let rows = SettingsPage.allCases.flatMap { SettingsCatalog.sections($0) }.flatMap(\.rows)
            + ToolbarOptions.Button.trailing.map(SettingsCatalog.toolbarRow)
        let names = Set(rows.compactMap(\.tile?.symbol))
        let missing = names.filter { NSImage(systemSymbolName: $0, accessibilityDescription: nil) == nil }
        precondition(names.count > 12 && missing.isEmpty, "no such symbols: \(missing)")
        print("Settings icons: all \(names.count) symbols are there, passed")
    }

    /// Dia's Tab layout: one picture chosen, a press picks another once and the setting says which is chosen.
    @MainActor static func picturesAreARadioGroup() {
        let v = SettingsPictureChoice(label: "Theme", titles: ["Automatic", "Light", "Dark"], pictures: [.themeAutomatic, .themeLight, .themeDark])
        var picked: [Int] = []
        v.picked = { picked.append($0) }
        precondition(v.intrinsicContentSize == NSSize(width: 252, height: 74), "size \(v.intrinsicContentSize)")
        let cells = v.subviews
        func chosen() -> [Bool] { cells.map { ($0.accessibilityValue() as? Int) == 1 } }
        precondition(chosen() == [true, false, false] && cells.allSatisfy { $0.accessibilityRole() == .radioButton })
        _ = cells[2].accessibilityPerformPress()
        precondition(picked == [2] && chosen() == [true, false, false], "the setting, not the press, moves the ring")
        v.selection = 2
        _ = cells[2].accessibilityPerformPress()
        precondition(picked == [2] && chosen() == [false, false, true], "picking the chosen one again: \(picked)")
        v.isEnabled = false
        _ = cells[0].accessibilityPerformPress()
        precondition(picked == [2], "off: \(picked)")
        for p in SettingsPicture.allCases { for dark in [true, false] { precondition(SettingsPictureArt.image(p, dark: dark).tiffRepresentation != nil, p.rawValue) } }
        print("Settings pictures: one chosen, picked by a press, passed")
    }

    /// Showing a setting doesn't write it back; only a click does, once, with the new state.
    @MainActor static func settingsSwitchTellsOnlyWhatThePersonDid() {
        let own = SettingsSwitch(label: "Own")
        var told: [Bool] = []
        own.changed = { told.append($0) }
        own.isOn = true
        own.isOn = false
        precondition(told.isEmpty, "showing the setting told \(told)")
        precondition(own.accessibilityPerformPress())
        precondition(told == [true] && own.isOn, "a click told \(told)")
        print("Settings switches: only a click changes the setting, passed")
    }

    /// The pointer lights one button at a time: each one's tracking area is its own bounds, in a view that clips nothing.
    @MainActor static func onlyTheButtonUnderThePointerLights() {
        let window = NSWindow(contentRect: NSRect(x: -9000, y: -9000, width: 300, height: 200), styleMask: .borderless, backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        defer { window.close() }
        let buttons = (0..<2).map { FlatButton("Button \($0)") {} }
        for (i, b) in buttons.enumerated() {
            b.frame = NSRect(x: 20, y: 20 + CGFloat(i) * 60, width: 120, height: 32)
            window.contentView!.addSubview(b)
        }
        window.orderBack(nil)
        for b in buttons {
            b.updateTrackingAreas()
            precondition(b.trackingAreas.map(\.rect) == [b.bounds] && !b.trackingAreas[0].options.contains(.inVisibleRect), "tracks \(b.trackingAreas)")
            b.isHidden = true
            b.updateTrackingAreas()
            precondition(b.trackingAreas.isEmpty, "a hidden one tracks nothing")
        }
        print("Buttons: only the one under the pointer lights, passed")
    }

    /// Performance grew with its first reading and lost its top: the form wasn't told, and the block drew past both its ends.
    @MainActor static func aBlockGrowsWithWhatItHolds() {
        final class Rows: ObservableObject { @Published var count = 1 }
        struct Block: View {
            @ObservedObject var rows: Rows
            var body: some View { VStack(spacing: 0) { ForEach(0..<rows.count, id: \.self) { _ in Color.red.frame(height: 40) } } }
        }
        let rows = Rows(), block = SettingsBlockView(Block(rows: rows))
        let window = NSWindow(contentRect: NSRect(x: -9000, y: -9000, width: 300, height: 600), styleMask: .borderless, backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        defer { window.close() }
        window.contentView!.addSubview(block)
        let fit = { block.frame = NSRect(x: 0, y: 0, width: 300, height: block.height(width: 300)) }
        block.resized = fit
        fit()
        window.orderBack(nil)
        func settle() { RunLoop.main.run(until: Date() + 0.2) }
        settle()
        precondition(block.frame.height == 40, "\(block.frame)")
        rows.count = 9
        settle()
        precondition(block.frame.height == 360, "grown: \(block.frame)")
        rows.count = 2
        settle()
        precondition(block.frame.height == 80, "shrunk: \(block.frame)")
        print("Settings blocks: as tall as what they hold, passed")
    }

    /// The site's panel had raised buttons with a gradient and a system pop-up's grey.
    // promise: bug-2291
    @MainActor static func theSitePanelsTilesAreFlat() {
        var ran: [String] = []
        let share = SiteTile(name: "Share", symbol: "square.and.arrow.up"), other = SiteExtensionTile(name: "Other", pinned: false)
        let pinned = SiteExtensionTile(name: "Pinned", pinned: true)
        share.onPress = { ran.append("share") }
        pinned.onPress = { ran.append("run") }
        pinned.pin.onPress = { ran.append("pin") }
        pinned.show(icon: nil)
        let grid = SiteTileGrid([share, pinned, other])
        let window = NSWindow(contentRect: grid.bounds, styleMask: [.borderless], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.appearance = NSAppearance(named: .darkAqua)
        window.contentView = grid
        grid.layoutSubtreeIfNeeded()
        share.updateLayer()
        guard let layer = share.layer, let fill = layer.backgroundColor.flatMap(NSColor.init(cgColor:)) else { preconditionFailure("no fill") }
        precondition(layer.cornerRadius == 10 && share.frame.width == share.frame.height && layer.borderWidth == 0 && abs(fill.alphaComponent - 0.08) < 0.001, "one flat see-through fill")
        precondition(!(layer.sublayers ?? []).contains { $0 is CAGradientLayer || $0 is CAShapeLayer }, "nothing raised")
        precondition(!pinned.pin.isHidden && other.pin.isHidden, "a pinned extension's pin shows, another's under the pointer")
        precondition(grid.bounds.contains(pinned.pin.frame), "the pin isn't cut off")
        for v in [share, pinned, pinned.pin] as [NSView] { _ = v.accessibilityPerformPress() }
        precondition(ran == ["share", "run", "pin"], "each press does its own thing: \(ran)")
        pinned.ringed = true
        pinned.updateLayer()
        precondition(pinned.layer?.borderWidth == 2, "the picker's ring")
        let symbols = SitePanel.Switch.allCases.map(\.symbol) + ["text.viewfinder", "lock", "lock.open", "gearshape", "puzzlepiece.extension"]
        precondition(symbols.allSatisfy { NSImage(systemSymbolName: $0, accessibilityDescription: nil) != nil }, "every symbol is there")
        window.close()
        print("Site panel: flat tiles, their pins and presses, passed")
    }
}

// What the tiles take from the sidebar's own files.
@MainActor enum SidebarSymbols {
    static func image(_ name: String, size: CGFloat, weight: NSFont.Weight) -> NSImage? {
        NSImage(systemSymbolName: name, accessibilityDescription: nil)?.withSymbolConfiguration(.init(pointSize: size, weight: weight))
    }
}
