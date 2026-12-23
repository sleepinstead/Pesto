import AppKit
import SwiftUI

/// The icon picker of a space, tab, split, group and folder: Emoji | Icon | Image tabs and a trash button, a search field
/// with the categories beside it, and a grid eight wide that opens on the current icon's row. A folder's under More folder
/// icons is the same picker with its Icon tab on the folder's list and a footer (FolderIconPicker.showMore).
struct SpaceIconPicker: View {
    let current: String
    let currentSymbol: String?
    /// The user's own picture (Space.iconImage), if that is the space's icon (not in Arc).
    var currentImage: Data? = nil
    /// The Image tab (a space's own picture, not in Arc). A split's picker has Arc's two tabs (bug-600).
    var showsImage: Bool = true
    let onPick: (String) -> Void
    let onPickSymbol: (String) -> Void
    var onPickImage: (Data) -> Void = { _ in }
    /// The picture takes the theme's ink, as a symbol does (Space.iconImageTinted), and the switch that changes it.
    var currentImageTinted = false
    var onTintImage: ((Bool) -> Void)? = nil
    let onRemove: () -> Void
    /// The Icon tab's grid before anything is typed, and what draws a cell that isn't an SF Symbol: a folder's opens on
    /// Arc's folder glyphs (FolderIconPick.pickerSuggestions), as Arc's folder picker does.
    var symbolSuggestions: [String] = SpaceSymbolGrid.symbols
    var symbolArtwork: (String) -> (image: NSImage, title: String)? = { _ in nil }
    /// (FolderIconSuggestionService).
    /// Under both tabs: a folder's Inside Folder | Replace Folder (More folder icons).
    var footer: AnyView? = nil

    static let size = NSSize(width: 296, height: 312)
    /// What a footer adds to the picker's height.
    static let footerHeight: CGFloat = 42

    @State private var tab = 0
    @State private var query = ""
    @State private var symbolQuery = ""
    @FocusState private var searchFocused: Bool

    private let palette = DialogPalette.app

    var body: some View {
        VStack(spacing: 10) {
            HStack(spacing: 6) {
                PestoSegments(titles: showsImage ? ["Emoji", "Icon", "Image"] : ["Emoji", "Icon"], selection: $tab)
                PickerGlyphButton(symbol: "trash", help: "Remove Icon", action: onRemove)
            }
            if tab == 0 {
                emojiGrid
            } else if tab == 1 {
                SpaceSymbolGrid(current: currentSymbol, query: $symbolQuery, searchFocused: $searchFocused,
                                suggestions: symbolSuggestions, artwork: symbolArtwork, onPick: onPickSymbol)
            } else {
                SpaceImageTab(current: currentImage, tinted: currentImageTinted, onPick: onPickImage, onTint: onTintImage)
            }
            if let footer { footer.frame(height: Self.footerHeight - 10) }
        }
        .padding(12)
        .frame(width: Self.size.width, height: Self.size.height + (footer == nil ? 0 : Self.footerHeight))
        .background(IconPickerEscapeWatch(searchText: tab == 0 ? query : tab == 1 ? symbolQuery : "") {
            query = ""
            symbolQuery = ""
        })
        .environment(\.dialogPalette, palette)
        .environment(\.colorScheme, palette.isDark ? .dark : .light)
        .foregroundStyle(Color(palette.title))
        .onAppear {
            tab = currentImage != nil ? 2 : (currentSymbol == nil ? 0 : 1)
            searchFocused = true
        }
        .onChange(of: tab) { _, tab in searchFocused = tab != 2 }
    }

    private var emojiGrid: some View {
        ScrollViewReader { proxy in
            VStack(spacing: 10) {
                HStack(spacing: 6) {
                    IconPickerSearchField(text: $query, focused: $searchFocused) {
                        if !query.isEmpty, let first = EmojiCatalog.search(query).first { onPick(first.emoji) }
                    }
                    PickerMenuButton(symbol: "star", help: "Categories") {
                        ForEach(EmojiCatalog.categories) { c in
                            Button {
                                query = ""
                                // The whole list is back before it scrolls.
                                DispatchQueue.main.async { proxy.scrollTo(c.entries.first?.emoji, anchor: .top) }
                            } label: { Label(c.id.capitalized, systemImage: c.symbol) }
                        }
                    }
                }
                let found = query.isEmpty ? EmojiCatalog.all : EmojiCatalog.search(query)
                ScrollView {
                    LazyVGrid(columns: pickerColumns, spacing: 0) {
                        ForEach(found, id: \.self) { e in
                            PickerCell(help: e.name, isCurrent: e.emoji == current, pick: { onPick(e.emoji) }) { Text(e.emoji).font(.system(size: 20)) }.id(e.emoji)
                        }
                    }
                }
                .scrollIndicators(.never)
                .overlay { if found.isEmpty { PickerEmpty() } }
                .onAppear { proxy.scrollTo(rowAnchor(current), anchor: .top) }
            }
        }
    }

