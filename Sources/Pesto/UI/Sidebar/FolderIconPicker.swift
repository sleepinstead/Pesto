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
        .padding(6)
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
        weak var popover: ListPopover?
        let picker = FolderIconPicker(current: current) { pick in
            onPick(pick)
            popover?.dismiss()
        }
        popover = IconPickerPanel.show(picker, relativeTo: anchor.convert(rect, to: content), of: content)
    }
}
