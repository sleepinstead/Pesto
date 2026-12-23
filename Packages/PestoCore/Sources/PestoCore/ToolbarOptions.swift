import Foundation

/// Settings ▸ Toolbar: which buttons the toolbar has, in which order, and how it looks.
public struct ToolbarOptions: Codable, Equatable, Sendable {
    public enum Button: String, Codable, CaseIterable, Sendable, Identifiable {
        case back, forward, reload
        case search, newTab, copyLink, capture, reader, downloads, pinnedExtensions, extensions, add

        public var id: String { rawValue }

        public var title: String {
            switch self {
            case .back: return "Back"
            case .forward: return "Forward"
            case .reload: return "Refresh"
            case .search: return "Search tabs and history"
            case .newTab: return "New tab"
            case .copyLink: return "Copy link"
            case .capture: return "Capture"
            case .reader: return "Reader"
            case .downloads: return "Downloads"
            case .pinnedExtensions: return "Pinned extensions"
            case .extensions: return "Extensions"
            case .add: return "Add"
            }
        }

        public var symbol: String {
            switch self {
            case .back: return "chevron.left"
            case .forward: return "chevron.right"
            case .reload: return "arrow.clockwise"
            case .search: return "magnifyingglass"
            case .newTab: return "square.and.pencil"
            case .copyLink: return "link"
            case .capture: return "camera"
            case .reader: return "doc.plaintext"
            case .downloads: return "arrow.down.circle"
            case .pinnedExtensions: return "pin"
            case .extensions: return "puzzlepiece.extension"
            case .add: return "plus"
            }
        }

        /// ← → ↻ keep their place at the bar's left end; the others can be put in any order at its right end.
        public static let navigation: [Button] = [.back, .forward, .reload]
        public static let trailing: [Button] = allCases.filter { !navigation.contains($0) }
    }

    /// Where the Downloads button is while the sidebar is shown: its header has one too.
    public enum Downloads: String, Codable, CaseIterable, Sendable, Identifiable {
        case automatic, always, whileDownloading
        public var id: String { rawValue }
        public var title: String {
            switch self {
            case .automatic: return "When the sidebar is hidden"
            case .always: return "Always"
            case .whileDownloading: return "While downloading"
            }
        }
    }

    public enum Height: String, Codable, CaseIterable, Sendable, Identifiable {
        case compact, regular, tall
        public var id: String { rawValue }
        public var title: String { rawValue.capitalized }
        public var points: Double { self == .compact ? 36 : self == .regular ? PaneBar.height : 48 }
    }

    public enum IconSize: String, Codable, CaseIterable, Sendable, Identifiable {
        case small, regular, large
        public var id: String { rawValue }
        public var title: String { rawValue.capitalized }
        /// Added to every glyph's size.
        public var change: Double { self == .small ? -1.5 : self == .regular ? 0 : 1.5 }
    }

    public enum AddressPlace: String, Codable, CaseIterable, Sendable, Identifiable {
        case leading, centered
        public var id: String { rawValue }
        public var title: String { self == .leading ? "Left" : "Center" }
    }

    /// The buttons at the right end, first to last.
    public private(set) var order: [Button] = Self.standardOrder
    public private(set) var hidden: Set<Button> = Self.standardHidden
    public var downloads = Downloads.automatic
    public var height = Height.regular
    public var iconSize = IconSize.regular
    public var address = AddressPlace.leading
    /// The page's title after the site's name.
    public var showsPageTitle = true
    /// "Add" beside the plus.
    public var labelsAdd = true
    /// The thin line under the bar.
    public var showsLine = true
    /// The Downloads button in the sidebar's header.
    public var sidebarDownloads = true

    public static let standardOrder: [Button] = [.search, .newTab, .copyLink, .capture, .reader, .downloads, .pinnedExtensions, .extensions, .add]
    public static let standardHidden: Set<Button> = [.search, .newTab, .copyLink, .capture]

    public init() {}

    private enum CodingKeys: String, CodingKey {
        case order, hidden, downloads, height, iconSize, address, showsPageTitle, labelsAdd, showsLine, sidebarDownloads
    }

    /// A value this version doesn't know is left out, never the whole file.
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        func buttons(_ key: CodingKeys) -> [Button]? { (try? c.decode([String].self, forKey: key))?.compactMap(Button.init) }
        order = Self.completed(buttons(.order) ?? Self.standardOrder)
        hidden = buttons(.hidden).map(Set.init) ?? Self.standardHidden
        downloads = (try? c.decode(Downloads.self, forKey: .downloads)) ?? .automatic
        height = (try? c.decode(Height.self, forKey: .height)) ?? .regular
        iconSize = (try? c.decode(IconSize.self, forKey: .iconSize)) ?? .regular
        address = (try? c.decode(AddressPlace.self, forKey: .address)) ?? .leading
        showsPageTitle = (try? c.decode(Bool.self, forKey: .showsPageTitle)) ?? true
        labelsAdd = (try? c.decode(Bool.self, forKey: .labelsAdd)) ?? true
        showsLine = (try? c.decode(Bool.self, forKey: .showsLine)) ?? true
        sidebarDownloads = (try? c.decode(Bool.self, forKey: .sidebarDownloads)) ?? true
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(order, forKey: .order)
        // A set has no order of its own: the file would change at every save.
        try c.encode(Button.allCases.filter(hidden.contains), forKey: .hidden)
        try c.encode(downloads, forKey: .downloads)
        try c.encode(height, forKey: .height)
        try c.encode(iconSize, forKey: .iconSize)
        try c.encode(address, forKey: .address)
        try c.encode(showsPageTitle, forKey: .showsPageTitle)
        try c.encode(labelsAdd, forKey: .labelsAdd)
        try c.encode(showsLine, forKey: .showsLine)
        try c.encode(sidebarDownloads, forKey: .sidebarDownloads)
    }

    /// Every right-hand button once: one an older file doesn't have goes where the standard order has it, before Add.
    static func completed(_ saved: [Button]) -> [Button] {
        var out: [Button] = []
        for b in saved where Button.trailing.contains(b) && !out.contains(b) { out.append(b) }
        for (i, b) in standardOrder.enumerated() where !out.contains(b) {
            let next = standardOrder[(i + 1)...].first(where: out.contains)
            out.insert(b, at: next.flatMap(out.firstIndex(of:)) ?? out.count)
        }
        return out
    }

    public func shows(_ button: Button) -> Bool { !hidden.contains(button) }

    public mutating func set(_ button: Button, shown: Bool) {
        if shown { hidden.remove(button) } else { hidden.insert(button) }
    }

    /// Puts `button` before the one now at `index` (at the end for `order.count`).
    public mutating func move(_ button: Button, to index: Int) {
        guard let from = order.firstIndex(of: button) else { return }
        order.remove(at: from)
        order.insert(button, at: min(max(0, index > from ? index - 1 : index), order.count))
    }

    /// Whether the toolbar has the Downloads button now.
    public func showsDownloads(sidebarShown: Bool, downloading: Bool) -> Bool {
        guard shows(.downloads) else { return false }
        switch downloads {
        case .always: return true
        case .whileDownloading: return downloading
        case .automatic: return !(sidebarShown && sidebarDownloads)
        }
    }
}