    /// The grid opens with the current emoji's row at the top; rows are 8 wide, so that is the
    /// first emoji of its row.
    private func rowAnchor(_ emoji: String) -> String? {
        guard let i = EmojiCatalog.all.firstIndex(where: { $0.emoji == emoji }) else { return nil }
        return EmojiCatalog.all[i - i % 8].emoji
    }
}

/// Choices side by side in a box, one of them on.
struct PestoSegments: View {
    let titles: [String]
    /// A picture before each title, when there is one for each.
    var images: [NSImage] = []
    @Binding var selection: Int
    @Environment(\.dialogPalette) private var palette

    var body: some View {
        HStack(spacing: 2) {
            ForEach(titles.indices, id: \.self) { i in
                Button { selection = i } label: {
                    HStack(spacing: 5) {
                        if images.count == titles.count { Image(nsImage: images[i]) }
                        Text(titles[i]).font(.system(size: 12.5, weight: .semibold)).foregroundStyle(Color(i == selection ? palette.title : palette.body))
                    }
                        .fixedSize().padding(.horizontal, 8)
                        .frame(maxWidth: .infinity).frame(height: 26)
                        .background(RoundedRectangle(cornerRadius: 5, style: .continuous).fill(i == selection ? Color(palette.button(.grey).hover) : .clear))
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(i == selection ? [.isSelected] : [])
            }
        }
        .padding(3)
        .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Color(palette.box)))
        .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(palette.line, lineWidth: 1).allowsHitTesting(false))
    }
}

/// PestoSegments in an AppKit view.
final class SegmentsView: NSView {
    private let titles: [String]
    private let images: [NSImage]
    private let pick: (Int) -> Void
    private let host = NSHostingView(rootView: AnyView(EmptyView()))
    var choice = 0 { didSet { if choice != oldValue { refresh() } } }

    init(titles: [String], images: [NSImage] = [], pick: @escaping (Int) -> Void) {
        self.titles = titles
        self.images = images
        self.pick = pick
        super.init(frame: .zero)
        host.translatesAutoresizingMaskIntoConstraints = false
        addSubview(host)
        NSLayoutConstraint.activate([host.leadingAnchor.constraint(equalTo: leadingAnchor), host.trailingAnchor.constraint(equalTo: trailingAnchor),
                                     host.topAnchor.constraint(equalTo: topAnchor), host.bottomAnchor.constraint(equalTo: bottomAnchor),
                                     heightAnchor.constraint(equalToConstant: 32)])
        refresh()
    }

    required init?(coder: NSCoder) { fatalError() }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        refresh()
    }

    private func refresh() {
        host.rootView = AnyView(PestoSegments(titles: titles, images: images, selection: Binding(get: { [weak self] in self?.choice ?? 0 }, set: { [weak self] in self?.pick($0) }))
            .environment(\.dialogPalette, .of(effectiveAppearance)))
    }
}

/// A picker's button that is only a glyph.
struct PickerGlyphButton: View {
    let symbol: String
    let help: String
    let action: () -> Void

    var body: some View {
        Button(action: action) { PestoSymbol(name: symbol, size: 14) }
            .buttonStyle(PickerGlyphStyle())
            .help(help)
            .accessibilityLabel(help)
    }
}

private struct PickerGlyphStyle: ButtonStyle {
    @Environment(\.dialogPalette) private var palette
    @State private var hovered = false
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .foregroundStyle(Color(palette.title))
            .frame(width: 32, height: 32)
            .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(configuration.isPressed ? palette.pressed : hovered ? palette.hover : .clear))
            .contentShape(Rectangle())
            .onHover { hovered = $0 }
    }
}

/// The same button with a menu under it.
private struct PickerMenuButton<Items: View>: View {
    let symbol: String
    let help: String
    @ViewBuilder let items: Items

    var body: some View {
        Menu { items } label: { PestoSymbol(name: symbol, size: 14) }
            .menuStyle(.button)
            .buttonStyle(PickerGlyphStyle())
            .menuIndicator(.hidden)
            .fixedSize()
            .help(help)
            .accessibilityLabel(help)
    }
}

private let pickerColumns = Array(repeating: GridItem(.fixed(34), spacing: 0), count: 8)

