import AppKit
import SwiftUI

/// Change Icon… on a favorite or a tab's row (bug-640): Arc's Emoji | Icon picker, the one a space's
/// icon uses, with Pesto's picture choice kept in it. What is picked becomes the tab's custom icon
/// (TabCustomIcon); Remove goes back to the site's icon.
@MainActor
enum TabIconPicker {
    static func show(for id: UUID, store: SidebarStore, favicons: FaviconCache, anchor: NSView, rect: NSRect) {
        guard store.item(id)?.tab != nil, let content = anchor.window?.contentView else { return }
        weak var popover: ListPopover?
        let set: (SpaceIcon) -> Void = { icon in
            apply(icon, to: id, store: store, favicons: favicons)
            popover?.dismiss()
        }
        let picker = SpaceIconPicker(current: "", currentSymbol: nil,
                                     onPick: { set(.emoji($0)) }, onPickSymbol: { set(.symbol($0)) },
                                     onPickImage: { set(.image($0)) }, onRemove: { set(.none) })
        // Arc hangs it under the tile or the icon, centred.
        popover = IconPickerPanel.show(picker, relativeTo: anchor.convert(rect, to: content), of: content)
    }

    /// A pick: the tab's custom icon, the one it had before thrown away.
    static func apply(_ icon: SpaceIcon, to id: UUID, store: SidebarStore, favicons: FaviconCache) {
        guard let item = store.item(id) else { return }
        let old = item.tab?.customIconKey
        if case .none = icon {
            store.setCustomIcon(nil, for: id)
        } else {
            guard let key = favicons.importCustomIcon(icon) else { NSSound.beep(); return }
            store.setCustomIcon(key, for: id)
        }
        if let old { favicons.removeCustomIcon(old) }
    }
}

extension FaviconCache {
    /// A pick from Change Icon…'s picker (bug-640) as a custom icon: an emoji or a symbol drawn into a
    /// picture, or the picture itself. nil for Remove, and for what can't be drawn.
    func importCustomIcon(_ icon: SpaceIcon) -> String? {
        guard let prefix = TabCustomIcon.keyPrefix(for: icon) else { return nil }
        let image: NSImage?
        switch icon {
        case .emoji(let e):
            image = NSImage(size: NSSize(width: 128, height: 128), flipped: false) { rect in
                let font = NSFont.systemFont(ofSize: 100)
                let text = NSAttributedString(string: e, attributes: [.font: font])
                let size = text.size()
                text.draw(at: NSPoint(x: (rect.width - size.width) / 2, y: (rect.height - size.height) / 2))
                return true
            }
        case .symbol(let name):
            image = NSImage(systemSymbolName: name, accessibilityDescription: nil)?
                .withSymbolConfiguration(.init(pointSize: 96, weight: .medium).applying(.init(paletteColors: [.black])))
        case .image(let data):
            image = NSImage(data: data)
        case .none:
            image = nil
        }
        return image.flatMap { importCustomIcon($0, prefix: prefix) }
    }
}
