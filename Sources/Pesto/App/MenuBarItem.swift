import AppKit

/// The menu bar item of Settings ▸ Advanced ▸ "Keep Pesto in the menu bar" (bug-231). Arc has
/// none, so it is a plain macOS status item: Pesto's ravioli, and a menu that
/// AppDelegate builds each time it opens (the shortcuts follow Settings ▸ Shortcuts).
@MainActor
final class MenuBarItem: NSObject, NSMenuDelegate {
    private let item: NSStatusItem
    private let build: (NSMenu) -> Void

    init(build: @escaping (NSMenu) -> Void) {
        self.build = build
        item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        super.init()
        item.button?.image = Self.icon
        item.button?.setAccessibilityLabel("Pesto")
        item.button?.toolTip = "Pesto"
        let menu = NSMenu()
        menu.delegate = self
        item.menu = menu
    }

    func remove() { NSStatusBar.system.removeStatusItem(item) }

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        build(menu)
    }

    /// In its own colours, as the logo is everywhere.
    static let icon = BrandMark.icon(side: 18)
}
