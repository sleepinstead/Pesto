import AppKit

/// A New Tab's row in the sidebar: the ravioli where a page's favicon goes.
enum HomeRowMark {
    static let image: NSImage = {
        let icon = BrandMark.icon(side: 32)
        icon.accessibilityDescription = "New Tab"
        return icon
    }()
}