/// One icon in the grid. Hover lives here, so the pointer crossing the grid doesn't search again.
private struct PickerCell<Glyph: View>: View {
    let help: String
    let isCurrent: Bool
    let pick: () -> Void
    @ViewBuilder let glyph: Glyph
    @State private var hovered = false
    @Environment(\.dialogPalette) private var palette

    var body: some View {
        glyph
            .frame(width: 34, height: 34)
            .background(RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(isCurrent ? Color(palette.button(.grey).hover) : hovered ? palette.hover : .clear))
            .contentShape(Rectangle())
            .onHover { hovered = $0 }
            .onTapGesture(perform: pick)
            .help(help)
            .accessibilityElement()
            .accessibilityLabel(help)
            .accessibilityAddTraits(isCurrent ? [.isButton, .isSelected] : .isButton)
            .accessibilityAction { pick() }
    }
}

private struct PickerEmpty: View {
    @Environment(\.dialogPalette) private var palette
    var body: some View { Text("No icons found").font(.system(size: 13)).foregroundStyle(Color(palette.faint)) }
}

/// A picker under what it changes: on the dialogs' card, its arrow too, and a fixed size. (NSPopover placed itself for a
/// hosting view's first, larger size and then shrank toward its bottom-left corner, which left the picker 52 pt low.)
@MainActor
final class IconPickerPopover: NSPopover, NSPopoverDelegate {
    var onClose: (() -> Void)?

    static func show<Picker: View>(_ picker: Picker, size: NSSize = SpaceIconPicker.size, relativeTo rect: NSRect, of view: NSView, above: Bool = false,
                                   onClose: (() -> Void)? = nil) -> IconPickerPopover {
        let popover = IconPickerPopover()
        popover.behavior = .transient
        popover.hasFullSizeContent = true
        popover.appearance = NSApp.effectiveAppearance
        popover.onClose = onClose
        popover.delegate = popover
        let host = NSHostingController(rootView: ZStack { Color(ReduceTransparency.shared.isOn ? .init(DialogPalette.app.card) : DialogPalette.app.glass).ignoresSafeArea(); picker })
        host.sizingOptions = []
        host.preferredContentSize = size
        popover.contentViewController = host
        popover.contentSize = size
        let under: NSRectEdge = view.isFlipped ? .maxY : .minY, over: NSRectEdge = view.isFlipped ? .minY : .maxY
        popover.show(relativeTo: rect, of: view, preferredEdge: above ? over : under)
        return popover
    }

    func popoverDidClose(_ notification: Notification) { onClose?() }
}

/// Esc closes the icon picker it sits in, as Arc's does (IconPickerEscape): a space's, a split's, a tab's or a folder's.
struct IconPickerEscapeWatch: NSViewRepresentable {
    /// What the search field shows: "" on the Image tab, which has none.
    var searchText = ""
    var clearSearch: () -> Void = {}

    func makeNSView(context: Context) -> IconPickerEscapeView { IconPickerEscapeView() }

    func updateNSView(_ view: IconPickerEscapeView, context: Context) {
        view.searchText = searchText
        view.clearSearch = clearSearch
    }
}

/// NSPopover makes its own window key only when the window it hangs from can't become key (AppKit's
/// showRelativeToRect:ofView:preferredEdge:, read on macOS 26). A browser window can, so it stays key under the picker
/// and Esc is that window's press: it never reached the popover's window, whose cancelOperation: is what closes a
/// popover on Esc. While this view is in a picker's window it sees the app's key presses first, and takes an Esc pressed
/// there or in a window the picker hangs from.
final class IconPickerEscapeView: NSView {
    var searchText = ""
    var clearSearch: () -> Void = {}
    private var monitor: Any?
    /// Every picker made: the one whose window is on screen is open.
    private static let all = NSHashTable<IconPickerEscapeView>.weakObjects()

    override init(frame: NSRect) {
        super.init(frame: frame)
        Self.all.add(self)
    }

    required init?(coder: NSCoder) { fatalError() }

    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
        guard window != nil else { return }
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self else { return event }
            return self.handle(event)
        }
    }

    deinit { if let monitor { NSEvent.removeMonitor(monitor) } }

    private func handle(_ event: NSEvent) -> NSEvent? {
        guard let picker = window, picker.isVisible, let pressedIn = event.window,
              sequence(first: picker, next: { $0.parent }).contains(where: { $0 === pressedIn }) else { return event }
        let hasMarkedText = (pressedIn.firstResponder as? NSTextInputClient)?.hasMarkedText() == true
        guard let outcome = IconPickerEscape.outcome(keyCode: event.keyCode, modifiers: event.modifierFlags.rawValue,
                                                     isRepeat: event.isARepeat, searchText: searchText,
                                                     hasMarkedText: hasMarkedText) else { return event }
        let place = pressedIn === picker ? "in the picker" : "in the window under it"
        switch outcome {
        case .close:
            PestoLog.note("icon picker escape \(place): closes it")
            // The popover's window closes its popover (performClose:) on cancelOperation:, as a transient one does on Esc.
            picker.cancelOperation(nil)
        case .clearSearch:
            PestoLog.note("icon picker escape \(place): clears the search")
            clearSearch()
        }
        return nil
    }
}

