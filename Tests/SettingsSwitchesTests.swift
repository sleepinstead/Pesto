import AppKit
import SwiftUI

/// Settings' switches are the macOS switch (an NSSwitch) in the system's accent colour (bug-1772, bug-1788), in Dia's mini size:
/// the rows drawn in AppKit use SettingsSwitch and the SwiftUI blocks `.settingsSwitch()`. Both hold the setting's state.
@main
struct SettingsSwitchesTests {
    @MainActor static func main() {
        _ = NSApplication.shared
        NSApp.finishLaunching()
        settingsSwitchesAreMacOSSwitches()
        settingsSwitchTellsOnlyWhatThePersonDid()
        everyIconIsASymbolOfThisMac()
        picturesAreARadioGroup()
    }

    // promise: bug-1772 bug-1788
    @MainActor static func settingsSwitchesAreMacOSSwitches() {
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
        func views(_ v: NSView) -> [NSView] { [v] + v.subviews.flatMap(views) }
        let switches = views(host).compactMap { $0 as? NSSwitch }
        precondition(switches.count == 2, "macOS switches: \(switches.count)")
        precondition(switches.map(\.state) == [.on, .off], "states: \(switches.map(\.state.rawValue))")
        precondition(switches.allSatisfy { $0.controlSize == .mini }, "sizes: \(switches.map(\.controlSize.rawValue))")
        window.orderOut(nil)

        let own = SettingsSwitch(label: "Own")
        own.isOn = true
        precondition(own.state == .on && own.controlSize == .mini && own.accessibilityLabel() == "Own", "the AppKit rows' switch")
        print("Settings switches: macOS switches, mini, holding their settings, passed")
    }

    /// A name SF Symbols doesn't have would leave a bare square.
    @MainActor static func everyIconIsASymbolOfThisMac() {
        let rows = SettingsPage.allCases.flatMap { SettingsCatalog.sections($0) }.flatMap(\.rows)
            + ToolbarOptions.Button.trailing.map(SettingsCatalog.toolbarRow)
        let names = Set(rows.compactMap(\.tile?.symbol) + DesktopFilterList.Category.allCases.map(\.symbol))
        let missing = names.filter { NSImage(systemSymbolName: $0, accessibilityDescription: nil) == nil }
        precondition(names.count > 40 && missing.isEmpty, "no such symbols: \(missing)")
        print("Settings icons: all \(names.count) symbols are there, passed")
    }

    /// Dia's Tab layout: one picture chosen, a press picks another once and the setting says which is chosen.
    @MainActor static func picturesAreARadioGroup() {
        let v = SettingsPictureChoice(label: "Theme", titles: ["Automatic", "Light", "Dark"], pictures: [.themeAutomatic, .themeLight, .themeDark])
        var picked: [Int] = []
        v.picked = { picked.append($0) }
        precondition(v.intrinsicContentSize == NSSize(width: 260, height: 72), "size \(v.intrinsicContentSize)")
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
        for p in SettingsPicture.allCases { precondition(SettingsPictureArt.image(p).tiffRepresentation != nil, p.rawValue) }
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
        own.performClick(nil)
        precondition(told == [true] && own.isOn, "a click told \(told)")
        print("Settings switches: only a click changes the setting, passed")
    }
}
