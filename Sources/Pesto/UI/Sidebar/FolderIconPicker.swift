import AppKit
import SwiftUI

/// Change Icon… on a folder: Arc's folder icon picker (an "Icon" title, Remove while the folder has one, and its 24
/// glyphs eight to a row), with the search a space's Icon tab has (Pesto's own, asked for on bug-1185). The grid opens
/// on Arc's glyphs, then the space picker's symbols so a folder can match its space; typing searches every SF Symbol
/// the Mac can draw, Return picks the first match, and the menu beside the field browses them by category.
struct FolderIconPicker: View {
    let current: FolderIconPick?
    let onPick: (FolderIconPick?) -> Void
    @State private var query = ""
    @FocusState private var searchFocused: Bool

    private let palette = DialogPalette.app

    var body: some View {
        VStack(spacing: 10) {
            HStack(spacing: 6) {
                Text("Icon").textLine(13, 18, weight: .title).padding(.leading, 4)
                Spacer(minLength: 0)
                if current != nil { PickerGlyphButton(symbol: "trash", help: "Remove Icon") { onPick(nil) } }
            }
            .frame(height: 32)
            SpaceSymbolGrid(current: current?.pickerID, query: $query, searchFocused: $searchFocused,
                            suggestions: FolderIconPick.pickerSuggestions, artwork: Self.artwork) { id in
                if let pick = FolderIconPick(pickerID: id) { onPick(pick) }
            }
        }
        .padding(12)
        .frame(width: SpaceIconPicker.size.width, height: SpaceIconPicker.size.height)
        .background(IconPickerEscapeWatch(searchText: query) { query = "" })
        .environment(\.dialogPalette, palette)
        .environment(\.colorScheme, palette.isDark ? .dark : .light)
        .foregroundStyle(Color(palette.title))
        .onAppear { searchFocused = true }
    }

    /// Arc's glyphs are the folder's own artwork; every other cell is an SF Symbol.
    private static func artwork(_ id: String) -> (image: NSImage, title: String)? {
        guard case .arc(let symbol)? = FolderIconPick(pickerID: id) else { return nil }
        return (symbol.image, symbol.title)
    }

    @MainActor
    static func show(current: FolderIconPick?, anchor: NSView, rect: NSRect, onPick: @escaping (FolderIconPick?) -> Void) {
        guard let content = anchor.window?.contentView else { return }
        weak var popover: NSPopover?
        let picker = FolderIconPicker(current: current) { pick in
            onPick(pick)
            popover?.performClose(nil)
        }
        popover = IconPickerPopover.show(picker, relativeTo: anchor.convert(rect, to: content), of: content)
    }
}

extension FolderIconPicker {
    /// Change Icon… on a folder under Settings ▸ Tabs ▸ "More folder icons" (FolderIconLook): a tab's Emoji | Icon picker,
    /// as a group's on Open folders on cards opens (bug-1260). It opens on the Emoji tab while the folder has no icon or an
    /// emoji, as that one does. Its Icon tab is this picker's grid, Arc's 24 glyphs first and the search over every SF
    /// Folder sits under both tabs. A pick is the folder's icon and closes the picker; the place changes at once and keeps
    /// it open; Remove goes back to the plain folder.
    @MainActor
    static func showMore(for id: UUID, store: SidebarStore, anchor: NSView, rect: NSRect) {
        guard let item = store.item(id), let content = anchor.window?.contentView else { return }
        weak var popover: NSPopover?
        let set: (FolderIconPick?) -> Void = { pick in
            store.setFolderIconPick(pick, for: id)
            popover?.performClose(nil)
        }
        let current = item.folderIconPick
        var emoji = "", symbol: String?
        switch current {
        case .emoji(let e)?: emoji = e
        case .arc?, .system?: symbol = current?.pickerID
        case nil: break
        }
        let place = FolderIconPlacePicker(replaces: item.folderIconReplaces == true) { store.setFolderIconReplaces($0, for: id) }
        let picker = SpaceIconPicker(current: emoji, currentSymbol: symbol, showsImage: false,
                                     onPick: { set(.emoji($0)) },
                                     onPickSymbol: { if let pick = FolderIconPick(pickerID: $0) { set(pick) } },
                                     onRemove: { set(nil) },
                                     symbolSuggestions: FolderIconPick.pickerSuggestions, symbolArtwork: artwork,
                                     footer: AnyView(place))
        popover = IconPickerPopover.show(picker, size: NSSize(width: SpaceIconPicker.size.width, height: SpaceIconPicker.size.height + SpaceIconPicker.footerHeight),
                                         relativeTo: anchor.convert(rect, to: content), of: content)
    }
}

/// Inside Folder | Replace Folder under a folder's picker (More folder icons, bug-915's mockup): the icon on the
/// folder's front, as in Arc, or alone in the folder's place.
private struct FolderIconPlacePicker: View {
    @State var replaces: Bool
    let onChange: (Bool) -> Void

    var body: some View {
        PestoSegments(titles: ["Inside Folder", "Replace Folder"], selection: Binding(get: { replaces ? 1 : 0 }, set: { replaces = $0 == 1 }))
            .onChange(of: replaces) { _, on in onChange(on) }
    }
}