/// The Emoji and Icon tabs' search field. Only one is on screen at a time, so they share the focus.
struct IconPickerSearchField: View {
    @Binding var text: String
    var focused: FocusState<Bool>.Binding
    var onSubmit: () -> Void = {}
    @Environment(\.dialogPalette) private var palette

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 8, style: .continuous), on = focused.wrappedValue
        HStack(spacing: 8) {
            PestoSymbol(name: "magnifyingglass", size: 12).foregroundStyle(Color(palette.faint))
            TextField("", text: $text, prompt: Text("Search").foregroundStyle(Color(palette.placeholder)))
                .textFieldStyle(.plain).font(.system(size: 13)).focused(focused).onSubmit(onSubmit)
                .accessibilityLabel("Search icons")
        }
        .padding(.horizontal, 10)
        .frame(height: 32)
        .background(shape.fill(Color(palette.box)))
        .overlay(shape.strokeBorder(on ? Color(palette.focusRing) : Color(palette.fieldEdge), lineWidth: on ? 2 : 1).allowsHitTesting(false))
    }
}

/// The Icon tab: Arc's 56 glyphs first, then Pesto's extras, as SF Symbols. Arc's Icon tab has no
/// search; Pesto's searches every SF Symbol the Mac can draw (SFSymbolCatalog), by name and by the
/// SF Symbols app's keywords, and its menu browses them by category. A folder's picker is the same
/// grid on its own list, Arc's folder glyphs first (FolderIconPicker).
struct SpaceSymbolGrid: View {
    let current: String?
    @Binding var query: String
    var searchFocused: FocusState<Bool>.Binding
    /// The grid before anything is typed. Search results are always SF Symbols.
    let suggestions: [String]
    /// What draws a suggestion that isn't an SF Symbol (Arc's folder glyphs), and its name.
    let artwork: (String) -> (image: NSImage, title: String)?
    let onPick: (String) -> Void
    @State private var scope: SFSymbolCatalog.Scope

    /// Arc's order, then Pesto's extras (`SpaceIcon.pickerSymbols`).
    static var symbols: [String] { SpaceIcon.pickerSymbols }

    private static var shown: (grid: UUID, text: String)?
    @State private var id = UUID()

    private var catalog: SFSymbolCatalog { .mac }

    init(current: String?, query: Binding<String>, searchFocused: FocusState<Bool>.Binding,
         suggestions: [String] = SpaceSymbolGrid.symbols, artwork: @escaping (String) -> (image: NSImage, title: String)? = { _ in nil },
         onPick: @escaping (String) -> Void) {
        self.current = current
        _query = query
        self.searchFocused = searchFocused
        self.suggestions = suggestions
        self.artwork = artwork
        self.onPick = onPick
        // Set here, not in onAppear: a scope set after the first frame counts as a change, and a
        // change scrolls the grid to the top, away from the current symbol.
        _scope = State(initialValue: SFSymbolCatalog.mac.openingScope(current: current, suggestions: suggestions))
    }

    var body: some View {
        // Searched once per pass. Hover lives in the cells, so moving the pointer over the grid
        // doesn't run it again.
        let results = catalog.pickerResults(query: query, scope: scope, suggestions: suggestions)
        VStack(spacing: 10) {
            HStack(spacing: 6) {
                // Return picks the first match of a search.
                IconPickerSearchField(text: $query, focused: searchFocused) {
                    if let pick = catalog.returnPick(query: query, scope: scope, suggestions: suggestions) { onPick(pick) }
                }
                scopeMenu
            }
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVGrid(columns: pickerColumns, spacing: 0) {
                        ForEach(results, id: \.self) { name in
                            let art = artwork(name)
                            PickerCell(help: art?.title ?? name, isCurrent: name == current, pick: { onPick(name) }) { glyph(name, art?.image) }
                        }
                    }
                }
                // The scroller flashes once as the tab opens, so it shows there is more below the
                // first rows (20 Nov 2026, bug-638).
                .scrollIndicatorsFlash(onAppear: true)
                .overlay {
                    if results.isEmpty { PickerEmpty() }
                }
                .onAppear {
                    if let symbol = current, results.contains(symbol) {
                        proxy.scrollTo(symbol, anchor: .center)
                    }
                }
                .onChange(of: query) { scrollToTop(proxy, of: results) }
                .onChange(of: scope) { scrollToTop(proxy, of: results) }
            }
        }
        .frame(maxHeight: .infinity, alignment: .top)
        .onChange(of: results, initial: true) {
            Self.shown = (id, "scope=\(scopeName) search=\(query) count=\(results.count) first=\(results.first ?? "none")")
        }
        .onDisappear { if Self.shown?.grid == id { Self.shown = nil } }
    }


    /// Arc's folder glyphs are pictures; every other cell is a symbol.
    @ViewBuilder private func glyph(_ name: String, _ art: NSImage?) -> some View {
        if let art {
            Image(nsImage: art).resizable().scaledToFit().frame(width: 17, height: 17)
        } else {
            SpaceSymbolImage(name: name, size: 15, weight: .medium)
        }
    }

    private var scopeMenu: some View {
        PickerMenuButton(symbol: scopeIcon, help: "Categories") {
            Picker("Icons", selection: $scope) {
                Label("Suggested", systemImage: "star").tag(SFSymbolCatalog.Scope.suggested)
                Label("All Icons", systemImage: "square.grid.2x2").tag(SFSymbolCatalog.Scope.all)
                Divider()
                ForEach(catalog.categories) { c in
                    Label(c.title, systemImage: c.icon).tag(SFSymbolCatalog.Scope.category(c.id))
                }
            }
            .pickerStyle(.inline)
            .labelsHidden()
        }
    }

    private var scopeIcon: String {
        switch scope {
        case .suggested: "star"
        case .all: "square.grid.2x2"
        case .category(let id): catalog.categories.first { $0.id == id }?.icon ?? "square.grid.2x2"
        }
    }

    private var scopeName: String {
        switch scope {
        case .suggested: "suggested"
        case .all: "all"
        case .category(let id): id
        }
    }

    private func scrollToTop(_ proxy: ScrollViewProxy, of results: [String]) {
        if let first = results.first { proxy.scrollTo(first, anchor: .top) }
    }
}

extension SFSymbolCatalog {
    /// The symbols this Mac can draw. Built the first time the Icon tab opens.
    static let mac = SFSymbolCatalog(platform: .macOS, version: ProcessInfo.processInfo.operatingSystemVersion)
}

/// The Image tab (not in Arc): a PNG or SVG, or any picture, from a file chooser or dropped on the
/// tab. It is scaled down once and kept in the space, so the original file can go.
struct SpaceImageTab: View {
    let current: Data?
    var tinted = false
    let onPick: (Data) -> Void
    var onTint: ((Bool) -> Void)? = nil
    @State private var targeted = false
    @State private var failed = false
    @State private var tintOn: Bool?
    @Environment(\.dialogPalette) private var palette

    var body: some View {
        VStack(spacing: 12) {
            if let current, let image = SpaceIconImage.image(current, points: 64, template: tintOn ?? tinted) {
                Image(nsImage: image).frame(width: 80, height: 80)
                    .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color(palette.box)))
            }
            Text(failed ? "Pesto can’t read that file. Try a PNG or SVG." : "Use your own picture as the icon.")
                .textLine(13, 18)
                .foregroundStyle(Color(failed ? palette.error : palette.body))
                .multilineTextAlignment(.center)
            DialogButton(title: current == nil ? "Choose Image" : "Choose Another", size: .medium) {
                failed = false
                SpaceIconImage.choose(completion: onPick)
            }
            if current != nil, let onTint {
                // In the theme's ink, as the symbols are; a one-colour picture starts that way.
                Toggle("Tint with theme", isOn: Binding(get: { tintOn ?? tinted }, set: { tintOn = $0; onTint($0) }))
                    .font(.system(size: 13))
                    .toggleStyle(PestoSwitchStyle())
                    .fixedSize()
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(Color(palette.focusRing), lineWidth: targeted ? 2 : 0))
        .contentShape(Rectangle())
        .onDrop(of: [.fileURL], isTargeted: $targeted) { providers in
            guard let provider = providers.first else { return false }
            _ = provider.loadObject(ofClass: URL.self) { url, _ in
                DispatchQueue.main.async {
                    guard let url, let data = SpaceIconImage.normalized(from: url) else { failed = true; return }
                    failed = false
                    onPick(data)
                }
            }
            return true
        }
    }
}
